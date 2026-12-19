class_name DeathScreen
extends CanvasLayer
## Смерть в стиле «NIGHT SHIFT OSD»: скример монстра, затем «плёнку остановили» —
## стоп-кадр, кадр схлопывается в линию кинескопа, снег, большое СИГНАЛ ПОТЕРЯН
## и мигающий ■ STOP. Потом сводка: кто убил, как выжить, счётчики плёнки и
## кнопки «Перемотать и снова» (Game.respawn) и «Извлечь в меню».
## monster_id задаётся до add_child. Неизвестные монстры (боссы и новые)
## поддерживаются: имя из MONSTER_<ID>, совет из TIPS или HINT_<ID>.

## Советы по монстрам: id -> список ключей перевода, показывается случайный.
## Чтобы добавить советы, допишите ключи сюда (и строки в csv).
## Если монстра тут нет — берётся HINT_<ID>, а если нет и его — UI_TIP_UNKNOWN.
const TIPS := {
	"draft": ["HINT_DRAFT"],
	"echo": ["HINT_ECHO"],
	"rage": ["HINT_RAGE"],
	"mannequin": ["HINT_MANNEQUIN"],
	"tenant": ["HINT_TENANT"],
	"puppeteer": ["HINT_PUPPETEER"],
	"concierge": ["HINT_CONCIERGE"],
	"rift": ["HINT_RIFT"],
	"changeling": ["HINT_CHANGELING"],
}

var monster_id := "draft"

# ---- таймлайн (секунды от начала)
const T_FREEZE := 1.05      ## конец скримера, стоп-кадр
const T_COLLAPSE := 1.45    ## кадр схлопывается в линию
const T_DOT := 1.68         ## линия сжимается в точку
const T_SNOW := 1.88        ## снег на весь экран
const T_TITLE := 2.35       ## СИГНАЛ ПОТЕРЯН
const T_CARDS := 2.75       ## карточки и счётчики
const T_BUTTONS := 3.2      ## кнопки

var _t := 0.0
var _capturing := false
var _fired := {}
var _shake := 0.0

var _scare: Control         ## слой скримера
var _red: ColorRect
var _faces: Array[Control] = []   ## два цветных «призрака» и само лицо
var _screen: ColorRect      ## шейдер кадра
var _mat: ShaderMaterial
var _osd: Control           ## STOP, SP, счётчик по углам
var _title: TapeFx.TearText
var _sub: Control
var _cards: HBoxContainer
var _cause: OsdPanel
var _tip_panel: OsdPanel
var _counters: Array[TapeFx.Counter] = []
var _counter_row: TapeFx.CounterStrip
var _buttons: HBoxContainer
var _retry: OsdButton
var _ui_on := false
var _js: JumpscareLayer     ## скример из Blender, если он есть у этого монстра
var _js_done := false


# ------------------------------------------------------------ данные о монстре

## Имя монстра: MONSTER_<ID>, а если перевода нет — сам id.
static func monster_name(id: String) -> String:
	var key := "MONSTER_" + id.to_upper()
	var n := String(TranslationServer.translate(key))
	if n == key or n == "":
		n = id.replace("_", " ").to_upper()
	return n


## Ключи советов для монстра (TIPS, затем HINT_<ID>, затем общий).
static func tip_keys(id: String) -> Array:
	var keys: Array = TIPS.get(id, [])
	if keys.is_empty():
		var h := "HINT_" + id.to_upper()
		keys = [h] if String(TranslationServer.translate(h)) != h else ["UI_TIP_UNKNOWN"]
	return keys


static func _has_face(tex: Texture2D) -> bool:
	return tex != null and not (tex is PlaceholderTexture2D) and tex.get_width() > 4


# ------------------------------------------------------------ сборка

func _ready() -> void:
	layer = 95
	process_mode = Node.PROCESS_MODE_ALWAYS
	UIStyle.ensure_strings()
	_build_scare()
	_screen = TapeFx.screen_rect()
	_mat = _screen.material as ShaderMaterial
	_screen.visible = false
	add_child(_screen)
	_build_ui()
	_shake = 1.0
	# Если у монстра есть анимированный скример (кадры из Blender), сначала он,
	# а стоп-кадр берётся с его последнего кадра.
	if MonsterAtlas.has_clip(monster_id, "jumpscare"):
		_scare.visible = false
		_js = JumpscareLayer.new()
		_js.monster_id = monster_id
		add_child(_js)
		_js.finished.connect(func():
			_t = T_FREEZE - 0.02
			_js_done = true
			get_tree().create_timer(0.35, true, false, true).timeout.connect(func():
				if is_instance_valid(_js):
					_js.queue_free()))
	else:
		_js_done = true
		_play("el_jumpscare", 2.0)


