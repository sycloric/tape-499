extends RefCounted
## Админ-панель с настоящими командами (без тестовых) поверх игры: все вкладки
## и консоль «door 120», «god», «spawn rage», «solutions».

func _key(code: Key, pressed := true) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = pressed
	Input.parse_input_event(ev)


func run(s) -> void:
	var tree: SceneTree = s.get_tree()
	await s.wait(0.3)
	Settings.set_value("admin_panel", true, false)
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
	AdminAccess.recheck()
	p.open()
	await s.wait(0.8)
	print("OPEN ", p.is_open(), " cmds ", AdminRegistry.all().size())
	for i in 6:
		p._tabbar.current_tab = i
		await s.wait(0.4)
		await s.shot("real_tab%d" % i)
	p.run_text("god")
	p.run_text("door 120")
	await s.wait(2.0)
	p.run_text("solutions on")
	p.run_text("spawn rage")
	await s.wait(1.5)
	await s.shot("real_console")
	p.run_text("give coins 500")
	await s.wait(0.5)
	print("COINS ", Game.money, " ROOM ", Game.room, " GOD ", AdminState.god)
	p.close()
	await s.wait(1.0)
	_key(KEY_INSERT, true); await tree.process_frame; _key(KEY_INSERT, false)
	await s.wait(0.6)
	print("INSERT reopen ", p.is_open())
	p.close()
	await s.wait(1.5)
	await s.shot("real_closed")
	Settings.set_value("admin_panel", false, false)
