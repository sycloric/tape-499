class_name PuzzleCatalog
extends RefCounted
## Какие головоломки в какой зоне, их сложность, параметры и подсказки.
## Всё строится из номера комнаты, поэтому после смерти комната та же.

enum Type { KEYPAD, LIGHTS, WIRES, VALVES, SAFE, BELLS, PULSE, DOSAGE, RUNES, PIPES }

const NAMES := ["keypad", "lights", "wires", "valves", "safe", "bells", "pulse", "dosage", "runes", "pipes"]

## Свои головоломки у каждой зоны (офисы, склад, отель, больница, глубина).
## Изредка попадается головоломка соседней зоны, чтобы не приедалось.
const ZONE_POOLS := [
	[Type.KEYPAD, Type.LIGHTS],
	[Type.WIRES, Type.VALVES, Type.PIPES],
	[Type.SAFE, Type.BELLS],
	[Type.PULSE, Type.DOSAGE],
	[Type.RUNES, Type.PIPES, Type.WIRES],
]

## Станции: модель, где стоит (стена/пол), ширина у стены, зона нажатия,
## лампочка состояния. Координаты локальные: +Z смотрит в комнату.
const STATIONS := {
	Type.KEYPAD: {"model": "pz_keypad", "width": 0.5, "box": [Vector3(0.3, 0.42, 0.1), Vector3(0, 1.4, 0.05)], "led": Vector3(0.1, 1.58, 0.075)},
	Type.LIGHTS: {"model": "pz_switchboard", "width": 0.9, "box": [Vector3(0.72, 0.62, 0.14), Vector3(0, 1.4, 0.07)], "led": Vector3(0.3, 1.66, 0.13)},
	Type.WIRES: {"model": "pz_wirebox", "width": 0.8, "box": [Vector3(0.62, 0.72, 0.2), Vector3(0, 1.35, 0.1)], "led": Vector3(0.24, 1.66, 0.19)},
	Type.VALVES: {"model": "pz_valves", "width": 1.8, "box": [Vector3(1.5, 1.2, 0.35), Vector3(0, 1.2, 0.17)], "led": Vector3(0, 1.88, 0.12)},
	Type.SAFE: {"model": "pz_safe", "width": 0.8, "box": [Vector3(0.62, 0.74, 0.56), Vector3(0, 0.37, 0.28)], "led": Vector3(0.22, 0.66, 0.565), "loot": Vector3(0, 0.12, 0.26)},
	Type.BELLS: {"model": "pz_bells", "width": 1.5, "box": [Vector3(1.4, 1.1, 0.6), Vector3(0, 0.55, 0.3)], "led": Vector3(0.6, 1.08, 0.5)},
	Type.PULSE: {"model": "pz_ecg", "width": 0.8, "box": [Vector3(0.6, 1.4, 0.5), Vector3(0, 0.7, 0.28)], "led": Vector3(0.22, 1.32, 0.42)},
	Type.DOSAGE: {"model": "pz_medcab", "width": 0.8, "box": [Vector3(0.66, 0.8, 0.22), Vector3(0, 1.4, 0.11)], "led": Vector3(0.26, 1.84, 0.2), "loot": Vector3(0, 1.21, 0.08)},
	Type.RUNES: {"model": "pz_runes", "width": 1.5, "box": [Vector3(1.3, 1.3, 0.2), Vector3(0, 1.45, 0.1)], "led": Vector3(0, 2.2, 0.15)},
	Type.PIPES: {"model": "pz_pipes", "width": 1.2, "box": [Vector3(1.0, 0.9, 0.2), Vector3(0, 1.35, 0.1)], "led": Vector3(0.42, 1.86, 0.17)},
}


static func _tr(k: String) -> String:
	return String(TranslationServer.translate(k))


static func type_name(t: int) -> String:
	return NAMES[t]


## Сложность 0..4: зона + вторая половина зоны чуть сложнее.
static func difficulty(room: int) -> int:
	var zone := clampi(room / 100, 0, 4)
	return clampi(zone + (1 if room % 100 >= 60 else 0), 0, 4)


static func pick_type(zone: int, rng: RandomNumberGenerator) -> int:
	var pool: Array = ZONE_POOLS[clampi(zone, 0, ZONE_POOLS.size() - 1)]
	if zone > 0 and rng.randf() < 0.18:
		pool = ZONE_POOLS[zone - 1]
	return pool[rng.randi_range(0, pool.size() - 1)]


static func make_overlay(t: int) -> PuzzleOverlay:
	match t:
		Type.KEYPAD: return PzKeypad.new()
		Type.LIGHTS: return PzLights.new()
		Type.WIRES: return PzWires.new()
		Type.VALVES: return PzValves.new()
		Type.SAFE: return PzSafe.new()
		Type.BELLS: return PzBells.new()
		Type.PULSE: return PzPulse.new()
		Type.DOSAGE: return PzDosage.new()
		Type.RUNES: return PzRunes.new()
		Type.PIPES: return PzPipes.new()
	return PzKeypad.new()


