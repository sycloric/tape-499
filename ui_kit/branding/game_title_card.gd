class_name GameTitleCard
extends Control
## Титр игры для заставки (после «RINOX STUDIO представляет»), ~3 с:
## чёрный кадр → вспышка помех плёнки → логотип «защёлкивается» на месте,
## через него проезжает срыв трекинга → печатается слоган (UI_TAGLINE)
## → всё гаснет, сигнал finished. Любая клавиша/клик — пропустить титр.
## Логотип берётся из тех же путей, что и в GameTitle (меню).

signal finished

const LOGO_W := 660.0          # ширина логотипа на экране
const T_STATIC := 0.25         # начало помех
const T_SNAP := 0.62           # логотип появляется
const T_TYPE := 1.15           # начинает печататься слоган
const T_FADE := 2.55           # начало затухания
const T_END := 3.05            # конец титра

var _t := 0.0
var _tex: Texture2D
var _tag := ""
var _shown := 0
var _done := false
var _sfx_flags := {}


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	UIStyle.ensure_strings()
	_tag = tr("UI_TAGLINE")
	var loc := TranslationServer.get_locale()
	var lang := GameTitle.LOGO_DEFAULT
	for k: String in GameTitle.LOGO_PATHS:
		if loc.begins_with(k):
			lang = k
	var p: String = GameTitle.LOGO_PATHS[lang]
	if ResourceLoader.exists(p):
		_tex = load(p)


## Перемотать титр на момент t (для скриншотов).
func seek(t: float) -> void:
	_t = t
	_shown = int(clampf((t - T_TYPE) / 0.035, 0.0, _tag.length()))
	queue_redraw()


func _process(delta: float) -> void:
	if _done:
		return
	_t += delta
	_cue("static", T_STATIC, "glitch_002", -8.0)
	_cue("snap", T_SNAP, "glitch_004", -5.0)
	_cue("thud", T_SNAP, "lowFrequency_explosion_000", -9.0)
	if _t >= T_TYPE:
		var n := int(clampf((_t - T_TYPE) / 0.035, 0.0, _tag.length()))
		if n > _shown:
			_shown = n
			if _tag[n - 1] != " " and n % 2 == 0:
				UIStyle.sfx("tick")
	if _t >= T_END:
		_finish()
	queue_redraw()


## Разовый звук в момент t (через Audio.play_2d, если он есть).
func _cue(id: String, at: float, sound: String, db: float) -> void:
	if _t < at or _sfx_flags.has(id):
		return
	_sfx_flags[id] = true
	var audio := get_node_or_null("/root/Audio")
	if audio and audio.has_method("play_2d"):
		audio.call("play_2d", sound, db, 1.0)


func _input(event: InputEvent) -> void:
	if _done:
		return
	var pressed: bool = (event is InputEventKey and event.pressed and not event.echo) \
		or (event is InputEventMouseButton and event.pressed) \
		or (event is InputEventJoypadButton and event.pressed)
	if pressed:
		get_viewport().set_input_as_handled()
		_finish()


func _finish() -> void:
	if _done:
		return
	_done = true
	finished.emit()


