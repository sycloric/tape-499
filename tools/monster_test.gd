extends Node
## Тест монстров, скримеров и боссов (запускается из tools/monster_test_boot.gd).
var out := "/tmp/shots"
var what := "all"
var root: Window

func _ready() -> void:
	root = get_tree().root
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
		if a.begins_with("--what="): what = a.substr(7)
	DirAccess.make_dir_recursive_absolute(out)
	_run()

func create_timer(t, a, b, c):
	return get_tree().create_timer(t, a, b, c)

func change_scene_to_file(p):
	get_tree().change_scene_to_file(p)

var current_scene: Node:
	get: return get_tree().current_scene

func quit():
	get_tree().quit()

func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(out.path_join(name + ".png"))
	print("SHOT ", name)

func wait(t: float) -> void:
	await create_timer(t, true, false, true).timeout

func start_game(room: int) -> Node:
	var g = root.get_node("Game")
	g._reset_run()
	g.room = room
	g.cutscenes_seen = ["intro"]
	g.checkpoint = g._snapshot()
	change_scene_to_file(g.GAME)
	await wait(2.5)
	return current_scene

func next_room(game: Node) -> void:
	for ch in game.gen.chambers:
		if ch.index == game.current.index + 1:
			game.player.global_position = ch.spawn_point()
			game.player.set_look(0.0, 0.0)
	await wait(1.0)
	print("ROOM now=", game.current.index, " kind=", game.current.kind, " safe=", game.current.is_safe())

func spawn_front(game: Node, m: Node3D, dist: float, y: float) -> void:
	var p: Player = game.player
	var fwd := -p.global_basis.z
	m.position = p.global_position + fwd * dist + Vector3(0, y, 0)
	game.add_child(m)

