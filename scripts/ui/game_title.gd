class_name GameTitle
extends Control
## Логотип игры в меню: картинка TAPE 499 / ПЛЁНКА 499 с «живой» плёнкой:
## лёгкое мерцание, редкие срывы трекинга (расслоение цвета + сдвиг полосы
## кадра + бегущая строка), медленное янтарное свечение таблички «499».
##
## КАК ЗАМЕНИТЬ ЛОГОТИП:
##  1. Положи свою PNG с прозрачным фоном (ширина ~1600 px) вместо
##     ui_kit/branding/logo_en.png и logo_ru.png — или впиши свои пути ниже.
##  2. В окне «Импорт» у картинки включи Mipmaps → Generate (иначе мелкий
##     логотип будет «рябить»), нажми Reimport.
##  3. Если на новой картинке нет таблички с номером — поставь PLATE_UV = {}
##     (свечение пропадёт). Если она в другом месте — поправь доли ниже.
##  Нет файла — рисуется просто текст `title` шрифтом Oswald, как раньше.
##  Исходник логотипа (вектор): ui_kit/branding/logo_*.svg, генератор
##  ui_kit/tools/logo_gen.py, рендер PNG: ui_kit/tools/render_logo.gd.

## Картинки логотипа по языку (ключ — начало кода языка).
const LOGO_PATHS := {
	"en": "res://ui_kit/branding/logo_en.png",
	"ru": "res://ui_kit/branding/logo_ru.png",
}
const LOGO_DEFAULT := "en"
## Основная картинка логотипа (её же берут заставка и финал). Если картинок по
## языкам нет, используется она.
const LOGO_PATH := "res://ui_kit/branding/logo_en.png"
## Где на картинке табличка «499» (доли ширины/высоты) — там пульсирует свечение.
const PLATE_UV := {
	"en": Rect2(0.574, 0.039, 0.338, 0.708),
	"ru": Rect2(0.657, 0.128, 0.272, 0.642),
}
## Пропорции места под логотип (картинка вписывается с сохранением пропорций).
const BOX_RATIO := 128.0 / 520.0

const FONT := preload("res://assets/fonts/Oswald-Variable.ttf")
const AMBER := Color(1.0, 0.71, 0.28)
const BONE := Color(0.93, 0.89, 0.78)

## Запасной текст, если картинки нет.
@export var title := "LIMINAL"
## Кегль запасного текста.
@export var font_size := 118
## Ширина логотипа в пикселях кадра 960×720 (в меню 520, в заставке больше).
@export var logo_width := 520.0

var _font: FontVariation
var _tex: Texture2D
var _lang := ""
var _glow_tex: GradientTexture2D
var _glitch := 0.0          # сколько ещё длится срыв
var _glitch_len := 0.2
var _next := 2.0            # до следующего срыва
var _band := Vector2.ZERO   # полоса срыва: (верх, высота) в долях
var _band_dx := 0.0
var _t := 0.0
var _reveal := 1.0          # 0..1: насколько логотип проявился (reveal)


func _ready() -> void:
	_font = FontVariation.new()
	_font.base_font = FONT
	_font.variation_opentype = {"wght": 700}
	_font.spacing_glyph = 10
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	_glow_tex = GradientTexture2D.new()
	_glow_tex.gradient = g
	_glow_tex.fill = GradientTexture2D.FILL_RADIAL
	_glow_tex.fill_from = Vector2(0.5, 0.5)
	_glow_tex.fill_to = Vector2(1.0, 0.5)
	_glow_tex.width = 128
	_glow_tex.height = 64
	_reload()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_reload()


## Берёт картинку под текущий язык.
func _reload() -> void:
	var loc := TranslationServer.get_locale()
	var lang := LOGO_DEFAULT
	for k: String in LOGO_PATHS:
		if loc.begins_with(k):
			lang = k
	_lang = lang
	_tex = null
	var path: String = LOGO_PATHS.get(lang, "")
	if path != "" and ResourceLoader.exists(path):
		_tex = load(path)
	elif ResourceLoader.exists(LOGO_PATH):
		_tex = load(LOGO_PATH)
	if _tex:
		custom_minimum_size = _box()
	else:
		custom_minimum_size = Vector2(560, font_size * 1.05)
	size = custom_minimum_size
	queue_redraw()


func _process(delta: float) -> void:
	if _reveal < 1.0:
		self_modulate.a = _reveal * (0.55 + 0.45 * randf())
		if TapeFx.calm():  # щадящий режим: просто плавное проявление
			self_modulate.a = _reveal
	elif self_modulate.a < 1.0:
		self_modulate.a = 1.0
	_t += delta
	_next -= delta
	if _next <= 0.0:
		_start_glitch(randf_range(0.16, 0.38))
	_glitch = maxf(_glitch - delta, 0.0)
	queue_redraw()


func _start_glitch(len: float) -> void:
	if TapeFx.calm():  # щадящий режим: срывов и расслоения нет
		_glitch = 0.0
		_next = randf_range(3.0, 7.0)
		return
	_glitch_len = len
	_glitch = len
	_next = randf_range(3.0, 7.0)
	_band = Vector2(randf_range(0.15, 0.7), randf_range(0.08, 0.22))
	_band_dx = randf_range(8.0, 22.0) * (1.0 if randf() < 0.7 else -1.0)


