class_name ConciergeBoss
extends BossArena
## БОСС 1 — КОНСЬЕРЖ. Большой холл с колоннами, один бой на всю комнату.
## Горит один звонок из шести: добеги и позвони, загорится следующий.
## Консьерж слышит звонок и поворачивает туда глаз-прожектор.
##   фаза 1 (2 звонка) — луч и удары ладонью (красный круг на полу);
##   фаза 2 (2 звонка) — ещё и багажные тележки (полосы на полу);
##   фаза 3 (3 звонка) — ещё и «тихий час»: свет гаснет, он слушает шаги.
## В конце каждой фазы на него падает люстра. После третьей он вылезает
## из-за стойки и гонится на руках по служебному коридору до лифта.

const X0 := -14.0
const X1 := 14.0
const ZF := 0.0
const ZB := -34.0
const H := 7.0
const HOME := Vector3(0, 3.05, -31.3)
const BELLS := 7
const PHASE_END := [2, 4, 7]
const C_W := 2.3            ## Полуширина коридора.
const C_H := 3.8
const C_LEN := 46.0
const LANES := [-11.3, -6.5, 0.0, 6.5, 11.3]
const SPOTS := [Vector3(-12.7, 0, -7), Vector3(12.7, 0, -7), Vector3(-12.7, 0, -16.5),
	Vector3(12.7, 0, -16.5), Vector3(-12.7, 0, -25.5), Vector3(12.7, 0, -25.5)]

var body: ConciergeBody
var beam: SpotLight3D
var bells_rung := 0
var phase := 1
var notice := 0.0
var _order: Array = []
var _bell_nodes: Array = []
var _lusters: Array = []
var _leaves: Array = []
var _aim := Vector3(0, 0, -12)
var _goal := Vector3(0, 0, -12)
var _goal_t := 0.0
var _hunt := false
var _blind_t := 0.0          ## Глаз отвёрнут или погас.
var _stun := 0.0
var _slam_t := 3.5
var _cart_t := 5.0
var _quiet_in := 9.0
var _quiet := 0.0
var _chase := false
var _chase_wait := 0.0
var _z := -29.0              ## Где Консьерж во время погони.
var _z_net := -29.0
var _bite_t := 0.0
var _time := 0.0


func build() -> void:
	var geo := GeoBuilder.new()
	build_hall(geo, X0, X1, ZF, ZB, H, [[0.0, C_W * 2.0, C_H]])
	_build_corridor(geo)
	for x in [-8.9, -4.0, 4.0, 8.9]:
		for z in [-8.0, -15.5, -23.0]:
			pillar(geo, x, z, 1.4, H)
			geo.box("trim", Vector3(x, 0.16, z), Vector3(1.6, 0.32, 1.6), true)
			geo.box("trim", Vector3(x, H - 0.2, z), Vector3(1.7, 0.4, 1.7))
	geo.box("trim", Vector3(0, 0.55, -29.0), Vector3(9.0, 1.1, 1.2))
	geo.collider(Vector3(0, 0.55, -29.0), Vector3(9.0, 1.1, 1.2))
	geo.collider(Vector3(0, 2.0, -32.0), Vector3(9.0, 4.0, 4.0))  # за стойку нельзя
	geo.commit(self, mats, true)
	_dress_desk()
	_dress_hall()
	_light_hall()
	add_lamps(X0, X1, ZF, ZB, H, 5.0, 2)
	for s in [-1.0, 1.0]:
		_leaves.append(make_panel(Vector3(s * C_W * 0.5, C_H * 0.5, ZF - 0.05), Vector3(C_W, C_H, 0.14), Color(0.17, 0.07, 0.045)))
	body = ConciergeBody.new()
	body.position = HOME
	add_child(body)
	body.setup(self)
	beam = SpotLight3D.new()
	beam.light_color = Color(1.0, 0.86, 0.52)
	beam.light_energy = 15.0
	beam.spot_range = 50.0
	beam.spot_angle = 12.0
	beam.spot_attenuation = 0.4
	beam.shadow_enabled = true
	beam.light_volumetric_fog_energy = 1.6
	add_child(beam)
	_order = _make_order()
	for i in SPOTS.size():
		_bell_nodes.append(_make_bell(SPOTS[i]))
	for p in [Vector3(-5.6, 5.5, -27.4), Vector3(5.6, 5.5, -27.4), Vector3(-9.4, 5.3, -28.0)]:
		_lusters.append(_make_luster(p))
	trigger(Vector3(0, 1.4, ZF + C_LEN - 2.0), Vector3(C_W * 2.0, 2.8, 2.4), func(): if _chase and me_alive(): win())


## Порядок звонков одинаков у всех: он зависит от зерна забега.
## Следующий звонок всегда далеко, последний — у выхода.
func _make_order() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = Game.run_seed + 245
	var out := [rng.randi_range(0, 1)]
	while out.size() < BELLS - 1:
		var i := rng.randi_range(0, SPOTS.size() - 1)
		if SPOTS[i].distance_to(SPOTS[out[-1]]) > 12.0 and (out.size() < BELLS - 2 or i > 1):
			out.append(i)
	out.append(1 if SPOTS[out[-1]].x < 0.0 else 0)
	return out


