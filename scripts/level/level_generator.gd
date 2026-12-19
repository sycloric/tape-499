class_name LevelGenerator
extends RefCounted
## Строит комнаты по одной, по мере продвижения игрока: цепочка вдоль -Z.
## Комната r ведёт к двери с номером r (0–499). Содержимое комнаты зависит
## только от её номера, так что после смерти комнаты те же самые.
## Виды комнат: обычная, большая, тёмная со щитком, щиток без предохранителя,
## выбор двери по подсказке, решётка с рычагом, замок с ключом, магазин.

const H := 2.9                ## Высота потолка.
const T := GeoBuilder.WALL_T
const DOOR_W := Door.WIDTH + 0.06
const DOOR_H := Door.HEIGHT
const LAMP_STEP := 3.0
const OSWALD := preload("res://assets/fonts/Oswald-Variable.ttf")

var rng := RandomNumberGenerator.new()
var level := 1                ## Совместимость: номер зоны + 1.
var mats := {}
var root: Node3D
var chambers: Array[Chamber] = []   ## Построенные комнаты по порядку.
var exit_trigger: Area3D
var start_room := 0

# Настройки производительности (берутся из Settings).
var light_step := 2
var shadow_step := 2
var menu_mode := false   ## Одна большая закрытая комната для фона меню.

var _planned := {}       ## номер → Chamber (спланирована, может быть не построена)
var _next_build := 0
var coop_layout := false
var _built := {}         ## номер → true
var _next_plan := 0
var _z := 0.0
var _prev_exit_x := 0.0
## Зоны перед дверями и проёмами текущей комнаты (x, z): туда не ставим ничего.
var _door_zones: Array[Rect2] = []


## Одна комната для фона меню.
func build(parent: Node3D, lvl: int) -> void:
	menu_mode = true
	level = lvl
	start(parent, 0)
	ensure(0)


func start(parent: Node3D, first_room: int) -> void:
	start_room = first_room
	coop_layout = Net.active
	_next_plan = first_room
	_next_build = first_room
	root = Node3D.new()
	root.name = "Level"
	parent.add_child(root)
	_read_quality()


## Строит комнаты до номера upto включительно (и планирует следующую).
func ensure(upto: int) -> Array[Chamber]:
	var made: Array[Chamber] = []
	var last := mini(upto, Game.TOTAL_DOORS - 1)
	if menu_mode:
		last = start_room
	var plan_to := last if menu_mode else mini(last + 1, Game.TOTAL_DOORS - 1)
	while _next_plan <= plan_to:
		_plan_room(_next_plan)
		_next_plan += 1
	for r in range(_next_build, last + 1):
		_next_build = r + 1
		if _built.has(r) or not _planned.has(r):
			continue
		var c: Chamber = _planned[r]
		_build_chamber(c)
		c.setup_logic()
		_built[r] = true
		chambers.append(c)
		made.append(c)
	return made


## Удаляет комнаты с номером меньше below (их уже не видно).
func prune(below: int) -> void:
	for c in chambers.duplicate():
		if c.index < below:
			chambers.erase(c)
			_planned.erase(c.index)
			_built.erase(c.index)
			c.queue_free()


func get_chamber(r: int) -> Chamber:
	return _planned.get(r) if _built.has(r) else null


func _read_quality() -> void:
	var density := Settings.light_density()
	light_step = 2 if density >= 0.99 else (3 if density >= 0.74 else 4)
	var q := int(Settings.get_value("quality"))
	if not Settings.shadows_enabled():
		shadow_step = 0
	elif q == Settings.Quality.ULTRA:
		shadow_step = 1
	elif q == Settings.Quality.HIGH or q == -2:
		shadow_step = 2
	else:
		shadow_step = 3


func _seed(r: int, salt: String) -> void:
	rng.seed = hash("liminal-%s-%d-%d" % [salt, r, Game.run_seed])


## Вид комнаты r. Первые комнаты учат по шагам, дальше — случайно.
func kind_for(r: int) -> Chamber.Kind:
	if menu_mode:
		return Chamber.Kind.PLAIN
	if r == Game.TOTAL_DOORS - 1:
		return Chamber.Kind.EXIT
	if Game.is_shop_room(r):
		return Chamber.Kind.SHOP
	if r == start_room:
		return Chamber.Kind.START
	var tutorial := [Chamber.Kind.PLAIN, Chamber.Kind.BREAKER, Chamber.Kind.GATE, Chamber.Kind.LOCKED, Chamber.Kind.CHOICE, Chamber.Kind.BIG, Chamber.Kind.FUSE, Chamber.Kind.PLAIN, Chamber.Kind.PUZZLE]
	if r >= 1 and r <= tutorial.size():
		return tutorial[r - 1]
	_seed(r, "kind")
	var weights := {
		Chamber.Kind.PLAIN: 28, Chamber.Kind.BIG: 14, Chamber.Kind.BREAKER: 10, Chamber.Kind.FUSE: 7,
		Chamber.Kind.CHOICE: 9, Chamber.Kind.GATE: 14, Chamber.Kind.LOCKED: 12,
		Chamber.Kind.PUZZLE: 18,
	}
	var total := 0
	for k in weights:
		total += weights[k]
	var pick := rng.randi_range(0, total - 1)
	for k in weights:
		pick -= weights[k]
		if pick < 0:
			return k
	return Chamber.Kind.PLAIN


