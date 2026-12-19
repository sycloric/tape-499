extends Node3D
## Игровая сцена: комнаты строятся по ходу (500 дверей), игрок, хотбар и
## предметы, шкафы, отмычки, монстры, смерть и финал. Каждые 100 дверей —
## новая зона, монстры приходят чаще.

const PLAYER := preload("res://scenes/player.tscn")
const AHEAD := 3          ## Сколько комнат строить впереди.
const BEHIND := 2         ## Сколько комнат держать позади.
const NVG_DRAIN := 1.1    ## Процентов заряда ПНВ в секунду.

var player: Player
var hud: GameHud
var hand: HandItem
var vhs: VhsLayer
var pause_menu: PauseMenu
var nvg_layer: NvgLayer
var gen: LevelGenerator
var current: Chamber
var env: Environment
var _ray: RayCast3D
var _target: Node
var _stress := 0.0
var _rewinding := false
var _finished := false
var _dead := false
var _event_timer := 20.0
var _dark_time := 0.0
var _zone := -1

# ---- предметы и шкафы
var _hiding_in: Wardrobe
var _hide_busy := false
var _lockpick: LockpickGame
var _nvg_on := false
var _nvg_light: OmniLight3D

# ---- монстры
var _doors_since := 0
var _next_monster := 7
var _monster: Node3D
var _monster_kind := ""
var _warning := false
var _rage: RageMonster
var _monsters_seen := {}
var _mannequin: MannequinMonster
var _puppeteer: PuppeteerMonster
var _red_lamps := {}

# ---- боссы и катсцены
const BOSS_ROOMS := {245: "concierge", 498: "rift"}
var _boss: BossArena
var _cutscene: CutscenePlayer
## Фон зон и случайные далёкие звуки (scripts/audio/ambience_director.gd).
var ambience: AmbienceDirector


func _ready() -> void:
	add_to_group("game")
	var we := WorldEnv.make()
	env = we.environment
	add_child(we)
	gen = LevelGenerator.new()
	gen.start(self, Game.room)
	for c in gen.ensure(Game.room + AHEAD):
		_hook_chamber(c)

	player = PLAYER.instantiate()
	add_child(player)
	var start := gen.chambers[0]
	player.global_position = Vector3(start.entry_x, 0.05, start.z_front - 2.0)
	player.set_look(0.0, 0.0)

	_ray = RayCast3D.new()
	_ray.target_position = Vector3(0, 0, -2.3)
	_ray.collision_mask = 1 | 2
	_ray.collide_with_areas = false
	player.get_node("Head/Camera3D").add_child(_ray)
	_ray.add_exception(player)
	_nvg_light = OmniLight3D.new()
	_nvg_light.light_color = Color(0.85, 1.0, 0.85)
	_nvg_light.light_energy = 0.0
	_nvg_light.omni_range = 15.0
	_nvg_light.omni_attenuation = 0.8
	_nvg_light.shadow_enabled = false
	_nvg_light.light_specular = 0.0
	player.get_node("Head/Camera3D").add_child(_nvg_light)

	hud = GameHud.new()
	add_child(hud)
	hud.bind_player(player)
	hand = HandItem.new()
	hand.flashlight = player.get_node_or_null("Head/Camera3D/Flashlight")
	hand.player = player
	player.get_node("Head/Camera3D").add_child(hand)
	hud.hotbar.selected_changed.connect(func(_i): _refresh_hand())
	Game.inventory_changed.connect(_refresh_hand)
	_refresh_hand.call_deferred()
	nvg_layer = NvgLayer.new()
	add_child(nvg_layer)
	vhs = VhsLayer.new()
	add_child(vhs)
	pause_menu = PauseMenu.new()
	add_child(pause_menu)

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	# Старые петли меню гасим: дальше фон ведёт AmbienceDirector.
	Audio.stop_ambience("", 2.0)
	ambience = AmbienceDirector.new()
	add_child(ambience)
	ambience.bind(player)
	_next_monster = _roll_interval()
	_update_chamber(true)
	if Game.room == 0:
		hud.show_controls_hint()
	# Онлайн: вступление начинает лидер, когда загрузились все (NetCutscene).
	if Game.room == 0 and not Net.active and not Game.cutscenes_seen.has("intro"):
		play_cutscene("intro")
	# Онлайн: сеть подключается к сцене (scripts/net/net_session.gd).
	Net.attach_game(self)


func _hook_chamber(c: Chamber) -> void:
	c.objective_changed.connect(func(k: String): if c == current: hud.set_objective(k))
	c.wrong_door.connect(_on_wrong_door)
	# Фальшивые двери: заметные аномалии (за ними ждёт Подменыш).
	for d in c.exit_doors:
		if d.fake:
			FakeDoorAnomaly.attach(d)
	if gen.exit_trigger and not gen.exit_trigger.body_entered.is_connected(_on_exit_entered):
		gen.exit_trigger.body_entered.connect(_on_exit_entered)


func _process(delta: float) -> void:
	if _finished or _dead:
		return
	Game.total_time += delta
	if _cutscene:
		return
	_update_interaction()
	_update_items(delta)
	if _boss:
		_update_stress(delta)
		return
	_update_chamber(false)
	# Щиток включил свет (или свет погас) — фон меняется вместе с ним.
	if current and ambience.powered != current.powered:
		ambience.set_power(current.powered, false)
	_update_stress(delta)
	_update_events(delta)
	_update_monsters(delta)


