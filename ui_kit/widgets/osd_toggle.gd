class_name OsdToggle
extends CheckButton
## Переключатель «ВКЛ | ВЫКЛ» как на пульте: две ячейки, активная залита
## янтарём, между ними ездит каретка. Сигналы те же, что у CheckButton.

var _k := 0.0
var _hot := 0.0


func _ready() -> void:
	UIStyle.ensure_strings()
	focus_mode = Control.FOCUS_ALL
	for s in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled",
			"normal_mirrored", "hover_mirrored", "pressed_mirrored", "hover_pressed_mirrored", "disabled_mirrored"]:
		add_theme_stylebox_override(s, UIStyle.empty_box())
	var none := UIStyle.blank()
	for i in ["checked", "unchecked", "checked_disabled", "unchecked_disabled",
			"checked_mirrored", "unchecked_mirrored", "checked_disabled_mirrored", "unchecked_disabled_mirrored"]:
		add_theme_icon_override(i, none)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color",
			"font_focus_color", "font_disabled_color"]:
		add_theme_color_override(c, Color(0, 0, 0, 0))
	custom_minimum_size = Vector2(maxf(custom_minimum_size.x, 150.0), maxf(custom_minimum_size.y, 30.0))
	_k = 1.0 if button_pressed else 0.0
	set_meta("audio_wired", true)
	toggled.connect(func(_on): UIStyle.sfx("toggle"))


func _process(delta: float) -> void:
	_k = move_toward(_k, 1.0 if button_pressed else 0.0, delta * 9.0)
	var hot := has_focus() or get_global_rect().has_point(get_global_mouse_position())
	_hot = move_toward(_hot, 1.0 if hot and not disabled else 0.0, delta * 8.0)
	queue_redraw()


func _draw() -> void:
	var w := minf(size.x, 150.0)
	var h := 26.0
	var r := Rect2(0, (size.y - h) * 0.5, w, h)
	var half := w * 0.5
	var on_col := UIStyle.AMBER if not disabled else UIStyle.MILDEW
	draw_rect(r, Color(UIStyle.INK, 0.6))
	draw_rect(r, Color(UIStyle.BONE, 0.18 + 0.3 * _hot), false, 1.0)
	var e := ease(_k, -2.2)
	var cell := Rect2(r.position.x + 2 + (half - 2) * (1.0 - e), r.position.y + 2, half - 2, h - 4)
	draw_rect(cell, on_col if e > 0.5 else Color(UIStyle.BONE_DIM, 0.55))
	UIStyle.draw_scanlines(self, cell, 0.12, 3.0)
	var f := UIStyle.mono(true)
	var fs := 13
	var on_t := tr("ON").to_upper()
	var off_t := tr("OFF").to_upper()
	var y := r.position.y + h * 0.5 + fs * 0.36
	var on_sel := e > 0.5
	draw_string(f, Vector2(r.position.x, y), on_t, HORIZONTAL_ALIGNMENT_CENTER, half, fs,
		UIStyle.INK if on_sel else Color(UIStyle.BONE_DIM, 0.7))
	draw_string(f, Vector2(r.position.x + half, y), off_t, HORIZONTAL_ALIGNMENT_CENTER, half, fs,
		UIStyle.INK if not on_sel else Color(UIStyle.BONE_DIM, 0.7))
