class_name RiftTear
extends Node3D
## Тело Прорехи: рваный разрыв (шейдер) и шесть рук, которые держатся за
## стены и пол. Разрыв открывается, дёргается от тока и прыгает по залу.

const ARMS := 6
const DARK := Color(0.16, 0.11, 0.22)

var size := 5.0:
	set(v):
		size = v
		if _quad:
			_quad.size = Vector2(v, v)
var grip := "room"            ## За что держатся руки: corridor / room / escape.
var look_to := Vector3.ZERO
var suck := 0.0
var _quad: QuadMesh
var _mat: ShaderMaterial
var _light: OmniLight3D
var _arms: Array[BoneArm] = []
var _plants: Array[Vector3] = []
var _arm_mat: StandardMaterial3D
var _open := 0.0
var _hurt := 0.0
var _t := 0.0
var _base := Vector3.ZERO
var _move: Tween
var _wind: GPUParticles3D


func setup(arena: Node3D) -> void:
	_base = position
	var mi := MeshInstance3D.new()
	_quad = QuadMesh.new()
	_quad.size = Vector2(size, size)
	mi.mesh = _quad
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://shaders/bosses/rift_tear.gdshader")
	_mat.set_shader_parameter("noise_tex", preload("res://assets/textures/noise_rgba.png"))
	_mat.set_shader_parameter("open", 0.0)
	_mat.set_shader_parameter("calm", 1.0 if Settings.calm() else 0.0)
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 8.0
	add_child(mi)
	_light = OmniLight3D.new()
	_light.light_color = Color(0.72, 0.5, 1.0)
	_light.omni_range = 13.0
	add_child(_light)
	_arm_mat = BoneArm.make_material(DARK, Color(0.05, 0.02, 0.10))
	for i in ARMS:
		var a := _new_arm()
		a.hand_scale = 1.1
		a.thick = 0.5
		a.tip = position
		arena.add_child(a)
		_arms.append(a)
		_plants.append(position)
	_wind = _make_wind()
	add_child(_wind)


func _new_arm() -> BoneArm:
	var a := BoneArm.new()
	a.material = _arm_mat
	return a


## Отдельная рука для ударов из стен и пола (добавлена в арену, скрыта).
func spare_arm() -> BoneArm:
	var a := _new_arm()
	a.visible = false
	get_parent().add_child(a)
	return a


func open_to(v: float, time: float) -> void:
	create_tween().tween_property(self, "_open", v, time).set_trans(Tween.TRANS_BACK)


func flinch(v := 1.0) -> void:
	_hurt = maxf(_hurt, v)


func place(p: Vector3) -> void:
	_base = p


## Мгновенно в новое место (раскрывается заново).
func warp(p: Vector3) -> void:
	if _move and _move.is_valid():
		_move.kill()
	_base = p
	position = p
	_open = 0.0
	open_to(1.0, 0.6)
	for i in ARMS:
		_arms[i].tip = p
		_plants[i] = p


## Закрыться и открыться у другой стены.
func move_to(p: Vector3) -> void:
	if _move and _move.is_valid():
		_move.kill()
	_move = create_tween()
	_move.tween_property(self, "_open", 0.0, 0.4)
	_move.tween_callback(func(): warp(p))
	Audio.play_3d("mon_rift_crack", global_position, get_parent(), 4.0, 0.7, 50.0)


func solid() -> bool:
	return _open > 0.7


func _process(delta: float) -> void:
	if _mat == null:
		return
	_t += delta
	_hurt = move_toward(_hurt, 0.0, delta * 0.45)
	var jit := Vector3(sin(_t * 1.3) * 0.08, sin(_t * 2.1) * 0.06, 0)
	if _hurt > 0.05:
		var k := 0.06 if Settings.calm() else 0.28
		jit += Vector3(sin(_t * 47.0), cos(_t * 39.0), 0) * k * _hurt
	position = _base + jit
	_mat.set_shader_parameter("open", _open * (1.0 + 0.06 * sin(_t * 3.0) + 0.25 * suck) * (1.0 - 0.45 * _hurt))
	_mat.set_shader_parameter("hurt", _hurt)
	_light.light_energy = (2.6 + 2.5 * suck + 4.0 * _hurt) * _open
	_wind.emitting = suck > 0.5
	for i in ARMS:
		_arm(i, delta)


