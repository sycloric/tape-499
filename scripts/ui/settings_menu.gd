class_name SettingsMenu
extends OsdPanel
## Окно настроек в стиле «NIGHT SHIFT OSD»: панель камеры с шапкой
## «CH-03 ▸ НАСТРОЙКИ», вкладки-главы A1…A4, нумерованные строки
## (подпись слева, контрол справа), ползунки-счётчики плёнки, переключатели
## ВКЛ|ВЫКЛ и клавиши-крышки. Используется и в главном меню, и в паузе.
## API прежний: сигнал closed, open(), close(), _rebuild() и мета "on_rebuilt".

signal closed

const VERSION := "0.3"
## Размер окна: влезает в кадр 960×720 и не залезает на надписи VHS.
const PANEL_W := 840.0
const PANEL_TOP := -282.0
const PANEL_BOTTOM := 254.0
const LABEL_W := 300.0
const CODE_W := 30.0
const ROW_H := 40.0
const LABEL_COL := Color(0.93, 0.89, 0.78, 0.78)

var _rows := {}         # ключ настройки -> контрол
var _value_labels := {} # ключ -> Label со значением ползунка
var _value_fmt := {}    # ключ -> Callable(float) -> String
var _shown := {}        # ключ -> показанное число (для «прокрутки» цифр)
var _rolls := {}        # ключ -> Tween прокрутки
var _updating := false
var _preset: OptionButton
var _res_option: OptionButton
var _screen_note: Label
var _device: Label
var _restart_note: Label
var _tabs: TabContainer
var _row_list: Array = []
var _row_n := 0
var _closing := false


func _init() -> void:
	super("CH-03", "MENU_SETTINGS")


func _ready() -> void:
	super._ready()
	UIStyle.ensure_strings()
	custom_minimum_size = Vector2(PANEL_W, PANEL_BOTTOM - PANEL_TOP)
	set_anchors_preset(Control.PRESET_CENTER)
	offset_left = -PANEL_W * 0.5
	offset_right = PANEL_W * 0.5
	offset_top = PANEL_TOP
	offset_bottom = PANEL_BOTTOM
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	var sb := get_theme_stylebox("panel") as StyleBoxFlat
	if sb:
		sb = sb.duplicate()
		sb.bg_color = Color(UIStyle.INK, 0.94)
		sb.content_margin_left = 22.0
		sb.content_margin_right = 22.0
		sb.content_margin_bottom = 14.0
		add_theme_stylebox_override("panel", sb)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	add_child(root)

	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tabs.tab_focus_mode = Control.FOCUS_ALL
	_tabs.add_theme_constant_override("side_margin", 0)
	# Тонкая линия под вкладками на всю ширину окна.
	var tb := StyleBoxFlat.new()
	tb.bg_color = Color(0, 0, 0, 0)
	tb.border_color = Color(UIStyle.BONE, 0.18)
	tb.border_width_bottom = 1
	_tabs.add_theme_stylebox_override("tabbar_background", tb)
	root.add_child(_tabs)
	_build_graphics(_tab("A1", "SET_TAB_GRAPHICS"))
	_build_audio(_tab("A2", "SET_TAB_AUDIO"))
	_build_controls(_tab("A3", "SET_TAB_CONTROLS"))
	_build_game(_tab("A4", "SET_TAB_GAME"))
	_tabs.tab_changed.connect(func(_i): UIStyle.sfx("tick"))

	# Нижняя полоса: подсказки клавиш слева, «Назад» справа.
	var line := ColorRect.new()
	line.color = Color(UIStyle.BONE, 0.12)
	line.custom_minimum_size.y = 1
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(line)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 18)
	root.add_child(bottom)
	bottom.add_child(_hint(["Q", "E"], "UI_MM_TABS"))
	bottom.add_child(_hint(["Esc"], "MENU_BACK"))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(sp)
	var back := OsdButton.new(tr("MENU_BACK"))
	back.quiet = true
	back.font_size = 24
	back.press_sound = "back"
	back.custom_minimum_size = Vector2(_button_width(back.text, 19, false) + 20.0, 38)
	back.pressed.connect(_close.bind(false))
	bottom.add_child(back)

	Settings.changed.connect(_refresh)
	get_viewport().gui_focus_changed.connect(_on_focus_changed)
	_refresh()
	Audio.wire_buttons(self)


