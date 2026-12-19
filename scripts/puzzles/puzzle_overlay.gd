class_name PuzzleOverlay
extends CanvasLayer
## Основа всех миниигр-головоломок: затемнение, рамка, заголовок, подсказка,
## кнопки «в стиле immediate mode», тряска и вспышка при ошибке, печать
## «ОТКРЫТО» при успехе. Наследник рисует головоломку в _draw_puzzle()
## и отвечает на нажатия в _on_button() / _on_click() / _on_key().
## Холст всегда 960×720 (как окно игры), мышь видна, пока открыто.
## Закрыть без решения: Esc или ПКМ. Прогресс внутри не сохраняется.

signal finished(solved: bool)

const OSWALD := preload("res://assets/fonts/Oswald-Variable.ttf")
const MONO := preload("res://assets/fonts/PTMono-Regular.ttf")
const VIEW := Vector2(960, 720)

## Открыта ли сейчас какая-нибудь головоломка (игра не реагирует на ввод).
static var active: PuzzleOverlay

var difficulty := 0          ## 0..4, растёт с зоной.
var params := {}             ## Данные от станции (код, ответ и т. п.).
var title_key := "PZ_TITLE"
var hint_key := ""
var solved := false
var show_leave := true      ## Подпись «Esc: отойти» внизу.

var _canvas: Control
var _buttons: Array = []     ## [{rect, id}] с прошлого кадра
var _hover_id = null
var _press_id = null
var _press_t := 0.0
var _shake := 0.0
var _flash := 0.0
var _flash_col := Color.WHITE
var _stamp := 0.0
var _closing := false
var _msg := ""
var _msg_t := 0.0
var _msg_col := Color(1, 0.4, 0.3)
var t := 0.0                 ## Время с открытия, для анимаций.
var _player: Node
var _prev_mouse := Input.MOUSE_MODE_CAPTURED
var _open_t := 0.0
var _xf := Transform2D.IDENTITY   ## Текущее преобразование холста (для поворотов).


## Открывает головоломку поверх игры. host — любой узел в дереве.
static func show_over(overlay: PuzzleOverlay, host: Node) -> bool:
	if active != null and is_instance_valid(active):
		return false
	var tree := host.get_tree()
	var parent: Node = tree.get_first_node_in_group("game")
	if parent == null:
		parent = tree.current_scene
	parent.add_child(overlay)
	return true


func _ready() -> void:
	active = self
	layer = 72
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player = get_tree().get_first_node_in_group("player")
	if _player and "input_locked" in _player:
		_player.input_locked = true
	_prev_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.0)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	create_tween().tween_property(dim, "color:a", 0.62, 0.18)
	_canvas = Control.new()
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas.draw.connect(_draw_all)
	_canvas.gui_input.connect(_canvas_input)
	add_child(_canvas)
	Settings.center_43(_canvas) # холст 960×720 по центру (в 16:9 — с полями)
	_build()
	Audio.play_2d("pz_open", -6.0, randf_range(0.96, 1.04))


func _exit_tree() -> void:
	if active == self:
		active = null


# ------------------------------------------------------------ для наследников

func _build() -> void:
	pass


func _draw_puzzle(_cv: Control) -> void:
	pass


func _tick(_delta: float) -> void:
	pass


func _on_button(_id) -> void:
	pass


## Клик мимо кнопок (позиция в координатах холста 960×720).
func _on_click(_pos: Vector2, _button: int) -> void:
	pass


## Колесо мыши: dir = -1 вверх, +1 вниз.
func _on_wheel(_pos: Vector2, _dir: int) -> void:
	pass


## Клавиша. Верните true, если обработали.
func _on_key(_e: InputEventKey) -> bool:
	return false


# ------------------------------------------------------------ общее поведение

## Головоломка решена: печать, звук, закрытие.
func solve(sound := "pz_success") -> void:
	if solved or _closing:
		return
	solved = true
	_flash = 1.0
	_flash_col = Color(0.45, 1.0, 0.55)
	Audio.play_2d(sound, -1.0)
	var tw := create_tween()
	tw.tween_property(self, "_stamp", 1.0, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.95)
	tw.tween_callback(func(): close(true))


