extends Node3D
## Экран «Онлайн»: ник, создать комнату на порту, подключиться по IP и порту
## (Radmin VPN), а потом лобби: список игроков, пинг, у хоста — «Начать забег»
## и «Продолжить сохранение». Фон — та же пустая комната, что в главном меню.

const PANEL_W := 640.0

var _cam: Camera3D
var _gen: LevelGenerator
var _t := 0.0
var _root: Control
var _panel: OsdPanel
var _page := ""
var _status: Label
var _nick: LineEdit
var _port_host: LineEdit
var _ip: LineEdit
var _port_join: LineEdit
var _players: VBoxContainer
var _continue: CheckButton
var _start: OsdButton
var _busy := false
var _count: Label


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
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)
	add_child(VhsLayer.new())
	Audio.music("menu", 2.0)
	Net.roster_changed.connect(_on_roster)
	Net.state_changed.connect(_on_state)
	Net.status_changed.connect(_on_status)
	if Net.in_room:
		_show_lobby()
	else:
		_show_connect()
	if Net.notice != "":
		_set_status(Net.notice, Net.notice_is_error)
		Net.notice = ""


func _exit_tree() -> void:
	if Net.roster_changed.is_connected(_on_roster):
		Net.roster_changed.disconnect(_on_roster)
	if Net.state_changed.is_connected(_on_state):
		Net.state_changed.disconnect(_on_state)
	if Net.status_changed.is_connected(_on_status):
		Net.status_changed.disconnect(_on_status)


func _process(delta: float) -> void:
	_t += delta
	var room := _gen.chambers[0]
	_cam.rotation.y = sin(_t * 0.04) * 0.5 + PI * 0.12
	_cam.rotation.x = sin(_t * 0.11) * 0.03 - 0.02
	_cam.position.x = room.x1 - 2.5 + sin(_t * 0.05) * 1.2


# ------------------------------------------------------------ общие детали

func _new_panel(chapter: String, header: String) -> VBoxContainer:
	if _panel and is_instance_valid(_panel):
		_panel.queue_free()
	_panel = OsdPanel.new(chapter, header)
	_panel.custom_minimum_size = Vector2(PANEL_W, 0)
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 0.5
	_panel.anchor_bottom = 0.5
	_panel.offset_left = -PANEL_W * 0.5
	_panel.offset_right = PANEL_W * 0.5
	_panel.offset_top = -348
	_panel.offset_bottom = 348
	_root.add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_panel.add_child(v)
	_panel.open()
	return v


func _label(text: String, size := 15, col := UIStyle.BONE, bold := false) -> Label:
	var l := UIStyle.osd_label(text, size, col, bold)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 40
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func _section(text: String) -> Label:
	var l := UIStyle.osd_label("› " + text.to_upper(), 15, UIStyle.AMBER, true)
	return l


func _edit(text: String, placeholder: String, w := 0.0) -> LineEdit:
	var e := LineEdit.new()
	e.text = text
	e.placeholder_text = placeholder
	e.add_theme_font_size_override("font_size", 17)
	e.custom_minimum_size = Vector2(w, 38)
	if w <= 0.0:
		e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return e


func _button(key: String, cb: Callable, quiet := false, sound := "click") -> OsdButton:
	var b := OsdButton.new(tr(key))
	b.font_size = 20
	b.quiet = quiet
	b.press_sound = sound
	b.custom_minimum_size = Vector2(0, 40)
	b.pressed.connect(cb)
	return b


func _row(children: Array) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	for c in children:
		h.add_child(c)
	return h


func _gap(h := 6.0) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = h
	return c


func _set_status(text: String, error := false) -> void:
	if _status and is_instance_valid(_status):
		_status.text = text
		_status.add_theme_color_override("font_color", UIStyle.SIGNAL_RED if error else UIStyle.PHOSPHOR)


# ------------------------------------------------------------ подключение

func _show_connect() -> void:
	_page = "connect"
	var v := _new_panel("CH-05", "NET_TITLE")
	v.add_child(_label(tr("NET_INTRO"), 16, UIStyle.BONE_DIM))
	_nick = _edit(Net.nick, tr("NET_NICK_PLACEHOLDER"))
	_nick.max_length = 16
	v.add_child(_row([_label(tr("NET_NICK"), 15, UIStyle.BONE, true), _nick]))
	(v.get_child(v.get_child_count() - 1).get_child(0) as Label).size_flags_horizontal = 0
	(v.get_child(v.get_child_count() - 1).get_child(0) as Label).custom_minimum_size.x = 120

	v.add_child(_gap())
	v.add_child(_section(tr("NET_HOST_SECTION")))
	_port_host = _edit(str(Net.host_port), "7777", 110)
	var host_btn := _button("NET_CREATE", _on_host, false, "confirm")
	host_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pl := _label(tr("NET_PORT"), 15)
	pl.size_flags_horizontal = 0
	pl.custom_minimum_size.x = 120
	v.add_child(_row([pl, _port_host, host_btn]))
	var radmin := Net.radmin_address()
	var ip_text := tr("NET_YOUR_IP_FMT") % radmin if radmin != "" else tr("NET_NO_RADMIN")
	var ip_label := _label(ip_text, 16, UIStyle.PHOSPHOR if radmin != "" else UIStyle.AMBER)
	var others := Net.local_addresses()
	if radmin == "" and not others.is_empty():
		ip_label.text += "\n" + tr("NET_OTHER_IPS_FMT") % ", ".join(others)
	v.add_child(ip_label)

	v.add_child(_gap())
	v.add_child(_section(tr("NET_JOIN_SECTION")))
	_ip = _edit(Net.last_ip, "26.123.45.67")
	_port_join = _edit(str(Net.last_port), "7777", 110)
	var join_btn := _button("NET_JOIN", _on_join, false, "confirm")
	join_btn.custom_minimum_size.x = 190
	v.add_child(_row([_ip, _port_join, join_btn]))
	_ip.text_submitted.connect(func(_t): _on_join())

	_status = _label("", 15, UIStyle.PHOSPHOR, true)
	v.add_child(_status)
	v.add_child(_label(tr("NET_FIREWALL_HINT"), 15, UIStyle.BONE_DIM))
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
	var err := Net.host(port)
	if err != "":
		_set_status(err, true)
		return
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
	if _port_host and _port_host.text.strip_edges().is_valid_int():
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