func _build_corridor(geo: GeoBuilder) -> void:
	var z1 := ZF + C_LEN
	geo.flat("carpet", -C_W, ZF, C_W, z1, 0.0, true)
	geo.flat("ceiling", -C_W, ZF, C_W, z1, C_H, false)
	geo.wall("wall", Vector2(-C_W, ZF), Vector2(-C_W, z1), 0.0, C_H, Vector3.RIGHT)
	geo.wall("wall", Vector2(C_W, ZF), Vector2(C_W, z1), 0.0, C_H, Vector3.LEFT)
	geo.wall("metal", Vector2(-C_W, z1), Vector2(C_W, z1), 0.0, C_H, Vector3.FORWARD)
	var mid := ZF + C_LEN * 0.5
	geo.collider(Vector3(-C_W - 0.1, C_H * 0.5, mid), Vector3(0.2, C_H, C_LEN))
	geo.collider(Vector3(C_W + 0.1, C_H * 0.5, mid), Vector3(0.2, C_H, C_LEN))
	geo.collider(Vector3(0, -0.1, mid), Vector3(C_W * 2.0, 0.2, C_LEN))
	geo.collider(Vector3(0, C_H + 0.1, mid), Vector3(C_W * 2.0, 0.2, C_LEN))
	geo.collider(Vector3(0, C_H * 0.5, z1 + 0.1), Vector3(C_W * 2.0, C_H, 0.2))
	# завалы багажа: проход то слева, то справа
	var side := -1.0 if Game.run_seed % 2 == 0 else 1.0
	for k in 5:
		var z := ZF + 7.5 + k * 7.0
		var cart := Models.make("boss_cart")
		finish(cart)
		cart.position = Vector3(side * 1.25, 0.0, z)
		cart.rotation.y = PI * 0.5 + (0.12 if k % 2 else -0.1)
		add_child(cart)
		geo.box("cardboard", Vector3(side * 0.05, 0.42, z + 0.05), Vector3(0.62, 0.84, 0.72), true)
		geo.collider(Vector3(side * 1.05, 1.0, z), Vector3(2.5, 2.0, 1.1))
		side = -side
	# двери номеров по бокам, чтобы коридор был похож на гостиницу
	for k in 10:
		var z2 := ZF + 3.4 + k * 4.2
		for s in [-1.0, 1.0]:
			geo.box("trim", Vector3(s * (C_W - 0.02), 1.1, z2), Vector3(0.08, 2.2, 1.1))
	add_lamps(-C_W, C_W, z1, ZF, C_H, 4.6, 1)
	# лифт в конце
	var lift := OmniLight3D.new()
	lift.light_color = Color(1.0, 0.9, 0.7)
	lift.light_energy = 5.0
	lift.omni_range = 9.0
	lift.position = Vector3(0, 2.6, z1 - 1.6)
	add_child(lift)
	for s in [-1.0, 1.0]:
		var jamb := simple_mesh(Vector3(0.25, C_H, 0.3), Color(0.7, 0.5, 0.2))
		jamb.position = Vector3(s * 1.7, C_H * 0.5, z1 - 0.2)
		add_child(jamb)
	var sign_l := Label3D.new()
	sign_l.text = "▲"
	sign_l.font_size = 120
	sign_l.modulate = Color(1.0, 0.75, 0.3)
	sign_l.position = Vector3(0, 3.1, z1 - 0.1)
	sign_l.rotation.y = PI
	sign_l.shaded = false
	add_child(sign_l)


