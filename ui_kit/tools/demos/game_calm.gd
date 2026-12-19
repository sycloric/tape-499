extends RefCounted
## Демо: настоящая игра в щадящем режиме — тревога перед монстром (лампы),
## полоса предупреждения, перемотка (неверная дверь). Ищем ошибки скриптов
## и снимаем кадры.

func run(s) -> void:
	var st: Node = s.get_node("/root/Settings")
	var calm := true
	for a in OS.get_cmdline_user_args():
		if a == "--normal":
			calm = false
	st.set_value("reduce_flashing", calm)
	var tag := "calm" if calm else "normal"
	var gm: Node = s.get_node("/root/Game")
	gm.cutscenes_seen = ["intro", "zone_1", "zone_2", "zone_3", "zone_4"]
	gm.room = 0
	var g: Node = load("res://scenes/game/game.tscn").instantiate()
	s.add_child(g)
	await s.wait(6.0)
	await s.shot("game_%s_0_idle" % tag)
	g.hud.flash_message("WRONG_DOOR")
	g.vhs.rewind = 1.0
	await s.wait(0.15)
	await s.shot("game_%s_1_rewind_banner" % tag)
	g.vhs.rewind = 0.0
	for c in g.gen.chambers:
		for l in c.lamps:
			l.hard_flicker(3.0)
	await s.wait(0.5)
	var e := []
	for l in g.current.lamps:
		if l.light:
			e.append(snappedf(l.light.light_energy, 0.01))
	print("LAMP ENERGY during warning (normal 1.35): ", e)
	await s.shot("game_%s_2_lamps_warning" % tag)
	await s.wait(1.0)
	await s.shot("game_%s_3_lamps_warning" % tag)
	await s.wait(2.5)
	st.set_value("reduce_flashing", false)
	print("GAME CALM DEMO OK")
