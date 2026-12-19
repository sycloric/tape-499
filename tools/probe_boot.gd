extends SceneTree
func _initialize():
	await process_frame
	root.add_child(load("res://tools/sticky_probe.gd").new())
