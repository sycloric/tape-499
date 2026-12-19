class_name DrawerHandle
extends Node3D
## Область фасада ящика, на которую можно нажать.

var stand: Nightstand
var index := 0


func _ready() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	body.set_meta("interact_owner", self)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(Nightstand.W - 0.04, 0.24, 0.06)
	cs.shape = sh
	cs.position = Vector3(0, 0, 0.01)
	body.add_child(cs)
	add_child(body)


func can_interact() -> bool:
	return true


func get_prompt() -> String:
	return stand.drawer_prompt(index)


func interact(_player: Node) -> void:
	stand.use_drawer(index)
