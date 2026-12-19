class_name RiftBoss
extends BossArena
## ФИНАЛЬНЫЙ БОСС — ПРОРЕХА. Один бой на всю комнату, три части:
##   1 — погоня по коридору: Прореха цепляется руками за стены и гасит за
##       собой лампы, руки бьют из стен (фиолетовые полосы). На развилках
##       открыта дверь со знаком; вторая гаснет, третий знак перескакивает;
##   2 — зал с четырьмя колоннами: вставь 4 предохранителя. Каждый бьёт
##       Прореху током, и она добавляет новую атаку: трещины под ногами,
##       волна трещин, притяжение (прячься за колонну), кольцо и темнота;
##   3 — побег по рушащемуся коридору к свету.

const CW := 2.6           ## Полуширина коридора.
const CH := 3.0
const C_LEN := 78.0
const JUNCTIONS := [-20.0, -40.0, -60.0]
const DOOR_X := [-1.7, 0.0, 1.7]
const R_X := 12.0
const R_ZF := -78.0
const R_ZB := -104.0
const R_H := 5.0
const EXIT_Z := -91.0
const E_W := 1.8          ## Полуширина коридора побега.
const E_LEN := 48.0
const PILLARS := [Vector3(-5.0, 0, -85.5), Vector3(5.0, 0, -85.5), Vector3(-5.0, 0, -96.5), Vector3(5.0, 0, -96.5)]
const PLACES := [Vector3(0, 2.5, -102.6), Vector3(10.4, 2.5, -91), Vector3(0, 2.5, -102.6), Vector3(-10.4, 2.5, -91)]
const SOCKETS := [Vector3(-11.85, 0.95, -84.0), Vector3(-11.85, 0.95, -98.0), Vector3(11.85, 0.95, -84.0), Vector3(11.85, 0.95, -98.0)]
const FUSES := [Vector3(-7, 0, -89), Vector3(7.5, 0, -100), Vector3(-7.5, 0, -101), Vector3(8, 0, -82)]

var rift: RiftTear
var phase := 0
var fuses_in := 0
var _panels: Array = []      # [{node, j, i, opened}]
var _good: Array = []        # номер верной двери на каждой развилке
var _sigils: Array = []
var _jumped := false
var _back_gate: StaticBody3D
var _exit_panel: StaticBody3D
var _sockets: Array = []
var _socket_done: Array = [false, false, false, false]
var _fuse_nodes: Array = []
var _carrier: Array = [0, 0, 0, 0]       # кто несёт предохранитель (0 — лежит, -1 — вставлен)
var _zone_s := 0.0           ## Путь Прорехи во время погони.
var _s_net := 0.0
var _wait := 0.0
var _stun := 0.0
var _atk_t := 3.0
var _combo := 0
var _pull := 0.0
var _hit_t := 0.0
var _time := 0.0
var _cracks: Array = []