## Стойка: латунная столешница, филёнки, лампы и полка с ключами за спиной.
func _dress_desk() -> void:
	var wood := Color(0.2, 0.085, 0.045)
	var brass := Color(0.78, 0.55, 0.22)
	var parts := [[Vector3(9.5, 0.1, 1.6), Vector3(0, 1.15, -29.0), wood.darkened(0.25)], [Vector3(9.54, 0.035, 0.03), Vector3(0, 1.15, -28.19), brass],
		[Vector3(9.06, 0.16, 0.06), Vector3(0, 0.08, -28.39), wood.darkened(0.4)], [Vector3(9.06, 0.03, 0.03), Vector3(0, 0.98, -28.385), brass],
		[Vector3(11.0, 5.6, 0.3), Vector3(0, 2.8, -33.8), wood.darkened(0.3)]]
	for i in 7:
		var x := -3.78 + i * 1.26
		parts.append([Vector3(1.08, 0.7, 0.05), Vector3(x, 0.55, -28.385), wood])
		parts.append([Vector3(0.86, 0.48, 0.05), Vector3(x, 0.55, -28.37), wood.lightened(0.07)])
	for p in parts:
		var m := BossArena.simple_mesh(p[0], p[2])
		m.position = p[1]
		add_child(m)
	# ячейки с ключами
	var cells := MultiMesh.new()
	cells.transform_format = MultiMesh.TRANSFORM_3D
	var cm := BoxMesh.new()
	cm.size = Vector3(0.5, 0.04, 0.3)
	cells.mesh = cm
	var keys := MultiMesh.new()
	keys.transform_format = MultiMesh.TRANSFORM_3D
	var km := BoxMesh.new()
	km.size = Vector3(0.07, 0.2, 0.03)
	keys.mesh = km
	var cols := 16
	var rows := 8
	cells.instance_count = cols * rows
	keys.instance_count = cols * rows
	for i in cols * rows:
		var q := Vector3(-4.9 + (i % cols) * 0.653, 1.4 + float(i / cols) * 0.5, -33.55)
		cells.set_instance_transform(i, Transform3D(Basis.IDENTITY, q))
		keys.set_instance_transform(i, Transform3D(Basis(Vector3.BACK, sin(i * 7.3) * 0.2).scaled(Vector3.ONE * (0.01 if i % 5 == 2 else 1.0)), q + Vector3(0, -0.14, 0.12)))
	for pair in [[cells, wood], [keys, brass]]:
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = pair[0]
		var mt := StandardMaterial3D.new()
		mt.albedo_color = pair[1]
		mt.metallic = 0.5
		mt.roughness = 0.4
		mmi.material_override = mt
		add_child(mmi)
	for x in [-3.6, 3.6]:
		var stem := BossArena.simple_mesh(Vector3(0.05, 0.42, 0.05), brass)
		stem.position = Vector3(x, 1.41, -28.7)
		add_child(stem)
		var shade := BossArena.simple_mesh(Vector3(0.55, 0.16, 0.24), Color(0.1, 0.42, 0.2), 0.9)
		shade.position = Vector3(x, 1.66, -28.65)
		add_child(shade)
		var glow := OmniLight3D.new()
		glow.position = Vector3(x * 0.85, 1.9, -27.4)
		glow.light_color = Color(1.0, 0.78, 0.46)
		glow.light_energy = 2.4
		glow.omni_range = 7.0
		glow.light_volumetric_fog_energy = 0.2
		add_child(glow)


## Ковровая дорожка и диваны, чтобы холл не был пустой коробкой.
func _dress_hall() -> void:
	var rug := BossArena.simple_mesh(Vector3(3.4, 0.02, 26.5), Color(0.34, 0.05, 0.05))
	(rug.material_override as StandardMaterial3D).metallic = 0.0
	(rug.material_override as StandardMaterial3D).roughness = 1.0
	rug.position = Vector3(0, 0.012, -14.2)
	add_child(rug)
	for s in [-1.0, 1.0]:
		var edge := BossArena.simple_mesh(Vector3(0.12, 0.022, 26.5), Color(0.72, 0.5, 0.2))
		edge.position = Vector3(s * 1.55, 0.014, -14.2)
		add_child(edge)
	for p in [Vector3(-6.45, 0, -8.0), Vector3(6.45, 0, -8.0), Vector3(-6.45, 0, -23.0), Vector3(6.45, 0, -23.0)]:
		var seat := BossArena.simple_mesh(Vector3(1.9, 0.45, 0.8), Color(0.25, 0.04, 0.05))
		seat.position = p + Vector3(0, 0.23, 0.0)
		add_child(seat)
		var back := BossArena.simple_mesh(Vector3(1.9, 0.6, 0.18), Color(0.2, 0.03, 0.04))
		back.position = p + Vector3(0, 0.7, -0.36)
		add_child(back)
		for m in [seat, back]:
			(m.material_override as StandardMaterial3D).metallic = 0.0
			(m.material_override as StandardMaterial3D).roughness = 0.9
		var b := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(1.9, 0.9, 0.8)
		cs.shape = sh
		cs.position.y = 0.45
		b.add_child(cs)
		b.position = p
		add_child(b)


## Бра на колоннах и подсветка стойки: Консьержа видно через весь зал.
func _light_hall() -> void:
	for x in [-8.9, 8.9]:
		for z in [-8.0, -15.5, -23.0]:
			var s := -signf(x)
			var lampshade := simple_mesh(Vector3(0.16, 0.42, 0.26), Color(1.0, 0.72, 0.38), 2.2)
			lampshade.position = Vector3(x + s * 0.78, 2.5, z)
			add_child(lampshade)
			var o := OmniLight3D.new()
			o.light_color = Color(1.0, 0.70, 0.40)
			o.light_energy = 2.2
			o.omni_range = 8.0
			o.light_volumetric_fog_energy = 0.3
			o.position = Vector3(x + s * 1.3, 2.7, z)
			add_child(o)
	var key := SpotLight3D.new()
	key.light_color = Color(1.0, 0.74, 0.46)
	key.light_energy = 7.0
	key.spot_range = 16.0
	key.spot_angle = 46.0
	key.light_volumetric_fog_energy = 0.0
	key.position = Vector3(0, 6.6, -23.5)
	add_child(key)
	key.look_at(to_global(Vector3(0, 3.2, -31.5)), Vector3.UP)
	var rim := OmniLight3D.new()
	rim.light_color = Color(1.0, 0.25, 0.12)
	rim.light_energy = 3.0
	rim.omni_range = 6.0
	rim.position = Vector3(0, 5.6, -33.2)
	add_child(rim)


