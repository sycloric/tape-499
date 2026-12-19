extends Node
## Боссы: бот проходит бои целиком (ходит теми же скоростями, что игрок),
## снимает кадры и проверяет атаки. Запуск: tools/boss_test_boot.gd
##   -- --out=папка --what=concierge|rift|all --bot=fair|god

var out := "user://shots"
var what := "all"
var fair := true
var lazy := false
var run_seed := 12345
var game: Node
var fails := 0
var _shots := {}
var _dmg := 0.0
var _hits := 0
var _last_hp := 100.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
		if a.begins_with("--what="): what = a.substr(7)
		if a.begins_with("--bot="):
			fair = a.substr(6) != "god"
			lazy = a.substr(6) == "lazy"
		if a.begins_with("--seed="): run_seed = int(a.substr(7))
	DirAccess.make_dir_recursive_absolute(out)
	seed(499)
	if what != "rift":
		await concierge()
	if what != "concierge":
		await rift()
	print("BOSS_TEST DONE fails=", fails)
	get_tree().quit()


func ok(name_: String, v: bool, info := "") -> void:
	print("BT ", "PASS " if v else "FAIL ", name_, " ", info)
	if not v:
		fails += 1


func wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func shot(name_: String) -> void:
	if _shots.has(name_) or DisplayServer.get_name() == "headless":
		return
	_shots[name_] = true
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(name_ + ".png"))


func begin(kind: String, room: int) -> BossArena:
	Game._reset_run()
	Game.room = room
	Game.run_seed = run_seed
	Game.cutscenes_seen = ["intro"]
	Game.checkpoint = Game._snapshot()
	get_tree().change_scene_to_file(Game.GAME)
	await wait(2.5)
	game = get_tree().current_scene
	AdminState.god = false
	Game.set_health(100.0)
	game.start_boss_now(kind)
	var t := 0.0
	while game._boss == null and t < 25.0:
		if game._cutscene and game._cutscene.has_method("_finish") and t > 0.6:
			game._cutscene._finish()
		await wait(0.1)
		t += 0.1
	_last_hp = Game.health
	_dmg = 0.0
	_hits = 0
	return game._boss


func track() -> void:
	if Game.health < _last_hp - 0.5:
		_dmg += _last_hp - Game.health
		_hits += 1
		if _hits < 12:
			print("BT hit -", snappedf(_last_hp - Game.health, 0.1), " hp=", Game.health)
	_last_hp = Game.health


var _grid: AStarGrid2D

## Сетка проходимости зала: бот обходит диваны и колонны.
func build_grid(b: BossArena, x0: float, x1: float, z0: float, z1: float) -> void:
	_grid = AStarGrid2D.new()
	_grid.region = Rect2i(int(x0 * 2), int(z0 * 2), int((x1 - x0) * 2), int((z1 - z0) * 2))
	_grid.cell_size = Vector2(0.5, 0.5)
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	var space := b.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var c := CylinderShape3D.new()
	c.radius = 0.42
	c.height = 1.0
	q.shape = c
	q.collision_mask = 1
	q.exclude = [game.player.get_rid()]
	for x in range(_grid.region.position.x, _grid.region.end.x):
		for z in range(_grid.region.position.y, _grid.region.end.y):
			q.transform = Transform3D(Basis.IDENTITY, b.to_global(Vector3(x * 0.5, 0.8, z * 0.5)))
			_grid.set_point_solid(Vector2i(x, z), not space.intersect_shape(q, 1).is_empty())


## Следующая точка пути к цели.
func via(b: BossArena, to: Vector3) -> Vector3:
	var pp := b.player_pos()
	var a = _cell(pp)
	var z = _cell(to)
	if a == null or z == null:
		return to
	var path := _grid.get_id_path(a, z)
	if path.size() < 3:
		return to
	var n: Vector2i = path[2]
	return Vector3(n.x * 0.5, 0, n.y * 0.5)


func _cell(p: Vector3) -> Variant:
	var c := Vector2i(roundi(p.x * 2), roundi(p.z * 2))
	for r in 5:
		for x in range(-r, r + 1):
			for y in range(-r, r + 1):
				var n := c + Vector2i(x, y)
				if _grid.region.has_point(n) and not _grid.is_point_solid(n):
					return n
	return null


