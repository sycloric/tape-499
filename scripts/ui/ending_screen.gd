class_name EndingScreen
extends CanvasLayer
## Финал после 500-й двери в стиле «NIGHT SHIFT OSD»: вспышка света выхода,
## затем «конец кассеты» — титры ползут вверх поверх тёмного снега, отчёт по
## плёнке счётчиками, авторы; в конце карточка «THE END / КОНЕЦ ПЛЁНКИ» и
## кнопка в главное меню. Зажать ПРОБЕЛ/ЛКМ — перемотка ×8, Esc — сразу к концу.

## Скорость титров, пикселей в секунду.
var roll_speed := 46.0

const CLIP := Rect2(48, 84, 864, 540)   ## окно, в котором ползут титры
const FF_MUL := 8.0

var _t := 0.0
var _ff := false
var _final_on := false
var _root: Control
var _frame: Control
var _white: ColorRect
var _mat: ShaderMaterial
var _clip: Control
var _roll: VBoxContainer
var _title: TapeFx.TearText
var _strip: TapeFx.CounterStrip
var _counters: Array[TapeFx.Counter] = []
var _rolled := false
var _final: OsdPanel
var _end_title: TapeFx.TearText
var _menu_btn: OsdButton
var _osd: _EndOsd


func _ready() -> void:
	layer = 96
	process_mode = Node.PROCESS_MODE_ALWAYS
	UIStyle.ensure_strings()
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var ink := ColorRect.new()
	ink.color = UIStyle.INK
	ink.set_anchors_preset(Control.PRESET_FULL_RECT)
	ink.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(ink)
	var snow := TapeFx.screen_rect()
	_mat = snow.material as ShaderMaterial
	_mat.set_shader_parameter("noise", 1.0)
	_mat.set_shader_parameter("dim", 0.06)
	_root.add_child(snow)

	_build_roll()
	_build_final()
	_osd = _EndOsd.new()
	_osd.owner_es = self
	_osd.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_osd)

	# Свет выхода: экран белый, потом гаснет до плёнки.
	_white = ColorRect.new()
	_white.color = UIStyle.BONE
	_white.set_anchors_preset(Control.PRESET_FULL_RECT)
	_white.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_white)
	var tw := create_tween()
	tw.tween_interval(0.9)
	tw.tween_property(_white, "modulate:a", 0.0, 2.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var audio := get_tree().root.get_node_or_null("Audio")
	if audio != null and audio.has_method("music"):
		audio.call("music", "ending", 2.0)


func _build_roll() -> void:
	_clip = Control.new()
	_clip.position = CLIP.position
	_clip.size = CLIP.size
	_clip.clip_contents = true
	_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame = Settings.frame_43(_root) # титры и финал — по центру кадра (16:9)
	_frame.add_child(_clip)
	_roll = VBoxContainer.new()
	_roll.position = Vector2(0, CLIP.size.y)
	_roll.size = Vector2(CLIP.size.x, 0)
	_roll.add_theme_constant_override("separation", 14)
	_roll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clip.add_child(_roll)

	_title = TapeFx.TearText.new(tr("END_TITLE"), UIStyle.pixel(), 50, UIStyle.BONE)
	_title.custom_minimum_size = Vector2(CLIP.size.x, 84)
	_title.split = 2.0
	_title.tear = 0.15
	_roll.add_child(_title)
	_center_label(UIStyle.title_label(tr("END_SUB"), 24, UIStyle.BONE_DIM), 760)
	_space(46)

	_roll.add_child(_Section.new("CH-01", "UI_TAPE_REPORT"))
	_strip = TapeFx.CounterStrip.new()
	_strip.custom_minimum_size = Vector2(CLIP.size.x, TapeFx.CounterStrip.ROW_H)
	_roll.add_child(_strip)
	_counters.append(_strip.add_counter("UI_DOORS_PASSED", Game.TOTAL_DOORS, 3, UIStyle.PHOSPHOR))
	_counters.append(_strip.add_counter("UI_TIME_ON_TAPE", int(Game.total_time), 0, UIStyle.BONE, true))
	_counters.append(_strip.add_counter("UI_DEATHS", Game.deaths, 3, UIStyle.SIGNAL_RED))
	_space(56)
	if Game.just_unlocked_admin:
		_center_label(UIStyle.title_label(tr("END_ADMIN_UNLOCKED"), 20, UIStyle.PHOSPHOR), 760)
		_center_label(UIStyle.title_label(tr("END_ADMIN_UNLOCKED_HINT"), 15, UIStyle.BONE_DIM), 760)
		_space(46)

	_roll.add_child(_Section.new("CH-02", "CREDITS_TITLE"))
	_space(6)
	var keys := ["CREDITS_STUDIO", "CREDITS_ENGINE", "CREDITS_SOUNDS", "CREDITS_MUSIC", "CREDITS_FONTS",
		"UI_CREDITS_UI_FONTS"]
	for i in keys.size():
		var num := UIStyle.osd_label(UIStyle.code(i + 1), 12, Color(UIStyle.AMBER, 0.8), true)
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		num.custom_minimum_size.x = CLIP.size.x
		_roll.add_child(num)
		var l := UIStyle.title_label(tr(keys[i]), 22, UIStyle.BONE)
		l.uppercase = false
		l.add_theme_font_override("font", UIStyle.heading(500, 2))
		_center_label(l, 760)
		_space(10)
	_space(48)
	_center_label(UIStyle.title_label(tr("CREDITS_THANKS"), 30, UIStyle.AMBER), 760)
	_space(30)


func _center_label(l: Label, width: float) -> void:
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = width
	l.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_roll.add_child(l)


func _space(h: float) -> void:
	var c := Control.new()
	c.custom_minimum_size.y = h
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_roll.add_child(c)


func _build_final() -> void:
	_final = OsdPanel.new("CH-03", "UI_GAME_TITLE")
	_final.custom_minimum_size = Vector2(600, 0)
	_final.position = Vector2(180, 222)
	_final.size = Vector2(600, 0)
	_final.visible = false
	if _frame == null:
		_frame = Settings.frame_43(_root)
	_frame.add_child(_final)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_final.add_child(v)
	_end_title = TapeFx.TearText.new(tr("UI_THE_END"), UIStyle.pixel(), 54, UIStyle.BONE)
	_end_title.custom_minimum_size = Vector2(560, 96)
	_end_title.split = 2.0
	_end_title.flicker = 0.25
	v.add_child(_end_title)
	var summary := "%s  ·  %03d/%03d  ·  %s" % [tr("UI_GAME_TITLE"), Game.TOTAL_DOORS, Game.TOTAL_DOORS,
		UIStyle.timecode(Game.total_time)]
	var sl := UIStyle.osd_label(summary, 15, UIStyle.BONE_DIM, true)
	sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sl.custom_minimum_size.x = 560
	sl.clip_text = true
	sl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(sl)
	var gap := Control.new()
	gap.custom_minimum_size.y = 14
	v.add_child(gap)
	var row := TapeFx.glyph_button("MENU_MAIN_MENU", 1, "eject", 380)
	row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(row)
	_menu_btn = row.get_meta("button")
	_menu_btn.press_sound = "confirm"
	_menu_btn.pressed.connect(_on_menu)


func _on_menu() -> void:
	_menu_btn.disabled = true
	Game.change_scene(Game.MENU, 1.0, 1.0)


## Сразу к финальной карточке (Esc или снаружи).
func skip_to_end() -> void:
	if _final_on:
		return
	_roll.position.y = -_roll.size.y - 1.0


func is_fast_forward() -> bool:
	return _ff


func is_final() -> bool:
	return _final_on


func time() -> float:
	return _t


func _unhandled_input(event: InputEvent) -> void:
	if not _final_on and _t > 1.0 and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		skip_to_end()


func _process(delta: float) -> void:
	_t += delta
	if _final_on:
		return
	_ff = _t > 1.0 and (Input.is_physical_key_pressed(KEY_SPACE) or Input.is_action_pressed("ui_accept")
		or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))
	_mat.set_shader_parameter("jitter", 0.5 if _ff else 0.0)
	if _t > 2.4:
		_roll.position.y -= delta * roll_speed * (FF_MUL if _ff else 1.0)
	# счётчики докручиваются, когда полоса въезжает в кадр
	if not _rolled and _strip.position.y + _roll.position.y < CLIP.size.y - 120.0:
		_rolled = true
		for i in _counters.size():
			_counters[i].roll_to(_counters[i].value, 1.4, 0.1 + i * 0.15)
	_fade_edges()
	if _roll.position.y + _roll.size.y < 0.0:
		_show_final()


