extends Node3D
## Экран «Онлайн».
## 1) Подключение: ник, «Запустить сервер» на своём порту (и играть на нём же)
##    или «Подключиться» по IP и порту (Radmin VPN).
## 2) Лобби сервера: слева список комнат и «Создать комнату», справа моя
##    комната (игроки, лидер, «Начать забег»), снизу игроки без комнаты
##    («Позвать», а у хозяина сервера ещё и «Перенести в…»). Приглашения
##    показываются отдельной панелью поверх лобби.
## Выделенный сервер (Net.dedicated) видит только состояние сервера: комнаты,
## всех игроков и может переносить игроков между комнатами.
## Фон — та же пустая комната, что в главном меню.

const PANEL_W := 920.0
const PANEL_H := 696.0
const LEFT_W := 380.0
const ROW_BG := Color(0.93, 0.89, 0.78, 0.05)

var _cam: Camera3D
var _gen: LevelGenerator
var _t := 0.0
var _root: Control
var _panel: OsdPanel
var _page := ""
var _status: Label
var _busy := false

# Страница подключения.
var _nick: LineEdit
var _port_host: LineEdit
var _ip: LineEdit
var _port_join: LineEdit

# Лобби: постоянные части (не пересобираются).
var _rooms_title: Label
var _rooms_box: VBoxContainer
var _room_name: LineEdit
var _create_btn: OsdButton
var _my_box: VBoxContainer
var _free_title: Label
var _free_box: VBoxContainer
# Лобби: пересобираемые части.
var _sig := ""                     ## Отпечаток состояния без пингов.
var _dirty := false                ## Пересобрать, как только закроется список.
var _pickers: Array = []           ## OptionButton «Перенести в…»
var _ping_labels := {}             ## id → Label с пингом
var _fk := {}                      ## ключ фокуса → кнопка
var _continue_on := true
var _continue: CheckButton
var _start: OsdButton

# Приглашение.
var _invite_layer: Control
var _invite_rid := -1
var _esc_t := -100.0               ## Когда хозяин сервера нажал Esc в лобби.


func _ready() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	UIStyle.ensure_strings()
	add_child(WorldEnv.make())
	_gen = LevelGenerator.new()
	_gen.menu_mode = true
	_gen.build(self, 11 + randi() % 40)
	var room := _gen.chambers[0]
	_cam = Camera3D.new()
	_cam.fov = 62.0
	_cam.position = Vector3(room.x1 - 2.5, 1.5, room.z_back + 3.0)
	add_child(_cam)
	_cam.current = true
	var layer := CanvasLayer.new()
	layer.layer = 40
	add_child(layer)
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.5)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)
	# Надписи «видеокамеры» (REC, счётчик, дата) по углам здесь закрывали бы
	# широкую панель лобби, поэтому только сам эффект плёнки.
	var vhs := VhsLayer.new()
	vhs.show_camera_text = false
	add_child(vhs)
	Audio.music("menu", 2.0)
	Net.lobby_changed.connect(_on_lobby)
	Net.state_changed.connect(_on_state)
	Net.status_changed.connect(_on_status)
	Net.invited.connect(_on_invited)
	if Net.in_room:
		_show_lobby()
	else:
		_show_connect()
		if Net.state == Net.State.CONNECTING:
			_busy = true
	if Net.notice != "":
		_set_status(Net.notice, Net.notice_is_error)
		Net.notice = ""


func _exit_tree() -> void:
	if Net.lobby_changed.is_connected(_on_lobby):
		Net.lobby_changed.disconnect(_on_lobby)
	if Net.state_changed.is_connected(_on_state):
		Net.state_changed.disconnect(_on_state)
	if Net.status_changed.is_connected(_on_status):
		Net.status_changed.disconnect(_on_status)
	if Net.invited.is_connected(_on_invited):
		Net.invited.disconnect(_on_invited)


func _process(delta: float) -> void:
	_t += delta
	var room := _gen.chambers[0]
	_cam.rotation.y = sin(_t * 0.04) * 0.5 + PI * 0.12
	_cam.rotation.x = sin(_t * 0.11) * 0.03 - 0.02
	_cam.position.x = room.x1 - 2.5 + sin(_t * 0.05) * 1.2
	if _dirty and _page == "lobby" and not _picker_open():
		_dirty = false
		_refresh(true)


# ------------------------------------------------------------ общие детали

