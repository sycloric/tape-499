class_name AdminCmdPlayer
extends RefCounted
## Команды админ-панели: игрок, мир, предметы, забег.
## Регистрируются в AdminRegistry (ui_kit/admin/admin_registry.gd).
## Флаги читов (AdminState) читают игровые скрипты — см. hooks_player.patch.
## Полёт сквозь стены и масштаб времени ведёт узел _Driver в корне дерева:
## он переживает перезапуск сцены и сам находит нового игрока.

const SPEEDS := ["1", "2", "4"]
const TIME_SCALES := ["0.25", "0.5", "1", "2"]
const NOCLIP_SPEED := 5.0       ## м/с в полёте
const NOCLIP_FAST := 3.0        ## множитель с Shift
const DRIVER_NAME := "AdminPlayerDriver"

## Масштаб времени, выбранный в панели (действует только в забеге).
static var time_scale := 1.0


static func register_all() -> void:
	UIStyle.ensure_strings()
	_ensure_driver()
	_register_player()
	_register_world()
	_register_items()
	_register_run()


# ============================================================ регистрация

static func _register_player() -> void:
	AdminRegistry.register({
		"id": "player.god", "tab": "player", "kind": "toggle",
		"name": "ADM_GOD", "hint": "ADM_GOD_HINT",
		"run": func(on: bool): AdminState.god = on,
		"get": func(): return AdminState.god,
	})
	AdminRegistry.register({
		"id": "player.noclip", "tab": "player", "kind": "toggle",
		"name": "ADM_NOCLIP", "hint": "ADM_NOCLIP_HINT",
		"run": func(on: bool): set_noclip(on),
		"get": func(): return AdminState.noclip,
	})
	var speed_opts: Array = []
	for s in SPEEDS:
		speed_opts.append({"id": s, "name": s + "x"})
	AdminRegistry.register({
		"id": "player.speed", "tab": "player", "kind": "choice",
		"name": "ADM_SPEED", "hint": "ADM_SPEED_HINT", "options": speed_opts,
		"run": func(v: String): AdminState.speed_mult = clampf(float(v), 0.1, 10.0),
		"get": func(): return String.num(AdminState.speed_mult),
	})
	AdminRegistry.register({
		"id": "player.heal", "tab": "player", "kind": "button",
		"name": "ADM_HEAL", "hint": "ADM_HEAL_HINT",
		"run": func(): heal(),
	})
	AdminRegistry.register({
		"id": "player.stamina", "tab": "player", "kind": "toggle",
		"name": "ADM_STAMINA", "hint": "ADM_STAMINA_HINT",
		"run": func(on: bool): set_infinite_stamina(on),
		"get": func(): return AdminState.infinite_stamina,
	})
	AdminRegistry.register({
		"id": "player.battery", "tab": "player", "kind": "button",
		"name": "ADM_BATTERY", "hint": "ADM_BATTERY_HINT",
		"run": func(): refill_battery(),
	})
	AdminRegistry.register({
		"id": "player.infinite_battery", "tab": "player", "kind": "toggle",
		"name": "ADM_INF_BATTERY", "hint": "ADM_INF_BATTERY_HINT",
		"run": func(on: bool):
			AdminState.infinite_battery = on
			if on:
				refill_battery(),
		"get": func(): return AdminState.infinite_battery,
	})
	AdminRegistry.register({
		"id": "player.kill_self", "tab": "player", "kind": "button", "danger": true,
		"name": "ADM_KILL_SELF", "name_other": "ADM_KILL_PLAYER", "hint": "ADM_KILL_SELF_HINT",
		"run": func(): kill_self(),
	})


