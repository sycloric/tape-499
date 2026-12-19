class_name GameHud
extends CanvasLayer
## Интерфейс в игре в стиле «NIGHT SHIFT OSD» (экранные надписи видеокамеры):
## прицел-видоискатель и подсказка действия, здоровье и выносливость как
## сегментные индикаторы батареи, счётчик монет как ленточный счётчик,
## номер двери и цель, всплывающие сообщения, значок сохранения, заставка
## зоны, красная полоса тревоги и подсказка по управлению.
## Углы экрана (REC, SP, счётчик, часы) занимает VhsLayer — HUD их обходит.

const TEAR_SHADER := """
shader_type canvas_item;
// Срыв трекинга: строки картинки под прямоугольником сдвигаются и расслаиваются.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float amount = 0.0;
uniform float seed = 0.0;
float h(float n) { return fract(sin(n * 91.345 + seed * 13.17) * 47453.21); }
void fragment() {
	vec2 uv = SCREEN_UV;
	float row = floor(uv.y * 110.0);
	float band = step(0.5, h(floor(uv.y * 18.0) + floor(seed * 9.0)));
	float off = (h(row) - 0.5) * 0.07 * amount * band + sin(uv.y * 60.0 + seed * 40.0) * 0.004 * amount;
	float sp = 0.005 * amount;
	vec3 c;
	c.r = texture(screen_tex, uv + vec2(off + sp, 0.0)).r;
	c.g = texture(screen_tex, uv + vec2(off, 0.0)).g;
	c.b = texture(screen_tex, uv + vec2(off - sp, 0.0)).b;
	float line = step(0.97, h(row * 3.1 + 7.0)) * amount * 0.35;
	COLOR = vec4(c + vec3(line), 1.0);
}
"""

## Иконки для известных сообщений (если toast() вызвали без иконки).
const _TOAST_ICONS := {
	"TOAST_BAG_FULL": ["bag", 2], "TOAST_NEED_LOCKPICK": ["lock", 2], "TOAST_NEED_KEY": ["key", 2],
	"TOAST_FIND_LEVER": ["lever", 2], "TOAST_NO_MONEY": ["coin", 2],
	"TOAST_FLASHLIGHT_DEAD": ["flashlight", 2], "TOAST_FLASHLIGHT_CHARGED": ["battery", 1],
	"TOAST_NVG_CHARGED": ["nvg", 1], "TOAST_FULL": ["battery", 0], "TOAST_VITAMINS": ["vitamins", 1],
	"TOAST_NVG_DEAD": ["nvg", 2], "TOAST_USE_ON_LOCK": ["lockpick", 0], "TOAST_PICK_GONE": ["lockpick", 2],
}
const _TOAST_FMT_ICONS := {
	"TOAST_MONEY_FMT": ["coin", 1], "TOAST_GOT_FMT": ["bag", 1], "TOAST_BOUGHT_FMT": ["shop", 1],
}

var _root: Control
var _icon: InteractIcon
var _prompt: _PromptPill
var _vitals: _Vitals
var _money: _MoneyCounter
var _door: _ChapterTag
var _objective: _ObjectiveLine
var _save: _SavedBadge
var _toasts: VBoxContainer
var _title: _TitleCard
var _warn: _WarnStrip
var _help: OsdPanel
var _tear: ColorRect
var _tear_mat: ShaderMaterial
var _fps: Label
var _vignette: TextureRect
var _t := 0.0
var _obj_time := 0.0
var _hurt := 0.0
var _rage := 0.0
var _health_seen := 100.0
var _tear_amount := 0.0
var _help_t := -1.0         ## таймер подсказки управления (-1 — не показываем)
var _help_open_at := -1.0
var hotbar: Hotbar


