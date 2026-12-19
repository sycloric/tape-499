extends RefCounted
## Демо: титр игры и логотип меню в обычном и щадящем режиме
## (в щадящем — без «снега», расслоения и срывов).

func run(s) -> void:
	var st: Node = s.get_node("/root/Settings")
	for calm in [false, true]:
		st.set_value("reduce_flashing", calm)
		var tag := "calm" if calm else "normal"
		var card := GameTitleCard.new()
		card.set_process(false)
		s.root_ui.add_child(card)
		for tt in [0.4, 0.7]:
			card.seek(tt)
			await s.wait(0.05)
			await s.shot("titlecard_%s_%d" % [tag, int(tt * 10)])
		card.queue_free()
		var t := GameTitle.new()
		t.position = Vector2(84, 112)
		s.root_ui.add_child(t)
		t.reveal(1.0)
		await s.wait(0.3)
		await s.shot("gametitle_%s_reveal" % tag)
		t.glitch_now(0.5)
		await s.wait(0.08)
		await s.shot("gametitle_%s_glitch" % tag)
		t.queue_free()
		await s.wait(0.1)
	st.set_value("reduce_flashing", false)
