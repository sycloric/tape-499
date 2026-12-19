class_name RemotePlayer
extends Node3D
## Напарник по сети: фигура в куртке с фонариком, ник над головой, шаги.
## Позиция приходит 20 раз в секунду, между пакетами плавно догоняем.

const STEP_WALK := 0.52
const STEP_RUN := 0.34
const STEP_CROUCH := 0.7

var peer_id := 0
var nick := ""
var color := Color(1.0, 0.71, 0.28)
## Последнее состояние (см. NetSession.pack_state()).
var alive := true
var hidden_in_wardrobe := false
var room := -1
var hp := 100
var yaw := 0.0
var pitch := 0.0
var crouch := false
var sprint := false
var light_on := false
## За этим напарником сейчас смотрит мёртвый игрок: тело прячем, свет фонарика
## остаётся и идёт от глаз.
var first_person := false

var _target := Vector3.ZERO
var _have := false
var _speed := 0.0
var _prev := Vector3.ZERO
var _t := 0.0
var _step := 0.0
var _crouch_k := 0.0

var _rig: Node3D
var _torso: MeshInstance3D
var _head: MeshInstance3D
var _arm: Node3D
var _spot: SpotLight3D
var _lens_mat: StandardMaterial3D
var _label: Label3D


func _ready() -> void:
	_build()
	visible = false


