class_name AdminPanel
extends CanvasLayer
## Админ-панель (отладка): «CH-ADM › [ADMIN]». Открывается клавишей Insert
## (и действием "admin_panel", если оно есть в InputMap), закрывается Insert или Esc.
## Кто может её открыть — решает AdminAccess (ui_kit/admin/admin_access.gd).
##
## Команды берёт из AdminRegistry: вкладки ИГРОК / МИР / ПРЕДМЕТЫ / МОНСТРЫ /
## ГОЛОВОЛОМКИ / ЗАБЕГ, в каждой — строки команд:
##   button -> кнопка ПУСК (danger — красная, второе нажатие подтверждает);
##   toggle -> переключатель ВКЛ|ВЫКЛ (показывает get);
##   int    -> поле с − / + и ПУСК;  choice -> список и ПУСК.
## Поиск в шапке ищет по всем вкладкам. Внизу журнал действий и строка команд:
## «god», «door 120», «give coins 500», «help», «clear».
## В онлайне под шапкой строка КОМУ: себе, всем или одному игроку (клавиша T).
## В консоли то же самое: «god @all», «coins 100 @Ник», «heal @me».
##
## Пока панель открыта: курсор виден, игровой ввод съедается, игра идёт дальше
## (чтобы смотреть на вызванных монстров), если не включено «Пауза игры».
## Узел ставится в корень дерева через AdminAccess.install(get_tree()).

signal opened
signal closed

const TAB_KEYS := {
	"player": "ADM_TAB_PLAYER", "world": "ADM_TAB_WORLD", "items": "ADM_TAB_ITEMS",
	"monsters": "ADM_TAB_MONSTERS", "puzzles": "ADM_TAB_PUZZLES", "run": "ADM_TAB_RUN",
}
const PANEL_POS := Vector2(60, 70)
const PANEL_W := 840.0
const PANEL_H := 552.0
const HEADER_H := 34.0
const ROW_H := 30.0
const CODE_W := 28.0
const NAME_W := 236.0
const CTRL_W := 290.0
const RUN_W := 92.0
const LOG_LINES := 3
const LOG_KEEP := 60
const CONFIRM_TIME := 3.0
const NAME_COL := Color(0.93, 0.89, 0.78, 0.86)

## Ставить игру на паузу, пока панель открыта (переключатель в шапке; живёт до выхода из игры).
static var pause_while_open := false
## Свёрнутая панель (клавиша H): остаются шапка, журнал и строка команд внизу,
## а игру (вызванных монстров) видно целиком.
static var collapsed := false
static var _log: Array[Dictionary] = []
static var _history: PackedStringArray = []
static var _inst: AdminPanel

## false — открывать без проверки AdminAccess (стенд скриншотов).
var require_access := true

var _open := false
var _closing := false
var _built := false
var _built_lang := ""
var _built_count := -1
var _root: Control
var _panel: _Frame
var _tabbar: TabBar
var _tabs_row: HBoxContainer
var _list_box: Control
var _count: Label
var _search: LineEdit
var _pause_tg: OsdToggle
var _to_row: HBoxContainer
var _to_sig := ""
var _scroll: ScrollContainer
var _list: VBoxContainer
var _empty: Label
var _log_view: _LogView
var _cmd: LineEdit
var _rows: Array = []
var _tab := 0
var _prev_mouse := Input.MOUSE_MODE_VISIBLE
var _prev_paused := false
var _we_paused := false
var _last_scene: Node
var _refresh_t := 0.0
var _hist_i := -1
var _pending_id := ""
var _pending_t := 0.0
var _updating := false


# ------------------------------------------------------------------ API

## Установленная панель (или null).
static func instance() -> AdminPanel:
	return _inst if is_instance_valid(_inst) else null


## Строка в журнал панели. kind: "ok" (зелёная галочка), "err" (красная), "warn", "info".
## Командам можно звать это самим: AdminPanel.log_line("Монстров рядом нет", "warn").
static func log_line(text: String, kind := "ok") -> void:
	_log.append({"t": text, "k": kind, "time": Time.get_ticks_msec() / 1000.0})
	while _log.size() > LOG_KEEP:
		_log.pop_front()
	var p := instance()
	if p and p._log_view:
		p._log_view.bump()


static func clear_log() -> void:
	_log.clear()
	var p := instance()
	if p and p._log_view:
		p._log_view.queue_redraw()


func is_open() -> bool:
	return _open


func toggle() -> void:
	if _open:
		close()
	else:
		open()


func open() -> void:
	if _open:
		return
	if require_access and not AdminAccess.can_use():
		return
	_closing = false
	_open = true
	_ensure_built()
	_refresh_targets()
	_refresh_values(true)
	visible = true
	_root.visible = true
	# Последним в корне — первым получаем необработанный ввод и глушим игру.
	var par := get_parent()
	if par:
		par.move_child.call_deferred(self, -1)
	add_to_group("ui_modal")
	_prev_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_apply_pause()
	_apply_collapsed()
	_panel.open()
	opened.emit()
	await get_tree().process_frame
	if _open and not _closing:
		if not collapsed:
			_focus_first()


func close() -> void:
	_close(true)


## Закрыть, не трогая мышь (смерть, катсцена, смена сцены): call_group("ui_modal", "dismiss").
func dismiss() -> void:
	_close(false)


## Выполнить строку как в консоли панели («door 120»). true — команда найдена.
func run_text(line: String) -> bool:
	return _console(line)


# ------------------------------------------------------------------ жизнь узла

func _init() -> void:
	layer = 63
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false


func _enter_tree() -> void:
	if _inst == null or not is_instance_valid(_inst):
		_inst = self


func _exit_tree() -> void:
	if _inst == self:
		_inst = null


func _ready() -> void:
	UIStyle.ensure_strings()
	_last_scene = get_tree().current_scene
	var st := get_node_or_null("/root/Settings")
	if st and st.has_signal("changed"):
		st.connect("changed", _on_settings_changed)


func _on_settings_changed() -> void:
	if _built and TranslationServer.get_locale() != _built_lang:
		if _open:
			_rebuild()
		else:
			_built = false
	if _open and require_access and not AdminAccess.can_use():
		close()