func build() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = Game.run_seed + 498
	for j in 3:
		_good.append(rng.randi_range(0, 2))
	var geo := GeoBuilder.new()
	# коридор погони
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
	for jz in JUNCTIONS:
		var holes := []
		for x in DOOR_X:
			holes.append([x, 1.1, 2.3])
		geo.wall_x_with_holes("wall", -CW, CW, jz, CH, 1.0, holes)
		geo.wall_x_with_holes("wall", -CW, CW, jz - 0.2, CH, -1.0, holes)
		_wall_colliders_x(geo, -CW, CW, jz - 0.1, CH, holes)
		for x in DOOR_X:
			geo.box("trim", Vector3(x - 0.6, 1.17, jz + 0.02), Vector3(0.1, 2.34, 0.1))
			geo.box("trim", Vector3(x + 0.6, 1.17, jz + 0.02), Vector3(0.1, 2.34, 0.1))
	# зал
	build_hall(geo, -R_X, R_X, R_ZF, R_ZB, R_H, [[0.0, CW * 2.0, CH]], [], [], [[EXIT_Z, E_W * 2.0, CH]])
	for p in PILLARS:
		pillar(geo, p.x, p.z, 1.7, R_H)
		geo.box("trim", Vector3(p.x, 0.18, p.z), Vector3(1.95, 0.36, 1.95), true)
	# коридор побега (на восток)
	var x1 := R_X + E_LEN
	var mid := R_X + E_LEN * 0.5
	geo.flat("carpet", R_X, EXIT_Z - E_W, x1, EXIT_Z + E_W, 0.0, true)
	geo.flat("ceiling", R_X, EXIT_Z - E_W, x1, EXIT_Z + E_W, CH, false)
	geo.wall("wall", Vector2(R_X, EXIT_Z - E_W), Vector2(x1, EXIT_Z - E_W), 0.0, CH, Vector3.BACK)
	geo.wall("wall", Vector2(R_X, EXIT_Z + E_W), Vector2(x1, EXIT_Z + E_W), 0.0, CH, Vector3.FORWARD)
	geo.collider(Vector3(mid, CH * 0.5, EXIT_Z - E_W - 0.1), Vector3(E_LEN, CH, 0.2))
	geo.collider(Vector3(mid, CH * 0.5, EXIT_Z + E_W + 0.1), Vector3(E_LEN, CH, 0.2))
	geo.collider(Vector3(mid, -0.1, EXIT_Z), Vector3(E_LEN, 0.2, E_W * 2.0 + 0.4))
	geo.collider(Vector3(mid, CH + 0.1, EXIT_Z), Vector3(E_LEN, 0.2, E_W * 2.0 + 0.4))
	geo.collider(Vector3(x1 + 0.1, CH * 0.5, EXIT_Z), Vector3(0.2, CH, E_W * 2.0))
	geo.commit(self, mats, true)
	add_lamps(-CW, CW, 2.0, -C_LEN, CH, 4.0, 1)
	add_lamps(-R_X, R_X, R_ZF, R_ZB, R_H, 5.0, 1)
	add_lamps(R_X + 2.0, x1 - 6.0, EXIT_Z + 2.0, EXIT_Z - 2.0, CH, 4.0, 1)
	_build_light(x1)
	_build_doors()
	_build_sockets()
	_back_gate = make_panel(Vector3(0, CH * 1.5 + 0.2, R_ZF + 0.2), Vector3(CW * 2.0, CH, 0.2), Color(0.1, 0.08, 0.08))
	_exit_panel = make_panel(Vector3(R_X + 0.05, CH * 0.5, EXIT_Z), Vector3(0.16, CH, E_W * 2.0), Color(0.15, 0.1, 0.12))
	rift = RiftTear.new()
	rift.position = Vector3(0, 1.6, 3.6)
	rift.size = 4.6
	add_child(rift)
	rift.setup(self)
	trigger(Vector3(0, 1.5, R_ZF - 3.0), Vector3(CW * 2.0 + 3.0, 3.0, 3.0), func(): if phase == 1 and me_alive(): cast("room"))
	trigger(Vector3(x1 - 2.0, 1.2, EXIT_Z), Vector3(2.0, 2.4, E_W * 2.0), func(): if phase == 3 and me_alive(): win())


## Белый выход в конце.
func _build_light(x1: float) -> void:
	var wall := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(E_W * 2.0, CH)
	wall.mesh = q
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.97, 0.9) * 2.0
	wall.material_override = m
	wall.position = Vector3(x1 - 0.03, CH * 0.5, EXIT_Z)
	wall.rotation.y = -PI * 0.5
	add_child(wall)
	var l := OmniLight3D.new()
	l.light_color = Color(1, 0.97, 0.9)
	l.light_energy = 7.0
	l.omni_range = 16.0
	l.position = Vector3(x1 - 1.0, 1.5, EXIT_Z)
	add_child(l)


func _build_doors() -> void:
	for j in 3:
		for i in 3:
			var p := make_panel(Vector3(DOOR_X[i], 1.15, JUNCTIONS[j] - 0.1), Vector3(1.08, 2.3, 0.1), Color(0.2, 0.14, 0.1))
			var knob := simple_mesh(Vector3(0.07, 0.07, 0.07), Color(0.8, 0.6, 0.25))
			knob.position = Vector3(0.4, -0.1, 0.08)
			p.add_child(knob)
			_panels.append({"node": p, "j": j, "i": i, "opened": false})
		var s := Label3D.new()
		s.text = "◉"
		s.font_size = 110
		s.modulate = Color(0.5, 1.0, 0.6)
		s.outline_size = 0
		s.position = Vector3(DOOR_X[_good[j]], 2.66, JUNCTIONS[j] + 0.06)
		s.shaded = false
		add_child(s)
		var g := OmniLight3D.new()
		g.light_color = Color(0.4, 1.0, 0.5)
		g.light_energy = 1.2
		g.omni_range = 2.4
		g.position.z = 0.4
		s.add_child(g)
		_sigils.append(s)