func _plan_room(r: int) -> void:
	_seed(r, "plan")
	var c := Chamber.new()
	c.name = "Room%03d" % r
	c.kind = kind_for(r)
	c.index = r
	c.zone = Game.zone_of(r) if not menu_mode else rng.randi_range(0, 1)
	var w: float
	var d: float
	match c.kind:
		_ when menu_mode:
			w = 15.0; d = 22.0
		Chamber.Kind.START, Chamber.Kind.EXIT:
			w = 7.0; d = 7.0
		Chamber.Kind.SHOP:
			w = 9.0; d = 8.0
		Chamber.Kind.CHOICE:
			w = rng.randf_range(10.4, 12.6); d = rng.randf_range(9.0, 12.0)
		Chamber.Kind.BIG:
			w = rng.randf_range(15.0, 19.0); d = rng.randf_range(18.0, 24.0)
		_:
			w = rng.randf_range(8.6, 13.4); d = rng.randf_range(10.0, 16.0)
	var first := r == start_room
	# Комната сдвинута по X, но так, чтобы входная дверь в неё попадала.
	var lo := _prev_exit_x - w * 0.5 + 1.4
	var hi := _prev_exit_x + w * 0.5 - 1.4
	var cx := rng.randf_range(lo, hi) if not first else 0.0
	if c.kind == Chamber.Kind.SHOP:
		cx = _prev_exit_x   # магазин — по центру входа
	c.x0 = snappedf(cx - w * 0.5, 0.1)
	c.x1 = snappedf(cx + w * 0.5, 0.1)
	c.z_front = _z
	c.z_back = snappedf(_z - d, 0.1)
	c.entry_x = _prev_exit_x
	_z = c.z_back
	if c.kind == Chamber.Kind.CHOICE:
		var span := c.x1 - c.x0
		var xs := [snappedf(c.x0 + span * 0.2, 0.01), snappedf(c.x0 + span * 0.5, 0.01), snappedf(c.x0 + span * 0.8, 0.01)]
		var real_i := rng.randi_range(0, 2)
		c.set_meta("choice_xs", xs)
		c.set_meta("real_i", real_i)
		_prev_exit_x = xs[real_i]
	elif c.kind == Chamber.Kind.SHOP or c.kind == Chamber.Kind.EXIT:
		_prev_exit_x = snappedf(cx, 0.1)
	else:
		_prev_exit_x = snappedf(rng.randf_range(c.x0 + 1.4, c.x1 - 1.4), 0.1)
	c.set_meta("exit_x", _prev_exit_x)
	_planned[r] = c
	root.add_child(c)


# ------------------------------------------------------------ комната

