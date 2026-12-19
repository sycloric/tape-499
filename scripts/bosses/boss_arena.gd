class_name BossArena
extends Node3D
## Основа арены босса: строит отдельный зал (материалы зоны, лампы),
## держит интерфейс босса (цель, шкала опасности) и сообщает игре
## о победе (won) или смерти (killed).

signal won
signal killed(monster_id: String)

const OSWALD := preload("res://assets/fonts/Oswald-Variable.ttf")
const PIXEL := preload("res://assets/fonts/PressStart2P-Regular.ttf")

var game: Node
var player: Player
var zone := 0
var mats: Dictionary
var lamps: Array[Lamp] = []
var active := false
var _hud: CanvasLayer
var _obj: Label
var _bar_root: Control
var _bar_fill: ColorRect
var _bar_label: Label
var _shake := 0.0
var _over := false
var _meter_root: Control
var _meter_fill: ColorRect
var _meter_label: Label
var _main_text := ""         ## Постоянная цель (подсказки её временно заменяют).
var _hint_t := 0.0
var _safe_t := 0.0           ## Неуязвимость после удара: атаки не складываются.
var _tick_t := 0.0


func _ready() -> void:
	add_to_group("boss_arena")
	mats = WorldMaterials.for_zone(zone)
	_build_hud()
	build()


## Переопределяется: построить зал.
func build() -> void:
	pass


## Переопределяется: начать бой (игрок уже стоит в арене).
func start() -> void:
	active = true


## Куда поставить игрока и куда он смотрит (yaw).
func spawn_transform() -> Transform3D:
	return global_transform


func _process(delta: float) -> void:
	_safe_t = maxf(_safe_t - delta, 0.0)
	if _hint_t > 0.0:
		_hint_t -= delta
		if _hint_t <= 0.0 and not _over:
			_set_text(_main_text)
	if active and Net.active and authority():
		_tick_t -= delta
		if _tick_t <= 0.0:
			_tick_t = 0.1
			Net.send("bf", {"e": "tick", "d": tick_state()})
	if _shake > 0.0 and player:
		_shake = move_toward(_shake, 0.0, delta * 1.5)
		player.camera.h_offset = randf_range(-1, 1) * 0.05 * _shake
		player.camera.v_offset = randf_range(-1, 1) * 0.05 * _shake
		if Settings.calm():  # щадящий режим: вместо дрожи — медленное покачивание
			var tt := Time.get_ticks_msec() * 0.001
			player.camera.h_offset = sin(tt * 2.0) * 0.02 * _shake
			player.camera.v_offset = sin(tt * 1.4 + 1.0) * 0.015 * _shake


func shake(amount: float) -> void:
	_shake = maxf(_shake, amount)


func win() -> void:
	if _over:
		return
	_over = true
	active = false
	_reset_cam()
	objective(tr("BOSS_DEFEATED"))
	won.emit()


func die(monster_id: String) -> void:
	if _over or AdminState.god or not me_alive():  # админ-панель: бессмертие — босс не убивает
		return
	_reset_cam()
	killed.emit(monster_id)
	if game == null or game._dead or not Net.active:
		_over = true
		active = false
	# Онлайн: погиб один — бой у остальных продолжается, в том числе
	# если погиб лидер, который ведёт босса.


# ------------------------------------------------------------------ один бой на всю комнату

## Кто решает за босса: одиночный игрок или лидер комнаты.
func authority() -> bool:
	return not Net.active or Net.is_leader()


func my_id() -> int:
	return Net.my_id if Net.active else 1


func me_alive() -> bool:
	if game == null or game._dead or game._finished:
		return false
	return not (Net.active and Net.session and Net.session.local_dead)


## Живые игроки: id → место (в координатах арены).
func players() -> Dictionary:
	var out := {}
	if me_alive():
		out[my_id()] = player_pos()
	if Net.active and Net.session:
		for id in Net.session._alive_ids():
			var rp = Net.session.puppets.get(id)
			if is_instance_valid(rp) and rp._have:
				out[id] = to_local(rp.feet())
	return out


func random_player() -> Variant:
	var ps := players().values()
	return null if ps.is_empty() else ps[randi() % ps.size()]


## Событие боя: сразу у себя и у всех в комнате.
func cast(ev: String, d := {}) -> void:
	on_event(my_id(), ev, d)
	if Net.active:
		Net.send("bf", {"e": ev, "d": d})