func _new_panel(chapter: String, header: String, w := PANEL_W, h := PANEL_H) -> VBoxContainer:
	if _panel and is_instance_valid(_panel):
		_panel.queue_free()
	_panel = OsdPanel.new(chapter, header)
	_panel.custom_minimum_size = Vector2(w, 0)
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 0.5
	_panel.anchor_bottom = 0.5
	_panel.offset_left = -w * 0.5
	_panel.offset_right = w * 0.5
	_panel.offset_top = -h * 0.5
	_panel.offset_bottom = h * 0.5
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_root.add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_panel.add_child(v)
	_panel.open()
	return v


func _label(text: String, size := 16, col := UIStyle.BONE, bold := false) -> Label:
	var l := UIStyle.osd_label(text, size, col, bold)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 40
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


## Короткая подпись без переноса (ник, пинг).
func _tag(text: String, size := 16, col := UIStyle.BONE, bold := false) -> Label:
	var l := UIStyle.osd_label(text, size, col, bold)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l


func _section(text: String) -> Label:
	return UIStyle.osd_label("› " + text.to_upper(), 16, UIStyle.AMBER, true)


func _edit(text: String, placeholder: String, w := 0.0) -> LineEdit:
	var e := LineEdit.new()
	e.text = text
	e.placeholder_text = placeholder
	e.add_theme_font_size_override("font_size", 18)
	e.custom_minimum_size = Vector2(w, 40)
	if w <= 0.0:
		e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return e


func _button(key: String, cb: Callable, quiet := false, sound := "click", size := 20) -> OsdButton:
	var b := OsdButton.new(tr(key))
	b.font_size = size
	b.quiet = quiet
	b.press_sound = sound
	b.custom_minimum_size = Vector2(0, maxf(40.0, size * 1.9))
	b.pressed.connect(cb)
	return b


## Кнопка в строке списка: не растягивается, ширина под текст.
func _small_button(key: String, cb: Callable, fk: String, w := 0.0, sound := "click") -> OsdButton:
	var b := _button(key, cb, false, sound, 18)
	b.custom_minimum_size = Vector2(maxf(w, _btn_w(tr(key), 18)), 38)
	b.size_flags_horizontal = 0
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if fk != "":
		b.set_meta("fk", fk)
		_fk[fk] = b
	return b


