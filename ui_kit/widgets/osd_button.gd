class_name OsdButton
extends Button
## Кнопка в стиле меню видеомагнитофона: «01  НОВАЯ ИГРА».
## Наведение: янтарная полоса проезжает слева направо, текст темнеет,
## слева выезжает ▶, на кадр текст расслаивается по цвету.
## Нажатие: полоса вспыхивает белым. Звуки — через UIStyle.sfx().

## Номер строки (0 — без номера).
@export var index := 0
## Размер шрифта подписи.
@export var font_size := 26
## Тихая кнопка (например «Назад»): без номера, меньше и тусклее.
@export var quiet := false
## Звук нажатия: click, back, confirm, buy...
@export var press_sound := "click"

var _k := 0.0          ## 0..1 — насколько проехала полоса
var _flash := 0.0
var _split := 0.0
var _caret_t := 0.0
var _hot := false


func _init(label := "", idx := 0) -> void:
	text = label
	index = idx


func _ready() -> void:
	UIStyle.ensure_strings()
	flat = true
	focus_mode = Control.FOCUS_ALL
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	clip_text = true
	text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	for s in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		add_theme_stylebox_override(s, UIStyle.empty_box())
	# Текст рисуем сами, штатный прячем (но он нужен для размеров и доступности).
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color",
			"font_focus_color", "font_disabled_color"]:
		add_theme_color_override(c, Color(0, 0, 0, 0))
	add_theme_font_override("font", UIStyle.heading(560, 3))
	add_theme_font_size_override("font_size", font_size if not quiet else int(font_size * 0.8))
	if custom_minimum_size.y < 1.0:
		custom_minimum_size.y = (font_size if not quiet else font_size * 0.8) * 1.75
	set_meta("audio_wired", true)  # звуки свои, Audio.wire_buttons их не дублирует
	mouse_entered.connect(_on_hover.bind(true))
	mouse_exited.connect(_on_hover.bind(false))
	focus_entered.connect(_on_hover.bind(true))
	focus_exited.connect(_on_hover.bind(false))
	pressed.connect(_on_pressed)


func _on_hover(on: bool) -> void:
	var hot := (is_hovered() or has_focus()) and not disabled
	if hot == _hot:
		return
	_hot = hot
	if hot:
		_split = 1.0
		UIStyle.sfx("hover")
		# Наведение мышью переносит фокус, чтобы клавиатура и мышь не спорили.
		if on and not has_focus() and is_hovered():
			grab_focus()


func _on_pressed() -> void:
	_flash = 1.0
	_split = 1.0
	UIStyle.sfx(press_sound)


func _process(delta: float) -> void:
	var target := 1.0 if _hot and not disabled else 0.0
	var speed := 9.0 if target > _k else 11.0
	_k = move_toward(_k, target, delta * speed)
	_flash = move_toward(_flash, 0.0, delta * 14.0)
	_split = move_toward(_split, 0.0, delta * 8.0)
	_caret_t += delta
	queue_redraw()


func _draw() -> void:
	var font := get_theme_font("font")
	var fs := get_theme_font_size("font_size")
	var e := ease(_k, -2.6)
	var shown := tr(text).to_upper()
	var num := "" if (index <= 0 or quiet) else UIStyle.code(index) + "  "
	var pad := 14.0
	var caret_w := 18.0
	var base_y := size.y * 0.5 + fs * 0.36
	var text_x := pad + caret_w * e
	if _flash > 0.0 or is_pressed():
		text_x += 2.0

	# Полоса выделения: проезжает слева направо, с «рваным» правым краем.
	if e > 0.001:
		var w := size.x * e
		var bar_col := UIStyle.AMBER.lerp(UIStyle.BONE, _flash)
		if quiet:
			bar_col.a = 0.9
		draw_rect(Rect2(0, 2, w, size.y - 4), bar_col)
		# Строки развёртки на полосе.
		UIStyle.draw_scanlines(self, Rect2(0, 2, w, size.y - 4), 0.12, 3.0)
		# Тонкий «хвост» за полосой — эхо трекинга.
		if e < 0.999:
			draw_rect(Rect2(w + 3, 6, 4, size.y - 12), Color(UIStyle.AMBER, 0.5 * (1.0 - e)))
	elif has_focus():
		draw_rect(Rect2(0, 6, 3, size.y - 12), Color(UIStyle.AMBER, 0.8))

	var col := UIStyle.BONE if not quiet else UIStyle.BONE_DIM
	if disabled:
		col = Color(UIStyle.MILDEW, 0.9)
	var on_bar := col.lerp(UIStyle.INK, e)
	var num_col := Color(UIStyle.BONE_DIM, 0.8).lerp(Color(UIStyle.INK, 0.65), e)

	# Каретка ▶ мигает, пока строка выбрана.
	if e > 0.05:
		var blink := 1.0 if fmod(_caret_t, 0.9) < 0.6 else 0.25
		var cx := pad - 8.0 + 10.0 * e
		var cy := size.y * 0.5
		var tri := PackedVector2Array([Vector2(cx, cy - 6), Vector2(cx + 9, cy), Vector2(cx, cy + 6)])
		draw_colored_polygon(tri, Color(UIStyle.INK, e * blink))

	var x := text_x
	if num != "":
		var mf := UIStyle.mono(true)
		var mfs := int(fs * 0.62)
		draw_string(mf, Vector2(x, base_y - 1), num, HORIZONTAL_ALIGNMENT_LEFT, -1, mfs, num_col)
		x += mf.get_string_size(num, HORIZONTAL_ALIGNMENT_LEFT, -1, mfs).x + 4.0
	var avail := size.x - x - pad
	var tw := font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	if tw > avail and avail > 20.0:
		# Не влезает — ужимаем шрифт, а не вылезаем за рамку.
		fs = maxi(int(fs * avail / tw), 10)
	var split := _split * 3.0 if not disabled and not TapeFx.calm() else 0.0  # щадящий режим: без расслоения
	UIStyle.draw_split_text(self, font, Vector2(x, base_y), shown, fs, on_bar, split, avail)