# ------------------------------------------------------------ комнаты

func _update_chamber(force: bool) -> void:
	if player.hidden or _boss:
		return
	var z := player.global_position.z
	var found: Chamber = null
	for c in gen.chambers:
		if c.contains_z(z):
			found = c
			break
	if found == null or (found == current and not force):
		return
	var prev := current
	current = found
	current.on_enter()
	if prev == null or current.index > prev.index:
		_on_new_room(current.index, prev)
	# Дверь за спиной захлопывается — назад дороги нет.
	if prev and prev.index < current.index and current.entry_door and current.entry_door.is_open:
		var door_ref: WeakRef = weakref(current.entry_door)
		var prev_index := prev.index
		get_tree().create_timer(1.2).timeout.connect(func():
			if Net.active:
				return  # в онлайне дверь закрывает NetSession, когда прошли все
			var door: Door = door_ref.get_ref()
			if door and current and current.index > prev_index and player.global_position.z < door.global_position.z - 1.2:
				door.close()
				door.set_locked(true)
		)
	# Видны только соседние комнаты: меньше света и геометрии на кадр.
	for c in gen.chambers:
		c.visible = c.index >= current.index - 1 and c.index <= current.index + 2
	ambience.set_room(current)
	_update_music()


func _on_new_room(r: int, prev: Chamber) -> void:
	if Game.enter_room(r):
		hud.show_saved()
	hud.show_door(r)
	var zone := Game.zone_of(r)
	if zone != _zone:
		var first := _zone < 0
		_zone = zone
		var look := WorldMaterials.palette(zone)
		if first:
			env.volumetric_fog_albedo = look["fog"]
		else:
			create_tween().tween_property(env, "volumetric_fog_albedo", look["fog"], 3.0)
		hud.show_title(tr("ZONE_FMT") % (zone + 1), tr(Game.ZONES[zone]["name"]))
		if not first:
			Sfx.ui("zone_title")
		_apply_zone_sound(zone)
		if not first and Net.wants_cutscene("zone_%d" % zone):
			play_cutscene("zone", "zone_%d" % zone)
	# Строим комнаты впереди и убираем старые позади.
	for c in gen.ensure(r + AHEAD):
		_hook_chamber(c)
	gen.prune(r - BEHIND)
	if BOSS_ROOMS.has(r) and not Game.bosses_beaten.has(BOSS_ROOMS[r]):
		start_boss(BOSS_ROOMS[r])
		return
	if prev != null and Net.is_authority():
		_monster_tick()
		_maybe_tenant(current)


func _update_music() -> void:
	if current == null:
		return
	if current.kind == Chamber.Kind.SHOP:
		Audio.music("shop", 2.0)
	elif not current.powered:
		Audio.music("dark_2" if _zone >= 3 else "dark", 2.5)
	else:
		Audio.music(_zone_track(), 2.5)


## Своя звуковая атмосфера у каждой зоны: фон, эхо помещения и шаги.
const ZONE_AMBIENCE := ["zone_offices", "zone_storage", "zone_hotel", "zone_ward", "zone_deep"]
const ZONE_REVERB := [0.5, 0.85, 0.45, 0.62, 0.95]
const ZONE_AMB_DB := [-17.0, -13.0, -15.0, -14.0, -12.0]

func _apply_zone_sound(zone: int) -> void:
	# Фон, эхо комнат и шаги по покрытию теперь ведут AmbienceDirector и Sfx
	# (scripts/audio/). Старые фоны ZONE_AMBIENCE звучат там тихим вторым слоем.
	ambience.set_zone(zone)


## Музыка зоны: твои треки и треки из ElevenLabs чередуются.
func _zone_track() -> String:
	match _zone:
		0: return "explore"
		1: return "explore_2"
		2: return "danger"
		3: return "danger_2"
		_: return "danger"


# ------------------------------------------------------------ взаимодействие

func _find_interactable(n: Object) -> Node:
	var node := n as Node
	while node:
		if node.has_meta("interact_owner"):
			return node.get_meta("interact_owner")
		if node.has_method("interact") and node.has_method("get_prompt"):
			return node
		node = node.get_parent()
	return null


func _update_interaction() -> void:
	if _hide_busy or pause_menu.is_open() or _rewinding or _lockpick or PuzzleOverlay.active or not get_tree().get_nodes_in_group("ui_modal").is_empty():
		hud.set_prompt("")
		return
	if player.hidden:
		hud.set_prompt(tr("ACT_LEAVE_WARDROBE"))
		_target = null
		return
	_target = null
	if _ray.is_colliding():
		var t := _find_interactable(_ray.get_collider())
		if t and t.can_interact():
			_target = t
	hud.set_prompt(_target.get_prompt() if _target else "")


