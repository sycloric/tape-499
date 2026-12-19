extends RefCounted
## Демо ночного магазина: обычный вид, выбор, нехватка монет/места, покупка.

func _bag(items: Array) -> void:
	for i in Game.BAG_SIZE:
		Game.bag[i] = items[i] if i < items.size() else null


func run(s) -> void:
	s.fake_bg()
	Game.flashlight_pro = false
	Game.money = 135
	_bag([{"id": "battery", "value": 2.0}, {"id": "lockpick", "value": 1.0}])
	var offers: Array[String] = ["lockpick", "nvg", "flashlight_pro"]
	var prices: Array[int] = [40, 80, 90]
	var p := ShopPanel.open(s.get_tree(), offers, prices)
	p.capture_mouse_on_close = false
	await s.wait(1.3)
	await s.shot("shop_normal")
	p._select(1)
	await s.wait(0.6)
	await s.shot("shop_hovered")
	p.queue_free()
	await s.wait(0.2)

	# Мало монет, сумка забита: отмычке нет места, ПНВ не по карману.
	Game.money = 55
	_bag([{"id": "battery", "value": 2.0}, {"id": "lockpick", "value": 2.0}, {"id": "vitamins", "value": 1.0},
		{"id": "key", "value": 1.0}, {"id": "nvg", "value": 60.0}])
	var offers2: Array[String] = ["lockpick", "battery", "nvg"]
	var prices2: Array[int] = [40, 25, 80]
	var p2 := ShopPanel.open(s.get_tree(), offers2, prices2)
	p2.capture_mouse_on_close = false
	p2.auto_close_after_buy = false
	p2.bought.connect(func(id: String):
		var k := offers2.find(id)
		Game.add_money(-prices2[k])
		Game.add_item(id))
	await s.wait(1.3)
	p2._select(2)
	await s.wait(0.5)
	await s.shot("shop_no_money")
	p2._try_buy(1)
	await s.wait(0.3)
	await s.shot("shop_buying")
	await s.wait(0.3)
	await s.shot("shop_burning")
	await s.wait(0.7)
	await s.shot("shop_bought")
	p2.close()
	await s.wait(0.5)