func _build_scare() -> void:
	_scare = Control.new()
	_scare.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scare.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_scare)
	_red = ColorRect.new()
	_red.color = Color(UIStyle.SIGNAL_RED.darkened(0.35), 0.75)
	_red.set_anchors_preset(Control.PRESET_FULL_RECT)
	_red.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scare.add_child(_red)
	# Два цветных призрака под лицом — хроматическое расслоение.
	var tints := [Color(1.0, 0.15, 0.1, 0.55), Color(0.15, 0.7, 1.0, 0.5), Color.WHITE]
	var fbox := Settings.frame_43(_scare) # лица — по центру кадра и в 16:9
	for tint in tints:
		var f := _make_face()
		f.modulate = tint
		fbox.add_child(f)
		_faces.append(f)
	_layout_faces(0.6, Vector2.ZERO)


## Лицо монстра: картинка из assets/monsters или, если её нет, «лицо из снега».
func _make_face() -> Control:
	var tex := Monster.texture_for(monster_id)
	if _has_face(tex):
		var rect := TextureRect.new()
		rect.texture = tex
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return rect
	return _StaticFace.new()


func _layout_faces(sc: float, jitter: Vector2) -> void:
	var sz := Vector2(900, 900)
	var base := Vector2(30, -90)
	var offs := [Vector2(-10, 3), Vector2(10, -3), Vector2.ZERO]
	for i in _faces.size():
		var f := _faces[i]
		f.size = sz
		f.pivot_offset = sz * 0.5
		f.scale = Vector2.ONE * sc
		f.position = base + jitter + offs[i] * (1.0 + _shake * 2.0)