func _unhandled_input(event: InputEvent) -> void:
	if _hide_busy or _finished or _rewinding or _dead or _lockpick or PuzzleOverlay.active:
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		if event is InputEventMouseButton and event.pressed and not get_tree().paused:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	if event.is_action_pressed("interact"):
		if player.hidden:
			_leave_wardrobe()
		elif _target and is_instance_valid(_target):
			if not Net.blocks_interact(_target):
				_target.interact(player)
		elif event is InputEventMouseButton:
			# ЛКМ без цели под прицелом применяет выбранный предмет.
			_use_selected()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("toggle_vhs"):
		Settings.set_value("vhs", not bool(Settings.get_value("vhs")))
	elif event.is_action_pressed("inventory") and not player.hidden:
		# Инвентарь (ui_kit/screens/inventory_screen.gd), Tab.
		var inv := InventoryScreen.open(get_tree(), hud.hotbar.selected)
		inv.slot_selected.connect(hud.hotbar.select_slot)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP: hud.hotbar.select_next(-1)
			MOUSE_BUTTON_WHEEL_DOWN: hud.hotbar.select_next(1)
			MOUSE_BUTTON_LEFT: _use_selected()
	elif event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.physical_keycode
		if k >= KEY_1 and k <= KEY_6:
			hud.hotbar.select_slot(k - KEY_1)


# ------------------------------------------------------------ предметы

func _use_selected() -> void:
	if player.hidden:
		return
	var slot := hud.hotbar.selected
	if slot == 0:
		var fl := player.get_node_or_null("Head/Camera3D/Flashlight")
		if fl:
			fl.toggle()
		return
	var item = Game.bag[slot - 1]
	if item == null:
		return
	match item["id"]:
		"battery":
			if Game.flashlight_charge < 95.0:
				Game.set_flashlight_charge(100.0)
				Game.spend("battery")
				Sfx.play("items/battery_insert")
				hud.toast(tr("TOAST_FLASHLIGHT_CHARGED"))
			elif Game.has_item("nvg") and Game.bag[Game.find_item("nvg")]["value"] < 95.0:
				Game.set_item_value(Game.find_item("nvg"), 100.0)
				Game.spend("battery")
				Sfx.play("items/battery_insert")
				hud.toast(tr("TOAST_NVG_CHARGED"))
			else:
				hud.toast(tr("TOAST_FULL"))
		"vitamins":
			Game.set_health(Game.health + 35.0)
			player.apply_boost(10.0)
			Game.spend("vitamins")
			Sfx.play("items/pills_open")
			get_tree().create_timer(0.45).timeout.connect(func(): Sfx.play("items/pills_swallow"))
			hud.toast(tr("TOAST_VITAMINS"))
		"nvg":
			_set_nvg(not _nvg_on)
		"lockpick", "key":
			hud.toast(tr("TOAST_USE_ON_LOCK"))


func _set_nvg(on: bool) -> void:
	if on:
		var i := Game.find_item("nvg")
		if i < 0 or Game.bag[i]["value"] <= 0.0:
			hud.toast(tr("TOAST_NVG_DEAD"))
			return
		Sfx.play("items/nvg_on")
		Sfx.loop_2d("nvg", "items/nvg_loop", 0.0, 1.0)
	elif _nvg_on:
		Sfx.play("items/nvg_off")
		Sfx.stop_loop_2d("nvg", 0.4)
	_nvg_on = on
	nvg_layer.on = on


func _update_items(delta: float) -> void:
	_nvg_light.light_energy = move_toward(_nvg_light.light_energy, 1.1 if _nvg_on else 0.0, delta * 4.0)
	_nvg_light.visible = _nvg_light.light_energy > 0.01
	if _nvg_on:
		var i := Game.find_item("nvg")
		if i < 0:
			_set_nvg(false)
			return
		var v: float = Game.bag[i]["value"] - NVG_DRAIN * delta
		if AdminState.infinite_battery:  # админ-панель: ПНВ не разряжается
			v = Game.bag[i]["value"]
		if int(v) != int(Game.bag[i]["value"]):
			Game.set_item_value(i, maxf(v, 0.0))
		else:
			Game.bag[i]["value"] = v
		if v <= 0.0:
			Game.set_item_value(i, 0.0)
			_set_nvg(false)
			hud.toast(tr("TOAST_NVG_DEAD"))


## Миниигра с отмычкой. callback(ok) вызывается по окончании.
func start_lockpick(callback: Callable) -> void:
	if _lockpick or not Game.has_item("lockpick"):
		return
	_lockpick = LockpickGame.new()
	player.input_locked = true
	add_child(_lockpick)
	_lockpick.finished.connect(func(ok: bool, attempted: bool):
		_lockpick = null
		if not _dead:
			player.input_locked = false
		if attempted:
			Game.spend("lockpick")
			var i := Game.find_item("lockpick")
			if i < 0:
				hud.toast(tr("TOAST_PICK_GONE"))
		callback.call(ok))


func _cancel_lockpick() -> void:
	if _lockpick:
		_lockpick.queue_free()
		_lockpick = null
		player.input_locked = false


func hide_in(w: Wardrobe) -> void:
	if _hide_busy or player.hidden or w.taken_by_remote:
		return
	# В этом шкафу кто-то живёт.
	if w.has_meta("tenant") and is_instance_valid(w.get_meta("tenant")) and not has_meta("admin_freeze"):  # админ-панель: заморозка
		(w.get_meta("tenant") as TenantMonster).burst()
		player.input_locked = true
		player.pull_view(w.global_position + Vector3(0, 1.6, 0), 30.0, 1.0)
		get_tree().create_timer(0.25).timeout.connect(func(): kill("tenant"))
		return
	_hide_busy = true
	w.occupied = true
	_hiding_in = w
	_move_into_cover(w, true)


