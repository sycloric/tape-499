extends RefCounted
## Проверка клавиш новых экранов (магазин, инвентарь, записка). Печатает OK/FAIL.

var _fails := 0


func _key(k: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = true
	Input.parse_input_event(e)
	var u := e.duplicate()
	u.pressed = false
	Input.parse_input_event(u)


func _check(name: String, ok: bool) -> void:
	print(("OK   " if ok else "FAIL ") + name)
	if not ok:
		_fails += 1


func run(s) -> void:
	s.fake_bg()
	Game.money = 200
	for i in Game.BAG_SIZE:
		Game.bag[i] = null
	Game.flashlight_pro = false
	var offers: Array[String] = ["lockpick", "battery", "nvg"]
	var prices: Array[int] = [40, 25, 80]
	var got := []
	var p := ShopPanel.open(s.get_tree(), offers, prices)
	p.capture_mouse_on_close = false
	p.bought.connect(func(id: String):
		got.append(id)
		Game.add_money(-prices[offers.find(id)])
		Game.add_item(id))
	var closed := [false]
	p.closed.connect(func(): closed[0] = true)
	await s.wait(0.8)
	_check("shop starts on first card", p._sel == 0)
	_key(KEY_D)
	await s.wait(0.1)
	_check("shop D -> card 2", p._sel == 1)
	_key(KEY_RIGHT)
	await s.wait(0.1)
	_check("shop Right -> card 3", p._sel == 2)
	_key(KEY_E)
	await s.wait(0.1)
	_check("shop E buys nvg", got == ["nvg"] and Game.money == 120 and Game.has_item("nvg"))
	_key(KEY_E)
	await s.wait(0.1)
	_check("shop second buy blocked", got.size() == 1)
	await s.wait(2.2)
	_check("shop auto-closed", closed[0] and not is_instance_valid(p))

	var inv := InventoryScreen.toggle(s.get_tree(), 0)
	inv.capture_mouse_on_close = false
	var picked := [-1]
	inv.slot_selected.connect(func(i: int): picked[0] = i)
	await s.wait(0.5)
	_key(KEY_2)
	await s.wait(0.1)
	_check("inv key 2 -> slot 1 (nvg)", inv._sel == 1 and picked[0] == 1 and inv._cards[1].item_id == "nvg")
	_key(KEY_A)
	await s.wait(0.1)
	_check("inv A -> slot 0", inv._sel == 0)
	Game.add_item("battery")
	await s.wait(0.1)
	_check("inv live refresh", inv._cards[2].item_id == "battery")
	_key(KEY_TAB)
	await s.wait(0.4)
	_check("inv Tab closes", InventoryScreen.current(s.get_tree()) == null)

	var pages: Array[String] = ["UI_NOTE1_P1", "UI_NOTE1_P2", "UI_NOTE1_P3"]
	var n := NoteReader.open(s.get_tree(), "UI_NOTE1_TITLE", pages)
	n.capture_mouse_on_close = false
	await s.wait(0.9)
	_key(KEY_D)
	await s.wait(0.8)
	_check("note D -> page 2", n.page == 1)
	_key(KEY_A)
	await s.wait(0.8)
	_check("note A -> page 1", n.page == 0)
	_key(KEY_A)
	await s.wait(0.3)
	_check("note stays on page 1", n.page == 0)
	_key(KEY_ESCAPE)
	await s.wait(0.6)
	_check("note Esc closes", not is_instance_valid(n))
	print("INPUT FAILS: ", _fails)