func _make_bell(p: Vector3) -> BossArena.Interactable:
	var bell := BossArena.Interactable.new()
	var root := Node3D.new()
	root.add_child(BossArena.simple_mesh(Vector3(0.56, 0.08, 0.56), Color(0.7, 0.5, 0.2)))
	root.add_child(BossArena.simple_mesh(Vector3(0.42, 1.0, 0.42), Color(0.2, 0.085, 0.045)))
	var plate := BossArena.simple_mesh(Vector3(0.54, 0.05, 0.54), Color(0.7, 0.5, 0.2))
	plate.position.y = 1.02
	root.add_child(plate)
	var dome := BossArena.simple_mesh(Vector3(0.36, 0.18, 0.36), Color(0.95, 0.72, 0.28), 0.0, "dome")
	dome.position.y = 1.06
	root.add_child(dome)
	var knob := BossArena.simple_mesh(Vector3(0.06, 0.07, 0.06), Color(0.95, 0.72, 0.28), 0.0, "cyl")
	knob.position.y = 1.27
	root.add_child(knob)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.76, 0.35)
	glow.light_energy = 2.6
	glow.omni_range = 5.0
	glow.position.y = 1.7
	root.add_child(glow)
	# столб света: горящий звонок видно через весь зал
	var ray := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.34
	cyl.bottom_radius = 0.16
	cyl.height = H - 1.3
	cyl.cap_top = false
	cyl.cap_bottom = false
	ray.mesh = cyl
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	rm.cull_mode = BaseMaterial3D.CULL_DISABLED
	rm.albedo_color = Color(1.0, 0.65, 0.22, 0.16)
	ray.material_override = rm
	ray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ray.position.y = 1.3 + (H - 1.3) * 0.5
	root.add_child(ray)
	bell.setup(Vector3(0.7, 1.4, 0.7), root)
	bell.prompt = "ACT_RING_BELL"
	bell.position = p
	bell.set_meta("glow", glow)
	bell.set_meta("ray", ray)
	bell.on_use = func(_b): _ring()
	add_child(bell)
	_light_bell(bell, false)
	return bell


func _light_bell(bell: BossArena.Interactable, on: bool) -> void:
	bell.enabled = on
	(bell.get_meta("glow") as Node3D).visible = on
	(bell.get_meta("ray") as Node3D).visible = on


func _make_luster(p: Vector3) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = Vector3(p.x, H, p.z)
	add_child(pivot)
	var l := Models.make("boss_chandelier")
	finish(l)
	l.position.y = p.y - H
	pivot.add_child(l)
	var chain := BossArena.simple_mesh(Vector3(0.05, H - p.y, 0.05), Color(0.5, 0.36, 0.16))
	chain.position.y = (p.y - H) * 0.5
	pivot.add_child(chain)
	var g := OmniLight3D.new()
	g.light_color = Color(1.0, 0.72, 0.4)
	g.light_energy = 1.6
	g.omni_range = 7.0
	g.position.y = p.y - H + 0.5
	pivot.add_child(g)
	return pivot


func spawn_transform() -> Transform3D:
	return global_transform * Transform3D(Basis(Vector3.UP, 0.0), Vector3(0, 0.05, ZF - 2.0))


func start() -> void:
	super.start()
	Audio.music("boss" if ResourceLoader.exists("res://assets/audio/music/boss.ogg") else "danger", 1.0)
	Audio.play_3d("mon_concierge_bell", global_transform * HOME, self, 4.0, 0.6, 60.0)
	bar_parts(3)
	objective(tr("BOSS_CONCIERGE_OBJ") % [0, BELLS])
	hint(tr("BOSS_CONCIERGE_HINT"), 5.0)
	_light_bell(_bell_nodes[_order[0]], true)
	if Net.active and not authority():
		Net.send_to(Net.leader_id(), "bf", {"e": "hi"})


# ------------------------------------------------------------------ общий бой

func tick_state() -> Dictionary:
	return {"a": _aim, "z": _z, "q": _quiet}


func apply_tick(d: Dictionary) -> void:
	_goal = d.get("a", _aim)
	_z_net = float(d.get("z", _z))
	if _quiet > 0.0:
		_quiet = maxf(float(d.get("q", 0.0)), 0.01)


func snapshot() -> Dictionary:
	return {"n": bells_rung}


func apply_snapshot(d: Dictionary) -> void:
	while bells_rung < int(d.get("n", 0)):
		_bell_done(bells_rung)