## Ошибка: тряска, красная вспышка, гудок и короткое сообщение.
func fail(msg_key := "", sound := "pz_error") -> void:
	_shake = 1.0
	_flash = 1.0
	_flash_col = Color(1.0, 0.3, 0.22)
	if sound != "":
		Audio.play_2d(sound, -4.0, randf_range(0.95, 1.05))
	if msg_key != "":
		message(tr(msg_key))


func message(text: String, col := Color(1, 0.45, 0.35)) -> void:
	_msg = text
	_msg_t = 2.2
	_msg_col = col


func close(ok := false) -> void:
	if _closing:
		return
	_closing = true
	if active == self:
		active = null
	if _player and is_instance_valid(_player) and "input_locked" in _player:
		var dead: bool = Game.health <= 0.0
		_player.input_locked = dead
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _prev_mouse == Input.MOUSE_MODE_CAPTURED else _prev_mouse
	if not ok:
		Audio.play_2d("pz_close", -8.0)
	finished.emit(ok)
	queue_free()


func _input(event: InputEvent) -> void:
	if _closing:
		return
	if event is InputEventKey and event.pressed:
		var k := event as InputEventKey
		if event.is_action_pressed("pause") or k.physical_keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			if not solved:
				close(false)
			return
		if solved:
			get_viewport().set_input_as_handled()
			return
		if _on_key(k):
			get_viewport().set_input_as_handled()
			return
		# Не даём клавишам уйти в игру (E, цифры хотбара и т. п.).
		if not event.is_action("toggle_fullscreen"):
			get_viewport().set_input_as_handled()


func _canvas_input(event: InputEvent) -> void:
	if _closing or solved:
		return
	var pos := _to_view(event.position) if "position" in event else Vector2.ZERO
	if event is InputEventMouseMotion:
		_hover_id = _button_at(pos)
	elif event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			close(false)
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_on_wheel(pos, -1)
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_on_wheel(pos, 1)
			return
		var id = _button_at(pos)
		if id != null and mb.button_index == MOUSE_BUTTON_LEFT:
			_press_id = id
			_press_t = 0.12
			_on_button(id)
		else:
			_on_click(pos, mb.button_index)
	_canvas.accept_event()


func _to_view(p: Vector2) -> Vector2:
	var sz := _canvas.size
	if sz.x <= 0.0:
		return p
	return p * VIEW / sz


func _button_at(p: Vector2):
	for i in range(_buttons.size() - 1, -1, -1):
		var b: Dictionary = _buttons[i]
		if (b["rect"] as Rect2).has_point(p):
			return b["id"]
	return null


func _process(delta: float) -> void:
	t += delta
	_open_t = minf(_open_t + delta * 6.0, 1.0)
	_shake = move_toward(_shake, 0.0, delta * 3.0)
	_flash = move_toward(_flash, 0.0, delta * 2.5)
	_press_t = maxf(_press_t - delta, 0.0)
	_msg_t = maxf(_msg_t - delta, 0.0)
	if not solved:
		_tick(delta)
	if Game.health <= 0.0 and not _closing:
		close(false)
		return
	_canvas.queue_redraw()


func _draw_all() -> void:
	_buttons.clear()
	var s := _canvas.size / VIEW
	var off := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * 7.0 * _shake
	if Settings.calm():  # щадящий режим: вместо тряски — одно плавное смещение
		off = Vector2(sin(_shake * PI) * 6.0, 0.0)
	var pop := 0.94 + 0.06 * ease(_open_t, 0.4)
	var center := VIEW * 0.5
	var xf := Transform2D(0.0, Vector2(pop, pop), 0.0, center + off - center * pop)
	_xf = Transform2D.IDENTITY.scaled(s) * xf
	_canvas.draw_set_transform_matrix(_xf)
	_draw_puzzle(_canvas)
	_canvas.draw_set_transform_matrix(_xf)
	_draw_memo()
	# Заголовок и подсказка.
	text(Vector2(0, 46), tr(title_key), 34, Color(0.98, 0.9, 0.72), HORIZONTAL_ALIGNMENT_CENTER, VIEW.x, OSWALD)
	if hint_key != "":
		var lines := _wrap(tr(hint_key), 84)
		var n := mini(lines.size(), 3)
		_canvas.draw_rect(Rect2(70, 606, 820, 14 + n * 19), Color(0, 0, 0, 0.5))
		for i in n:
			text(Vector2(70, 625 + i * 19), lines[i], 15, Color(0.88, 0.85, 0.77), HORIZONTAL_ALIGNMENT_CENTER, 820)
	if show_leave:
		text(Vector2(0, 704), tr("PZ_LEAVE"), 13, Color(0.6, 0.58, 0.52), HORIZONTAL_ALIGNMENT_CENTER, VIEW.x)
	if _msg_t > 0.0:
		var a := clampf(_msg_t * 2.0, 0.0, 1.0)
		text(Vector2(0, 92), _msg, 20, Color(_msg_col.r, _msg_col.g, _msg_col.b, a), HORIZONTAL_ALIGNMENT_CENTER, VIEW.x, OSWALD)
	if _flash > 0.0:
		_canvas.draw_rect(Rect2(Vector2(14, 14), VIEW - Vector2(28, 28)), Color(_flash_col.r, _flash_col.g, _flash_col.b, _flash * 0.6), false, 5.0)
	if _stamp > 0.0:
		_draw_stamp()
	_canvas.draw_set_transform_matrix(Transform2D.IDENTITY)