func _ready() -> void:
	layer = 61  # поверх VHS-слоя (60), как надписи камеры REC/SP: текст HUD чёткий
	add_to_group("hud")
	UIStyle.ensure_strings()
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# Красная виньетка: боль, низкое здоровье, взгляд Ярости.
	_vignette = TextureRect.new()
	var grad := Gradient.new()
	grad.set_color(0, Color(0.6, 0.0, 0.0, 0.0))
	grad.set_color(1, Color(0.55, 0.0, 0.0, 0.9))
	grad.add_point(0.55, Color(0.6, 0.0, 0.0, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.05, 0.5)
	gt.width = 256
	gt.height = 192
	_vignette.texture = gt
	_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.modulate.a = 0.0
	_root.add_child(_vignette)

	# Центр: прицел и подсказка действия под ним.
	_icon = InteractIcon.new()
	_place(_icon, Vector2(0.5, 0.5), Vector2.ZERO, Vector2.ZERO)
	_prompt = _PromptPill.new()
	_place(_prompt, Vector2(0.5, 0.5), Vector2(-260, 26), Vector2(520, 34))

	# Верх-лево (под REC): дверь + зона, ниже — цель.
	_door = _ChapterTag.new()
	_place(_door, Vector2(0, 0), Vector2(48, 80), Vector2(420, 52))
	_objective = _ObjectiveLine.new()
	_place(_objective, Vector2(0, 0), Vector2(48, 140), Vector2(470, 80))

	# Верх-право (под SP): монеты, значок сохранения, FPS.
	_money = _MoneyCounter.new()
	_place(_money, Vector2(1, 0), Vector2(-48 - 220, 70), Vector2(220, 28))
	_save = _SavedBadge.new()
	_place(_save, Vector2(1, 0), Vector2(-48 - 220, 106), Vector2(220, 24))
	_fps = UIStyle.osd_label("", 13, UIStyle.BONE_DIM)
	_fps.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_place(_fps, Vector2(1, 0), Vector2(-48 - 160, 132), Vector2(160, 20))

	# Низ-лево: сообщения (стопка растёт вверх).
	_toasts = VBoxContainer.new()
	_toasts.alignment = BoxContainer.ALIGNMENT_END
	_toasts.add_theme_constant_override("separation", 6)
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(_toasts, Vector2(0, 1), Vector2(48, -720 + 380), Vector2(400, 168))

	# Низ-центр: хотбар и над ним слева — индикаторы.
	hotbar = Hotbar.new()
	_root.add_child(hotbar)
	_vitals = _Vitals.new()
	_place(_vitals, Vector2(0.5, 1), Vector2(-Hotbar.TOTAL_W * 0.5, -48 - Hotbar.SLOT_SIZE - 30 - 40), Vector2(230, 40))

	# Подсказка управления, заставка зоны, полоса тревоги (поверх остального).
	_help = _make_help()
	_title = _TitleCard.new()
	_place(_title, Vector2(0.5, 0.5), Vector2(-360, -88), Vector2(720, 168))
	_warn = _WarnStrip.new()
	_place(_warn, Vector2(0.5, 0), Vector2(-330, 214), Vector2(660, 44))

	# Срыв трекинга (поверх заставки/полосы, пока идёт анимация).
	_tear = ColorRect.new()
	_tear.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tear_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = TEAR_SHADER
	_tear_mat.shader = sh
	_tear.material = _tear_mat
	_tear.visible = false
	_root.add_child(_tear)

	Game.money_changed.connect(func(_m: int): _money.flash())
	Game.health_changed.connect(func(v: float):
		if v < _health_seen - 0.5:
			_hurt = minf(_hurt + 0.5, 1.0)
			_vitals.hit()
		_health_seen = v
		_vitals.health_time = 0.0)
	_health_seen = Game.health


## Ставит элемент относительно якоря (доля экрана) со смещением и размером.
func _place(c: Control, anchor: Vector2, offset: Vector2, sz: Vector2) -> void:
	c.anchor_left = anchor.x
	c.anchor_right = anchor.x
	c.anchor_top = anchor.y
	c.anchor_bottom = anchor.y
	c.offset_left = offset.x
	c.offset_top = offset.y
	c.offset_right = offset.x + sz.x
	c.offset_bottom = offset.y + sz.y
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(c)


func _make_help() -> OsdPanel:
	var p := OsdPanel.new("CH-00", "HUD_CONTROLS")
	p.show_timecode = false
	p.visible = false
	_place(p, Vector2(1, 0), Vector2(-48 - 246, 150), Vector2(246, 0))
	p.custom_minimum_size.x = 246
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(v)
	var rows := [
		[["WASD"], "HUD_HELP_MOVE"], [["Shift"], "HUD_HELP_RUN"], [["E"], "HUD_HELP_USE"],
		[["F"], "HUD_HELP_LIGHT"], [["1–6", "HUD_KEY_WHEEL"], "HUD_HELP_ITEMS"], [["HUD_KEY_LMB"], "HUD_HELP_USE_ITEM"],
	]
	for row: Array in rows:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 5)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for k: String in row[0]:
			var cap := KeyCap.new(k, 12)
			cap.accent = k == "E"
			h.add_child(cap)
		var l := UIStyle.osd_label(tr(row[1]), 14, UIStyle.BONE)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		h.add_child(l)
		v.add_child(h)
	return p


# ------------------------------------------------------------ публичный API

func bind_player(player: Player) -> void:
	player.stamina_changed.connect(func(cur: float, mx: float, ex: bool):
		_vitals.stamina = clampf(cur / maxf(mx, 0.001), 0.0, 1.0)
		_vitals.exhausted = ex
	)


func set_prompt(text: String) -> void:
	var clean := _strip_key(text)
	if clean.length() > 0:
		clean = clean.left(1).to_upper() + clean.substr(1)
	_icon.active = not clean.is_empty()
	_prompt.set_text(clean)


## Убирает приставку клавиши («[E] », «E — »): клавишу рисует сама плашка.
static func _strip_key(text: String) -> String:
	var s := text.strip_edges()
	for p in ["[E]", "[e]"]:
		if s.begins_with(p):
			return s.substr(p.length()).strip_edges()
	for p in ["E —", "E –", "E -", "E:", "Е —", "Е -"]:
		if s.begins_with(p):
			return s.substr(p.length()).strip_edges()
	return s


## Короткое сообщение слева над хотбаром («+7 монет», «Нет места»…).
func toast(text: String) -> void:
	var guess := _guess_icon(text)
	_add_toast(text, guess[0], guess[1])


## То же, но с иконкой из ui_kit/icons (id) — например toast_icon("+7", "coin").
## tone: 0 — обычное, 1 — успех (зелёный), 2 — проблема (красный).
func toast_icon(text: String, icon_id: String, tone := 0) -> void:
	_add_toast(text, icon_id, tone)


func _guess_icon(text: String) -> Array:
	for k: String in _TOAST_ICONS:
		if text == tr(k):
			return _TOAST_ICONS[k]
	for k: String in _TOAST_FMT_ICONS:
		var f := tr(k)
		var cut := f.find("%")
		if cut > 0 and text.begins_with(f.left(cut)):
			return _TOAST_FMT_ICONS[k]
	return ["", 0]


func _add_toast(text: String, icon_id: String, tone: int) -> void:
	while _toasts.get_child_count() >= 4:
		var old := _toasts.get_child(0)
		_toasts.remove_child(old)
		old.queue_free()
	var t := _Toast.new(text, icon_id, tone)
	_toasts.add_child(t)
	UIStyle.sfx("tick")


func show_saved() -> void:
	_save.play()


func show_door(n: int) -> void:
	var z := Game.zone_of(n)
	_door.show_tag(n, z, tr(Game.ZONES[z]["name"]))


## Насколько сильно сейчас действует Ярость (0..1) — краснеет экран.
func set_rage(v: float) -> void:
	_rage = v