## Шаг бота к точке (координаты арены). Выносливость настоящая.
func step(b: BossArena, to: Vector3, run: bool, delta: float) -> bool:
	var p: Player = game.player
	var d := to - b.player_pos()
	d.y = 0.0
	if d.length() < 0.35:
		return true
	var dir := d.normalized()
	# обход препятствий: пробуем повернуть в сторону
	var space := p.get_world_3d().direct_space_state
	for ang in [0.0, 0.5, -0.5, 1.0, -1.0, 1.5, -1.5]:
		var v := dir.rotated(Vector3.UP, ang)
		var q := PhysicsRayQueryParameters3D.create(p.global_position + Vector3(0, 0.6, 0), p.global_position + Vector3(0, 0.6, 0) + v * 1.3, 1)
		q.exclude = [p.get_rid()]
		if space.intersect_ray(q).is_empty():
			dir = v
			break
	var sprint: bool = run and not p.is_exhausted
	if sprint:
		p.stamina = maxf(p.stamina - 22.0 * delta, 0.0)
		p.is_exhausted = p.stamina <= 0.0
	else:
		p.stamina = minf(p.stamina + 9.6 * delta, 100.0)
		if p.stamina > 35.0:
			p.is_exhausted = false
	var speed := p.sprint_speed if sprint else p.walk_speed * (0.8 if p.is_exhausted else 1.0)
	p.velocity = Vector3(dir.x * speed, p.velocity.y, dir.z * speed)
	p.set_look(atan2(-dir.x, -dir.z), 0.0)
	return false


## Уйти от ближайшей метки на полу, если стоим в ней.
func dodge(b: BossArena) -> Variant:
	if lazy:
		return null
	var pp := b.player_pos()
	for n in b.get_children():
		if n is MeshInstance3D and n.material_override is ShaderMaterial and n.material_override.shader == BossArena.WARN:
			var s: Vector2 = (n.mesh as PlaneMesh).size
			var d: Vector3 = pp - n.position
			d.y = 0.0
			if n.material_override.get_shader_parameter("round_shape"):
				if d.length() < s.x * 0.5 + 0.2:
					return pp + (d.normalized() if d.length() > 0.1 else Vector3(1, 0, 0)) * 2.5
			elif absf(d.x) < s.x * 0.5 + 0.35 and absf(d.z) < s.y * 0.5 + 0.35:
				return pp + Vector3((1.0 if d.x >= 0.0 else -1.0) * 2.5, 0, 0)
	return null


func concierge() -> void:
	var b := await begin("concierge", 240) as ConciergeBoss
	ok("concierge arena", b != null)
	var seen_grid := false
	AdminState.god = not fair
	await wait(0.4)
	await shot("c1_start")
	build_grid(b, -14.0, 14.0, -28.0, 0.0)
	var t := 0.0
	var seen := {}
	while is_instance_valid(b) and b.active and t < 240.0 and is_instance_valid(game) and not game._dead:
		await get_tree().physics_frame
		var dt := get_physics_process_delta_time()
		t += dt
		if not is_instance_valid(b) or not b.active:
			break
		track()
		if Engine.get_physics_frames() % 240 == 0:
			print("BT t=", int(t), " pos=", b.player_pos().snapped(Vector3.ONE * 0.1), " bells=", b.bells_rung, " next=", b._order[mini(b.bells_rung, 6)], " phase=", b.phase, " stun=", snappedf(b._stun, 0.1), " z=", snappedf(b._z, 0.1), " st=", int(game.player.stamina), " hp=", int(Game.health))
		if b._quiet > 0.0: seen["quiet"] = true
		if not b._carts.is_empty(): seen["cart"] = true
		for i in 2:
			if b.body.arms[i].moving(): seen["slam"] = true
		if b.phase == 1 and t > 3.0: await shot("c2_phase1")
		if seen.has("slam") and b.phase == 2: await shot("c3_phase2")
		if b._quiet > 0.0 and b._quiet < 4.0: await shot("c5_quiet")
		if b._stun > 1.5 and b._stun < 4.0 and b._stun > 0.0:
			game.player.set_look(atan2(b.player_pos().x, 30.0 + b.player_pos().z) , 0.12)
			await shot("c4_luster%d" % b.body.hits)
			continue
		if b._chase:
			var z := b.player_pos().z
			if b._chase_wait < 0.6 and b._chase_wait > 0.0 and not _shots.has("c6_crawl"):
				game.player.set_look(0.0, 0.1)
				await shot("c6_crawl")
			if b._chase_wait <= 0.0 and not seen_grid:
				seen_grid = true
				build_grid(b, -14.0, 14.0, -28.0, 46.0)
			if z > 20.0 and not _shots.has("c7_corridor"):
				game.player.set_look(PI, 0.05)
				await wait(0.05)
				game.player.set_look(0.0, 0.05)
				await wait(0.05)
				await shot("c7_corridor")
			if seen_grid:
				step(b, via(b, Vector3(0, 0, 44.5)), true, dt)
			continue
		var away = dodge(b)
		if away != null and b._quiet <= 0.0:
			step(b, away, true, dt)
			continue
		if b._stun > 0.0:
			continue
		if not lazy and b._quiet > 0.0:
			continue
		if not lazy and b.notice > 0.3:
			var off: Vector3 = b.player_pos() - b._aim
			off.y = 0.0
			var run_to: Vector3 = b.player_pos() + (off.normalized() if off.length() > 0.2 else Vector3(1, 0, 0)) * 5.0
			run_to = Vector3(clampf(run_to.x, -12.5, 12.5), 0, clampf(run_to.z, -26.0, -1.5))
			step(b, via(b, run_to), true, dt)
			continue
		var bell: Node3D = b._bell_nodes[b._order[b.bells_rung]]
		var goal := bell.position + Vector3(-signf(bell.position.x) * 1.1, 0, 0)
		if b.player_pos().distance_to(goal) < 1.0:
			bell.interact(game.player)
			continue
		step(b, via(b, goal), b._quiet <= 0.0 and b.notice < 2.0 and game.player.stamina > 30.0, dt)
	print("BT concierge time=", snappedf(t, 0.1), " damage=", _dmg, " hits=", _hits, " seen=", seen.keys())
	ok("concierge beaten", Game.bosses_beaten.has("concierge"), "dead=%s" % (game._dead if is_instance_valid(game) else "scene gone"))
	ok("concierge attacks used", seen.size() == 3, str(seen.keys()))
	await wait(2.0)