func _build_sockets() -> void:
	for k in 4:
		var sp: Vector3 = SOCKETS[k]
		var dir := 1.0 if sp.x < 0.0 else -1.0
		var s := BossArena.Interactable.new()
		var box := Node3D.new()
		var plate := simple_mesh(Vector3(0.24, 0.95, 0.8), Color(0.3, 0.31, 0.33))
		box.add_child(plate)
		var slot := simple_mesh(Vector3(0.06, 0.36, 0.2), Color(0.05, 0.05, 0.05))
		slot.position = Vector3(dir * 0.12, 0.48, 0)
		box.add_child(slot)
		s.setup(Vector3(0.5, 1.0, 0.9), box)
		var pipe := simple_mesh(Vector3(0.09, R_H - 1.9, 0.09), Color(0.25, 0.25, 0.27))
		pipe.position = Vector3(0, 0.95 + (R_H - 1.9) * 0.5, 0)
		s.add_child(pipe)
		var led := simple_mesh(Vector3(0.10, 0.10, 0.10), Color(1.0, 0.1, 0.1), 4.0)
		led.position = Vector3(dir * 0.14, 0.82, 0)
		s.add_child(led)
		var gl := OmniLight3D.new()
		gl.light_color = Color(1.0, 0.15, 0.1)
		gl.light_energy = 0.8
		gl.omni_range = 3.0
		gl.position = Vector3(dir * 0.6, 0.8, 0)
		s.add_child(gl)
		s.set_meta("led", led)
		s.set_meta("glow", gl)
		s.position = sp
		s.prompt = "ACT_INSERT_FUSE"
		s.enabled = false
		s.on_use = func(_s): _ask_put(k)
		add_child(s)
		_sockets.append(s)
		var f := BossArena.Interactable.new()
		var m := Node3D.new()
		m.add_child(simple_mesh(Vector3(0.15, 0.34, 0.15), Color(1.0, 0.75, 0.25), 1.6, "cyl"))
		for y in [0.0, 0.30]:
			var c := simple_mesh(Vector3(0.18, 0.07, 0.18), Color(0.7, 0.7, 0.72), 0.0, "cyl")
			c.position.y += y
			m.add_child(c)
		f.setup(Vector3(0.6, 0.6, 0.6), m)
		var fl := OmniLight3D.new()
		fl.light_color = Color(1.0, 0.8, 0.3)
		fl.light_energy = 1.6
		fl.omni_range = 3.5
		fl.position.y = 0.6
		f.add_child(fl)
		f.position = FUSES[k]
		f.prompt = "ACT_TAKE_FUSE"
		f.enabled = false
		f.on_use = func(_f): _ask_take(k)
		add_child(f)
		_fuse_nodes.append(f)


func spawn_transform() -> Transform3D:
	return global_transform * Transform3D(Basis.IDENTITY, Vector3(0, 0.05, -2.5))


func start() -> void:
	super.start()
	phase = 1
	_wait = 1.2
	_zone_s = 0.0
	objective(tr("BOSS_RIFT_CHASE"))
	Audio.music("boss_final" if ResourceLoader.exists("res://assets/audio/music/boss_final.ogg") else "danger", 0.5)
	Audio.play_2d("res://assets/audio/sfx/mon_rift_roar.ogg", 2.0)
	rift.open_to(1.0, 0.9)
	rift.grip = "corridor"
	shake(0.9)
	if Net.active and not authority():
		Net.send_to(Net.leader_id(), "bf", {"e": "hi"})


# ------------------------------------------------------------------ общий бой

func tick_state() -> Dictionary:
	return {"s": _zone_s}


func apply_tick(d: Dictionary) -> void:
	_s_net = float(d.get("s", _zone_s))


func snapshot() -> Dictionary:
	var pos := []
	for f in _fuse_nodes:
		pos.append(f.position)
	return {"p": phase, "d": _socket_done, "c": _carrier, "f": pos, "j": _jumped, "g": _good}


func apply_snapshot(d: Dictionary) -> void:
	if bool(d.get("j", false)) and not _jumped:
		_sig_jump(int(d["g"][2]))
	if int(d.get("p", 1)) >= 2 and phase == 1:
		_enter_room()
	if phase >= 2:
		var done: Array = d.get("d", [])
		for k in done.size():
			if done[k] and not _socket_done[k]:
				_mark_socket(k)
				fuses_in += 1
		_carrier = (d.get("c", _carrier) as Array).duplicate()
		for k in 4:
			_fuse_nodes[k].position = d["f"][k]
		_refresh_fuses()
	if int(d.get("p", 1)) >= 3 and phase == 2:
		_final_escape()


## Лидер проверяет просьбу игрока и рассылает решение.
func _judge(from: int, ev: String, d: Dictionary) -> void:
	if not authority() or phase != 2 or not ev in ["take", "drop", "put"]:
		return
	var k := int(d.get("k", -1))
	if k < 0 or k > 3:
		return
	d["id"] = from
	match ev:
		"take":
			if _carrier[k] != 0 or _carrier.has(from):
				return
		"drop":
			if _carrier[k] != from:
				return
		"put":
			var s := int(d.get("s", -1))
			if _carrier[k] != from or s < 0 or s > 3 or _socket_done[s]:
				return
	cast(ev, d)