func open() -> void:
	_closing = false
	_refresh()
	modulate.a = 0.0
	super.open()
	await get_tree().process_frame
	if is_inside_tree() and not _closing:
		_tabs.get_tab_bar().grab_focus()


func close() -> void:
	_close(true)


func _close(with_sound: bool) -> void:
	if _closing:
		return
	_closing = true
	if with_sound:
		UIStyle.sfx("back")
	var tw := UIStyle.crt_close(self)
	await tw.finished
	visible = false
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or _closing:
		return
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
		return
	# Q / E и плечевые кнопки геймпада листают вкладки.
	var dir := 0
	if event is InputEventKey and event.pressed and not event.echo:
		if (event as InputEventKey).physical_keycode == KEY_Q:
			dir = -1
		elif (event as InputEventKey).physical_keycode == KEY_E:
			dir = 1
	elif event is InputEventJoypadButton and event.pressed:
		if (event as InputEventJoypadButton).button_index == JOY_BUTTON_LEFT_SHOULDER:
			dir = -1
		elif (event as InputEventJoypadButton).button_index == JOY_BUTTON_RIGHT_SHOULDER:
			dir = 1
	if dir != 0:
		get_viewport().set_input_as_handled()
		var n := _tabs.get_tab_count()
		_tabs.current_tab = (_tabs.current_tab + dir + n) % n
		_tabs.get_tab_bar().grab_focus()


# ------------------------------------------------------------ построение

func _tab(code: String, key: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = code
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	_tabs.add_child(scroll)
	_tabs.set_tab_title(_tabs.get_tab_count() - 1, "%s  %s" % [code, tr(key).to_upper()])
	var m := MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.add_theme_constant_override("margin_right", 16)
	m.add_theme_constant_override("margin_top", 2)
	m.add_theme_constant_override("margin_bottom", 8)
	scroll.add_child(m)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 2)
	m.add_child(box)
	_row_n = 0
	return box


## Подпись группы строк: «КАЧЕСТВО ————————».
func _group(parent: Control, key: String) -> void:
	parent.add_child(_Caption.new(tr(key).to_upper()))


func _row(parent: Control, label_key: String, control: Control, fill := true) -> _Row:
	_row_n += 1
	var r := _Row.new()
	r.add_theme_constant_override("separation", 12)
	r.custom_minimum_size.y = ROW_H
	var code := UIStyle.osd_label(UIStyle.code(_row_n), 13, Color(UIStyle.BONE_DIM, 0.6), true)
	code.custom_minimum_size = Vector2(CODE_W, 0)
	code.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	code.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	code.size_flags_vertical = Control.SIZE_FILL
	r.add_child(code)
	var l := UIStyle.osd_label(_sentence(tr(label_key)), 16, LABEL_COL, false, LABEL_W)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.add_child(l)
	r.code_label = code
	r.name_label = l
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL if fill else Control.SIZE_SHRINK_BEGIN
	control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.add_child(control)
	parent.add_child(r)
	_row_list.append(r)
	return r


