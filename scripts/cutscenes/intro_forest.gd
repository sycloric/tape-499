class_name IntroForestCutscene
extends Control
## Вступительная катсцена «в движке»: ночной лес, между стволами кто-то стоит,
## земля перестаёт держать и камера проваливается сквозь неё в подвал. Падает
## на пол, лежит, потом её плавно поднимают — самого человека в кадре нет.
##
## Всё, что можно заменить своим, лежит в res://assets/intro/:
##   intro_camera.glb  — путь камеры (пустышка CamRig, клип Intro);
##   intro_forest.glb  — лес, Watcher (силуэт), Void (пустота под землёй);
##   intro_timeline.json — когда что происходит.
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
var _watcher: Node3D
var _lamp: SpotLight3D       ## Накамерный свет.
var _lamp_energy := 0.0
var _flicker_from := -1.0
var _flicker_time := 0.0
var _forest: Node3D
var _streams := {}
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
	for event in _events:
		if event.has("file"):
			_stream(str(event["file"]))
	for step in STEP_FILES + CARPET_STEPS:
		_stream(step)
	_events.sort_custom(func(a, b): return float(a["t"]) < float(b["t"]))
	_cam_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_cam_anim.play(str(tl["camera"].get("clip", "Intro")))
	_process(0.0)


func _load_timeline() -> void:
	var f := FileAccess.open(DIR + "intro_timeline.json", FileAccess.READ)
	if f:
		var parsed = JSON.parse_string(f.get_as_text())
		if parsed is Dictionary:
			tl = parsed
	if tl.is_empty():
		push_error("intro_timeline.json не прочитан")
		tl = {"camera": {}, "events": []}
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
	# Окружение леса: почти ночь, холодный туман, луна за деревьями.
	_env_forest = Environment.new()
	var sky := Sky.new()
	var ps := ProceduralSkyMaterial.new()
	ps.sky_top_color = Color(0.03, 0.042, 0.06)
	ps.sky_horizon_color = Color(0.15, 0.195, 0.22)
	ps.ground_horizon_color = Color(0.03, 0.04, 0.045)
	ps.ground_bottom_color = Color(0.0, 0.0, 0.0)
	ps.sun_angle_max = 6.0
	sky.sky_material = ps
	_env_forest.background_mode = Environment.BG_SKY
	_env_forest.sky = sky
	_env_forest.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env_forest.ambient_light_energy = 2.0
	_env_forest.tonemap_mode = Environment.TONE_MAPPER_AGX
	_env_forest.fog_enabled = true
	_env_forest.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	_env_forest.fog_light_color = Color(0.17, 0.225, 0.25)
	_env_forest.fog_density = 0.05
	_env_forest.fog_sky_affect = 0.85
	_env_forest.volumetric_fog_density = 0.02
	_env_forest.volumetric_fog_albedo = Color(0.4, 0.48, 0.52)
	_env_forest.volumetric_fog_length = 40.0
	_env_forest.glow_enabled = true
	_env_forest.glow_intensity = 0.4
	_env_forest.adjustment_enabled = true
	_env_forest.adjustment_saturation = 0.62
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
	_sun.light_color = Color(0.6, 0.74, 0.9)
	_sun.light_energy = 0.9
	_sun.rotation_degrees = Vector3(-24, -158, 0)
	_sun.shadow_enabled = Settings.shadows_enabled()
	_sun.directional_shadow_max_distance = 40.0
	_vp.add_child(_sun)

	_forest = (load(DIR + "intro_forest.glb") as PackedScene).instantiate()
	_vp.add_child(_forest)
	_watcher = _forest.find_child("Watcher", true, false)
	if _watcher:
		_watcher.visible = false
	_texture_forest()
	_build_room()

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
	_lamp = SpotLight3D.new()
	_lamp.light_color = Color(1.0, 0.93, 0.8)
	_lamp.spot_range = 24.0
	_lamp.spot_angle = 44.0
	_lamp.spot_angle_attenuation = 0.8
	_lamp.position = Vector3(0.07, 0.09, 0.0)
	_lamp.shadow_enabled = Settings.shadows_enabled()
	_lamp.light_energy = 0.0
	_cam.add_child(_lamp)
	# Свет «от фонарика камеры» для рук и пола, когда камера в руках.
	var fill := OmniLight3D.new()
	fill.light_energy = 0.35
	fill.omni_range = 2.5
	fill.light_color = Color(1.0, 0.92, 0.8)
	fill.position = Vector3(0.2, 0.3, 0.1)
	_cam.add_child(fill)


