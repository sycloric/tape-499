extends Node
## Проверка модели напарника: 4 слота рядом, все анимации, наклон взгляда,
## фонарик. Запуск:
## xvfb-run -a godot --path . --rendering-driver vulkan -s tools/teammate_test_boot.gd -- --out=/tmp/tm
var out := "/tmp/tm"
var puppets: Array[RemotePlayer] = []
var game: Node

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	_run()

func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("SHOT ", name)

## Ждать по игровому времени (под xvfb кадры медленные, а delta обрезается).
func wait(t: float) -> void:
	var acc := 0.0
	while acc < t:
		await get_tree().process_frame
		acc += get_process_delta_time()

func start_game(room: int) -> Node:
	var g = get_node("/root/Game")
	g._reset_run()
	g.room = room
	g.cutscenes_seen = ["intro"]
	g.checkpoint = g._snapshot()
	get_tree().change_scene_to_file(g.GAME)
	await wait(2.5)
	return get_tree().current_scene

## Состояние в формате сети: [x, y, z, yaw, pitch, флаги, комната, здоровье].
func st(p: Vector3, yaw: float, pitch := 0.0, crouch := false, light := true, hidden := false, alive := true, sprint := false) -> Array:
	var f := (1 if crouch else 0) | (2 if light else 0) | (4 if hidden else 0) | (8 if alive else 0) | (16 if sprint else 0)
	return [p.x, p.y, p.z, yaw, pitch, f, game.current.index, 100]

func _run() -> void:
	game = await start_game(5)
	game._finished = true   # монстры и смерть не мешают
	var p: Player = game.player
	var c: Chamber = game.current
	var base: Vector3 = p.global_position
	var fwd := -p.global_transform.basis.z
	var right := p.global_transform.basis.x
	fwd.y = 0; fwd = fwd.normalized()
	for i in 4:
		var rp := RemotePlayer.new()
		rp.name = "Mate%d" % i
		game.add_child(rp)
		rp.set_teammate(100 + i, ["Nikita", "Ghost", "Mira", "R1NO"][i], Net.PLAYER_COLORS[i], i)
		puppets.append(rp)
	var face_me := atan2(fwd.x, fwd.z)   # повернуть лицом к камере
	var line := func(k: int) -> Vector3: return base + fwd * 3.4 + right * ((k - 1.5) * 0.95)
	for i in 4:
		puppets[i].apply_state(st(line.call(i), face_me, 0.0, false, i % 2 == 0))
	p.set_look(p.rotation.y, -0.12)
	await wait(4.5)
	await shot("t_lineup_idle")
	print("TM vars: ", puppets.map(func(r): return r.slot))
	print("TM anims: ", puppets[0]._anim.get_animation_list())
	# Наклон взгляда: двое смотрят вверх, двое вниз.
	for i in 4:
		puppets[i].apply_state(st(line.call(i), face_me, 0.8 if i < 2 else -0.8, false, true))
	await wait(0.8)
	await shot("t_pitch")
	# Ходьба/бег/присед: двигаем вбок перед камерой.
	var side_yaw := atan2(-right.x, -right.z)
	var modes := [["walk", 2.4, false, false], ["run", 5.0, false, true], ["crouch", 1.2, true, false]]
	for m in modes:
		var t := 0.0
		var x0 := -1.6
		var shot_done := false
		while t < 1.6:
			var dt := get_process_delta_time()
			t += dt
			for i in 4:
				var pos: Vector3 = base + fwd * (2.6 + i * 0.9) + right * (x0 + t * float(m[1]) - i * 0.4)
				puppets[i].apply_state(st(pos, side_yaw, 0.0, m[2], true, false, true, m[3]))
			await get_tree().process_frame
			if t > 0.75 and not shot_done:
				shot_done = true
				await shot("t_" + m[0])
		print("TM ", m[0], " cur=", puppets[0]._cur, " speed=", snappedf(puppets[0]._speed, 0.01), " scale=", snappedf(puppets[0]._anim.speed_scale, 0.01))
	# Шкаф: залезть и вылезти.
	for i in 4:
		puppets[i].apply_state(st(line.call(i), face_me))
	await wait(0.8)
	puppets[1].apply_state(st(line.call(1), face_me, 0.0, false, true, true))
	await wait(0.3)
	await shot("t_wardrobe_enter")
	await wait(1.0)
	print("TM hidden visible=", puppets[1].visible, " delay=", puppets[1]._hide_delay, " was=", puppets[1]._was_hidden, " hid=", puppets[1].hidden_in_wardrobe)
	puppets[1].apply_state(st(line.call(1), face_me))
	await wait(0.3)
	await shot("t_wardrobe_exit")
	# Смерть.
	puppets[2].apply_state(st(line.call(2), face_me, 0.0, false, true, false, false))
	await wait(1.9)
	await shot("t_death")
	print("TM dead visible=", puppets[2].visible, " cur=", puppets[2]._cur)
	# Близко, тёмная комната, фонарики.
	for i in 4:
		puppets[i].apply_state(st(base + fwd * 2.0 + right * ((i - 1.5) * 0.8), face_me, -0.1, false, true))
	await wait(2.0)
	await shot("t_close")
	print("TEST_DONE")
	get_tree().quit()
