extends RefCounted
## Проверка: фокус по кругу (вверх/вниз), Esc закрывает окна, пауза по Esc.

func _key(s, action: String) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	Input.parse_input_event(e)
	await s.wait(0.05)
	var r := InputEventAction.new()
	r.action = action
	r.pressed = false
	Input.parse_input_event(r)
	await s.wait(0.12)


func _focus(s) -> String:
	var f: Control = s.get_viewport().gui_get_focus_owner()
	return f.text if f is Button else str(f)


func run(s) -> void:
	Game.checkpoint = {"room": 7}
	Game.run_finished = false
	var m: Node = load("res://scenes/menu/main_menu.tscn").instantiate()
	s.add_child(m)
	await s.wait(1.5)
	print("NAV start ", _focus(s))
	await _key(s, "ui_up")
	print("NAV up-wrap ", _focus(s))
	await _key(s, "ui_down")
	print("NAV down-wrap ", _focus(s))
	await _key(s, "ui_down")
	await _key(s, "ui_down")
	print("NAV down x2 ", _focus(s))
	await _key(s, "ui_accept")
	await s.wait(0.6)
	print("NAV settings open ", m._settings != null, " focus ", _focus(s))
	await _key(s, "pause")
	await s.wait(0.5)
	print("NAV settings closed ", m._settings == null, " focus ", _focus(s))
	await _key(s, "ui_down")
	await _key(s, "ui_accept")
	await s.wait(0.6)
	print("NAV credits open ", m._credits != null, " focus ", _focus(s))
	await _key(s, "pause")
	await s.wait(0.5)
	print("NAV credits closed ", m._credits == null, " focus ", _focus(s))
	m.queue_free()
	await s.wait(0.3)
	var p := PauseMenu.new()
	s.add_child(p)
	await s.wait(0.2)
	await _key(s, "pause")
	print("NAV pause open ", p.is_open(), " paused ", s.get_tree().paused, " focus ", _focus(s))
	await _key(s, "ui_up")
	print("NAV pause up-wrap ", _focus(s))
	await _key(s, "ui_down")
	await _key(s, "ui_down")
	await _key(s, "ui_accept")
	await s.wait(0.6)
	await s.shot("nav_pause_settings")
	print("NAV pause settings ", p._settings != null)
	await _key(s, "pause")
	await s.wait(0.5)
	print("NAV pause settings closed ", p._settings == null, " still open ", p.is_open(), " focus ", _focus(s))
	await _key(s, "pause")
	await s.wait(0.3)
	print("NAV pause resumed ", not p.is_open(), " paused ", s.get_tree().paused, " root vis ", p._root.visible)
