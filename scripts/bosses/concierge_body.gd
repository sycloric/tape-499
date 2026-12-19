class_name ConciergeBody
extends Node3D
## Тело Консьержа: объёмная модель из Blender, голова следит за целью,
## глаз — прожектор, две длинные костяные руки (BoneArm) живут в арене.

const EYE_LOCAL := Vector3(0, 1.30, 1.30)     ## Глаз в координатах головы.
const REST := [Vector3(-2.7, 1.32, -28.75), Vector3(2.7, 1.32, -28.75)]

var arms: Array[BoneArm] = []
var gaze := Vector3(0, 0, -5)         ## Куда смотрит (в координатах арены).
var jaw := 0.0                        ## 0 — рот закрыт, 1 — распахнут.
var eye_power := 1.0
var eye_color := Color(1.0, 0.82, 0.42)
var crawl := false                    ## Погоня: идёт на руках.
var lean := 0.0
var hits := 0
var _model: Node3D
var _head: Node3D
var _jaw: Node3D
var _cap: Node3D
var _eye_mat: StandardMaterial3D
var _t := randf() * 10.0
var _flinch := 0.0
var _base := Vector3.ZERO
var _plants: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _next_hand := 0


func setup(arena: Node3D) -> void:
	_model = Models.SCENES["boss_concierge"].instantiate()
	add_child(_model)
	_head = Models.part(_model, "Head")
	_jaw = Models.part(_model, "Jaw")
	_cap = Models.part(_model, "Cap")
	_eye_mat = StandardMaterial3D.new()
	_eye_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var maw := StandardMaterial3D.new()
	maw.albedo_color = Color(0.1, 0.01, 0.0)
	maw.emission_enabled = true
	maw.emission = Color(1.0, 0.25, 0.05)
	maw.emission_energy_multiplier = 1.4
	BossArena.finish(_model, {"Eye": _eye_mat, "Maw": maw})
	for i in 2:
		var a := BoneArm.new()
		a.tip = REST[i]
		a.point = Vector3(0.25 if i == 0 else -0.25, 0, 1)
		a.bend = _bend(i)
		a.hand_scale = 1.55
		a.thick = 0.85
		arena.add_child(a)
		arms.append(a)
	_base = position


func _bend(i: int) -> Vector3:
	return Vector3(-1.5 if i == 0 else 1.5, 1.6, 0.5)


func eye_pos() -> Vector3:
	return to_global_arena(_head.global_transform * EYE_LOCAL)


func to_global_arena(p: Vector3) -> Vector3:
	return (get_parent() as Node3D).to_local(p)


func flinch(amount := 1.0) -> void:
	_flinch = maxf(_flinch, amount)


func place(p: Vector3) -> void:
	_base = p


## Свободная рука, ближайшая к цели (-1 — обе заняты).
func free_hand(x: float) -> int:
	var first := 0 if x < 0.0 else 1
	for i in [first, 1 - first]:
		if not arms[i].moving():
			return i
	return -1


## Замах и удар ладонью. Попадание считает арена.
func slam(i: int, target: Vector3, windup: float) -> void:
	var a := arms[i]
	var up := Vector3(target.x, 4.7, target.z)
	var tw := a.motion()
	tw.set_parallel(true)
	tw.tween_property(a, "tip", up, windup * 0.8).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(a, "point", Vector3(0, 0.5, 1), windup * 0.8)
	tw.tween_property(a, "curl", 0.05, windup * 0.8)
	tw.chain().tween_interval(windup * 0.2 - 0.12)
	tw.chain().tween_property(a, "tip", Vector3(target.x, 0.28, target.z - 0.8), 0.12).set_ease(Tween.EASE_IN)
	tw.tween_property(a, "point", Vector3(0, -0.06, 1), 0.10)
	tw.chain().tween_property(a, "curl", 0.55, 0.5)
	tw.chain().tween_interval(0.35)
	_go_home(tw, i)


## Схватить: рука бросается прямо к игроку.
func snatch(i: int, target: Vector3) -> void:
	var a := arms[i]
	var tw := a.motion()
	tw.set_parallel(true)
	tw.tween_property(a, "tip", target, 0.2).set_ease(Tween.EASE_IN)
	tw.tween_property(a, "point", (target - a.base).normalized(), 0.15)
	tw.tween_property(a, "palm", Vector3(0, -1, 0.2), 0.15)
	tw.chain().tween_property(a, "curl", 1.0, 0.15)
	tw.chain().tween_interval(0.25)
	_go_home(tw, i)


func _go_home(tw: Tween, i: int) -> void:
	var a := arms[i]
	tw.chain().tween_property(a, "tip", REST[i], 0.8).set_trans(Tween.TRANS_SINE)
	tw.tween_property(a, "point", Vector3(0.25 if i == 0 else -0.25, 0, 1), 0.8)
	tw.tween_property(a, "palm", Vector3(0, -1, 0), 0.8)
	tw.tween_property(a, "curl", 0.25, 0.8)


