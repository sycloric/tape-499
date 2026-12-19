class_name NetSession
extends Node
## Совместный забег. Живёт внутри сцены игры (его добавляет Net.attach_game).
##
## • Напарники: RemotePlayer по позициям, которые приходят 20 раз в секунду.
## • Общий мир: NetWorld (двери, рычаги, ящики, вещи).
## • Двери: выход открывается, только когда все живые напарники в этой
##   комнате; дверь за спиной закрывается, когда прошли все живые.
## • Монстры: хост решает, кто и где появится (game.gd → Net.monster_spawned),
##   остальные выпускают того же монстра. Манекена и Кукольника ведёт хост.
##   Убил ли монстр — каждый проверяет у себя для себя.
## • Смерть: скример и наблюдение за живыми (ЛКМ/ПКМ — следующий).
##   Возрождение, когда живые доходят до лавки Отто. Умерли все — конец забега.
## • Катсцены общие (NetCutscene). Кто отстал на CATCH_GAP комнат, того
##   плёнка перематывает к команде: CATCH_DAMAGE здоровья долой.

const SEND_EVERY := 1.0 / 20.0
const BEHIND_DIST := 1.2
const REVIVE_HP := 60.0
const CATCH_GAP := 6            ## Разрыв в комнатах.
const CATCH_DAMAGE := 25.0      ## Цена перемотки (последнюю единицу здоровья не отнимает).
const CATCH_DELAY := 1.5        ## Разрыв должен продержаться столько секунд.

var game: Node
var ready_for_msgs := false
var world: NetWorld
var hud: NetHud
var cuts: NetCutscene
var puppets := {}               ## id → RemotePlayer

var local_dead := false
var wipe := false
var spectate_id := 0

var _send_t := 0.0
var _seen_st := {}              ## id → st_t последнего применённого состояния
var _known_dead := {}           ## id → true (сообщение «dead»)
var _last_by := {}              ## id → чем убили
var _me_dead := false           ## я погиб в этом забеге (для подсчёта вайпа)
var _death_order: Array = []    ## кто в каком порядке погиб (для возрождения у Отто)
var _shrined := {}              ## комнаты-лавки, где уже стоит свеча возвращения
var _door_reported := -1
var _last_revive_room := -1
var _behind_t := 0.0
var _toast_t := 0.0
var _bosses_known := 0
var _catch_t := 0.0
var _catching := false

# Манекен и Кукольник.
var _mq_obs := {}               ## хост: id → смотрит ли на манекена
var _mq_sent := Vector3.INF
var _mq_t := 0.0
var _mq_obs_sent := false
var _pp_sent := ""
var _pp_want := ""
var _net_mannequin: Node        ## клиент: манекен, которого ведёт хост
var _net_puppeteer: Node


func _ready() -> void:
	name = "NetSession"
	process_priority = 100
	world = NetWorld.new()
	world.setup(self, game)
	hud = NetHud.new()
	hud.session = self
	add_child(hud)
	for id in Net.peers:
		if id != Net.my_id:
			_ensure_puppet(id)
	_place_start()
	_bosses_known = Game.bosses_beaten.size()
	_last_revive_room = Game.room
	cuts = NetCutscene.new()
	add_child(cuts)
	cuts.setup(self, game)
	ready_for_msgs = true
	Net.send("loaded", {"seen": cuts.seen[Net.my_id]})


func _exit_tree() -> void:
	if world:
		world.cleanup()


## Игроки встают на старте рядом, а не друг в друге.
func _place_start() -> void:
	var slot := Net.order.find(Net.my_id)
	var n := Net.order.size()
	if slot < 0 or n <= 1:
		return
	var p: Node3D = game.player
	p.global_position.x += (slot - (n - 1) * 0.5) * 0.9


func _ensure_puppet(id: int) -> RemotePlayer:
	if puppets.has(id) and is_instance_valid(puppets[id]):
		return puppets[id]
	var rp := RemotePlayer.new()
	rp.name = "Teammate%d" % id
	rp.set_teammate(id, Net.nick_of(id), Net.player_color(id))
	game.add_child(rp)
	puppets[id] = rp
	return rp


func toast(text: String) -> void:
	if game and game.hud:
		game.hud.toast(text)


# ------------------------------------------------------------ каждый кадр

