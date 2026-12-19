extends Node
## Отладка: снимает скриншоты в user://shots или в путь из аргумента.
## Запуск: godot -- --capture=/tmp/shots   (в экспорт не входит)

var out := "user://shots"
var _tag := ""

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--capture="):
			out = a.substr(10)
	DirAccess.make_dir_recursive_absolute(out)
	_run()

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(out.path_join(name + _tag + ".png"))
	print("SHOT ", name)

func _wait(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout

func _game() -> Node:
	return get_tree().current_scene

func _run() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--preset="):
			Settings.apply_preset(int(a.substr(9)))
			Settings.apply_all()
			print("preset ", a.substr(9))
	var tag := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.substr(6)
		# Кадр и ступень разрешения: --frame=16:9 --res=3 (индекс общей ступени по высоте).
		elif a.begins_with("--frame="):
			Settings.set_value("frame", a.substr(8), false)
		elif a.begins_with("--res="):
			Settings.set_value("resolution", int(a.substr(6)), false)
		elif a.begins_with("--rscale="):
			Settings.set_value("render_scale", float(a.substr(9)), false)
	_tag = tag
	await get_tree().process_frame
	print("FRAME ", Settings.get_value("frame"), " res ", Settings.current_resolution(), " visible ", get_viewport().get_visible_rect().size, " window ", DisplayServer.window_get_size(), " screen ", Settings.screen_size(), " native tier ", Settings.native_tier())
	if only == "transitions":
		var tt := TapeTransition.show_over(get_tree(), "UI_LOADING")
		tt.set_progress(0.5)
		await _wait(1.2); await _shot("t1_loading")
		tt.queue_free()
		TapeTransition.door_flash(get_tree(), 43)
		await _wait(0.25); await _shot("t2_door")
		Game.safe_quit()
		return
	if only == "screens":
		await _screens()
		Game.safe_quit()
		return
	if only == "" or only == "intro":
		await _wait(2.6); await _shot("00_warning")
		# Закрываем предупреждение, как кнопкой «Продолжить».
		var sc := get_tree().current_scene
		var w = sc.get("_warning") if sc else null
		for i in 40:
			if w == null or w.is_ready_to_continue():
				break
			await _wait(0.25)
		print("WARN found ", w != null, " ready ", w.is_ready_to_continue() if w else false)
		if w:
			w._try_continue()
		await _wait(1.6); await _shot("01_intro_pixel")
		await _wait(2.4); await _shot("02_intro_logo")
		await _wait(1.6); await _shot("03_intro_presents")
		await _wait(5.2); await _shot("04_intro_game_logo")
	if only == "" or only == "menu":
		Game.change_scene(Game.MENU, 0.05, 0.05)
		await _wait(0.9); await _shot("09_menu_reveal")
		await _wait(5.0); await _shot("10_menu")
		_game().call("_open_settings")
		await _wait(0.6); await _shot("11_settings")
		Settings.set_value("language", "ru")
		Settings.apply_all()
		_game()._settings._rebuild()
		await _wait(0.6); await _shot("12_settings_ru")
		_game().call("_close_overlay")
		await _wait(0.5); await _shot("13_menu_ru")
		Settings.set_value("language", "en")
		Settings.apply_all()
	if only == "overflow":
		for lang in ["ru", "en"]:
			Settings.set_value("language", lang)
			Settings.apply_all()
			Game.change_scene(Game.INTRO, 0.05, 0.05)
			await _wait(6.5); _scan("intro " + lang)
			Game.change_scene(Game.MENU, 0.05, 0.05)
			await _wait(3.0); _scan("menu " + lang)
			var m := _game()
			m.call("_open_settings")
			await _wait(0.5)
			var tabs: TabContainer = _find_type(m, "TabContainer")
			for i in tabs.get_tab_count():
				tabs.current_tab = i
				await _wait(0.3); _scan("settings tab %d %s" % [i, lang])
				await _shot("40_settings_%d_%s" % [i, lang])
			m.call("_close_overlay")
			m.call("_open_credits")
			await _wait(0.5); _scan("credits " + lang); await _shot("41_credits_" + lang)
			m.call("_close_overlay")
			Game.room = 0
			Game.change_scene(Game.GAME, 0.05, 0.05)
			await _wait(5.0); _scan("game " + lang)
			var g := _game()
			g.hud.set_prompt(tr("ACT_LOCKED_POWER"))
			g.hud.set_objective("OBJ_FUSE")
			await _wait(0.5); _scan("hud " + lang); await _shot("42_hud_" + lang)
			g.pause_menu.pause()
			await _wait(0.5); _scan("pause " + lang); await _shot("43_pause_" + lang)
			g.pause_menu.resume()
	if only == "quick":
		Game.room = 0
		Game.change_scene(Game.GAME, 0.05, 0.05)
		await _wait(6.0)
		await _shot("30_quick")
		var ft := Performance.get_monitor(Performance.TIME_PROCESS)
		print("fps ", Engine.get_frames_per_second(), " renderer ", RenderingServer.get_current_rendering_method())
	if only == "mouse":
		Game.room = 0
		Game.change_scene(Game.GAME, 0.05, 0.05)
		await _wait(6.0)
		var gm := _game()
		var pl: Node3D = gm.player
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		await _wait(0.3)
		print("MOUSE mode ", Input.mouse_mode)
		var yaw0 := pl.rotation.y
		var pitch0: float = pl.head.rotation.x
		var vs := get_viewport().get_visible_rect().size
		for i in 10:
			var ev := InputEventMouseMotion.new()
			ev.position = vs * 0.5
			ev.global_position = vs * 0.5
			ev.relative = Vector2(12, 4)
			ev.screen_relative = Vector2(12, 4)
			Input.parse_input_event(ev)
			await get_tree().process_frame
		await _wait(0.2)
		print("MOUSE yaw ", yaw0, " -> ", pl.rotation.y, " pitch ", pitch0, " -> ", pl.head.rotation.x)
		print("MOUSE_LOOK_OK " if absf(pl.rotation.y - yaw0) > 0.01 and absf(pl.head.rotation.x - pitch0) > 0.005 else "MOUSE_LOOK_FAIL ")
		# Пауза: курсор должен стать видимым, кнопки кликабельными
		var esc := InputEventAction.new()
		esc.action = "pause"
		esc.pressed = true
		Input.parse_input_event(esc)
		await _wait(0.5)
		print("MOUSE pause mode ", Input.mouse_mode, " paused ", get_tree().paused)
		get_tree().quit()
		return
	if only == "shop":
		await _shop_mode()
		Game.safe_quit()
		return
	if only.begins_with("v2"):
		await _v2(only)
		Game.safe_quit()
		return
	if only == "" or only == "game":
		Game.room = 0
		Game.change_scene(Game.GAME, 0.05, 0.05)
		await _wait(9.0)
		var g := _game()
		var p: Node3D = g.player
		var l0: Lamp = g.gen.chambers[0].lamps[0]
		print("paused ", get_tree().paused, " lamp ", l0.power, " t ", l0._target, " seq ", l0._seq, " proc ", l0.is_processing(), " pm ", l0.process_mode, " can ", l0.can_process())
		print("player ", p.global_position, " cur ", g.current.index if g.current else -1)
		for c in g.gen.chambers:
			var on := 0
			for l in c.lamps:
				if l.power > 0.5: on += 1
			print("ch ", c.index, " kind ", c.kind, " x ", c.x0, "..", c.x1, " z ", c.z_front, "..", c.z_back, " entry ", c.entry_x, " lamps ", c.lamps.size(), " on ", on, " vis ", c.visible)
		await _shot("20_game_start")
		var d0: Door = g.gen.chambers[0].exit_doors[0]
		d0.interact(p)
		await _wait(2.0)
		print("start door open ", d0.is_open)
		for c in g.gen.chambers:
			var kind: int = c.kind
			if kind == Chamber.Kind.BREAKER:
				p.global_position = Vector3(c.breaker.global_position.x, 0.05, c.breaker.global_position.z - 0.0) + c.breaker.global_transform.basis.z * 2.2
				var dir: Vector3 = c.breaker.global_position - p.global_position
				p.set_look(atan2(-dir.x, -dir.z), -0.05)
				p.get_node("Head/Camera3D/Flashlight").set_on(true, false)
				await _wait(2.5); await _shot("21_breaker_dark")
				c.breaker.interact(p)
				await _wait(9.0); await _shot("22_breaker_lit")
			elif kind == Chamber.Kind.CHOICE:
				p.global_position = Vector3((c.x0 + c.x1) * 0.5, 0.05, c.z_back + 4.5)
				p.set_look(0.0, 0.0)
				await _wait(4.0); await _shot("23_choice_doors")
				var real: Door = null
				for d in c.exit_doors:
					print("choice door ", d.number, " fake ", d.fake, " locked ", d.locked)
					if not d.fake: real = d
				var clue_ok := real != null
				print("choice real door ", real.number if real else "none")
				# Открываем ложную дверь и проверяем «перемотку».
				for d in c.exit_doors:
					if d.fake:
						p.global_position = d.global_position + Vector3(0, 0.05, 1.2)
						d.interact(p)
						await _wait(4.0)
						print("after fake: player z ", p.global_position.z, " spawn z ", c.spawn_point().z)
						await _shot("24_rewind")
						break
				break
	get_tree().quit()


## Все основные экраны в текущем кадре/разрешении (для проверки 4:3 / 16:9, 2K, 4K).
func _screens() -> void:
	Game.change_scene(Game.MENU, 0.05, 0.05)
	await _wait(6.0); await _shot("s1_menu"); _scan("menu")
	_game().call("_open_settings")
	await _wait(0.8); await _shot("s2_settings"); _scan("settings")
	Settings.set_value("language", "ru", false)
	Settings.apply_all()
	_game()._settings._rebuild()
	await _wait(0.8); await _shot("s3_settings_ru"); _scan("settings ru")
	Settings.set_value("language", "en", false)
	Settings.apply_all()
	_game()._settings._rebuild()
	await _wait(0.3)
	_game().call("_close_overlay")
	await _wait(0.4)
	_game().call("_open_credits")
	await _wait(0.8); await _shot("s4_credits")
	_game().call("_close_overlay")
	Game._reset_run()
	Game.room = 0
	Game.cutscenes_seen = ["intro", "zone_1", "zone_2", "zone_3", "zone_4"]
	Game.checkpoint = Game._snapshot()
	Game.change_scene(Game.GAME, 0.05, 0.05)
	# Ждём, пока загрузится сцена игры (на программном рендере это долго).
	await _wait(0.6)
	while not (_game() != null and "hud" in _game()):
		await _wait(0.5)
	await _wait(3.0)
	var g := _game()
	Game.add_money(57)
	Game.add_item("lockpick")
	Game.add_item("battery")
	g.hud.set_prompt(tr("ACT_LOCKED_POWER"))
	g.hud.set_objective("OBJ_FUSE")
	await _wait(0.8); await _shot("s5_hud"); _scan("hud")
	g.pause_menu.pause()
	await _wait(2.5); await _shot("s6_pause"); _scan("pause")
	g.pause_menu.resume()
	await _wait(0.5)
	g.start_lockpick(func(_ok): pass)
	await _wait(0.8); await _shot("s7_lockpick")
	g._cancel_lockpick()
	await _wait(0.5)
	g.kill("draft")
	await _wait(9.0); await _shot("s8_death"); _scan("death")


func _find_type(n: Node, cls: String) -> Node:
	if n.is_class(cls):
		return n
	for c in n.get_children():
		var r := _find_type(c, cls)
		if r:
			return r
	return null


func _scan(where: String) -> void:
	var vp := get_viewport().get_visible_rect()
	var bad := 0
	for n in _all(get_tree().root):
		if not (n is Control) or not n.is_visible_in_tree():
			continue
		var c: Control = n
		var text := ""
		if c is Label or c is Button:
			text = c.text
		if text == "":
			continue
		var font: Font = c.get_theme_font("font")
		var fs: int = c.get_theme_font_size("font_size")
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var r := c.get_global_rect()
		# Строки внутри прокрутки, ушедшие за её край, обрезаны намеренно.
		var sc := c.get_parent()
		while sc != null and not (sc is ScrollContainer):
			sc = sc.get_parent()
		if sc != null and not (sc as Control).get_global_rect().grow(1.0).encloses(r):
			continue
		var wraps: bool = c is Label and c.autowrap_mode != TextServer.AUTOWRAP_OFF
		var clipped: bool = (c is Label and c.clip_text) or (c is Button and c.clip_text)
		var extra := 0.0
		if c is Button:
			extra = 24.0
		var overflow: bool = not wraps and not clipped and w + extra > r.size.x + 2.0
		var outside: bool = r.position.x < -1 or r.end.x > vp.size.x + 1 or r.position.y < -1 or r.end.y > vp.size.y + 1
		var ellipsis: bool = clipped and w + extra > r.size.x + 2.0
		if overflow or (outside and c.get_parent() is not ScrollContainer) or ellipsis:
			bad += 1
			print("OVERFLOW [", where, "] ", c.get_path(), " text='", text.left(40), "' w=", int(w), " rect=", r, " overflow=", overflow, " outside=", outside, " cut=", ellipsis)
	print("SCAN ", where, " problems ", bad)


func _all(n: Node) -> Array:
	var out := [n]
	for c in n.get_children():
		out.append_array(_all(c))
	return out


# ------------------------------------------------------------ проверки новой версии

func _start_at(room: int) -> void:
	Game._reset_run()
	Game.room = room
	Game.checkpoint = Game._snapshot()
	Game.change_scene(Game.GAME, 0.05, 0.05)
	await _wait(5.0)


func _look(p: Node3D, target: Vector3, pitch := -0.1) -> void:
	var dir: Vector3 = target - p.global_position
	p.set_look(atan2(-dir.x, -dir.z), pitch)


func _put(g: Node, c: Chamber) -> void:
	var p: Node3D = g.player
	p.global_position = c.spawn_point()
	await _wait(0.6)


func _v2(only: String) -> void:
	Settings.set_value("language", "ru")
	Settings.apply_all()
	if only == "v2_marathon":
		var start := int(OS.get_environment("MSTART")) if OS.get_environment("MSTART") != "" else 1
		var count := int(OS.get_environment("MCOUNT")) if OS.get_environment("MCOUNT") != "" else 120
		await _start_at(start)
		Game.cutscenes_seen = ["intro", "zone_1", "zone_2", "zone_3", "zone_4"]
		Game.bosses_beaten = ["concierge", "rift"]
		var g := _game()
		g._monster_kind = ""
		for r in range(start, mini(start + count, 499)):
			var c: Chamber = g.gen.get_chamber(r)
			if c == null:
				print("MISSING chamber ", r); break
			if r % 2 == 0 and not c.is_safe() and c.wardrobes.size() < 2:
				print("FEWWARD ", r, " ", Chamber.Kind.keys()[c.kind], " ", c.wardrobes.size())
			if c.wardrobes.is_empty():
				Engine.set_meta("nowardrobe", int(Engine.get_meta("nowardrobe", 0)) + 1)
			for d in c.exit_doors:
				if not d.fake:
					d.gate = null
					d.padlocked = false
					d.set_locked(false)
					d.open()
			var n: Chamber = g.gen.get_chamber(r + 1)
			if n == null:
				print("MISSING next ", r + 1); break
			g.player.global_position = n.spawn_point()
			await _wait(0.35)
			if g._dead:
				print("died at ", r); g._dead = false
			if r % 20 == 0:
				print("at ", r, " current ", g.current.index if g.current else -1, " kind ", Chamber.Kind.keys()[n.kind], " chambers ", g.gen.chambers.size(), " nodes ", g.get_tree().get_node_count(), " mem ", int(OS.get_static_memory_usage() / 1048576.0), "MB")
		print("MARATHON done room ", Game.room, " checkpoint ", Game.checkpoint.get("room"), " rooms without wardrobes ", Engine.get_meta("nowardrobe", 0))
		return
	if only == "v2_ward":
		Game.cutscenes_seen = ["intro", "zone_1", "zone_2", "zone_3", "zone_4"]
		await _start_at(1)
		var g := _game()
		g._monster_kind = ""
		await _wait(6.0)
		var n := 0
		for idx in range(2, 12):
			var c: Chamber = g.gen.get_chamber(idx)
			if c == null:
				continue
			var ws := c.wardrobes.filter(func(w): return is_instance_valid(w))
			print("WARD room ", idx, " count ", ws.size())
			if ws.size() < 2 or n >= 3:
				continue
			var w: Node3D = ws[0]
			var p = g.player
			# Стоим сбоку от шкафа и смотрим вдоль стены.
			p.global_position = w.global_position + w.global_basis.z * 0.9 - w.global_basis.x * 1.6
			_look(p, w.global_position + w.global_basis.x * 2.0 + Vector3(0, 1.2, 0), 0.0)
			await _wait(1.2); await _shot("89_ward_%d_a" % idx)
			p.global_position = w.global_position + w.global_basis.z * 1.8
			_look(p, w.global_position + Vector3(0, 1.1, 0), 0.0)
			await _wait(1.2); await _shot("89_ward_%d_b" % idx)
			n += 1
		get_tree().quit()
		return
	if only == "v2_hand":
		Game.cutscenes_seen = ["intro", "zone_1", "zone_2", "zone_3", "zone_4"]
		await _start_at(1)
		var g := _game()
		g._monster_kind = ""
		for id in ["key", "lockpick", "battery", "vitamins", "nvg"]:
			Game.add_item(id)
		await _wait(9.0); await _shot("86_hand_flashlight")
		for i in [1, 2, 3, 4, 5]:
			g.hud.hotbar.select_slot(i)
			await _wait(0.9)
			print("HAND slot ", i, " id ", g.hud.hotbar.selected_item_id(), " fl visible ", g.player.get_node("Head/Camera3D/Flashlight").visible)
			await _shot("87_hand_%d" % i)
		g.hud.hotbar.select_slot(0)
		await _wait(2.5)
		print("HAND back fl visible ", g.player.get_node("Head/Camera3D/Flashlight").visible)
		await _shot("88_hand_back")
		get_tree().quit()
		return
	if only == "v2_breaker":
		Game.cutscenes_seen = ["intro", "zone_1", "zone_2", "zone_3", "zone_4"]
		await _start_at(1)
		var g := _game()
		g._monster_kind = ""
		var c: Chamber = g.gen.get_chamber(2)
		g.player.global_position = c.spawn_point()
		await _wait(2.0)
		var b: Breaker = c.breaker
		var p = g.player
		p.global_position = b.global_position + b.global_basis.z * 1.05
		_look(p, b.global_position + Vector3(0, 1.3, 0), -0.25)
		await _wait(1.5); await _shot("83_breaker_close")
		b.interact(p)
		await _wait(1.2); await _shot("84_breaker_on_close")
		p.global_position = b.global_position + b.global_basis.z * 2.2 + b.global_basis.x * 0.6
		_look(p, b.global_position + Vector3(0, 1.4, 0), -0.12)
		await _wait(2.5); await _shot("85_breaker_on_far")
		return
	if only == "v2_doors":
		Game.cutscenes_seen = ["intro", "zone_1", "zone_2", "zone_3", "zone_4"]
		await _start_at(1)
		var g := _game()
		g._monster_kind = ""
		await _wait(5.0)
		var c: Chamber = g.gen.get_chamber(1)
		var d: Door = c.exit_doors[0]
		g.player.global_position = d.global_position + Vector3(0.6, 0, 2.6)
		_look(g.player, d.global_position + Vector3(0, 1.1, 0), -0.05)
		await _wait(1.5)
		await _shot("80_door_front")
		g.player.global_position = d.global_position + Vector3(0.35, 0, 1.0)
		_look(g.player, d.global_position + Vector3(0.2, 1.0, 0), -0.2)
		await _wait(1.0)
		await _shot("81_door_close")
		d.open()
		g.player.global_position = d.global_position + Vector3(-0.8, 0, 1.6)
		_look(g.player, d.global_position + Vector3(0, 1.0, -0.3), -0.1)
		await _wait(2.0)
		await _shot("82_door_open")
		return
	if only == "v2_fake":
		Game.cutscenes_seen = ["intro", "zone_1", "zone_2", "zone_3", "zone_4"]
		await _start_at(4)
		var g := _game()
		g._monster_kind = ""
		var c: Chamber = g.gen.get_chamber(5)
		print("FAKE kind ", Chamber.Kind.keys()[c.kind], " hooked ", c.wrong_door.get_connections().size())
		g.player.global_position = c.spawn_point()
		await _wait(1.0)
		var fake: Door = null
		for d in c.exit_doors:
			if d.fake:
				fake = d
				break
		print("FAKE doors ", c.exit_doors.size(), " anomaly ", fake.has_meta("anomaly"))
		g.player.global_position = fake.global_position + Vector3(0.4, 0, 3.2)
		_look(g.player, fake.global_position + Vector3(0, 1.0, 0), -0.05)
		await _wait(2.5)
		await _shot("95_fake_far")
		g.player.global_position = fake.global_position + Vector3(0, 0, 1.3)
		_look(g.player, fake.global_position + Vector3(0, 0.9, 0), -0.15)
		await _wait(1.5)
		await _shot("96_fake_close")
		var hp0 := Game.health
		await _wait(0.5)
		print("FAKE ray target is fake door: ", g._target == fake)
		fake.interact(g.player)
		print("FAKE opened ", fake.is_open, " conns ", fake.opened.get_connections().size(), " rew ", g._rewinding, " dead ", g._dead)
		for k in 12:
			await _wait(0.15)
			if g._rewinding:
				break
		await _wait(0.1)
		await _shot("97_fake_lunge")
		while Game.health > 99.0 and not g._dead:
			await _wait(0.05)
		await _shot("98_fake_hit")
		while g._rewinding:
			await _wait(0.1)
		await _wait(0.5)
		print("FAKE hp ", hp0, " -> ", Game.health, " dead ", g._dead, " locked ", fake.locked)
		await _shot("99_fake_after")
		return
	if only == "v2_flight":
		await _start_at(12)
		Game.cutscenes_seen = ["intro", "zone_1", "zone_2", "zone_3", "zone_4"]
		var g := _game()
		var p: Player = g.player
		var c: Chamber = g.current
		for d in c.exit_doors:
			if not d.fake:
				d.gate = null; d.padlocked = false; d.set_locked(false); d.open()
		var c2: Chamber = g.gen.get_chamber(13)
		p.global_position = Vector3(c2.entry_x + c2.global_position.x + 1.2, 0.05, (c2.z_front + c2.z_back) * 0.5 + c2.global_position.z)
		await _wait(1.0)
		_look(p, Vector3(c2.entry_x + c2.global_position.x, 1.2, c2.z_front + c2.global_position.z), 0.0)
		g.spawn_monster(OS.get_environment("FKIND") if OS.get_environment("FKIND") != "" else "draft")
		var t := 0.0
		var shots := [1.2, 3.8, 4.6, 5.0, 5.4]
		var si := 0
		while t < 8.0 and not g._dead:
			await _wait(0.1)
			t += 0.1
			var m: Node3D = g._monster
			if m and is_instance_valid(m) and int(t * 10) % 5 == 0:
				var lp := c2.to_local(m.global_position)
				print("FLY t=", snappedf(t, 0.1), " local=", lp.snappedf(0.1), " room x ", snappedf(c2.x0, 0.1), "..", snappedf(c2.x1, 0.1), " entry_x ", c2.entry_x)
			if si < shots.size() and t >= shots[si]:
				await _shot("90_flight_%d" % si)
				si += 1
		print("FLIGHT done dead=", g._dead)
		return
	if only == "v2_quit":
		await _start_at(int(OS.get_environment("QROOM")) if OS.get_environment("QROOM") != "" else 2)
		await _wait(4.0)
		var strip := OS.get_environment("QSTRIP")
		if strip == "scene":
			get_tree().current_scene.queue_free()
		elif strip == "hud":
			_game().hud.hotbar.queue_free()
		elif strip == "vp":
			for n in _game().find_children("*", "SubViewport", true, false):
				print("subviewport ", n.get_path())
		await _wait(1.0)
		for ch in get_tree().root.get_children():
			print("ROOT child ", ch.name, " ", ch.get_class())
		for vp in get_tree().root.find_children("*", "SubViewport", true, false):
			print("VP ", vp.get_path())
		print("QUIT now")
		Game.safe_quit()
		return
	if only == "v2" or only == "v2_rooms":
		await _start_at(0)
		var g := _game()
		var p: Player = g.player
		Game.add_money(57)
		Game.add_item("lockpick")
		Game.add_item("battery")
		Game.add_item("battery")
		Game.add_item("vitamins")
		Game.add_item("nvg")
		g.hud.hotbar.select_slot(1)
		await _wait(1.5); await _shot("50_start_hotbar")
		# Проходим двери 0..6 и смотрим каждую комнату.
		var door0: Door = g.gen.get_chamber(0).exit_doors[0]
		door0.open()
		for r in range(1, 8):
			var c: Chamber = g.gen.get_chamber(r)
			if c == null:
				print("NO ROOM ", r); break
			await _put(g, c)
			print("ROOM ", r, " kind ", Chamber.Kind.keys()[c.kind], " wardrobes ", c.wardrobes.size(), " stands ", c.nightstands.size(), " cur ", g.current.index, " built ", g.gen.chambers.map(func(x): return x.index))
			match c.kind:
				Chamber.Kind.GATE:
					_look(p, c.exit_doors[0].global_position + Vector3(0, 1.2, 0))
					await _wait(1.0); await _shot("51_gate_closed")
					_look(p, c.lever.global_position + Vector3(0, 1.3, 0))
					p.global_position = c.lever.global_position + c.lever.global_basis.z * 1.6
					_look(p, c.lever.global_position + Vector3(0, 1.3, 0), -0.15)
					await _wait(0.8); await _shot("52_lever")
					c.lever.interact(p)
					await _wait(1.2)
					p.global_position = c.exit_doors[0].global_position + Vector3(0.9, 0.05, 3.2)
					_look(p, c.exit_doors[0].global_position + Vector3(0, 1.1, 0), -0.1)
					await _wait(0.4); await _shot("52b_gate_opening")
					await _wait(2.2); await _shot("52c_gate_open")
					print("gate raised ", c.gate.is_raised, " door locked ", c.exit_doors[0].gate.is_raised)
				Chamber.Kind.LOCKED:
					var door: Door = c.exit_doors[0]
					p.global_position = door.global_position + Vector3(0, 0.05, 1.6)
					_look(p, door.global_position + Vector3(0, 1.0, 0))
					await _wait(1.0); await _shot("53_locked_door")
					print("prompt ", door.get_prompt())
					# Ищем ключ в тумбочках.
					for ns in c.nightstands:
						for d in 2:
							var had: Array = ns.contents[d]
							if had.any(func(x): return x["id"] == "key"):
								p.global_position = ns.global_position + ns.global_basis.z * 1.1
								_look(p, ns.global_position + Vector3(0, 0.3, 0), -0.6)
								ns.use_drawer(d)
								await _wait(1.0); await _shot("54_drawer_key")
								for pk in ns.find_children("*", "Pickup", true, false):
									pk.interact(p)
					print("has key ", Game.has_item("key"))
					door.interact(p)
					await _wait(1.0)
					print("padlocked ", door.padlocked)
				Chamber.Kind.BREAKER:
					c.breaker.interact(p)
				Chamber.Kind.FUSE:
					pass
				Chamber.Kind.CHOICE:
					pass
				Chamber.Kind.BIG:
					p.set_look(0.0, 0.0)
					await _wait(1.5); await _shot("55_big_room")
			# Прячемся в шкаф (первый попавшийся).
			if r == 1 and not c.wardrobes.is_empty():
				var w: Wardrobe = c.wardrobes[0]
				p.global_position = w.exit_position()
				_look(p, w.global_position + Vector3(0, 1.2, 0))
				await _wait(0.8); await _shot("56_wardrobe")
				g.hide_in(w)
				await _wait(1.2); await _shot("57_in_wardrobe")
				print("hidden ", p.hidden)
				g._leave_wardrobe()
				await _wait(1.0)
				print("hidden after ", p.hidden)
			if r == 1 and not c.nightstands.is_empty():
				var ns: Nightstand = c.nightstands[0]
				ns.locked = false
				ns.contents[0] = [{"id": "money", "amount": 7}, {"id": "battery", "amount": 1}]
				p.global_position = ns.global_position + ns.global_basis.z * 1.0
				_look(p, ns.global_position + Vector3(0, 0.3, 0), -0.7)
				ns.use_drawer(0)
				await _wait(1.0); await _shot("58_drawer_items")
			for d in c.exit_doors:
				if not d.fake:
					d.gate = null
					d.padlocked = false
					d.set_locked(false)
					d.open()
		# Отмычка.
		g.start_lockpick(func(ok): print("pick result ", ok))
		await _wait(0.7); await _shot("59_lockpick")
		g._cancel_lockpick()
		# ПНВ в тёмной комнате.
		print("money ", Game.money, " bag ", Game.bag)
	if only == "v2" or only == "v2_nvg":
		await _start_at(2)
		var g := _game()
		var p: Player = g.player
		Game.add_item("nvg")
		var c: Chamber = g.gen.get_chamber(2)
		g.gen.get_chamber(2)
		p.get_node("Head/Camera3D/Flashlight").set_on(false, false)
		g.hud.hotbar.select_slot(1)
		await _wait(1.0); await _shot("60_dark_no_nvg")
		g._set_nvg(true)
		await _wait(1.2); await _shot("61_dark_nvg")
	if only == "v2" or only == "v2_shop":
		await _start_at(25)
		var g := _game()
		var p: Player = g.player
		Game.add_money(200)
		var c: Chamber = g.current
		print("shop room kind ", Chamber.Kind.keys()[c.kind])
		p.global_position = Vector3((c.x0 + c.x1) * 0.5, 0.05, (c.z_front + c.z_back) * 0.5 + 1.8)
		p.set_look(0.0, -0.25)
		await _wait(1.5); await _shot("62_shop")
		var shop: ShopStand = c.find_children("*", "ShopStand", true, false)[0]
		shop.buy(shop.offers[1])
		await _wait(1.2); await _shot("63_shop_bought")
		print("bought money ", Game.money, " bag ", Game.bag, " pro ", Game.flashlight_pro)
	if only == "v2" or only == "v2_monsters":
		await _start_at(12)
		var g := _game()
		var p: Player = g.player
		g.gen.get_chamber(12).exit_doors[0].gate = null
		for c in g.gen.chambers:
			for d in c.exit_doors:
				d.padlocked = false
		var c: Chamber = g.current
		var d0: Door = c.exit_doors.filter(func(d): return not d.fake)[0]
		d0.gate = null
		d0.padlocked = false
		d0.set_locked(false)
		d0.open()
		var c2: Chamber = g.gen.get_chamber(13)
		await _put(g, c2)
		await _wait(1.0)
		print("room 13 kind ", Chamber.Kind.keys()[c2.kind], " current ", g.current.index, " safe ", g.current.is_safe())
		# Ярость.
		g.spawn_monster("rage")
		await _wait(0.8)
		print("rage spawned ", g._rage != null)
		for i in 30:
			if g._rage:
				_look(p, g._rage.global_position, 0.0)
			await _wait(0.1)
		await _shot("64_rage")
		print("health after rage look ", Game.health, " intensity ", g._rage.intensity if g._rage else -1.0)
		if g._rage:
			g._rage.leave()
		await _wait(1.5)
		Game.set_health(100.0)
		g._monster_kind = ""
		# Эхо: прячемся и смотрим, как пролетает.
		var w: Wardrobe = c2.wardrobes[0] if not c2.wardrobes.is_empty() else null
		if w:
			g.hide_in(w)
			await _wait(0.8)
		g.spawn_monster("echo")
		var seen := false
		var legs_seen := {}
		for i in 120:
			await _wait(0.25)
			if g._monster and is_instance_valid(g._monster):
				var m: Node3D = g._monster
				if i % 4 == 0:
					print("echo t=", i * 0.25, " z=", snappedf(m.global_position.z, 0.1), " vis=", m.visible)
				if m.visible and not seen and absf(m.global_position.z - (c2.z_front + c2.z_back) * 0.5) < 4.0:
					await _shot("65_echo_pass")
					seen = true
			elif not g._warning and i > 2:
				break
		print("survived echo hidden=", p.hidden, " dead=", g._dead)
		if w:
			g._leave_wardrobe()
			await _wait(1.0)
		# Сквозняк — не прячемся, должна быть смерть.
		g.spawn_monster("draft")
		await _wait(2.0); await _shot("66_draft_warning")
		for i in 40:
			await _wait(0.25)
			if g._dead:
				break
		print("draft killed player ", g._dead)
		await _wait(0.3); await _shot("67_jumpscare")
		await _wait(2.5); await _shot("68_death_screen")
	if only == "v2" or only == "v2_zones":
		for z in [1, 2, 3, 4]:
			await _start_at(z * 100 + 1)
			var g := _game()
			var p: Player = g.player
			p.set_look(0.0, 0.0)
			await _wait(1.5); await _shot("7%d_zone_%d" % [z, z])
	if only == "v2" or only == "v2_end":
		await _start_at(499)
		var g := _game()
		var c: Chamber = g.current
		print("last kind ", Chamber.Kind.keys()[c.kind], " exit ", c.exit_doors[0].is_exit)
		c.exit_doors[0].open()
		g.player.global_position = g.gen.exit_trigger.global_position
		await _wait(6.0); await _shot("80_ending")


# ------------------------------------------------------------ лавка Отто (магазин)

## Смотрит на точку target из позиции игрока: поворот и наклон по высоте глаз.
func _aim(p: Player, target: Vector3) -> void:
	var eye := p.global_position + Vector3.UP * 1.5
	var d := target - eye
	p.set_look(atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))


