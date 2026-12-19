extends Control
## Заставка студии RINOX STUDIO: включение «кинескопа», логотип собирается
## из крупных пикселей с глитчем, удар, блик и искра на звезде, надпись
## «представляет», затем экран про наушники и переход в меню.
## Любая клавиша или клик пропускает заставку.

const LOGO := preload("res://assets/branding/rinox_logo.png")
const LOGO_SHADER := preload("res://shaders/ui/logo_reveal.gdshader")
const BG_SHADER := preload("res://shaders/ui/intro_bg.gdshader")
const PIXEL_FONT := preload("res://assets/fonts/PressStart2P-Regular.ttf")
const MONO_FONT := preload("res://assets/fonts/PTMono-Regular.ttf")

## Свой звук заставки: положи файл по этому пути. Для wav или mp3 поменяй
## расширение в пути. Если файла нет, играет временный набор звуков Kenney.
const INTRO_SOUND := "res://assets/audio/intro/intro_logo.ogg"
## На какой секунде в этом файле удар: под него подстроится момент,
## когда логотип становится чётким.
const INTRO_SOUND_IMPACT_SEC := 1.5
## Через сколько секунд после начала заставки логотип становится чётким.
const IMPACT_TIME := 2.53

## Звезда на логотипе (доли размера картинки): там вспыхивает искра.
const STAR_UV := Vector2(0.066, 0.162)
const LOGO_WIDTH := 620.0

var _bg: ColorRect
var _bg_mat: ShaderMaterial
var _logo: TextureRect
var _logo_mat: ShaderMaterial
var _crt: ColorRect
var _presents: Label
var _sparkle: Control
var _card: VBoxContainer
var _skip_hint: Label
var _done := false
var _t := 0.0
var _sparkle_t := -1.0
var _tween: Tween
var _custom_sound := false
var _intro_player: AudioStreamPlayer
var _warning: SafetyWarning


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	_build()
	if Game.skip_intro_once:
		Game.skip_intro_once = false
		_finish()
		return
	# Предупреждение (содержание и эпилепсия) — при каждом запуске, до заставки.
	_warning = SafetyWarning.new()
	add_child(_warning)
	await _warning.closed
	_warning = null
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	_play()


func _build() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_preset(PRESET_FULL_RECT)
	add_child(black)

	_bg = ColorRect.new()
	_bg.set_anchors_preset(PRESET_FULL_RECT)
	_bg_mat = ShaderMaterial.new()
	_bg_mat.shader = BG_SHADER
	_bg.material = _bg_mat
	_bg_mat.set_shader_parameter("glow", 1.0)
	_bg.modulate.a = 0.0
	add_child(_bg)

	var center := Control.new()
	center.set_anchors_preset(PRESET_CENTER)
	add_child(center)

	_logo = TextureRect.new()
	_logo.texture = LOGO
	_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_logo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR  # логотип крупнее экрана: при уменьшении «ближайший» рвёт клетки
	var h := LOGO_WIDTH * float(LOGO.get_height()) / float(LOGO.get_width())
	_logo.size = Vector2(LOGO_WIDTH, h)
	_logo.position = Vector2(-LOGO_WIDTH * 0.5, -h * 0.5 - 40.0)
	_logo_mat = ShaderMaterial.new()
	_logo_mat.shader = LOGO_SHADER
	_logo_mat.set_shader_parameter("tex_size", Vector2(LOGO.get_width(), LOGO.get_height()))
	_logo_mat.set_shader_parameter("pixel_size", 64.0)
	_logo_mat.set_shader_parameter("fade", 0.0)
	_logo.material = _logo_mat
	center.add_child(_logo)

	_sparkle = Control.new()
	_sparkle.position = _logo.position + Vector2(LOGO_WIDTH, h) * STAR_UV
	_sparkle.draw.connect(_draw_sparkle)
	center.add_child(_sparkle)

	_presents = Label.new()
	_presents.add_theme_font_override("font", PIXEL_FONT)
	_presents.add_theme_font_size_override("font_size", 16)
	_presents.add_theme_color_override("font_color", Color(0.78, 0.86, 1.0))
	_presents.add_theme_constant_override("outline_size", 0)
	_presents.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_presents.size = Vector2(LOGO_WIDTH, 24)
	_presents.position = Vector2(-LOGO_WIDTH * 0.5, h * 0.5 - 4.0)
	_presents.visible_characters = 0
	_presents.text = tr("INTRO_PRESENTS")
	center.add_child(_presents)

	_crt = ColorRect.new()
	_crt.color = Color(0.85, 0.92, 1.0)
	_crt.set_anchors_preset(PRESET_CENTER)
	# Линия кинескопа задаётся отступами от центра экрана (работает в 4:3 и 16:9).
	_crt.offset_left = 0.0
	_crt.offset_right = 0.0
	_crt.offset_top = -1.0
	_crt.offset_bottom = 1.0
	add_child(_crt)

	_card = VBoxContainer.new()
	_card.set_anchors_preset(PRESET_FULL_RECT)
	_card.alignment = BoxContainer.ALIGNMENT_CENTER
	_card.add_theme_constant_override("separation", 18)
	_card.modulate.a = 0.0
	add_child(_card)
	var icon := Label.new()
	icon.text = "(( ))"
	icon.add_theme_font_override("font", PIXEL_FONT)
	icon.add_theme_font_size_override("font_size", 28)
	icon.add_theme_color_override("font_color", Color(0.85, 0.82, 0.7))
	icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_card.add_child(icon)
	var hp := Label.new()
	hp.text = tr("INTRO_HEADPHONES")
	hp.add_theme_font_override("font", MONO_FONT)
	hp.add_theme_font_size_override("font_size", 22)
	hp.add_theme_color_override("font_color", Color(0.85, 0.82, 0.7))
	hp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hp.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hp.custom_minimum_size = Vector2(700, 0)
	hp.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_card.add_child(hp)

	_skip_hint = Label.new()
	_skip_hint.text = tr("INTRO_SKIP")
	_skip_hint.add_theme_font_override("font", MONO_FONT)
	_skip_hint.add_theme_font_size_override("font_size", 14)
	_skip_hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.35))
	# Привязка к нижнему краю с отступами: длинный текст (RU) не вылезает за кадр.
	_skip_hint.set_anchors_preset(PRESET_BOTTOM_WIDE)
	_skip_hint.offset_left = 24.0
	_skip_hint.offset_right = -24.0
	_skip_hint.offset_top = -44.0
	_skip_hint.offset_bottom = -20.0
	_skip_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_skip_hint.clip_text = true
	_skip_hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_skip_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_skip_hint.modulate.a = 0.0
	add_child(_skip_hint)