## Просьба к лидеру: он решает и рассылает событие (чтобы двое не взяли одно).
func ask(ev: String, d := {}) -> void:
	d["id"] = my_id()
	if authority():
		cast(ev, d)
	else:
		Net.send_to(Net.leader_id(), "bf", {"e": "ask", "d": {"e": ev, "d": d}})


func on_net(from: int, m: Dictionary) -> void:
	var ev := str(m.get("e", ""))
	var d: Dictionary = m.get("d", {}) if m.get("d") is Dictionary else {}
	match ev:
		"hi":
			if authority():
				Net.send_to(from, "bf", {"e": "snap", "d": snapshot()})
		"tick":
			if from == Net.leader_id() and not authority():
				apply_tick(d)
		"snap":
			if from == Net.leader_id() and not authority():
				apply_snapshot(d)
		_:
			if active and (from == Net.leader_id() or ev in PLAYER_EVENTS):
				on_event(from, ev, d)


## События, которые может прислать любой игрок (остальные — только лидер).
const PLAYER_EVENTS := ["bell", "grab", "bite", "room", "ask"]


func on_event(_from: int, _ev: String, _d: Dictionary) -> void:
	pass


func tick_state() -> Dictionary:
	return {}


func apply_tick(_d: Dictionary) -> void:
	pass


func snapshot() -> Dictionary:
	return {}


func apply_snapshot(_d: Dictionary) -> void:
	pass


# ------------------------------------------------------------------ удары

## Урон своему игроку. После удара есть передышка. true — попал.
func hurt(amount: float, push: Vector3, monster_id: String) -> bool:
	if _safe_t > 0.0 or not active or not me_alive():
		return false
	_safe_t = 1.3
	Game.set_health(Game.health - amount)
	Audio.play_2d("el_hurt", 0.0)
	shake(1.0)
	player.velocity += global_basis * push
	if Game.health <= 0.0:
		die(monster_id)
	return true


func heal(amount: float) -> void:
	if me_alive():
		Game.set_health(minf(Game.health + amount, Game.MAX_HEALTH))


## Позже, но только пока арена жива.
func after(time: float, what: Callable) -> void:
	var tw := create_tween()
	tw.tween_interval(time)
	tw.tween_callback(what)


const WARN := preload("res://shaders/bosses/boss_warn.gdshader")

## Метка на полу: заполняется за time секунд — потом сюда придётся удар.
func warn(pos: Vector3, size: Vector2, time: float, round_shape := true, col := Color(1.0, 0.16, 0.07), hold := 0.2) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = size
	mi.mesh = q
	var m := ShaderMaterial.new()
	m.shader = WARN
	m.set_shader_parameter("col", col)
	m.set_shader_parameter("round_shape", round_shape)
	m.set_shader_parameter("size", size)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(pos.x, 0.035, pos.z)
	add_child(mi)
	var tw := mi.create_tween()
	tw.tween_method(func(v: float): m.set_shader_parameter("progress", v), 0.0, 1.0, time)
	tw.tween_method(func(v: float): m.set_shader_parameter("fade", v), 1.0, 0.0, hold)
	tw.tween_callback(mi.queue_free)
	return mi


## Разовый выброс осколков или искр.
func burst(pos: Vector3, col: Color, count := 40, speed := 5.0, size := 0.07, glow := false) -> void:
	var p := GPUParticles3D.new()
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.UP
	pm.spread = 80.0
	pm.initial_velocity_min = speed * 0.4
	pm.initial_velocity_max = speed
	pm.gravity = Vector3(0, -9.0, 0)
	pm.angular_velocity_min = -400.0
	pm.angular_velocity_max = 400.0
	pm.scale_min = 0.4
	pm.scale_max = 1.5
	p.process_material = pm
	var b := BoxMesh.new()
	b.size = Vector3(size, size * 0.4, size * 1.4)
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.6
	if glow:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = 3.0
	b.material = m
	p.draw_pass_1 = b
	p.amount = count
	p.lifetime = 1.3
	p.one_shot = true
	p.explosiveness = 0.95
	p.visibility_aabb = AABB(Vector3(-6, -4, -6), Vector3(12, 10, 12))
	p.position = pos
	add_child(p)
	p.emitting = true
	var tw := p.create_tween()
	tw.tween_interval(2.0)
	tw.tween_callback(p.queue_free)


## Погоня с «резинкой»: далеко — рвётся вперёд, рядом — чуть медленнее бега.
## gap — сколько метров до ближайшего игрока впереди (меньше нуля — он сзади).
static func chase_speed(gap: float, slow := 2.2, fast := 5.6) -> float:
	var v := clampf(slow + (absf(gap) - 3.5) * 0.42, slow, fast)
	return v if gap >= 0.0 else -v