static func _register_world() -> void:
	AdminRegistry.register({
		"id": "world.goto_door", "tab": "world", "kind": "int",
		"name": "ADM_GOTO_DOOR", "hint": "ADM_GOTO_DOOR_HINT",
		"min": 0, "max": Game.TOTAL_DOORS - 1, "step": 1, "default": 0,
		"run": func(v: int): goto_door(v),
		"get": func(): return Game.room,
	})
	AdminRegistry.register({
		"id": "world.skip_door", "tab": "world", "kind": "button",
		"name": "ADM_SKIP_DOOR", "hint": "ADM_SKIP_DOOR_HINT",
		"run": func(): skip_door(),
	})
	AdminRegistry.register({
		"id": "world.next_zone", "tab": "world", "kind": "button",
		"name": "ADM_NEXT_ZONE", "hint": "ADM_NEXT_ZONE_HINT",
		"run": func(): next_zone(),
	})
	var zone_opts: Array = []
	for i in Game.ZONES.size():
		zone_opts.append({"id": str(i + 1), "name": "ADM_ZONE_%d" % (i + 1)})
	AdminRegistry.register({
		"id": "world.zone", "tab": "world", "kind": "choice",
		"name": "ADM_ZONE", "hint": "ADM_ZONE_HINT", "options": zone_opts,
		"run": func(v: String): goto_zone(int(v) - 1),
		"get": func(): return str(Game.zone_of(Game.room) + 1),
	})
	AdminRegistry.register({
		"id": "world.power", "tab": "world", "kind": "button",
		"name": "ADM_POWER", "hint": "ADM_POWER_HINT",
		"run": func(): power_room(),
	})
	AdminRegistry.register({
		"id": "world.unlock_all", "tab": "world", "kind": "button",
		"name": "ADM_UNLOCK_ALL", "hint": "ADM_UNLOCK_ALL_HINT",
		"run": func(): unlock_room(),
	})
	var ts_opts: Array = []
	for s in TIME_SCALES:
		ts_opts.append({"id": s, "name": s + "x"})
	AdminRegistry.register({
		"id": "world.time_scale", "tab": "world", "kind": "choice",
		"name": "ADM_TIME_SCALE", "hint": "ADM_TIME_SCALE_HINT", "options": ts_opts,
		"run": func(v: String): set_time_scale(float(v)),
		"get": func(): return String.num(time_scale),
	})
	AdminRegistry.register({
		"id": "world.save", "tab": "world", "kind": "button",
		"name": "ADM_SAVE", "hint": "ADM_SAVE_HINT",
		"run": func(): save_now(),
	})


static func _register_items() -> void:
	AdminRegistry.register({
		"id": "items.coins", "tab": "items", "kind": "int",
		"name": "ADM_COINS", "hint": "ADM_COINS_HINT",
		"min": -1000, "max": 10000, "step": 10, "default": 100,
		"run": func(v: int): add_coins(v),
	})
	var item_opts: Array = []
	for id in Game.ITEMS:
		item_opts.append({"id": id, "name": Game.ITEMS[id].get("name", id)})
	# Предохранитель — не предмет сумки, а метка на игроке (для щитка).
	item_opts.append({"id": "fuse", "name": "ADM_ITEM_FUSE"})
	AdminRegistry.register({
		"id": "items.give", "tab": "items", "kind": "choice",
		"name": "ADM_GIVE", "hint": "ADM_GIVE_HINT", "options": item_opts,
		"run": func(v: String): give_item(v),
	})
	AdminRegistry.register({
		"id": "items.fill_bag", "tab": "items", "kind": "button",
		"name": "ADM_FILL_BAG", "hint": "ADM_FILL_BAG_HINT",
		"run": func(): fill_bag(),
	})
	AdminRegistry.register({
		"id": "items.clear_bag", "tab": "items", "kind": "button", "danger": true,
		"name": "ADM_CLEAR_BAG", "hint": "ADM_CLEAR_BAG_HINT",
		"run": func(): clear_bag(),
	})


static func _register_run() -> void:
	AdminRegistry.register({
		"id": "run.restart", "tab": "run", "kind": "button", "danger": true,
		"name": "ADM_RESTART", "hint": "ADM_RESTART_HINT",
		"run": func(): restart_run(),
	})
	AdminRegistry.register({
		"id": "run.restart_checkpoint", "tab": "run", "kind": "button",
		"name": "ADM_RESTART_CP", "hint": "ADM_RESTART_CP_HINT",
		"run": func(): restart_checkpoint(),
	})
	AdminRegistry.register({
		"id": "run.finish", "tab": "run", "kind": "button", "danger": true,
		"name": "ADM_FINISH", "hint": "ADM_FINISH_HINT",
		"run": func(): finish_run(),
	})


# ============================================================ общее

## Сцена забега, если игрок жив и забег не окончен (иначе null).
static func _live_game() -> Node:
	var g := AdminRegistry.game()
	if g == null or g.get("_dead") == true or g.get("_finished") == true:
		return null
	return g


static func _toast(key: String, arg = null) -> void:
	var g := AdminRegistry.game()
	if g == null or g.get("hud") == null:
		return
	UIStyle.ensure_strings()
	var t := tr_key(key)
	if arg != null:
		t = t % arg
	g.hud.toast(t)


