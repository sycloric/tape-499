class_name AdminSolutionOverlay
extends CanvasLayer
## Админ-панель: экранная подсказка «РЕШЕНИЕ» в стиле NIGHT SHIFT OSD.
## Показывает решение текущей комнаты: верную дверь, тумбочку с ключом,
## щиток, предохранитель, рычаг, коды и ответы головоломок, коды сундуков.
## Сама ничего в игре не меняет — только читает поля комнаты и станции.
## Создаёт и обновляет её AdminMonstersAgent (ui_kit/admin/monsters_agent.gd).

const W := 312.0          ## Ширина панели.
const TOP := 162.0        ## Отступ сверху: ниже денег/сохранения в правом углу HUD.

var _panel: OsdPanel
var _box: VBoxContainer
var _sig := ""            ## Подпись текущего содержимого: перестраиваем только при изменении.


func _ready() -> void:
	layer = 73   # над миниигрой головоломки (72), под экраном смерти (95)
	process_mode = Node.PROCESS_MODE_ALWAYS
	UIStyle.ensure_strings()
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_panel = OsdPanel.new("AD-07", "ADM_SOL_HEADER")
	_panel.anchor_left = 1.0
	_panel.anchor_right = 1.0
	_panel.offset_left = -UIStyle.SAFE - W
	_panel.offset_right = -UIStyle.SAFE
	_panel.offset_top = TOP
	_panel.custom_minimum_size.x = W
	root.add_child(_panel)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 4)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_box)


## Обновить содержимое по текущей комнате игры g (вызывает агент).
func refresh(g: Node) -> void:
	# Подсказка управления HUD (в начале забега) стоит там же — встаём под неё.
	var top := TOP
	var hud = g.get("hud") if g else null
	var help = hud.get("_help") if hud else null
	if help is Control and (help as Control).visible:
		top = maxf(TOP, (help as Control).position.y + (help as Control).size.y + 14.0)
	_panel.offset_top = top
	show_rows(describe(g))
	# Высота — по содержимому: контейнер сам дорастит до минимума.
	_panel.offset_bottom = _panel.offset_top


## Показать готовые строки (refresh и тестовый стенд).
func show_rows(rows: Array) -> void:
	var sig := var_to_str(rows)
	if sig == _sig:
		return
	var first := _sig == ""
	_sig = sig
	for ch in _box.get_children():
		_box.remove_child(ch)
		ch.queue_free()
	for r in rows:
		_box.add_child(_make_row(r))
	_panel.offset_bottom = _panel.offset_top
	if first:
		_panel.open()


func _make_row(r: Dictionary) -> Control:
	var t: String = r.get("t", "text")
	var inner := W - 40.0
	match t:
		"title":
			var l := UIStyle.osd_label(r["text"], 13, UIStyle.BONE_DIM, true, inner)
			return l
		"diagram":
			var d := SolutionDiagram.new()
			d.mode = r["mode"]
			d.data = r["data"]
			d.custom_minimum_size = Vector2(inner, d.height_for(inner))
			return d
		"gap":
			var s := Control.new()
			s.custom_minimum_size.y = 4
			s.mouse_filter = Control.MOUSE_FILTER_IGNORE
			return s
	var col: Color = r.get("color", UIStyle.BONE)
	var size: int = r.get("size", 15)
	var lbl := UIStyle.osd_label(r["text"], size, col, r.get("bold", false), inner)
	return lbl


# ============================================================ решения

static func _tr(k: String) -> String:
	return String(TranslationServer.translate(k))


static func _row(text: String, color := UIStyle.BONE, bold := false, size := 15) -> Dictionary:
	return {"t": "text", "text": text, "color": color, "bold": bold, "size": size}


const KIND_KEYS := {
	Chamber.Kind.START: "ADM_KIND_START", Chamber.Kind.PLAIN: "ADM_KIND_PLAIN",
	Chamber.Kind.BREAKER: "ADM_KIND_BREAKER", Chamber.Kind.FUSE: "ADM_KIND_FUSE",
	Chamber.Kind.CHOICE: "ADM_KIND_CHOICE", Chamber.Kind.EXIT: "ADM_KIND_EXIT",
	Chamber.Kind.BIG: "ADM_KIND_BIG", Chamber.Kind.GATE: "ADM_KIND_GATE",
	Chamber.Kind.LOCKED: "ADM_KIND_LOCKED", Chamber.Kind.SHOP: "ADM_KIND_SHOP",
	Chamber.Kind.PUZZLE: "ADM_KIND_PUZZLE",
}


