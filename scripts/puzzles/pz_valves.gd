class_name PzValves
extends PuzzleOverlay
## Вентили давления (склад). Каждый вентиль добавляет давление в одну или
## две трубы (по схеме на щите). Нужно, чтобы все стрелки стояли в зелёной
## зоне. Решение всегда есть.
## params: {"m": [[..],[..],[..]] влияние вентиля v на манометр g (m[g][v]),
##          "target": [..], "start": [..], "max_turn": 6}

var m: Array = []
var target: Array = []
var turns: Array = []
var max_turn := 6
var _needle: Array[float] = []
var _wheel_rot: Array[float] = []
var _hold := 0.0
var _steam := 0.0


func _build() -> void:
	title_key = "PZ_VALVES_TITLE"
	hint_key = "PZ_VALVES_HINT"
	m = params.get("m", [[1, 1, 0], [0, 1, 1], [1, 0, 1]])
	target = params.get("target", [4, 6, 5])
	turns = (params.get("start", [0, 0, 0]) as Array).duplicate()
	max_turn = int(params.get("max_turn", 6))
	for g in m.size():
		_needle.append(float(_value(g)))
	for v in turns.size():
		_wheel_rot.append(turns[v] * 0.9)


func _value(g: int) -> int:
	var s := 0
	for v in turns.size():
		s += int(m[g][v]) * int(turns[v])
	return s


func _scale_max() -> int:
	var mx := 1
	for g in m.size():
		var s := 0
		for v in turns.size():
			s += int(m[g][v]) * max_turn
		mx = maxi(mx, s)
	return mx


func _turn(v: int, d: int) -> void:
	var nv := clampi(int(turns[v]) + d, 0, max_turn)
	if nv == turns[v]:
		Audio.play_2d("pz_valve_stuck", -6.0)
		_shake = 0.3
		return
	turns[v] = nv
	Audio.play_2d("pz_valve", -3.0, randf_range(0.9, 1.1))
	_steam = 0.6


func _on_button(id) -> void:
	var s := str(id)
	var v := int(s.substr(1))
	_turn(v, 1 if s.begins_with("+") else -1)


func _on_wheel(pos: Vector2, dir: int) -> void:
	for v in turns.size():
		if pos.distance_to(_valve_pos(v)) < 70.0:
			_turn(v, -dir)


func _on_key(e: InputEventKey) -> bool:
	var k := e.physical_keycode
	var keys := [[KEY_Q, KEY_A], [KEY_W, KEY_S], [KEY_E, KEY_D], [KEY_R, KEY_F]]
	for v in mini(turns.size(), keys.size()):
		if k == keys[v][0]:
			_turn(v, 1)
			return true
		if k == keys[v][1]:
			_turn(v, -1)
			return true
	return false


func _valve_pos(v: int) -> Vector2:
	var cnt := turns.size()
	return Vector2(480 + (v - (cnt - 1) * 0.5) * 190, 470)


func _gauge_pos(g: int) -> Vector2:
	var cnt := m.size()
	return Vector2(480 + (g - (cnt - 1) * 0.5) * 190, 215)


func _tick(delta: float) -> void:
	var all_ok := true
	for g in m.size():
		var val := float(_value(g))
		# Стрелка с инерцией и дрожанием.
		_needle[g] = lerpf(_needle[g], val, 1.0 - exp(-4.0 * delta))
		if _value(g) != int(target[g]):
			all_ok = false
	for v in turns.size():
		_wheel_rot[v] = lerpf(_wheel_rot[v], turns[v] * 0.9, 1.0 - exp(-8.0 * delta))
	_steam = maxf(_steam - delta, 0.0)
	if all_ok:
		_hold += delta
		if _hold > 0.7:
			solve("pz_steam_release")
	else:
		_hold = 0.0