func set_objective(key: String) -> void:
	var txt := tr(key)
	if _objective.text == txt and _objective.modulate.a > 0.5:
		return
	_objective.set_text(txt)
	_obj_time = 0.0
	var tw := _objective.create_tween()
	tw.tween_property(_objective, "modulate:a", 1.0, 0.4)


## Заставка уровня: «глава плёнки» по центру со срывом трекинга.
func show_title(title: String, subtitle := "", hold := 2.4) -> void:
	_title.play(title, subtitle, hold, Game.zone_of(Game.room) + 1)
	_tear_burst(_title, 0.55, 0.0)
	_tear_burst(_title, 0.6, 0.55 + hold)


func show_controls_hint() -> void:
	_help_t = 0.0
	_help_open_at = -1.0


func flash_message(key: String) -> void:
	# Тревога важнее подсказки управления — убираем её.
	if _help.visible and _help_open_at >= 0.0:
		_help_t = -1.0
		_help.close()
	_warn.play(tr(key))
	_tear_burst(_warn, 0.25, 0.0, 0.6)
	UIStyle.sfx("error")


func reveal_objective() -> void:
	_obj_time = 0.0
	_objective.create_tween().tween_property(_objective, "modulate:a", 1.0, 0.4)


# ------------------------------------------------------------ срыв трекинга

## Короткий срыв картинки поверх элемента c (через delay секунд).
func _tear_burst(c: Control, time: float, delay: float, strength := 1.0) -> void:
	if Settings.calm():  # щадящий режим: без срывов картинки
		return
	var tw := create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_callback(func():
		var r := Rect2(c.position, c.size).grow_individual(40, 18, 40, 18)
		_tear.position = r.position
		_tear.size = r.size)
	tw.tween_method(func(v: float): _tear_amount = v * strength, 1.0, 0.0, time).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	_t += delta
	# Срыв трекинга.
	_tear.visible = _tear_amount > 0.02
	if _tear.visible:
		_tear_mat.set_shader_parameter("amount", _tear_amount)
		_tear_mat.set_shader_parameter("seed", floor(_t * 24.0) * 0.37)

	# Подсказка управления: через 3 с, но не поверх заставки зоны; висит 9 с.
	if _help_t >= 0.0:
		_help_t += delta
		if _help_open_at < 0.0 and _help_t >= 3.0 and not _title.visible:
			_help_open_at = _help_t
			_help.open()
		elif _help_open_at >= 0.0 and _help_t >= _help_open_at + 9.0:
			_help_t = -1.0
			if _help.visible:
				_help.close()

	_obj_time += delta
	if _obj_time > 7.0 and _objective.modulate.a > 0.0:
		_objective.modulate.a = move_toward(_objective.modulate.a, 0.0, delta * 0.5)

	_fps.visible = bool(Settings.get_value("show_fps"))
	if _fps.visible:
		_fps.text = "FPS %03d" % Engine.get_frames_per_second()

	# Здоровье и выносливость.
	_vitals.health = clampf(Game.health / Game.MAX_HEALTH, 0.0, 1.0)
	# Подпись предмета поднимается над индикаторами, когда они видны.
	hotbar.caption_lift = _vitals.visible_height()

	_hurt = move_toward(_hurt, 0.0, delta * 1.2)
	var low := clampf(1.0 - Game.health / 35.0, 0.0, 1.0) * (0.55 + 0.25 * sin(_t * 5.0))
	_vignette.modulate.a = clampf(maxf(maxf(_hurt, low), _rage * 0.8), 0.0, 1.0)


# ============================================================ элементы HUD

## Подбирает размер шрифта, чтобы текст влез в ширину (не меньше min_size).
static func fit_size(font: Font, text: String, size: int, max_w: float, min_size := 10) -> int:
	var s := size
	while s > min_size and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x > max_w:
		s -= 1
	return s


## Обрезает текст с многоточием, если даже минимальный шрифт не влез.
static func ellipsize(font: Font, text: String, size: int, max_w: float) -> String:
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= max_w:
		return text
	var s := text
	while s.length() > 1 and font.get_string_size(s + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > max_w:
		s = s.left(s.length() - 1)
	return s.strip_edges() + "…"


## Иконка ui_kit/icons или простой рисованный запасной значок.
static func draw_icon(ci: CanvasItem, id: String, r: Rect2, col: Color) -> void:
	var tex := UIStyle.icon(id)
	if tex:
		ci.draw_texture_rect(tex, r, false, col)
		return
	var c := r.get_center()
	var s := r.size.x
	match id:
		"health":
			ci.draw_rect(Rect2(c.x - s * 0.14, r.position.y + s * 0.1, s * 0.28, s * 0.8), col)
			ci.draw_rect(Rect2(r.position.x + s * 0.1, c.y - s * 0.14, s * 0.8, s * 0.28), col)
		"stamina":
			ci.draw_colored_polygon(PackedVector2Array([
				c + Vector2(0.12, -0.5) * s, c + Vector2(-0.28, 0.06) * s, c + Vector2(-0.02, 0.06) * s,
				c + Vector2(-0.12, 0.5) * s, c + Vector2(0.28, -0.08) * s, c + Vector2(0.02, -0.08) * s]), col)
		"coin":
			ci.draw_circle(c, s * 0.44, col)
			ci.draw_arc(c, s * 0.3, 0.0, TAU, 20, Color(UIStyle.INK, 0.6 * col.a), maxf(1.0, s * 0.08))
		"warning":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -0.45) * s, c + Vector2(0.48, 0.4) * s,
				c + Vector2(-0.48, 0.4) * s]), col)
			var ink := Color(UIStyle.INK, col.a) if col.get_luminance() > 0.3 else Color(UIStyle.SIGNAL_RED, col.a)
			ci.draw_rect(Rect2(c.x - s * 0.05, c.y - s * 0.15, s * 0.1, s * 0.3), ink)
			ci.draw_rect(Rect2(c.x - s * 0.05, c.y + s * 0.2, s * 0.1, s * 0.1), ink)
		"":
			pass
		_:
			# Неизвестная иконка — маленький ромб.
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -0.32) * s, c + Vector2(0.32, 0) * s,
				c + Vector2(0, 0.32) * s, c + Vector2(-0.32, 0) * s]), col)


