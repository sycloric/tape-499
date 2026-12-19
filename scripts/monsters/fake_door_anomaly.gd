class_name FakeDoorAnomaly
extends Node3D
## Признаки фальшивой двери — всегда одни и те же, чтобы их легко было
## запомнить и не перепутать с настоящей:
##  • из-под двери растекается чёрная лужа, по низу капает;
##  • по щелям вокруг полотна сочится фиолетовый свет и «дышит»;
##  • из-под двери время от времени высовываются пальцы;
##  • дверь иногда вздрагивает, как будто в неё толкнули изнутри.
## Открыть её можно — за ней ПОДМЕНЫШ (бьёт на половину здоровья).

const VOID_COL := Color(0.55, 0.3, 1.0)
const FINGERS := preload("res://assets/monsters/fakedoor/fingers.png")

const OOZE_TEX := preload("res://assets/monsters/fakedoor/door_ooze.png")

var door: Door
var _strips: Array[MeshInstance3D] = []
var _strip_mat: StandardMaterial3D
var _light: OmniLight3D
var _fingers: MeshInstance3D
var _t := randf() * 10.0
var _finger_t := randf_range(2.0, 5.0)
var _knock_t := randf_range(4.0, 9.0)
var _struck := false


static func attach(d: Door) -> FakeDoorAnomaly:
	if d.has_meta("anomaly"):
		return d.get_meta("anomaly")
	var a := FakeDoorAnomaly.new()
	a.door = d
	d.add_child(a)
	d.set_meta("anomaly", a)
	return a


func _ready() -> void:
	var t := GeoBuilder.WALL_T
	var front := t * 0.5 + 0.03      # сторона игрока: +Z
	# --- светящиеся щели вокруг полотна
	_strip_mat = StandardMaterial3D.new()
	_strip_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_strip_mat.albedo_color = VOID_COL
	_strip_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_strip_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	for spec in [[Vector3(-Door.WIDTH * 0.5 + 0.035, Door.HEIGHT * 0.5, front), Vector2(0.045, Door.HEIGHT - 0.05)],
			[Vector3(Door.WIDTH * 0.5 - 0.035, Door.HEIGHT * 0.5, front), Vector2(0.045, Door.HEIGHT - 0.05)],
			[Vector3(0, Door.HEIGHT - 0.03, front), Vector2(Door.WIDTH - 0.07, 0.045)],
			[Vector3(0, 0.012, front), Vector2(Door.WIDTH - 0.07, 0.06)]]:
		var m := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = spec[1]
		m.mesh = q
		m.material_override = _strip_mat
		m.position = spec[0]
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)
		_strips.append(m)
	# --- смола и царапины прямо на полотне (крутится вместе с дверью)
	var leaf: Node3D = door.get("_leaf")
	if leaf:
		var lw := Door.WIDTH - 0.06
		var om := StandardMaterial3D.new()
		om.albedo_texture = OOZE_TEX
		om.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		om.roughness = 0.15
		om.metallic_specular = 0.9
		om.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		var oq := QuadMesh.new()
		oq.size = Vector2(lw, Door.HEIGHT - 0.04)
		var ooze := MeshInstance3D.new()
		ooze.name = "Ooze"
		ooze.mesh = oq
		ooze.material_override = om
		ooze.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ooze.position = Vector3(lw * 0.5, Door.HEIGHT * 0.5 - 0.01, 0.0365)
		leaf.add_child(ooze)
	_light = OmniLight3D.new()
	_light.light_color = VOID_COL
	_light.light_energy = 1.4
	_light.omni_range = 3.2
	_light.shadow_enabled = false
	_light.position = Vector3(0, 0.25, front + 0.3)
	add_child(_light)
	# --- чёрная лужа на полу перед дверью
	var puddle := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(1.5, 1.1)
	puddle.mesh = pm
	var pmat := StandardMaterial3D.new()
	pmat.albedo_texture = _puddle_texture()
	pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pmat.albedo_color = Color(0.02, 0.0, 0.03)
	pmat.roughness = 0.05
	pmat.metallic_specular = 1.0
	pmat.emission_enabled = true
	pmat.emission = VOID_COL * 0.12
	puddle.material_override = pmat
	puddle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	puddle.position = Vector3(0, 0.006, front + 0.45)
	add_child(puddle)
	# --- капли по низу двери
	var drips := GPUParticles3D.new()
	var dp := ParticleProcessMaterial.new()
	dp.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	dp.emission_box_extents = Vector3(Door.WIDTH * 0.4, 0.02, 0.01)
	dp.gravity = Vector3(0, -3.0, 0)
	dp.initial_velocity_min = 0.0
	dp.initial_velocity_max = 0.1
	dp.color = Color(0.04, 0.0, 0.06)
	dp.scale_min = 0.6
	dp.scale_max = 1.2
	drips.process_material = dp
	var dq := SphereMesh.new()
	dq.radius = 0.012
	dq.height = 0.03
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.03, 0.0, 0.05)
	dm.roughness = 0.05
	dm.vertex_color_use_as_albedo = true
	dq.material = dm
	drips.draw_pass_1 = dq
	drips.amount = 10
	drips.lifetime = 0.6
	drips.position = Vector3(0, 0.35, front)
	add_child(drips)
	# --- пальцы из-под двери (видны только кончики)
	_fingers = MeshInstance3D.new()
	var fq := QuadMesh.new()
	fq.size = Vector2(0.55, 0.55)
	_fingers.mesh = fq
	var fm := StandardMaterial3D.new()
	fm.albedo_texture = FINGERS
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	fm.alpha_scissor_threshold = 0.3
	fm.cull_mode = BaseMaterial3D.CULL_DISABLED
	_fingers.material_override = fm
	# Лежат на полу, кончиками к игроку: прячутся под дверь (z назад).
	_fingers.rotation = Vector3(PI * 0.5, 0, 0)
	_fingers.position = Vector3(0.05, 0.004, front - 0.32)
	_fingers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_fingers)
	door.opened.connect(_on_opened)