func _process(delta: float) -> void:
	if not is_instance_valid(game) or game.player == null:
		return
	_toast_t = maxf(_toast_t - delta, 0.0)
	world.tick()
	_update_puppets()
	_send_t -= delta
	if _send_t <= 0.0:
		_send_t = SEND_EVERY
		Net.send_state(pack_state())
	if local_dead and not game._dead:
		_spectate_follow()
		game.hud.set_prompt("")
	_doors_behind(delta)
	_catch_up(delta)
	_monsters(delta)
	_bosses()
	if Net.is_leader():
		_leader_revive_check()
	hud.revive_room = _next_revive_room()
	# Свеча возвращения в лавке Отто (scripts/net/revive_shrine.gd).
	for c in game.gen.chambers:
		if is_instance_valid(c) and c.kind == Chamber.Kind.SHOP and not _shrined.has(c.index) and world._scanned.has(c.index):
			_shrined[c.index] = true
			ReviveShrine.place_in(c)
	# Дверь лидера видна в списке комнат лобби.
	if Net.is_leader() and game.current and game.current.index != _door_reported:
		_door_reported = game.current.index
		Net.report_door(_door_reported)


## Своё состояние: [x, y, z, yaw, pitch, флаги, комната, здоровье].
## Флаги: 1 присел, 2 фонарик, 4 в шкафу, 8 жив, 16 бежит.
func pack_state() -> Array:
	var p: Player = game.player
	var f := 0
	if p.is_crouching:
		f |= 1
	var fl := p.get_node_or_null("Head/Camera3D/Flashlight")
	if fl and fl.is_on:
		f |= 2
	if p.hidden:
		f |= 4
	if not local_dead and not game._dead:
		f |= 8
	if p.is_sprinting:
		f |= 16
	var room: int = game.current.index if game.current else Game.room
	var pos := p.global_position
	return [pos.x, pos.y, pos.z, p.rotation.y, p._pitch, f, room, int(ceil(Game.health))]


func _update_puppets() -> void:
	for id in puppets.keys():
		if not Net.peers.has(id):
			if is_instance_valid(puppets[id]):
				puppets[id].queue_free()
			puppets.erase(id)
	for id in Net.peers:
		if id == Net.my_id:
			continue
		var pd: Dictionary = Net.peers[id]
		var st: Array = pd.get("st", [])
		if st.is_empty():
			continue
		var rp := _ensure_puppet(id)
		var t := int(pd.get("st_t", 0))
		if _seen_st.get(id, -1) != t:
			_seen_st[id] = t
			var was_alive: bool = rp.alive
			rp.apply_state(st)
			if was_alive and not rp.alive and spectate_id == id:
				_pick_spectate(1)


func _alive_ids() -> Array:
	var out := []
	for id in Net.peers:
		if id == Net.my_id or _known_dead.has(id):
			continue
		var rp = puppets.get(id)
		if rp == null or not rp._have or rp.alive:
			out.append(id)
	out.sort()
	return out


func team_rows() -> Array:
	var rows := []
	var me := {"nick": Net.nick, "color": Net.player_color(Net.my_id), "hp": int(ceil(Game.health)),
		"room": game.current.index if game.current else Game.room,
		"alive": not local_dead and not game._dead, "hidden": game.player.hidden, "me": true}
	rows.append(me)
	var ids := Net.peers.keys()
	ids.sort()
	for id in ids:
		if id == Net.my_id:
			continue
		var rp = puppets.get(id)
		var row := {"nick": Net.nick_of(id), "color": Net.player_color(id), "hp": 100, "room": -1,
			"alive": not _known_dead.has(id), "hidden": false}
		if rp and rp._have:
			row["hp"] = rp.hp
			row["room"] = rp.room
			row["alive"] = rp.alive and not _known_dead.has(id)
			row["hidden"] = rp.hidden_in_wardrobe
		rows.append(row)
	return rows


# ------------------------------------------------------------ двери

