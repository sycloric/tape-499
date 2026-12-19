class_name IntroForestCutscene
extends Control
## Вступительная катсцена «в движке»: прогулка по вечернему лесу, земля
## трескается и проваливается, падение в шахту, камера (видеокамера, через
## которую идёт вся картинка игры) выпадает из рук и лежит на полу подвала,
## рука поднимает её и рукавом протирает объектив — начинается игра.
##
## Всё, что можно заменить своим, лежит в res://assets/intro/ (см. README_INTRO.md):
##   intro_camera.glb  — путь камеры (пустышка CamRig, клип Intro);
##   intro_arms.glb    — руки (скелет Arms, клипы Reach, Wipe, Idle);
##   intro_forest.glb  — лес, Chunk_* (куски земли), Crack_* (трещины), шахта;
##   intro_timeline.json — когда что происходит: звуки, тряска, провал, руки, затемнения.
## Катсцену запускает CutscenePlayer (scenes/cutscenes/intro.tscn), он же даёт
## VHS-плёнку поверх и пропуск по удержанию E / Esc / Пробела.

signal finished

const DIR := "res://assets/intro/"
const FONT := preload("res://assets/fonts/PressStart2P-Regular.ttf")
const LENS_SHADER := preload("res://shaders/cutscenes/intro_lens.gdshader")
const STEP_FILES := ["in_step_leaves_1", "in_step_leaves_2", "in_step_leaves_3", "in_step_leaves_4", "in_step_leaves_5", "in_step_leaves_6"]
const CARPET_STEPS := ["res://assets/audio/v2/footsteps/carpet_walk_1.ogg", "res://assets/audio/v2/footsteps/carpet_walk_2.ogg",
	"res://assets/audio/v2/footsteps/carpet_walk_3.ogg", "res://assets/audio/v2/footsteps/carpet_walk_4.ogg"]

var tl := {}                 ## Таймлайн из intro_timeline.json.
var time := 0.0
var length := 38.0

var _vp: SubViewport
var _cam: Camera3D
var _rig: Node3D             ## Пустышка CamRig из intro_camera.glb.
var _cam_anim: AnimationPlayer
var _arms_root: Node3D
var _arms_anim: AnimationPlayer
var _forest: Node3D
var _chunks: Array[MeshInstance3D] = []
var _cracks: Array[Node3D] = []
var _env_forest: Environment
var _env_room: Environment
var _we: WorldEnvironment
var _sun: DirectionalLight3D
var _lens: ColorRect
var _lens_mat: ShaderMaterial
var _fade: ColorRect
var _rec: Label
var _rec_info: Label
var _flash: ColorRect
var _events: Array = []
var _next_event := 0
var _shake := 0.0
var _shake_time := 0.0
var _shake_total := 0.0
var _static := 0.0
var _static_decay := 1.0
var _wipe_from := -1.0
var _wipe_to := -1.0
var _cracks_from := -1.0
var _cracks_time := 1.0
var _prev_pos := Vector3.INF
var _walk_dist := 0.0
var _next_step_dist := 0.6
var _step_i := 0
var _handheld := 0.4
var _ambience := {}          ## имя → AudioStreamPlayer
var _noise := FastNoiseLite.new()
var _done := false
var _rec_on := false
var _rec_blink := 0.0
var _carpet_steps: Array = []


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_noise.frequency = 0.7
	_load_timeline()
	# Звук катсцены — на шине SFX; CutscenePlayer её приглушает для игры за кадром,
	# а нам приглушение не нужно.
	Audio.muffle(false)
	_build_viewport()
	_build_world()
	_build_overlays()
	_events = (tl.get("events", []) as Array).duplicate()
	_events.sort_custom(func(a, b): return float(a["t"]) < float(b["t"]))
	_cam_anim.play(str(tl["camera"].get("clip", "Intro")))
	_arms_play(str(tl["arms"]["clips"].get("idle", "Idle")))
	_process(0.0)


func _load_timeline() -> void:
	var f := FileAccess.open(DIR + "intro_timeline.json", FileAccess.READ)
	if f:
		var parsed = JSON.parse_string(f.get_as_text())
		if parsed is Dictionary:
			tl = parsed
	if tl.is_empty():
		push_error("intro_timeline.json не прочитан")
		tl = {"camera": {}, "arms": {"clips": {}}, "events": []}
	length = float(tl.get("length", 38.0))