## Строка без номера под контролом (пояснение: видеокарта, перезапуск).
func _note(parent: Control, text: String, color := UIStyle.BONE_DIM) -> Label:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", int(CODE_W + LABEL_W + 24.0))
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := UIStyle.osd_label(text, 13, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.add_child(l)
	parent.add_child(m)
	return l


func _option(parent: Control, key: String, label_key: String, items: Array, values: Array = []) -> OptionButton:
	var o := _make_option(items)
	o.set_meta("values", values)
	o.item_selected.connect(func(idx: int):
		if _updating:
			return
		var v = values[idx] if not values.is_empty() else idx
		Settings.set_value(key, v)
	)
	_rows[key] = o
	_row(parent, label_key, o)
	return o


func _make_option(items: Array) -> OptionButton:
	var o := OptionButton.new()
	for it in items:
		o.add_item(tr(str(it)))
	o.custom_minimum_size.y = 34
	o.fit_to_longest_item = false
	o.clip_text = true
	o.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return o


func _check(parent: Control, key: String, label_key: String) -> CheckButton:
	var c := OsdToggle.new()
	c.toggled.connect(func(on: bool):
		if not _updating:
			Settings.set_value(key, on)
	)
	_rows[key] = c
	_row(parent, label_key, c, false)
	return c


func _slider(parent: Control, key: String, label_key: String, lo: float, hi: float, step: float, fmt: Callable) -> HSlider:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	var s := TapeSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.segments = 20
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var v := UIStyle.osd_label("", 15, UIStyle.BONE, true)
	v.custom_minimum_size = Vector2(64, 0)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(s)
	h.add_child(v)
	s.value_changed.connect(func(val: float):
		if not _updating:
			Settings.set_value(key, val)
	)
	_rows[key] = s
	_value_labels[key] = v
	_value_fmt[key] = fmt
	_row(parent, label_key, h)
	return s


## Список разрешений под текущий кадр (4:3 или 16:9), индекс общий.
func _fill_resolutions() -> void:
	if _res_option == null:
		return
	var was := _updating
	_updating = true
	_res_option.clear()
	var wide := Settings.is_wide()
	var native := Settings.native_tier(wide)
	for i in Settings.resolution_list(wide).size():
		_res_option.add_item(Settings.resolution_label(i, wide))
	_res_option.select(clampi(int(Settings.get_value("resolution")), 0, _res_option.item_count - 1))
	if _screen_note:
		var scr := Settings.screen_size()
		var fit: Vector2i = Settings.resolution_list(wide)[native]
		_screen_note.text = tr("UI_SET_SCREEN_FMT") % ["%d × %d" % [scr.x, scr.y], "%d × %d" % [fit.x, fit.y]]
	_updating = was


func _pct(v: float) -> String:
	return "%03d%%" % roundi(v * 100.0)


func _build_graphics(p: VBoxContainer) -> void:
	_group(p, "UI_MM_GRP_QUALITY")
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	var names := []
	for k in Settings.QUALITY_KEYS:
		names.append(k)
	names.append("UI_MM_CUSTOM")
	_preset = _make_option(names)
	_preset.set_item_disabled(4, true)
	_preset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preset.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_preset.item_selected.connect(func(i: int):
		if not _updating and i < 4:
			Settings.apply_preset(i)
	)
	h.add_child(_preset)
	var auto := OsdButton.new(tr("SET_AUTODETECT"))
	auto.font_size = 16
	auto.press_sound = "confirm"
	auto.custom_minimum_size = Vector2(_button_width(auto.text, 16, false), 34)
	auto.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	auto.pressed.connect(func(): Settings.apply_preset(Settings.detect_quality()))
	h.add_child(auto)
	_row(p, "SET_QUALITY", h)
	_device = _note(p, tr("SET_DEVICE_FMT") % Settings.gpu_name())

	_group(p, "UI_MM_GRP_RENDER")
	var ren := _option(p, "renderer", "SET_RENDERER", ["RENDERER_MODERN", "RENDERER_COMPAT"], ["forward_plus", "gl_compatibility"])
	_restart_note = _note(p, tr("SET_RESTART_NOTE"), UIStyle.AMBER)
	_restart_note.get_parent().visible = false
	ren.item_selected.connect(func(_i): _restart_note.get_parent().visible = true)
	# Кадр 4:3 (плёнка) или 16:9 (широкий монитор) и разрешение под этот кадр.
	var frame := _option(p, "frame", "UI_SET_FRAME", ["UI_FRAME_43", "UI_FRAME_169"], Settings.FRAMES)
	frame.item_selected.connect(func(_i): _fill_resolutions())
	var res_h := HBoxContainer.new()
	res_h.add_theme_constant_override("separation", 10)
	_res_option = _make_option([])
	_res_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_res_option.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_res_option.item_selected.connect(func(idx: int):
		if not _updating:
			Settings.set_value("resolution", idx)
	)
	res_h.add_child(_res_option)
	var fit := OsdButton.new(tr("UI_SET_FIT"))
	fit.font_size = 16
	fit.press_sound = "confirm"
	fit.custom_minimum_size = Vector2(_button_width(fit.text, 16, false), 34)
	fit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fit.pressed.connect(func(): Settings.fit_to_screen())
	res_h.add_child(fit)
	_row(p, "UI_SET_RES", res_h)
	_screen_note = _note(p, "")
	_fill_resolutions()
	_slider(p, "render_scale", "SET_RENDER_SCALE", 0.5, 1.0, 0.05, _pct)
	_option(p, "upscaler", "SET_UPSCALER", ["UP_BILINEAR", "UP_FSR1", "UP_FSR2"])
	_option(p, "aa", "SET_AA", ["AA_OFF", "AA_FXAA", "AA_TAA", "AA_MSAA2", "AA_MSAA4"])
	_check(p, "shadows", "SET_SHADOWS")
	_check(p, "fog", "SET_FOG")
	_check(p, "ssao", "SET_SSAO")
	_check(p, "ssil", "SET_SSIL")
	_option(p, "light_density", "SET_LIGHT_DENSITY", ["50%", "75%", "100%"], [0.5, 0.75, 1.0])

	_group(p, "UI_MM_GRP_SCREEN")
	_check(p, "fullscreen", "SET_FULLSCREEN")
	_check(p, "vsync", "SET_VSYNC")
	var fps_items := []
	for f in Settings.FPS_LIMITS:
		fps_items.append(tr("FPS_UNLIMITED") if f == 0 else str(f))
	_option(p, "fps_limit", "SET_FPS_LIMIT", fps_items, Settings.FPS_LIMITS)
	_check(p, "show_fps", "SET_SHOW_FPS")

	_group(p, "UI_MM_GRP_TAPE")
	_check(p, "vhs", "SET_VHS")
	_slider(p, "vhs_strength", "SET_VHS_STRENGTH", 0.2, 1.0, 0.05, _pct)
	_slider(p, "brightness", "SET_BRIGHTNESS", 0.6, 1.4, 0.05, _pct)


func _build_audio(p: VBoxContainer) -> void:
	_group(p, "UI_MM_GRP_MIX")
	_slider(p, "master", "SET_MASTER", 0.0, 1.0, 0.05, _pct)
	_slider(p, "music", "SET_MUSIC", 0.0, 1.0, 0.05, _pct)
	_slider(p, "ambience", "SET_AMBIENCE", 0.0, 1.0, 0.05, _pct)
	_slider(p, "sfx", "SET_SFX", 0.0, 1.0, 0.05, _pct)
	_slider(p, "ui", "SET_UI", 0.0, 1.0, 0.05, _pct)


func _build_controls(p: VBoxContainer) -> void:
	_group(p, "UI_MM_GRP_MOUSE")
	_slider(p, "sensitivity", "SET_SENSITIVITY", 0.2, 3.0, 0.05, func(v: float) -> String: return "%.2f×" % v)
	_check(p, "invert_y", "SET_INVERT_Y")
	_slider(p, "fov", "SET_FOV", 60.0, 100.0, 1.0, func(v: float) -> String: return "%03d°" % roundi(v))
	_check(p, "head_bob", "SET_HEAD_BOB")
	_group(p, "UI_MM_GRP_KEYS")
	var keys := [["CTRL_MOVE", "W A S D"], ["CTRL_RUN", "Shift"], ["CTRL_CROUCH", "Ctrl / C"],
		["CTRL_USE", "E / UI_MM_KEY_LMB"], ["CTRL_FLASHLIGHT", "F"], ["CTRL_VHS", "V"],
		["CTRL_FULLSCREEN", "F11"], ["CTRL_PAUSE", "Esc"]]
	for k in keys:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 5)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var alts: PackedStringArray = str(k[1]).split(" / ")
		for i in alts.size():
			if i > 0:
				var slash := UIStyle.osd_label("/", 14, Color(UIStyle.BONE_DIM, 0.7))
				slash.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				h.add_child(slash)
			for cap in alts[i].split(" "):
				var kc := KeyCap.new(cap, 13)
				kc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				h.add_child(kc)
		_row(p, str(k[0]), h, false)