func _process(delta: float) -> void:
	var sc := get_tree().current_scene
	if sc != _last_scene:
		_last_scene = sc
		if _open:
			dismiss()
		return
	if not _open:
		return
	if _pending_t > 0.0:
		_pending_t -= delta
		if _pending_t <= 0.0:
			_pending_id = ""
	_refresh_t -= delta
	if _refresh_t <= 0.0:
		_refresh_t = 0.4
		_refresh_targets()
		_refresh_values(false)


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.is_echo():
		if _open and InputMap.has_action("admin_panel") and event.is_action_pressed("admin_panel"):
			get_viewport().set_input_as_handled()
			close()
		return
	var k := event as InputEventKey
	var is_toggle := k.physical_keycode == KEY_INSERT or k.keycode == KEY_INSERT \
		or (InputMap.has_action("admin_panel") and event.is_action_pressed("admin_panel"))
	if is_toggle:
		if _open:
			get_viewport().set_input_as_handled()
			close()
		elif not require_access or AdminAccess.can_use():
			get_viewport().set_input_as_handled()
			open()
		return
	if not _open or _closing:
		return
	if k.physical_keycode == KEY_ESCAPE or event.is_action_pressed("ui_cancel") \
			or (InputMap.has_action("pause") and event.is_action_pressed("pause")):
		get_viewport().set_input_as_handled()
		# Esc в поиске с текстом сначала очищает поиск.
		if _focus_is(_search) and _search.text != "":
			_search.text = ""
			_on_search("")
			return
		close()
		return
	if k.ctrl_pressed and k.physical_keycode == KEY_F:
		get_viewport().set_input_as_handled()
		_search.grab_focus()
		_search.select_all()
		return
	if k.ctrl_pressed and k.physical_keycode == KEY_TAB:
		get_viewport().set_input_as_handled()
		_step_tab(-1 if k.shift_pressed else 1)
		return
	if k.physical_keycode == KEY_PAGEUP or k.physical_keycode == KEY_PAGEDOWN:
		get_viewport().set_input_as_handled()
		_step_tab(-1 if k.physical_keycode == KEY_PAGEUP else 1)
		return
	if k.physical_keycode == KEY_H and (k.ctrl_pressed or not _typing()):
		get_viewport().set_input_as_handled()
		set_collapsed(not collapsed)
		return
	if _typing():
		return
	match k.physical_keycode:
		KEY_Q:
			get_viewport().set_input_as_handled()
			_step_tab(-1)
			return
		KEY_E:
			get_viewport().set_input_as_handled()
			_step_tab(1)
			return
		KEY_T:
			if Net.active:
				get_viewport().set_input_as_handled()
				_step_target()
				return
		KEY_SLASH, KEY_QUOTELEFT:
			get_viewport().set_input_as_handled()
			_cmd.grab_focus()
			return
	# Горячие клавиши команд (поле hotkey).
	for c in AdminRegistry.all():
		var hk := int(c.get("hotkey", 0))
		if hk != 0 and (k.keycode == hk or k.physical_keycode == hk):
			get_viewport().set_input_as_handled()
			_run_hotkey(c)
			return


## Пока панель открыта, клавиши и кнопки мыши, которые не забрал интерфейс,
## до игры не доходят (фонарик, прыжок, хотбар…).
func _unhandled_input(event: InputEvent) -> void:
	if not _open:
		return
	if InputMap.has_action("toggle_fullscreen") and event.is_action_pressed("toggle_fullscreen"):
		return
	if event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton:
		get_viewport().set_input_as_handled()


func _close(restore_mouse: bool) -> void:
	if not _open or _closing:
		return
	_closing = true
	_pending_id = ""
	remove_from_group("ui_modal")
	if _we_paused:
		get_tree().paused = _prev_paused
		_we_paused = false
	_panel.close()
	await _panel.closed_anim_done
	_root.visible = false
	visible = false
	_open = false
	_closing = false
	if restore_mouse:
		Input.mouse_mode = _prev_mouse
	closed.emit()


func _apply_pause() -> void:
	if not _open:
		return
	if pause_while_open and not _we_paused:
		_prev_paused = get_tree().paused
		get_tree().paused = true
		_we_paused = true
	elif not pause_while_open and _we_paused:
		get_tree().paused = _prev_paused
		_we_paused = false


# ------------------------------------------------------------------ построение

func _ensure_built() -> void:
	var n := AdminRegistry.all().size()
	if not _built or n != _built_count or TranslationServer.get_locale() != _built_lang:
		_rebuild()


func _rebuild() -> void:
	var keep_search := _search.text if _search else ""
	if _root:
		_root.queue_free()
		_root = null
	_rows.clear()
	_built = true
	_built_lang = TranslationServer.get_locale()
	_built_count = AdminRegistry.all().size()
	_build()
	if keep_search != "":
		_search.text = keep_search
	_show_list()
	if _open:
		_panel.visible = true
		_apply_collapsed()


