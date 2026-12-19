class_name Gate
extends Node3D
## Железная дверь-решётка перед выходом. Висит на петлях с левой стороны
## и распахивается в комнату, когда игрок тянет деревянный рычаг.
## Метод и сигнал называются raise / raised по старой памяти: их ждёт остальной код.

signal raised

const OPEN_ANGLE := -1.85   ## Насколько распахивается створка (радианы, внутрь комнаты).

var is_raised := false
var _model: Node3D
var _leaf: Node3D
var _body: AnimatableBody3D


func _ready() -> void:
	_model = Models.make("gate")
	add_child(_model)
	_leaf = Models.part(_model, "Leaf")
	# Коллизия едет вместе со створкой: открытая решётка тоже твёрдая.
	_body = AnimatableBody3D.new()
	_body.sync_to_physics = false
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(1.12, 2.2, 0.07)
	cs.shape = sh
	cs.position = Vector3(0.56, 1.1, 0)
	_body.add_child(cs)
	if _leaf:
		_leaf.add_child(_body)
	else:
		add_child(_body)
		cs.position = Vector3(0, 1.1, 0)


func raise() -> void:
	if is_raised:
		return
	is_raised = true
	var hinge := global_position + Vector3(-0.56, 1.1, 0)
	Sfx.play_at("items/lock_open", global_position + Vector3(0.45, 1.05, 0.1), self)
	var tw := create_tween()
	tw.tween_interval(0.35)
	tw.tween_callback(func():
		Audio.play_3d("doorOpen_2", hinge, self, 2.0, 0.55)
		Audio.play_3d("creak3", hinge, self, 0.0, 0.7))
	if _leaf:
		# Тяжёлая створка: сначала рывок, потом медленно доходит и чуть отскакивает.
		tw.tween_property(_leaf, "rotation:y", -0.12, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(_leaf, "rotation:y", OPEN_ANGLE, 1.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.tween_callback(func():
			Sfx.play_at("items/gate_stop", hinge, self))
		tw.tween_property(_leaf, "rotation:y", OPEN_ANGLE + 0.07, 0.18).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.tween_property(_leaf, "rotation:y", OPEN_ANGLE, 0.25).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(func(): raised.emit())