func _btn_w(text: String, fs: int) -> float:
	var f := UIStyle.heading(560, 3)
	return f.get_string_size(text.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 52.0


func _row(children: Array, sep := 10) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	for c in children:
		h.add_child(c)
	return h


func _gap(h := 6.0) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = h
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _line() -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(UIStyle.BONE, 0.16)
	r.custom_minimum_size = Vector2(0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _swatch(c: Color) -> ColorRect:
	var sw := ColorRect.new()
	sw.color = c
	sw.custom_minimum_size = Vector2(16, 16)
	sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return sw


## Рамка вокруг строки списка (комната, игрок).
func _card(highlight := false) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(UIStyle.AMBER, 0.08) if highlight else ROW_BG
	sb.border_color = Color(UIStyle.AMBER, 0.75) if highlight else Color(UIStyle.BONE, 0.16)
	sb.set_border_width_all(1)
	sb.content_margin_left = 10
	sb.content_margin_right = 6
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	p.add_theme_stylebox_override("panel", sb)
	return p


func _scroll(min_h: float, expand := true) -> Array:
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.custom_minimum_size.y = min_h
	if expand:
		s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.add_child(box)
	return [s, box]


func _ping_text(id: int) -> String:
	if id == 1:
		return "—"
	return tr("NET_PING_FMT") % int(Net.players.get(id, {}).get("ping", 0))


func _ping_color(id: int) -> Color:
	if id == 1:
		return UIStyle.BONE_DIM
	var p := int(Net.players.get(id, {}).get("ping", 0))
	return UIStyle.PHOSPHOR if p < 80 else (UIStyle.AMBER if p < 160 else UIStyle.SIGNAL_RED)


func _ping_label(id: int) -> Label:
	var l := _tag(_ping_text(id), 16, _ping_color(id))
	_ping_labels[id] = l
	return l


func _set_status(text: String, error := false) -> void:
	if _status and is_instance_valid(_status):
		_status.text = text
		_status.add_theme_color_override("font_color", UIStyle.SIGNAL_RED if error else UIStyle.PHOSPHOR)


func _server_address() -> String:
	if Net.is_server_owner():
		var ip := Net.radmin_address()
		if ip == "":
			var all := Net.local_addresses()
			ip = all[0] if not all.is_empty() else "127.0.0.1"
		return "%s:%d" % [ip, Net.host_port]
	return "%s:%d" % [Net.last_ip, Net.last_port]


# ------------------------------------------------------------ подключение

func _show_connect() -> void:
	_page = "connect"
	_close_invite()
	var v := _new_panel("CH-05", "NET_TITLE", 780.0, 640.0)
	v.add_child(_label(tr("NET_INTRO_SERVER"), 16, UIStyle.BONE_DIM))
	_nick = _edit(Net.nick, tr("NET_NICK_PLACEHOLDER"))
	_nick.max_length = 16
	var nl := _tag(tr("NET_NICK"), 17, UIStyle.BONE, true)
	nl.custom_minimum_size.x = 130
	v.add_child(_row([nl, _nick]))

	v.add_child(_gap())
	v.add_child(_section(tr("NET_SERVER_SECTION")))
	_port_host = _edit(str(Net.host_port), "7777", 110)
	var host_btn := _button("NET_START_SERVER", _on_host, false, "confirm")
	host_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pl := _tag(tr("NET_PORT"), 17)
	pl.custom_minimum_size.x = 130
	v.add_child(_row([pl, _port_host, host_btn]))
	var radmin := Net.radmin_address()
	var ip_text := tr("NET_YOUR_IP_FMT") % radmin if radmin != "" else tr("NET_NO_RADMIN")
	var ip_label := _label(ip_text, 16, UIStyle.PHOSPHOR if radmin != "" else UIStyle.AMBER)
	var others := Net.local_addresses()
	if radmin == "" and not others.is_empty():
		ip_label.text += "\n" + tr("NET_OTHER_IPS_FMT") % ", ".join(others)
	v.add_child(ip_label)

	v.add_child(_gap())
	v.add_child(_section(tr("NET_JOIN_SERVER_SECTION")))
	_ip = _edit(Net.last_ip, "26.123.45.67")
	_port_join = _edit(str(Net.last_port), "7777", 110)
	var join_btn := _button("NET_JOIN", _on_join, false, "confirm")
	join_btn.custom_minimum_size.x = 220
	v.add_child(_row([_ip, _port_join, join_btn]))
	_ip.text_submitted.connect(func(_s): _on_join())
	_port_join.text_submitted.connect(func(_s): _on_join())

	v.add_child(_gap(2))
	_status = _label("", 17, UIStyle.PHOSPHOR, true)
	v.add_child(_status)
	v.add_child(_label(tr("NET_FIREWALL_HINT_SERVER"), 15, UIStyle.BONE_DIM))
	var back := _button("MENU_BACK", _on_back, true, "back")
	var fw := _button("NET_COPY_FIREWALL", _copy_firewall, true)
	back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fw.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(_row([back, fw]))
	_nick.grab_focus()


func _save_nick() -> bool:
	var n := Net.clean_nick(_nick.text)
	if n == "":
		_set_status(tr("NET_ERR_NICK"), true)
		_nick.grab_focus()
		return false
	Net.nick = n
	Net.save_cfg()
	return true


func _on_host() -> void:
	if _busy or not _save_nick():
		return
	var port := int(_port_host.text) if _port_host.text.strip_edges().is_valid_int() else -1
	Net.dedicated = false
	var err := Net.host(port)
	if err != "":
		_set_status(err, true)
		return
	if _page != "lobby":
		_show_lobby()


func _on_join() -> void:
	if _busy or not _save_nick():
		return
	var port := int(_port_join.text) if _port_join.text.strip_edges().is_valid_int() else -1
	var err := Net.join(_ip.text, port)
	if err != "":
		_set_status(err, true)
		return
	_busy = true


func _copy_firewall() -> void:
	var port := Net.host_port
	if _port_host and is_instance_valid(_port_host) and _port_host.text.strip_edges().is_valid_int():
		port = int(_port_host.text)
	var exe := OS.get_executable_path()
	var cmd := 'netsh advfirewall firewall add rule name="TAPE 499 coop" dir=in action=allow protocol=UDP localport=%d' % port
	if OS.has_feature("windows") and exe != "":
		cmd += ' & netsh advfirewall firewall add rule name="TAPE 499 app" dir=in action=allow program="%s" enable=yes' % exe.replace("/", "\\")
	DisplayServer.clipboard_set(cmd)
	_set_status(tr("NET_COPIED_FIREWALL"), false)


func _on_back() -> void:
	Net.leave("", false)
	Game.change_scene(Game.MENU)


# ------------------------------------------------------------ лобби: каркас

func _show_lobby() -> void:
	_busy = false
	_page = "lobby"
	_sig = ""
	_dirty = false
	var v := _new_panel("CH-06", "NET_LOBBY_TITLE")
	v.add_theme_constant_override("separation", 8)

	# Адрес сервера.
	var addr := _server_address()
	if Net.is_server_owner():
		var al := _tag(tr("NET_SERVER_ADDR_FMT") % addr, 19, UIStyle.PHOSPHOR, true)
		al.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var copy := _small_button("NET_COPY", func():
			DisplayServer.clipboard_set(addr)
			_set_status(tr("NET_COPIED"), false), "", 150)
		v.add_child(_row([al, copy]))
		var hint := tr("NET_DEDICATED_HINT") if Net.dedicated else tr("NET_SERVER_ADDR_HINT")
		v.add_child(_label(hint, 15, UIStyle.BONE_DIM))
	else:
		var sl := _tag(tr("NET_SERVER_FMT") % addr, 19, UIStyle.PHOSPHOR, true)
		sl.custom_minimum_size.y = 38
		v.add_child(sl)

	_status = _label("", 17, UIStyle.PHOSPHOR, true)
	_status.custom_minimum_size.y = 24
	v.add_child(_status)
	v.add_child(_line())

	# Две колонки: комнаты | моя комната (или все игроки у выделенного сервера).
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 22)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(cols)

	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 6)
	left.custom_minimum_size.x = LEFT_W
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_child(left)
	_rooms_title = _section("")
	left.add_child(_rooms_title)
	var rs := _scroll(120)
	left.add_child(rs[0])
	_rooms_box = rs[1]
	if not Net.dedicated:
		_room_name = _edit("", tr("NET_ROOM_NAME_PLACEHOLDER"))
		_room_name.max_length = 16
		_room_name.text_submitted.connect(func(_s): _on_create())
		_create_btn = _button("NET_CREATE", _on_create, false, "confirm", 19)
		_create_btn.set_meta("fk", "create")
		_create_btn.size_flags_horizontal = 0
		_create_btn.custom_minimum_size.x = _btn_w(tr("NET_CREATE"), 19)
		left.add_child(_room_name)
		left.add_child(_create_btn)
	else:
		_room_name = null
		_create_btn = null

	var sep := ColorRect.new()
	sep.color = Color(UIStyle.BONE, 0.16)
	sep.custom_minimum_size = Vector2(1, 0)
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cols.add_child(sep)

	_my_box = VBoxContainer.new()
	_my_box.add_theme_constant_override("separation", 6)
	_my_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_my_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_child(_my_box)

	# Игроки без комнаты (у выделенного сервера все игроки — в правой колонке).
	_free_title = null
	_free_box = null
	if not Net.dedicated:
		v.add_child(_line())
		_free_title = _section("")
		v.add_child(_free_title)
		var fs := _scroll(92, false)
		v.add_child(fs[0])
		_free_box = fs[1]

	var bottom_key := "NET_STOP_SERVER" if Net.is_server_owner() else "NET_DISCONNECT"
	var bottom := _button(bottom_key, _on_disconnect, true, "back")
	bottom.set_meta("fk", "disconnect")
	v.add_child(bottom)
	_refresh(true)


