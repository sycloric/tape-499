class_name TapeFx
extends RefCounted
## Общие эффекты экранов «плёнки» (смерть, финал, загрузка):
## шейдер кадра (стоп-кадр, схлопывание в линию, шум), рваный текст,
## счётчики плёнки с перекатом цифр и значки кнопок видеомагнитофона.
## Стиль — ui_kit/docs/STYLE.md, цвета и шрифты — UIStyle.

# ------------------------------------------------------------------ шейдер кадра
## Один шейдер на всё: стоп-кадр (freeze), схлопывание кадра в линию (sy) и
## в точку (sx), белое свечение линии кинескопа, срыв трекинга и «снег».
const SCREEN_SHADER := """
shader_type canvas_item;
uniform sampler2D freeze : filter_linear, repeat_disable;
uniform float use_freeze = 0.0;
uniform float sx = 1.0;
uniform float sy = 1.0;
uniform float glow = 0.0;
uniform float noise = 0.0;
uniform float jitter = 0.0;
uniform float dim = 1.0;
uniform float alpha = 1.0;
uniform float grey = 0.0;
uniform float calm = 0.0; // щадящий режим: снег и срывы меняются редко и мягко

float h12(vec2 p){
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment(){
	vec2 uv = UV;
	float t = floor(TIME * mix(24.0, 2.0, calm));
	// срыв трекинга: полосы строк уезжают вбок
	float row = floor(uv.y * 120.0);
	float zone = step(0.72, h12(vec2(floor(uv.y * 14.0), t)));
	float tear = (h12(vec2(row, t)) - 0.5) * jitter * 0.07 * zone;
	vec2 c = uv - 0.5;
	vec2 q = vec2(c.x / max(sx, 0.0001), c.y / max(sy, 0.0001)) + 0.5;
	q.x += tear;
	float inside = step(abs(c.x), sx * 0.5) * step(abs(c.y), sy * 0.5);
	vec3 col = vec3(0.0);
	if (use_freeze > 0.5) {
		float ca = 0.002 + jitter * 0.006;
		vec3 img;
		img.r = texture(freeze, q + vec2(ca, 0.0)).r;
		img.g = texture(freeze, q).g;
		img.b = texture(freeze, q - vec2(ca, 0.0)).b;
		float l = dot(img, vec3(0.299, 0.587, 0.114));
		img = mix(img, vec3(l) * vec3(1.0, 0.95, 0.85), grey);
		col = img * inside;
	}
	// линия кинескопа: чем уже кадр, тем ярче
	col = mix(col, vec3(1.0, 0.97, 0.9), glow * inside);
	float halo = glow * exp(-max(abs(c.y) - sy * 0.5, 0.0) * 140.0) * step(abs(c.x), sx * 0.5 + 0.012);
	col += vec3(0.95, 0.85, 0.65) * halo * 0.55;
	// «снег»: крупные пиксели, прокатывающаяся тёмная полоса
	vec2 px = floor(FRAGCOORD.xy / 2.0);
	float n = h12(px + vec2(t * 17.0, t * 31.0));
	float band = 0.8 + 0.2 * sin((uv.y + TIME * 0.7) * 11.0);
	float roll = smoothstep(0.0, 0.05, abs(fract(uv.y * 0.8 - TIME * 0.35) - 0.5) - 0.03);
	vec3 nc = vec3(mix(n, 0.35 + 0.3 * n, calm)) * band * mix(0.45, 1.0, roll) * vec3(0.93, 0.9, 0.82);
	col = mix(col, nc, noise);
	COLOR = vec4(col * dim, alpha);
}
"""

static var _shader: Shader


## Материал кадра (у каждого экрана свой экземпляр, параметры независимы).
static func screen_material() -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SCREEN_SHADER
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("calm", 1.0 if calm() else 0.0)  # щадящий режим
	return m


## Щадящий режим (Settings.reduce_flashing): меньше вспышек и мерцания.
static func calm() -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	var st: Node = tree.root.get_node_or_null("Settings") if tree != null else null
	return st != null and bool(st.call("calm"))


## Полноэкранный прямоугольник с шейдером кадра.
static func screen_rect() -> ColorRect:
	var r := ColorRect.new()
	r.color = Color.WHITE
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.material = screen_material()
	return r