static func tr_key(key: String) -> String:
	return TranslationServer.translate(key)


## Закрывает всё, что мешает телепорту: катсцену, миниигры, окна, шкаф,
## монстров и арену босса.
static func _calm(g: Node) -> void:
	var p: Player = g.player
	if Net.active and is_instance_valid(Net.session):
		Net.session.cuts.cancel()
	var cs = g.get("_cutscene")
	if cs != null and is_instance_valid(cs):
		# Отцепляем продолжение катсцены (например, вход к боссу) и убираем её.
		for con in cs.finished.get_connections():
			cs.finished.disconnect(con["callable"])
		g.set("_cutscene", null)
		cs._finish()
		Audio.muffle(false)
	g._cancel_lockpick()
	if PuzzleOverlay.active and is_instance_valid(PuzzleOverlay.active):
		PuzzleOverlay.active.close(false)
	g.get_tree().call_group("ui_modal", "dismiss")
	if p.hidden:
		var w = g.get("_hiding_in")
		p.exit_hide(p.global_position)
		if w != null and is_instance_valid(w):
			w.occupied = false
		g.set("_hiding_in", null)
		g.set("_hide_busy", false)
		if g.ambience:
			g.ambience.set_hidden(false)
	for k in ["_mannequin", "_puppeteer", "_rage", "_monster"]:
		var m = g.get(k)
		if m != null and is_instance_valid(m):
			m.queue_free()
		g.set(k, null)
	g.set("_warning", false)
	g._set_red(false)
	g.hud.set_rage(0.0)
	var b = g.get("_boss")
	if b != null and is_instance_valid(b):
		g.set("_boss", null)
		b.queue_free()
	g.set("_rewinding", false)
	p.input_locked = Net.is_spectating()
	p.velocity = Vector3.ZERO


# ============================================================ игрок

static func heal() -> void:
	var g := _live_game()
	if g == null:
		return
	Game.set_health(Game.MAX_HEALTH)
	var p: Player = g.player
	p.stamina = p.max_stamina
	p.is_exhausted = false
	p.stamina_changed.emit(p.stamina, p.max_stamina, false)
	_toast("ADM_TOAST_HEALED")


static func set_infinite_stamina(on: bool) -> void:
	AdminState.infinite_stamina = on
	var g := _live_game()
	if on and g:
		var p: Player = g.player
		p.stamina = p.max_stamina
		p.is_exhausted = false
		p.stamina_changed.emit(p.stamina, p.max_stamina, false)


static func refill_battery() -> void:
	if AdminRegistry.game() == null:
		return
	Game.set_flashlight_charge(100.0)
	Game.flashlight_changed.emit()
	for i in Game.bag.size():
		if Game.bag[i] != null and Game.bag[i]["id"] == "nvg":
			Game.set_item_value(i, 100.0)


static func kill_self() -> void:
	var g := _live_game()
	if g == null:
		return
	# Бессмертие на миг выключаем, иначе kill() ничего не сделает.
	var was := AdminState.god
	AdminState.god = false
	g.kill("draft")
	AdminState.god = was


static func set_noclip(on: bool) -> void:
	AdminState.noclip = on
	var d := _ensure_driver()
	if d:
		d.sync_now()


# ============================================================ мир

## Переносит игрока в комнату r (перед дверью r). Уровень строится заново
## тем же генератором, что и при загрузке чекпоинта: комната r — стартовая.
static func goto_door(r: int) -> void:
	var g := _live_game()
	if g == null:
		return
	r = clampi(r, 0, Game.TOTAL_DOORS - 1)
	_calm(g)
	Game.room = r
	var old: LevelGenerator = g.gen
	if old and old.root and is_instance_valid(old.root):
		old.root.get_parent().remove_child(old.root)
		old.root.queue_free()
	Net.world_rebuild(true)
	var gen := LevelGenerator.new()
	g.gen = gen
	gen.start(g, r)
	var ahead: int = g.get_script().get_script_constant_map().get("AHEAD", 3)
	for c in gen.ensure(r + ahead):
		g._hook_chamber(c)
	g.set("current", null)
	g.set("_zone", -1)          # зона «впервые»: название без катсцены
	g.set("_doors_since", 0)
	g.set("_dark_time", 0.0)
	var start: Chamber = gen.chambers[0]
	var p: Player = g.player
	p.velocity = Vector3.ZERO
	p.global_position = Vector3(start.entry_x, 0.05, start.z_front - 2.0)
	p.set_look(0.0, 0.0)
	Net.world_rebuild(false)
	g._update_chamber(true)
	Game.flash_black(0.1, 0.4)


