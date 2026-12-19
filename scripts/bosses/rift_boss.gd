class_name RiftBoss
extends BossArena
## ФИНАЛЬНЫЙ БОСС — ПРОРЕХА. Три фазы:
##   1 — погоня по длинному коридору: на каждой развилке три двери, открыта
##       только та, над которой светится знак;
##   2 — круглый зал: собрать 4 предохранителя и вставить их в щитки,
##       пока из пола по красным трещинам вырываются руки;
##   3 — выход открыт, всё рушится, Прореха гонится — беги к свету.

const CW := 2.6           ## Полуширина коридора.
const CH := 3.0
const C_LEN := 78.0
const JUNCTIONS := [-20.0, -40.0, -60.0]
const R_X := 12.0
const R_ZF := -78.0
const R_ZB := -104.0
const R_H := 5.0
const EXIT_Z := -91.0

var rift: Monster
var phase := 0
var fuses_in := 0
var carrying := false
var _rift_speed := 3.1
var _panels: Array = []      # [{node, true_door, opened}]
var _back_gate: StaticBody3D
var _exit_panel: StaticBody3D
var _crack_t := 2.0
var _cracks: Array = []      # [{node, t, pos}]
var _sockets: Array = []
var _fuse_nodes: Array = []
var _sigils: Array = []