func _leave_wardrobe() -> void:
	if _hide_busy or not is_instance_valid(_hiding_in):
		return
	_hide_busy = true
	_move_into_cover(_hiding_in, false)


## Плавная траектория камеры. Момент укрытия остаётся прежним для сетевой игры.
var _cover_tween: Tween
var _cover_local: Transform3D

func _move_into_cover(w: Wardrobe, entering: bool) -> void:
	var cam := player.camera
	var start := cam.global_transform
	_cover_local = cam.transform
	cam.top_level = true
	cam.global_transform = start
	player.input_locked = true
	var calm := Settings.calm()
	var duration := 0.66 if entering else 0.54
	var commit := 0.22 if entering else 0.18
	var target := w.hide_transform()
	if not entering:
		target = Transform3D(player.head.global_basis, w.exit_position() + Vector3.UP * (player.stand_height-player.eye_from_top))
	var via := w.to_global(Vector3(0, 1.51 if calm else 1.35, 0.86))
	w.open_for(0.56 if entering else 0.47, "items/wardrobe_enter" if entering else "items/wardrobe_exit")
	_cover_tween = create_tween().set_parallel()
	_cover_tween.tween_callback(func():
		if entering:
			player.enter_hide(w.hide_transform())
		else:
			player.exit_hide(w.exit_position())
			w.occupied = false
			_hiding_in = null
			if current:
				ambience.set_room(current)
		ambience.set_hidden(entering)
	).set_delay(commit)
	_cover_tween.tween_method(func(t: float):
		var k := smoothstep(0.0 if entering else 0.23, 1.0, t)
		var pos := start.origin.bezier_interpolate(start.origin, via, target.origin, k)
		var turn := smoothstep(0.12, 0.95, t)
		var rot := start.basis.orthonormalized().slerp(target.basis.orthonormalized(), turn)
		if not calm:
			rot *= Basis(Vector3.BACK, sin(t * PI * 2.0) * 0.048)
		cam.global_transform = Transform3D(rot, pos)
	, 0.0, 1.0, duration)
	_cover_tween.chain().tween_callback(_end_cover_move)


## Если двое начали прятаться в один и тот же кадр, приоритет у меньшего ID.
func yield_cover(w: Wardrobe) -> void:
	if w != _hiding_in or not w.occupied:
		return
	if _hide_busy:
		_cover_tween.kill()
		_end_cover_move()
	if player.hidden:
		player.exit_hide(w.exit_position())
		ambience.set_hidden(false)
	w.occupied = false
	_hiding_in = null


func _end_cover_move() -> void:
	player.camera.top_level = false
	player.camera.transform = _cover_local
	_hide_busy = false
	player.input_locked = false


# ------------------------------------------------------------ напряжение и события

func _update_stress(delta: float) -> void:
	var target := 0.0
	if player.is_exhausted:
		target = 0.85
	elif player.is_sprinting:
		target = 0.25
	if current and not current.powered:
		_dark_time += delta
		target = maxf(target, clampf(_dark_time / 60.0, 0.1, 0.45))
	else:
		_dark_time = 0.0
	if _warning or (_monster and is_instance_valid(_monster)):
		target = maxf(target, 0.55)
	if _rage:
		target = maxf(target, _rage.intensity)
	if _puppeteer and _puppeteer.trembling:
		target = maxf(target, 0.7)
	if _mannequin and not _mannequin.observed():
		target = maxf(target, 0.45)
	_stress = lerpf(_stress, target, 1.0 - exp(-2.5 * delta))
	vhs.stress = _stress


## Случайные события: далёкий хлопок двери, скрип, мигание ламп.
func _update_events(delta: float) -> void:
	_event_timer -= delta
	if _event_timer > 0.0 or _warning or _monster or _puppeteer or _mannequin:
		return
	_event_timer = randf_range(18.0, 45.0) / (1.0 + _zone * 0.15)
	var r := randf()
	var dir := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
	var where := player.global_position + dir * randf_range(9.0, 16.0) + Vector3(0, 1.5, 0)
	if r < 0.35:
		Audio.play_3d("el_door_slam_distant", where, self, -4.0, randf_range(0.85, 1.05), 45.0)
	elif r < 0.6:
		Sfx.play_at("oneshots/floor_creak", where, self)
	elif r < 0.8 and current and current.powered and not current.lamps.is_empty():
		for i in mini(3, current.lamps.size()):
			var lamp: Node3D = current.lamps.pick_random()
			lamp.flicker_burst(randf_range(0.8, 2.5))
			if i == 0:
				Sfx.play_at("oneshots/light_buzz", lamp.global_position, self)
	else:
		Sfx.play_at("oneshots/pipe_knock", where, self)


# ------------------------------------------------------------ монстры

func _roll_interval() -> int:
	var z: Dictionary = Game.ZONES[Game.zone_of(Game.room)]
	var v: Vector2i = z["monster_every"]
	return randi_range(v.x, v.y)


