class_name PzDraw
extends RefCounted
## Общие рисунки для головоломок и записок-подсказок: фигуры для схемы
## проводов и руны (8 своих знаков). Рисуют на любом CanvasItem.

const WIRE_COLORS := [
	Color(0.86, 0.16, 0.12), Color(0.16, 0.42, 0.95), Color(0.95, 0.8, 0.12),
	Color(0.2, 0.75, 0.3), Color(0.92, 0.92, 0.9), Color(0.7, 0.3, 0.85),
]
const WIRE_NAMES := ["PZ_COL_RED", "PZ_COL_BLUE", "PZ_COL_YELLOW", "PZ_COL_GREEN", "PZ_COL_WHITE", "PZ_COL_PURPLE"]
const BELL_COLORS := [Color(0.85, 0.65, 0.25), Color(0.75, 0.78, 0.8), Color(0.82, 0.45, 0.3), Color(0.55, 0.7, 0.45)]
const SHAPES := 6
const GLYPHS := 8


## Простая фигура: 0 круг, 1 треугольник, 2 квадрат, 3 крест, 4 ромб, 5 звезда.
static func shape(ci: CanvasItem, kind: int, c: Vector2, r: float, col: Color, width := 3.0) -> void:
	match kind % SHAPES:
		0:
			ci.draw_arc(c, r, 0, TAU, 32, col, width, true)
		1:
			var p := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r * 0.95, r * 0.75), c + Vector2(-r * 0.95, r * 0.75), c + Vector2(0, -r)])
			ci.draw_polyline(p, col, width, true)
		2:
			ci.draw_rect(Rect2(c - Vector2(r, r) * 0.85, Vector2(r, r) * 1.7), col, false, width)
		3:
			ci.draw_line(c + Vector2(-r, -r) * 0.8, c + Vector2(r, r) * 0.8, col, width, true)
			ci.draw_line(c + Vector2(r, -r) * 0.8, c + Vector2(-r, r) * 0.8, col, width, true)
		4:
			var p := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0), c + Vector2(0, -r)])
			ci.draw_polyline(p, col, width, true)
		5:
			var p := PackedVector2Array()
			for i in 11:
				var a := -PI * 0.5 + i * TAU / 10.0
				var rr := r if i % 2 == 0 else r * 0.45
				p.append(c + Vector2(cos(a), sin(a)) * rr)
			ci.draw_polyline(p, col, width, true)


## Руна (свои знаки, 8 штук). rot — поворот в радианах.
static func glyph(ci: CanvasItem, id: int, c: Vector2, r: float, col: Color, rot := 0.0, width := 3.0) -> void:
	var xf := Transform2D(rot, c)
	var L := func(a: Vector2, b: Vector2): ci.draw_line(xf * (a * r), xf * (b * r), col, width, true)
	var A := func(o: Vector2, rad: float, a0: float, a1: float):
		var pts := PackedVector2Array()
		for i in 17:
			var a := lerpf(a0, a1, i / 16.0)
			pts.append(xf * ((o + Vector2(cos(a), sin(a)) * rad) * r))
		ci.draw_polyline(pts, col, width, true)
	match id % GLYPHS:
		0: # глаз
			A.call(Vector2(0, 0.55), 0.9, -PI * 0.82, -PI * 0.18)
			A.call(Vector2(0, -0.55), 0.9, PI * 0.18, PI * 0.82)
			ci.draw_circle(xf * Vector2.ZERO, r * 0.18, col)
		1: # спираль
			var pts := PackedVector2Array()
			for i in 40:
				var a := i * 0.42
				pts.append(xf * (Vector2(cos(a), sin(a)) * (0.08 + i * 0.022) * r))
			ci.draw_polyline(pts, col, width, true)
		2: # треугольник с точкой
			L.call(Vector2(0, -0.85), Vector2(0.8, 0.6))
			L.call(Vector2(0.8, 0.6), Vector2(-0.8, 0.6))
			L.call(Vector2(-0.8, 0.6), Vector2(0, -0.85))
			ci.draw_circle(xf * (Vector2(0, 0.15) * r), r * 0.14, col)
		3: # перечёркнутый круг
			A.call(Vector2.ZERO, 0.7, 0, TAU)
			L.call(Vector2(-0.9, 0.9), Vector2(0.9, -0.9))
		4: # волна
			var pts := PackedVector2Array()
			for i in 25:
				var x := lerpf(-0.9, 0.9, i / 24.0)
				pts.append(xf * (Vector2(x, sin(x * 7.0) * 0.25 - 0.25) * r))
			ci.draw_polyline(pts, col, width, true)
			L.call(Vector2(-0.9, 0.45), Vector2(0.9, 0.45))
		5: # вилы
			L.call(Vector2(0, 0.9), Vector2(0, -0.3))
			A.call(Vector2(0, -0.3), 0.6, 0, PI)
			L.call(Vector2(-0.6, -0.3), Vector2(-0.6, -0.85))
			L.call(Vector2(0.6, -0.3), Vector2(0.6, -0.85))
			L.call(Vector2(0, -0.3), Vector2(0, -0.9))
		6: # песочные часы
			L.call(Vector2(-0.6, -0.8), Vector2(0.6, -0.8))
			L.call(Vector2(-0.6, 0.8), Vector2(0.6, 0.8))
			L.call(Vector2(-0.6, -0.8), Vector2(0.6, 0.8))
			L.call(Vector2(0.6, -0.8), Vector2(-0.6, 0.8))
		7: # месяц с чертой
			A.call(Vector2.ZERO, 0.75, PI * 0.35, PI * 1.65)
			A.call(Vector2(0.3, 0), 0.6, PI * 0.5, PI * 1.5)
			L.call(Vector2(0.5, -0.8), Vector2(0.5, 0.8))


## Кусок трубы в клетке (для головоломки с трубами).
## mask — какие стороны открыты: 1 верх, 2 право, 4 низ, 8 лево.
static func pipe(ci: CanvasItem, mask: int, rect: Rect2, col: Color, wet: Color, is_wet: bool, w := 16.0) -> void:
	var c := rect.get_center()
	var h := rect.size * 0.5
	var dirs := [Vector2(0, -h.y), Vector2(h.x, 0), Vector2(0, h.y), Vector2(-h.x, 0)]
	for i in 4:
		if mask & (1 << i):
			ci.draw_line(c, c + dirs[i], col.darkened(0.5), w + 6.0)
	for i in 4:
		if mask & (1 << i):
			ci.draw_line(c, c + dirs[i], col, w)
			if is_wet:
				ci.draw_line(c, c + dirs[i], wet, w * 0.5)
	if mask != 0:
		ci.draw_circle(c, w * 0.5 + 3.0, col.darkened(0.2))
		if is_wet:
			ci.draw_circle(c, w * 0.3, wet)