func _build_ui() -> void:
	# OSD по углам кадра: ■ STOP, SP, застывший счётчик.
	_osd = _Osd.new()
	_osd.set_anchors_preset(Control.PRESET_FULL_RECT)
	_osd.visible = false
	add_child(_osd)
	# Содержимое расставлено под кадр 960×720 — держим его по центру (16:9).
	var box := Settings.frame_43(self)

	_title = TapeFx.TearText.new(tr("UI_SIGNAL_LOST"), UIStyle.pixel(), 46, UIStyle.BONE)
	_title.position = Vector2(48, 80)
	_title.size = Vector2(864, 78)
	_title.split = 2.0
	_title.flicker = 0.4
	if Settings.calm():  # щадящий режим: заголовок без мигания и расслоения
		_title.flicker = 0.0
		_title.split = 0.0
	_title.visible = false
	box.add_child(_title)

	_sub = _SubLine.new()
	_sub.position = Vector2(48, 158)
	_sub.size = Vector2(864, 28)
	_sub.visible = false
	box.add_child(_sub)

	# Карточки: кто убил + как выжить.
	_cards = HBoxContainer.new()
	_cards.add_theme_constant_override("separation", 16)
	_cards.position = Vector2(48, 212)
	_cards.size = Vector2(864, 176)
	box.add_child(_cards)
	_cause = OsdPanel.new("CH-01", "UI_CAUSE_OF_STOP")
	_cause.bracket_color = UIStyle.SIGNAL_RED
	_cause.show_timecode = false
	_cause.custom_minimum_size = Vector2(316, 176)
	_cause.visible = false
	_cards.add_child(_cause)
	var who := HBoxContainer.new()
	who.add_theme_constant_override("separation", 14)
	_cause.add_child(who)
	var sig := _Sigil.new()
	sig.monster_id = monster_id
	sig.custom_minimum_size = Vector2(84, 84)
	sig.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	who.add_child(sig)
	var nv := VBoxContainer.new()
	nv.add_theme_constant_override("separation", 2)
	nv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	who.add_child(nv)
	var name_w := 316.0 - 40.0 - 84.0 - 14.0
	var name_l := UIStyle.title_label(monster_name(monster_id), 30, UIStyle.BONE)
	name_l.add_theme_font_size_override("font_size",
		TapeFx.fit_size(name_l.get_theme_font("font"), name_l.text.to_upper(), name_w - 6.0, 30, 16))
	name_l.custom_minimum_size.x = name_w
	name_l.clip_text = true
	name_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nv.add_child(name_l)
	var zone := Game.zone_of(Game.room) + 1
	var place := UIStyle.osd_label(tr("UI_DEATH_PLACE_FMT") % [Game.room, zone], 13, UIStyle.BONE_DIM, true)
	place.custom_minimum_size.x = name_w
	place.clip_text = true
	place.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nv.add_child(place)
	var bar := ColorRect.new()
	bar.color = Color(UIStyle.SIGNAL_RED, 0.85)
	bar.custom_minimum_size = Vector2(40, 3)
	bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	nv.add_child(bar)

	_tip_panel = OsdPanel.new("CH-02", "UI_SURVIVE_TIP")
	_tip_panel.custom_minimum_size = Vector2(532, 176)
	_tip_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tip_panel.visible = false
	_cards.add_child(_tip_panel)
	var tv := HBoxContainer.new()
	tv.add_theme_constant_override("separation", 12)
	_tip_panel.add_child(tv)
	var mark := _TipMark.new()
	mark.custom_minimum_size = Vector2(4, 0)
	tv.add_child(mark)
	var keys := tip_keys(monster_id)
	var tip := UIStyle.osd_label(tr(keys[randi() % keys.size()]), 17, UIStyle.BONE, false)
	TapeFx.fit_wrap_label(tip, 532.0 - 40.0 - 16.0, 17, 5, 13)
	tip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_child(tip)

	# Счётчики плёнки.
	_counter_row = TapeFx.CounterStrip.new()
	_counter_row.position = Vector2(48, 408)
	_counter_row.size = Vector2(864, TapeFx.CounterStrip.ROW_H)
	_counter_row.visible = false
	box.add_child(_counter_row)
	var cp := int(Game.checkpoint.get("room", 0))
	_counters.append(_counter_row.add_counter("UI_DOOR_REACHED", Game.room, 3, UIStyle.BONE))
	_counters.append(_counter_row.add_counter("UI_CONTINUE_FROM", cp, 3, UIStyle.AMBER))
	_counters.append(_counter_row.add_counter("UI_DEATHS", Game.deaths, 3, UIStyle.SIGNAL_RED))

	# Кнопки: в ряд, как клавиши пульта.
	_buttons = HBoxContainer.new()
	_buttons.add_theme_constant_override("separation", 16)
	_buttons.position = Vector2(48, 526)
	_buttons.size = Vector2(864, 50)
	_buttons.visible = false
	box.add_child(_buttons)
	var r1 := TapeFx.glyph_button(("MENU_RESTART" if Net.is_leader() else "NET_TO_LOBBY") if Net.in_room else "UI_REWIND_RETRY", 1, "rew", 424)
	var r2 := TapeFx.glyph_button("UI_EJECT", 2, "eject", 424)
	r1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_buttons.add_child(r1)
	_buttons.add_child(r2)
	_retry = r1.get_meta("button")
	_retry.press_sound = "confirm"
	_retry.pressed.connect(_on_retry)
	var eject: OsdButton = r2.get_meta("button")
	eject.press_sound = "back"
	eject.pressed.connect(_on_eject)


# ------------------------------------------------------------ кнопки

func _on_retry() -> void:
	_lock_buttons()
	if Net.in_room:
		# Онлайн: лидер сразу начинает заново всей комнатой, остальные ждут в лобби
		# (новый забег лидера заберёт их оттуда).
		if Net.is_leader():
			Net.restart_run()
		else:
			Net.back_to_lobby()
		return
	Game.respawn()


func _on_eject() -> void:
	_lock_buttons()
	Net.leave("", false)
	Game.change_scene(Game.MENU)


func _lock_buttons() -> void:
	for row in _buttons.get_children():
		var b: Button = row.get_meta("button")
		b.disabled = true


# ------------------------------------------------------------ таймлайн

func _unhandled_input(event: InputEvent) -> void:
	# Любая клавиша/клик после скримера — сразу к сводке.
	if _ui_on or _t < 0.6:
		return
	var pressed: bool = (event is InputEventKey and event.pressed and not event.echo) \
		or (event is InputEventMouseButton and event.pressed) \
		or (event is InputEventJoypadButton and event.pressed)
	if pressed:
		get_viewport().set_input_as_handled()
		skip()


## Перемотать анимацию к сводке (можно вызвать и снаружи).
func skip() -> void:
	if not _js_done:
		_js_done = true
		if is_instance_valid(_js):
			_js.queue_free()
	if not _fired.has("capture_done"):
		_capturing = false
		_fired["freeze"] = true
		_fired["capture_done"] = true
		_mat.set_shader_parameter("use_freeze", 0.0)
		_screen.visible = true
		_scare.visible = false
	_t = maxf(_t, T_TITLE)


