extends SceneTree
func _initialize() -> void:
	await process_frame
	var n: Node = load("res://tools/teammate_test.gd").new()
	root.add_child(n)
