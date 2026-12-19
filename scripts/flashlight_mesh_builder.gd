class_name FlashlightMeshBuilder
extends RefCounted
## Процедурная модель тактического фонарика.
## Размеры задаются в миллиметрах: хвост в z=0, стекло около z=145.
## Итоговая модель смотрит в −Z, начало координат — в точке хвата.
## Детали: хвостовая кнопка, корпус с алмазной насечкой, боковая кнопка,
## оранжевое кольцо, рёбра охлаждения на голове, стальной зубчатый безель,
## параболический отражатель, светодиод с куполом, стекло, клипса и кольцо для шнурка.

const MM := 0.001
const PIVOT_Z := 62.0

const KNURL_START := 26.0
const KNURL_END := 74.0
const KNURL_COUNT := 36
const KNURL_PITCH := 2.2
const KNURL_DEPTH := 0.45
const BODY_R := 12.6


class Part:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()

	func add(p: Vector3, nn: Vector3, t: Vector2) -> int:
		v.append(p)
		n.append(nn.normalized())
		uv.append(t)
		return v.size() - 1

	## Треугольник с лицевой стороной в сторону want (в Godot лицевая — по часовой).
	func tri(a: int, b: int, c: int, want: Vector3) -> void:
		var fn := (v[c] - v[a]).cross(v[b] - v[a])
		if fn.dot(want) >= 0.0:
			idx.append(a); idx.append(b); idx.append(c)
		else:
			idx.append(a); idx.append(c); idx.append(b)


static func build() -> Dictionary:
	var mats := make_materials()
	var mesh := ArrayMesh.new()

	var body := Part.new()
	_lathe(body, _tail_profile(), 72, 3.0)
	_lathe(body, _body_mid_profile(), 72, 3.0)
	_lathe(body, _head_profile(), 96, 3.0)
	# Площадка боковой кнопки сверху корпуса.
	_frame_superellipsoid(body, PI * 0.5, BODY_R + 0.55, 81.0, Vector3(4.3, 1.05, 5.4), 0.32, 0.32)
	# Крепление клипсы у хвоста.
	_frame_superellipsoid(body, PI, BODY_R + 0.35, 18.5, Vector3(3.0, 0.95, 3.6), 0.3, 0.3)
	_add_surface(mesh, "body", mats["body"], body)

	var knurl := Part.new()
	_lathe(knurl, _knurl_profile(), KNURL_COUNT * 6, 3.0, _knurl_modifier(), 80.0)
	_add_surface(mesh, "knurl", mats["body"], knurl)

	var accent := Part.new()
	_lathe(accent, PackedVector2Array([
		Vector2(12.2, 87.0), Vector2(12.95, 87.35), Vector2(12.95, 89.65), Vector2(12.2, 90.0)]), 72, 3.0)
	_add_surface(mesh, "accent", mats["accent"], accent)

	var rubber := Part.new()
	_lathe(rubber, _tail_button_profile(), 64, 2.0, Callable(), 70.0)
	_frame_superellipsoid(rubber, PI * 0.5, BODY_R + 1.95, 81.0, Vector3(3.1, 0.75, 4.1), 0.45, 0.45)
	_add_surface(mesh, "rubber", mats["rubber"], rubber)

	var steel := Part.new()
	_lathe(steel, _bezel_profile(), 288, 6.0, _bezel_modifier())
	# Клипса.
	_frame_superellipsoid(steel, PI, BODY_R + 0.72, 40.0, Vector3(2.3, 0.32, 21.5), 0.18, 0.25)
	_frame_superellipsoid(steel, PI, BODY_R + 1.1, 61.2, Vector3(2.3, 0.55, 1.3), 0.5, 0.4)
	_frame_superellipsoid(steel, PI, BODY_R + 1.35, 18.5, Vector3(2.4, 0.35, 3.0), 0.25, 0.3)
	# Кольцо для шнурка у хвоста.
	_torus(steel, Vector3(11.4, 0.0, -1.2), Vector3(0.0, 1.0, 0.0), Vector3(1.0, 0.0, 0.0), 3.9, 0.55)
	_add_surface(mesh, "steel", mats["steel"], steel)

	var reflector := Part.new()
	_lathe(reflector, _reflector_profile(), 112, 4.0, Callable(), 80.0)
	_add_surface(mesh, "reflector", mats["reflector"], reflector)

	var led_base := Part.new()
	_lathe(led_base, PackedVector2Array([Vector2(3.4, 132.0), Vector2(0.0, 132.0)]), 48, 1.0)
	_box_axis(led_base, Vector3(0.0, 0.0, 132.3), Vector3(1.75, 1.75, 0.32), 0.18)
	_add_surface(mesh, "led_base", mats["led_base"], led_base)

	var led := Part.new()
	_box_axis(led, Vector3(0.0, 0.0, 132.66), Vector3(1.05, 1.05, 0.1), 0.15)
	_add_surface(mesh, "led", mats["led"], led)

	var lens := Part.new()
	_lathe(lens, PackedVector2Array([Vector2(18.0, 145.4), Vector2(9.0, 145.4), Vector2(0.0, 145.4)]), 96, 1.0)
	var dome := PackedVector2Array()
	for k in 13:
		var a := PI * 0.5 * float(k) / 12.0
		dome.append(Vector2(cos(a) * 1.55, 132.62 + sin(a) * 1.55))
	_lathe(lens, dome, 32, 1.0, Callable(), 80.0)
	_add_surface(mesh, "lens", mats["lens"], lens)

	return {"mesh": mesh, "materials": mats}


