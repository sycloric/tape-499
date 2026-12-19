class_name NoteReader
extends CanvasLayer
## Чтение найденной записки. Лист бумаги нарисован кодом: чуть повёрнут,
## линовка, поля, кольцо от кофе, полоски скотча по углам, рваный низ.
## Текст — рукописный (Caveat) тёмными чернилами, ложится на линейки.
## Несколько страниц: «СТР. 01/03» сверху, стрелки по бокам, A/D.
##
## Ввод (перехватывается в _input, до игры): E / Esc — закрыть,
## A/D или ←/→ (и колесо мыши) — листать. Мышь видна, пока лист открыт,
## при закрытии снова захватывается. Игру на паузу не ставит (pause_game).

signal closed
signal page_changed(index: int)

const PAPER := Vector2(460, 540)
const RULE_TOP := 86.0
const RULE_STEP := 36.0
const MARGIN_X := 62.0
const INK := Color(0.12, 0.12, 0.2)
const PAPER_COL := Color(0.89, 0.86, 0.78)

## Ставить ли дерево на паузу, пока лист открыт.
var pause_game := false
## Вернуть захват мыши при закрытии.
var capture_mouse_on_close := true

var title_key := ""
var page_keys: Array[String] = []
var page := 0

var _dim: Control
var _paper: Control
var _osd: Control
var _arrows: Array[Control] = []
var _hints: HBoxContainer
var _shape := PackedVector2Array()
var _specks: Array = []
var _rng := RandomNumberGenerator.new()
var _rest_pos := Vector2.ZERO
var _rest_rot := -1.8
var _text_a := 1.0
var _fade := 0.0
var _flip := 0.0
var _t := 0.0
var _closing := false
var _busy := false
var _was_paused := false


## Открывает записку: title_key — ключ заголовка, page_keys — ключи страниц.
static func open(tree: SceneTree, title: String, pages: Array[String]) -> NoteReader:
	var n := NoteReader.new()
	n.title_key = title
	n.page_keys = pages.duplicate()
	var host: Node = tree.current_scene if tree.current_scene else tree.root
	host.add_child(n)
	return n


func _ready() -> void:
	UIStyle.ensure_strings()
	layer = 62  # выше VHS-слоя (60): мелкий текст остаётся чётким
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("ui_modal")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if pause_game:
		_was_paused = get_tree().paused
		get_tree().paused = true
	if page_keys.is_empty():
		page_keys.append("")
	_rng.seed = hash(title_key)
	_rest_rot = _rng.randf_range(-2.6, -1.0) * (1.0 if _rng.randf() < 0.6 else -1.0)
	_build_shape()

	_dim = Control.new()
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim.draw.connect(_draw_dim)
	_dim.gui_input.connect(_on_dim_input)
	add_child(_dim)
	# Раскладка под кадр 960×720 — по центру экрана (в 16:9 с полями), затемнение на всю ширину.
	var frame := Settings.frame_43(_dim)

	_paper = Control.new()
	_paper.size = PAPER
	_paper.pivot_offset = PAPER * 0.5
	_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paper.draw.connect(_draw_paper)
	_rest_pos = Vector2(480, 346) - PAPER * 0.5
	_paper.position = _rest_pos
	frame.add_child(_paper)

	# Стрелки листания по бокам листа.
	for d in [-1, 1]:
		var a := Control.new()
		a.size = Vector2(56, 96)
		a.position = Vector2(480 + d * 300 - 28, 346 - 48)
		a.mouse_filter = Control.MOUSE_FILTER_STOP
		a.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		a.set_meta("dir", d)
		a.set_meta("hot", 0.0)
		a.draw.connect(_draw_arrow.bind(a))
		a.mouse_entered.connect(func(): a.set_meta("hot", 1.0); UIStyle.sfx("hover"))
		a.mouse_exited.connect(func(): a.set_meta("hot", 0.0))
		a.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				turn(d))
		frame.add_child(a)
		_arrows.append(a)

	# Счётчик страниц сверху (между REC и SP).
	_osd = Control.new()
	_osd.position = Vector2(300, 26)
	_osd.size = Vector2(360, 34)
	_osd.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_osd.draw.connect(_draw_osd)
	frame.add_child(_osd)

	# Подсказки снизу (левее часов VHS).
	_hints = HBoxContainer.new()
	_hints.add_theme_constant_override("separation", 5)
	_hints.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(_hints)
	_hint(["E", "Esc"], "UI_NOTE_CLOSE")
	if page_keys.size() > 1:
		_hint(["A", "D"], "UI_PAGES")
	_hints.reset_size()
	_hints.position = Vector2(440 - _hints.get_combined_minimum_size().x * 0.5, 640)

	_open_anim()


