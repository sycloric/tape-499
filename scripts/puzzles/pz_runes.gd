class_name PzRunes
extends PuzzleOverlay
## Кольца со знаками (глубина). Поверни кольца, чтобы под меткой сверху
## встали знаки с росписи на стене (от внешнего кольца к внутреннему).
## На сложных уровнях кольца сцеплены: поворот кольца тянет следующее
## в обратную сторону.
## params: {"rings": [[знаки кольца]...], "target": [знак на кольцо],
##          "start": [поворот], "linked": bool}

const SLOTS := 8

var rings: Array = []
var target: Array = []
var pos: Array = []          ## Сколько шагов повёрнуто каждое кольцо.
var linked := false
var _ang: Array[float] = []
var _sel := 0


func _build() -> void:
	title_key = "PZ_RUNES_TITLE"
	hint_key = "PZ_RUNES_HINT_LINKED" if params.get("linked", false) else "PZ_RUNES_HINT"
	rings = params.get("rings", [[0, 1, 2, 3, 4, 5, 6, 7], [7, 6, 5, 4, 3, 2, 1, 0], [2, 4, 6, 0, 1, 3, 5, 7]])
	target = params.get("target", [0, 1, 2])
	pos = (params.get("start", [0, 0, 0]) as Array).duplicate()
	linked = bool(params.get("linked", false))
	for i in rings.size():
		_ang.append(-int(pos[i]) * TAU / SLOTS)


func _top(i: int) -> int:
	return int(rings[i][posmod(int(pos[i]), SLOTS)])


func _turn(i: int, d: int) -> void:
	pos[i] = posmod(int(pos[i]) + d, SLOTS)
	if linked and i + 1 < rings.size():
		pos[i + 1] = posmod(int(pos[i + 1]) - d, SLOTS)
	Audio.play_2d("pz_stone", -3.0, randf_range(0.85, 1.0) + i * 0.08)
	var ok := true
	for k in rings.size():
		if _top(k) != int(target[k]):
			ok = false
	if ok:
		get_tree().create_timer(0.35).timeout.connect(func(): solve("pz_runes_ok"))


func _radius(i: int) -> float:
	return 230.0 - i * 52.0


func _on_click(p: Vector2, b: int) -> void:
	if b != MOUSE_BUTTON_LEFT:
		return
	var c := Vector2(480, 340)
	var d := p.distance_to(c)
	for i in rings.size():
		var r := _radius(i)
		if d <= r + 4 and d > r - 50:
			_sel = i
			_turn(i, 1 if p.x >= c.x else -1)
			return


func _on_wheel(p: Vector2, dir: int) -> void:
	var c := Vector2(480, 340)
	var d := p.distance_to(c)
	for i in rings.size():
		var r := _radius(i)
		if d <= r + 4 and d > r - 50:
			_sel = i
			_turn(i, dir)
			return


func _on_key(e: InputEventKey) -> bool:
	match e.physical_keycode:
		KEY_W, KEY_UP:
			_sel = posmod(_sel - 1, rings.size())
		KEY_S, KEY_DOWN:
			_sel = posmod(_sel + 1, rings.size())
		KEY_A, KEY_LEFT:
			_turn(_sel, -1)
		KEY_D, KEY_RIGHT:
			_turn(_sel, 1)
		_:
			return false
	Audio.play_2d("pz_switch", -12.0, 1.4)
	return true


func _tick(delta: float) -> void:
	for i in rings.size():
		var tgt := -int(pos[i]) * TAU / SLOTS
		_ang[i] += wrapf(tgt - _ang[i], -PI, PI) * (1.0 - exp(-10.0 * delta))


func _draw_puzzle(cv: Control) -> void:
	var c := Vector2(480, 340)
	# Каменная плита.
	cv.draw_circle(c + Vector2(6, 10), 262, Color(0, 0, 0, 0.5))
	cv.draw_circle(c, 262, Color(0.2, 0.18, 0.2))
	cv.draw_circle(c, 252, Color(0.27, 0.24, 0.26))
	for i in rings.size():
		var r := _radius(i)
		var base := Color(0.33, 0.29, 0.31) if i % 2 == 0 else Color(0.29, 0.25, 0.27)
		if i == _sel:
			base = base.lightened(0.08)
		cv.draw_circle(c, r, base.darkened(0.3))
		cv.draw_circle(c, r - 3, base)
		cv.draw_arc(c, r - 50, 0, TAU, 64, Color(0.1, 0.08, 0.1), 3.0)
		for s in SLOTS:
			var a := -PI * 0.5 + _ang[i] + s * TAU / SLOTS
			var p := c + Vector2(cos(a), sin(a)) * (r - 25)
			var on_top := posmod(int(pos[i]), SLOTS) == s
			var match_ok := on_top and int(rings[i][s]) == int(target[i])
			var gc := Color(0.9, 0.35, 0.25) if match_ok else Color(0.75, 0.7, 0.62)
			if on_top and match_ok:
				cv.draw_circle(p, 22, Color(1.0, 0.3, 0.15, 0.18 + 0.08 * sin(t * 5.0)))
			PzDraw.glyph(cv, int(rings[i][s]), p, 15, gc, a + PI * 0.5, 3.0)
	cv.draw_circle(c, 70, Color(0.14, 0.12, 0.13))
	PzDraw.glyph(cv, 0, c, 34, Color(0.55, 0.12, 0.1, 0.6 + 0.3 * sin(t * 2.0)), 0.0, 4.0)
	# Метка сверху.
	var mk := c + Vector2(0, -262)
	cv.draw_colored_polygon(PackedVector2Array([mk + Vector2(-16, -22), mk + Vector2(16, -22), mk + Vector2(0, 6)]), Color(0.85, 0.15, 0.1))
	# Подсказка: что нужно (видна только после прочтения росписи).
	if params.get("show_target", false):
		for i in target.size():
			PzDraw.glyph(cv, int(target[i]), Vector2(820, 220 + i * 60), 18, Color(0.9, 0.85, 0.7), 0.0)
	text(Vector2(40, 580), tr("PZ_RUNES_KEYS"), 14, Color(0.7, 0.68, 0.6), HORIZONTAL_ALIGNMENT_LEFT, 400)