func _build_chamber(c: Chamber) -> void:
	_seed(c.index, "build")
	mats = WorldMaterials.for_zone(c.zone)
	level = c.zone + 1
	var g := GeoBuilder.new()
	var prev: Chamber = _planned.get(c.index - 1) if c.index > start_room else null
	var next: Chamber = _planned.get(c.index + 1)
	var exit_x: float = c.get_meta("exit_x")
	var zf := c.z_front - T * 0.5
	var zb := c.z_back + T * 0.5
	var first := c.index == start_room

	# Пол и потолок (с заходом под толщину стен).
	g.flat("carpet", c.x0, c.z_back - T * 0.5, c.x1, c.z_front + T * 0.5, 0.0, true)
	g.flat("ceiling", c.x0, c.z_back - T * 0.5, c.x1, c.z_front + T * 0.5, H, false)
	g.collider(Vector3((c.x0 + c.x1) * 0.5, -0.25, (c.z_front + c.z_back) * 0.5), Vector3(c.x1 - c.x0 + 1.0, 0.5, c.z_front - c.z_back + 1.0))
	g.collider(Vector3((c.x0 + c.x1) * 0.5, H + 0.25, (c.z_front + c.z_back) * 0.5), Vector3(c.x1 - c.x0 + 1.0, 0.5, c.z_front - c.z_back + 1.0))

	# Боковые стены (с проёмами в боковые комнатки, см. PuzzleRooms).
	var side_rooms := [] if menu_mode else PuzzleRooms.plan_side_rooms(c)
	PuzzleRooms.side_walls(g, c, side_rooms)

	# Передняя стена (со стороны входа): лицо смотрит в эту комнату (-Z).
	var front_holes := []
	if not first and not menu_mode:
		front_holes.append([c.entry_x, DOOR_W, DOOR_H])
	g.wall_x_with_holes("wall", c.x0, c.x1, zf, H, -1.0, front_holes)
	if first or menu_mode:
		g.collider(Vector3((c.x0 + c.x1) * 0.5, H * 0.5, c.z_front + T * 0.5), Vector3(c.x1 - c.x0 + 2 * T, H, T))

	# Задняя стена: двери дальше.
	var back_doors := []  # [x, fake]
	if menu_mode:
		pass
	elif c.kind == Chamber.Kind.CHOICE:
		var xs: Array = c.get_meta("choice_xs")
		var real_i: int = c.get_meta("real_i")
		for k in 3:
			back_doors.append([xs[k], k != real_i])
	else:
		back_doors.append([exit_x, false])

	var back_holes := []
	for bd in back_doors:
		back_holes.append([bd[0], DOOR_W, DOOR_H])
	g.wall_x_with_holes("wall", c.x0, c.x1, zb, H, 1.0, back_holes)
	for bd in back_doors:
		g.hole_jambs("wall", bd[0], DOOR_W, DOOR_H, c.z_back)

	# Коллизия задней стены: проёмы у всех дверей. За ложной дверью — тонкая
	# стенка позади полотна: дверь можно открыть (за ней Подменыш), но пройти нельзя.
	var real_holes := []
	for bd in back_doors:
		real_holes.append(bd[0])
		if bd[1]:
			g.collider(Vector3(bd[0], DOOR_H * 0.5, c.z_back - T * 0.5 - 0.03), Vector3(DOOR_W, DOOR_H, 0.06))
	var wx0 := minf(c.x0, next.x0 if next else c.x0) - T
	var wx1 := maxf(c.x1, next.x1 if next else c.x1) + T
	_wall_collision(g, wx0, wx1, c.z_back, real_holes)

	# Двери.
	var door_no := "%03d" % c.index
	for bd in back_doors:
		var door := Door.new()
		door.is_exit = c.kind == Chamber.Kind.EXIT
		door.number = door_no
		door.fake = bd[1]
		door.position = Vector3(bd[0], 0, c.z_back)
		c.add_child(door)
		c.exit_doors.append(door)
		if bd[1]:
			# За ложной дверью — пустота.
			g.wall("dark", Vector2(bd[0] - DOOR_W * 0.5, c.z_back - T * 0.5 + 0.012), Vector2(bd[0] + DOOR_W * 0.5, c.z_back - T * 0.5 + 0.012), 0.0, DOOR_H, Vector3.BACK)
	if c.kind == Chamber.Kind.EXIT:
		_build_exit_void(g, c, exit_x)
	if prev and not prev.exit_doors.is_empty():
		var real := prev.exit_doors.filter(func(d: Door): return not d.fake)
		if not real.is_empty():
			c.entry_door = real[0]

	# Наполнение: колонны, перегородки, мебель, загадка.
	var keep_clear: Array = [Vector3(c.entry_x, 0, c.z_front)]
	for bd in back_doors:
		keep_clear.append(Vector3(bd[0], 0, c.z_back))
	_door_zones.clear()
	if not first:
		_door_zones.append(Rect2(c.entry_x - 1.0, c.z_front - 1.7, 2.0, 1.7))
	for bd in back_doors:
		_door_zones.append(Rect2(bd[0] - 1.0, c.z_back, 2.0, 1.9))
	for sr in side_rooms:
		var sx: float = c.x0 if sr["left"] else c.x1 - 1.6
		_door_zones.append(Rect2(sx, sr["zc"] - 1.0, 1.6, 2.0))
	var pillars: Array = []
	var used := {"L": [], "R": []}  # занятые участки боковых стен [z0, z1]
	PuzzleRooms.reserve(used, keep_clear, c, side_rooms)
	var plain := c.kind != Chamber.Kind.START and c.kind != Chamber.Kind.EXIT and c.kind != Chamber.Kind.SHOP
	if plain:
		_add_partition(g, c, keep_clear, used)
		pillars = _add_pillars(g, c, keep_clear, used)
	match c.kind:
		Chamber.Kind.BREAKER, Chamber.Kind.FUSE:
			_add_breaker(c, pillars, used)
			if c.kind == Chamber.Kind.FUSE:
				_add_fuse(g, c, pillars, keep_clear, used)
			_add_emergency_light(c)
		Chamber.Kind.CHOICE:
			_add_clue(c, pillars, used)
		Chamber.Kind.GATE:
			_add_gate(c, pillars, used)
		Chamber.Kind.LOCKED:
			c.exit_doors[0].set_padlocked(true)
		Chamber.Kind.SHOP:
			_add_shop(c)
		Chamber.Kind.PUZZLE:
			PuzzleRooms.add_puzzle(self, c, pillars, used, side_rooms)
			_add_boxes(g, c, keep_clear, used, rng.randi_range(0, 1))
		Chamber.Kind.START:
			_add_boxes(g, c, keep_clear, used, 1)
		_:
			_add_boxes(g, c, keep_clear, used, rng.randi_range(0, 2))
	if plain and not menu_mode:
		_add_furniture(c, pillars, used, keep_clear)
	elif c.kind == Chamber.Kind.START and not menu_mode:
		_add_furniture(c, pillars, used, keep_clear, 1, 1)
	# Каждая вторая комната — 2–3 шкафа (в одном шкафу прячется только один игрок).
	if not menu_mode and not first and not c.is_safe() and c.index % 2 == 0:
		_add_wardrobes(c, pillars, used, (4 if coop_layout else rng.randi_range(2, 3)) - c.wardrobes.size())

	_add_lamps(c, pillars)
	PuzzleRooms.build_side_rooms(self, g, c, side_rooms)
	g.commit(c, mats, Settings.shadows_enabled())