func _mat(c: Color, rough := 0.85, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


func _mesh(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _build() -> void:
	_rig = Node3D.new()
	add_child(_rig)
	var coat := _mat(Color(0.16, 0.17, 0.15))
	var pants := _mat(Color(0.1, 0.1, 0.11))
	var skin := _mat(Color(0.62, 0.5, 0.42), 0.7)
	var accent := _mat(color.darkened(0.15), 0.6)
	# Ноги.
	for s: float in [-1.0, 1.0]:
		var leg := CapsuleMesh.new()
		leg.radius = 0.085
		leg.height = 0.86
		_mesh(_rig, leg, pants, Vector3(s * 0.1, 0.43, 0))
	# Куртка.
	var body := CapsuleMesh.new()
	body.radius = 0.23
	body.height = 0.82
	_torso = _mesh(_rig, body, coat, Vector3(0, 1.17, 0))
	# Полоса светоотражателя цветом игрока: видно в темноте, кто где.
	var band := CylinderMesh.new()
	band.top_radius = 0.236
	band.bottom_radius = 0.236
	band.height = 0.06
	var band_mat := _mat(color, 0.4)
	band_mat.emission_enabled = true
	band_mat.emission = color
	band_mat.emission_energy_multiplier = 0.6
	_mesh(_torso, band, band_mat, Vector3(0, 0.12, 0))
	# Рюкзак.
	var bag := BoxMesh.new()
	bag.size = Vector3(0.3, 0.36, 0.14)
	_mesh(_torso, bag, accent, Vector3(0, 0.08, 0.25))
	# Голова и капюшон.
	_head = _mesh(_rig, SphereMesh.new(), skin, Vector3(0, 1.66, 0))
	(_head.mesh as SphereMesh).radius = 0.12
	(_head.mesh as SphereMesh).height = 0.25
	var hood := SphereMesh.new()
	hood.radius = 0.145
	hood.height = 0.27
	_mesh(_head, hood, coat, Vector3(0, 0.025, 0.035))
	# Правая рука с фонариком.
	_arm = Node3D.new()
	_arm.position = Vector3(0.24, 1.42, -0.02)
	_rig.add_child(_arm)
	var sleeve := CapsuleMesh.new()
	sleeve.radius = 0.06
	sleeve.height = 0.5
	_mesh(_arm, sleeve, coat, Vector3(0, -0.05, -0.18), Vector3(PI * 0.5, 0, 0))
	var torch := CylinderMesh.new()
	torch.top_radius = 0.028
	torch.bottom_radius = 0.034
	torch.height = 0.2
	_mesh(_arm, torch, _mat(Color(0.12, 0.12, 0.12), 0.4, 0.6), Vector3(0, -0.05, -0.45), Vector3(PI * 0.5, 0, 0))
	_lens_mat = _mat(Color(0.9, 0.88, 0.8), 0.2)
	_lens_mat.emission_enabled = true
	_lens_mat.emission = Color(1.0, 0.92, 0.75)
	var lens := CylinderMesh.new()
	lens.top_radius = 0.03
	lens.bottom_radius = 0.03
	lens.height = 0.01
	_mesh(_arm, lens, _lens_mat, Vector3(0, -0.05, -0.555), Vector3(PI * 0.5, 0, 0))
	_spot = SpotLight3D.new()
	_spot.position = Vector3(0, -0.05, -0.57)
	_spot.light_color = Color(1.0, 0.93, 0.8)
	_spot.light_energy = 2.6
	_spot.spot_range = 16.0
	_spot.spot_angle = 24.0
	_spot.spot_attenuation = 1.4
	_spot.shadow_enabled = false
	_spot.light_specular = 0.2
	_arm.add_child(_spot)
	# Левая рука.
	var arm_l := CapsuleMesh.new()
	arm_l.radius = 0.06
	arm_l.height = 0.56
	_mesh(_rig, arm_l, coat, Vector3(-0.27, 1.17, 0), Vector3(0, 0, 0.12))
	for mi in _rig.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	# Ник над головой.
	_label = Label3D.new()
	_label.text = nick
	_label.font = load("res://assets/fonts/Oswald-Variable.ttf")
	_label.font_size = 56
	_label.pixel_size = 0.0035
	_label.outline_size = 10
	_label.outline_modulate = Color(0, 0, 0, 0.85)
	_label.modulate = color
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.position = Vector3(0, 2.08, 0)
	_label.no_depth_test = false
	_label.fixed_size = false
	add_child(_label)


func set_teammate(id: int, n: String, c: Color) -> void:
	peer_id = id
	nick = n
	color = c
	if _label:
		_label.text = n
		_label.modulate = c


## Состояние из сети: [x, y, z, yaw, pitch, флаги, комната, здоровье].
func apply_state(st: Array) -> void:
	if st.size() < 8:
		return
	var p := Vector3(st[0], st[1], st[2])
	yaw = st[3]
	pitch = st[4]
	var f := int(st[5])
	crouch = f & 1 != 0
	light_on = f & 2 != 0
	hidden_in_wardrobe = f & 4 != 0
	alive = f & 8 != 0
	sprint = f & 16 != 0
	room = int(st[6])
	hp = int(st[7])
	if not _have or p.distance_to(_target) > 6.0 or global_position.distance_to(p) > 6.0:
		global_position = p
		_prev = p
	_target = p
	_have = true


## Где сейчас стоит напарник (сглаженная позиция).
func feet() -> Vector3:
	return global_position


func _process(delta: float) -> void:
	if not _have:
		return
	_t += delta
	visible = alive and not hidden_in_wardrobe
	_rig.visible = not first_person
	_label.visible = not first_person
	var before := global_position
	global_position = global_position.lerp(_target, 1.0 - exp(-14.0 * delta))
	rotation.y = lerp_angle(rotation.y, yaw, 1.0 - exp(-16.0 * delta))
	var moved := Vector2(global_position.x - before.x, global_position.z - before.z).length()
	_speed = lerpf(_speed, moved / maxf(delta, 0.001), 1.0 - exp(-10.0 * delta))
	_crouch_k = move_toward(_crouch_k, 1.0 if crouch else 0.0, delta * 5.0)
	# Пригнуться: ниже и чуть вперёд.
	_rig.scale.y = lerpf(1.0, 0.68, _crouch_k)
	_rig.rotation.x = lerpf(0.0, -0.12, _crouch_k)
	_label.position.y = lerpf(2.08, 1.55, _crouch_k)
	# Покачивание при ходьбе.
	var walk := clampf(_speed / 3.5, 0.0, 1.4)
	var freq := 11.0 if sprint else 8.0
	_rig.position.y = absf(sin(_t * freq)) * 0.035 * walk
	_rig.rotation.z = sin(_t * freq) * 0.03 * walk
	if _head:
		_head.rotation.x = clampf(pitch, -1.2, 1.2) * 0.6
	if _arm:
		_arm.rotation.x = clampf(pitch, -1.3, 1.3) + sin(_t * freq) * 0.05 * walk
	# Фонарик напарника светит по-настоящему.
	_spot.visible = light_on and visible
	if first_person:
		_spot.global_position = global_position + Vector3(0, 1.55, 0)
		_spot.global_rotation = Vector3(pitch, yaw, 0)
	else:
		_spot.position = Vector3(0, -0.05, -0.57)
		_spot.rotation = Vector3.ZERO
	_lens_mat.emission_energy_multiplier = 3.0 if light_on else 0.0
	# Шаги.
	if visible and _speed > 0.6:
		_step -= delta
		if _step <= 0.0:
			_step = STEP_RUN if sprint else (STEP_CROUCH if crouch else STEP_WALK)
			_footstep()
	else:
		_step = 0.12


func _footstep() -> void:
	var action := "run" if sprint else ("crouch" if crouch else "walk")
	var surface := Sfx.surface_at(global_position)
	var ev := "footsteps/%s_%s" % [surface, action]
	if not Sfx.has(ev):
		ev = "footsteps/carpet_%s" % action
	if Sfx.has(ev):
		Sfx.play_at(ev, global_position + Vector3(0, 0.1, 0), get_parent(), {"vol": -3.0})
