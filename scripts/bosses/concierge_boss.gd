class_name ConciergeBoss
extends BossArena
## БОСС 1 — КОНСЬЕРЖ. Большой холл с колоннами. Консьерж стоит за стойкой,
## его глаз-прожектор обшаривает зал. Кто задержится в луче — того он
## заметит (шкала сверху). Нужно позвонить в три звонка, прячась за
## колоннами. Фазы:
##   1 — один медленный луч;
##   2 — луч быстрее, свет в зале гаснет на пару секунд;
##   3 — два луча;
##   финал — Консьерж срывается с места, позади открывается дверь: беги.

const X0 := -14.0
const X1 := 14.0
const ZF := 0.0
const ZB := -34.0
const H := 7.0
const EYE := Vector3(0, 5.15, -31.2)

var boss: Monster
var beams: Array[SpotLight3D] = []
var bells_rung := 0
var notice := 0.0
var phase := 1
var _t := 0.0
var _blackout_t := 6.0
var _chase := false
var _exit_panel: StaticBody3D
var _bell_nodes: Array = []


func build() -> void:
	var geo := GeoBuilder.new()
	build_hall(geo, X0, X1, ZF, ZB, H, [[0.0, 2.2, 2.6]])
	# короткий коридор за выходной дверью
	geo.flat("carpet", -1.1, ZF, 1.1, ZF + 6.0, 0.0, true)
	geo.flat("ceiling", -1.1, ZF, 1.1, ZF + 6.0, 2.6, false)
	geo.wall("wall", Vector2(-1.1, ZF), Vector2(-1.1, ZF + 6.0), 0.0, 2.6, Vector3.RIGHT)
	geo.wall("wall", Vector2(1.1, ZF), Vector2(1.1, ZF + 6.0), 0.0, 2.6, Vector3.LEFT)
	geo.collider(Vector3(-1.2, 1.3, ZF + 3.0), Vector3(0.2, 2.6, 6.0))
	geo.collider(Vector3(1.2, 1.3, ZF + 3.0), Vector3(0.2, 2.6, 6.0))
	geo.collider(Vector3(0, -0.1, ZF + 3.0), Vector3(2.4, 0.2, 6.0))
	geo.collider(Vector3(0, 1.3, ZF + 6.1), Vector3(2.4, 2.6, 0.2))
	for x in [-9.0, -4.0, 4.0, 9.0]:
		for z in [-8.0, -15.5, -23.0]:
			pillar(geo, x, z, 1.4, H)
	# стойка консьержа
	geo.box("trim", Vector3(0, 0.55, -29.0), Vector3(9.0, 1.1, 1.2))
	geo.collider(Vector3(0, 0.55, -29.0), Vector3(9.0, 1.1, 1.2))
	geo.commit(self, mats, true)
	_dress_desk()
	add_lamps(X0, X1, ZF, ZB, H, 5.0, 2)
	_exit_panel = make_panel(Vector3(0, 1.3, ZF - 0.05), Vector3(2.2, 2.6, 0.12), Color(0.18, 0.12, 0.08))
	# сам босс за стойкой
	boss = Monster.new()
	boss.id = "concierge"
	boss.height = 8.0
	boss.position = Vector3(0, 2.85, -32.2)   # макушка под потолком, низ рисунка за стойкой
	add_child(boss)
	boss.visual.glow_energy = 3.0
	boss.visual.light.omni_range = 12.0
	# лучи-прожекторы
	for i in 2:
		var s := SpotLight3D.new()
		s.position = EYE
		s.light_color = Color(1.0, 0.88, 0.55)
		s.light_energy = 14.0
		s.spot_range = 48.0
		s.spot_angle = 13.0
		s.spot_attenuation = 0.4
		s.shadow_enabled = true
		s.light_volumetric_fog_energy = 1.3
		s.visible = i == 0
		add_child(s)
		beams.append(s)
	# три звонка
	for p in [Vector3(-12.2, 0, -26.5), Vector3(12.2, 0, -19.0), Vector3(-12.2, 0, -10.0)]:
		var bell := BossArena.Interactable.new()
		var root := Node3D.new()
		root.add_child(BossArena.simple_mesh(Vector3(0.5, 1.0, 0.5), Color(0.25, 0.18, 0.12)))
		var dome := BossArena.simple_mesh(Vector3(0.32, 0.16, 0.32), Color(0.85, 0.65, 0.25), 0.0, "dome")
		dome.position.y = 1.0
		root.add_child(dome)
		var glow := OmniLight3D.new()
		glow.light_color = Color(1.0, 0.8, 0.4)
		glow.light_energy = 0.8
		glow.omni_range = 2.5
		glow.position.y = 1.4
		root.add_child(glow)
		bell.setup(Vector3(0.6, 1.3, 0.6), root)
		bell.prompt = "ACT_RING_BELL"
		bell.position = p
		bell.on_use = _ring
		add_child(bell)
		_bell_nodes.append(bell)
	trigger(Vector3(0, 1.2, ZF + 4.0), Vector3(2.2, 2.4, 2.0), func(): if _chase: win())


