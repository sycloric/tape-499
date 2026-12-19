extends Node
## Sfx — звуковой движок второй версии (автозагрузка, имя узла "Sfx").
##
## Что умеет:
##  * play / play_at / play_on — событие из SoundBank со случайным вариантом
##    (без повтора подряд), своей громкостью, высотой и шиной;
##  * footstep — шаги по покрытию (ковёр, дерево, бетон, плитка, металл, вода);
##  * loop_2d / loop_on — петли (фон, гул щитка, цепь решётки);
##  * окклюзия: звуки за стеной или закрытой дверью тише и глуше;
##  * акустика комнаты: реверберация подстраивается под размер и покрытие;
##  * duck — приглушает музыку и фон во время пугалок;
##  * set_muffled — всё глухо, пока игрок сидит в шкафу.
##
## Старое API Audio (Audio.play_2d, Audio.play_3d, Audio.ui, Audio.music)
## продолжает работать: Sfx его не заменяет, а дополняет.

## Сигнал для ИИ монстров: где и насколько громко нашумел игрок (радиус в метрах).
signal noise_made(position: Vector3, radius: float)

const SB := preload("res://scripts/audio/sound_bank.gd")

## Слой физики, который глушит звук (стены, двери, мебель).
const OCCLUSION_MASK := 1
const OCCLUSION_INTERVAL := 0.08
## На сколько тише и до какой частоты срезается звук за препятствием.
const OCCLUDED_DB := -9.0
const OCCLUDED_CUTOFF := 1100.0
const CLEAR_CUTOFF := 14000.0
## Сколько дБ шагов игрока в каждом действии слышат монстры (радиус шума).
const STEP_NOISE_RADIUS := {"walk": 6.0, "run": 14.0, "crouch": 2.0, "land": 10.0}

var _variants := {}          ## событие -> PackedStringArray путей
var _last_pick := {}         ## событие -> индекс последнего варианта
var _cache := {}             ## путь -> AudioStream
var _path_gain := {}         ## путь -> поправка громкости, дБ
var _last_path := ""
var _pool: Array[AudioStreamPlayer] = []
var _pool_i := 0
var _loops := {}             ## ключ -> AudioStreamPlayer (2D петли)
var _occluded: Array[AudioStreamPlayer3D] = []
var _occ_timer := 0.0
var _duck_tween: Tween
var _muffle_tween: Tween
var _room_tween: Tween
var _ray_params := PhysicsRayQueryParameters3D.new()

## Покрытие, заданное текущей комнатой (пустая строка — по зоне).
var room_surface := ""
var zone := 0
var muffled := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_buses()
	_scan()
	for i in 14:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	_ray_params.collision_mask = OCCLUSION_MASK
	_ray_params.collide_with_areas = false


# ------------------------------------------------------------------ банк

func _scan() -> void:
	for folder in SB.FOLDER_DEFAULTS:
		var dir: String = SB.ROOT + folder + "/"
		if not DirAccess.dir_exists_absolute(dir):
			continue
		for f in ResourceLoader.list_directory(dir):
			if not f.ends_with(".ogg") and not f.ends_with(".wav"):
				continue
			var base := f.get_basename()
			var ev: String = folder + "/" + _strip_variant(base)
			var list: PackedStringArray = _variants.get(ev, PackedStringArray())
			list.append(dir + f)
			_variants[ev] = list
	for ev in _variants:
		var arr: PackedStringArray = _variants[ev]
		arr.sort()
		_variants[ev] = arr
	for ev in SB.EXTRA_VARIANTS:
		for pair in SB.EXTRA_VARIANTS[ev]:
			var path: String = pair[0]
			if not ResourceLoader.exists(path):
				continue
			var list2: PackedStringArray = _variants.get(ev, PackedStringArray())
			list2.append(path)
			_variants[ev] = list2
			_path_gain[path] = float(pair[1])


static func _strip_variant(base: String) -> String:
	var i := base.rfind("_")
	if i > 0 and base.substr(i + 1).is_valid_int():
		return base.substr(0, i)
	return base


## Есть ли такое событие (например, "items/drawer_open").
func has(event: String) -> bool:
	return _variants.has(event)


func events() -> Array:
	return _variants.keys()