# ------------------------------------------------------------ мир

func _build_viewport() -> void:
	var box := SubViewportContainer.new()
	box.stretch = true
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	Settings.center_43(box)
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.size = Vector2i(960, 720)
	_vp.msaa_3d = Viewport.MSAA_2X
	_vp.audio_listener_enable_3d = true
	box.add_child(_vp)


func _build_world() -> void:
	# Окружение леса: сумерки, туман, низкое тёплое солнце.
	_env_forest = Environment.new()
	var sky := Sky.new()
	var ps := ProceduralSkyMaterial.new()
	ps.sky_top_color = Color(0.2, 0.24, 0.36)
	ps.sky_horizon_color = Color(0.78, 0.52, 0.36)
	ps.ground_horizon_color = Color(0.2, 0.16, 0.13)
	ps.ground_bottom_color = Color(0.03, 0.03, 0.03)
	ps.sun_angle_max = 20.0
	sky.sky_material = ps
	_env_forest.background_mode = Environment.BG_SKY
	_env_forest.sky = sky
	_env_forest.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env_forest.ambient_light_energy = 1.1
	_env_forest.tonemap_mode = Environment.TONE_MAPPER_AGX
	_env_forest.fog_enabled = true
	_env_forest.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	_env_forest.fog_light_color = Color(0.42, 0.37, 0.36)
	_env_forest.fog_density = 0.03
	_env_forest.fog_sky_affect = 0.6
	_env_forest.volumetric_fog_density = 0.02
	_env_forest.volumetric_fog_albedo = Color(0.55, 0.5, 0.5)
	_env_forest.volumetric_fog_length = 40.0
	_env_forest.glow_enabled = true
	_env_forest.glow_intensity = 0.4
	_env_forest.adjustment_enabled = true
	_env_forest.adjustment_saturation = 0.85
	_env_forest.adjustment_contrast = 1.08
	Settings.register_environment(_env_forest)
	_we = WorldEnvironment.new()
	_we.environment = _env_forest
	_vp.add_child(_we)
	# Подвал — то же окружение, что в игре (зона 1).
	var room_we := WorldEnv.make(WorldMaterials.palette(0)["fog"])
	_env_room = room_we.environment
	room_we.queue_free()

	_sun = DirectionalLight3D.new()
	_sun.light_color = Color(1.0, 0.72, 0.5)
	_sun.light_energy = 1.7
	_sun.rotation_degrees = Vector3(-14, -150, 0)
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 40.0
	_vp.add_child(_sun)

	_forest = (load(DIR + "intro_forest.glb") as PackedScene).instantiate()
	_vp.add_child(_forest)
	for n in _forest.find_children("Chunk_*", "MeshInstance3D", true, false):
		_chunks.append(n)
	for n in _forest.find_children("Crack_*", "Node3D", true, false):
		_cracks.append(n)
		n.scale = Vector3(0.001, 1, 0.001)
		n.visible = false
	# Земля под ногами твёрдая для кусков, пока не провалились (кроме дыры).
	_add_static_box(Vector3(0, -0.5, -10), Vector3(80, 1.0, 40))
	_add_static_box(Vector3(0, -0.5, -40), Vector3(80, 1.0, 20.4))
	_add_static_box(Vector3(-21.6, -0.5, -28), Vector3(40, 1.0, 3.2))
	_add_static_box(Vector3(21.6, -0.5, -28), Vector3(40, 1.0, 3.2))
	_build_room()
	# Свет неба, падающий в шахту, и тусклый свет в её глубине.
	for spec in [[Vector3(0, -1.2, -28), 2.2, 9.0, Color(0.85, 0.7, 0.6)], [Vector3(0, -13.0, -28), 0.7, 13.0, Color(0.6, 0.55, 0.5)]]:
		var l := OmniLight3D.new()
		l.position = spec[0]
		l.light_energy = spec[1]
		l.omni_range = spec[2]
		l.light_color = spec[3]
		_vp.add_child(l)

	_rig = Node3D.new()
	var cam_scene := (load(DIR + "intro_camera.glb") as PackedScene).instantiate()
	_vp.add_child(cam_scene)
	_rig = cam_scene.find_child(str(tl["camera"].get("node", "CamRig")), true, false)
	_cam_anim = cam_scene.find_children("*", "AnimationPlayer", true, false)[0]
	_cam = Camera3D.new()
	_cam.fov = float(tl["camera"].get("fov", 72.0))
	_cam.near = 0.02
	_cam.far = 120.0
	_vp.add_child(_cam)
	_cam.current = true
	# Руки — в пространстве камеры (начало координат = объектив).
	_arms_root = Node3D.new()
	_cam.add_child(_arms_root)
	var arms := (load(DIR + "intro_arms.glb") as PackedScene).instantiate()
	_arms_root.add_child(arms)
	_arms_anim = arms.find_children("*", "AnimationPlayer", true, false)[0]
	for mi in arms.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Свет «от фонарика камеры» для рук и пола, когда камера в руках.
	var fill := OmniLight3D.new()
	fill.light_energy = 0.35
	fill.omni_range = 2.5
	fill.light_color = Color(1.0, 0.92, 0.8)
	fill.position = Vector3(0.2, 0.3, 0.1)
	_cam.add_child(fill)


