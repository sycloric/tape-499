class_name PzWires
extends PuzzleOverlay
## Распределительная коробка (склад). Слева провода разных цветов, справа
## клеммы со значками. На стене комнаты висит схема: какой цвет к какому значку.
## Соединил все — жми «Проверка». Неверно — искры и удар током.
## params: {"n": 4, "colors": [индексы цветов], "symbols": [значок для цвета i],
##          "order": [порядок значков справа]}

signal shocked

var n := 4
var colors: Array = []
var answer: Array = []      ## answer[i] = значок для провода i
var order: Array = []       ## значки справа сверху вниз
var links := {}             ## провод i → клемма j (индекс в order)
var _sel := -1
var _spark := {}            ## клемма → сила искры
var _powered := 0.0


func _build() -> void:
	title_key = "PZ_WIRES_TITLE"
	hint_key = "PZ_WIRES_HINT"
	colors = params.get("colors", [0, 1, 2, 3])
	n = colors.size()
	answer = params.get("symbols", [0, 1, 2, 3])
	order = params.get("order", [3, 2, 1, 0])


func _left_pos(i: int) -> Vector2:
	return Vector2(250, 190 + i * (330.0 / maxi(n - 1, 1)) if n > 1 else 350)


func _right_pos(j: int) -> Vector2:
	return Vector2(710, 190 + j * (330.0 / maxi(n - 1, 1)) if n > 1 else 350)


func _on_button(id) -> void:
	var s := str(id)
	if s == "test":
		_test()
	elif s.begins_with("L"):
		var i := int(s.substr(1))
		_sel = -1 if _sel == i else i
		if links.has(i) and _sel == i:
			links.erase(i)
		Audio.play_2d("pz_plug", -6.0, 1.15)
	elif s.begins_with("R"):
		var j := int(s.substr(1))
		if _sel < 0:
			# Клик по занятой клемме снимает провод.
			for k in links.keys():
				if links[k] == j:
					links.erase(k)
					Audio.play_2d("pz_plug", -6.0, 0.8)
			return
		for k in links.keys():
			if links[k] == j:
				links.erase(k)
		links[_sel] = j
		_sel = -1
		Audio.play_2d("pz_plug", -3.0, randf_range(0.95, 1.05))


func _test() -> void:
	if links.size() < n:
		fail("PZ_WIRES_NOT_ALL")
		return
	var wrong := []
	for i in n:
		if order[links[i]] != answer[i]:
			wrong.append(links[i])
	if wrong.is_empty():
		_powered = 1.0
		solve("pz_power_up")
		return
	for j in wrong:
		_spark[j] = 1.0
	Audio.play_2d("pz_spark", 0.0)
	fail("", "")
	message(tr("PZ_WIRES_WRONG_FMT") % wrong.size())
	shocked.emit()


func _tick(delta: float) -> void:
	for k in _spark.keys():
		_spark[k] = maxf(_spark[k] - delta * 1.5, 0.0)


