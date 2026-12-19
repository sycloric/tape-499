class_name TenantMonster
extends Node3D
## ЖИЛЕЦ: живёт в шкафу. Сам не нападает, но если спрятаться в «его» шкаф —
## конец. Выдаёт себя: изнутри стучат и дышат, сквозь щель дверец иногда
## светятся глаза, дверцы подрагивают. Проверь шкаф, прежде чем лезть.

var wardrobe: Wardrobe
var player: Player
var _knock_t := 0.0
var _eyes: Node3D
var _eye_mats: Array[StandardMaterial3D] = []
var _blink := 0.0
var _breath: AudioStreamPlayer3D


func _ready() -> void:
	add_to_group("tenants")
	if wardrobe:
		wardrobe.set_meta("tenant", self)
	_knock_t = randf_range(2.0, 5.0)
	# Глаза в щели между дверцами (чуть глубже лицевой стороны).
	_eyes = Node3D.new()
	_eyes.position = Vector3(0, 1.62, Wardrobe.D * 0.5 - 0.06)
	add_child(_eyes)
	for sx in [-0.045, 0.045]:
		var m := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.035, 0.022)
		m.mesh = q
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.85, 1.0, 0.75)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.material_override = mat
		m.position = Vector3(sx, 0, 0)
		_eyes.add_child(m)
		_eye_mats.append(mat)
	_breath = AudioStreamPlayer3D.new()
	_breath.bus = &"SFX"
	var st: AudioStream = Audio.stream("res://assets/audio/sfx/mon_tenant_breath.ogg")
	if st is AudioStreamOggVorbis:
		st = st.duplicate()
		(st as AudioStreamOggVorbis).loop = true
	_breath.stream = st
	_breath.unit_size = 1.2
	_breath.max_distance = 7.0
	_breath.volume_db = -6.0
	_breath.position = Vector3(0, 1.4, 0.2)
	add_child(_breath)
	_breath.play()


func _process(delta: float) -> void:
	if wardrobe == null or not is_instance_valid(wardrobe) or player == null:
		return
	var d := player.global_position.distance_to(global_position)
	_knock_t -= delta
	if _knock_t <= 0.0:
		_knock_t = randf_range(3.0, 7.0)
		if d < 9.0:
			Audio.play_3d("mon_tenant_knock", global_position + Vector3(0, 1.3, 0.3), self, 0.0, randf_range(0.9, 1.1), 12.0)
			wardrobe.swing(true, 0.06)
			get_tree().create_timer(0.08).timeout.connect(func():
				if is_instance_valid(wardrobe):
					wardrobe.swing(false, 0.1))
	# Глаза вспыхивают, когда игрок близко или светит фонарём, и моргают.
	_blink -= delta
	var want := 0.0
	if d < 5.0:
		want = 0.9
	if _blink < 0.0:
		_blink = randf_range(1.5, 4.0)
		want = 0.0
	for m in _eye_mats:
		m.albedo_color.a = move_toward(m.albedo_color.a, want, delta * 4.0)


## Игрок пытается спрятаться в этот шкаф: дверцы распахиваются.
func burst() -> void:
	if wardrobe:
		wardrobe.swing(true, 0.12)
	Audio.play_3d("mon_tenant_burst", global_position + Vector3(0, 1.3, 0.4), self, 6.0, 1.0, 20.0)
