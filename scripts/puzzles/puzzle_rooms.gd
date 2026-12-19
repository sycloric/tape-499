class_name PuzzleRooms
extends RefCounted
## Связка с генератором уровня: комнаты-головоломки (Chamber.Kind.PUZZLE),
## боковые комнатки с сундуками и подсказки на стенах.
## Всё случайное — от своего генератора с зерном по номеру комнаты,
## поэтому существующие комнаты не меняются, а после смерти всё то же.
##
## Как подключено (см. INTEGRATION.md):
##   var side := PuzzleRooms.plan_side_rooms(c)          — до боковых стен
##   PuzzleRooms.side_walls(g, c, side)                   — вместо боковых стен
##   PuzzleRooms.reserve(used, keep_clear, c, side)       — после `used`
##   PuzzleRooms.add_puzzle(gen, c, pillars, used, side)  — для Kind.PUZZLE
##   PuzzleRooms.build_side_rooms(gen, g, c, side)        — после мебели
##   PuzzleRooms.setup_logic(c)                           — в Chamber.setup_logic

const H := 2.9
const SIDE_H := 2.5          ## Потолок боковой комнатки ниже — теснее.
const OPEN_W := 1.25         ## Ширина проёма.
const OPEN_H := 2.15

static func _rng(c: Chamber, salt: String) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash("liminal-pz-%s-%d-%d" % [salt, c.index, Game.run_seed])
	return r


# ------------------------------------------------------------ боковые комнаты

## Шанс боковой комнаты по виду комнаты.
static func _side_chance(c: Chamber) -> float:
	match c.kind:
		Chamber.Kind.START, Chamber.Kind.EXIT, Chamber.Kind.SHOP:
			return 0.0
		Chamber.Kind.BIG:
			return 0.7
		Chamber.Kind.PUZZLE:
			return 0.55
		Chamber.Kind.BREAKER, Chamber.Kind.FUSE:
			return 0.3
	return 0.36


## Планирует 0–2 боковые комнаты: [{left, zc, dx, dz}].
static func plan_side_rooms(c: Chamber) -> Array:
	var out := []
	if c.index < 2:
		return out
	var rng := _rng(c, "side")
	var count := 0
	if rng.randf() < _side_chance(c):
		count = 1
		if c.kind == Chamber.Kind.BIG and rng.randf() < 0.45:
			count = 2
	var depth := c.z_front - c.z_back
	for i in count:
		for attempt in 12:
			var left: bool = (rng.randf() < 0.5) if i == 0 else not bool(out[0]["left"])
			var dz := rng.randf_range(3.0, 4.2)
			var lo := c.z_back + 1.6 + dz * 0.5
			var hi := c.z_front - 2.6 - dz * 0.5
			if hi < lo:
				break
			var zc := snappedf(rng.randf_range(lo, hi), 0.1)
			var ok := true
			for o in out:
				if o["left"] == left and absf(o["zc"] - zc) < (o["dz"] + dz) * 0.5 + 1.0:
					ok = false
			if ok:
				var dx := snappedf(rng.randf_range(3.0, 4.4), 0.1)
				var T := GeoBuilder.WALL_T
				var xin: float = (c.x0 - T) if left else (c.x1 + T)
				var xm := xin + (-1.0 if left else 1.0) * dx * 0.5
				# Свободные стены для подсказок (торцы комнатки).
				var walls := [
					{"pos": Vector3(xm, 0, zc + dz * 0.5 - 0.01), "rot": PI},
					{"pos": Vector3(xm, 0, zc - dz * 0.5 + 0.01), "rot": 0.0},
				]
				out.append({"left": left, "zc": zc, "dz": dz, "dx": dx, "clue_walls": walls})
				break
	return out


