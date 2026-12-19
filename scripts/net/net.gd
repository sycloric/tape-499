extends Node
## Онлайн-кооператив (автозагрузка Net).
##
## Без своего сервера в интернете: игроки сидят в одной виртуальной локальной
## сети (Radmin VPN, Hamachi, ZeroTier или домашняя сеть). Один из игроков
## запускает СЕРВЕР на своём ПК (UDP-порт, по умолчанию 7777), остальные
## подключаются по его IP (в Radmin это 26.x.x.x). На сервере ЛОББИ: список
## игроков и КОМНАТ. В комнате до 4 игроков, у комнаты есть лидер: он зовёт
## игроков, выгоняет, начинает и перезапускает забег. Комнат на сервере может
## быть сколько угодно, забеги в них идут одновременно и не мешают друг другу.
##
## Как устроено:
## • Сервер (id 1) ведёт только лобби: кто где, какие комнаты, кто лидер.
##   Сообщения забега идут между игроками комнаты (сервер их только
##   пересылает), поэтому сервер может сам играть в своей комнате или вообще
##   не играть (запуск с ключом --server: выделенный сервер без игры).
## • Мир у всех строится одинаково из общего зерна забега и номера первой
##   комнаты, по сети ходят только изменения (NetWorld).
## • Лидер комнаты решает, когда и какой монстр приходит, и ведёт Манекена и
##   Кукольника. Ушёл лидер — лидером становится следующий, забег идёт дальше.
## • Всё, что происходит в забеге, делает NetSession (scripts/net/net_session.gd).

signal lobby_changed                   ## Игроки, комнаты или лидеры поменялись.
signal roster_changed                  ## Старое имя lobby_changed (совместимость).
signal status_changed(text: String, is_error: bool)
signal state_changed
signal invited(rid: int, room_name: String, from_nick: String)
## Команда админ-панели дошла до лидера (или пришла от лидера ко всем).
## Подписывается админ-панель; выполняет то, что надо (см. admin()).
signal admin_command(cmd: String, args: Dictionary, from_id: int)

const PROTOCOL := 4                 ## Меняй, когда меняются сетевые сообщения.
const BUILD := "2026-12-19-coop2"   ## Сборки с разным BUILD не пускают друг друга.
const DEFAULT_PORT := 7777
const MAX_PLAYERS := 4              ## В одной комнате.
const MAX_ON_SERVER := 24           ## Всего на сервере.
const CONNECT_TIMEOUT := 10.0
const CFG_PATH := "user://coop.cfg"
const SAVE_PATH := "user://coop_save.cfg"
const LOBBY_SCENE := "res://scenes/net/coop_menu.tscn"
const PLAYER_COLORS := [Color(1.0, 0.71, 0.28), Color(0.35, 0.85, 1.0), Color(1.0, 0.38, 0.32), Color(0.5, 0.95, 0.55)]

enum State { OFFLINE, CONNECTING, LOBBY, IN_GAME }

var state := State.OFFLINE
## Идёт совместный забег: game.gd и остальные скрипты ведут себя по-сетевому.
var active: bool:
	get: return state == State.IN_GAME
## Подключены к серверу (в лобби или в забеге).
var in_room: bool:
	get: return state == State.LOBBY or state == State.IN_GAME
var connected: bool:
	get: return in_room

var nick := ""
var host_port := DEFAULT_PORT
var last_ip := ""
var last_port := DEFAULT_PORT
var my_id := 0
## Выделенный сервер: сам не играет и не виден в списке игроков.
var dedicated := false

## Лобби (копия с сервера). id → {"nick", "room", "ping"}
var players := {}
## rid → {"name", "leader", "members": [id…], "slots": {id: слот}, "in_game", "room_no"}
var rooms := {}
## Моя комната (rid) или -1.
var my_room := -1
## Игроки МОЕЙ комнаты: id → {"nick", "ping", "slot", "st", "loaded", "st_t"}.
## NetSession работает только с ними.
var peers := {}
## Сообщение для меню: почему нас выкинуло.
var notice := ""
var notice_is_error := false
## Порядок игроков забега (id), по нему места на старте.
var order: Array = []
## Активная сессия забега (NetSession) или null.
var session: Node = null

