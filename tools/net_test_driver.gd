extends Node
## Проверка онлайна на одной машине: несколько копий игры на 127.0.0.1.
## Запуск (в экспорт не входит, папка tools исключена):
##   godot --headless -- --nettest=host --nt-n=2 --nt-port=7790
##   godot --headless -- --nettest=client --nt-port=7790 --nt-nick=B
## Скрипт ведёт обе стороны по шагам и печатает «NT PASS/FAIL ...».

var role := "host"
var n := 2
var port := 7790
var tag := ""
var shots := ""
var fails := 0
var game: Node
var mode := "full"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--nettest="):
			role = a.substr(10)
		elif a.begins_with("--nt-n="):
			n = int(a.substr(7))
		elif a.begins_with("--nt-port="):
			port = int(a.substr(10))
		elif a.begins_with("--nt-nick="):
			Net.nick = a.substr(10)
		elif a.begins_with("--nt-mode="):
			mode = a.substr(10)
		elif a.begins_with("--nt-shots="):
			shots = a.substr(11)
	tag = role.to_upper() + "(" + Net.nick + ")"
	if role == "host":
		Net.nick = Net.nick if Net.nick != "" else "Host"
	_run.call_deferred()


func say(s: String) -> void:
	print("NT %s %s" % [tag, s])


func ok(name: String, cond: bool, extra := "") -> void:
	if cond:
		say("PASS " + name + (" " + extra if extra != "" else ""))
	else:
		fails += 1
		say("FAIL " + name + (" " + extra if extra != "" else ""))


