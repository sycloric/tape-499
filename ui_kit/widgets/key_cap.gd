class_name KeyCap
extends Control
## Нарисованная клавиша клавиатуры («E», «Esc», «ЛКМ») для подсказок.
## Объёмная крышка: светлая грань сверху, тёмная снизу, нажимается анимацией.

@export var key := "E":
	set(v):
		key = v
		_fit()
@export var font_size := 15
@export var accent := false

var _press := 0.0


func _init(k := "E", fs := 15) -> void:
	key = k
	font_size = fs


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fit()


func _fit() -> void:
	if not is_inside_tree():
		return
	var f := UIStyle.mono(true)
	var w := f.get_string_size(tr(key), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	custom_minimum_size = Vector2(maxf(w + 14.0, font_size * 1.9), font_size * 1.9 + 4)
	size = custom_minimum_size
	queue_redraw()


## Короткая анимация нажатия.
func tap() -> void:
	_press = 1.0
	var tw := create_tween()
	tw.tween_property(self, "_press", 0.0, 0.18)
	tw.parallel().tween_method(func(_v): queue_redraw(), 0.0, 1.0, 0.18)


func _draw() -> void:
	var depth := 4.0 * (1.0 - _press)
	var top := Rect2(0, 4 - depth, size.x, size.y - 4)
	var base := Rect2(0, 4, size.x, size.y - 4)
	var face := UIStyle.AMBER if accent else UIStyle.BONE
	draw_rect(base, Color(face.darkened(0.55), 0.95))
	draw_rect(top, face)
	draw_rect(Rect2(top.position + Vector2(2, 2), Vector2(top.size.x - 4, 2)), Color(1, 1, 1, 0.35))
	draw_rect(top, Color(UIStyle.INK, 0.9), false, 1.0)
	var f := UIStyle.mono(true)
	draw_string(f, Vector2(0, top.position.y + top.size.y * 0.5 + font_size * 0.36), tr(key),
		HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, UIStyle.INK)
