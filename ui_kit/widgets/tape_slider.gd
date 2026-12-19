class_name TapeSlider
extends HSlider
## Ползунок-«счётчик плёнки»: ряд тонких сегментов вместо гладкой полосы,
## на выбранном сегменте янтарная засечка. Колесо, стрелки и мышь работают
## как у обычного HSlider.

@export var segments := 24

var _hot := 0.0
var _pulse := 0.0


func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size.y = maxf(custom_minimum_size.y, 26.0)
	add_theme_stylebox_override("slider", UIStyle.empty_box())
	add_theme_stylebox_override("grabber_area", UIStyle.empty_box())
	add_theme_stylebox_override("grabber_area_highlight", UIStyle.empty_box())
	add_theme_stylebox_override("focus", UIStyle.empty_box())
	var none := UIStyle.blank(14, 22)
	add_theme_icon_override("grabber", none)
	add_theme_icon_override("grabber_highlight", none)
	add_theme_icon_override("grabber_disabled", none)
	value_changed.connect(func(_v):
		_pulse = 1.0
		UIStyle.sfx("tick"))
	set_meta("audio_wired", true)


func _process(delta: float) -> void:
	var hot := has_focus() or is_hovered()
	_hot = move_toward(_hot, 1.0 if hot else 0.0, delta * 8.0)
	_pulse = move_toward(_pulse, 0.0, delta * 5.0)
	queue_redraw()


func is_hovered() -> bool:
	return get_global_rect().has_point(get_global_mouse_position())


func _draw() -> void:
	var ratio := 0.0 if is_equal_approx(max_value, min_value) else (value - min_value) / (max_value - min_value)
	var h := 10.0
	var r := Rect2(0, (size.y - h) * 0.5, size.x, h)
	var fill := UIStyle.BONE.lerp(UIStyle.AMBER, _hot)
	if not editable:
		fill = UIStyle.MILDEW
	UIStyle.draw_segments(self, r, ratio, segments, 2.0, fill, Color(UIStyle.MILDEW, 0.4))
	# Засечка-головка.
	var x := clampf(r.position.x + r.size.x * ratio, 2.0, size.x - 2.0)
	var grow := 2.0 + 3.0 * _pulse
	draw_rect(Rect2(x - 2, r.position.y - 5 - grow, 4, h + 10 + grow * 2), UIStyle.AMBER if editable else UIStyle.MILDEW)
	if _hot > 0.01:
		UIStyle.draw_brackets(self, Rect2(-4, 0, size.x + 8, size.y), 6.0, 1.0, Color(UIStyle.AMBER, 0.6 * _hot))