func build() -> void:
	var geo := GeoBuilder.new()
	# коридор
	geo.flat("carpet", -CW, -C_LEN, CW, 4.0, 0.0, true)
	geo.flat("ceiling", -CW, -C_LEN, CW, 4.0, CH, false)
	geo.wall("wall", Vector2(-CW, -C_LEN), Vector2(-CW, 4.0), 0.0, CH, Vector3.RIGHT)
	geo.wall("wall", Vector2(CW, -C_LEN), Vector2(CW, 4.0), 0.0, CH, Vector3.LEFT)
	geo.wall("wall", Vector2(-CW, 4.0), Vector2(CW, 4.0), 0.0, CH, Vector3.FORWARD)
	geo.collider(Vector3(-CW - 0.1, CH * 0.5, -C_LEN * 0.5 + 2.0), Vector3(0.2, CH, C_LEN + 4.0))
	geo.collider(Vector3(CW + 0.1, CH * 0.5, -C_LEN * 0.5 + 2.0), Vector3(0.2, CH, C_LEN + 4.0))
	geo.collider(Vector3(0, CH * 0.5, 4.1), Vector3(CW * 2.0, CH, 0.2))
	geo.collider(Vector3(0, -0.1, -C_LEN * 0.5 + 2.0), Vector3(CW * 2.0, 0.2, C_LEN + 4.0))
	geo.collider(Vector3(0, CH + 0.1, -C_LEN * 0.5 + 2.0), Vector3(CW * 2.0, 0.2, C_LEN + 4.0))
	# развилки: стена с тремя проёмами
	var xs := [-1.7, 0.0, 1.7]
	for jz in JUNCTIONS:
		var holes := []
		for x in xs:
			holes.append([x, 1.1, 2.3])
		geo.wall_x_with_holes("wall", -CW, CW, jz, CH, 1.0, holes)
		geo.wall_x_with_holes("wall", -CW, CW, jz - 0.2, CH, -1.0, holes)
		_wall_colliders_x(geo, -CW, CW, jz - 0.1, CH, holes)
	# зал
	build_hall(geo, -R_X, R_X, R_ZF, R_ZB, R_H, [[0.0, CW * 2.0, CH]], [], [], [[EXIT_Z, 2.2, 2.6]])
	# финальный коридор к свету (на восток)
	geo.flat("carpet", R_X, EXIT_Z - 1.1, R_X + 20.0, EXIT_Z + 1.1, 0.0, true)
	geo.flat("ceiling", R_X, EXIT_Z - 1.1, R_X + 20.0, EXIT_Z + 1.1, 2.6, false)
	geo.wall("wall", Vector2(R_X, EXIT_Z - 1.1), Vector2(R_X + 20.0, EXIT_Z - 1.1), 0.0, 2.6, Vector3.BACK)
	geo.wall("wall", Vector2(R_X, EXIT_Z + 1.1), Vector2(R_X + 20.0, EXIT_Z + 1.1), 0.0, 2.6, Vector3.FORWARD)
	geo.collider(Vector3(R_X + 10.0, 1.3, EXIT_Z - 1.2), Vector3(20.0, 2.6, 0.2))
	geo.collider(Vector3(R_X + 10.0, 1.3, EXIT_Z + 1.2), Vector3(20.0, 2.6, 0.2))
	geo.collider(Vector3(R_X + 10.0, -0.1, EXIT_Z), Vector3(20.0, 0.2, 2.4))
	geo.collider(Vector3(R_X + 20.1, 1.3, EXIT_Z), Vector3(0.2, 2.6, 2.4))
	geo.commit(self, mats, true)
	add_lamps(-CW, CW, 2.0, -C_LEN, CH, 4.0, 1)
	add_lamps(-R_X, R_X, R_ZF, R_ZB, R_H, 5.0, 1)
	# белый свет в конце
	var end_light := OmniLight3D.new()
	end_light.light_color = Color(1, 0.97, 0.9)
	end_light.light_energy = 6.0
	end_light.omni_range = 14.0
	end_light.position = Vector3(R_X + 19.0, 1.4, EXIT_Z)
	add_child(end_light)
	# двери-панели на развилках
	for jz in JUNCTIONS:
		var good := randi_range(0, 2)
		for i in 3:
			var p := make_panel(Vector3(xs[i], 1.15, jz - 0.1), Vector3(1.08, 2.3, 0.1), Color(0.2, 0.14, 0.1))
			_panels.append({"node": p, "good": i == good, "opened": false, "z": jz})
			if i == good:
				var s := Label3D.new()
				s.text = "◉"
				s.font_size = 96
				s.modulate = Color(0.5, 1.0, 0.6)
				s.outline_size = 0
				s.position = Vector3(xs[i], 2.65, jz + 0.05)
				s.shaded = false
				add_child(s)
				_sigils.append(s)
	_back_gate = make_panel(Vector3(0, CH * 0.5, R_ZF + 3.0), Vector3(CW * 2.0, CH, 0.15), Color(0.1, 0.08, 0.08))
	_back_gate.position.y = CH * 0.5 + CH + 0.2   # поднята, опустится за спиной
	_exit_panel = make_panel(Vector3(R_X - 0.05, 1.3, EXIT_Z), Vector3(0.12, 2.6, 2.2), Color(0.15, 0.1, 0.12))
	# щитки на стенах и предохранители на полу
	var sockets := [Vector3(-R_X + 0.15, 1.3, -84.0), Vector3(-R_X + 0.15, 1.3, -98.0), Vector3(R_X - 0.15, 1.3, -84.0), Vector3(R_X - 0.15, 1.3, -98.0)]
	for sp in sockets:
		var s := BossArena.Interactable.new()
		var box := BossArena.simple_mesh(Vector3(0.3, 0.6, 0.6), Color(0.35, 0.36, 0.38))
		box.position.y = -0.3
		s.setup(Vector3(0.4, 0.7, 0.7), box)
		var led := BossArena.simple_mesh(Vector3(0.06, 0.06, 0.06), Color(1.0, 0.1, 0.1), 4.0)
		led.position = Vector3(0.18 * (1.0 if sp.x < 0 else -1.0), 0.15, 0)
		s.add_child(led)
		s.set_meta("led", led)
		s.position = sp - Vector3(0, 0.35, 0)
		s.prompt = "ACT_INSERT_FUSE"
		s.enabled = false
		s.on_use = _insert
		add_child(s)
		_sockets.append(s)
	for fp in [Vector3(-7, 0, -88), Vector3(6, 0, -100), Vector3(-5, 0, -101), Vector3(8, 0, -85)]:
		var f := BossArena.Interactable.new()
		var m := BossArena.simple_mesh(Vector3(0.12, 0.3, 0.12), Color(0.9, 0.75, 0.2), 1.5, "cyl")
		f.setup(Vector3(0.4, 0.4, 0.4), m)
		var gl := OmniLight3D.new()
		gl.light_color = Color(1.0, 0.8, 0.3)
		gl.light_energy = 0.7
		gl.omni_range = 2.0
		gl.position.y = 0.4
		f.add_child(gl)
		f.position = fp
		f.prompt = "ACT_TAKE_FUSE"
		f.enabled = false
		f.on_use = _take
		add_child(f)
		_fuse_nodes.append(f)
	rift = Monster.new()
	rift.id = "rift"
	rift.height = 6.0
	rift.position = Vector3(0, 2.4, 14.0)
	add_child(rift)
	rift.visual.glow_energy = 4.0
	rift.visual.light.omni_range = 14.0
	trigger(Vector3(0, 1.5, R_ZF - 3.5), Vector3(CW * 2.0, 3.0, 3.0), _enter_room)
	trigger(Vector3(R_X + 18.0, 1.2, EXIT_Z), Vector3(1.5, 2.4, 2.2), func(): if phase == 3: win())