## Боковые стены комнаты (вместо сплошных) с проёмами в боковые комнаты.
static func side_walls(g: GeoBuilder, c: Chamber, side: Array) -> void:
	var T := GeoBuilder.WALL_T
	var zf := c.z_front - T * 0.5
	var zb := c.z_back + T * 0.5
	for left in [true, false]:
		var x := c.x0 if left else c.x1
		var holes := []
		for s in side:
			if s["left"] == left:
				holes.append(s["zc"])
		holes.sort()
		holes.reverse()  # от передней стены (больший z) к задней
		var n := Vector3.RIGHT if left else Vector3.LEFT
		var cx := x - T * 0.5 if left else x + T * 0.5
		var xo := x - T if left else x + T
		# Видимая стена.
		var cur := zf
		for hz in holes:
			var a: float = hz + OPEN_W * 0.5
			var b: float = hz - OPEN_W * 0.5
			_wall_z(g, x, cur, a, 0.0, H, n)
			_wall_z(g, x, a, b, OPEN_H, H, n)
			# Откосы и верх проёма, пол в толще стены.
			g.wall("trim", Vector2(x, a), Vector2(xo, a), 0.0, OPEN_H, Vector3.FORWARD)
			g.wall("trim", Vector2(xo, b), Vector2(x, b), 0.0, OPEN_H, Vector3.BACK)
			g.quad("trim", [Vector3(x, OPEN_H, a), Vector3(xo, OPEN_H, a), Vector3(xo, OPEN_H, b), Vector3(x, OPEN_H, b)],
				[Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)], Vector3.DOWN)
			g.flat("carpet", minf(x, xo), b, maxf(x, xo), a, 0.0, true)
			cur = b
		_wall_z(g, x, cur, zb, 0.0, H, n)
		# Коллизия: сплошные куски и перемычки над проёмами.
		var top := c.z_front + T * 0.5
		for hz in holes:
			var a2: float = hz + OPEN_W * 0.5
			g.collider(Vector3(cx, H * 0.5, (top + a2) * 0.5), Vector3(T, H, top - a2))
			g.collider(Vector3(cx, (OPEN_H + H) * 0.5, hz), Vector3(T, H - OPEN_H, OPEN_W))
			top = hz - OPEN_W * 0.5
		var bottom := c.z_back - T * 0.5
		g.collider(Vector3(cx, H * 0.5, (top + bottom) * 0.5), Vector3(T, H, top - bottom))


## Кусок стены вдоль Z на линии x, от z0 (больше) к z1.
static func _wall_z(g: GeoBuilder, x: float, z0: float, z1: float, y0: float, y1: float, n: Vector3) -> void:
	if absf(z0 - z1) < 0.001:
		return
	if n.x > 0.0:
		g.wall("wall", Vector2(x, z0), Vector2(x, z1), y0, y1, n)
	else:
		g.wall("wall", Vector2(x, z1), Vector2(x, z0), y0, y1, n)


## Резервирует место у проёмов (мебель и колонны не загородят проход).
static func reserve(used: Dictionary, keep: Array, c: Chamber, side: Array) -> void:
	for s in side:
		var key := "L" if s["left"] else "R"
		used[key].append([s["zc"] - OPEN_W * 0.5 - 0.6, s["zc"] + OPEN_W * 0.5 + 0.6])
		keep.append(Vector3((c.x0 + 0.6) if s["left"] else (c.x1 - 0.6), 0, s["zc"]))


## Строит боковые комнатки: пол, потолок, стены, лампа, сундуки и мелочь.
static func build_side_rooms(gen: LevelGenerator, g: GeoBuilder, c: Chamber, side: Array) -> void:
	var T := GeoBuilder.WALL_T
	for si in side.size():
		var s: Dictionary = side[si]
		var rng := _rng(c, "room%d" % si)
		var left: bool = s["left"]
		var sgn := -1.0 if left else 1.0             # наружу от комнаты
		var xin: float = (c.x0 - T) if left else (c.x1 + T)    # внутренняя грань (у проёма)
		var xout: float = xin + sgn * s["dx"]
		var z0: float = s["zc"] + s["dz"] * 0.5
		var z1: float = s["zc"] - s["dz"] * 0.5
		var xa := minf(xin, xout)
		var xb := maxf(xin, xout)
		g.flat("carpet", xa, z1, xb, z0, 0.0, true)
		g.flat("ceiling", xa, z1, xb, z0, SIDE_H, false)
		# Внутренняя стена (обратная сторона стены комнаты) с проёмом.
		var nin := Vector3.RIGHT if not left else Vector3.LEFT
		var zc: float = s["zc"]
		_wall_z(g, xin, z0, zc + OPEN_W * 0.5, 0.0, SIDE_H, nin)
		_wall_z(g, xin, zc + OPEN_W * 0.5, zc - OPEN_W * 0.5, OPEN_H, SIDE_H, nin)
		_wall_z(g, xin, zc - OPEN_W * 0.5, z1, 0.0, SIDE_H, nin)
		# Дальняя стена и торцы.
		_wall_z(g, xout, z0, z1, 0.0, SIDE_H, -nin)
		g.wall("wall", Vector2(xb, z0), Vector2(xa, z0), 0.0, SIDE_H, Vector3.FORWARD)
		g.wall("wall", Vector2(xa, z1), Vector2(xb, z1), 0.0, SIDE_H, Vector3.BACK)
		# Плинтус-полоса по периметру (чуть «другое» помещение).
		g.collider(Vector3((xa + xb) * 0.5, -0.25, zc), Vector3(xb - xa + 0.4, 0.5, s["dz"] + 0.4))
		g.collider(Vector3((xa + xb) * 0.5, SIDE_H + 0.25, zc), Vector3(xb - xa + 0.4, 0.5, s["dz"] + 0.4))
		g.collider(Vector3(xout + sgn * T * 0.5, SIDE_H * 0.5, zc), Vector3(T, SIDE_H, s["dz"] + 2 * T))
		g.collider(Vector3((xa + xb) * 0.5, SIDE_H * 0.5, z0 + T * 0.5), Vector3(xb - xa + 2 * T, SIDE_H, T))
		g.collider(Vector3((xa + xb) * 0.5, SIDE_H * 0.5, z1 - T * 0.5), Vector3(xb - xa + 2 * T, SIDE_H, T))

		# Лампа (иногда мёртвая — понадобится фонарик).
		var lamp := Lamp.new()
		lamp.position = Vector3((xa + xb) * 0.5, SIDE_H - 0.005, zc)
		c.add_child(lamp)
		var powered := c.kind != Chamber.Kind.BREAKER and c.kind != Chamber.Kind.FUSE
		var dead := rng.randf() < 0.3
		if s.get("has_clue", false):
			dead = false   # подсказку к головоломке должно быть видно
		var col: Color = WorldMaterials.palette(c.zone)["light"]
		lamp.setup(col, true, false, powered and not dead, rng.randf() * 100.0)
		if lamp.light:
			lamp.light.omni_range = 3.6
		if not dead:
			if not powered:
				c.lamps.append(lamp)
			elif rng.randf() < 0.35:
				lamp.broken = true

		_fill_side_room(gen, g, c, s, si, rng, xin, xout, z0, z1)