## Маленький янтарный треугольник-«play» (в шрифтах нет ▸).
static func draw_tick(ci: CanvasItem, p: Vector2, h: float, col: Color) -> void:
	ci.draw_colored_polygon(PackedVector2Array([p, p + Vector2(h * 0.8, h * 0.5), p + Vector2(0, h)]), col)


# ------------------------------------------------------------ подсказка действия

## Плашка под прицелом: клавиша E + текст действия. Плавно выезжает и гаснет.
class _PromptPill extends Control:
	const MAX_TEXT := 320.0
	const FS := 16
	var _cap: KeyCap
	var _label: Label
	var _text := ""
	var _vis := 0.0
	var _target := 0.0
	var _w := 0.0
	var _h := 34.0
	var _glitch := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_cap = KeyCap.new("E", 13)
		_cap.accent = true
		add_child(_cap)
		# Текст переносится максимум на 2 строки, дальше — многоточие.
		_label = UIStyle.osd_label("", FS, UIStyle.BONE, true)
		_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_label.max_lines_visible = 2
		_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		add_child(_label)
		modulate.a = 0.0

	func set_text(t: String) -> void:
		if t == _text:
			return
		var was_empty := _text.is_empty()
		_text = t
		_target = 0.0 if t.is_empty() else 1.0
		if t.is_empty():
			return
		_label.text = t
		var f := UIStyle.mono(true)
		var tw := minf(f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, FS).x + 2.0, MAX_TEXT)
		var th := minf(f.get_multiline_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, tw, FS).y, f.get_height(FS) * 2.0)
		_h = maxf(34.0, th + 12.0)
		_cap.reset_size()
		var cw := _cap.size.x
		_w = 8.0 + cw + 10.0 + tw + 14.0
		var x0 := (size.x - _w) * 0.5
		_cap.position = Vector2(x0 + 8.0, (_h - _cap.size.y) * 0.5)
		_label.position = Vector2(x0 + 8.0 + cw + 10.0, (_h - th) * 0.5)
		_label.size = Vector2(tw, th)
		if not was_empty:
			_glitch = 1.0   # смена надписи — короткий «срыв»

	func _process(delta: float) -> void:
		_vis = move_toward(_vis, _target, delta * (7.0 if _target > _vis else 9.0))
		_glitch = move_toward(_glitch, 0.0, delta * 6.0)
		var e := ease(_vis, -2.2)
		modulate.a = e
		position.y = get_parent_area_size().y * 0.5 + 26.0 + (1.0 - e) * 8.0
		_label.position.x = (size.x - _w) * 0.5 + 8.0 + _cap.size.x + 10.0 + (randf_range(-2.0, 2.0) * _glitch)
		visible = _vis > 0.001
		queue_redraw()

	func _draw() -> void:
		if _w <= 0.0:
			return
		var r := Rect2((size.x - _w) * 0.5, 0, _w, _h)
		UIStyle.draw_chamfer(self, r, 8.0, Color(UIStyle.INK, 0.84), Color(UIStyle.BONE, 0.18))
		UIStyle.draw_scanlines(self, r.grow(-1), 0.08, 3.0)
		# Тонкая янтарная черта снизу и уголок справа — «можно действовать».
		draw_rect(Rect2(r.position.x + 8.0, r.end.y - 2.0, r.size.x - 8.0, 2.0), Color(UIStyle.AMBER, 0.55))
		var br := Rect2(r.position - Vector2(3, 3), r.size + Vector2(6, 6))
		draw_rect(Rect2(br.end.x - 8, br.position.y, 8, 2), Color(UIStyle.AMBER, 0.9))
		draw_rect(Rect2(br.end.x - 2, br.position.y, 2, 8), Color(UIStyle.AMBER, 0.9))
		if _glitch > 0.05:
			draw_rect(Rect2(r.position.x, r.position.y + _h * 0.4, r.size.x, 2), Color(UIStyle.SPLIT_CYAN, 0.4 * _glitch))


# ------------------------------------------------------------ здоровье / выносливость

