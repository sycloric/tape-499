extends Node3D
## Главное меню «NIGHT SHIFT OSD»: на фоне живая пустая комната с лампами,
## камера медленно плывёт. Слева название, подпись и нумерованное меню как у
## видеомагнитофона (строки въезжают по очереди), рядом янтарный «корешок
## кассеты» с головкой у выбранной строки. Поверх — VHS-эффект.

const VERSION := "0.3"
const ROW_H := 46.0
const ROW_GAP := 4.0
const LIST_POS := Vector2(96, 330)
const LIST_W := 470.0

var _cam: Camera3D
var _ui: Control
var _top: Control
var _column: Control       ## левая колонка: название, меню, подвал
var _title_slot: Control
var _tagline: Label
var _header: Label
var _list: Control
var _spine: _Spine
var _buttons: Array[OsdButton] = []
var _continue: OsdButton
var _footer: Label
var _stamp: _Stamp
var _dim: ColorRect
var _settings: SettingsMenu
var _credits: OsdPanel
var _return_focus: Control
var _t := 0.0
var _gen: LevelGenerator


func _ready() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	UIStyle.ensure_strings()
	add_child(WorldEnv.make())
	_gen = LevelGenerator.new()
	_gen.menu_mode = true
	_gen.build(self, 7 + randi() % 50)
	var room := _gen.chambers[0]
	for l in room.lamps:
		if randf() < 0.15:
			l.broken = true
	_cam = Camera3D.new()
	_cam.fov = 64.0
	_cam.position = Vector3(room.x0 + 2.0, 1.55, room.z_front - 3.0)
	add_child(_cam)
	_cam.current = true

	_build_ui()
	add_child(VhsLayer.new())
	# Под треком меню фона нет: гул ламп и дрон заглушали музыку.
	Audio.stop_ambience("hum", 1.0)
	Audio.stop_ambience("drone", 1.0)
	Audio.stop_ambience("deep", 1.0)
	Audio.stop_ambience("zone", 1.0)
	Audio.set_reverb(0.55, 0.5)
	Audio.music("menu", 3.0)
	Settings.changed.connect(_retranslate)
	_retranslate()
	_play_intro()


# ------------------------------------------------------------ построение

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 40
	add_child(layer)
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_ui)
	# Окна настроек и авторов — на своём слое выше VHS (60), чтобы мелкий текст был чётким.
	var top := CanvasLayer.new()
	top.layer = 62
	add_child(top)
	_top = Control.new()
	_top.set_anchors_preset(Control.PRESET_FULL_RECT)
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(_top)

	# Тёмный градиент слева, чтобы текст читался на светлой комнате.
	var shade := TextureRect.new()
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	grad.colors = PackedColorArray([Color(0, 0, 0, 0.9), Color(0, 0, 0, 0.6), Color(0, 0, 0, 0.0)])
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_to = Vector2(1, 0)
	gt.width = 256
	gt.height = 4
	shade.texture = gt
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.anchor_bottom = 1.0
	shade.offset_right = 700.0
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(shade)

	# Затемнение всего кадра, когда открыто окно поверх меню.
	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 1)
	_dim.modulate.a = 0.0
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_dim)

	_column = Control.new()
	_column.set_anchors_preset(Control.PRESET_FULL_RECT)
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_column)

	# Название (рисует GameTitle; место под него 560×170).
	_title_slot = Control.new()
	_title_slot.position = Vector2(72, 76)
	_title_slot.size = Vector2(560, 170)
	_title_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_column.add_child(_title_slot)
	var logo := GameTitle.new()
	_title_slot.add_child(logo)
	logo.reveal(1.6)

	_tagline = UIStyle.osd_label("", 17, UIStyle.BONE_DIM, false, 540.0)
	_tagline.position = Vector2(84, 250)
	_column.add_child(_tagline)

	# Шапка списка: код главы как в меню видеомагнитофона.
	_header = UIStyle.osd_label("", 14, UIStyle.BONE_DIM, true)
	_header.position = Vector2(110, 298)
	_header.size = Vector2(LIST_W - 14, 20)
	_header.clip_text = true
	_header.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_column.add_child(_header)

	_spine = _Spine.new()
	_spine.position = Vector2(LIST_POS.x - 26, LIST_POS.y - 26)
	_column.add_child(_spine)

	_list = Control.new()
	_list.position = LIST_POS
	_list.size = Vector2(LIST_W, 6 * (ROW_H + ROW_GAP))
	_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_column.add_child(_list)
	_continue = _add_button("", Game.continue_game)
	_add_button("MENU_NEW_GAME", Game.new_game)
	_add_button("MENU_ONLINE", func(): Game.change_scene(Net.LOBBY_SCENE))
	_add_button("MENU_SETTINGS", _open_settings)
	_add_button("MENU_CREDITS", _open_credits)
	_add_button("MENU_QUIT", Game.quit)

	# Подвал: студия, версия и штамп «БЕТА-ТЕСТ».
	_footer = UIStyle.osd_label("", 15, UIStyle.BONE_DIM)
	_footer.position = Vector2(96, 604)
	_column.add_child(_footer)
	_stamp = _Stamp.new()
	_column.add_child(_stamp)

	_continue.visible = Game.has_save()
	_layout_list()
	Audio.wire_buttons(_ui)
	_first_button().grab_focus()


