class_name PzDosage
extends PuzzleOverlay
## Шкаф с лекарствами (больница). На шкафу номер пациента. На стене висит
## лист назначений: какому пациенту сколько каждого препарата. Набери дозы
## в три шприца и нажми «Ввести».
## params: {"patient": "17-B", "dose": [a, b, c], "drugs": [индексы названий], "max": 9}

const DRUG_COLS := [Color(0.85, 0.25, 0.2), Color(0.25, 0.55, 0.9), Color(0.95, 0.75, 0.2), Color(0.3, 0.8, 0.45), Color(0.75, 0.4, 0.85)]

var patient := "00"
var dose: Array = [1, 2, 3]
var drugs: Array = [0, 1, 2]
var mx := 9
var cur: Array = [0, 0, 0]
var _fill: Array[float] = [0.0, 0.0, 0.0]


func _build() -> void:
	title_key = "PZ_DOSAGE_TITLE"
	hint_key = "PZ_DOSAGE_HINT"
	patient = str(params.get("patient", "17-B"))
	dose = params.get("dose", dose)
	drugs = params.get("drugs", drugs)
	mx = int(params.get("max", 9))


func _change(i: int, d: int) -> void:
	var v := clampi(int(cur[i]) + d, 0, mx)
	if v == cur[i]:
		return
	cur[i] = v
	Audio.play_2d("pz_syringe", -6.0, 0.9 + v * 0.03)


func _on_button(id) -> void:
	var s := str(id)
	if s == "go":
		var ok := true
		for i in 3:
			if int(cur[i]) != int(dose[i]):
				ok = false
		if ok:
			solve("pz_cabinet_open")
		else:
			fail("PZ_DOSAGE_WRONG", "pz_error")
		return
	_change(int(s.substr(1)), 1 if s.begins_with("+") else -1)


func _on_wheel(pos: Vector2, dir: int) -> void:
	for i in 3:
		if absf(pos.x - _col_x(i)) < 80:
			_change(i, -dir)


func _on_key(e: InputEventKey) -> bool:
	var keys := [[KEY_Q, KEY_A], [KEY_W, KEY_S], [KEY_E, KEY_D]]
	for i in 3:
		if e.physical_keycode == keys[i][0]:
			_change(i, 1)
			return true
		if e.physical_keycode == keys[i][1]:
			_change(i, -1)
			return true
	if e.physical_keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		_on_button("go")
		return true
	return false


func _col_x(i: int) -> float:
	return 300.0 + i * 180.0


func _tick(delta: float) -> void:
	for i in 3:
		_fill[i] = lerpf(_fill[i], float(cur[i]), 1.0 - exp(-10.0 * delta))


func _draw_puzzle(cv: Control) -> void:
	# Шкаф: белый металл, красный крест.
	panel(Rect2(170, 100, 620, 500), Color(0.84, 0.86, 0.84))
	cv.draw_rect(Rect2(452, 116, 56, 16), Color(0.8, 0.1, 0.08))
	cv.draw_rect(Rect2(472, 104, 16, 40), Color(0.8, 0.1, 0.08))
	# Бирка пациента.
	cv.draw_rect(Rect2(330, 150, 300, 50), Color(0.98, 0.96, 0.86))
	cv.draw_rect(Rect2(330, 150, 300, 50), Color(0.4, 0.4, 0.35), false, 2.0)
	text(Vector2(330, 184), tr("PZ_DOSAGE_PATIENT_FMT") % patient, 24, Color(0.12, 0.12, 0.12), HORIZONTAL_ALIGNMENT_CENTER, 300, OSWALD)
	for i in 3:
		var x := _col_x(i)
		var col: Color = DRUG_COLS[int(drugs[i]) % DRUG_COLS.size()]
		var name := tr("PZ_DRUG_%d" % int(drugs[i]))
		text(Vector2(x - 80, 234), name, 18, Color(0.15, 0.15, 0.15), HORIZONTAL_ALIGNMENT_CENTER, 160, OSWALD)
		# Шприц вертикально: цилиндр, шкала, поршень.
		var top := 270.0
		var h := 196.0
		var barrel := Rect2(x - 26, top, 52, h)
		cv.draw_rect(barrel.grow(3), Color(0.55, 0.6, 0.62))
		cv.draw_rect(barrel, Color(0.92, 0.96, 0.98, 0.9))
		var fh := h * _fill[i] / mx
		cv.draw_rect(Rect2(x - 24, top + h - fh, 48, fh), Color(col.r, col.g, col.b, 0.85))
		for k in mx + 1:
			var y := top + h - h * k / mx
			cv.draw_line(Vector2(x - 26, y), Vector2(x - (8 if k % 5 == 0 else 14), y), Color(0.2, 0.2, 0.2), 2.0)
		# Поршень.
		var py := top + h - fh
		cv.draw_rect(Rect2(x - 24, py - 8, 48, 8), Color(0.2, 0.2, 0.22))
		cv.draw_rect(Rect2(x - 4, top - 18, 8, py - top + 10), Color(0.7, 0.72, 0.74))
		cv.draw_rect(Rect2(x - 22, top - 24, 44, 8), Color(0.25, 0.25, 0.27))
		# Игла.
		cv.draw_rect(Rect2(x - 6, top + h, 12, 14), Color(0.6, 0.65, 0.66))
		cv.draw_line(Vector2(x, top + h + 14), Vector2(x, top + h + 44), Color(0.8, 0.82, 0.84), 2.0)
		text(Vector2(x - 40, top + h + 74), tr("PZ_ML_FMT") % int(cur[i]), 22, Color(0.1, 0.1, 0.1), HORIZONTAL_ALIGNMENT_CENTER, 80, OSWALD)
		button(Rect2(x + 34, top + 40, 40, 40), "+", "+%d" % i, Color(0.35, 0.4, 0.42), Color.WHITE, 24)
		button(Rect2(x + 34, top + 150, 40, 40), "-", "-%d" % i, Color(0.35, 0.4, 0.42), Color.WHITE, 24)
	button(Rect2(400, 552, 160, 40), tr("PZ_INJECT"), "go", Color(0.7, 0.15, 0.12), Color.WHITE, 20)
