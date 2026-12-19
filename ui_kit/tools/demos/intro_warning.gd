extends RefCounted
## Демо запуска: заставка студии начинается с экрана предупреждения;
## клавиша до задержки ничего не делает, после — закрывает экран, и
## заставка идёт дальше (а не пропускается той же клавишей).

func _key(s, code: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = true
	Input.parse_input_event(e)
	await s.get_tree().process_frame
	var r := e.duplicate() as InputEventKey
	r.pressed = false
	Input.parse_input_event(r)
	await s.get_tree().process_frame


func run(s) -> void:
	s.get_node("/root/Settings").set_value("reduce_flashing", false)
	var intro: Control = load("res://scenes/intro/studio_intro.tscn").instantiate()
	s.root_ui.add_child(intro)
	await s.wait(1.0)
	await s.shot("launch_1_warning")
	await _key(s, KEY_SPACE)   # рано: экран должен остаться
	print("EARLY KEY: warning still open = ", intro._warning != null)
	await s.wait(1.6)
	await _key(s, KEY_X)       # после задержки: закрывает экран
	await s.wait(0.8)
	print("AFTER KEY: warning open = ", intro._warning != null, ", intro skipped = ", intro._done)
	await s.wait(2.2)
	await s.shot("launch_2_intro")
	print("INTRO RUNNING: ", not intro._done)
	# То же в щадящем режиме: логотип собирается без глитча и расслоения.
	intro.queue_free()
	s.get_node("/root/Settings").set_value("reduce_flashing", true)
	var calm_intro: Control = load("res://scenes/intro/studio_intro.tscn").instantiate()
	s.root_ui.add_child(calm_intro)
	await s.wait(2.6)
	await _key(s, KEY_X)
	await s.wait(3.0)
	await s.shot("launch_3_intro_calm")
	s.get_node("/root/Settings").set_value("reduce_flashing", false)
