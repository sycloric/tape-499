class_name LockpickGame
extends CanvasLayer
## Миниигра с отмычкой. В замке три штифта. Отмычка ходит туда-сюда;
## нажми E, ПРОБЕЛ или ЛКМ, когда она в янтарной зоне штифта.
## Промах — растёт напряжение. Напряжение до конца — отмычка ломается.
## Каждая попытка (удачная или нет) тратит одно использование отмычки.
## Оформление — панель «NIGHT SHIFT OSD»: уголки, шапка, сегментные шкалы.

signal finished(success: bool, attempted: bool)

const PINS := 3
const PANEL := Rect2(200, 128, 560, 430)

var _pin := 0
var _pos := 0.0           ## Положение отмычки 0..1
var _dir := 1.0
var _speed := 0.7
var _zone_c := 0.5
var _zone_w := 0.2
var _tension := 0.0
var _missed := false
var _done := false
var _shake := 0.0
var _t := 0.0
var _set_pins: Array[bool] = [false, false, false]
var _pin_k: Array[float] = [0.0, 0.0, 0.0]   ## 0..1 — насколько штифт поднят
var _flash := 0.0
var _flash_col := Color.WHITE
var _open := 0.0
var _canvas: Control
var _hint: HBoxContainer
var _title: Label


func _ready() -> void:
	layer = 70
	process_mode = Node.PROCESS_MODE_ALWAYS
	UIStyle.ensure_strings()
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	_canvas = Control.new()
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_lock)
	add_child(_canvas)
	Settings.center_43(_canvas) # замок нарисован в координатах кадра 960×720

	_title = UIStyle.title_label(tr("PICK_TITLE"), 30, UIStyle.BONE)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.position = Vector2(PANEL.position.x + 20, PANEL.position.y + 34)
	_title.size = Vector2(PANEL.size.x - 40, 44)
	_title.clip_text = true
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_canvas.add_child(_title)
	# Подсказка клавишами: [E][Пробел][ЛКМ] поднять штифт · [Esc] отступить.
	_hint = HBoxContainer.new()
	_hint.alignment = BoxContainer.ALIGNMENT_CENTER
	_hint.add_theme_constant_override("separation", 6)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.position = Vector2(PANEL.position.x + 10, PANEL.end.y - 50)
	_hint.size = Vector2(PANEL.size.x - 20, 34)
	_canvas.add_child(_hint)
	for k in ["E", "HUD_KEY_SPACE", "HUD_KEY_LMB"]:
		var cap := KeyCap.new(k, 12)
		cap.accent = k == "E"
		_hint.add_child(cap)
	_hint.add_child(_hint_label("HUD_PICK_SET"))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(14, 1)
	_hint.add_child(gap)
	_hint.add_child(KeyCap.new("Esc", 12))
	_hint.add_child(_hint_label("HUD_PICK_BACK"))
	_new_pin()
	# Появление панели «как включение кинескопа».
	var tw := create_tween()
	tw.tween_property(self, "_open", 1.0, 0.22).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	UIStyle.sfx("open")


func _hint_label(key: String) -> Label:
	var l := UIStyle.osd_label(tr(key), 13, UIStyle.BONE_DIM)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.custom_minimum_size.y = 30
	return l


func _new_pin() -> void:
	_zone_w = [0.22, 0.16, 0.11][_pin]
	_speed = [0.75, 1.0, 1.3][_pin]
	_zone_c = randf_range(0.15 + _zone_w * 0.5, 0.85 - _zone_w * 0.5)
	_pos = 0.0 if randf() < 0.5 else 1.0
	_dir = 1.0 if _pos == 0.0 else -1.0


func _unhandled_input(event: InputEvent) -> void:
	if _done:
		return
	var press: bool = event.is_action_pressed("interact") or event.is_action_pressed("jump") \
		or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT)
	if press:
		get_viewport().set_input_as_handled()
		_tap_key(0)
		_try()
	elif event.is_action_pressed("pause") or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT):
		get_viewport().set_input_as_handled()
		_tap_key(4)
		# Выйти бесплатно можно, только если ещё не промахивался.
		_end(false, _missed)