## Блокнот: что игрок уже прочитал на записках в этой комнате.
func _draw_memo() -> void:
	var memo: Array = params.get("memo", [])
	if memo.is_empty():
		return
	var h := 34.0 + memo.size() * 22.0
	var r := Rect2(14, 96, 200, h)
	_canvas.draw_rect(Rect2(r.position + Vector2(4, 5), r.size), Color(0, 0, 0, 0.4))
	_canvas.draw_rect(r, Color(0.88, 0.85, 0.72))
	for i in memo.size() + 1:
		_canvas.draw_line(Vector2(r.position.x + 6, r.position.y + 28 + i * 22), Vector2(r.end.x - 6, r.position.y + 28 + i * 22), Color(0.5, 0.6, 0.8, 0.35), 1.0)
	_canvas.draw_line(Vector2(r.position.x + 26, r.position.y), Vector2(r.position.x + 26, r.end.y), Color(0.85, 0.3, 0.3, 0.4), 1.0)
	text(Vector2(r.position.x + 30, r.position.y + 21), tr("PZ_MEMO"), 15, Color(0.25, 0.2, 0.15), HORIZONTAL_ALIGNMENT_LEFT, 160, OSWALD)
	for i in memo.size():
		text(Vector2(r.position.x + 30, r.position.y + 46 + i * 22), str(memo[i]), 15, Color(0.12, 0.12, 0.3), HORIZONTAL_ALIGNMENT_LEFT, 165)


func _draw_stamp() -> void:
	var sc := 2.2 - 1.2 * _stamp
	var c := Vector2(480, 330)
	_canvas.draw_set_transform_matrix(Transform2D.IDENTITY.scaled(_canvas.size / VIEW) * Transform2D(-0.12, Vector2(sc, sc), 0.0, c))
	var col := Color(0.4, 1.0, 0.5, clampf(_stamp, 0.0, 1.0))
	var w := 330.0
	_canvas.draw_rect(Rect2(-w * 0.5, -46, w, 92), Color(0, 0, 0, 0.55 * _stamp))
	_canvas.draw_rect(Rect2(-w * 0.5, -46, w, 92), col, false, 6.0)
	_canvas.draw_rect(Rect2(-w * 0.5 + 9, -37, w - 18, 74), col, false, 2.0)
	text(Vector2(-w * 0.5, 22), tr("PZ_UNLOCKED"), 50, col, HORIZONTAL_ALIGNMENT_CENTER, w, OSWALD)


# ------------------------------------------------------------ рисование

func text(pos: Vector2, s: String, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0, font: Font = MONO) -> void:
	_canvas.draw_string(font, pos, s, align, width, size, col)


func text_outline(pos: Vector2, s: String, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0, font: Font = OSWALD) -> void:
	_canvas.draw_string_outline(font, pos, s, align, width, size, 6, Color(0, 0, 0, 0.8 * col.a))
	_canvas.draw_string(font, pos, s, align, width, size, col)