## Материалы моделей по именам: потёртость и неровность поверх цвета.
static var _mats := {}

static func finish(root: Node, changes := {}) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var base := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if base == null:
				continue
			var key := base.resource_name
			if changes.has(key):
				mi.set_surface_override_material(i, changes[key])
				continue
			if key in ["Eye", "Candle"]:
				continue
			if not _mats.has(key):
				var m := base.duplicate() as StandardMaterial3D
				m.albedo_texture = preload("res://assets/textures/grime.png")
				m.albedo_color = base.albedo_color * 1.35
				m.uv1_triplanar = true
				m.uv1_scale = Vector3.ONE * 0.7
				if key in ["Skin", "Bone", "Coat", "CoatDark", "Leather", "Cloth"]:
					m.normal_enabled = true
					m.normal_texture = preload("res://assets/textures/paper_normal.png")
					m.normal_scale = 1.2
				_mats[key] = m
			mi.set_surface_override_material(i, _mats[key])


func _reset_cam() -> void:
	if player:
		player.camera.h_offset = 0.0
		player.camera.v_offset = 0.0


func _exit_tree() -> void:
	_reset_cam()


# ------------------------------------------------------------------ интерфейс

func _build_hud() -> void:
	_hud = CanvasLayer.new()
	_hud.layer = 12
	add_child(_hud)
	var box := Settings.frame_43(_hud) # надписи босса — по центру кадра (16:9)
	_obj = Label.new()
	_obj.position = Vector2(0, 86)
	_obj.size = Vector2(960, 30)
	_obj.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_obj.add_theme_font_override("font", OSWALD)
	_obj.add_theme_font_size_override("font_size", 22)
	_obj.add_theme_color_override("font_color", Color(1.0, 0.9, 0.75))
	_obj.add_theme_color_override("font_outline_color", Color.BLACK)
	_obj.add_theme_constant_override("outline_size", 6)
	box.add_child(_obj)
	_bar_root = Control.new()
	_bar_root.position = Vector2(280, 40)
	_bar_root.size = Vector2(400, 14)
	box.add_child(_bar_root)
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.7)
	bg.size = Vector2(400, 14)
	_bar_root.add_child(bg)
	_bar_fill = ColorRect.new()
	_bar_fill.color = Color(0.9, 0.2, 0.1)
	_bar_fill.position = Vector2(2, 2)
	_bar_fill.size = Vector2(0, 10)
	_bar_root.add_child(_bar_fill)
	_bar_label = Label.new()
	_bar_label.position = Vector2(0, -20)
	_bar_label.size = Vector2(400, 18)
	_bar_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bar_label.add_theme_font_override("font", PIXEL)
	_bar_label.add_theme_font_size_override("font_size", 10)
	_bar_label.add_theme_color_override("font_color", Color(0.95, 0.85, 0.7))
	_bar_root.add_child(_bar_label)
	_bar_root.visible = false
	# вторая шкала: «он тебя видит / слышит»
	_meter_root = Control.new()
	_meter_root.position = Vector2(380, 62)
	_meter_root.size = Vector2(200, 8)
	box.add_child(_meter_root)
	var mbg := ColorRect.new()
	mbg.color = Color(0, 0, 0, 0.7)
	mbg.size = Vector2(200, 8)
	_meter_root.add_child(mbg)
	_meter_fill = ColorRect.new()
	_meter_fill.position = Vector2(1, 1)
	_meter_fill.size = Vector2(0, 6)
	_meter_root.add_child(_meter_fill)
	_meter_label = Label.new()
	_meter_label.position = Vector2(-160, 8)
	_meter_label.size = Vector2(520, 16)
	_meter_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_meter_label.add_theme_font_override("font", PIXEL)
	_meter_label.add_theme_font_size_override("font_size", 8)
	_meter_root.add_child(_meter_label)
	_meter_root.visible = false
	# деления на шкале босса
	for i in range(1, 12):
		var cut := ColorRect.new()
		cut.color = Color(0, 0, 0, 0.85)
		cut.size = Vector2(2, 14)
		cut.visible = false
		cut.name = "Cut%d" % i
		_bar_root.add_child(cut)


func bar_parts(n: int) -> void:
	for i in range(1, 12):
		var cut := _bar_root.get_node("Cut%d" % i) as ColorRect
		cut.visible = i < n
		cut.position.x = 400.0 * i / maxi(n, 1) - 1.0


