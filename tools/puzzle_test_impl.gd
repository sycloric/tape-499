extends Node
## Проверка головоломок, боковых комнат и сундуков (в сборку не входит).
## Запуск:
##   godot --headless --path . -s tools/puzzle_test.gd                 (логика)
##   PZ_MODE=shots PZ_OUT=/tmp/pz godot --path . -s tools/puzzle_test.gd (скриншоты миниигр)
##   PZ_MODE=world PZ_OUT=/tmp/pz godot --path . -s tools/puzzle_test.gd (скриншоты в игре)

var out := "user://pz"
var fails := 0


var root: Window


func _ready() -> void:
	root = get_tree().root
	Engine.max_fps = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	await get_tree().process_frame
	var mode := OS.get_environment("PZ_MODE")
	if OS.get_environment("PZ_OUT") != "":
		out = OS.get_environment("PZ_OUT")
	DirAccess.make_dir_recursive_absolute(out)
	var lang := OS.get_environment("PZ_LANG")
	if lang != "":
		TranslationServer.set_locale(lang)
	match mode:
		"shots":
			await _shots()
		"world":
			await _world()
		_:
			await _logic()
	print("PZ_FAILS ", fails)
	get_tree().quit(1 if fails > 0 else 0)


func _check(ok: bool, what: String) -> void:
	if ok:
		print("  ok   ", what)
	else:
		fails += 1
		print("  FAIL ", what)


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(out.path_join(name + ".png"))
	print("SHOT ", name)


## Создаёт миниигру с параметрами, как в игре.
func _make(t: int, diff: int, seed_v: int) -> PuzzleOverlay:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var data := PuzzleCatalog.generate(t, diff, rng)
	var o := PuzzleCatalog.make_overlay(t)
	var p: Dictionary = data["params"]
	var flags := []
	for c in data["clues"]:
		flags.append(true)
	PuzzleCatalog.apply_memo(t, p, data["clues"], flags)
	o.params = p
	o.difficulty = diff
	o.set_meta("clues", data["clues"])
	return o


## Решает миниигру «руками» через её же методы.
func _solve(o: PuzzleOverlay) -> bool:
	var solved_flag := [false]
	o.finished.connect(func(ok: bool): solved_flag[0] = ok)
	if o is PzKeypad:
		for d in (o as PzKeypad).code:
			o._on_button(d)
	elif o is PzLights:
		var l := o as PzLights
		# Нажатия обратимы: повторяем исходные нажатия (и фиктивное, если было).
		var presses: Array = l.params.get("presses", [])
		for p in presses:
			l._on_button(int(p))
		if not l.cells.all(func(c): return c):
			l._on_button(0)
	elif o is PzWires:
		var w := o as PzWires
		for i in w.n:
			w._on_button("L%d" % i)
			w._on_button("R%d" % w.order.find(w.answer[i]))
		w._on_button("test")
	elif o is PzValves:
		var v := o as PzValves
		var mx := v.max_turn
		var found := false
		for a in mx + 1:
			for b in mx + 1:
				for c in mx + 1:
					v.turns = [a, b, c]
					var ok := true
					for g in 3:
						if v._value(g) != int(v.target[g]):
							ok = false
					if ok:
						found = true
						break
				if found: break
			if found: break
	elif o is PzSafe:
		var s := o as PzSafe
		for n in s.combo:
			while s.dial != int(n):
				s._rotate(1)
			s._set_number()
	elif o is PzBells:
		var b := o as PzBells
		for r in b.rounds.size():
			while b._playing:
				await get_tree().process_frame
			for i in int(b.rounds[r]):
				b._press(int(b.seq[i]))
			await _wait(1.2)
	elif o is PzPulse:
		var pl := o as PzPulse
		var tries := 0
		while pl.hits < pl.need and tries < 4000 and not pl.solved:
			await get_tree().process_frame
			tries += 1
			for x in pl._beats:
				if absf(x - PzPulse.WIN_X) <= PzPulse.WIN_W * 0.5:
					pl._hit()
					break
	elif o is PzDosage:
		var d := o as PzDosage
		for i in 3:
			while int(d.cur[i]) < int(d.dose[i]):
				d._change(i, 1)
		d._on_button("go")
	elif o is PzRunes:
		var r := o as PzRunes
		for i in r.rings.size():
			var guard := 0
			while r._top(i) != int(r.target[i]) and guard < 9:
				r._turn(i, 1)
				guard += 1
	elif o is PzPipes:
		var pp := o as PzPipes
		# Путь собран с поворотом 0: возвращаем все куски в исходное положение.
		for i in pp.rot.size():
			pp.rot[i] = 0
		pp._turn(0, 0)
	elif o is PzCombo:
		var cb := o as PzCombo
		for i in cb.wheels.size():
			cb.wheels[i] = int(cb.code[i])
		cb._try()
	await _wait(2.6 if (o is PzValves or o is PzPipes) else 1.6)
	return solved_flag[0]


