class_name Flashlight
extends Node3D
## Фонарик в руке: включение на F, инерция и покачивание руки,
## лёгкое живое мерцание и редкие «сбои», щелчок кнопки.
## Узел должен быть ребёнком Camera3D.

signal toggled(is_on: bool)

@export var start_on: bool = true

@export_group("Свет")
@export var beam_energy: float = 5.0
@export var beam_range: float = 26.0
@export_range(5.0, 60.0) var beam_angle: float = 24.0
@export var spill_energy: float = 0.5
@export var led_emission: float = 9.0
@export var reflector_emission: float = 0.9
@export var lens_emission: float = 0.35
## Скорость включения/выключения (1/сек).
@export var switch_speed: float = 16.0

@export_group("Мерцание")
@export var flicker_enabled: bool = true
@export var flicker_min_interval: float = 8.0
@export var flicker_max_interval: float = 24.0
@export_range(0.0, 0.2) var micro_flicker: float = 0.03

@export_group("Положение и инерция")
@export var rest_position := Vector3(0.17, -0.16, -0.27)
## На каком расстоянии луч сходится с центром экрана.
@export var aim_distance: float = 10.0
@export var rotation_lag: float = 13.0
@export var max_lag_degrees: float = 8.0
@export var hand_bob: float = 0.6
@export var idle_sway: float = 0.0035
@export var toggle_kick: float = 0.012

@onready var model: MeshInstance3D = $Model
@onready var beam: SpotLight3D = $Beam
@onready var spill: OmniLight3D = $Spill
@onready var click_player: AudioStreamPlayer = $Click

## В руке другая вещь: фонарик спрятан и не светит.
var stowed := false
var is_on := false
## Разряд батареи: процентов в секунду (обычный и улучшенный фонарик).
@export var drain_per_sec := 0.55
@export var drain_pro_per_sec := 0.32
var pro := false
var _pro_model: Node3D
var _base_energy := 5.0

var _camera: Node3D
var _player: Node
var _rest := Transform3D.IDENTITY
var _rot := Quaternion.IDENTITY
var _level := 0.0
var _flicker_timer := 0.0
var _flicker_left := 0.0
var _flicker_value := 1.0
var _flicker_hold := 0.0
var _calm_f := 1.0  # щадящий режим: сглаженная яркость
var _kick := 0.0
var _t := 0.0
var _mat_led: StandardMaterial3D
var _mat_reflector: StandardMaterial3D
var _mat_lens: StandardMaterial3D


func _ready() -> void:
	_camera = get_parent() as Node3D
	process_priority = 100
	_setup_materials()
	beam.spot_range = beam_range
	beam.spot_angle = beam_angle
	click_player.stream = load("res://assets/audio/sfx/el_flashlight_click.ogg")
	click_player.bus = &"SFX"
	_rest = Transform3D(Basis(), rest_position).looking_at(Vector3(0.0, 0.0, -aim_distance), Vector3.UP)
	top_level = true
	if _camera:
		global_transform = _camera.global_transform * _rest
	_rot = global_basis.get_rotation_quaternion()
	_base_energy = beam_energy
	apply_tier()
	Game.flashlight_changed.connect(apply_tier)
	is_on = start_on and Game.flashlight_charge > 0.0
	_level = 1.0 if is_on else 0.0
	_schedule_flicker()
	_update_light(0.0)


## Улучшенный фонарик: ярче, шире, дольше держит заряд и выглядит иначе.
func apply_tier() -> void:
	if pro == Game.flashlight_pro and (_pro_model != null) == pro:
		return
	pro = Game.flashlight_pro
	beam_energy = _base_energy * (1.5 if pro else 1.0)
	beam.spot_range = beam_range * (1.35 if pro else 1.0)
	beam.spot_angle = beam_angle + (7.0 if pro else 0.0)
	if pro and _pro_model == null:
		_pro_model = Models.make("flashlight_pro")
		_pro_model.rotation.x = -PI * 0.5
		_pro_model.scale = Vector3.ONE * 0.9
		_pro_model.position = Vector3(0, 0, 0.01)
		for n in _pro_model.find_children("*", "MeshInstance3D", true, false):
			(n as MeshInstance3D).layers = 3
			(n as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_pro_model)
	model.visible = not pro
	if _pro_model:
		_pro_model.visible = pro


func _setup_materials() -> void:
	var mesh := model.mesh as ArrayMesh
	if mesh == null:
		return
	for i in mesh.get_surface_count():
		var surface_name := mesh.surface_get_name(i)
		if surface_name not in ["led", "reflector", "lens"]:
			continue
		var base := mesh.surface_get_material(i) as StandardMaterial3D
		if base == null:
			continue
		var mat := base.duplicate() as StandardMaterial3D
		model.set_surface_override_material(i, mat)
		match surface_name:
			"led": _mat_led = mat
			"reflector": _mat_reflector = mat
			"lens": _mat_lens = mat


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("flashlight") and not event.is_echo():
		if stowed:
			# Фонарик убран: F сначала берёт его в руку.
			var g := get_tree().current_scene
			if g and g.get("hud") and g.hud.hotbar:
				g.hud.hotbar.select_slot(0)
			return
		toggle()


var _low_warned := false