## Пересобрать списки. force — даже если поменялись только пинги.
func _refresh(force := false) -> void:
	if _page != "lobby" or not is_instance_valid(_rooms_box):
		return
	var sig := _signature()
	if not force and sig == _sig:
		_update_pings()
		return
	if _picker_open():
		_dirty = true
		_update_pings()
		return
	_sig = sig
	# Запоминаем, на какой кнопке был фокус, чтобы вернуть его после пересборки.
	var fo := get_viewport().gui_get_focus_owner()
	var focus_key := ""
	var focus_lost := false
	if fo and fo.has_meta("fk"):
		focus_key = str(fo.get_meta("fk"))
	var dynamic := [_rooms_box, _my_box]
	if _free_box:
		dynamic.append(_free_box)
	for box in dynamic:
		for c in box.get_children():
			if fo and (c == fo or c.is_ancestor_of(fo)):
				focus_lost = true
			box.remove_child(c)
			c.queue_free()
	_pickers.clear()
	_ping_labels.clear()
	_fk.clear()
	_continue = null
	_start = null
	_build_rooms()
	if Net.dedicated:
		_build_all_players()
	else:
		_build_my_room()
		_build_free()
	if focus_key != "" and _fk.has(focus_key) and is_instance_valid(_fk[focus_key]) and not _fk[focus_key].disabled:
		_fk[focus_key].grab_focus.call_deferred()
	elif focus_lost or fo == null or (fo == _create_btn and Net.my_room >= 0):
		_default_focus()
	if _invite_rid >= 0 and (not Net.rooms.has(_invite_rid) or Net.my_room == _invite_rid):
		_close_invite()