## Шероховатость коры и земли: бесшовный шум с рельефом, без файлов текстур.
func _texture_forest() -> void:
	var specs := {"ForestFloor": [0.022, 0.55, 7.0], "PineBark": [0.05, 1.6, 9.0],
		"BirchBark": [0.03, 1.2, 4.0], "ShaftRock": [0.04, 1.0, 6.0]}
	for mi: MeshInstance3D in _forest.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if m == null:
				continue
			var id := m.resource_name
			if id == "ForestFloor":
				m.vertex_color_use_as_albedo = true
				m.cull_mode = BaseMaterial3D.CULL_BACK   # снизу сквозь землю виден лес
			if id == "VoidBlack":
				m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				m.disable_fog = true
				m.cull_mode = BaseMaterial3D.CULL_BACK
			if not specs.has(id) or m.albedo_texture != null:
				continue
			var s: Array = specs[id]
			var noise := FastNoiseLite.new()
			noise.frequency = s[0]
			noise.noise_type = FastNoiseLite.TYPE_PERLIN
			noise.fractal_octaves = 6
			noise.fractal_gain = 0.62
			noise.seed = hash(id)
			var ramp := Gradient.new()
			ramp.set_color(0, Color(0.45, 0.45, 0.45))
			ramp.set_color(1, Color(1.35, 1.32, 1.25))
			var tex := NoiseTexture2D.new()
			tex.width = 256
			tex.height = 256
			tex.seamless = true
			tex.noise = noise
			tex.color_ramp = ramp
			var bump := NoiseTexture2D.new()
			bump.width = 256
			bump.height = 256
			bump.seamless = true
			bump.noise = noise
			bump.as_normal_map = true
			bump.bump_strength = s[2]
			m.albedo_texture = tex
			m.normal_enabled = true
			m.normal_texture = bump
			m.uv1_triplanar = true
			m.uv1_world_triplanar = true
			m.uv1_scale = Vector3(s[1], s[1] * (0.35 if id == "PineBark" else 1.0), s[1])


## Подвал — комната первой зоны (жёлтые офисы). Потолок цел: герой прошёл сквозь него.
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
	g.flat("carpet", x0, zb, x1, zf, 0.0, true)
	g.flat("ceiling", x0, zb, x1, zf, h, false)
	# Стены (дверь — в стене впереди, со стороны +Z).
	var dw := 1.06
	g.wall_x_with_holes("wall", x0, x1, zf, h, -1.0, [[0.0, dw, 2.15]])
	g.hole_jambs("wall", 0.0, dw, 2.15, zf - 0.1)
	g.wall_x_with_holes("wall", x0, x1, zb, h, 1.0, [])
	g.wall("wall", Vector2(x0, zf), Vector2(x0, zb), 0.0, h, Vector3.RIGHT)
	g.wall("wall", Vector2(x1, zb), Vector2(x1, zf), 0.0, h, Vector3.LEFT)
	g.commit(room, mats, true)
	# Дверь с номером 000 впереди — та, с которой начинается игра.
	var casing := Models.make("door_casing")
	casing.position = Vector3(0, 0, zf - 0.113)
	casing.rotation.y = PI
	room.add_child(casing)
	var door := Models.make("door")
	door.position = Vector3(0.47,0,zf - 0.061)
	door.rotation.y = PI
	room.add_child(door)
	var plaque := MeshInstance3D.new()
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.59,0.42,0.19)
	brass.metallic = 0.62
	brass.roughness = 0.4
	var panel := BoxMesh.new()
	panel.size = Vector3(0.31,0.13,0.012)
	plaque.mesh = panel
	plaque.material_override = brass
	plaque.position = Vector3(0,1.68,zf-0.102)
	room.add_child(plaque)
	var plate := Label3D.new()
	plate.text = "000"
	plate.font = preload("res://assets/fonts/Oswald-Variable.ttf")
	plate.font_size = 64
	plate.pixel_size = 0.0018
	plate.modulate = Color(0.08, 0.05, 0.025)
	plate.outline_size = 0
	plate.position = Vector3(0, 1.68, zf - 0.112)
	plate.rotation.y = PI
	room.add_child(plate)
	# Лампы, как в игре.
	var col: Color = mats["light_color"]
	var k := 0
	for z in [-23.4, -26.4, -29.6, -32.6]:
		for x in [-2.2, 2.2]:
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
	_cam_anim.advance(delta)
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
			bob = Vector3(cos(ph) * amp * 0.6, -(0.5 - 0.5*cos(ph*2.0)) * amp, 0)
	_prev_pos = pos
	var basis := xf.basis
	# Рука оператора: мелкое дрожание и тряска от событий.
	var t := time
	var hand := deg_to_rad(_handheld)
	var shake := _shake * (_shake_time / maxf(_shake_total, 0.001)) if _shake_time > 0.0 else 0.0
	if Settings.calm():
		shake *= 0.1
		hand *= 0.25
		bob *= 0.2
	var rx := _noise.get_noise_2d(t * 1.3, 10.0) * hand + randf_range(-1, 1) * shake * 0.03
	var ry := _noise.get_noise_2d(t * 1.1, 40.0) * hand + randf_range(-1, 1) * shake * 0.03
	var rz := _noise.get_noise_2d(t * 0.7, 80.0) * hand * 0.6 + randf_range(-1, 1) * shake * 0.02
	basis = basis * Basis.from_euler(Vector3(rx, ry, rz))
	_cam.global_transform = Transform3D(basis.orthonormalized(), pos + basis * bob + Vector3(0, randf_range(-1, 1) * shake * 0.02, 0))