## Вызывается при входе в новую комнату: пора ли монстру?
func _monster_tick() -> void:
	if AdminState.no_monsters:  # админ-панель: монстры выключены
		return
	if current.index < 6 or current.is_safe():
		return
	_doors_since += 1
	# Монстр приходит только туда, где есть где спрятаться.
	if current.wardrobes.filter(func(w): return is_instance_valid(w)).is_empty():
		return
	if _doors_since < _next_monster or _busy_monster():
		return
	_doors_since = 0
	_next_monster = _roll_interval()
	var weights := {"draft": 0.45, "echo": 0.1, "rage": 0.25, "mannequin": 0.2}
	if current.index >= 40:
		weights = {"draft": 0.32, "echo": 0.18, "rage": 0.2, "mannequin": 0.15, "puppeteer": 0.15}
	if _zone >= 1:
		weights = {"draft": 0.26, "echo": 0.22, "rage": 0.18, "mannequin": 0.17, "puppeteer": 0.17}
	if _zone >= 3:
		weights = {"draft": 0.22, "echo": 0.24, "rage": 0.18, "mannequin": 0.18, "puppeteer": 0.18}
	# Только что был такой же — уменьшаем шанс повтора.
	if weights.has(_monster_kind):
		weights[_monster_kind] *= 0.4
	var total := 0.0
	for k in weights:
		total += weights[k]
	var roll := randf() * total
	var kind := "draft"
	for k in weights:
		roll -= weights[k]
		if roll <= 0.0:
			kind = k
			break
	var delay := randf_range(1.5, 4.5)
	get_tree().create_timer(delay, false).timeout.connect(func():
		if AdminState.no_monsters or not Net.is_authority() or current == null or _cutscene:
			return
		# За время предупреждения игрок мог уже перейти в другую комнату.
		var threat := kind
		if kind in ["draft","echo"] and _shelters(current) < _team_size():
			threat = "rage"
		spawn_monster(threat))


func _shelters(c: Chamber) -> int:
	var count := 0
	for w in c.wardrobes:
		if is_instance_valid(w) and (not w.has_meta("tenant") or not is_instance_valid(w.get_meta("tenant"))):
			count += 1
	return count


func _team_size() -> int:
	if not Net.active or not is_instance_valid(Net.session):
		return 1
	return maxi(1,Net.session._alive_ids().size() + (0 if Net.session.local_dead else 1))


func _busy_monster() -> bool:
	return _warning or _monster != null or _rage != null or _mannequin != null or _puppeteer != null or _boss != null


func spawn_monster(kind: String) -> void:
	if _dead or _finished or current == null or current.is_safe() or _busy_monster():
		return
	_monster_kind = kind
	_monsters_seen[kind] = int(_monsters_seen.get(kind, 0)) + 1
	match kind:
		"rage":
			_spawn_rage()
		"draft":
			_warn_draft()
		"echo":
			_warn_echo()
		"mannequin":
			_spawn_mannequin()
		"puppeteer":
			_spawn_puppeteer()
	Net.monster_spawned(kind)


## Комнаты, через которые летит монстр: две позади, текущая и одна впереди.
func _flyer_rooms() -> Array[Chamber]:
	var rooms: Array[Chamber] = []
	for c in gen.chambers:
		if c.index >= current.index - BEHIND and c.index <= current.index + 1:
			rooms.append(c)
	rooms.sort_custom(func(a: Chamber, b: Chamber): return a.index < b.index)
	return rooms


## Все двери на пути монстра: входные и настоящие выходы комнат.
func _flyer_doors(rooms: Array[Chamber]) -> Array[Door]:
	var out: Array[Door] = []
	for c in rooms:
		if c.entry_door and not out.has(c.entry_door):
			out.append(c.entry_door)
		for d in c.exit_doors:
			if not d.fake and not out.has(d):
				out.append(d)
	return out


func _flyer_path(rooms: Array[Chamber]) -> Array[Vector3]:
	var pts: Array[Vector3] = []
	for i in rooms.size():
		var p := rooms[i].path_points()
		if i == 0:
			p.remove_at(0)
		pts.append_array(p)
	return pts


func _warn_draft() -> void:
	_warning = true
	_cancel_lockpick()
	Audio.play_2d("el_draft_far", 0.0, 1.0, &"Scare")
	ambience.hold(14.0)
	Sfx.duck(-8.0, 6.0, 0.8, 3.0)
	# Никаких надписей: свет жёстко мигает 5 секунд, и слышно, как он летит.
	for c in gen.chambers:
		if absi(c.index - current.index) <= 1:
			for l in c.lamps:
				l.hard_flicker(5.0)
	var rooms := _flyer_rooms()
	var f := FlyerMonster.new()
	f.id = "draft"
	f.path = _flyer_path(rooms)
	f.speed = 17.0
	f.lead_in = 48.0
	f.lead_speed = 10.0
	f.near_distance = 70.0
	f.legs = [1]
	f.doors = _flyer_doors(rooms)
	_launch(f)
	get_tree().create_timer(4.8).timeout.connect(func(): _warning = false)