func rift() -> void:
	var b := await begin("rift", 490) as RiftBoss
	ok("rift arena", b != null)
	AdminState.god = not fair
	await wait(0.9)
	game.player.set_look(PI, 0.05)
	await wait(0.1)
	await shot("r1_start")
	build_grid(b, -12.0, 12.0, -104.0, -78.0)
	var t := 0.0
	var seen := {}
	while is_instance_valid(b) and b.active and t < 240.0 and is_instance_valid(game) and not game._dead:
		await get_tree().physics_frame
		var dt := get_physics_process_delta_time()
		t += dt
		if not is_instance_valid(b) or not b.active:
			break
		track()
		var pp := b.player_pos()
		var away = dodge(b)
		if b.phase == 1:
			if pp.z < -28.0 and not _shots.has("r2_corridor"):
				game.player.set_look(PI, 0.0)
				await shot("r2_corridor")
			var tx := 0.0
			for j in 3:
				if pp.z > b.JUNCTIONS[j] - 0.4:
					if pp.z < b.JUNCTIONS[j] + 12.0:
						tx = b.DOOR_X[b._good[j]]
					break
			if away != null and absf(tx) < 0.1:
				tx = -signf(pp.x) * 1.0 if absf(pp.x) > 0.1 else 1.0
			step(b, Vector3(tx, 0, pp.z - (1.2 if absf(pp.x - tx) > 0.3 else 2.5)), true, dt)
		elif b.phase == 2:
			seen["f%d" % b.fuses_in] = true
			if b._pull > 1.0 and b._pull < 2.6:
				seen["pull"] = true
				await shot("r5_pull")
			if t > 5.0 and b._stun <= 0.0 and b.fuses_in == 0 and not b._cracks.is_empty() and not _shots.has("r3_room"):
				game.player.set_look(0.0, 0.1)
				await shot("r3_room")
			if b._stun > 3.2 and b._stun < 3.7:
				var d := b.rift.position - pp
				game.player.set_look(atan2(-d.x, -d.z), 0.05)
				await shot("r4_arc")
			if b._pull > 0.0 and b.fuses_in >= 2:
				var best := Vector3.ZERO
				for q in b.PILLARS:
					var s: Vector3 = q + (q - Vector3(b.rift.position.x, 0, b.rift.position.z)).normalized() * 1.7
					if best == Vector3.ZERO or s.distance_to(pp) < best.distance_to(pp):
						best = s
				step(b, via(b, best), true, dt)
				continue
			if away != null:
				step(b, away, true, dt)
				continue
			var k := b.carrying()
			var goal := Vector3.ZERO
			var node: Node = null
			var bd := INF
			for i in 4:
				var free: bool = not b._socket_done[i] if k >= 0 else b._carrier[i] == 0
				if free:
					var n: Node3D = b._sockets[i] if k >= 0 else b._fuse_nodes[i]
					if n.position.distance_to(pp) < bd:
						bd = n.position.distance_to(pp)
						node = n
						goal = n.position - Vector3(signf(n.position.x) * 0.9 if k >= 0 else 0.0, 0, 0)
			if node and Vector2(goal.x - pp.x, goal.z - pp.z).length() < 0.9:
				node.interact(game.player)
			elif node:
				step(b, via(b, goal), game.player.stamina > 30.0, dt)
		else:
			if pp.x > 26.0 and not _shots.has("r6_escape"):
				game.player.set_look(PI * 0.5, 0.0)
				await shot("r6_escape_back")
				game.player.set_look(-PI * 0.5, 0.0)
				await shot("r6_escape")
			if pp.x < 11.0:
				step(b, Vector3(minf(pp.x + 3.0, 12.5), 0, -91.0), true, dt)
			else:
				step(b, Vector3(pp.x + 2.0, 0, -91.0 + (0.0 if away == null else (-1.2 if pp.z > -91.0 else 1.2))), true, dt)
	print("BT rift time=", snappedf(t, 0.1), " damage=", _dmg, " hits=", _hits, " seen=", seen.keys())
	ok("rift beaten", Game.bosses_beaten.has("rift"), "dead=%s" % (game._dead if is_instance_valid(game) else "scene gone"))
	ok("rift stages seen", seen.size() >= 5, str(seen.keys()))
	await wait(0.5)
