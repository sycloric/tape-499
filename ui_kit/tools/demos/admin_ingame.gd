extends RefCounted
## Админ-панель поверх настоящей игры: строка в настройках, установка через
## AdminAccess.install(), открытие клавишей Insert, ввод не доходит до игры,
## закрытие возвращает захват мыши, смена сцены закрывает панель.

func _key(code: Key, pressed := true) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = pressed
	Input.parse_input_event(ev)


func _tap(s, code: Key) -> void:
	_key(code, true)
	await s.get_tree().process_frame
	_key(code, false)
	await s.get_tree().process_frame


func run(s) -> void:
	var tree: SceneTree = s.get_tree()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--frame="):
			Settings.set_value("frame", a.substr(8), false)
	print("ACCESS granted=", AdminAccess.granted(), " reason=", AdminAccess.reason(), " enabled=", AdminAccess.enabled())
	# 1) Строка «Админ-панель (Insert)» в настройках (вкладка «Игра»).
	s.fake_bg()
	var sm := SettingsMenu.new()
	s.root_ui.add_child(sm)
	sm.open()
	await s.wait(0.5)
	sm._tabs.current_tab = 3
	await s.wait(0.2)
	var scroll := sm._tabs.get_child(3) as ScrollContainer
	scroll.scroll_vertical = 10000
	await s.wait(0.4)
	await s.shot("admg_settings_row")
	var tg: CheckButton = sm._rows.get(AdminAccess.SETTING)
	print("SETTINGS row exists=", tg != null)
	tg.button_pressed = true
	await s.wait(0.2)
	print("SETTING admin_panel=", Settings.get_value("admin_panel"), " can_use=", AdminAccess.can_use())
	sm.queue_free()
	for c in s.root_ui.get_children():
		c.queue_free()

	# 2) Настоящая игра как текущая сцена (стенд остаётся рядом).
	load("res://ui_kit/tools/demos/cmd_demo.gd").register_all()
	Game._reset_run()
	Game.room = 0
	Game.cutscenes_seen = ["intro", "zone_1", "zone_2", "zone_3", "zone_4"]
	Game.checkpoint = Game._snapshot()
	var g: Node = (load(Game.GAME) as PackedScene).instantiate()
	tree.root.add_child(g)
	tree.current_scene = g
	AdminAccess.install(tree)
	await s.wait(4.0)
	var p := AdminPanel.instance()
	print("INSTALLED ", p != null, " parent=", p.get_parent().name if p else "-")
	print("MOUSE before ", Input.mouse_mode)
	await _tap(s, KEY_INSERT)
	await s.wait(0.8)
	print("OPEN ", p.is_open(), " mouse ", Input.mouse_mode, " paused ", tree.paused, " in_game ", AdminRegistry.game() != null)
	await s.shot("admg_game_player")
	# F (фонарик) не должен дойти до игры.
	var fl = g.player.get_node_or_null("Head/Camera3D/Flashlight")
	var was_on = fl.is_on if fl else null
	await _tap(s, KEY_F)
	await s.wait(0.1)
	print("FLASHLIGHT blocked ", (fl.is_on == was_on) if fl else "n/a")
	p.run_text("door 120")
	p.run_text("god")
	p.run_text("spawn rage")
	p._tabbar.current_tab = 3
	await s.wait(0.5)
	await s.shot("admg_game_monsters")
	await _tap(s, KEY_H)
	await s.wait(0.5)
	await s.shot("admg_game_collapsed")
	await _tap(s, KEY_H)
	await s.wait(0.3)
	p._tabbar.current_tab = 5
	await s.wait(0.3)
	for r in p._rows:
		if r.cmd["id"] == "run.restart":
			r.activate()
	await s.wait(0.3)
	await s.shot("admg_game_run_confirm")
	await _tap(s, KEY_INSERT)
	await s.wait(0.5)
	print("CLOSED open=", p.is_open(), " mouse ", Input.mouse_mode, " (captured=", Input.MOUSE_MODE_CAPTURED, ")")
	await s.shot("admg_game_closed")
	# Смена сцены при открытой панели: панель закрывается сама.
	await _tap(s, KEY_INSERT)
	await s.wait(0.5)
	Game.change_scene(Game.MENU, 0.05, 0.05)
	await s.wait(2.0)
	print("AFTER SCENE CHANGE open=", p.is_open(), " scene=", tree.current_scene.name)
	await _tap(s, KEY_INSERT)
	await s.wait(1.5)
	print("MENU open=", p.is_open(), " mouse ", Input.mouse_mode)
	await s.shot("admg_menu")
	Settings.set_value("admin_panel", false)
	AdminPanel.collapsed = false
	Game.safe_quit()
	await s.wait(5.0)
