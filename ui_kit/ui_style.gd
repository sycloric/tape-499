class_name UIStyle
extends RefCounted
## Общий стиль интерфейса «NIGHT SHIFT OSD»: цвета, шрифты, звуки, рисовалки.
## Все экраны и виджеты из ui_kit берут оформление отсюда, поэтому стиль
## меняется в одном месте. Описание стиля: ui_kit/docs/STYLE.md.

# ------------------------------------------------------------------ палитра
const BONE := Color(0.93, 0.89, 0.78)
const BONE_DIM := Color(0.64, 0.61, 0.53)
const MILDEW := Color(0.37, 0.35, 0.29)
const AMBER := Color(1.0, 0.71, 0.28)
const AMBER_DEEP := Color(0.79, 0.45, 0.12)
const SIGNAL_RED := Color(0.94, 0.25, 0.18)
const PHOSPHOR := Color(0.49, 0.95, 0.6)
const INK := Color(0.043, 0.039, 0.031)
const PANEL_FILL := Color(0.043, 0.039, 0.031, 0.9)
const SPLIT_RED := Color(1.0, 0.2, 0.15, 0.35)
const SPLIT_CYAN := Color(0.2, 0.75, 1.0, 0.35)

## Базовый размер кадра 4:3 (всё остальное масштабирует растяжение окна).
const BASE := Vector2(960, 720)
const SAFE := 48.0

# ------------------------------------------------------------------ шрифты
const _OSWALD_PATH := "res://assets/fonts/Oswald-Variable.ttf"
const _MONO_PATH := "res://ui_kit/fonts/IBMPlexMono-Regular.ttf"
const _MONO_BOLD_PATH := "res://ui_kit/fonts/IBMPlexMono-SemiBold.ttf"
const _HAND_PATH := "res://ui_kit/fonts/Caveat-Variable.ttf"
const _PIXEL_PATH := "res://assets/fonts/PressStart2P-Regular.ttf"

static var _fonts := {}


## Заголовки и кнопки (Oswald, плотный).
static func heading(weight := 600, spacing := 3) -> Font:
	var key := "h%d_%d" % [weight, spacing]
	if not _fonts.has(key):
		var f := FontVariation.new()
		f.base_font = load(_OSWALD_PATH)
		f.variation_opentype = {"wght": weight}
		f.spacing_glyph = spacing
		_fonts[key] = f
	return _fonts[key]


## Моноширинный шрифт экранных надписей камеры (IBM Plex Mono).
static func mono(bold := false) -> Font:
	var key := "mono_b" if bold else "mono"
	if not _fonts.has(key):
		_fonts[key] = load(_MONO_BOLD_PATH if bold else _MONO_PATH)
	return _fonts[key]


## Рукописный шрифт для записок.
static func hand(weight := 500) -> Font:
	var key := "hand%d" % weight
	if not _fonts.has(key):
		var f := FontVariation.new()
		f.base_font = load(_HAND_PATH)
		f.variation_opentype = {"wght": weight}
		_fonts[key] = f
	return _fonts[key]


static func pixel() -> Font:
	if not _fonts.has("pixel"):
		_fonts["pixel"] = load(_PIXEL_PATH)
	return _fonts["pixel"]


# ------------------------------------------------------------------ тексты
static var _strings_loaded := false


## Подключает строки интерфейса (ui_kit/localization/ui_strings.csv).
## Вызывается автоматически из виджетов; можно вызвать и вручную.
static func ensure_strings() -> void:
	if _strings_loaded:
		return
	_strings_loaded = true
	for loc in ["en", "ru"]:
		var p := "res://ui_kit/localization/ui_strings.%s.translation" % loc
		if ResourceLoader.exists(p):
			TranslationServer.add_translation(load(p))


# ------------------------------------------------------------------ звуки
## Звуковой хук интерфейса. Можно подменить своим: UIStyle.sound_hook = func(kind): ...
static var sound_hook: Callable

