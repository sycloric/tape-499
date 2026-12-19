extends Node
## Новая игра → комната 0 → вступление в лесу → пропуск удержанием E → игра.
func _ready() -> void:
	await get_tree().process_frame
	var Game = get_node("/root/Game")
	Game._reset_run()
	Game.cutscenes_seen = []
	Game.skip_intro_once = true
	Game.checkpoint = Game._snapshot()
	get_tree().change_scene_to_file(Game.GAME)
	await get_tree().create_timer(3.0).timeout
	var g = get_tree().current_scene
	var ok := true
	var cs = g._cutscene
	print("cutscene node: ", cs, " scene: ", cs._scene if cs else null)
	if cs == null or cs._scene == null or not (cs._scene is IntroForestCutscene):
		print("FAIL: intro scene not playing"); ok = false
	else:
		print("intro time after 3 s: ", snappedf(cs._scene.time, 0.1), ", player locked: ", g.player.input_locked)
		Input.action_press("interact")
		await get_tree().create_timer(1.6).timeout
		Input.action_release("interact")
		await get_tree().create_timer(0.5).timeout
		print("after skip: cutscene ", g._cutscene, ", player locked ", g.player.input_locked, ", seen ", Game.cutscenes_seen)
		if g._cutscene != null or g.player.input_locked:
			print("FAIL: skip did not return control"); ok = false
	print("INTRO_FLOW ", "OK" if ok else "FAIL")
	get_tree().quit()