## game.gd спрашивает перед interact(). true — не делать.
func blocks_interact(target: Object) -> bool:
	if local_dead or wipe:
		return true
	if not (target is Door):
		return false
	var d := target as Door
	if d.is_open or d.locked or d.padlocked or (d.gate and not d.gate.is_raised):
		return false
	var c := d.get_parent() as Chamber
	if c == null or not c.exit_doors.has(d):
		return false
	var waiting := []
	for id in Net.peers:
		if id == Net.my_id or _known_dead.has(id):
			continue
		var rp = puppets.get(id)
		if rp == null or not rp._have:
			waiting.append(Net.nick_of(id))
		elif rp.alive and rp.room < c.index:
			waiting.append(Net.nick_of(id))
	if waiting.is_empty():
		return false
	if _toast_t <= 0.0:
		_toast_t = 1.6
		toast(tr("NET_WAIT_TEAM_FMT") % ", ".join(waiting))
		d._shake()
	return true


## Дверь за спиной закрывается и запирается, когда все живые прошли.
func _doors_behind(delta: float) -> void:
	if game._boss or game.current == null:
		_behind_t = 0.0
		return
	var c: Chamber = game.current
	var d: Door = c.entry_door
	if not is_instance_valid(d) or not d.is_open or d.locked:
		_behind_t = 0.0
		return
	var dz := d.global_position.z
	var ok := true
	if not local_dead and not game._dead:
		if game.player.global_position.z > dz - BEHIND_DIST:
			ok = false
	for id in puppets:
		var rp = puppets[id]
		if not is_instance_valid(rp) or not rp._have or not rp.alive or _known_dead.has(id):
			continue
		if rp.room < c.index or rp.global_position.z > dz - BEHIND_DIST:
			ok = false
	if not ok:
		_behind_t = 0.0
		return
	_behind_t += delta
	if _behind_t > 1.0:
		_behind_t = 0.0
		d.close()
		d.set_locked(true)


# ------------------------------------------------------------ отставшие

## Самая дальняя комната, где есть живой напарник.
func _front_room() -> int:
	var r := -1
	for id in puppets:
		var rp = puppets[id]
		if is_instance_valid(rp) and rp._have and rp.alive and not _known_dead.has(id):
			r = maxi(r, rp.room)
	return r


## Каждый следит за собой: отстал на CATCH_GAP комнат — перематывает.
func _catch_up(delta: float) -> void:
	if _catching:
		return
	if local_dead or wipe or game._dead or game._finished or game._boss or game._cutscene or game._rewinding \
			or cuts.busy() or game.current == null or _front_room() - game.current.index < CATCH_GAP:
		_catch_t = 0.0
		return
	_catch_t += delta
	if _catch_t < CATCH_DELAY:
		return
	_catch_t = 0.0
	_rewind_to_team()


func _rewind_to_team() -> void:
	_catching = true
	game._rewinding = true
	game._cancel_lockpick()
	if PuzzleOverlay.active and is_instance_valid(PuzzleOverlay.active):
		PuzzleOverlay.active.close(false)
	get_tree().call_group("ui_modal", "dismiss")
	game.force_leave_cover()
	game.player.input_locked = true
	game.player.velocity = Vector3.ZERO
	Audio.play_2d("el_vhs_rewind", 0.0)
	Sfx.duck(-12.0, 1.0, 0.1, 0.8)
	# Помехи перемотки нарастают, в самый разгар — мы уже у команды.
	var tw := create_tween()
	tw.tween_property(game.vhs, "rewind", 1.0, 0.7).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(_catch_land)
	tw.tween_interval(0.2)
	tw.tween_property(game.vhs, "rewind", 0.0, 0.6).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(func():
		_catching = false
		game._rewinding = false
		if not cuts.busy():
			game.release_input())


func _catch_land() -> void:
	# Пока шла анимация, могли убить или начаться бой.
	if local_dead or wipe or game._dead or game._finished or game._boss or game.current == null:
		return
	var room := _front_room()
	if room <= game.current.index:
		return
	_build_up_to(room)
	var c: Chamber = game.gen.get_chamber(room)
	if c == null:
		return
	Game.flash_black(0.08, 0.35)
	var p: Player = game.player
	p.velocity = Vector3.ZERO
	p.global_position = c.spawn_point() + Vector3(randf_range(-0.5, 0.5), 0, 0)
	p.set_look(0.0, 0.0)
	game._update_chamber(true)
	if Game.health > 1.0:
		Game.set_health(maxf(Game.health - CATCH_DAMAGE, 1.0))
	Audio.play_2d("el_hurt", 0.0)
	game._hit_shake(0.07, 0.5)
	toast(tr("NET_CATCHUP"))
	Net.send("catch", {})