func _build() -> void:
	UIStyle.ensure_strings()
	_root = _Dim.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var frame := _frame_43(_root)

	_panel = _Frame.new()
	_panel.position = PANEL_POS
	_panel.size = Vector2(PANEL_W, PANEL_H)
	_panel.custom_minimum_size = Vector2(PANEL_W, PANEL_H)
	frame.add_child(_panel)
	var sb := UIStyle.panel_box(Color(UIStyle.INK, 0.93), 0.16, 16.0)
	sb.content_margin_top = 0.0
	sb.content_margin_bottom = 12.0
	_panel.add_theme_stylebox_override("panel", sb)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	_panel.add_child(vb)

	# --- шапка: метка ADMIN, поиск, пауза
	var head := HBoxContainer.new()
	head.custom_minimum_size.y = HEADER_H
	head.add_theme_constant_override("separation", 10)
	vb.add_child(head)
	var tag := _HeaderTag.new()
	tag.size_flags_vertical = Control.SIZE_FILL
	head.add_child(tag)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(sp)
	_search = _line_edit(tr("ADM_SEARCH"))
	_search.custom_minimum_size = Vector2(230, 26)
	_search.clear_button_enabled = true
	_search.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_search.text_changed.connect(_on_search)
	_search.text_submitted.connect(func(_t): _focus_first())
	head.add_child(_search)
	var pl := UIStyle.osd_label(tr("ADM_PAUSE").to_upper(), 12, UIStyle.BONE_DIM, true)
	pl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pl.clip_text = true
	pl.custom_minimum_size.x = 92
	head.add_child(pl)
	_pause_tg = OsdToggle.new()
	_pause_tg.custom_minimum_size = Vector2(112, 30)
	_pause_tg.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_pause_tg.button_pressed = pause_while_open
	_pause_tg.toggled.connect(func(on: bool):
		pause_while_open = on
		_apply_pause()
		log_line(tr("ADM_LOG_PAUSED") if on else tr("ADM_LOG_UNPAUSED"), "info"))
	head.add_child(_pause_tg)

	# --- онлайн: кому применять
	_to_row = HBoxContainer.new()
	_to_row.add_theme_constant_override("separation", 6)
	_to_row.custom_minimum_size.y = 24
	vb.add_child(_to_row)
	_to_sig = "-"

	# --- вкладки и счётчик
	var tabs_row := HBoxContainer.new()
	_tabs_row = tabs_row
	tabs_row.add_theme_constant_override("separation", 10)
	vb.add_child(tabs_row)
	_tabbar = TabBar.new()
	_tabbar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tabbar.focus_mode = Control.FOCUS_ALL
	_tabbar.clip_tabs = false
	_tabbar.add_theme_font_size_override("font_size", 13)
	for i in AdminRegistry.TABS.size():
		var t: String = AdminRegistry.TABS[i]
		_tabbar.add_tab("D%d %s" % [i + 1, tr(TAB_KEYS.get(t, t)).to_upper()])
	_tabbar.current_tab = clampi(_tab, 0, AdminRegistry.TABS.size() - 1)
	_tabbar.tab_changed.connect(_on_tab)
	tabs_row.add_child(_tabbar)
	_count = UIStyle.osd_label("", 12, Color(UIStyle.BONE_DIM, 0.8), true)
	_count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_count.custom_minimum_size.x = 64
	tabs_row.add_child(_count)

	# --- список команд
	var list_box := Control.new()
	list_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list_box.custom_minimum_size.y = ROW_H * 12
	vb.add_child(list_box)
	_list_box = list_box
	_scroll = ScrollContainer.new()
	_scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	list_box.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 0)
	_scroll.add_child(_list)
	_empty = UIStyle.osd_label("", 14, UIStyle.BONE_DIM, false)
	_empty.set_anchors_preset(Control.PRESET_FULL_RECT)
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list_box.add_child(_empty)

	# --- журнал и строка команд
	var line := ColorRect.new()
	line.color = Color(UIStyle.BONE, 0.12)
	line.custom_minimum_size.y = 1
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(line)
	_log_view = _LogView.new()
	_log_view.custom_minimum_size.y = 17.0 * LOG_LINES + 2.0
	vb.add_child(_log_view)
	var cmd_row := HBoxContainer.new()
	cmd_row.add_theme_constant_override("separation", 8)
	vb.add_child(cmd_row)
	var pr := UIStyle.osd_label("CMD ›", 13, UIStyle.AMBER, true)
	pr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cmd_row.add_child(pr)
	_cmd = _line_edit(tr("ADM_CMD_HINT"))
	_cmd.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cmd.custom_minimum_size.y = 26
	_cmd.text_submitted.connect(_on_cmd_submit)
	_cmd.gui_input.connect(_on_cmd_key)
	cmd_row.add_child(_cmd)
	cmd_row.add_child(_hint(["Ins"], "ADM_K_CLOSE"))
	cmd_row.add_child(_hint(["Q", "E"], "ADM_K_TABS"))
	cmd_row.add_child(_hint(["/"], "ADM_K_CMD"))
	cmd_row.add_child(_hint(["H"], "ADM_K_HIDE"))

	_refresh_targets()
	_panel.visible = false
	if _log.is_empty():
		log_line(tr("ADM_LOG_READY") % AdminRegistry.all().size(), "info")


## Строка КОМУ: себе, всем и каждый напарник. Вне онлайна скрыта.
func _refresh_targets() -> void:
	if not _built or _to_row == null:
		return
	var ids := []
	if Net.active:
		for id in Net.peers:
			if id != Net.my_id:
				ids.append(id)
		ids.sort()
	if AdminRegistry.target > 0 and not ids.has(AdminRegistry.target):
		AdminRegistry.target = AdminRegistry.TO_ME   # игрок вышел
	var sig := "%s %d" % [Net.active, AdminRegistry.target]
	for id in ids:
		sig += " %d:%s" % [id, Net.nick_of(id)]
	if sig == _to_sig:
		return
	_to_sig = sig
	_to_row.visible = Net.active
	_list_box.custom_minimum_size.y = ROW_H * 12 - (30.0 if Net.active else 0.0)
	for ch in _to_row.get_children():
		ch.queue_free()
	if Net.active:
		var cap := UIStyle.osd_label(tr("ADM_TO").to_upper() + " ›", 13, UIStyle.AMBER, true)
		cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_to_row.add_child(cap)
		_to_row.add_child(_Chip.new(self, AdminRegistry.TO_ME, tr("ADM_TO_ME"), Net.player_color(Net.my_id)))
		_to_row.add_child(_Chip.new(self, AdminRegistry.TO_ALL, tr("ADM_TO_ALL"), UIStyle.AMBER))
		for id in ids:
			_to_row.add_child(_Chip.new(self, id, Net.nick_of(id), Net.player_color(id)))
		_to_row.add_child(_hint(["T"], "ADM_K_TO"))
	if _tabbar and _list:
		var keep := _scroll.scroll_vertical
		_show_list()
		_scroll.set_deferred("scroll_vertical", keep)


func set_target(id: int) -> void:
	AdminRegistry.target = id
	UIStyle.sfx("tick")
	_refresh_targets()


func _step_target() -> void:
	var ids := []
	for id in Net.peers:
		if id != Net.my_id:
			ids.append(id)
	ids.sort()
	ids = [AdminRegistry.TO_ME, AdminRegistry.TO_ALL] + ids
	set_target(ids[(ids.find(AdminRegistry.target) + 1) % ids.size()])


## «@all», «@me», «@ник» (можно начало ника). null — нет такого игрока.
func _parse_target(t: String) -> Variant:
	var q := t.to_lower()
	if q in ["all", "все", "всем"]:
		return AdminRegistry.TO_ALL
	if q in ["me", "я", "себе"]:
		return AdminRegistry.TO_ME
	for id in Net.peers:
		if q != "" and Net.nick_of(id).to_lower().begins_with(q):
			return AdminRegistry.TO_ME if id == Net.my_id else id
	return null


## Свернуть / развернуть панель (H).
func set_collapsed(on: bool) -> void:
	collapsed = on
	UIStyle.sfx("toggle")
	_apply_collapsed()
	# Свёрнуто — фокус снимаем, чтобы H снова развернула (печатать: «/»).
	if _open and on:
		var f := get_viewport().gui_get_focus_owner()
		if f:
			f.release_focus()
	elif _open:
		_focus_first()


func _apply_collapsed() -> void:
	if not _built:
		return
	_tabs_row.visible = not collapsed
	_list_box.visible = not collapsed
	_panel.custom_minimum_size.y = 0.0 if collapsed else PANEL_H
	_panel.size = Vector2(PANEL_W, 0.0 if collapsed else PANEL_H)
	_panel.reset_size()
	var h := _panel.get_combined_minimum_size().y if collapsed else PANEL_H
	# Свёрнутая панель прижата к низу того же места, где была развёрнутая.
	_panel.position = Vector2(PANEL_POS.x, PANEL_POS.y + PANEL_H - h)
	(_root as _Dim).light = collapsed
	_root.queue_redraw()