func _add_button(key: String, cb: Callable) -> OsdButton:
	var b := OsdButton.new(tr(key) if key != "" else "")
	b.set_meta("key", key)
	b.font_size = 26
	b.press_sound = "confirm" if cb == Game.new_game or cb == Game.continue_game else "click"
	b.pressed.connect(cb)
	b.focus_entered.connect(func(): _spine.target_y = b.position.y + ROW_H * 0.5 + 26.0)
	_list.add_child(b)
	_buttons.append(b)
	return b


## Раскладывает видимые строки, нумерует их и замыкает фокус по кругу.
func _layout_list() -> void:
	var shown: Array[OsdButton] = []
	for b in _buttons:
		if b.visible:
			shown.append(b)
	var marks: Array[float] = []
	for i in shown.size():
		var b := shown[i]
		b.index = i + 1
		b.position = Vector2(0, i * (ROW_H + ROW_GAP))
		b.size = Vector2(LIST_W, ROW_H)
		marks.append(b.position.y + ROW_H * 0.5 + 26.0)
		var prev := shown[(i - 1 + shown.size()) % shown.size()]
		var next := shown[(i + 1) % shown.size()]
		b.focus_neighbor_top = b.get_path_to(prev)
		b.focus_neighbor_bottom = b.get_path_to(next)
		b.focus_previous = b.get_path_to(prev)
		b.focus_next = b.get_path_to(next)
		b.focus_neighbor_left = b.get_path_to(b)
		b.focus_neighbor_right = b.get_path_to(b)
	var h := shown.size() * (ROW_H + ROW_GAP) - ROW_GAP
	_spine.size = Vector2(20, h + 52)
	_spine.marks = marks
	_footer.position.y = LIST_POS.y + h + 34.0
	_stamp.position = Vector2(_footer.position.x + _footer.get_minimum_size().x + 18.0, _footer.position.y - 5.0)


func _first_button() -> OsdButton:
	for b in _buttons:
		if b.visible:
			return b
	return _buttons[1]


func _retranslate() -> void:
	UIStyle.ensure_strings()
	_continue.text = tr("MENU_CONTINUE_FMT") % int(Game.checkpoint.get("room", 0))
	for b in _buttons:
		var key: String = b.get_meta("key")
		if key != "":
			b.text = tr(key)
	_tagline.text = "› " + tr("UI_TAGLINE")
	_header.text = "CH-01  ·  " + tr("UI_CH_MENU").to_upper()
	_footer.text = tr("UI_VERSION_FMT") % VERSION
	_stamp.text = tr("UI_BETA").to_upper()
	_stamp.queue_redraw()
	_layout_list.call_deferred()


# ------------------------------------------------------------ анимации