func on_event(from: int, ev: String, d: Dictionary) -> void:
	var who := int(d.get("id", from))
	match ev:
		"ask":
			_judge(from, str(d.get("e", "")), d.get("d", {}))
		"room":
			if phase == 1:
				_enter_room()
		"sig":
			_sig_jump(int(d.get("i", 0)))
		"wall":
			_wall_hand(float(d.get("z", 0.0)), float(d.get("x", 1.0)))
		"crack":
			for q in d.get("l", []):
				_spawn_crack(q[0], float(q[1]), float(q[2]))
		"pull":
			_start_pull(float(d.get("t", 3.5)))
		"bite":
			_zone_s = maxf(_zone_s - 5.0, 0.0)
			rift.flinch(0.6)
		"take":
			var k := int(d.get("k", 0))
			if _carrier[k] == 0:
				_carrier[k] = who
				Audio.play_3d("el_pickup", to_global(_fuse_nodes[k].position), self, 0.0)
				_refresh_fuses()
		"drop":
			var k2 := int(d.get("k", 0))
			if _carrier[k2] > 0:
				_carrier[k2] = 0
				_fuse_nodes[k2].position = d.get("p", FUSES[k2])
				_refresh_fuses()
		"put":
			var k3 := int(d.get("k", 0))
			var s := int(d.get("s", 0))
			if _carrier[k3] == who and not _socket_done[s]:
				_carrier[k3] = -1
				_fuse_set(s)


func carrying() -> int:
	return _carrier.find(my_id())


func _ask_take(k: int) -> void:
	if active and me_alive() and carrying() < 0 and _carrier[k] == 0:
		ask("take", {"k": k})


func _ask_put(s: int) -> void:
	var k := carrying()
	if active and me_alive() and k >= 0 and not _socket_done[s]:
		ask("put", {"k": k, "s": s})


func _drop_spot(p: Vector3) -> Vector3:
	return Vector3(clampf(p.x, -R_X + 1.0, R_X - 1.0), 0, clampf(p.z, R_ZB + 1.0, R_ZF - 1.0))


## Что видно и что можно нажать: предохранители и щитки.
func _refresh_fuses() -> void:
	var mine := carrying()
	for k in 4:
		var f: BossArena.Interactable = _fuse_nodes[k]
		f.visible = _carrier[k] == 0
		f.enabled = phase == 2 and _carrier[k] == 0 and mine < 0
		f.collision_layer = 2 if f.visible else 0
		var s: BossArena.Interactable = _sockets[k]
		s.enabled = phase == 2 and mine >= 0 and not _socket_done[k]
		var gl := s.get_meta("glow") as OmniLight3D
		if not _socket_done[k]:
			gl.light_color = Color(0.4, 1.0, 0.45) if mine >= 0 else Color(1.0, 0.15, 0.1)
			gl.light_energy = 3.0 if mine >= 0 else 0.8
			gl.omni_range = 5.0 if mine >= 0 else 3.0
	if phase == 2:
		objective(tr("BOSS_RIFT_CARRY") if mine >= 0 else tr("BOSS_RIFT_FUSES") % fuses_in)


func _mark_socket(s: int) -> void:
	_socket_done[s] = true
	var mat := (_sockets[s].get_meta("led") as MeshInstance3D).material_override as StandardMaterial3D
	mat.albedo_color = Color(0.2, 1.0, 0.3)
	mat.emission = Color(0.2, 1.0, 0.3)
	var gl := _sockets[s].get_meta("glow") as OmniLight3D
	gl.light_color = Color(0.5, 0.8, 1.0)
	gl.light_energy = 1.6


## Предохранитель вставлен: ток бьёт в Прореху, у игроков есть передышка.
func _fuse_set(s: int) -> void:
	_mark_socket(s)
	fuses_in += 1
	_stun = 4.2
	_atk_t = 1.2
	_pull = 0.0
	var from: Vector3 = SOCKETS[s] + Vector3(0.3 if SOCKETS[s].x < 0 else -0.3, 3.5, 0)
	Audio.play_3d("el_fuse_insert", to_global(from), self, 4.0)
	after(0.35, func():
		arc(from, rift.position, 0.9)
		Audio.play_3d("pz_spark", to_global(rift.position), self, 8.0, 0.7, 60.0)
		Audio.play_3d("lowFrequency_explosion_000", to_global(rift.position), self, 4.0, 1.2, 60.0)
		Audio.play_2d("res://assets/audio/sfx/mon_rift_roar.ogg", 0.0, 1.15)
		burst(rift.position, Color(0.8, 0.6, 1.0), 70, 7.0, 0.05, true)
		rift.flinch(1.0)
		shake(1.0))
	heal(15.0)
	_refresh_fuses()
	if fuses_in >= 4:
		after(2.2, _final_escape)
	else:
		after(2.6, func():
			if phase == 2:
				rift.move_to(PLACES[fuses_in])
				hint(tr("BOSS_RIFT_P%d" % fuses_in), 4.5))