var _peer: ENetMultiplayerPeer
var _connect_t := 0.0
var _ping_t := 0.0
var _queue: Array = []              ## Сообщения забега, пришедшие до загрузки сцены.
var _starting := false
var _coop_save := {}                ## Сохранение кооператива (у того, кто лидер).
var _next_rid := 1                  ## Сервер: номер следующей комнаты.
var _srv_players := {}              ## Сервер: id → {"nick", "room", "ping"}
var _srv_rooms := {}                ## Сервер: rid → комната


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_cfg()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	_load_coop_save()
	var args := OS.get_cmdline_args() + OS.get_cmdline_user_args()
	# Выделенный сервер: TAPE499.exe --headless -- --server [--port=7777]
	if args.has("--server"):
		var port := DEFAULT_PORT
		for a in args:
			if a.begins_with("--port="):
				port = int(a.substr(7))
		_start_dedicated.call_deferred(port)
	# Проверка онлайна копиями игры на одном ПК (папка tools в сборку не входит).
	for a in args:
		if a.begins_with("--nettest") and ResourceLoader.exists("res://tools/net_test_driver.gd"):
			add_child.call_deferred(load("res://tools/net_test_driver.gd").new())
			break


func _start_dedicated(port: int) -> void:
	dedicated = true
	var err := host(port)
	if err != "":
		printerr("[net] ", err)
		get_tree().quit(1)
		return
	print("[net] dedicated server on UDP port %d. Addresses: %s" % [port, ", ".join(local_addresses())])
	if DisplayServer.get_name() != "headless":
		Game.change_scene(LOBBY_SCENE)


# ------------------------------------------------------------ кто есть кто

func is_server_owner() -> bool:
	return in_room and my_id == 1


## Лидер моей комнаты (id) или 0.
func leader_id() -> int:
	if my_room < 0 or not rooms.has(my_room):
		return 0
	return int(rooms[my_room]["leader"])


func is_leader() -> bool:
	return in_room and my_room >= 0 and leader_id() == my_id


## Старое имя: хост забега = лидер комнаты.
func is_host() -> bool:
	return is_leader()


## Лидер (или одиночная игра) решает, когда приходят монстры.
func is_authority() -> bool:
	return not active or is_leader()


func player_color(id: int) -> Color:
	var slot := 0
	if peers.has(id):
		slot = int(peers[id].get("slot", 0))
	elif my_room >= 0 and rooms.has(my_room):
		slot = int(rooms[my_room].get("slots", {}).get(id, 0))
	return PLAYER_COLORS[slot % PLAYER_COLORS.size()]


func nick_of(id: int) -> String:
	if peers.has(id):
		return str(peers[id].get("nick", "?"))
	return str(players.get(id, {}).get("nick", "?"))


func room_name(rid: int) -> String:
	return str(rooms.get(rid, {}).get("name", "?"))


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


# ------------------------------------------------------------ подключение

## Запустить сервер на этом ПК (и играть на нём же). Текст ошибки или "".
func host(port: int) -> String:
	leave("", false)
	if port < 1024 or port > 65535:
		return tr("NET_ERR_PORT_RANGE")
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_server(port, MAX_ON_SERVER)
	if err != OK:
		_peer = null
		return tr("NET_ERR_HOST_FMT") % port
	multiplayer.multiplayer_peer = _peer
	host_port = port
	save_cfg()
	my_id = 1
	_srv_players = {}
	_srv_rooms = {}
	_next_rid = 1
	if not dedicated:
		_srv_players[1] = {"nick": nick, "room": -1, "ping": 0}
	_set_state(State.LOBBY)
	_srv_broadcast()
	return ""