func _default_focus() -> void:
	if _invite_layer and is_instance_valid(_invite_layer):
		return
	if _start and is_instance_valid(_start) and not _start.disabled:
		_start.grab_focus.call_deferred()
	elif Net.my_room < 0 and _create_btn and is_instance_valid(_create_btn):
		_create_btn.grab_focus.call_deferred()


func _signature() -> String:
	var p := {}
	for id in Net.players:
		p[id] = [Net.players[id].get("nick", ""), Net.players[id].get("room", -1)]
	return var_to_str([p, Net.rooms, Net.my_room, Net.my_id, Net.has_coop_save(), Net.coop_save_room()])


func _update_pings() -> void:
	for id in _ping_labels:
		var l: Label = _ping_labels[id]
		if is_instance_valid(l):
			l.text = _ping_text(id)
			l.add_theme_color_override("font_color", _ping_color(id))


func _picker_open() -> bool:
	for p in _pickers:
		if is_instance_valid(p) and p.get_popup().visible:
			return true
	return false


func _sorted(keys: Array) -> Array:
	var a := keys.duplicate()
	a.sort()
	return a


# ------------------------------------------------------------ лобби: комнаты

func _build_rooms() -> void:
	_rooms_title.text = "› " + (tr("NET_ROOMS_FMT") % Net.rooms.size()).to_upper()
	if Net.rooms.is_empty():
		_rooms_box.add_child(_label(tr("NET_NO_ROOMS"), 16, UIStyle.BONE_DIM))
		return
	var my_in_game: bool = Net.my_room >= 0 and Net.rooms.get(Net.my_room, {}).get("in_game", false)
	for rid in _sorted(Net.rooms.keys()):
		var r: Dictionary = Net.rooms[rid]
		var mine: bool = rid == Net.my_room
		var card := _card(mine)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		card.add_child(h)
		var info := VBoxContainer.new()
		info.add_theme_constant_override("separation", 0)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(info)
		info.add_child(_label(str(r["name"]), 18, UIStyle.AMBER if mine else UIStyle.BONE, true))
		var members: Array = r["members"]
		var line := "%d/%d · %s" % [members.size(), Net.MAX_PLAYERS, tr("NET_ROOM_LEADER_FMT") % Net.nick_of(int(r["leader"]))]
		info.add_child(_label(line, 15, UIStyle.BONE_DIM))
		var st := tr("NET_ROOM_PLAYING_FMT") % int(r["room_no"]) if r["in_game"] else tr("NET_ROOM_WAITING")
		info.add_child(_label(st, 15, UIStyle.AMBER if r["in_game"] else UIStyle.PHOSPHOR))
		if Net.dedicated:
			var names := []
			for id in members:
				names.append(Net.nick_of(id))
			info.add_child(_label(", ".join(names), 15, UIStyle.BONE))
		else:
			var b: OsdButton
			if mine:
				b = _small_button("NET_ROOM_HERE", func(): pass, "", 112)
				b.disabled = true
			else:
				b = _small_button("NET_ROOM_ENTER", _on_enter_room.bind(rid), "enter:%d" % rid, 112, "confirm")
				b.disabled = r["in_game"] or members.size() >= Net.MAX_PLAYERS or my_in_game
			if b.disabled:
				b.focus_mode = Control.FOCUS_NONE
			h.add_child(b)
		_rooms_box.add_child(card)


func _on_create() -> void:
	if Net.dedicated:
		return
	var n := Net.clean_nick(_room_name.text if _room_name else "")
	Net.create_room(n)
	if _room_name:
		_room_name.text = ""
	_set_status("", false)


func _on_enter_room(rid: int) -> void:
	_set_status("", false)
	Net.join_room(rid)


# ------------------------------------------------------------ лобби: моя комната