## Электрическая дуга между двумя точками.
func arc(a: Vector3, b: Vector3, time: float) -> void:
	var mi := MeshInstance3D.new()
	var im := ImmediateMesh.new()
	mi.mesh = im
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(0.85, 0.8, 1.0) * 2.5
	mi.material_override = m
	mi.extra_cull_margin = 40.0
	add_child(mi)
	var draw := func():
		im.clear_surfaces()
		im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		for strand in 3:
			var prev := a
			for i in range(1, 13):
				var t := i / 12.0
				var amp := sin(t * PI) * 0.7
				var p := a.lerp(b, t) + Vector3(randf_range(-amp, amp), randf_range(-amp, amp), randf_range(-amp, amp))
				var w := 0.035 if strand == 0 else 0.014
				for off in [Vector3(0, w, 0), Vector3(w, 0, 0), Vector3(0, 0, w)]:
					for v in [prev - off, prev + off, p + off, prev - off, p + off, p - off]:
						im.surface_add_vertex(v)
				prev = p
		im.surface_end()
	draw.call()
	var light := OmniLight3D.new()
	light.light_color = Color(0.7, 0.65, 1.0)
	light.light_energy = 5.0
	light.omni_range = 12.0
	light.position = b + Vector3(0, 0, 1)
	mi.add_child(light)
	var tw := mi.create_tween()
	var steps := 1 if Settings.calm() else 9
	for i in steps:
		if i > 0:
			tw.tween_callback(draw)
		tw.tween_interval(time / steps)
	tw.tween_property(light, "light_energy", 0.0, 0.25)
	tw.tween_callback(mi.queue_free)


# ------------------------------------------------------------------ каждый кадр

func _process(delta: float) -> void:
	super._process(delta)
	_time += delta
	if not active or player == null:
		return
	_stun = maxf(_stun - delta, 0.0)
	_wait = maxf(_wait - delta, 0.0)
	_hit_t = maxf(_hit_t - delta, 0.0)
	var pp := player_pos()
	rift.look_to = pp + Vector3(0, 1.2, 0)
	match phase:
		1:
			_update_doors(pp)
			_update_sigils()
			_chase(delta, func(p: Vector3): return 4.0 - p.z, C_LEN - 1.0)
			rift.place(Vector3(clampf(rift.position.x + (clampf(pp.x, -0.8, 0.8) - rift.position.x) * delta, -1.0, 1.0), 1.55, 3.6 - _zone_s))
			_kill_lamps(func(l: Node3D): return l.position.z > rift.position.z - 1.0)
			_bite(pp)
			if authority():
				_think_corridor(delta)
		2:
			_update_room(delta, pp)
		3:
			_chase(delta, _escape_s, _escape_len())
			rift.place(_escape_at(_zone_s))
			rift.grip = "escape" if rift.position.x > R_X else "room"
			_kill_lamps(func(l: Node3D): return l.position.x > R_X and l.position.x < rift.position.x + 1.5)
			_bite(pp)
			if _wait <= 0.0:
				shake(0.22)
				if authority():
					_think_escape(delta)
	_update_cracks(delta)


## Прореха ползёт по пути: далеко — быстрее, рядом — чуть медленнее бега.
func _chase(delta: float, measure: Callable, limit: float) -> void:
	if _wait > 0.0:
		return
	if authority():
		var gap := 1000.0
		for p in players().values():
			var g: float = measure.call(p) - _zone_s
			if absf(g) < absf(gap):
				gap = g
		if gap < 999.0:
			_zone_s = clampf(_zone_s + chase_speed(gap, 2.3, 5.4) * delta, 0.0, limit)
	else:
		_zone_s = lerpf(_zone_s, _s_net, 1.0 - exp(-8.0 * delta))


func _bite(pp: Vector3) -> void:
	var d := Vector2(pp.x - rift.position.x, pp.z - rift.position.z).length()
	bar(tr("MONSTER_RIFT"), clampf(1.0 - d / 16.0, 0.0, 1.0), Color(0.75, 0.4, 1.0))
	if d < 10.0:
		shake(0.3 * (1.0 - d / 10.0))
	if d < 1.7 and _wait <= 0.0 and _hit_t <= 0.0:
		_hit_t = 1.4
		var push := Vector3(0, 0, -9.0) if phase == 1 else Vector3(9.0, 0, 0)
		if hurt(45.0, push, "rift"):
			Audio.play_2d("mon_rift_hands", 2.0)
			cast("bite")


func _kill_lamps(dead: Callable) -> void:
	for l in lamps:
		if not l.has_meta("burst") and dead.call(l):
			l.set_meta("burst", true)
			l.switch_off()
			burst(l.position, Color(0.8, 0.7, 1.0), 14, 2.5, 0.03, true)
			Audio.play_3d("pz_spark", l.global_position, self, -2.0, randf_range(0.8, 1.1), 20.0)


# ------------------------------------------------------------------ часть 1: коридор