## Прямоугольник картинки внутри BOX (по левому краю, по центру по высоте).
func _logo_rect() -> Rect2:
	var ts := _tex.get_size()
	var k := minf(_box().x / ts.x, _box().y / ts.y)
	var s := ts * k
	return Rect2(Vector2(0, (_box().y - s.y) * 0.5), s)


func _draw() -> void:
	if _tex == null:
		_draw_text()
		return
	var r := _logo_rect()
	var ts := _tex.get_size()
	var g := _glitch > 0.0
	var k := _glitch / _glitch_len if g else 0.0   # 1 → 0 за время срыва
	var flick := 0.94 + 0.06 * sin(_t * 29.0) * sin(_t * 6.7)
	if TapeFx.calm():  # щадящий режим: без дрожания яркости
		flick = 1.0

	# Свечение таблички: медленная пульсация, при срыве вспыхивает.
	var plate: Rect2 = PLATE_UV.get(_lang, Rect2())
	if plate.size != Vector2.ZERO:
		var pr := Rect2(r.position + plate.position * r.size, plate.size * r.size)
		var pulse := 0.5 + 0.5 * sin(_t * 1.6)
		var a := 0.10 + 0.16 * pulse + 0.2 * k
		draw_texture_rect(_glow_tex, pr.grow_individual(pr.size.x * 0.35, pr.size.y * 0.6, pr.size.x * 0.35, pr.size.y * 0.6),
			false, Color(AMBER, a))

	if g:
		# Расслоение цвета: красная и голубая копии разъезжаются.
		var off := 3.0 + 7.0 * k
		draw_texture_rect(_tex, Rect2(r.position + Vector2(-off, 0), r.size), false, Color(1.0, 0.2, 0.15, 0.45))
		draw_texture_rect(_tex, Rect2(r.position + Vector2(off, 1), r.size), false, Color(0.2, 0.75, 1.0, 0.4))
		# Картинка тремя кусками: полоса срыва сдвинута вбок.
		var y0 := _band.x
		var y1 := minf(_band.x + _band.y, 1.0)
		_draw_slice(r, ts, 0.0, y0, 0.0, flick)
		_draw_slice(r, ts, y0, y1, _band_dx * k, flick)
		_draw_slice(r, ts, y1, 1.0, 0.0, flick)
		# Бегущая строка трекинга сверху вниз.
		var ly := r.position.y + r.size.y * (1.0 - k) * 1.1 - 4.0
		draw_rect(Rect2(Vector2(r.position.x - 30.0, ly), Vector2(r.size.x + 60.0, 2.0)), Color(BONE, 0.55))
		for i in 6:
			draw_rect(Rect2(Vector2(randf_range(r.position.x, r.end.x), ly + randf_range(-6, 6)),
				Vector2(randf_range(10, 60), 1.0)), Color(BONE, 0.35))
	else:
		draw_texture_rect(_tex, r, false, Color(1, 1, 1, flick))
		# Слабая строка трекинга изредка проплывает и в спокойном состоянии.
		var cyc := fmod(_t, 9.0) / 9.0
		if cyc < 0.25:
			var ly := r.position.y + r.size.y * (cyc / 0.25)
			draw_rect(Rect2(Vector2(r.position.x, ly), Vector2(r.size.x, 1.0)), Color(BONE, 0.10))


func _draw_slice(r: Rect2, ts: Vector2, v0: float, v1: float, dx: float, a: float) -> void:
	if v1 <= v0:
		return
	var src := Rect2(Vector2(0, ts.y * v0), Vector2(ts.x, ts.y * (v1 - v0)))
	var dst := Rect2(r.position + Vector2(dx, r.size.y * v0), Vector2(r.size.x, r.size.y * (v1 - v0)))
	draw_texture_rect_region(_tex, dst, src, Color(1, 1, 1, a))


## Запасной вариант: надпись шрифтом (как в старой версии).
func _draw_text() -> void:
	var base := Vector2(0, font_size * 0.86)
	var g := _glitch > 0.0
	var off := 2.0 + (randf_range(4.0, 10.0) if g else 0.0)
	var jitter := Vector2(randf_range(-6, 6), 0) if g else Vector2.ZERO
	var flick := 0.92 + 0.08 * sin(_t * 31.0) * sin(_t * 7.3)
	if TapeFx.calm():  # щадящий режим
		flick = 1.0
	draw_string(_font, base + Vector2(-off, 0) + jitter, title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(1.0, 0.15, 0.1, 0.55))
	draw_string(_font, base + Vector2(off, 0) - jitter, title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0.1, 0.7, 1.0, 0.45))
	draw_string(_font, base, title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0.95, 0.9, 0.74, flick))
	if g:
		var y := randf_range(10.0, font_size * 0.9)
		draw_rect(Rect2(Vector2(randf_range(-20, 60), y), Vector2(randf_range(120, 380), randf_range(3, 9))), Color(0.95, 0.9, 0.74, 0.6))


## Вызвать срыв прямо сейчас (для демо и скриншотов).
## Место под логотип по ширине logo_width.
func _box() -> Vector2:
	return Vector2(logo_width, logo_width * BOX_RATIO)


## Проявление логотипа «как кассета после перемотки»: сильный срыв трекинга
## и мерцание, пока картинка не встанет на место.
func reveal(duration := 1.4) -> void:
	_reveal = 0.0
	self_modulate.a = 0.0
	_start_glitch(duration * 0.85)
	var tw := create_tween()
	tw.tween_property(self, "_reveal", 1.0, duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func glitch_now(len := 0.3) -> void:
	_start_glitch(len)
