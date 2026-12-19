extends RefCounted
## Демо админ-панели: все вкладки, поиск, подтверждение опасной команды,
## консоль с журналом, пустое состояние. Кадр: --frame=16:9 (по умолчанию 4:3).
## Команды — фальшивые, из ui_kit/tools/demos/cmd_demo.gd.

func run(s) -> void:
	var frame := "4:3"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--frame="):
			frame = a.substr(8)
	Settings.set_value("frame", frame, false)
	var tag := "43" if frame == "4:3" else "169"
	if DisplayServer.window_get_size().y > 1000:
		tag += "_2k"
	s.fake_bg()
	load("res://ui_kit/tools/demos/cmd_demo.gd").register_all()
	AdminPanel.clear_log()
	var p := AdminPanel.new()
	p.require_access = false
	s.add_child(p)
	await s.wait(0.2)
	p.open()
	await s.wait(1.0)
	await s.shot("adm_%s_t1_player" % tag)
	for i in range(1, AdminRegistry.TABS.size()):
		p._tabbar.current_tab = i
		await s.wait(0.35)
		await s.shot("adm_%s_t%d_%s" % [tag, i + 1, AdminRegistry.TABS[i]])
	# Поиск по всем вкладкам.
	p._search.text = "mon" if TranslationServer.get_locale() == "en" else "монстр"
	p._on_search(p._search.text)
	await s.wait(0.3)
	await s.shot("adm_%s_search" % tag)
	p._search.text = "zzzq"
	p._on_search(p._search.text)
	await s.wait(0.2)
	await s.shot("adm_%s_search_none" % tag)
	p._search.text = ""
	p._on_search("")
	# Опасная команда: первое нажатие взводит «ТОЧНО?».
	p._tabbar.current_tab = 0
	await s.wait(0.3)
	for r in p._rows:
		if r.cmd["id"] == "player.kill":
			r._btn.grab_focus()
			r.activate()
	await s.wait(0.3)
	await s.shot("adm_%s_danger_armed" % tag)
	await s.wait(3.2)
	# Консоль.
	p._cmd.grab_focus()
	for line in ["god", "door 120", "give coins 500", "speed abc", "spawn rag", "nothing here", "help monst"]:
		p.run_text(line)
		await s.wait(0.08)
	p._cmd.text = "noclip on"
	await s.wait(0.5)
	await s.shot("adm_%s_console" % tag)
	# Пауза в шапке и наведение.
	p._pause_tg.button_pressed = true
	p._tabbar.current_tab = 2
	await s.wait(0.3)
	p._rows[0]._num.grab_focus()
	await s.wait(0.4)
	await s.shot("adm_%s_paused_items" % tag)
	print("PAUSED ", s.get_tree().paused)
	p._pause_tg.button_pressed = false
	print("UNPAUSED ", s.get_tree().paused)
	print("STATE god=", AdminRegistry.get_cmd("player.god")["get"].call())
	# Свёрнутая панель (H): только шапка, журнал и консоль.
	p.set_collapsed(true)
	await s.wait(0.4)
	await s.shot("adm_%s_collapsed" % tag)
	p.set_collapsed(false)
	await s.wait(0.2)
	# Закрыть и снова открыть.
	p.close()
	await s.wait(0.5)
	print("CLOSED visible=", p.visible, " open=", p.is_open())
	# Пустое состояние (нет ни одного провайдера).
	AdminRegistry._cmds.clear()
	AdminRegistry._by_id.clear()
	p.open()
	await s.wait(0.8)
	await s.shot("adm_%s_empty" % tag)