## Подключиться к серверу. Ответ придёт сигналами status_changed / state_changed.
func join(ip: String, port: int) -> String:
	leave("", false)
	ip = ip.strip_edges()
	if ip.contains(":") and not ip.contains("::"):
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


## Отключиться от сервера. reason — что показать в меню.
func leave(reason := "", to_menu := true) -> void:
	var was_game := state == State.IN_GAME
	if _peer:
		multiplayer.multiplayer_peer = null
		_peer.close()
		_peer = null
	var was := state
	state = State.OFFLINE
	peers.clear()
	players.clear()
	rooms.clear()
	my_room = -1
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
		_emit_lobby()
	if to_menu and was_game:
		get_tree().paused = false
		Game.change_scene(LOBBY_SCENE)


func _set_state(s: State) -> void:
	state = s
	state_changed.emit()


func _emit_lobby() -> void:
	lobby_changed.emit()
	roster_changed.emit()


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
	get_tree().create_timer(6.0).timeout.connect(func():
		if _peer and multiplayer.is_server() and not _srv_players.has(id) and id in multiplayer.get_peers():
			_peer.disconnect_peer(id))


func _on_peer_disconnected(id: int) -> void:
	if multiplayer.is_server() and _srv_players.has(id):
		_srv_remove_from_room(id)
		_srv_players.erase(id)
		_srv_broadcast.call_deferred()


func _process(delta: float) -> void:
	if state == State.CONNECTING:
		_connect_t -= delta
		if _connect_t <= 0.0:
			var where := "%s:%d" % [last_ip, last_port]
			leave("", false)
			status_changed.emit(tr("NET_ERR_TIMEOUT_FMT") % where, true)
	if in_room and _peer and multiplayer.is_server():
		_ping_t -= delta
		if _ping_t <= 0.0:
			_ping_t = 2.0
			_srv_update_pings()
	# Забег закончился выходом в главное меню (финал): комната — в лобби.
	if state == State.IN_GAME and not _starting:
		var cs := get_tree().current_scene
		if cs and cs.scene_file_path == Game.MENU:
			back_to_lobby()


# ------------------------------------------------------------ сервер: лобби

func _srv_update_pings() -> void:
	var changed := false
	for id in _srv_players:
		if id == 1:
			continue
		var pp := _peer.get_peer(id)
		if pp:
			var p := int(pp.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))
			if absi(p - int(_srv_players[id]["ping"])) > 2:
				_srv_players[id]["ping"] = p
				changed = true
	if changed:
		_srv_broadcast()


## Разослать всем состояние лобби (и применить у себя).
func _srv_broadcast() -> void:
	if not _peer or not multiplayer.is_server():
		return
	var d := {"p": _srv_players.duplicate(true), "r": _srv_rooms.duplicate(true)}
	for id in multiplayer.get_peers():
		if _srv_players.has(id):
			_m.rpc_id(id, "lobby", d)
	_apply_lobby(d)


func _srv_room_of(id: int) -> int:
	return int(_srv_players.get(id, {}).get("room", -1))


func _srv_remove_from_room(id: int) -> void:
	var rid := _srv_room_of(id)
	if rid < 0 or not _srv_rooms.has(rid):
		return
	var r: Dictionary = _srv_rooms[rid]
	r["members"].erase(id)
	r["slots"].erase(id)
	if _srv_players.has(id):
		_srv_players[id]["room"] = -1
	if r["members"].is_empty():
		_srv_rooms.erase(rid)
	elif int(r["leader"]) == id:
		# Лидер ушёл: лидером становится тот, кто дольше в комнате.
		r["leader"] = r["members"][0]


func _srv_add_to_room(id: int, rid: int) -> bool:
	if not _srv_rooms.has(rid) or not _srv_players.has(id):
		return false
	var r: Dictionary = _srv_rooms[rid]
	if r["members"].has(id):
		return true
	if r["in_game"] or r["members"].size() >= MAX_PLAYERS:
		return false
	var cur := _srv_room_of(id)
	if cur >= 0 and _srv_rooms.has(cur) and _srv_rooms[cur]["in_game"]:
		return false
	_srv_remove_from_room(id)
	r["members"].append(id)
	var used: Array = r["slots"].values()
	for s in MAX_PLAYERS:
		if not used.has(s):
			r["slots"][id] = s
			break
	_srv_players[id]["room"] = rid
	return true


