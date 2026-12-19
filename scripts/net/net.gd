extends Node
## Онлайн-кооператив (автозагрузка Net).
##
## Сеть без своего сервера в интернете: игроки сидят в одной виртуальной
## локальной сети (Radmin VPN, Hamachi, ZeroTier или обычная домашняя сеть).
## Хост создаёт комнату на UDP-порту (по умолчанию 7777), остальные
## подключаются по его IP (в Radmin это адрес вида 26.x.x.x) и порту.
##
## Как устроено:
## • Мир у всех строится одинаково из общего зерна забега и номера первой
##   комнаты (level_generator.gd сеет каждую комнату отдельно), поэтому по сети
##   ходят только изменения: открытые двери, рычаги, ящики, подобранные вещи.
## • Хост решает, когда и какой монстр приходит, и ведёт Манекена и Кукольника.
##   Убивает ли монстр — каждый игрок проверяет у себя для себя.
## • Здесь только подключение, лобби и сохранения. Всё, что происходит в самом
##   забеге, делает NetSession (scripts/net/net_session.gd), его создаёт
##   attach_game() из game.gd.

signal roster_changed
signal status_changed(text: String, is_error: bool)
signal state_changed

const PROTOCOL := 3                 ## Меняй, когда меняются сетевые сообщения.
const BUILD := "2026-12-19-coop"    ## Сборки с разным BUILD не пускают друг друга.
const DEFAULT_PORT := 7777
const MAX_PLAYERS := 4
const CONNECT_TIMEOUT := 10.0
const CFG_PATH := "user://coop.cfg"
const SAVE_PATH := "user://coop_save.cfg"
const LOBBY_SCENE := "res://scenes/net/coop_menu.tscn"
const SEND_RATE := 20.0             ## Сколько раз в секунду шлём свою позицию.
const PLAYER_COLORS := [Color(1.0, 0.71, 0.28), Color(0.35, 0.85, 1.0), Color(1.0, 0.38, 0.32), Color(0.5, 0.95, 0.55)]

enum State { OFFLINE, CONNECTING, LOBBY, IN_GAME }

var state := State.OFFLINE
## Идёт совместный забег: game.gd и остальные скрипты ведут себя по-сетевому.
var active: bool:
	get: return state == State.IN_GAME
## Подключены к комнате (в лобби или в забеге).
var in_room: bool:
	get: return state == State.LOBBY or state == State.IN_GAME

var nick := ""
var host_port := DEFAULT_PORT
var last_ip := ""
var last_port := DEFAULT_PORT
var my_id := 0
## id → {"nick", "ping", "slot", "st" (последнее состояние), "loaded"}
var peers := {}
## Сообщение для меню: почему нас выкинуло из комнаты.
var notice := ""
var notice_is_error := false
## Порядок игроков забега (id), по нему цвета и места на старте.
var order: Array = []
## Активная сессия забега (NetSession) или null.
var session: Node = null

var _peer: ENetMultiplayerPeer
var _connect_t := 0.0
var _ping_t := 0.0
var _queue: Array = []              ## Сообщения забега, пришедшие до загрузки сцены.
var _starting := false
var _coop_save := {}                ## Сохранение кооператива (только у хоста).


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_cfg()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	_load_coop_save()
	# Проверка онлайна копиями игры на одном ПК (папка tools в сборку не входит).
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--nettest") and ResourceLoader.exists("res://tools/net_test_driver.gd"):
			add_child.call_deferred(load("res://tools/net_test_driver.gd").new())
			break


func is_host() -> bool:
	return in_room and multiplayer.is_server()


## Хост (или одиночная игра) решает, когда приходят монстры.
func is_authority() -> bool:
	return not active or multiplayer.is_server()


func player_color(id: int) -> Color:
	var slot := int(peers.get(id, {}).get("slot", 0))
	return PLAYER_COLORS[slot % PLAYER_COLORS.size()]


func nick_of(id: int) -> String:
	return str(peers.get(id, {}).get("nick", "?"))


# ------------------------------------------------------------ настройки

func _load_cfg() -> void:
	var cfg := ConfigFile.new()
	cfg.load(CFG_PATH)
	nick = str(cfg.get_value("net", "nick", ""))
	if nick.strip_edges() == "":
		nick = OS.get_environment("USERNAME")
		if nick == "":
			nick = OS.get_environment("USER")
		if nick == "":
			nick = "Player%d" % (randi() % 900 + 100)
	host_port = int(cfg.get_value("net", "host_port", DEFAULT_PORT))
	last_ip = str(cfg.get_value("net", "last_ip", ""))
	last_port = int(cfg.get_value("net", "last_port", DEFAULT_PORT))


