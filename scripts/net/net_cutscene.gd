class_name NetCutscene
extends Node
## Общие катсцены комнаты. Живёт внутри NetSession.
##
## • Запускает лидер. Кто первым дошёл до катсцены, просит лидера (cs_req),
##   лидер говорит всем «готовим» (cs_go). Каждый загружает её за чёрным
##   экраном (cs_ready), и по команде лидера (cs_play) она идёт у всех сразу.
## • Вступление ждёт, пока загрузятся все игроки (не дольше LOAD_WAIT).
## • Катсцену показываем, если её не видел хоть кто-то в комнате.
## • Пропуск — только когда за него проголосовали все (cs_skip).
## • Конец общий: лидер ждёт, пока досмотрят все (cs_done), и шлёт cs_end.
##   После этого все вместе возвращаются в игру или попадают к боссу.
## • Лидер вышел — следующий лидер знает все голоса и ведёт катсцену дальше.

const LOAD_WAIT := 20.0      ## Лидер ждёт загрузки остальных.
const COVER_MAX := 26.0      ## Остальные ждут лидера.
const REQ_RETRY := 1.0
const REQ_GIVE_UP := 5.0     ## Лидер молчит: показываем у себя.
const READY_WAIT := 8.0      ## Лидер ждёт, пока катсцену загрузят все.
const READY_FRAMES := 4      ## Сколько кадров нарисовать за чёрным экраном.
const END_WAIT := 3.0        ## Кто-то досмотрел: сколько ждать остальных.
const END_ALONE := 6.0       ## Лидер не прислал конец: заканчиваем сами.

var session: Node
var game: Node
var seen := {}               ## id → какие катсцены игрок уже видел (есть запись = загрузился)
var done := {}               ## что уже показали в этом забеге
var cur := {}                ## идёт сейчас: {"i": номер, "n": имя, "k": ключ}
var votes := {}              ## id → true: за пропуск
var ended := {}              ## id → true: досмотрел

var ready_ids := {}          ## id → true: загрузил
var _hold_t := 0.0
var _hold_n := 0

var _seq := 0
var _req := {}               ## моя просьба лидеру: {"n", "k", "t", "next"}
var _end_t := 0.0
var _waiting := false        ## ждём начала вступления
var _wait_t := 0.0
var _cover: CanvasLayer
var _cover_label: Label


func setup(s: Node, g: Node) -> void:
	session = s
	game = g
	seen[Net.my_id] = Game.cutscenes_seen.duplicate()
	if Game.room == 0:
		_start_wait()


## Катсцена идёт, ждёт начала или её попросили.
func busy() -> bool:
	return _waiting or not cur.is_empty() or not _req.is_empty()


## Надо ли показывать: ещё не показывали и кто-то её не видел.
func wants(key: String) -> bool:
	if done.has(key):
		return false
	for id in seen:
		if not (seen[id] as Array).has(key):
			return true
	return false


## game.gd хочет показать катсцену.
func request(name: String, key: String) -> void:
	var boss := name.begins_with("boss_")
	if (not boss and done.has(key)) or cur.get("k", "") == key or _req.get("k", "") == key:
		return
	_req = {"n": name, "k": key, "t": 0.0, "next": 0.0}
	game.player.input_locked = true
	game.player.velocity = Vector3.ZERO
	_push_request(0.0)


func _push_request(delta: float) -> void:
	if not cur.is_empty() or _waiting:
		_req["t"] = 0.0
		return
	if Net.is_leader():
		_go(_req["n"], _req["k"])
		return
	_req["t"] += delta
	_req["next"] -= delta
	if _req["t"] > REQ_GIVE_UP:
		var r := _req
		_req = {}
		done[r["k"]] = true
		_play(r["n"], r["k"])
	elif _req["next"] <= 0.0:
		_req["next"] = REQ_RETRY
		Net.send_to(Net.leader_id(), "cs_req", {"n": _req["n"], "k": _req["k"], "s": Game.run_seed})


func _process(delta: float) -> void:
	if not is_instance_valid(game) or game.player == null:
		return
	if _waiting:
		_tick_wait(delta)
	if not _req.is_empty():
		_push_request(delta)
	if not cur.is_empty():
		_tick_current(delta)