func stream_for(event: String) -> AudioStream:
	if event.begins_with("res://"):
		# прямой путь к файлу (например, старые фоны игры)
		_last_path = event
		return _load(event) if ResourceLoader.exists(event) else null
	var arr: PackedStringArray = _variants.get(event, PackedStringArray())
	if arr.is_empty():
		push_warning("Sfx: нет звука для события '%s'" % event)
		return null
	var i := 0
	if arr.size() > 1:
		var last: int = _last_pick.get(event, -1)
		i = randi() % arr.size()
		if i == last:
			i = (i + 1 + randi() % (arr.size() - 1)) % arr.size()
	_last_pick[event] = i
	_last_path = arr[i]
	return _load(arr[i])


func _load(path: String) -> AudioStream:
	if not _cache.has(path):
		var s: AudioStream = load(path)
		if s is AudioStreamOggVorbis and (path.contains("_loop") or path.contains("_bed") or path.contains("/ambience/")):
			(s as AudioStreamOggVorbis).loop = true
		_cache[path] = s
	return _cache[path]


## opts: vol (добавка в дБ), pitch (множитель), bus (имя шины).
func _apply(p: Node, event: String, opts: Dictionary) -> bool:
	var s := stream_for(event)
	if s == null:
		return false
	var cfg := SB.settings_for(event)
	var pr: Array = cfg["pitch"]
	p.set("stream", s)
	p.set("volume_db", float(cfg["vol"]) + float(opts.get("vol", 0.0)) + float(_path_gain.get(_last_path, 0.0)))
	p.set("pitch_scale", randf_range(pr[0], pr[1]) * float(opts.get("pitch", 1.0)))
	p.set("bus", StringName(opts.get("bus", cfg["bus"])))
	return true


# ------------------------------------------------------------------ проигрывание

## Звук без положения в мире (интерфейс, звуки в руках игрока).
func play(event: String, opts := {}) -> AudioStreamPlayer:
	var p := _pool[_pool_i]
	_pool_i = (_pool_i + 1) % _pool.size()
	p.stop()
	if not _apply(p, event, opts):
		return null
	p.play()
	return p


## Звук интерфейса: Sfx.ui("hover") == Sfx.play("ui/ui_hover").
func ui(kind: String, opts := {}) -> AudioStreamPlayer:
	return play("ui/ui_" + kind, opts)


## Звук в точке мира. parent — узел, к которому прикрепить (по умолчанию текущая сцена).
## opts: vol, pitch, bus, dist (дальность), occlude (true по умолчанию).
func play_at(event: String, pos: Vector3, parent: Node = null, opts := {}) -> AudioStreamPlayer3D:
	if parent == null:
		parent = get_tree().current_scene
	if parent == null or not parent.is_inside_tree():
		return null
	var p := _make_3d(event, opts)
	if p == null:
		return null
	parent.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()
	return p


## Звук, который едет вместе с узлом (монстр, двигающаяся решётка).
func play_on(event: String, node: Node3D, offset := Vector3.ZERO, opts := {}) -> AudioStreamPlayer3D:
	if node == null or not node.is_inside_tree():
		return null
	var p := _make_3d(event, opts)
	if p == null:
		return null
	node.add_child(p)
	p.position = offset
	p.finished.connect(p.queue_free)
	p.play()
	return p


## Петля в мире на узле (гул щитка, лампа-мигалка, капли). Остановить: stop_loop(p).
func loop_on(event: String, node: Node3D, offset := Vector3.ZERO, opts := {}) -> AudioStreamPlayer3D:
	if node == null:
		return null
	var p := _make_3d(event, opts)
	if p == null:
		return null
	node.add_child(p)
	p.position = offset
	var target := float(p.get_meta("base_db", p.volume_db))
	_set_level(-60.0, p)
	if node.is_inside_tree():
		p.play(randf() * maxf(p.stream.get_length() - 0.5, 0.0))
	else:
		p.autoplay = true
	p.create_tween().tween_method(_set_level.bind(p), -60.0, target, float(opts.get("fade", 1.0)))
	return p


func stop_loop(p: AudioStreamPlayer3D, fade := 0.6) -> void:
	if p == null or not is_instance_valid(p):
		return
	var tw := p.create_tween()
	tw.tween_method(_set_level.bind(p), float(p.get_meta("base_db", p.volume_db)), -60.0, fade)
	tw.tween_callback(p.queue_free)