func save_cfg() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("net", "nick", nick)
	cfg.set_value("net", "host_port", host_port)
	cfg.set_value("net", "last_ip", last_ip)
	cfg.set_value("net", "last_port", last_port)
	cfg.save(CFG_PATH)


static func clean_nick(n: String) -> String:
	n = n.strip_edges().replace("\n", " ").replace("[", "(").replace("]", ")")
	if n.length() > 16:
		n = n.substr(0, 16)
	return n


## Адреса этого компьютера. Сначала Radmin VPN (26.x.x.x), потом остальные.
static func local_addresses() -> Array:
	var radmin := []
	var other := []
	for a in IP.get_local_addresses():
		if a.contains(":") or a.begins_with("127.") or a.begins_with("169.254."):
			continue
		if a.begins_with("26."):
			radmin.append(a)
		else:
			other.append(a)
	radmin.sort()
	other.sort()
	return radmin + other


static func radmin_address() -> String:
	for a in local_addresses():
		if a.begins_with("26."):
			return a
	return ""


# ------------------------------------------------------------ комната

## Создать комнату. Возвращает текст ошибки или "".
func host(port: int) -> String:
	leave("", false)
	if port < 1024 or port > 65535:
		return tr("NET_ERR_PORT_RANGE")
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_server(port, MAX_PLAYERS - 1)
	if err != OK:
		_peer = null
		return tr("NET_ERR_HOST_FMT") % port
	multiplayer.multiplayer_peer = _peer
	host_port = port
	save_cfg()
	my_id = 1
	peers = {1: {"nick": nick, "ping": 0, "slot": 0, "st": [], "loaded": false}}
	_set_state(State.LOBBY)
	roster_changed.emit()
	return ""


## Подключиться к хосту. Ответ придёт сигналами status_changed / state_changed.
func join(ip: String, port: int) -> String:
	leave("", false)
	ip = ip.strip_edges()
	if ip.contains(":") and not ip.contains("::"):
		# Вставили «26.1.2.3:7777» целиком.
		var parts := ip.split(":")
		ip = parts[0]
		if parts.size() > 1 and parts[1].is_valid_int():
			port = int(parts[1])
	if not ip.is_valid_ip_address():
		return tr("NET_ERR_BAD_IP")
	if port < 1 or port > 65535:
		return tr("NET_ERR_PORT_RANGE")
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_client(ip, port)
	if err != OK:
		_peer = null
		return tr("NET_ERR_CLIENT")
	multiplayer.multiplayer_peer = _peer
	last_ip = ip
	last_port = port
	save_cfg()
	_connect_t = CONNECT_TIMEOUT
	_set_state(State.CONNECTING)
	status_changed.emit(tr("NET_CONNECTING_FMT") % ["%s:%d" % [ip, port]], false)
	return ""


## Выйти из комнаты. reason — что показать в меню (пусто — ничего).
func leave(reason := "", to_menu := true) -> void:
	var was_game := state == State.IN_GAME
	if _peer:
		multiplayer.multiplayer_peer = null
		_peer.close()
		_peer = null
	var was := state
	state = State.OFFLINE
	peers.clear()
	order.clear()
	_queue.clear()
	my_id = 0
	_starting = false
	if session and is_instance_valid(session):
		session.queue_free()
	session = null
	if reason != "":
		notice = reason
		notice_is_error = true
	if was_game:
		_restore_single_player()
	if was != State.OFFLINE:
		state_changed.emit()
		roster_changed.emit()
	if to_menu and was_game:
		get_tree().paused = false
		Game.change_scene(LOBBY_SCENE)


func _set_state(s: State) -> void:
	state = s
	state_changed.emit()


## После совместного забега вернуть одиночное сохранение как было.
func _restore_single_player() -> void:
	Game._reset_run()
	Game.run_active = false
	Game.checkpoint = {}
	Game.run_seed = 0
	Game.load_progress()


func _on_connected() -> void:
	my_id = multiplayer.get_unique_id()
	status_changed.emit(tr("NET_HANDSHAKE"), false)
	_m.rpc_id(1, "hello", {"nick": nick, "proto": PROTOCOL, "build": BUILD})


func _on_connection_failed() -> void:
	var where := "%s:%d" % [last_ip, last_port]
	leave("", false)
	status_changed.emit(tr("NET_ERR_CONNECT_FMT") % where, true)