## Кадр 960×720 по центру экрана (как у остальных экранов).
func _frame_43(parent: Control) -> Control:
	var st := get_node_or_null("/root/Settings")
	if st and st.has_method("frame_43"):
		return st.call("frame_43", parent)
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
	c.set_anchors_preset(Control.PRESET_CENTER)
	c.offset_left = -UIStyle.BASE.x * 0.5
	c.offset_right = UIStyle.BASE.x * 0.5
	c.offset_top = -UIStyle.BASE.y * 0.5
	c.offset_bottom = UIStyle.BASE.y * 0.5
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH
	c.grow_vertical = Control.GROW_DIRECTION_BOTH
	return c


func _line_edit(placeholder: String) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.add_theme_font_override("font", UIStyle.mono(false))
	e.add_theme_font_size_override("font_size", 13)
	e.add_theme_color_override("font_placeholder_color", Color(UIStyle.BONE_DIM, 0.55))
	e.context_menu_enabled = false
	e.caret_blink = true
	return e


## Подсказка «[Q][E] ВКЛАДКИ».
func _hint(keys: Array, text_key: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 3)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in keys:
		var kc := KeyCap.new(str(k), 12)
		kc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(kc)
	var l := UIStyle.osd_label(" " + tr(text_key).to_upper(), 11, UIStyle.BONE_DIM, true)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	return h


# ------------------------------------------------------------------ список

func _on_tab(i: int) -> void:
	if _updating:
		return
	_tab = i
	UIStyle.sfx("tick")
	if _search.text != "":
		_search.text = ""
	_show_list()


func _step_tab(dir: int) -> void:
	var n := AdminRegistry.TABS.size()
	_tabbar.current_tab = (_tabbar.current_tab + dir + n) % n
	_tabbar.grab_focus()


func _on_search(_t: String) -> void:
	_show_list()


## Команды, которые сейчас показывает список (вкладка или поиск).
func _visible_cmds() -> Array:
	var q := _search.text.strip_edges().to_lower()
	var out := []
	if q == "":
		for c in AdminRegistry.in_tab(AdminRegistry.TABS[_tabbar.current_tab]):
			out.append(c)
		return out
	for c in AdminRegistry.all():
		var hay := ("%s %s %s %s" % [c["id"], tr(str(c.get("name", ""))), tr(str(c.get("hint", ""))),
			str(c.get("name", ""))]).to_lower()
		var ok := true
		for w in q.split(" ", false):
			if not hay.contains(w):
				ok = false
				break
		if ok:
			out.append(c)
	return out


func _show_list() -> void:
	for r in _rows:
		if is_instance_valid(r):
			(r as Node).queue_free()
	_rows.clear()
	var searching := _search.text.strip_edges() != ""
	var cmds := _visible_cmds()
	var in_game := AdminRegistry.game() != null
	for i in cmds.size():
		var c: Dictionary = cmds[i]
		var code := UIStyle.code(i + 1)
		if searching:
			code = "D%d" % (maxi(AdminRegistry.TABS.find(c.get("tab", "")), 0) + 1)
		var row := _CmdRow.new(self, c, code, i % 2 == 1)
		_list.add_child(row)
		row.set_available(in_game or not bool(c.get("game_only", true)))
		_rows.append(row)
	_tabbar.modulate.a = 0.45 if searching else 1.0
	if AdminRegistry.all().is_empty():
		_empty.text = tr("ADM_NO_COMMANDS")
	elif cmds.is_empty():
		_empty.text = (tr("ADM_NO_MATCH") % _search.text.strip_edges()) if searching else tr("ADM_EMPTY_TAB")
	else:
		_empty.text = ""
	_empty.visible = _empty.text != ""
	_count.text = "%s %03d" % [tr("ADM_CMDS").to_upper(), cmds.size()]
	_scroll.scroll_vertical = 0
	_refresh_values(true)


func _refresh_values(force: bool) -> void:
	if not _built:
		return
	var in_game := AdminRegistry.game() != null
	for r in _rows:
		if is_instance_valid(r):
			var row := r as _CmdRow
			row.set_available(in_game or not bool(row.cmd.get("game_only", true)))
			row.refresh_value(force)


func _focus_first() -> void:
	for r in _rows:
		if is_instance_valid(r) and (r as _CmdRow).focus_target():
			(r as _CmdRow).focus_target().grab_focus()
			return
	_tabbar.grab_focus()


func _focus_is(c: Control) -> bool:
	return c != null and get_viewport() != null and get_viewport().gui_get_focus_owner() == c


func _typing() -> bool:
	var f := get_viewport().gui_get_focus_owner() if get_viewport() else null
	return f is LineEdit or f is TextEdit


# ------------------------------------------------------------------ выполнение

func _cmd_name(c: Dictionary) -> String:
	var n := str(c.get("name", ""))
	if c.has("name_other") and AdminRegistry.is_remote(str(c["id"])):
		n = str(c["name_other"])
	return tr(n) if n != "" else str(c.get("id", "?"))


func _option_name(c: Dictionary, id: String) -> String:
	for o in c.get("options", []):
		if str(o.get("id", "")) == id:
			return tr(str(o.get("name", id)))
	return id


## Выполнить команду из строки панели, консоли или горячей клавиши.
func execute(c: Dictionary, value = null) -> bool:
	var nm := _cmd_name(c)
	if bool(c.get("game_only", true)) and AdminRegistry.game() == null:
		log_line(tr("ADM_LOG_NEED_RUN") % nm, "err")
		UIStyle.sfx("error")
		return false
	if not AdminAccess.is_host() and not AdminRegistry.route.is_valid():
		log_line(tr("ADM_LOG_HOST_ONLY"), "err")
		UIStyle.sfx("error")
		return false
	AdminRegistry.execute(str(c["id"]), value)
	var msg := nm
	match str(c.get("kind", "button")):
		"toggle":
			msg += " · " + tr("ON" if bool(value) else "OFF").to_upper()
		"int":
			msg += " · " + str(value)
		"choice":
			msg += " · " + _option_name(c, str(value))
	if Net.active:
		var one := AdminRegistry.scope_of(str(c["id"])) == "one"
		msg += "  → " + (AdminRegistry.target_name() if one else tr("ADM_ROOM_WIDE"))
	log_line("✓ " + msg, "ok")
	_refresh_t = 0.05
	return true


## Опасная команда (danger): первое нажатие — «ТОЧНО?», второе — выполнить.
func confirm_danger(c: Dictionary, value = null) -> bool:
	var id := str(c["id"])
	if Net.active:
		id += "@%d" % AdminRegistry.target   # сменили игрока — спросить заново
	if _pending_id == id and _pending_t > 0.0:
		_pending_id = ""
		_pending_t = 0.0
		return execute(c, value)
	_pending_id = id
	_pending_t = CONFIRM_TIME
	log_line(tr("ADM_LOG_CONFIRM") % _cmd_name(c), "warn")
	UIStyle.sfx("error")
	return false


