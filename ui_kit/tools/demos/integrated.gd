extends RefCounted
## Проверка встройки: загрузка через TapeTransition, HUD в игре, Tab-инвентарь,
## окно магазина, экран смерти — на настоящей сцене игры.

func run(s) -> void:
	# Стенд не должен выгрузиться при смене сцены.
	s.get_tree().current_scene = null
	s.get_node("/root/Game").new_game()
	await s.wait(0.9)
	await s.shot("i1_loading")
	await s.wait(5.0)
	await s.shot("i2_game")
	var game: Node = s.get_tree().current_scene
	Game.add_money(135)
	Game.add_item("lockpick")
	Game.add_item("battery")
	await s.wait(0.5)
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_TAB
	ev.keycode = KEY_TAB
	ev.pressed = true
	Input.parse_input_event(ev)
	await s.wait(1.2)
	await s.shot("i3_inventory")
	var ev2 := ev.duplicate()
	Input.parse_input_event(ev2)
	await s.wait(1.0)
	var shop := ShopStand.new()
	game.add_child(shop)
	shop.global_position = Vector3(0, -50, 0)
	await s.wait(0.3)
	shop.open_panel()
	await s.wait(1.2)
	await s.shot("i4_shop")
	shop._panel.close()
	await s.wait(0.8)
	game.kill("rage")
	await s.wait(6.0)
	await s.shot("i5_death")
