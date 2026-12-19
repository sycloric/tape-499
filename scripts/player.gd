class_name Player
extends CharacterBody3D
## Контроллер от первого лица: ходьба, бег с выносливостью, приседание,
## покачивание головы, шаги и FOV при беге. Все настройки — в инспекторе.

signal stamina_changed(current: float, maximum: float, exhausted: bool)
signal exhausted_changed(is_exhausted: bool)
signal footstep(sprinting: bool)

@export_group("Движение")
@export var walk_speed: float = 2.4
@export var sprint_speed: float = 5.0
@export var crouch_speed: float = 1.2
## Скорость, когда игрок выдохся (множитель к ходьбе).
@export_range(0.3, 1.0) var exhausted_speed_mult: float = 0.8
@export var ground_accel: float = 11.0
@export var ground_decel: float = 13.0
@export var air_accel: float = 2.0
@export var jump_enabled: bool = false
@export var jump_velocity: float = 4.2

@export_group("Мышь")
@export_range(0.0005, 0.01, 0.0001) var mouse_sensitivity: float = 0.0022
@export var invert_y: bool = false
@export_range(45.0, 89.0) var max_pitch_degrees: float = 85.0

@export_group("Выносливость")
@export var max_stamina: float = 100.0
@export var sprint_drain_per_sec: float = 22.0
@export var regen_per_sec: float = 16.0
## Пауза перед началом восстановления после бега, сек.
@export var regen_delay: float = 1.2
## После полного истощения бег снова доступен с этой доли полоски.
@export_range(0.0, 1.0) var exhausted_recover_ratio: float = 0.35
## Минимальная доля, чтобы начать новый рывок.
@export_range(0.0, 1.0) var min_ratio_to_start_sprint: float = 0.1

@export_group("Приседание")
@export var stand_height: float = 1.75
@export var crouch_height: float = 1.05
@export var eye_from_top: float = 0.13
@export var crouch_lerp_speed: float = 9.0

@export_group("Покачивание и FOV")
@export var head_bob_enabled: bool = true
## Длина шага в метрах при ходьбе и беге.
@export var walk_stride: float = 0.8
@export var sprint_stride: float = 1.15
@export var bob_vertical: float = 0.035
@export var bob_horizontal: float = 0.025
@export var base_fov: float = 72.0
@export var sprint_fov_add: float = 7.0
@export var fov_lerp_speed: float = 6.0
@export var strafe_tilt_degrees: float = 1.2
@export var land_dip: float = 0.07

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var collision: CollisionShape3D = $CollisionShape3D
@onready var ceiling_check: ShapeCast3D = $CeilingCheck
@onready var footstep_player: AudioStreamPlayer3D = $Footsteps

var stamina: float = 100.0
var is_exhausted := false
var is_sprinting := false
var is_crouching := false
## Смещение головы от покачивания — его читает фонарик для инерции руки.
var bob_offset := Vector3.ZERO
var bob_weight := 0.0

var _pitch := 0.0
var _regen_timer := 0.0
var _height := 1.75
var _eye_y := 1.62
var _bob_phase := 0.0
var _step_index := 0
var _was_on_floor := true
var _fall_speed := 0.0
var _land_offset := 0.0
var _tilt := 0.0
var _input_dir := Vector2.ZERO
## Нельзя двигаться и крутить камерой (миниигра, смерть).
var input_locked := false
## Игрок прячется в шкафу: стоит на месте, смотрит сквозь жалюзи.
var hidden := false
var _hide_yaw := 0.0
## Ускорение от витаминов (секунды) и его множитель.
var boost_time := 0.0
var boost_mult := 1.35
var _footstep_streams: Array[AudioStream] = []
var _run_stream: AudioStream
var _breath_player: AudioStreamPlayer


func _ready() -> void:
	add_to_group("player")
	stamina = max_stamina
	_height = stand_height
	_apply_height(_height)
	camera.fov = base_fov
	# Шаги и дыхание сделаны в ElevenLabs (см. CREDITS.md).
	_footstep_streams.append(load("res://assets/audio/sfx/el_step_carpet_1.ogg"))
	_footstep_streams.append(load("res://assets/audio/sfx/el_step_carpet_2.ogg"))
	_run_stream = load("res://assets/audio/sfx/el_step_run.ogg")
	_breath_player = AudioStreamPlayer.new()
	_breath_player.stream = load("res://assets/audio/sfx/el_breath_exhausted.ogg")
	_breath_player.bus = &"SFX"
	_breath_player.volume_db = -6.0
	add_child(_breath_player)
	exhausted_changed.connect(func(on: bool):
		if on and not _breath_player.playing:
			_breath_player.pitch_scale = randf_range(0.95, 1.05)
			_breath_player.play())
	stamina_changed.emit.call_deferred(stamina, max_stamina, is_exhausted)
	footstep_player.bus = &"SFX"
	apply_settings()
	Settings.changed.connect(apply_settings)