## Админ-панель перестраивает уровень у всей комнаты (Net.world_rebuild).
func world_rebuild(before: bool) -> void:
	if before:
		world.reset()
		_shrined.clear()
		_catch_t = 0.0
		return
	_place_start()
	# То, что напарники успели прислать про новый уровень раньше нас.
	var l := world.later
	world.later = []
	for m in l:
		on_msg(m[0], m[1], m[2])


# ------------------------------------------------------------ смерть

func intercept_death(monster_id: String) -> bool:
	if wipe or game._dead:
		return false
	if local_dead:
		return true
	_last_by[Net.my_id] = monster_id
	Net.send("dead", {"by": monster_id})
	_me_dead = true
	if _alive_ids().is_empty():
		# Последний живой: конец забега у всех.
		wipe = true
		if Net.is_leader():
			_check_wipe()
		return false
	_begin_spectate(monster_id)
	return true


func _begin_spectate(by: String) -> void:
	local_dead = true
	var p: Player = game.player
	game._cancel_lockpick()
	if PuzzleOverlay.active and is_instance_valid(PuzzleOverlay.active):
		PuzzleOverlay.active.close(false)
	get_tree().call_group("ui_modal", "dismiss")
	if p.hidden:
		var w = game._hiding_in
		p.exit_hide(w.exit_position() if w else p.global_position)
		if w:
			w.occupied = false
		game._hiding_in = null
		game._hide_busy = false
		game.ambience.set_hidden(false)
	game._set_nvg(false)
	var fl := p.get_node_or_null("Head/Camera3D/Flashlight")
	if fl and fl.is_on:
		fl.set_on(false, false)
	p.input_locked = true
	p.velocity = Vector3.ZERO
	p.set_physics_process(false)
	p.collision.disabled = true
	# Здоровье не нужно мёртвому: красная пелена мешала бы смотреть.
	Game.set_health(Game.MAX_HEALTH)
	game.hud.set_prompt("")
	Audio.play_2d("el_hurt", 0.0)
	Sfx.duck(-14.0, 2.0, 0.02, 2.0)
	var js := JumpscareLayer.new()
	js.monster_id = by
	game.add_child(js)
	js.finished.connect(func():
		var tw := js.create_tween()
		for ch in js.get_children():
			if ch is CanvasItem:
				tw.parallel().tween_property(ch, "modulate:a", 0.0, 0.5)
		tw.tween_callback(js.queue_free)
		if local_dead and not wipe:
			hud.spectating = true)
	spectate_id = 0
	_pick_spectate(1)


func _pick_spectate(dir: int) -> void:
	var ids := _alive_ids()
	if ids.is_empty():
		return
	var i := ids.find(spectate_id)
	i = (i + dir + ids.size()) % ids.size() if i >= 0 else 0
	spectate_id = ids[i]
	hud.spectate_nick = Net.nick_of(spectate_id)
	hud.spectate_color = Net.player_color(spectate_id)


func _spectate_follow() -> void:
	var rp = puppets.get(spectate_id)
	if not is_instance_valid(rp) or not rp.alive:
		_pick_spectate(1)
		rp = puppets.get(spectate_id)
	if not is_instance_valid(rp) or not rp._have:
		return
	var p: Player = game.player
	# Напарник ушёл дальше, чем у нас построено: достраиваем комнаты.
	_build_up_to(rp.room)
	p.global_position = rp.global_position
	p.set_look(rp.yaw, rp.pitch)
	for id in puppets:
		if is_instance_valid(puppets[id]):
			puppets[id].first_person = id == spectate_id


func _build_up_to(room: int) -> void:
	if room < 0 or game.gen.get_chamber(room) != null:
		return
	if game.current and room < game.current.index:
		return
	for c in game.gen.ensure(room + 3):
		game._hook_chamber(c)


func _input(event: InputEvent) -> void:
	if not local_dead or game == null or game._dead:
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_pick_spectate(1)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_pick_spectate(-1)
		get_viewport().set_input_as_handled()


## Возвращение всех мёртвых (новая локация, каждые 100 дверей).
func _revive(room: int) -> void:
	_known_dead.clear()
	_death_order.clear()
	_last_revive_room = maxi(_last_revive_room, room)
	_revive_me(room)


