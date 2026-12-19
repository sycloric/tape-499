extends SceneTree
## Дымовой тест: магазин, решётка, рычаг, ящики, фонарик, отмычка, 15 секунд игры.
##   godot --headless --path . -s res://tools/audio_smoke.gd
func _initialize() -> void:
	await process_frame
	var sfx = root.get_node("Sfx")
	var g = root.get_node("Game")
	g._reset_run()
	g.room = 25
	g.checkpoint = g._snapshot()
	change_scene_to_file(g.GAME)
	for i in 90:
		await process_frame
	var game = current_scene
	# дойти до магазина: телепорт в следующую комнату-магазин
	for c in game.gen.chambers:
		if g.is_shop_room(c.index):
			game.player.global_position = Vector3((c.x0 + c.x1) * 0.5, 0.05, (c.z_front + c.z_back) * 0.5)
			break
	for i in 30:
		await physics_frame
	print("SHOP current=", game.current.index, " in_shop=", game.ambience.in_shop, " shop_loop=", sfx._loops.has("amb_shop"))
	# решётки, рычаги, тумбочки во всех построенных комнатах
	var n_gate := 0
	var n_stand := 0
	for c in game.gen.chambers:
		if c.gate:
			c.gate.raise(); n_gate += 1
		if c.lever:
			c.lever.interact(game.player)
		for ns in c.nightstands:
			ns.locked = false
			ns.use_drawer(0); n_stand += 1
	var gate = load("res://scripts/level/gate.gd").new()
	game.add_child(gate)
	gate.global_position = game.player.global_position + Vector3(0, 0, -3)
	await process_frame
	gate.raise(); n_gate += 1
	print("gates ", n_gate, " stands ", n_stand)
	var fl = game.player.get_node_or_null("Head/Camera3D/Flashlight")
	if fl:
		fl.toggle(); await process_frame; fl.toggle()
		g.set_flashlight_charge(10.0); fl.set_on(true)
	g.add_item("battery"); g.add_item("vitamins"); g.add_item("lockpick")
	game.start_lockpick(func(ok): print("pick done ", ok))
	await process_frame
	if game._lockpick:
		game._lockpick._try(); game._lockpick._try(); game._lockpick._try(); game._lockpick._try()
	await create_timer(3.5).timeout
	print("gate raised=", gate.is_raised, " chain loop gone=", gate.get_children().filter(func(n): return n is AudioStreamPlayer3D and n.stream and n.stream.resource_path.contains("chain")).size() == 0)
	for i in 700:
		await process_frame
	print("SMOKE DONE loops=", sfx._loops.keys(), " tracked3d=", sfx._occluded.size())
	quit()