const _SFX_MAP := {
	"hover": ["hover", -11.0], "click": ["click", -4.0], "back": ["back", -4.0],
	"confirm": ["confirm", -6.0], "error": ["error", -5.0], "toggle": ["toggle", -7.0],
	"open": ["click", -9.0], "close": ["back", -9.0], "tick": ["hover", -16.0],
	"buy": ["confirm", -3.0],
}


static func sfx(kind: String) -> void:
	if sound_hook.is_valid():
		sound_hook.call(kind)
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	var audio := tree.root.get_node_or_null("Audio")
	if audio == null or not audio.has_method("ui"):
		return
	var m: Array = _SFX_MAP.get(kind, [kind, -6.0])
	audio.call("ui", m[0], m[1])


# ------------------------------------------------------------------ подписи
## Метка в стиле OSD: моно, капс, с тенью. max_width > 0 — перенос по словам.
static func osd_label(text: String, size := 16, color := BONE, bold := false, max_width := 0.0) -> Label:
	ensure_strings()
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", mono(bold))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if max_width > 0.0:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = max_width
	return l


## Заголовок (Oswald, капс).
static func title_label(text: String, size := 34, color := BONE) -> Label:
	ensure_strings()
	var l := Label.new()
	l.text = text
	l.uppercase = true
	l.add_theme_font_override("font", heading(620, 4))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Номер «главы» как в меню видеомагнитофона: 1 -> "01".
static func code(n: int, digits := 2) -> String:
	return str(n).pad_zeros(digits)


## Таймкод из секунд: 0:04:12.
static func timecode(sec: float, frames := false) -> String:
	var s := int(sec)
	var t := "%d:%02d:%02d" % [s / 3600, (s / 60) % 60, s % 60]
	if frames:
		t += ":%02d" % int(fmod(sec, 1.0) * 30.0)
	return t


# ------------------------------------------------------------------ рисование
## Уголки видоискателя вокруг прямоугольника.
static func draw_brackets(ci: CanvasItem, r: Rect2, length := 14.0, width := 2.0, col := AMBER) -> void:
	var p := r.position
	var e := r.end
	var lx := minf(length, r.size.x * 0.5)
	var ly := minf(length, r.size.y * 0.5)
	var h := width * 0.5
	# верх-лево
	ci.draw_rect(Rect2(p.x, p.y, lx, width), col)
	ci.draw_rect(Rect2(p.x, p.y, width, ly), col)
	# верх-право
	ci.draw_rect(Rect2(e.x - lx, p.y, lx, width), col)
	ci.draw_rect(Rect2(e.x - width, p.y, width, ly), col)
	# низ-лево
	ci.draw_rect(Rect2(p.x, e.y - width, lx, width), col)
	ci.draw_rect(Rect2(p.x, e.y - ly, width, ly), col)
	# низ-право
	ci.draw_rect(Rect2(e.x - lx, e.y - width, lx, width), col)
	ci.draw_rect(Rect2(e.x - width, e.y - ly, width, ly), col)
	if h < 0.0:
		pass


## Сегментная полоска (как индикатор батареи камеры). ratio 0..1.
## Последний частично заполненный сегмент рисуется тусклее.
static func draw_segments(ci: CanvasItem, r: Rect2, ratio: float, segments := 12, gap := 2.0,
		fill := BONE, empty := Color(MILDEW, 0.45)) -> void:
	segments = maxi(segments, 1)
	var w := (r.size.x - gap * (segments - 1)) / float(segments)
	var v := clampf(ratio, 0.0, 1.0) * segments
	for i in segments:
		var sr := Rect2(r.position.x + i * (w + gap), r.position.y, w, r.size.y)
		ci.draw_rect(sr, empty)
		var k := clampf(v - i, 0.0, 1.0)
		if k > 0.0:
			var c := fill
			if k < 1.0:
				c.a *= 0.35 + 0.65 * k
			ci.draw_rect(sr, c)


