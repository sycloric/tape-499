class_name GeoBuilder
extends RefCounted
## Собирает статическую геометрию уровня в несколько больших мешей (по одному
## на материал) и простые коробки коллизий. Так на весь уровень выходит
## всего несколько вызовов отрисовки, что сильно помогает слабым ПК.
## UV везде в мировых метрах, поэтому узор обоев и ковролина непрерывен.

const WALL_T := 0.2

var _tools := {}
var _boxes: Array = [] # [center: Vector3, size: Vector3]


func _st(key: String) -> SurfaceTool:
	if not _tools.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[key] = st
	return _tools[key]


## Четырёхугольник. Обход вершин подбирается сам, чтобы лицевая сторона
## смотрела по нормали n.
func quad(key: String, p: Array, uv: Array, n: Vector3) -> void:
	var st := _st(key)
	var order := [0, 1, 2, 0, 2, 3]
	var c: Vector3 = (p[1] - p[0]).cross(p[2] - p[0])
	if c.dot(n) > 0.0:
		order = [0, 2, 1, 0, 3, 2]
	for i in order:
		st.set_normal(n)
		st.set_uv(uv[i])
		st.add_vertex(p[i])


## Горизонтальный прямоугольник (пол или потолок). up=true — смотрит вверх.
func flat(key: String, x0: float, z0: float, x1: float, z1: float, y: float, up: bool) -> void:
	var p := [Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1)]
	var uv := [Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)]
	quad(key, p, uv, Vector3.UP if up else Vector3.DOWN)


## Вертикальная стена от точки a до b (в плоскости XZ), высоты y0..y1.
## UV.x — метры вдоль стены (мировая координата), UV.y — высота от пола.
func wall(key: String, a: Vector2, b: Vector2, y0: float, y1: float, n: Vector3) -> void:
	var along_x := absf(b.x - a.x) > absf(b.y - a.y)
	var ua := a.x if along_x else a.y
	var ub := b.x if along_x else b.y
	var p := [Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y)]
	var uv := [Vector2(ua, y0), Vector2(ub, y0), Vector2(ub, y1), Vector2(ua, y1)]
	quad(key, p, uv, n)


## Стена вдоль оси X на линии z, с проёмами под двери.
## holes: массив [центр_x, ширина, высота]. n_z: +1 или -1 (куда смотрит).
func wall_x_with_holes(key: String, x0: float, x1: float, z: float, h: float, n_z: float, holes: Array) -> void:
	var hs := holes.duplicate()
	hs.sort_custom(func(a, b): return a[0] < b[0])
	var cur := x0
	var n := Vector3(0, 0, n_z)
	for hole in hs:
		var hx0: float = hole[0] - hole[1] * 0.5
		var hx1: float = hole[0] + hole[1] * 0.5
		if hx1 <= x0 or hx0 >= x1:
			continue
		if hx0 > cur:
			wall(key, Vector2(cur, z), Vector2(hx0, z), 0.0, h, n)
		wall(key, Vector2(maxf(hx0, x0), z), Vector2(minf(hx1, x1), z), hole[2], h, n)
		cur = hx1
	if cur < x1:
		wall(key, Vector2(cur, z), Vector2(x1, z), 0.0, h, n)


## Откосы проёма в стене толщиной WALL_T (стороны и верх).
func hole_jambs(key: String, cx: float, w: float, dh: float, zc: float) -> void:
	var za := zc - WALL_T * 0.5
	var zb := zc + WALL_T * 0.5
	var l := cx - w * 0.5
	var r := cx + w * 0.5
	wall(key, Vector2(l, za), Vector2(l, zb), 0.0, dh, Vector3.RIGHT)
	wall(key, Vector2(r, za), Vector2(r, zb), 0.0, dh, Vector3.LEFT)
	var p := [Vector3(l, dh, za), Vector3(r, dh, za), Vector3(r, dh, zb), Vector3(l, dh, zb)]
	quad(key, p, [Vector2(l, za), Vector2(r, za), Vector2(r, zb), Vector2(l, zb)], Vector3.DOWN)


## Коробка: четыре стены (+ при желании верх). Для колонн и ящиков.
func box(key: String, center: Vector3, size: Vector3, top := false, bottom_y := 0.0) -> void:
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	var y0 := center.y - size.y * 0.5
	var y1 := center.y + size.y * 0.5
	var c := center
	wall(key, Vector2(c.x - hx, c.z + hz), Vector2(c.x + hx, c.z + hz), y0, y1, Vector3.BACK)
	wall(key, Vector2(c.x + hx, c.z - hz), Vector2(c.x - hx, c.z - hz), y0, y1, Vector3.FORWARD)
	wall(key, Vector2(c.x + hx, c.z + hz), Vector2(c.x + hx, c.z - hz), y0, y1, Vector3.RIGHT)
	wall(key, Vector2(c.x - hx, c.z - hz), Vector2(c.x - hx, c.z + hz), y0, y1, Vector3.LEFT)
	if top:
		flat(key, c.x - hx, c.z - hz, c.x + hx, c.z + hz, y1, true)


func collider(center: Vector3, size: Vector3) -> void:
	_boxes.append([center, size])


## Создаёт узлы: MeshInstance3D на каждый материал и одно StaticBody3D.
func commit(parent: Node3D, materials: Dictionary, shadows := true) -> void:
	for key in _tools:
		var st: SurfaceTool = _tools[key]
		st.generate_tangents()
		var mesh := st.commit()
		var mi := MeshInstance3D.new()
		mi.name = "Geo_" + key
		mi.mesh = mesh
		mi.material_override = materials.get(key)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
	var body := StaticBody3D.new()
	body.name = "Collision"
	parent.add_child(body)
	for b in _boxes:
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = b[1]
		cs.shape = shape
		cs.position = b[0]
		body.add_child(cs)
	_tools.clear()
	_boxes.clear()
