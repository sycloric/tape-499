class_name PauseMenu
extends CanvasLayer
## Пауза по Esc в стиле «NIGHT SHIFT OSD»: кадр темнеет и покрывается
## строками развёртки, слева большая карточка «▌▌ ПАУЗА» как у остановленной
## плёнки (таймкод, номер двери, зона, счётчик плёнки) и нумерованное меню.
## API: pause(), resume(), is_open().

const ROW_H := 44.0
const ROW_GAP := 4.0
const LIST_POS := Vector2(96, 338)
const LIST_W := 420.0

var _root: Control
var _dim: ColorRect
var _scan: _ScanOverlay
var _card: _PauseCard
var _list: Control
var _spine: _Spine
var _hint: HBoxContainer
var _hint_label: Label
var _buttons: Array[OsdButton] = []
var _settings: SettingsMenu
var _open := false
var _fade: Tween


func _ready() -> void:
	layer = 62  # выше VHS-слоя (60): текст паузы и настроек чёткий
	process_mode = Node.PROCESS_MODE_ALWAYS
	UIStyle.ensure_strings()
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.visible = false
	add_child(_root)
	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 0.74)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_dim)
	_scan = _ScanOverlay.new()
	_scan.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_scan)

	_card = _PauseCard.new()
	_card.position = Vector2(80, 112)
	_card.size = Vector2(480, 176)
	_root.add_child(_card)

	_spine = _Spine.new()
	_spine.position = Vector2(LIST_POS.x - 26, LIST_POS.y - 26)
	_root.add_child(_spine)
	_list = Control.new()
	_list.position = LIST_POS
	_list.size = Vector2(LIST_W, 4 * (ROW_H + ROW_GAP))
	_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_list)
	_add_button("MENU_RESUME", resume, "back")
	_add_button("MENU_SETTINGS", _open_settings, "click")
	# Начать забег заново прямо отсюда (в онлайне — только лидер комнаты).
	_add_button("MENU_RESTART", _on_restart, "confirm")
	_restart_btn = _buttons[-1]
	_add_button("MENU_MAIN_MENU", func():
		Net.leave("", false)
		Game.change_scene(Game.MENU), "confirm")
	_layout_list()

	# Подсказка внизу: [Esc] ПРОДОЛЖИТЬ.
	_hint = HBoxContainer.new()
	_hint.position = Vector2(96, LIST_POS.y + 4 * (ROW_H + ROW_GAP) + 26)
	_hint.add_theme_constant_override("separation", 4)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_hint)
	var kc := KeyCap.new("Esc", 13)
	kc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hint.add_child(kc)
	_hint_label = UIStyle.osd_label("", 13, UIStyle.BONE_DIM, true)
	_hint_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hint.add_child(_hint_label)
	Audio.wire_buttons(_root)


var _restart_btn: OsdButton


## Перезапуск забега: первое нажатие спрашивает, второе (за 3 с) начинает
## с двери 000. В онлайне перезапускает лидер, вся комната остаётся вместе.
func _on_restart() -> void:
	var b := _restart_btn
	if not b.has_meta("armed"):
		b.set_meta("armed", true)
		b.text = tr("MENU_RESTART_CONFIRM")
		get_tree().create_timer(3.0, true, false, true).timeout.connect(func():
			if is_instance_valid(b) and b.has_meta("armed"):
				b.remove_meta("armed")
				b.text = tr("MENU_RESTART"))
		return
	b.remove_meta("armed")
	b.text = tr("MENU_RESTART")
	resume()
	if Net.active:
		Net.restart_run()
	else:
		Game.respawn()


func _add_button(key: String, cb: Callable, sound: String) -> void:
	var b := OsdButton.new(tr(key))
	b.set_meta("key", key)
	b.font_size = 26
	b.press_sound = sound
	b.pressed.connect(func():
		if _open:
			cb.call())
	b.focus_entered.connect(func(): _spine.target_y = b.position.y + ROW_H * 0.5 + 26.0)
	_list.add_child(b)
	_buttons.append(b)


func _layout_list() -> void:
	var marks: Array[float] = []
	var n := _buttons.size()
	for i in n:
		var b := _buttons[i]
		b.index = i + 1
		b.position = Vector2(0, i * (ROW_H + ROW_GAP))
		b.size = Vector2(LIST_W, ROW_H)
		marks.append(b.position.y + ROW_H * 0.5 + 26.0)
		var prev := _buttons[(i - 1 + n) % n]
		var next := _buttons[(i + 1) % n]
		b.focus_neighbor_top = b.get_path_to(prev)
		b.focus_neighbor_bottom = b.get_path_to(next)
		b.focus_previous = b.get_path_to(prev)
		b.focus_next = b.get_path_to(next)
		b.focus_neighbor_left = b.get_path_to(b)
		b.focus_neighbor_right = b.get_path_to(b)
	_spine.size = Vector2(20, n * (ROW_H + ROW_GAP) - ROW_GAP + 52)
	_spine.marks = marks