static func goto_zone(z: int) -> void:
	z = clampi(z, 0, Game.ZONES.size() - 1)
	goto_door(z * Game.DOORS_PER_ZONE)


static func next_zone() -> void:
	if _live_game() == null:
		return
	var z := Game.zone_of(Game.room) + 1
	if z >= Game.ZONES.size():
		goto_door(Game.TOTAL_DOORS - 1)
	else:
		goto_zone(z)


## Открывает настоящую дверь выхода и переносит игрока в следующую комнату.
## На арене босса — победа над боссом; в последней комнате — финал.
static func skip_door() -> void:
	var g := _live_game()
	if g == null:
		return
	var b = g.get("_boss")
	if b != null and is_instance_valid(b):
		if g.get("_cutscene") == null:
			b.win()
		return
	var c: Chamber = g.current
	if c == null:
		return
	if c.index >= Game.TOTAL_DOORS - 1 or c.kind == Chamber.Kind.EXIT:
		finish_run()
		return
	_calm(g)
	var door: Door = null
	for d in c.exit_doors:
		if is_instance_valid(d) and not d.fake:
			door = d
			break
	if door:
		_open_door(g, c, door)
	for nc in g.gen.ensure(c.index + 1):
		g._hook_chamber(nc)
	var next: Chamber = g.gen.get_chamber(c.index + 1)
	if next == null:
		return
	var p: Player = g.player
	p.velocity = Vector3.ZERO
	p.global_position = next.spawn_point()
	p.set_look(0.0, 0.0)
	g._update_chamber(false)


static func _open_door(g: Node, c: Chamber, d: Door) -> void:
	if d.gate and not d.gate.is_raised:
		if c.lever and not c.lever.used:
			c.lever.used = true
		d.gate.raise()
	if d.padlocked:
		d._drop_padlock()
	d.set_locked(false)
	d.open()


static func power_room() -> void:
	var g := _live_game()
	if g == null or g.current == null:
		return
	var c: Chamber = g.current
	var br: Breaker = c.breaker
	if br and is_instance_valid(br) and not br.is_on:
		if br.needs_fuse and not br.has_fuse:
			br.has_fuse = true
			if br._fuse_mesh:
				br._fuse_mesh.visible = true
			if br._label_fuse:
				br._label_fuse.visible = false
		br.interact(g.player)
		_toast("ADM_TOAST_POWER")
	elif not c.powered:
		# Комната без щитка, но тёмная: просто включаем свет.
		c.powered = true
		for l in c.lamps:
			if is_instance_valid(l):
				l.switch_on(0.2 + randf() * 0.3)
		_toast("ADM_TOAST_POWER")
	else:
		_toast("ADM_TOAST_ALREADY")


## Снимает замки, решётки и навесные замки с выходов комнаты и сундуков.
static func unlock_room() -> void:
	var g := _live_game()
	if g == null or g.current == null:
		return
	var c: Chamber = g.current
	for d in c.exit_doors:
		if not is_instance_valid(d) or d.fake:
			continue
		if d.gate and not d.gate.is_raised:
			if c.lever and not c.lever.used:
				c.lever.used = true
			d.gate.raise()
		if d.padlocked:
			d._drop_padlock()
		d.set_locked(false)
	if c.gate and not c.gate.is_raised:
		c.gate.raise()
	for n in c.find_children("*", "Node3D", true, false):
		if n is Chest and not n.opened and n.lock != Chest.Lock.NONE:
			n._unlock()
	_toast("ADM_TOAST_UNLOCKED")


static func set_time_scale(v: float) -> void:
	time_scale = clampf(v, 0.05, 4.0)
	var d := _ensure_driver()
	if d and AdminRegistry.game():
		d._applied = time_scale
		Engine.time_scale = time_scale


static func save_now() -> void:
	var g := _live_game()
	if g == null:
		return
	Game.checkpoint = Game._snapshot()
	Game.save_progress()
	g.hud.show_saved()


# ============================================================ предметы

static func add_coins(n: int) -> void:
	if _live_game() == null:
		return
	Game.add_money(n)
	_toast("ADM_TOAST_COINS", n)


