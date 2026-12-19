class_name WorldMaterials
extends RefCounted
## Материалы мира на шейдерах. Палитра слегка меняется от уровня к уровню:
## от классического жёлтого к болезненно-зелёному и выцветшему.

const NOISE := preload("res://assets/textures/noise_rgba.png")
const GRIME := preload("res://assets/textures/grime.png")
const PAPER_N := preload("res://assets/textures/paper_normal.png")
const CARPET_H := preload("res://assets/textures/carpet_height.png")
const CARPET_N := preload("res://assets/textures/carpet_normal.png")

## Палитры зон: каждые 100 дверей место меняется.
## 0 — жёлтые офисы, 1 — серый склад, 2 — бордовый отель,
## 3 — мятная больница, 4 — тёмная «глубина».
const ZONE_LOOKS := [
	{"wall": Color(0.78, 0.70, 0.42), "stripe": Color(0.70, 0.62, 0.36), "motif": Color(0.62, 0.55, 0.32), "carpet": Color(0.50, 0.42, 0.24), "light": Color(1.0, 0.95, 0.8), "tile": Color(0.74, 0.70, 0.56), "fog": Color(0.62, 0.55, 0.36), "stain": 0.7, "broken": 0.08},
	{"wall": Color(0.56, 0.58, 0.56), "stripe": Color(0.50, 0.52, 0.51), "motif": Color(0.44, 0.47, 0.47), "carpet": Color(0.30, 0.32, 0.33), "light": Color(0.88, 0.94, 1.0), "tile": Color(0.66, 0.68, 0.68), "fog": Color(0.45, 0.50, 0.55), "stain": 0.85, "broken": 0.12},
	{"wall": Color(0.46, 0.14, 0.12), "stripe": Color(0.40, 0.11, 0.10), "motif": Color(0.58, 0.40, 0.18), "carpet": Color(0.26, 0.09, 0.07), "light": Color(1.0, 0.82, 0.62), "tile": Color(0.55, 0.47, 0.38), "fog": Color(0.55, 0.30, 0.20), "stain": 1.0, "broken": 0.16},
	{"wall": Color(0.62, 0.74, 0.68), "stripe": Color(0.56, 0.68, 0.62), "motif": Color(0.50, 0.60, 0.56), "carpet": Color(0.34, 0.40, 0.38), "light": Color(0.85, 1.0, 0.95), "tile": Color(0.70, 0.76, 0.74), "fog": Color(0.40, 0.55, 0.50), "stain": 1.15, "broken": 0.22},
	{"wall": Color(0.22, 0.18, 0.24), "stripe": Color(0.19, 0.15, 0.21), "motif": Color(0.30, 0.10, 0.12), "carpet": Color(0.12, 0.09, 0.11), "light": Color(1.0, 0.55, 0.45), "tile": Color(0.30, 0.26, 0.30), "fog": Color(0.35, 0.15, 0.18), "stain": 1.3, "broken": 0.3},
]

static var _cache := {}


static func palette(zone: int) -> Dictionary:
	return ZONE_LOOKS[clampi(zone, 0, ZONE_LOOKS.size() - 1)]


## Материалы зоны (создаются один раз и переиспользуются).
static func for_zone(zone: int) -> Dictionary:
	if not _cache.has(zone):
		_cache[zone] = build(zone)
	return _cache[zone]


static func build(zone: int) -> Dictionary:
	var pal := palette(zone)
	var wall := ShaderMaterial.new()
	wall.shader = preload("res://shaders/world/wallpaper.gdshader")
	wall.set_shader_parameter("base_color", pal["wall"])
	wall.set_shader_parameter("stripe_color", pal["stripe"])
	wall.set_shader_parameter("motif_color", pal["motif"])
	wall.set_shader_parameter("stain_amount", float(pal["stain"]))
	wall.set_shader_parameter("noise_tex", NOISE)
	wall.set_shader_parameter("paper_normal", PAPER_N)

	var carpet := ShaderMaterial.new()
	carpet.shader = preload("res://shaders/world/carpet.gdshader")
	carpet.set_shader_parameter("carpet_color", pal["carpet"])
	carpet.set_shader_parameter("carpet_dark", (pal["carpet"] as Color).darkened(0.4))
	carpet.set_shader_parameter("wet_amount", clampf(0.45 + zone * 0.1, 0.45, 0.9))
	carpet.set_shader_parameter("noise_tex", NOISE)
	carpet.set_shader_parameter("fiber_height", CARPET_H)
	carpet.set_shader_parameter("fiber_normal", CARPET_N)

	var ceiling := ShaderMaterial.new()
	ceiling.shader = preload("res://shaders/world/ceiling.gdshader")
	ceiling.set_shader_parameter("noise_tex", NOISE)
	ceiling.set_shader_parameter("paper_normal", PAPER_N)
	ceiling.set_shader_parameter("tile_color", pal["tile"])
	ceiling.set_shader_parameter("grid_color", (pal["tile"] as Color).darkened(0.3))

	var trim := StandardMaterial3D.new()
	trim.albedo_color = Color(0.36, 0.28, 0.19)
	trim.roughness = 0.55
	trim.metallic_specular = 0.4

	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.0, 0.0, 0.0)
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.42, 0.44, 0.43)
	metal.metallic = 0.75
	metal.roughness = 0.42

	var cardboard := StandardMaterial3D.new()
	cardboard.albedo_color = Color(0.52, 0.40, 0.25)
	cardboard.roughness = 0.9
	cardboard.albedo_texture = GRIME
	cardboard.uv1_scale = Vector3(0.6, 0.6, 0.6)
	cardboard.uv1_triplanar = true

	return {"wall": wall, "carpet": carpet, "ceiling": ceiling, "trim": trim, "dark": dark,
		"metal": metal, "cardboard": cardboard, "light_color": pal["light"],
		"fog": pal["fog"], "broken": pal["broken"]}