func spawn_transform() -> Transform3D:
	return global_transform * Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 0.5))


func start() -> void:
	super.start()
	phase = 1
	objective(tr("BOSS_RIFT_CHASE"))
	Audio.music("boss_final" if ResourceLoader.exists("res://assets/audio/music/boss_final.ogg") else "danger", 0.5)
	Audio.play_2d("res://assets/audio/sfx/mon_rift_roar.ogg", 2.0)
	rift.materialize(0.8)
	shake(0.8)


func _process(delta: float) -> void:
	super._process(delta)
	if not active or player == null:
		return
	var pp := player_pos()
	match phase:
		1:
			_update_doors(pp)
			_rift_speed = minf(_rift_speed + delta * 0.02, 3.6)
			rift.position.z -= _rift_speed * delta
			rift.position.x = lerpf(rift.position.x, clampf(pp.x, -1.5, 1.5), delta)
			rift.visual.smear = 0.5
			# Прореха проходит сквозь двери, но не обгоняет игрока сильно.
			var gap := rift.position.z - pp.z
			bar(tr("MONSTER_RIFT"), clampf(1.0 - gap / 14.0, 0.0, 1.0), Color(0.75, 0.4, 1.0))
			if gap < 1.6:
				die("rift")
		2:
			_update_cracks(delta, pp)
			bar(tr("BOSS_HEALTH"), Game.health / Game.MAX_HEALTH, Color(0.9, 0.2, 0.2))
		3:
			_update_cracks(delta, pp)
			var to := Vector3(pp.x - rift.position.x, 0, pp.z - rift.position.z)
			var d := to.length()
			if d > 0.01:
				rift.position += to / d * 3.4 * delta
			rift.visual.smear = 0.7
			shake(0.25)
			bar(tr("MONSTER_RIFT"), clampf(1.0 - d / 14.0, 0.0, 1.0), Color(0.75, 0.4, 1.0))
			if d < 2.0:
				die("rift")


func _update_doors(pp: Vector3) -> void:
	for p in _panels:
		var n: StaticBody3D = p["node"]
		if p["opened"]:
			continue
		var d := Vector2(n.position.x - pp.x, n.position.z - pp.z).length()
		if p["good"] and d < 2.6:
			p["opened"] = true
			raise_panel(n, 2.6, 0.35)
		elif not p["good"] and d < 1.2 and not n.has_meta("rattled"):
			n.set_meta("rattled", true)
			Audio.play_3d("el_drawer_locked", n.global_position, self, 4.0, 0.7)
			var tw := create_tween()
			for i in 4:
				tw.tween_property(n, "position:x", n.position.x + 0.04, 0.04)
				tw.tween_property(n, "position:x", n.position.x - 0.04, 0.04)
			tw.tween_property(n, "position:x", n.position.x, 0.04)
			tw.tween_callback(func(): n.remove_meta("rattled"))


func _enter_room() -> void:
	if phase != 1:
		return
	phase = 2
	# Ворота за спиной падают, Прореха встаёт у северной стены.
	create_tween().tween_property(_back_gate, "position:y", CH * 0.5, 0.25)
	Audio.play_3d("el_door_slam_distant", _back_gate.global_position, self, 6.0, 0.7)
	shake(1.0)
	rift.position = Vector3(0, 4.0, R_ZB + 0.8)
	rift.height = 9.0
	rift.visual.height = 9.0
	rift.visual.smear = 0.0
	rift.scale = Vector3.ONE * 1.5
	rift.materialize(0.6)
	for f in _fuse_nodes:
		f.enabled = true
	objective(tr("BOSS_RIFT_FUSES") % 0)