## Сообщения лобби, которые обрабатывает сервер.
func _srv_msg(from: int, t: String, d: Dictionary) -> void:
	if not multiplayer.is_server() or not _srv_players.has(from):
		return
	match t:
		"room_create":
			var cur := _srv_room_of(from)
			if cur >= 0 and _srv_rooms.has(cur) and _srv_rooms[cur]["in_game"]:
				return
			var name := clean_nick(str(d.get("name", "")))
			if name == "":
				name = tr("NET_ROOM_DEFAULT_FMT") % _srv_players[from]["nick"]
			var rid := _next_rid
			_next_rid += 1
			_srv_remove_from_room(from)
			_srv_rooms[rid] = {"name": name, "leader": from, "members": [from], "slots": {from: 0}, "in_game": false, "room_no": 0}
			_srv_players[from]["room"] = rid
		"room_join":
			if not _srv_add_to_room(from, int(d.get("rid", -1))):
				_reply(from, "notice", {"key": "NET_ERR_ROOM_CLOSED"})
				return
		"room_leave":
			var rid := _srv_room_of(from)
			if rid >= 0 and _srv_rooms.get(rid, {}).get("in_game", false):
				return  # из идущего забега — только выходом из игры
			_srv_remove_from_room(from)
		"room_kick":
			var rid := _srv_room_of(from)
			var pid := int(d.get("pid", 0))
			if rid < 0 or int(_srv_rooms[rid]["leader"]) != from or _srv_room_of(pid) != rid or pid == from:
				return
			if _srv_rooms[rid]["in_game"]:
				return
			_srv_remove_from_room(pid)
			_reply(pid, "notice", {"key": "NET_KICKED"})
		"room_invite":
			var rid := _srv_room_of(from)
			var pid := int(d.get("pid", 0))
			if rid < 0 or not _srv_players.has(pid) or _srv_room_of(pid) == rid:
				return
			if _srv_rooms[rid]["in_game"]:
				return
			_reply(pid, "invite", {"rid": rid, "name": _srv_rooms[rid]["name"], "from": _srv_players[from]["nick"]})
			return
		"room_move":
			# Хозяин сервера переносит игрока в комнату (или в лобби: rid -1).
			if from != 1:
				return
			var pid := int(d.get("pid", 0))
			var rid := int(d.get("rid", -1))
			var cur := _srv_room_of(pid)
			if cur >= 0 and _srv_rooms.has(cur) and _srv_rooms[cur]["in_game"]:
				return
			if rid < 0:
				_srv_remove_from_room(pid)
			elif not _srv_add_to_room(pid, rid):
				return
		"room_leader":
			var rid := _srv_room_of(from)
			var pid := int(d.get("pid", 0))
			if rid >= 0 and int(_srv_rooms[rid]["leader"]) == from and _srv_room_of(pid) == rid:
				_srv_rooms[rid]["leader"] = pid
		"room_start":
			var rid := _srv_room_of(from)
			if rid < 0 or int(_srv_rooms[rid]["leader"]) != from:
				return
			_srv_rooms[rid]["in_game"] = true
			_srv_rooms[rid]["room_no"] = int(d.get("room", 0))
			_srv_broadcast()
			for id in _srv_rooms[rid]["members"]:
				_reply(id, "start", d)
			return
		"room_end":
			var rid := _srv_room_of(from)
			if rid < 0 or int(_srv_rooms[rid]["leader"]) != from:
				return
			_srv_rooms[rid]["in_game"] = false
			_srv_broadcast()
			for id in _srv_rooms[rid]["members"]:
				if id != from:
					_reply(id, "to_lobby", {})
			return
		"room_door":
			# Дверь лидера: видна в списке комнат.
			var rid := _srv_room_of(from)
			if rid >= 0 and int(_srv_rooms[rid]["leader"]) == from:
				_srv_rooms[rid]["room_no"] = int(d.get("n", 0))
		_:
			return
	_srv_broadcast()