static func _fill_side_room(gen: LevelGenerator, g: GeoBuilder, c: Chamber, s: Dictionary, si: int, rng: RandomNumberGenerator, xin: float, xout: float, z0: float, z1: float) -> void:
	var left: bool = s["left"]
	var sgn := -1.0 if left else 1.0
	var zc: float = s["zc"]
	var face_in := PI * 0.5 if left else -PI * 0.5      # лицом к проёму (+x для левой)
	var zone := c.zone
	var chests := 1 if rng.randf() < 0.7 else 2
	var iron_chance := 0.38 + 0.05 * zone
	var spots := [
		{"pos": Vector3(xout - sgn * 0.42, 0, zc + rng.randf_range(-0.5, 0.5)), "rot": face_in},
		{"pos": Vector3((xin + xout) * 0.5 + sgn * 0.3, 0, z1 + 0.38), "rot": 0.0},
		{"pos": Vector3((xin + xout) * 0.5 + sgn * 0.3, 0, z0 - 0.38), "rot": PI},
	]
	var free_walls: Array = s["clue_walls"]  # что осталось после подсказок головоломки
	for k in chests:
		var sp: Dictionary = spots[k]
		var ch := Chest.new()
		ch.tier = "iron" if rng.randf() < iron_chance else "wood"
		if ch.tier == "iron":
			ch.lock = Chest.Lock.PADLOCK if rng.randf() < 0.55 else Chest.Lock.COMBO
		ch.loot = LootTable.roll(ch.tier, zone, rng)
		ch.position = sp["pos"]
		ch.rotation.y = sp["rot"] + rng.randf_range(-0.08, 0.08)
		c.add_child(ch)
		if ch.lock == Chest.Lock.COMBO:
			ch.code = "%03d" % rng.randi_range(0, 999)
			var wall: Dictionary = free_walls.pop_back() if not free_walls.is_empty() else {"pos": Vector3(xout, 0, zc + 0.9), "rot": face_in}
			var cl := PuzzleClue.make({"kind": "scratch", "text": ch.code, "tilt": rng.randf_range(-0.06, 0.06)}, rng.randf_range(0.9, 1.5))
			cl.position = wall["pos"]
			cl.rotation.y = wall["rot"]
			c.add_child(cl)
			ch.clue = cl
	# Мелочь: коробки, иногда тумбочка.
	if rng.randf() < 0.6:
		var bz := z0 - 0.4 if chests == 1 else zc + 0.9
		var size := Vector3(rng.randf_range(0.4, 0.6), rng.randf_range(0.3, 0.5), rng.randf_range(0.4, 0.6))
		var bx := xout - sgn * 0.4
		LevelGenerator.crate(c, Vector3(bx, size.y * 0.5, bz), size, rng.randf() < 0.4, rng.randf_range(-0.15, 0.15))
		g.collider(Vector3(bx, size.y * 0.5, bz), size)
	if chests == 1 and rng.randf() < 0.35:
		var ns := Nightstand.new()
		ns.position = Vector3((xin + xout) * 0.5, 0, z1 + Nightstand.D * 0.5 + 0.02)
		ns.locked = rng.randf() < 0.25
		for d in 2:
			ns.contents[d] = gen._roll_loot(ns.locked, zone)
		c.add_child(ns)
		c.nightstands.append(ns)


# ------------------------------------------------------------ комнаты-головоломки

