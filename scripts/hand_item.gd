class_name HandItem
extends Node3D
## Предмет в руке. Слот 1 хотбара — фонарик (своя модель и свет); любой другой
## слот с вещью — эта вещь в руке (ключ, отмычка, батарейка, витамины, очки…).
## Смена: старая вещь уходит вниз, новая поднимается снизу, как будто её достали.
## Фонарик на время убирается: свет гаснет и возвращается, когда снова взят слот 1.

const REST := Vector3(0.16, -0.13, -0.34)
const DOWN := Vector3(0.16, -0.45, -0.3)
const SIZE := 0.085         ## Самая длинная сторона вещи в руке, м.

var flashlight: Node3D      ## узел Flashlight на камере
var player: Node3D
var _id := ""
var _model: Node3D
var _tw: Tween
var _fl_was_on := false
var _t := 0.0
var _angle := -8.0
var _center := Vector3.ZERO


func _ready() -> void:
	position = DOWN
	visible = false


## Показать вещь id в руке ("" — пусто, "flashlight" — фонарик).
func hold(id: String) -> void:
	if id == _id:
		return
	var prev := _id
	_id = id
	if _tw:
		_tw.kill()
	_tw = create_tween()
	# Убрать то, что было в руке.
	if prev == "flashlight":
		_put_flashlight_away()
	elif _model:
		_tw.tween_property(self, "position", DOWN, 0.14).set_ease(Tween.EASE_IN)
	_tw.tween_callback(func(): _swap_model(id))
	if id == "flashlight":
		_tw.tween_callback(_take_flashlight)
	elif id != "":
		_tw.tween_property(self, "position", REST, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _swap_model(id: String) -> void:
	if _model:
		_model.queue_free()
		_model = null
	visible = false
	if id == "" or id == "flashlight":
		return
	_model = Models.item(id)
	add_child(_model)
	# Подгоняем под руку: длинная сторона — SIZE, центр — в точке хвата.
	_model.scale = Vector3.ONE
	var bb := Models.bounds(_model)
	var size := 0.157 if id == "lockpick" else SIZE
	var longest := maxf(bb.size.x, maxf(bb.size.y, bb.size.z))
	if longest > 0.0001:
		_model.scale = Vector3.ONE * (size / longest)
		var c := bb.get_center() * (size / longest)
		_center = -c
		_model.position = _center
	_angle = 24.0 if id == "lockpick" else -8.0
	_model.rotation_degrees = Vector3(-12, 28, _angle)
	_model.position = _model.basis.orthonormalized() * _center
	for mi in _model.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(mi as MeshInstance3D).layers = 1
		# Мягкий отражённый свет только на предмете в руке. Мир остаётся тёмным.
		var part := mi as MeshInstance3D
		for surface in part.mesh.get_surface_count():
			var src := part.get_active_material(surface) as StandardMaterial3D
			if src and src.metallic > 0.45:
				var finish := src.duplicate() as StandardMaterial3D
				finish.metallic = 0.57
				finish.roughness = maxf(0.34,finish.roughness)
				finish.emission_enabled = true
				finish.emission = finish.albedo_color
				finish.emission_energy_multiplier = 0.135
				part.set_surface_override_material(surface,finish)
	position = DOWN
	visible = true


func _put_flashlight_away() -> void:
	if flashlight == null:
		return
	_fl_was_on = bool(flashlight.get("is_on"))
	if _fl_was_on and flashlight.has_method("set_on"):
		flashlight.set_on(false, false)
	flashlight.set("stowed", true)


func _take_flashlight() -> void:
	if flashlight == null:
		return
	flashlight.set("stowed", false)
	if _fl_was_on and flashlight.has_method("set_on"):
		flashlight.set_on(true, false)


func _process(delta: float) -> void:
	if not visible or _model == null:
		return
	# В шкафу вещь в руке тоже не видна.
	_model.visible = not (player != null and player.get("hidden") == true)
	_t += delta
	# Лёгкое покачивание при ходьбе.
	var speed := 0.0
	if player and "velocity" in player:
		speed = Vector2(player.velocity.x, player.velocity.z).length()
	var k := clampf(speed / 4.0, 0.0, 1.0)
	_model.rotation_degrees.z = _angle + sin(_t * 1.6) * 1.5 + sin(_t * 9.0) * 2.5 * k
	_model.position = _model.basis.orthonormalized() * _center + Vector3(0, sin(_t * 18.0) * 0.006 * k + sin(_t * 1.3) * 0.003, 0)