func _wall_collision(g: GeoBuilder, x0: float, x1: float, z: float, holes: Array) -> void:
	var hs := holes.duplicate()
	hs.sort()
	var cur := x0
	for hx in hs:
		var a: float = hx - DOOR_W * 0.5
		if a > cur:
			g.collider(Vector3((cur + a) * 0.5, H * 0.5, z), Vector3(a - cur, H, T))
		g.collider(Vector3(hx, (DOOR_H + H) * 0.5, z), Vector3(DOOR_W, H - DOOR_H, T))
		cur = hx + DOOR_W * 0.5
	if x1 > cur:
		g.collider(Vector3((cur + x1) * 0.5, H * 0.5, z), Vector3(x1 - cur, H, T))


## За последней дверью — короткий чёрный коридор и триггер конца игры.
func _build_exit_void(g: GeoBuilder, c: Chamber, x: float) -> void:
	var z0 := c.z_back - T * 0.5
	var z1 := z0 - 4.0
	var hw := DOOR_W * 0.5
	g.flat("dark", x - hw, z1, x + hw, z0, 0.0, true)
	g.flat("dark", x - hw, z1, x + hw, z0, DOOR_H, false)
	g.wall("dark", Vector2(x - hw, z0), Vector2(x - hw, z1), 0.0, DOOR_H, Vector3.RIGHT)
	g.wall("dark", Vector2(x + hw, z1), Vector2(x + hw, z0), 0.0, DOOR_H, Vector3.LEFT)
	g.wall("dark", Vector2(x - hw, z1), Vector2(x + hw, z1), 0.0, DOOR_H, Vector3.BACK)
	g.collider(Vector3(x, -0.25, (z0 + z1) * 0.5), Vector3(DOOR_W + 0.4, 0.5, 4.0))
	g.collider(Vector3(x - hw - 0.1, 1.2, (z0 + z1) * 0.5), Vector3(0.2, 2.4, 4.0))
	g.collider(Vector3(x + hw + 0.1, 1.2, (z0 + z1) * 0.5), Vector3(0.2, 2.4, 4.0))
	g.collider(Vector3(x, 1.2, z1 - 0.1), Vector3(DOOR_W + 0.4, 2.4, 0.2))
	exit_trigger = Area3D.new()
	exit_trigger.name = "ExitTrigger"
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(DOOR_W, 2.0, 1.0)
	cs.shape = sh
	exit_trigger.add_child(cs)
	exit_trigger.position = Vector3(x, 1.0, z0 - 1.4)
	c.add_child(exit_trigger)


func _clear(p: Vector3, keep: Array, r := 2.0) -> bool:
	for k in keep:
		if Vector2(p.x - k.x, p.z - k.z).length() < r:
			return false
	return true


## Свободен ли участок боковой стены (сторона "L"/"R") от z0 до z1.
func _wall_free(used: Dictionary, side: String, z0: float, z1: float) -> bool:
	for seg in used[side]:
		if z0 < seg[1] and z1 > seg[0]:
			return false
	return true


func _wall_take(used: Dictionary, side: String, z0: float, z1: float) -> void:
	used[side].append([z0, z1])


## Перегородка от боковой стены внутрь комнаты (не перекрывает проход).
func _add_partition(g: GeoBuilder, c: Chamber, keep: Array, used: Dictionary) -> void:
	if rng.randf() > 0.7 or c.kind == Chamber.Kind.CHOICE:
		return
	var w := c.x1 - c.x0
	var depth := c.z_front - c.z_back
	if depth < 9.0:
		return
	var z := snappedf(rng.randf_range(c.z_back + 3.5, c.z_front - 3.5), 0.1)
	var len := w * rng.randf_range(0.35, 0.5)
	var left := rng.randf() < 0.5
	var xa := c.x0 if left else c.x1 - len
	var xb := c.x0 + len if left else c.x1
	# Не загораживаем двери.
	for k in keep:
		if absf(k.z - z) < 2.2 and k.x > xa - 1.0 and k.x < xb + 1.0:
			return
	var hz := 0.1
	g.wall("wall", Vector2(xa, z + hz), Vector2(xb, z + hz), 0.0, H, Vector3.BACK)
	g.wall("wall", Vector2(xb, z - hz), Vector2(xa, z - hz), 0.0, H, Vector3.FORWARD)
	var tip := xb if left else xa
	var n := Vector3.RIGHT if left else Vector3.LEFT
	if left:
		g.wall("wall", Vector2(tip, z + hz), Vector2(tip, z - hz), 0.0, H, n)
	else:
		g.wall("wall", Vector2(tip, z - hz), Vector2(tip, z + hz), 0.0, H, n)
	g.collider(Vector3((xa + xb) * 0.5, H * 0.5, z), Vector3(xb - xa, H, 0.2))
	keep.append(Vector3(tip, 0, z))
	used["partition"] = [xa, xb, z]
	_wall_take(used, "L" if left else "R", z - 1.0, z + 1.0)


