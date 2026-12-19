extends RefCounted
## HUD поверх настоящей игры: смотрим на дверь (подсказка), ранение, сообщения.

func run(s) -> void:
	Game._reset_run()
	Game.room = 0
	Game.money = 42
	var g: Node = load(Game.GAME).instantiate()
	s.add_child(g)
	if OS.get_cmdline_user_args().has("--novhs"):
		Settings.set_value("vhs", false, false)
	await s.wait(5.0)
	var p: Node3D = g.player
	var d: Node3D = g.gen.chambers[0].exit_doors[0]
	p.global_position = d.global_position + d.global_transform.basis.z * 1.6 + Vector3(0, 0.05, 0)
	var dir: Vector3 = d.global_position + Vector3(0, 1.0, 0) - (p.global_position + Vector3(0, 1.6, 0))
	p.set_look(atan2(-dir.x, -dir.z), -0.15)
	await s.wait(1.0)
	await s.shot("game_01_prompt")
	Game.add_item("lockpick")
	Game.add_item("battery")
	Game.add_money(13)
	g.hud.toast(s.tr("TOAST_MONEY_FMT") % 13)
	Game.set_health(45.0)
	g.hud.show_saved()
	g.hud.hotbar.select_slot(1)
	await s.wait(0.8)
	await s.shot("game_02_hud")
	g.hud.flash_message("HIDE_ECHO")
	g.hud.set_rage(0.6)
	await s.wait(0.6)
	await s.shot("game_03_warn")
	g.queue_free()
	await s.wait(0.3)
