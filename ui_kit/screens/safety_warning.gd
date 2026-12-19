class_name SafetyWarning
extends Control
## Предупреждение перед запуском (показывается при каждом запуске игры, до
## заставки RINOX STUDIO), в стиле «NIGHT SHIFT OSD»:
##  01 — о содержании (хоррор, скримеры, громкие звуки, вспышки, вымысел);
##  02 — о светочувствительной эпилепсии (стандартный текст как в играх).
## Внизу переключатель «Уменьшить мигание» (сразу включает щадящий режим,
## Settings.reduce_flashing) и кнопка «Продолжить»: она заполняется янтарём
## DELAY секунд и только потом срабатывает. После этого любая клавиша, клик
## или кнопка геймпада продолжают.
## Сам экран никогда не мигает: нет расслоения цвета, помех и рывков —
## только плавные появления. Когда экран закрылся — сигнал closed, узел
## удаляет себя сам.
##   var w := SafetyWarning.new(); add_child(w); await w.closed

signal closed

## Сколько секунд кнопка «Продолжить» не нажимается (время прочитать).
const DELAY := 2.0
const FADE_IN := 0.6
const FADE_OUT := 0.45
const BODY_W := 864.0 - 40.0       ## ширина текста внутри карточки
const BODY_SIZE := 16

var _t := 0.0
var _ready_k := 0.0                ## 0..1 — заполнение кнопки (ожидание)
var _closing := false
var _content: Control
var _toggle: OsdToggle
var _toggle_row: Control
var _toggle_hint: Label
var _continue: _ContinueButton
var _any_key: Label


func _ready() -> void:
	UIStyle.ensure_strings()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# Плавное появление, без вспышек.
	_content.modulate.a = 0.0
	create_tween().tween_property(_content, "modulate:a", 1.0, FADE_IN).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_continue.grab_focus.call_deferred()


## Готова ли кнопка «Продолжить» (прошла задержка).
func is_ready_to_continue() -> bool:
	return _ready_k >= 1.0


# ------------------------------------------------------------ сборка

func _build() -> void:
	var bg := _Backdrop.new()
	bg.set_anchors_preset(PRESET_FULL_RECT)
	add_child(bg)

	var m := MarginContainer.new()
	m.set_anchors_preset(PRESET_FULL_RECT)
	m.add_theme_constant_override("margin_left", 48)
	m.add_theme_constant_override("margin_right", 48)
	m.add_theme_constant_override("margin_top", 34)
	m.add_theme_constant_override("margin_bottom", 30)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(m)
	_content = m
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(v)

	# Шапка: ⚠ ВНИМАНИЕ ......................... ПРОЧТИТЕ ПЕРЕД ИГРОЙ
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(head)
	var ico := _WarnIcon.new()
	ico.custom_minimum_size = Vector2(34, 34)
	ico.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(ico)
	var title := UIStyle.title_label(tr("SAFETY_TITLE"), 34, UIStyle.AMBER)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(title)
	var read := UIStyle.osd_label(tr("SAFETY_READ").to_upper(), 13, UIStyle.BONE_DIM, true)
	read.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	read.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	read.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	read.clip_text = true
	read.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(read)

	# 01 — содержание.
	var c1 := _Card.new("01", tr("SAFETY_CONTENT_HEAD"), UIStyle.AMBER)
	v.add_child(c1)
	c1.add_child(_body(tr("SAFETY_CONTENT_BODY"), 5))

	# 02 — эпилепсия (красные уголки: это про здоровье).
	var c2 := _Card.new("02", tr("SAFETY_SEIZURE_HEAD"), UIStyle.SIGNAL_RED)
	v.add_child(c2)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 8)
	pv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c2.add_child(pv)
	pv.add_child(_body(tr("SAFETY_SEIZURE_P1"), 6))
	pv.add_child(_body(tr("SAFETY_SEIZURE_P2"), 4, true))
	pv.add_child(_body(tr("SAFETY_SEIZURE_P3"), 3))

	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(sp)

	# Низ: переключатель щадящего режима слева, «Продолжить» справа.
	var line := ColorRect.new()
	line.color = Color(UIStyle.BONE, 0.14)
	line.custom_minimum_size.y = 1
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(line)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 24)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(bottom)

	var left := HBoxContainer.new()
	left.add_theme_constant_override("separation", 14)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.mouse_filter = Control.MOUSE_FILTER_STOP
	left.gui_input.connect(_on_toggle_row_input)
	bottom.add_child(left)
	_toggle_row = left
	_toggle = OsdToggle.new()
	_toggle.custom_minimum_size = Vector2(120, 34)
	_toggle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_toggle.button_pressed = _calm_now()
	_toggle.toggled.connect(_on_toggled)
	left.add_child(_toggle)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 2)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(tv)
	var tl := UIStyle.osd_label(tr("SAFETY_REDUCE"), 15, UIStyle.BONE, true)
	TapeFx.fit_wrap_label(tl, 400.0, 15, 2, 12)
	tv.add_child(tl)
	var th := UIStyle.osd_label(tr("SAFETY_REDUCE_HINT"), 12, UIStyle.BONE_DIM)
	TapeFx.fit_wrap_label(th, 400.0, 12, 2, 10)
	tv.add_child(th)
	_toggle_hint = th
	if _toggle.button_pressed:
		th.add_theme_color_override("font_color", UIStyle.PHOSPHOR)

	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 6)
	right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(right)
	_continue = _ContinueButton.new()
	_continue.text = tr("SAFETY_CONTINUE")
	_continue.custom_minimum_size = Vector2(300, 52)
	_continue.pressed.connect(_try_continue)
	right.add_child(_continue)
	_any_key = UIStyle.osd_label(tr("SAFETY_WAIT").to_upper(), 12, UIStyle.BONE_DIM, true)
	_any_key.custom_minimum_size.x = 300
	_any_key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_any_key.clip_text = true
	_any_key.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	right.add_child(_any_key)

	# Клавиатура и геймпад: вверх/вниз — между переключателем и кнопкой.
	_toggle.focus_neighbor_bottom = _toggle.get_path_to(_continue)
	_toggle.focus_neighbor_right = _toggle.get_path_to(_continue)
	_continue.focus_neighbor_top = _continue.get_path_to(_toggle)
	_continue.focus_neighbor_left = _continue.get_path_to(_toggle)