## Громкость 3D-плеера с учётом окклюзии (base_db — громкость без препятствий).
func _set_level(db: float, p: AudioStreamPlayer3D) -> void:
	if not is_instance_valid(p):
		return
	p.set_meta("base_db", db)
	p.volume_db = db + OCCLUDED_DB * float(p.get_meta("occ", 0.0))


func _make_3d(event: String, opts: Dictionary) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	if not _apply(p, event, opts):
		p.free()
		return null
	var cfg := SB.settings_for(event)
	p.max_distance = float(opts.get("dist", cfg["dist"]))
	p.unit_size = float(opts.get("unit", cfg["unit"]))
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p.attenuation_filter_cutoff_hz = CLEAR_CUTOFF
	p.attenuation_filter_db = -18.0
	p.panning_strength = 1.0
	p.max_polyphony = 1
	# вплотную звук не громче, чем задано в банке (без +12 дБ у самого уха)
	p.max_db = float(opts.get("max_db", 0.0))
	p.set_meta("base_db", p.volume_db)
	p.set_meta("occ", 0.0)
	if bool(opts.get("occlude", true)):
		_occluded.append(p)
	return p


## Фоновая 2D-петля с плавным появлением. Повторный вызов с тем же ключом
## меняет звук (с переходом) или только громкость.
func loop_2d(key: String, event: String, volume_db := 0.0, fade := 2.0) -> void:
	var p: AudioStreamPlayer = _loops.get(key)
	if p == null:
		p = AudioStreamPlayer.new()
		add_child(p)
		_loops[key] = p
	var want: String = event
	if p.get_meta("event", "") != want or not p.playing:
		if p.playing:
			# переход: старый плеер гаснет, новый поднимается
			var old := p
			var tw_old := old.create_tween()
			tw_old.tween_property(old, "volume_db", -60.0, fade)
			tw_old.tween_callback(old.queue_free)
			p = AudioStreamPlayer.new()
			add_child(p)
			_loops[key] = p
		if not _apply(p, event, {}):
			return
		p.set_meta("event", want)
		p.set_meta("base_db", p.volume_db)
		p.volume_db = -60.0
		p.play(randf() * maxf(p.stream.get_length() - 1.0, 0.0))
	var target := float(p.get_meta("base_db")) + volume_db
	var tw := p.create_tween()
	tw.tween_property(p, "volume_db", target, fade)


func stop_loop_2d(key: String, fade := 1.5) -> void:
	var p: AudioStreamPlayer = _loops.get(key)
	if p == null:
		return
	_loops.erase(key)
	var tw := p.create_tween()
	tw.tween_property(p, "volume_db", -60.0, fade)
	tw.tween_callback(p.queue_free)


func stop_all_loops(fade := 1.0) -> void:
	for k in _loops.keys():
		stop_loop_2d(k, fade)


# ------------------------------------------------------------------ шаги

## Шаг игрока. action: walk / run / crouch / land. surface пустой — определить по полу.
func footstep(action: String, pos: Vector3, surface := "") -> void:
	if surface == "":
		surface = surface_at(pos)
	var ev := "footsteps/%s_%s" % [surface, action]
	if not has(ev):
		ev = "footsteps/carpet_%s" % action
	play(ev, {"vol": float(SB.STEP_ACTION_VOL.get(action, 0.0))})
	noise_made.emit(pos, float(STEP_NOISE_RADIUS.get(action, 6.0)) * (1.3 if surface in ["metal", "water", "tile"] else 1.0))


## Покрытие пола в точке: зона SurfaceZone > пометка surface на коллайдере > комната > зона.
func surface_at(pos: Vector3) -> String:
	var best := ""
	var best_pri := -INF
	for a in get_tree().get_nodes_in_group("surface_zone"):
		if a.has_method("contains_point") and a.contains_point(pos) and float(a.priority) > best_pri:
			best = a.surface
			best_pri = float(a.priority)
	if best != "":
		return best
	var vp := get_viewport()
	var world := vp.world_3d if vp else null
	if world:
		_ray_params.from = pos + Vector3.UP * 0.3
		_ray_params.to = pos + Vector3.DOWN * 0.6
		_ray_params.exclude = []
		var hit := world.direct_space_state.intersect_ray(_ray_params)
		if hit:
			var c: Object = hit.collider
			for o in [c, (c as Node).get_parent() if c is Node else null]:
				if o and o.has_meta("surface"):
					return String(o.get_meta("surface"))
	if room_surface != "":
		return room_surface
	return SB.ZONE_SURFACE[clampi(zone, 0, SB.ZONE_SURFACE.size() - 1)]