## Стойка: латунная столешница, филёнки и лампы. Без света она терялась в
## тумане, и казалось, что Консьерж обрезан по пояс и висит в воздухе.
func _dress_desk() -> void:
	var wood := Color(0.2, 0.085, 0.045)
	var brass := Color(0.78, 0.55, 0.22)
	var parts := [[Vector3(9.5, 0.1, 1.6), Vector3(0, 1.15, -29.0), wood.darkened(0.25)], [Vector3(9.54, 0.035, 0.03), Vector3(0, 1.15, -28.19), brass],
		[Vector3(9.06, 0.16, 0.06), Vector3(0, 0.08, -28.39), wood.darkened(0.4)], [Vector3(9.06, 0.03, 0.03), Vector3(0, 0.98, -28.385), brass]]
	for i in 7:
		var x := -3.78 + i * 1.26
		parts.append([Vector3(1.08, 0.7, 0.05), Vector3(x, 0.55, -28.385), wood])
		parts.append([Vector3(0.86, 0.48, 0.05), Vector3(x, 0.55, -28.37), wood.lightened(0.07)])
	for p in parts:
		var m := BossArena.simple_mesh(p[0], p[2])
		m.position = p[1]
		add_child(m)
	for x in [-3.6, 3.6]:
		var stem := BossArena.simple_mesh(Vector3(0.05, 0.42, 0.05), brass)
		stem.position = Vector3(x, 1.41, -28.7)
		add_child(stem)
		var shade := BossArena.simple_mesh(Vector3(0.55, 0.16, 0.24), Color(0.1, 0.42, 0.2), 0.9)
		shade.position = Vector3(x, 1.66, -28.65)
		add_child(shade)
		var glow := OmniLight3D.new()
		glow.position = Vector3(x * 0.85, 1.5, -27.5)
		glow.light_color = Color(1.0, 0.78, 0.46)
		glow.light_energy = 1.6
		glow.omni_range = 5.0
		glow.light_volumetric_fog_energy = 0.2
		add_child(glow)


func spawn_transform() -> Transform3D:
	return global_transform * Transform3D(Basis(Vector3.UP, 0.0), Vector3(0, 0.05, ZF - 2.0))


func start() -> void:
	super.start()
	objective(tr("BOSS_CONCIERGE_OBJ") % 0)
	Audio.music("boss" if ResourceLoader.exists("res://assets/audio/music/boss.ogg") else "danger", 1.0)
	Audio.play_3d("mon_concierge_bell", global_transform * EYE, self, 4.0, 0.6, 60.0)
	boss.materialize(1.2)