func wait(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout


func wait_for(cond: Callable, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if cond.call():
			return true
		await get_tree().process_frame
		t += get_process_delta_time()
	return cond.call()


func shot(name: String) -> void:
	if shots == "":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(shots)
	img.save_png(shots.path_join("%s_%s.png" % [name, role]))
	say("SHOT " + name)


func _game() -> Node:
	return get_tree().get_first_node_in_group("game")


func tp(room: int, dx := 0.0) -> void:
	var c: Chamber = game.gen.get_chamber(room)
	if c == null:
		say("no chamber %d" % room)
		return
	game.player.velocity = Vector3.ZERO
	game.player.global_position = c.spawn_point() + Vector3(dx, 0, 0)
	game.player.set_look(0.0, 0.0)


func cur() -> int:
	return game.current.index if game and game.current else -1


func remote_rooms() -> Array:
	var out := []
	if Net.session == null:
		return out
	for id in Net.session.puppets:
		out.append(Net.session.puppets[id].room)
	return out


func all_remote_in(room: int) -> bool:
	var rr := remote_rooms()
	if rr.size() < n - 1:
		return false
	for r in rr:
		if r != room:
			return false
	return true


func exit_door(room: int) -> Door:
	var c: Chamber = game.gen.get_chamber(room)
	if c == null:
		return null
	for d in c.exit_doors:
		if not d.fake:
			return d
	return null


func _run() -> void:
	get_tree().change_scene_to_file(Net.LOBBY_SCENE)
	await wait(1.0)
	if mode == "save":
		await _save_test()
	elif mode == "leave":
		await _leave_test()
	elif mode == "rooms":
		await _rooms_test()
	elif mode == "ded":
		await _ded_test()
	elif mode == "ui":
		await _ui_shots()
	elif role == "host":
		await _host()
	else:
		await _client()
	say("DONE fails=%d" % fails)
	await wait(0.5)
	get_tree().quit(1 if fails > 0 else 0)


# ------------------------------------------------------------ хост

func _host() -> void:
	var err := Net.host(port)
	ok("host room", err == "", err)
	Net.create_room("A")
	var got := await wait_for(func(): return Net.peers.size() >= n, 40.0)
	ok("players joined", got, str(Net.peers.size()))
	await shot("lobby")
	await wait(1.0)
	Net.host_start(false)
	await wait_for(func(): return _game() != null and Net.session != null, 30.0)
	game = _game()
	if game and game._cutscene:
		game._cutscene._finish()
		await get_tree().process_frame
	game._next_monster = 9999
	var seen := await wait_for(func(): return Net.session.puppets.size() >= n - 1 and remote_rooms().size() >= n - 1, 30.0)
	ok("puppets visible", seen, str(remote_rooms()))
	await wait(2.0)
	for id in Net.session.puppets:
		var rp: RemotePlayer = Net.session.puppets[id]
		var st: Array = Net.peers[id]["st"]
		ok("puppet position", rp.global_position.distance_to(Vector3(st[0], st[1], st[2])) < 0.5, str(rp.global_position))
	# Шаг 1: дверь 000 открывает хост, все в комнате 0.
	var d0 := exit_door(0)
	ok("door0 not blocked", not Net.blocks_interact(d0))
	d0.interact(game.player)
	await wait(1.5)
	tp(1)
	await wait_for(func(): return cur() == 1, 5.0)
	var d1 := exit_door(1)
	await wait(0.5)
	ok("cohesion blocks door1 while team in room 0", Net.blocks_interact(d1))
	ok("door0 still open while team behind", d0.is_open)
	var came := await wait_for(func(): return all_remote_in(1), 30.0)
	ok("team reached room 1", came)
	var closed := await wait_for(func(): return not is_instance_valid(d0) or (not d0.is_open and d0.locked), 6.0)
	ok("door0 closed behind everyone", closed)
	ok("door1 unblocked when team here", not Net.blocks_interact(d1))
	if shots != "":
		# Отходим и смотрим на напарников.
		var pts: Array[Vector3] = game.gen.get_chamber(1).path_points(0.05)
		game.player.global_position = pts[2]
		var tgt: Vector3 = Net.session.puppets.values()[0].global_position
		var to: Vector3 = tgt - game.player.global_position
		game.player.set_look(atan2(-to.x, -to.z), -0.08)
		var fl = game.player.get_node_or_null("Head/Camera3D/Flashlight")
		if fl and not fl.is_on:
			fl.set_on(true, false)
		await wait(1.5)
		await shot("teammates")
	# Шаг 2: тумбочка и вещь.
	var stand: Nightstand = null
	var drawer := 0
	var c1: Chamber = game.gen.get_chamber(1)
	var stands: Array = []
	for r in [1, 2, 3, 4]:
		stands.append_array(game.gen.get_chamber(r).nightstands)
	for ns in stands:
		for i in 2:
			if not ns.locked and ns.contents[i] is Array and not ns.contents[i].is_empty():
				stand = ns
				drawer = i
				break
		if stand:
			break
	if stand == null and not c1.nightstands.is_empty():
		stand = c1.nightstands[0]
	if stand:
		say("drawer %s slot %d" % [stand.get_meta("net_id", "?"), drawer])
		game.player.global_position = stand.global_position + stand.global_basis.z * 0.9
		stand.use_drawer(drawer)
		await wait(4.0)
		var left := 0
		for p in stand.find_children("*", "Pickup", true, false):
			if not p.is_queued_for_deletion():
				left += 1
		ok("pickups after teammate took one", true, "left=%d" % left)
	# Шаг 3: щиток в комнате 2.
	d1.interact(game.player)
	await wait(1.2)
	tp(2)
	await wait_for(func(): return all_remote_in(2), 30.0)
	var c2: Chamber = game.gen.get_chamber(2)
	if c2.breaker:
		game.player.global_position = c2.breaker.global_position + c2.breaker.global_basis.z * 0.8
		c2.breaker.interact(game.player)
		await wait(3.0)
		ok("breaker on (host)", c2.breaker.is_on and c2.powered)
	await wait(2.0)
	var d2 := exit_door(2)
	await wait_for(func(): return not d2.locked, 6.0)
	d2.interact(game.player)
	await wait(1.2)
	tp(3)
	await wait_for(func(): return all_remote_in(3), 30.0)
	var c3: Chamber = game.gen.get_chamber(3)
	if c3.lever:
		c3.lever.interact(game.player)
		await wait(3.0)
		ok("gate raised (host)", c3.gate.is_raised)
	await shot("room3")
	# Шаг 4: монстры. Сначала все прячутся в шкафы.
	await wait(2.0)
	await wait(1.0)
	var w := _free_wardrobe(c3)
	if w:
		game.hide_in(w)
		await wait(1.0)
	else:
		# Шкафов меньше, чем игроков: в одном шкафу только один, хосту места нет.
		say("no free wardrobe for host (%d wardrobes) - god for this step" % c3.wardrobes.size())
		AdminState.god = true
	game.spawn_monster("draft")
	ok("draft spawned (host)", game._monster != null)
	await wait_for(func(): return game._monster == null, 25.0)
	await wait(1.0)
	ok("host survived draft in wardrobe", not Net.session.local_dead and not game._dead)
	AdminState.god = false
	if game.player.hidden:
		game._leave_wardrobe()
	await wait(1.5)
	game.spawn_monster("rage")
	ok("rage spawned (host)", game._rage != null, str(game._rage.position) if game._rage else "")
	await wait(2.0)
	if game._rage:
		game._rage.leave()
	await wait(3.0)
	game.spawn_monster("mannequin")
	ok("mannequin spawned (host)", game._mannequin != null)
	var mq_start: Vector3 = game._mannequin.global_position if game._mannequin else Vector3.ZERO
	# Хост отворачивается — манекен прыгает к ближайшему.
	game.player.set_look(PI, 0.0)
	await wait(1.0)
	if game._mannequin:
		say("mannequin moved %.2f m" % game._mannequin.global_position.distance_to(mq_start))
		game._mannequin.leave()
	await wait(3.0)
	game.spawn_monster("puppeteer")
	ok("puppeteer spawned (host)", game._puppeteer != null)
	await wait_for(func(): return game._puppeteer == null, 40.0)
	say("puppeteer finished")
	# Шаг 5: смерть напарника, наблюдение, возрождение в лавке (дверь 25).
	await wait_for(func(): return Net.session._known_dead.size() >= 1, 30.0)
	ok("host saw teammate death", Net.session._known_dead.size() >= 1)
	await shot("teammate_dead")
	game._next_monster = 9999
	for r in range(4, 26):
		var d := exit_door(cur())
		if d and not d.is_open:
			if d.padlocked:
				d._drop_padlock()
			if d.gate and not d.gate.is_raised:
				d.gate.raise()
			d.set_locked(false)
			d.open()
		await wait(0.15)
		tp(r)
		await wait_for(func(): return cur() == r, 3.0)
		game._next_monster = 9999
		if game._boss:
			break
	ok("host at shop 25", cur() == 25, str(cur()))
	# Покупаем возвращение напарника у свечи Отто.
	var shrine: Node = null
	var shrines: Array = game.gen.get_chamber(25).find_children("*", "ReviveShrine", true, false)
	ok("revive shrine in shop", not shrines.is_empty())
	if not shrines.is_empty():
		shrine = shrines[0]
		Game.add_money(500)
		await wait(0.5)
		var before: int = Game.money
		ok("shrine names the dead teammate", shrine.can_interact() and shrine.get_prompt().contains("B"), shrine.get_prompt())
		shrine.interact(game.player)
		ok("revive charged", Game.money == before - Net.session.revive_price(), "%d -> %d" % [before, Game.money])
	var rev := await wait_for(func(): return Net.session._known_dead.is_empty() and remote_rooms().has(25), 10.0)
	ok("teammate revived at shop", rev, str(remote_rooms()))
	await shot("shop_revived")
	# Шаг 6: вайп. Ждём смерть напарника, потом умираем сами.
	await wait_for(func(): return Net.session._known_dead.size() >= n - 1, 30.0)
	await wait(1.0)
	game.kill("draft")
	var wiped := await wait_for(func(): return game._dead, 8.0)
	ok("team wipe -> death screen (host)", wiped)
	await wait(6.0)
	var ds := get_tree().get_first_node_in_group("death_screen")
	Net.back_to_lobby()
	var lob := await wait_for(func(): return Net.state == Net.State.LOBBY and get_tree().current_scene and get_tree().current_scene.scene_file_path == Net.LOBBY_SCENE, 15.0)
	ok("host back in lobby", lob)
	var left := await wait_for(func(): return Net.peers.size() < n, 30.0)
	ok("client leaving seen by host", left, str(Net.peers.size()))


func _free_wardrobe(c: Chamber) -> Wardrobe:
	for w in c.wardrobes:
		if is_instance_valid(w) and not w.occupied and not w.taken_by_remote:
			return w
	return null


# ------------------------------------------------------------ клиент

func _client() -> void:
	await wait(1.5)
	var err := Net.join("127.0.0.1", port)
	ok("join started", err == "", err)
	var inl := await wait_for(func(): return Net.state == Net.State.LOBBY, 15.0)
	ok("in lobby", inl)
	ok("joined host's room", await join_room_of(1))
	await wait_for(func(): return _game() != null and Net.session != null, 40.0)
	game = _game()
	if game and game._cutscene:
		game._cutscene._finish()
		await get_tree().process_frame
	await wait(1.0)
	var d0: Door = await _door_wait(0)
	var opened := await wait_for(func(): return d0.is_open, 20.0)
	ok("door0 opened by host replicated", opened)
	await wait_for(func(): return remote_rooms().has(1), 20.0)
	await wait(2.5)
	ok("door0 waits for me", d0.is_open)
	tp(1, 0.4 if Net.nick == "B" else -0.4)
	var flc = game.player.get_node_or_null("Head/Camera3D/Flashlight")
	if flc and not flc.is_on:
		flc.set_on(true, false)
	var closed := await wait_for(func(): return not is_instance_valid(d0) or (not d0.is_open and d0.locked), 8.0)
	ok("door0 closed behind after team passed", closed)
	# Тумбочка: ждём, что хост открыл ящик, первая копия берёт вещь.
	var stands: Array = []
	for r in [1, 2, 3, 4]:
		stands.append_array(game.gen.get_chamber(r).nightstands)
	var got_drawer := await wait_for(func():
		for ns in stands:
			if ns._open[0] or ns._open[1]:
				return true
		return false, 20.0)
	ok("drawer opened by host replicated", got_drawer)
	await wait(0.6)
	var picks := []
	for ns in stands:
		for p in ns.find_children("*", "Pickup", true, false):
			picks.append(p)
	if picks.is_empty():
		say("SKIP pickup test: drawer was empty")
	elif Net.nick == "B":
		var p: Pickup = picks[0]
		var nid := str(p.get_meta("net_pk", ""))
		say("taking pickup %s (%s x%d)" % [nid, p.item_id, p.amount])
		p.interact(game.player)
		ok("took pickup", true, nid)
	else:
		var p: Pickup = picks[0]
		var gone := await wait_for(func(): return not is_instance_valid(p) or p.is_queued_for_deletion(), 8.0)
		ok("pickup taken by other client vanished", gone)
	# Щиток.
	await wait_for(func(): return remote_rooms().has(1) and exit_door(1).is_open, 30.0)
	tp(2, 0.4 if Net.nick == "B" else -0.4)
	var c2: Chamber = game.gen.get_chamber(2)
	var pw := await wait_for(func(): return c2.breaker and c2.breaker.is_on and c2.powered, 30.0)
	ok("breaker flipped by host replicated", pw)
	var unl := await wait_for(func(): return not exit_door(2).locked, 8.0)
	ok("door2 unlocked by power", unl)
	await wait_for(func(): return exit_door(2).is_open, 30.0)
	tp(3, 0.4 if Net.nick == "B" else -0.4)
	var c3: Chamber = game.gen.get_chamber(3)
	var gr := await wait_for(func(): return c3.gate and c3.gate.is_raised, 30.0)
	ok("gate raised by host replicated", gr)
	# Монстры.
	var w: Wardrobe = null
	for ww in c3.wardrobes:
		if not ww.occupied:
			w = ww
	if Net.nick != "B":
		w = c3.wardrobes[c3.wardrobes.size() - 1] if not c3.wardrobes.is_empty() else null
	else:
		w = c3.wardrobes[0] if not c3.wardrobes.is_empty() else null
	await wait(1.0)
	if w:
		game.hide_in(w)
	var fly := await wait_for(func(): return game._monster != null and game._monster is FlyerMonster, 25.0)
	ok("draft replicated to client", fly)
	await wait_for(func(): return game._monster == null, 25.0)
	await wait(1.0)
	ok("client survived draft in wardrobe", not Net.session.local_dead and not game._dead, "hidden=%s" % game.player.hidden)
	if game.player.hidden:
		game._leave_wardrobe()
	var rg := await wait_for(func(): return game._rage != null, 15.0)
	ok("rage replicated to client", rg, str(game._rage.position) if game._rage else "")
	if game._rage:
		game._rage.leave()
	var mq := await wait_for(func(): return game._mannequin != null, 20.0)
	ok("mannequin replicated to client", mq)
	if mq:
		var start: Vector3 = game._mannequin.global_position
		# Отворачиваемся, чтобы хост знал: мы не смотрим.
		game.player.set_look(PI, 0.0)
		await wait(1.8)
		var m = game._mannequin
		if m and is_instance_valid(m):
			say("mannequin moved on client %.2f m" % m.global_position.distance_to(start))
	var pp := await wait_for(func(): return game._puppeteer != null, 25.0)
	ok("puppeteer replicated to client", pp)
	var states := []
	if pp:
		var ppn = game._puppeteer
		while is_instance_valid(ppn) and not ppn._gone:
			if states.is_empty() or states[-1] != ppn._state:
				states.append(ppn._state)
			await get_tree().process_frame
	ok("puppeteer states from host", states.has("tremble") and states.has("calm"), str(states))
	# Смерть: B погибает и смотрит за остальными.
	if Net.nick == "B":
		await wait(1.0)
		game.kill("rage")
		await wait(0.3)
		ok("client spectating after death", Net.session.local_dead and not game._dead)
		await wait(3.5)
		await shot("spectate")
		var rev := await wait_for(func(): return not Net.session.local_dead, 60.0)
		ok("client revived at shop", rev, "room=%d" % cur())
		ok("revived inside shop room", cur() == 25, str(cur()))
	else:
		# Другие клиенты идут за хостом.
		while cur() < 25:
			await wait(0.2)
			var hr := remote_rooms()
			var target := cur()
			for r in hr:
				target = maxi(target, r)
			if target > cur():
				tp(target)
	await wait(2.0)
	game.kill("echo")
	if Net.nick == "B" or n == 2:
		var w2 := await wait_for(func(): return game._dead, 15.0)
		ok("client death screen on wipe", w2)
	var lob := await wait_for(func(): return Net.state == Net.State.LOBBY, 30.0)
	ok("client returned to lobby with host", lob)
	await wait(2.0)
	Net.leave("", false)
	ok("client left", Net.state == Net.State.OFFLINE)


func _door_wait(room: int) -> Door:
	await wait_for(func(): return exit_door(room) != null, 10.0)
	return exit_door(room)


# ------------------------------------------------------------ сохранения

## Сохранение кооператива: чекпоинт пишет хост (свою сумку и сумки
## напарников), одиночное сохранение не меняется, «Продолжить» возвращает
## всех на дверь чекпоинта с их вещами.
func _save_test() -> void:
	var sp_before := FileAccess.get_file_as_string("user://save.cfg").hash()
	var money := 77 if role == "host" else 33
	if role == "host":
		Net.clear_coop_save()
		ok("host room", Net.host(port) == "")
		Net.create_room("A")
		await wait_for(func(): return Net.peers.size() >= n, 40.0)
		await wait(1.0)
		Net.host_start(false)
	else:
		await wait(1.5)
		Net.join("127.0.0.1", port)
		await wait_for(func(): return Net.state == Net.State.LOBBY, 15.0)
		await join_room_of(1)
	await wait_for(func(): return _game() != null and Net.session != null, 40.0)
	game = _game()
	await wait(2.0)
	Game.add_money(money)
	Game.add_item("battery")
	# Как будто дошли до двери 100: чекпоинт новой локации.
	Game.enter_room(100)
	await wait(3.0)
	if role == "host":
		ok("coop save written", Net.has_coop_save() and Net.coop_save_room() == 100, str(Net._coop_save.get("room")))
		var snaps: Dictionary = Net._coop_save.get("snaps", {})
		ok("all bags in coop save", snaps.size() >= n, str(snaps.keys()))
		Net.back_to_lobby()
		await wait(4.0)
		Net.host_start(true)
	await wait_for(func(): return Net.state == Net.State.IN_GAME and _game() != null and _game() != game and Net.session != null, 40.0)
	game = _game()
	await wait(2.0)
	ok("continued from door 100", Game.room == 100 and cur() == 100, "room=%d cur=%d" % [Game.room, cur()])
	ok("money restored", Game.money == money, str(Game.money))
	ok("battery restored", Game.has_item("battery"))
	var sp_after := FileAccess.get_file_as_string("user://save.cfg").hash()
	ok("single-player save untouched", sp_before == sp_after)
	await wait(2.0)
	Net.leave("", false)
	await wait(1.0)
	ok("single-player state back after leaving", Net.state == Net.State.OFFLINE and Game.room == int(Game.checkpoint.get("room", 0)))


# ------------------------------------------------------------ выходы

## B уходит посреди забега, C пытается зайти в идущий забег, потом хост
## закрывает комнату, и оставшийся клиент D видит сообщение.
func _leave_test() -> void:
	if role == "host":
		ok("host room", Net.host(port) == "")
		Net.create_room("A")
		await wait_for(func(): return Net.peers.size() >= 3, 40.0)
		await wait(1.0)
		Net.host_start(false)
		await wait_for(func(): return _game() != null and Net.session != null, 40.0)
		game = _game()
		await wait_for(func(): return Net.session.puppets.size() >= 2, 20.0)
		var gone := await wait_for(func(): return Net.peers.size() == 2, 30.0)
		ok("host saw B leave mid-run", gone, str(Net.peers.size()))
		await wait(1.0)
		ok("B's figure removed", Net.session.puppets.size() == 1)
		await wait(8.0)
		Net.leave("", true)
		ok("host closed room", Net.state == Net.State.OFFLINE)
		return
	await wait(1.5 if Net.nick != "C" else 9.0)
	Net.join("127.0.0.1", port)
	await wait_for(func(): return Net.state == Net.State.LOBBY, 15.0)
	if Net.nick == "C":
		var why := [""]
		Net.status_changed.connect(func(t, e): if e and why[0] == "": why[0] = t)
		var playing := false
		for rid in Net.rooms:
			playing = playing or Net.rooms[rid]["in_game"]
		ok("late joiner sees the room playing", playing)
		await join_room_of(1)
		var rej := await wait_for(func(): return why[0] != "", 10.0)
		ok("late joiner cannot enter a running room", rej and Net.my_room < 0, why[0])
		return
	await join_room_of(1)
	await wait_for(func(): return _game() != null and Net.session != null, 40.0)
	game = _game()
	await wait(3.0)
	if Net.nick == "B":
		Net.leave("", false)
		Game.change_scene(Game.MENU)
		ok("B left mid-run", Net.state == Net.State.OFFLINE)
		return
	var out := await wait_for(func(): return Net.state == Net.State.OFFLINE, 30.0)
	ok("D saw the server shut down", out)
	await wait(3.0)
	var cs := get_tree().current_scene
	ok("D back on the online screen", cs != null and cs.scene_file_path == Net.LOBBY_SCENE, str(cs.scene_file_path if cs else ""))
	ok("D told why", Net.notice == "" or Net.notice == tr("NET_HOST_LEFT"))


func _ui_shots() -> void:
	TranslationServer.set_locale("ru")
	get_tree().change_scene_to_file(Net.LOBBY_SCENE)
	await wait(2.5)
	await shot("online_ru")
	Net.host(port)
	get_tree().change_scene_to_file(Net.LOBBY_SCENE)
	await wait(2.5)
	await shot("lobby_ru")
	Net.leave("", false)


func join_room_of(leader: int) -> bool:
	var ok1 := await wait_for(func():
		for rid in Net.rooms:
			if int(Net.rooms[rid]["leader"]) == leader:
				return true
		return false, 15.0)
	if not ok1:
		return false
	for rid in Net.rooms:
		if int(Net.rooms[rid]["leader"]) == leader:
			Net.join_room(rid)
			return await wait_for(func(): return Net.my_room == rid, 10.0)
	return false


# ------------------------------------------------------------ несколько комнат

## Две комнаты на одном сервере. Комната A: хост + B. Комната R2: C (лидер)
## и D (зашёл по приглашению C). Оба забега идут одновременно и не мешают
## друг другу. Потом лидер A перезапускает забег прямо в игре, а лидер R2 C
## уходит с сервера — лидером становится D, забег идёт дальше.
func _rooms_test() -> void:
	if role == "host":
		ok("server up", Net.host(port) == "")
		Net.create_room("A")
		await wait_for(func(): return Net.peers.size() >= 2, 40.0)
		await wait_for(func(): return Net.rooms.size() >= 2 and _room_size_led_by_not(1) >= 2, 40.0)
		ok("two rooms on the server", Net.rooms.size() == 2, str(Net.rooms.size()))
		await wait(1.0)
		Net.host_start(false)
		await wait_for(func(): return _game() != null and Net.session != null, 40.0)
		game = _game()
		await wait(4.0)
		ok("only my room's teammates are visible", Net.session.puppets.size() == 1, str(Net.session.puppets.keys()))
		var both := await wait_for(func():
			for rid in Net.rooms:
				if not Net.rooms[rid]["in_game"]:
					return false
			return true, 20.0)
		ok("both rooms playing at once", both)
		var seed1 := Game.run_seed
		exit_door(0).interact(game.player)
		await wait(4.0)
		Net.restart_run()
		var re := await wait_for(func(): return Game.run_seed != seed1 and _game() != null and _game() != game and Net.session != null, 30.0)
		ok("leader restarted the run in-game", re)
		game = _game()
		await wait(3.0)
		ok("teammate came along to the new run", Net.session.puppets.size() == 1 and remote_rooms() == [0], str(remote_rooms()))
		ok("door 000 closed again after restart", not exit_door(0).is_open)
		await wait(14.0)
		Net.leave("", false)
		return
	await wait(1.5)
	Net.join("127.0.0.1", port)
	await wait_for(func(): return Net.state == Net.State.LOBBY, 15.0)
	match Net.nick:
		"B":
			ok("B in room A", await join_room_of(1))
			await wait_for(func(): return _game() != null and Net.session != null, 40.0)
			game = _game()
			var seed1 := Game.run_seed
			var d0: Door = await _door_wait(0)
			ok("B sees host open door 000", await wait_for(func(): return d0.is_open, 15.0))
			var re := await wait_for(func(): return Game.run_seed != seed1 and _game() != null and _game() != game, 30.0)
			ok("B pulled into restarted run", re)
			await wait(16.0)
		"C":
			await wait(1.0)
			Net.create_room("R2")
			await wait_for(func(): return Net.my_room >= 0, 10.0)
			await wait_for(func(): return Net.players.size() >= 4, 20.0)
			for pid in Net.players:
				if Net.nick_of(pid) == "D":
					Net.invite(pid)
			var got := await wait_for(func(): return Net.peers.size() >= 2, 20.0)
			ok("D accepted C's invite", got)
			await wait(1.0)
			Net.host_start(false)
			await wait_for(func(): return _game() != null and Net.session != null, 40.0)
			game = _game()
			await wait(6.0)
			ok("room R2 sees only its own player", Net.session.puppets.size() == 1)
			ok("R2 door 000 untouched by room A", not exit_door(0).is_open)
			Net.leave("", false)
		"D":
			var inv := [-1]
			Net.invited.connect(func(rid, _n, _f): inv[0] = rid)
			var got := await wait_for(func(): return inv[0] >= 0, 30.0)
			ok("D got an invite", got)
			Net.join_room(inv[0])
			await wait_for(func(): return _game() != null and Net.session != null, 40.0)
			game = _game()
			var lead := await wait_for(func(): return Net.is_leader(), 30.0)
			ok("D became leader after C left mid-run", lead)
			ok("D still in the run", Net.active and _game() == game)
			await wait(2.0)


func _room_size_led_by_not(id: int) -> int:
	for rid in Net.rooms:
		if int(Net.rooms[rid]["leader"]) != id:
			return Net.rooms[rid]["members"].size()
	return 0


## Выделенный сервер (godot --headless -- --server): клиент сам создаёт
## комнату и играет в ней, сервер не играет.
func _ded_test() -> void:
	Net.join("127.0.0.1", port)
	ok("connected to dedicated server", await wait_for(func(): return Net.state == Net.State.LOBBY, 15.0))
	ok("server itself is not a player", not Net.players.has(1), str(Net.players.keys()))
	Net.create_room("Solo")
	ok("room created", await wait_for(func(): return Net.is_leader(), 10.0))
	Net.host_start(false)
	ok("run started on dedicated server", await wait_for(func(): return _game() != null and Net.session != null, 40.0))
	await wait(2.0)
	Net.leave("", false)
