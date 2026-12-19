extends SceneTree
## Обёртка: запускает tools/puzzle_test_impl.gd после загрузки автозагрузок.
## Запуск:
##   godot --headless --path . -s tools/puzzle_test.gd                    (логика)
##   PZ_MODE=shots PZ_OUT=/tmp/pz godot --path . -s tools/puzzle_test.gd  (скриншоты миниигр)
##   PZ_MODE=world PZ_OUT=/tmp/pz godot --path . -s tools/puzzle_test.gd  (скриншоты в игре)


func _initialize() -> void:
	await process_frame
	var n: Node = load("res://tools/puzzle_test_impl.gd").new()
	root.add_child(n)
