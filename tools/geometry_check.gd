extends SceneTree
func _initialize():
	await process_frame
	var game = root.get_node("Game")
	var world = Node3D.new()
	root.add_child(world)
	var misses := 0
	var overlaps := 0
	var blocked := 0
	var few := 0
	var total := 0
	var cost := []
	for seed_id in [499, 7309, 20261219]:
		game.run_seed = seed_id
		var gen = load("res://scripts/level/level_generator.gd").new()
		gen.start(world, 0)
		gen.coop_layout = OS.get_environment("COOP_LAYOUT")=="1"
		for i in 500:
			var t = Time.get_ticks_usec()
			var c = gen.ensure(i)[0]
			cost.append(Time.get_ticks_usec()-t)
			if c.kind == c.Kind.LOCKED:
				var key = false
				for ns in c.nightstands:
					for drawer in ns.contents:
						if drawer is Array:
							for a in drawer:
								if a.id == "key" and not ns.locked: key = true
				if not key: misses += 1
			if i%2==0 and not c.is_safe() and i>0 and c.wardrobes.size()<2: few+=1; print('few ',i, ' ', c.kind)
			for f in c.wardrobes+c.nightstands:
				total+=1
				var r = Rect2(f.position.x-f.D/2, f.position.z-f.W/2, f.D,f.W)
				if absf(f.rotation.y)<0.1:
					r=Rect2(f.position.x-f.W/2, f.position.z-f.D/2, f.W,f.D)
				for cs in c.get_node("Collision").get_children():
					var s = cs.shape.size
					if cs.position.y-s.y/2>1.8 or cs.position.y+s.y/2<0.01: continue
					var box = Rect2(cs.position.x-s.x/2,cs.position.z-s.z/2,s.x,s.z)
					if box.intersects(r):
						overlaps+=1
						if overlaps<9: print(i,' ',box,' ',r,' ',s)
					if f.has_method("exit_position"):
						var p = f.exit_position()
						if box.grow(0.32).has_point(Vector2(p.x,p.z)): blocked+=1
			gen.prune(i-2)
			if i%6==0: await process_frame
		gen.root.queue_free()
		await process_frame
	await create_timer(0.25).timeout
	cost.sort()
	print("AUDIT rooms=1500 furniture=",total," overlaps=",overlaps," blocked=",blocked," missing_key=",misses," few=",few," median_us=",cost[750]," p95_us=",cost[1425])
	quit()