func _build_game(p: VBoxContainer) -> void:
	_group(p, "UI_MM_GRP_LANG")
	var o := _make_option(Settings.LANGUAGE_NAMES)
	o.item_selected.connect(func(i: int):
		if _updating:
			return
		Settings.set_value("language", Settings.LANGUAGES[i])
		_rebuild()
	)
	_rows["language"] = o
	_row(p, "MENU_LANGUAGE", o)
	# щадящий режим: меньше вспышек и мерцания
	_group(p, "SET_GRP_ACCESS")
	_check(p, "reduce_flashing", "SET_REDUCE_FLASHING")
	_note(p, tr("SET_REDUCE_FLASHING_HINT"))
	# Админ-панель: строка только у копий с допуском (отладка, --admin, admin.key).
	if AdminAccess.granted():
		_group(p, "ADM_SET_GROUP")
		_check(p, AdminAccess.SETTING, "ADM_SET_TOGGLE")
		_note(p, tr("ADM_SET_HINT"), Color(UIStyle.SIGNAL_RED, 0.85))
	# Сведения о плёнке (только чтение).
	_group(p, "UI_MM_GRP_RECORD")
	var cp := "—"
	if Game.has_save():
		cp = tr("UI_MM_DOOR_FMT") % int(Game.checkpoint.get("room", 0))
	_info(p, "UI_MM_CHECKPOINT", cp)
	_info(p, "UI_MM_BEST", tr("UI_MM_DOOR_FMT") % int(Game.best_room))
	_info(p, "UI_DEATHS", "%03d" % int(Game.deaths))
	_info(p, "UI_MM_BUILD", "%s · %s" % [VERSION, tr("UI_BETA").to_upper()])