func _add_static_box(center: Vector3, size: Vector3) -> void:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	sb.position = center
	sb.add_child(cs)
	_vp.add_child(sb)


## Подвал — комната первой зоны (жёлтые офисы), с проломом в потолке.
func _build_room() -> void:
	var room := Node3D.new()
	room.name = "Basement"
	room.position = Vector3(0, -30.0, 0)
	_vp.add_child(room)
	var mats := WorldMaterials.for_zone(0)
	var g := GeoBuilder.new()
	var x0 := -4.2
	var x1 := 4.2
	var zf := -21.6
	var zb := -34.0
	var h := 2.9
	var hz := -28.0
	var hh := 1.6
	g.flat("carpet", x0, zb, x1, zf, 0.0, true)
	# Потолок с проломом.
	g.flat("ceiling", x0, zb, x1, hz - hh, h, false)
	g.flat("ceiling", x0, hz + hh, x1, zf, h, false)
	g.flat("ceiling", x0, hz - hh, -hh, hz + hh, h, false)
	g.flat("ceiling", hh, hz - hh, x1, hz + hh, h, false)
	# Края пролома: рваные плиты и балки.
	g.box("dark", Vector3(0, h + 0.1, hz - hh), Vector3(hh * 2, 0.2, 0.06), false)
	g.box("dark", Vector3(0, h + 0.1, hz + hh), Vector3(hh * 2, 0.2, 0.06), false)
	g.box("dark", Vector3(-hh, h + 0.1, hz), Vector3(0.06, 0.2, hh * 2), false)
	g.box("dark", Vector3(hh, h + 0.1, hz), Vector3(0.06, 0.2, hh * 2), false)
	g.box("ceiling", Vector3(-0.9, h - 0.25, hz - hh + 0.1), Vector3(0.7, 0.03, 0.55), true)
	g.box("ceiling", Vector3(1.1, h - 0.4, hz + hh - 0.15), Vector3(0.6, 0.03, 0.5), true)
	# Стены (дверь — в стене впереди, со стороны +Z).
	var dw := 1.06
	g.wall_x_with_holes("wall", x0, x1, zf, h, -1.0, [[0.0, dw, 2.15]])
	g.hole_jambs("wall", 0.0, dw, 2.15, zf - 0.1)
	g.wall_x_with_holes("wall", x0, x1, zb, h, 1.0, [])
	g.wall("wall", Vector2(x0, zf), Vector2(x0, zb), 0.0, h, Vector3.RIGHT)
	g.wall("wall", Vector2(x1, zb), Vector2(x1, zf), 0.0, h, Vector3.LEFT)
	# Мусор с потолка и куски земли под проломом.
	var rng := RandomNumberGenerator.new()
	rng.seed = 499
	for i in 14:
		var p := Vector3(rng.randf_range(-1.3, 1.5), 0, hz + rng.randf_range(-1.3, 1.3))
		var s := Vector3(rng.randf_range(0.15, 0.5), rng.randf_range(0.04, 0.12), rng.randf_range(0.15, 0.5))
		g.box("ceiling" if i % 3 == 0 else "dark", Vector3(p.x, s.y * 0.5, p.z), s, true)
	g.commit(room, mats, true)
	_add_static_box(Vector3(0, -30.25, -28), Vector3(10, 0.5, 14))
	# Дверь с номером 000 впереди — та, с которой начинается игра.
	var door := MeshInstance3D.new()
	var dm := BoxMesh.new()
	dm.size = Vector3(dw - 0.06, 2.1, 0.05)
	door.mesh = dm
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = Color(0.36, 0.26, 0.17)
	dmat.roughness = 0.6
	door.material_override = dmat
	door.position = Vector3(0, 1.05, zf - 0.02)
	room.add_child(door)
	var plate := Label3D.new()
	plate.text = "000"
	plate.font = preload("res://assets/fonts/Oswald-Variable.ttf")
	plate.font_size = 64
	plate.pixel_size = 0.0018
	plate.modulate = Color(0.85, 0.75, 0.45)
	plate.outline_size = 0
	plate.position = Vector3(0, 1.72, zf - 0.05)
	plate.rotation.y = PI
	room.add_child(plate)
	# Лампы, как в игре.
	var col: Color = mats["light_color"]
	var k := 0
	for z in [-23.4, -26.4, -31.2, -33.0]:
		for x in [-2.2, 2.2]:
			if absf(z - hz) < 2.4 and absf(x) < 2.6:
				continue
			var lamp := Lamp.new()
			lamp.position = Vector3(x, h - 0.005, z)
			room.add_child(lamp)
			lamp.setup(col, k % 2 == 0, k == 0, true, float(k) * 7.0)
			if k == 3:
				lamp.broken = true
			k += 1