func _on_server_disconnected() -> void:
	var in_game := state == State.IN_GAME
	leave(tr("NET_HOST_LEFT"), true)
	if not in_game:
		status_changed.emit(tr("NET_HOST_LEFT"), true)


func _on_peer_connected(id: int) -> void:
	if not multiplayer.is_server():
		return
	# Ждём «hello». Если не поздоровается — отключим по таймауту.
	get_tree().create_timer(6.0).timeout.connect(func():
		if _peer and multiplayer.is_server() and not peers.has(id) and id in multiplayer.get_peers():
			_peer.disconnect_peer(id))


func _on_peer_disconnected(id: int) -> void:
	if not peers.has(id):
		return
	var who := nick_of(id)
	peers.erase(id)
	if session and is_instance_valid(session):
		session.on_peer_left(id, who)
	if multiplayer.is_server():
		_send_roster.call_deferred()
	roster_changed.emit()


func _process(delta: float) -> void:
	if state == State.CONNECTING:
		_connect_t -= delta
		if _connect_t <= 0.0:
			var where := "%s:%d" % [last_ip, last_port]
			leave("", false)
			status_changed.emit(tr("NET_ERR_TIMEOUT_FMT") % where, true)
	if in_room and _peer:
		_ping_t -= delta
		if _ping_t <= 0.0:
			_ping_t = 1.0
			_update_pings()
	# Забег закончился выходом в главное меню (финал, «Извлечь в меню»).
	if state == State.IN_GAME and not _starting:
		var cs := get_tree().current_scene
		if cs and cs.scene_file_path == Game.MENU:
			leave("", false)


func _update_pings() -> void:
	if multiplayer.is_server():
		var changed := false
		for id in peers:
			if id == 1:
				continue
			var pp := _peer.get_peer(id)
			if pp:
				var p := int(pp.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))
				if p != int(peers[id].get("ping", 0)):
					peers[id]["ping"] = p
					changed = true
		if changed:
			_send_roster()
			roster_changed.emit()
	else:
		var hp := _peer.get_peer(1)
		if hp and peers.has(my_id):
			peers[my_id]["ping"] = int(hp.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))


func _send_roster() -> void:
	var r := {}
	for id in peers:
		r[id] = {"nick": peers[id]["nick"], "ping": peers[id].get("ping", 0), "slot": peers[id].get("slot", 0)}
	_m.rpc("roster", {"r": r, "game": state == State.IN_GAME})


func _free_slot() -> int:
	var used := []
	for id in peers:
		used.append(int(peers[id].get("slot", 0)))
	for s in MAX_PLAYERS:
		if not used.has(s):
			return s
	return 0


# ------------------------------------------------------------ сообщения

## Надёжное сообщение: тип и данные.
@rpc("any_peer", "call_remote", "reliable", 0)
func _m(t: String, d: Variant) -> void:
	var from := multiplayer.get_remote_sender_id()
	match t:
		"hello":
			_on_hello(from, d)
		"welcome":
			if from != 1:
				return
			my_id = multiplayer.get_unique_id()
			_apply_roster(d["r"])
			_set_state(State.LOBBY)
			status_changed.emit("", false)
		"reject":
			if from != 1:
				return
			var why: String = {"version": tr("NET_REJECT_VERSION"), "full": tr("NET_REJECT_FULL"),
				"in_game": tr("NET_REJECT_IN_GAME")}.get(str(d.get("why", "")), tr("NET_REJECT_OTHER"))
			leave("", false)
			status_changed.emit(why, true)
		"roster":
			if from != 1:
				return
			_apply_roster(d["r"])
		"start":
			if from != 1:
				return
			_apply_start(d)
		"to_lobby":
			if from != 1:
				return
			_go_lobby()
		"snap":
			if multiplayer.is_server():
				_store_snap(str(d.get("nick", "")), d.get("cp", {}))
		_:
			_game_msg(from, t, d)


## Частое ненадёжное сообщение: состояние игрока.
@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _s(d: Array) -> void:
	var from := multiplayer.get_remote_sender_id()
	if not peers.has(from):
		return
	peers[from]["st"] = d
	peers[from]["st_t"] = Time.get_ticks_msec()
	peers[from]["loaded"] = true


func send(t: String, d: Variant = {}) -> void:
	if in_room and _peer:
		_m.rpc(t, d)


func send_to(id: int, t: String, d: Variant = {}) -> void:
	if not in_room or not _peer:
		return
	if id == my_id:
		_m_local(t, d)
		return
	_m.rpc_id(id, t, d)