func _revive_me(room: int) -> void:
	if not local_dead or game._dead or wipe:
		return
	_me_dead = false
	local_dead = false
	hud.spectating = false
	var p: Player = game.player
	for id in puppets:
		if is_instance_valid(puppets[id]):
			puppets[id].first_person = false
	_build_up_to(room)
	var c: Chamber = game.gen.get_chamber(room)
	var pos: Vector3 = c.spawn_point() if c else p.global_position
	p.global_position = pos + Vector3(randf_range(-0.5, 0.5), 0, 0)
	p.velocity = Vector3.ZERO
	p.collision.disabled = false
	p.set_physics_process(true)
	p.input_locked = game._cutscene != null or cuts.busy()
	p.set_look(0.0, 0.0)
	Game.set_health(REVIVE_HP)
	game._update_chamber(true)
	toast(tr("NET_REVIVED"))
	Audio.play_2d("bong_001", -6.0, 1.2)


## Ближайшая лавка Отто впереди: там напарники могут купить возвращение.
func _next_revive_room() -> int:
	var r: int = game.current.index if game.current else Game.room
	var n := (r / Game.SHOP_EVERY + 1) * Game.SHOP_EVERY
	return n if n < Game.TOTAL_DOORS - 1 else -1


# ---- возвращение за монеты у Отто (ReviveShrine)

## Мёртвые напарники по порядку гибели (себя не считаем).
func dead_teammates() -> Array:
	var out := []
	for id in _death_order:
		if id != Net.my_id and _known_dead.has(id) and Net.peers.has(id):
			out.append(id)
	return out


## Цена возвращения: дороже в дальних локациях.
func revive_price() -> int:
	var r: int = game.current.index if game.current else Game.room
	return 50 + Game.zone_of(r) * 15


## Деньги уже списаны: возвращаем напарника pid в лавку room.
func buy_revive(pid: int, room: int) -> bool:
	if not _known_dead.has(pid) or local_dead or wipe:
		return false
	Net.send("revive_one", {"p": pid, "r": room, "by": Net.my_id})
	_on_revive_one(pid, room, Net.my_id)
	return true


func _on_revive_one(pid: int, room: int, by: int) -> void:
	_known_dead.erase(pid)
	_death_order.erase(pid)
	if pid == Net.my_id:
		_revive_me(room)
		toast(tr("NET_REVIVED_BY_FMT") % Net.nick_of(by))
	else:
		toast(tr("NET_REVIVED_OTHER_FMT") % Net.nick_of(pid))


## Лидер: живые вошли в новую локацию (двери 100, 200…) — все мёртвые
## возвращаются бесплатно.
func _leader_revive_check() -> void:
	if wipe or (_known_dead.is_empty() and not local_dead):
		return
	var rooms := []
	if not local_dead and not game._dead and game.current:
		rooms.append(game.current.index)
	for id in puppets:
		var rp = puppets[id]
		if is_instance_valid(rp) and rp._have and rp.alive and not _known_dead.has(id):
			rooms.append(rp.room)
	for r in rooms:
		if r > 0 and r % Game.DOORS_PER_ZONE == 0 and r > _last_revive_room:
			Net.send("revive", {"r": r})
			_revive(r)
			return


func _check_wipe() -> void:
	if not Net.is_leader():
		return
	if not (_me_dead or local_dead or game._dead):
		return
	for id in Net.peers:
		if id != Net.my_id and not _known_dead.has(id):
			return
	Net.send("wipe", {})
	_apply_wipe()


func _apply_wipe() -> void:
	if game._dead:
		return
	wipe = true
	hud.spectating = false
	if local_dead:
		var p: Player = game.player
		p.set_physics_process(true)
		p.collision.disabled = false
	game.kill(str(_last_by.get(Net.my_id, "draft")))


func on_peer_left(id: int, who: String) -> void:
	if world:
		world.release_cover(id)
	if cuts:
		cuts.on_peer_left(id)
	if puppets.has(id):
		if is_instance_valid(puppets[id]):
			puppets[id].queue_free()
		puppets.erase(id)
	_known_dead.erase(id)
	_mq_obs.erase(id)
	if not game or not game.is_inside_tree():
		return
	toast(tr("NET_LEFT_FMT") % who)
	if spectate_id == id:
		_pick_spectate(1)
	_death_order.erase(id)
	if Net.is_leader():
		_check_wipe()