# ---------------------------------------------------------------- профили

static func _tail_profile() -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(8.6, 2.6), Vector2(8.6, 0.9), Vector2(9.3, 0.0), Vector2(12.4, 0.0),
		Vector2(13.15, 0.45), Vector2(13.45, 1.3), Vector2(13.45, 12.7), Vector2(13.05, 13.55),
		Vector2(12.25, 13.9), Vector2(12.25, 15.0), Vector2(12.6, 15.35),
		Vector2(12.6, 22.4), Vector2(12.15, 22.75), Vector2(12.15, 23.65), Vector2(12.6, 24.0),
		Vector2(12.6, KNURL_START)])


static func _knurl_profile() -> PackedVector2Array:
	var p := PackedVector2Array()
	var steps := int((KNURL_END - KNURL_START) / (KNURL_PITCH / 5.0))
	for i in steps + 1:
		p.append(Vector2(BODY_R, lerpf(KNURL_START, KNURL_END, float(i) / steps)))
	return p


static func _body_mid_profile() -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(12.6, KNURL_END), Vector2(12.6, 86.0), Vector2(12.2, 86.4), Vector2(12.2, 87.0)])


static func _head_profile() -> PackedVector2Array:
	var p := PackedVector2Array([
		Vector2(12.2, 90.0), Vector2(12.2, 90.6), Vector2(12.6, 91.0), Vector2(12.6, 92.0),
		Vector2(12.1, 92.4), Vector2(12.1, 93.2), Vector2(12.7, 93.6), Vector2(14.2, 97.0)])
	var z := 97.0
	for i in 8:
		p.append(Vector2(15.8, z + 0.5))
		p.append(Vector2(15.8, z + 1.7))
		p.append(Vector2(14.2, z + 2.2))
		z += 2.6
		p.append(Vector2(14.2, z))
	# Плавное расширение к безелю.
	for k in range(1, 11):
		var t := float(k) / 10.0
		var e := 1.0 - pow(1.0 - t, 2.2)
		p.append(Vector2(lerpf(14.2, 19.4, e), lerpf(z, 128.0, t)))
	p.append(Vector2(19.4, 128.4))
	return p


static func _bezel_profile() -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(19.4, 128.4), Vector2(20.1, 128.85), Vector2(20.1, 145.2), Vector2(19.7, 146.2),
		Vector2(18.1, 146.2), Vector2(17.95, 145.4)])


static func _reflector_profile() -> PackedVector2Array:
	var p := PackedVector2Array()
	for k in 25:
		var t := float(k) / 24.0
		var r := lerpf(17.7, 3.4, t)
		var q := (r - 3.4) / (17.7 - 3.4)
		p.append(Vector2(r, 132.0 + 13.2 * pow(q, 1.6)))
	return p


static func _tail_button_profile() -> PackedVector2Array:
	var p := PackedVector2Array()
	for k in 13:
		var t := float(k) / 12.0
		var r := 8.55 * t
		p.append(Vector2(r, -0.9 + 2.2 * pow(t, 2.6)))
	p.append(Vector2(8.6, 2.6))
	return p


# ---------------------------------------------------------- модификаторы

static func _tri_wave(x: float) -> float:
	return 1.0 - absf(fposmod(x, 1.0) - 0.5) * 2.0


static func _knurl_modifier() -> Callable:
	return func(th: float, rz: Vector2) -> Vector2:
		var z := rz.y
		var fade := smoothstep(KNURL_START, KNURL_START + 1.3, z) * (1.0 - smoothstep(KNURL_END - 1.3, KNURL_END, z))
		var a := th * KNURL_COUNT / TAU
		var h := minf(_tri_wave(a + z / KNURL_PITCH), _tri_wave(a - z / KNURL_PITCH))
		h = minf(h * 1.7, 1.0)
		return Vector2(rz.x - KNURL_DEPTH * (1.0 - h) * fade, z)


static func _bezel_modifier() -> Callable:
	return func(th: float, rz: Vector2) -> Vector2:
		if rz.y < 146.0:
			return rz
		var w := fposmod(th * 5.0 / TAU, 1.0)
		var tooth := smoothstep(0.0, 0.07, w) * (1.0 - smoothstep(0.5, 0.57, w))
		return Vector2(rz.x, rz.y + 1.7 * tooth)


# ---------------------------------------------------------- генераторы

static func _to_final(p: Vector3) -> Vector3:
	return Vector3(p.x * MM, p.y * MM, -(p.z - PIVOT_Z) * MM)


static func _n_final(n: Vector3) -> Vector3:
	return Vector3(n.x, n.y, -n.z).normalized()


static func _split_runs(p: PackedVector2Array, crease_deg: float) -> Array:
	var runs: Array = []
	var cur := PackedVector2Array([p[0]])
	for i in range(1, p.size()):
		cur.append(p[i])
		if i < p.size() - 1:
			var d0 := (p[i] - p[i - 1]).normalized()
			var d1 := (p[i + 1] - p[i]).normalized()
			if absf(rad_to_deg(d0.angle_to(d1))) > crease_deg:
				runs.append(cur)
				cur = PackedVector2Array([p[i]])
	runs.append(cur)
	return runs


static func _lathe(part: Part, profile: PackedVector2Array, segs: int, uv_u: float,
		modifier: Callable = Callable(), crease_deg := 35.0) -> void:
	for run in _split_runs(profile, crease_deg):
		_lathe_run(part, run, segs, uv_u, modifier)


static func _lathe_run(part: Part, run: PackedVector2Array, segs: int, uv_u: float, modifier: Callable) -> void:
	var rows := run.size()
	if rows < 2:
		return
	var grid: Array[PackedVector3Array] = []
	for i in rows:
		var row := PackedVector3Array()
		row.resize(segs)
		for j in segs:
			var th := TAU * float(j) / segs
			var rz := run[i]
			if modifier.is_valid():
				rz = modifier.call(th, rz)
			row[j] = Vector3(cos(th) * rz.x, sin(th) * rz.x, rz.y)
		grid.append(row)

	var base := part.v.size()
	for i in rows:
		var i0 := maxi(i - 1, 0)
		var i1 := mini(i + 1, rows - 1)
		var d := run[i1] - run[i0]
		var hint_rz := Vector2(d.y, -d.x)
		for j in segs + 1:
			var jj := j % segs
			var th := TAU * float(jj) / segs
			var t_prof := grid[i1][jj] - grid[i0][jj]
			var t_ring := grid[i][(jj + 1) % segs] - grid[i][(jj - 1 + segs) % segs]
			var hint := Vector3(cos(th) * hint_rz.x, sin(th) * hint_rz.x, hint_rz.y)
			var nn := t_prof.cross(t_ring)
			if nn.length() < 1e-8:
				nn = hint
			elif nn.dot(hint) < 0.0:
				nn = -nn
			var p := grid[i][jj]
			part.add(_to_final(p), _n_final(nn), Vector2(float(j) / segs * uv_u, p.z / 20.0))
	var stride := segs + 1
	for i in rows - 1:
		for j in segs:
			var a := base + i * stride + j
			var b := a + stride
			var c := a + 1
			var dd := b + 1
			var want := part.n[a] + part.n[dd]
			part.tri(a, b, c, want)
			part.tri(c, b, dd, want)


static func _sp(x: float, e: float) -> float:
	return signf(x) * pow(absf(x), e)


## Суперэллипсоид (скруглённый брусок) в произвольной системе осей (мм).
static func _superellipsoid(part: Part, center: Vector3, ax: Vector3, ay: Vector3, az: Vector3,
		half: Vector3, e1: float, e2: float, nu := 40, nv := 20) -> void:
	var base := part.v.size()
	for iv in nv + 1:
		var vv := lerpf(-PI * 0.5, PI * 0.5, float(iv) / nv)
		var cv := cos(vv)
		var sv := sin(vv)
		for iu in nu + 1:
			var u := lerpf(-PI, PI, float(iu) / nu)
			var cu := cos(u)
			var su := sin(u)
			var x := half.x * _sp(cv, e1) * _sp(cu, e2)
			var y := half.y * _sp(cv, e1) * _sp(su, e2)
			var z := half.z * _sp(sv, e1)
			var nx := _sp(cv, 2.0 - e1) * _sp(cu, 2.0 - e2) / half.x
			var ny := _sp(cv, 2.0 - e1) * _sp(su, 2.0 - e2) / half.y
			var nz := _sp(sv, 2.0 - e1) / half.z
			var raw := center + ax * x + ay * y + az * z
			var rn := ax * nx + ay * ny + az * nz
			if rn.length() < 1e-8:
				rn = az * signf(sv)
			part.add(_to_final(raw), _n_final(rn), Vector2(float(iu) / nu, float(iv) / nv))
	var stride := nu + 1
	for iv in nv:
		for iu in nu:
			var a := base + iv * stride + iu
			var b := a + stride
			var c := a + 1
			var d := b + 1
			var want := part.n[a] + part.n[d]
			part.tri(a, b, c, want)
			part.tri(c, b, d, want)


## Скруглённый брусок, ориентированный по поверхности корпуса:
## angle — угол вокруг оси, radial — расстояние центра от оси, z — положение вдоль оси.
## half = (вдоль окружности, по радиусу, вдоль оси).
static func _frame_superellipsoid(part: Part, angle: float, radial: float, z: float,
		half: Vector3, e1: float, e2: float) -> void:
	var radial_dir := Vector3(cos(angle), sin(angle), 0.0)
	var tangent := Vector3(-sin(angle), cos(angle), 0.0)
	var axial := Vector3(0.0, 0.0, 1.0)
	# Параметризация: x — касательная, y — ось фонаря, z — радиальная (купол наружу).
	_superellipsoid(part, radial_dir * radial + axial * z, tangent, axial, radial_dir,
		Vector3(half.x, half.z, half.y), e1, e2)


static func _box_axis(part: Part, center: Vector3, half: Vector3, e: float) -> void:
	_superellipsoid(part, center, Vector3.RIGHT, Vector3.UP, Vector3(0.0, 0.0, 1.0), half, e, e, 24, 12)


static func _torus(part: Part, center: Vector3, axis_n: Vector3, ax: Vector3, big_r: float, small_r: float,
		nu := 48, nv := 14) -> void:
	var ay := axis_n.cross(ax).normalized()
	var base := part.v.size()
	for i in nu + 1:
		var u := TAU * float(i) / nu
		var dir := ax * cos(u) + ay * sin(u)
		for j in nv + 1:
			var w := TAU * float(j) / nv
			var nn := dir * cos(w) + axis_n * sin(w)
			part.add(_to_final(center + dir * big_r + nn * small_r), _n_final(nn), Vector2(float(i) / nu, float(j) / nv))
	var stride := nv + 1
	for i in nu:
		for j in nv:
			var a := base + i * stride + j
			var b := a + stride
			var c := a + 1
			var d := b + 1
			var want := part.n[a] + part.n[d]
			part.tri(a, b, c, want)
			part.tri(c, b, d, want)


static func _add_surface(mesh: ArrayMesh, surface_name: String, mat: Material, part: Part) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in part.v.size():
		st.set_normal(part.n[i])
		st.set_uv(part.uv[i])
		st.add_vertex(part.v[i])
	for i in part.idx:
		st.add_index(i)
	st.generate_tangents()
	st.commit(mesh)
	var s := mesh.get_surface_count() - 1
	mesh.surface_set_material(s, mat)
	mesh.surface_set_name(s, surface_name)


