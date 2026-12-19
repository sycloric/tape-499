class_name Door
extends Node3D
## Дверь с номером. Стоит в проёме стены и открывается от игрока (в сторону -Z).
## Может быть заперта без питания (красный индикатор) и может быть «ложной»:
## за ней пустота, и после открытия включается перемотка.

signal opened(door: Door)

const WIDTH := 1.0
const HEIGHT := 2.15
const MONO := preload("res://assets/fonts/PTMono-Regular.ttf")
const OSWALD := preload("res://assets/fonts/Oswald-Variable.ttf")

static var _mats := {}

@export var number := "0"
@export var locked := false
@export var is_exit := false

var is_open := false
var fake := false
## Код на табличке полотна (в комнате выбора двери он отличается от номера).
var code := ""
## Навесной замок: открывается ключом из тумбочки или отмычкой.
var padlocked := false
## Решётка перед дверью (поднимается рычагом).
var gate: Gate
var _padlock_node: Node3D
var _leaf: Node3D
var _led_mat: StandardMaterial3D
var _label_front: Label3D
var _label_top: Label3D
# Аномалии ложной двери: красный свет из-под полотна, сбоящий номер,
# стук и шёпот с той стороны.
var _anom_t := 0.0
var _anom_glitch := 0.0
var _anom_glitch_off := 0.0
var _anom_quiet := false
var _whisper: AudioStreamPlayer3D


static func _mat(key: String) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	match key:
		"leaf":
			m.albedo_color = Color(0.62, 0.56, 0.44)
			m.roughness = 0.62
			m.albedo_texture = preload("res://assets/textures/grime.png")
			m.uv1_scale = Vector3(0.35, 0.35, 0.35)
			m.uv1_triplanar = true
		"fake_leaf":
			m.albedo_color = Color(0.40, 0.29, 0.25)
			m.roughness = 0.75
			m.albedo_texture = preload("res://assets/textures/grime.png")
			m.uv1_scale = Vector3(0.6, 0.6, 0.6)
			m.uv1_triplanar = true
		"anomaly_glow":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = Color(1.0, 0.07, 0.03)
		"exit_leaf":
			m.albedo_color = Color(0.36, 0.40, 0.36)
			m.metallic = 0.4
			m.roughness = 0.5
		"frame":
			m.albedo_color = Color(0.33, 0.26, 0.18)
			m.roughness = 0.5
		"brass":
			m.albedo_color = Color(0.78, 0.62, 0.32)
			m.metallic = 0.9
			m.roughness = 0.32
		"steel":
			m.albedo_color = Color(0.6, 0.6, 0.6)
			m.metallic = 0.85
			m.roughness = 0.3
	_mats[key] = m
	return m


func _ready() -> void:
	add_to_group("doors")
	_build()
	set_locked(locked)
	if padlocked:
		set_padlocked(true)
	if fake:
		_build_anomaly()
	set_process(fake)


## Ложная дверь видна заранее: номер на табличке зеркальный, номер над дверью
## сбоит, а с той стороны шепчут. Смолу, свет из щелей, пальцы и стук
## добавляет FakeDoorAnomaly (scripts/monsters/fake_door_anomaly.gd).
func _build_anomaly() -> void:
	# Табличка на полотне — зеркальная, цифры тёмно-красные, как процарапанные.
	if _label_front:
		_label_front.scale = Vector3(-1, 1, 1)
		_label_front.double_sided = true
		_label_front.modulate = Color(0.32, 0.03, 0.02)
	if _label_top:
		_label_top.modulate = Color(0.95, 0.35, 0.28)
	# Шёпот за дверью, слышен только вблизи.
	var st: AudioStream = load("res://assets/audio/sfx/mon_changeling_whisper.ogg")
	if st:
		st = st.duplicate()
		if st is AudioStreamOggVorbis:
			(st as AudioStreamOggVorbis).loop = true
		_whisper = AudioStreamPlayer3D.new()
		_whisper.stream = st
		_whisper.bus = &"SFX"
		_whisper.volume_db = -9.0
		_whisper.unit_size = 1.2
		_whisper.max_distance = 6.5
		_whisper.position = Vector3(0, 1.4, -0.3)
		add_child(_whisper)
		_whisper.play(randf() * 3.0)
	_anom_glitch = randf_range(0.6, 2.0)


func _process(delta: float) -> void:
	if not fake:
		return
	_anom_t += delta
	# Номер сбоит: на миг превращается в перевёрнутые и чужие цифры.
	if _label_top:
		if _anom_glitch_off > 0.0:
			_anom_glitch_off -= delta
			if _anom_glitch_off <= 0.0:
				_label_top.text = number
				_label_top.scale = Vector3.ONE
		else:
			_anom_glitch -= delta
			if _anom_glitch <= 0.0:
				_anom_glitch = randf_range(0.8, 2.4)
				_anom_glitch_off = randf_range(0.08, 0.22)
				var r := number.reverse()
				_label_top.text = r if r != number else "%03d" % randi_range(0, 999)
				_label_top.scale = Vector3(-1, 1, 1)
				_label_top.double_sided = true


