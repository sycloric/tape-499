class_name InteractIcon
extends Control
## Прицел «видоискатель»: в покое — маленькая точка. Когда смотришь на то,
## с чем можно взаимодействовать, вокруг центра защёлкиваются четыре янтарных
## уголка (с лёгким перелётом) и мягко «дышат».

var active := false:
	set(v):
		if v and not active:
			_snap = 1.0   # вспышка захвата
		active = v

var _k := 0.0       ## 0..1 — насколько раскрыт значок
var _t := 0.0
var _snap := 0.0    ## затухающая рамка «захвата цели»


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_t += delta
	_k = move_toward(_k, 1.0 if active else 0.0, delta * (5.5 if active else 8.0))
	_snap = move_toward(_snap, 0.0, delta * 3.2)
	queue_redraw()


## Кривая «с перелётом» (ease out back).
static func _back(x: float) -> float:
	var c1 := 2.2
	var c3 := c1 + 1.0
	var u := x - 1.0
	return 1.0 + c3 * u * u * u + c1 * u * u


func _corners(d: float, arm: float, w: float, col: Color) -> void:
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			var p := Vector2(sx * d, sy * d)
			# Горизонтальная и вертикальная части уголка смотрят к центру.
			draw_rect(Rect2(p.x - (arm if sx > 0 else 0.0), p.y - w * 0.5, arm, w), col)
			draw_rect(Rect2(p.x - w * 0.5, p.y - (arm if sy > 0 else 0.0), w, arm), col)


func _draw() -> void:
	var e := clampf(_k, 0.0, 1.0)
	var pulse := 0.5 + 0.5 * sin(_t * 4.2)
	# Точка прицела: в покое белёсая, при наведении — янтарная и меньше.
	var dot_col := UIStyle.BONE.lerp(UIStyle.AMBER, e)
	dot_col.a = lerpf(0.62, 0.95, e)
	draw_circle(Vector2(0.5, 1.0), 2.4, Color(0, 0, 0, 0.35))
	draw_circle(Vector2.ZERO, lerpf(2.0, 1.7, e), dot_col)
	if e <= 0.01:
		return
	# Уголки прилетают снаружи и защёлкиваются у центра.
	var s := _back(e)
	var d := lerpf(34.0, 12.0, s) + pulse * 1.6 * e
	var arm := lerpf(3.0, 6.0, minf(e * 1.4, 1.0))
	var a := clampf(e * 1.6, 0.0, 1.0)
	# Мягкое свечение и тень под уголками.
	_corners(d, arm + 1.5, 5.0, Color(UIStyle.AMBER, 0.13 * a * (0.6 + 0.4 * pulse)))
	_corners(d + 1.0, arm, 2.0, Color(0, 0, 0, 0.5 * a))
	_corners(d, arm, 2.0, Color(UIStyle.AMBER, a * (0.82 + 0.18 * pulse)))
	# Вспышка захвата: тонкий квадрат расходится и гаснет.
	if _snap > 0.0:
		var r := lerpf(12.0, 26.0, 1.0 - _snap)
		draw_rect(Rect2(-r, -r, r * 2.0, r * 2.0), Color(UIStyle.AMBER, 0.45 * _snap * a), false, 1.0)