# ------------------------------------------------------------ интерфейс поверх

func _build_overlays() -> void:
	var frame := Settings.frame_43(self)
	_lens = ColorRect.new()
	_lens.size = Vector2(960, 720)
	_lens.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lens_mat = ShaderMaterial.new()
	_lens_mat.shader = LENS_SHADER
	_lens.material = _lens_mat
	frame.add_child(_lens)
	_set_lens(0.0, 0.0, 0.0)
	_rec = Label.new()
	_rec.text = "● REC"
	_rec.position = Vector2(36, 30)
	_rec.add_theme_font_override("font", FONT)
	_rec.add_theme_font_size_override("font_size", 16)
	_rec.add_theme_color_override("font_color", Color(0.95, 0.15, 0.1))
	_rec.visible = false
	frame.add_child(_rec)
	_rec_info = Label.new()
	_rec_info.position = Vector2(36, 660)
	_rec_info.add_theme_font_override("font", FONT)
	_rec_info.add_theme_font_size_override("font_size", 12)
	_rec_info.add_theme_color_override("font_color", Color(0.92, 0.9, 0.82, 0.9))
	_rec_info.visible = false
	frame.add_child(_rec_info)
	_flash = ColorRect.new()
	_flash.size = Vector2(960, 720)
	_flash.color = Color(1, 1, 1, 0)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(_flash)
	_fade = ColorRect.new()
	_fade.size = Vector2(960, 720)
	_fade.color = Color(0, 0, 0, 1)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(_fade)


func _set_lens(dirt: float, crack: float, clean: float) -> void:
	_lens_mat.set_shader_parameter("dirt", dirt)
	_lens_mat.set_shader_parameter("crack", crack)
	_lens_mat.set_shader_parameter("clean", clean)


# ------------------------------------------------------------ ход катсцены

func _process(delta: float) -> void:
	if _done:
		return
	time += delta
	while _next_event < _events.size() and float(_events[_next_event]["t"]) <= time:
		_run(_events[_next_event])
		_next_event += 1
	_update_camera(delta)
	_update_effects(delta)
	if time >= length:
		_end()