func _retranslate() -> void:
	for b in _buttons:
		b.text = tr(str(b.get_meta("key")))
	_hint_label.text = " " + tr("MENU_RESUME").to_upper()
	_card.refresh()


func is_open() -> bool:
	return _open


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		if _settings and is_instance_valid(_settings) and _settings.visible:
			return
		if _open:
			UIStyle.sfx("back")
			resume()
		else:
			pause()


func pause() -> void:
	if _open:
		return
	_open = true
	if _restart_btn:
		_restart_btn.disabled = Net.active and not Net.is_leader()
	# В онлайне мир не останавливается: напарники и монстры продолжают.
	get_tree().paused = not Net.active
	if _fade and _fade.is_valid():
		_fade.kill()
	_retranslate()
	_root.visible = true
	_root.modulate.a = 1.0
	_list.visible = true
	_card.visible = true
	_hint.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Audio.muffle(true)
	Audio.ui("back", -6.0)
	# Кадр темнеет, карточка «останавливает плёнку», строки въезжают.
	_dim.modulate.a = 0.0
	_scan.modulate.a = 0.0
	var tw := _root.create_tween().set_parallel(true)
	tw.tween_property(_dim, "modulate:a", 1.0, 0.18)
	tw.tween_property(_scan, "modulate:a", 1.0, 0.25)
	_card.play_in()
	_spine.grow = 0.0
	_spine.create_tween().tween_property(_spine, "grow", 1.0, 0.45).set_delay(0.08).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	_hint.modulate.a = 0.0
	_hint.create_tween().tween_property(_hint, "modulate:a", 1.0, 0.3).set_delay(0.35)
	_rows_in(0.1, 0.06, 0.3)
	_buttons[0].grab_focus()


func resume() -> void:
	if _settings and is_instance_valid(_settings):
		_settings.queue_free()
	_settings = null
	var was_open := _open
	_open = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Audio.muffle(false)
	var f := _root.get_viewport().gui_get_focus_owner() if _root.is_inside_tree() else null
	if f and _root.is_ancestor_of(f):
		f.release_focus()
	if not was_open or not _root.visible:
		_root.visible = false
		return
	# Короткое угасание вместо резкого исчезновения.
	if _fade and _fade.is_valid():
		_fade.kill()
	_fade = _root.create_tween()
	_fade.tween_property(_root, "modulate:a", 0.0, 0.12)
	_fade.tween_callback(func():
		if not _open:
			_root.visible = false
			_root.modulate.a = 1.0)


func _rows_in(delay: float, stagger: float, dur: float) -> void:
	for i in _buttons.size():
		var b := _buttons[i]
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


## Меню и карточка уезжают/гаснут (перед окном настроек) или возвращаются.
func _set_menu_shown(on: bool) -> void:
	var items: Array[Control] = [_card, _list, _spine, _hint]
	for c in items:
		var tw := c.create_tween().set_parallel(true)
		if on:
			c.visible = true
			tw.tween_property(c, "modulate:a", 1.0, 0.18)
		else:
			tw.tween_property(c, "modulate:a", 0.0, 0.14)
			tw.chain().tween_callback(func():
				if _settings and is_instance_valid(_settings):
					c.visible = false)
	if on:
		_rows_in(0.02, 0.04, 0.22)


func _open_settings() -> void:
	if _settings and is_instance_valid(_settings):
		return
	_set_menu_shown(false)
	_settings = SettingsMenu.new()
	_settings.closed.connect(_on_settings_closed)
	_settings.set_meta("on_rebuilt", func(fresh: SettingsMenu): _settings = fresh)
	_root.add_child(_settings)
	_settings.open()


func _on_settings_closed() -> void:
	if _settings and is_instance_valid(_settings):
		_settings.queue_free()
	_settings = null
	_retranslate()
	_set_menu_shown(true)
	_buttons[1].grab_focus()


# ------------------------------------------------------------ рисованные части