## Строки панели для текущей комнаты: [{t: title|text|diagram|gap, ...}].
static func describe(g: Node) -> Array:
	var out := []
	if g == null:
		return out
	if g.get("_boss") != null:
		out.append({"t": "title", "text": _tr("ADM_SOL_BOSS_TITLE")})
		out.append(_row(_tr("ADM_SOL_BOSS"), UIStyle.BONE_DIM))
		return out
	var c: Chamber = g.get("current")
	if c == null or not is_instance_valid(c):
		return out
	out.append({"t": "title", "text": _tr("ADM_SOL_ROOM_FMT") % [c.index, _tr(KIND_KEYS.get(c.kind, "ADM_KIND_PLAIN"))]})
	var before := out.size()
	match c.kind:
		Chamber.Kind.CHOICE:
			_choice(c, out)
		Chamber.Kind.LOCKED:
			_locked(c, out)
		Chamber.Kind.BREAKER, Chamber.Kind.FUSE:
			_power(c, g, out)
		Chamber.Kind.GATE:
			_gate(c, out)
		Chamber.Kind.PUZZLE:
			_puzzle(c, out)
	if out.size() == before:
		out.append(_row(_tr("ADM_SOL_NONE"), UIStyle.BONE_DIM))
	# Сундуки с кодовым замком (обычно в боковых комнатках).
	for ch in c.find_children("*", "Chest", true, false):
		var chest := ch as Chest
		if chest and not chest.opened and chest.lock == Chest.Lock.COMBO:
			out.append({"t": "gap"})
			out.append(_row(_tr("ADM_SOL_CHEST_FMT") % [chest.code, where(c, chest)], UIStyle.AMBER))
	return out


## Где в комнате узел: «левая стена, у выхода» и т.п.
static func where(c: Chamber, n: Node3D) -> String:
	var p := c.to_local(n.global_position)
	var w := c.x1 - c.x0
	var side := ""
	if p.x < c.x0 - 0.05:
		side = _tr("ADM_WHERE_SIDE_LEFT")
	elif p.x > c.x1 + 0.05:
		side = _tr("ADM_WHERE_SIDE_RIGHT")
	elif p.x < c.x0 + w * 0.3:
		side = _tr("ADM_WHERE_LEFT")
	elif p.x > c.x1 - w * 0.3:
		side = _tr("ADM_WHERE_RIGHT")
	else:
		side = _tr("ADM_WHERE_CENTER")
	var depth := c.z_front - c.z_back
	var k := (c.z_front - p.z) / maxf(depth, 0.01)
	var d := _tr("ADM_WHERE_NEAR") if k < 0.34 else (_tr("ADM_WHERE_MID") if k < 0.67 else _tr("ADM_WHERE_FAR"))
	return _tr("ADM_WHERE_FMT") % [side, d]


## Двери выхода слева направо (игрок смотрит в −Z, значит +X — справа).
static func doors_lr(c: Chamber) -> Array[Door]:
	var ds: Array[Door] = []
	for d in c.exit_doors:
		if is_instance_valid(d):
			ds.append(d)
	ds.sort_custom(func(a: Door, b: Door): return a.position.x < b.position.x)
	return ds


static func _choice(c: Chamber, out: Array) -> void:
	var ds := doors_lr(c)
	var pos_keys := ["ADM_POS_LEFT", "ADM_POS_CENTER", "ADM_POS_RIGHT"]
	var fakes := []
	for i in ds.size():
		var d := ds[i]
		var label := d.code if d.code != "" else d.number
		var pk: String = pos_keys[i] if ds.size() == 3 else ("ADM_POS_LEFT" if i == 0 else "ADM_POS_RIGHT")
		if d.fake:
			fakes.append(label)
		else:
			out.append(_row(_tr("ADM_SOL_CHOICE_FMT") % [label, _tr(pk)], UIStyle.AMBER, true, 17))
	if not fakes.is_empty():
		out.append(_row(_tr("ADM_SOL_FAKE_FMT") % ", ".join(fakes), UIStyle.SIGNAL_RED))