func _run() -> void:
	var game: Node
	if what == "all" or what == "monsters":
		game = await start_game(60)
		var p: Player = game.player
		for id in ["rage", "draft", "echo"]:
			var m := Monster.new()
			m.id = id
			m.height = 3.0
			spawn_front(game, m, 4.5, 1.5)
			await wait(1.2)
			await shot("m_" + id)
			m.queue_free()
			await wait(0.2)
		var mq := MannequinMonster.new()
		mq.player = p
		mq.chamber = game.current
		spawn_front(game, mq, 4.0, 0.0)
		await wait(1.5)
		await shot("m_mannequin")
		print("MANNEQUIN observed=", mq.observed())
		p.set_look(p.rotation.y + PI, 0.0)
		var before := mq.global_position
		await wait(1.5)
		print("MANNEQUIN moved=", mq.global_position.distance_to(before))
		p.set_look(p.rotation.y + PI, 0.0)
		await wait(0.3)
		await shot("m_mannequin_closer")
		mq.leave()
		await wait(1.0)
		var pp := PuppeteerMonster.new()
		pp.player = p
		pp.chamber = game.current
		spawn_front(game, pp, 4.5, 1.75)
		await wait(2.4)
		await shot("m_puppeteer")
		pp._set_state("tremble")
		await wait(0.5)
		await shot("m_puppeteer_tremble")
		pp.queue_free()
		await wait(0.3)
		var tm := Monster.new()
		tm.id = "tenant"
		tm.height = 3.0
		spawn_front(game, tm, 4.0, 1.5)
		await wait(1.0)
		await shot("m_tenant")
		tm.queue_free()
	if what == "all" or what == "death":
		for id in ["rage", "mannequin", "puppeteer"]:
			game = await start_game(60)
			game.kill(id)
			await wait(0.45)
			await shot("d_%s_jumpscare" % id)
			await wait(3.8)
			await shot("d_%s_screen" % id)
	if what == "all" or what == "concierge":
		game = await start_game(240)
		game.start_boss("concierge")
		await wait(9.5)
		await shot("b_concierge_start")
		var b = game._boss
		print("BOSS ", b)
		game.player.set_look(0.0, 0.15)
		await wait(0.5)
		await shot("b_concierge_view")
		for bell in b._bell_nodes:
			bell.interact(game.player)
			await wait(0.6)
			if game._dead:
				print("CDBG killed while ringing bells")
		print("BELLS ", b.bells_rung, " chase=", b._chase, " dead=", game._dead)
		game.player.global_position = b.global_transform * Vector3(0, 0.1, 4.0)
		await wait(2.0)
		print("CDBG dead=", game._dead, " pos=", b.global_transform.affine_inverse() * game.player.global_position, " chase=", b._chase, " layer=", game.player.collision_layer)
		print("CONCIERGE_WON ", game.root_has_boss() if game.has_method("root_has_boss") else game._boss == null, " beaten=", root.get_node("Game").bosses_beaten)
	if what == "all" or what == "rift":
		game = await start_game(490)
		root.get_node("Game").health = 100.0
		game.start_boss("rift")
		await wait(9.5)
		await shot("b_rift_start")
		var r = game._boss
		game.player.set_look(PI, 0.0)
		await wait(0.4)
		await shot("b_rift_behind")
		game.player.set_look(0.0, 0.0)
		# телепорт к залу
		game.player.global_position = r.global_transform * Vector3(0, 0.1, -79.0)
		await wait(0.2)
		game.player.global_position = r.global_transform * Vector3(0, 0.1, -86.0)
		r._enter_room()
		await wait(1.5)
		print("RIFT phase=", r.phase)
		game.player.set_look(0.0, 0.25)
		await wait(0.3)
		await shot("b_rift_room")
		for f in r._fuse_nodes.duplicate():
			r._take(f)
			for s in r._sockets:
				if not s.has_meta("done"):
					r._insert(s)
					break
		print("RIFT fuses=", r.fuses_in, " phase=", r.phase)
		await wait(2.5)
		await shot("b_rift_escape")
	if what == "all" or what == "logic":
		game = await start_game(70)
		var pl: Player = game.player
		await next_room(game)
		game.spawn_monster("mannequin")
		await wait(0.5)
		var mq = game._mannequin
		print("LOGIC mannequin spawned=", mq != null)
		if mq:
			var to: Vector3 = mq.global_position - pl.global_position
			pl.set_look(atan2(-to.x, -to.z), 0.0)
			await wait(1.0)
			var d0: float = mq.global_position.distance_to(pl.global_position)
			pl.set_look(pl.rotation.y + PI, 0.0)
			await wait(1.2)
			var d1: float = mq.global_position.distance_to(pl.global_position)
			print("LOGIC mannequin watched_d=", snappedf(d0, 0.01), " after_turn_d=", snappedf(d1, 0.01))
			for i in 8:
				await wait(0.5)
				if is_instance_valid(mq):
					print("LOGIC mq d=", snappedf(mq.global_position.distance_to(pl.global_position), 0.01), " obs=", mq.observed(), " pos=", mq.global_position, " player=", pl.global_position, " dead=", game._dead)
			print("LOGIC mannequin killed=", game._dead)
		game = await start_game(70)
		pl = game.player
		await next_room(game)
		game.spawn_monster("puppeteer")
		await wait(5.0)
		var pp = game._puppeteer
		print("LOGIC puppeteer spawned=", pp != null)
		if pp:
			pp._set_state("tremble")
			await wait(0.6)
			await shot("l_puppeteer_red")
			pl.velocity = Vector3(3, 0, 0)
			await wait(0.1)
			pl.velocity = Vector3(3, 0, 0)
			await wait(0.3)
			print("LOGIC puppeteer killed_on_move=", game._dead)
		game = await start_game(70)
		pl = game.player
		var c = game.current
		print("LOGIC wardrobes in room=", c.wardrobes.size())
		var found = null
		for ch in game.gen.chambers:
			if ch.wardrobes.size() >= 1:
				found = ch
				break
		if found:
			var w = found.wardrobes[0]
			var t := TenantMonster.new()
			t.wardrobe = w
			t.player = pl
			w.add_child(t)
			pl.global_position = w.exit_position()
			await wait(0.5)
			game.hide_in(w)
			await wait(1.0)
			print("LOGIC tenant killed=", game._dead)
	if what == "all" or what == "cutscene":
		var g = root.get_node("Game")
		g._reset_run()
		g.room = 0
		g.checkpoint = g._snapshot()
		change_scene_to_file(g.GAME)
		await wait(4.0)
		await shot("c_intro_a")
		await wait(3.5)
		await shot("c_intro_b")
		game = current_scene
		print("CUTSCENE active=", game._cutscene != null)
		game.play_cutscene("boss_concierge")
		await wait(4.0)
		await shot("c_boss_concierge")
	print("TEST_DONE")
	quit()
