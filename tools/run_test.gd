extends SceneTree
func _initialize() -> void:
	await process_frame
	var g = root.get_node("Game")
	g._reset_run()
	g.room = int(OS.get_environment("START_ROOM")) if OS.get_environment("START_ROOM") != "" else 0
	g.checkpoint = g._snapshot()
	change_scene_to_file(g.GAME)
	for i in 120:
		await process_frame
	var game = current_scene
	print("ROOMS ", game.gen.chambers.map(func(c): return "%d:%d" % [c.index, c.kind]))
	print("CURRENT ", game.current.index if game.current else -1)
	quit()