func _warn_echo() -> void:
	_warning = true
	_cancel_lockpick()
	# Эхо без мигания: издалека один звук, вблизи другой.
	Audio.play_2d("el_echo_far", -1.0, 1.0, &"Scare")
	ambience.hold(14.0)
	Sfx.duck(-8.0, 6.0, 0.8, 3.0)
	var rooms := _flyer_rooms()
	var f := FlyerMonster.new()
	f.id = "echo"
	f.path = _flyer_path(rooms)
	f.speed = 14.0
	f.lead_in = 36.0
	f.lead_speed = 10.0
	f.near_distance = 26.0
	f.legs = [1, -1, 1]
	f.pause_between = 3.0
	f.doors = _flyer_doors(rooms)
	_launch(f)
	get_tree().create_timer(3.6).timeout.connect(func(): _warning = false)


func _launch(f: FlyerMonster) -> void:
	if f.path.size() < 2:
		f.free()
		return
	f.position = f.path[0]
	_monster = f
	add_child(f)
	f.finished.connect(func(): _monster = null)


func _spawn_rage() -> void:
	# Ярость появляется у стены подальше от игрока, на уровне глаз.
	var c := current
	var best := Vector3.ZERO
	var best_d := -1.0
	for i in 24:
		var p := Vector3(randf_range(c.x0 + 0.7, c.x1 - 0.7), 1.55, randf_range(c.z_back + 0.7, c.z_front - 0.7))
		var d := p.distance_to(player.global_position)
		if d > best_d and d < 14.0:
			best_d = d
			best = p
	if best_d < 3.0:
		return
	_rage = RageMonster.new()
	_rage.position = best
	add_child(_rage)
	_rage.finished.connect(func():
		_rage = null
		hud.set_rage(0.0))


func _update_monsters(delta: float) -> void:
	if has_meta("admin_freeze"):  # админ-панель: монстры заморожены
		return
	var eye := player.camera.global_position
	if _monster and is_instance_valid(_monster):
		var f := _monster as FlyerMonster
		if f.is_active() and not player.hidden:
			var d := f.global_position.distance_to(eye)
			if d < 22.0 and f.can_see(player, eye):
				kill(f.id)
				return
	if _rage and is_instance_valid(_rage):
		var dmg := _rage.affect(player, delta)
		hud.set_rage(_rage.intensity)
		if dmg > 0.0:
			Game.set_health(Game.health - dmg)
			if Game.health <= 0.0:
				kill("rage")
		# Ярость уходит, если игрок перешёл в другую комнату.
		if current and (_rage.global_position.z > current.z_front + 0.5 or _rage.global_position.z < current.z_back - 0.5):
			_rage.leave()
	if _mannequin and is_instance_valid(_mannequin):
		if _mannequin.tick(delta):
			kill("mannequin")
			return
		if current and _mannequin.chamber != current:
			_mannequin.leave()
	if _puppeteer and is_instance_valid(_puppeteer):
		if _puppeteer.tick(delta):
			kill("puppeteer")
			return
		if current and _puppeteer.chamber != current:
			_puppeteer.leave()


## Смерть игрока: скример и экран смерти.
func kill(monster_id: String) -> void:
	if _dead or _finished:
		return
	if AdminState.god:  # админ-панель: бессмертие — смерть отменяется (Жилец мог запереть управление)
		if _cutscene == null and _lockpick == null and PuzzleOverlay.active == null:
			player.input_locked = false
		return
	if _hide_busy:
		_cover_tween.kill()
		_end_cover_move()
		if is_instance_valid(_hiding_in):
			_hiding_in.occupied = false
			if player.hidden:
				player.exit_hide(_hiding_in.exit_position())
			_hiding_in = null
			ambience.set_hidden(false)
	if Net.intercept_death(monster_id):
		return  # онлайн: наблюдаем за живыми напарниками
	_dead = true
	_cancel_lockpick()
	_set_red(false)
	if _boss:
		_boss.active = false
	get_tree().call_group("ui_modal", "dismiss")
	player.input_locked = true
	_set_nvg(false)
	ambience.hold(30.0)
	Sfx.duck(-24.0, 4.0, 0.02, 2.0)
	hud.set_prompt("")
	Audio.music("", 0.3)
	Audio.play_2d("el_hurt", 0.0)
	Game.on_death()
	var ds := DeathScreen.new()
	ds.monster_id = monster_id
	add_child(ds)


# ------------------------------------------------------------ перемотка

## Ложная дверь: за ней стоит Подменыш. Он бросается из проёма, отнимает
## половину здоровья, отталкивает игрока и захлопывает дверь изнутри.
const CHANGELING_DAMAGE := 50.0

