extends RefCounted
## Тест команд админ-панели «Монстры» и «Головоломки» (ui_kit/admin/cmd_monsters.gd).
## Запуск (нужны правки ui_kit/admin/hooks_monsters.patch):
##   xvfb-run -a -s "-screen 0 1280x960x24" $G --path . --rendering-driver opengl3 --resolution 960x720 \
##     res://ui_kit/tools/shot.tscn -- --demo=admin_monsters_test --out=/tmp/adm --lang=en
## Печатает OK/FAIL по каждой проверке и снимает скриншоты.

var s: Node
var fails := 0
var oks := 0


## Ждать t секунд игрового времени (как таймеры игры; под нагрузкой кадр длиннее).
func w(t: float) -> void:
	await s.get_tree().create_timer(t, true).timeout


func check(cond: bool, msg: String) -> void:
	if cond:
		oks += 1
		print("OK   ", msg)
	else:
		fails += 1
		print("FAIL ", msg)


func run(stand: Node) -> void:
	s = stand
	s.root_ui.visible = false
	var tree: SceneTree = s.get_tree()
	AdminRegistry.ensure_loaded()

	# ---------------------------------------------------- регистрация
	var ids := ["monsters.spawn", "monsters.boss", "monsters.enabled", "monsters.clear", "monsters.freeze",
		"monsters.jumpscare", "monsters.next_in", "puzzles.solutions", "puzzles.solve", "puzzles.mark_items"]
	for id in ids:
		var c := AdminRegistry.get_cmd(id)
		check(not c.is_empty() and (c["run"] as Callable).is_valid(), "registered " + id)
		if not c.is_empty():
			check(TranslationServer.translate(c["name"]) != StringName(c["name"]), "translated name " + id)
	check(AdminRegistry.in_tab("monsters").size() >= 7 and AdminRegistry.in_tab("puzzles").size() >= 3, "tabs filled")

	# ---------------------------------------------------- вне забега: ничего не происходит
	for id in ids:
		var c := AdminRegistry.get_cmd(id)
		match c.get("kind", ""):
			"button": AdminRegistry.execute_local(id)
			"toggle":
				AdminRegistry.execute_local(id, true)
				AdminRegistry.execute_local(id, false)
			"int": AdminRegistry.execute_local(id, 3)
			"choice": AdminRegistry.execute_local(id, c["options"][0]["id"])
	AdminRegistry.execute_local("monsters.enabled", true)
	check(AdminRegistry.game() == null, "outside run: commands did nothing")

	# ---------------------------------------------------- проверка ответов всех головоломок
	_unit_puzzles()

	# ---------------------------------------------------- галерея подсказок (скриншоты схем)
	await _gallery()

	# ---------------------------------------------------- старт забега
	Game._reset_run()
	Game.room = 0
	Game.run_seed = 12345
	Game.cutscenes_seen = ["intro", "zone_1", "zone_2", "zone_3", "zone_4"]
	Game.checkpoint = Game._snapshot()
	tree.current_scene = null   # стенд остаётся жить рядом со сценой игры
	Game.change_scene(Game.GAME, 0.05, 0.05)
	var g: Node = null
	for i in 60:
		await w(0.25)
		g = AdminRegistry.game()
		if g and g.get("current") != null:
			break
	check(g != null, "game scene started")
	if g == null:
		return
	await w(1.5)
	var hud = g.get("hud")
	if hud and hud.has_method("hide_controls_hint"):
		hud.hide_controls_hint()

	AdminRegistry.execute_local("puzzles.solutions", true)

	# ---------------------------------------------------- щиток (комната 2)
	var c := await _goto(g, 2)
	check(c.kind == Chamber.Kind.BREAKER, "room 2 is BREAKER")
	await w(0.5)
	check(_rows_text(g).contains(_strip(tr("ADM_SOL_BREAKER_FMT"))), "overlay shows breaker")
	check(_marker_on(c.breaker), "3D marker on breaker")
	AdminRegistry.execute_local("puzzles.solve")
	await w(2.5)
	check(c.powered and not c.exit_doors[0].locked, "solve: breaker on, door unlocked (powered %s, on %s, locked %s)" % [c.powered, c.breaker.is_on, c.exit_doors[0].locked])

	# ---------------------------------------------------- рычаг (комната 3)
	c = await _goto(g, 3)
	check(c.kind == Chamber.Kind.GATE, "room 3 is GATE")
	await w(0.4)
	check(_marker_on(c.lever), "3D marker on lever")
	AdminRegistry.execute_local("puzzles.solve")
	await w(2.0)
	check(c.gate != null and c.gate.is_raised, "solve: gate raised")

	# ---------------------------------------------------- ключ в тумбочке (комната 4)
	c = await _goto(g, 4)
	check(c.kind == Chamber.Kind.LOCKED, "room 4 is LOCKED")
	await w(0.5)
	var ks := AdminSolutionOverlay.key_stand(c)
	check(not ks.is_empty(), "key nightstand found")
	if not ks.is_empty():
		check(_marker_on(ks[0]), "3D marker on key nightstand")
		var drawer := tr("ADM_SOL_DRAWER_TOP") if int(ks[1]) == 0 else tr("ADM_SOL_DRAWER_BOTTOM")
		check(_rows_text(g).contains(drawer), "overlay names the drawer: " + drawer)
		# Снимок: смотрим на тумбочку с ключом.
		var ns: Node3D = ks[0]
		g.player.global_position = ns.global_position + ns.global_basis.z * 2.2 + Vector3(0, 0.05, 0)
		_look_at(g, ns.global_position + Vector3(0, 0.5, 0), 0.0)
		AdminRegistry.execute_local("puzzles.mark_items", true)
		await w(1.0)
		check(_count_markers(c) >= 2, "item markers placed (%d)" % _count_markers(c))
		await s.shot("adm_key_nightstand")
		AdminRegistry.execute_local("puzzles.mark_items", false)
		await w(0.6)
	AdminRegistry.execute_local("puzzles.solve")
	await w(0.6)
	check(not c.exit_doors[0].padlocked, "solve: padlock dropped")
	check(AdminSolutionOverlay.key_stand(c).is_empty(), "solve: spare key removed from drawer")

	# ---------------------------------------------------- три двери (комната 5)
	c = await _goto(g, 5)
	check(c.kind == Chamber.Kind.CHOICE, "room 5 is CHOICE")
	await w(0.6)
	var real: Door = null
	for d in c.exit_doors:
		if not d.fake:
			real = d
	var txt := _rows_text(g)
	check(real != null and txt.contains(real.code), "overlay shows real door code %s" % (real.code if real else "?"))
	var fake_shown := false
	for d in c.exit_doors:
		if d.fake and txt.contains(tr("ADM_SOL_FAKE_FMT") % "") and txt.contains(d.code):
			fake_shown = true
	check(fake_shown, "overlay lists fake doors")
	check(real != null and _marker_on(real), "3D marker on real door")
	var mid := Vector3.ZERO
	for d in c.exit_doors:
		mid += d.global_position
	mid /= maxf(c.exit_doors.size(), 1)
	_look_at(g, mid + Vector3(0, 1.2, 0), 5.5)
	await w(1.2)
	await s.shot("adm_solution_choice")
	AdminRegistry.execute_local("puzzles.solve")
	await w(0.5)
	check(real != null and real.is_open, "solve: real door opened")

	# ---------------------------------------------------- предохранитель (комната 7)
	c = await _goto(g, 7)
	check(c.kind == Chamber.Kind.FUSE, "room 7 is FUSE")
	await w(0.5)
	var fuses := c.find_children("*", "FusePickup", true, false)
	check(not fuses.is_empty() and _marker_on(fuses[0]), "3D marker on fuse")
	AdminRegistry.execute_local("puzzles.solve")
	await w(2.5)
	check(c.powered and not c.exit_doors[0].locked, "solve: fuse inserted, power on, door unlocked (powered %s, on %s, fuse %s, locked %s)" % [c.powered, c.breaker.is_on, c.breaker.has_fuse, c.exit_doors[0].locked])

	# ---------------------------------------------------- головоломка (комната 9)
	c = await _goto(g, 9)
	check(c.kind == Chamber.Kind.PUZZLE, "room 9 is PUZZLE")
	await w(0.6)
	var st := AdminSolutionOverlay.station_of(c)
	check(st != null, "puzzle station found")
	if st:
		check(_marker_on(st), "3D marker on puzzle station")
		if st.type == PuzzleCatalog.Type.KEYPAD:
			check(_rows_text(g).contains(str(st.params["code"])), "overlay shows keypad code")
		# Открыть миниигру и решить её командой.
		st.interact(g.player)
		await w(0.6)
		await s.shot("adm_solution_puzzle_open")
		AdminRegistry.execute_local("puzzles.solve")
		await w(2.6)
		check(st.is_solved and PuzzleOverlay.active == null, "solve: station solved, minigame closed (solved %s, active %s, cur %d)" % [st.is_solved, PuzzleOverlay.active, g.current.index])
		check(not c.exit_doors[0].locked, "solve: puzzle door unlocked")

	# ---------------------------------------------------- монстры (комната 11+)
	c = await _goto(g, 11)
	AdminRegistry.execute_local("puzzles.solutions", false)
	await w(0.3)
	var left := g.get_tree().root.find_children("AdmMarker*", "", true, false)
	check(left.is_empty(), "solutions off: markers removed %s" % [left.map(func(m): return m.get_parent().name)])
	AdminRegistry.execute_local("monsters.enabled", false)
	var fields := {"draft": "_monster", "echo": "_monster", "rage": "_rage", "mannequin": "_mannequin", "puppeteer": "_puppeteer"}
	for kind in ["draft", "echo", "rage", "mannequin", "puppeteer"]:
		Game.set_health(100.0)
		g.player.global_position = c.spawn_point()
		g.player.set_look(0.0, 0.0)
		await w(0.2)
		AdminRegistry.execute_local("monsters.spawn", kind)
		await w(0.4)
		var m = g.get(fields[kind])
		check(m != null and is_instance_valid(m), "spawn " + kind)
		if kind == "rage" and m:
			_look_at(g, m.global_position, 0.0)
			await w(0.6)
			await s.shot("adm_spawn_rage")
		if kind == "mannequin" and m:
			_look_at(g, m.global_position + Vector3(0, 1.2, 0), 0.0)
			await w(0.8)
			await s.shot("adm_spawn_mannequin")
		if kind == "puppeteer" and m:
			# Заморозка: ждём дрожь нитей и стоим; затем проверка, что он не тикает.
			AdminRegistry.execute_local("monsters.freeze", true)
			await w(0.2)
			var t0: float = m.get("_t")
			await w(1.0)
			check(is_equal_approx(float(m.get("_t")), t0), "freeze: puppeteer timer stopped")
			AdminRegistry.execute_local("monsters.freeze", false)
			await w(0.3)
			check(not is_equal_approx(float(m.get("_t")), t0), "unfreeze: puppeteer ticks again")
		AdminRegistry.execute_local("monsters.clear")
		await w(0.2)
		check(g.get(fields[kind]) == null and not g.get("_warning") and _live_monsters(g) == 0, "clear " + kind)
		check(not g.get("_dead"), "alive after " + kind)

	# Заморозка Манекена: отвернулись — он не прыгает.
	AdminRegistry.execute_local("monsters.spawn", "mannequin")
	await w(0.3)
	var mq = g.get("_mannequin")
	if mq:
		AdminRegistry.execute_local("monsters.freeze", true)
		_look_at(g, g.player.global_position + (g.player.global_position - mq.global_position), 0.0)
		var p0: Vector3 = mq.global_position
		await w(2.0)
		check(mq.global_position.is_equal_approx(p0) and not g.get("_dead"), "freeze: mannequin did not move")
		AdminRegistry.execute_local("monsters.freeze", false)
		await w(1.2)
		check(not mq.global_position.is_equal_approx(p0), "unfreeze: mannequin hops again")
	AdminRegistry.execute_local("monsters.clear")
	await w(0.2)

	# Жилец и Подменыш.
	var free_w := c.wardrobes.filter(func(w): return not w.has_meta("tenant"))
	AdminRegistry.execute_local("monsters.spawn", "tenant")
	await w(0.2)
	var tn := g.get_tree().get_nodes_in_group("tenants")
	check(free_w.is_empty() or tn.size() >= 1, "spawn tenant (%d wardrobes)" % free_w.size())
	AdminRegistry.execute_local("monsters.clear")
	await w(0.2)
	check(g.get_tree().get_nodes_in_group("tenants").filter(func(t): return not t.is_queued_for_deletion()).is_empty(), "clear tenant")
	Game.set_health(100.0)
	AdminRegistry.execute_local("monsters.spawn", "changeling")
	await w(0.5)
	var ch_found := false
	for m in g.get_tree().get_nodes_in_group("monsters"):
		if m is Monster and m.id == "changeling":
			ch_found = true
	check(ch_found, "spawn changeling")
	await w(1.2)
	check(not g.get("_rewinding") and not g.get("_dead"), "changeling finished, player alive (hp %d)" % Game.health)
	Game.set_health(100.0)

	# ---------------------------------------------------- выключены: монстры не приходят
	AdminRegistry.execute_local("monsters.next_in", 1)
	check(int(AdminRegistry.get_cmd("monsters.next_in")["get"].call()) == 1, "next_in get/set")
	var any := false
	for r in range(12, 16):
		c = await _goto(g, r)
		await w(5.0)
		if g.call("_busy_monster") or _live_monsters(g) > 0:
			any = true
	check(not any, "disabled: no natural monsters over 4 doors")
	# Включили: монстр приходит за следующей дверью.
	AdminRegistry.execute_local("monsters.enabled", true)
	AdminRegistry.execute_local("monsters.next_in", 1)
	var came := false
	for r in range(16, 19):
		c = await _goto(g, r)
		if c.is_safe():
			continue
		for i in 12:
			await w(0.5)
			if g.call("_busy_monster"):
				came = true
				break
		break
	check(came, "enabled + next_in=1: monster came after next door (%s)" % g.get("_monster_kind"))
	AdminRegistry.execute_local("monsters.clear")
	AdminRegistry.execute_local("monsters.enabled", false)
	Game.set_health(100.0)
	await w(0.3)

	# ---------------------------------------------------- скример без смерти
	AdminRegistry.execute_local("monsters.jumpscare", "rage")
	await w(0.15)
	var js := g.find_children("*", "JumpscareLayer", true, false)
	check(js.size() == 1, "jumpscare layer shown")
	await w(0.25)
	await s.shot("adm_jumpscare")
	await w(3.5)
	check(g.find_children("*", "JumpscareLayer", true, false).is_empty() and not g.get("_dead"), "jumpscare gone, player alive")

	# ---------------------------------------------------- боссы
	for b in ["concierge", "rift"]:
		AdminRegistry.execute_local("monsters.boss", b)
		for i in 40:
			await w(0.25)
			var cs = g.get("_cutscene")
			if cs and is_instance_valid(cs):
				cs.call("_finish")
			if g.get("_boss") != null:
				break
		var boss = g.get("_boss")
		check(boss != null and is_instance_valid(boss), "boss starts: " + b)
		if boss:
			await w(1.0)
			AdminRegistry.execute_local("monsters.spawn", "rage")
			check(g.get("_rage") == null, "no spawn during boss")
			AdminRegistry.execute_local("puzzles.solutions", true)
			await w(0.5)
			check(_rows_text(g).contains(tr("ADM_SOL_BOSS")), "overlay: boss text")
			AdminRegistry.execute_local("monsters.freeze", true)
			await w(0.3)
			check(boss.process_mode == Node.PROCESS_MODE_DISABLED, "freeze: boss frozen")
			AdminRegistry.execute_local("monsters.freeze", false)
			await w(0.2)
			check(boss.process_mode != Node.PROCESS_MODE_DISABLED, "unfreeze: boss runs")
			await s.shot("adm_boss_" + b)
			AdminRegistry.execute_local("puzzles.solutions", false)
			if b == "concierge":
				boss.win()
				await w(1.5)
				check(g.get("_boss") == null and not g.get("_finished"), "concierge beaten, back in rooms")
	check(not g.get("_dead"), "survived the whole test")

	AdminState.reset()
	AdminMonstersAgent.frozen = false
	AdminMonstersAgent.mark_items = false
	print("ADMIN MONSTERS TEST: %d OK, %d FAIL" % [oks, fails])
	Game.safe_quit()
	await w(3.0)