func _tap_key(i: int) -> void:
	if _hint and i < _hint.get_child_count() and _hint.get_child(i) is KeyCap:
		(_hint.get_child(i) as KeyCap).tap()


func _try() -> void:
	if absf(_pos - _zone_c) <= _zone_w * 0.5:
		_set_pins[_pin] = true
		Sfx.play("items/pick_set", {"pitch": 1.0 + _pin * 0.05})
		_flash = 1.0
		_flash_col = UIStyle.PHOSPHOR
		_pin += 1
		if _pin >= PINS:
			Sfx.play("items/lock_open")
			_end(true, true)
			return
		_new_pin()
	else:
		_missed = true
		_tension += 0.38
		_shake = 1.0
		_flash = 1.0
		_flash_col = UIStyle.SIGNAL_RED
		Sfx.play("items/pick_slip")
		if _tension >= 1.0:
			Sfx.play("items/pick_break")
			_end(false, true)


func _end(ok: bool, attempted: bool) -> void:
	_done = true
	_title.text = tr("PICK_OK") if ok else (tr("PICK_BROKE") if attempted and _tension >= 1.0 else tr("PICK_CANCEL"))
	_title.add_theme_color_override("font_color", UIStyle.PHOSPHOR if ok else UIStyle.SIGNAL_RED)
	var tw := create_tween()
	tw.tween_interval(0.6)
	tw.tween_callback(func():
		finished.emit(ok, attempted)
		queue_free())


func _process(delta: float) -> void:
	_t += delta
	if not _done:
		_pos += _dir * _speed * delta
		if _pos >= 1.0:
			_pos = 1.0
			_dir = -1.0
		elif _pos <= 0.0:
			_pos = 0.0
			_dir = 1.0
		_tension = maxf(_tension - delta * 0.05, 0.0)
	for i in PINS:
		_pin_k[i] = move_toward(_pin_k[i], 1.0 if _set_pins[i] else 0.0, delta * 6.0)
	_shake = move_toward(_shake, 0.0, delta * 3.0)
	_flash = move_toward(_flash, 0.0, delta * 3.0)
	_title.modulate.a = _open
	_hint.modulate.a = _open
	_canvas.queue_redraw()


# ------------------------------------------------------------ рисование