## Два сегментных индикатора-«батарейки». Здоровье видно при ранении,
## выносливость — пока она не полная. Мало — мигает красным.
class _Vitals extends Control:
	const ROW_H := 14.0
	const SEGS := 10
	var health := 1.0
	var stamina := 1.0
	var exhausted := false
	var health_time := 10.0
	var _h_shown := 1.0
	var _h_lag := 1.0
	var _s_shown := 1.0
	var _h_a := 0.0
	var _s_a := 0.0
	var _s_full_time := 10.0
	var _hit := 0.0
	var _t := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func hit() -> void:
		_hit = 1.0

	## Высота видимой части (чтобы подпись хотбара поднималась над ней).
	func visible_height() -> float:
		return (_s_a + _h_a) * 22.0 + 12.0 * maxf(_s_a, _h_a)

	func _process(delta: float) -> void:
		_t += delta
		health_time += delta
		_h_shown = lerpf(_h_shown, health, 1.0 - exp(-10.0 * delta))
		# «Призрак» потерянного здоровья догоняет медленно.
		_h_lag = health if health > _h_lag else move_toward(_h_lag, health, delta * 0.25 if health_time > 0.5 else 0.0)
		_s_shown = lerpf(_s_shown, stamina, 1.0 - exp(-14.0 * delta))
		_s_full_time = _s_full_time + delta if stamina >= 0.999 else 0.0
		var show_h := health < 0.995 or health_time < 2.0
		var show_s := _s_full_time < 1.1
		_h_a = move_toward(_h_a, 1.0 if show_h else 0.0, delta * (6.0 if show_h else 1.5))
		_s_a = move_toward(_s_a, 1.0 if show_s else 0.0, delta * (7.0 if show_s else 1.8))
		_hit = move_toward(_hit, 0.0, delta * 2.5)
		queue_redraw()

	func _draw() -> void:
		# Нижний ряд — выносливость, над ним здоровье (если видно).
		var y_s := size.y - ROW_H
		var y_h := y_s - ROW_H - 6.0 if _s_a > 0.01 else y_s
		if _s_a > 0.01:
			var low := exhausted or stamina < 0.25
			_row(y_s, "stamina", _s_shown, -1.0, low, _s_a, 0.0)
		if _h_a > 0.01:
			_row(y_h, "health", _h_shown, _h_lag, health < 0.35, _h_a, _hit)

	func _row(y: float, id: String, ratio: float, lag: float, low: bool, a: float, hit_k: float) -> void:
		var pulse := 0.5 + 0.5 * sin(_t * 9.0)
		var col := UIStyle.BONE
		if low:
			col = UIStyle.SIGNAL_RED
			col.a = 0.55 + 0.45 * pulse
		col.a *= a
		var off := Vector2(randf_range(-2.0, 2.0) * hit_k, 0) if not Settings.calm() else Vector2.ZERO  # щадящий режим
		# Подложка ряда.
		var plate := Rect2(Vector2(0, y - 3) + off, Vector2(218, ROW_H + 6))
		draw_rect(plate, Color(UIStyle.INK, 0.55 * a))
		draw_rect(Rect2(plate.position, Vector2(2, plate.size.y)), Color(col, col.a * 0.9))
		GameHud.draw_icon(self, id, Rect2(Vector2(7, y) + off, Vector2(ROW_H, ROW_H)), col)
		# Корпус батарейки с «носиком».
		var body := Rect2(Vector2(28, y) + off, Vector2(140, ROW_H))
		draw_rect(body, Color(UIStyle.BONE, 0.45 * a), false, 1.0)
		draw_rect(Rect2(body.end.x, y + 4 + off.y, 3, ROW_H - 8), Color(UIStyle.BONE, 0.45 * a))
		var inner := body.grow(-3)
		if lag > ratio + 0.01:
			UIStyle.draw_segments(self, inner, lag, SEGS, 2.0, Color(UIStyle.SIGNAL_RED, 0.55 * a), Color(0, 0, 0, 0))
		UIStyle.draw_segments(self, inner, ratio, SEGS, 2.0, col, Color(UIStyle.MILDEW, 0.4 * a))
		if hit_k > 0.0:
			draw_rect(body.grow(1), Color(UIStyle.SIGNAL_RED, hit_k * 0.8 * a), false, 1.0)
		# Значение тремя цифрами.
		var f := UIStyle.mono(true)
		draw_string(f, Vector2(178, y + ROW_H - 1) + off, str(int(round(ratio * 100.0))).pad_zeros(3),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 14, col)


# ------------------------------------------------------------ монеты

## Ленточный счётчик «₵ 0135»: каждая цифра в своём окошке и прокручивается.
class _MoneyCounter extends Control:
	const DIG_W := 16.0
	const FS := 20
	var _shown := 0.0
	var _flash := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = true
		_shown = float(Game.money)

	func flash() -> void:
		_flash = 1.0

	func _process(delta: float) -> void:
		var target := float(Game.money)
		_shown = move_toward(_shown, target, maxf(delta * 12.0, absf(target - _shown) * delta * 5.0))
		_flash = move_toward(_flash, 0.0, delta * 1.6)
		queue_redraw()

	func _draw() -> void:
		var digits := maxi(4, str(maxi(Game.money, int(_shown))).length())
		var f := UIStyle.mono(true)
		var h := size.y
		var x := size.x - digits * (DIG_W + 2.0)
		var col := UIStyle.BONE.lerp(UIStyle.AMBER, _flash)
		for i in digits:
			var place := digits - 1 - i
			var p10 := pow(10.0, place)
			var v := _shown / p10
			var d := int(floor(v)) % 10
			# Цифра прокручивается, только когда младшие «переходят через 9».
			var frac := fmod(_shown, 1.0) if place == 0 else clampf(fmod(_shown, p10) - (p10 - 1.0), 0.0, 1.0)
			var box := Rect2(x + i * (DIG_W + 2.0), 0, DIG_W, h)
			draw_rect(box, Color(UIStyle.INK, 0.8))
			draw_rect(Rect2(box.position.x, h * 0.5, DIG_W, 1), Color(0, 0, 0, 0.35))
			var base_y := h * 0.5 + FS * 0.36 - frac * h
			draw_string(f, Vector2(box.position.x, base_y), str(d), HORIZONTAL_ALIGNMENT_CENTER, DIG_W, FS, col)
			draw_string(f, Vector2(box.position.x, base_y + h), str((d + 1) % 10), HORIZONTAL_ALIGNMENT_CENTER, DIG_W, FS, col)
			draw_rect(box, Color(UIStyle.BONE, 0.14), false, 1.0)
		# Значок монеты (или знак ₵) слева от окошек.
		var ix := x - 8.0
		if UIStyle.icon("coin"):
			GameHud.draw_icon(self, "coin", Rect2(ix - 18, (h - 18) * 0.5, 18, 18), col)
		else:
			var w := f.get_string_size("₵", HORIZONTAL_ALIGNMENT_LEFT, -1, FS).x
			draw_string(f, Vector2(ix - w, h * 0.5 + FS * 0.36), "₵", HORIZONTAL_ALIGNMENT_LEFT, -1, FS, Color(UIStyle.AMBER, 0.9))