func _info(p: Control, label_key: String, value: String) -> void:
	var v := UIStyle.osd_label(value, 15, UIStyle.BONE, true)
	_row(p, label_key, v)


## «ПОТЕРЯНО ПЛЁНОК» -> «Потеряно плёнок»: подписи строк в одном регистре.
func _sentence(t: String) -> String:
	if t.length() > 1 and t == t.to_upper() and t != t.to_lower():
		return t.substr(0, 1) + t.substr(1).to_lower()
	return t


## Подсказка «[Q][E] ВКЛАДКИ».
func _hint(keys: Array, text_key: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in keys:
		var kc := KeyCap.new(str(k), 13)
		kc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(kc)
	var l := UIStyle.osd_label(" " + tr(text_key).to_upper(), 13, UIStyle.BONE_DIM, true)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	return h


## Ширина кнопки OsdButton, чтобы её подпись влезала без сжатия шрифта.
func _button_width(text: String, fs: int, numbered: bool) -> float:
	var f := UIStyle.heading(560, 3)
	var w := f.get_string_size(text.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	return w + 14.0 * 2.0 + 18.0 + (40.0 if numbered else 0.0) + 6.0


## После смены языка пересобираем окно, чтобы все подписи обновились.
func _rebuild() -> void:
	var parent := get_parent()
	var tab := _tabs.current_tab
	var fresh: SettingsMenu = load("res://scripts/ui/settings_menu.gd").new()
	for c in closed.get_connections():
		fresh.closed.connect(c["callable"])
	if has_meta("on_rebuilt"):
		fresh.set_meta("on_rebuilt", get_meta("on_rebuilt"))
	parent.add_child(fresh)
	parent.move_child(fresh, get_index())
	fresh._tabs.current_tab = tab
	fresh.call_deferred("_focus_after_rebuild")
	if has_meta("on_rebuilt"):
		(get_meta("on_rebuilt") as Callable).call(fresh)
	queue_free()


func _focus_after_rebuild() -> void:
	if _tabs.current_tab == 3 and _rows.has("language"):
		(_rows["language"] as Control).grab_focus()
	else:
		_tabs.get_tab_bar().grab_focus()


# ------------------------------------------------------------ состояние

func _refresh() -> void:
	if not is_inside_tree():
		return
	_updating = true
	var q := int(Settings.get_value("quality"))
	_preset.select(q if q >= 0 else 4)
	if _res_option:
		if _res_option.get_item_text(0).begins_with("640") == Settings.is_wide():
			_fill_resolutions()
		_res_option.select(clampi(int(Settings.get_value("resolution")), 0, _res_option.item_count - 1))
	for key in _rows:
		var c: Control = _rows[key]
		var v = Settings.get_value(key)
		if c is OptionButton:
			var o := c as OptionButton
			if key == "language":
				o.select(maxi(Settings.LANGUAGES.find(str(v)), 0))
				continue
			var vals: Array = o.get_meta("values")
			var idx: int = int(v) if vals.is_empty() else vals.find(v)
			if idx < 0 and not vals.is_empty():
				for i in vals.size():
					if typeof(vals[i]) == TYPE_FLOAT and is_equal_approx(float(vals[i]), float(v)):
						idx = i
			o.select(maxi(idx, 0))
		elif c is CheckButton:
			(c as CheckButton).set_pressed_no_signal(bool(v))
		elif c is HSlider:
			(c as HSlider).set_value_no_signal(float(v))
			_show_value(key, float(v))
	var compat := Settings.is_compatibility()
	for k in ["ssao", "ssil", "fog", "upscaler"]:
		if _rows.has(k):
			_rows[k].disabled = compat
	_updating = false


## Значение ползунка: цифры «докручиваются» до нового числа.
func _show_value(key: String, v: float) -> void:
	var lbl: Label = _value_labels[key]
	var fmt: Callable = _value_fmt[key]
	var from: float = _shown.get(key, v)
	_shown[key] = v
	if _rolls.has(key) and (_rolls[key] as Tween).is_valid():
		(_rolls[key] as Tween).kill()
	if is_equal_approx(from, v) or not visible:
		lbl.text = fmt.call(v)
		return
	var tw := lbl.create_tween()
	tw.tween_method(func(x: float): lbl.text = fmt.call(x), from, v, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_rolls[key] = tw


## Подсветка строки, в которой сейчас фокус.
func _on_focus_changed(c: Control) -> void:
	var row: _Row = null
	var n: Node = c
	while n != null and n != self:
		if n is _Row:
			row = n
			break
		n = n.get_parent()
	for r in _row_list:
		if is_instance_valid(r):
			(r as _Row).focused = r == row


# ------------------------------------------------------------ строки

## Строка настройки: номер, подпись, контрол. Активная — янтарная засечка слева.
class _Row extends HBoxContainer:
	var code_label: Label
	var name_label: Label
	var focused := false
	var _hover := false
	var _k := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_PASS
		mouse_entered.connect(func(): _hover = true)
		mouse_exited.connect(func(): _hover = false)

	func _process(delta: float) -> void:
		var target := 1.0 if focused else (0.45 if _hover else 0.0)
		if is_equal_approx(_k, target):
			return
		_k = move_toward(_k, target, delta * 9.0)
		if name_label:
			name_label.add_theme_color_override("font_color", LABEL_COL.lerp(UIStyle.BONE, _k))
		if code_label:
			code_label.add_theme_color_override("font_color", Color(UIStyle.BONE_DIM, 0.6).lerp(UIStyle.AMBER, _k))
		queue_redraw()

	func _draw() -> void:
		if _k <= 0.01:
			return
		var e := ease(_k, -2.0)
		draw_rect(Rect2(0, 2, size.x * e, size.y - 4), Color(UIStyle.BONE, 0.05 * e))
		draw_rect(Rect2(0, 6, 3, size.y - 12), Color(UIStyle.AMBER, e))


## Подпись группы: моно-капс и тонкая линия до правого края.
class _Caption extends Control:
	var text := ""

	func _init(t: String) -> void:
		text = t
		custom_minimum_size.y = 34
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var f := UIStyle.mono(true)
		var fs := 13
		var y := size.y - 9.0
		var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_rect(Rect2(0, y - 4, 6, 1), Color(UIStyle.BONE, 0.35))
		draw_string(f, Vector2(12, y), text, HORIZONTAL_ALIGNMENT_LEFT, size.x - 24, fs, Color(UIStyle.BONE_DIM, 0.9))
		var x0 := minf(12.0 + w + 10.0, size.x)
		draw_rect(Rect2(x0, y - 4, maxf(size.x - x0, 0.0), 1), Color(UIStyle.BONE, 0.12))