## Сервер отвечает одному игроку (себе — напрямую).
func _reply(id: int, t: String, d: Dictionary) -> void:
	if id == my_id:
		_m_local(1, t, d)
	elif _peer and id in multiplayer.get_peers():
		_m.rpc_id(id, t, d)


## Послать серверу (себе — напрямую).
func _to_server(t: String, d: Dictionary = {}) -> void:
	if not in_room or not _peer:
		return
	if my_id == 1:
		_srv_msg(1, t, d)
	else:
		_m.rpc_id(1, t, d)


# ------------------------------------------------------------ лобби: действия игрока

func create_room(name := "") -> void:
	_to_server("room_create", {"name": name})


func join_room(rid: int) -> void:
	_to_server("room_join", {"rid": rid})


func leave_room() -> void:
	_to_server("room_leave")


func kick(pid: int) -> void:
	_to_server("room_kick", {"pid": pid})


func invite(pid: int) -> void:
	_to_server("room_invite", {"pid": pid})


func make_leader(pid: int) -> void:
	_to_server("room_leader", {"pid": pid})


## Только хозяин сервера: перенести игрока в комнату (rid -1 — в лобби).
func move_player(pid: int, rid: int) -> void:
	_to_server("room_move", {"pid": pid, "rid": rid})


# ------------------------------------------------------------ сообщения

@rpc("any_peer", "call_remote", "reliable", 0)
func _m(t: String, d: Variant) -> void:
	_m_local(multiplayer.get_remote_sender_id(), t, d)


func _m_local(from: int, t: String, d: Variant) -> void:
	var dd: Dictionary = d if d is Dictionary else {}
	if t.begins_with("room_"):
		if _peer and multiplayer.is_server():
			_srv_msg(from, t, dd)
		return
	match t:
		"hello":
			_on_hello(from, dd)
		"lobby":
			if from == 1:
				_apply_lobby(dd)
				if state == State.CONNECTING:
					_set_state(State.LOBBY)
					status_changed.emit("", false)
		"reject":
			if from != 1:
				return
			var why: String = {"version": tr("NET_REJECT_VERSION"), "full": tr("NET_REJECT_FULL")}.get(str(dd.get("why", "")), tr("NET_REJECT_OTHER"))
			leave("", false)
			status_changed.emit(why, true)
		"notice":
			if from == 1:
				status_changed.emit(tr(str(dd.get("key", ""))), true)
		"invite":
			if from == 1:
				invited.emit(int(dd.get("rid", -1)), str(dd.get("name", "")), str(dd.get("from", "")))
		"start":
			if from == 1:
				_apply_start(dd)
		"to_lobby":
			if from == 1:
				_go_lobby()
		"snap":
			if is_leader():
				_store_snap(str(dd.get("nick", "")), dd.get("cp", {}))
		"admin":
			# Команда админ-панели: лидеру от игрока или всем от лидера.
			if peers.has(from) or from == my_id:
				admin_command.emit(str(dd.get("cmd", "")), dd.get("args", {}), from)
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


## Надёжное сообщение всем в моей комнате.
func send(t: String, d: Variant = {}) -> void:
	if not in_room or not _peer:
		return
	for id in peers:
		if id != my_id:
			_m.rpc_id(id, t, d)


## Одному игроку комнаты (себе — сразу).
func send_to(id: int, t: String, d: Variant = {}) -> void:
	if not in_room or not _peer:
		return
	if id == my_id:
		_m_local(my_id, t, d)
		return
	_m.rpc_id(id, t, d)


func send_state(d: Array) -> void:
	if not in_room or not _peer:
		return
	for id in peers:
		if id != my_id:
			_s.rpc_id(id, d)


