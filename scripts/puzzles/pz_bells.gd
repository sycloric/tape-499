class_name PzBells
extends PuzzleOverlay
## Звонки на стойке портье (отель). Звонки звенят по очереди — повтори.
## Несколько раундов, каждый длиннее. Ошибка — тот же раунд заново.
## params: {"seq": [..], "rounds": [3, 4, 5]}

var seq: Array = []
var rounds: Array = [3, 4, 5]
var round_i := 0
var input_i := 0
var _playing := false
var _ring: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _wait := 0.8
var _show_i := 0
var _show_t := 0.0


func _build() -> void:
	title_key = "PZ_BELLS_TITLE"
	hint_key = "PZ_BELLS_HINT"
	seq = params.get("seq", [0, 2, 1, 3, 0, 1, 2])
	rounds = params.get("rounds", rounds)
	_start_round()


func _start_round() -> void:
	_playing = true
	_show_i = 0
	_show_t = 0.9
	input_i = 0


func _ring_bell(i: int) -> void:
	_ring[i] = 1.0
	Audio.play_2d("pz_bell_%d" % i, -2.0)


func _tick(delta: float) -> void:
	for i in 4:
		_ring[i] = maxf(_ring[i] - delta * 2.2, 0.0)
	if _playing:
		var speed := 0.62 - mini(round_i, 3) * 0.06 - difficulty * 0.03
		_show_t -= delta
		if _show_t <= 0.0:
			if _show_i < int(rounds[round_i]):
				_ring_bell(int(seq[_show_i]))
				_show_i += 1
				_show_t = speed
			else:
				_playing = false


func _press(i: int) -> void:
	if _playing:
		return
	_ring_bell(i)
	if int(seq[input_i]) != i:
		fail("PZ_BELLS_WRONG", "pz_bells_bad")
		get_tree().create_timer(0.9).timeout.connect(func():
			if not _closing:
				_start_round())
		_playing = true
		_show_t = 99.0
		return
	input_i += 1
	if input_i >= int(rounds[round_i]):
		round_i += 1
		if round_i >= rounds.size():
			get_tree().create_timer(0.4).timeout.connect(func(): solve("pz_bells_ok"))
			_playing = true
			_show_t = 99.0
			return
		message(tr("PZ_BELLS_ROUND_FMT") % (round_i + 1), Color(0.6, 1.0, 0.6))
		_playing = true
		_show_t = 99.0
		get_tree().create_timer(1.0).timeout.connect(func():
			if not _closing:
				_start_round())


func _on_button(id) -> void:
	_press(int(id))


func _on_key(e: InputEventKey) -> bool:
	var k := e.physical_keycode
	if k >= KEY_1 and k <= KEY_4:
		_press(k - KEY_1)
		return true
	return false


func _draw_puzzle(cv: Control) -> void:
	# Стойка из дерева.
	cv.draw_rect(Rect2(110, 330, 740, 230), Color(0.25, 0.13, 0.08))
	cv.draw_rect(Rect2(100, 310, 760, 30), Color(0.42, 0.25, 0.14))
	cv.draw_rect(Rect2(100, 310, 760, 5), Color(0.6, 0.42, 0.25))
	for i in 8:
		cv.draw_rect(Rect2(130 + i * 90, 360, 70, 180), Color(0.21, 0.11, 0.06))
	# Табличка.
	cv.draw_rect(Rect2(380, 100, 200, 46), Color(0.75, 0.6, 0.3))
	cv.draw_rect(Rect2(386, 106, 188, 34), Color(0.16, 0.1, 0.06))
	text(Vector2(380, 132), tr("PZ_BELLS_LABEL"), 18, Color(0.95, 0.8, 0.45), HORIZONTAL_ALIGNMENT_CENTER, 200, OSWALD)
	for i in 4:
		var c := Vector2(240 + i * 160, 300)
		var col: Color = PzDraw.BELL_COLORS[i]
		var swing := sin(t * 40.0) * 0.12 * _ring[i]
		var hot := hotspot(Rect2(c - Vector2(62, 110), Vector2(124, 130)), i)
		var lift := 6.0 * _ring[i]
		# Основание.
		cv.draw_rect(Rect2(c + Vector2(-56, -6), Vector2(112, 14)), Color(0.12, 0.08, 0.05))
		# Купол.
		var pts := PackedVector2Array()
		for k in 25:
			var a := PI + k * PI / 24.0
			pts.append(c + Vector2(0, -lift) + Vector2(cos(a + swing) * 50, sin(a + swing) * 62))
		cv.draw_colored_polygon(pts, col.darkened(0.15))
		cv.draw_polyline(pts, col.lightened(0.3), 3.0)
		cv.draw_circle(c + Vector2(-14, -40 - lift), 9, Color(1, 1, 1, 0.35))
		# Кнопка сверху.
		cv.draw_rect(Rect2(c + Vector2(-5, -82 - lift), Vector2(10, 18)), Color(0.2, 0.2, 0.2))
		cv.draw_circle(c + Vector2(0, -84 - lift * 2.0), 9, col.lightened(0.2))
		if _ring[i] > 0.0:
			cv.draw_arc(c + Vector2(0, -30), 80 + 30 * (1.0 - _ring[i]), PI * 1.1, PI * 1.9, 16, Color(1, 0.95, 0.7, _ring[i] * 0.6), 3.0)
		if hot and not _playing:
			cv.draw_rect(Rect2(c - Vector2(62, 110), Vector2(124, 130)), Color(1, 0.9, 0.6, 0.25), false, 2.0)
		text(Vector2(c.x - 30, c.y + 46), str(i + 1), 22, Color(0.9, 0.8, 0.6), HORIZONTAL_ALIGNMENT_CENTER, 60, OSWALD)
	# Прогресс.
	for r in rounds.size():
		lamp(Vector2(480 - (rounds.size() - 1) * 25 + r * 50, 176), 10, Color(0.4, 1.0, 0.45), r < round_i)
	var st := tr("PZ_BELLS_LISTEN") if _playing else tr("PZ_BELLS_REPEAT_FMT") % [input_i, int(rounds[mini(round_i, rounds.size() - 1)])]
	text(Vector2(0, 590), st, 20, Color(0.95, 0.9, 0.75), HORIZONTAL_ALIGNMENT_CENTER, VIEW.x, OSWALD)
