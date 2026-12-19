extends RefCounted
## Контактный лист иконок ui_kit/icons: сетка 48 px с подписями,
## ряды 24 px и 96 px; на фоне «игры» и на чистом INK.

const IDS := ["lockpick", "battery", "vitamins", "nvg", "flashlight", "flashlight_pro", "key", "coin",
	"health", "stamina", "door", "save", "note", "fuse", "lever", "hide", "eye", "skull", "gear",
	"sound", "keyboard", "globe", "play", "rewind", "stop", "eject", "pause", "lock", "unlock",
	"warning", "bag", "shop", "draft", "echo", "rage", "zone"]

const BIG := ["key", "flashlight_pro", "hide", "door", "draft", "echo", "rage", "save"]


func run(s) -> void:
	for bg in ["game", "ink"]:
		_clear(s)
		_bg(s, bg)
		_sheet(s, bg)
		await s.wait(0.3)
		await s.shot("icons_" + bg)
	# крупный обзор всех иконок (96 px) для проверки деталей
	for bg in ["game", "ink"]:
		_clear(s)
		_bg(s, bg)
		var g := GridContainer.new()
		g.columns = 9
		g.position = Vector2(12, 40)
		g.add_theme_constant_override("h_separation", 8)
		g.add_theme_constant_override("v_separation", 22)
		s.root_ui.add_child(g)
		for id in IDS:
			g.add_child(_cell(id, 96, 12))
		await s.wait(0.3)
		await s.shot("icons_big_" + bg)
	# мелкие размеры: 24 px с обычным фильтром и с мип-картами, 32 px
	_clear(s)
	_bg(s, "game")
	var y := 30.0
	for spec in [[24, false], [24, true], [32, true]]:
		var lab := UIStyle.osd_label("%d PX %s" % [spec[0], "MIP" if spec[1] else "LIN"], 11, UIStyle.AMBER, true)
		lab.position = Vector2(16, y)
		s.root_ui.add_child(lab)
		for i in IDS.size():
			var t := _tex(IDS[i], spec[0], spec[1])
			t.position = Vector2(16 + (i % 12) * (spec[0] + 14), y + 22 + (i / 12) * (spec[0] + 12))
			s.root_ui.add_child(t)
		y += 22 + 3 * (spec[0] + 12) + 18
	await s.wait(0.3)
	await s.shot("icons_small")


func _clear(s) -> void:
	for c in s.root_ui.get_children():
		c.queue_free()


func _bg(s, kind: String) -> void:
	if kind == "game":
		s.fake_bg()
	else:
		var r := ColorRect.new()
		r.color = UIStyle.INK
		r.set_anchors_preset(Control.PRESET_FULL_RECT)
		s.root_ui.add_child(r)


func _sheet(s, kind: String) -> void:
	var head := UIStyle.osd_label("CH-ICN ▸ ICON SET  %d  [%s]" % [IDS.size(), kind.to_upper()], 14, UIStyle.AMBER, true)
	head.position = Vector2(24, 12)
	s.root_ui.add_child(head)
	var g := GridContainer.new()
	g.columns = 9
	g.position = Vector2(24, 40)
	g.add_theme_constant_override("h_separation", 4)
	g.add_theme_constant_override("v_separation", 10)
	s.root_ui.add_child(g)
	for id in IDS:
		g.add_child(_cell(id, 48, 11))
	# ряды 24 px
	var l24 := UIStyle.osd_label("24 PX", 11, UIStyle.BONE_DIM)
	l24.position = Vector2(24, 422)
	s.root_ui.add_child(l24)
	for i in IDS.size():
		var t := _tex(IDS[i], 24)
		t.position = Vector2(80 + (i % 18) * 34, 418 + (i / 18) * 32)
		s.root_ui.add_child(t)
	# ряд 96 px
	var l96 := UIStyle.osd_label("96 PX", 11, UIStyle.BONE_DIM)
	l96.position = Vector2(24, 492)
	s.root_ui.add_child(l96)
	for i in BIG.size():
		var t := _tex(BIG[i], 96)
		t.position = Vector2(80 + i * 106, 500)
		s.root_ui.add_child(t)
	# пример в строке инвентаря: иконка + счётчик
	var row := HBoxContainer.new()
	row.position = Vector2(80, 620)
	row.add_theme_constant_override("separation", 18)
	s.root_ui.add_child(row)
	for pair in [["battery", "x03"], ["key", "D-042"], ["coin", "₵ 0135"], ["health", "070%"], ["lockpick", "x02"]]:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 6)
		h.add_child(_tex(pair[0], 32))
		var l := UIStyle.osd_label(pair[1], 15, UIStyle.BONE, true)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(l)
		row.add_child(h)


func _tex(id: String, px: int, mip := true) -> Control:
	var tex := UIStyle.icon(id)
	if tex == null:
		var miss := ColorRect.new()
		miss.color = UIStyle.SIGNAL_RED
		miss.custom_minimum_size = Vector2(px, px)
		miss.size = Vector2(px, px)
		return miss
	var t := TextureRect.new()
	t.texture = tex
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if mip else CanvasItem.TEXTURE_FILTER_LINEAR
	t.custom_minimum_size = Vector2(px, px)
	t.size = Vector2(px, px)
	return t


func _cell(id: String, px: int, font: int) -> Control:
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(maxi(px, 96), 0)
	v.add_theme_constant_override("separation", 2)
	var c := CenterContainer.new()
	c.add_child(_tex(id, px))
	v.add_child(c)
	var l := UIStyle.osd_label(id, font, UIStyle.BONE_DIM)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	return v