func _add_pillars(g: GeoBuilder, c: Chamber, keep: Array, used: Dictionary) -> Array:
	var out := []
	var step := 3.3
	var x := c.x0 + rng.randf_range(2.0, 2.6)
	var part: Array = used.get("partition", [])
	var chance := 0.5 if c.kind == Chamber.Kind.BIG else 0.42
	while x < c.x1 - 1.8:
		var z := c.z_front - rng.randf_range(2.4, 3.0)
		while z > c.z_back + 1.6:
			var p := Vector3(x + rng.randf_range(-0.4, 0.4), 0, z + rng.randf_range(-0.4, 0.4))
			var ok := rng.randf() < chance and _clear(p, keep, 2.0)
			if c.index % 2 == 0 and minf(p.x-c.x0, c.x1-p.x) < 2.25:
				ok = false
			if ok and not part.is_empty():
				if absf(p.z - part[2]) < 1.3 and p.x > part[0] - 1.2 and p.x < part[1] + 1.2:
					ok = false
			if ok:
				var s := rng.randf_range(0.6, 0.9)
				g.box("wall", Vector3(p.x, H * 0.5, p.z), Vector3(s, H, s))
				g.collider(Vector3(p.x, H * 0.5, p.z), Vector3(s, H, s))
				out.append(Vector3(p.x, s, p.z))
			z -= step
		x += step
	return out


## Свободное место на боковой стене длиной size (по Z).
func _wall_spot(c: Chamber, pillars: Array, used: Dictionary, far_half: bool, size := 1.2) -> Dictionary:
	for attempt in 40:
		var left := rng.randf() < 0.5
		var side := "L" if left else "R"
		var zmin := c.z_back + 1.0 + size * 0.5
		var zmax := c.z_front - 1.4 - size * 0.5
		if far_half:
			zmax = minf(zmax, (c.z_front + c.z_back) * 0.5)
		if zmax <= zmin:
			continue
		var z := rng.randf_range(zmin, zmax)
		var x := c.x0 if left else c.x1
		var ok := _wall_free(used, side, z - size * 0.5, z + size * 0.5)
		var depth_x := 1.76 if size >= 1.4 else 1.15
		if ok and blocks_door(Rect2(x if left else x - depth_x, z - size * 0.5, depth_x, size)):
			ok = false
		for p in pillars:
			if absf(p.z - z) < size * 0.5 + 0.6 and absf(p.x - x) < depth_x + p.y * 0.5:
				ok = false
		if ok:
			_wall_take(used, side, z - size * 0.5, z + size * 0.5)
			return {"left": left, "z": z, "x": x, "ok": true}
	# Случайно места не нашлось — проходим стены по порядку с мелким шагом.
	var zlo := c.z_back + 1.0 + size * 0.5
	var zhi := c.z_front - 1.4 - size * 0.5
	var zz := zhi
	while zz >= zlo:
		for left in [true, false]:
			var side := "L" if left else "R"
			var x := c.x0 if left else c.x1
			var reach := 1.76 if size >= 1.4 else 1.15
			var free := _wall_free(used, side, zz - size * 0.5, zz + size * 0.5)
			for p in pillars:
				if absf(p.z-zz) < size*0.5+0.6 and absf(p.x-x) < reach+p.y*0.5:
					free = false
			if free and not blocks_door(Rect2(x if left else x - reach, zz - size * 0.5, reach, size)):
				_wall_take(used, side, zz - size * 0.5, zz + size * 0.5)
				return {"left": left, "z": zz, "x": x, "ok": true}
		zz -= 0.25
	return {"left": true, "z": (c.z_front + c.z_back) * 0.5, "x": c.x0, "ok": false}


## Загораживает ли прямоугольник (x, z) проход к двери или проёму.
func blocks_door(r: Rect2) -> bool:
	for zr in _door_zones:
		if zr.intersects(r):
			return true
	return false


func _add_breaker(c: Chamber, pillars: Array, used: Dictionary) -> void:
	var s := _wall_spot(c, pillars, used, true, 1.2)
	var b := Breaker.new()
	b.position = Vector3(s["x"], 0, s["z"])
	b.rotation.y = PI * 0.5 if s["left"] else -PI * 0.5
	c.add_child(b)
	c.breaker = b