func _logic() -> void:
	print("== logic: every puzzle at every difficulty, several seeds")
	var only_types := OS.get_environment("PZ_TYPES")
	for t in PuzzleCatalog.NAMES.size():
		if only_types != "" and not PuzzleCatalog.NAMES[t] in only_types.split(","):
			continue
		for diff in 5:
			for s in 2:
				var o := _make(t, diff, 1000 * t + 10 * diff + s)
				root.add_child(o)
				await _frames(2)
				var ok := await _solve(o)
				_check(ok, "%s diff %d seed %d" % [PuzzleCatalog.NAMES[t], diff, s])
				if is_instance_valid(o) and not o.is_queued_for_deletion():
					o.close(false)
				await _frames(2)
	var cb := PzCombo.new()
	cb.params = {"code": "407"}
	root.add_child(cb)
	await _frames(2)
	_check(await _solve(cb), "combo chest lock")
	# Неверный ввод не открывает.
	var kp := _make(PuzzleCatalog.Type.KEYPAD, 1, 5)
	var done := [false]
	kp.finished.connect(func(ok: bool): done[0] = ok)
	root.add_child(kp)
	await _frames(2)
	var wrong := ""
	for ch in kp.code:
		wrong += str((int(ch) + 1) % 10)
	for ch in wrong:
		kp._on_button(ch)
	await _wait(0.6)
	_check(not done[0] and not kp.solved, "keypad rejects a wrong code")
	kp.close(false)
	await _frames(2)

	if OS.get_environment("PZ_QUICK") != "":
		return
	print("== loot balance (1000 rolls per tier)")
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for tier in ["wood", "iron", "safe", "medcab"]:
		for zone in [0, 4]:
			var money := 0
			var items := 0
			for i in 1000:
				for it in LootTable.roll(tier, zone, rng):
					if it["id"] == "money":
						money += int(it["amount"])
					else:
						items += 1
			print("  %s zone %d: avg money %.1f, items per chest %.2f" % [tier, zone, money / 1000.0, items / 1000.0])

	print("== level: rooms 0..499 build with puzzles and side rooms")
	Game._reset_run()
	var kinds := {}
	var side_total := 0
	var types := {}
	for zone in 5:
		var gen := LevelGenerator.new()
		var holder := Node3D.new()
		root.add_child(holder)
		gen.start(holder, zone * 100)
		for r in range(zone * 100, zone * 100 + 100, 1):
			for c in gen.ensure(r):
				kinds[c.kind] = kinds.get(c.kind, 0) + 1
				var chests := c.get_children().filter(func(n): return n is Chest).size()
				side_total += chests
				if c.kind == Chamber.Kind.PUZZLE:
					var st: PuzzleStation = c.get_meta("pz_station", null)
					if st == null:
						_check(false, "room %d has a puzzle station" % c.index)
					if st:
						var key := "%d:%s" % [zone, PuzzleCatalog.NAMES[st.type]]
						types[key] = types.get(key, 0) + 1
						var locked := c.exit_doors.all(func(d): return d.locked)
						if not locked:
							_check(false, "room %d exit locked until solved" % c.index)
			gen.prune(r - 2)
		holder.queue_free()
		await _frames(2)
	print("  kinds: ", kinds)
	print("  chests in side rooms: ", side_total)
	print("  puzzle types by zone: ", types)
	_check(kinds.get(Chamber.Kind.PUZZLE, 0) > 40, "puzzle rooms appear often enough")


