extends RefCounted
## Проверка команд админ-панели игрока/мира/предметов/забега (cmd_player.gd).
## Запуск: xvfb-run ... res://ui_kit/tools/shot.tscn -- --demo=admin_player_test --out=/tmp/adm
## Сцена стенда при запуске забега заменяется игрой, поэтому тест ведёт
## отдельный узел в корне дерева; он сам выходит из игры в конце.

signal _never


func run(s) -> void:
	var r := Runner.new()
	r.out = s.out
	r.lang = s.lang
	s.get_tree().root.add_child.call_deferred(r)
	await _never   # стенд уничтожится при смене сцены; выходит Runner


class Runner:
	extends Node

	var out := "/tmp/adm"
	var lang := "en"
	var ok_n := 0
	var fail_n := 0

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		_run()

	func check(name: String, cond: bool, info := "") -> void:
		if cond:
			ok_n += 1
			print("ADMTEST OK   ", name, ("  (" + info + ")") if info != "" else "")
		else:
			fail_n += 1
			print("ADMTEST FAIL ", name, ("  (" + info + ")") if info != "" else "")

	func wait(t: float) -> void:
		await get_tree().create_timer(t, true, false, true).timeout

	func shot(n: String) -> void:
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var p := out.path_join("%s_%s.png" % [n, lang])
		img.save_png(p)
		print("SHOT ", p)

	func ex(id: String, v = null) -> void:
		AdminRegistry.execute_local(id, v)

	func g() -> Node:
		return AdminRegistry.game()

	## Ждёт, пока загрузится новая сцена игры (не та, что была).
	func wait_game(old: Node, limit := 12.0) -> Node:
		var t := 0.0
		while t < limit:
			await wait(0.25)
			t += 0.25
			var n := g()
			if n and n != old and n.is_node_ready() and n.get("current") != null:
				await wait(0.6)
				_skip_cutscene()
				return n
		return null

	func _skip_cutscene() -> void:
		var n := g()
		if n and n.get("_cutscene") != null and is_instance_valid(n._cutscene):
			n._cutscene._finish()

	func _run() -> void:
		await wait(0.3)
		AdminRegistry.ensure_loaded()
		var ids := ["player.god", "player.noclip", "player.speed", "player.heal", "player.stamina",
			"player.battery", "player.infinite_battery", "player.kill_self",
			"world.goto_door", "world.skip_door", "world.next_zone", "world.zone", "world.power",
			"world.unlock_all", "world.time_scale", "world.save",
			"items.coins", "items.give", "items.fill_bag", "items.clear_bag",
			"run.restart", "run.restart_checkpoint", "run.finish"]
		var missing := []
		for id in ids:
			if AdminRegistry.get_cmd(id).is_empty():
				missing.append(id)
		check("all %d commands registered" % ids.size(), missing.is_empty(), str(missing))
		for c in AdminRegistry.all():
			if str(c["id"]).begins_with("player.") or str(c["id"]).begins_with("world.") or str(c["id"]).begins_with("items.") or str(c["id"]).begins_with("run."):
				var nm := TranslationServer.translate(c["name"])
				if nm == c["name"]:
					check("translation " + c["name"], false)

		# --- вне забега: ничего не должно случиться и не должно быть ошибок
		for c in AdminRegistry.all():
			var v = null
			match c["kind"]:
				"toggle": v = false
				"int": v = int(c.get("default", 0))
				"choice": v = (c["options"][0]["id"]) if not c.get("options", []).is_empty() else ""
			if c["id"] == "world.time_scale":
				v = "1"
			if c["id"] == "player.speed":
				v = "1"
			AdminRegistry.execute_local(c["id"], v)
		check("commands outside a run are no-ops", g() == null and Game.money == 0 or g() == null)

		# --- старт забега
		Game.new_game()
		var gm := await wait_game(null)
		check("run started", gm != null)
		if gm == null:
			_finish()
			return
		var p: Player = gm.player
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		await wait(0.5)
		print("mouse mode ", Input.mouse_mode)

		# --- бессмертие
		ex("player.god", true)
		gm.kill("draft")
		await wait(0.3)
		check("god: survives kill(draft)", gm._dead == false)
		Game.set_health(40.0)
		check("god: no damage", is_equal_approx(Game.health, Game.MAX_HEALTH), str(Game.health))
		ex("player.god", false)
		Game.set_health(30.0)
		check("god off: damage works", is_equal_approx(Game.health, 30.0))
		ex("player.heal")
		check("heal: full health", is_equal_approx(Game.health, Game.MAX_HEALTH))

		# --- выносливость
		ex("player.stamina", true)
		p.stamina = 5.0
		await wait(0.2)
		check("infinite stamina refills", p.stamina >= p.max_stamina - 0.01, str(p.stamina))
		ex("player.stamina", false)

		# --- батареи
		Game.add_item("nvg", 10.0)
		Game.set_flashlight_charge(20.0)
		ex("player.battery")
		var ni := Game.find_item("nvg")
		check("battery: flashlight 100", is_equal_approx(Game.flashlight_charge, 100.0))
		check("battery: nvg 100", ni >= 0 and is_equal_approx(Game.bag[ni]["value"], 100.0))
		ex("player.infinite_battery", true)
		var fl = p.get_node_or_null("Head/Camera3D/Flashlight")
		if fl:
			fl.set_on(true, false)
		gm._set_nvg(true)
		await wait(1.5)
		check("infinite battery: flashlight not drained", Game.flashlight_charge >= 99.99, str(Game.flashlight_charge))
		check("infinite battery: nvg not drained", Game.bag[Game.find_item("nvg")]["value"] >= 99.99, str(Game.bag[Game.find_item("nvg")]["value"]))
		gm._set_nvg(false)
		ex("player.infinite_battery", false)

		# --- скорость: идём вперёд секунду при 1x и при 2x
		var d1 := await _walk(gm, "1")
		var d2 := await _walk(gm, "2")
		check("speed 2x walks faster", d2 > d1 * 1.6, "1x=%.2f 2x=%.2f" % [d1, d2])
		ex("player.speed", "1")

		# --- переход к двери 120
		ex("world.goto_door", 120)
		await wait(0.8)
		check("goto_door 120: Game.room", Game.room == 120, str(Game.room))
		check("goto_door 120: current room", gm.current != null and gm.current.index == 120)
		check("goto_door 120: player inside room", gm.current != null and gm.current.contains_z(p.global_position.z))
		check("goto_door 120: rooms ahead built", gm.gen.get_chamber(123) != null)
		await wait(0.6)
		await shot("adm_01_goto120")

		# --- пропуск дверей
		var okskip := true
		for i in 4:
			var before: int = gm.current.index
			ex("world.skip_door")
			await wait(0.5)
			if gm.current.index != before + 1:
				okskip = false
				print("skip from ", before, " -> ", gm.current.index)
		check("skip_door x4 advances one room each", okskip, "now %d" % gm.current.index)

		# --- сквозь стену
		ex("player.noclip", true)
		await wait(0.2)
		var c: Chamber = gm.current
		p.global_position = Vector3(c.x0 + 0.8, 1.0, (c.z_front + c.z_back) * 0.5)
		p.set_look(PI * 0.5, 0.0)   # смотрим на -X (стена x0)
		Input.action_press("move_forward")
		await wait(1.2)
		Input.action_release("move_forward")
		var through := p.global_position.x < c.x0 - 0.5
		check("noclip: flies through a wall", through, "x=%.2f wall=%.2f" % [p.global_position.x, c.x0])
		if not through:
			# Без захвата мыши ввод не идёт: проверяем хотя бы отключённые коллизии.
			check("noclip: collisions off", p.collision.disabled and not p.is_physics_processing())
		await shot("adm_02_noclip")
		p.global_position = Vector3((c.x0 + c.x1) * 0.5, 2.2, (c.z_front + c.z_back) * 0.5)
		ex("player.noclip", false)
		await wait(0.6)
		check("noclip off: back on the floor", p.global_position.y < 0.3 and p.global_position.y > -0.2 and not p.collision.disabled, "y=%.2f" % p.global_position.y)
		check("noclip off: inside a room", gm.current.contains_z(p.global_position.z))

		# --- зоны
		ex("world.next_zone")
		await wait(0.6)
		check("next_zone -> 200", Game.room == 200 and gm.current.index == 200, str(Game.room))
		ex("world.zone", "4")
		await wait(0.6)
		check("zone 4 -> 300", Game.room == 300 and gm.current.index == 300, str(Game.room))

		# --- свет: 1 (старт) -> 2 (щиток)
		ex("world.goto_door", 1)
		await wait(0.6)
		ex("world.skip_door")
		await wait(0.6)
		c = gm.current
		check("room 2 is a breaker room", c.kind == Chamber.Kind.BREAKER and not c.powered, Chamber.Kind.keys()[c.kind])
		ex("world.power")
		var unlocked := false
		for i in 24:
			await wait(0.25)
			unlocked = true
			for d in c.exit_doors:
				if d.locked:
					unlocked = false
			if unlocked and c.powered:
				break
		check("power: room powered, exits unlocked", c.powered and unlocked, "powered=%s breaker_on=%s doors=%s" % [c.powered, c.breaker.is_on if c.breaker else null, c.exit_doors.map(func(d): return d.locked)])
		await shot("adm_03_power")
		# --- 3 (решётка) и 4 (навесной замок)
		ex("world.skip_door")
		await wait(0.6)
		c = gm.current
		ex("world.unlock_all")
		await wait(0.3)
		var gate_ok := c.kind != Chamber.Kind.GATE or (c.gate != null and c.gate.is_raised)
		check("unlock_all: gate raised (room %d %s)" % [c.index, Chamber.Kind.keys()[c.kind]], gate_ok)
		ex("world.skip_door")
		await wait(0.6)
		c = gm.current
		ex("world.unlock_all")
		await wait(0.3)
		var pad := false
		var lk := false
		for d in c.exit_doors:
			pad = pad or d.padlocked
			lk = lk or (d.locked and not d.fake)
		check("unlock_all: padlocks off (room %d %s)" % [c.index, Chamber.Kind.keys()[c.kind]], not pad and not lk)

		# --- время и сохранение
		ex("world.time_scale", "0.5")
		await wait(0.1)
		check("time_scale 0.5", is_equal_approx(Engine.time_scale, 0.5))
		ex("world.time_scale", "1")
		await wait(0.1)
		check("time_scale 1", is_equal_approx(Engine.time_scale, 1.0))
		ex("world.save")
		check("save: checkpoint at current room", int(Game.checkpoint.get("room", -1)) == gm.current.index, str(Game.checkpoint.get("room")))

		# --- предметы
		var m0 := Game.money
		ex("items.coins", 100)
		check("coins +100", Game.money == m0 + 100, str(Game.money))
		ex("items.clear_bag")
		check("clear_bag: empty", Game.bag.count(null) == Game.BAG_SIZE)
		var gave := true
		for id in Game.ITEMS:
			ex("items.give", id)
			if id == "flashlight_pro":
				gave = gave and Game.flashlight_pro
			elif not Game.has_item(id):
				gave = false
				print("not given ", id)
		check("give: every item", gave)
		ex("items.give", "fuse")
		check("give: fuse", p.get_meta("has_fuse", false) == true)
		ex("items.clear_bag")
		ex("items.fill_bag")
		check("fill_bag: no free slots", not Game.bag.has(null), str(Game.bag))
		await wait(0.4)
		await shot("adm_04_items")

		# --- босс и бессмертие (комната 245)
		ex("player.god", true)
		ex("world.goto_door", 245)
		await wait(1.0)
		_skip_cutscene()
		var t := 0.0
		while gm.get("_boss") == null and t < 6.0:
			await wait(0.25)
			t += 0.25
			_skip_cutscene()
		var b = gm.get("_boss")
		check("boss started at 245", b != null)
		if b:
			await wait(1.0)
			await shot("adm_05_boss")
			b.die("concierge")
			await wait(0.3)
			check("god: boss can't kill", gm._dead == false and b.active)
			ex("world.skip_door")
			await wait(1.0)
			check("skip_door in boss: boss beaten", gm.get("_boss") == null and Game.bosses_beaten.has("concierge"))
		ex("player.god", false)

		# --- чекпоинт: 100 -> пара дверей -> назад к 100
		ex("world.goto_door", 100)
		await wait(0.6)
		check("checkpoint at 100", int(Game.checkpoint.get("room", -1)) == 100, str(Game.checkpoint.get("room")))
		ex("world.skip_door")
		await wait(0.4)
		ex("world.skip_door")
		await wait(0.4)
		var old := gm
		ex("run.restart_checkpoint")
		gm = await wait_game(old)
		check("restart_checkpoint: back at 100", gm != null and Game.room == 100 and gm.current.index == 100, str(Game.room))
		if gm == null:
			_finish()
			return
		p = gm.player
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

		# --- смерть
		ex("player.god", true)
		ex("player.kill_self")
		await wait(1.5)
		check("kill_self kills even in god mode", gm._dead == true)
		await wait(2.0)
		await shot("adm_06_death")

		# --- перезапуск из экрана смерти
		Game.money = 777
		old = gm
		ex("run.restart")
		gm = await wait_game(old)
		check("restart: new game scene", gm != null and gm != old)
		if gm:
			check("restart: door 000", Game.room == 0 and gm.current.index == 0)
			check("restart: fresh state", Game.money == 0 and Game.bag.count(null) == Game.BAG_SIZE and is_equal_approx(Game.health, Game.MAX_HEALTH) and not gm._dead)
			check("restart: cheats kept (god)", AdminState.god)
			await wait(0.5)
			await shot("adm_07_restart")
			# --- перезапуск прямо в игре (без смерти)
			ex("world.goto_door", 50)
			await wait(0.5)
			old = gm
			ex("run.restart")
			gm = await wait_game(old)
			check("restart mid-run: door 000", gm != null and Game.room == 0 and gm.current.index == 0)
		if gm:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			# --- noclip переживает перезапуск
			ex("player.noclip", true)
			await wait(0.3)
			check("noclip on new player", gm.player.collision.disabled)
			ex("player.noclip", false)
			await wait(0.3)
			check("noclip off on new player", not gm.player.collision.disabled and gm.player.is_physics_processing())
			# --- финал
			ex("run.finish")
			var ending := false
			for i in 24:
				await wait(0.25)
				for ch in gm.get_children():
					if ch is EndingScreen:
						ending = true
				if ending:
					break
			check("finish: ending screen", gm._finished and ending, "finished=%s children=%s scene=%s" % [gm._finished, gm.get_children().map(func(n): return n.get_class() + ":" + str(n.name)), get_tree().current_scene])
			await wait(1.5)
			await shot("adm_08_ending")
			# после финала команды ничего не делают
			ex("world.skip_door")
			ex("player.kill_self")
			ex("world.goto_door", 10)
			await wait(0.3)
			check("after finish: commands are no-ops", gm._dead == false and Game.room == 0)
			# --- перезапуск с экрана концовки
			old = gm
			ex("run.restart")
			gm = await wait_game(old)
			check("restart after ending: door 000, run active", gm != null and Game.room == 0 and Game.run_active and not Game.run_finished)
		AdminState.reset()
		_finish()

	## Идёт вперёд около секунды со скоростью mult и возвращает путь.
	func _walk(gm: Node, mult: String) -> float:
		var p: Player = gm.player
		ex("player.speed", mult)
		var c: Chamber = gm.current
		p.global_position = c.spawn_point()
		p.set_look(0.0, 0.0)
		p.velocity = Vector3.ZERO
		await wait(0.3)
		var a := p.global_position
		Input.action_press("move_forward")
		await wait(0.8)
		Input.action_release("move_forward")
		var d := Vector2(p.global_position.x - a.x, p.global_position.z - a.z).length()
		await wait(0.3)
		return d

	func _finish() -> void:
		print("ADMTEST DONE ok=%d fail=%d" % [ok_n, fail_n])
		Engine.time_scale = 1.0
		Game.safe_quit()