func _hint(keys: Array, label_key: String) -> void:
	for k in keys:
		var kc := KeyCap.new(k, 13)
		kc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_hints.add_child(kc)
	var l := UIStyle.osd_label(tr(label_key).to_lower(), 13, UIStyle.BONE_DIM)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hints.add_child(l)
	var gap := Control.new()
	gap.custom_minimum_size.x = 16
	_hints.add_child(gap)


func _open_anim() -> void:
	UIStyle.sfx("open")
	_fade = 0.0
	_paper.position = _rest_pos + Vector2(0, 520)
	_paper.rotation_degrees = _rest_rot + 7.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(self, "_fade", 1.0, 0.3)
	tw.tween_property(_paper, "rotation_degrees", _rest_rot, 0.9).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	# Лист выезжает чуть выше места и мягко оседает.
	var tp := create_tween()
	tp.tween_property(_paper, "position", _rest_pos + Vector2(0, -12), 0.42).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tp.tween_property(_paper, "position", _rest_pos, 0.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Перелистнуть на dir страниц (-1 назад, +1 вперёд).
func turn(dir: int) -> void:
	var to := clampi(page + dir, 0, page_keys.size() - 1)
	if to == page or _busy or _closing:
		return
	_busy = true
	UIStyle.sfx("click")
	var tw := create_tween()
	tw.tween_property(self, "_text_a", 0.0, 0.1)
	tw.parallel().tween_property(_paper, "position", _rest_pos + Vector2(-dir * 14, -6), 0.1).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(self, "_flip", 1.0, 0.1)
	tw.tween_callback(func():
		page = to
		page_changed.emit(page))
	tw.tween_property(_paper, "position", _rest_pos, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(_paper, "rotation_degrees", _rest_rot + dir * 0.8, 0.12)
	tw.parallel().tween_property(self, "_text_a", 1.0, 0.22)
	tw.parallel().tween_property(self, "_flip", 0.0, 0.3)
	tw.tween_property(_paper, "rotation_degrees", _rest_rot, 0.25).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func(): _busy = false)


## Сразу показать страницу (без анимации).
func set_page(i: int) -> void:
	page = clampi(i, 0, page_keys.size() - 1)
	page_changed.emit(page)


## Убрать окно, не трогая мышь (смерть, катсцена): get_tree().call_group("ui_modal", "dismiss").
func dismiss() -> void:
	capture_mouse_on_close = false
	close()


## Закрыть лист (анимация, возврат мыши, сигнал closed).
func close() -> void:
	if _closing:
		return
	_closing = true
	UIStyle.sfx("close")
	var tw := create_tween().set_parallel(true)
	tw.tween_property(self, "_fade", 0.0, 0.25)
	tw.tween_property(_paper, "position", _rest_pos + Vector2(0, 560), 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_property(_paper, "rotation_degrees", _rest_rot - 6.0, 0.3)
	await tw.finished
	if pause_game:
		get_tree().paused = _was_paused
	if capture_mouse_on_close:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()
	queue_free()


func _on_dim_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed:
		if ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			turn(1)
		elif ev.button_index == MOUSE_BUTTON_WHEEL_UP:
			turn(-1)


func _input(event: InputEvent) -> void:
	if _closing:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_A, KEY_LEFT:
				turn(-1)
			KEY_D, KEY_RIGHT:
				turn(1)
			KEY_E, KEY_ESCAPE, KEY_TAB:
				close()
			_:
				return
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_t += delta
	for a in _arrows:
		var h: float = a.get_meta("hot")
		a.set_meta("shown", move_toward(float(a.get_meta("shown", 0.0)), h, delta * 8.0))
		a.queue_redraw()
	_dim.queue_redraw()
	_paper.queue_redraw()
	_osd.queue_redraw()


# ------------------------------------------------------------------ форма листа

func _build_shape() -> void:
	# Контур: ровный верх, чуть неровные бока, рваный низ.
	var w := PAPER.x
	var h := PAPER.y
	_shape.clear()
	_shape.append(Vector2(2, 0))
	_shape.append(Vector2(w - 1, 2))
	var y := 0.0
	while y < h - 40:
		y += 60.0
		_shape.append(Vector2(w - _rng.randf_range(0.0, 3.0), y))
	# Рваный край справа налево.
	var x := w
	var base := h - 22.0
	while x > 0.0:
		x -= _rng.randf_range(6.0, 16.0)
		var dip := _rng.randf_range(-9.0, 9.0) + sin(x * 0.03) * 6.0
		_shape.append(Vector2(maxf(x, 0.0), base + dip))
	y = h - 40
	while y > 20:
		_shape.append(Vector2(_rng.randf_range(0.0, 3.0), y))
		y -= 60.0
	# Крапинки и пятнышки.
	_specks.clear()
	for i in 70:
		_specks.append([Vector2(_rng.randf_range(10, w - 10), _rng.randf_range(10, h - 40)),
			_rng.randf_range(0.4, 1.6), _rng.randf_range(0.04, 0.16)])


# ------------------------------------------------------------------ рисование

func _draw_dim() -> void:
	var r := Rect2(Vector2.ZERO, _dim.size)
	_dim.draw_rect(r, Color(UIStyle.INK, 0.72 * _fade))
	UIStyle.draw_scanlines(_dim, r, 0.16 * _fade, 3.0)
	var y := fmod(_t * 70.0, r.size.y + 120.0) - 60.0
	_dim.draw_rect(Rect2(0, y, r.size.x, 22), Color(UIStyle.BONE, 0.02 * _fade))


func _draw_paper() -> void:
	var p := _paper
	# Тень под листом.
	var sh := PackedVector2Array()
	for v in _shape:
		sh.append(v + Vector2(9, 12))
	p.draw_colored_polygon(sh, Color(0, 0, 0, 0.45))
	# Сам лист: снизу чуть желтее и темнее.
	var cols := PackedColorArray()
	for v in _shape:
		var k := v.y / PAPER.y
		cols.append(PAPER_COL.lerp(Color(0.8, 0.75, 0.62), k * 0.7))
	p.draw_polygon(_shape, cols)
	# Пожелтевшие края.
	var edge := _shape.duplicate()
	edge.append(_shape[0])
	p.draw_polyline(edge, Color(0.6, 0.5, 0.3, 0.35), 3.0)
	p.draw_polyline(edge, Color(0.45, 0.38, 0.25, 0.5), 1.0)
	# Линовка и поля.
	var y := RULE_TOP
	while y < PAPER.y - 40.0:
		p.draw_rect(Rect2(14, y, PAPER.x - 28, 1), Color(0.42, 0.52, 0.68, 0.32))
		y += RULE_STEP
	p.draw_rect(Rect2(MARGIN_X, 8, 1, PAPER.y - 44), Color(0.78, 0.32, 0.3, 0.32))
	p.draw_rect(Rect2(MARGIN_X + 3, 8, 1, PAPER.y - 44), Color(0.78, 0.32, 0.3, 0.18))
	# Сгиб посередине.
	var fy := PAPER.y * 0.48
	p.draw_rect(Rect2(4, fy, PAPER.x - 8, 1), Color(1, 1, 1, 0.35))
	p.draw_rect(Rect2(4, fy + 1, PAPER.x - 8, 1), Color(0.3, 0.25, 0.15, 0.14))
	# Крапинки.
	for s in _specks:
		p.draw_circle(s[0], s[1], Color(0.3, 0.22, 0.1, s[2]))
	# Кольцо от кофейной кружки.
	var cc := Vector2(PAPER.x - 104, PAPER.y - 136)
	p.draw_circle(cc, 44.0, Color(0.55, 0.35, 0.15, 0.05))
	p.draw_arc(cc, 46.0, 0.2, TAU - 0.5, 48, Color(0.42, 0.25, 0.1, 0.3), 3.0)
	p.draw_arc(cc, 43.0, 1.0, TAU - 0.1, 48, Color(0.42, 0.25, 0.1, 0.16), 1.5)
	p.draw_arc(cc + Vector2(8, 4), 47.0, 3.6, 5.2, 24, Color(0.42, 0.25, 0.1, 0.14), 2.0)
	# Текст.
	var ink := Color(INK, _text_a)
	var tx := MARGIN_X + 14.0
	var tw := PAPER.x - tx - 26.0
	var line := 1
	if page == 0 and title_key != "":
		var tf := UIStyle.hand(700)
		var tpara := TextParagraph.new()
		tpara.add_string(tr(title_key), tf, 38)
		tpara.width = tw
		tpara.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND
		for i in mini(tpara.get_line_count(), 2):
			var base_y := RULE_TOP + RULE_STEP * (line - 1) - 7.0
			var asc := tpara.get_line_ascent(i)
			tpara.draw_line(p.get_canvas_item(), Vector2(tx, base_y - asc), i, ink)
			line += 1
		# Подчёркивание заголовка от руки.
		var uy := RULE_TOP + RULE_STEP * (line - 2) + 4.0
		p.draw_line(Vector2(tx, uy), Vector2(tx + minf(tw, 220.0), uy - 2.0), Color(INK, 0.55 * _text_a), 2.0)
		line += 1
	var body := tr(page_keys[page]) if page < page_keys.size() else ""
	var bf := UIStyle.hand(500)
	var para := TextParagraph.new()
	para.add_string(body, bf, 30)
	para.width = tw
	para.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	var max_lines := int((PAPER.y - 60.0 - RULE_TOP) / RULE_STEP) - line + 2
	for i in mini(para.get_line_count(), max_lines):
		var base_y := RULE_TOP + RULE_STEP * (line - 1) - 6.0
		var asc := para.get_line_ascent(i)
		# Чуть «растёкшиеся» чернила: тусклая копия со сдвигом.
		para.draw_line(p.get_canvas_item(), Vector2(tx + 0.6, base_y - asc + 0.5), i, Color(INK, 0.25 * _text_a))
		para.draw_line(p.get_canvas_item(), Vector2(tx, base_y - asc), i, ink)
		line += 1
	# Номер страницы от руки внизу.
	if page_keys.size() > 1:
		var nf := UIStyle.hand(600)
		p.draw_string(nf, Vector2(0, PAPER.y - 52), "— %d —" % (page + 1), HORIZONTAL_ALIGNMENT_CENTER, PAPER.x, 24, Color(INK, 0.6 * _text_a))
	# Полоски скотча по верхним углам.
	_tape(Vector2(30, 8), -38.0)
	_tape(Vector2(PAPER.x - 30, 8), 36.0)
	# Мелькание при перелистывании.
	if _flip > 0.0:
		p.draw_colored_polygon(_shape, Color(1, 1, 1, 0.12 * _flip))


func _tape(c: Vector2, deg: float) -> void:
	var p := _paper
	p.draw_set_transform(c, deg_to_rad(deg), Vector2.ONE)
	var w := 92.0
	var h := 26.0
	var poly := PackedVector2Array()
	# Неровные «оторванные» края по коротким сторонам.
	poly.append(Vector2(-w * 0.5, -h * 0.5))
	poly.append(Vector2(w * 0.5, -h * 0.5))
	poly.append(Vector2(w * 0.5 - 3, -h * 0.17))
	poly.append(Vector2(w * 0.5 + 1, h * 0.17))
	poly.append(Vector2(w * 0.5 - 2, h * 0.5))
	poly.append(Vector2(-w * 0.5, h * 0.5))
	poly.append(Vector2(-w * 0.5 + 3, h * 0.2))
	poly.append(Vector2(-w * 0.5 - 1, -h * 0.2))
	p.draw_colored_polygon(poly, Color(0.95, 0.92, 0.74, 0.62))
	p.draw_rect(Rect2(-w * 0.5, -h * 0.5, w, 3), Color(1, 1, 1, 0.25))
	p.draw_rect(Rect2(-w * 0.5, h * 0.5 - 2, w, 2), Color(0.5, 0.45, 0.3, 0.2))
	p.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_osd() -> void:
	var o := _osd
	var w := o.size.x
	var f := UIStyle.mono(true)
	var a := _fade
	var txt := "%s  %s / %s" % [tr("UI_PAGE").to_upper(), UIStyle.code(page + 1), UIStyle.code(page_keys.size())]
	var tw := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var x := (w - tw) * 0.5
	UIStyle.draw_split_text(o, f, Vector2(x, 22), txt, 16, Color(UIStyle.BONE, a), 0.6 + 2.5 * _flip)
	UIStyle.draw_brackets(o, Rect2(x - 16, 0, tw + 32, 32), 8.0, 1.0, Color(UIStyle.BONE, 0.5 * a))
	# Заголовок записки мелко над счётчиком не помещается — тег «ЗАПИСКА» слева.
	var lbl := tr("UI_NOTE").to_upper()
	var fm := UIStyle.mono()
	var lw := fm.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	o.draw_string(fm, Vector2(x - 26 - lw, 21), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(UIStyle.BONE_DIM, a))


func _draw_arrow(a: Control) -> void:
	var d: int = a.get_meta("dir")
	var can := (page + d) >= 0 and (page + d) < page_keys.size()
	if page_keys.size() <= 1:
		return
	var hot: float = a.get_meta("shown", 0.0) if can else 0.0
	var col := Color(UIStyle.BONE_DIM, 0.85).lerp(UIStyle.AMBER, hot) if can else Color(UIStyle.MILDEW, 0.6)
	col.a *= _fade
	var c := a.size * 0.5 + Vector2(d * 4.0 * hot, 0)
	var s := 16.0
	var pts := PackedVector2Array([c + Vector2(-d * s * 0.5, -s), c + Vector2(d * s * 0.5, 0), c + Vector2(-d * s * 0.5, s)])
	a.draw_polyline(pts, col, 3.0)
	if hot > 0.01:
		UIStyle.draw_brackets(a, Rect2(Vector2.ZERO, a.size), 10.0, 2.0, Color(UIStyle.AMBER, hot * _fade))