func _update_effects(delta: float) -> void:
	if _shake_time > 0.0:
		_shake_time -= delta
	_static = maxf(0.0, _static - delta / maxf(_static_decay, 0.05))
	_lens_mat.set_shader_parameter("noise_amount", _static)
	if _flash.color.a > 0.0:
		_flash.color.a = maxf(0.0, _flash.color.a - delta * 2.5)
	# Накамерный свет: мигание, а в щадящем режиме — плавное затухание.
	var k := 1.0
	if _flicker_from >= 0.0:
		var f := (time - _flicker_from) / _flicker_time
		if f >= 1.0:
			_flicker_from = -1.0
		elif Settings.calm():
			k = absf(2.0 * f - 1.0)
		else:
			k = 0.0 if absf(f - 0.5) < 0.2 else (1.0 if _noise.get_noise_1d(time * 60.0) > -0.05 else 0.12)
	_lamp.light_energy = _lamp_energy * k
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
		"lamp":
			_lamp_energy = float(e.get("energy", 0.0))
		"flicker":
			_flicker_from = time
			_flicker_time = float(e.get("time", 0.8))
		"watcher":
			if _watcher:
				_watcher.visible = e.has("at")
				if e.has("at"):
					_watcher.global_position = Vector3(float(e["at"][0]), 0.0, float(e["at"][1]))
					var c := _cam.global_position
					_watcher.look_at(Vector3(c.x, 0.0, c.z), Vector3.UP)
		"dread":
			var tw := create_tween().set_parallel()
			tw.tween_property(_env_forest, "fog_density", float(e.get("fog", 0.08)), float(e.get("time", 8.0)))
			tw.tween_property(_env_forest, "ambient_light_energy", float(e.get("ambient", 0.7)), float(e.get("time", 8.0)))
			tw.tween_property(_sun, "light_energy", float(e.get("moon", 0.2)), float(e.get("time", 8.0)))
		"static":
			_static = float(e.get("amount", 1.0)) * (0.15 if Settings.calm() else 1.0)
			_static_decay = float(e.get("decay", 1.0))
		"flash":
			_flash.color = Color(1, 1, 1, 0.08 if Settings.calm() else float(e.get("amount", 0.8)))
		"lens":
			_set_lens(float(e.get("dirt", 0.0)), float(e.get("crack", 0.0)), float(e.get("clean", 0.0)))
		"lens_clear":   # грязь осыпается, пока камеру поднимают
			create_tween().tween_method(func(v: float): _lens_mat.set_shader_parameter("dirt", v), 1.0, 0.0, float(e.get("time", 2.5)))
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


func _stream(file: String) -> AudioStream:
	var path := file if file.begins_with("res://") else DIR + "audio/" + file + ".ogg"
	if not ResourceLoader.exists(path):
		push_warning("Нет звука катсцены: " + path)
		return null
	if not _streams.has(path):
		_streams[path] = load(path)
	return _streams[path]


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
		s = s.duplicate()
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
