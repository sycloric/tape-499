class_name Lamp
extends Node3D
## Потолочная люминесцентная панель. Свечение задаёт шейдер, а настоящий
## источник света есть не у каждой панели (зависит от настройки «Количество
## света»), чтобы слабые ПК не тормозили.

const PANEL_SIZE := Vector3(1.2, 0.04, 0.6)
const SHADER := preload("res://shaders/world/fluorescent.gdshader")

static var _panel_mesh: BoxMesh
static var _frame_mesh: BoxMesh
static var _frame_mat: StandardMaterial3D

var light: OmniLight3D
var power := 0.0
var broken := false        ## «Больная» лампа: постоянно мерцает.
var _mat: ShaderMaterial
var _target := 0.0
var _seq := 0.0            ## Время «запуска» лампы (несколько вспышек).
var _seed := 0.0
var _base_energy := 1.0
var _flicker_burst := 0.0
var _hard := 0.0           ## Жёсткое мигание перед монстром (секунды).
var _hard_next := 0.0
var _hard_v := 1.0
var _dust: GPUParticles3D
static var _dust_mat: ParticleProcessMaterial
static var _dust_mesh: QuadMesh
var _calm_v := -1.0        ## Щадящий режим: сглаженная яркость (-1 — ещё не задана).


static func _ensure_meshes() -> void:
	if _panel_mesh:
		return
	_panel_mesh = BoxMesh.new()
	_panel_mesh.size = PANEL_SIZE
	_frame_mesh = BoxMesh.new()
	_frame_mesh.size = PANEL_SIZE + Vector3(0.08, -0.02, 0.08)
	_frame_mat = StandardMaterial3D.new()
	_frame_mat.albedo_color = Color(0.62, 0.6, 0.55)
	_frame_mat.metallic = 0.5
	_frame_mat.roughness = 0.5


func setup(color: Color, with_light: bool, light_shadow: bool, on: bool, seed_value: float) -> void:
	_ensure_meshes()
	_seed = seed_value
	var frame := MeshInstance3D.new()
	frame.mesh = _frame_mesh
	frame.material_override = _frame_mat
	frame.position.y = 0.005
	frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(frame)
	var panel := MeshInstance3D.new()
	panel.mesh = _panel_mesh
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("light_color", color)
	_mat.set_shader_parameter("seed", seed_value)
	panel.material_override = _mat
	panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	panel.position.y = -0.01
	add_child(panel)
	if with_light:
		light = OmniLight3D.new()
		light.light_color = color
		light.omni_range = 7.5
		light.omni_attenuation = 1.15
		_base_energy = 1.35
		light.light_energy = 0.0
		light.light_specular = 0.35
		light.position.y = -0.3
		light.shadow_enabled = light_shadow
		light.shadow_bias = 0.06
		light.shadow_normal_bias = 1.2
		light.distance_fade_enabled = true
		light.distance_fade_begin = 22.0
		light.distance_fade_length = 8.0
		light.distance_fade_shadow = 14.0
		light.light_volumetric_fog_energy = 1.4
		add_child(light)
		if float(Settings.get_value("light_density")) >= 0.75:
			_add_dust()
	power = 1.0 if on else 0.0
	_target = power
	_apply(power)


## Включение с задержкой и «стартерным» мерцанием, как у настоящих ламп.
func switch_on(delay: float) -> void:
	_target = 1.0
	_seq = -delay


func switch_off() -> void:
	_target = 0.0
	_seq = 0.0
	power = 0.0
	if not Settings.calm():  # щадящий режим гасит плавно в _process_calm
		_apply(0.0)


func flicker_burst(time: float) -> void:
	_flicker_burst = time


## Жёсткое мигание: свет рвётся, гаснет и вспыхивает ярче обычного.
func hard_flicker(time: float) -> void:
	_hard = time
	_hard_next = 0.0