func on_event(_from: int, ev: String, d: Dictionary) -> void:
	match ev:
		"bell":
			if int(d.get("n", -1)) == bells_rung:
				_bell_done(bells_rung)
		"slam":
			_slam(d.get("p", Vector3.ZERO))
		"cart":
			_cart(float(d.get("x", 0.0)))
		"quiet":
			_start_quiet(float(d.get("t", 6.0)))
		"grab":
			_grab(d.get("p", Vector3.ZERO))
		"bite":
			_z -= 5.0
			body.jaw = 1.0
			after(0.5, func(): body.jaw = 0.4)


## Игрок нажал на горящий звонок.
func _ring() -> void:
	if active and me_alive() and bells_rung < BELLS:
		if _quiet > 0.0:
			notice += 0.45
		cast("bell", {"n": bells_rung})


func _bell_done(n: int) -> void:
	var bell: BossArena.Interactable = _bell_nodes[_order[n]]
	bells_rung = n + 1
	_light_bell(bell, false)
	Audio.play_3d("mon_concierge_bell", bell.global_position + Vector3(0, 1, 0), self, 6.0, 1.0, 60.0)
	burst(bell.position + Vector3(0, 1.3, 0), Color(1.0, 0.75, 0.3), 24, 3.0, 0.04, true)
	notice = maxf(notice - 0.3, 0.0)
	if bells_rung in PHASE_END:
		_drop_luster(PHASE_END.find(bells_rung))
		return
	objective(tr("BOSS_CONCIERGE_OBJ") % [bells_rung, BELLS])
	_light_bell(_bell_nodes[_order[bells_rung]], true)
	body.jaw = 1.0
	after(0.7, func(): if not _chase: body.jaw = 0.0)
	# Он слышит, где звонили: через миг туда повернётся глаз и ударит рука.
	var spot := bell.position
	after(0.75, func(): _look_there(spot))
	if phase >= 2 and authority():
		after(0.5, func(): if active and _stun <= 0.0: cast("slam", {"p": Vector3(spot.x * 0.9, 0, spot.z)}))


func _look_there(spot: Vector3) -> void:
	if _stun <= 0.0 and authority():
		_goal = Vector3(spot.x, 0, spot.z)
		_aim = _aim.lerp(_goal, 0.75)
		_goal_t = 1.8
		_hunt = false


## Люстра срывается и бьёт Консьержа: конец фазы, передышка и немного здоровья.
func _drop_luster(k: int) -> void:
	_stun = 5.2
	_quiet = 0.0
	_slam_t = 6.5
	_cart_t = 7.5
	_quiet_in = 11.0
	notice = 0.0
	var pivot: Node3D = _lusters[k]
	var chain := pivot.get_child(1) as Node3D
	var l := pivot.get_child(0) as Node3D
	var from := pivot.position + l.position
	l.reparent(self, true)
	Audio.play_3d("res://assets/audio/v2/oneshots/chain_rattle_2.ogg", to_global(from), self, 4.0, 0.8, 60.0)
	var hit := HOME + Vector3(0, 2.9, 0.6)
	var tw := create_tween()
	tw.tween_property(l, "rotation:z", 0.35, 0.35)
	tw.tween_callback(chain.hide)
	tw.tween_property(l, "position", hit, 0.32).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(func(): _luster_hit(k, l, hit))
	objective(tr("BOSS_CONCIERGE_STUN"))


func _luster_hit(k: int, l: Node3D, hit: Vector3) -> void:
	Audio.play_3d("impactMetal_000", to_global(hit), self, 8.0, 0.6, 80.0)
	Audio.play_3d("lowFrequency_explosion_000", to_global(hit), self, 4.0, 0.9, 80.0)
	Audio.play_3d("mon_concierge_roar", to_global(hit), self, 5.0, 1.0 + 0.1 * k, 80.0)
	burst(hit, Color(0.85, 0.6, 0.25), 70, 8.0, 0.10)
	burst(hit, Color(1.0, 0.7, 0.3), 50, 6.0, 0.04, true)
	shake(1.1)
	body.hits = k + 1
	body.flinch(1.0)
	body.stagger(3.4)
	body.jaw = 1.0
	if k == 1:
		body.lose_cap()
	var tw := create_tween()
	tw.tween_property(l, "position", Vector3(-3.0 + k * 3.0, 1.45, -27.7), 0.5).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(l, "rotation", Vector3(1.0, k * 1.3, 0.5), 0.5)
	tw.tween_callback(func(): Audio.play_3d("res://assets/audio/v2/oneshots/metal_ping_1.ogg", l.global_position, self, 4.0, 0.7, 40.0))
	for g in (_lusters[k] as Node3D).get_children():
		if g is OmniLight3D:
			g.hide()
	heal(30.0)
	for lamp in lamps:
		lamp.flicker_burst(1.2)
	if k == 2:
		after(2.4, _start_chase)
	else:
		after(4.0, func(): _next_phase(k + 2))


