extends SceneTree
func _initialize():
	await process_frame
	var game=root.get_node("Game")
	game._reset_run()
	game.room=2
	game.run_seed=499
	game.cutscenes_seen=["intro"]
	game.checkpoint=game._snapshot()
	change_scene_to_file(game.GAME)
	for i in 160:await process_frame
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps=0
	var g=current_scene
	g._next_monster=9999
	var times=[]
	var calls=[]
	var prev=Time.get_ticks_usec()
	for i in 840:
		if i>0 and i%60==0:
			var c=g.gen.get_chamber(g.current.index+1)
			g.player.global_position=c.spawn_point()
			g.player.velocity=Vector3.ZERO
		g.player.set_look(sin(i*.035)*.76,-.08)
		await process_frame
		var now=Time.get_ticks_usec()
		if now-prev>20000:print("SLOW ",i," ",g.current.index," ",(now-prev)*.001)
		times.append((now-prev)*.001)
		prev=now
		calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	times.sort()
	calls.sort()
	print("BENCH room=",g.current.index," p50=",times[420]," p95=",times[798]," p99=",times[831]," max=",times[-1]," calls=",calls[420]," ms>25=",times.filter(func(v):return v>25).size())
	quit()