func meter(label: String, value: float, col := Color(1.0, 0.75, 0.2)) -> void:
	_meter_root.visible = label != "" and value > 0.01
	_meter_label.text = label
	_meter_label.add_theme_color_override("font_color", col)
	_meter_fill.size.x = 198.0 * clampf(value, 0.0, 1.0)
	_meter_fill.color = col


## Постоянная цель.
func objective(text: String) -> void:
	_main_text = text
	_hint_t = 0.0
	_set_text(text)


## Подсказка на несколько секунд, потом снова цель.
func hint(text: String, time := 3.0) -> void:
	_hint_t = time
	_set_text(text)


func _set_text(text: String) -> void:
	_obj.text = text
	_obj.modulate.a = 0.0
	create_tween().tween_property(_obj, "modulate:a", 1.0, 0.4)


func bar(label: String, value: float, col := Color(0.9, 0.2, 0.1)) -> void:
	_bar_root.visible = label != ""
	_bar_label.text = label
	_bar_fill.size.x = 396.0 * clampf(value, 0.0, 1.0)
	_bar_fill.color = col


# ------------------------------------------------------------------ стройка

## Прямоугольный зал: пол, потолок, 4 стены с проёмами.
## holes_* — массивы [центр_x или центр_z, ширина, высота].
func build_hall(geo: GeoBuilder, x0: float, x1: float, z_front: float, z_back: float, h: float,
		holes_front := [], holes_back := [], holes_left := [], holes_right := []) -> void:
	geo.flat("carpet", x0, z_back, x1, z_front, 0.0, true)
	geo.flat("ceiling", x0, z_back, x1, z_front, h, false)
	geo.wall_x_with_holes("wall", x0, x1, z_front, h, -1.0, holes_front)
	geo.wall_x_with_holes("wall", x0, x1, z_back, h, 1.0, holes_back)
	_wall_z(geo, x0, z_back, z_front, h, 1.0, holes_left)
	_wall_z(geo, x1, z_back, z_front, h, -1.0, holes_right)
	var t := GeoBuilder.WALL_T
	geo.collider(Vector3((x0 + x1) * 0.5, -0.1, (z_front + z_back) * 0.5), Vector3(x1 - x0 + 1.0, 0.2, z_front - z_back + 1.0))
	geo.collider(Vector3((x0 + x1) * 0.5, h + 0.1, (z_front + z_back) * 0.5), Vector3(x1 - x0 + 1.0, 0.2, z_front - z_back + 1.0))
	_wall_colliders_x(geo, x0, x1, z_front + t * 0.5, h, holes_front)
	_wall_colliders_x(geo, x0, x1, z_back - t * 0.5, h, holes_back)
	_wall_colliders_z(geo, x0 - t * 0.5, z_back, z_front, h, holes_left)
	_wall_colliders_z(geo, x1 + t * 0.5, z_back, z_front, h, holes_right)


func _wall_z(geo: GeoBuilder, x: float, z0: float, z1: float, h: float, n_x: float, holes: Array) -> void:
	var hs := holes.duplicate()
	hs.sort_custom(func(a, b): return a[0] < b[0])
	var cur := z0
	var n := Vector3(n_x, 0, 0)
	for hole in hs:
		var a: float = hole[0] - hole[1] * 0.5
		var b: float = hole[0] + hole[1] * 0.5
		if a > cur:
			geo.wall("wall", Vector2(x, cur), Vector2(x, a), 0.0, h, n)
		geo.wall("wall", Vector2(x, a), Vector2(x, b), hole[2], h, n)
		cur = b
	if cur < z1:
		geo.wall("wall", Vector2(x, cur), Vector2(x, z1), 0.0, h, n)


func _wall_colliders_x(geo: GeoBuilder, x0: float, x1: float, z: float, h: float, holes: Array) -> void:
	var hs := holes.duplicate()
	hs.sort_custom(func(a, b): return a[0] < b[0])
	var cur := x0
	for hole in hs:
		var a: float = hole[0] - hole[1] * 0.5
		var b: float = hole[0] + hole[1] * 0.5
		if a > cur:
			geo.collider(Vector3((cur + a) * 0.5, h * 0.5, z), Vector3(a - cur, h, GeoBuilder.WALL_T))
		geo.collider(Vector3((a + b) * 0.5, (hole[2] + h) * 0.5, z), Vector3(b - a, h - hole[2], GeoBuilder.WALL_T))
		cur = b
	if cur < x1:
		geo.collider(Vector3((cur + x1) * 0.5, h * 0.5, z), Vector3(x1 - cur, h, GeoBuilder.WALL_T))