func _next_phase(n: int) -> void:
	phase = n
	body.jaw = 0.0
	body.eye_color = [Color(1.0, 0.82, 0.42), Color(1.0, 0.82, 0.42), Color(1.0, 0.62, 0.26), Color(1.0, 0.36, 0.16)][phase]
	beam.light_color = body.eye_color.lightened(0.15)
	objective(tr("BOSS_CONCIERGE_OBJ") % [bells_rung, BELLS])
	hint(tr("BOSS_CONCIERGE_P%d" % phase), 5.0)
	_light_bell(_bell_nodes[_order[bells_rung]], true)
	Audio.play_3d("mon_concierge_roar", global_transform * HOME, self, 3.0, 0.85, 80.0)
	shake(0.5)


# ------------------------------------------------------------------ атаки

func _slam(p: Vector3) -> void:
	var i := body.free_hand(p.x)
	if i < 0:
		return
	var windup := 1.15 if phase < 3 else 1.0
	warn(p, Vector2(4.0, 4.0), windup)
	body.slam(i, p, windup)
	Audio.play_3d("res://assets/audio/v2/oneshots/pipe_groan_2.ogg", to_global(p + Vector3(0, 3, 0)), self, 0.0, 1.5, 30.0)
	after(windup, func():
		var at := to_global(p)
		Audio.play_3d("lowFrequency_explosion_001", at, self, 4.0, randf_range(0.9, 1.1), 50.0)
		Audio.play_3d("res://assets/audio/v2/oneshots/stone_fall_%d.ogg" % randi_range(1, 3), at, self, 2.0, 1.0, 40.0)
		burst(p + Vector3(0, 0.15, 0), Color(0.32, 0.24, 0.18), 46, 5.0, 0.09)
		var d := player_pos() - p
		d.y = 0.0
		shake(clampf(1.2 - d.length() / 14.0, 0.15, 1.0))
		if d.length() < 2.0:
			hurt(28.0, d.normalized() * 8.0, "concierge"))


## Багажная тележка мчится от стойки к выходу по полосе x.
func _cart(x: float) -> void:
	var z0 := -27.0
	var z1 := -0.8
	warn(Vector3(x, 0, (z0 + z1) * 0.5), Vector2(1.7, z1 - z0), 1.25, false, Color(1.0, 0.45, 0.08), 0.5)
	Audio.play_3d("res://assets/audio/v2/oneshots/gurney_squeak_%d.ogg" % randi_range(1, 3), to_global(Vector3(x, 1, z0 + 4)), self, 5.0, 0.9, 60.0)
	var cart := Models.make("boss_cart")
	finish(cart)
	cart.position = Vector3(x, 0, z0)
	cart.scale = Vector3.ONE * 0.01
	add_child(cart)
	var tw := create_tween()
	tw.tween_property(cart, "scale", Vector3.ONE * 1.15, 0.3)
	tw.tween_interval(0.95)
	tw.tween_callback(func():
		cart.set_meta("hot", true)
		Audio.play_3d("res://assets/audio/v2/oneshots/gurney_squeak_2.ogg", cart.global_position, cart, 8.0, 1.3, 60.0))
	tw.tween_property(cart, "position:z", z1, 2.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		Audio.play_3d("impactMetal_000", cart.global_position, self, 5.0, 0.8, 50.0)
		burst(cart.position + Vector3(0, 0.8, 0), Color(0.3, 0.15, 0.07), 40, 5.0, 0.14)
		_carts.erase(cart)
		cart.queue_free())
	_carts.append(cart)

var _carts: Array = []

func _check_carts() -> void:
	for c in _carts:
		if not is_instance_valid(c) or not c.has_meta("hot"):
			continue
		c.rotation.z = sin(_time * 30.0) * 0.02
		var d: Vector3 = player_pos() - c.position
		if absf(d.x) < 1.0 and absf(d.z) < 1.35:
			hurt(24.0, Vector3(signf(d.x) * 6.0, 0, 5.0), "concierge")


## Тихий час: свет гаснет, глаз закрыт, Консьерж слушает шаги.
func _start_quiet(t: float) -> void:
	_quiet = t
	_light_bells_dim(true)
	lamps_off(0.0)
	notice = minf(notice, 0.2)
	Audio.play_2d("res://assets/audio/v2/oneshots/elevator_ding_1.ogg", -2.0, 0.7)
	Audio.play_2d("res://assets/audio/v2/oneshots/power_down_1.ogg", -6.0)
	hint(tr("BOSS_CONCIERGE_QUIET"), t)


func _end_quiet() -> void:
	_light_bells_dim(false)
	Audio.play_2d("res://assets/audio/v2/oneshots/elevator_ding_2.ogg", -4.0, 0.9)
	for l in lamps:
		if not _chase or l.position.z > ZF:
			l.switch_on(randf() * 0.5)


func _light_bells_dim(dim: bool) -> void:
	for b in _bell_nodes:
		(b.get_meta("glow") as OmniLight3D).light_energy = 1.2 if dim else 2.6


