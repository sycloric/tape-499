extends Node
## Проверка подсказок головоломок (в первую очередь стикеров кодового замка)
## на всех 500 комнатах для нескольких забегов:
##  - у кодового замка ровно столько стикеров, сколько цифр, и на каждом своя цифра;
##  - стикер висит на стене (за ним стена), перед ним пусто, он не в стене;
##  - две подсказки не висят в одной точке;
##  - подсказка в боковой комнатке — лампа там горит.
## Запуск: godot --headless --path . -s tools/sticky_audit_boot.gd
## Переменные: AUDIT_SEEDS (через запятую), AUDIT_ZONES, AUDIT_PER.

var problems := 0
var stats := {}


func _ready() -> void:
	await get_tree().process_frame
	var Game = get_node("/root/Game")
	var seeds_s := OS.get_environment("AUDIT_SEEDS")
	var seeds: Array = []
	for s in (seeds_s if seeds_s != "" else "11,2024,987654").split(","):
		seeds.append(int(s))
	var zones := int(OS.get_environment("AUDIT_ZONES")) if OS.get_environment("AUDIT_ZONES") != "" else 5
	var per := int(OS.get_environment("AUDIT_PER")) if OS.get_environment("AUDIT_PER") != "" else 100
	for sd in seeds:
		Game._reset_run()
		Game.run_seed = sd
		for zone in zones:
			var gen := LevelGenerator.new()
			var holder := Node3D.new()
			add_child(holder)
			gen.start(holder, zone * 100)
			for r in range(zone * 100, zone * 100 + per):
				for c in gen.ensure(r):
					if c.has_meta("pz_station"):
						_audit(c, sd)
				gen.prune(r - 2)
			holder.queue_free()
			await get_tree().process_frame
		print("seed ", sd, " done; problems so far ", problems)
	print("STATS ", stats)
	print("STICKY AUDIT problems ", problems)
	get_tree().quit()


func _bump(k: String) -> void:
	stats[k] = stats.get(k, 0) + 1


func _bad(c: Chamber, sd: int, msg: String) -> void:
	problems += 1
	_bump("bad: " + msg.split(" (")[0])
	if problems <= 50:
		print("seed %d room %d: %s" % [sd, c.index, msg])


func _boxes(c: Chamber) -> Array:
	var out := []
	for cs in c.find_children("*", "CollisionShape3D", true, false):
		var body := cs.get_parent() as CollisionObject3D
		if body == null or not (body.collision_layer & 1) or cs.disabled or not cs.shape is BoxShape3D:
			continue
		var n: Node = body
		var skip := false
		while n and n != c:
			if n is Door:
				skip = true
			n = n.get_parent()
		if skip:
			continue
		var b := cs.shape as BoxShape3D
		var xf: Transform3D = c.global_transform.affine_inverse() * cs.global_transform
		out.append(xf * AABB(-b.size * 0.5, b.size))
	return out


func _inside(boxes: Array, p: Vector3) -> bool:
	for a in boxes:
		if (a as AABB).grow(-0.005).has_point(p):
			return true
	return false


func _audit(c: Chamber, sd: int) -> void:
	var st: PuzzleStation = c.get_meta("pz_station")
	_bump("puzzle rooms")
	var boxes := _boxes(c)
	var side := PuzzleRooms.plan_side_rooms(c)
	var stickies := 0
	var digits := {}
	var spots: Array = []
	for cl in st.clues:
		var kind: String = cl.clue.get("kind", "")
		_bump("clue " + kind)
		if not cl.is_inside_tree() or not cl.visible:
			_bad(c, sd, "clue not in tree/visible (%s)" % kind)
			continue
		var size: Vector2 = PuzzleClue.SIZES.get(kind, Vector2(0.5, 0.36))
		var fwd: Vector3 = cl.basis.z.normalized()
		var center: Vector3 = cl.position + Vector3(0, cl.height + size.y * 0.5, 0)
		if kind == "sticky":
			stickies += 1
			var piv := cl.get_node_or_null("Sticky")
			var code := piv.get_node_or_null("Code") if piv else null
			var shown := ""
			if code:
				for lb in code.get_children():
					shown += (lb as Label3D).text
			var n := str(st.params["code"]).length()
			if code == null or code.get_child_count() != n:
				_bad(c, sd, "sticky without code slots")
			else:
				var di := int(cl.clue.get("digit", -1))
				digits[di] = true
				var want: String = str(st.params["code"])[di]
				if (code.get_child(di) as Label3D).text != want:
					_bad(c, sd, "sticky shows wrong digit (%s vs %s)" % [shown, want])
		# В стене? Перед ним пусто? За ним стена?
		if _inside(boxes, center + fwd * 0.03):
			_bad(c, sd, "clue face inside a collider (%s)" % kind)
		for d in [0.15, 0.35, 0.6]:
			if _inside(boxes, center + fwd * d):
				_bad(c, sd, "clue blocked in front at %.2f (%s)" % [d, kind])
				break
		if not _inside(boxes, center - fwd * 0.08) and kind != "mural":
			_bad(c, sd, "clue not on a wall (%s at %s)" % [kind, str(center.snapped(Vector3(0.01, 0.01, 0.01)))])
		for o in spots:
			if (o as Vector3).distance_to(center) < 0.3:
				_bad(c, sd, "two clues at one spot (%s)" % kind)
		spots.append(center)
		# Где висит: в комнате или в боковой комнатке.
		var in_room: bool = center.x > c.x0 - 0.05 and center.x < c.x1 + 0.05 and center.z > c.z_back - 0.05 and center.z < c.z_front + 0.05
		if not in_room:
			var found := false
			for s in side:
				if absf(center.z - float(s["zc"])) <= float(s["dz"]) * 0.5 + 0.05:
					found = true
					_bump("clue in side room")
					# Лампа комнатки горит?
					var lit := false
					for l in c.get_children():
						if l is Lamp and absf(l.position.z - float(s["zc"])) < 0.2 and (l.position.x < c.x0 or l.position.x > c.x1):
							lit = l.power > 0.0 or l._target > 0.0
					if not lit:
						_bad(c, sd, "clue in a dark side room (%s)" % kind)
			if not found:
				_bad(c, sd, "clue outside room (%s)" % kind)
	if st.type == PuzzleCatalog.Type.KEYPAD:
		var n := str(st.params["code"]).length()
		if stickies != n or digits.size() != n:
			_bad(c, sd, "keypad has %d stickies / %d digits, code %d long" % [stickies, digits.size(), n])