## Абзац текста: моно, перенос по словам, шрифт ужимается под max_lines.
func _body(text: String, max_lines: int, strong := false) -> Label:
	var l := UIStyle.osd_label(text, BODY_SIZE, UIStyle.BONE if strong else Color(UIStyle.BONE, 0.9), strong)
	l.add_theme_constant_override("line_spacing", 2)
	TapeFx.fit_wrap_label(l, BODY_W, BODY_SIZE, max_lines, 12)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func _calm_now() -> bool:
	var s := get_node_or_null("/root/Settings")
	return s != null and bool(s.call("calm"))


# ------------------------------------------------------------ логика

func _process(delta: float) -> void:
	_t += delta
	if _ready_k < 1.0:
		_ready_k = clampf(_t / DELAY, 0.0, 1.0)
		_continue.progress = _ready_k
		if _ready_k >= 1.0:
			_any_key.text = tr("SAFETY_ANY_KEY").to_upper()
			_any_key.add_theme_font_size_override("font_size",
				TapeFx.fit_size(UIStyle.mono(true), _any_key.text, _any_key.size.x - 8.0, 12, 9))
			_any_key.modulate.a = 0.0
			create_tween().tween_property(_any_key, "modulate:a", 1.0, 0.5)


func _on_toggled(on: bool) -> void:
	var s := get_node_or_null("/root/Settings")
	if s != null:
		s.call("set_value", "reduce_flashing", on)
	# включён — подсказка зелёная (успех), как подтверждение
	_toggle_hint.add_theme_color_override("font_color", UIStyle.PHOSPHOR if on else UIStyle.BONE_DIM)


## Клик по подписи переключателя тоже переключает его.
func _on_toggle_row_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		_toggle.button_pressed = not _toggle.button_pressed
		_toggle.grab_focus()


func _input(event: InputEvent) -> void:
	if _closing:
		if _is_press(event):
			get_viewport().set_input_as_handled()
		return
	if not _is_press(event):
		return
	# Навигация между контролами остаётся за интерфейсом.
	for a in ["ui_up", "ui_down", "ui_left", "ui_right", "ui_focus_next", "ui_focus_prev"]:
		if event.is_action_pressed(a):
			return
	if event is InputEventMouseButton:
		var mp: Vector2 = (event as InputEventMouseButton).position
		if _toggle_row.get_global_rect().has_point(mp) or _continue.get_global_rect().has_point(mp):
			return   # клик по переключателю или кнопке обработают они сами
	elif event.is_action_pressed("ui_accept") and _toggle.has_focus():
		return       # Enter/Пробел на переключателе — переключить
	get_viewport().set_input_as_handled()
	_try_continue()


func _is_press(event: InputEvent) -> bool:
	if event is InputEventKey:
		return event.pressed and not event.echo
	if event is InputEventMouseButton:
		var b := (event as InputEventMouseButton).button_index
		return event.pressed and b in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]
	if event is InputEventJoypadButton:
		return event.pressed
	return false


func _try_continue() -> void:
	if _closing or not is_ready_to_continue():
		return
	_closing = true
	UIStyle.sfx("confirm")
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, FADE_OUT).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await tw.finished
	closed.emit()
	queue_free()


# ------------------------------------------------------------ части экрана

## Фон: чернила, неподвижные строки развёртки и мягкая виньетка (без шума).
class _Backdrop extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(0.02, 0.019, 0.016))
		UIStyle.draw_scanlines(self, r, 0.18, 3.0)
		UIStyle.draw_brackets(self, Rect2(Vector2(14, 12), size - Vector2(28, 24)), 20.0, 2.0, Color(UIStyle.BONE, 0.2))