## Тумбочка и ящик, где лежит ключ: [тумбочка, ящик] или [].
static func key_stand(c: Chamber) -> Array:
	for ns in c.nightstands:
		if not is_instance_valid(ns):
			continue
		for i in ns.contents.size():
			var items = ns.contents[i]
			if items is Array:
				for it in items:
					if it is Dictionary and it.get("id", "") == "key":
						return [ns, i]
	return []


static func _locked(c: Chamber, out: Array) -> void:
	var door: Door = c.exit_doors[0] if not c.exit_doors.is_empty() else null
	if door == null or not door.padlocked:
		out.append(_row(_tr("ADM_SOL_PADLOCK_OFF"), UIStyle.PHOSPHOR))
		return
	var ks := key_stand(c)
	if not ks.is_empty():
		var ns: Nightstand = ks[0]
		var drawer := _tr("ADM_SOL_DRAWER_TOP") if int(ks[1]) == 0 else _tr("ADM_SOL_DRAWER_BOTTOM")
		out.append(_row(_tr("ADM_SOL_KEY_FMT") % [where(c, ns), drawer], UIStyle.AMBER, true, 16))
		out.append(_row(_tr("ADM_SOL_KEY_USE"), UIStyle.BONE_DIM))
	elif Game.has_item("key"):
		out.append(_row(_tr("ADM_SOL_KEY_IN_BAG"), UIStyle.AMBER, true, 16))
	else:
		# Ключ выпал из ящика и лежит на полу (или уже потерян) — ищем предмет.
		for p in c.find_children("*", "Pickup", true, false):
			if (p as Pickup).item_id == "key":
				out.append(_row(_tr("ADM_SOL_KEY_LOOSE_FMT") % where(c, p), UIStyle.AMBER, true, 16))
				return
		out.append(_row(_tr("ADM_SOL_KEY_PICK"), UIStyle.BONE_DIM))


static func _power(c: Chamber, g: Node, out: Array) -> void:
	if c.powered:
		out.append(_row(_tr("ADM_SOL_POWER_ON"), UIStyle.PHOSPHOR))
		return
	var b := c.breaker
	if b == null:
		return
	var player: Node = g.get("player")
	var carrying: bool = player != null and player.has_meta("has_fuse") and bool(player.get_meta("has_fuse"))
	if b.needs_fuse and not b.has_fuse:
		var fuses := c.find_children("*", "FusePickup", true, false)
		if carrying:
			out.append(_row(_tr("ADM_SOL_FUSE_CARRY"), UIStyle.AMBER, true, 16))
		elif not fuses.is_empty():
			out.append(_row(_tr("ADM_SOL_FUSE_FMT") % where(c, fuses[0]), UIStyle.AMBER, true, 16))
		out.append(_row(_tr("ADM_SOL_BREAKER_FUSE_FMT") % where(c, b), UIStyle.BONE))
	else:
		out.append(_row(_tr("ADM_SOL_BREAKER_FMT") % where(c, b), UIStyle.AMBER, true, 16))


static func _gate(c: Chamber, out: Array) -> void:
	if c.gate and c.gate.is_raised:
		out.append(_row(_tr("ADM_SOL_GATE_OPEN"), UIStyle.PHOSPHOR))
	elif c.lever:
		out.append(_row(_tr("ADM_SOL_LEVER_FMT") % where(c, c.lever), UIStyle.AMBER, true, 16))


static func station_of(c: Chamber) -> PuzzleStation:
	if not c.has_meta("pz_station"):
		return null
	var st = c.get_meta("pz_station")
	return st if st is PuzzleStation and is_instance_valid(st) else null


static func _puzzle(c: Chamber, out: Array) -> void:
	var st := station_of(c)
	if st == null:
		return
	var tname := PuzzleCatalog.type_name(st.type).to_upper()
	out.append(_row(_tr("ADM_SOL_STATION_FMT") % [_tr("PZ_%s_TITLE" % tname), where(c, st)], UIStyle.BONE_DIM, false, 13))
	if st.is_solved:
		out.append(_row(_tr("ADM_SOL_SOLVED"), UIStyle.PHOSPHOR))
		return
	out.append_array(puzzle_rows(st.type, st.params))