static func add_puzzle(gen: LevelGenerator, c: Chamber, pillars: Array, used: Dictionary, side: Array) -> void:
	var rng := _rng(c, "puzzle")
	var t := PuzzleCatalog.pick_type(c.zone, rng)
	if c.has_meta("pz_force_type"):
		t = int(c.get_meta("pz_force_type"))
	var diff := PuzzleCatalog.difficulty(c.index)
	var data := PuzzleCatalog.generate(t, diff, rng)
	var def: Dictionary = PuzzleCatalog.STATIONS[t]
	var st := PuzzleStation.new()
	st.type = t
	st.params = data["params"]
	st.difficulty = diff
	st.clue_data = data["clues"]
	if t == PuzzleCatalog.Type.SAFE:
		st.loot = LootTable.roll("safe", c.zone, rng)
	elif t == PuzzleCatalog.Type.DOSAGE:
		st.loot = LootTable.roll("medcab", c.zone, rng)
	var spot := gen._wall_spot(c, pillars, used, true, float(def["width"]) + 0.3)
	st.position = Vector3(spot["x"], 0, spot["z"])
	st.rotation.y = PI * 0.5 if spot["left"] else -PI * 0.5
	c.add_child(st)
	c.set_meta("pz_station", st)
	# Подсказки: часть — в боковой комнатке (стоит её проверить).
	var side_walls_free := []   # [комнатка, стена]
	for s in side:
		for w in s.get("clue_walls", []):
			side_walls_free.append([s, w])
	var beside_n := 0
	for cd in data["clues"]:
		var kind: String = cd["kind"]
		var size: Vector2 = PuzzleClue.SIZES.get(kind, Vector2(0.5, 0.4))
		var h := 1.35
		if kind == "sticky":
			h = rng.randf_range(1.25, 1.5)
		elif kind == "mural":
			h = 0.85
		var cl := PuzzleClue.make(cd, h)
		if not side_walls_free.is_empty() and rng.randf() < 0.5 and kind != "mural":
			var pair: Array = side_walls_free.pop_back()
			var w: Dictionary = pair[1]
			(pair[0]["clue_walls"] as Array).erase(w)
			cl.position = w["pos"] + Vector3(rng.randf_range(-0.4, 0.4), 0, 0)
			cl.rotation.y = w["rot"]
			pair[0]["has_clue"] = true   # в этой комнатке лампа всегда горит
		else:
			var sp := gen._wall_spot(c, pillars, used, false, size.x + 0.35)
			if not sp["ok"]:
				# Места на стенах не нашлось: вешаем рядом со станцией, на ту же стену,
				# по очереди с разных сторон, чтобы подсказки не легли друг на друга.
				sp = _beside_station(c, spot, float(def["width"]), size.x, beside_n, used)
				beside_n += 1
			var inward := 1.0 if sp["left"] else -1.0
			cl.position = Vector3(sp["x"] + inward * 0.01, 0, sp["z"])
			cl.rotation.y = PI * 0.5 if sp["left"] else -PI * 0.5
		c.add_child(cl)
		st.clues.append(cl)


## Запасное место для подсказки: на стене станции, рядом с ней.
## n-я подсказка — попеременно ближе к входу и ближе к выходу.
static func _beside_station(c: Chamber, spot: Dictionary, st_w: float, w: float, n: int, used: Dictionary) -> Dictionary:
	var left: bool = spot["left"]
	var step := st_w * 0.5 + 0.2 + w * 0.5 + int(n / 2) * (w + 0.12)
	var z: float = float(spot["z"]) + (step if n % 2 == 0 else -step)
	z = clampf(z, c.z_back + 0.4, c.z_front - 0.4)
	(used["L" if left else "R"] as Array).append([z - w * 0.5, z + w * 0.5])
	return {"left": left, "z": z, "x": c.x0 if left else c.x1, "ok": true}


## Логика комнаты-головоломки: выход заперт, пока станция не решена.
static func setup_logic(c: Chamber) -> void:
	var st: PuzzleStation = c.get_meta("pz_station", null)
	if st == null:
		c.objective = "OBJ_FIND_EXIT"
		return
	c.objective = "OBJ_PZ_" + PuzzleCatalog.type_name(st.type).to_upper()
	for d in c.exit_doors:
		d.set_locked(true)
		d.set_meta("lock_prompt", "ACT_LOCKED_PUZZLE")
	st.solved.connect(func():
		c.objective = "OBJ_PZ_DONE"
		c.objective_changed.emit(c.objective)
		c.get_tree().create_timer(1.1).timeout.connect(func():
			for d in c.exit_doors:
				if is_instance_valid(d):
					d.set_locked(false)
					Audio.play_3d("el_door_unlock", d.global_position + Vector3(0, 1.2, 0), c, 0.0)))
