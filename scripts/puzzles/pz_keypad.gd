class_name PzKeypad
extends PuzzleOverlay
## Кодовый замок (офисы). Цифры кода разбросаны по комнате на стикерах.
## params: {"code": "4712"}

var code := ""
var entry := ""
var _led_t := 0.0
var _ok_led := false


func _build() -> void:
	title_key = "PZ_KEYPAD_TITLE"
	hint_key = "PZ_KEYPAD_HINT"
	code = str(params.get("code", "1234"))


func _press(d: String) -> void:
	if entry.length() >= code.length():
		return
	entry += d
	Audio.play_2d("pz_key_beep", -6.0, 0.9 + int(d) * 0.025)
	if entry.length() == code.length():
		get_tree().create_timer(0.25).timeout.connect(_check)


func _check() -> void:
	if solved or _closing:
		return
	if entry == code:
		_ok_led = true
		solve("pz_keypad_ok")
	else:
		_led_t = 0.8
		fail("PZ_WRONG_CODE", "pz_keypad_bad")
		entry = ""


func _on_button(id) -> void:
	var s := str(id)
	if s == "C":
		entry = ""
		Audio.play_2d("pz_key_beep", -8.0, 0.7)
	elif s == "OK":
		if entry.length() == code.length():
			_check()
		else:
			fail("PZ_CODE_SHORT", "pz_keypad_bad")
	else:
		_press(s)


func _on_key(e: InputEventKey) -> bool:
	var k := e.physical_keycode
	if k >= KEY_0 and k <= KEY_9:
		_on_button(str(k - KEY_0))
		return true
	if k >= KEY_KP_0 and k <= KEY_KP_9:
		_on_button(str(k - KEY_KP_0))
		return true
	if k == KEY_BACKSPACE:
		entry = entry.substr(0, maxi(entry.length() - 1, 0))
		return true
	if k == KEY_ENTER or k == KEY_KP_ENTER:
		_on_button("OK")
		return true
	return false


func _tick(delta: float) -> void:
	_led_t = maxf(_led_t - delta, 0.0)


func _draw_puzzle(cv: Control) -> void:
	var body := Rect2(330, 110, 300, 470)
	panel(body, Color(0.62, 0.6, 0.54))
	# Табличка-ярлык.
	cv.draw_rect(Rect2(370, 128, 220, 24), Color(0.15, 0.14, 0.12))
	text(Vector2(370, 146), tr("PZ_KEYPAD_LABEL"), 14, Color(0.92, 0.82, 0.4), HORIZONTAL_ALIGNMENT_CENTER, 220)
	# Экран.
	var scr := Rect2(360, 166, 240, 70)
	cv.draw_rect(scr.grow(4), Color(0.08, 0.08, 0.07))
	cv.draw_rect(scr, Color(0.12, 0.2, 0.1))
	for i in 7:
		cv.draw_line(Vector2(scr.position.x, scr.position.y + 10 * i), Vector2(scr.end.x, scr.position.y + 10 * i), Color(0, 0, 0, 0.18), 1.0)
	var shown := ""
	for i in code.length():
		shown += (entry[i] if i < entry.length() else "_") + " "
	var glow := Color(0.55, 1.0, 0.45) if _led_t <= 0.0 else Color(1.0, 0.35, 0.25)
	text(Vector2(scr.position.x, scr.position.y + 50), shown.strip_edges(), 40, glow, HORIZONTAL_ALIGNMENT_CENTER, scr.size.x, MONO)
	# Светодиоды.
	lamp(Vector2(586, 256), 6, Color(1.0, 0.2, 0.12), _led_t > 0.0 or (not _ok_led and int(t * 2.0) % 2 == 0))
	lamp(Vector2(564, 256), 6, Color(0.3, 1.0, 0.4), _ok_led)
	# Клавиши.
	var keys := ["1", "2", "3", "4", "5", "6", "7", "8", "9", "C", "0", "OK"]
	for i in keys.size():
		var cx := 372 + (i % 3) * 76
		var cy := 280 + (i / 3) * 70
		var r := Rect2(cx, cy, 64, 56)
		var col := Color(0.28, 0.27, 0.25)
		if keys[i] == "C":
			col = Color(0.55, 0.2, 0.15)
		elif keys[i] == "OK":
			col = Color(0.2, 0.45, 0.25)
		button(r, keys[i], keys[i], col, Color(0.95, 0.93, 0.88), 26)