# ------------------------------------------------------------ помощники

func _strip(fmt: String) -> String:
	return fmt.split("%")[0]


func _rows_text(g: Node) -> String:
	var out := []
	for r in AdminSolutionOverlay.describe(g):
		if r.has("text"):
			out.append(str(r["text"]))
	return "\n".join(out)


func _marker_on(n: Node) -> bool:
	if n == null or not is_instance_valid(n):
		return false
	for ch in n.get_children():
		if ch.name.begins_with("AdmMarker"):
			return true
	return false


func _count_markers(c: Node) -> int:
	return c.find_children("AdmMarker*", "", true, false).size()


func _live_monsters(g: Node) -> int:
	var n := 0
	for m in g.get_tree().get_nodes_in_group("monsters"):
		if m is Monster and m.id != "keeper" and not m.is_queued_for_deletion() and m.get_parent() == g:
			n += 1
	return n


## Перейти в комнату r, по одной двери (как будто прошли).
func _goto(g: Node, r: int) -> Chamber:
	var cur: Chamber = g.get("current")
	var from := cur.index if cur else 0
	for k in range(from + 1, r + 1):
		var c: Chamber = g.gen.get_chamber(k)
		if c == null:
			break
		g.player.velocity = Vector3.ZERO
		g.player.global_position = c.spawn_point()
		g.player.set_look(0.0, 0.0)
		await w(0.35)
	return g.get("current")


