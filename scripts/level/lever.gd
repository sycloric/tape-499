class_name GateLever
extends Node3D
## Рычаг на стене: поднимает решётку на выходной двери.
## Модель стоит на стене и смотрит в +Z.

signal pulled

var used := false
var _handle: Node3D


func _ready() -> void:
	var model := Models.make("lever")
	add_child(model)
	_handle = Models.part(model, "Handle")
	if _handle:
		_handle.rotation.x = -0.55
	var body := StaticBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	body.set_meta("interact_owner", self)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(0.3, 0.6, 0.25)
	cs.shape = sh
	cs.position = Vector3(0, 1.4, 0.12)
	body.add_child(cs)
	add_child(body)
	# Маленькая лампочка, чтобы рычаг было видно в полутьме.
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.55, 0.25)
	l.light_energy = 0.35
	l.omni_range = 1.6
	l.position = Vector3(0, 1.75, 0.35)
	add_child(l)


func can_interact() -> bool:
	return not used


func get_prompt() -> String:
	return tr("ACT_PULL_LEVER")


func interact(_player: Node) -> void:
	if used:
		return
	used = true
	Sfx.play_at("items/lever_pull", global_position + Vector3(0, 1.3, 0.2), self)
	var tw := create_tween()
	if _handle:
		tw.tween_property(_handle, "rotation:x", 2.1, 0.38).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(pulled.emit)