func _game_msg(from: int, t: String, d: Variant) -> void:
	if state != State.IN_GAME or (from != my_id and not peers.has(from)):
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
	elif _srv_players.size() >= MAX_ON_SERVER:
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
	_srv_players[id] = {"nick": n, "room": -1, "ping": 0}
	_srv_broadcast()


func _nick_taken(n: String) -> bool:
	for id in _srv_players:
		if str(_srv_players[id]["nick"]).to_lower() == n.to_lower():
			return true
	return false


## Новое состояние лобби: моя комната, её игроки, смена лидера.
func _apply_lobby(d: Dictionary) -> void:
	var old_leader := leader_id()
	players = {}
	for id in d.get("p", {}):
		players[int(id)] = d["p"][id]
	rooms = {}
	for rid in d.get("r", {}):
		var r: Dictionary = d["r"][rid]
		var members := []
		for m in r.get("members", []):
			members.append(int(m))
		var slots := {}
		for k in r.get("slots", {}):
			slots[int(k)] = int(r["slots"][k])
		rooms[int(rid)] = {"name": r.get("name", ""), "leader": int(r.get("leader", 0)), "members": members,
			"slots": slots, "in_game": bool(r.get("in_game", false)), "room_no": int(r.get("room_no", 0))}
	if my_id != 0 and players.has(my_id):
		nick = str(players[my_id]["nick"])
	my_room = int(players.get(my_id, {}).get("room", -1))
	# Игроки моей комнаты (для забега).
	var fresh := {}
	if my_room >= 0 and rooms.has(my_room):
		var r: Dictionary = rooms[my_room]
		for id in r["members"]:
			var old: Dictionary = peers.get(id, {})
			fresh[id] = {"nick": str(players.get(id, {}).get("nick", "?")), "ping": int(players.get(id, {}).get("ping", 0)),
				"slot": int(r["slots"].get(id, 0)), "st": old.get("st", []), "loaded": old.get("loaded", false), "st_t": old.get("st_t", 0)}
	var gone := []
	for id in peers:
		if not fresh.has(id):
			gone.append(id)
	var gone_nicks := {}
	for id in gone:
		gone_nicks[id] = nick_of(id)
	peers = fresh
	if session and is_instance_valid(session):
		for id in gone:
			session.on_peer_left(id, gone_nicks[id])
	if state == State.IN_GAME and my_room < 0:
		_go_lobby()
	elif session and is_instance_valid(session) and old_leader != leader_id():
		session.on_leader_changed(old_leader, leader_id())
	_emit_lobby()


# ------------------------------------------------------------ старт, перезапуск и лобби

func has_coop_save() -> bool:
	return not _coop_save.is_empty() and int(_coop_save.get("room", -1)) >= 0


func coop_save_room() -> int:
	return int(_coop_save.get("room", 0))


## Лидер начинает забег в своей комнате. continue_save — с сохранения.
func host_start(continue_save := false) -> void:
	if not is_leader() or state != State.LOBBY:
		return
	_to_server("room_start", _make_start(continue_save))


## Перезапуск прямо в забеге: лидер начинает новый забег с двери 000, вся
## комната остаётся вместе (через лобби не идём). Пауза и экран смерти.
func restart_run() -> void:
	if not active or not is_leader():
		return
	_to_server("room_start", _make_start(false))


func _make_start(continue_save: bool) -> Dictionary:
	var ids := peers.keys()
	ids.sort()
	var d := {"seed": randi(), "room": 0, "snaps": {}, "order": ids, "bosses": []}
	if continue_save and has_coop_save():
		d["seed"] = int(_coop_save.get("seed", d["seed"]))
		d["room"] = int(_coop_save.get("room", 0))
		d["snaps"] = _coop_save.get("snaps", {})
		d["bosses"] = _coop_save.get("bosses", [])
	_coop_save = {"seed": d["seed"], "room": d["room"], "snaps": d["snaps"], "bosses": d["bosses"]}
	_write_coop_save()
	return d


