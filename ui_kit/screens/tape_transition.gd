class_name TapeTransition
extends CanvasLayer
## Экран перехода «видеомагнитофон перематывает плёнку»: кассета с крутящимися
## катушками (рисуется кодом), ◀◀ ПЕРЕМОТКА / ТРЕКИНГ…, бегущий счётчик,
## сегментная полоска прогресса и случайный совет внизу.
##   var tt := TapeTransition.show_over(get_tree())   # показать
##   tt.set_progress(0.4)                              # 0..1
##   await tt.finish()                                 # уезжает и удаляется
## Короткая вспышка номера двери поверх игры (~0.6 с):
##   TapeTransition.door_flash(get_tree(), 43)

signal finished

enum Mode { LOAD, DOOR }

## Советы для экрана загрузки (ключи перевода). Можно дополнять снаружи:
## TapeTransition.tips.append("MY_TIP").
static var tips: Array = ["HINT_DRAFT", "HINT_ECHO", "HINT_RAGE", "HINT_CONTROLS"]

const MIN_SHOW := 0.6       ## экран загрузки висит не меньше этого (без мелькания)
const DOOR_TIME := 0.6

var mode := Mode.LOAD
var text_key := "UI_LOADING"
var door := 0

var _t := 0.0
var _progress := 0.0        ## куда стремится полоска
var _shown := 0.0           ## что показано сейчас
var _closing := false
var _done := false
var _root: Control
var _bg: ColorRect
var _mat: ShaderMaterial
var _deck: _Deck
var _title: TapeFx.TearText
var _tip_key := ""


## Показать экран загрузки поверх всего (живёт в корне дерева, переживает смену сцены).
static func show_over(tree: SceneTree, key := "UI_LOADING") -> TapeTransition:
	var tt := TapeTransition.new()
	tt.mode = Mode.LOAD
	tt.text_key = key
	# Отложенно: корень может быть занят (вызов из _ready или во время смены сцены).
	tree.root.add_child.call_deferred(tt)
	return tt


## Короткая вспышка «ДВЕРЬ 043» со срывом трекинга поверх игры. Удаляется сама.
static func door_flash(tree: SceneTree, n: int) -> TapeTransition:
	var tt := TapeTransition.new()
	tt.mode = Mode.DOOR
	tt.door = n
	var parent: Node = tree.current_scene if tree.current_scene != null else tree.root
	parent.add_child.call_deferred(tt)
	return tt


func set_progress(p: float) -> void:
	_progress = clampf(maxf(p, _progress), 0.0, 1.0)