## Строки у краёв окна титров тают, будто уходят в плёнку.
func _fade_edges() -> void:
	const EDGE := 70.0
	for c in _roll.get_children():
		var ctl := c as Control
		var y := _roll.position.y + ctl.position.y + ctl.size.y * 0.5
		var a := clampf(y / EDGE, 0.0, 1.0) * clampf((CLIP.size.y - y) / EDGE, 0.0, 1.0)
		ctl.modulate.a = a


func _show_final() -> void:
	_final_on = true
	_ff = false
	_mat.set_shader_parameter("jitter", 0.0)
	_clip.visible = false
	_final.visible = true
	_final.open()
	_end_title.tear = 1.0
	var tw := create_tween()
	tw.tween_property(_end_title, "tear", 0.06, 0.6).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func(): _menu_btn.grab_focus())


# ------------------------------------------------------------ части

## Заголовок раздела титров: «─── CH-01 ▸ ОТЧЁТ ПО ПЛЁНКЕ ───».
class _Section extends Control:
	var chapter := ""
	var key := ""

	func _init(ch := "", k := "") -> void:
		chapter = ch
		key = k
		custom_minimum_size = Vector2(0, 30)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var f := UIStyle.mono(true)
		var t := "%s  ▸  %s" % [chapter, tr(key).to_upper()]
		var fs := TapeFx.fit_size(f, t, size.x - 200.0, 14, 10)
		var tw := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var x := (size.x - tw) * 0.5
		var y := size.y * 0.5 + fs * 0.36
		draw_string(f, Vector2(x, y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIStyle.AMBER)
		var lw := minf(180.0, x - 16.0)
		draw_rect(Rect2(x - 14 - lw, size.y * 0.5, lw, 1), Color(UIStyle.BONE, 0.22))
		draw_rect(Rect2(x + tw + 14, size.y * 0.5, lw, 1), Color(UIStyle.BONE, 0.22))


## OSD финала: ▶ PLAY / ▶▶ ×8 / ■ STOP, SP, счётчик плёнки, подсказка.
class _EndOsd extends Control:
	var owner_es: EndingScreen

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		if owner_es == null:
			return
		var t := owner_es.time()
		var f := UIStyle.mono(true)
		if owner_es.is_final():
			TapeFx.draw_osd_glyph(self, Vector2(48, 50), "stop", tr("UI_END_OF_TAPE"), 22, UIStyle.BONE, 500)
		elif owner_es.is_fast_forward():
			if fmod(t, 0.5) < 0.35:
				TapeFx.draw_osd_glyph(self, Vector2(48, 50), "ff", "×8", 22, UIStyle.AMBER, 300)
		else:
			TapeFx.draw_osd_glyph(self, Vector2(48, 50), "play", tr("UI_PLAY"), 22, UIStyle.PHOSPHOR, 300)
		var w := f.get_string_size("SP", HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
		TapeFx.draw_osd(self, Vector2(size.x - 48 - w, 50), "SP", 22, UIStyle.BONE)
		var tc := UIStyle.timecode(Game.total_time + t, true)
		TapeFx.draw_osd(self, Vector2(48, size.y - 44), tc, 16, UIStyle.BONE_DIM)
		if not owner_es.is_final() and t > 2.0:
			var hint := tr("UI_HOLD_FF")
			var fs := TapeFx.fit_size(f, hint, 272.0, 13, 9)
			var hw := f.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			TapeFx.draw_osd(self, Vector2(size.x - 48 - hw, size.y - 44), hint, fs, Color(UIStyle.BONE_DIM, 0.85))