## Обе руки к голове: оглушён люстрой.
func stagger(time: float) -> void:
	for i in 2:
		var a := arms[i]
		var tw := a.motion()
		tw.set_parallel(true)
		var s := -1.0 if i == 0 else 1.0
		tw.tween_property(a, "tip", _base + Vector3(s * 1.45, 2.4, 1.0), 0.25)
		tw.tween_property(a, "point", Vector3(-s * 0.4, 1, 0.1), 0.25)
		tw.tween_property(a, "palm", Vector3(-s, 0, -0.2), 0.25)
		tw.tween_property(a, "curl", 0.5, 0.25)
		tw.chain().tween_interval(time)
		_go_home(tw, i)


func lose_cap() -> void:
	if _cap == null:
		return
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_cap, "position", _cap.position + Vector3(1.6, -4.4, 2.0), 0.8).set_ease(Tween.EASE_IN)
	tw.tween_property(_cap, "rotation", Vector3(2.2, 1.0, 3.5), 0.8)
	_cap = null


func start_crawl() -> void:
	crawl = true
	for i in 2:
		arms[i].motion().kill()
		arms[i].palm = Vector3(0, -1, 0)
		_plants[i] = arms[i].tip


func _process(delta: float) -> void:
	if _model == null:
		return
	_t += delta
	_flinch = move_toward(_flinch, 0.0, delta * 1.6)
	var sway := Vector3(sin(_t * 0.9) * 0.10, sin(_t * 1.7) * 0.05, 0)
	if crawl:
		sway = Vector3(sin(_t * 5.0) * 0.22, absf(sin(_t * 5.0)) * 0.18, 0)
	position = _base + sway * scale.x + Vector3(0, -0.5, -0.5) * _flinch
	var to := gaze - position
	var yaw := clampf(atan2(to.x, to.z), -1.1, 1.1) if not crawl else atan2(to.x, to.z)
	rotation.y = lerp_angle(rotation.y, yaw * (1.0 if crawl else 0.35), 1.0 - exp(-4.0 * delta))
	rotation.x = lerpf(rotation.x, lean - 0.25 * _flinch, 1.0 - exp(-6.0 * delta))
	rotation.z = sin(_t * 5.0) * 0.10 if crawl else sin(_t * 0.9) * 0.02
	# голова
	var hp := (get_parent() as Node3D).to_local(_head.global_position + Vector3(0, 1.2 * scale.x, 0))
	var dir := (gaze - hp).normalized()
	var local := (global_basis.inverse() * (get_parent() as Node3D).global_basis * dir).normalized()
	var want := Basis.looking_at(-local, Vector3.UP) if absf(local.y) < 0.98 else Basis.IDENTITY
	var shake := Basis.from_euler(Vector3(0, 0, sin(_t * 31.0) * 0.16 * _flinch + sin(_t * 0.6) * 0.07))
	_head.transform.basis = _head.transform.basis.orthonormalized().slerp((want * shake).orthonormalized(), 1.0 - exp(-9.0 * delta))
	if _jaw:
		_jaw.rotation.x = lerpf(_jaw.rotation.x, 0.08 + 0.05 * sin(_t * 2.2) + jaw * 0.75, 1.0 - exp(-12.0 * delta))
	_eye_mat.albedo_color = eye_color * maxf(eye_power, 0.05) * 1.6
	# руки
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		arms[i].base = position + global_basis_in_arena() * Vector3(s * 1.5, 0.72, 0.1)
		if not crawl and not arms[i].moving():
			arms[i].curl = 0.22 + 0.16 * maxf(0.0, sin(_t * 3.1 + i * 2.0))
	if crawl:
		_walk_on_hands()


func global_basis_in_arena() -> Basis:
	return (get_parent() as Node3D).global_basis.inverse() * global_basis


func _walk_on_hands() -> void:
	var fwd := global_basis_in_arena().z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var side := Vector3(fwd.z, 0, -fwd.x)
	for i in 2:
		var a := arms[i]
		a.bend = Vector3(0, 1.9 * scale.x, 0) - fwd * 0.3
		a.hand_scale = 1.55 * lerpf(1.0, scale.x, 0.5)
		var s := -1.0 if i == 0 else 1.0
		var ahead := (_plants[i] - position).dot(fwd)
		if i == _next_hand and not a.moving() and (ahead < 0.6 or _plants[i].distance_to(position) > 6.0):
			var p := position + fwd * 3.1 + side * s * 1.5 * scale.x
			p.y = 0.25
			_plants[i] = p
			_next_hand = 1 - i
			var tw := a.motion()
			tw.tween_property(a, "tip", p + Vector3(0, 1.2, 0) - fwd * 1.2, 0.12)
			tw.tween_property(a, "tip", p, 0.10)
			tw.parallel().tween_property(a, "point", fwd + Vector3(0, -0.1, 0), 0.10)
			tw.tween_callback(func(): Audio.play_3d("res://assets/audio/v2/oneshots/distant_thud_%d.ogg" % randi_range(1, 4), a.global_transform * a.tip, get_parent(), 4.0, randf_range(0.8, 1.0), 40.0))