func _update_doors(pp: Vector3) -> void:
	var ps := players().values()
	for p in _panels:
		var n: StaticBody3D = p["node"]
		if p["opened"]:
			continue
		var good: bool = _good[p["j"]] == p["i"]
		var d := INF
		for q in ps:
			d = minf(d, Vector2(n.position.x - q.x, n.position.z - q.z).length())
		if good and d < 2.4:
			p["opened"] = true
			raise_panel(n, 2.6, 0.3)
		elif not good and Vector2(n.position.x - pp.x, n.position.z - pp.z).length() < 1.2 and not n.has_meta("rattled"):
			n.set_meta("rattled", true)
			Audio.play_3d("el_drawer_locked", n.global_position, self, 4.0, 0.7)
			var x := n.position.x
			var tw := create_tween()
			for i in 4:
				tw.tween_property(n, "position:x", x + 0.04, 0.04)
				tw.tween_property(n, "position:x", x - 0.04, 0.04)
			tw.tween_property(n, "position:x", x, 0.04)
			tw.tween_callback(func(): n.remove_meta("rattled"))


## Второй знак то гаснет, то горит; третий перескакивает, когда подбежишь.
func _update_sigils() -> void:
	var cycle := fmod(_time, 1.6)
	_sigils[1].visible = cycle < 0.75
	if _jumped or not authority():
		return
	for p in players().values():
		if p.z < JUNCTIONS[2] + 10.0 and p.z > JUNCTIONS[2]:
			cast("sig", {"i": (_good[2] + randi_range(1, 2)) % 3})
			return


func _sig_jump(i: int) -> void:
	if _jumped:
		return
	_jumped = true
	_good[2] = i
	var s: Label3D = _sigils[2]
	Audio.play_3d("glitch_002", s.global_position, self, 4.0, 0.8, 30.0)
	s.modulate = Color(1.0, 0.3, 0.3)
	var tw := create_tween()
	tw.tween_property(s, "position:x", DOOR_X[i], 0.35).set_trans(Tween.TRANS_BACK)
	tw.tween_callback(func(): s.modulate = Color(0.5, 1.0, 0.6))


func _think_corridor(delta: float) -> void:
	_atk_t -= delta
	if _atk_t > 0.0 or _wait > 0.0:
		return
	_atk_t = randf_range(2.0, 2.8)
	var p = random_player()
	if p == null:
		return
	var z: float = p.z - randf_range(3.6, 5.6)
	for jz in JUNCTIONS:
		if absf(z - jz) < 2.0:
			return       # у дверей и так тесно
	if z > R_ZF + 4.0:
		cast("wall", {"z": z, "x": -1.0 if randf() < 0.5 else 1.0})


## Рука бьёт из стены на полкоридора. Вторая половина безопасна.
func _wall_hand(z: float, side: float) -> void:
	warn(Vector3(side * CW * 0.5, 0, z), Vector2(CW - 0.1, 1.5), 0.95, false, Color(0.65, 0.25, 1.0))
	Audio.play_3d("mon_rift_crack", to_global(Vector3(side * CW, 1.4, z)), self, 2.0, 1.1, 20.0)
	after(0.95, func():
		var a := rift.spare_arm()
		a.base = Vector3(side * (CW + 0.3), 1.5, z)
		a.tip = a.base
		a.bend = Vector3(0, 0.3, 0)
		a.point = Vector3(-side, 0, 0)
		a.palm = Vector3(0, -0.3, 1)
		a.hand_scale = 1.15
		a.show()
		Audio.play_3d("mon_rift_hands", to_global(a.base), self, 4.0, 1.2, 25.0)
		var tw := a.motion()
		tw.tween_property(a, "tip", Vector3(side * 0.9, 1.15, z), 0.12)
		tw.parallel().tween_property(a, "curl", 0.9, 0.3)
		tw.tween_interval(0.4)
		tw.tween_property(a, "tip", a.base, 0.35)
		tw.tween_callback(a.queue_free)
		var pp := player_pos()
		if absf(pp.z - z) < 0.95 and pp.x * side > 0.1:
			hurt(20.0, Vector3(-side * 5.0, 0, 0), "rift"))


# ------------------------------------------------------------------ часть 2: зал

func _enter_room() -> void:
	phase = 2
	_stun = 2.0
	_atk_t = 2.0
	create_tween().tween_property(_back_gate, "position:y", CH * 0.5, 0.3)
	Audio.play_3d("el_door_slam_distant", _back_gate.global_position, self, 6.0, 0.7)
	shake(1.0)
	rift.grip = "room"
	rift.size = 7.0
	rift.warp(PLACES[0])
	bar_parts(4)
	# Отставшие напарники не остаются за упавшими воротами.
	if me_alive() and player_pos().z > R_ZF - 0.5:
		player.global_position = to_global(Vector3(randf_range(-1.5, 1.5), 0.05, R_ZF - 2.2))
		player.velocity = Vector3.ZERO
	if me_alive():
		player.stamina = player.max_stamina
		player.is_exhausted = false
	heal(20.0)
	_refresh_fuses()
	hint(tr("BOSS_RIFT_P0"), 4.5)