## Чувствительность, инверсия, угол обзора и покачивание из настроек.
func apply_settings() -> void:
	mouse_sensitivity = 0.0022 * float(Settings.get_value("sensitivity"))
	invert_y = bool(Settings.get_value("invert_y"))
	base_fov = float(Settings.get_value("fov"))
	head_bob_enabled = bool(Settings.get_value("head_bob"))


func _input(event: InputEvent) -> void:
	# Взгляд мышью читаем в _input, а не в _unhandled_input: так никакой
	# элемент интерфейса под захваченным курсором не может "съесть" движение.
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED \
			and not get_tree().paused and not input_locked:
		var motion := (event as InputEventMouseMotion).screen_relative
		rotate_y(-motion.x * mouse_sensitivity)
		if hidden:
			# Из шкафа можно только чуть оглядеться.
			var d := wrapf(rotation.y - _hide_yaw, -PI, PI)
			rotation.y = _hide_yaw + clampf(d, -0.6, 0.6)
		var dy := motion.y * mouse_sensitivity * (-1.0 if invert_y else 1.0)
		var limit := deg_to_rad(max_pitch_degrees)
		_pitch = clampf(_pitch - dy, -limit, limit)
		head.rotation.x = _pitch


func _unhandled_input(event: InputEvent) -> void:
	if input_locked or hidden or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event.is_action_pressed("jump") and jump_enabled and is_on_floor() and not is_crouching:
		velocity.y = jump_velocity


## Спрятаться в шкафу: тело внутри, коллизия выключена.
func enter_hide(xf: Transform3D) -> void:
	hidden = true
	is_crouching = false
	_height = stand_height
	_apply_height(_height)
	bob_weight = 0.0
	_land_offset = 0.0
	_tilt = 0.0
	head.position = Vector3.UP * _eye_y
	velocity = Vector3.ZERO
	collision.disabled = true
	is_sprinting = false
	var yaw := xf.basis.get_euler().y
	global_position = Vector3(xf.origin.x, xf.origin.y - (stand_height - eye_from_top), xf.origin.z)
	set_look(yaw, 0.0)
	_hide_yaw = yaw


func exit_hide(pos: Vector3) -> void:
	hidden = false
	collision.disabled = false
	global_position = pos
	velocity = Vector3.ZERO


## Слегка тянет взгляд к точке (так действует Ярость).
func pull_view(target: Vector3, strength: float, delta: float) -> void:
	if hidden or input_locked:
		return
	var to := target - camera.global_position
	var want_yaw := atan2(-to.x, -to.z)
	var d := wrapf(want_yaw - rotation.y, -PI, PI)
	rotation.y += d * clampf(strength * delta, 0.0, 1.0)
	var flat := Vector2(to.x, to.z).length()
	var want_pitch := atan2(to.y, flat)
	_pitch = lerpf(_pitch, want_pitch, clampf(strength * 0.5 * delta, 0.0, 1.0))
	head.rotation.x = _pitch


func set_look(yaw: float, pitch: float) -> void:
	rotation.y = yaw
	_pitch = pitch
	head.rotation.x = pitch


func _physics_process(delta: float) -> void:
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not input_locked and not hidden
	_input_dir = Input.get_vector("move_left", "move_right", "move_forward", "move_back") if captured else Vector2.ZERO
	if hidden:
		velocity = Vector3.ZERO
		_update_head(delta)
		return
	if boost_time > 0.0:
		boost_time -= delta

	_update_crouch(delta, captured)

	var moving := _input_dir.length() > 0.1
	var wants_sprint := captured and Input.is_action_pressed("sprint") and moving \
			and _input_dir.y < 0.3 and not is_crouching and is_on_floor()
	var can_start := stamina > max_stamina * min_ratio_to_start_sprint
	is_sprinting = wants_sprint and not is_exhausted and (is_sprinting or can_start)

	_update_stamina(delta, moving)

	if not is_on_floor():
		velocity += get_gravity() * delta
		_fall_speed = -velocity.y

	var speed := walk_speed
	if is_crouching:
		speed = crouch_speed
	elif is_sprinting:
		speed = sprint_speed
	elif is_exhausted:
		speed = walk_speed * exhausted_speed_mult
	if boost_time > 0.0:
		speed *= boost_mult
	speed *= AdminState.speed_mult  # админ-панель: множитель скорости

	var dir := (transform.basis * Vector3(_input_dir.x, 0.0, _input_dir.y))
	dir.y = 0.0
	dir = dir.normalized() * minf(_input_dir.length(), 1.0)
	var target := dir * speed
	var rate := ground_accel if dir.length() > 0.01 else ground_decel
	if not is_on_floor():
		rate = air_accel
	var horizontal := Vector3(velocity.x, 0.0, velocity.z).lerp(target, 1.0 - exp(-rate * delta))
	velocity.x = horizontal.x
	velocity.z = horizontal.z

	move_and_slide()
	_update_head(delta)