## Лидер сменился посреди забега (прежний вышел). Монстров, которых вёл
## прежний лидер, отпускаем; дальше всё решает новый.
func on_leader_changed(old_id: int, new_id: int) -> void:
	if _net_mannequin and is_instance_valid(_net_mannequin):
		_net_mannequin.leave()
	if _net_puppeteer and is_instance_valid(_net_puppeteer):
		_net_puppeteer.leave()
	_net_mannequin = null
	_net_puppeteer = null
	_pp_want = ""
	_mq_obs.clear()
	if new_id != 0 and game and game.is_inside_tree():
		toast(tr("NET_NEW_LEADER_FMT") % (Net.nick if new_id == Net.my_id else Net.nick_of(new_id)))
	if Net.is_leader():
		_check_wipe()


# ------------------------------------------------------------ монстры

## Хост: game.gd выпустил монстра — рассказываем остальным.
func host_monster_spawned(kind: String) -> void:
	if game.current == null:
		return
	var d := {"k": kind, "b": game.current.index}
	match kind:
		"draft", "echo":
			if game._monster == null or not is_instance_valid(game._monster):
				return
		"rage":
			if game._rage == null:
				return
			d["p"] = game._rage.position
		"mannequin":
			if game._mannequin == null:
				return
			d["p"] = game._mannequin.position
			_mq_obs.clear()
			_mq_sent = game._mannequin.position
			var m = game._mannequin
			m.finished.connect(func(): Net.send("mq_end", {}))
		"puppeteer":
			if game._puppeteer == null:
				return
			d["p"] = Vector3(game._puppeteer.position.x,game._puppeteer._hang_y,game._puppeteer.position.z)
			d["c"] = game._puppeteer.cycles
			_pp_sent = "descend"
			var pp = game._puppeteer
			pp.finished.connect(func(): Net.send("pp_end", {}))
		_:
			return
	Net.send("mon", d)


func host_tenant_placed(w: Node) -> void:
	if w and w.has_meta("net_id"):
		Net.send("tenant", {"n": str(w.get_meta("net_id"))})


func _clear_stale_monster() -> void:
	if game._monster and is_instance_valid(game._monster):
		game._monster.queue_free()
	game._monster = null
	game._warning = false


## Клиент: хост выпустил монстра.
func _on_monster(d: Dictionary) -> void:
	if game._dead or game._boss or game._finished:
		return
	var kind := str(d.get("k", ""))
	var c: Chamber = game.gen.get_chamber(int(d.get("b", -1)))
	if c == null:
		return
	game._monster_kind = kind
	match kind:
		"draft", "echo":
			_clear_stale_monster()
			var saved: Chamber = game.current
			game.current = c
			if kind == "draft":
				game._warn_draft()
			else:
				game._warn_echo()
			game.current = saved
		"rage":
			if game._rage and is_instance_valid(game._rage):
				game._rage.leave()
			var r := RageMonster.new()
			r.position = d.get("p", c.spawn_point())
			game._rage = r
			game.add_child(r)
			r.finished.connect(func():
				if game._rage == r:
					game._rage = null
					game.hud.set_rage(0.0))
		"mannequin":
			if game._mannequin and is_instance_valid(game._mannequin):
				game._mannequin.leave()
			var m := MannequinMonster.new()
			m.player = game.player
			m.chamber = c
			m.position = d.get("p", c.spawn_point())
			game._mannequin = m
			game.add_child(m)
			_net_mannequin = m
			_mq_obs_sent = false
			m.finished.connect(func():
				if game._mannequin == m:
					game._mannequin = null)
		"puppeteer":
			if game._puppeteer and is_instance_valid(game._puppeteer):
				game._puppeteer.leave()
			var pp := PuppeteerMonster.new()
			pp.player = game.player
			pp.chamber = c
			pp.cycles = int(d.get("c", 2))
			pp.position = d.get("p", c.spawn_point())
			game._puppeteer = pp
			game.add_child(pp)
			_net_puppeteer = pp
			_pp_want = ""
			pp.warning_started.connect(func(): game._set_red(true))
			pp.warning_ended.connect(func(): game._set_red(false))
			pp.finished.connect(func():
				game._set_red(false)
				if game._puppeteer == pp:
					game._puppeteer = null)