## Ответ головоломки по её параметрам (те же, что получает миниигра).
static func puzzle_rows(type: int, p: Dictionary) -> Array:
	var out := []
	var A := UIStyle.AMBER
	match type:
		PuzzleCatalog.Type.KEYPAD:
			out.append(_row(_tr("ADM_SOL_CODE_FMT") % str(p.get("code", "")), A, true, 22))
		PuzzleCatalog.Type.SAFE:
			var cb: Array = p.get("combo", [0, 0, 0])
			out.append(_row(_tr("ADM_SOL_COMBO_FMT") % ("%02d - %02d - %02d" % [cb[0], cb[1], cb[2]]), A, true, 20))
		PuzzleCatalog.Type.LIGHTS:
			var n := int(p.get("n", 3))
			var press := lights_solution(n, p.get("presses", []))
			var nums := []
			for i in press:
				nums.append(str(i + 1))
			out.append(_row(_tr("ADM_SOL_LIGHTS"), UIStyle.BONE))
			out.append({"t": "diagram", "mode": "lights", "data": {"n": n, "press": press}})
			if n == 3:
				out.append(_row(_tr("ADM_SOL_KEYS_FMT") % " ".join(nums), A, true))
		PuzzleCatalog.Type.WIRES:
			out.append(_row(_tr("ADM_SOL_WIRES"), UIStyle.BONE))
			var colors: Array = p.get("colors", [])
			var symbols: Array = p.get("symbols", [])
			var order: Array = p.get("order", [])
			var rows := []
			for i in colors.size():
				var j := order.find(symbols[i])
				var cname := _tr(PzDraw.WIRE_NAMES[int(colors[i]) % PzDraw.WIRE_NAMES.size()])
				rows.append([int(colors[i]), int(symbols[i]), j + 1, cname])
			out.append({"t": "diagram", "mode": "wires", "data": {"rows": rows}})
		PuzzleCatalog.Type.VALVES:
			var sol := valves_solution(p)
			out.append(_row(_tr("ADM_SOL_VALVES"), UIStyle.BONE))
			var keys := ["Q/A", "W/S", "E/D", "R/F"]
			for v in sol.size():
				out.append(_row(_tr("ADM_SOL_VALVE_FMT") % [v + 1, int(sol[v]), keys[v % keys.size()]], A, true, 17))
			if sol.is_empty():
				out.append(_row(_tr("ADM_SOL_UNKNOWN"), UIStyle.SIGNAL_RED))
		PuzzleCatalog.Type.BELLS:
			var seq: Array = p.get("seq", [])
			var rounds: Array = p.get("rounds", [seq.size()])
			var last := mini(int(rounds[-1]) if not rounds.is_empty() else seq.size(), seq.size())
			var s := []
			for i in last:
				s.append(str(int(seq[i]) + 1))
			out.append(_row(_tr("ADM_SOL_BELLS"), UIStyle.BONE))
			out.append(_row(" ".join(s), A, true, 20))
			out.append({"t": "diagram", "mode": "bells", "data": {"seq": seq.slice(0, last)}})
			out.append(_row(_tr("ADM_SOL_BELLS_ROUNDS"), UIStyle.BONE_DIM, false, 13))
		PuzzleCatalog.Type.PULSE:
			out.append(_row(_tr("ADM_SOL_PULSE_FMT") % int(p.get("need", 5)), A, true, 16))
		PuzzleCatalog.Type.DOSAGE:
			out.append(_row(_tr("ADM_SOL_DOSAGE_FMT") % str(p.get("patient", "")), UIStyle.BONE))
			var dose: Array = p.get("dose", [])
			var drugs: Array = p.get("drugs", [])
			for i in mini(dose.size(), drugs.size()):
				out.append(_row(_tr("ADM_SOL_DOSE_FMT") % [_tr("PZ_DRUG_%d" % int(drugs[i])), int(dose[i])], A, true, 17))
		PuzzleCatalog.Type.RUNES:
			var turns := runes_solution(p)
			out.append(_row(_tr("ADM_SOL_RUNES"), UIStyle.BONE))
			for i in turns.size():
				var t := int(turns[i])
				var txt := _tr("ADM_SOL_RING_OK") if t == 0 else ("%s ×%d" % ["→" if t > 0 else "←", absi(t)])
				out.append(_row(_tr("ADM_SOL_RING_FMT") % [i + 1, txt], A, true, 16))
			out.append({"t": "diagram", "mode": "runes", "data": {"target": p.get("target", [])}})
		PuzzleCatalog.Type.PIPES:
			out.append(_row(_tr("ADM_SOL_PIPES"), UIStyle.BONE))
			out.append({"t": "diagram", "mode": "pipes", "data": {"w": p.get("w", 5), "h": p.get("h", 5), "tiles": p.get("tiles", []), "rot": p.get("rot", []), "in_row": p.get("in_row", 0), "out_row": p.get("out_row", 0)}})
	return out