func _process(delta: float) -> void:
	if door == null or not is_instance_valid(door):
		return
	_t += delta
	var spike := 0.0 if Settings.calm() else (0.4 if fmod(_t, 4.7) < 0.08 else 0.0)  # щадящий режим
	var breath := 0.55 + 0.45 * sin(_t * 1.7) + spike
	_strip_mat.albedo_color.a = clampf(breath, 0.0, 1.0) if not door.is_open else 0.0
	_light.light_energy = 0.8 + 1.0 * breath
	var player := _player()
	var near := player != null and player.global_position.distance_to(global_position) < 7.0
	# Пальцы высовываются и прячутся, когда игрок близко.
	_finger_t -= delta
	if _finger_t <= 0.0 and near and not door.is_open:
		_finger_t = randf_range(3.0, 6.0)
		var front := GeoBuilder.WALL_T * 0.5 + 0.03
		var tw := create_tween()
		tw.tween_property(_fingers, "position:z", front - 0.05, 0.5).set_trans(Tween.TRANS_SINE)
		tw.tween_interval(randf_range(0.6, 1.4))
		tw.tween_property(_fingers, "position:z", front - 0.32, 0.18).set_trans(Tween.TRANS_EXPO)
	# Дверь вздрагивает от толчка изнутри.
	_knock_t -= delta
	if _knock_t <= 0.0 and not door.is_open:
		_knock_t = randf_range(5.0, 10.0)
		var leaf: Node3D = door.get("_leaf")
		if leaf and near:
			var tw := create_tween()
			tw.tween_property(leaf, "rotation:y", -0.035, 0.06)
			tw.tween_property(leaf, "rotation:y", 0.0, 0.12)
			Audio.play_3d("mon_changeling_knock", global_position + Vector3(0, 1.2, 0), self, -2.0, randf_range(0.9, 1.05), 10.0)


## Игровая сцена — ближайший предок из группы "game" (надёжнее, чем
## искать по всему дереву: при смене сцены старая ещё может висеть).
func _game() -> Node:
	var n: Node = self
	while n:
		if n.is_in_group("game"):
			return n
		n = n.get_parent()
	return get_tree().get_first_node_in_group("game")


func _player() -> Player:
	var g := _game()
	return g.player if g else null


## Дверь открыли — прячем пальцы, дальше работает Подменыш.
func _on_opened(_d: Door) -> void:
	if _struck:
		return
	_struck = true
	_fingers.visible = false
	var g := _game()
	if g == null:
		return
	# За дверью Подменыш: его бросок делает game.gd (_on_wrong_door).


## Неровная лужа: радиальное пятно с «языками».
static func _puddle_texture() -> Texture2D:
	var img := Image.create(128, 96, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.06
	for y in 96:
		for x in 128:
			var dx := (x - 64.0) / 64.0
			var dy := y / 96.0          # 0 — у двери, 1 — к игроку
			var r := sqrt(dx * dx * 0.8 + dy * dy * 1.6)
			var n := noise.get_noise_2d(x, y) * 0.35
			var a := clampf((0.95 - r + n) * 4.0, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)