# ------------------------------------------------------------ вступление

func _start_wait() -> void:
	_waiting = true
	game.player.input_locked = true
	_cover = CanvasLayer.new()
	_cover.layer = 89
	add_child(_cover)
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cover.add_child(bg)
	_cover_label = UIStyle.osd_label("", 16, UIStyle.BONE_DIM, true)
	_cover_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cover_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cover_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_cover.add_child(_cover_label)


func _stop_wait() -> void:
	if not _waiting:
		return
	_waiting = false
	if is_instance_valid(_cover):
		_cover.queue_free()
	_cover = null
	game.release_input()


func _tick_wait(delta: float) -> void:
	# Первый кадр после загрузки бывает длинным: не считаем его целиком.
	_wait_t += minf(delta, 0.25)
	var here := _people().size()
	if _wait_t > 0.5:
		_cover_label.text = (tr("NET_CS_LOADING_FMT") % [here, Net.peers.size()]).to_upper()
	if Net.is_leader():
		if here >= Net.peers.size() or _wait_t > LOAD_WAIT:
			if wants("intro"):
				_go("intro", "intro")
			else:
				Net.send("cs_none", {"k": "intro", "s": Game.run_seed})
				_stop_wait()
	elif _wait_t > COVER_MAX:
		_stop_wait()


# ------------------------------------------------------------ ход катсцены

## Игроки комнаты, у которых забег уже загрузился.
func _people() -> Array:
	var out := []
	for id in Net.peers:
		if seen.has(id):
			out.append(id)
	return out


func _count(set_: Dictionary) -> int:
	var c := 0
	for id in _people():
		if set_.has(id):
			c += 1
	return c


func _tick_current(delta: float) -> void:
	var people := _people()
	var cs = game._cutscene
	if is_instance_valid(cs) and cs.held:
		_tick_hold(delta, people)
		return
	if is_instance_valid(cs) and cs.shared == self:
		var v := _count(votes)
		if votes.has(Net.my_id):
			cs.set_skip_text(tr("NET_CS_SKIP_FMT") % [v, people.size()])
		elif v > 0:
			cs.set_skip_text("%s  (%d/%d)" % [tr("CUTSCENE_SKIP"), v, people.size()])
	if not ended.is_empty():
		_end_t += delta
	if Net.is_leader():
		var ready := true
		for id in people:
			if not votes.has(id) and not ended.has(id):
				ready = false
		if ready or _end_t > END_WAIT:
			Net.send("cs_end", {"i": cur["i"], "s": Game.run_seed})
			_finish()
	elif ended.has(Net.my_id) and _end_t > END_ALONE:
		_finish()


## Загружено, ждём остальных за чёрным экраном.
func _tick_hold(delta: float, people: Array) -> void:
	_hold_t += minf(delta, 0.25)
	_hold_n += 1
	if _hold_n == READY_FRAMES:
		ready_ids[Net.my_id] = true
		Net.send("cs_ready", {"i": cur["i"], "s": Game.run_seed})
	if Net.is_leader():
		if _count(ready_ids) >= people.size() or _hold_t > READY_WAIT:
			Net.send("cs_play", {"i": cur["i"], "s": Game.run_seed})
			_release()
	elif _hold_t > READY_WAIT + 4.0:
		_release()


func _release() -> void:
	if is_instance_valid(game._cutscene):
		game._cutscene.release()


## Лидер: начать у всех.
func _go(name: String, key: String) -> void:
	var d := {"i": _seq + 1, "n": name, "k": key, "s": Game.run_seed}
	Net.send("cs_go", d)
	_on_go(d)


func _on_go(d: Dictionary) -> void:
	if game._dead or game._finished:
		return
	if not cur.is_empty():
		_finish()
	_stop_wait()
	var key := str(d.get("k", ""))
	_seq = int(d.get("i", 0))
	done[key] = true
	for id in seen:
		if not (seen[id] as Array).has(key):
			(seen[id] as Array).append(key)
	if _req.get("k", "") == key:
		_req = {}
	votes.clear()
	ended.clear()
	ready_ids.clear()
	_end_t = 0.0
	_hold_t = 0.0
	_hold_n = 0
	cur = {"i": _seq, "n": str(d.get("n", "")), "k": key}
	_play(cur["n"], key)
	var cs = game._cutscene
	if is_instance_valid(cs):
		cs.shared = self
		cs.finished.connect(_on_player_gone)
		cs.hold()
	else:
		cur = {}             # файла катсцены нет: сразу дальше


