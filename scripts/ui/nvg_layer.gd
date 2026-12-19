class_name NvgLayer
extends CanvasLayer
## Картинка прибора ночного видения поверх 3D (ниже интерфейса).

var on := false
var _rect: ColorRect
var _mat: ShaderMaterial
var _k := 0.0


func _ready() -> void:
	layer = 35
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://shaders/ui/nvg.gdshader")
	_rect.material = _mat
	_rect.visible = false
	add_child(_rect)


func _process(delta: float) -> void:
	_k = move_toward(_k, 1.0 if on else 0.0, delta * 4.0)
	_rect.visible = _k > 0.001
	_mat.set_shader_parameter("strength", _k)