func _grab(p: Vector3) -> void:
	var i := body.free_hand(p.x)
	if i >= 0:
		body.snatch(i, p + Vector3(0, 1.0, 0))
	Audio.play_3d("mon_concierge_roar", to_global(HOME), self, 2.0, 1.25, 80.0)


# ------------------------------------------------------------------ погоня

func _start_chase() -> void:
	if _chase or _over:
		return
	_chase = true
	phase = 4
	_stun = 0.0
	_chase_wait = 2.2
	_z = -29.0
	_z_net = _z
	objective(tr("BOSS_CONCIERGE_RUN"))
	for p in _leaves:
		raise_panel(p, C_H + 0.2, 1.0)
	if player:
		player.stamina = player.max_stamina
		player.is_exhausted = false
	body.eye_color = Color(1.0, 0.16, 0.08)
	beam.light_color = Color(1.0, 0.3, 0.2)
	body.jaw = 0.6
	body.start_crawl()
	Audio.play_3d("mon_concierge_roar", to_global(HOME), self, 8.0, 0.8, 90.0)
	Audio.play_3d("res://assets/audio/v2/oneshots/stone_fall_1.ogg", to_global(Vector3(0, 1, -29)), self, 6.0, 0.8, 60.0)
	burst(Vector3(0, 1.2, -28.6), Color(0.2, 0.08, 0.04), 90, 8.0, 0.16)
	shake(1.3)
	for l in lamps:
		if l.position.z < ZF:
			if randf() < 0.55:
				l.switch_off()
			else:
				l.broken = true
	var tw := create_tween()
	tw.tween_method(body.place, HOME, Vector3(0, 3.5, -27.0), 1.0).set_trans(Tween.TRANS_BACK)
	tw.parallel().tween_property(body, "lean", 0.55, 1.0)


func _run_chase(delta: float) -> void:
	_chase_wait -= delta
	_bite_t = maxf(_bite_t - delta, 0.0)
	var ps := players()
	if _chase_wait > 0.0:
		_z = -27.0
	elif authority():
		var gap := 1000.0
		for p in ps.values():
			var g: float = p.z - _z
			if absf(g) < absf(gap):
				gap = g
		if gap < 999.0:
			_z = clampf(_z + chase_speed(gap) * delta, -29.0, ZF + C_LEN - 3.0)
	else:
		_z = lerpf(_z, _z_net, 1.0 - exp(-8.0 * delta))
	var near := _nearest(Vector3(0, 0, _z))
	var inside := clampf((_z - ZF + 4.0) / 5.0, 0.0, 1.0)
	var s := lerpf(1.0, 0.62, inside)
	body.scale = Vector3.ONE * lerpf(body.scale.x, s, 1.0 - exp(-5.0 * delta))
	if _chase_wait <= 0.0:
		var want_x := lerpf(clampf(near.x, -10.0, 10.0), 0.0, inside)
		var x := lerpf(body.position.x, want_x, 1.0 - exp(-1.6 * delta))
		body.place(Vector3(x, lerpf(3.1, 1.75, inside), _z))
	for l in lamps:
		if l.position.z > ZF and l.position.z < _z + 1.5 and not l.has_meta("burst"):
			l.set_meta("burst", true)
			l.switch_off()
			burst(l.position, Color(1.0, 0.9, 0.6), 16, 2.5, 0.03, true)
			Audio.play_3d("pz_spark", l.global_position, self, 0.0, randf_range(0.9, 1.1), 20.0)
	var pp := player_pos()
	var d := Vector2(pp.x - body.position.x, pp.z - _z)
	bar(tr("MONSTER_CONCIERGE"), clampf(1.0 - d.length() / 18.0, 0.0, 1.0), Color(1.0, 0.2, 0.1))
	if d.length() < 11.0:
		shake(0.35 * (1.0 - d.length() / 11.0))
	if _chase_wait <= 0.0 and d.length() < 2.0 and _bite_t <= 0.0:
		_bite_t = 1.5
		if hurt(30.0, Vector3(0, 0, 9.0), "concierge"):
			cast("bite")


func _nearest(to: Vector3) -> Vector3:
	var best := Vector3(0, 0, _z + 6.0)
	var bd := INF
	for p in players().values():
		var d: float = (p as Vector3).distance_to(to)
		if d < bd:
			bd = d
			best = p
	return best


# ------------------------------------------------------------------ каждый кадр

func _process(delta: float) -> void:
	super._process(delta)
	_time += delta
	if not active or player == null:
		return
	if _chase:
		_run_chase(delta)
		var t := _nearest(body.position)
		body.gaze = body.gaze.lerp(t + Vector3(0, 1.2, 0), 1.0 - exp(-6.0 * delta))
		beam.position = body.eye_pos()
		_point_beam(body.gaze)
		meter("", 0.0)
		return
	_stun = maxf(_stun - delta, 0.0)
	_blind_t = maxf(_blind_t - delta, 0.0)
	if _quiet > 0.0:
		_quiet -= delta
		if _quiet <= 0.0:
			_end_quiet()
	if authority():
		_think(delta)
	_move_eye(delta)
	_watch(delta)
	_check_carts()
	var left := 3 - body.hits
	bar(tr("MONSTER_CONCIERGE"), left / 3.0, Color(0.9, 0.2, 0.1))