func _draw() -> void:
	var vs := size
	draw_rect(Rect2(Vector2.ZERO, vs), Color.BLACK)
	var fade := 1.0 - clampf((_t - T_FADE) / (T_END - T_FADE), 0.0, 1.0)

	# Помехи: вспышка «снега» плёнки перед логотипом, потом слабый фон.
	var st := 0.0
	if _t >= T_STATIC:
		st = 1.0 if _t < T_SNAP else maxf(0.0, 1.0 - (_t - T_SNAP) / 0.35) * 0.8 + 0.06
	if st > 0.0 and not TapeFx.calm():  # щадящий режим: без вспышки «снега»
		_draw_static(vs, st * fade)

	if _t >= T_SNAP and _tex:
		_draw_logo(vs, fade)

	# Слоган — моно, печатается по буквам, с мигающим курсором.
	if _t >= T_TYPE and _tag != "":
		var font := UIStyle.mono()
		var fs := 18
		var txt := _tag.substr(0, _shown)
		var full_w := font.get_string_size(_tag, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var x := (vs.x - full_w) * 0.5
		var y := vs.y * 0.5 + _logo_h() * 0.5 + 44.0
		draw_string(font, Vector2(x, y), txt.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UIStyle.BONE_DIM, fade))
		if int(_t * 3.0) % 2 == 0 or _shown < _tag.length():
			var cx := x + font.get_string_size(txt.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 3.0
			draw_rect(Rect2(cx, y - fs + 3, 9, fs), Color(UIStyle.AMBER, fade))

	# Уголки видоискателя и REC — кадр «записи».
	if _t >= T_SNAP:
		var a := clampf((_t - T_SNAP) / 0.3, 0.0, 1.0) * fade
		UIStyle.draw_brackets(self, Rect2(Vector2(48, 48), vs - Vector2(96, 96)), 22.0, 2.0, Color(UIStyle.BONE, 0.5 * a))


func _logo_h() -> float:
	if _tex == null:
		return 0.0
	return LOGO_W * _tex.get_height() / _tex.get_width()


func _draw_logo(vs: Vector2, fade: float) -> void:
	var ts := _tex.get_size()
	var lt := _t - T_SNAP
	# «Защёлкивается»: короткий рывок масштаба и сдвига, затем стоит.
	var snap := clampf(lt / 0.18, 0.0, 1.0)
	var sc := lerpf(1.12, 1.0, ease(snap, 0.3))
	var w := LOGO_W * sc
	var h := _logo_h() * sc
	var r := Rect2(Vector2((vs.x - w) * 0.5, (vs.y - h) * 0.5 - 10.0), Vector2(w, h))
	var a := clampf(lt / 0.06, 0.0, 1.0) * fade
	# Срыв трекинга проезжает сверху вниз за 0.55 с.
	var tear := clampf(lt / 0.55, 0.0, 1.0)
	var band_y := lerpf(-0.15, 1.05, tear)
	var band_h := 0.16
	var dx := 26.0 * (1.0 - tear) + 4.0
	var split := 10.0 * (1.0 - snap) + (3.0 if tear < 1.0 else 0.0)
	if TapeFx.calm():  # щадящий режим: логотип плавно проявляется, без рывка и расслоения
		a = clampf(lt / 0.5, 0.0, 1.0) * fade
		r = Rect2(Vector2((vs.x - LOGO_W) * 0.5, (vs.y - _logo_h()) * 0.5 - 10.0), Vector2(LOGO_W, _logo_h()))
		draw_texture_rect(_tex, r, false, Color(1, 1, 1, a))
		return
	if split > 0.5:
		draw_texture_rect(_tex, Rect2(r.position + Vector2(-split, 0), r.size), false, Color(1.0, 0.2, 0.15, 0.45 * a))
		draw_texture_rect(_tex, Rect2(r.position + Vector2(split, 0), r.size), false, Color(0.2, 0.75, 1.0, 0.4 * a))
	if tear < 1.0:
		var v0 := clampf(band_y, 0.0, 1.0)
		var v1 := clampf(band_y + band_h, 0.0, 1.0)
		_slice(r, ts, 0.0, v0, 0.0, a)
		_slice(r, ts, v0, v1, dx, a)
		_slice(r, ts, v1, 1.0, 0.0, a)
		var ly := r.position.y + r.size.y * (band_y + band_h)
		draw_rect(Rect2(0, ly, vs.x, 2.0), Color(UIStyle.BONE, 0.5 * a))
		draw_rect(Rect2(0, ly + 3.0, vs.x, 1.0), Color(UIStyle.BONE, 0.2 * a))
	else:
		draw_texture_rect(_tex, r, false, Color(1, 1, 1, a))


func _slice(r: Rect2, ts: Vector2, v0: float, v1: float, dx: float, a: float) -> void:
	if v1 <= v0:
		return
	var src := Rect2(Vector2(0, ts.y * v0), Vector2(ts.x, ts.y * (v1 - v0)))
	var dst := Rect2(r.position + Vector2(dx, r.size.y * v0), Vector2(r.size.x, r.size.y * (v1 - v0)))
	draw_texture_rect_region(_tex, dst, src, Color(1, 1, 1, a))


## «Снег» плёнки: полосы и точки разной яркости.
func _draw_static(vs: Vector2, k: float) -> void:
	var rows := 120
	var rh := vs.y / rows
	for i in rows:
		if randf() > 0.7 * k + 0.1:
			continue
		var c := randf_range(0.25, 0.95)
		var x := randf_range(-200.0, vs.x)
		draw_rect(Rect2(x, i * rh, randf_range(40.0, vs.x * 0.8), rh * randf_range(0.3, 1.0)),
			Color(c, c, c * 0.95, 0.45 * k))
	for i in int(1400 * k):
		var c := randf()
		draw_rect(Rect2(randf() * vs.x, randf() * vs.y, randf_range(1, 5), 2.0), Color(c, c, c * 0.95, 0.75 * k))
	# Толстая белая полоса прокрутки кадра.
	var by := fmod(_t * 900.0, vs.y + 120.0) - 60.0
	draw_rect(Rect2(0, by, vs.x, 26.0), Color(0.9, 0.88, 0.8, 0.12 * k))