func _process(delta: float) -> void:
	if _capturing or not _js_done:
		return
	_t += delta
	_shake = move_toward(_shake, 0.0, delta * 0.9)
	if _t < T_FREEZE:
		_update_scare()
		return
	if not _fired.has("freeze"):
		_fired["freeze"] = true
		_capture_freeze()
		return
	_update_screen()
	_fire_events()


func _update_scare() -> void:
	if Settings.calm():  # щадящий режим: без красной вспышки, тряски и рывков — плавный наезд
		_red.visible = false
		_faces[0].visible = false
		_faces[1].visible = false
		_layout_faces(lerpf(0.75, 1.2, ease(clampf(_t / T_FREEZE, 0.0, 1.0), 0.4)), Vector2.ZERO)
		return
	# Лицо влетает в кадр, трясётся, красная вспышка гаснет.
	var k := clampf(_t / 0.25, 0.0, 1.0)
	var sc := lerpf(0.6, 1.25, 1.0 - pow(2.0, -10.0 * k))
	sc += sin(_t * 40.0) * 0.012 * _shake
	var j := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * 26.0 * _shake
	_layout_faces(sc, j)
	_red.modulate.a = clampf(1.0 - _t / 0.9, 0.0, 1.0)
	# Рывки «плохой плёнки»: на кадр лицо уезжает вбок и тускнеет.
	var glitch := randf() < 0.08
	_faces[2].modulate.a = 0.3 if glitch else 1.0
	if glitch:
		_faces[2].position.x += randf_range(-60, 60)


## Стоп-кадр: берём последний кадр экрана (со скримером) как текстуру.
func _capture_freeze() -> void:
	_capturing = true
	await RenderingServer.frame_post_draw
	if not _capturing:
		return
	var img: Image = null
	var vt := get_viewport().get_texture()
	if vt != null:
		img = vt.get_image()
	if img != null and not img.is_empty():
		_mat.set_shader_parameter("freeze", ImageTexture.create_from_image(img))
		_mat.set_shader_parameter("use_freeze", 1.0)
	else:
		_mat.set_shader_parameter("use_freeze", 0.0)
	_screen.visible = true
	_scare.visible = false
	_fired["capture_done"] = true
	_capturing = false
	_play("glitch_002", -6.0)


func _update_screen() -> void:
	var t := _t
	var sy := 1.0
	var sx := 1.0
	var glow := 0.0
	var noise := 0.0
	var jitter := 0.0
	var dim := 1.0
	var grey := 0.0
	if t < T_COLLAPSE:
		# стоп-кадр: дрожит, срывается трекинг, теряет цвет
		var k := (t - T_FREEZE) / (T_COLLAPSE - T_FREEZE)
		jitter = 0.6 + 0.4 * sin(t * 50.0)
		noise = 0.06 + 0.1 * k
		grey = k * 0.6
	elif t < T_DOT:
		var k := (t - T_COLLAPSE) / (T_DOT - T_COLLAPSE)
		sy = lerpf(1.0, 0.004, pow(k, 3.0))
		sx = lerpf(1.0, 1.06, k)
		glow = pow(clampf(1.0 - sy * 3.0, 0.0, 1.0), 1.5)
		grey = 0.6
		noise = 0.1 * (1.0 - k)
	elif t < T_SNOW:
		var k := (t - T_DOT) / (T_SNOW - T_DOT)
		sy = 0.004
		sx = lerpf(1.06, 0.0, pow(k, 2.0))
		glow = 1.0
	elif t < T_TITLE:
		# снег во весь экран, затем гаснет до фона
		var k := (t - T_SNOW) / (T_TITLE - T_SNOW)
		sx = 0.0
		sy = 0.0
		noise = 1.0
		dim = lerpf(0.95, 0.55, k)
	else:
		var k := clampf((t - T_TITLE) / 0.5, 0.0, 1.0)
		sx = 0.0
		sy = 0.0
		noise = 1.0
		dim = lerpf(0.55, 0.11, ease(k, 0.5))
	if Settings.calm():  # щадящий режим: без дрожания, снег тише и медленнее (см. TapeFx)
		jitter = 0.0
		noise *= 0.5
		glow *= 0.5
	_mat.set_shader_parameter("sx", sx)
	_mat.set_shader_parameter("sy", sy)
	_mat.set_shader_parameter("glow", glow)
	_mat.set_shader_parameter("noise", noise)
	_mat.set_shader_parameter("jitter", jitter)
	_mat.set_shader_parameter("dim", dim)
	_mat.set_shader_parameter("grey", grey)
	if t >= T_TITLE:
		var k := clampf((t - T_TITLE) / 0.45, 0.0, 1.0)
		_title.tear = 0.0 if Settings.calm() else lerpf(1.0, 0.06, ease(k, 0.4))  # щадящий режим


