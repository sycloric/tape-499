class_name PzSafe
extends PuzzleOverlay
## Сейф с кодовым диском (отель). Три числа 0–39 с записки. Крути диск
## (A/D, стрелки, колесо мыши или кнопки) и ставь число (Пробел или «Ввод»).
## Если на записке не хватает числа, слушай: на нужном делении щелчок громче,
## а диск чуть вздрагивает.
## params: {"combo": [a, b, c], "known": 2|3}

const TICKS := 40

var combo: Array = [10, 20, 30]
var known := 3
var dial := 0
var entered: Array = []
var _rot := 0.0
var _jolt := 0.0
var _last_dir := 0


func _build() -> void:
	title_key = "PZ_SAFE_TITLE"
	hint_key = "PZ_SAFE_HINT" if int(params.get("known", 3)) >= 3 else "PZ_SAFE_HINT_LISTEN"
	combo = params.get("combo", combo)
	known = int(params.get("known", 3))


func _rotate(d: int) -> void:
	dial = posmod(dial + d, TICKS)
	_last_dir = d
	var idx := entered.size()
	var heavy := idx < combo.size() and dial == int(combo[idx])
	if heavy:
		Audio.play_2d("pz_dial_heavy", 0.0)
		_jolt = 1.0
	else:
		Audio.play_2d("pz_dial_tick", -6.0, randf_range(0.95, 1.08))


func _set_number() -> void:
	entered.append(dial)
	Audio.play_2d("pz_dial_set", -2.0)
	if entered.size() == combo.size():
		var ok := true
		for i in combo.size():
			if int(entered[i]) != int(combo[i]):
				ok = false
		if ok:
			solve("pz_safe_open")
		else:
			get_tree().create_timer(0.3).timeout.connect(func():
				if _closing:
					return
				fail("PZ_SAFE_WRONG", "pz_safe_bad")
				entered.clear())


func _on_button(id) -> void:
	match str(id):
		"l": _rotate(-1)
		"r": _rotate(1)
		"ll": for i in 5: _rotate(-1)
		"rr": for i in 5: _rotate(1)
		"set": _set_number()
		"clr":
			entered.clear()
			Audio.play_2d("pz_dial_tick", -4.0, 0.6)


func _on_wheel(_pos: Vector2, dir: int) -> void:
	_rotate(dir)


func _on_key(e: InputEventKey) -> bool:
	match e.physical_keycode:
		KEY_A, KEY_LEFT:
			_rotate(-1)
		KEY_D, KEY_RIGHT:
			_rotate(1)
		KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_E:
			_set_number()
		KEY_BACKSPACE:
			_on_button("clr")
		_:
			return false
	return true


func _tick(delta: float) -> void:
	var target := -dial * TAU / TICKS
	# Кратчайший путь к нужному углу.
	var diff := wrapf(target - _rot, -PI, PI)
	_rot += diff * (1.0 - exp(-14.0 * delta))
	_jolt = maxf(_jolt - delta * 4.0, 0.0)


func _draw_puzzle(cv: Control) -> void:
	# Дверца сейфа.
	panel(Rect2(220, 100, 520, 500), Color(0.22, 0.24, 0.23))
	cv.draw_rect(Rect2(250, 136, 460, 434), Color(0.16, 0.17, 0.17), false, 4.0)
	text(Vector2(220, 124), tr("PZ_SAFE_LABEL"), 15, Color(0.85, 0.75, 0.45), HORIZONTAL_ALIGNMENT_CENTER, 520, OSWALD)
	var c := Vector2(480, 330) + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * 2.5 * _jolt
	var r := 140.0
	cv.draw_circle(c, r + 18, Color(0.55, 0.5, 0.38))
	cv.draw_circle(c, r + 10, Color(0.12, 0.12, 0.12))
	cv.draw_circle(c, r, Color(0.18, 0.18, 0.19))
	for i in TICKS:
		var a := _rot + i * TAU / TICKS - PI * 0.5
		var dirv := Vector2(cos(a), sin(a))
		var long := i % 5 == 0
		cv.draw_line(c + dirv * (r - 4), c + dirv * (r - (22 if long else 12)), Color(0.9, 0.88, 0.8), 3.0 if long else 1.5)
		if long:
			var tp := c + dirv * (r - 40)
			text(tp + Vector2(-20, 8), str(i), 20, Color(0.95, 0.92, 0.85), HORIZONTAL_ALIGNMENT_CENTER, 40, OSWALD)
	cv.draw_circle(c, 46, Color(0.3, 0.3, 0.31))
	cv.draw_circle(c, 38, Color(0.42, 0.42, 0.44))
	cv.draw_line(c + Vector2(cos(_rot - PI * 0.5), sin(_rot - PI * 0.5)) * 10, c + Vector2(cos(_rot - PI * 0.5), sin(_rot - PI * 0.5)) * 36, Color(0.15, 0.15, 0.15), 6.0)
	# Метка сверху.
	var top := Vector2(c.x, c.y - r - 22)
	cv.draw_colored_polygon(PackedVector2Array([top + Vector2(-10, -10), top + Vector2(10, -10), top + Vector2(0, 8)]), Color(0.9, 0.2, 0.1))
	text(Vector2(c.x - 40, c.y + 12), "%02d" % dial, 28, Color(1, 0.85, 0.5), HORIZONTAL_ALIGNMENT_CENTER, 80, OSWALD)
	# Введённые числа.
	for i in combo.size():
		var box := Rect2(310 + i * 120, 500, 100, 46)
		cv.draw_rect(box, Color(0.08, 0.08, 0.08))
		cv.draw_rect(box, Color(0.6, 0.55, 0.4), false, 2.0)
		var s := "--"
		if i < entered.size():
			s = "%02d" % int(entered[i])
		text(Vector2(box.position.x, box.position.y + 34), s, 28, Color(0.95, 0.85, 0.5), HORIZONTAL_ALIGNMENT_CENTER, 100, OSWALD)
	button(Rect2(120, 290, 70, 40), "<<", "ll", Color(0.3, 0.3, 0.32), Color.WHITE, 18)
	button(Rect2(120, 340, 70, 40), "<", "l", Color(0.3, 0.3, 0.32), Color.WHITE, 18)
	button(Rect2(770, 290, 70, 40), ">>", "rr", Color(0.3, 0.3, 0.32), Color.WHITE, 18)
	button(Rect2(770, 340, 70, 40), ">", "r", Color(0.3, 0.3, 0.32), Color.WHITE, 18)
	button(Rect2(760, 500, 100, 46), tr("PZ_SET"), "set", Color(0.25, 0.42, 0.25), Color.WHITE, 20)
	button(Rect2(100, 500, 100, 46), tr("PZ_RESET"), "clr", Color(0.45, 0.22, 0.18), Color.WHITE, 18)
