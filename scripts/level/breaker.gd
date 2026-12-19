class_name Breaker
extends Node3D
## Электрощиток с рубильником. Висит на стене, лицом в комнату (локальная +Z).
## Если needs_fuse, сначала нужно вставить найденный предохранитель.

signal powered

const OSWALD := preload("res://assets/fonts/Oswald-Variable.ttf")

var needs_fuse := false
var has_fuse := false
var is_on := false
var _lever: Node3D
var _lamp_mat: StandardMaterial3D
var _fuse_mesh: MeshInstance3D
var _label_fuse: Label3D
var _hum: AudioStreamPlayer3D
var _glow: OmniLight3D


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _ready() -> void:
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.46, 0.5, 0.47)
	steel.metallic = 0.7
	steel.roughness = 0.45
	steel.albedo_texture = preload("res://assets/textures/grime.png")
	steel.uv1_triplanar = true
	steel.uv1_scale = Vector3(1.5, 1.5, 1.5)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.08, 0.08, 0.08)
	dark.roughness = 0.7
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(0.7, 0.08, 0.05)
	red.roughness = 0.4
	var yellow := StandardMaterial3D.new()
	yellow.albedo_color = Color(0.9, 0.72, 0.1)
	yellow.roughness = 0.5

	# Корпус щитка, внутренняя панель и открытая дверца.
	_box(self, Vector3(0.56, 0.76, 0.14), Vector3(0, 1.35, 0.07), steel)
	_box(self, Vector3(0.48, 0.68, 0.01), Vector3(0, 1.35, 0.142), dark)
	var door_pivot := Node3D.new()
	door_pivot.position = Vector3(-0.28, 1.35, 0.145)
	door_pivot.rotation.y = deg_to_rad(-115.0)
	add_child(door_pivot)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.4, 0.43, 0.4)
	paint.roughness = 0.75
	paint.metallic = 0.15
	paint.albedo_texture = steel.albedo_texture
	paint.uv1_triplanar = true
	_box(door_pivot, Vector3(0.56, 0.76, 0.015), Vector3(0.28, 0, 0), paint)
	# Жёлто-чёрная предупреждающая полоса.
	for i in 5:
		_box(self, Vector3(0.09, 0.05, 0.004), Vector3(-0.2 + i * 0.1, 1.78, 0.142), yellow if i % 2 == 0 else dark)

	# Рычаг рубильника.
	_lever = Node3D.new()
	_lever.position = Vector3(0.1, 1.3, 0.16)
	_lever.rotation.x = deg_to_rad(40.0)
	add_child(_lever)
	_box(self, Vector3(0.12, 0.16, 0.05), Vector3(0.1, 1.3, 0.165), dark)
	_box(_lever, Vector3(0.03, 0.22, 0.03), Vector3(0, 0.11, 0.0), steel)
	_box(_lever, Vector3(0.09, 0.045, 0.045), Vector3(0, 0.23, 0.0), red)

	# Гнездо предохранителя.
	_box(self, Vector3(0.1, 0.18, 0.04), Vector3(-0.12, 1.3, 0.16), dark)
	_fuse_mesh = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.02
	cyl.bottom_radius = 0.02
	cyl.height = 0.13
	_fuse_mesh.mesh = cyl
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.9, 0.85, 0.7)
	fm.metallic = 0.3
	fm.roughness = 0.3
	_fuse_mesh.material_override = fm
	_fuse_mesh.position = Vector3(-0.12, 1.3, 0.18)
	_fuse_mesh.visible = false
	add_child(_fuse_mesh)

	# Индикатор питания.
	_lamp_mat = StandardMaterial3D.new()
	_lamp_mat.emission_enabled = true
	_lamp_mat.emission = Color(1.0, 0.15, 0.05)
	_lamp_mat.emission_energy_multiplier = 2.5
	_lamp_mat.albedo_color = Color(0.2, 0.02, 0.0)
	var sphere := SphereMesh.new()
	sphere.radius = 0.022
	sphere.height = 0.044
	var lamp := MeshInstance3D.new()
	lamp.mesh = sphere
	lamp.material_override = _lamp_mat
	lamp.position = Vector3(0.18, 1.6, 0.16)
	add_child(lamp)
	_glow = OmniLight3D.new()
	_glow.light_color = Color(1.0, 0.2, 0.08)
	_glow.light_energy = 0.12
	_glow.omni_range = 0.9
	_glow.light_specular = 0.0
	_glow.position = Vector3(0.18, 1.6, 0.3)
	add_child(_glow)

	var title := Label3D.new()
	title.text = tr("LBL_BREAKER")
	title.font = OSWALD
	title.font_size = 48
	title.pixel_size = 0.0012
	title.modulate = Color(0.85, 0.82, 0.7)
	title.outline_size = 0
	title.position = Vector3(0, 1.86, 0.15)
	title.shaded = true
	add_child(title)

	_label_fuse = Label3D.new()
	_label_fuse.text = tr("LBL_NO_FUSE")
	_label_fuse.font = OSWALD
	_label_fuse.font_size = 32
	_label_fuse.pixel_size = 0.001
	_label_fuse.modulate = Color(1.0, 0.35, 0.25)
	_label_fuse.outline_size = 0
	_label_fuse.position = Vector3(-0.12, 1.16, 0.15)
	_label_fuse.visible = needs_fuse
	add_child(_label_fuse)

	var body := StaticBody3D.new()
	body.set_meta("interact_owner", self)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.6, 0.8, 0.3)
	cs.shape = shape
	cs.position = Vector3(0, 1.35, 0.15)
	body.add_child(cs)
	add_child(body)

	_hum = AudioStreamPlayer3D.new()
	_hum.stream = load("res://assets/audio/ambience/electric_buzz.ogg")
	_hum.bus = &"SFX"
	_hum.volume_db = -14.0
	_hum.max_distance = 9.0
	_hum.unit_size = 1.5
	_hum.position = Vector3(0, 1.4, 0.2)
	add_child(_hum)
	_hum.play()