# ------------------------------------------------------------ дверь и зона

## «Глава» сверху слева: [Z1] DOOR 042 и под ней название зоны.
class _ChapterTag extends Control:
	var _door := 0
	var _shown := 0.0
	var _zone := 0
	var _zone_name := ""
	var _tear := 0.0
	var _tw: Tween

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		modulate.a = 0.0

	func show_tag(n: int, zone: int, zone_name: String) -> void:
		_shown = float(maxi(n - 1, 0))
		_door = n
		_zone = zone
		_zone_name = zone_name.to_upper()
		_tear = 1.0
		if _tw:
			_tw.kill()
		_tw = create_tween()
		_tw.tween_property(self, "modulate:a", 1.0, 0.25)
		_tw.parallel().tween_property(self, "_tear", 0.0, 0.4)
		_tw.parallel().tween_property(self, "_shown", float(n), 0.5).set_delay(0.15).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_tw.tween_interval(3.0)
		_tw.tween_property(self, "modulate:a", 0.0, 1.5)

	func _process(_d: float) -> void:
		if modulate.a > 0.0:
			queue_redraw()

	func _draw() -> void:
		var big := UIStyle.heading(600, 3)
		var mono := UIStyle.mono(true)
		var tear_x := randf_range(-6.0, 6.0) * _tear
		# Код главы — янтарная плашка.
		var code := "Z%d" % (_zone + 1)
		var cw := mono.get_string_size(code, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 10.0
		draw_rect(Rect2(0, 6, cw, 18), UIStyle.AMBER)
		draw_string(mono, Vector2(5, 19), code, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UIStyle.INK)
		# DOOR 042 (номер докручивается).
		var txt := tr("HUD_DOOR_FMT") % int(round(_shown))
		var fs := GameHud.fit_size(big, txt, 26, size.x - cw - 12.0, 16)
		draw_string(big, Vector2(cw + 10.0 + 1.5, 26 + 2), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.6))
		UIStyle.draw_split_text(self, big, Vector2(cw + 10.0 + tear_x, 26), txt, fs, UIStyle.BONE, 1.0 + _tear * 3.0)
		# Название зоны мелко, с линией.
		var zfs := 14
		var zn := GameHud.ellipsize(mono, _zone_name, zfs, size.x - 30.0)
		draw_rect(Rect2(0, 38, 20, 1), Color(UIStyle.AMBER, 0.8))
		draw_string(mono, Vector2(27 - tear_x, 44), zn, HORIZONTAL_ALIGNMENT_LEFT, -1, zfs, Color(0, 0, 0, 0.8))
		draw_string(mono, Vector2(26 - tear_x, 43), zn, HORIZONTAL_ALIGNMENT_LEFT, -1, zfs, UIStyle.BONE_DIM)


# ------------------------------------------------------------ цель

## Строка цели: янтарный треугольник, маленький заголовок и текст с переносом.
class _ObjectiveLine extends Control:
	var text := ""
	var _label: Label
	var _type := 1.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		modulate.a = 0.0
		var head := UIStyle.osd_label(tr("HUD_OBJECTIVE"), 13, UIStyle.AMBER, true)
		head.position = Vector2(16, 0)
		head.size = Vector2(size.x - 16, 16)
		head.clip_text = true
		add_child(head)
		_label = UIStyle.osd_label("", 16, UIStyle.BONE, true, size.x - 16)
		_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
		_label.position = Vector2(16, 17)
		_label.size.x = size.x - 16
		add_child(_label)

	func set_text(t: String) -> void:
		text = t
		_label.text = t
		_label.visible_ratio = 0.0
		var tw := create_tween()
		tw.tween_property(_label, "visible_ratio", 1.0, clampf(t.length() * 0.018, 0.25, 0.8))

	func _process(_d: float) -> void:
		if modulate.a > 0.0:
			queue_redraw()

	func _draw() -> void:
		var blink := 0.6 + 0.4 * sin(Time.get_ticks_msec() * 0.006)
		var h := _label.get_minimum_size().y if _label else 20.0
		# Тёмная подложка для читаемости (гаснет вправо).
		var steps := 12
		for i in steps:
			var w := (size.x + 10.0) / steps
			draw_rect(Rect2(-6 + i * w, -3, w, h + 24), Color(UIStyle.INK, 0.42 * (1.0 - float(i) / steps)))
		GameHud.draw_tick(self, Vector2(2, 3), 10.0, Color(UIStyle.AMBER, blink))
		draw_rect(Rect2(5, 18, 1, h), Color(UIStyle.AMBER, 0.35))


# ------------------------------------------------------------ сохранение

## Маленькая крутящаяся кассета и «SAVED».
class _SavedBadge extends Control:
	var _spin := 0.0
	var _tw: Tween

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		modulate.a = 0.0

	func play() -> void:
		if _tw:
			_tw.kill()
		_tw = create_tween()
		_tw.tween_property(self, "modulate:a", 1.0, 0.25)
		_tw.tween_interval(2.2)
		_tw.tween_property(self, "modulate:a", 0.0, 0.9)

	func _process(delta: float) -> void:
		if modulate.a > 0.0:
			_spin += delta * 5.0
			queue_redraw()

	func _draw() -> void:
		var f := UIStyle.mono(true)
		var txt := tr("HUD_SAVED").to_upper()
		var fs := 14
		var tw := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var x := size.x - tw
		draw_string(f, Vector2(x, size.y * 0.5 + fs * 0.36), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIStyle.BONE)
		# Кассета.
		var cas := Rect2(x - 34, size.y * 0.5 - 8, 26, 16)
		draw_rect(cas, Color(UIStyle.INK, 0.7))
		draw_rect(cas, UIStyle.BONE, false, 1.0)
		draw_rect(Rect2(cas.position.x + 5, cas.end.y - 4, 16, 3), Color(UIStyle.BONE, 0.5))
		for k in 2:
			var c := cas.position + Vector2(8 + k * 10, 6.5)
			draw_arc(c, 3.2, 0, TAU, 12, UIStyle.PHOSPHOR, 1.2)
			for s in 3:
				var a := _spin + s * TAU / 3.0
				draw_line(c, c + Vector2(cos(a), sin(a)) * 3.0, UIStyle.PHOSPHOR, 1.0)