func _fire_events() -> void:
	if _t >= T_COLLAPSE and _once("collapse"):
		_play("glitch_004", -8.0, 0.8)
	if _t >= T_SNOW and _once("snow"):
		_play("glitch_001", -10.0, 0.7)
	if _t >= T_TITLE and _once("title"):
		_title.visible = true
		_osd.visible = true
		_play("el_ui_back", -4.0, 0.6)
	if _t >= T_TITLE + 0.2 and _once("sub"):
		_sub.visible = true
		_sub.modulate.a = 0.0
		create_tween().tween_property(_sub, "modulate:a", 1.0, 0.3)
	if _t >= T_CARDS and _once("cards"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_cause.open()
		_tip_panel.open()
		_counter_row.visible = true
		_counter_row.modulate.a = 0.0
		create_tween().tween_property(_counter_row, "modulate:a", 1.0, 0.25)
		for i in _counters.size():
			_counters[i].roll_to(_counters[i].value, 0.9, 0.15 + i * 0.12)
	if _t >= T_BUTTONS and _once("buttons"):
		_ui_on = true
		_buttons.visible = true
		_buttons.modulate.a = 0.0
		_buttons.position.y = 542
		var tw := create_tween().set_parallel(true)
		tw.tween_property(_buttons, "modulate:a", 1.0, 0.25)
		tw.tween_property(_buttons, "position:y", 526.0, 0.3).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		_retry.grab_focus()


func _once(key: String) -> bool:
	if _fired.has(key):
		return false
	_fired[key] = true
	return true


## Игровой звук (не интерфейсный) — через Audio, если он есть.
func _play(sound: String, db := 0.0, pitch := 1.0) -> void:
	var audio := get_tree().root.get_node_or_null("Audio")
	if audio != null and audio.has_method("play_2d"):
		audio.call("play_2d", sound, db, pitch)


# ------------------------------------------------------------ части экрана

## Углы кадра: ■ STOP (мигает), SP, застывший счётчик плёнки.
class _Osd extends Control:
	var _t := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		if fmod(_t, 1.1) < 0.8:
			TapeFx.draw_osd_glyph(self, Vector2(48, 50), "stop", tr("UI_STOP"), 22, UIStyle.SIGNAL_RED, 260)
		var f := UIStyle.mono(true)
		var sp := "SP"
		var w := f.get_string_size(sp, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
		TapeFx.draw_osd(self, Vector2(size.x - 48 - w, 50), sp, 22, UIStyle.BONE)
		# застывший счётчик плёнки внизу слева, пустые часы справа
		var tc := "%s  %s" % [tr("UI_GAME_TITLE"), UIStyle.timecode(Game.total_time, true)]
		TapeFx.draw_osd(self, Vector2(48, size.y - 44), tc, 16, UIStyle.BONE_DIM, 300)
		var clock := "--:--:--"
		var cw := f.get_string_size(clock, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		TapeFx.draw_osd(self, Vector2(size.x - 48 - cw, size.y - 44), clock, 16, Color(UIStyle.BONE_DIM, 0.8))


## Подзаголовок под СИГНАЛ ПОТЕРЯН: «ТЫ ПОГИБ · ЗАПИСЬ ПРЕРВАНА» между линиями.
class _SubLine extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var f := UIStyle.mono(true)
		var a := tr("DEATH_TITLE").to_upper() + "  ·  "
		var b := tr("UI_REC_INTERRUPTED").to_upper()
		var fs := TapeFx.fit_size(f, a + b, size.x - 120.0, 16, 11)
		var aw := f.get_string_size(a, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var tw := aw + f.get_string_size(b, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var x := (size.x - tw) * 0.5
		var y := size.y * 0.5 + fs * 0.36
		draw_string(f, Vector2(x, y), a, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIStyle.SIGNAL_RED)
		draw_string(f, Vector2(x + aw, y), b, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIStyle.BONE_DIM)
		var ly := size.y * 0.5
		var lw := minf(120.0, x - 16.0)
		if lw > 8.0:
			draw_rect(Rect2(x - 14 - lw, ly, lw, 1), Color(UIStyle.BONE, 0.25))
			draw_rect(Rect2(x + tw + 14, ly, lw, 1), Color(UIStyle.BONE, 0.25))


## Знак монстра в карточке: иконка ui_kit/icons/<id>.svg; нет — стоп-кадр
## морды из assets/monsters; нет и её — «?» в снегу.
class _Sigil extends Control:
	var monster_id := ""
	var _t := 0.0
	var _icon: Texture2D
	var _face: Texture2D

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_icon = UIStyle.icon(monster_id)
		var f := Monster.texture_for(monster_id)
		if DeathScreen._has_face(f):
			_face = f

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		UIStyle.draw_chamfer(self, r, 12.0, Color(UIStyle.INK, 0.95), Color(UIStyle.SIGNAL_RED, 0.55), 1.0)
		var inner := r.grow(-8)
		if _icon != null:
			draw_texture_rect(_icon, inner, false, UIStyle.BONE)
		elif _face != null:
			draw_texture_rect(_face, inner.grow(4), false, Color(0.95, 0.88, 0.8, 0.9))
		else:
			# снег и знак вопроса
			for i in 70:
				var p := inner.position + Vector2(randf() * inner.size.x, randf() * inner.size.y)
				draw_rect(Rect2(p, Vector2(2, 2)), Color(UIStyle.BONE, randf() * 0.35))
			var f := UIStyle.pixel()
			var fs := 34
			var qw := f.get_string_size("?", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			UIStyle.draw_split_text(self, f, Vector2(r.get_center().x - qw * 0.5, r.get_center().y + fs * 0.5),
				"?", fs, UIStyle.BONE, 2.0)
		UIStyle.draw_scanlines(self, inner, 0.25, 3.0)
		# бегущая строка помех
		var y := inner.position.y + fmod(_t * 30.0, inner.size.y)
		draw_rect(Rect2(inner.position.x, y, inner.size.x, 2), Color(UIStyle.BONE, 0.12))


## Янтарная засечка слева от совета.
class _TipMark extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_rect(Rect2(0, 4, 3, size.y - 8), Color(UIStyle.AMBER, 0.85))


## Лицо для неизвестного монстра (нет картинки): клочок снега с глазами и пастью.
class _StaticFace extends Control:
	var _pts := PackedVector2Array()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var n := 48
		for i in n:
			var a := TAU * i / n
			var rr := 0.34 + randf_range(-0.03, 0.05)
			_pts.append(Vector2(cos(a) * rr * 0.86, sin(a) * rr))

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var s := minf(size.x, size.y)
		var poly := PackedVector2Array()
		for p in _pts:
			poly.append(c + p * s)
		draw_colored_polygon(poly, Color(0.55, 0.53, 0.48))
		# снег по силуэту
		for i in 600:
			var a := randf() * TAU
			var rr := sqrt(randf()) * 0.33 * s
			var p := c + Vector2(cos(a) * rr * 0.86, sin(a) * rr)
			var v := randf()
			draw_rect(Rect2(p, Vector2(6, 6)), Color(v, v, v * 0.95, 0.5))
		# глаза
		for sx in [-1.0, 1.0]:
			var e := c + Vector2(sx * 0.11 * s, -0.06 * s)
			draw_circle(e, 0.055 * s, Color(0.02, 0.02, 0.02))
			draw_circle(e + Vector2(0.008 * s, -0.004 * s), 0.012 * s, Color(1, 0.98, 0.9))
		# пасть с зубами
		var m := c + Vector2(0, 0.14 * s)
		var mw := 0.2 * s
		var mh := 0.07 * s
		draw_rect(Rect2(m - Vector2(mw, 0), Vector2(mw * 2.0, mh)), Color(0.02, 0.02, 0.02))
		var teeth := 9
		for i in teeth:
			var x0 := m.x - mw + (mw * 2.0) * i / teeth
			var x1 := x0 + mw * 2.0 / teeth
			draw_colored_polygon(PackedVector2Array([Vector2(x0, m.y), Vector2(x1, m.y),
				Vector2((x0 + x1) * 0.5, m.y + mh * 0.6)]), Color(0.93, 0.89, 0.78))
		# горизонтальные срывы
		for i in 6:
			var y := c.y + randf_range(-0.35, 0.35) * s
			draw_rect(Rect2(c.x - 0.33 * s + randf_range(-20, 20), y, 0.66 * s, 3), Color(0.9, 0.9, 0.85, 0.35))