func _add_fuse(g: GeoBuilder, c: Chamber, pillars: Array, keep: Array, used: Dictionary) -> void:
	# Ящик в углу или у колонны, на нём предохранитель.
	var cands := []
	for p in pillars:
		cands.append(Vector3(p.x + (p.y * 0.5 + 0.34) * (1.0 if p.x < (c.x0+c.x1)*0.5 else -1.0), 0, p.z))
	cands.append(Vector3(c.x0 + 0.6, 0, c.z_back + 0.7))
	cands.append(Vector3(c.x1 - 0.6, 0, c.z_back + 0.7))
	cands.append(Vector3(c.x0 + 0.6, 0, (c.z_front + c.z_back) * 0.5))
	# Перемешиваем своим генератором (повторяемость комнаты).
	for i in range(cands.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = cands[i]
		cands[i] = cands[j]
		cands[j] = tmp
	var spot := Vector3((c.x0 + c.x1) * 0.5 + 1.2, 0, (c.z_front + c.z_back) * 0.5)
	var found := false
	for cand in cands.duplicate():
		var side := "L" if cand.x < (c.x0+c.x1)*0.5 else "R"
		if minf(cand.x-c.x0,c.x1-cand.x)<2.1 and not _wall_free(used,side,cand.z-0.6,cand.z+0.6):
			cands.erase(cand)
			continue
		if _clear(cand, keep, 1.8) and cand.distance_to(c.breaker.position) > 4.0 and not blocks_door(Rect2(cand.x - 0.4, cand.z - 0.4, 0.8, 0.8)):
			spot = cand
			found = true
			break
	if not found:
		for cand in cands:
			if not blocks_door(Rect2(cand.x - 0.4, cand.z - 0.4, 0.8, 0.8)):
				spot = cand
				break
	if spot.x-c.x0<2.1 or c.x1-spot.x<2.1:
		_wall_take(used,"L" if spot.x-c.x0<2.1 else "R",spot.z-0.6,spot.z+0.6)
	keep.append(spot)
	var size := Vector3(0.55, 0.45, 0.45)
	crate(c, Vector3(spot.x, size.y * 0.5, spot.z), size)
	g.collider(Vector3(spot.x, size.y * 0.5, spot.z), size)
	var f := FusePickup.new()
	f.position = Vector3(spot.x, size.y + 0.04, spot.z)
	c.add_child(f)


## Картонная коробка из Blender (модель — единичный куб, растягиваем до size).
## center — середина коробки, как у g.box().
static func crate(parent: Node3D, center: Vector3, size: Vector3, open_top := false, yaw := 0.0) -> void:
	var m := Models.make("crate_open" if open_top else "crate_closed")
	m.position = Vector3(center.x, center.y - size.y * 0.5, center.z)
	m.rotation.y = yaw
	m.scale = size
	parent.add_child(m)


func _add_boxes(g: GeoBuilder, c: Chamber, keep: Array, used: Dictionary, count: int) -> void:
	for i in count:
		if c.kind == Chamber.Kind.CHOICE:
			return
		var left := rng.randf() < 0.5
		var p := Vector3((c.x0 + 0.45) if left else (c.x1 - 0.45), 0, rng.randf_range(c.z_back + 1.0, c.z_front - 1.0))
		if not _clear(p, keep, 1.8) or blocks_door(Rect2(p.x - 0.45, p.z - 0.45, 0.9, 0.9)):
			continue
		var side := "L" if left else "R"
		if not _wall_free(used, side, p.z - 0.5, p.z + 0.5):
			continue
		_wall_take(used, side, p.z - 0.5, p.z + 0.5)
		keep.append(p)
		var size := Vector3(rng.randf_range(0.4, 0.7), rng.randf_range(0.3, 0.6), rng.randf_range(0.4, 0.7))
		crate(c, Vector3(p.x, size.y * 0.5, p.z), size, rng.randf() < 0.3, rng.randf_range(-0.12, 0.12))
		g.collider(Vector3(p.x, size.y * 0.5, p.z), size)
		if rng.randf() < 0.4:
			var s2 := size * Vector3(0.8, 0.8, 0.8)
			var top := Vector3(p.x + rng.randf_range(-0.05, 0.05), size.y + s2.y * 0.5, p.z)
			crate(c, top, s2, false, rng.randf_range(-0.25, 0.25))
			g.collider(top, s2)


## Решётка на выходной двери и рычаг на стене.
func _add_gate(c: Chamber, pillars: Array, used: Dictionary) -> void:
	var door: Door = c.exit_doors[0]
	var gate := Gate.new()
	gate.position = Vector3(door.position.x, 0, c.z_back + T * 0.5 + 0.06)
	c.add_child(gate)
	door.gate = gate
	c.gate = gate
	var s := _wall_spot(c, pillars, used, false, 0.8)
	var lever := GateLever.new()
	var inward := 1.0 if s["left"] else -1.0
	lever.position = Vector3(s["x"] + inward * 0.02, 0, s["z"])
	lever.rotation.y = PI * 0.5 if s["left"] else -PI * 0.5
	c.add_child(lever)
	c.lever = lever


## Лавка Отто стоит у левой стены лицом в комнату, проход от входа к выходу
## свободен. У правой стены — хлам: ящики, чемоданы, напольные часы.
func _add_shop(c: Chamber) -> void:
	var zc := (c.z_front + c.z_back) * 0.5
	var shop := ShopStand.new()
	shop.rng.seed = hash("liminal-shop-%d-%d" % [c.index, Game.run_seed])
	shop.position = Vector3(c.x0 + 1.4, 0, zc)
	shop.rotation.y = PI * 0.5
	c.add_child(shop)
	var junk := Models.make("shop_junk")
	junk.position = Vector3(c.x1 - 0.28, 0, zc - 0.2)
	junk.rotation.y = -PI * 0.5
	c.add_child(junk)
	var body := StaticBody3D.new()
	for b in [[Vector3(1.95, 1.0, 0.62), Vector3(0.1, 0.5, 0.0)], [Vector3(0.46, 2.05, 0.36), Vector3(1.45, 1.02, -0.05)]]:
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = b[0]
		cs.shape = sh
		cs.position = b[1]
		body.add_child(cs)
	junk.add_child(body)


## Шкафы и тумбочки вдоль боковых стен. В тумбочках — монеты и вещи,
## а в комнате с замком в одной из них обязательно лежит ключ.
func _add_furniture(c: Chamber, pillars: Array, used: Dictionary, keep: Array, wardrobes := -1, stands := -1) -> void:
	var big := c.kind == Chamber.Kind.BIG
	if wardrobes < 0:
		wardrobes = rng.randi_range(3, 4) if big else rng.randi_range(1, 3)
	if c.index % 2 == 0 and not c.is_safe() and c.index > 0:
		wardrobes = maxi(4 if coop_layout and c.kind != Chamber.Kind.LOCKED else 2, wardrobes)
	if stands < 0:
		stands = rng.randi_range(3, 5) if big else rng.randi_range(1, 3)
	if c.kind == Chamber.Kind.LOCKED:
		stands = maxi(stands, 2)
	for i in wardrobes:
		var s := _wall_spot(c, pillars, used, false, Wardrobe.W + 0.3)
		if not s["ok"]:
			break
		var wd := Wardrobe.new()
		var inward := 1.0 if s["left"] else -1.0
		wd.position = Vector3(s["x"] + inward * (Wardrobe.D * 0.5 + 0.02), 0, s["z"])
		wd.rotation.y = PI * 0.5 if s["left"] else -PI * 0.5
		c.add_child(wd)
		c.wardrobes.append(wd)
	var zone := c.zone
	for i in stands:
		var s := _wall_spot(c, pillars, used, false, Nightstand.W + 0.25)
		if not s["ok"]:
			break
		var ns := Nightstand.new()
		var inward := 1.0 if s["left"] else -1.0
		ns.position = Vector3(s["x"] + inward * (Nightstand.D * 0.5 + 0.02), 0, s["z"])
		ns.rotation.y = PI * 0.5 if s["left"] else -PI * 0.5
		ns.locked = rng.randf() < 0.22 and c.index > 3 and not (i == 0 and c.kind == Chamber.Kind.LOCKED)
		for d in 2:
			ns.contents[d] = _roll_loot(ns.locked, zone)
		c.add_child(ns)
		c.nightstands.append(ns)
	# Ключ для запертой двери — в незапертой тумбочке.
	if c.kind == Chamber.Kind.LOCKED:
		var open_ones := c.nightstands.filter(func(n: Nightstand): return not n.locked)
		if open_ones.is_empty() and not c.nightstands.is_empty():
			c.nightstands[0].locked = false
			open_ones = [c.nightstands[0]]
		if not open_ones.is_empty():
			var ns: Nightstand = open_ones[rng.randi_range(0, open_ones.size() - 1)]
			var d := rng.randi_range(0, 1)
			ns.contents[d] = [{"id": "key", "amount": 1}]


## Добавляет до count шкафов вдоль боковых стен (сколько поместится).
func _add_wardrobes(c: Chamber, pillars: Array, used: Dictionary, count: int) -> void:
	for i in count:
		var s := _wall_spot(c, pillars, used, false, Wardrobe.W + 0.3)
		if not s["ok"]:
			return
		var wd := Wardrobe.new()
		var inward := 1.0 if s["left"] else -1.0
		wd.position = Vector3(s["x"] + inward * (Wardrobe.D * 0.5 + 0.02), 0, s["z"])
		wd.rotation.y = PI * 0.5 if s["left"] else -PI * 0.5
		c.add_child(wd)
		c.wardrobes.append(wd)


func _roll_loot(locked: bool, zone: int) -> Array:
	var out := []
	var r := rng.randf()
	var money_chance := 0.55 if locked else 0.26
	if r < money_chance:
		var lo := 5 if locked else 2
		var hi := (14 if locked else 8) + zone * 2
		out.append({"id": "money", "amount": rng.randi_range(lo, hi)})
	r = rng.randf()
	if r < (0.12 if locked else 0.05):
		out.append({"id": "battery", "amount": 1})
	elif r < (0.2 if locked else 0.085):
		out.append({"id": "vitamins", "amount": 1})
	elif r < (0.27 if locked else 0.105):
		out.append({"id": "lockpick", "amount": 1})
	return out


func _add_emergency_light(c: Chamber) -> void:
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.12, 0.06)
	l.light_energy = 0.5
	l.omni_range = 4.5
	l.position = Vector3(c.entry_x, DOOR_H + 0.4, c.z_front - 0.4)
	c.add_child(l)
	var m := StandardMaterial3D.new()
	m.emission_enabled = true
	m.emission = Color(1.0, 0.1, 0.05)
	m.emission_energy_multiplier = 4.0
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.3, 0.1, 0.06)
	mi.mesh = bm
	mi.material_override = m
	mi.position = Vector3(c.entry_x, DOOR_H + 0.45, c.z_front - T * 0.5 - 0.03)
	c.add_child(mi)


