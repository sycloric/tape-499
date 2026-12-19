extends SceneTree
func _initialize():
	await process_frame
	var s = load("res://tools/intro_flow_test.gd")
	if s == null or not s.can_instantiate():
		print("capture script failed"); quit(1); return
	root.add_child(s.new())
