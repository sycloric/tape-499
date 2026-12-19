class_name PzPipes
extends PuzzleOverlay
## Трубы (склад и глубина). Поворачивай куски труб (ЛКМ по часовой,
## колесо в обе стороны), чтобы вода дошла от вентиля слева до слива справа.
## params: {"w": 5, "h": 5, "tiles": [маска], "rot": [поворот], "in_row": r, "out_row": r}

var w := 5
var h := 5
var tiles: Array = []   ## Маска куска в исходном положении (1 верх, 2 право, 4 низ, 8 лево).
var rot: Array = []     ## Поворот 0..3 (по 90° по часовой).
var in_row := 0
var out_row := 0
var _wet := {}
var _vis_rot: Array[float] = []
var _flow := 0.0


func _build() -> void:
	title_key = "PZ_PIPES_TITLE"
	hint_key = "PZ_PIPES_HINT"
	w = int(params.get("w", 5))
	h = int(params.get("h", 5))
	tiles = params.get("tiles", [])
	rot = (params.get("rot", []) as Array).duplicate()
	in_row = int(params.get("in_row", 0))
	out_row = int(params.get("out_row", 0))
	for i in w * h:
		_vis_rot.append(int(rot[i]) * PI * 0.5)
	_flood()


static func rotate_mask(m: int, r: int) -> int:
	for k in posmod(r, 4):
		m = ((m << 1) | (m >> 3)) & 15
	return m


func _mask(i: int) -> int:
	return rotate_mask(int(tiles[i]), int(rot[i]))


## Заливает трубы от входа. Возвращает true, если вода дошла до выхода.
func _flood() -> bool:
	_wet.clear()
	var start := in_row * w
	if not (_mask(start) & 8):
		return false
	var stack := [start]
	_wet[start] = true
	var dirs := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
	while not stack.is_empty():
		var i: int = stack.pop_back()
		var x := i % w
		var y := i / w
		var mk := _mask(i)
		for d in 4:
			if not (mk & (1 << d)):
				continue
			var nx: int = x + dirs[d].x
			var ny: int = y + dirs[d].y
			if nx < 0 or ny < 0 or nx >= w or ny >= h:
				continue
			var j := ny * w + nx
			if _wet.has(j):
				continue
			if _mask(j) & (1 << ((d + 2) % 4)):
				_wet[j] = true
				stack.append(j)
	var last := out_row * w + (w - 1)
	return _wet.has(last) and (_mask(last) & 2) != 0


func _turn(i: int, d: int) -> void:
	rot[i] = posmod(int(rot[i]) + d, 4)
	Audio.play_2d("pz_pipe_turn", -5.0, randf_range(0.9, 1.1))
	if _flood():
		_flow = 0.01
		get_tree().create_timer(0.9).timeout.connect(func(): solve("pz_water"))


func _cell() -> float:
	return minf(420.0 / h, 560.0 / w)


func _origin() -> Vector2:
	var cs := _cell()
	return Vector2(480 - cs * w * 0.5, 345 - cs * h * 0.5)


func _cell_at(p: Vector2) -> int:
	var o := _origin()
	var cs := _cell()
	var x := int(floor((p.x - o.x) / cs))
	var y := int(floor((p.y - o.y) / cs))
	if x < 0 or y < 0 or x >= w or y >= h:
		return -1
	return y * w + x


func _on_click(p: Vector2, b: int) -> void:
	var i := _cell_at(p)
	if i >= 0 and b == MOUSE_BUTTON_LEFT and _flow <= 0.0:
		_turn(i, 1)


func _on_wheel(p: Vector2, dir: int) -> void:
	var i := _cell_at(p)
	if i >= 0 and _flow <= 0.0:
		_turn(i, dir)


func _tick(delta: float) -> void:
	for i in _vis_rot.size():
		var tgt := int(rot[i]) * PI * 0.5
		_vis_rot[i] = lerp_angle(_vis_rot[i], tgt, 1.0 - exp(-16.0 * delta))
	if _flow > 0.0:
		_flow = minf(_flow + delta * 1.4, 1.0)


func _draw_puzzle(cv: Control) -> void:
	var cs := _cell()
	var o := _origin()
	panel(Rect2(o - Vector2(70, 40), Vector2(cs * w + 140, cs * h + 80)), Color(0.28, 0.3, 0.29))
	var mp := _canvas.get_local_mouse_position() * VIEW / _canvas.size
	var hover := _cell_at(mp)
	var metal := Color(0.55, 0.52, 0.45)
	var water := Color(0.25, 0.6, 0.95)
	for i in w * h:
		var x := i % w
		var y := i / w
		var r := Rect2(o + Vector2(x, y) * cs, Vector2(cs, cs))
		cv.draw_rect(r.grow(-2), Color(0.16, 0.17, 0.16))
		if i == hover:
			cv.draw_rect(r.grow(-2), Color(1, 0.9, 0.6, 0.18))
		# Поворачиваем рисунок вокруг центра клетки (плавная анимация).
		var c := r.get_center()
		cv.draw_set_transform_matrix(_xf * Transform2D(_vis_rot[i], c))
		PzDraw.pipe(cv, int(tiles[i]), Rect2(-cs * 0.5, -cs * 0.5, cs, cs), metal, water, _wet.has(i), cs * 0.2)
		cv.draw_set_transform_matrix(_xf)
	# Вход и выход.
	var ip := o + Vector2(-34, (in_row + 0.5) * cs)
	var op := o + Vector2(cs * w + 34, (out_row + 0.5) * cs)
	cv.draw_line(ip, ip + Vector2(34, 0), water, cs * 0.2)
	cv.draw_circle(ip, 22, Color(0.7, 0.12, 0.08))
	text(Vector2(ip.x - 50, ip.y - 30), tr("PZ_PIPES_IN"), 13, Color(0.9, 0.9, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 100)
	var out_wet := _flow > 0.0
	cv.draw_line(op - Vector2(34, 0), op, water if out_wet else metal, cs * 0.2)
	cv.draw_rect(Rect2(op - Vector2(14, 22), Vector2(28, 44)), Color(0.2, 0.2, 0.2))
	text(Vector2(op.x - 50, op.y - 30), tr("PZ_PIPES_OUT"), 13, Color(0.9, 0.9, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 100)
	if out_wet:
		for k in 6:
			var dy := fmod(t * 120.0 + k * 20.0, 120.0)
			cv.draw_circle(op + Vector2(randf_range(-4, 4), 26 + dy), 4, Color(0.3, 0.6, 1.0, 1.0 - dy / 120.0))