func _draw_puzzle(cv: Control) -> void:
	panel(Rect2(150, 110, 660, 490), Color(0.33, 0.35, 0.3))
	# Жёлто-чёрная полоса и молния.
	for i in 14:
		cv.draw_rect(Rect2(170 + i * 44, 124, 22, 12), Color(0.9, 0.72, 0.1))
	text(Vector2(150, 166), tr("PZ_WIRES_LABEL"), 15, Color(0.92, 0.9, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 660)
	cv.draw_rect(Rect2(205, 170, 550, 380), Color(0.12, 0.13, 0.12))
	# Провода (уже соединённые).
	for i in links.keys():
		_wire(cv, _left_pos(i), _right_pos(links[i]), PzDraw.WIRE_COLORS[colors[i]], 0.0)
	var mp := _canvas.get_local_mouse_position() * VIEW / _canvas.size
	if _sel >= 0:
		_wire(cv, _left_pos(_sel), mp, PzDraw.WIRE_COLORS[colors[_sel]], 0.3)
	# Левые штекеры.
	for i in n:
		var p := _left_pos(i)
		var col: Color = PzDraw.WIRE_COLORS[colors[i]]
		cv.draw_line(Vector2(160, p.y), p, col.darkened(0.3), 10.0)
		var r := Rect2(p - Vector2(26, 20), Vector2(52, 40))
		var hot := hotspot(r, "L%d" % i)
		cv.draw_rect(r, Color(0.2, 0.2, 0.19))
		cv.draw_rect(r.grow(-5), col)
		if hot or _sel == i:
			cv.draw_rect(r.grow(4), Color(1, 0.95, 0.6, 0.6 if _sel == i else 0.3), false, 3.0)
		text(Vector2(160, p.y - 26), tr(PzDraw.WIRE_NAMES[colors[i]]), 13, col.lightened(0.3), HORIZONTAL_ALIGNMENT_LEFT, 120)
	# Правые клеммы.
	for j in n:
		var p := _right_pos(j)
		var r := Rect2(p - Vector2(30, 28), Vector2(60, 56))
		var hot := hotspot(r, "R%d" % j)
		cv.draw_rect(r, Color(0.55, 0.52, 0.42))
		cv.draw_rect(r.grow(-4), Color(0.86, 0.83, 0.72))
		PzDraw.shape(cv, order[j], p, 16, Color(0.12, 0.1, 0.08), 4.0)
		cv.draw_circle(p + Vector2(-38, 0), 8, Color(0.65, 0.6, 0.45))
		if hot:
			cv.draw_rect(r.grow(4), Color(1, 0.95, 0.6, 0.35), false, 3.0)
		if _spark.get(j, 0.0) > 0.0:
			sparks(p + Vector2(-38, 0), _spark[j], j * 31)
	# Схема со стены, если её уже прочитали.
	if params.get("legend", false):
		cv.draw_rect(Rect2(822, 180, 126, 40 + n * 50), Color(0.88, 0.85, 0.72))
		text(Vector2(822, 204), tr("PZ_MEMO"), 15, Color(0.25, 0.2, 0.15), HORIZONTAL_ALIGNMENT_CENTER, 126, OSWALD)
		for i in n:
			var y := 240.0 + i * 50.0
			cv.draw_rect(Rect2(836, y - 9, 40, 18), PzDraw.WIRE_COLORS[colors[i]])
			cv.draw_line(Vector2(880, y), Vector2(898, y), Color(0.2, 0.2, 0.2), 2.0)
			cv.draw_colored_polygon(PackedVector2Array([Vector2(898, y - 5), Vector2(904, y), Vector2(898, y + 5)]), Color(0.2, 0.2, 0.2))
			PzDraw.shape(cv, answer[i], Vector2(918, y), 13, Color(0.12, 0.1, 0.08), 3.0)
	var all := links.size() == n
	button(Rect2(400, 556, 160, 40), tr("PZ_TEST"), "test", Color(0.55, 0.42, 0.1) if all else Color(0.3, 0.28, 0.24), Color(1, 0.95, 0.8), 20)
	lamp(Vector2(590, 576), 9, Color(0.35, 1.0, 0.4), _powered > 0.0)


func _wire(cv: Control, a: Vector2, b: Vector2, col: Color, wobble: float) -> void:
	var pts := PackedVector2Array()
	var sag := 40.0 + absf(b.y - a.y) * 0.1
	for k in 21:
		var u := k / 20.0
		var p := a.lerp(b, u)
		p.y += sin(u * PI) * sag + sin(t * 6.0 + u * 8.0) * 3.0 * wobble
		pts.append(p)
	cv.draw_polyline(pts, col.darkened(0.55), 9.0, true)
	cv.draw_polyline(pts, col, 6.0, true)
	cv.draw_circle(b, 7.0, col.darkened(0.2))