func _update_crouch(delta: float, captured: bool) -> void:
	if captured and Input.is_action_pressed("crouch"):
		is_crouching = true
	elif is_crouching and not _ceiling_blocked():
		is_crouching = false
	var target_h := crouch_height if is_crouching else stand_height
	if not is_equal_approx(_height, target_h):
		_height = lerpf(_height, target_h, 1.0 - exp(-crouch_lerp_speed * delta))
		if absf(_height - target_h) < 0.002:
			_height = target_h
		_apply_height(_height)


func _apply_height(h: float) -> void:
	var capsule := collision.shape as CapsuleShape3D
	if capsule:
		capsule.height = h
	collision.position.y = h * 0.5
	_eye_y = h - eye_from_top


func _ceiling_blocked() -> bool:
	ceiling_check.force_shapecast_update()
	return ceiling_check.is_colliding()


## Витамины: полная выносливость и ускорение на время.
func apply_boost(seconds: float) -> void:
	boost_time = seconds
	stamina = max_stamina
	is_exhausted = false
	stamina_changed.emit(stamina, max_stamina, is_exhausted)


func _update_stamina(delta: float, moving: bool) -> void:
	var before := stamina
	var was_exhausted := is_exhausted
	var hspeed := Vector2(velocity.x, velocity.z).length()
	if AdminState.infinite_stamina:  # админ-панель: бесконечная выносливость
		stamina = max_stamina
	elif is_sprinting and hspeed > walk_speed * 0.6:
		stamina = maxf(stamina - sprint_drain_per_sec * delta * (0.4 if boost_time > 0.0 else 1.0), 0.0)
		_regen_timer = regen_delay
		if stamina <= 0.0:
			is_exhausted = true
			is_sprinting = false
	elif _regen_timer > 0.0:
		_regen_timer -= delta
	else:
		var rate := regen_per_sec * (0.6 if moving else 1.0)
		stamina = minf(stamina + rate * delta, max_stamina)
	if is_exhausted and stamina >= max_stamina * exhausted_recover_ratio:
		is_exhausted = false
	if stamina != before or was_exhausted != is_exhausted:
		stamina_changed.emit(stamina, max_stamina, is_exhausted)
	if was_exhausted != is_exhausted:
		exhausted_changed.emit(is_exhausted)


func _update_head(delta: float) -> void:
	var hspeed := Vector2(velocity.x, velocity.z).length()
	var on_floor := is_on_floor()

	if on_floor and not _was_on_floor:
		_land_offset = -land_dip * clampf(_fall_speed / 6.0, 0.3, 1.5)
		_play_footstep(_fall_speed > 2.5)
	_was_on_floor = on_floor
	_land_offset = lerpf(_land_offset, 0.0, 1.0 - exp(-8.0 * delta))

	var target_weight := 0.0
	if head_bob_enabled and on_floor:
		target_weight = clampf(hspeed / walk_speed, 0.0, 1.6)
	bob_weight = lerpf(bob_weight, target_weight, 1.0 - exp(-10.0 * delta))

	if on_floor and hspeed > 0.1:
		var t := clampf((hspeed - walk_speed) / maxf(sprint_speed - walk_speed, 0.01), 0.0, 1.0)
		var stride := lerpf(walk_stride, sprint_stride, t)
		_bob_phase += hspeed * delta / stride
		var idx := int(floor(_bob_phase + 0.25))
		if idx != _step_index:
			_step_index = idx
			_play_footstep()

	bob_offset = Vector3(
		sin(_bob_phase * PI) * bob_horizontal,
		sin(_bob_phase * TAU) * bob_vertical,
		0.0) * bob_weight
	head.position = Vector3(0.0, _eye_y + _land_offset, 0.0) + bob_offset

	_tilt = lerpf(_tilt, -_input_dir.x * deg_to_rad(strafe_tilt_degrees), 1.0 - exp(-6.0 * delta))
	camera.rotation.z = _tilt - sin(_bob_phase * PI) * 0.004 * bob_weight

	var target_fov := base_fov
	if is_sprinting and hspeed > walk_speed:
		target_fov += sprint_fov_add
	camera.fov = lerpf(camera.fov, target_fov, 1.0 - exp(-fov_lerp_speed * delta))


## Покрытие пола: "carpet" (ковёр) или "concrete" (бетон, плитка).
func set_surface(kind: String) -> void:
	_footstep_streams.clear()
	if kind == "concrete":
		for i in 5:
			_footstep_streams.append(load("res://assets/audio/sfx/footstep_concrete_%03d.ogg" % i))
	else:
		_footstep_streams.append(load("res://assets/audio/sfx/el_step_carpet_1.ogg"))
		_footstep_streams.append(load("res://assets/audio/sfx/el_step_carpet_2.ogg"))


## Шаг по покрытию под ногами (ковёр, плитка, бетон, металл, вода, дерево).
## Звуки и выбор покрытия — в автозагрузке Sfx (scripts/audio/sfx.gd).
func _play_footstep(landing := false) -> void:
	if hidden:
		return
	var action := "walk"
	if landing:
		action = "land"
	elif is_sprinting:
		action = "run"
	elif is_crouching:
		action = "crouch"
	Sfx.footstep(action, global_position)
	footstep.emit(is_sprinting)