# ------------------------------------------------------------ сообщения

## Всплывающее сообщение: въезжает слева с «щелчком» плёнки, висит 2.2 с,
## уходит построчной развёрткой.
class _Toast extends Control:
	const MAX_W := 360.0
	var _icon_id := ""
	var _tone := 0
	var _label: Label
	var _slide := 0.0
	var _wipe := 0.0
	var _w := 0.0

	func _init(text: String, icon_id: String, tone: int) -> void:
		_icon_id = icon_id
		_tone = tone
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var f := UIStyle.mono(true)
		var tw := minf(f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 4.0, MAX_W)
		var lx := 36.0 if icon_id != "" else 16.0
		_label = UIStyle.osd_label(text, 15, UIStyle.BONE, true, tw)
		add_child(_label)
		_w = lx + tw + 12.0
		var th := f.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, tw, 15).y
		var h := maxf(th, 18.0) + 10.0
		_label.position = Vector2(lx, (h - th) * 0.5)
		_label.size = Vector2(tw, th)
		custom_minimum_size = Vector2(_w, h)
		size_flags_horizontal = Control.SIZE_SHRINK_BEGIN

	var _age := 0.0

	func _process(delta: float) -> void:
		# Въезд 0.28 с (expo), висит 2.2 с, развёртка 0.55 с.
		_age += delta
		_slide = 1.0 - pow(2.0, -10.0 * clampf(_age / 0.28, 0.0, 1.0)) if _age < 0.28 else 1.0
		_wipe = clampf((_age - 2.48) / 0.55, 0.0, 1.0)
		if _wipe >= 1.0:
			queue_free()
			return
		var e := _slide
		_label.position.x = (36.0 if _icon_id != "" else 16.0) - (1.0 - e) * (_w + 60.0)
		_label.modulate.a = e * (1.0 - _wipe)
		queue_redraw()

	func _accent() -> Color:
		match _tone:
			1: return UIStyle.PHOSPHOR
			2: return UIStyle.SIGNAL_RED
		return UIStyle.AMBER

	func _draw() -> void:
		var dx := -(1.0 - _slide) * (_w + 60.0)
		var r := Rect2(dx, 0, _w, size.y)
		var acc := _accent()
		# Фон построчно: при исчезновении строки гаснут снизу вверх через одну.
		var y := 0.0
		var row := 0
		while y < size.y:
			var k := clampf(_wipe * 2.0 - (1.0 - y / size.y) - (0.3 if row % 2 == 0 else 0.0), 0.0, 1.0)
			if k < 1.0:
				draw_rect(Rect2(r.position.x, y, r.size.x * (1.0 - k), minf(2.0, size.y - y)), Color(UIStyle.INK, 0.8 * (1.0 - k)))
			y += 2.0
			row += 1
		var a := 1.0 - _wipe
		draw_rect(Rect2(r.position.x, 0, 3, size.y), Color(acc, a))
		draw_rect(Rect2(r.position.x, 0, r.size.x, 1), Color(UIStyle.BONE, 0.12 * a))
		if _icon_id != "":
			GameHud.draw_icon(self, _icon_id, Rect2(r.position.x + 11, size.y * 0.5 - 8, 16, 16), Color(acc, a))
		# «Щелчок» при въезде — вспышка полосы.
		if _slide < 1.0:
			draw_rect(Rect2(r.end.x - 4, 0, 4, size.y), Color(UIStyle.BONE, 0.6 * (1.0 - _slide)))


# ------------------------------------------------------------ заставка зоны

