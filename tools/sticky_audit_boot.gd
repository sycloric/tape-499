extends SceneTree
func _initialize():
	await process_frame
	var s = load("res://tools/sticky_audit.gd")
	if s == null or not s.can_instantiate():
		print("STICKY AUDIT script failed")
		quit(1)
		return
	root.add_child(s.new())