## Карточка: чернила, тонкая рамка, уголки, шапка «01 › ЗАГОЛОВОК».
## В отличие от OsdPanel — без мигающей точки и бегущего таймкода.
class _Card extends PanelContainer:
	const HEADER_H := 28.0
	var code := ""
	var header := ""
	var accent := UIStyle.AMBER

	func _init(c: String, h: String, col: Color) -> void:
		code = c
		header = h
		accent = col
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sb := UIStyle.panel_box(Color(UIStyle.INK, 0.92), 0.16, 20.0)
		sb.content_margin_top = 14.0 + HEADER_H
		sb.content_margin_bottom = 14.0
		add_theme_stylebox_override("panel", sb)

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		UIStyle.draw_scanlines(self, r.grow(-1), 0.05, 3.0)
		UIStyle.draw_brackets(self, r.grow(3), 16.0, 2.0, accent)
		var hr := Rect2(1, 1, size.x - 2, HEADER_H)
		draw_rect(hr, Color(UIStyle.BONE, 0.06))
		draw_rect(Rect2(1, HEADER_H + 1, size.x - 2, 1), Color(UIStyle.BONE, 0.14))
		draw_rect(Rect2(1, 1, 4, HEADER_H), accent)
		var f := UIStyle.mono(true)
		var fs := 14
		var y := HEADER_H * 0.5 + fs * 0.38 + 1
		draw_string(f, Vector2(16, y), code, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, accent)
		var cw := f.get_string_size(code + "  ›  ", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(f, Vector2(16 + f.get_string_size(code, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, y), "  ›  ",
			HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIStyle.BONE_DIM)
		var avail := size.x - 16.0 - cw - 14.0
		var t := header.to_upper()
		var hs := TapeFx.fit_size(f, t, avail, fs, 11)
		draw_string(f, Vector2(16 + cw, y), t, HORIZONTAL_ALIGNMENT_LEFT, avail, hs, UIStyle.BONE)


## Знак ⚠: треугольник с восклицательным знаком (рисуется кодом).
class _WarnIcon extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var s := minf(size.x, size.y)
		var o := (size - Vector2(s, s)) * 0.5
		var pts := PackedVector2Array([o + Vector2(s * 0.5, 1), o + Vector2(s - 1, s - 2), o + Vector2(1, s - 2)])
		draw_colored_polygon(pts, UIStyle.AMBER)
		draw_rect(Rect2(o + Vector2(s * 0.5 - 2, s * 0.32), Vector2(4, s * 0.34)), UIStyle.INK)
		draw_rect(Rect2(o + Vector2(s * 0.5 - 2, s * 0.73), Vector2(4, 4)), UIStyle.INK)


## Кнопка «Продолжить»: пока идёт ожидание, янтарь плавно заполняет её
## слева направо (progress 0..1); готова — полностью янтарная, текст тёмный.
## Без расслоения цвета и рывков (в отличие от OsdButton).
class _ContinueButton extends Button:
	var progress := 0.0
	var _hot := 0.0

	func _ready() -> void:
		flat = true
		focus_mode = Control.FOCUS_ALL
		for s in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			add_theme_stylebox_override(s, UIStyle.empty_box())
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color",
				"font_focus_color", "font_disabled_color"]:
			add_theme_color_override(c, Color(0, 0, 0, 0))
		add_theme_font_override("font", UIStyle.heading(560, 3))
		add_theme_font_size_override("font_size", 22)
		set_meta("audio_wired", true)

	func _process(delta: float) -> void:
		var hot := (is_hovered() or has_focus()) and progress >= 1.0
		_hot = move_toward(_hot, 1.0 if hot else 0.0, delta * 5.0)
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var ready := progress >= 1.0
		draw_rect(r, Color(UIStyle.INK, 0.9))
		# заполнение: во время ожидания тусклое, потом — полный янтарь
		var fill := Rect2(r.position, Vector2(r.size.x * progress, r.size.y))
		var col := Color(UIStyle.AMBER, 0.28) if not ready else UIStyle.AMBER.lerp(UIStyle.BONE, 0.18 * _hot)
		draw_rect(fill, col)
		UIStyle.draw_scanlines(self, fill, 0.1, 3.0)
		draw_rect(r, Color(UIStyle.BONE, 0.35 if not ready else 0.6), false, 1.0)
		if has_focus():
			UIStyle.draw_brackets(self, r.grow(4), 12.0, 2.0, Color(UIStyle.AMBER, 0.9))
		var f := get_theme_font("font")
		var fs := get_theme_font_size("font_size")
		var t := text.to_upper()
		var tw := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var avail := size.x - 70.0
		if tw > avail:
			fs = maxi(int(fs * avail / tw), 12)
			tw = f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var x := (size.x - tw) * 0.5 + 10.0
		var y := size.y * 0.5 + fs * 0.36
		var tcol := UIStyle.INK if ready else Color(UIStyle.BONE_DIM, 0.8)
		# ▶ слева от текста
		var cx := x - 22.0
		var cy := size.y * 0.5
		draw_colored_polygon(PackedVector2Array([Vector2(cx, cy - 7), Vector2(cx + 11, cy), Vector2(cx, cy + 7)]), tcol)
		draw_string(f, Vector2(x, y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, tcol)