func _build_my_room() -> void:
	if Net.my_room < 0 or not Net.rooms.has(Net.my_room):
		_my_box.add_child(_gap(40))
		var big := _label(tr("NET_NO_ROOM_HINT"), 24, UIStyle.AMBER, true)
		big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_my_box.add_child(big)
		_my_box.add_child(_gap(8))
		var sub := _label(tr("NET_NO_ROOM_SUB"), 17, UIStyle.BONE_DIM)
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_my_box.add_child(sub)
		return
	var r: Dictionary = Net.rooms[Net.my_room]
	var leader := Net.is_leader()
	var members: Array = r["members"]
	_my_box.add_child(_section(tr("NET_MY_ROOM_FMT") % [str(r["name"]), members.size(), Net.MAX_PLAYERS]))
	var ms := _scroll(150)
	_my_box.add_child(ms[0])
	var list: VBoxContainer = ms[1]
	list.add_theme_constant_override("separation", 4)
	for id in members:
		var card := _card(id == Net.my_id)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		card.add_child(col)
		var name := Net.nick_of(id)
		if id == int(r["leader"]):
			name += "  " + tr("NET_LEADER_TAG")
		if id == Net.my_id:
			name += "  " + tr("NET_HUD_YOU")
		var nl := _tag(name, 19, UIStyle.BONE, true)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nl.clip_text = true
		nl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var top := _row([_swatch(Net.player_color(id)), nl, _ping_label(id)])
		top.custom_minimum_size.y = 30
		col.add_child(top)
		if leader and id != Net.my_id and not r["in_game"]:
			var kick := _small_button("NET_KICK", _on_kick.bind(id), "kick:%d" % id, 0, "back")
			var lead := _small_button("NET_MAKE_LEADER", _on_make_leader.bind(id), "lead:%d" % id)
			kick.custom_minimum_size.y = 34
			lead.custom_minimum_size.y = 34
			col.add_child(_row([_spacer(), kick, lead], 8))
		list.add_child(card)

	if leader:
		if Net.has_coop_save():
			_continue = CheckButton.new()
			_continue.text = tr("NET_CONTINUE_FMT") % Net.coop_save_room()
			_continue.button_pressed = _continue_on
			_continue.add_theme_font_override("font", UIStyle.mono(true))
			_continue.add_theme_font_size_override("font_size", 15)
			for c in ["font_color", "font_hover_color", "font_focus_color"]:
				_continue.add_theme_color_override(c, UIStyle.BONE)
			for c in ["font_pressed_color", "font_hover_pressed_color", "font_hover_pressed_color"]:
				_continue.add_theme_color_override(c, UIStyle.AMBER)
			# Тёмная подложка: тема проекта красит кнопки янтарём, и янтарный
			# текст на нём не читается.
			var cb := StyleBoxFlat.new()
			cb.bg_color = Color(0.1, 0.09, 0.07, 0.9)
			cb.border_color = Color(UIStyle.BONE, 0.2)
			cb.set_border_width_all(1)
			cb.content_margin_left = 10
			cb.content_margin_right = 8
			cb.content_margin_top = 4
			cb.content_margin_bottom = 4
			var cbh: StyleBoxFlat = cb.duplicate()
			cbh.border_color = UIStyle.AMBER
			cbh.set_border_width_all(2)
			for st in ["normal", "pressed", "disabled"]:
				_continue.add_theme_stylebox_override(st, cb)
			for st in ["hover", "hover_pressed", "focus"]:
				_continue.add_theme_stylebox_override(st, cbh)
			_continue.custom_minimum_size.y = 36
			_continue.toggled.connect(func(on): _continue_on = on)
			_continue.set_meta("fk", "continue")
			_fk["continue"] = _continue
			_my_box.add_child(_continue)
	var lv := _button("NET_ROOM_LEAVE", _on_leave_room, true, "back", 19)
	lv.set_meta("fk", "leave_room")
	_fk["leave_room"] = lv
	lv.size_flags_horizontal = 0
	lv.custom_minimum_size.x = _btn_w(tr("NET_ROOM_LEAVE"), 16)
	if leader:
		_start = _button("NET_START", _on_start, false, "confirm", 24)
		_start.custom_minimum_size.y = 48
		_start.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_start.set_meta("fk", "start")
		_fk["start"] = _start
		_my_box.add_child(_row([_start, lv]))
		_my_box.add_child(_label(tr("NET_START_HINT_SHORT"), 15, UIStyle.BONE_DIM))
	else:
		_my_box.add_child(_label(tr("NET_WAIT_LEADER"), 18, UIStyle.AMBER, true))
		_my_box.add_child(lv)


func _on_kick(pid: int) -> void:
	Net.kick(pid)


func _on_make_leader(pid: int) -> void:
	Net.make_leader(pid)


func _on_start() -> void:
	if not Net.is_leader():
		return
	var cont := _continue != null and is_instance_valid(_continue) and _continue.button_pressed
	Net.host_start(cont)


func _on_leave_room() -> void:
	_set_status("", false)
	Net.leave_room()


# ------------------------------------------------------------ лобби: игроки без комнаты

