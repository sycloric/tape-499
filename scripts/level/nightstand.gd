class_name Nightstand
extends Node3D
## Тумбочка с двумя ящиками. Может быть заперта на навесной замок:
## тогда её открывают отмычкой (миниигра). В ящиках бывают монеты и вещи.
## Передняя сторона смотрит в +Z.

const W := 0.52
const D := 0.42
const H := 0.62
const SLIDE := 0.27

var locked := false
## Что лежит в ящиках: [[{"id":..,"amount":..}, …], […]]
var contents: Array = [[], []]

var _drawers: Array[Node3D] = []
var _open := [false, false]
var _padlock: Node3D
var _closed_z := [0.0, 0.0]


func _ready() -> void:
	var model := Models.make("nightstand")
	add_child(model)
	_drawers.append(Models.part(model, "DrawerTop"))
	_drawers.append(Models.part(model, "DrawerBottom"))
	_padlock = Models.part(model, "Padlock")
	if _padlock:
		_padlock.visible = locked
	# Корпус — обычная преграда.
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(W, H, D)
	cs.shape = sh
	cs.position = Vector3(0, H * 0.5, 0)
	body.add_child(cs)
	add_child(body)
	for i in _drawers.size():
		var d := _drawers[i]
		if d == null:
			continue
		_closed_z[i] = d.position.z
		var handle := DrawerHandle.new()
		handle.stand = self
		handle.index = i
		d.add_child(handle)


func is_open(i: int) -> bool:
	return _open[i]


func drawer_prompt(i: int) -> String:
	if locked:
		return tr("ACT_UNLOCK_PICK") if Game.has_item("lockpick") else tr("ACT_LOCKED_DRAWER")
	return tr("ACT_CLOSE_DRAWER") if _open[i] else tr("ACT_OPEN_DRAWER")


func use_drawer(i: int) -> void:
	if locked:
		if Game.has_item("lockpick"):
			var game := get_tree().get_first_node_in_group("game")
			if game:
				game.start_lockpick(func(ok: bool): if ok: unlock())
		else:
			Sfx.play_at("items/drawer_locked", global_position + Vector3(0, 0.5, 0), self)
			var tw := create_tween()
			tw.tween_property(_drawers[0], "position:z", _closed_z[0] + 0.012, 0.05)
			tw.tween_property(_drawers[0], "position:z", _closed_z[0], 0.1)
			get_tree().call_group("hud", "toast", tr("TOAST_NEED_LOCKPICK"))
		return
	if _open[i]:
		_close(i)
	else:
		_open_drawer(i)


func _open_drawer(i: int) -> void:
	_open[i] = true
	var d := _drawers[i]
	Sfx.play_at("items/drawer_open", global_position + Vector3(0, 0.4, 0.3), self)
	create_tween().tween_property(d, "position:z", _closed_z[i] + SLIDE, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if contents[i] is Array and not (contents[i] as Array).is_empty():
		var items: Array = contents[i]
		contents[i] = []
		get_tree().create_timer(0.3).timeout.connect(func(): Sfx.play("items/drawer_rummage"))
		var n := items.size()
		for k in n:
			var it: Dictionary = items[k]
			var p := Pickup.new().setup(it["id"], int(it.get("amount", 1)))
			# Ящик открывается вперёд (+Z), его дно — внутри, ближе к фасаду.
			p.position = Vector3((k - (n - 1) * 0.5) * 0.13, -0.095, -0.11)
			d.add_child(p)


func _close(i: int) -> void:
	_open[i] = false
	Sfx.play_at("items/drawer_close", global_position + Vector3(0, 0.4, 0.3), self)
	create_tween().tween_property(_drawers[i], "position:z", _closed_z[i], 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func unlock() -> void:
	locked = false
	Sfx.play_at("items/lock_open", global_position + Vector3(0, 0.5, 0.3), self)
	if _padlock:
		var tw := create_tween()
		tw.tween_property(_padlock, "position:y", _padlock.position.y - 0.04, 0.12)
		tw.tween_property(_padlock, "position", _padlock.position + Vector3(0.05, -0.55, 0.12), 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(_padlock.hide)
	_open_drawer(0)