func _on_wrong_door(chamber: Chamber, door: Door) -> void:
	if _rewinding or _dead or _finished:
		return
	_rewinding = true
	door.quiet_anomaly()
	var m := Monster.new()
	m.id = "changeling"
	m.height = 2.35
	add_child(m)
	m.global_position = door.global_position + Vector3(0, 1.12, 0.12)
	m.materialize(0.12)
	m.visual.play("attack")
	m.visual.light.light_energy = 2.4
	Audio.play_3d("mon_changeling_lunge", door.global_position + Vector3(0, 1.4, 0.3), self, 2.0, randf_range(0.95, 1.05), 25.0)
	_set_flicker_near(door.global_position, 1.2)
	get_tree().create_timer(0.32).timeout.connect(func():
		if _dead or _finished:
			return
		var to := player.global_position - door.global_position
		var close := Vector2(to.x, to.z).length() < 3.2 and not player.hidden
		if close:
			Game.set_health(Game.health - CHANGELING_DAMAGE)
			Audio.play_2d("el_hurt", 0.0)
			_hit_shake(0.09, 0.45)
			var push := Vector3(to.x, 0, to.z).normalized()
			if push.length() < 0.1:
				push = Vector3(0, 0, 1)
			player.velocity = push * 9.0 + Vector3(0, 2.0, 0)
			if Game.health <= 0.0:
				kill("changeling")
				return
	)
	get_tree().create_timer(0.85).timeout.connect(func():
		if is_instance_valid(m):
			m.vanish(0.35)
		if is_instance_valid(door):
			door.close()
			door.set_meta("lock_prompt", "ACT_FAKE_SEALED")
			door.set_locked(true)
		_rewinding = false
	)


func _hit_shake(amount: float, time: float) -> void:
	if Settings.calm():  # щадящий режим: тряска слабее
		amount *= 0.35
	var cam := player.camera
	var tw := create_tween()
	var steps := int(time / 0.03)
	for i in steps:
		var k := amount * (1.0 - float(i) / steps)
		tw.tween_callback(func():
			cam.h_offset = randf_range(-k, k)
			cam.v_offset = randf_range(-k, k))
		tw.tween_interval(0.03)
	tw.tween_callback(func():
		cam.h_offset = 0.0
		cam.v_offset = 0.0)


func _set_flicker_near(pos: Vector3, time: float) -> void:
	for c in gen.chambers:
		for l in c.lamps:
			if is_instance_valid(l) and l.global_position.distance_to(pos) < 12.0:
				l.hard_flicker(time)


# ------------------------------------------------------------ финал

func _on_exit_entered(body: Node) -> void:
	if body != player or _finished:
		return
	_finished = true
	hud.set_prompt("")
	Audio.play_2d("bong_001", -6.0, 0.6)
	Game.finish_run()
	var tw := create_tween()
	tw.tween_property(vhs, "stress", 1.0, 1.5)
	tw.tween_callback(func(): add_child(EndingScreen.new()))


# ------------------------------------------------------------ новые монстры

func _spawn_mannequin() -> void:
	var c := current
	var best := Vector3.ZERO
	var best_d := -1.0
	for i in 30:
		var p := Vector3(randf_range(c.x0 + 0.8, c.x1 - 0.8), 0.0, randf_range(c.z_back + 0.8, c.z_front - 0.8)) + c.global_position
		var d := Vector2(p.x - player.global_position.x, p.z - player.global_position.z).length()
		if d > best_d and d < 13.0:
			var ray := PhysicsRayQueryParameters3D.create(p+Vector3.UP*0.12,p+Vector3.UP*2.08,1)
			ray.hit_from_inside = true
			if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
				continue
			best_d = d
			best = p
	if best_d < 5.0:
		return
	_mannequin = MannequinMonster.new()
	_mannequin.player = player
	_mannequin.chamber = c
	_mannequin.position = best
	add_child(_mannequin)
	_mannequin.finished.connect(func(): _mannequin = null)


func _spawn_puppeteer() -> void:
	var c := current
	var gp := c.global_position
	var x := clampf(player.global_position.x + randf_range(-2.0, 2.0), c.x0 + gp.x + 1.0, c.x1 + gp.x - 1.0)
	var z := clampf(player.global_position.z - randf_range(4.0, 7.0), c.z_back + gp.z + 1.0, c.z_front + gp.z - 1.0)
	_puppeteer = PuppeteerMonster.new()
	_puppeteer.player = player
	_puppeteer.chamber = c
	_puppeteer.cycles = 2 + (1 if _zone >= 2 else 0)
	_puppeteer.position = Vector3(x, 1.75, z)
	add_child(_puppeteer)
	_puppeteer.warning_started.connect(func():
		_set_red(true))
	_puppeteer.warning_ended.connect(func(): _set_red(false))
	_puppeteer.finished.connect(func():
		_set_red(false)
		_puppeteer = null)


## Красный свет в комнате, пока дрожат нити Кукольника.
func _set_red(on: bool) -> void:
	if on:
		if current == null:
			return
		for l in current.lamps:
			if l.light and not _red_lamps.has(l):
				_red_lamps[l] = l.light.light_color
				l.light.light_color = Color(1.0, 0.12, 0.08)
	else:
		for l in _red_lamps:
			if is_instance_valid(l) and l.light:
				l.light.light_color = _red_lamps[l]
		_red_lamps.clear()


## Иногда в комнате со шкафами один из них занят Жильцом.
func _maybe_tenant(c: Chamber) -> void:
	if c == null or c.index < 30 or c.is_safe() or c.wardrobes.size() < 2 or AdminState.no_monsters:  # админ-панель
		return
	if _warning or _monster or _shelters(c) <= _team_size():
		return
	if randf() > 0.22 + _zone * 0.04:
		return
	var w: Wardrobe = c.wardrobes.pick_random()
	if w.occupied or w.taken_by_remote or w.has_meta("tenant"):
		return
	var t := TenantMonster.new()
	t.wardrobe = w
	t.player = player
	w.add_child(t)
	Net.tenant_placed(w)