# ------------------------------------------------------------------ окклюзия

func _physics_process(delta: float) -> void:
	_occ_timer -= delta
	if _occ_timer > 0.0:
		return
	_occ_timer = OCCLUSION_INTERVAL
	var cam := get_viewport().get_camera_3d() if get_viewport() else null
	if cam == null or not cam.is_inside_tree():
		return
	var space := cam.get_world_3d().direct_space_state
	var from := cam.global_position
	var alive: Array[AudioStreamPlayer3D] = []
	for p in _occluded:
		if not is_instance_valid(p) or not p.is_inside_tree():
			continue
		alive.append(p)
		var to := p.global_position
		var target := 0.0
		if from.distance_to(to) > 0.6 and from.distance_to(to) < p.max_distance:
			_ray_params.from = from
			_ray_params.to = to
			_ray_params.exclude = []
			var hit := space.intersect_ray(_ray_params)
			if hit and (hit.position as Vector3).distance_to(to) > 0.35:
				target = 1.0
		var occ := lerpf(float(p.get_meta("occ", 0.0)), target, 0.35)
		p.set_meta("occ", occ)
		p.volume_db = float(p.get_meta("base_db", p.volume_db)) + OCCLUDED_DB * occ
		p.attenuation_filter_cutoff_hz = lerpf(CLEAR_CUTOFF, OCCLUDED_CUTOFF, occ)
	_occluded = alive


## Подключить окклюзию к уже существующему 3D-плееру (например, у монстра).
func track(p: AudioStreamPlayer3D) -> void:
	if p and not _occluded.has(p):
		p.set_meta("base_db", p.volume_db)
		p.set_meta("occ", 0.0)
		_occluded.append(p)


# ------------------------------------------------------------------ сведение

## Приглушить музыку и фон на время пугалки: amount_db вниз, держать hold, вернуть за release.
func duck(amount_db := -12.0, hold := 1.2, attack := 0.05, release := 1.6) -> void:
	var fx := _effects_named("Duck")
	if fx.is_empty():
		return
	if _duck_tween:
		_duck_tween.kill()
	_duck_tween = create_tween().set_parallel(true)
	for e in fx:
		_duck_tween.tween_property(e, "volume_db", amount_db, attack)
	_duck_tween.chain().tween_interval(hold)
	_duck_tween.chain().set_parallel(true)
	for e in fx:
		_duck_tween.tween_property(e, "volume_db", 0.0, release)


## Всё глухо (игрок в шкафу). Музыка не глушится.
func set_muffled(on: bool, time := 0.35) -> void:
	muffled = on
	var fx := _effects_named("Muffle")
	if _muffle_tween:
		_muffle_tween.kill()
	_muffle_tween = create_tween().set_parallel(true)
	for e in fx:
		_muffle_tween.tween_property(e, "cutoff_hz", 750.0 if on else 20000.0, time)


## Реверберация под комнату. w, d — размеры в метрах, surface — покрытие пола.
## small_room — шкаф/кладовка, open_air — почти без отражений.
func set_room(w: float, d: float, surface := "", zone_index := -1, h := 3.0) -> void:
	if zone_index >= 0:
		zone = zone_index
	room_surface = surface
	var surf: String = surface if surface != "" else SB.ZONE_SURFACE[clampi(zone, 0, SB.ZONE_SURFACE.size() - 1)]
	var size := clampf((w * d * maxf(h, 2.0) / 3.0) / 420.0, 0.12, 0.95)
	var damp: float = {"carpet": 0.78, "wood": 0.55, "concrete": 0.32, "tile": 0.22, "metal": 0.28, "water": 0.3}.get(surf, 0.5)
	# глубина (зона 5) всегда звучит как пещера
	if zone >= 4:
		size = maxf(size, 0.7)
	var wet := lerpf(0.05, 0.3, size) * (1.25 - damp * 0.6)
	_tween_reverb({"room_size": size, "damping": damp, "wet": wet, "dry": 1.0 - wet * 0.35,
		"predelay_msec": 6.0 + 45.0 * size, "spread": 0.85, "hipass": 0.08})