## Подсказка к выбору двери: лист на стене. Выбирается так, чтобы
## подходил ровно один код на табличке двери.
func _add_clue(c: Chamber, pillars: Array, used: Dictionary) -> void:
	var doors := c.exit_doors
	var real: Door = doors.filter(func(d: Door): return not d.fake)[0]
	var text := ""
	var kind := rng.randi_range(0, 5)
	var nums := []
	for attempt in 100:
		nums = []
		for d in doors:
			nums.append(rng.randi_range(100, 999))
		var ri := doors.find(real)
		var ok := true
		match kind:
			0: # сумма
				var a := rng.randi_range(40, nums[ri] - 40) if nums[ri] > 90 else 50
				text = tr("CLUE_SUM_FMT") % [a, nums[ri] - a]
			1: # разность
				var b := rng.randi_range(10, 400)
				text = tr("CLUE_DIFF_FMT") % [nums[ri] + b, b]
			2: # чётная
				for k in nums.size():
					if (nums[k] % 2 == 0) != (k == ri):
						nums[k] += 1
				text = tr("CLUE_EVEN")
			3: # нечётная
				for k in nums.size():
					if (nums[k] % 2 == 1) != (k == ri):
						nums[k] += 1
				text = tr("CLUE_ODD")
			4: # самая большая / маленькая
				var mx: int = nums.max()
				var mn: int = nums.min()
				if rng.randf() < 0.5:
					ok = nums[ri] == mx and nums.count(mx) == 1
					text = tr("CLUE_MAX")
				else:
					ok = nums[ri] == mn and nums.count(mn) == 1
					text = tr("CLUE_MIN")
			5: # сумма цифр
				var ds := func(n: int) -> int: return n / 100 + (n / 10) % 10 + n % 10
				var target: int = ds.call(nums[ri])
				for k in nums.size():
					if k != ri and ds.call(nums[k]) == target:
						ok = false
				text = tr("CLUE_DIGITS_FMT") % target
		var uniq := {}
		for n in nums:
			uniq[n] = true
		if uniq.size() != nums.size():
			ok = false
		for n in nums:
			if n < 100 or n > 999:
				ok = false
		if ok:
			break
	for k in doors.size():
		doors[k].set_code(str(nums[k]))

	var s := _wall_spot(c, pillars, used, false, 1.0)
	var paper := Node3D.new()
	paper.position = Vector3(s["x"], 0, s["z"])
	paper.rotation.y = PI * 0.5 if s["left"] else -PI * 0.5
	c.add_child(paper)
	var sheet := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.62, 0.44)
	sheet.mesh = qm
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color(0.86, 0.83, 0.72)
	pm.roughness = 0.9
	sheet.material_override = pm
	sheet.position = Vector3(0, 1.55, 0.012)
	sheet.rotation.z = rng.randf_range(-0.05, 0.05)
	paper.add_child(sheet)
	var lbl := Label3D.new()
	lbl.text = text
	lbl.font = OSWALD
	lbl.font_size = 44
	lbl.pixel_size = 0.0011
	lbl.width = 520
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.modulate = Color(0.12, 0.08, 0.06)
	lbl.outline_size = 0
	lbl.shaded = true
	lbl.position = Vector3(0, 1.55, 0.016)
	lbl.rotation.z = sheet.rotation.z
	paper.add_child(lbl)
	var scrawl := Label3D.new()
	scrawl.text = "?"
	scrawl.font = OSWALD
	scrawl.font_size = 120
	scrawl.pixel_size = 0.0018
	scrawl.modulate = Color(0.55, 0.06, 0.04)
	scrawl.outline_size = 0
	scrawl.shaded = true
	scrawl.position = Vector3(0.42, 1.85, 0.013)
	scrawl.rotation.z = -0.25
	paper.add_child(scrawl)
	var spot := OmniLight3D.new()
	spot.light_energy = 0.4
	spot.omni_range = 2.0
	spot.light_color = Color(1.0, 0.95, 0.8)
	spot.position = Vector3(0, 1.8, 0.6)
	paper.add_child(spot)