## Первое появление: название мигает, подпись печатается, строки въезжают.
func _play_intro() -> void:
	_title_slot.modulate.a = 0.0
	var tt := create_tween()
	tt.tween_interval(0.1)
	tt.tween_property(_title_slot, "modulate:a", 1.0, 0.06)
	tt.tween_property(_title_slot, "modulate:a", 0.2, 0.05)
	tt.tween_property(_title_slot, "modulate:a", 1.0, 0.25)
	_tagline.visible_ratio = 0.0
	var tg := create_tween()
	tg.tween_interval(0.45)
	tg.tween_property(_tagline, "visible_ratio", 1.0, 0.7)
	for c in [_header, _footer, _stamp]:
		(c as CanvasItem).modulate.a = 0.0
		var tf := create_tween()
		tf.tween_interval(0.9)
		tf.tween_property(c, "modulate:a", 1.0, 0.4)
	_spine.grow = 0.0
	var ts := create_tween()
	ts.tween_interval(0.3)
	ts.tween_property(_spine, "grow", 1.0, 0.6).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	_rows_in(0.4, 0.08, 0.34)


## Строки въезжают слева одна за другой с мерцанием и срывом цвета.
func _rows_in(delay: float, stagger: float, dur: float) -> void:
	var i := 0
	for b in _buttons:
		if not b.visible:
			continue
		var y := b.position.y
		b.position = Vector2(-44, y)
		b.modulate.a = 0.0
		var tw := b.create_tween()
		tw.tween_interval(delay + i * stagger)
		tw.tween_callback(func(): b.set("_split", 1.0))
		tw.tween_property(b, "position:x", 0.0, dur).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(b, "modulate:a", 1.0, 0.04)
		tw.parallel().tween_property(b, "modulate:a", 0.3, 0.04).set_delay(0.05)
		tw.parallel().tween_property(b, "modulate:a", 1.0, 0.08).set_delay(0.1)
		i += 1


## Строки уезжают влево, колонка гаснет (перед окном настроек/авторов).
func _hide_menu() -> void:
	var i := 0
	for b in _buttons:
		if not b.visible:
			continue
		var tw := b.create_tween().set_parallel(true)
		tw.tween_property(b, "position:x", -36.0, 0.16).set_delay(i * 0.03).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		tw.tween_property(b, "modulate:a", 0.0, 0.14).set_delay(i * 0.03)
		i += 1
	var tc := create_tween().set_parallel(true)
	tc.tween_property(_column, "modulate:a", 0.0, 0.22).set_delay(0.08)
	tc.tween_property(_column, "position:x", -30.0, 0.26).set_delay(0.08).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tc.tween_property(_dim, "modulate:a", 0.45, 0.3)
	tc.chain().tween_callback(func():
		if _overlay_open():
			_list.visible = false)


func _show_menu() -> void:
	_list.visible = true
	_continue.visible = Game.has_save()
	_retranslate()
	_layout_list()
	var tc := create_tween().set_parallel(true)
	tc.tween_property(_column, "modulate:a", 1.0, 0.18)
	tc.tween_property(_column, "position:x", 0.0, 0.24).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tc.tween_property(_dim, "modulate:a", 0.0, 0.3)
	_rows_in(0.05, 0.04, 0.22)
	var f: Control = _return_focus if _return_focus and _return_focus.visible else _first_button()
	f.grab_focus()
	_spine.target_y = f.position.y + ROW_H * 0.5 + 26.0


func _overlay_open() -> bool:
	return (_settings != null and is_instance_valid(_settings)) or (_credits != null and is_instance_valid(_credits))


func _process(delta: float) -> void:
	_t += delta
	var room := _gen.chambers[0]
	var w := room.x1 - room.x0
	var d := room.z_front - room.z_back
	# Медленный дрейф по комнате и плавный поворот головы.
	var p := Vector3(room.x0 + w * (0.5 + 0.32 * sin(_t * 0.045)), 1.55 + sin(_t * 0.6) * 0.025,
		room.z_front - d * (0.5 + 0.3 * sin(_t * 0.031 + 1.0)))
	_cam.position = _cam.position.lerp(p, 1.0 - exp(-0.8 * delta))
	_cam.rotation.y = sin(_t * 0.05) * 1.2 + PI * 0.15
	_cam.rotation.x = sin(_t * 0.13) * 0.04 - 0.03
	_cam.rotation.z = sin(_t * 0.21) * 0.012