## Почти сухо: внутри шкафа.
func set_room_closet() -> void:
	_tween_reverb({"room_size": 0.05, "damping": 0.9, "wet": 0.03, "dry": 1.0, "predelay_msec": 2.0, "spread": 0.3, "hipass": 0.2})


func _tween_reverb(vals: Dictionary, time := 1.2) -> void:
	var bus := AudioServer.get_bus_index("SFX")
	if bus < 0:
		return
	var rv: AudioEffectReverb = null
	for i in AudioServer.get_bus_effect_count(bus):
		var e := AudioServer.get_bus_effect(bus, i)
		if e is AudioEffectReverb:
			rv = e
			break
	if rv == null:
		return
	if _room_tween:
		_room_tween.kill()
	_room_tween = create_tween().set_parallel(true)
	for k in vals:
		_room_tween.tween_property(rv, k, vals[k], time)


func _effects_named(n: String) -> Array:
	var out := []
	for b in AudioServer.bus_count:
		for i in AudioServer.get_bus_effect_count(b):
			var e := AudioServer.get_bus_effect(b, i)
			if e and e.resource_name == n:
				out.append(e)
	return out


# ------------------------------------------------------------------ шины

## Если в default_bus_layout.tres нет новых шин, создаём их на лету,
## чтобы игра работала и без замены файла шин.
func _ensure_buses() -> void:
	_bus("Foley", "SFX")
	_bus("Scare", "SFX")
	if AudioServer.get_bus_index("Music") < 0:
		_bus("Music", "Master")
	var sfx := AudioServer.get_bus_index("SFX")
	if sfx >= 0 and not _bus_has(sfx, "Muffle"):
		var lp := AudioEffectLowPassFilter.new()
		lp.resource_name = "Muffle"
		lp.cutoff_hz = 20000.0
		AudioServer.add_bus_effect(sfx, lp)
	var amb := AudioServer.get_bus_index("Ambience")
	if amb >= 0 and not _bus_has(amb, "Muffle"):
		var lp2 := AudioEffectLowPassFilter.new()
		lp2.resource_name = "Muffle"
		lp2.cutoff_hz = 20000.0
		AudioServer.add_bus_effect(amb, lp2)
	for name in ["Music", "Ambience"]:
		var b := AudioServer.get_bus_index(name)
		if b < 0:
			continue
		if not _bus_has(b, "Duck"):
			var amp := AudioEffectAmplify.new()
			amp.resource_name = "Duck"
			AudioServer.add_bus_effect(b, amp)
		if not _bus_has(b, "ScareComp"):
			var c := AudioEffectCompressor.new()
			c.resource_name = "ScareComp"
			c.sidechain = &"Scare"
			c.threshold = -28.0
			c.ratio = 6.0
			c.attack_us = 3000.0
			c.release_ms = 700.0
			c.gain = 0.0
			AudioServer.add_bus_effect(b, c)
	var m := AudioServer.get_bus_index("Master")
	if m >= 0 and not _bus_has_type(m, "AudioEffectHardLimiter"):
		var lim := AudioEffectHardLimiter.new()
		lim.resource_name = "Limiter"
		lim.ceiling_db = -0.5
		AudioServer.add_bus_effect(m, lim)


func _bus(n: String, send: String) -> void:
	if AudioServer.get_bus_index(n) >= 0:
		return
	AudioServer.add_bus()
	var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, n)
	AudioServer.set_bus_send(i, StringName(send))


func _bus_has(b: int, n: String) -> bool:
	for i in AudioServer.get_bus_effect_count(b):
		var e := AudioServer.get_bus_effect(b, i)
		if e and e.resource_name == n:
			return true
	return false


func _bus_has_type(b: int, cls: String) -> bool:
	for i in AudioServer.get_bus_effect_count(b):
		if AudioServer.get_bus_effect(b, i).get_class() == cls:
			return true
	return false
