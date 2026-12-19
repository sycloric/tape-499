extends SceneTree

func shot(i):
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_environment("SHOTS")+"/%02d.png"%i)
	print("SHOT ",i)

func _initialize():
	await process_frame
	var game = root.get_node("Game")
	game._reset_run()
	game.room=2
	game.run_seed=499
	game.cutscenes_seen=["intro"]
	game.checkpoint=game._snapshot()
	change_scene_to_file(game.GAME)
	for i in 295: await process_frame
	var g=current_scene
	var p=g.player
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	var w=g.current.wardrobes[0]
	p.global_position=w.to_global(Vector3(0,0.05,1.72))
	p.set_look(w.rotation.y,0)
	for i in 20: await process_frame
	await shot(0)
	g.hide_in(w)
	for i in 70:
		await process_frame
		if i in [10,20,32,62]:await shot(1+i/10)
	print("INSIDE ",p.hidden," ",p.camera.global_position.distance_to(w.hide_transform().origin))
	g._leave_wardrobe()
	for i in 50:
		await process_frame
		if i in [14,42]:await shot(8+i/10)
	print("OUT ",p.hidden," ",p.input_locked," ",w.occupied," ",p.collision.disabled)
	p.set_look(w.rotation.y+PI,-0.12)
	g.hand.hold("lockpick")
	for i in 31:await process_frame
	await shot(14)
	g.hand.hold("flashlight")
	for id in ["mannequin","puppeteer"]:
		var m=load("res://scripts/monsters/"+id+".gd").new()
		m.player=p
		m.position=p.global_position-p.global_basis.z*3.1
		if id=="puppeteer":m.position.y=1.75
		g.add_child(m)
		for i in 160:await process_frame
		await shot(15 if id=="mannequin" else 17)
		if id=="mannequin":m.visual.set_frame(3)
		else:m._set_state("tremble")
		for i in 26:await process_frame
		await shot(16 if id=="mannequin" else 18)
		m.queue_free()
		await process_frame
	p.set_look(w.rotation.y,0)
	g.hide_in(w)
	g._leave_wardrobe()
	assert(g._hide_busy)
	g.yield_cover(w)
	assert(not w.occupied and not p.input_locked and not p.camera.top_level)
	print("CANCEL OK")
	unload_current_scene()
	for i in 6:await process_frame
	quit()
