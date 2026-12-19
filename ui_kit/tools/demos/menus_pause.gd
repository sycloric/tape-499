extends RefCounted
## Демо: меню паузы поверх кадра игры и настройки из паузы.

func run(s) -> void:
	s.fake_bg()
	Game.room = 42
	Game.total_time = 754.4
	var p := PauseMenu.new()
	s.add_child(p)
	await s.wait(0.2)
	p.pause()
	await s.wait(0.12)
	await s.shot("pm_opening")
	await s.wait(0.8)
	await s.shot("pm_pause")
	p._buttons[2].grab_focus()
	await s.wait(0.4)
	await s.shot("pm_focus3")
	p._open_settings()
	await s.wait(0.7)
	p._settings._tabs.current_tab = 2
	await s.wait(0.3)
	await s.shot("pm_settings")
	p._settings.close()
	await s.wait(0.7)
	await s.shot("pm_back")
	print("open ", p.is_open())
	p.resume()
	await s.wait(0.3)
	print("open after resume ", p.is_open(), " paused ", s.get_tree().paused)
	await s.shot("pm_resumed")
