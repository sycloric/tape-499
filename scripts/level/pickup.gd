class_name Pickup
extends Node3D
## Предмет или монеты, которые можно подобрать (в ящике тумбочки).

signal taken(pickup: Pickup)

var item_id := "money"   ## "money" или id предмета из Game.ITEMS
var amount := 1          ## Для монет — сколько монет.
var _model: Node3D
var _t := randf() * 10.0


func setup(id: String, count := 1) -> Pickup:
	item_id = id
	amount = count
	return self


func _ready() -> void:
	_model = Models.item(item_id)
	add_child(_model)
	match item_id:
		"lockpick", "key":
			_model.rotation = Vector3(-PI * 0.5, randf() * TAU, 0.0)
			_model.position.y = 0.01
		"nvg":
			_model.position.y = 0.03
		"flashlight_pro":
			_model.rotation = Vector3(-PI * 0.5, randf() * TAU, 0.0)
			_model.position.y = 0.03
		_:
			_model.rotation.y = randf() * TAU
			_model.position.y = 0.0
	var body := StaticBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	body.set_meta("interact_owner", self)
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.09
	cs.shape = sh
	cs.position.y = 0.04
	body.add_child(cs)
	add_child(body)


func can_interact() -> bool:
	return is_visible_in_tree()


## Звук подбора по предмету (остальные — items/item_pickup).
const PICKUP_SOUND := {
	"battery": "items/battery_pickup",
	"key": "items/key_pickup",
	"lockpick": "items/key_pickup",
	"vitamins": "items/pills_shake",
	"note": "items/note_pickup",
}


func get_prompt() -> String:
	if item_id == "money":
		return tr("ACT_TAKE_MONEY_FMT") % amount
	return tr("ACT_TAKE_FMT") % tr(Game.item_def(item_id).get("name", item_id))


func interact(_player: Node) -> void:
	if item_id == "money":
		Game.add_money(amount)
		Sfx.play("items/coin_pickup" if amount < 25 or randf() < 0.5 else "items/cash_pickup")
		get_tree().call_group("hud", "toast", tr("TOAST_MONEY_FMT") % amount)
	else:
		if not Game.add_item(item_id):
			Audio.ui("error", -4.0)
			get_tree().call_group("hud", "toast", tr("TOAST_BAG_FULL"))
			return
		Sfx.play(PICKUP_SOUND.get(item_id, "items/item_pickup"))
		get_tree().call_group("hud", "toast", tr("TOAST_GOT_FMT") % tr(Game.item_def(item_id)["name"]))
	taken.emit(self)
	queue_free()