## Скриншоты всех миниигр.
func _shots() -> void:
	var names := PuzzleCatalog.NAMES
	var lang := TranslationServer.get_locale().substr(0, 2)
	for t in names.size():
		var o := _make(t, 2 if t != PuzzleCatalog.Type.RUNES else 4, 77 + t)
		root.add_child(o)
		await _wait(1.0)
		# Немного «поиграть», чтобы было видно состояние.
		if o is PzWires:
			o._on_button("L0")
			o._on_button("R1")
			o._on_button("L1")
		elif o is PzKeypad:
			o._on_button(str(o.code[0]))
		elif o is PzBells:
			await _wait(2.0)
		elif o is PzPulse:
			await _wait(1.5)
		await _frames(3)
		await _shot("pz_%02d_%s_%s" % [t, names[t], lang])
		o.close(false)
		await _frames(3)
	var cb := PzCombo.new()
	cb.params = {"code": "407", "memo": [tr("PZ_MEMO_CHEST_FMT") % "407"]}
	root.add_child(cb)
	await _wait(0.8)
	await _shot("pz_10_combo_" + lang)
	cb.close(false)
	await _frames(2)
	# Записки крупно.
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for t in [PuzzleCatalog.Type.WIRES, PuzzleCatalog.Type.DOSAGE, PuzzleCatalog.Type.SAFE, PuzzleCatalog.Type.RUNES, PuzzleCatalog.Type.KEYPAD]:
		var data := PuzzleCatalog.generate(t, 3, rng)
		var n := PzNote.new()
		n.params = {"clue": data["clues"][0]}
		root.add_child(n)
		await _wait(0.6)
		await _shot("note_%s_%s" % [names[t], lang])
		n.close(true)
		await _frames(2)
	# Решённая головоломка: печать «ОТКРЫТО».
	var o2 := _make(PuzzleCatalog.Type.DOSAGE, 1, 3)
	root.add_child(o2)
	await _wait(0.5)
	for i in 3:
		while int(o2.cur[i]) < int(o2.dose[i]):
			o2._change(i, 1)
	o2._on_button("go")
	await _wait(0.5)
	await _shot("pz_solved_" + lang)
	await _wait(1.5)


