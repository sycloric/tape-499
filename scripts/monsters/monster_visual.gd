class_name MonsterVisual
extends Node3D
## Рисованный 2D-монстр в 3D: кадры анимации из атласа (нарисованы и
## анимированы в Blender), шейдер с глитчем, дымом и расслоением цвета,
## частицы (искры, туман, пыль) и свечение вокруг.

signal clip_finished(clip: String)

const SHADER := preload("res://shaders/monsters/monster_sprite.gdshader")
const NOISE := preload("res://assets/textures/noise_rgba.png")

## Цвет свечения и тип частиц у каждого монстра.
const LOOKS := {
	"draft": {"glow": Color(0.7, 0.82, 1.0), "edge": Color(0.6, 0.8, 1.0), "particles": "mist", "fixed_y": false},
	"echo": {"glow": Color(0.3, 0.95, 0.9), "edge": Color(0.3, 1.0, 0.9), "particles": "mist", "fixed_y": false},
	"rage": {"glow": Color(1.0, 0.25, 0.06), "edge": Color(1.0, 0.4, 0.1), "particles": "embers", "fixed_y": true},
	"mannequin": {"glow": Color(1.0, 0.92, 0.8), "edge": Color(0.9, 0.85, 0.7), "particles": "dust", "fixed_y": true},
	"tenant": {"glow": Color(0.55, 0.85, 0.55), "edge": Color(0.5, 0.9, 0.5), "particles": "dust", "fixed_y": true},
	"puppeteer": {"glow": Color(1.0, 0.12, 0.08), "edge": Color(1.0, 0.2, 0.1), "particles": "embers", "fixed_y": true},
	"concierge": {"glow": Color(1.0, 0.82, 0.45), "edge": Color(1.0, 0.75, 0.3), "particles": "embers", "fixed_y": true},
	"rift": {"glow": Color(0.75, 0.5, 1.0), "edge": Color(0.9, 0.7, 1.0), "particles": "mist", "fixed_y": true},
	"changeling": {"glow": Color(1.0, 0.12, 0.06), "edge": Color(1.0, 0.25, 0.12), "particles": "embers", "fixed_y": true},
	# Лавочник Отто: не монстр — без случайных глитчей, тёплая пыль вокруг.
	"keeper": {"glow": Color(1.0, 0.78, 0.5), "edge": Color(1.0, 0.8, 0.5), "particles": "dust", "fixed_y": true, "calm": true},
}

var id := "draft"
var height := 2.3           ## Высота всего кадра в метрах.
var clip := ""
var fps := 12.0
var glitch := 0.15
var smear := 0.0
var glow_energy := 1.4
var light: OmniLight3D
var particles: GPUParticles3D
var _mesh: MeshInstance3D
var _mat: ShaderMaterial
var _body: Node3D
var _mask: Node3D
var _left: Node3D
var _right: Node3D
var _pieces: Array[Node] = []
var _clock := 0.0
var _frame := 0.0
var _info := {}
var _loop := true
var _done := false
var _seed := randf() * 100.0
var _spike := 0.0


func _ready() -> void:
	var look: Dictionary = LOOKS.get(id, LOOKS["draft"])
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("noise_tex", NOISE)
	_mat.set_shader_parameter("fixed_y", look["fixed_y"])
	_mat.set_shader_parameter("edge_color", look["edge"])
	_mat.set_shader_parameter("seed", _seed)
	if look.get("calm", false) or Settings.calm():
		_mat.set_shader_parameter("drops", 0.0)
	var q := QuadMesh.new()
	q.size = Vector2(height, height)
	_mesh = MeshInstance3D.new()
	_mesh.mesh = q
	_mesh.material_override = _mat
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Шейдер сам поворачивает к камере — не даём отсечь по рамке.
	_mesh.extra_cull_margin = height
	add_child(_mesh)
	if id in ["mannequin", "puppeteer"] and get_parent() is Monster:
		var model := "effigy" if id == "mannequin" else "marionette"
		_body = Models.make(model)
		add_child(_body)
		_body.position.y = -1.05 if id == "mannequin" else -1.29
		_mask = Models.part(_body,"Mask")
		_left = Models.part(_body,"ArmL")
		_right = Models.part(_body,"ArmR")
		_pieces = _body.find_children("*","MeshInstance3D",true,false)
		_mesh.hide()
		_face_view()
	light = OmniLight3D.new()
	light.light_color = look["glow"]
	light.light_energy = glow_energy
	light.omni_range = 6.5
	light.shadow_enabled = false
	add_child(light)
	particles = _make_particles(look["particles"], look["glow"])
	add_child(particles)
	if clip == "":
		play("idle" if MonsterAtlas.has_clip(id, "idle") else MonsterAtlas.first_clip(id))