func _add_lamps(c: Chamber, pillars: Array) -> void:
	var on := c.kind != Chamber.Kind.BREAKER and c.kind != Chamber.Kind.FUSE
	var count := 0
	var lit := 0
	var col: Color = mats["light_color"]
	var broken_chance: float = mats.get("broken", 0.08)
	var z := c.z_front - 1.6
	var row := 0
	# В большой комнате лампы реже, чтобы не тормозило.
	var step := LAMP_STEP * (1.35 if c.kind == Chamber.Kind.BIG else 1.0)
	var lstep := light_step + (1 if c.kind == Chamber.Kind.BIG else 0)
	while z > c.z_back + 1.0:
		var x := c.x0 + 1.5 + (0.0 if row % 2 == 0 else 0.4)
		while x < c.x1 - 0.9:
			var blocked := false
			for p in pillars:
				if absf(p.x - x) < 1.0 and absf(p.z - z) < 0.7:
					blocked = true
			if not blocked:
				var lamp := Lamp.new()
				lamp.position = Vector3(x, H - 0.005, z)
				c.add_child(lamp)
				var with_light := count % lstep == 0
				var shadow := false
				if with_light:
					shadow = shadow_step > 0 and lit % shadow_step == 0
					lit += 1
				lamp.setup(col, with_light, shadow, on, rng.randf() * 100.0)
				if on and rng.randf() < broken_chance:
					lamp.broken = true
				c.lamps.append(lamp)
				count += 1
			x += step
		z -= step
		row += 1