# ------------------------------------------------------------------ текст
## Подбирает размер шрифта, чтобы строка влезла в ширину.
static func fit_size(font: Font, text: String, max_w: float, size: int, min_size := 9) -> int:
	var s := size
	while s > min_size and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x > max_w:
		s -= 1
	return s


## Обрезает строку многоточием, если не влезает даже мелким шрифтом.
static func ellipsize(font: Font, text: String, max_w: float, size: int) -> String:
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= max_w:
		return text
	var t := text
	while t.length() > 1 and font.get_string_size(t + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > max_w:
		t = t.left(t.length() - 1)
	return t.strip_edges() + "…"


## Надпись OSD с тенью; ужимается под ширину. Возвращает ширину надписи.
static func draw_osd(ci: CanvasItem, pos: Vector2, text: String, size: int, col: Color,
		max_w := -1.0, bold := true) -> float:
	var f := UIStyle.mono(bold)
	var s := size
	if max_w > 0.0:
		s = fit_size(f, text, max_w, size, 9)
		text = ellipsize(f, text, max_w, s)
	ci.draw_string(f, pos + Vector2(1, 2), text, HORIZONTAL_ALIGNMENT_LEFT, -1, s, Color(0, 0, 0, 0.75 * col.a))
	ci.draw_string(f, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, s, col)
	return f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x


## Метка с автопереносом и подбором шрифта под высоту (max_lines строк).
static func fit_wrap_label(l: Label, width: float, size: int, max_lines: int, min_size := 12) -> void:
	var f: Font = l.get_theme_font("font")
	var s := size
	while s > min_size:
		var h := f.get_multiline_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, width, s).y
		if h <= f.get_height(s) * max_lines + 1.0:
			break
		s -= 1
	l.add_theme_font_size_override("font_size", s)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = width
	l.max_lines_visible = max_lines
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS


# ------------------------------------------------------------------ значки
## Значки кнопок видеомагнитофона, рисуются кодом (шрифты их не везде имеют).
## kind: play, rew, ff, stop, pause, eject, rec. c — центр, h — высота.
## Возвращает ширину значка.
static func draw_glyph(ci: CanvasItem, kind: String, c: Vector2, h: float, col: Color) -> float:
	var hh := h * 0.5
	match kind:
		"play":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-hh * 0.8, -hh), c + Vector2(hh * 0.8, 0),
				c + Vector2(-hh * 0.8, hh)]), col)
			return h * 0.8
		"rew", "ff":
			var s := -1.0 if kind == "rew" else 1.0
			for i in 2:
				var ox := (float(i) - 0.5) * hh * 0.95 * s
				ci.draw_colored_polygon(PackedVector2Array([c + Vector2(ox - hh * 0.5 * s, -hh),
					c + Vector2(ox + hh * 0.5 * s, 0), c + Vector2(ox - hh * 0.5 * s, hh)]), col)
			return h * 0.98
		"stop":
			ci.draw_rect(Rect2(c - Vector2(hh, hh) * 0.82, Vector2(h, h) * 0.82), col)
			return h * 0.82
		"pause":
			ci.draw_rect(Rect2(c + Vector2(-hh * 0.75, -hh * 0.85), Vector2(hh * 0.5, h * 0.85)), col)
			ci.draw_rect(Rect2(c + Vector2(hh * 0.25, -hh * 0.85), Vector2(hh * 0.5, h * 0.85)), col)
			return h * 0.75
		"eject":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-hh * 0.9, hh * 0.25), c + Vector2(0, -hh),
				c + Vector2(hh * 0.9, hh * 0.25)]), col)
			ci.draw_rect(Rect2(c + Vector2(-hh * 0.9, hh * 0.55), Vector2(h * 0.9, hh * 0.38)), col)
			return h * 0.9
		"rec":
			ci.draw_circle(c, hh * 0.7, col)
			return h * 0.7
	return 0.0


## Ширина значка высотой h.
static func glyph_width(kind: String, h: float) -> float:
	match kind:
		"play": return h * 0.8
		"rew", "ff": return h * 0.98
		"stop": return h * 0.82
		"pause": return h * 0.75
		"eject": return h * 0.9
		"rec": return h * 0.7
	return 0.0