func _draw_puzzle(cv: Control) -> void:
	panel(Rect2(140, 100, 680, 500), Color(0.3, 0.32, 0.33))
	var top := _scale_max()
	# Трубы от вентилей к манометрам.
	for v in turns.size():
		var vp := _valve_pos(v)
		for g in m.size():
			var k := int(m[g][v])
			if k == 0:
				continue
			var gp := _gauge_pos(g) + Vector2(0, 70)
			var col := Color(0.55, 0.42, 0.25).lerp(Color(0.8, 0.6, 0.3), 0.3 * (k - 1))
			var mid := Vector2(vp.x, 380 - v * 14)
			cv.draw_polyline(PackedVector2Array([vp - Vector2(0, 50), mid, Vector2(gp.x, mid.y), gp]), col.darkened(0.5), 16.0)
			cv.draw_polyline(PackedVector2Array([vp - Vector2(0, 50), mid, Vector2(gp.x, mid.y), gp]), col, 10.0)
			if k > 1:
				text(Vector2(gp.x + 8, mid.y - 6), "×%d" % k, 16, Color(1, 0.85, 0.5), HORIZONTAL_ALIGNMENT_LEFT, -1, OSWALD)
	# Манометры.
	for g in m.size():
		var c := _gauge_pos(g)
		var r := 66.0
		cv.draw_circle(c, r + 8, Color(0.45, 0.4, 0.3))
		cv.draw_circle(c, r, Color(0.9, 0.88, 0.8))
		var a0 := PI * 0.75
		var a1 := PI * 2.25
		# Зелёная зона: ровно целевое значение (±0.5 деления).
		var tz := float(target[g])
		var za := lerpf(a0, a1, (tz - 0.5) / top)
		var zb := lerpf(a0, a1, (tz + 0.5) / top)
		cv.draw_arc(c, r - 12, za, zb, 12, Color(0.2, 0.7, 0.25), 14.0)
		cv.draw_arc(c, r - 12, lerpf(a0, a1, 0.85), a1, 12, Color(0.8, 0.2, 0.15, 0.7), 14.0)
		for i in top + 1:
			var a := lerpf(a0, a1, float(i) / top)
			cv.draw_line(c + Vector2(cos(a), sin(a)) * (r - 4), c + Vector2(cos(a), sin(a)) * (r - 16 if i % 2 == 0 else r - 10), Color(0.1, 0.1, 0.1), 2.0)
		var nv := _needle[g] + sin(t * 23.0 + g) * 0.06
		var na := lerpf(a0, a1, clampf(nv / top, 0.0, 1.0))
		cv.draw_line(c, c + Vector2(cos(na), sin(na)) * (r - 10), Color(0.75, 0.1, 0.05), 4.0)
		cv.draw_circle(c, 7, Color(0.2, 0.2, 0.2))
		var ok := _value(g) == int(target[g])
		lamp(c + Vector2(0, 34), 6, Color(0.35, 1.0, 0.4) if ok else Color(1.0, 0.3, 0.2), true)
		text(Vector2(c.x - 60, c.y - r - 14), tr("PZ_VALVES_PIPE_FMT") % (g + 1), 15, Color(0.9, 0.88, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 120)
	# Вентили.
	for v in turns.size():
		var c := _valve_pos(v)
		var rot := _wheel_rot[v]
		cv.draw_circle(c, 44, Color(0.55, 0.08, 0.06).darkened(0.4))
		cv.draw_arc(c, 38, 0, TAU, 32, Color(0.7, 0.12, 0.08), 10.0)
		for s in 5:
			var a := rot + s * TAU / 5.0
			cv.draw_line(c, c + Vector2(cos(a), sin(a)) * 36, Color(0.65, 0.1, 0.07), 7.0)
		cv.draw_circle(c, 12, Color(0.3, 0.3, 0.3))
		text(Vector2(c.x - 40, c.y + 76), "%d / %d" % [turns[v], max_turn], 16, Color(0.9, 0.9, 0.85), HORIZONTAL_ALIGNMENT_CENTER, 80)
		button(Rect2(c.x - 88, c.y - 20, 38, 40), "-", "-%d" % v, Color(0.3, 0.3, 0.32), Color.WHITE, 26)
		button(Rect2(c.x + 50, c.y - 20, 38, 40), "+", "+%d" % v, Color(0.3, 0.3, 0.32), Color.WHITE, 26)
		var keys := ["Q/A", "W/S", "E/D", "R/F"]
		if v < keys.size():
			text(Vector2(c.x - 40, c.y + 96), keys[v], 12, Color(0.6, 0.6, 0.55), HORIZONTAL_ALIGNMENT_CENTER, 80)
	if _steam > 0.0:
		for i in 6:
			var p := Vector2(480 + sin(t * 3.0 + i) * 200, 360 - (1.0 - _steam) * 80 - i * 8)
			cv.draw_circle(p, 18 + i * 3, Color(1, 1, 1, 0.05 * _steam))