func _process(delta: float) -> void:
	if not is_visible_in_tree() and _seq >= 1.0 and _hard <= 0.0 and _flicker_burst <= 0.0:
		return
	if Settings.calm():  # щадящий режим: вместо мигания — плавное затухание
		_process_calm(delta)
		return
	_calm_v = -1.0
	if _target > 0.5 and _seq < 1.0:
		_seq += delta
		if _seq < 0.0:
			return
		# Пара вспышек перед устойчивым светом.
		var t := _seq
		var v := 0.0
		if t < 0.06: v = 0.8
		elif t < 0.16: v = 0.0
		elif t < 0.22: v = 1.0
		elif t < 0.42: v = 0.05
		else: v = 1.0
		if t >= 0.42 and t - delta < 0.42:
			pass
		power = v
		_apply(v)
		if _seq >= 1.0:
			power = 1.0
			_apply(1.0)
		return
	if power <= 0.0:
		return
	if _hard > 0.0:
		_hard -= delta
		_hard_next -= delta
		if _hard_next <= 0.0:
			# Короткие рваные вспышки и провалы в темноту разной длины.
			var r := randf()
			if r < 0.45:
				_hard_v = 0.0
				_hard_next = randf_range(0.04, 0.16)
			elif r < 0.55:
				_hard_v = 0.0
				_hard_next = randf_range(0.25, 0.45)
			elif r < 0.8:
				_hard_v = 1.6
				_hard_next = randf_range(0.03, 0.07)
			else:
				_hard_v = 1.0
				_hard_next = randf_range(0.05, 0.12)
		_apply(_hard_v)
		if _hard <= 0.0:
			_apply(1.0)
		return
	if broken or _flicker_burst > 0.0:
		_flicker_burst = maxf(_flicker_burst - delta, 0.0)
		var t := Time.get_ticks_msec() * 0.001 * 17.0 + _seed * 31.0
		var n := sin(t) * sin(t * 2.7 + 1.3) * sin(t * 0.37)
		var v := 1.0 if n > -0.25 else 0.08
		if broken and fmod(t * 0.05, 1.0) > 0.7:
			v = 1.0
		_apply(v)


## Щадящий режим: те же события (запуск, мигание перед монстром, «больная»
## лампа), но свет только плавно тускнеет и разгорается — медленнее 1 раза в
## секунду. Предупреждение о монстре остаётся: свет заметно проседает.
func _process_calm(delta: float) -> void:
	if _calm_v < 0.0:
		_calm_v = float(_mat.get_shader_parameter("power"))
	var target := 0.0
	var t := Time.get_ticks_msec() * 0.001 + _seed * 7.0
	if _target > 0.5 and _seq < 1.0:
		_seq += delta
		if _seq < 0.0:
			_apply(_calm_v)
			return
		target = 1.0
		if _seq >= 1.0:
			power = 1.0
	elif power <= 0.0:
		# выключение — быстрое, но плавное затухание
		if _calm_v > 0.001:
			_calm_v = Settings.calm_follow(_calm_v, 0.0, delta, 5.0)
			_apply(_calm_v if _calm_v > 0.01 else 0.0)
		return
	elif _hard > 0.0:
		# монстр рядом: свет глубоко проседает и медленно «дышит»
		_hard -= delta
		target = 0.18 + 0.22 * (0.5 + 0.5 * sin(t * 2.4))
		if _hard <= 0.0:
			target = 1.0
	elif broken or _flicker_burst > 0.0:
		_flicker_burst = maxf(_flicker_burst - delta, 0.0)
		target = 0.45 + 0.35 * (0.5 + 0.5 * sin(t * 1.3))
	else:
		target = 1.0
	_calm_v = Settings.calm_follow(_calm_v, target, delta, 2.5)
	_apply(_calm_v)


var _last_applied := -10.0

func _apply(v: float) -> void:
	if is_equal_approx(_last_applied, v):
		return
	_last_applied = v
	_mat.set_shader_parameter("power", v)
	if light:
		light.light_energy = _base_energy * v
		light.visible = v > 0.01
	if _dust:
		_dust.visible = v > 0.3


## Пыль, медленно плавающая в свете лампы: заметна, когда свет бьёт в глаза
## или в луче фонарика.
func _add_dust() -> void:
	if _dust_mat == null:
		_dust_mat = ParticleProcessMaterial.new()
		_dust_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		_dust_mat.emission_box_extents = Vector3(1.4, 1.0, 1.4)
		_dust_mat.direction = Vector3(0, -1, 0)
		_dust_mat.spread = 180.0
		_dust_mat.initial_velocity_min = 0.005
		_dust_mat.initial_velocity_max = 0.03
		_dust_mat.gravity = Vector3(0, -0.004, 0)
		_dust_mat.turbulence_enabled = true
		_dust_mat.turbulence_noise_strength = 0.6
		_dust_mat.turbulence_noise_speed_random = 0.3
		_dust_mat.turbulence_influence_min = 0.02
		_dust_mat.turbulence_influence_max = 0.06
		_dust_mat.scale_min = 0.5
		_dust_mat.scale_max = 1.3
		_dust_mesh = QuadMesh.new()
		_dust_mesh.size = Vector2(0.008, 0.008)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.albedo_color = Color(1.0, 0.95, 0.85, 0.35)
		m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		m.distance_fade_min_distance = 6.0
		m.distance_fade_max_distance = 0.3
		_dust_mesh.material = m
	_dust = GPUParticles3D.new()
	_dust.amount = 26
	_dust.lifetime = 14.0
	_dust.preprocess = 0.75
	_dust.fixed_fps = 20
	_dust.visibility_range_end = 14.0
	_dust.process_material = _dust_mat
	_dust.draw_pass_1 = _dust_mesh
	_dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dust.position.y = -1.2
	_dust.visibility_aabb = AABB(Vector3(-2, -1.5, -2), Vector3(4, 3, 4))
	add_child(_dust)
