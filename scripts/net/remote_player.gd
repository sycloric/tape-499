class_name RemotePlayer
extends Node3D
## Напарник по сети: модель человека из Blender (assets/models/teammate.glb)
## со скелетом и анимациями — стоит, идёт, бежит, приседает, залезает в шкаф
## и вылезает, падает замертво. Четыре слота отличаются головным убором,
## цветом куртки и цветом светоотражающих полос. Ник над головой, шаги.
## Позиция приходит 20 раз в секунду, между пакетами плавно догоняем.

const MODEL := preload("res://assets/models/teammate.glb")

const STEP_WALK := 0.52
const STEP_RUN := 0.34
const STEP_CROUCH := 0.7

## Скорость, на которую рассчитаны циклы анимаций (м/с). Скорость
## проигрывания подстраивается под настоящую, чтобы ноги не скользили.
const ANIM_WALK_SPEED := 1.7
const ANIM_RUN_SPEED := 3.8
const ANIM_CROUCH_SPEED := 1.0
const BLEND := 0.18
const LOOPED := ["idle", "walk", "run", "crouch_idle", "crouch_walk"]
## Куртки по слотам: олива, тёмно-синяя, ржавая, серая.
const JACKETS := [Color(0.24, 0.27, 0.2), Color(0.16, 0.2, 0.3), Color(0.36, 0.2, 0.13), Color(0.27, 0.27, 0.27)]

var peer_id := 0
var nick := ""
var color := Color(1.0, 0.71, 0.28)
## Слот игрока 0..3: задаёт головной убор и цвет куртки.
var slot := 0
## Последнее состояние (см. NetSession.pack_state()).
var alive := true
var hidden_in_wardrobe := false
var room := -1
var hp := 100
var yaw := 0.0
var pitch := 0.0
var crouch := false
var sprint := false
var light_on := false
## За этим напарником сейчас смотрит мёртвый игрок: тело прячем, свет фонарика
## остаётся и идёт от глаз.
var first_person := false

var _target := Vector3.ZERO
var _have := false
var _speed := 0.0
var _t := 0.0
var _step := 0.0

var _model: Node3D
var _skel: Skeleton3D
var _anim: AnimationPlayer
var _aim: TeammateAim
var _tip: BoneAttachment3D
var _spot: SpotLight3D
var _lens_mat: StandardMaterial3D
var _accent_mat: StandardMaterial3D
var _jacket_mat: StandardMaterial3D
var _label: Label3D
var _cur := ""
var _was_alive := true
var _was_hidden := false
## Сколько ещё показывать модель после команды «спрятался» (идёт анимация входа).
var _hide_delay := 0.0


func _ready() -> void:
	_build()
	visible = false


func _build() -> void:
	_model = MODEL.instantiate()
	# В Blender персонаж смотрит в -Y, после экспорта это +Z; в Godot вперёд — -Z.
	_model.rotation.y = PI
	add_child(_model)
	_skel = _model.find_children("*", "Skeleton3D", true, false)[0]
	_anim = _model.find_children("*", "AnimationPlayer", true, false)[0]
	for n in LOOPED:
		if _anim.has_animation(n):
			_anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	_aim = TeammateAim.new()
	_skel.add_child(_aim)
	# Свои копии материалов, чтобы красить одного напарника, не трогая других.
	for mi: MeshInstance3D in _skel.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if m == null:
				continue
			match m.resource_name:
				"Accent":
					if _accent_mat == null:
						_accent_mat = m.duplicate()
					mi.set_surface_override_material(i, _accent_mat)
				"Jacket":
					if _jacket_mat == null:
						_jacket_mat = m.duplicate()
					mi.set_surface_override_material(i, _jacket_mat)
				"Lens":
					if _lens_mat == null:
						_lens_mat = m.duplicate()
						_lens_mat.emission_enabled = true
					mi.set_surface_override_material(i, _lens_mat)
	# Фонарик: свет выходит из линзы, а смотрит туда, куда смотрит игрок.
	_tip = BoneAttachment3D.new()
	_tip.bone_name = "torch_tip"
	_skel.add_child(_tip)
	_spot = SpotLight3D.new()
	_spot.light_color = Color(1.0, 0.93, 0.8)
	_spot.light_energy = 2.6
	_spot.spot_range = 16.0
	_spot.spot_angle = 24.0
	_spot.spot_attenuation = 1.4
	_spot.shadow_enabled = false
	_spot.light_specular = 0.2
	add_child(_spot)
	# Ник над головой.
	_label = Label3D.new()
	_label.text = nick
	_label.font = load("res://assets/fonts/Oswald-Variable.ttf")
	_label.font_size = 56
	_label.pixel_size = 0.0035
	_label.outline_size = 10
	_label.outline_modulate = Color(0, 0, 0, 0.85)
	_label.modulate = color
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.position = Vector3(0, 2.02, 0)
	_label.no_depth_test = false
	_label.fixed_size = false
	add_child(_label)
	_apply_look()
	_play("idle", 0.0)


func set_teammate(id: int, n: String, c: Color, slot_index := -1) -> void:
	peer_id = id
	nick = n
	color = c
	slot = slot_index if slot_index >= 0 else maxi(0, Net.PLAYER_COLORS.find(c))
	if _label:
		_label.text = n
		_label.modulate = c
	_apply_look()