func is_armed(id: String) -> bool:
	return _pending_id.get_slice("@", 0) == id and _pending_t > 0.0


func _run_hotkey(c: Dictionary) -> void:
	for r in _rows:
		if is_instance_valid(r) and (r as _CmdRow).cmd == c:
			(r as _CmdRow).activate()
			return
	match str(c.get("kind", "button")):
		"toggle":
			execute(c, not _get_bool(c))
		"button":
			if bool(c.get("danger", false)):
				confirm_danger(c)
			else:
				execute(c)


func _get_bool(c: Dictionary) -> bool:
	var g: Callable = c.get("get", Callable())
	if g.is_valid() and (AdminRegistry.game() != null or not bool(c.get("game_only", true))):
		return bool(AdminRegistry.shown_value(c))
	return false


# ------------------------------------------------------------------ консоль

func _on_cmd_submit(text: String) -> void:
	var t := text.strip_edges()
	_cmd.text = ""
	if t == "":
		return
	if _history.is_empty() or _history[_history.size() - 1] != t:
		_history.append(t)
	_hist_i = -1
	_console(t)


func _on_cmd_key(ev: InputEvent) -> void:
	if not (ev is InputEventKey) or not ev.pressed:
		return
	var k := (ev as InputEventKey).keycode
	if k != KEY_UP and k != KEY_DOWN:
		return
	_cmd.accept_event()
	if _history.is_empty():
		return
	if _hist_i < 0:
		_hist_i = _history.size()
	_hist_i = clampi(_hist_i + (-1 if k == KEY_UP else 1), 0, _history.size())
	_cmd.text = _history[_hist_i] if _hist_i < _history.size() else ""
	_cmd.caret_column = _cmd.text.length()


func _console(line: String) -> bool:
	# «команда @кому»: только для этой строки.
	var at := line.rfind("@")
	if at >= 0 and Net.active:
		var who := line.substr(at + 1).strip_edges()
		var to = _parse_target(who)
		if to == null:
			log_line(tr("ADM_LOG_NO_PLAYER") % who, "err")
			UIStyle.sfx("error")
			return false
		var was := AdminRegistry.target
		AdminRegistry.target = to
		var ok := _console(line.substr(0, at))
		AdminRegistry.target = was
		return ok
	var words := line.strip_edges().split(" ", false)
	if words.is_empty():
		return false
	var w0 := words[0].to_lower()
	if w0 in ["help", "?", "помощь"]:
		# help — как пользоваться; help <слово> — какие команды подходят.
		if words.size() < 2:
			log_line(tr("ADM_LOG_HELP_USAGE"), "info")
			return true
		var q := words[1].to_lower()
		var ids := []
		for c in AdminRegistry.all():
			var hay := (str(c["id"]) + " " + _cmd_name(c)).to_lower()
			if hay.contains(q):
				ids.append(_alias(str(c["id"])))
		log_line(tr("ADM_LOG_HELP") % (", ".join(ids) if not ids.is_empty() else "—"), "info")
		return true
	if w0 in ["clear", "cls", "очистить"]:
		clear_log()
		return true
	if w0 in ["close", "exit", "закрыть"]:
		close()
		return true
	var cmd := {}
	var rest := PackedStringArray()
	var lw := PackedStringArray()
	for w in words:
		lw.append(w.to_lower())
	for n in range(lw.size(), 0, -1):
		var key := "_".join(lw.slice(0, n))
		var found := _find(key)
		if found.size() == 1:
			cmd = found[0]
			rest = words.slice(n)
			break
		if found.size() > 1:
			var names := []
			for c in found.slice(0, 5):
				names.append(str(c["id"]))
			log_line(tr("ADM_LOG_AMBIG") % ", ".join(names), "err")
			UIStyle.sfx("error")
			return false
	if cmd.is_empty():
		log_line(tr("ADM_LOG_UNKNOWN") % w0, "err")
		UIStyle.sfx("error")
		return false
	var arg := " ".join(rest).strip_edges()
	var kind := str(cmd.get("kind", "button"))
	var value = null
	match kind:
		"toggle":
			var a := arg.to_lower()
			if a == "":
				value = not _get_bool(cmd)
			elif a in ["on", "1", "true", "yes", "вкл", "да", "+"]:
				value = true
			elif a in ["off", "0", "false", "no", "выкл", "нет", "-"]:
				value = false
			else:
				return _bad(cmd, arg)
		"int":
			if arg == "":
				value = int(cmd.get("default", cmd.get("min", 0)))
			elif arg.is_valid_int():
				value = clampi(arg.to_int(), int(cmd.get("min", 0)), int(cmd.get("max", 999)))
			else:
				return _bad(cmd, arg)
		"choice":
			value = _match_option(cmd, arg)
			if value == null:
				return _bad(cmd, arg)
	if bool(cmd.get("danger", false)):
		confirm_danger(cmd, value)
	else:
		execute(cmd, value)
	return true


func _bad(cmd: Dictionary, arg: String) -> bool:
	log_line(tr("ADM_LOG_BAD_VALUE") % [_cmd_name(cmd), arg], "err")
	UIStyle.sfx("error")
	return false


## Короткое имя команды для консоли: "player.god" -> "god".
func _alias(id: String) -> String:
	var i := id.rfind(".")
	return id.substr(i + 1) if i >= 0 else id


## Короткие слова консоли для частых команд (работают, только если команда есть).
const CONSOLE_ALIASES := {
	"door": "world.goto_door", "tp": "world.goto_door", "goto": "world.goto_door",
	"skip": "world.skip_door", "give_coins": "items.coins", "coins": "items.coins",
	"money": "items.coins", "give": "items.give", "spawn": "monsters.spawn",
	"boss": "monsters.boss", "solutions": "puzzles.solutions", "solve": "puzzles.solve",
	"restart": "run.restart", "fly": "player.noclip", "zone": "world.zone",
}


## Подбор команды по слову: короткое слово консоли, точный id, конец id после
## точки, после «_», начало имени.
func _find(key: String) -> Array:
	if CONSOLE_ALIASES.has(key):
		var c := AdminRegistry.get_cmd(CONSOLE_ALIASES[key])
		if not c.is_empty():
			return [c]
	var ranks := [[], [], [], []]
	for c in AdminRegistry.all():
		var id := str(c["id"]).to_lower()
		var last := _alias(id)
		if id == key:
			ranks[0].append(c)
		elif last == key:
			ranks[1].append(c)
		elif last.ends_with("_" + key) or last.begins_with(key + "_"):
			ranks[2].append(c)
		elif key.length() >= 3 and last.begins_with(key):
			ranks[3].append(c)
	for r in ranks:
		if not (r as Array).is_empty():
			return r
	return []