## В игре: комнаты с головоломками, станции, боковые комнаты, сундуки.
func _world() -> void:
	Settings.apply_preset(1)
	Settings.set_value("vhs", false)
	if OS.get_environment("PZ_LANG") != "":
		Settings.set_value("language", OS.get_environment("PZ_LANG"))
	Settings.apply_all()
	var only := OS.get_environment("PZ_ONLY")
	# Найдём комнаты нужного вида по генератору (без построения сцены).
	var gen := LevelGenerator.new()
	var holder := Node3D.new()
	root.add_child(holder)
	gen.start(holder, 0)
	var puzzle_rooms := {}
	var side_rooms := []
	for r in range(1, 499):
		for c in gen.ensure(r):
			if c.kind == Chamber.Kind.PUZZLE:
				var st: PuzzleStation = c.get_meta("pz_station")
				if not puzzle_rooms.has(st.type):
					puzzle_rooms[st.type] = c.index
			var chests := c.get_children().filter(func(n): return n is Chest)
			if chests.size() >= 1 and side_rooms.size() < 4 and c.kind != Chamber.Kind.PUZZLE:
				side_rooms.append(c.index)
		gen.prune(r - 2)
		if puzzle_rooms.size() >= PuzzleCatalog.NAMES.size() and side_rooms.size() >= 4:
			break
	holder.queue_free()
	await _frames(2)
	print("puzzle rooms: ", puzzle_rooms, " side rooms: ", side_rooms)

	for t in puzzle_rooms:
		if only != "" and only != PuzzleCatalog.NAMES[t] and only != "puzzles":
			continue
		await _enter(puzzle_rooms[t])
		var g: Node = get_tree().current_scene
		var c: Chamber = g.gen.get_chamber(puzzle_rooms[t])
		var st: PuzzleStation = c.get_meta("pz_station")
		var hy: float = (PuzzleCatalog.STATIONS[t]["box"][1] as Vector3).y
		await _look_at_node(g, st, 2.0, hy)
		await _shot("w_%02d_%s_station" % [t, PuzzleCatalog.NAMES[t]])
		# Подсказка.
		if not st.clues.is_empty():
			var cl: PuzzleClue = st.clues[0]
			await _look_at_node(g, cl, 1.3, cl.height + 0.15)
			await _shot("w_%02d_%s_clue" % [t, PuzzleCatalog.NAMES[t]])
		# Решение: дверь открывается.
		await _look_at_node(g, st, 1.8, hy)
		st._on_finished(true)
		await _wait(2.2)
		await _shot("w_%02d_%s_solved" % [t, PuzzleCatalog.NAMES[t]])
		_check(c.exit_doors.all(func(d): return not d.locked), "%s: door unlocked after solving" % PuzzleCatalog.NAMES[t])

	if only == "" or only == "side":
		for r in side_rooms:
			await _enter(r)
			var g: Node = get_tree().current_scene
			var c: Chamber = g.gen.get_chamber(r)
			var chests := c.get_children().filter(func(n): return n is Chest)
			var ch: Chest = chests[0]
			await _look_at_node(g, ch, 1.9, 0.3)
			await _shot("w_side_%03d_closed" % r)
			if ch.lock == Chest.Lock.NONE:
				ch.open()
			else:
				ch._unlock()
			await _wait(1.6)
			await _look_at_node(g, ch, 1.2, 0.2, 1.35)
			await _shot("w_side_%03d_open" % r)
			var picks := ch.get_children().filter(func(n): return n is Pickup)
			_check(picks.size() > 0, "room %d chest has loot (%d)" % [r, picks.size()])
			# Вид на проём из комнаты.
			var p: Player = g.player
			var cz: float = ch.global_position.z
			p.global_position = Vector3((c.x0 + c.x1) * 0.5 + c.global_position.x, 0.05, cz)
			var dir: Vector3 = (ch.global_position - p.global_position)
			p.set_look(atan2(-dir.x, -dir.z), -0.05)
			await _wait(0.5)
			await _shot("w_side_%03d_doorway" % r)


## Начинает забег на комнату раньше (стартовая комната всегда «START»),
## потом ставит игрока в комнату r.
func _enter(r: int) -> void:
	Game._reset_run()
	Game.room = r - 1
	Game.checkpoint = Game._snapshot()
	get_tree().change_scene_to_file(Game.GAME)
	await _wait(2.5)
	var g: Node = get_tree().current_scene
	var c: Chamber = g.gen.get_chamber(r)
	g.player.global_position = c.spawn_point() + c.global_position
	await _wait(1.0)


## Ставит игрока на dist метров перед узлом (по его +Z) и смотрит на точку на высоте h.
func _look_at_node(g: Node, n: Node3D, dist: float, h: float, eye := 1.6) -> void:
	var p: Player = g.player
	var fwd := n.global_transform.basis.z.normalized()
	var target := n.global_position + Vector3(0, h, 0)
	var pos := n.global_position + fwd * dist
	pos.y = 0.05
	p.global_position = pos
	p.velocity = Vector3.ZERO
	var d := target - (pos + Vector3(0, eye, 0))
	var yaw := atan2(-d.x, -d.z)
	var pitch := atan2(d.y, Vector2(d.x, d.z).length())
	p.set_look(yaw, pitch)
	var fl := p.get_node_or_null("Head/Camera3D/Flashlight")
	if fl and fl.has_method("set_on"):
		fl.set_on(true)
	await _wait(0.8)