## Решения босса — только у лидера.
func _think(delta: float) -> void:
	if _stun > 0.0:
		return
	_goal_t -= delta
	if _goal_t <= 0.0:
		_hunt = not _hunt and randf() < 0.3 + 0.1 * phase
		_goal_t = 2.8 if _hunt else randf_range(1.6, 2.8)
		_goal = Vector3(randf_range(-12.0, 12.0), 0, randf_range(-25.0, -2.0))
	if _hunt:
		var near := _nearest(_aim)
		_goal = Vector3(near.x, 0, near.z)
	if _quiet > 0.0:
		return
	_slam_t -= delta
	if _slam_t <= 0.0:
		_slam_t = [0.0, 4.6, 4.0, 3.4][phase]
		_order_slam()
		if phase == 3:
			after(0.75, func(): if active and _stun <= 0.0 and not _chase: _order_slam())
	if phase >= 2:
		_cart_t -= delta
		if _cart_t <= 0.0:
			_cart_t = 6.5 if phase == 2 else 5.5
			var lanes := LANES.duplicate()
			lanes.shuffle()
			for k in (1 if phase == 2 else 2):
				cast("cart", {"x": lanes[k]})
	if phase >= 3:
		_quiet_in -= delta
		if _quiet_in <= 0.0:
			_quiet_in = 17.0
			cast("quiet", {"t": 6.0})


func _order_slam() -> void:
	var p = random_player()
	if p == null:
		return
	var t: Vector3 = p
	if me_alive() and t.distance_to(player_pos()) < 0.1:
		var v := player.velocity
		t += Vector3(v.x, 0, v.z) * 0.45   # бьёт туда, куда бежишь
	t.x = clampf(t.x, X0 + 1.2, X1 - 1.2)
	t.z = clampf(t.z, -26.5, ZF - 1.2)
	cast("slam", {"p": Vector3(t.x, 0, t.z)})


func _move_eye(delta: float) -> void:
	var speed: float = [0.0, 5.0, 6.2, 7.2][phase]
	if _hunt:
		speed = 3.1      # от охоты можно убежать, но не уйти шагом
	if authority():
		_aim = _aim.move_toward(_goal, speed * delta)
	else:
		_aim = _aim.lerp(_goal, 1.0 - exp(-9.0 * delta))
	var dark := _quiet > 0.0 or _stun > 0.0 or _blind_t > 0.0
	body.gaze = _aim if _stun <= 0.0 else Vector3(sin(_time * 2.0) * 3.0, 0.5, -22)
	body.eye_power = move_toward(body.eye_power, 0.06 if dark else 1.0, delta * 3.0)
	beam.position = body.eye_pos()
	beam.light_energy = 15.0 * body.eye_power
	beam.visible = body.eye_power > 0.1
	_point_beam(_aim)


func _point_beam(p: Vector3) -> void:
	if beam.position.distance_to(p) > 0.5:
		beam.look_at(to_global(p), Vector3.UP)


## Шкала сверху: луч видит, а в тихий час — слышит.
func _watch(delta: float) -> void:
	if not me_alive() or _stun > 0.0:
		meter("", 0.0)
		return
	if _quiet > 0.0:
		var v := Vector2(player.velocity.x, player.velocity.z).length()
		var noise := -0.25
		if v > 3.2:
			noise = 0.85
		elif v > 1.5:
			noise = 0.32
		notice = clampf(notice + noise * delta, 0.0, 1.0)
		meter(tr("BOSS_HEARS"), maxf(notice, 0.03), Color(0.95, 0.3, 0.2))
	else:
		var lit := beam.visible and _blind_t <= 0.0 and not player.hidden and _lit_by(beam)
		notice = clampf(notice + ((0.48 + phase * 0.1) if lit else -0.4) * delta, 0.0, 1.0)
		meter(tr("BOSS_SEES"), notice, Color(1.0, 0.75 - notice * 0.55, 0.2))
	if notice >= 1.0:
		notice = 0.0
		_blind_t = 4.0
		var pp := player_pos()
		cast("grab", {"p": pp})
		after(0.2, func(): hurt(22.0, (player_pos() - HOME).normalized() * Vector3(5, 0, 5), "concierge"))


func _lit_by(b: SpotLight3D) -> bool:
	var chest := player.global_position + Vector3(0, 1.1 if not player.is_crouching else 0.7, 0)
	var dir := -b.global_basis.z
	var to := chest - b.global_position
	if rad_to_deg(dir.angle_to(to)) > b.spot_angle * 0.85:
		return false
	var q := PhysicsRayQueryParameters3D.create(b.global_position + to.normalized() * 2.5, chest, 1)
	q.exclude = [player.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()