func _match_option(cmd: Dictionary, arg: String) -> Variant:
	var opts: Array = cmd.get("options", [])
	if opts.is_empty():
		return null
	if arg == "":
		return str(opts[0].get("id", ""))
	var a := arg.to_lower()
	for o in opts:
		if str(o.get("id", "")).to_lower() == a or tr(str(o.get("name", ""))).to_lower() == a:
			return str(o["id"])
	for o in opts:
		if str(o.get("id", "")).to_lower().begins_with(a) or tr(str(o.get("name", ""))).to_lower().begins_with(a):
			return str(o["id"])
	return null


# ================================================================== классы

## Затемнение под панелью: лёгкое, чтобы было видно игру (монстров).
class _Dim extends Control:
	var light := false

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(UIStyle.INK, 0.0 if light else 0.22))


## Панель: OsdPanel без своей шапки, полоса шапки рисуется здесь.
class _Frame extends OsdPanel:
	func _init() -> void:
		super("CH-ADM", "")

	func _draw() -> void:
		super._draw()
		var h := AdminPanel.HEADER_H
		draw_rect(Rect2(1, 1, size.x - 2, h), Color(UIStyle.BONE, 0.06))
		# Красная полоска по шапке: это отладка, а не игра.
		draw_rect(Rect2(1, h + 1, size.x - 2, 1), Color(UIStyle.SIGNAL_RED, 0.55))