func _monsters(delta: float) -> void:
	if Net.is_leader():
		_host_mannequin(delta)
		var pp = game._puppeteer
		if pp and is_instance_valid(pp) and not pp._gone and pp._state != _pp_sent:
			_pp_sent = pp._state
			Net.send("pp", {"s": _pp_sent})
		return
	# Клиент: манекен и кукольник ходят только по команде хоста.
	var m = _net_mannequin
	if m and is_instance_valid(m) and not m._gone:
		m._step_t = 0.0
		var obs: bool = not local_dead and not game._dead and m.observed()
		if obs != _mq_obs_sent:
			_mq_obs_sent = obs
			Net.send_to(Net.leader_id(), "mq_obs", {"o": obs})
	var pp = _net_puppeteer
	if pp and is_instance_valid(pp) and not pp._gone:
		pp._t = 0.0
		if _pp_want != "" and pp._state != _pp_want:
			pp._set_state(_pp_want)


## Хост ведёт Манекена: замирает, если на него смотрит хоть кто-то,
## и прыгает к ближайшему живому игроку.
func _host_mannequin(delta: float) -> void:
	var m = game._mannequin
	if not is_instance_valid(m) or m._gone:
		return
	var remote_obs := false
	for id in _mq_obs:
		if _mq_obs[id] and puppets.has(id) and puppets[id].alive:
			remote_obs = true
	var p: Player = game.player
	var local_ok: bool = not local_dead and not game._dead and not p.hidden
	var local_obs: bool = local_ok and m.observed()
	var best_id := -1
	var best_d := INF
	var best_pos := Vector3.ZERO
	if local_ok:
		best_id = Net.my_id
		best_d = Vector2(p.global_position.x - m.global_position.x, p.global_position.z - m.global_position.z).length()
		best_pos = p.global_position
	for id in puppets:
		var rp = puppets[id]
		if not is_instance_valid(rp) or not rp._have or not rp.alive or rp.hidden_in_wardrobe:
			continue
		if m.chamber and rp.room != m.chamber.index:
			continue
		var dd: float = Vector2(rp.global_position.x - m.global_position.x, rp.global_position.z - m.global_position.z).length()
		if dd < best_d:
			best_d = dd
			best_id = id
			best_pos = rp.global_position
	if best_id != Net.my_id:
		# Цель — напарник: свой прыжок манекена к хосту выключаем, прыгаем сами.
		m._step_t = 0.0
		if best_id >= 0 and not local_obs and not remote_obs:
			_mq_t += delta
			if _mq_t >= MannequinMonster.STEP_TIME:
				_mq_t = 0.0
				_mq_hop(m, best_pos)
		else:
			_mq_t = 0.0
	else:
		if remote_obs:
			m._step_t = 0.0
		_mq_t = 0.0
	if m.global_position.distance_to(_mq_sent) > 0.05:
		_mq_sent = m.global_position
		Net.send("mq", {"p": m.global_position})


func _mq_hop(m: MannequinMonster, target: Vector3) -> void:
	var to := target - m.global_position
	to.y = 0.0
	var d := to.length()
	if d < 0.01:
		return
	var step := minf(MannequinMonster.STEP, d - 0.4)
	if step <= 0.0:
		return
	var next := m.global_position + to / d * step
	if m.chamber:
		var gp := m.chamber.global_position
		next.x = clampf(next.x, m.chamber.x0 + gp.x + 0.5, m.chamber.x1 + gp.x - 0.5)
		next.z = clampf(next.z, m.chamber.z_back + gp.z + 0.5, m.chamber.z_front + gp.z - 0.5)
	m.global_position = m.walking_target(next)
	_mq_pose(m)


func _mq_pose(m: MannequinMonster) -> void:
	m.visual.set_frame(randi_range(1, maxi(m.visual.frame_count() - 1, 1)))
	m.visual.spike(0.6)
	Audio.play_3d("mon_mannequin_step", m.global_position + Vector3(0, 0.5, 0), m.get_parent(), 1.0, randf_range(0.85, 1.15), 25.0)