func _draw_lock() -> void:
	var cv := _canvas
	var off := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * 6.0 * _shake
	if Settings.calm():  # щадящий режим: вместо тряски — одно плавное смещение
		off = Vector2(sin(_shake * PI) * 6.0, 0.0)
	# Раскрытие панели по вертикали от центра.
	var pc := PANEL.get_center()
	var sy := maxf(ease(_open, -2.4), 0.02)
	cv.draw_set_transform(pc + off, 0.0, Vector2(lerpf(1.04, 1.0, _open), sy))
	var P := Rect2(PANEL.position - pc, PANEL.size)
	var c := Vector2.ZERO
	# Панель.
	cv.draw_rect(P, Color(UIStyle.INK, 0.96))
	UIStyle.draw_scanlines(cv, P.grow(-1), 0.06, 3.0)
	cv.draw_rect(P, Color(UIStyle.BONE, 0.16), false, 1.0)
	var bcol := UIStyle.AMBER if _flash <= 0.0 else UIStyle.AMBER.lerp(_flash_col, _flash)
	UIStyle.draw_brackets(cv, P.grow(4), 18.0, 2.0, bcol)
	# Шапка: код главы, «ШТИФТ n / 3», таймкод.
	var mono := UIStyle.mono(true)
	var hr := Rect2(P.position + Vector2(1, 1), Vector2(P.size.x - 2, 24))
	cv.draw_rect(hr, Color(UIStyle.BONE, 0.06))
	cv.draw_rect(Rect2(hr.position.x, hr.end.y, hr.size.x, 1), Color(UIStyle.BONE, 0.14))
	var hy := hr.position.y + 17
	cv.draw_string(mono, Vector2(P.position.x + 14, hy), "CH-LK", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UIStyle.AMBER)
	GameHud.draw_tick(cv, Vector2(P.position.x + 66, hy - 10), 9.0, UIStyle.AMBER)
	var pin_txt := tr("HUD_PICK_PIN_FMT") % [mini(_pin + 1, PINS), PINS]
	cv.draw_string(mono, Vector2(P.position.x + 82, hy), pin_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UIStyle.BONE)
	cv.draw_string(mono, Vector2(P.position.x, hy), UIStyle.timecode(_t, true), HORIZONTAL_ALIGNMENT_RIGHT,
		P.size.x - 14, 13, UIStyle.BONE_DIM)

	# Цилиндр замка.
	var body := Rect2(c.x - 200, P.position.y + 92, 400, 146)
	cv.draw_rect(body, Color(0.07, 0.065, 0.055, 0.95))
	cv.draw_rect(body, Color(UIStyle.BONE, 0.3), false, 1.0)
	var shear := body.position.y + 64.0
	# Линия среза — пунктир.
	var x := body.position.x + 6
	while x < body.end.x - 6:
		cv.draw_rect(Rect2(x, shear, 6, 1), Color(UIStyle.AMBER, 0.35))
		x += 10
	for i in PINS:
		_draw_pin(cv, c.x - 120 + i * 120, body, shear, i)

	# Дорожка отмычки с делениями и янтарной зоной.
	var track := Rect2(c.x - 200, body.end.y + 30, 400, 26)
	cv.draw_rect(track, Color(UIStyle.INK, 0.95))
	cv.draw_rect(track, Color(UIStyle.BONE, 0.22), false, 1.0)
	for k in 41:
		var tx := track.position.x + track.size.x * k / 40.0
		var big := k % 10 == 0
		var th := 7.0 if big else 3.0
		cv.draw_rect(Rect2(tx, track.end.y - th, 1, th), Color(UIStyle.BONE, 0.45 if big else 0.22))
	if not _done:
		var zx := track.position.x + (_zone_c - _zone_w * 0.5) * track.size.x
		var zr := Rect2(zx, track.position.y + 2, _zone_w * track.size.x, track.size.y - 4)
		var zp := 0.5 + 0.5 * sin(_t * 7.0)
		cv.draw_rect(zr, Color(UIStyle.AMBER, 0.28 + 0.12 * zp))
		cv.draw_rect(Rect2(zr.position.x, zr.position.y, 2, zr.size.y), UIStyle.AMBER)
		cv.draw_rect(Rect2(zr.end.x - 2, zr.position.y, 2, zr.size.y), UIStyle.AMBER)
		UIStyle.draw_brackets(cv, zr.grow(3), 5.0, 1.0, Color(UIStyle.AMBER, 0.8))
	# Отмычка: тонкий штырь с треугольной головкой и рукоять вниз-влево.
	var px := track.position.x + _pos * track.size.x
	var in_zone := absf(_pos - _zone_c) <= _zone_w * 0.5 and not _done
	var pcol := UIStyle.AMBER if in_zone else UIStyle.BONE
	cv.draw_line(Vector2(px, track.end.y + 6), Vector2(px - 46, track.end.y + 40), Color(0, 0, 0, 0.6), 5.0)
	cv.draw_line(Vector2(px, track.end.y + 6), Vector2(px - 46, track.end.y + 40), Color(0.62, 0.62, 0.66), 3.0)
	cv.draw_rect(Rect2(px - 1.5, track.position.y - 8, 3, track.size.y + 14), pcol)
	cv.draw_colored_polygon(PackedVector2Array([Vector2(px - 6, track.position.y - 14), Vector2(px + 6, track.position.y - 14),
		Vector2(px, track.position.y - 6)]), pcol)

	# Напряжение — сегментная шкала.
	var tb := Rect2(c.x - 200, track.end.y + 60, 400, 10)
	var tcol := UIStyle.BONE.lerp(UIStyle.AMBER, clampf(_tension * 2.0, 0.0, 1.0))
	if _tension > 0.6:
		tcol = UIStyle.SIGNAL_RED
		tcol.a = 0.6 + 0.4 * sin(_t * 12.0)
	cv.draw_string(mono, Vector2(tb.position.x, tb.position.y - 6), tr("PICK_TENSION").to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, UIStyle.BONE_DIM)
	cv.draw_string(mono, Vector2(tb.position.x, tb.position.y - 6), "%03d%%" % int(clampf(_tension, 0.0, 1.0) * 100.0),
		HORIZONTAL_ALIGNMENT_RIGHT, tb.size.x, 11, tcol)
	UIStyle.draw_segments(cv, tb, _tension, 20, 2.0, tcol, Color(UIStyle.MILDEW, 0.45))

	if _flash > 0.0:
		cv.draw_rect(P.grow(2), Color(_flash_col, _flash * 0.6), false, 2.0)
	cv.draw_set_transform(Vector2.ZERO)