func _free_players() -> Array:
	var out := []
	for id in _sorted(Net.players.keys()):
		if int(Net.players[id].get("room", -1)) < 0:
			out.append(id)
	return out


func _build_free() -> void:
	var free := _free_players()
	# Полоса растёт до двух строк, остальное прокручивается.
	(_free_box.get_parent() as Control).custom_minimum_size.y = 46.0 if free.size() <= 1 else 92.0
	_free_title.text = "› " + (tr("NET_FREE_PLAYERS_FMT") % free.size()).to_upper()
	if free.is_empty():
		_free_box.add_child(_label(tr("NET_NO_FREE_PLAYERS"), 16, UIStyle.BONE_DIM))
		return
	var my_r: Dictionary = Net.rooms.get(Net.my_room, {})
	var can_invite: bool = not my_r.is_empty() and not my_r["in_game"] and my_r["members"].size() < Net.MAX_PLAYERS
	for id in free:
		var name := Net.nick_of(id)
		if id == Net.my_id:
			name += "  " + tr("NET_HUD_YOU")
		var nl := _tag(name, 18, UIStyle.BONE, true)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nl.clip_text = true
		nl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var pl := _ping_label(id)
		pl.custom_minimum_size.x = 140
		# Кнопки справа в колонке постоянной ширины, чтобы пинги стояли ровно.
		var acts := HBoxContainer.new()
		acts.add_theme_constant_override("separation", 10)
		acts.alignment = BoxContainer.ALIGNMENT_END
		acts.custom_minimum_size.x = 420
		if id != Net.my_id:
			if can_invite:
				acts.add_child(_small_button("NET_INVITE_BTN", _on_invite.bind(id), "invite:%d" % id, 150))
			if Net.is_server_owner():
				acts.add_child(_move_picker(id))
		var row := _row([nl, pl, acts], 14)
		row.custom_minimum_size.y = 40
		_free_box.add_child(row)


func _on_invite(pid: int) -> void:
	Net.invite(pid)
	_set_status(tr("NET_INVITE_SENT_FMT") % Net.nick_of(pid), false)


## «Перенести в…»: список комнат (и лобби), выбор сразу переносит игрока.
func _move_picker(pid: int) -> OptionButton:
	var o := OptionButton.new()
	o.custom_minimum_size = Vector2(250, 38)
	o.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	o.fit_to_longest_item = false
	o.clip_text = true
	o.add_theme_font_override("font", UIStyle.mono(true))
	o.add_theme_font_size_override("font_size", 16)
	for c in ["font_color", "font_focus_color", "font_pressed_color"]:
		o.add_theme_color_override(c, UIStyle.BONE)
	o.add_theme_color_override("font_hover_color", UIStyle.AMBER)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.09, 0.07, 0.95)
	sb.border_color = Color(UIStyle.AMBER, 0.6)
	sb.set_border_width_all(1)
	sb.content_margin_left = 10
	sb.content_margin_right = 8
	for s in ["normal", "pressed"]:
		o.add_theme_stylebox_override(s, sb)
	var sbh: StyleBoxFlat = sb.duplicate()
	sbh.bg_color = Color(0.2, 0.15, 0.08, 0.95)
	sbh.border_color = UIStyle.AMBER
	sbh.set_border_width_all(2)
	o.add_theme_stylebox_override("hover", sbh)
	o.add_theme_stylebox_override("focus", sbh)
	var pop := o.get_popup()
	pop.add_theme_font_override("font", UIStyle.mono(true))
	pop.add_theme_font_size_override("font_size", 18)
	o.add_item(tr("NET_MOVE_TO"), -2)
	var cur := int(Net.players.get(pid, {}).get("room", -1))
	if cur >= 0:
		o.add_item(tr("NET_MOVE_LOBBY"), -1)
	for rid in _sorted(Net.rooms.keys()):
		if rid == cur:
			continue
		var r: Dictionary = Net.rooms[rid]
		var label := "%s  %d/%d" % [str(r["name"]), r["members"].size(), Net.MAX_PLAYERS]
		if rid == Net.my_room:
			label += "  " + tr("NET_MY_ROOM_TAG")
		o.add_item(label, rid)
		if r["in_game"] or r["members"].size() >= Net.MAX_PLAYERS:
			o.set_item_disabled(o.item_count - 1, true)
	o.select(0)
	o.item_selected.connect(func(idx: int):
		var rid := o.get_item_id(idx)
		o.select(0)
		if rid != -2:
			Net.move_player(pid, rid)
			_dirty = true)
	o.set_meta("fk", "move:%d" % pid)
	_fk["move:%d" % pid] = o
	_pickers.append(o)
	return o