## Слот -> головной убор, цвет куртки, цвет полос.
func _apply_look() -> void:
	if _skel == null:
		return
	var v := slot % 4
	for i in 4:
		var n := _skel.find_child("Var%d" % i, true, false)
		if n:
			n.visible = i == v
	if _accent_mat:
		_accent_mat.albedo_color = color
		_accent_mat.emission_enabled = true
		_accent_mat.emission = color
		_accent_mat.emission_energy_multiplier = 0.7
	if _jacket_mat:
		_jacket_mat.albedo_color = JACKETS[v]


## Состояние из сети: [x, y, z, yaw, pitch, флаги, комната, здоровье].
func apply_state(st: Array) -> void:
	if st.size() < 8:
		return
	var p := Vector3(st[0], st[1], st[2])
	yaw = st[3]
	pitch = st[4]
	var f := int(st[5])
	crouch = f & 1 != 0
	light_on = f & 2 != 0
	hidden_in_wardrobe = f & 4 != 0
	alive = f & 8 != 0
	sprint = f & 16 != 0
	room = int(st[6])
	hp = int(st[7])
	if not _have or p.distance_to(_target) > 6.0 or global_position.distance_to(p) > 6.0:
		global_position = p
	_target = p
	_have = true


## Где сейчас стоит напарник (сглаженная позиция).
func feet() -> Vector3:
	return global_position


func _play(n: String, blend := BLEND, speed := 1.0) -> void:
	if _anim == null or not _anim.has_animation(n):
		return
	_anim.speed_scale = speed
	if _cur != n:
		_cur = n
		_anim.play(n, blend)


func _process(delta: float) -> void:
	if not _have:
		return
	_t += delta
	var before := global_position
	global_position = global_position.lerp(_target, 1.0 - exp(-14.0 * delta))
	rotation.y = lerp_angle(rotation.y, yaw, 1.0 - exp(-16.0 * delta))
	var moved := Vector2(global_position.x - before.x, global_position.z - before.z).length()
	_speed = lerpf(_speed, moved / maxf(delta, 0.001), 1.0 - exp(-10.0 * delta))

	# --- смерть, шкаф, обычное движение
	if not alive:
		if _was_alive:
			_play("death", 0.08)
		_was_alive = false
		_was_hidden = hidden_in_wardrobe
		visible = not hidden_in_wardrobe
	else:
		if not _was_alive:
			_cur = ""      # воскрес — сразу встаём
		_was_alive = true
		if hidden_in_wardrobe and not _was_hidden:
			_play("wardrobe_enter", 0.1)
			_hide_delay = 0.75
		elif not hidden_in_wardrobe and _was_hidden:
			_play("wardrobe_exit", 0.0)
		_was_hidden = hidden_in_wardrobe
		if hidden_in_wardrobe:
			_hide_delay -= delta
			visible = _hide_delay > 0.0
		else:
			visible = true
			var busy := _cur == "wardrobe_exit" and _anim.is_playing() and _anim.current_animation_position < 0.7
			if not busy:
				_locomotion()
	_model.visible = not first_person
	_label.visible = not first_person and visible and alive

	# --- голова и рука с фонариком смотрят по pitch
	_aim.pitch = clampf(pitch, -1.2, 1.2) if alive and not hidden_in_wardrobe else 0.0

	# --- фонарик
	_spot.visible = light_on and (visible or first_person) and alive
	if first_person:
		_spot.global_position = global_position + Vector3(0, 1.55, 0)
	else:
		_spot.global_position = _tip.global_position
	_spot.global_rotation = Vector3(pitch, yaw, 0)
	if _lens_mat:
		_lens_mat.emission = Color(1.0, 0.92, 0.75)
		_lens_mat.emission_energy_multiplier = 3.0 if light_on else 0.0

	# --- шаги
	if visible and alive and not hidden_in_wardrobe and _speed > 0.6:
		_step -= delta
		if _step <= 0.0:
			_step = STEP_RUN if sprint else (STEP_CROUCH if crouch else STEP_WALK)
			_footstep()
	else:
		_step = 0.12


func _locomotion() -> void:
	var s := _speed
	if crouch:
		if s > 0.25:
			_play("crouch_walk", BLEND, clampf(s / ANIM_CROUCH_SPEED, 0.5, 2.0))
		else:
			_play("crouch_idle")
	elif s > 3.0 or (sprint and s > 1.5):
		_play("run", BLEND, clampf(s / ANIM_RUN_SPEED, 0.7, 1.8))
	elif s > 0.3:
		_play("walk", BLEND, clampf(s / ANIM_WALK_SPEED, 0.5, 1.9))
	else:
		_play("idle")
	if _cur in ["idle", "crouch_idle"]:
		_anim.speed_scale = 1.0


func _footstep() -> void:
	var action := "run" if sprint else ("crouch" if crouch else "walk")
	var surface := Sfx.surface_at(global_position)
	var ev := "footsteps/%s_%s" % [surface, action]
	if not Sfx.has(ev):
		ev = "footsteps/carpet_%s" % action
	if Sfx.has(ev):
		Sfx.play_at(ev, global_position + Vector3(0, 0.1, 0), get_parent(), {"vol": -3.0})