func _wall_colliders_z(geo: GeoBuilder, x: float, z0: float, z1: float, h: float, holes: Array) -> void:
	var hs := holes.duplicate()
	hs.sort_custom(func(a, b): return a[0] < b[0])
	var cur := z0
	for hole in hs:
		var a: float = hole[0] - hole[1] * 0.5
		var b: float = hole[0] + hole[1] * 0.5
		if a > cur:
			geo.collider(Vector3(x, h * 0.5, (cur + a) * 0.5), Vector3(GeoBuilder.WALL_T, h, a - cur))
		geo.collider(Vector3(x, (hole[2] + h) * 0.5, (a + b) * 0.5), Vector3(GeoBuilder.WALL_T, h - hole[2], b - a))
		cur = b
	if cur < z1:
		geo.collider(Vector3(x, h * 0.5, (cur + z1) * 0.5), Vector3(GeoBuilder.WALL_T, h, z1 - cur))


func pillar(geo: GeoBuilder, x: float, z: float, s: float, h: float) -> void:
	geo.box("wall", Vector3(x, h * 0.5, z), Vector3(s, h, s))
	geo.collider(Vector3(x, h * 0.5, z), Vector3(s, h, s))


func add_lamps(x0: float, x1: float, z_front: float, z_back: float, h: float, step := 4.0, light_every := 2) -> void:
	var col: Color = mats["light_color"]
	var i := 0
	var z := z_front - step * 0.5
	while z > z_back:
		var x := x0 + step * 0.5
		while x < x1:
			var lamp := Lamp.new()
			lamp.position = Vector3(x, h - 0.005, z)
			add_child(lamp)
			lamp.setup(col, i % light_every == 0, false, true, randf() * 100.0)
			lamps.append(lamp)
			i += 1
			x += step
		z -= step


func lamps_off(time := 0.0) -> void:
	for l in lamps:
		l.switch_off()
	if time > 0.0:
		get_tree().create_timer(time).timeout.connect(func():
			for l in lamps:
				if is_instance_valid(l):
					l.switch_on(randf() * 0.4))


## Простая панель-дверь (блок), которую можно поднять.
func make_panel(pos: Vector3, size: Vector3, color := Color(0.12, 0.1, 0.08)) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.position = pos
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.6
	mi.material_override = m
	b.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	b.add_child(cs)
	add_child(b)
	return b


func raise_panel(p: Node3D, height := 3.2, time := 1.2) -> void:
	Audio.play_3d("el_gate_rise", p.global_position, self, 2.0)
	create_tween().tween_property(p, "position:y", p.position.y + height, time).set_trans(Tween.TRANS_QUAD)


func trigger(pos: Vector3, size: Vector3, on_enter: Callable) -> Area3D:
	var a := Area3D.new()
	a.position = pos
	a.collision_mask = 1 | 2 | 4
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	a.add_child(cs)
	add_child(a)
	a.body_entered.connect(func(body: Node):
		if body == player:
			on_enter.call())
	return a


func player_pos() -> Vector3:
	return to_local(player.global_position)


# ------------------------------------------------------------------ предметы для взаимодействия

## Предмет арены, с которым можно взаимодействовать (E). prompt — ключ строки.
class Interactable extends StaticBody3D:
	var prompt := ""
	var enabled := true
	var on_use: Callable

	func setup(size: Vector3, mesh: Node3D) -> void:
		collision_layer = 2
		collision_mask = 0
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		cs.position.y = size.y * 0.5
		add_child(cs)
		if mesh:
			add_child(mesh)

	func can_interact() -> bool:
		return enabled

	func get_prompt() -> String:
		return tr(prompt)

	func interact(_p: Node) -> void:
		if enabled and on_use.is_valid():
			on_use.call(self)


static func simple_mesh(size: Vector3, col: Color, emissive := 0.0, shape := "box") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m: PrimitiveMesh
	if shape == "cyl":
		var c := CylinderMesh.new()
		c.top_radius = size.x * 0.5
		c.bottom_radius = size.x * 0.5
		c.height = size.y
		m = c
	elif shape == "dome":
		var s := SphereMesh.new()
		s.radius = size.x * 0.5
		s.height = size.y * 2.0
		s.is_hemisphere = true
		m = s
	else:
		var b := BoxMesh.new()
		b.size = size
		m = b
	mi.mesh = m
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.metallic = 0.6 if emissive == 0.0 else 0.0
	mat.roughness = 0.35
	if emissive > 0.0:
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = emissive
	mi.material_override = mat
	mi.position.y = size.y * 0.5
	return mi