func _take(f: BossArena.Interactable) -> void:
	if carrying:
		return
	carrying = true
	f.queue_free()
	_fuse_nodes.erase(f)
	Audio.play_2d("el_pickup", 0.0)
	for s in _sockets:
		if not s.has_meta("done"):
			s.enabled = true


func _insert(s: BossArena.Interactable) -> void:
	if not carrying or s.has_meta("done"):
		return
	carrying = false
	s.set_meta("done", true)
	s.enabled = false
	var led: MeshInstance3D = s.get_meta("led")
	(led.material_override as StandardMaterial3D).albedo_color = Color(0.2, 1.0, 0.3)
	(led.material_override as StandardMaterial3D).emission = Color(0.2, 1.0, 0.3)
	for o in _sockets:
		if not o.has_meta("done"):
			o.enabled = false
	fuses_in += 1
	Audio.play_3d("el_fuse_insert", s.global_position, self, 2.0)
	rift.visual.spike(1.0)
	rift.visual.play("attack")
	get_tree().create_timer(0.7).timeout.connect(func(): if is_instance_valid(rift): rift.visual.play("idle"))
	Audio.play_2d("res://assets/audio/sfx/mon_rift_roar.ogg", -2.0, 1.2)
	shake(0.8)
	objective(tr("BOSS_RIFT_FUSES") % fuses_in)
	if fuses_in >= 4:
		_final_escape()


func _final_escape() -> void:
	phase = 3
	objective(tr("BOSS_RIFT_ESCAPE"))
	raise_panel(_exit_panel, 3.0, 0.8)
	rift.scale = Vector3.ONE
	rift.height = 6.0
	rift.position.y = 2.4
	lamps_off(0.0)
	for l in lamps:
		if randf() < 0.4:
			l.switch_on(randf())
			l.broken = true


# ------------------------------------------------------------------ трещины с руками

func _update_cracks(delta: float, pp: Vector3) -> void:
	_crack_t -= delta
	if _crack_t <= 0.0:
		_crack_t = 2.4 if phase == 2 else 1.4
		var off := Vector3(randf_range(-1.2, 1.2), 0, randf_range(-1.2, 1.2))
		_spawn_crack(Vector3(pp.x, 0.02, pp.z) + off)
	for c in _cracks.duplicate():
		c["t"] += delta
		var mi: MeshInstance3D = c["node"]
		var mat := mi.material_override as StandardMaterial3D
		var k := clampf(c["t"] / 1.3, 0.0, 1.0)
		mat.albedo_color = Color(1.0, 0.1, 0.05, 0.25 + 0.6 * k)
		mat.emission_energy_multiplier = 1.0 + k * 4.0
		if c["t"] >= 1.3 and not c.get("burst", false):
			c["burst"] = true
			_burst(c)
		if c["t"] > 2.0:
			mi.queue_free()
			_cracks.erase(c)


func _spawn_crack(pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(3.0, 3.0)
	mi.mesh = q
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = preload("res://assets/monsters/crack.png")
	mat.albedo_color = Color(1, 0.1, 0.05, 0.2)
	mat.emission_enabled = true
	mat.emission = Color(1, 0.15, 0.05)
	mat.emission_texture = preload("res://assets/monsters/crack.png")
	mi.material_override = mat
	mi.position = pos
	mi.rotation.y = randf() * TAU
	add_child(mi)
	_cracks.append({"node": mi, "t": 0.0, "pos": pos})
	Audio.play_3d("mon_rift_crack", global_transform * pos, self, -2.0, randf_range(0.8, 1.1), 20.0)


func _burst(c: Dictionary) -> void:
	var pos: Vector3 = c["pos"]
	Audio.play_3d("mon_rift_hands", global_transform * pos, self, 4.0, 1.0, 25.0)
	var hands := Monster.new()
	hands.id = "rift"
	hands.height = 2.6
	hands.position = pos + Vector3(0, 1.2, 0)
	add_child(hands)
	hands.visual.play("attack")
	hands.visual.light.light_energy = 2.0
	get_tree().create_timer(0.5).timeout.connect(func(): if is_instance_valid(hands): hands.vanish(0.4))
	var pp := player_pos()
	if Vector2(pp.x - pos.x, pp.z - pos.z).length() < 1.4 and not player.hidden:
		Game.set_health(Game.health - 40.0)
		Audio.play_2d("el_hurt", 0.0)
		shake(1.0)
		if Game.health <= 0.0:
			die("rift")