## Подменыш вышел: дверь больше не стучит и не светится.
func quiet_anomaly() -> void:
	_anom_quiet = true
	if _whisper:
		_whisper.stop()


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _build() -> void:
	var fr := _mat("frame")
	var t := GeoBuilder.WALL_T
	# Наличники с обеих сторон (модель из Blender).
	for side: float in [1.0, -1.0]:
		var cas := Models.make("door_casing")
		cas.position = Vector3(0, 0, side * (t * 0.5 + 0.001))
		cas.rotation.y = 0.0 if side > 0.0 else PI
		add_child(cas)
	# Коробка в проёме.
	_box(self, Vector3(0.03, HEIGHT, t), Vector3(-WIDTH * 0.5 + 0.015, HEIGHT * 0.5, 0), fr)
	_box(self, Vector3(0.03, HEIGHT, t), Vector3(WIDTH * 0.5 - 0.015, HEIGHT * 0.5, 0), fr)
	_box(self, Vector3(WIDTH, 0.03, t), Vector3(0, HEIGHT - 0.015, 0), fr)

	# Полотно на петле: филёнки, ручки, петли и отбойник — модель из Blender.
	_leaf = Node3D.new()
	_leaf.name = "Leaf"
	_leaf.position = Vector3(-WIDTH * 0.5 + 0.03, 0, 0)
	add_child(_leaf)
	var lw := WIDTH - 0.065
	var lh := HEIGHT - 0.04
	var body := StaticBody3D.new()
	body.name = "LeafBody"
	_leaf.add_child(body)
	body.set_meta("interact_owner", self)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(lw, lh, 0.05)
	cs.shape = shape
	cs.position = Vector3(lw * 0.5, lh * 0.5 + 0.01, 0)
	body.add_child(cs)
	var model := Models.make("door")
	_leaf.add_child(model)
	var slab := Models.part(model, "Slab")
	if slab is MeshInstance3D:
		if is_exit:
			(slab as MeshInstance3D).material_override = _mat("exit_leaf")
		elif fake:
			(slab as MeshInstance3D).material_override = _mat("fake_leaf")
		else:
			(slab as MeshInstance3D).material_override = _mat("leaf")
	# Табличка с номером (с обеих сторон, но цифры видны в основном спереди).
	_box(_leaf, Vector3(0.3, 0.12, 0.008), Vector3(lw * 0.5, 1.68, 0.031), _mat("brass"), false)
	_label_front = Label3D.new()
	_label_front.text = code if code != "" else number
	_label_front.font = OSWALD
	_label_front.font_size = 64
	_label_front.pixel_size = 0.0011
	_label_front.modulate = Color(0.12, 0.09, 0.05)
	_label_front.outline_size = 0
	_label_front.position = Vector3(lw * 0.5, 1.68, 0.0365)
	_label_front.shaded = true
	_label_front.double_sided = false
	_leaf.add_child(_label_front)

	# Номер крупно над дверью — видно издалека.
	var top := Label3D.new()
	_label_top = top
	top.text = tr("LBL_EXIT") if is_exit else number
	top.font = OSWALD
	top.font_size = 150
	top.pixel_size = 0.0019
	top.outline_size = 0
	top.position = Vector3(0, HEIGHT + 0.36, t * 0.5 + 0.035)
	top.shaded = not is_exit
	if is_exit:
		top.modulate = Color(0.35, 1.0, 0.5)
		top.fixed_size = false
	else:
		# Тёмная табличка со светлым трафаретным номером.
		_box(self, Vector3(0.46, 0.34, 0.02), Vector3(0, HEIGHT + 0.36, t * 0.5 + 0.012), _mat("steel"), false)
		top.modulate = Color(0.93, 0.86, 0.68)
	add_child(top)
	if is_exit:
		var sign_light := OmniLight3D.new()
		sign_light.light_color = Color(0.3, 1.0, 0.45)
		sign_light.light_energy = 0.8
		sign_light.omni_range = 3.0
		sign_light.position = Vector3(0, HEIGHT + 0.3, 0.4)
		add_child(sign_light)

	# Индикатор замка рядом с дверью.
	_led_mat = StandardMaterial3D.new()
	_led_mat.emission_enabled = true
	_led_mat.albedo_color = Color(0.1, 0.1, 0.1)
	_box(self, Vector3(0.09, 0.14, 0.03), Vector3(WIDTH * 0.5 + 0.2, 1.25, t * 0.5 + 0.015), _mat("steel"), false)
	_box(self, Vector3(0.035, 0.035, 0.015), Vector3(WIDTH * 0.5 + 0.2, 1.28, t * 0.5 + 0.035), _led_mat, false)