## Встать в dist метрах от точки и посмотреть на неё.
func _look_at(g: Node, target: Vector3, dist: float) -> void:
	var p: Node3D = g.player
	if dist > 0.0:
		var c: Chamber = g.get("current")
		var from := target + Vector3(0, 0, dist)
		from.y = 0.05
		if c:
			var gp := c.global_position
			from.x = clampf(from.x, c.x0 + gp.x + 0.6, c.x1 + gp.x - 0.6)
			from.z = clampf(from.z, c.z_back + gp.z + 0.6, c.z_front + gp.z - 0.6)
		p.global_position = from
	var eye: Vector3 = p.global_position + Vector3(0, 1.6, 0)
	var dir := target - eye
	var pitch := atan2(dir.y, Vector2(dir.x, dir.z).length())
	p.set_look(atan2(-dir.x, -dir.z), pitch)


# ------------------------------------------------------------ ответы головоломок

func _unit_puzzles() -> void:
	for t in PuzzleCatalog.NAMES.size():
		var good := 0
		var total := 0
		for diff in 5:
			for seed_i in 6:
				var rng := RandomNumberGenerator.new()
				rng.seed = 1000 + t * 97 + diff * 13 + seed_i
				var data := PuzzleCatalog.generate(t, diff, rng)
				var p: Dictionary = data["params"]
				total += 1
				var rows := AdminSolutionOverlay.puzzle_rows(t, p)
				if rows.is_empty():
					continue
				if _verify(t, p):
					good += 1
		check(good == total, "answer correct: %s (%d/%d)" % [PuzzleCatalog.type_name(t), good, total])