func _m_local(t: String, d: Variant) -> void:
	_game_msg(my_id, t, d)


func send_state(d: Array) -> void:
	if in_room and _peer:
		_s.rpc(d)


func _game_msg(from: int, t: String, d: Variant) -> void:
	if state != State.IN_GAME:
		return
	if session and is_instance_valid(session) and session.ready_for_msgs:
		session.on_msg(from, t, d)
	else:
		_queue.append([from, t, d])


func _on_hello(id: int, d: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	var why := ""
	if int(d.get("proto", 0)) != PROTOCOL or str(d.get("build", "")) != BUILD:
		why = "version"
	elif state == State.IN_GAME:
		why = "in_game"
	elif peers.size() >= MAX_PLAYERS:
		why = "full"
	if why != "":
		_m.rpc_id(id, "reject", {"why": why})
		get_tree().create_timer(0.6).timeout.connect(func():
			if _peer and id in multiplayer.get_peers():
				_peer.disconnect_peer(id))
		return
	var n := clean_nick(str(d.get("nick", "")))
	if n == "":
		n = "Player"
	var base := n
	var k := 2
	while _nick_taken(n):
		n = "%s %d" % [base, k]
		k += 1
	peers[id] = {"nick": n, "ping": 0, "slot": _free_slot(), "st": [], "loaded": false}
	var r := {}
	for pid in peers:
		r[pid] = {"nick": peers[pid]["nick"], "ping": peers[pid].get("ping", 0), "slot": peers[pid].get("slot", 0)}
	_m.rpc_id(id, "welcome", {"r": r})
	_send_roster()
	roster_changed.emit()


func _nick_taken(n: String) -> bool:
	for id in peers:
		if str(peers[id]["nick"]).to_lower() == n.to_lower():
			return true
	return false


func _apply_roster(r: Dictionary) -> void:
	var fresh := {}
	for id in r:
		var old: Dictionary = peers.get(int(id), {})
		fresh[int(id)] = {"nick": r[id]["nick"], "ping": r[id].get("ping", 0), "slot": r[id].get("slot", 0),
			"st": old.get("st", []), "loaded": old.get("loaded", false), "st_t": old.get("st_t", 0)}
	# Кто пропал из списка — вышел.
	for id in peers:
		if not fresh.has(id) and session and is_instance_valid(session):
			session.on_peer_left(id, nick_of(id))
	peers = fresh
	roster_changed.emit()


# ------------------------------------------------------------ старт и лобби

## Есть ли сохранение кооператива (у хоста).
func has_coop_save() -> bool:
	return not _coop_save.is_empty() and int(_coop_save.get("room", -1)) >= 0


func coop_save_room() -> int:
	return int(_coop_save.get("room", 0))


## Хост начинает забег. continue_save — с сохранения кооператива.
func host_start(continue_save := false) -> void:
	if not is_host() or state != State.LOBBY:
		return
	var ids := peers.keys()
	ids.sort()
	var d := {"seed": randi(), "room": 0, "snaps": {}, "order": ids, "bosses": []}
	if continue_save and has_coop_save():
		d["seed"] = int(_coop_save.get("seed", d["seed"]))
		d["room"] = int(_coop_save.get("room", 0))
		d["snaps"] = _coop_save.get("snaps", {})
		d["bosses"] = _coop_save.get("bosses", [])
	_m.rpc("start", d)
	_apply_start(d)
	_coop_save = {"seed": d["seed"], "room": d["room"], "snaps": d["snaps"], "bosses": d["bosses"]}
	_write_coop_save()


func _apply_start(d: Dictionary) -> void:
	_queue.clear()
	order = d.get("order", [])
	for id in peers:
		peers[id]["st"] = []
		peers[id]["loaded"] = false
	Game._reset_run()
	var snaps: Dictionary = d.get("snaps", {})
	if snaps.has(nick) and snaps[nick] is Dictionary:
		Game._restore(snaps[nick])
	Game.run_seed = int(d.get("seed", 0))
	Game.room = int(d.get("room", 0))
	Game.health = Game.MAX_HEALTH
	Game.bosses_beaten = Array(d.get("bosses", []))
	Game.run_active = true
	Game.run_finished = false
	Game.checkpoint = Game._snapshot()
	_set_state(State.IN_GAME)
	_starting = true
	_change_scene_when_free(Game.GAME)


func _change_scene_when_free(path: String) -> void:
	while Game._busy:
		await get_tree().process_frame
	get_tree().paused = false
	await Game.change_scene(path)
	_starting = false


## Сцена игры загрузилась: game.gd вызывает это в конце _ready().
func attach_game(game: Node) -> void:
	if state != State.IN_GAME:
		return
	if session and is_instance_valid(session):
		session.queue_free()
	session = NetSession.new()
	session.game = game
	game.add_child(session)
	# Что пришло, пока сцена грузилась.
	var q := _queue.duplicate()
	_queue.clear()
	for m in q:
		session.on_msg(m[0], m[1], m[2])


## После вайпа: все обратно в лобби (связь не рвём).
func back_to_lobby() -> void:
	if not in_room:
		Game.change_scene(Game.MENU)
		return
	if multiplayer.is_server():
		_m.rpc("to_lobby", {})
	_go_lobby()


func _go_lobby() -> void:
	if state == State.IN_GAME:
		_restore_single_player()
	if session and is_instance_valid(session):
		session.queue_free()
	session = null
	_queue.clear()
	_set_state(State.LOBBY)
	roster_changed.emit()
	var cs := get_tree().current_scene
	if cs == null or cs.scene_file_path != LOBBY_SCENE:
		_change_scene_when_free(LOBBY_SCENE)


# ------------------------------------------------------------ сохранения

## Вызывается из Game.save_progress() во время совместного забега: одиночное
## сохранение не трогаем, пишем своё (у хоста) или шлём свою сумку хосту.
func on_save() -> void:
	if not active:
		return
	var cp: Dictionary = Game.checkpoint
	if multiplayer.is_server():
		if cp.is_empty():
			# Вайп или финал: сохранение кооператива стирается, как в одиночной игре.
			_coop_save = {}
			_write_coop_save()
			return
		if int(cp.get("room", 0)) != int(_coop_save.get("room", -1)):
			_coop_save["room"] = int(cp.get("room", 0))
		_coop_save["seed"] = Game.run_seed
		_coop_save["bosses"] = Game.bosses_beaten.duplicate()
		if not _coop_save.has("snaps"):
			_coop_save["snaps"] = {}
		_coop_save["snaps"][nick] = cp.duplicate(true)
		_write_coop_save()
	elif not cp.is_empty():
		send_to(1, "snap", {"nick": nick, "cp": cp.duplicate(true)})


func _store_snap(n: String, cp: Variant) -> void:
	if n == "" or not (cp is Dictionary) or _coop_save.is_empty():
		return
	if not _coop_save.has("snaps"):
		_coop_save["snaps"] = {}
	_coop_save["snaps"][n] = cp
	_write_coop_save()


func _write_coop_save() -> void:
	if _coop_save.is_empty():
		if FileAccess.file_exists(SAVE_PATH):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
		return
	var cfg := ConfigFile.new()
	cfg.set_value("coop", "data", JSON.stringify(_coop_save))
	cfg.save(SAVE_PATH)


func _load_coop_save() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	var parsed = JSON.parse_string(str(cfg.get_value("coop", "data", "")))
	if not (parsed is Dictionary):
		return
	_coop_save = parsed
	# JSON хранит числа как float: сумки приводим к нужному виду.
	var snaps: Dictionary = _coop_save.get("snaps", {})
	for n in snaps:
		var cp = snaps[n]
		if not (cp is Dictionary):
			continue
		var b: Array = cp.get("bag", [])
		for i in b.size():
			if b[i] is Dictionary:
				b[i] = {"id": str(b[i].get("id", "")), "value": float(b[i].get("value", 0.0))}
			else:
				b[i] = null


func clear_coop_save() -> void:
	_coop_save = {}
	_write_coop_save()


# ------------------------------------------------------------ вызовы из игры

## game.gd спрашивает перед interact(): не ждём ли напарников у этой двери.
func blocks_interact(target: Object) -> bool:
	if not active or not is_instance_valid(session):
		return false
	return session.blocks_interact(target)


## game.gd: kill(). true — смерть забрала сеть (наблюдение за напарниками).
func intercept_death(monster_id: String) -> bool:
	if not active or not is_instance_valid(session):
		return false
	return session.intercept_death(monster_id)


## game.gd: хост только что выпустил монстра — рассказать остальным.
func monster_spawned(kind: String) -> void:
	if active and session and is_instance_valid(session) and multiplayer.is_server():
		session.host_monster_spawned(kind)


## game.gd: хост посадил Жильца в шкаф.
func tenant_placed(w: Node) -> void:
	if active and session and is_instance_valid(session) and multiplayer.is_server():
		session.host_tenant_placed(w)