func _update_room(delta: float, pp: Vector3) -> void:
	bar(tr("MONSTER_RIFT"), 1.0 - fuses_in / 4.0, Color(0.75, 0.4, 1.0))
	# Прореху нельзя трогать.
	var away := pp - rift.position
	away.y = 0.0
	if away.length() < 2.3 and _stun <= 0.0 and rift.solid():
		if hurt(30.0, away.normalized() * 10.0, "rift"):
			_lose_fuse(pp)
	if _pull > 0.0:
		_pull -= delta
		rift.suck = 1.0
		if _pull <= 0.0:
			rift.suck = 0.0
	if not authority():
		return
	_return_lost()
	if _stun > 0.0:
		return
	_atk_t -= delta
	if _atk_t <= 0.0:
		_attack()


## Притяжение: за колонной не тянет.
func _physics_process(delta: float) -> void:
	if _pull <= 0.0 or phase != 2 or not active or not me_alive() or _sheltered():
		return
	var to := rift.position - player_pos()
	to.y = 0.0
	if _pull < 3.0:
		player.velocity += global_basis * to.normalized() * 31.0 * delta


func _sheltered() -> bool:
	var q := PhysicsRayQueryParameters3D.create(player.global_position + Vector3(0, 1.0, 0), to_global(Vector3(rift.position.x, 1.0, rift.position.z)), 1)
	q.exclude = [player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return false
	var p := to_local(hit["position"])
	return absf(p.x) < R_X - 1.2 and p.z > R_ZB + 1.2


func _attack() -> void:
	_combo += 1
	var t = random_player()
	if t == null:
		return
	var p := Vector3(t.x, 0, t.z)
	# С каждым предохранителем добавляется новая атака.
	var kind := _combo % (fuses_in + 1)
	match kind:
		1:   # волна трещин от Прорехи к игроку
			var from := Vector3(rift.position.x, 0, rift.position.z)
			var dir := (p - from).normalized()
			var l := []
			for i in 7:
				l.append([_in_room(from + dir * (2.6 + i * 2.5)), 1.5, 0.9 + i * 0.16])
			cast("crack", {"l": l})
			_atk_t = 2.6
		2:
			cast("pull", {"t": 4.2})
			_atk_t = 5.4
		3:   # кольцо: один просвет
			var gap := randf() * TAU
			var l2 := [[p, 1.4, 1.5]]
			for i in 7:
				l2.append([_in_room(p + Vector3(cos(gap + (i + 1) * TAU / 8.0), 0, sin(gap + (i + 1) * TAU / 8.0)) * 2.9), 1.35, 1.5])
			cast("crack", {"l": l2})
			_atk_t = 3.2
		_:   # трещины под ногами
			var v := Vector3.ZERO
			if me_alive() and p.distance_to(Vector3(player_pos().x, 0, player_pos().z)) < 0.1:
				v = Vector3(player.velocity.x, 0, player.velocity.z) * 0.8
			cast("crack", {"l": [[p, 1.5, 1.15], [_in_room(p + v + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))), 1.5, 1.45]]})
			_atk_t = 2.1


func _in_room(p: Vector3) -> Vector3:
	return Vector3(clampf(p.x, -R_X + 1.0, R_X - 1.0), 0, clampf(p.z, R_ZB + 1.0, R_ZF - 1.0))


func _start_pull(t: float) -> void:
	_pull = t
	hint(tr("BOSS_RIFT_PULL"), t)
	Audio.play_2d("res://assets/audio/v2/oneshots/wind_gust_2.ogg", 4.0, 0.8)
	Audio.play_3d("mon_rift_roar", to_global(rift.position), self, 2.0, 0.7, 60.0)
	shake(0.5)


func _lose_fuse(pp: Vector3) -> void:
	var k := carrying()
	if k >= 0 and phase == 2:
		ask("drop", {"k": k, "p": _drop_spot(pp + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)))})
		hint(tr("BOSS_RIFT_DROP"), 2.5)


## Носитель погиб или вышел: предохранитель возвращается на пол.
func _return_lost() -> void:
	var alive := players()
	for k in 4:
		if _carrier[k] > 0 and not alive.has(_carrier[k]):
			cast("drop", {"k": k, "p": FUSES[k]})


# ------------------------------------------------------------------ часть 3: побег

func _escape_at(s: float) -> Vector3:
	return Vector3(PLACES[3].x + s, 1.7, EXIT_Z)


func _escape_s(p: Vector3) -> float:
	return p.x - PLACES[3].x