## Крупная «глава плёнки»: шапка CH-0N + таймкод, пиксельный заголовок,
## название зоны, полоска трекинга. Появление/уход — через срыв трекинга.
class _TitleCard extends Control:
	var _title := ""
	var _sub := ""
	var _chapter := 1
	var _prog := 0.0
	var _bk := 0.0
	var _t := 0.0
	var _tw: Tween

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		modulate.a = 0.0
		visible = false

	func play(title: String, sub: String, hold: float, chapter: int) -> void:
		_title = title
		_sub = sub.to_upper()
		_chapter = chapter
		_prog = 0.0
		_bk = 0.0
		visible = true
		if _tw:
			_tw.kill()
		pivot_offset = size * 0.5
		scale = Vector2(1.03, 0.03)
		modulate.a = 0.0
		UIStyle.sfx("open")
		_tw = create_tween()
		_tw.tween_property(self, "modulate:a", 1.0, 0.12)
		_tw.parallel().tween_property(self, "scale:y", 1.0, 0.22).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		_tw.parallel().tween_property(self, "scale:x", 1.0, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_tw.tween_property(self, "_bk", 1.0, 0.25).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		_tw.parallel().tween_property(self, "_prog", 1.0, hold + 0.3)
		_tw.tween_property(self, "scale:y", 0.03, 0.22).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
		_tw.parallel().tween_property(self, "modulate:a", 0.0, 0.3)
		_tw.tween_callback(func(): visible = false)

	func _process(delta: float) -> void:
		if visible:
			_t += delta
			queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(UIStyle.INK, 0.84))
		UIStyle.draw_scanlines(self, r, 0.12, 3.0)
		draw_rect(r, Color(UIStyle.BONE, 0.16), false, 1.0)
		var c := r.get_center()
		var e := ease(_bk, -2.4)
		var br := Rect2(c.lerp(r.position, e) - Vector2(6, 6) * e, (r.size + Vector2(12, 12)) * e)
		UIStyle.draw_brackets(self, br, 18.0, 2.0, UIStyle.AMBER)
		var mono := UIStyle.mono(true)
		# Шапка.
		draw_rect(Rect2(1, 1, size.x - 2, 24), Color(UIStyle.BONE, 0.06))
		draw_rect(Rect2(1, 25, size.x - 2, 1), Color(UIStyle.BONE, 0.14))
		var code := "CH-%02d" % _chapter
		draw_string(mono, Vector2(14, 18), code, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UIStyle.AMBER)
		var cw := mono.get_string_size(code, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		GameHud.draw_tick(self, Vector2(14 + cw + 10, 8), 9.0, UIStyle.AMBER)
		draw_string(mono, Vector2(14 + cw + 24, 18), tr("UI_PLAY"), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UIStyle.BONE_DIM)
		var tc := UIStyle.timecode(Game.total_time, true)
		draw_string(mono, Vector2(0, 18), tc, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 14, 13, UIStyle.BONE_DIM)
		# Заголовок (пиксельный шрифт) с расслоением, слегка дрожит.
		var px := UIStyle.pixel()
		var fs := GameHud.fit_size(px, _title, 38, size.x - 80.0, 18)
		var jit := Vector2(randf_range(-1, 1), 0) * (1.0 if fmod(_t, 1.7) < 0.08 and not Settings.calm() else 0.0) * 4.0  # щадящий режим
		draw_string(px, Vector2(3, 84 + 3), _title, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, Color(0, 0, 0, 0.7))
		UIStyle.draw_split_text(self, px, Vector2(0, 84) + jit, _title, fs, UIStyle.BONE, 2.0, size.x, HORIZONTAL_ALIGNMENT_CENTER)
		# Название зоны.
		var hd := UIStyle.heading(560, 5)
		var sfs := GameHud.fit_size(hd, _sub, 24, size.x - 80.0, 14)
		var sub := GameHud.ellipsize(hd, _sub, sfs, size.x - 80.0)
		draw_string(hd, Vector2(0, 124), sub, HORIZONTAL_ALIGNMENT_CENTER, size.x, sfs, UIStyle.AMBER)
		# Полоска трекинга.
		var bar := Rect2(c.x - 150, size.y - 22, 300, 6)
		UIStyle.draw_segments(self, bar, _prog, 30, 2.0, Color(UIStyle.BONE, 0.85), Color(UIStyle.MILDEW, 0.45))


# ------------------------------------------------------------ полоса тревоги

## Красная полоса предупреждения: ⚠ ОПАСНО | текст. Мигает и гаснет.
class _WarnStrip extends Control:
	var _label: Label
	var _t := 0.0
	var _tw: Tween
	var _tag_w := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		visible = false
		var f := UIStyle.mono(true)
		_tag_w = 34.0 + f.get_string_size(tr("HUD_WARNING"), HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 12.0
		_label = UIStyle.osd_label("", 16, UIStyle.BONE, true, size.x - _tag_w - 70.0)
		_label.position = Vector2(_tag_w + 14.0, 0)
		_label.size = Vector2(size.x - _tag_w - 70.0, size.y)
		_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.0))
		add_child(_label)

	func play(text: String) -> void:
		_label.text = text
		# Длинный текст — меньше шрифт (2 строки максимум).
		var f := UIStyle.mono(true)
		var w := _label.size.x
		var fs := 16
		while fs > 12 and f.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, w, fs).y > size.y - 4.0:
			fs -= 1
		_label.add_theme_font_size_override("font_size", fs)
		visible = true
		pivot_offset = size * 0.5
		scale = Vector2(1.0, 0.05)
		modulate.a = 1.0
		if _tw:
			_tw.kill()
		_tw = create_tween()
		_tw.tween_property(self, "scale:y", 1.0, 0.16).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		_tw.tween_interval(2.0)
		_tw.tween_property(self, "scale:y", 0.05, 0.16).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
		_tw.parallel().tween_property(self, "modulate:a", 0.0, 0.2)
		_tw.tween_callback(func(): visible = false)
		_t = 0.0

	func _process(delta: float) -> void:
		if visible:
			_t += delta
			queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		# Первые полсекунды полоса мигает.
		var blink := 1.0 if _t > 0.5 or fmod(_t, 0.16) < 0.1 else 0.55
		if Settings.calm():  # щадящий режим: полоса плавно проявляется, не мигает
			blink = clampf(0.55 + _t * 1.5, 0.55, 1.0)
		draw_rect(r, Color(0.3, 0.04, 0.02, 0.88 * blink))
		UIStyle.draw_scanlines(self, r, 0.2, 3.0)
		draw_rect(Rect2(0, 0, size.x, 2), Color(UIStyle.SIGNAL_RED, blink))
		draw_rect(Rect2(0, size.y - 2, size.x, 2), Color(UIStyle.SIGNAL_RED, blink))
		# Метка слева: красная плашка с ⚠ и словом.
		draw_rect(Rect2(0, 0, _tag_w, size.y), Color(UIStyle.SIGNAL_RED, blink))
		GameHud.draw_icon(self, "warning", Rect2(9, size.y * 0.5 - 9, 18, 18), UIStyle.INK)
		draw_string(UIStyle.mono(true), Vector2(34, size.y * 0.5 + 12 * 0.36), tr("HUD_WARNING"),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UIStyle.INK)
		# Косые полосы справа.
		for i in 4:
			var x := size.x - 12.0 - i * 10.0
			draw_colored_polygon(PackedVector2Array([Vector2(x, 2), Vector2(x + 5, 2), Vector2(x - 3, size.y - 2),
				Vector2(x - 8, size.y - 2)]), Color(UIStyle.SIGNAL_RED, 0.7 * blink))
