extends RefCounted
## Демо экрана перехода: загрузка (кассета, прогресс, совет) и вспышка двери.
## Прототип подключения к Game.change_scene: грузим сцену меню потоком и
## передаём настоящий прогресс в set_progress (саму сцену не меняем).

func run(s) -> void:
	s.fake_bg()
	var tree: SceneTree = s.get_tree()
	var tt := TapeTransition.show_over(tree, "UI_LOADING")
	await s.wait(0.08)
	await s.shot("tt_0_open")
	var path: String = s.get_node("/root/Game").MENU
	ResourceLoader.load_threaded_request(path)
	var prog := []
	while ResourceLoader.load_threaded_get_status(path, prog) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		tt.set_progress(float(prog[0]) * 0.5 if prog.size() > 0 else 0.0)
		await s.wait(0.02)
	var packed = ResourceLoader.load_threaded_get(path)
	print("loaded ", packed)
	tt.set_progress(0.45)
	await s.wait(0.9)
	await s.shot("tt_1_loading")
	tt.set_progress(0.8)
	await s.wait(0.8)
	await s.shot("tt_2_loading")
	tt.finish()
	while tt.progress_shown() < 0.99:
		await s.wait(0.01)
	await s.wait(0.2)
	await s.shot("tt_3_closing")
	await tt.finished
	await s.wait(0.05)
	await s.shot("tt_4_gone")
	# Вспышка двери.
	TapeTransition.door_flash(tree, 43)
	await s.wait(0.03)
	await s.shot("door_0")
	await s.wait(0.17)
	await s.shot("door_1")
	await s.wait(0.18)
	await s.shot("door_2")
	await s.wait(0.5)
	await s.shot("door_3_gone")
