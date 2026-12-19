extends SceneTree
func _initialize():
	await process_frame
	for clip in ["boss_concierge","boss_rift","zone"]:
		var cp=load("res://scripts/ui/cutscene_player.gd").new()
		cp.cutscene=clip
		root.add_child(cp)
		var n=0
		while is_instance_valid(cp) and n<340:
			await process_frame
			n+=1
			if n in [52,97,137]:
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png(OS.get_environment("SHOTS")+"/%s%03d.png"%[clip,n])
		print("FILM ",clip," frames ",n)
	quit()
