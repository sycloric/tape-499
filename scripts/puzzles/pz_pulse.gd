class_name PzPulse
extends PuzzleOverlay
## Кардиомонитор (больница). Замок открывается в такт пульсу: жми Пробел,
## E или ЛКМ, когда пик проходит через рамку. Нужно попасть N раз подряд;
## промах отнимает одно попадание, пропущенный удар тоже.
## params: {"bpm": 70, "need": 5, "accel": 4}

var bpm := 70.0
var need := 5
var accel := 4.0
var hits := 0
var _beats: Array[float] = []   ## x-координаты пиков (едут влево)
var _next := 0.4
var _flat := 0.0
var _flash_ok := 0.0
var _speed := 220.0
const WIN_X := 300.0
const WIN_W := 46.0
const SCR := Rect2(140, 150, 680, 300)


func _build() -> void:
	title_key = "PZ_PULSE_TITLE"
	hint_key = "PZ_PULSE_HINT"
	bpm = float(params.get("bpm", 70))
	need = int(params.get("need", 5))
	accel = float(params.get("accel", 4))


func _tick(delta: float) -> void:
	_flat = maxf(_flat - delta, 0.0)
	_flash_ok = maxf(_flash_ok - delta * 3.0, 0.0)
	var cur := bpm + hits * accel
	_next -= delta
	if _next <= 0.0:
		_beats.append(SCR.end.x)
		_next = 60.0 / cur * randf_range(0.88, 1.12)
	for i in range(_beats.size() - 1, -1, -1):
		_beats[i] -= _speed * delta
		# Удар прошёл рамку, а нажатия не было.
		if _beats[i] < WIN_X - WIN_W * 0.5 - 4.0 and _beats[i] + _speed * delta >= WIN_X - WIN_W * 0.5 - 4.0:
			_miss(false)
		if _beats[i] < SCR.position.x:
			_beats.remove_at(i)


func _hit() -> void:
	for i in _beats.size():
		if absf(_beats[i] - WIN_X) <= WIN_W * 0.5:
			_beats.remove_at(i)
			hits += 1
			_flash_ok = 1.0
			Audio.play_2d("pz_ecg_beep", -3.0, 1.0 + hits * 0.04)
			if hits >= need:
				solve("pz_pulse_ok")
			return
	_miss(true)


func _miss(pressed: bool) -> void:
	if hits > 0:
		hits -= 1
	_flat = 0.5
	if pressed:
		fail("PZ_PULSE_MISS", "pz_ecg_flat")
	else:
		fail("PZ_PULSE_LATE", "pz_ecg_flat")


func _on_click(_pos: Vector2, b: int) -> void:
	if b == MOUSE_BUTTON_LEFT:
		_hit()


func _on_key(e: InputEventKey) -> bool:
	if e.physical_keycode in [KEY_SPACE, KEY_E, KEY_ENTER]:
		_hit()
		return true
	return false


func _trace_y(x: float) -> float:
	var base := SCR.get_center().y + 40
	var y := base
	for b in _beats:
		var d := x - b
		if d > -40 and d < 60:
			# Форма комплекса P-QRS-T.
			y -= 14.0 * exp(-pow((d + 30) / 8.0, 2))
			y += 18.0 * exp(-pow((d + 4) / 3.0, 2))
			y -= 120.0 * exp(-pow(d / 3.5, 2))
			y += 30.0 * exp(-pow((d - 5) / 3.0, 2))
			y -= 22.0 * exp(-pow((d - 35) / 10.0, 2))
	return y + sin(x * 0.3 + t * 9.0) * 1.0


func _draw_puzzle(cv: Control) -> void:
	panel(Rect2(110, 110, 740, 450), Color(0.78, 0.8, 0.78))
	cv.draw_rect(SCR.grow(6), Color(0.05, 0.06, 0.06))
	cv.draw_rect(SCR, Color(0.02, 0.08, 0.05) if _flat <= 0.0 else Color(0.18, 0.03, 0.03))
	for x in range(int(SCR.position.x), int(SCR.end.x), 20):
		cv.draw_line(Vector2(x, SCR.position.y), Vector2(x, SCR.end.y), Color(0.1, 0.3, 0.15, 0.35), 1.0)
	for y in range(int(SCR.position.y), int(SCR.end.y), 20):
		cv.draw_line(Vector2(SCR.position.x, y), Vector2(SCR.end.x, y), Color(0.1, 0.3, 0.15, 0.35), 1.0)
	# Рамка попадания.
	var wr := Rect2(WIN_X - WIN_W * 0.5, SCR.position.y + 6, WIN_W, SCR.size.y - 12)
	cv.draw_rect(wr, Color(0.3, 1.0, 0.4, 0.08 + 0.25 * _flash_ok))
	cv.draw_rect(wr, Color(0.4, 1.0, 0.5, 0.7), false, 2.0)
	# Линия пульса.
	var pts := PackedVector2Array()
	var x := SCR.position.x
	while x <= SCR.end.x:
		pts.append(Vector2(x, _trace_y(x)))
		x += 3.0
	var col := Color(0.3, 1.0, 0.45) if _flat <= 0.0 else Color(1.0, 0.3, 0.2)
	cv.draw_polyline(pts, Color(col.r, col.g, col.b, 0.25), 7.0, true)
	cv.draw_polyline(pts, col, 2.5, true)
	# Цифры монитора.
	text(Vector2(SCR.end.x - 150, SCR.position.y + 40), "HR %d" % int(bpm + hits * accel), 30, col, HORIZONTAL_ALIGNMENT_RIGHT, 140, MONO)
	text(Vector2(SCR.end.x - 150, SCR.position.y + 70), "SpO2 9%d" % (4 + hits % 5), 18, Color(0.4, 0.8, 1.0), HORIZONTAL_ALIGNMENT_RIGHT, 140, MONO)
	text(Vector2(SCR.end.x - 610, SCR.end.y - 12), tr("PZ_PULSE_LABEL"), 15, Color(0.5, 0.9, 0.6), HORIZONTAL_ALIGNMENT_RIGHT, 600, MONO)
	# Полоска попаданий.
	for i in need:
		lamp(Vector2(480 - (need - 1) * 22 + i * 44, 500), 11, Color(0.35, 1.0, 0.45), i < hits)
	text(Vector2(0, 540), tr("PZ_PULSE_KEYS"), 16, Color(0.2, 0.22, 0.2), HORIZONTAL_ALIGNMENT_CENTER, VIEW.x, OSWALD)
