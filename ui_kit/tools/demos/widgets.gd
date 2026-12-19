extends RefCounted

func run(s) -> void:
	s.fake_bg()
	var p := OsdPanel.new("CH-02", "MENU_SETTINGS")
	p.position = Vector2(120, 110)
	p.custom_minimum_size = Vector2(720, 480)
	s.root_ui.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)
	for i in 4:
		var b := OsdButton.new(["MENU_NEW_GAME", "MENU_SETTINGS", "MENU_CREDITS", "MENU_QUIT"][i], i + 1)
		v.add_child(b)
	var sl := TapeSlider.new()
	sl.max_value = 1.0; sl.step = 0.05; sl.value = 0.7
	v.add_child(sl)
	var tg := OsdToggle.new()
	tg.button_pressed = true
	v.add_child(tg)
	var h := HBoxContainer.new()
	h.add_child(KeyCap.new("E"))
	h.add_child(KeyCap.new("Esc"))
	var k := KeyCap.new("LMB"); k.accent = true
	h.add_child(k)
	v.add_child(h)
	var o := OptionButton.new()
	o.add_item("1280 × 960"); o.add_item("960 × 720")
	v.add_child(o)
	p.open()
	await s.wait(0.6)
	(v.get_child(1) as Button).grab_focus()
	await s.wait(0.5)
	await s.shot("widgets")