## Скошенный квадрат (ячейка инвентаря): срезан левый верхний угол.
static func chamfer_points(r: Rect2, cut := 10.0) -> PackedVector2Array:
	var p := r.position
	var e := r.end
	return PackedVector2Array([Vector2(p.x + cut, p.y), Vector2(e.x, p.y), Vector2(e.x, e.y),
		Vector2(p.x, e.y), Vector2(p.x, p.y + cut)])


static func draw_chamfer(ci: CanvasItem, r: Rect2, cut: float, fill: Color, border: Color, bw := 1.0) -> void:
	var pts := chamfer_points(r, cut)
	ci.draw_colored_polygon(pts, fill)
	var loop := pts.duplicate()
	loop.append(pts[0])
	ci.draw_polyline(loop, border, bw)


## Текст с хроматическим расслоением (для заголовков и «срыва» строки).
static func draw_split_text(ci: CanvasItem, font: Font, pos: Vector2, text: String, size: int,
		col: Color, split := 1.5, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	if split > 0.05:
		ci.draw_string(font, pos + Vector2(-split, 0), text, align, width, size, Color(SPLIT_RED, SPLIT_RED.a * col.a))
		ci.draw_string(font, pos + Vector2(split, 0), text, align, width, size, Color(SPLIT_CYAN, SPLIT_CYAN.a * col.a))
	ci.draw_string(font, pos, text, align, width, size, col)


## Строки развёртки поверх прямоугольника.
static func draw_scanlines(ci: CanvasItem, r: Rect2, alpha := 0.05, step := 3.0) -> void:
	var y := r.position.y
	var c := Color(0, 0, 0, alpha)
	while y < r.end.y:
		ci.draw_rect(Rect2(r.position.x, y, r.size.x, 1.0), c)
		y += step


## Стиль панели для Theme/PanelContainer: чернила + тонкая рамка.
static func panel_box(fill := PANEL_FILL, border_alpha := 0.16, margin := 18.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = Color(BONE, border_alpha)
	s.set_border_width_all(1)
	s.set_content_margin_all(margin)
	s.anti_aliasing = false
	return s


static func empty_box(margin := 0.0) -> StyleBoxEmpty:
	var s := StyleBoxEmpty.new()
	s.set_content_margin_all(margin)
	return s


## Прозрачная текстура нужного размера (чтобы спрятать штатные значки контролов).
static func blank(w := 1, h := 1) -> Texture2D:
	var img := Image.create(maxi(w, 1), maxi(h, 1), false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	return ImageTexture.create_from_image(img)


# ------------------------------------------------------------------ иконки
static var _icons := {}


## Иконка из ui_kit/icons/<id>.svg (или .png). Нет файла — null.
static func icon(id: String) -> Texture2D:
	if _icons.has(id):
		return _icons[id]
	var tex: Texture2D = null
	for ext in ["svg", "png"]:
		var p := "res://ui_kit/icons/%s.%s" % [id, ext]
		if ResourceLoader.exists(p):
			tex = load(p)
			break
	_icons[id] = tex
	return tex


# ------------------------------------------------------------------ анимации
## Появление «как включение кинескопа»: сжатая полоска раскрывается по высоте.
static func crt_open(c: Control, time := 0.2) -> Tween:
	c.pivot_offset = c.size * 0.5
	c.scale = Vector2(1.04, 0.02)
	c.modulate.a = 0.0
	var tw := c.create_tween().set_parallel(true)
	tw.tween_property(c, "modulate:a", 1.0, time * 0.5)
	tw.tween_property(c, "scale:y", 1.0, time).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "scale:x", 1.0, time * 1.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	return tw


static func crt_close(c: Control, time := 0.14) -> Tween:
	c.pivot_offset = c.size * 0.5
	var tw := c.create_tween().set_parallel(true)
	tw.tween_property(c, "scale:y", 0.02, time).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	tw.tween_property(c, "modulate:a", 0.0, time)
	return tw