func _arm(i: int, delta: float) -> void:
	var a := _arms[i]
	a.visible = _open > 0.35
	if not a.visible:
		a.tip = position
		_plants[i] = position
		return
	var s := -1.0 if i % 2 == 0 else 1.0
	var row := i / 2
	var view := look_to - position
	view.y = 0.0
	var fwd := view.normalized() if view.length() > 0.1 else Vector3(0, 0, 1)
	if grip == "corridor":
		fwd = Vector3(0, 0, -1)
	elif grip == "escape":
		fwd = Vector3(1, 0, 0)
	var side := Vector3(-fwd.z, 0, fwd.x) * s
	a.base = position + Vector3(0, (1 - row) * size * 0.20, 0) + side * 0.12
	var want: Vector3
	var dir: Vector3
	var palm: Vector3
	if grip == "room":
		# тянется к игроку, шевелит пальцами; при ударе током прижимается
		var reach := lerpf(size * 0.46, size * 0.25, _hurt) + 0.5 * suck
		want = position + side * reach * (0.9 - 0.12 * row) + Vector3(0, (1 - row) * size * 0.30 + sin(_t * 1.4 + i * 1.7) * 0.35, 0) + fwd * (1.1 + 0.5 * sin(_t * 0.9 + i))
		dir = (side * 0.8 + fwd * 0.7 + Vector3(0, 0.25 * (1 - row), 0)).normalized()
		palm = fwd
		a.tip = a.tip.lerp(want, 1.0 - exp(-4.0 * delta))
	else:
		# перехватывает стены и тянет разрыв вперёд
		var half := 2.45 if grip == "corridor" else 1.7
		var axis_mid := Vector3(0, 0, position.z) if grip == "corridor" else Vector3(position.x, 0, position.z)
		if (_plants[i] - position).dot(fwd) < 0.2 + 0.3 * row or _plants[i].distance_to(position) > 6.0:
			_plants[i] = axis_mid + side * half + fwd * (1.9 + 0.5 * ((i * 5) % 3)) + Vector3(0, 2.35 - row * 0.9, 0)
			Audio.play_3d("res://assets/audio/v2/oneshots/distant_knock_%d.ogg" % randi_range(1, 3), get_parent().to_global(_plants[i]), get_parent(), 2.0, randf_range(0.7, 0.9), 25.0)
		dir = (fwd + Vector3(0, 0.3 * (1 - row), 0)).normalized()
		palm = side
		a.tip = a.tip.lerp(_plants[i], 1.0 - exp(-16.0 * delta))
	a.bend = side * 0.5 + Vector3(0, 0.35 * (1 - row), 0)
	a.point = a.point.lerp(dir, 1.0 - exp(-8.0 * delta))
	a.palm = palm
	a.curl = 0.35 + 0.25 * sin(_t * 2.3 + i * 1.1) if grip == "room" else 0.3


## Пыль, летящая внутрь во время притяжения.
func _make_wind() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE_SURFACE
	pm.emission_sphere_radius = 11.0
	pm.gravity = Vector3.ZERO
	pm.radial_velocity_min = -10.0
	pm.radial_velocity_max = -7.0
	pm.scale_min = 0.5
	pm.scale_max = 1.5
	p.process_material = pm
	var b := BoxMesh.new()
	b.size = Vector3(0.03, 0.03, 0.16)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.8, 0.65, 1.0)
	b.material = m
	p.draw_pass_1 = b
	p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	b.size = Vector3(0.02, 0.22, 0.02)
	p.amount = 160
	p.lifetime = 1.2
	p.emitting = false
	p.visibility_aabb = AABB(Vector3(-13, -13, -13), Vector3(26, 26, 26))
	return p
