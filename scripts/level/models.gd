class_name Models
extends RefCounted
## Модели из Blender (assets/models/*.glb, исходник — tools/blender/models.py).

const SCENES := {
	"effigy": preload("res://assets/models/effigy.glb"),
	"marionette": preload("res://assets/models/marionette.glb"),
	"chest_iron": preload("res://assets/models/chest_iron.glb"),
	"chest_wood": preload("res://assets/models/chest_wood.glb"),
	"pz_bells": preload("res://assets/models/pz_bells.glb"),
	"pz_ecg": preload("res://assets/models/pz_ecg.glb"),
	"pz_keypad": preload("res://assets/models/pz_keypad.glb"),
	"pz_medcab": preload("res://assets/models/pz_medcab.glb"),
	"pz_pipes": preload("res://assets/models/pz_pipes.glb"),
	"pz_runes": preload("res://assets/models/pz_runes.glb"),
	"pz_safe": preload("res://assets/models/pz_safe.glb"),
	"pz_switchboard": preload("res://assets/models/pz_switchboard.glb"),
	"pz_valves": preload("res://assets/models/pz_valves.glb"),
	"pz_wirebox": preload("res://assets/models/pz_wirebox.glb"),

	"nightstand": preload("res://assets/models/nightstand.glb"),
	"wardrobe": preload("res://assets/models/wardrobe.glb"),
	"lever": preload("res://assets/models/lever.glb"),
	"gate": preload("res://assets/models/gate.glb"),
	"padlock": preload("res://assets/models/padlock.glb"),
	"lockpick": preload("res://assets/models/lockpick.glb"),
	"battery": preload("res://assets/models/battery.glb"),
	"vitamins": preload("res://assets/models/vitamins.glb"),
	"nvg": preload("res://assets/models/nvg.glb"),
	"key": preload("res://assets/models/key.glb"),
	"coins": preload("res://assets/models/coins.glb"),
	"flashlight_pro": preload("res://assets/models/flashlight_pro.glb"),
	"shop_counter": preload("res://assets/models/shop_counter.glb"),
	# Двери (исходник — tools/blender/door_models.py)
	"door": preload("res://assets/models/door.glb"),
	"door_casing": preload("res://assets/models/door_casing.glb"),
	# Коробки (исходник — tools/blender/prop_models.py)
	"crate_closed": preload("res://assets/models/crate_closed.glb"),
	"crate_open": preload("res://assets/models/crate_open.glb"),
	"breaker_box": preload("res://assets/models/breaker_box.glb"),
	# Лавка Отто (исходник — tools/blender/shop_models.py)
	"shop_booth": preload("res://assets/models/shop_booth.glb"),
	"shop_lamp": preload("res://assets/models/shop_lamp.glb"),
	"shop_bell": preload("res://assets/models/shop_bell.glb"),
	"shop_register": preload("res://assets/models/shop_register.glb"),
	"shop_tag": preload("res://assets/models/shop_tag.glb"),
	"shop_plinth": preload("res://assets/models/shop_plinth.glb"),
	"shop_rug": preload("res://assets/models/shop_rug.glb"),
	"shop_junk": preload("res://assets/models/shop_junk.glb"),
	# Боссы (исходник — tools/blender/boss_models.py)
	"boss_concierge": preload("res://assets/models/boss_concierge.glb"),
	"boss_chandelier": preload("res://assets/models/boss_chandelier.glb"),
	"boss_cart": preload("res://assets/models/boss_cart.glb"),
	"bone_segment": preload("res://assets/models/bone_segment.glb"),
	"bone_hand": preload("res://assets/models/bone_hand.glb"),
}
const FLASHLIGHT := preload("res://scenes/flashlight.tscn")

## Насколько увеличить мелкий предмет, чтобы его было видно в ящике и в руке.
const ITEM_SCALE := {
	"lockpick": 1.7, "battery": 1.6, "vitamins": 1.5, "nvg": 1.2, "key": 1.8,
	"coins": 2.0, "flashlight_pro": 1.4,
}


const VENEER := preload("res://shaders/world/veneer.gdshader")
const FIBERS := preload("res://assets/textures/noise_rgba.png")
static var _finishes := {}

static func make(name: String) -> Node3D:
	var model: Node3D = SCENES[name].instantiate()
	if name not in ["nightstand","wardrobe","shop_booth","shop_counter","door_casing","door"]:
		return model
	for part_node in model.find_children("*","MeshInstance3D",true,false):
		var mi := part_node as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var base := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if not base or base.resource_name not in ["Wood","WoodDark","WoodInner","Walnut","WalnutDark","DoorWood","DoorTrim","Casing"]:
				continue
			if not _finishes.has(base):
				var mat := ShaderMaterial.new()
				mat.shader = VENEER
				mat.set_shader_parameter("fibers",FIBERS)
				mat.set_shader_parameter("stain",base.albedo_color)
				mat.set_shader_parameter("sheen",base.roughness)
				_finishes[base] = mat
			mi.set_surface_override_material(i,_finishes[base])
	return model


static func part(root: Node, name: String) -> Node3D:
	return root.find_child(name, true, false) as Node3D


## Модель предмета для ящика, магазина и хотбара.
static func item(id: String) -> Node3D:
	if id == "money":
		id = "coins"
	if id == "flashlight":
		var fl: Node3D = FLASHLIGHT.instantiate()
		var model := fl.get_node("Model") as MeshInstance3D
		var holder := Node3D.new()
		var copy := MeshInstance3D.new()
		copy.mesh = model.mesh
		copy.transform = model.transform
		holder.add_child(copy)
		fl.free()
		return holder
	if not SCENES.has(id):
		return Node3D.new()
	var n := make(id)
	n.scale = Vector3.ONE * float(ITEM_SCALE.get(id, 1.0))
	return n


## Габариты модели в её собственных координатах (для подгонки камеры в хотбаре).
static func bounds(root: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var xf := root.global_transform.affine_inverse() * mi.global_transform if root.is_inside_tree() else _local_xf(root, mi)
		var b := xf * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


static func _local_xf(root: Node3D, n: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = n
	while cur and cur != root:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf
