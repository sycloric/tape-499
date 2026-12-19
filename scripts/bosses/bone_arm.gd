class_name BoneArm
extends Node3D
## Длинная костяная рука из звеньев: тянется от плеча к цели по дуге на
## любую длину. Одна и та же рука у Консьержа и у Прорехи (другой цвет).
## Все точки — в координатах родителя (арены).

const SEGMENTS := 11

var base := Vector3.ZERO              ## Плечо.
var tip := Vector3(0, 1, 0)           ## Запястье.
var bend := Vector3(0, 1.2, 0)        ## Куда выгнут локоть.
var point := Vector3(0, 0, 1)         ## Куда смотрят пальцы.
var palm := Vector3(0, -1, 0)         ## Куда смотрит ладонь.
var curl := 0.25                      ## 0 — прямые пальцы, 1 — кулак.
var thick := 0.62
var hand_scale := 1.4
var material: Material
var _mm: MultiMesh
var _hand: Node3D
var _fingers: Array = []              ## [узел, исходный базис, доля сгиба]
var _tw: Tween


func _ready() -> void:
	var seg := Models.SCENES["bone_segment"].instantiate() as Node3D
	var src := seg.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.mesh = src.mesh
	_mm.instance_count = SEGMENTS
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _mm
	mi.material_override = material if material else _bone()
	mi.extra_cull_margin = 30.0
	add_child(mi)
	seg.free()
	_hand = Models.SCENES["bone_hand"].instantiate()
	add_child(_hand)
	for n in _hand.find_children("*", "MeshInstance3D", true, false):
		(n as MeshInstance3D).material_override = material if material else _bone()
	for k in 5:
		for part in ["A", "B"]:
			var f := _hand.find_child("F%d%s" % [k, part], true, false) as Node3D
			if f:
				_fingers.append([f, f.transform.basis, 0.8 if part == "A" else 1.35])
	refresh()


static var _bone_mat: StandardMaterial3D

static func _bone() -> Material:
	if _bone_mat == null:
		_bone_mat = make_material(Color(0.74, 0.62, 0.42), Color.BLACK)
	return _bone_mat


static func make_material(col: Color, glow: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.albedo_texture = preload("res://assets/textures/grime.png")
	m.roughness = 0.6
	m.uv1_triplanar = true
	m.normal_enabled = true
	m.normal_texture = preload("res://assets/textures/paper_normal.png")
	if glow != Color.BLACK:
		m.emission_enabled = true
		m.emission = glow
		m.rim_enabled = true
		m.rim = 1.0
		m.rim_tint = 0.2
	return m


func _process(_delta: float) -> void:
	if visible:
		refresh()


func refresh() -> void:
	if _mm == null:
		return
	var a := base
	var d := tip
	var b := a.lerp(d, 0.3) + bend
	var c := a.lerp(d, 0.75) + bend * 0.75
	var prev := a
	for i in SEGMENTS:
		var t := float(i + 1) / SEGMENTS
		var p := a.bezier_interpolate(b, c, d, t)
		var w := thick * lerpf(1.25, 0.8, t)
		_mm.set_instance_transform(i, _along(prev, p, w))
		prev = p
	var y := point.normalized()
	var z := palm - y * palm.dot(y)
	z = z.normalized() if z.length() > 0.01 else y.cross(Vector3.RIGHT).normalized()
	_hand.transform = Transform3D(Basis(y.cross(z), y, z) * hand_scale, d)
	for f in _fingers:
		(f[0] as Node3D).transform.basis = (f[1] as Basis) * Basis(Vector3.RIGHT, curl * float(f[2]))


func _along(a: Vector3, b: Vector3, w: float) -> Transform3D:
	var y := b - a
	var l := maxf(y.length(), 0.001)
	y /= l
	var x := y.cross(Vector3(0.31, 0.17, 0.93)).normalized()
	return Transform3D(Basis(x * w, y * l * 1.06, x.cross(y) * w), a)


## Новое движение отменяет прежнее.
func motion() -> Tween:
	if _tw and _tw.is_valid():
		_tw.kill()
	_tw = create_tween()
	return _tw


func moving() -> bool:
	return _tw != null and _tw.is_valid() and _tw.is_running()