static func give_item(id: String) -> void:
	var g := _live_game()
	if g == null:
		return
	if id == "fuse":
		g.player.set_meta("has_fuse", true)
		_toast("ADM_TOAST_GIVEN", tr_key("ADM_ITEM_FUSE"))
		return
	if Game.item_def(id).is_empty():
		return
	if Game.add_item(id):
		_toast("ADM_TOAST_GIVEN", tr_key(Game.ITEMS[id]["name"]))
	else:
		_toast("ADM_TOAST_BAG_FULL")


## Пополняет стопки до максимума и кладёт в пустые ячейки то, чего нет.
static func fill_bag() -> void:
	if _live_game() == null:
		return
	for i in Game.bag.size():
		var s = Game.bag[i]
		if s == null:
			continue
		var def := Game.item_def(s["id"])
		if not def.is_empty() and s["value"] < float(def["max"]):
			s["value"] = float(def["max"])
	var wanted := ["lockpick", "battery", "vitamins", "nvg", "key"]
	for id in wanted:
		if not Game.bag.has(null):
			break
		if Game.has_item(id) or Game.item_def(id).is_empty():
			continue
		var def := Game.item_def(id)
		Game.add_item(id, float(def["max"]))
	# Свободно ещё что-то — докладываем запасные батарейки и витамины.
	var spare := ["battery", "vitamins", "lockpick"]
	var k := 0
	while Game.bag.has(null) and k < 10:
		var id: String = spare[k % spare.size()]
		var i := Game.bag.find(null)
		Game.bag[i] = {"id": id, "value": float(Game.item_def(id)["max"])}
		k += 1
	Game.inventory_changed.emit()
	_toast("ADM_TOAST_FILLED")


static func clear_bag() -> void:
	var g := _live_game()
	if g == null:
		return
	g._set_nvg(false)
	Game._clear_bag()
	Game.inventory_changed.emit()


# ============================================================ забег

## Новый забег с двери 000 прямо из игры, без меню. Состояние сбрасывается
## как в Game.new_game(), сцена игры перезагружается под экраном перемотки.
## Одиночная игра; онлайн-версия может вызывать эту функцию у хоста.
static func restart_run() -> void:
	if Net.active:
		Net.restart_run()  # онлайн: лидер перезапускает забег всей комнаты
		return
	var g := AdminRegistry.game()
	if g == null:
		return
	# Смена сцены уже идёт (затемнение, перемотка) — дожидаемся её конца.
	if not await _wait_scene_change():
		return
	g = AdminRegistry.game()
	if g == null:
		return
	if g.get("_dead") != true:
		_calm(g)
	Game._reset_run()
	randomize()
	Game.run_seed = randi()
	Game.checkpoint = Game._snapshot()
	Game.save_progress()
	Game.change_scene(Game.GAME, 0.25, 0.5)


## Как после загрузки: с последней точки сохранения (начало зоны).
## Если точки нет (после смерти она стирается) — новый забег.
static func restart_checkpoint() -> void:
	if Net.active:
		Net.restart_run(true)  # онлайн: вся комната с сохранения
		return
	var g := AdminRegistry.game()
	if g == null:
		return
	if not await _wait_scene_change():
		return
	g = AdminRegistry.game()
	if g == null:
		return
	if Game.checkpoint.is_empty():
		restart_run()
		return
	if g.get("_dead") != true:
		_calm(g)
	Game._restore(Game.checkpoint)
	Game.change_scene(Game.GAME, 0.25, 0.5)


## Ждёт конца текущей смены сцены (Game.change_scene). false — не дождались.
static func _wait_scene_change() -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	var t := 0
	while Game.get("_busy") == true:
		await tree.process_frame
		t += 1
		if t > 1200:
			return false
	return true


## Сразу к финалу (экран концовки), как будто прошёл последнюю дверь.
static func finish_run() -> void:
	var g := _live_game()
	if g == null:
		return
	_calm(g)
	g._on_exit_entered(g.player)


# ============================================================ узел-помощник

static var _driver: _Driver

static func _ensure_driver() -> _Driver:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	if _driver == null or not is_instance_valid(_driver) or _driver.is_queued_for_deletion():
		_driver = _Driver.new()
		_driver.name = DRIVER_NAME
		tree.root.add_child.call_deferred(_driver)
	return _driver


