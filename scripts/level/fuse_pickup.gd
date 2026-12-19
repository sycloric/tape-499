class_name FusePickup
extends Node3D
## Предохранитель на ящике: слабо светится, чтобы его можно было найти с фонариком.

var _t := 0.0
var _mesh: Node3D


func _ready() -> void:
	_mesh = Node3D.new()
	add_child(_mesh)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.85, 0.8, 0.65)
	glass.metallic = 0.2
	glass.roughness = 0.25
	glass.emission_enabled = true
	glass.emission = Color(1.0, 0.75, 0.35)
	glass.emission_energy_multiplier = 0.35
	var cap := StandardMaterial3D.new()
	cap.albedo_color = Color(0.75, 0.6, 0.3)
	cap.metallic = 0.9
	cap.roughness = 0.3
	var body := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.028
	cyl.bottom_radius = 0.028
	cyl.height = 0.12
	body.mesh = cyl
	body.material_override = glass
	_mesh.add_child(body)
	for s in [-1.0, 1.0]:
		var c := MeshInstance3D.new()
		var cc := CylinderMesh.new()
		cc.top_radius = 0.032
		cc.bottom_radius = 0.032
		cc.height = 0.03
		c.mesh = cc
		c.material_override = cap
		c.position.y = s * 0.07
		_mesh.add_child(c)
	_mesh.rotation.z = PI * 0.5
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.7, 0.3)
	light.light_energy = 0.25
	light.omni_range = 1.4
	light.position.y = 0.15
	add_child(light)
	var sb := StaticBody3D.new()
	sb.set_meta("interact_owner", self)
	sb.collision_layer = 2
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(0.35, 0.25, 0.35)
	cs.shape = sh
	sb.add_child(cs)
	add_child(sb)


func _process(delta: float) -> void:
	_t += delta
	_mesh.position.y = 0.04 + sin(_t * 2.0) * 0.01
	_mesh.rotation.y = _t * 0.6


func can_interact() -> bool:
	return true


func get_prompt() -> String:
	return tr("ACT_TAKE_FUSE")


func interact(player: Node) -> void:
	player.set_meta("has_fuse", true)
	Audio.play_3d("metalClick", global_position, get_parent(), 0.0, 1.3)
	Audio.ui("confirm", -8.0)
	var chamber := get_parent()
	if chamber and chamber.has_method("on_fuse_taken"):
		chamber.on_fuse_taken()
	queue_free()