## Строка OSD «значок + текст» (pos — начало базовой линии). Возвращает общую ширину.
static func draw_osd_glyph(ci: CanvasItem, pos: Vector2, kind: String, text: String, size: int,
		col: Color, max_w := -1.0) -> float:
	var gh := size * 0.74
	var gw := glyph_width(kind, gh)
	var c := Vector2(pos.x + gw * 0.5, pos.y - size * 0.36)
	draw_glyph(ci, kind, c + Vector2(1, 2), gh, Color(0, 0, 0, 0.7 * col.a))
	draw_glyph(ci, kind, c, gh, col)
	var x := pos.x + gw + size * 0.45
	var w := draw_osd(ci, Vector2(x, pos.y), text, size, col, max_w - (x - pos.x) if max_w > 0.0 else -1.0)
	return x - pos.x + w


# ------------------------------------------------------------------ рваный текст
## Крупная надпись со «срывом трекинга»: текст порезан на полосы, полосы
## уезжают вбок, по краям цветные «призраки». tear 0..1 — сила срыва.
class TearText extends Control:
	var text := ""
	var font: Font
	var font_size := 48
	var color := UIStyle.BONE
	var split := 1.5
	var tear := 0.0
	var bands := 7
	var center := true
	var flicker := 0.0   ## 0..1 — случайное мигание яркости
	var _offs := PackedFloat32Array()
	var _cells: Array[Control] = []
	var _acc := 0.0
	var _bright := 1.0

	func _init(t := "", f: Font = null, fs := 48, col := UIStyle.BONE) -> void:
		text = t
		font = f if f != null else UIStyle.pixel()
		font_size = fs
		color = col
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _ready() -> void:
		_offs.resize(bands)
		for i in bands:
			var c := Control.new()
			c.clip_contents = true
			c.mouse_filter = Control.MOUSE_FILTER_IGNORE
			c.draw.connect(_draw_band.bind(c, i))
			add_child(c)
			_cells.append(c)
		resized.connect(_layout)
		_layout()

	func _layout() -> void:
		var bh := size.y / float(bands)
		for i in _cells.size():
			var c := _cells[i]
			c.position = Vector2(0, floorf(i * bh))
			c.size = Vector2(size.x, ceilf(bh) + 1.0)

	func _process(delta: float) -> void:
		_acc += delta
		if TapeFx.calm():  # щадящий режим: текст стоит ровно, без срывов и мигания
			_offs.fill(0.0)
			_bright = 1.0
		elif _acc > 0.05:
			_acc = 0.0
			for i in bands:
				_offs[i] = randf_range(-1.0, 1.0) * 30.0 * tear if randf() < 0.25 + tear * 0.5 else 0.0
			_bright = 1.0 - (randf() * flicker * 0.6 if randf() < 0.3 else 0.0)
		for c in _cells:
			c.queue_redraw()

	func fitted_size() -> int:
		return TapeFx.fit_size(font, text, size.x - 12.0, font_size, 10)

	func _draw_band(c: Control, i: int) -> void:
		var fs := fitted_size()
		var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var x := (size.x - tw) * 0.5 if center else 0.0
		var base := (size.y + font.get_ascent(fs) - font.get_descent(fs)) * 0.5
		var pos := Vector2(x + _offs[i], base - c.position.y)
		var col := color
		col.v *= _bright
		var sp := split + tear * 6.0
		if TapeFx.calm():  # щадящий режим
			sp = minf(split, 1.0)
		c.draw_string(font, pos + Vector2(2, 3), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.6 * col.a))
		UIStyle.draw_split_text(c, font, pos, text, fs, col, sp)