func _shop_mode() -> void:
	var lang := OS.get_environment("SHOPLANG") if OS.get_environment("SHOPLANG") != "" else "ru"
	Settings.set_value("language", lang)
	Settings.apply_all()
	_tag = "_" + lang
	await _start_at(25)
	var g := _game()
	var p: Player = g.player
	var c: Chamber = g.current
	await _wait(4.5)
	var shop: ShopStand = c.find_children("*", "ShopStand", true, false)[0]
	g.hud._title.visible = false
	var head := shop.keeper.global_position + Vector3.UP * 0.3
	var xf := shop.global_transform
	Game.add_money(30 - Game.money)
	# 1. От входа.
	p.global_position = Vector3(c.entry_x + 0.6, 0.05, c.z_front - 0.9)
	_aim(p, xf * Vector3(0, 1.3, 0))
	await _wait(1.6); await _shot("shop_01_entrance")
	# 2. Перед прилавком.
	p.global_position = xf * Vector3(0, 0.05, 2.5)
	_aim(p, xf * Vector3(0, 1.45, 0))
	await _wait(1.2); await _shot("shop_02_front")
	# 3. Вблизи: товары и ценники.
	p.global_position = xf * Vector3(-0.3, 0.05, 1.25)
	_aim(p, xf * Vector3(-0.3, 1.05, 0.1))
	await _wait(1.0); await _shot("shop_03_close")
	if OS.get_environment("SHOPDBG") != "":
		shop.keeper.visible = false
		for o in shop.offers:
			for ch in o.get_children():
				if ch != o._spin:
					ch.visible = false
			for mi in o._model.find_children("*", "MeshInstance3D", true, false):
				print("SHOP dbg ", o.item_id, " mesh aabb world ", (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb(), " vis ", mi.is_visible_in_tree(), " layers ", mi.layers)
		await _wait(0.5); await _shot("shop_03b_dbg")
		p.global_position = xf * Vector3(-1.05, 0.05, 0.9)
		_aim(p, xf * Vector3(-1.05, 1.2, 0.06))
		await _wait(0.5); await _shot("shop_03c_dbg")
		shop.keeper.visible = true
		for o in shop.offers:
			for ch in o.get_children():
				ch.visible = true
	# 4. Лавочник и вывеска.
	p.global_position = xf * Vector3(0.2, 0.05, 1.6)
	_aim(p, head + Vector3.UP * 0.25)
	await _wait(0.8); await _shot("shop_04_keeper")
	# 5. Денег мало: окно, попытка купить — отказ.
	p.global_position = xf * Vector3(0, 0.05, 1.4)
	_aim(p, xf * Vector3(0, 1.2, 0))
	shop.open_panel()
	await _wait(1.2); await _shot("shop_05_panel")
	var exp_i := 0
	for i in shop.offers.size():
		if shop.offers[i].price > shop.offers[exp_i].price:
			exp_i = i
	shop._panel._try_buy(exp_i)
	await _wait(2.0); await _shot("shop_06_poor")
	print("SHOP poor money ", Game.money, " sold ", shop.sold, " quote ratio ", shop._panel._quote.visible_ratio, " fps ", Engine.get_frames_per_second())
	shop._panel.close()
	await _wait(1.2)
	# 6. Денег хватает: покупка.
	Game.add_money(200 - Game.money)
	var bag_before := str(Game.bag)
	shop.open_panel()
	await _wait(1.0)
	shop._panel._try_buy(exp_i)
	var bought_id := shop.offers[exp_i].item_id
	await _wait(1.4); await _shot("shop_07_bought")
	await _wait(0.1)
	print("SHOP bought ", bought_id, " price ", shop.offers[exp_i].price, " money ", Game.money, " bag ", Game.bag, " was ", bag_before, " pro ", Game.flashlight_pro)
	await _wait(1.6)
	p.global_position = xf * Vector3(0, 0.05, 1.5)
	_aim(p, xf * Vector3(0, 1.3, 0))
	await _wait(0.6)
	await _shot("shop_08_after")
	# Вторая покупка должна быть отклонена.
	var m0 := Game.money
	shop.buy(shop.offers[(exp_i + 1) % 3])
	print("SHOP second purchase refused: ", Game.money == m0, " money ", Game.money)
	shop.open_panel()
	await _wait(1.0); await _shot("shop_09_sold_panel")
	shop._panel.close()
	await _wait(0.5)
	# Звонок.
	shop.ring_bell()
	await _wait(0.8); await _shot("shop_10_bell")