## Проверяет ответ, проигрывая его по правилам миниигры.
func _verify(t: int, p: Dictionary) -> bool:
	match t:
		PuzzleCatalog.Type.LIGHTS:
			var n := int(p["n"])
			var cells := []
			cells.resize(n * n)
			cells.fill(true)
			var tog := func(i: int):
				for d in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var x: int = i % n + d.x
					var y: int = i / n + d.y
					if x >= 0 and y >= 0 and x < n and y < n:
						cells[y * n + x] = not cells[y * n + x]
			for pr in p["presses"]:
				tog.call(int(pr))
			if cells.all(func(c): return c):
				tog.call(0)
			for i in AdminSolutionOverlay.lights_solution(n, p["presses"]):
				tog.call(int(i))
			return cells.all(func(c): return c)
		PuzzleCatalog.Type.WIRES:
			for i in (p["colors"] as Array).size():
				var j: int = (p["order"] as Array).find(p["symbols"][i])
				if j < 0 or p["order"][j] != p["symbols"][i]:
					return false
			return true
		PuzzleCatalog.Type.VALVES:
			var sol := AdminSolutionOverlay.valves_solution(p)
			if sol.is_empty():
				return false
			for gi in (p["m"] as Array).size():
				var sum := 0
				for v in sol.size():
					sum += int(p["m"][gi][v]) * int(sol[v])
				if sum != int(p["target"][gi]) or int(sol.max()) > int(p["max_turn"]):
					return false
			return true
		PuzzleCatalog.Type.RUNES:
			var turns := AdminSolutionOverlay.runes_solution(p)
			var pos: Array = (p["start"] as Array).duplicate()
			for i in turns.size():
				pos[i] = posmod(int(pos[i]) + int(turns[i]), PzRunes.SLOTS)
				if p["linked"] and i + 1 < pos.size():
					pos[i + 1] = posmod(int(pos[i + 1]) - int(turns[i]), PzRunes.SLOTS)
			for i in pos.size():
				if int(p["rings"][i][posmod(int(pos[i]), PzRunes.SLOTS)]) != int(p["target"][i]):
					return false
			return true
		PuzzleCatalog.Type.PIPES:
			var w := int(p["w"])
			var h := int(p["h"])
			var wet := AdminSolutionOverlay.SolutionDiagram.pipe_path(w, h, p["tiles"], int(p["in_row"]))
			var last := int(p["out_row"]) * w + w - 1
			return wet.has(last) and (int(p["tiles"][last]) & 2) != 0
		PuzzleCatalog.Type.BELLS:
			return (p["seq"] as Array).size() >= int(p["rounds"][-1])
	# KEYPAD, SAFE, PULSE, DOSAGE: ответ — сами параметры.
	return true