## Щит освещения: какие рубильники нажать (как в PzLights._build).
static func lights_solution(n: int, presses: Array) -> Array:
	var cells := []
	cells.resize(n * n)
	cells.fill(true)
	var odd := {}
	var flip := func(i: int) -> void:
		odd[i] = not odd.get(i, false)
		var x := i % n
		var y := i / n
		for d in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nx: int = x + d.x
			var ny: int = y + d.y
			if nx >= 0 and ny >= 0 and nx < n and ny < n:
				cells[ny * n + nx] = not cells[ny * n + nx]
	for pr in presses:
		flip.call(int(pr))
	if cells.all(func(c): return c):
		flip.call(0)
	var out := []
	for i in n * n:
		if odd.get(i, false):
			out.append(i)
	return out


## Вентили: перебор положений, при которых все манометры показывают цель.
static func valves_solution(p: Dictionary) -> Array:
	var m: Array = p.get("m", [])
	var target: Array = p.get("target", [])
	var mx := int(p.get("max_turn", 6))
	var nv: int = (m[0] as Array).size() if not m.is_empty() else 0
	if nv == 0 or nv > 4:
		return []
	var cur := []
	cur.resize(nv)
	cur.fill(0)
	var total := int(pow(mx + 1, nv))
	for code in total:
		var k := code
		for v in nv:
			cur[v] = k % (mx + 1)
			k /= (mx + 1)
		var ok := true
		for gi in m.size():
			var s := 0
			for v in nv:
				s += int(m[gi][v]) * int(cur[v])
			if s != int(target[gi]):
				ok = false
				break
		if ok:
			return cur.duplicate()
	return []


## Каменные кольца: на сколько шагов повернуть каждое (+ вправо, − влево),
## с учётом сцепки колец на сложных уровнях.
static func runes_solution(p: Dictionary) -> Array:
	var rings: Array = p.get("rings", [])
	var target: Array = p.get("target", [])
	var pos: Array = (p.get("start", []) as Array).duplicate()
	var linked := bool(p.get("linked", false))
	var out := []
	for i in mini(rings.size(), target.size()):
		var slot := (rings[i] as Array).find(int(target[i]))
		var cur := posmod(int(pos[i]) if i < pos.size() else 0, PzRunes.SLOTS)
		var d := posmod(slot - cur, PzRunes.SLOTS)
		if d > PzRunes.SLOTS / 2:
			d -= PzRunes.SLOTS
		out.append(d)
		if linked and i + 1 < pos.size():
			pos[i + 1] = int(pos[i + 1]) - d
	return out