func _play(name: String, key: String) -> void:
	if name.begins_with("boss_"):
		session.prepare_boss(name.trim_prefix("boss_"))
		game.start_boss_now(name.trim_prefix("boss_"))
	else:
		game.show_cutscene(name, key)


## Закончить у себя (и выполнить то, что после катсцены).
func _finish() -> void:
	cur = {}
	var cs = game._cutscene
	if is_instance_valid(cs):
		cs.shared = null
		cs._finish()


## Катсцену у себя закрыли в обход общего конца: считаем, что досмотрели.
func _on_player_gone() -> void:
	if not cur.is_empty():
		local_end()


## Прервать без продолжения (админ-панель переносит всех в другую комнату).
func cancel() -> void:
	cur = {}
	_req = {}
	_stop_wait()


# ---- вызывает CutscenePlayer

func vote() -> void:
	if cur.is_empty() or votes.has(Net.my_id):
		return
	votes[Net.my_id] = true
	Net.send("cs_skip", {"i": cur["i"], "s": Game.run_seed})


func local_end() -> void:
	if cur.is_empty() or ended.has(Net.my_id):
		return
	ended[Net.my_id] = true
	Net.send("cs_done", {"i": cur["i"], "s": Game.run_seed})


# ------------------------------------------------------------ сообщения

func on_loaded(from: int, list: Variant) -> void:
	var a := []
	if list is Array:
		for k in list:
			a.append(str(k))
	seen[from] = a


func on_peer_left(id: int) -> void:
	seen.erase(id)
	votes.erase(id)
	ended.erase(id)
	ready_ids.erase(id)


func on_msg(from: int, t: String, d: Dictionary) -> void:
	# Сообщение из прошлого забега (лидер перезапустил) не считается.
	if int(d.get("s", 0)) != Game.run_seed:
		return
	var from_leader := from == Net.leader_id()
	match t:
		"cs_req":
			if Net.is_leader():
				_on_req(from, str(d.get("n", "")), str(d.get("k", "")))
		"cs_go":
			if from_leader:
				_on_go(d)
		"cs_none":
			if from_leader:
				_on_none(str(d.get("k", "")), bool(d.get("b", false)))
		"cs_end":
			if from_leader and int(d.get("i", 0)) == int(cur.get("i", -1)):
				_finish()
		"cs_ready":
			if int(d.get("i", 0)) == int(cur.get("i", -1)):
				ready_ids[from] = true
		"cs_play":
			if from_leader and int(d.get("i", 0)) == int(cur.get("i", -1)):
				_release()
		"cs_skip":
			if int(d.get("i", 0)) == int(cur.get("i", -1)):
				votes[from] = true
		"cs_done":
			if int(d.get("i", 0)) == int(cur.get("i", -1)):
				ended[from] = true


func _on_req(from: int, name: String, key: String) -> void:
	if not cur.is_empty() or _waiting:
		return  # спросит ещё раз
	if name.begins_with("boss_"):
		var kind := name.trim_prefix("boss_")
		if not game.BOSS_ROOMS.values().has(kind):
			return
		if Game.bosses_beaten.has(kind) or game._boss:
			Net.send_to(from, "cs_none", {"k": key, "b": not Game.bosses_beaten.has(kind), "s": Game.run_seed})
			return
	elif done.has(key):
		Net.send_to(from, "cs_none", {"k": key, "s": Game.run_seed})
		return
	_go(name, key)


## Лидер: показывать нечего. boss — бой уже идёт, входим сразу.
func _on_none(key: String, boss: bool) -> void:
	if key == "intro":
		_stop_wait()
	if _req.get("k", "") != key:
		return
	_req = {}
	done[key] = true
	if boss and game._boss == null:
		game.clear_for_boss()
		game._enter_boss(key.trim_prefix("boss_"))
	game.release_input()
