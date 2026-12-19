extends Node
## Снимки стикеров кодового замка: вплотную (1 м) и издалека (2.6 м), с фонариком.
## PROBE_SEED — зерно забега, PROBE_ROOM — комната с кодовым замком, PROBE_OUT — папка.
func _ready() -> void:
	await get_tree().process_frame
	var Game = get_node("/root/Game")
	Game._reset_run()
	Game.run_seed = int(OS.get_environment("PROBE_SEED"))
	var room := int(OS.get_environment("PROBE_ROOM"))
	var out := OS.get_environment("PROBE_OUT")
	Game.room = room - 1
	Game.skip_intro_once = true
	Game.checkpoint = Game._snapshot()
	get_tree().change_scene_to_file(Game.GAME)
	await get_tree().create_timer(3.5).timeout
	var g = get_tree().current_scene
	var c = g.gen.get_chamber(room)
	var st = c.get_meta("pz_station")
	print("type ", st.type, " code ", st.params.get("code"), " clues ", st.clues.size())
	var i := 0
	for cl in st.clues:
		var fwd: Vector3 = cl.global_transform.basis.z.normalized()
		var p = g.player
		var target: Vector3 = cl.global_position + Vector3(0, cl.height + 0.13 + (0.22 if OS.get_environment("PROBE_AIM_HIGH") != "" else 0.0), 0)
		for dist in [1.0, 2.6]:
			var pos: Vector3 = cl.global_position + fwd * dist
			pos.y = 0.05
			p.global_position = pos
			var d: Vector3 = target - (pos + Vector3(0, 1.6, 0))
			p.set_look(atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))
			await get_tree().create_timer(0.9).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/sticky_%d_%s.png" % [out, i, "near" if dist < 2.0 else "far"])
		print("clue ", i, " ", cl.clue.get("kind"), " text ", cl.clue.get("text"))
		i += 1
	get_tree().quit()