## Что пометить в 3D для текущей комнаты: [{node, text, color, kind}].
static func targets(g: Node) -> Array:
	var out := []
	if g == null or g.get("_boss") != null:
		return out
	var c: Chamber = g.get("current")
	if c == null or not is_instance_valid(c):
		return out
	match c.kind:
		Chamber.Kind.CHOICE:
			for d in c.exit_doors:
				if is_instance_valid(d):
					if d.fake:
						out.append({"node": d, "text": _tr("ADM_MARK_FAKE"), "color": UIStyle.SIGNAL_RED, "y": 2.55})
					else:
						out.append({"node": d, "text": _tr("ADM_MARK_EXIT"), "color": UIStyle.AMBER, "y": 2.55})
		Chamber.Kind.LOCKED:
			var ks := key_stand(c)
			if not ks.is_empty():
				var ns: Nightstand = ks[0]
				var dr: Array = ns.get("_drawers")
				var dn: Node3D = dr[int(ks[1])] if dr.size() > int(ks[1]) and dr[int(ks[1])] != null else ns
				out.append({"node": ns, "text": _tr("ADM_MARK_KEY"), "color": UIStyle.AMBER, "y": 1.05, "outline": dn})
			for p in c.find_children("*", "Pickup", true, false):
				if (p as Pickup).item_id == "key":
					out.append({"node": p, "text": _tr("ADM_MARK_KEY"), "color": UIStyle.AMBER, "y": 0.45})
		Chamber.Kind.BREAKER, Chamber.Kind.FUSE:
			if not c.powered and c.breaker:
				out.append({"node": c.breaker, "text": _tr("ADM_MARK_BREAKER"), "color": UIStyle.AMBER, "y": 2.1})
				for f in c.find_children("*", "FusePickup", true, false):
					out.append({"node": f, "text": _tr("ADM_MARK_FUSE"), "color": UIStyle.AMBER, "y": 0.55})
		Chamber.Kind.GATE:
			if c.lever and not c.lever.used:
				out.append({"node": c.lever, "text": _tr("ADM_MARK_LEVER"), "color": UIStyle.AMBER, "y": 2.0})
		Chamber.Kind.PUZZLE:
			var st := station_of(c)
			if st and not st.is_solved:
				var box: Array = PuzzleCatalog.STATIONS[st.type]["box"]
				var top: float = (box[1] as Vector3).y + (box[0] as Vector3).y * 0.5 + 0.45
				out.append({"node": st, "text": _tr("PZ_%s_TITLE" % PuzzleCatalog.type_name(st.type).to_upper()), "color": UIStyle.AMBER, "y": top})
	for ch in c.find_children("*", "Chest", true, false):
		var chest := ch as Chest
		if chest and not chest.opened and chest.lock == Chest.Lock.COMBO:
			out.append({"node": chest, "text": _tr("ADM_MARK_CODE_FMT") % chest.code, "color": UIStyle.AMBER, "y": 1.0})
	return out


# ============================================================ схемы