## Звук-заглушка: молчит, если есть свой звук заставки.
func _sfx(sound: String, volume_db := 0.0, pitch := 1.0, bus := &"SFX") -> void:
	if not _custom_sound:
		Audio.play_2d(sound, volume_db, pitch, bus)


func _play() -> void:
	# щадящий режим: экран включается тусклым, без белой вспышки
	if Settings.calm():
		_crt.color = Color(0.3, 0.32, 0.36)
	_custom_sound = ResourceLoader.exists(INTRO_SOUND)
	if _custom_sound:
		_intro_player = AudioStreamPlayer.new()
		_intro_player.stream = load(INTRO_SOUND)
		_intro_player.bus = &"SFX"
		add_child(_intro_player)
		var st := create_tween()
		st.tween_interval(maxf(0.0, IMPACT_TIME - INTRO_SOUND_IMPACT_SEC))
		st.tween_callback(_intro_player.play)
	var tw := create_tween()
	_tween = tw
	tw.tween_interval(0.5)
	# Кинескоп включается: линия растягивается и раскрывается в экран.
	tw.tween_callback(func(): _sfx("forceField_001", -8.0, 1.6))
	var vs := get_viewport_rect().size # в 16:9 линия раскрывается на всю ширину
	var set_w := func(w: float) -> void:
		_crt.offset_left = -w * 0.5
		_crt.offset_right = w * 0.5
	var set_h := func(h: float) -> void:
		_crt.offset_top = -h * 0.5
		_crt.offset_bottom = h * 0.5
	tw.tween_method(set_w, 0.0, vs.x, 0.22).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_method(set_h, 2.0, vs.y, 0.16).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	tw.tween_callback(func(): _bg.modulate.a = 1.0)
	tw.tween_property(_crt, "modulate:a", 0.0, 0.35)
	tw.parallel().tween_property(_skip_hint, "modulate:a", 1.0, 1.0)
	tw.tween_callback(func(): Audio.ambience("intro", "drone_deep", -14.0, 2.5))

	# Логотип собирается из пикселей рывками, с глитчем.
	var steps := [48.0, 32.0, 24.0, 16.0, 11.0, 7.0, 4.0, 2.0, 1.0]
	tw.tween_property(_logo_mat, "shader_parameter/fade", 1.0, 0.25)
	for i in steps.size():
		var px: float = steps[i]
		tw.tween_callback(func():
			_logo_mat.set_shader_parameter("pixel_size", px)
			_logo_mat.set_shader_parameter("glitch", 0.9 if i % 3 == 0 else 0.25)
			_logo_mat.set_shader_parameter("rgb_split", 0.012 * (1.0 - float(i) / steps.size()))
			if Settings.calm():  # щадящий режим: без глитча и расслоения
				_logo_mat.set_shader_parameter("glitch", 0.0)
				_logo_mat.set_shader_parameter("rgb_split", 0.0)
			if i % 3 == 0:
				_sfx("glitch_%03d" % (1 + (i / 3) % 4), -9.0, randf_range(0.9, 1.15))
		)
		tw.tween_interval(0.13 if i < 6 else 0.09)

	# Удар: логотип чёткий, лёгкий «отскок», блик и искра.
	tw.tween_callback(func():
		_logo_mat.set_shader_parameter("glitch", 0.0)
		_logo_mat.set_shader_parameter("rgb_split", 0.0)
		_sfx("lowFrequency_explosion_000", -3.0, 0.85)
		_sfx("bong_001", -10.0, 0.7)
		_bg_mat.set_shader_parameter("glow", 1.6)
		_logo.pivot_offset = _logo.size * 0.5
		_logo.scale = Vector2(1.06, 1.06)
	)
	tw.tween_property(_logo, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_method(func(v: float): _bg_mat.set_shader_parameter("glow", v), 1.6, 1.0, 1.2)
	tw.parallel().tween_method(func(v: float): _logo_mat.set_shader_parameter("shine", v), -0.2, 1.3, 1.1).set_delay(0.15)
	tw.parallel().tween_callback(func():
		_sparkle_t = 0.0
		_sfx("forceField_001", -14.0, 2.4)
	).set_delay(0.55)

	# «Представляет» печатается по буквам.
	tw.tween_interval(0.2)
	var n := _presents.text.length()
	for i in n:
		tw.tween_callback(func():
			_presents.visible_characters = i + 1
			if _presents.text[i] != " ":
				_sfx("click_002", -16.0, randf_range(1.3, 1.5), &"UI")
		)
		tw.tween_interval(0.06)
	tw.tween_interval(1.8)

	# Уход: плёнка «рвётся», логотип рассыпается.
	tw.tween_callback(func():
		_sfx("glitch_004", -6.0, 0.8)
		_logo_mat.set_shader_parameter("glitch", 0.0 if Settings.calm() else 1.0)  # щадящий режим
	)
	tw.tween_method(func(v: float):
		_logo_mat.set_shader_parameter("rgb_split", 0.0 if Settings.calm() else v * 0.02)  # щадящий режим
		_logo_mat.set_shader_parameter("dissolve", v)
		_presents.modulate.a = 1.0 - v
	, 0.0, 1.0, 0.6)
	tw.tween_property(_bg, "modulate:a", 0.0, 0.5)
	tw.tween_interval(0.3)
	# Титр игры TAPE 499 (ui_kit/branding/game_title_card.gd), ~3 с.
	# Плёнка заставки ждёт на паузе, пока титр не закончится.
	tw.tween_callback(func():
		tw.pause()
		var card := GameTitleCard.new()
		add_child(card)
		move_child(card, _skip_hint.get_index())
		card.finished.connect(func():
			card.queue_free()
			if not _done:
				tw.play()
		)
	)

	# Экран про наушники.
	tw.tween_property(_card, "modulate:a", 1.0, 0.8)
	tw.tween_interval(2.2)
	tw.tween_property(_card, "modulate:a", 0.0, 0.7)
	tw.tween_callback(_finish)


func _process(delta: float) -> void:
	_t += delta
	if _sparkle_t >= 0.0:
		_sparkle_t += delta
		_sparkle.queue_redraw()
		if _sparkle_t > 1.4:
			_sparkle_t = -1.0
			_sparkle.queue_redraw()


func _draw_sparkle() -> void:
	if _sparkle_t < 0.0:
		return
	var k := _sparkle_t / 1.4
	var a := sin(k * PI)
	var r := lerpf(6.0, 46.0, ease(k, 0.4)) * (0.6 + 0.4 * a)
	var c := Color(1.0, 0.97, 0.85, a)
	var rot := k * 1.2
	for i in 4:
		var dir := Vector2.from_angle(rot + i * PI * 0.5)
		var side := dir.orthogonal() * 2.5
		_sparkle.draw_colored_polygon(PackedVector2Array([side, dir * r, -side]), c)
	for i in 4:
		var dir := Vector2.from_angle(rot + PI * 0.25 + i * PI * 0.5)
		_sparkle.draw_line(Vector2.ZERO, dir * r * 0.45, Color(c, a * 0.8), 2.0)
	_sparkle.draw_circle(Vector2.ZERO, 4.0 * a + 1.0, Color(1, 1, 1, a))


func _input(event: InputEvent) -> void:
	if _done or _warning != null:  # пока открыто предупреждение, заставку не пропускаем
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
	if _tween:
		_tween.kill()
	Audio.stop_ambience("intro", 1.0)
	Game.change_scene(Game.MENU, 0.5, 1.0)