func _ring(bell: BossArena.Interactable) -> void:
	if not active or not bell.enabled:
		return
	bell.enabled = false
	for c in bell.get_children():
		if c is Node3D:
			for l in c.get_children():
				if l is OmniLight3D:
					l.light_energy = 0.0
	bells_rung += 1
	Audio.play_3d("mon_concierge_bell", bell.global_position + Vector3(0, 1, 0), self, 6.0, 1.0, 60.0)
	boss.visual.spike(1.0)
	boss.visual.play("attack")
	get_tree().create_timer(0.8).timeout.connect(func():
		if is_instance_valid(boss) and not _chase:
			boss.visual.play("idle"))
	Audio.play_3d("mon_concierge_roar", global_transform * EYE, self, 4.0, 1.0, 80.0)
	shake(0.6)
	notice = maxf(notice - 0.3, 0.0)
	if bells_rung >= 3:
		_start_chase()
	else:
		phase = bells_rung + 1
		objective(tr("BOSS_CONCIERGE_OBJ") % bells_rung)
		if phase == 3:
			beams[1].visible = true


func _start_chase() -> void:
	_chase = true
	phase = 4
	objective(tr("BOSS_CONCIERGE_RUN"))
	raise_panel(_exit_panel, 3.0, 1.0)
	for b in beams:
		b.light_color = Color(1.0, 0.35, 0.2)
	boss.visual.play("attack")
	boss.visual.glitch = 0.5
	shake(1.2)
	lamps_off(0.0)
	get_tree().create_timer(0.6).timeout.connect(func():
		for l in lamps:
			if is_instance_valid(l) and randf() < 0.5:
				l.switch_on(randf() * 0.3)
				l.broken = true)


func _process(delta: float) -> void:
	super._process(delta)
	if not active or player == null:
		return
	_t += delta
	var speed: float = [0.0, 0.11, 0.17, 0.2, 0.25][phase]
	var targets := [
		Vector3(sin(_t * TAU * speed) * 12.0, 0.0, -15.0 + cos(_t * TAU * speed * 0.63) * 11.0),
		Vector3(sin(_t * TAU * speed + PI) * 12.0, 0.0, -15.0 + cos(_t * TAU * speed * 0.71 + 1.3) * 11.0),
	]
	if _chase:
		var pp := player_pos()
		targets[0] = pp
		targets[1] = pp + Vector3(2, 0, 1)
	for i in beams.size():
		var b := beams[i]
		if b.visible:
			b.look_at(global_transform * targets[i], Vector3.UP)
	# Затемнения во 2-й фазе и дальше.
	if phase >= 2 and not _chase:
		_blackout_t -= delta
		if _blackout_t <= 0.0:
			_blackout_t = randf_range(6.0, 9.0)
			lamps_off(1.8)
			Audio.play_2d("forceField_001", -8.0, 0.5)
	# Заметил ли луч игрока.
	var in_light := false
	if not player.hidden:
		for b in beams:
			if b.visible and _lit_by(b):
				in_light = true
	var rate := 0.75 + phase * 0.15
	notice = clampf(notice + (rate if in_light else -0.35) * delta, 0.0, 1.0)
	bar(tr("MONSTER_CONCIERGE"), notice, Color(1.0, 0.75 - notice * 0.6, 0.2))
	if in_light:
		boss.visual.glitch = 0.2 + notice * 0.6
	if notice >= 1.0:
		die("concierge")
		return
	if _chase:
		var bp := boss.position
		var pp := player_pos()
		var to := Vector3(pp.x - bp.x, 0, pp.z - bp.z)
		var d := to.length()
		if d > 0.01:
			boss.position += to / d * 3.3 * delta
		boss.visual.smear = 0.6
		if d < 2.2:
			die("concierge")


func _lit_by(b: SpotLight3D) -> bool:
	var chest := player.global_position + Vector3(0, 1.1, 0)
	var dir := -b.global_basis.z
	var to := chest - b.global_position
	var ang := rad_to_deg(acos(clampf(dir.dot(to.normalized()), -1.0, 1.0)))
	if ang > b.spot_angle * 0.85:
		return false
	var q := PhysicsRayQueryParameters3D.create(b.global_position, chest, 1)
	q.exclude = [player.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()