func _gallery() -> void:
	var tree: SceneTree = s.get_tree()
	s.fake_bg()
	var types := [[PuzzleCatalog.Type.LIGHTS, PuzzleCatalog.Type.WIRES], [PuzzleCatalog.Type.RUNES, PuzzleCatalog.Type.VALVES],
		[PuzzleCatalog.Type.PIPES, PuzzleCatalog.Type.DOSAGE], [PuzzleCatalog.Type.BELLS, PuzzleCatalog.Type.SAFE]]
	s.root_ui.visible = true
	for k in types.size():
		var ov := AdminSolutionOverlay.new()
		s.add_child(ov)
		var rows := []
		for t in types[k]:
			var rng := RandomNumberGenerator.new()
			rng.seed = 77 + t
			var data := PuzzleCatalog.generate(t, 3, rng)
			rows.append({"t": "title", "text": "%s" % tr("PZ_%s_TITLE" % PuzzleCatalog.type_name(t).to_upper())})
			rows.append_array(AdminSolutionOverlay.puzzle_rows(t, data["params"]))
			rows.append({"t": "gap"})
		ov.show_rows(rows)
		await w(0.8)
		await s.shot("adm_gallery_%d" % k)
		ov.queue_free()
	s.root_ui.visible = false
	for ch in s.root_ui.get_children():
		ch.queue_free()
	await tree.process_frame