func play(clip_name: String, restart := true) -> void:
	if not MonsterAtlas.has_clip(id, clip_name):
		return
	if clip_name == clip and not restart:
		return
	clip = clip_name
	_info = MonsterAtlas.clip(id, clip_name)
	_loop = _info.get("loop", true)
	fps = _info.get("fps", 12.0)
	_frame = 0.0
	_done = false
	if _body:
		return
	_mat.set_shader_parameter("atlas", load(_info["path"]))
	_mat.set_shader_parameter("cols", _info["cols"])
	_mat.set_shader_parameter("rows", _info["rows"])
	_mat.set_shader_parameter("frame", 0)


## Показать конкретный кадр (для манекена: позы без анимации).
func set_frame(i: int) -> void:
	if _body and id == "mannequin":
		_face_view()
		var pose: Vector3 = [Vector3(-0.2,-0.12,0.12),Vector3(0.51,-1.28,0.32),Vector3(-0.49,-0.17,1.12),Vector3(0.17,-0.72,0.84),Vector3(-0.78,-0.43,0.12)][i % 5]
		_mask.rotation = Vector3(-0.15,0.11*sin(float(i)),pose.x)
		_left.rotation = Vector3(-0.21,0,pose.y)
		_right.rotation = Vector3(-0.34,0,pose.z)
	_frame = float(i)
	_mat.set_shader_parameter("frame", i)


## Остаточное изображение (след): копия текущего кадра в мире, тает за time секунд.
func make_afterimage(parent: Node, alpha := 0.5, time := 0.45, tint := Color(1, 1, 1)) -> void:
	if _info.is_empty() or parent == null:
		return
	var m := MeshInstance3D.new()
	m.mesh = _mesh.mesh
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.extra_cull_margin = height
	var mat := _mat.duplicate() as ShaderMaterial
	mat.set_shader_parameter("frame", int(_frame))
	mat.set_shader_parameter("alpha_mul", alpha)
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("smear", 0.0)
	mat.set_shader_parameter("glitch", 0.25)
	m.material_override = mat
	parent.add_child(m)
	m.global_transform = _mesh.global_transform
	var tw := m.create_tween()
	tw.tween_method(func(v: float): mat.set_shader_parameter("alpha_mul", v), alpha, 0.0, time)
	tw.parallel().tween_property(m, "scale", Vector3.ONE * 1.08, time)
	tw.tween_callback(m.queue_free)


func frame_count() -> int:
	return int(_info.get("frames", 1))


## Короткий сильный глитч (появление, удар, испуг).
func spike(amount := 1.0) -> void:
	_spike = maxf(_spike, amount)


func set_alpha(a: float) -> void:
	_mat.set_shader_parameter("alpha_mul", a)


func _face_view() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera:
		var d := camera.global_position - global_position
		_body.rotation.y = atan2(d.x,d.z)


func set_dissolve(v: float) -> void:
	if _body:
		_body.visible = v < 0.995
		for part in _pieces:
			part.transparency = v
	_mat.set_shader_parameter("dissolve", v)


func set_tint(c: Color) -> void:
	_mat.set_shader_parameter("tint", c)


## Яркость рисунка (по умолчанию 1.15 в шейдере).
func set_brightness(v: float) -> void:
	_mat.set_shader_parameter("brightness", v)


func set_paused(p: bool) -> void:
	set_process(not p)