## Карточка «стоп-кадр»: ▌▌ + ПАУЗА, таймкод забега, дверь, зона и
## сегментный счётчик плёнки (сколько из 500 дверей пройдено).
class _PauseCard extends Control:
	var _t := 0.0
	var _jit := 0.0       ## «срыв строк» при открытии, 1 -> 0
	var _title := "PAUSED"
	var _info := ""
	var _door := 0
	var _counter := ""

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func refresh() -> void:
		_title = tr("PAUSE_TITLE").to_upper()
		_door = int(Game.room)
		var zone_i := clampi(Game.zone_of(_door), 0, Game.ZONES.size() - 1)
		var zone_name := tr(str(Game.ZONES[zone_i]["name"])).to_upper()
		_info = "%s   ·   %s  %s" % [UIStyle.timecode(Game.total_time, true), tr("ZONE_FMT") % (zone_i + 1), zone_name]
		_counter = tr("UI_MM_DOOR_FMT") % _door + " / %03d" % (Game.TOTAL_DOORS - 1)

	func play_in() -> void:
		refresh()
		_jit = 1.0
		modulate.a = 0.0
		pivot_offset = Vector2(0, size.y * 0.5)
		scale = Vector2(1.0, 0.04)
		var tw := create_tween().set_parallel(true)
		tw.tween_property(self, "modulate:a", 1.0, 0.08)
		tw.tween_property(self, "scale:y", 1.0, 0.2).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		tw.tween_property(self, "_jit", 0.0, 0.45).set_delay(0.05)

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var shake := Vector2(randf_range(-6.0, 6.0) * _jit, 0.0)
		var calm := TapeFx.calm()  # щадящий режим: без дрожи, расслоения и полосы срыва
		if calm:
			shake = Vector2.ZERO
		# Тонкая рамка-видоискатель вокруг карточки.
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(UIStyle.INK, 0.55))
		draw_rect(r, Color(UIStyle.BONE, 0.12), false, 1.0)
		UIStyle.draw_brackets(self, r.grow(4), 14.0, 2.0, Color(UIStyle.BONE, 0.75))
		UIStyle.draw_scanlines(self, r, 0.08, 3.0)

		# ▌▌ — две полосы, мигают как на остановленном видеомагнитофоне.
		var blink := 1.0 if fmod(_t, 1.0) < 0.62 else 0.3
		var bars := Color(UIStyle.BONE, blink)
		var bx := 26.0 + shake.x
		for i in 2:
			var br := Rect2(bx + i * 24.0, 28, 15, 58)
			draw_rect(Rect2(br.position + Vector2(-2, 0), br.size), Color(UIStyle.SPLIT_RED, 0.35 * blink))
			draw_rect(Rect2(br.position + Vector2(2, 0), br.size), Color(UIStyle.SPLIT_CYAN, 0.35 * blink))
			draw_rect(br, bars)

		# Крупное «ПАУЗА» с расслоением цвета.
		var hf := UIStyle.heading(650, 6)
		var tx := 96.0
		var avail := size.x - tx - 22.0
		var fs := 66
		var tw := hf.get_string_size(_title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if tw > avail:
			fs = maxi(int(fs * avail / tw), 20)
		var split := 1.5 + 5.0 * _jit if not calm else 0.0
		UIStyle.draw_split_text(self, hf, Vector2(tx, 84) + shake * 1.5, _title, fs, UIStyle.BONE, split, avail)

		# Строка с таймкодом и зоной.
		var mf := UIStyle.mono(true)
		var line_y := 120.0
		draw_rect(Rect2(22, line_y - 8, size.x - 44, 1), Color(UIStyle.BONE, 0.12))
		draw_string(mf, Vector2(26, line_y + 12), _info, HORIZONTAL_ALIGNMENT_LEFT, size.x - 52, 13, UIStyle.BONE_DIM)

		# Счётчик плёнки: сегменты = пройденная часть 500 дверей.
		var seg_r := Rect2(26, line_y + 26, size.x - 200, 8)
		var ratio := float(_door) / float(Game.TOTAL_DOORS - 1)
		UIStyle.draw_segments(self, seg_r, ratio, 40, 2.0, UIStyle.BONE_DIM, Color(UIStyle.MILDEW, 0.4))
		var cw := mf.get_string_size(_counter, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		draw_string(mf, Vector2(size.x - 26 - cw, line_y + 35), _counter, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UIStyle.BONE)

		# Полоса «срыва» при открытии.
		if _jit > 0.05 and not calm:
			var y := randf_range(10.0, size.y - 10.0)
			draw_rect(Rect2(0, y, size.x, randf_range(2.0, 6.0)), Color(UIStyle.BONE, 0.35 * _jit))


## Строки развёртки на весь кадр и медленно ползущая светлая полоса.
class _ScanOverlay extends Control:
	var _t := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		UIStyle.draw_scanlines(self, Rect2(Vector2.ZERO, size), 0.16, 3.0)
		var band_y := fmod(_t * 60.0, size.y + 160.0) - 80.0
		draw_rect(Rect2(0, band_y, size.x, 80), Color(UIStyle.BONE, 0.025))
		draw_rect(Rect2(0, band_y + 36, size.x, 3), Color(UIStyle.BONE, 0.03))


## «Корешок кассеты» у списка: янтарная линия, засечки, головка у выбранной строки.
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
		draw_rect(Rect2(x - 4, 0, 10, 2), Color(UIStyle.AMBER, 0.7 * grow))
		if grow > 0.98:
			draw_rect(Rect2(x - 4, size.y - 2, 10, 2), Color(UIStyle.AMBER, 0.7))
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