func _update_camera(delta: float) -> void:
	if _rig == null:
		return
	var xf: Transform3D = _rig.global_transform
	var pos := xf.origin
	# Шаги и покачивание — от скорости пустышки (подходит к любому пути камеры).
	var walk: Dictionary = tl.get("walk", {})
	var walking := time >= float(walk.get("from", 0.0)) and time <= float(walk.get("to", 13.0))
	var bob := Vector3.ZERO
	if _prev_pos != Vector3.INF and delta > 0.0:
		var flat := Vector2(pos.x - _prev_pos.x, pos.z - _prev_pos.z).length()
		if walking and flat / delta > 0.25:
			_walk_dist += flat
			var stride := float(walk.get("stride", 0.75))
			if _walk_dist >= _next_step_dist:
				_next_step_dist += stride
				_step_i += 1
				_play(STEP_FILES[_step_i % STEP_FILES.size()], float(walk.get("step_db", -6.0)) + randf_range(-1.5, 1.0), randf_range(0.93, 1.06))
			var ph := _walk_dist / stride * PI
			var amp := float(walk.get("bob", 0.035))
			bob = Vector3(cos(ph) * amp * 0.6, -absf(sin(ph)) * amp, 0)
	_prev_pos = pos
	var basis := xf.basis
	# Рука оператора: мелкое дрожание и тряска от событий.
	var t := time
	var hand := deg_to_rad(_handheld)
	var shake := _shake * (_shake_time / maxf(_shake_total, 0.001)) if _shake_time > 0.0 else 0.0
	var rx := _noise.get_noise_2d(t * 1.3, 10.0) * hand + randf_range(-1, 1) * shake * 0.03
	var ry := _noise.get_noise_2d(t * 1.1, 40.0) * hand + randf_range(-1, 1) * shake * 0.03
	var rz := _noise.get_noise_2d(t * 0.7, 80.0) * hand * 0.6 + randf_range(-1, 1) * shake * 0.02
	basis = basis * Basis.from_euler(Vector3(rx, ry, rz))
	_cam.global_transform = Transform3D(basis.orthonormalized(), pos + basis * bob + Vector3(0, randf_range(-1, 1) * shake * 0.02, 0))
	# Руки: «верх» рук — к небу, даже если камера лежит на боку.
	var up_local := _cam.global_transform.basis.inverse() * Vector3.UP
	var roll := atan2(-up_local.x, up_local.y)
	_arms_root.rotation = Vector3(0, 0, roll * float(tl["arms"].get("follow_world_up", 1.0)))


func _update_effects(delta: float) -> void:
	if _shake_time > 0.0:
		_shake_time -= delta
	_static = maxf(0.0, _static - delta / maxf(_static_decay, 0.05))
	_lens_mat.set_shader_parameter("noise_amount", _static)
	if _flash.color.a > 0.0:
		_flash.color.a = maxf(0.0, _flash.color.a - delta * 2.5)
	if _cracks_from >= 0.0:
		var k := clampf((time - _cracks_from) / _cracks_time, 0.0, 1.0)
		for i in _cracks.size():
			var ci := clampf(k * 1.6 - float(i) / _cracks.size() * 0.6, 0.0, 1.0)
			var c := _cracks[i]
			c.visible = ci > 0.0
			c.scale = Vector3(maxf(ci, 0.001), 1, maxf(ci, 0.001))
	if _wipe_from >= 0.0:
		var w := clampf((time - _wipe_from) / maxf(_wipe_to - _wipe_from, 0.01), 0.0, 1.0)
		_lens_mat.set_shader_parameter("clean", w)
	if _rec_on:
		_rec_blink += delta
		_rec.modulate.a = 1.0 if fmod(_rec_blink, 1.0) < 0.6 else 0.15
		var secs := int(time) + 4 * 3600 + 27 * 60
		_rec_info.text = "%s   %02d:%02d:%02d" % [str(tl.get("rec_label", "OCT.31 1997")), secs / 3600, (secs / 60) % 60, secs % 60]