# ------------------------------------------------------------------ счётчик плёнки
## Счётчик как у магнитофона: подпись сверху, ниже ячейки-колёсики с цифрами,
## цифры при смене значения перекатываются. time_mode — значение в секундах,
## показывается таймкодом H:MM:SS.
class Counter extends Control:
	var label := ""          ## ключ перевода подписи
	var value := 0
	var digits := 3
	var accent := UIStyle.BONE
	var time_mode := false
	var centered := true     ## подпись и цифры по центру своей ширины
	var shown := 0.0
	var _cells: Array[Control] = []
	var _last_tick := -1
	var _tick_cool := 0.0

	const CELL := Vector2(24, 36)
	const GAP := 3.0
	const LABEL_H := 22.0
	const LABEL_FS := 12

	func _init(label_key := "", v := 0, n_digits := 3, col := UIStyle.BONE) -> void:
		label = label_key
		value = v
		digits = n_digits
		accent = col
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _ready() -> void:
		UIStyle.ensure_strings()
		_rebuild()
		custom_minimum_size.y = LABEL_H + CELL.y + 8.0

	func _chars() -> String:
		if time_mode:
			return UIStyle.timecode(shown)
		return str(int(floor(shown))).pad_zeros(digits)

	func _cells_w() -> float:
		var w := 0.0
		for c in _cells:
			w += c.size.x + GAP
		return maxf(w - GAP, 0.0)

	func _rebuild() -> void:
		for c in _cells:
			c.queue_free()
		_cells.clear()
		var s := _chars()
		for i in s.length():
			var c := Control.new()
			c.clip_contents = true
			c.mouse_filter = Control.MOUSE_FILTER_IGNORE
			c.size = Vector2(10.0 if s[i] == ":" else CELL.x, CELL.y)
			c.draw.connect(_draw_cell.bind(c, i))
			add_child(c)
			_cells.append(c)
		var lw := UIStyle.mono(true).get_string_size(tr(label).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_FS).x
		custom_minimum_size.x = maxf(custom_minimum_size.x, maxf(_cells_w(), minf(lw, 260.0)))
		_place()

	func _place() -> void:
		var x := (size.x - _cells_w()) * 0.5 if centered else 0.0
		x = maxf(floorf(x), 0.0)
		for c in _cells:
			c.position = Vector2(x, LABEL_H)
			x += c.size.x + GAP

	## Плавно докрутить до значения.
	func roll_to(v: int, time := 0.9, delay := 0.0) -> Tween:
		value = v
		var tw := create_tween()
		tw.tween_interval(delay)
		tw.tween_property(self, "shown", float(v), time).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		return tw

	func set_now(v: int) -> void:
		value = v
		shown = float(v)

	func _process(delta: float) -> void:
		if _chars().length() != _cells.size():
			_rebuild()
		_place()
		var cur := int(floor(shown))
		_tick_cool -= delta
		if cur != _last_tick:
			if _last_tick >= 0 and _tick_cool <= 0.0 and is_visible_in_tree():
				UIStyle.sfx("tick")
				_tick_cool = 0.06
			_last_tick = cur
		queue_redraw()
		for c in _cells:
			c.queue_redraw()

	func _draw() -> void:
		var f := UIStyle.mono(true)
		var t := tr(label).to_upper()
		var fs := TapeFx.fit_size(f, t, size.x, LABEL_FS, 9)
		t = TapeFx.ellipsize(f, t, size.x, fs)
		var tw := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var lx := (size.x - tw) * 0.5 if centered else 0.0
		TapeFx.draw_osd(self, Vector2(lx, 14), t, fs, UIStyle.BONE_DIM)
		# засечка цвета акцента под цифрами
		if not _cells.is_empty():
			var x0 := _cells[0].position.x
			draw_rect(Rect2(x0, LABEL_H + CELL.y + 4, _cells_w(), 2), Color(accent, 0.85))

	func _draw_cell(c: Control, i: int) -> void:
		var s := _chars()
		if i >= s.length():
			return
		var ch := s[i]
		var r := Rect2(Vector2.ZERO, c.size)
		var f := UIStyle.mono(true)
		var fs := 26
		var base := (c.size.y + f.get_ascent(fs) - f.get_descent(fs)) * 0.5
		if ch == ":":
			var cw := f.get_string_size(":", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			c.draw_string(f, Vector2((c.size.x - cw) * 0.5, base), ":", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, accent)
			return
		c.draw_rect(r, Color(UIStyle.INK, 0.95))
		c.draw_rect(Rect2(0, c.size.y * 0.5, c.size.x, 1), Color(UIStyle.BONE, 0.07))
		var d := int(ch) if ch.is_valid_int() else 0
		# доля переката: у младшей цифры и у тех, под которыми одни девятки
		var frac := 0.0
		if not time_mode and ch.is_valid_int():
			var p10 := int(pow(10, s.length() - 1 - i))
			if int(floor(shown)) % p10 == p10 - 1:
				frac = shown - floor(shown)
		var dw := f.get_string_size(str(d), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var x := (c.size.x - dw) * 0.5
		var off := frac * c.size.y
		c.draw_string(f, Vector2(x, base - off), str(d), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, accent)
		if frac > 0.001:
			c.draw_string(f, Vector2(x, base - off + c.size.y), str((d + 1) % 10), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, accent)
		# затемнение верха и низа колёсика
		c.draw_rect(Rect2(0, 0, c.size.x, 5), Color(0, 0, 0, 0.45))
		c.draw_rect(Rect2(0, c.size.y - 5, c.size.x, 5), Color(0, 0, 0, 0.45))
		var loop := PackedVector2Array([Vector2(0.5, 0.5), Vector2(c.size.x - 0.5, 0.5),
			Vector2(c.size.x - 0.5, c.size.y - 0.5), Vector2(0.5, c.size.y - 0.5), Vector2(0.5, 0.5)])
		c.draw_polyline(loop, Color(UIStyle.BONE, 0.18), 1.0)


## Полоса счётчиков: тёмная подложка, линии сверху/снизу, разделители колонок.
class CounterStrip extends HBoxContainer:
	const ROW_H := 88.0

	func _init() -> void:
		add_theme_constant_override("separation", 0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	## Добавить счётчик в свою колонку.
	func add_counter(label_key: String, v: int, n_digits := 3, col := UIStyle.BONE, time := false) -> Counter:
		var cc := CenterContainer.new()
		cc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cc.custom_minimum_size.y = ROW_H
		cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(cc)
		var c := Counter.new(label_key, v, n_digits, col)
		c.time_mode = time
		cc.add_child(c)
		return c

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(UIStyle.INK, 0.72))
		UIStyle.draw_scanlines(self, r, 0.05, 3.0)
		draw_rect(Rect2(0, 0, size.x, 1), Color(UIStyle.BONE, 0.16))
		draw_rect(Rect2(0, size.y - 1, size.x, 1), Color(UIStyle.BONE, 0.16))
		var kids := get_children()
		for i in range(1, kids.size()):
			var k := kids[i] as Control
			draw_rect(Rect2(k.position.x, 14, 1, size.y - 28), Color(UIStyle.BONE, 0.12))
		# короткие засечки по краям, как метки на шкале
		for x in [0.0, size.x - 2.0]:
			draw_rect(Rect2(x, 0, 2, 10), Color(UIStyle.BONE, 0.5))
			draw_rect(Rect2(x, size.y - 10, 2, 10), Color(UIStyle.BONE, 0.5))


# ------------------------------------------------------------------ кнопка со значком
## Квадратная «клавиша пульта» со значком слева от OsdButton: загорается
## янтарём, когда кнопка выбрана. Ставится в HBox рядом с кнопкой.
class GlyphTab extends Control:
	var kind := "play"
	var button: Button
	var _k := 0.0

	func _init(glyph := "play", btn: Button = null) -> void:
		kind = glyph
		button = btn
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(46, 46)

	func _process(delta: float) -> void:
		var hot := button != null and (button.has_focus() or button.is_hovered()) and not button.disabled
		_k = move_toward(_k, 1.0 if hot else 0.0, delta * 9.0)
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2(0, 2), Vector2(size.x - 6, size.y - 4))
		var fill := Color(UIStyle.INK, 0.9).lerp(UIStyle.AMBER, _k)
		var border := Color(UIStyle.BONE, 0.25).lerp(UIStyle.AMBER, _k)
		UIStyle.draw_chamfer(self, r, 8.0, fill, border, 1.0)
		var col := UIStyle.BONE.lerp(UIStyle.INK, _k)
		TapeFx.draw_glyph(self, kind, r.get_center(), 16.0, col)


## OsdButton со значком-клавишей слева. Возвращает HBox; сама кнопка — .get_meta("button").
static func glyph_button(text_key: String, idx: int, glyph: String, width := 420.0) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.custom_minimum_size.x = width
	var b := OsdButton.new(text_key, idx)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var tab := GlyphTab.new(glyph, b)
	row.add_child(tab)
	row.add_child(b)
	row.set_meta("button", b)
	return row