# ------------------------------------------------------------ окна поверх меню

func _open_settings() -> void:
	if _overlay_open():
		return
	_return_focus = _buttons[3]
	_hide_menu()
	_settings = SettingsMenu.new()
	_settings.closed.connect(_close_overlay)
	_settings.set_meta("on_rebuilt", func(fresh: SettingsMenu): _settings = fresh)
	_top.add_child(_settings)
	_settings.open()


func _open_credits() -> void:
	if _overlay_open():
		return
	_return_focus = _buttons[4]
	_hide_menu()
	_credits = OsdPanel.new("CH-04", "MENU_CREDITS")
	_credits.set_anchors_preset(Control.PRESET_CENTER)
	_credits.offset_left = -310.0
	_credits.offset_right = 310.0
	_credits.offset_top = -262.0
	_credits.offset_bottom = 238.0
	_credits.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_credits.grow_vertical = Control.GROW_DIRECTION_BOTH
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_credits.add_child(v)
	var title := UIStyle.title_label(tr("CREDITS_TITLE"), 34)
	v.add_child(title)

	# Окно «прокрутки титров»: строки выезжают снизу и встают на место.
	var clip := Control.new()
	clip.clip_contents = true
	clip.size_flags_vertical = Control.SIZE_EXPAND_FILL
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(clip)
	var roll := VBoxContainer.new()
	roll.set_anchors_preset(Control.PRESET_TOP_WIDE)
	roll.add_theme_constant_override("separation", 12)
	roll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.add_child(roll)
	var entries: Array[Control] = []
	var n := 0
	for k in ["CREDITS_STUDIO", "CREDITS_ENGINE", "CREDITS_SOUNDS", "CREDITS_MUSIC", "CREDITS_FONTS", "CREDITS_THANKS"]:
		n += 1
		var e := _credit_entry(n, tr(k))
		roll.add_child(e)
		entries.append(e)
	var end := UIStyle.osd_label("—  " + tr("UI_MM_END").to_upper() + "  —", 13, Color(UIStyle.BONE_DIM, 0.6), true)
	var end_box := MarginContainer.new()
	end_box.add_theme_constant_override("margin_left", 38)
	end_box.add_theme_constant_override("margin_top", 6)
	end_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	end_box.add_child(end)
	roll.add_child(end_box)
	entries.append(end_box)

	var line := ColorRect.new()
	line.color = Color(UIStyle.BONE, 0.12)
	line.custom_minimum_size.y = 1
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(line)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 4)
	v.add_child(bottom)
	var kc := KeyCap.new("Esc", 13)
	kc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bottom.add_child(kc)
	var hl := UIStyle.osd_label(" " + tr("MENU_BACK").to_upper(), 13, UIStyle.BONE_DIM, true)
	hl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bottom.add_child(hl)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(sp)
	var back := OsdButton.new(tr("MENU_BACK"))
	back.quiet = true
	back.font_size = 24
	back.press_sound = "back"
	var bf := UIStyle.heading(560, 3)
	back.custom_minimum_size = Vector2(bf.get_string_size(back.text.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x + 80.0, 38)
	back.pressed.connect(_close_overlay)
	bottom.add_child(back)

	_top.add_child(_credits)
	_credits.modulate.a = 0.0
	_credits.open()
	Audio.music("credits", 2.0)
	back.grab_focus()
	# Прокрутка: весь столбец едет снизу вверх, строки проявляются по очереди.
	roll.position.y = 150.0
	var tr_roll := roll.create_tween()
	tr_roll.tween_interval(0.15)
	tr_roll.tween_property(roll, "position:y", 0.0, 1.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	for i in entries.size():
		var e := entries[i]
		e.modulate.a = 0.0
		var te := e.create_tween()
		te.tween_interval(0.2 + i * 0.18)
		te.tween_property(e, "modulate:a", 1.0, 0.35)


## Строка титров: номер, «роль» (до двоеточия) и имя.
func _credit_entry(n: int, text: String) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var code := UIStyle.osd_label(UIStyle.code(n), 13, UIStyle.BONE_DIM, true)
	code.custom_minimum_size.x = 24
	code.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	h.add_child(code)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	var role := ""
	var body := text
	var cut := text.find(": ")
	if cut > 0:
		role = text.left(cut)
		body = text.substr(cut + 2)
		body = body.left(1).to_upper() + body.substr(1)
	if role != "":
		v.add_child(UIStyle.osd_label(role.to_upper(), 13, UIStyle.BONE_DIM, true))
	var b := UIStyle.osd_label(body, 17, UIStyle.BONE)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(b)
	return h


func _close_overlay() -> void:
	if _settings and is_instance_valid(_settings):
		var s := _settings
		_settings = null
		if s.visible and not s._closing:
			s._closing = true
			UIStyle.crt_close(s).finished.connect(s.queue_free)
		else:
			s.queue_free()
	if _credits and is_instance_valid(_credits):
		var c := _credits
		_credits = null
		c.closed_anim_done.connect(c.queue_free)
		c.close()
		Audio.music("menu", 2.0)
	_show_menu()


func _unhandled_input(event: InputEvent) -> void:
	if not (event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel")):
		return
	if _credits and is_instance_valid(_credits):
		get_viewport().set_input_as_handled()
		UIStyle.sfx("back")
		_close_overlay()


# ------------------------------------------------------------ украшения

## «Корешок кассеты»: тонкая янтарная линия вдоль списка, засечки у строк
## и головка, которая плавно едет к выбранной строке.
class _Spine extends Control:
	var marks: Array[float] = []
	var target_y := -1.0
	var grow := 1.0
	var _y := -1.0
	var _t := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		_t += delta
		if target_y >= 0.0:
			_y = target_y if _y < 0.0 else lerpf(_y, target_y, 1.0 - exp(-16.0 * delta))
		queue_redraw()

	func _draw() -> void:
		var h := size.y * ease(grow, -2.0)
		var x := 6.0
		draw_rect(Rect2(x, 0, 2, h), Color(UIStyle.AMBER, 0.5))
		# Концы плёнки.
		draw_rect(Rect2(x - 4, 0, 10, 2), Color(UIStyle.AMBER, 0.7 * grow))
		if grow > 0.98:
			draw_rect(Rect2(x - 4, size.y - 2, 10, 2), Color(UIStyle.AMBER, 0.7))
		# Мелкие деления как на счётчике.
		var yy := 8.0
		while yy < h - 4.0:
			draw_rect(Rect2(x + 3, yy, 3, 1), Color(UIStyle.BONE, 0.14))
			yy += 8.0
		for m in marks:
			if m < h:
				draw_rect(Rect2(x + 3, m, 9, 1), Color(UIStyle.BONE_DIM, 0.6))
		if _y >= 0.0 and grow > 0.5:
			var blink := 0.75 + 0.25 * sin(_t * 6.0)
			draw_rect(Rect2(x - 4, _y - 11, 10, 22), Color(UIStyle.AMBER, blink))
			UIStyle.draw_scanlines(self, Rect2(x - 4, _y - 11, 10, 22), 0.25, 3.0)


## Штамп «БЕТА-ТЕСТ»: двойная рамка, слегка повёрнут, чуть «дышит».
class _Stamp extends Control:
	var text := "BETA TEST"
	var _t := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		_t += delta
		var tw := UIStyle.heading(600, 3).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		size = Vector2(tw + 20, 24)
		queue_redraw()

	func _draw() -> void:
		var f := UIStyle.heading(600, 3)
		var fs := 14
		var r := Rect2(Vector2.ZERO, size)
		var a := 0.72 + 0.06 * sin(_t * 2.3)
		draw_set_transform(Vector2(0, 2), -0.05)
		draw_rect(r, Color(UIStyle.BONE, a), false, 2.0)
		draw_rect(r.grow(-4), Color(UIStyle.BONE, a * 0.5), false, 1.0)
		draw_string(f, Vector2(10, 17), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UIStyle.BONE, a))
		draw_set_transform(Vector2.ZERO, 0.0)