## Полёт сквозь стены и масштаб времени. Живёт в корне дерева.
class _Driver:
	extends Node

	var _body: WeakRef = weakref(null)   ## игрок, у которого выключена физика
	var _applied := 1.0                  ## масштаб времени, который мы поставили

	func _physics_process(delta: float) -> void:
		var g := AdminRegistry.game()
		# Масштаб времени — только в забеге; в меню всегда 1.
		var want: float = AdminCmdPlayer.time_scale if g else 1.0
		if not is_equal_approx(_applied, want):
			_applied = want
			Engine.time_scale = want
		sync_now()
		var p := _flying()
		if p == null:
			return
		_fly(p, delta)

	## Включает/выключает полёт у текущего игрока.
	func sync_now() -> void:
		var g := AdminRegistry.game()
		var p: Player = g.player if g else null
		var had: Player = _body.get_ref()
		if had and had != p:
			_restore(had, false)
			had = null
		var want: bool = AdminState.noclip and p != null and not p.hidden and g.get("_dead") != true
		if want:
			if had == null:
				_body = weakref(p)
			p.set_physics_process(false)
			p.collision.disabled = true
			p.velocity = Vector3.ZERO
		elif had:
			_restore(had, not had.hidden)

	func _flying() -> Player:
		var p: Player = _body.get_ref()
		return p if p and AdminState.noclip else null

	func _fly(p: Player, delta: float) -> void:
		if get_tree().paused or p.input_locked or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			return
		var v := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		var basis := p.camera.global_basis
		var dir := basis.x * v.x + basis.z * v.y
		if Input.is_key_pressed(KEY_SPACE) or Input.is_action_pressed("jump"):
			dir.y += 1.0
		if Input.is_key_pressed(KEY_CTRL) or Input.is_action_pressed("crouch"):
			dir.y -= 1.0
		if dir.length() > 1.0:
			dir = dir.normalized()
		var speed := AdminCmdPlayer.NOCLIP_SPEED * AdminState.speed_mult
		if Input.is_action_pressed("sprint") or Input.is_key_pressed(KEY_SHIFT):
			speed *= AdminCmdPlayer.NOCLIP_FAST
		p.global_position += dir * speed * delta

	## Возвращает игроку физику; drop — поставить на пол текущей комнаты.
	func _restore(p: Player, drop: bool) -> void:
		_body = weakref(null)
		if not is_instance_valid(p):
			return
		if not p.hidden:
			p.collision.disabled = false
		p.set_physics_process(true)
		p.velocity = Vector3.ZERO
		if drop:
			p.global_position = _floor_spot(p)

	## Безопасная точка на полу: под игроком в его комнате или вход в комнату.
	func _floor_spot(p: Player) -> Vector3:
		var g := AdminRegistry.game()
		var pos := p.global_position
		if g == null:
			return pos
		var space := p.get_world_3d().direct_space_state
		var b = g.get("_boss")
		if b != null and is_instance_valid(b):
			var hit = _ray_floor(space, p, pos + Vector3(0, 0.5, 0), 60.0)
			if hit != null and _fits(space, p, hit):
				return hit
			return (b as BossArena).spawn_transform().origin
		var c: Chamber = null
		for ch in g.gen.chambers:
			if is_instance_valid(ch) and ch.contains_z(pos.z):
				c = ch
				break
		if c == null:
			c = g.current
		if c == null:
			return pos
		var x := clampf(pos.x, c.x0 + 0.5, c.x1 - 0.5)
		var z := clampf(pos.z, c.z_back + 0.5, c.z_front - 0.5)
		var hit2 = _ray_floor(space, p, Vector3(x, LevelGenerator.H - 0.3, z), 4.0)
		if hit2 != null and _fits(space, p, hit2):
			return hit2
		return c.spawn_point()

	func _ray_floor(space: PhysicsDirectSpaceState3D, p: Player, from: Vector3, depth: float):
		var q := PhysicsRayQueryParameters3D.create(from, from - Vector3(0, depth, 0), p.collision_mask, [p.get_rid()])
		var r := space.intersect_ray(q)
		if r.is_empty() or (r["normal"] as Vector3).y < 0.7:
			return null
		return (r["position"] as Vector3) + Vector3(0, 0.05, 0)

	## Влезает ли капсула игрока в эту точку (не застрянет в колонне).
	func _fits(space: PhysicsDirectSpaceState3D, p: Player, foot: Vector3) -> bool:
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = p.collision.shape
		q.transform = Transform3D(Basis(), foot + p.collision.position)
		q.collision_mask = p.collision_mask
		q.exclude = [p.get_rid()]
		return space.intersect_shape(q, 1).is_empty()