# ------------------------------------------------------------ лобби

func _show_lobby() -> void:
	_busy = false
	_page = "lobby"
	var v := _new_panel("CH-06", "NET_LOBBY")
	if Net.is_host():
		var ip := Net.radmin_address()
		if ip == "":
			var all := Net.local_addresses()
			ip = all[0] if not all.is_empty() else "127.0.0.1"
		var addr := "%s:%d" % [ip, Net.host_port]
		var al := _label(tr("NET_ADDR_FMT") % addr, 17, UIStyle.PHOSPHOR, true)
		var copy := _button("NET_COPY", func():
			DisplayServer.clipboard_set(addr)
			_set_status(tr("NET_COPIED"), false), true)
		copy.size_flags_horizontal = 0
		copy.custom_minimum_size.x = 170
		v.add_child(_row([al, copy]))
		v.add_child(_label(tr("NET_ADDR_HINT"), 15, UIStyle.BONE_DIM))
	else:
		v.add_child(_label(tr("NET_HOST_ADDR_FMT") % ("%s:%d" % [Net.last_ip, Net.last_port]), 16, UIStyle.PHOSPHOR, true))
	v.add_child(_gap())
	_count = _section(tr("NET_PLAYERS_FMT") % [Net.peers.size(), Net.MAX_PLAYERS])
	v.add_child(_count)
	_players = VBoxContainer.new()
	_players.add_theme_constant_override("separation", 4)
	_players.custom_minimum_size.y = 4 * 34
	v.add_child(_players)
	v.add_child(_gap())
	if Net.is_host():
		_continue = null
		if Net.has_coop_save():
			_continue = CheckButton.new()
			_continue.text = tr("NET_CONTINUE_FMT") % Net.coop_save_room()
			_continue.button_pressed = true
			_continue.add_theme_font_override("font", UIStyle.mono())
			_continue.add_theme_font_size_override("font_size", 15)
			v.add_child(_continue)
		_start = _button("NET_START", _on_start, false, "confirm")
		_start.font_size = 26
		_start.custom_minimum_size.y = 48
		v.add_child(_start)
		v.add_child(_label(tr("NET_START_HINT"), 15, UIStyle.BONE_DIM))
	else:
		v.add_child(_label(tr("NET_WAIT_HOST"), 16, UIStyle.AMBER, true))
	_status = _label("", 15, UIStyle.PHOSPHOR, true)
	v.add_child(_status)
	v.add_child(_button("NET_LEAVE", _on_leave, true, "back"))
	_fill_players()
	if _start:
		_start.grab_focus()


func _fill_players() -> void:
	if not is_instance_valid(_players):
		return
	for c in _players.get_children():
		c.queue_free()
	if _count and is_instance_valid(_count):
		_count.text = "› " + (tr("NET_PLAYERS_FMT") % [Net.peers.size(), Net.MAX_PLAYERS]).to_upper()
	var ids := Net.peers.keys()
	ids.sort()
	for i in ids.size():
		var id: int = ids[i]
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		var sw := ColorRect.new()
		sw.color = Net.player_color(id)
		sw.custom_minimum_size = Vector2(12, 12)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(sw)
		var name := "%02d  %s" % [i + 1, Net.nick_of(id)]
		if id == 1:
			name += "  " + tr("NET_HOST_TAG")
		if id == Net.my_id:
			name += "  " + tr("NET_HUD_YOU")
		var nl := UIStyle.osd_label(name, 20, UIStyle.BONE, true)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(nl)
		var ping := int(Net.peers[id].get("ping", 0))
		var pt := "—" if id == 1 else tr("NET_PING_FMT") % ping
		var pcol := UIStyle.PHOSPHOR if ping < 80 else (UIStyle.AMBER if ping < 160 else UIStyle.SIGNAL_RED)
		h.add_child(UIStyle.osd_label(pt, 16, pcol if id != 1 else UIStyle.BONE_DIM))
		_players.add_child(h)


func _on_start() -> void:
	if not Net.is_host():
		return
	var cont := _continue != null and is_instance_valid(_continue) and _continue.button_pressed
	Net.host_start(cont)


func _on_leave() -> void:
	Net.leave("", false)
	_show_connect()


# ------------------------------------------------------------ события сети

func _on_roster() -> void:
	if _page == "lobby":
		# Заголовок с числом игроков тоже обновляем.
		if not Net.in_room:
			return
		_fill_players()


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
					_set_status(Net.notice, true)
					Net.notice = ""


func _on_status(text: String, error: bool) -> void:
	if error:
		_busy = false
	_set_status(text, error)


func _unhandled_input(event: InputEvent) -> void:
	if not (event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel")):
		return
	get_viewport().set_input_as_handled()
	if _page == "lobby":
		_on_leave()
	else:
		_on_back()