static func _shuffle(a: Array, rng: RandomNumberGenerator) -> Array:
	var b := a.duplicate()
	for i in range(b.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = b[i]
		b[i] = b[j]
		b[j] = tmp
	return b


## Параметры головоломки и подсказки к ней.
## Возвращает {"params": {...}, "clues": [словарь подсказки, …]}.
static func generate(t: int, diff: int, rng: RandomNumberGenerator) -> Dictionary:
	var p := {}
	var clues := []
	match t:
		Type.KEYPAD:
			var n := 3 if diff == 0 else 4
			var code := ""
			for i in n:
				code += str(rng.randi_range(0, 9))
			p["code"] = code
			var cols := [Color(0.98, 0.88, 0.35), Color(0.55, 0.9, 0.55), Color(0.95, 0.55, 0.7), Color(0.55, 0.8, 0.98)]
			for i in n:
				var s := ""
				for j in n:
					s += (code[j] if j == i else "_") + ("" if j == n - 1 else " ")
				clues.append({"kind": "sticky", "text": s, "sub": _tr("CLUE_STICKY_SUB"), "color": cols[i % cols.size()], "tilt": rng.randf_range(-0.12, 0.12), "digit": i})
		Type.LIGHTS:
			var n := 3 if diff < 2 else 4
			var presses := _shuffle(range(n * n), rng).slice(0, 3 + mini(diff, 3))
			p["n"] = n
			p["presses"] = presses
		Type.WIRES:
			var n := 3 + mini(diff, 2)
			var colors := _shuffle(range(PzDraw.WIRE_COLORS.size()), rng).slice(0, n)
			var symbols := _shuffle(range(PzDraw.SHAPES), rng).slice(0, n)
			p["colors"] = colors
			p["symbols"] = symbols
			var order := _shuffle(symbols, rng)
			if order == symbols:
				order.reverse()
			p["order"] = order
			clues.append({"kind": "schematic", "colors": colors, "symbols": symbols, "tilt": rng.randf_range(-0.03, 0.03)})
		Type.VALVES:
			var nv := 3
			var mx := 5 + mini(diff, 2)
			var big := 2 if diff >= 2 else 1
			var m := []
			for g in 3:
				var row := []
				for v in nv:
					row.append(0)
				m.append(row)
			# Каждый вентиль питает 1–2 трубы, каждая труба получает хотя бы один вентиль.
			for v in nv:
				m[v % 3][v] = 1
				if rng.randf() < 0.75:
					var g2 := (v + 1 + rng.randi_range(0, 1)) % 3
					m[g2][v] = rng.randi_range(1, big)
			var sol := []
			for v in nv:
				sol.append(rng.randi_range(1, mx - 1))
			var target := []
			for g in 3:
				var s := 0
				for v in nv:
					s += int(m[g][v]) * int(sol[v])
				target.append(s)
			var start := []
			for v in nv:
				start.append(rng.randi_range(0, mx))
			if start == sol:
				start[0] = (int(start[0]) + 2) % (mx + 1)
			p["m"] = m
			p["target"] = target
			p["start"] = start
			p["max_turn"] = mx
		Type.SAFE:
			var combo := []
			for i in 3:
				var v := rng.randi_range(1, 39)
				while combo.has(v):
					v = rng.randi_range(1, 39)
				combo.append(v)
			var known := 3 if diff < 3 else 2
			p["combo"] = combo
			p["known"] = known
			var shown := "%02d - %02d - %s" % [combo[0], combo[1], ("%02d" % combo[2]) if known >= 3 else "??"]
			clues.append({"kind": "receipt", "tilt": rng.randf_range(-0.06, 0.06), "lines": [
				"!" + _tr("CLUE_HOTEL_NAME"),
				_tr("CLUE_RECEIPT_ROOM_FMT") % rng.randi_range(201, 417),
				_tr("CLUE_RECEIPT_LINE1"),
				_tr("CLUE_RECEIPT_LINE2"),
				"",
				"!" + _tr("CLUE_RECEIPT_SAFE_FMT") % shown,
				_tr("CLUE_RECEIPT_TORN") if known < 3 else _tr("CLUE_RECEIPT_THANKS"),
			], "memo": shown})
		Type.BELLS:
			var rounds := [3, 4, 5] if diff < 2 else ([4, 5, 6] if diff < 4 else [4, 5, 6, 7])
			var seq := []
			for i in rounds[-1]:
				var b := rng.randi_range(0, 3)
				if i > 0 and b == seq[i - 1] and rng.randf() < 0.6:
					b = (b + 1) % 4
				seq.append(b)
			p["seq"] = seq
			p["rounds"] = rounds
		Type.PULSE:
			p["bpm"] = 58 + diff * 7
			p["need"] = 4 + mini(diff, 3)
			p["accel"] = 3 + diff
		Type.DOSAGE:
			var drugs := _shuffle(range(5), rng).slice(0, 3)
			var rows := []
			var ids := {}
			var nrows := 4 if diff < 2 else 5
			while rows.size() < nrows:
				var id := "%02d-%s" % [rng.randi_range(10, 48), "ABCD"[rng.randi_range(0, 3)]]
				if ids.has(id):
					continue
				ids[id] = true
				rows.append([id, rng.randi_range(1, 9), rng.randi_range(1, 9), rng.randi_range(1, 9)])
			var pick: Array = rows[rng.randi_range(0, rows.size() - 1)]
			p["patient"] = pick[0]
			p["dose"] = [pick[1], pick[2], pick[3]]
			p["drugs"] = drugs
			clues.append({"kind": "chart", "rows": rows, "drugs": drugs, "tilt": rng.randf_range(-0.03, 0.03)})
		Type.RUNES:
			var n := 3 if diff < 3 else 4
			var rings := []
			for i in n:
				rings.append(_shuffle(range(PzDraw.GLYPHS), rng))
			var target := []
			for i in n:
				target.append(rng.randi_range(0, PzDraw.GLYPHS - 1))
			var start := []
			for i in n:
				start.append(rng.randi_range(0, 7))
			p["rings"] = rings
			p["target"] = target
			p["start"] = start
			p["linked"] = diff >= 4 and rng.randf() < 0.6
			clues.append({"kind": "mural", "target": target})
		Type.PIPES:
			var w := 5 if diff < 2 else 6
			var h := 5 if diff < 4 else 6
			p.merge(_gen_pipes(w, h, rng))
	return {"params": p, "clues": clues}


## Путь трубы слева направо, остальное — случайные куски, всё повёрнуто.
static func _gen_pipes(w: int, h: int, rng: RandomNumberGenerator) -> Dictionary:
	var in_row := rng.randi_range(0, h - 1)
	var path: Array[Vector2i] = []
	for attempt in 200:
		path = [Vector2i(0, in_row)]
		var seen := {Vector2i(0, in_row): true}
		var ok := false
		for step in w * h * 2:
			var cur: Vector2i = path[-1]
			if cur.x == w - 1 and step > w:
				ok = true
				break
			var opts := []
			for d in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
				var nx: Vector2i = cur + d
				if nx.x >= 0 and nx.y >= 0 and nx.x < w and nx.y < h and not seen.has(nx):
					opts.append(nx)
			if opts.is_empty():
				break
			var nxt: Vector2i = opts[rng.randi_range(0, opts.size() - 1)]
			path.append(nxt)
			seen[nxt] = true
		if ok and path.size() >= w + 2:
			break
	var out_row: int = path[-1].y
	var tiles := []
	tiles.resize(w * h)
	tiles.fill(0)
	var bit := func(a: Vector2i, b: Vector2i) -> int:
		var d := b - a
		if d == Vector2i(0, -1): return 1
		if d == Vector2i(1, 0): return 2
		if d == Vector2i(0, 1): return 4
		return 8
	for i in path.size():
		var c: Vector2i = path[i]
		var m := 0
		m |= 8 if i == 0 else bit.call(c, path[i - 1])
		m |= 2 if i == path.size() - 1 else bit.call(c, path[i + 1])
		tiles[c.y * w + c.x] = m
	var fillers := [5, 3, 3, 7, 5, 0]
	for i in w * h:
		if tiles[i] == 0:
			tiles[i] = fillers[rng.randi_range(0, fillers.size() - 1)]
	var rot := []
	for i in w * h:
		rot.append(rng.randi_range(0, 3))
	# Хотя бы первый кусок пути точно не на месте.
	var first := in_row * w
	if PzPipes.rotate_mask(int(tiles[first]), int(rot[first])) == int(tiles[first]):
		rot[first] = (int(rot[first]) + 1) % 4
	# Храним исходные маски «в решении» и обратный поворот: rot — текущий.
	return {"w": w, "h": h, "tiles": tiles, "rot": rot, "in_row": in_row, "out_row": out_row}


## Что игрок уже знает из прочитанных подсказок (для блокнота в миниигре).
static func apply_memo(t: int, params: Dictionary, clues: Array, read_flags: Array) -> void:
	var memo := []
	match t:
		Type.KEYPAD:
			var code: String = params["code"]
			var s := ""
			var any := false
			for i in code.length():
				var known := false
				for k in clues.size():
					if read_flags[k] and int(clues[k].get("digit", -1)) == i:
						known = true
				any = any or known
				s += (code[i] if known else "?") + " "
			if any:
				memo.append(_tr("PZ_MEMO_CODE_FMT") % s.strip_edges())
		Type.SAFE:
			if read_flags.size() > 0 and read_flags[0]:
				memo.append(_tr("PZ_MEMO_SAFE_FMT") % clues[0]["memo"])
		Type.DOSAGE:
			if read_flags.size() > 0 and read_flags[0]:
				for row in clues[0]["rows"]:
					memo.append("%s: %d / %d / %d" % row)
		Type.WIRES:
			params["legend"] = read_flags.size() > 0 and read_flags[0]
		Type.RUNES:
			params["show_target"] = read_flags.size() > 0 and read_flags[0]
	params["memo"] = memo