## Доводит полоску до конца, схлопывает экран в линию и удаляет его.
## Можно ждать: await tt.finish().
func finish() -> void:
	if _closing:
		await finished
		return
	_closing = true
	_progress = 1.0
	if not is_inside_tree():
		await tree_entered
	while _t < MIN_SHOW or _shown < 0.995:
		await get_tree().process_frame
	await get_tree().create_timer(0.12, true, false, true).timeout
	UIStyle.sfx("close")
	_root.pivot_offset = _root.size * 0.5
	var tw := create_tween()
	tw.tween_property(_root, "scale:y", 0.004, 0.16).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(_mat, "shader_parameter/glow", 1.0, 0.16)
	tw.tween_property(_root, "scale:x", 0.0, 0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_property(_root, "modulate:a", 0.0, 0.08)
	await tw.finished
	_done = true
	finished.emit()
	queue_free()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	UIStyle.ensure_strings()
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	if mode == Mode.DOOR:
		_build_door()
	else:
		_build_load()


# ------------------------------------------------------------ загрузка

func _build_load() -> void:
	layer = 129   # над затемнением Game (128)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	var ink := ColorRect.new()
	ink.color = UIStyle.INK
	ink.set_anchors_preset(Control.PRESET_FULL_RECT)
	ink.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(ink)
	_bg = TapeFx.screen_rect()
	_mat = _bg.material as ShaderMaterial
	_mat.set_shader_parameter("noise", 1.0)
	_mat.set_shader_parameter("dim", 0.07)
	_mat.set_shader_parameter("glow", 0.0)
	_root.add_child(_bg)
	var frame := Settings.frame_43(_root) # надписи под кадр 960×720 — по центру (16:9)

	_title = TapeFx.TearText.new(tr(text_key), UIStyle.heading(600, 6), 40, UIStyle.BONE)
	_title.position = Vector2(48, 150)
	_title.size = Vector2(864, 64)
	_title.bands = 5
	_title.tear = 1.0
	_title.split = 1.5
	frame.add_child(_title)

	_deck = _Deck.new()
	_deck.owner_tt = self
	_deck.position = Vector2(220, 236)
	_deck.size = Vector2(520, 250)
	frame.add_child(_deck)

	var osd := _LoadOsd.new()
	osd.owner_tt = self
	osd.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(osd)

	_tip_key = tips.pick_random() if not tips.is_empty() else ""
	if _tip_key != "":
		var tip := UIStyle.osd_label(tr(_tip_key), 15, UIStyle.BONE_DIM, false)
		TapeFx.fit_wrap_label(tip, 640.0, 15, 3, 12)
		tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tip.position = Vector2(160, 548)
		tip.size = Vector2(640, 66)
		tip.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		frame.add_child(tip)
		var cap := _TipCap.new()
		cap.position = Vector2(160, 520)
		cap.size = Vector2(640, 22)
		frame.add_child(cap)

	# Появление: кинескоп включается.
	_root.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(_root, "modulate:a", 1.0, 0.12)
	UIStyle.crt_open(_deck, 0.22)


# ------------------------------------------------------------ вспышка двери

func _build_door() -> void:
	layer = 55    # над HUD (40) и паузой (50), под VHS-оверлеем (60)
	var band := _DoorBand.new()
	band.set_anchors_preset(Control.PRESET_FULL_RECT)
	band.owner_tt = self
	_root.add_child(band)
	var label := "%s %03d" % [tr("UI_DOOR").to_upper(), door]
	_title = TapeFx.TearText.new(label, UIStyle.pixel(), 44, UIStyle.BONE)
	_title.position = Vector2(48, 318)
	_title.size = Vector2(864, 84)
	_title.tear = 1.0
	_title.split = 2.5
	_title.bands = 8
	Settings.frame_43(_root).add_child(_title) # по центру кадра (16:9)
	UIStyle.sfx("tick")


func _process(delta: float) -> void:
	_t += delta
	if mode == Mode.DOOR:
		_process_door()
		return
	# Прогресс: показанное догоняет настоящее, но не стоит на месте —
	# пока грузится, полоска чуть «ползёт», как счётчик плёнки.
	var target := _progress
	if not _closing and target < 0.9:
		target = maxf(target, minf(_shown + delta * 0.04, 0.9))
	_shown = move_toward(_shown, target, delta * (2.5 if _closing else 1.2))
	var k := clampf(_t / 0.5, 0.0, 1.0)
	_title.tear = lerpf(1.0, 0.08, ease(k, 0.4))
	# изредка трекинг снова срывается
	if randf() < delta * 0.6:
		_title.tear = 0.6


func _process_door() -> void:
	var t := _t
	if t < 0.08:
		_title.tear = 1.0
	elif t < 0.3:
		_title.tear = lerpf(1.0, 0.1, (t - 0.08) / 0.22)
	elif t < 0.45:
		_title.tear = 0.1
	else:
		_title.tear = lerpf(0.1, 1.0, (t - 0.45) / 0.15)
	# появление и исчезновение — полосой кинескопа
	var sy := 1.0
	if t < 0.07:
		sy = t / 0.07
	elif t > 0.45:
		sy = clampf(1.0 - (t - 0.45) / 0.15, 0.0, 1.0)
	_root.pivot_offset = Vector2(480, 360)
	_root.scale = Vector2(1.0 + (1.0 - sy) * 0.08, maxf(sy, 0.01))
	_root.modulate.a = clampf(sy * 1.5, 0.0, 1.0)
	if t >= DOOR_TIME and not _done:
		_done = true
		finished.emit()
		queue_free()


func progress_shown() -> float:
	return _shown


func time() -> float:
	return _t


# ------------------------------------------------------------ части

## Кассета в окне видеомагнитофона: две катушки крутятся, плёнка
## перематывается с левой на правую по мере загрузки.
class _Deck extends Control:
	var owner_tt: TapeTransition
	var _a := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		_a += delta * 7.5   # перемотка — быстро
		queue_redraw()

	func _draw() -> void:
		var p := owner_tt.progress_shown() if owner_tt else 0.0
		var r := Rect2(Vector2.ZERO, size)
		# корпус кассеты
		var shell := Rect2(0, 0, size.x, 176)
		UIStyle.draw_chamfer(self, shell, 16.0, Color(0.075, 0.07, 0.06, 0.96), Color(UIStyle.BONE, 0.22), 1.0)
		UIStyle.draw_scanlines(self, shell.grow(-2), 0.08, 3.0)
		# наклейка
		var lab := Rect2(28, 14, size.x - 56, 26)
		draw_rect(lab, Color(UIStyle.BONE, 0.88))
		draw_rect(Rect2(lab.position.x, lab.end.y - 6, lab.size.x, 6), Color(UIStyle.AMBER, 0.95))
		var f := UIStyle.mono(true)
		var tag := "%s   ·   SP   ·   T-120" % tr("UI_GAME_TITLE")
		var fs := TapeFx.fit_size(f, tag, lab.size.x - 20, 13, 9)
		draw_string(f, Vector2(lab.position.x + 10, lab.position.y + 15), tag, HORIZONTAL_ALIGNMENT_LEFT, lab.size.x - 20, fs, UIStyle.INK)
		# окно с катушками
		var win := Rect2(70, 52, size.x - 140, 104)
		draw_rect(win, Color(0.02, 0.018, 0.015, 0.95))
		# направляющие ленты внизу окна
		draw_rect(Rect2(win.position.x + 20, win.end.y - 12, 10, 8), Color(UIStyle.BONE, 0.25))
		draw_rect(Rect2(win.end.x - 30, win.end.y - 12, 10, 8), Color(UIStyle.BONE, 0.25))
		draw_rect(Rect2(win.position, Vector2(win.size.x, 1)), Color(UIStyle.BONE, 0.2))
		var c1 := Vector2(win.position.x + 82, win.get_center().y)
		var c2 := Vector2(win.end.x - 82, win.get_center().y)
		var rmax := 46.0
		var rmin := 18.0
		# плёнка уходит с левой катушки на правую
		var r1 := lerpf(rmax, rmin, p)
		var r2 := lerpf(rmin, rmax, p)
		var tape := Color(0.3, 0.21, 0.13)
		# лента между катушками
		var g1 := Vector2(win.position.x + 25, win.end.y - 12)
		var g2 := Vector2(win.end.x - 25, win.end.y - 12)
		var lt := Color(0.36, 0.26, 0.16)
		draw_line(c1 + Vector2(-r1, 0), g1, lt, 2.0)
		draw_line(g1, g2, lt, 2.0)
		draw_line(c2 + Vector2(r2, 0), g2, lt, 2.0)
		_reel(c1, r1, tape, -_a * (rmax / maxf(r1, 1.0)) * 0.35)
		_reel(c2, r2, tape, -_a * (rmax / maxf(r2, 1.0)) * 0.35)
		# блик на стекле
		draw_colored_polygon(PackedVector2Array([win.position + Vector2(30, 0), win.position + Vector2(70, 0),
			win.position + Vector2(20, win.size.y), win.position + Vector2(-0, win.size.y)]), Color(1, 1, 1, 0.04))
		UIStyle.draw_brackets(self, shell.grow(6), 14.0, 2.0, UIStyle.AMBER)
		# счётчик плёнки и сегменты прогресса под кассетой
		var tc := UIStyle.timecode((1.0 - p) * 7199.0 + 1.0, true)
		var mf := UIStyle.mono(true)
		var cw := mf.get_string_size(tc, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
		TapeFx.draw_osd(self, Vector2((size.x - cw) * 0.5, 212), tc, 22, UIStyle.BONE)
		var pct := "%03d%%" % int(round(p * 100.0))
		var pw := mf.get_string_size(pct, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		var bar := Rect2(0, 230, size.x - pw - 14, 10)
		UIStyle.draw_segments(self, bar, p, 30, 2.0, UIStyle.AMBER)
		TapeFx.draw_osd(self, Vector2(size.x - pw, 241), pct, 14, UIStyle.AMBER)
		if r.size.x < 0:
			pass

	func _reel(c: Vector2, rr: float, tape: Color, ang: float) -> void:
		draw_circle(c, rr, tape)
		# кольца намотки
		var k := rr - 3.0
		while k > 16.0:
			draw_arc(c, k, 0, TAU, 40, Color(0, 0, 0, 0.25), 1.0)
			k -= 5.0
		# ступица со спицами
		draw_circle(c, 15.0, Color(UIStyle.BONE, 0.85))
		draw_circle(c, 6.0, Color(0.05, 0.05, 0.04))
		for i in 6:
			var a := ang + TAU * i / 6.0
			var d := Vector2(cos(a), sin(a))
			draw_line(c + d * 6.0, c + d * 14.0, Color(0.05, 0.05, 0.04), 2.5)
		draw_arc(c, 15.0, 0, TAU, 32, Color(0, 0, 0, 0.6), 1.0)


## OSD загрузки по углам: ◀◀ ПЕРЕМОТКА (мигает), SP, бегущий счётчик.
class _LoadOsd extends Control:
	var owner_tt: TapeTransition

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var t := owner_tt.time() if owner_tt else 0.0
		if fmod(t, 0.9) < 0.6:
			TapeFx.draw_osd_glyph(self, Vector2(48, 50), "rew", tr("UI_REWIND"), 22, UIStyle.AMBER, 300)
		var f := UIStyle.mono(true)
		var w := f.get_string_size("SP", HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
		TapeFx.draw_osd(self, Vector2(size.x - 48 - w, 50), "SP", 22, UIStyle.BONE)
		# скорость перемотки внизу слева
		TapeFx.draw_osd(self, Vector2(48, size.y - 44), "x8  ·  %s" % tr("UI_TAPE_CHECK").to_upper(), 16, UIStyle.BONE_DIM, 400)
		if t < 0.0:
			pass


## Подпись над советом: «─── СОВЕТ ───».
class _TipCap extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var f := UIStyle.mono(true)
		var t := "▸ " + tr("UI_TIP").to_upper()
		var tw := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		var x := (size.x - tw) * 0.5
		draw_string(f, Vector2(x, 15), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UIStyle.AMBER)
		var lw := minf(140.0, x - 12.0)
		draw_rect(Rect2(x - 12 - lw, 10, lw, 1), Color(UIStyle.BONE, 0.2))
		draw_rect(Rect2(x + tw + 12, 10, lw, 1), Color(UIStyle.BONE, 0.2))


## Тёмная полоса со «снегом» и срывами для вспышки двери.
class _DoorBand extends Control:
	var owner_tt: TapeTransition

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var band := Rect2(0, 300, size.x, 120)
		draw_rect(band, Color(UIStyle.INK, 0.78))
		draw_rect(Rect2(0, band.position.y, size.x, 1), Color(UIStyle.BONE, 0.3))
		draw_rect(Rect2(0, band.end.y - 1, size.x, 1), Color(UIStyle.BONE, 0.3))
		UIStyle.draw_scanlines(self, band, 0.18, 3.0)
		# снег в полосе
		for i in 220:
			var p := Vector2(randf() * size.x, band.position.y + randf() * band.size.y)
			draw_rect(Rect2(p, Vector2(2, 2)), Color(UIStyle.BONE, randf() * 0.18))
		# срывы строк через весь кадр
		for i in 5:
			var y := randf() * size.y
			var x := randf_range(-200, size.x * 0.6)
			draw_rect(Rect2(x, y, randf_range(120, 520), randf_range(1, 3)), Color(UIStyle.BONE, randf_range(0.08, 0.3)))
		# метка слева, как у меню магнитофона
		TapeFx.draw_osd_glyph(self, Vector2(48, band.position.y + 24), "play", "%s" % tr("UI_PLAY"), 14, UIStyle.AMBER, 200)
		UIStyle.draw_brackets(self, Rect2(40, band.position.y - 8, size.x - 80, band.size.y + 16), 14.0, 2.0, Color(UIStyle.AMBER, 0.8))