func _apply_start(d: Dictionary) -> void:
	_queue.clear()
	order = d.get("order", [])
	for id in peers:
		peers[id]["st"] = []
		peers[id]["loaded"] = false
	if session and is_instance_valid(session):
		session.queue_free()
	session = null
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
	# Перезапуск из забега: тот же путь, сцена игры грузится заново.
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
	var q := _queue.duplicate()
	_queue.clear()
	for m in q:
		session.on_msg(m[0], m[1], m[2])


## После вайпа или финала: в лобби (связь не рвём). Лидер возвращает всю
## комнату, остальные возвращаются сами.
func back_to_lobby() -> void:
	if not in_room:
		Game.change_scene(Game.MENU)
		return
	if is_leader():
		_to_server("room_end")
	_go_lobby()


func _go_lobby() -> void:
	if state == State.IN_GAME:
		_restore_single_player()
	if session and is_instance_valid(session):
		session.queue_free()
	session = null
	_queue.clear()
	if state != State.LOBBY:
		_set_state(State.LOBBY)
	_emit_lobby()
	var cs := get_tree().current_scene
	if cs == null or cs.scene_file_path != LOBBY_SCENE:
		_change_scene_when_free(LOBBY_SCENE)


## Лидер сообщает серверу, на какой он двери (видно в списке комнат).
func report_door(n: int) -> void:
	if is_leader():
		_to_server("room_door", {"n": n})


# ------------------------------------------------------------ админ-панель

## Точка входа для админ-панели в онлайне. Команду выполняет лидер комнаты:
## отдал её лидер (или одиночная игра) — сигнал admin_command приходит сразу
## у него; обычный игрок — команда уходит лидеру, сигнал приходит у лидера.
## Лидер может разослать результат всем через admin_broadcast(): тогда
## admin_command придёт у всех игроков комнаты (from_id = лидер).
## Пример: Net.admin("god", {"on": true}).
func admin(cmd: String, args := {}) -> void:
	if not active or is_leader():
		admin_command.emit(cmd, args, my_id)
	else:
		send_to(leader_id(), "admin", {"cmd": cmd, "args": args})


## Лидер: разослать команду всем игрокам комнаты (и себе).
func admin_broadcast(cmd: String, args := {}) -> void:
	if not active:
		admin_command.emit(cmd, args, my_id)
		return
	if not is_leader():
		return
	send("admin", {"cmd": cmd, "args": args})
	admin_command.emit(cmd, args, my_id)


# ------------------------------------------------------------ сохранения

## Из Game.save_progress() во время совместного забега: одиночное сохранение
## не трогаем; лидер пишет сохранение комнаты, остальные шлют ему сумку.
func on_save() -> void:
	if not active:
		return
	var cp: Dictionary = Game.checkpoint
	if is_leader():
		if cp.is_empty():
			_coop_save = {}
			_write_coop_save()
			return
		_coop_save["room"] = int(cp.get("room", 0))
		_coop_save["seed"] = Game.run_seed
		_coop_save["bosses"] = Game.bosses_beaten.duplicate()
		if not _coop_save.has("snaps"):
			_coop_save["snaps"] = {}
		_coop_save["snaps"][nick] = cp.duplicate(true)
		_write_coop_save()
	elif not cp.is_empty():
		send_to(leader_id(), "snap", {"nick": nick, "cp": cp.duplicate(true)})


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

func blocks_interact(target: Object) -> bool:
	if not active or session == null or not is_instance_valid(session):
		return false
	return session.blocks_interact(target)


func intercept_death(monster_id: String) -> bool:
	if not active or session == null or not is_instance_valid(session):
		return false
	return session.intercept_death(monster_id)


func monster_spawned(kind: String) -> void:
	if active and session and is_instance_valid(session) and is_leader():
		session.host_monster_spawned(kind)


func tenant_placed(w: Node) -> void:
	if active and session and is_instance_valid(session) and is_leader():
		session.host_tenant_placed(w)
