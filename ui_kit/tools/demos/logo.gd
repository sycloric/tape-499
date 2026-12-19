extends RefCounted
## Демо логотипа: крупно на чёрном, в размере меню, иконка, кадры титра.

func run(s) -> void:
	var lang: String = s.lang
	# 1. Крупно на чёрном.
	var black := ColorRect.new()
	black.color = Color(0.02, 0.02, 0.018)
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	s.root_ui.add_child(black)
	var big := TextureRect.new()
	big.texture = load(GameTitle.LOGO_PATHS[lang])
	big.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	big.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	big.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	big.position = Vector2(48, 120)
	big.size = Vector2(864, 300)
	s.root_ui.add_child(big)
	var icon := TextureRect.new()
	icon.texture = load("res://ui_kit/branding/icon_256.png")
	icon.position = Vector2(80, 452)
	icon.size = Vector2(200, 200)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	s.root_ui.add_child(icon)
	for i in 2:
		var ic := TextureRect.new()
		ic.texture = icon.texture
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		var sz: int = [64, 32][i]
		ic.size = Vector2(sz, sz)
		ic.position = Vector2(310 + i * 90, 588 - sz)
		s.root_ui.add_child(ic)
	var small := TextureRect.new()
	small.texture = big.texture
	small.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	small.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	small.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	small.position = Vector2(500, 520)
	small.size = Vector2(300, 90)
	s.root_ui.add_child(small)
	await s.wait(0.3)
	await s.shot("logo_big")
	for c in s.root_ui.get_children():
		c.queue_free()
	await s.wait(0.1)

	# 2. В размере меню на «игровом» фоне.
	s.fake_bg()
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.55)
	shade.size = Vector2(620, 720)
	s.root_ui.add_child(shade)
	var t := GameTitle.new()
	t.position = Vector2(84, 112)
	s.root_ui.add_child(t)
	var box := ReferenceRect.new()
	box.border_color = Color(1, 0, 1, 0.35)
	box.editor_only = false
	box.position = t.position
	box.size = GameTitle.BOX
	s.root_ui.add_child(box)
	var sub := UIStyle.osd_label(tr("TITLE_SUBTITLE"), 20, UIStyle.BONE_DIM)
	sub.position = Vector2(90, 246)
	s.root_ui.add_child(sub)
	await s.wait(1.0)
	await s.shot("logo_menu")
	t.glitch_now(0.5)
	await s.wait(0.08)
	await s.shot("logo_menu_glitch")
	for c in s.root_ui.get_children():
		c.queue_free()
	await s.wait(0.1)

	# 3. Кадры титра.
	var card := GameTitleCard.new()
	card.set_process(false)
	s.root_ui.add_child(card)
	for tt in [0.4, 0.68, 0.85, 1.5, 2.3, 2.8]:
		card.seek(tt)
		await s.wait(0.05)
		await s.shot("card_%03d" % int(tt * 100))