# ------------------------------------------------------------- материалы

static func noise_tex(freq: float, seed: int, as_normal := false, bump := 1.0,
		ramp: Gradient = null, size := 256, octaves := 4) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.seed = seed
	n.fractal_octaves = octaves
	var t := NoiseTexture2D.new()
	t.width = size
	t.height = size
	t.seamless = true
	t.noise = n
	t.as_normal_map = as_normal
	t.bump_strength = bump
	if ramp:
		t.color_ramp = ramp
	return t


static func gradient(a: Color, b: Color) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, a)
	g.set_color(1, b)
	return g


static func make_materials() -> Dictionary:
	var body := StandardMaterial3D.new()
	body.resource_name = "Анодированный алюминий"
	body.albedo_color = Color(0.06, 0.062, 0.068)
	body.albedo_texture = noise_tex(0.03, 11, false, 1.0, gradient(Color(0.82, 0.82, 0.82), Color(1, 1, 1)))
	body.metallic = 0.75
	body.metallic_specular = 0.55
	body.roughness = 0.55
	body.roughness_texture = noise_tex(0.05, 12, false, 1.0, gradient(Color(0.6, 0.6, 0.6), Color(1, 1, 1)))
	body.clearcoat_enabled = true
	body.clearcoat = 0.25
	body.clearcoat_roughness = 0.35

	var accent := StandardMaterial3D.new()
	accent.resource_name = "Оранжевое анодирование"
	accent.albedo_color = Color(0.86, 0.33, 0.05)
	accent.metallic = 0.6
	accent.roughness = 0.32

	var rubber := StandardMaterial3D.new()
	rubber.resource_name = "Резина"
	rubber.albedo_color = Color(0.028, 0.028, 0.03)
	rubber.roughness = 0.86
	rubber.normal_enabled = true
	rubber.normal_texture = noise_tex(0.18, 21, true, 3.0, null, 128, 2)
	rubber.normal_scale = 0.35
	rubber.uv1_scale = Vector3(3, 3, 1)

	var steel := StandardMaterial3D.new()
	steel.resource_name = "Нержавеющая сталь"
	steel.albedo_color = Color(0.66, 0.66, 0.64)
	steel.metallic = 1.0
	steel.roughness = 0.26
	steel.anisotropy_enabled = true
	steel.anisotropy = 0.55

	var reflector := StandardMaterial3D.new()
	reflector.resource_name = "Зеркальный отражатель"
	reflector.albedo_color = Color(0.96, 0.96, 0.94)
	reflector.metallic = 1.0
	reflector.roughness = 0.07
	reflector.normal_enabled = true
	reflector.normal_texture = noise_tex(0.12, 31, true, 1.5, null, 128, 1)
	reflector.normal_scale = 0.12
	reflector.uv1_scale = Vector3(4, 3, 1)
	reflector.emission_enabled = true
	reflector.emission = Color(1.0, 0.93, 0.8)
	reflector.emission_energy_multiplier = 0.0

	var led_base := StandardMaterial3D.new()
	led_base.resource_name = "Керамика светодиода"
	led_base.albedo_color = Color(0.86, 0.85, 0.82)
	led_base.roughness = 0.5

	var led := StandardMaterial3D.new()
	led.resource_name = "Люминофор светодиода"
	led.albedo_color = Color(0.95, 0.85, 0.35)
	led.roughness = 0.4
	led.emission_enabled = true
	led.emission = Color(1.0, 0.94, 0.78)
	led.emission_energy_multiplier = 0.0

	var lens := StandardMaterial3D.new()
	lens.resource_name = "Стекло"
	lens.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lens.albedo_color = Color(0.82, 0.88, 0.96, 0.08)
	lens.metallic = 0.0
	lens.metallic_specular = 1.0
	lens.roughness = 0.03
	lens.emission_enabled = true
	lens.emission = Color(1.0, 0.95, 0.85)
	lens.emission_energy_multiplier = 0.0

	return {
		"body": body, "accent": accent, "rubber": rubber, "steel": steel,
		"reflector": reflector, "led_base": led_base, "led": led, "lens": lens,
	}
