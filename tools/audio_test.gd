extends SceneTree
## Проверка звуковой части без окна:
##   godot --headless --path . -s res://tools/audio_test.gd
## Переменная START_ROOM задаёт комнату (зону) старта. Печатает OK/FAIL по пунктам.

var fails := 0


func check(ok: bool, what: String) -> void:
	print(("OK   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _initialize() -> void:
	await process_frame
	var sfx = root.get_node_or_null("Sfx")
	check(sfx != null, "автозагрузка Sfx есть")
	if sfx == null:
		quit(1)
		return
	# --- банк: все события грузятся
	var evs: Array = sfx.events()
	evs.sort()
	check(evs.size() > 100, "событий в банке: %d" % evs.size())
	var bad := 0
	var files := 0
	for ev in evs:
		for path in sfx._variants[ev]:
			files += 1
			if load(path) == null:
				bad += 1
				print("  не грузится: ", path)
	check(bad == 0, "файлов звука загружено: %d, ошибок: %d" % [files, bad])
	for need in ["items/drawer_open", "items/chest_open", "items/chest_locked", "items/chest_unlock", "items/pick_set",
			"items/key_pickup", "items/coin_pickup", "items/battery_insert", "items/flashlight_on", "items/nvg_on",
			"items/pills_open", "items/wardrobe_enter", "items/lever_pull", "items/gate_stop", "ui/ui_hover", "ui/ui_click",
			"ambience/z0_office_bed", "ambience/z4_depth_bed", "oneshots/pipe_knock"]:
		check(sfx.has(need), "событие " + need)
	for s in ["carpet", "wood", "concrete", "tile", "metal", "water"]:
		for a in ["walk", "run", "crouch", "land"]:
			if not sfx.has("footsteps/%s_%s" % [s, a]):
				check(false, "шаги %s_%s" % [s, a])
	check(sfx._variants["items/drawer_open"].size() == 4, "ящик: 3 новых варианта + старый из ElevenLabs")
	# --- шины
	for b in ["Master", "Music", "Ambience", "SFX", "UI", "Foley", "Scare"]:
		check(AudioServer.get_bus_index(b) >= 0, "шина " + b)
	check(sfx._effects_named("Duck").size() == 2, "Duck на Music и Ambience")
	check(sfx._effects_named("Muffle").size() == 2, "Muffle на SFX и Ambience")
	check(sfx._effects_named("ScareComp").size() == 2, "сайдчейн-компрессор от Scare на Music и Ambience")

	# --- запускаем игру
	var g = root.get_node("Game")
	g._reset_run()
	g.cutscenes_seen = ["intro"]
	g.room = int(OS.get_environment("START_ROOM")) if OS.get_environment("START_ROOM") != "" else 0
	g.checkpoint = g._snapshot()
	change_scene_to_file(g.GAME)
	for i in 90:
		await process_frame
	var game = current_scene
	check(game.ambience != null, "AmbienceDirector создан")
	var zone: int = g.zone_of(g.room)
	check(game.ambience.zone == zone, "зона фона %d == зона комнаты %d" % [game.ambience.zone, zone])
	var bed: AudioStreamPlayer = sfx._loops.get("amb_bed")
	check(bed != null and bed.playing, "фоновая петля играет: " + (bed.get_meta("event", "?") if bed else "нет"))
	check(bed != null and bed.stream is AudioStreamOggVorbis and (bed.stream as AudioStreamOggVorbis).loop, "фон зациклен")
	print("  покрытие под игроком: ", sfx.surface_at(game.player.global_position), "  комната ", game.current.index, " kind ", game.current.kind)

	# --- шаги (в headless мышь не захватывается, поэтому шагаем вызовом напрямую)
	var steps := [0]
	sfx.noise_made.connect(func(_p, _r): steps[0] += 1)
	var heard := {}
	for mode in ["walk", "run", "crouch", "land"]:
		game.player.is_sprinting = mode == "run"
		game.player.is_crouching = mode == "crouch"
		game.player._play_footstep(mode == "land")
		await process_frame
		for p in sfx._pool:
			if p.playing and p.stream and p.stream.resource_path.contains("/footsteps/"):
				heard[p.stream.resource_path.get_file().get_basename()] = true
	game.player.is_sprinting = false
	game.player.is_crouching = false
	check(steps[0] == 4, "шаги вызывают сигнал шума для монстров: %d" % steps[0])
	check(heard.size() >= 4, "шаги ходьба/бег/присед/приземление звучат: " + ", ".join(heard.keys()))
	# --- зона покрытия
	var sz = load("res://scripts/audio/surface_zone.gd").make("water", game.player.global_position, Vector3(3, 1, 3), "ambience/drips_loop")
	game.add_child(sz)
	await process_frame
	check(sfx.surface_at(game.player.global_position) == "water", "SurfaceZone: вода под ногами")
	sz.queue_free()
	await process_frame
	check(sfx.surface_at(game.player.global_position) != "water", "после удаления зоны — снова пол комнаты")

	# --- окклюзия: звук через 2 комнаты (за стенами и дверями)
	var c = game.current
	var far := Vector3(c.x0 + 1.0, 1.4, c.z_back - 5.0)
	var p3: AudioStreamPlayer3D = sfx.play_at("oneshots/pipe_groan", far, game)
	var near: Vector3 = game.player.global_position + Vector3(0.8, 1.4, -1.5)
	var p4: AudioStreamPlayer3D = sfx.play_at("oneshots/pipe_groan", near, game)
	for i in 30:
		await physics_frame
	check(p3 != null and float(p3.get_meta("occ", 0.0)) > 0.6, "звук за стеной заглушён (occ=%.2f, срез %d Гц)" % [float(p3.get_meta("occ", 0.0)), int(p3.attenuation_filter_cutoff_hz)])
	check(p4 != null and float(p4.get_meta("occ", 1.0)) < 0.2, "звук рядом не заглушён (occ=%.2f)" % float(p4.get_meta("occ", 1.0)))

	# --- реверберация комнаты
	var rv: AudioEffectReverb = null
	var sfx_bus := AudioServer.get_bus_index("SFX")
	for i in AudioServer.get_bus_effect_count(sfx_bus):
		if AudioServer.get_bus_effect(sfx_bus, i) is AudioEffectReverb:
			rv = AudioServer.get_bus_effect(sfx_bus, i)
	sfx.set_room(18.0, 24.0, "concrete", 1)
	for i in 100:
		await process_frame
	var big := rv.room_size
	sfx.set_room(6.0, 6.0, "carpet", 0)
	for i in 100:
		await process_frame
	check(big > rv.room_size + 0.2, "большая бетонная комната звучит гулче маленькой ковровой (%.2f > %.2f)" % [big, rv.room_size])

	# --- приглушение музыки при пугалке
	sfx.duck(-18.0, 0.5, 0.02, 0.3)
	await create_timer(0.3).timeout
	var duck: AudioEffectAmplify = sfx._effects_named("Duck")[0]
	check(duck.volume_db < -12.0, "duck приглушает музыку (%.1f дБ)" % duck.volume_db)
	await create_timer(0.94).timeout
	check(duck.volume_db > -1.0, "после пугалки громкость вернулась (%.1f дБ)" % duck.volume_db)

	# --- шкаф
	if not game.current.wardrobes.is_empty():
		var w = game.current.wardrobes[0]
		game.hide_in(w)
		await create_timer(0.9).timeout
		check(sfx.muffled, "в шкафу всё глухо")
		check(sfx._loops.has("amb_hide"), "в шкафу свой фон")
		game._leave_wardrobe()
		await create_timer(0.9).timeout
		check(not sfx.muffled, "вышел из шкафа — звук снова чистый")
	else:
		print("  (в этой комнате нет шкафа — проверка пропущена)")

	# --- свет погас / включился
	game.current.powered = false
	for i in 20:
		await process_frame
	check(sfx._loops.has("amb_dark"), "без света — слой темноты")
	game.current.powered = true
	for i in 200:
		await process_frame
	check(not sfx._loops.has("amb_dark"), "свет включился — слой темноты ушёл")

	# --- случайные далёкие звуки
	game.ambience._timer = 0.0
	var before: int = game.get_child_count()
	for i in 5:
		await process_frame
	var spawned := 0
	for ch in game.get_children():
		if ch is AudioStreamPlayer3D and ch.stream and ch.stream.resource_path.contains("/oneshots/"):
			spawned += 1
	check(spawned >= 1, "случайный далёкий звук появился (%d)" % spawned)

	# --- предметы через игру
	game._set_nvg(false)
	g.add_item("nvg")
	game._set_nvg(true)
	await process_frame
	check(sfx._loops.has("nvg"), "ПНВ: включился гул")
	game._set_nvg(false)
	await process_frame
	check(not sfx._loops.has("nvg"), "ПНВ: гул выключился")

	print("ИТОГ: ", "всё в порядке" if fails == 0 else "ошибок: %d" % fails)
	quit(0 if fails == 0 else 1)