# ------------------------------------------------------------ выделенный сервер

func _build_all_players() -> void:
	_my_box.add_child(_section(tr("NET_ALL_PLAYERS_FMT") % Net.players.size()))
	var ms := _scroll(100)
	_my_box.add_child(ms[0])
	var list: VBoxContainer = ms[1]
	if Net.players.is_empty():
		list.add_child(_label(tr("NET_NO_PLAYERS"), 16, UIStyle.BONE_DIM))
		return
	for id in _sorted(Net.players.keys()):
		var card := _card(false)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 2)
		card.add_child(col)
		var nl := _tag(Net.nick_of(id), 19, UIStyle.BONE, true)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_child(_row([nl, _ping_label(id)]))
		var rid := int(Net.players[id].get("room", -1))
		var where := tr("NET_IN_ROOM_FMT") % Net.room_name(rid) if rid >= 0 else tr("NET_IN_LOBBY")
		var wl := _tag(where, 16, UIStyle.BONE_DIM)
		wl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var row := _row([wl])
		if rid < 0 or not Net.rooms.get(rid, {}).get("in_game", false):
			row.add_child(_move_picker(id))
		col.add_child(row)
		list.add_child(card)


# ------------------------------------------------------------ приглашение

func _on_invited(rid: int, room_name: String, from_nick: String) -> void:
	if _page != "lobby" or rid == Net.my_room:
		return
	_close_invite()
	_invite_rid = rid
	_invite_layer = Control.new()
	_invite_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_invite_layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_invite_layer.add_child(dim)
	var w := 620.0
	var p := OsdPanel.new("CH-07", "NET_INVITE_TITLE")
	p.custom_minimum_size = Vector2(w, 0)
	p.anchor_left = 0.5
	p.anchor_right = 0.5
	p.anchor_top = 0.5
	p.anchor_bottom = 0.5
	p.offset_left = -w * 0.5
	p.offset_right = w * 0.5
	p.offset_top = -120
	p.offset_bottom = 120
	_invite_layer.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	p.add_child(v)
	var text := _label(tr("NET_INVITE_FMT") % [from_nick, room_name], 22, UIStyle.BONE, true)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(text)
	if Net.my_room >= 0:
		var note := _label(tr("NET_INVITE_SWITCH_NOTE"), 16, UIStyle.BONE_DIM)
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(note)
	var yes := _button("NET_ROOM_ENTER", func():
		var r := _invite_rid
		_close_invite()
		if Net.rooms.has(r):
			Net.join_room(r), false, "confirm", 22)
	var no := _button("NET_INVITE_NO", _close_invite, true, "back", 22)
	yes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	no.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(_row([yes, no], 16))
	p.open()
	yes.grab_focus.call_deferred()


func _close_invite() -> void:
	_invite_rid = -1
	if _invite_layer and is_instance_valid(_invite_layer):
		_invite_layer.queue_free()
	_invite_layer = null


# ------------------------------------------------------------ выход

func _on_disconnect() -> void:
	var was_dedicated := Net.dedicated
	Net.leave("", false)
	if was_dedicated:
		Net.dedicated = false
	if _page != "connect":
		_show_connect()


# ------------------------------------------------------------ события сети

func _on_lobby() -> void:
	if _page == "lobby" and Net.in_room:
		_refresh()


func _on_state() -> void:
	match Net.state:
		Net.State.LOBBY:
			if _page != "lobby":
				_show_lobby()
		Net.State.OFFLINE:
			_busy = false
			if _page == "lobby":
				_show_connect()
			if Net.notice != "":
				_set_status(Net.notice, Net.notice_is_error)
				Net.notice = ""


func _on_status(text: String, error: bool) -> void:
	if error:
		_busy = false
	_set_status(text, error)


func _unhandled_input(event: InputEvent) -> void:
	if not (event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel")):
		return
	get_viewport().set_input_as_handled()
	var fo := get_viewport().gui_get_focus_owner()
	if _invite_layer and is_instance_valid(_invite_layer):
		_close_invite()
	elif fo is LineEdit and _page == "lobby":
		fo.release_focus()
	elif _page == "lobby":
		# Хозяин сервера выключает его для всех: Esc нужно нажать дважды.
		if Net.is_server_owner() and _t - _esc_t > 3.0:
			_esc_t = _t
			_set_status(tr("NET_ESC_AGAIN_STOP"), true)
			return
		_on_disconnect()
	else:
		_on_back()