# ------------------------------------------------------------ катсцены и боссы

func play_cutscene(name: String, seen_key := "", then: Callable = Callable()) -> void:
	if not CutscenePlayer.exists(name):
		if then.is_valid():
			then.call()
		return
	var key := seen_key if seen_key != "" else name
	if Net.request_cutscene(name, key):
		return  # онлайн: катсцена начнётся у всей комнаты сразу
	show_cutscene(name, key, then)


## Показать катсцену на этом компьютере.
func show_cutscene(name: String, key: String, then: Callable = Callable()) -> void:
	if not Game.cutscenes_seen.has(key):
		Game.cutscenes_seen.append(key)
	# Катсцена закрывает всё, что открыто поверх игры.
	if PuzzleOverlay.active:
		PuzzleOverlay.active.close(false)
	_cancel_lockpick()
	if _hide_busy:
		force_leave_cover()
	get_tree().call_group("ui_modal", "dismiss")
	_cutscene = CutscenePlayer.new()
	_cutscene.cutscene = name
	player.input_locked = true
	Audio.muffle(true)
	add_child(_cutscene)
	_cutscene.finished.connect(func():
		_cutscene = null
		Audio.muffle(false)
		release_input()
		if then.is_valid():
			then.call())


## Вернуть управление, если его больше никто не держит.
func release_input() -> void:
	if _dead or _cutscene != null or Net.is_spectating():
		return
	player.input_locked = false


## Сразу выйти из шкафа (или бросить вход в него): катсцена, босс, перемотка.
func force_leave_cover() -> void:
	if _hide_busy:
		_cover_tween.kill()
		_end_cover_move()
	if is_instance_valid(_hiding_in):
		if player.hidden:
			player.exit_hide(_hiding_in.exit_position())
		_hiding_in.occupied = false
		ambience.set_hidden(false)
	_hiding_in = null


func start_boss(kind: String) -> void:
	if _boss or _dead:
		return
	if Net.request_cutscene("boss_" + kind, "boss_" + kind):
		return  # онлайн: к боссу идёт вся комната
	start_boss_now(kind)


## Убрать всё, что мешает бою.
func clear_for_boss() -> void:
	_cancel_lockpick()
	force_leave_cover()
	_set_red(false)
	hud.set_rage(0.0)
	for m in [_mannequin, _puppeteer, _rage, _monster]:
		if m and is_instance_valid(m):
			m.queue_free()
	_mannequin = null
	_puppeteer = null
	_rage = null
	_monster = null
	_warning = false


func start_boss_now(kind: String) -> void:
	if _boss or _dead:
		return
	clear_for_boss()
	if CutscenePlayer.exists("boss_" + kind):
		show_cutscene("boss_" + kind, "boss_" + kind, func(): _enter_boss(kind))
	else:
		_enter_boss(kind)


func _enter_boss(kind: String) -> void:
	if _boss or _dead:
		return
	_boss = ConciergeBoss.new() if kind == "concierge" else RiftBoss.new()
	_boss.zone = _zone
	_boss.game = self
	_boss.player = player
	_boss.position = Vector3(0, -400, 0)
	add_child(_boss)
	for c in gen.chambers:
		c.visible = false
	player.velocity = Vector3.ZERO
	var xf := _boss.spawn_transform()
	player.global_position = xf.origin
	player.set_look(xf.basis.get_euler().y, 0.0)
	hud.show_title(tr("BOSS_CONCIERGE_TITLE" if kind == "concierge" else "BOSS_RIFT_TITLE"), tr("MONSTER_" + kind.to_upper()))
	hud.set_objective("")
	_boss.killed.connect(kill)
	_boss.won.connect(func(): _on_boss_won(kind))
	_boss.start()


func _on_boss_won(kind: String) -> void:
	if not Game.bosses_beaten.has(kind):
		Game.bosses_beaten.append(kind)
	Game.save_progress()
	Audio.play_2d("bong_001", -4.0, 0.8)
	if kind == "rift":
		_finished = true
		Game.finish_run()
		var tw := create_tween()
		tw.tween_property(vhs, "stress", 1.0, 1.5)
		tw.tween_callback(func(): add_child(EndingScreen.new()))
		return
	Game.flash_black(0.4, 0.8)
	get_tree().create_timer(0.35).timeout.connect(func():
		var b := _boss
		_boss = null
		for c in gen.chambers:
			c.visible = c.index >= current.index - 1 and c.index <= current.index + 2
		player.velocity = Vector3.ZERO
		player.global_position = current.spawn_point()
		player.set_look(0.0, 0.0)
		if is_instance_valid(b):
			b.queue_free()
		_update_music())


## Что держит игрок: слот 1 — фонарик, иначе выбранная вещь из рюкзака.
func _refresh_hand() -> void:
	if hand == null or hud == null or hud.hotbar == null:
		return
	var id := hud.hotbar.selected_item_id()
	if hud.hotbar.selected == 0 or id.begins_with("flashlight"):
		hand.hold("flashlight")
	else:
		hand.hold(id)