func _on_tenant(nid: String) -> void:
	var w = world.objs.get(nid)
	if not is_instance_valid(w) or not (w is Wardrobe):
		return
	if w.has_meta("tenant") and is_instance_valid(w.get_meta("tenant")):
		return
	var t := TenantMonster.new()
	t.wardrobe = w
	t.player = game.player
	w.add_child(t)


# ------------------------------------------------------------ боссы

## Победа над боссом общая: кто победил — победили все.
func _bosses() -> void:
	if Game.bosses_beaten.size() > _bosses_known:
		for i in range(_bosses_known, Game.bosses_beaten.size()):
			Net.send("boss", {"k": str(Game.bosses_beaten[i])})
		_bosses_known = Game.bosses_beaten.size()


## Бой начинается (возможно, повторно — из админ-панели): победу снова
## надо будет разделить на всех.
func prepare_boss(kind: String) -> void:
	Game.bosses_beaten.erase(kind)
	_bosses_known = Game.bosses_beaten.size()


func _on_boss(kind: String) -> void:
	if Game.bosses_beaten.has(kind):
		return
	if game._boss and is_instance_valid(game._boss):
		game._on_boss_won(kind)
	else:
		Game.bosses_beaten.append(kind)
	_bosses_known = Game.bosses_beaten.size()


# ------------------------------------------------------------ сообщения

func on_msg(from: int, t: String, d: Variant) -> void:
	if not is_instance_valid(game) or not game.is_inside_tree():
		return
	var dd: Dictionary = d if d is Dictionary else {}
	if t in ["obj", "take", "sum"] and not world.current_epoch(from, t, dd):
		return
	if t.begins_with("cs_"):
		cuts.on_msg(from, t, dd)
		return
	match t:
		"loaded":
			cuts.on_loaded(from, dd.get("seen", []))
		"adm":
			# Команды админ-панели принимаем только от лидера своей комнаты.
			if from == Net.leader_id():
				AdminAccess.run_remote(str(dd.get("c", "")), dd.get("v"), from)
		"catch":
			toast(tr("NET_CATCHUP_OTHER_FMT") % Net.nick_of(from))
		"obj":
			var snapshot: Dictionary = dd.get("s", {})
			if snapshot.has("me"):
				snapshot["peer"] = from
			world.apply(str(dd.get("n", "")),snapshot)
		"take":
			world.on_remote_take(str(dd.get("n", "")))
		"sum":
			if from == Net.leader_id() or Net.is_leader():
				world.on_remote_sum(int(dd.get("r", -1)), int(dd.get("h", 0)))
		"mon":
			if from == Net.leader_id():
				_on_monster(dd)
		"mq":
			if from == Net.leader_id():
				var m = _net_mannequin
				if m and is_instance_valid(m) and not m._gone:
					var p: Vector3 = dd.get("p", m.global_position)
					if m.global_position.distance_to(p) > 0.05:
						m.global_position = p
						_mq_pose(m)
		"mq_end":
			if from == Net.leader_id() and _net_mannequin and is_instance_valid(_net_mannequin):
				_net_mannequin.leave()
		"mq_obs":
			if Net.is_leader():
				_mq_obs[from] = bool(dd.get("o", false))
		"pp":
			if from == Net.leader_id():
				_pp_want = str(dd.get("s", ""))
		"pp_end":
			if from == Net.leader_id() and _net_puppeteer and is_instance_valid(_net_puppeteer):
				_net_puppeteer.leave()
		"tenant":
			if from == Net.leader_id():
				_on_tenant(str(dd.get("n", "")))
		"dead":
			_known_dead[from] = true
			if not _death_order.has(from):
				_death_order.append(from)
			_last_by[from] = str(dd.get("by", "draft"))
			toast(tr("NET_DIED_FMT") % Net.nick_of(from))
			if spectate_id == from:
				_pick_spectate(1)
			if Net.is_leader():
				_check_wipe()
		"wipe":
			if from == Net.leader_id():
				_apply_wipe()
		"revive":
			if from == Net.leader_id():
				_revive(int(dd.get("r", 0)))
		"bf":
			if game._boss and is_instance_valid(game._boss):
				game._boss.on_net(from, dd)
		"boss":
			_on_boss(str(dd.get("k", "")))
		"revive_one":
			_on_revive_one(int(dd.get("p", 0)), int(dd.get("r", 0)), from)
