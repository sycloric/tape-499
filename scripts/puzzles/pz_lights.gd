class_name PzLights
extends PuzzleOverlay
## Щит освещения (офисы). Рубильник переключает свою лампу и соседние
## (сверху, снизу, слева, справа). Нужно зажечь все лампы.
## params: {"n": 3|4, "presses": [индексы], "seed": int}

var n := 3
var cells: Array[bool] = []
var start: Array[bool] = []
var moves := 0
var _anim: Array[float] = []


func _build() -> void:
	title_key = "PZ_LIGHTS_TITLE"
	hint_key = "PZ_LIGHTS_HINT"
	n = int(params.get("n", 3))
	cells.resize(n * n)
	cells.fill(true)
	_anim.resize(n * n)
	_anim.fill(0.0)
	# Состояние получено нажатиями от решённого, поэтому всегда решаемо.
	for p in params.get("presses", [0, 4]):
		_toggle(int(p), false)
	if cells.all(func(c): return c):
		_toggle(0, false)
	start = cells.duplicate()


func _toggle(i: int, fx := true) -> void:
	var x := i % n
	var y := i / n
	for d in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var nx: int = x + d.x
		var ny: int = y + d.y
		if nx >= 0 and ny >= 0 and nx < n and ny < n:
			var j := ny * n + nx
			cells[j] = not cells[j]
			if fx:
				_anim[j] = 1.0


func _on_button(id) -> void:
	if str(id) == "reset":
		cells = start.duplicate()
		moves = 0
		Audio.play_2d("pz_switch", -6.0, 0.8)
		return
	var i := int(id)
	_toggle(i)
	moves += 1
	Audio.play_2d("pz_switch", -4.0, randf_range(0.95, 1.08))
	if cells.all(func(c): return c):
		solve("pz_power_up")


func _on_key(e: InputEventKey) -> bool:
	var k := e.physical_keycode
	if n == 3 and k >= KEY_1 and k <= KEY_9:
		_on_button(k - KEY_1)
		return true
	if k == KEY_R:
		_on_button("reset")
		return true
	return false


func _tick(delta: float) -> void:
	for i in _anim.size():
		_anim[i] = move_toward(_anim[i], 0.0, delta * 4.0)


func _draw_puzzle(cv: Control) -> void:
	var cell := 108.0 if n == 3 else 86.0
	var total := cell * n
	var origin := Vector2(480 - total * 0.5, 150)
	panel(Rect2(origin - Vector2(40, 50), Vector2(total + 80, total + 135)), Color(0.36, 0.38, 0.34))
	text(Vector2(origin.x - 40, origin.y - 18), tr("PZ_LIGHTS_LABEL"), 15, Color(0.9, 0.85, 0.6), HORIZONTAL_ALIGNMENT_CENTER, total + 80)
	for i in n * n:
		var x := i % n
		var y := i / n
		var c := origin + Vector2((x + 0.5) * cell, (y + 0.5) * cell)
		var on := cells[i]
		# Лампа.
		lamp(c + Vector2(0, -cell * 0.18), cell * 0.16, Color(1.0, 0.86, 0.45), on)
		if _anim[i] > 0.0:
			cv.draw_circle(c + Vector2(0, -cell * 0.18), cell * 0.3 * _anim[i], Color(1, 1, 0.8, 0.25 * _anim[i]))
		# Тумблер.
		var base := Rect2(c + Vector2(-16, cell * 0.06), Vector2(32, 34))
		cv.draw_rect(base, Color(0.12, 0.12, 0.11))
		var up := on
		var lever_end := c + Vector2(0, cell * 0.06 + (2 if up else 32))
		cv.draw_line(c + Vector2(0, cell * 0.06 + 17), lever_end, Color(0.8, 0.8, 0.78), 7.0)
		cv.draw_circle(lever_end, 6.0, Color(0.85, 0.15, 0.1) if not on else Color(0.2, 0.7, 0.25))
		if hotspot(Rect2(c - Vector2(cell, cell) * 0.46, Vector2(cell, cell) * 0.92), i):
			cv.draw_rect(Rect2(c - Vector2(cell, cell) * 0.46, Vector2(cell, cell) * 0.92), Color(1, 0.9, 0.6, 0.3), false, 2.0)
	var lit := cells.count(true)
	text(Vector2(origin.x - 40, origin.y + total + 22), tr("PZ_LIGHTS_COUNT_FMT") % [lit, n * n, moves], 16, Color(0.85, 0.85, 0.8), HORIZONTAL_ALIGNMENT_CENTER, total + 80)
	button(Rect2(480 - 70, origin.y + total + 34, 140, 38), tr("PZ_RESET"), "reset", Color(0.35, 0.3, 0.25), Color(0.95, 0.9, 0.8), 18)