## Металлическая панель с болтами по углам.
func panel(r: Rect2, base := Color(0.2, 0.21, 0.2), bolts := true) -> void:
	_canvas.draw_rect(Rect2(r.position + Vector2(6, 8), r.size), Color(0, 0, 0, 0.45))
	_canvas.draw_rect(r, base.darkened(0.45))
	_canvas.draw_rect(r.grow(-3), base)
	var steps := 10
	for i in steps:
		var y := r.position.y + 3 + (r.size.y - 6) * i / steps
		_canvas.draw_rect(Rect2(r.position.x + 3, y, r.size.x - 6, (r.size.y - 6) / steps), Color(1, 1, 1, 0.025 * (steps - i) / steps))
	_canvas.draw_rect(Rect2(r.position + Vector2(3, 3), Vector2(r.size.x - 6, 2)), Color(1, 1, 1, 0.12))
	if bolts:
		for p in [r.position + Vector2(12, 12), r.position + Vector2(r.size.x - 12, 12), r.end - Vector2(12, 12), Vector2(r.position.x + 12, r.end.y - 12)]:
			_canvas.draw_circle(p, 5.0, base.darkened(0.6))
			_canvas.draw_circle(p - Vector2(1, 1), 3.5, base.lightened(0.25))
			_canvas.draw_line(p - Vector2(3, 0), p + Vector2(3, 0), base.darkened(0.5), 1.5)


## Кнопка: рисуется и запоминается для нажатия. Возвращает true, если под мышью.
func button(r: Rect2, label: String, id, col := Color(0.32, 0.31, 0.28), text_col := Color(0.95, 0.92, 0.85), size := 22, enabled := true) -> bool:
	var hot: bool = enabled and _hover_id == id
	var pressed: bool = _press_id == id and _press_t > 0.0
	var rr := r.grow(-2) if pressed else r
	var c := col.lightened(0.18) if hot else col
	if not enabled:
		c = col.darkened(0.4)
	_canvas.draw_rect(Rect2(rr.position + Vector2(0, 4 if not pressed else 1), rr.size), c.darkened(0.55))
	_canvas.draw_rect(rr, c)
	_canvas.draw_rect(Rect2(rr.position, Vector2(rr.size.x, 3)), c.lightened(0.25))
	if hot:
		_canvas.draw_rect(rr.grow(2), Color(1, 0.9, 0.6, 0.35), false, 2.0)
	if label != "":
		var fy := rr.position.y + rr.size.y * 0.5 + size * 0.36
		text(Vector2(rr.position.x, fy), label, size, text_col if enabled else text_col.darkened(0.5), HORIZONTAL_ALIGNMENT_CENTER, rr.size.x, OSWALD)
	if enabled:
		_buttons.append({"rect": r, "id": id})
	return hot


## Невидимая зона нажатия (для элементов, нарисованных вручную).
func hotspot(r: Rect2, id) -> bool:
	_buttons.append({"rect": r, "id": id})
	return _hover_id == id


func lamp(c: Vector2, r: float, col: Color, on: bool) -> void:
	if on:
		_canvas.draw_circle(c, r * 2.2, Color(col.r, col.g, col.b, 0.16))
		_canvas.draw_circle(c, r * 1.5, Color(col.r, col.g, col.b, 0.25))
	_canvas.draw_circle(c, r + 2, Color(0.05, 0.05, 0.05))
	_canvas.draw_circle(c, r, col if on else col.darkened(0.75))
	_canvas.draw_circle(c - Vector2(r, r) * 0.3, r * 0.35, Color(1, 1, 1, 0.5 if on else 0.12))


## Искры в точке (рисуются ручками, без частиц).
func sparks(c: Vector2, amount: float, seed_v := 0) -> void:
	if amount <= 0.0:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v + int(t * 30.0)
	for i in 10:
		var a := rng.randf() * TAU
		var l := rng.randf_range(8, 40) * amount
		var p := c + Vector2(cos(a), sin(a)) * l
		_canvas.draw_line(c, p, Color(1.0, 0.9, 0.5, amount), 2.0)
	_canvas.draw_circle(c, 9.0 * amount, Color(1, 1, 0.8, amount))


func _wrap(s: String, n: int) -> PackedStringArray:
	var out := PackedStringArray()
	for para in s.split("\n"):
		var line := ""
		for w in para.split(" "):
			if line.length() + w.length() + 1 > n and line != "":
				out.append(line)
				line = w
			else:
				line = w if line == "" else line + " " + w
		out.append(line)
	return out
