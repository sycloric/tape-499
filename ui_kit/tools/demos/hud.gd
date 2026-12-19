extends RefCounted
## Демо HUD «NIGHT SHIFT OSD»: подсказка, ранение, выносливость, сообщения,
## сохранение, заставка зоны, тревога, Ярость, подсказка управления.

func run(s) -> void:
	s.fake_bg()
	Game.money = 128
	Game.flashlight_charge = 70.0
	Game.add_item("lockpick")
	Game.set_item_value(0, 2.0)
	Game.add_item("battery")
	Game.add_item("battery")
	Game.add_item("nvg", 18.0)
	Game.add_item("vitamins")
	var hud := GameHud.new()
	s.add_child(hud)
	var vhs := VhsLayer.new()
	s.add_child(vhs)
	if OS.get_cmdline_user_args().has("--novhs"):
		Settings.set_value("vhs", false, false)
	else:
		Settings.set_value("vhs", true, false)
	await s.wait(0.3)
	hud.show_door(42)
	hud.set_objective("OBJ_LOCKED")
	await s.wait(1.2)
	await s.shot("hud_01_idle")

	hud.set_prompt(s.tr("ACT_OPEN_DOOR_FMT") % 43)
	hud.hotbar.select_slot(1)
	Game.add_money(7)
	hud.toast(s.tr("TOAST_MONEY_FMT") % 7)
	hud.toast(s.tr("TOAST_BAG_FULL"))
	hud.toast(s.tr("TOAST_GOT_FMT") % s.tr("ITEM_LOCKPICK"))
	await s.wait(0.12)
	await s.shot("hud_02_prompt_anim")
	await s.wait(0.6)
	await s.shot("hud_03_prompt")

	Game.set_health(28.0)
	hud._vitals.stamina = 0.18
	hud._vitals.exhausted = true
	hud.show_saved()
	hud.set_prompt(s.tr("ACT_LEAVE_WARDROBE"))
	hud.hotbar.select_slot(3)
	await s.wait(0.9)
	await s.shot("hud_04_hurt")

	hud.set_prompt("")
	hud.show_title(s.tr("ZONE_FMT") % 2, s.tr("ZONE_1"))
	await s.wait(0.2)
	await s.shot("hud_05_title_tear")
	await s.wait(1.0)
	await s.shot("hud_06_title")
	await s.wait(3.0)

	hud.set_rage(0.8)
	hud.flash_message("HIDE_NOW")
	await s.wait(0.7)
	await s.shot("hud_07_warn_rage")
	hud.set_rage(0.0)
	Game.set_health(100.0)
	hud._vitals.stamina = 1.0
	hud._vitals.exhausted = false
	await s.wait(2.5)

	hud._help.reset_size()
	hud._help.open()
	hud.set_prompt("[E] " + s.tr("ACT_LOCKED_KEY") + " — " + s.tr("OBJ_LOCKED"))
	hud.hotbar.select_slot(0)
	await s.wait(0.9)
	await s.shot("hud_08_help_longprompt")

	var lp := LockpickGame.new()
	s.add_child(lp)
	await s.wait(0.5)
	await s.shot("pick_01")
	lp._set_pins[0] = true
	lp._pin = 1
	lp._tension = 0.7
	lp._new_pin()
	await s.wait(0.4)
	await s.shot("pick_02")
	lp._end(true, true)
	await s.wait(0.2)
	await s.shot("pick_03_ok")
