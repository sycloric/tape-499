extends SceneTree
## Съёмка с постоянным шагом 24 кадра/с. REELS — папка назначения.
func _initialize():
	await process_frame
	root.size=Vector2i(960,720)
	var director=load("res://tools/reel_stage.gd").new()
	root.add_child(director)
	await director.run()
	quit()