## Левая часть шапки: ● CH-ADM › [ADMIN] отладка.
class _HeaderTag extends Control:
	var _t := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var f := UIStyle.mono(true)
		var w := 22.0 + f.get_string_size("CH-ADM  ›  ", HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		w += f.get_string_size(tr("ADM_TITLE").to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 16.0
		w += 10.0 + minf(f.get_string_size(tr("ADM_DEBUG").to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x, 120.0)
		custom_minimum_size.x = w

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var f := UIStyle.mono(true)
		var fs := 13
		var cy := size.y * 0.5
		var y := cy + fs * 0.36
		if fmod(_t, 1.2) < 0.75:
			draw_circle(Vector2(4, cy), 3.5, UIStyle.SIGNAL_RED)
		var x := 14.0
		var a := "CH-ADM  ›  "
		draw_string(f, Vector2(x, y), a, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIStyle.BONE_DIM)
		x += f.get_string_size(a, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var t := tr("ADM_TITLE").to_upper()
		var tw := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var r := Rect2(x, cy - 10, tw + 16, 20)
		draw_rect(r, UIStyle.SIGNAL_RED)
		UIStyle.draw_scanlines(self, r, 0.12, 3.0)
		draw_string(f, Vector2(x + 8, y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIStyle.INK)
		x = r.end.x + 10.0
		var d := tr("ADM_DEBUG").to_upper()
		draw_string(f, Vector2(x, cy + 11 * 0.36), d, HORIZONTAL_ALIGNMENT_LEFT, maxf(size.x - x, 10.0), 11,
			Color(UIStyle.SIGNAL_RED, 0.8))


## Журнал: последние строки, новые снизу; галочка зелёная, ошибка красная.
class _LogView extends Control:
	var _k := 1.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = true

	func bump() -> void:
		_k = 0.0

	func _process(delta: float) -> void:
		if _k < 1.0:
			_k = minf(_k + delta * 6.0, 1.0)
			queue_redraw()

	func _draw() -> void:
		var f := UIStyle.mono(false)
		var fb := UIStyle.mono(true)
		var fs := 12
		var lh := 17.0
		var lines: Array = AdminPanel._log
		var n := mini(lines.size(), AdminPanel.LOG_LINES)
		var cap := tr("ADM_LOG_TITLE").to_upper()
		for i in n:
			var e: Dictionary = lines[lines.size() - n + i]
			var newest := i == n - 1
			var y := 2.0 + i * lh + fs
			var age := float(n - 1 - i)
			var alpha := 1.0 - age * 0.22
			var x0 := 0.0
			if newest:
				x0 = -14.0 * (1.0 - ease(_k, -2.0))
			var tc := UIStyle.timecode(float(e.get("time", 0.0)))
			draw_string(fb, Vector2(x0, y), tc, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(UIStyle.BONE_DIM, 0.55 * alpha))
			var col := UIStyle.BONE
			match str(e.get("k", "ok")):
				"ok": col = UIStyle.PHOSPHOR
				"err": col = UIStyle.SIGNAL_RED
				"warn": col = UIStyle.AMBER
				"info": col = UIStyle.BONE_DIM
			var t := str(e.get("t", ""))
			if str(e.get("k", "")) == "err" and not t.begins_with("×"):
				t = "× " + t
			var w := size.x - 70.0 - 60.0
			draw_string(f, Vector2(x0 + 70, y), AdminPanel._fit(f, t, fs, w), HORIZONTAL_ALIGNMENT_LEFT, w, fs, Color(col, alpha))
		var cw := fb.get_string_size(cap, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		if lines.is_empty():
			return
		draw_string(fb, Vector2(size.x - cw, 13), cap, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(UIStyle.BONE_DIM, 0.45))


## Обрезать строку под ширину с «…».
static func _fit(f: Font, t: String, fs: int, w: float) -> String:
	if f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= w:
		return t
	var lo := 0
	var hi := t.length()
	while lo < hi:
		var mid := (lo + hi + 1) / 2
		if f.get_string_size(t.substr(0, mid) + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= w:
			lo = mid
		else:
			hi = mid - 1
	return t.substr(0, lo) + "…"


## Строка команды: номер, подпись, подсказка, контрол справа.
class _CmdRow extends HBoxContainer:
	var cmd: Dictionary
	var panel: AdminPanel
	var available := true
	var _zebra := false
	var _code: Label
	var _name: Label
	var _hint: Label
	var _btn: Button
	var _tg: OsdToggle
	var _num: LineEdit
	var _opt: OptionButton
	var _ctrls: Array[Control] = []
	var _box: HBoxContainer
	var _hot := false
	var _focused := false
	var _k := 0.0
	var _upd := false

	func _init(p: AdminPanel, c: Dictionary, code: String, zebra: bool) -> void:
		panel = p
		cmd = c
		_zebra = zebra
		custom_minimum_size.y = AdminPanel.ROW_H
		add_theme_constant_override("separation", 8)
		mouse_filter = Control.MOUSE_FILTER_PASS
		var danger := bool(c.get("danger", false))
		_code = UIStyle.osd_label(code, 12, Color(UIStyle.BONE_DIM, 0.6), true)
		_code.custom_minimum_size.x = AdminPanel.CODE_W
		_code.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_code.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_code.size_flags_vertical = Control.SIZE_FILL
		add_child(_code)
		_name = UIStyle.osd_label(p._cmd_name(c), 14, UIStyle.SIGNAL_RED if danger else AdminPanel.NAME_COL, false)
		_name.custom_minimum_size.x = AdminPanel.NAME_W
		_name.clip_text = true
		_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_name.size_flags_vertical = Control.SIZE_FILL
		add_child(_name)
		_hint = UIStyle.osd_label("", 11, Color(UIStyle.BONE_DIM, 0.75), false)
		_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_hint.clip_text = true
		_hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_hint.size_flags_vertical = Control.SIZE_FILL
		add_child(_hint)
		var box := HBoxContainer.new()
		box.custom_minimum_size.x = AdminPanel.CTRL_W
		box.alignment = BoxContainer.ALIGNMENT_END
		box.add_theme_constant_override("separation", 4)
		box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		add_child(box)
		_box = box
		var hint_key := str(c.get("hint", ""))
		tooltip_text = (tr(hint_key) + "\n" if hint_key != "" else "") + "› " + p._alias(str(c["id"])) + "   (" + str(c["id"]) + ")"
		match str(c.get("kind", "button")):
			"toggle":
				_tg = OsdToggle.new()
				_tg.custom_minimum_size = Vector2(112, 28)
				_tg.toggled.connect(func(on: bool):
					if not _upd:
						panel.execute(cmd, on)
						refresh_value(true))
				box.add_child(_tg)
				_ctrls.append(_tg)
			"int":
				var minus := _Mini.new("−")
				minus.pressed.connect(func(): _nudge(-1))
				box.add_child(minus)
				_num = LineEdit.new()
				_num.custom_minimum_size = Vector2(62, 26)
				_num.alignment = HORIZONTAL_ALIGNMENT_CENTER
				_num.max_length = 7
				_num.context_menu_enabled = false
				_num.add_theme_font_override("font", UIStyle.mono(true))
				_num.add_theme_font_size_override("font_size", 14)
				_num.text = _fmt(int(c.get("default", c.get("min", 0))))
				_num.text_submitted.connect(func(_t): activate())
				_num.focus_exited.connect(func(): _num.text = _fmt(_value()))
				_num.gui_input.connect(_num_key)
				box.add_child(_num)
				var plus := _Mini.new("+")
				plus.pressed.connect(func(): _nudge(1))
				box.add_child(plus)
				_ctrls.append_array([minus, _num, plus])
				_add_run(box, danger)
			"choice":
				_opt = OptionButton.new()
				_opt.custom_minimum_size = Vector2(170, 26)
				_opt.fit_to_longest_item = false
				_opt.clip_text = true
				_opt.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
				_opt.add_theme_font_size_override("font_size", 13)
				for o in c.get("options", []):
					_opt.add_item(tr(str(o.get("name", o.get("id", "?")))))
				box.add_child(_opt)
				_ctrls.append(_opt)
				_add_run(box, danger)
			_:
				_add_run(box, danger)
		for ctl in _ctrls:
			ctl.focus_entered.connect(func(): _focused = true)
			ctl.focus_exited.connect(func(): _focused = false)
			ctl.mouse_filter = Control.MOUSE_FILTER_STOP
		_set_hint()

	func _ready() -> void:
		mouse_entered.connect(func(): _hot = true)
		mouse_exited.connect(func(): _hot = false)

	func _add_run(box: HBoxContainer, danger: bool) -> void:
		if danger:
			_btn = _DangerBtn.new(tr("ADM_RUN"))
			(_btn as _DangerBtn).cmd_id = str(cmd["id"])
			(_btn as _DangerBtn).panel = panel
		else:
			var b := OsdButton.new(tr("ADM_RUN"))
			b.font_size = 15
			b.press_sound = "confirm"
			_btn = b
		_btn.custom_minimum_size = Vector2(AdminPanel.RUN_W, 26)
		_btn.pressed.connect(activate)
		box.add_child(_btn)
		_ctrls.append(_btn)

	func focus_target() -> Control:
		if not available:
			return null
		if _tg:
			return _tg
		if _num:
			return _num
		if _opt:
			return _opt
		return _btn

	## Нажали ПУСК / Enter в поле / горячую клавишу.
	func activate() -> void:
		if not available:
			panel.execute(cmd, null)  # покажет в журнале «только в забеге»
			return
		var v = null
		match str(cmd.get("kind", "button")):
			"toggle":
				_tg.button_pressed = not _tg.button_pressed
				return
			"int":
				v = _value()
				_num.text = _fmt(v)
			"choice":
				var opts: Array = cmd.get("options", [])
				if opts.is_empty() or _opt.selected < 0:
					return
				v = str(opts[_opt.selected].get("id", ""))
		if bool(cmd.get("danger", false)):
			panel.confirm_danger(cmd, v)
		else:
			panel.execute(cmd, v)

	func set_available(on: bool) -> void:
		if on == available:
			return
		available = on
		for ctl in _ctrls:
			if ctl is BaseButton:
				(ctl as BaseButton).disabled = not on
			elif ctl is LineEdit:
				(ctl as LineEdit).editable = on
			ctl.focus_mode = Control.FOCUS_ALL if on else Control.FOCUS_NONE
		_name.modulate.a = 1.0 if on else 0.45
		_code.modulate.a = 1.0 if on else 0.45
		_box.modulate.a = 1.0 if on else 0.5
		_set_hint()

	func _set_hint() -> void:
		if not available:
			_hint.text = "· " + tr("ADM_ONLY_RUN")
			_hint.add_theme_color_override("font_color", Color(UIStyle.AMBER, 0.6))
			return
		var hk := str(cmd.get("hint", ""))
		if Net.active and AdminRegistry.scope_of(str(cmd["id"])) != "one":
			_hint.text = "· " + tr("ADM_ROOM_WIDE")
			_hint.add_theme_color_override("font_color", Color(UIStyle.AMBER, 0.6))
			return
		_hint.text = tr(hk) if hk != "" else "› " + panel._alias(str(cmd["id"]))
		_hint.add_theme_color_override("font_color", Color(UIStyle.BONE_DIM, 0.75 if hk != "" else 0.45))

	func refresh_value(force: bool) -> void:
		if not available:
			return
		var g: Callable = cmd.get("get", Callable())
		if not g.is_valid():
			return
		var v = AdminRegistry.shown_value(cmd)
		_upd = true
		if _tg:
			_tg.set_pressed_no_signal(bool(v))
		elif _num and (force or not _num.has_focus()) and v != null:
			_num.text = _fmt(int(v))
		elif _opt and (force or not _opt.has_focus()) and v != null:
			var opts: Array = cmd.get("options", [])
			for i in opts.size():
				if str(opts[i].get("id", "")) == str(v).trim_suffix(".0"):
					_opt.select(i)
		_upd = false

	func _value() -> int:
		var t := _num.text.strip_edges()
		var v := t.to_int() if t.is_valid_int() else int(cmd.get("default", cmd.get("min", 0)))
		return clampi(v, int(cmd.get("min", 0)), int(cmd.get("max", 999)))

	func _fmt(v: int) -> String:
		var digits := str(absi(int(cmd.get("max", 999)))).length()
		return ("-" if v < 0 else "") + str(absi(v)).pad_zeros(mini(digits, 4))

	func _nudge(dir: int) -> void:
		var step := maxi(int(cmd.get("step", 1)), 1)
		if Input.is_key_pressed(KEY_SHIFT):
			step *= 10
		_num.text = _fmt(clampi(_value() + dir * step, int(cmd.get("min", 0)), int(cmd.get("max", 999))))
		UIStyle.sfx("tick")

	func _num_key(ev: InputEvent) -> void:
		if ev is InputEventKey and ev.pressed:
			var k := (ev as InputEventKey).keycode
			if k == KEY_UP or k == KEY_DOWN:
				_num.accept_event()
				_nudge(1 if k == KEY_UP else -1)
			elif ev.is_action_pressed("ui_cancel"):
				return
			elif (ev as InputEventKey).unicode > 0:
				var ch := char((ev as InputEventKey).unicode)
				if not (ch.is_valid_int() or (ch == "-" and int(cmd.get("min", 0)) < 0)):
					_num.accept_event()

	func _process(delta: float) -> void:
		var target := 1.0 if _focused else (0.5 if _hot else 0.0)
		if not is_equal_approx(_k, target):
			_k = move_toward(_k, target, delta * 9.0)
			_code.add_theme_color_override("font_color", Color(UIStyle.BONE_DIM, 0.6).lerp(UIStyle.AMBER, _k))
			queue_redraw()

	func _draw() -> void:
		if _zebra:
			draw_rect(Rect2(Vector2.ZERO, size), Color(UIStyle.BONE, 0.025))
		if _k > 0.01:
			var e := ease(_k, -2.0)
			draw_rect(Rect2(0, 1, size.x * e, size.y - 2), Color(UIStyle.BONE, 0.05 * e))
			var c := UIStyle.SIGNAL_RED if bool(cmd.get("danger", false)) else UIStyle.AMBER
			draw_rect(Rect2(0, 5, 3, size.y - 10), Color(c, e))


## Кнопка выбора игрока в строке КОМУ.
class _Chip extends Button:
	var panel: AdminPanel
	var pid := 0
	var label := ""
	var color := Color.WHITE

	func _init(p: AdminPanel, id: int, t: String, col: Color) -> void:
		panel = p
		pid = id
		label = t.to_upper()
		color = col
		flat = true
		focus_mode = Control.FOCUS_ALL
		for s in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			add_theme_stylebox_override(s, UIStyle.empty_box())
		set_meta("audio_wired", true)
		var w := UIStyle.mono(true).get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		custom_minimum_size = Vector2(clampf(w + 32.0, 60.0, 156.0), 24)
		pressed.connect(func(): panel.set_target(pid))

	func _process(_d: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var on := AdminRegistry.target == pid
		var r := Rect2(Vector2.ZERO, size)
		var hot := is_hovered() or has_focus()
		draw_rect(r, color if on else Color(UIStyle.INK, 0.6))
		draw_rect(r.grow(-0.5), Color(color, 1.0 if hot or on else 0.35), false, 1.0)
		if not on:
			draw_rect(Rect2(8, size.y * 0.5 - 3, 6, 6), color)
		var f := UIStyle.mono(true)
		var x := 10.0 if on else 20.0
		draw_string(f, Vector2(x, size.y * 0.5 + 4.7), AdminPanel._fit(f, label, 13, size.x - x - 6.0),
			HORIZONTAL_ALIGNMENT_LEFT, size.x - x - 4.0, 13, UIStyle.INK if on else UIStyle.BONE)


## Маленькая квадратная кнопка − / +.
class _Mini extends Button:
	var _glyph := "+"

	func _init(g: String) -> void:
		_glyph = g
		custom_minimum_size = Vector2(26, 26)
		focus_mode = Control.FOCUS_ALL
		flat = true
		for s in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			add_theme_stylebox_override(s, UIStyle.empty_box())
		set_meta("audio_wired", true)

	func _process(_d: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2(0, (size.y - 24) * 0.5), Vector2(size.x, 24))
		var hot := (is_hovered() or has_focus()) and not disabled
		if is_pressed() and not disabled:
			draw_rect(r, UIStyle.BONE)
		elif hot:
			draw_rect(r, UIStyle.AMBER)
		else:
			draw_rect(r, Color(UIStyle.INK, 0.6))
		draw_rect(r, Color(UIStyle.BONE, 0.25 if not hot else 0.0), false, 1.0)
		var col := UIStyle.INK if hot or is_pressed() else (UIStyle.BONE if not disabled else UIStyle.MILDEW)
		var cx := r.get_center()
		draw_rect(Rect2(cx.x - 5, cx.y - 1, 10, 2), col)
		if _glyph == "+":
			draw_rect(Rect2(cx.x - 1, cx.y - 5, 2, 10), col)


## Красная кнопка опасной команды: первое нажатие взводит «ТОЧНО?».
class _DangerBtn extends OsdButton:
	var cmd_id := ""
	var panel: AdminPanel
	var _t2 := 0.0

	func _init(label := "") -> void:
		super(label, 0)
		font_size = 15
		press_sound = "toggle"

	func _process(delta: float) -> void:
		super._process(delta)
		_t2 += delta

	func _draw() -> void:
		var armed := panel != null and panel.is_armed(cmd_id)
		var font := get_theme_font("font")
		var fs := get_theme_font_size("font_size")
		var e := 1.0 if armed else ease(_k, -2.6)
		var r := Rect2(0, 2, size.x, size.y - 4)
		var red := UIStyle.SIGNAL_RED if not disabled else UIStyle.MILDEW
		draw_rect(r.grow(-0.5), Color(red, 0.75), false, 1.0)
		if e > 0.001:
			var a := 1.0
			if armed:
				a = 0.65 + 0.35 * (0.5 + 0.5 * sin(_t2 * 14.0))
			draw_rect(Rect2(0, 2, size.x * e, size.y - 4), Color(red.lerp(UIStyle.BONE, _flash), a))
			UIStyle.draw_scanlines(self, Rect2(0, 2, size.x * e, size.y - 4), 0.12, 3.0)
		var t := (tr("ADM_CONFIRM") if armed else tr(text)).to_upper()
		var col := red.lerp(UIStyle.INK, e)
		var tw := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if tw > size.x - 12.0:
			fs = maxi(int(fs * (size.x - 12.0) / tw), 9)
		var y := size.y * 0.5 + fs * 0.36
		var split := _split * 2.0 if not TapeFx.calm() else 0.0
		UIStyle.draw_split_text(self, font, Vector2(0, y), t, fs, col, split, size.x, HORIZONTAL_ALIGNMENT_CENTER)