func _run(e: Dictionary) -> void:
	match str(e.get("do", "")):
		"fade_in":
			create_tween().tween_property(_fade, "color:a", 0.0, float(e.get("time", 1.5)))
		"fade_out":
			create_tween().tween_property(_fade, "color:a", 1.0, float(e.get("time", 1.5)))
		"black":
			_fade.color.a = 1.0
		"sound":
			_play(str(e["file"]), float(e.get("db", 0.0)), float(e.get("pitch", 1.0)))
		"ambience":
			_ambient(str(e["file"]), float(e.get("db", -8.0)), float(e.get("fade", 1.5)))
		"ambience_stop":
			_ambient_stop(str(e["file"]), float(e.get("fade", 1.5)))
		"shake":
			_shake = float(e.get("amount", 0.5))
			_shake_total = float(e.get("time", 1.0))
			_shake_time = _shake_total
		"handheld":
			_handheld = float(e.get("deg", 0.4))
		"cracks":
			_cracks_from = time
			_cracks_time = float(e.get("time", 1.5))
		"collapse":
			_collapse()
		"static":
			_static = float(e.get("amount", 1.0))
			_static_decay = float(e.get("decay", 1.0))
		"flash":
			_flash.color = Color(1, 1, 1, float(e.get("amount", 0.8)))
		"lens":
			_set_lens(float(e.get("dirt", 0.0)), float(e.get("crack", 0.0)), float(e.get("clean", 0.0)))
		"wipe":
			_wipe_from = time
			_wipe_to = time + float(e.get("time", 3.0))
		"arms":
			_arms_play(str(tl["arms"]["clips"].get(str(e.get("clip", "idle")), e.get("clip", "Idle"))))
		"rec":
			_rec_on = bool(e.get("on", true))
			_rec.visible = _rec_on
			_rec_info.visible = _rec_on
			if e.has("label"):
				tl["rec_label"] = str(e["label"])
		"environment":
			_we.environment = _env_room if str(e.get("name", "room")) == "room" else _env_forest
			_sun.visible = str(e.get("name", "room")) != "room"
		"carpet_steps":
			_approach_steps(int(e.get("count", 5)), float(e.get("interval", 0.55)), float(e.get("db", -12.0)))
		"end":
			_end()


func _arms_play(clip: String) -> void:
	if _arms_anim and _arms_anim.has_animation(clip):
		_arms_anim.play(clip)


## Куски земли становятся телами с физикой и падают в шахту вместе с камерой.
func _collapse() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for c in _chunks:
		var xf := c.global_transform
		var rb := RigidBody3D.new()
		rb.mass = 40.0
		_vp.add_child(rb)
		rb.global_transform = xf
		c.get_parent().remove_child(c)
		rb.add_child(c)
		c.transform = Transform3D.IDENTITY
		var cs := CollisionShape3D.new()
		cs.shape = c.mesh.create_convex_shape(true, true)
		rb.add_child(cs)
		rb.linear_velocity = Vector3(rng.randf_range(-0.4, 0.4), rng.randf_range(-1.5, 0.0), rng.randf_range(-0.4, 0.4))
		rb.angular_velocity = Vector3(rng.randf_range(-2, 2), rng.randf_range(-1, 1), rng.randf_range(-2, 2))
	for c in _cracks:
		c.visible = false


func _stream(file: String) -> AudioStream:
	var path := file if file.begins_with("res://") else DIR + "audio/" + file + ".ogg"
	if not ResourceLoader.exists(path):
		push_warning("Нет звука катсцены: " + path)
		return null
	return load(path)


func _play(file: String, db := 0.0, pitch := 1.0) -> void:
	var s := _stream(file)
	if s == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = db
	p.pitch_scale = pitch
	p.bus = &"SFX"
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)


func _ambient(file: String, db: float, fade: float) -> void:
	var s := _stream(file)
	if s == null:
		return
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = true
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = -60.0
	p.bus = &"SFX"
	add_child(p)
	p.play()
	create_tween().tween_property(p, "volume_db", db, fade)
	_ambience[file] = p


func _ambient_stop(file: String, fade: float) -> void:
	var p: AudioStreamPlayer = _ambience.get(file)
	if p == null:
		return
	_ambience.erase(file)
	var tw := create_tween()
	tw.tween_property(p, "volume_db", -60.0, fade)
	tw.tween_callback(p.queue_free)


func _approach_steps(count: int, interval: float, db: float) -> void:
	for i in count:
		get_tree().create_timer(interval * i, true, false, true).timeout.connect(func():
			if not _done:
				_play(CARPET_STEPS[i % CARPET_STEPS.size()], db + i * 1.5, randf_range(0.95, 1.05)))


func _end() -> void:
	if _done:
		return
	_done = true
	for k in _ambience.keys():
		_ambient_stop(k, 0.6)
	finished.emit()