## Один штифт в своём канале: пружина, верхний штифт, нижний штифт.
func _draw_pin(cv: Control, x: float, body: Rect2, shear: float, i: int) -> void:
	var k := ease(_pin_k[i], -2.0)
	var pin_set := _set_pins[i]
	var active := i == _pin and not _done
	var ch := Rect2(x - 16, body.position.y + 8, 32, body.size.y - 16)
	cv.draw_rect(ch, Color(0, 0, 0, 0.55))
	cv.draw_rect(ch, Color(UIStyle.BONE, 0.14), false, 1.0)
	# Нижний (ключевой) штифт: не поднят — ниже линии среза, поднят — ровно до неё.
	var key_h := 46.0
	var key_top := lerpf(shear + 18.0, shear, k)
	var drv_h := 30.0
	var drv_top := key_top - drv_h - 1.0
	# Пружина от верха канала до верхнего штифта.
	var sp_top := ch.position.y + 2.0
	var pts := PackedVector2Array()
	var n := 7
	for s in n + 1:
		var yy := lerpf(sp_top, drv_top, float(s) / n)
		pts.append(Vector2(x + (-7.0 if s % 2 == 0 else 7.0), yy))
	cv.draw_polyline(pts, Color(UIStyle.BONE_DIM, 0.7), 1.0)
	cv.draw_rect(Rect2(x - 10, drv_top, 20, drv_h), Color(UIStyle.MILDEW, 0.95))
	cv.draw_rect(Rect2(x - 10, drv_top, 20, drv_h), Color(UIStyle.BONE, 0.25), false, 1.0)
	var col := UIStyle.BONE_DIM
	if pin_set:
		col = UIStyle.PHOSPHOR
	elif active:
		col = UIStyle.BONE.lerp(UIStyle.AMBER, 0.5 + 0.5 * sin(_t * 8.0))
	var kr := Rect2(x - 10, key_top, 20, key_h - 8)
	cv.draw_rect(kr, col)
	cv.draw_colored_polygon(PackedVector2Array([Vector2(x - 10, kr.end.y), Vector2(x + 10, kr.end.y),
		Vector2(x, kr.end.y + 8)]), col)
	cv.draw_rect(Rect2(kr.position.x + 2, kr.position.y + 2, 2, kr.size.y - 4), Color(1, 1, 1, 0.25))
	if active:
		UIStyle.draw_brackets(cv, ch.grow(4), 8.0, 2.0, Color(UIStyle.AMBER, 0.6 + 0.4 * sin(_t * 8.0)))
	# Номер штифта под каналом.
	cv.draw_string(UIStyle.mono(true), Vector2(x - 16, body.end.y + 16), "%02d" % (i + 1), HORIZONTAL_ALIGNMENT_CENTER, 32, 11,
		UIStyle.PHOSPHOR if pin_set else (UIStyle.AMBER if active else UIStyle.BONE_DIM))