func set_needs_fuse(v: bool) -> void:
	needs_fuse = v
	if _label_fuse:
		_label_fuse.visible = v and not has_fuse


func can_interact() -> bool:
	return not is_on


func get_prompt() -> String:
	if needs_fuse and not has_fuse:
		var p := get_tree().get_first_node_in_group("player")
		if p and p.has_meta("has_fuse") and p.get_meta("has_fuse"):
			return tr("ACT_INSERT_FUSE")
		return tr("ACT_NO_FUSE")
	return tr("ACT_FLIP_BREAKER")


func interact(player: Node) -> void:
	if is_on:
		return
	if needs_fuse and not has_fuse:
		if player.has_meta("has_fuse") and player.get_meta("has_fuse"):
			player.set_meta("has_fuse", false)
			has_fuse = true
			_fuse_mesh.visible = true
			_label_fuse.visible = false
			Audio.play_3d("el_fuse_insert", global_position + Vector3(0, 1.3, 0.2), self, -2.0)
		else:
			Audio.play_3d("metalClick", global_position + Vector3(0, 1.3, 0.2), self, -4.0)
			var c := get_parent()
			if c and c.has_method("on_breaker_used_without_fuse"):
				c.on_breaker_used_without_fuse()
		return
	is_on = true
	Audio.play_3d("el_breaker_lever", global_position + Vector3(0, 1.3, 0.2), self, 0.0)
	var tw := create_tween()
	tw.tween_property(_lever, "rotation:x", deg_to_rad(-40.0), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		Audio.play_3d("lowFrequency_explosion_001", global_position + Vector3(0, 1.5, 0), self, -4.0, 0.7)
		Audio.play_3d("el_lights_on", global_position + Vector3(0, 2.4, 0), self, -2.0, 1.0, 45.0)
		_lamp_mat.emission = Color(0.2, 1.0, 0.3)
		_glow.light_color = Color(0.2, 1.0, 0.3)
		_hum.volume_db = -20.0
		powered.emit()
	)
