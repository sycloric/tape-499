extends RefCounted
## Демо экрана инвентаря: полная сумка и полупустая.

func _bag(items: Array) -> void:
	for i in Game.BAG_SIZE:
		Game.bag[i] = items[i] if i < items.size() else null


func run(s) -> void:
	s.fake_bg()
	Game.room = 142
	Game.money = 135
	Game.health = 72.0
	Game.flashlight_charge = 64.0
	Game.flashlight_pro = false
	_bag([{"id": "lockpick", "value": 2.0}, {"id": "battery", "value": 3.0}, {"id": "vitamins", "value": 1.0},
		{"id": "nvg", "value": 18.0}, {"id": "key", "value": 1.0}])
	var inv := InventoryScreen.open(s.get_tree(), 1)
	inv.capture_mouse_on_close = false
	await s.wait(1.5)
	await s.shot("inv_full")
	inv._select(4)
	await s.wait(0.6)
	await s.shot("inv_full_sel")
	inv.close()
	await s.wait(0.5)

	Game.room = 37
	Game.money = 20
	Game.health = 24.0
	Game.flashlight_charge = 12.0
	Game.flashlight_pro = true
	_bag([{"id": "battery", "value": 1.0}, null, {"id": "lockpick", "value": 3.0}])
	var inv2 := InventoryScreen.toggle(s.get_tree(), 0)
	inv2.capture_mouse_on_close = false
	await s.wait(1.0)
	await s.shot("inv_half")
	inv2._select(2)
	await s.wait(0.5)
	await s.shot("inv_half_empty")
	# Живое обновление: подобрали монеты и отмычку.
	Game.add_money(40)
	Game.add_item("vitamins")
	await s.wait(0.8)
	await s.shot("inv_half_update")
	InventoryScreen.toggle(s.get_tree())
	await s.wait(0.4)