## Маленькая схема решения: щит, провода, звонки, руны, трубы.
class SolutionDiagram extends Control:
	var mode := ""
	var data := {}

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func height_for(w: float) -> float:
		match mode:
			"lights":
				return minf(w * 0.5, 34.0 * int(data.get("n", 3))) + 4.0
			"wires":
				return 26.0 * (data.get("rows", []) as Array).size() + 2.0
			"bells":
				return 26.0
			"runes":
				return 44.0
			"pipes":
				var pw := int(data.get("w", 5))
				var ph := int(data.get("h", 5))
				return minf(w / pw, 30.0) * ph + 4.0
		return 0.0

	func _draw() -> void:
		var A := UIStyle.AMBER
		match mode:
			"lights":
				var n := int(data.get("n", 3))
				var press: Array = data.get("press", [])
				var cs := (size.y - 4.0) / n
				var f := UIStyle.mono(true)
				for i in n * n:
					var r := Rect2(Vector2((i % n) * cs, (i / n) * cs), Vector2(cs - 4, cs - 4))
					var on := press.has(i)
					draw_rect(r, Color(A, 0.85) if on else Color(UIStyle.BONE, 0.08))
					draw_rect(r, Color(UIStyle.BONE, 0.3), false, 1.0)
					draw_string(f, r.position + Vector2(0, r.size.y * 0.5 + 5), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 13, UIStyle.INK if on else UIStyle.BONE_DIM)
			"wires":
				var rows: Array = data.get("rows", [])
				var f := UIStyle.mono(true)
				for k in rows.size():
					var row: Array = rows[k]
					var y := 13.0 + k * 26.0
					var col: Color = PzDraw.WIRE_COLORS[int(row[0]) % PzDraw.WIRE_COLORS.size()]
					# Провод цвета, его название, значок клеммы и её номер сверху.
					draw_line(Vector2(2, y), Vector2(30, y), col, 6.0)
					var nm: String = row[3] if row.size() > 3 else ""
					draw_string(f, Vector2(38, y + 5), nm, HORIZONTAL_ALIGNMENT_LEFT, size.x - 140, 14, A)
					var sx := size.x - 74.0
					draw_line(Vector2(sx - 44, y), Vector2(sx - 14, y), Color(UIStyle.BONE, 0.5), 1.0)
					PzDraw.shape(self, int(row[1]), Vector2(sx, y), 8.0, UIStyle.BONE, 2.0)
					draw_string(f, Vector2(sx + 18, y + 5), "#%d" % int(row[2]), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, A)
			"bells":
				var seq: Array = data.get("seq", [])
				for k in seq.size():
					var b := int(seq[k])
					var c := Vector2(11 + k * 26, 12)
					draw_circle(c, 10.0, PzDraw.BELL_COLORS[b % PzDraw.BELL_COLORS.size()])
					draw_string(UIStyle.mono(true), c + Vector2(-10, 5), str(b + 1), HORIZONTAL_ALIGNMENT_CENTER, 20, 13, UIStyle.INK)
			"runes":
				var tg: Array = data.get("target", [])
				for k in tg.size():
					var c := Vector2(22 + k * 48, 22)
					draw_rect(Rect2(c - Vector2(20, 20), Vector2(40, 40)), Color(UIStyle.BONE, 0.06))
					PzDraw.glyph(self, int(tg[k]), c, 13.0, A, 0.0, 2.5)
			"pipes":
				var pw := int(data.get("w", 5))
				var ph := int(data.get("h", 5))
				var tiles: Array = data.get("tiles", [])
				var rot: Array = data.get("rot", [])
				var cs := minf(size.x / pw, 30.0)
				var ox := (size.x - cs * pw) * 0.5
				var f := UIStyle.mono(false)
				var wet := pipe_path(pw, ph, tiles, int(data.get("in_row", 0)))
				for i in mini(tiles.size(), pw * ph):
					var r := Rect2(Vector2(ox + (i % pw) * cs, (i / pw) * cs), Vector2(cs, cs))
					draw_rect(r.grow(-1), Color(UIStyle.BONE, 0.05))
					var on := wet.has(i)
					PzDraw.pipe(self, int(tiles[i]), r.grow(-3), Color(A, 0.95) if on else Color(UIStyle.BONE, 0.22), A, false, cs * 0.16)
					# Сколько щелчков ЛКМ от начального положения (только для пути воды).
					if on and i < rot.size():
						var need := 0
						for k in 4:
							if PzPipes.rotate_mask(int(tiles[i]), int(rot[i]) + k) == int(tiles[i]):
								need = k
								break
						if need > 0:
							draw_string(f, r.position + Vector2(2, 11), str(need), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, UIStyle.BONE)
				# Вход и выход воды.
				var iy := (int(data.get("in_row", 0)) + 0.5) * cs
				var oy := (int(data.get("out_row", 0)) + 0.5) * cs
				draw_rect(Rect2(ox - 6, iy - 3, 5, 6), UIStyle.PHOSPHOR)
				draw_rect(Rect2(ox + cs * pw + 1, oy - 3, 5, 6), UIStyle.PHOSPHOR)

	## Клетки пути воды в решённом виде (заливка от входа, как PzPipes._flood).
	static func pipe_path(w: int, h: int, tiles: Array, in_row: int) -> Dictionary:
		var wet := {}
		var start := in_row * w
		if start >= tiles.size() or not (int(tiles[start]) & 8):
			return wet
		var dirs := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
		var stack := [start]
		wet[start] = true
		while not stack.is_empty():
			var i: int = stack.pop_back()
			var mk := int(tiles[i])
			for d in 4:
				if not (mk & (1 << d)):
					continue
				var nx: int = i % w + dirs[d].x
				var ny: int = i / w + dirs[d].y
				if nx < 0 or ny < 0 or nx >= w or ny >= h:
					continue
				var j := ny * w + nx
				if not wet.has(j) and (int(tiles[j]) & (1 << ((d + 2) % 4))):
					wet[j] = true
					stack.append(j)
		return wet