func set_padlocked(v: bool) -> void:
	padlocked = v
	if v and _padlock_node == null and _leaf:
		_padlock_node = Models.make("padlock")
		_padlock_node.position = Vector3(WIDTH - 0.065 - 0.13, 0.95, 0.075)
		_leaf.add_child(_padlock_node)
	if _padlock_node:
		_padlock_node.visible = v


func _drop_padlock() -> void:
	padlocked = false
	if _padlock_node == null:
		return
	var p := _padlock_node
	var tw := create_tween()
	tw.tween_property(p, "position", p.position + Vector3(0.03, -0.9, 0.18), 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(p, "rotation:z", 1.2, 0.45)
	tw.tween_callback(p.hide)


func set_locked(v: bool) -> void:
	locked = v
	if _led_mat == null:
		return
	var c := Color(1.0, 0.12, 0.08) if locked else Color(0.2, 1.0, 0.35)
	_led_mat.emission = c
	_led_mat.emission_energy_multiplier = 3.0


func set_number(n: String) -> void:
	number = n
	if _label_top and not is_exit:
		_label_top.text = n
	if code == "" and _label_front:
		_label_front.text = n


## Код на табличке полотна (для загадки с выбором двери).
func set_code(c: String) -> void:
	code = c
	if _label_front:
		_label_front.text = c


# ---------------------------------------------------- взаимодействие

func can_interact() -> bool:
	return not is_open


func get_prompt() -> String:
	if gate and not gate.is_raised:
		return tr("ACT_GATE_DOWN")
	if padlocked:
		if Game.has_item("key"):
			return tr("ACT_UNLOCK_KEY")
		return tr("ACT_UNLOCK_PICK") if Game.has_item("lockpick") else tr("ACT_LOCKED_KEY")
	if locked:
		return tr(get_meta("lock_prompt", "ACT_LOCKED_POWER"))
	if is_exit:
		return tr("ACT_GO_ON")
	return tr("ACT_OPEN_DOOR_FMT") % number


func _shake() -> void:
	Audio.play_3d("el_door_locked", global_position + Vector3(0, 1, 0), self, -2.0, randf_range(0.95, 1.05))
	var tw := create_tween()
	tw.tween_property(_leaf, "rotation:y", 0.025, 0.05)
	tw.tween_property(_leaf, "rotation:y", 0.0, 0.12)


func interact(_player: Node) -> void:
	if is_open:
		return
	if gate and not gate.is_raised:
		_shake()
		get_tree().call_group("hud", "toast", tr("TOAST_FIND_LEVER"))
		return
	if padlocked:
		if Game.has_item("key"):
			Game.spend("key")
			Audio.play_3d("el_key_unlock", global_position + Vector3(0, 1, 0.2), self, 0.0)
			_drop_padlock()
		elif Game.has_item("lockpick"):
			var game := get_tree().get_first_node_in_group("game")
			if game:
				game.start_lockpick(func(ok: bool):
					if ok:
						Audio.play_3d("el_padlock_open", global_position + Vector3(0, 1, 0.2), self, 0.0)
						_drop_padlock())
		else:
			_shake()
			get_tree().call_group("hud", "toast", tr("TOAST_NEED_KEY"))
		return
	if locked:
		Audio.play_3d("el_door_locked", global_position + Vector3(0, 1, 0), self, -2.0, randf_range(0.95, 1.05))
		var tw := create_tween()
		tw.tween_property(_leaf, "rotation:y", 0.025, 0.05)
		tw.tween_property(_leaf, "rotation:y", 0.0, 0.12)
		return
	open()


func open() -> void:
	if is_open:
		return
	is_open = true
	Audio.play_3d("el_door_open", global_position + Vector3(0, 1.2, 0), self, 0.0, randf_range(0.94, 1.04))
	var tw := create_tween()
	tw.tween_property(_leaf, "rotation:y", deg_to_rad(12.0), 0.25).set_trans(Tween.TRANS_SINE)
	tw.tween_property(_leaf, "rotation:y", deg_to_rad(98.0), 1.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	opened.emit(self)


func close(silent := false) -> void:
	if not is_open:
		return
	is_open = false
	if not silent:
		Audio.play_3d("el_door_close", global_position + Vector3(0, 1, 0), self, 0.0, randf_range(0.95, 1.05))
	var tw := create_tween()
	tw.tween_property(_leaf, "rotation:y", 0.0, 0.3 if silent else 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
