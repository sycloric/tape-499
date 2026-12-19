class_name Wardrobe
extends Node3D
## Шкаф, в котором можно спрятаться от монстров. Сквозь жалюзи на дверцах
## видно комнату. Передняя сторона смотрит в +Z.

const W := 1.12
const D := 0.62
const H := 2.1

var occupied := false
var _swing: Tween
var _cycle := 0
## Онлайн: в шкафу сидит напарник (в один шкаф помещается только один).
var taken_by_remote := false
var _door_l: Node3D
var _door_r: Node3D


func _ready() -> void:
	add_to_group("wardrobes")
	var model := Models.make("wardrobe")
	add_child(model)
	_door_l = Models.part(model, "DoorL")
	_door_r = Models.part(model, "DoorR")
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(W, H, D)
	cs.shape = sh
	cs.position = Vector3(0, H * 0.5, 0)
	body.add_child(cs)
	add_child(body)
	var front := StaticBody3D.new()
	front.collision_layer = 2
	front.collision_mask = 0
	front.set_meta("interact_owner", self)
	var fcs := CollisionShape3D.new()
	var fsh := BoxShape3D.new()
	fsh.size = Vector3(W - 0.1, H - 0.3, 0.06)
	fcs.shape = fsh
	fcs.position = Vector3(0, H * 0.5, D * 0.5 + 0.03)
	front.add_child(fcs)
	add_child(front)


func can_interact() -> bool:
	return not occupied


func get_prompt() -> String:
	return tr("ACT_WARDROBE_TAKEN") if taken_by_remote else tr("ACT_HIDE")


func interact(player: Node) -> void:
	if taken_by_remote:
		# Занято: дверцы дёргаются, но не открываются.
		Audio.play_3d("el_door_locked", global_position + Vector3(0, 1.2, 0.3), self, -4.0, 1.2)
		return
	var game := get_tree().get_first_node_in_group("game")
	if game and not occupied:
		game.hide_in(self)


## Где стоит камера, когда игрок внутри (смотрит наружу).
func hide_transform() -> Transform3D:
	var local := Transform3D(Basis(Vector3.UP, PI), Vector3(0.168, 1.57, 0.035))
	return global_transform * local


## Куда выйти из шкафа.
func exit_position() -> Vector3:
	return global_transform * Vector3(0, 0.05, D * 0.5 + 0.75)


func swing(open: bool, time := 0.35) -> void:
	var a := deg_to_rad(95.0) if open else 0.0
	if _swing and _swing.is_valid():
		_swing.kill()
	_swing = create_tween().set_parallel().set_ease(Tween.EASE_OUT if open else Tween.EASE_IN_OUT)
	var tw := _swing
	if _door_l:
		tw.tween_property(_door_l, "rotation:y", -a, time).set_trans(Tween.TRANS_QUAD)
	if _door_r:
		tw.tween_property(_door_r, "rotation:y", a, time).set_trans(Tween.TRANS_QUAD)


## sound — событие Sfx на весь вход/выход (скрип, одежда, дверца).
## Без него — прежние звуки открытия и закрытия.
func open_for(seconds: float, sound := "") -> void:
	if sound != "":
		Sfx.play_at(sound, global_position + Vector3(0, 1.2, 0.3), self, {"occlude": false})
	else:
		Audio.play_3d("el_wardrobe_open", global_position + Vector3(0, 1.2, 0.3), self, 2.0, randf_range(0.95, 1.05))
	swing(true, 0.28)
	_cycle += 1
	var cycle := _cycle
	get_tree().create_timer(seconds, false).timeout.connect(func():
		if not is_instance_valid(self) or not is_inside_tree() or cycle != _cycle:
			return
		swing(false, 0.3)
		if sound == "":
			Audio.play_3d("el_wardrobe_close", global_position + Vector3(0, 1.2, 0.3), self, 2.0, randf_range(0.95, 1.05)))