func toggle() -> void:
	if stowed:
		return
	set_on(not is_on)


func set_on(value: bool, with_sound := true) -> void:
	if value == is_on:
		return
	if value and Game.flashlight_charge <= 0.0:
		# Батарея села: щёлкает, но не светит.
		Sfx.play("items/flashlight_off", {"pitch": 0.85})
		get_tree().call_group("hud", "toast", tr("TOAST_FLASHLIGHT_DEAD"))
		return
	is_on = value
	_kick = toggle_kick
	if with_sound:
		Sfx.play("items/flashlight_on" if is_on else "items/flashlight_off")
	toggled.emit(is_on)


func _schedule_flicker() -> void:
	_flicker_timer = randf_range(flicker_min_interval, flicker_max_interval)


func _process(delta: float) -> void:
	if _camera == null:
		return
	if _player == null:
		_player = get_tree().get_first_node_in_group("player")
	_t += delta

	var cam_xf := _camera.global_transform
	var bob := Vector3.ZERO
	if _player and "bob_offset" in _player:
		bob = _player.bob_offset
	var idle := Vector3(sin(_t * 1.25) * idle_sway, sin(_t * 2.1) * idle_sway * 0.6, 0.0)
	_kick = lerpf(_kick, 0.0, 1.0 - exp(-14.0 * delta))
	var local_pos := _rest.origin + Vector3(-bob.x, -bob.y * 0.6, 0.0) * hand_bob + idle + Vector3(0.0, -_kick * 0.4, _kick)

	# Инерция поворота: фонарь догоняет камеру с запаздыванием.
	var target_q := (cam_xf.basis * _rest.basis).get_rotation_quaternion()
	_rot = _rot.slerp(target_q, 1.0 - exp(-rotation_lag * delta)).normalized()
	var lag_angle := (target_q.inverse() * _rot).get_angle()
	var max_lag := deg_to_rad(max_lag_degrees)
	if lag_angle > max_lag:
		_rot = target_q.slerp(_rot, max_lag / lag_angle).normalized()
	var hand_rot := Basis.from_euler(Vector3(bob.y * 1.5 + _kick * 2.0, -bob.x * 1.2, bob.x * 2.0))
	global_transform = Transform3D(Basis(_rot) * hand_rot, cam_xf * local_pos)

	# В шкафу фонарик убираем.
	var hide_it: bool = stowed or (_player != null and _player.get("hidden") == true)
	visible = not hide_it
	if is_on and not hide_it:
		var rate := drain_pro_per_sec if pro else drain_per_sec
		if AdminState.infinite_battery:  # админ-панель: фонарик не разряжается
			rate = 0.0
		Game.set_flashlight_charge(Game.flashlight_charge - rate * delta)
		if Game.flashlight_charge < 15.0 and not _low_warned:
			_low_warned = true
			Sfx.ui("low_battery")
		elif Game.flashlight_charge >= 15.0:
			_low_warned = false
		if Game.flashlight_charge <= 0.0:
			set_on(false, false)
			Sfx.play("items/flashlight_dead")
	_update_light(delta)


func _update_light(delta: float) -> void:
	_level = move_toward(_level, 1.0 if is_on else 0.0, delta * switch_speed)
	var f := _level
	if is_on and flicker_enabled:
		f *= 1.0 - micro_flicker * (0.5 + 0.5 * sin(_t * 31.0) * sin(_t * 12.7))
		_flicker_timer -= delta
		if _flicker_timer <= 0.0:
			_flicker_left = randf_range(0.12, 0.55)
			_schedule_flicker()
			Sfx.play("items/flashlight_flicker")
		if _flicker_left > 0.0:
			_flicker_left -= delta
			_flicker_hold -= delta
			if _flicker_hold <= 0.0:
				_flicker_hold = randf_range(0.02, 0.07)
				_flicker_value = randf_range(0.03, 0.45) if randf() < 0.6 else 1.0
			f *= _flicker_value
	# Почти пустая батарея: свет тусклее и чаще мигает.
	var charge := Game.flashlight_charge
	if charge < 15.0 and is_on:
		f *= 0.55 + 0.45 * charge / 15.0
		if sin(_t * 23.0) * sin(_t * 7.3) > 0.85:
			f *= 0.2
	if Settings.calm():  # щадящий режим: без дрожания и провалов — плавное проседание
		var c := _level
		if is_on and flicker_enabled and _flicker_left > 0.0:
			c *= 0.55
		if charge < 15.0 and is_on:
			c *= (0.55 + 0.45 * charge / 15.0) * (0.8 + 0.2 * sin(_t * 1.2))
		_calm_f = Settings.calm_follow(_calm_f, c, delta, 3.0) if _level >= 0.999 or _level <= 0.001 else c
		f = _calm_f
	else:
		_calm_f = f
	beam.light_energy = beam_energy * f
	beam.visible = f > 0.001
	spill.light_energy = spill_energy * f
	spill.visible = f > 0.001
	if _mat_led:
		_mat_led.emission_energy_multiplier = led_emission * f
	if _mat_reflector:
		_mat_reflector.emission_energy_multiplier = reflector_emission * f
	if _mat_lens:
		_mat_lens.emission_energy_multiplier = lens_emission * f
