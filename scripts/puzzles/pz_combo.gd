class_name PzCombo
extends PuzzleOverlay
## Кодовый замок сундука: три колёсика с цифрами. Код нацарапан где-то
## рядом (в боковой комнате). Колесо мыши, кнопки или W/S и A/D.
## params: {"code": "471"}

var code := "000"
var wheels: Array = [0, 0, 0]
var _vis: Array[float] = [0.0, 0.0, 0.0]
var _sel := 0


func _build() -> void:
	title_key = "PZ_COMBO_TITLE"
	hint_key = "PZ_COMBO_HINT"
	code = str(params.get("code", "000"))
	wheels.resize(code.length())
	wheels.fill(0)
	_vis.resize(code.length())
	_vis.fill(0.0)
	# Стартовые цифры случайные, но не совпадают с кодом.
	for i in wheels.size():
		wheels[i] = (int(code[i]) + 3 + i * 2) % 10
		_vis[i] = wheels[i]


func _spin(i: int, d: int) -> void:
	wheels[i] = posmod(int(wheels[i]) + d, 10)
	Audio.play_2d("pz_dial_tick", -4.0, 1.2 + i * 0.05)


func _try() -> void:
	var s := ""
	for v in wheels:
		s += str(v)
	if s == code:
		solve("pz_combo_open")
	else:
		fail("PZ_COMBO_WRONG", "pz_chest_rattle")


func _on_button(id) -> void:
	var s := str(id)
	if s == "open":
		_try()
	else:
		var i := int(s.substr(1))
		_sel = i
		_spin(i, -1 if s.begins_with("u") else 1)


func _on_wheel(p: Vector2, dir: int) -> void:
	for i in wheels.size():
		if absf(p.x - _x(i)) < 50:
			_sel = i
			_spin(i, dir)


func _on_key(e: InputEventKey) -> bool:
	match e.physical_keycode:
		KEY_A, KEY_LEFT:
			_sel = posmod(_sel - 1, wheels.size())
		KEY_D, KEY_RIGHT:
			_sel = posmod(_sel + 1, wheels.size())
		KEY_W, KEY_UP:
			_spin(_sel, -1)
		KEY_S, KEY_DOWN:
			_spin(_sel, 1)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_E:
			_try()
		_:
			if e.physical_keycode >= KEY_0 and e.physical_keycode <= KEY_9:
				wheels[_sel] = e.physical_keycode - KEY_0
				Audio.play_2d("pz_dial_tick", -4.0)
				_sel = mini(_sel + 1, wheels.size() - 1)
			else:
				return false
	return true


func _x(i: int) -> float:
	return 480.0 + (i - (wheels.size() - 1) * 0.5) * 100.0


func _tick(delta: float) -> void:
	for i in wheels.size():
		var d := wrapf(float(wheels[i]) - _vis[i], -5.0, 5.0)
		_vis[i] = fposmod(_vis[i] + d * (1.0 - exp(-14.0 * delta)), 10.0)


func _draw_puzzle(cv: Control) -> void:
	# Корпус замка (латунь).
	var body := Rect2(260, 170, 440, 330)
	cv.draw_rect(Rect2(body.position + Vector2(8, 10), body.size), Color(0, 0, 0, 0.45))
	cv.draw_rect(body, Color(0.5, 0.38, 0.16))
	cv.draw_rect(body.grow(-8), Color(0.72, 0.56, 0.26))
	cv.draw_rect(Rect2(body.position + Vector2(8, 8), Vector2(body.size.x - 16, 10)), Color(0.9, 0.78, 0.45, 0.6))
	# Дужка.
	cv.draw_arc(Vector2(480, 170), 120, PI, TAU, 32, Color(0.55, 0.56, 0.58), 22.0)
	cv.draw_arc(Vector2(480, 170), 120, PI, TAU, 32, Color(0.75, 0.76, 0.78), 10.0)
	for i in wheels.size():
		var x := _x(i)
		var win := Rect2(x - 38, 250, 76, 150)
		cv.draw_rect(win.grow(4), Color(0.18, 0.14, 0.08))
		cv.draw_rect(win, Color(0.08, 0.07, 0.06))
		# Цифры на барабане.
		for k in range(-1, 2):
			var v := posmod(int(round(_vis[i])) + k, 10)
			var frac: float = _vis[i] - round(_vis[i])
			var y: float = 325.0 + (k - frac) * 42.0
			var a := clampf(1.0 - absf(k - frac) * 0.38, 0.0, 1.0)
			if y > win.position.y + 12 and y < win.end.y + 10:
				text(Vector2(x - 38, y + 14), str(v), 40, Color(0.95, 0.92, 0.85, a), HORIZONTAL_ALIGNMENT_CENTER, 76, OSWALD)
		cv.draw_rect(Rect2(x - 38, 300, 76, 50), Color(1, 0.9, 0.5, 0.12 if i != _sel else 0.25), false, 2.0)
		button(Rect2(x - 30, 200, 60, 40), "^", "u%d" % i, Color(0.4, 0.3, 0.12), Color.WHITE, 20)
		button(Rect2(x - 30, 410, 60, 40), "v", "d%d" % i, Color(0.4, 0.3, 0.12), Color.WHITE, 20)
	button(Rect2(400, 520, 160, 44), tr("PZ_OPEN"), "open", Color(0.25, 0.45, 0.25), Color.WHITE, 20)
