extends RefCounted
## Демо: живое главное меню, настройки (все вкладки), авторы.

func run(s) -> void:
	Game.checkpoint = {"room": 42}
	Game.run_finished = false
	Game.best_room = 120
	var m: Node = load("res://scenes/menu/main_menu.tscn").instantiate()
	s.add_child(m)
	await s.wait(0.55)
	await s.shot("mm_intro_mid")
	await s.wait(2.0)
	await s.shot("mm_menu")
	var b: Control = m._buttons[2]
	b.grab_focus()
	await s.wait(0.5)
	await s.shot("mm_menu_focus3")
	m.call("_open_settings")
	await s.wait(0.12)
	await s.shot("mm_settings_opening")
	await s.wait(0.6)
	var st: SettingsMenu = m._settings
	for i in 4:
		st._tabs.current_tab = i
		await s.wait(0.35)
		await s.shot("mm_settings_tab%d" % i)
	st._tabs.current_tab = 0
	await s.wait(0.2)
	(st._rows["render_scale"] as Control).grab_focus()
	await s.wait(0.4)
	await s.shot("mm_settings_focus")
	var sc: ScrollContainer = st._tabs.get_child(0)
	sc.scroll_vertical = 2000
	await s.wait(0.3)
	await s.shot("mm_settings_scrolled")
	m.call("_close_overlay")
	await s.wait(0.6)
	await s.shot("mm_menu_back")
	m.call("_open_credits")
	await s.wait(0.5)
	await s.shot("mm_credits_roll")
	await s.wait(1.8)
	await s.shot("mm_credits")
	m.call("_close_overlay")
	await s.wait(0.7)
	await s.shot("mm_after_credits")