func _process(delta: float) -> void:
	if _body and id == "puppeteer":
		_clock += delta
		_face_view()
		var alert := clip == "tremble"
		var shake := (0.028 if Settings.calm() else 0.103) if alert else 0.0
		var beat := sin(_clock*2.3)
		_body.position.y = -1.29 + beat*0.041
		_left.rotation.x = -0.17 + sin(_clock*2.7)*0.13 + shake*sin(_clock*39.0)
		_right.rotation.x = -0.16 - beat*0.15 + shake*cos(_clock*36.0)
		_mask.rotation = Vector3(-0.18 if alert else 0.07,beat*0.23,0.22*cos(_clock*1.34)+shake*sin(_clock*33.0))
		light.light_energy = glow_energy * (1.2 if alert else 0.61+beat*0.1)
		return
	if _info.is_empty():
		return
	var prev := int(_frame)
	var n := int(_info.get("frames", 1))
	if not _done and fps > 0.0:
		_frame += delta * fps
		if _frame >= n:
			if _loop:
				_frame = fmod(_frame, n)
			else:
				_frame = n - 1
				_done = true
				clip_finished.emit(clip)
	if int(_frame) != prev:
		_mat.set_shader_parameter("frame", int(_frame))
	_spike = move_toward(_spike, 0.0, delta * 2.5)
	var calm: bool = LOOKS.get(id, {}).get("calm", false)
	var g := clampf(glitch + _spike + (0.5 if not calm and randf() < 0.01 else 0.0), 0.0, 1.0)
	var pulse := 0.017
	if Settings.calm():  # щадящий режим: без случайных срывов, свечение «дышит» медленно
		g = minf(glitch, 0.05)
		pulse = 0.004
	_mat.set_shader_parameter("glitch", g)
	_mat.set_shader_parameter("smear", smear)
	light.light_energy = glow_energy * (0.85 + 0.25 * sin(Time.get_ticks_msec() * pulse + _seed)) * (1.0 if Settings.calm() else 1.0 + _spike)


func _make_particles(kind: String, col: Color) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(height * 0.3, height * 0.4, 0.25)
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	dm.vertex_color_use_as_albedo = true
	dm.albedo_texture = preload("res://assets/textures/noise_rgba.png") if kind == "mist" else null
	var q := QuadMesh.new()
	match kind:
		"embers":
			p.amount = 48
			p.lifetime = 1.8
			pm.direction = Vector3(0, 1, 0)
			pm.spread = 35.0
			pm.initial_velocity_min = 0.4
			pm.initial_velocity_max = 1.4
			pm.gravity = Vector3(0, 0.6, 0)
			pm.scale_min = 0.6
			pm.scale_max = 1.4
			pm.color = col * 2.5
			q.size = Vector2(0.03, 0.03)
			dm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		"mist":
			p.amount = 22
			p.lifetime = 2.6
			pm.direction = Vector3(0, 0.2, 0)
			pm.spread = 180.0
			pm.initial_velocity_min = 0.1
			pm.initial_velocity_max = 0.5
			pm.gravity = Vector3.ZERO
			pm.scale_min = 0.8
			pm.scale_max = 2.0
			var c := col
			c.a = 0.12
			pm.color = c
			q.size = Vector2(0.9, 0.9)
		_:
			p.amount = 30
			p.lifetime = 3.0
			pm.direction = Vector3(0, -1, 0)
			pm.spread = 60.0
			pm.initial_velocity_min = 0.05
			pm.initial_velocity_max = 0.2
			pm.gravity = Vector3(0, -0.15, 0)
			pm.scale_min = 0.5
			pm.scale_max = 1.2
			pm.color = Color(col.r, col.g, col.b, 0.5)
			q.size = Vector2(0.018, 0.018)
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0))
	ramp.add_point(0.2, Color(1, 1, 1, 1))
	ramp.set_color(ramp.get_point_count() - 1, Color(1, 1, 1, 0))
	var gt := GradientTexture1D.new()
	gt.gradient = ramp
	pm.color_ramp = gt
	q.material = dm
	p.process_material = pm
	p.draw_pass_1 = q
	p.fixed_fps = 24
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-4, -4, -4), Vector3(8, 8, 8))
	return p