func _escape_len() -> float:
	return R_X + E_LEN - 7.0 - PLACES[3].x


func _final_escape() -> void:
	if phase == 3 or _over:
		return
	phase = 3
	_wait = 3.0
	_zone_s = 0.0
	_s_net = 0.0
	_atk_t = 1.0
	_pull = 0.0
	bar_parts(0)
	objective(tr("BOSS_RIFT_ESCAPE"))
	_refresh_fuses()
	objective(tr("BOSS_RIFT_ESCAPE"))
	raise_panel(_exit_panel, CH + 0.1, 0.8)
	rift.size = 5.0
	rift.suck = 0.0
	rift.warp(_escape_at(0.0))
	if me_alive():
		player.stamina = player.max_stamina
		player.is_exhausted = false
	Audio.play_2d("res://assets/audio/sfx/mon_rift_roar.ogg", 4.0, 0.8)
	shake(1.4)
	for l in lamps:
		if l.position.x < R_X:
			if randf() < 0.6:
				l.switch_off()
			else:
				l.broken = true


func _think_escape(delta: float) -> void:
	_atk_t -= delta
	if _atk_t > 0.0:
		return
	_atk_t = randf_range(1.2, 1.7)
	var p = random_player()
	if p == null:
		return
	var x: float = p.x + randf_range(3.8, 5.4)
	if x < R_X + 1.5 or x > R_X + E_LEN - 7.0:
		if p.x < R_X - 2.0:
			cast("crack", {"l": [[_in_room(Vector3(p.x + 2.5, 0, p.z)), 1.5, 1.2]]})
		return
	cast("crack", {"l": [[Vector3(x, 0, EXIT_Z + (0.95 if randf() < 0.5 else -0.95)), 0.95, 1.0]]})


# ------------------------------------------------------------------ трещины с руками

func _spawn_crack(pos: Vector3, radius: float, time: float) -> void:
	var mi := MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2.ONE * radius * 2.3
	mi.mesh = q
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = preload("res://assets/monsters/crack.png")
	mat.albedo_color = Color(1, 0.1, 0.05, 0.2)
	mi.material_override = mat
	mi.position = Vector3(pos.x, 0.025, pos.z)
	mi.rotation.y = fmod(pos.x * 7.3 + pos.z * 3.1, TAU)
	add_child(mi)
	warn(pos, Vector2.ONE * radius * 2.0, time)
	_cracks.append({"node": mi, "t": 0.0, "pos": pos, "r": radius, "end": time, "burst": false})
	Audio.play_3d("mon_rift_crack", to_global(pos), self, -3.0, randf_range(0.8, 1.1), 20.0)


func _update_cracks(_delta: float) -> void:
	for c in _cracks.duplicate():
		c["t"] += _delta
		var mat := (c["node"] as MeshInstance3D).material_override as StandardMaterial3D
		var k := clampf(c["t"] / c["end"], 0.0, 1.0)
		mat.albedo_color = Color(1.0 + k, 0.15, 0.08, 0.3 + 0.7 * k)
		if k >= 1.0 and not c["burst"]:
			c["burst"] = true
			_erupt(c["pos"], c["r"])
		if c["t"] > c["end"] + 0.9:
			c["node"].queue_free()
			_cracks.erase(c)


## Из трещины вырываются три руки.
func _erupt(pos: Vector3, r: float) -> void:
	var at := to_global(pos)
	Audio.play_3d("mon_rift_hands", at, self, 3.0, randf_range(0.9, 1.15), 25.0)
	burst(pos + Vector3(0, 0.1, 0), Color(0.16, 0.12, 0.18), 26, 4.5, 0.10)
	for i in 3:
		var ang := i * TAU / 3.0 + pos.x
		var out := Vector3(cos(ang), 0, sin(ang))
		var a := rift.spare_arm()
		a.base = pos + out * 0.2 + Vector3(0, -0.7, 0)
		a.tip = a.base
		a.bend = out * 0.5
		a.point = Vector3(0, 1, 0)
		a.palm = -out
		a.hand_scale = 0.75
		a.thick = 0.36
		a.curl = 0.0
		a.show()
		var tw := a.motion()
		tw.tween_property(a, "tip", pos + out * r * 0.55 + Vector3(0, 1.35 + 0.25 * i, 0), 0.10)
		tw.parallel().tween_property(a, "curl", 1.0, 0.45)
		tw.tween_interval(0.12)
		tw.tween_property(a, "tip", a.base + Vector3(0, -0.6, 0), 0.4)
		tw.tween_callback(a.queue_free)
	var pp := player_pos()
	var d := Vector3(pp.x - pos.x, 0, pp.z - pos.z)
	if d.length() < r:
		if hurt(26.0, d.normalized() * 4.0, "rift"):
			_lose_fuse(pp)
