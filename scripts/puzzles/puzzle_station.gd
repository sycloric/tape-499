class_name PuzzleStation
extends Node3D
## Станция головоломки в комнате: модель из Blender, лампочка состояния,
## нажатие E открывает миниигру. После решения — анимация модели,
## зелёная лампа и сигнал solved (комната открывает выход).
## Модель стоит у стены, лицом в +Z.

signal solved

var type := 0
var params := {}
var clues: Array[PuzzleClue] = []
var clue_data: Array = []
var difficulty := 0
var loot: Array = []           ## Для сейфа и шкафа: что внутри.
var is_solved := false

var _def := {}
var _model: Node3D
var _led_mat: StandardMaterial3D
var _led_light: OmniLight3D
var _t := 0.0
var _spin_parts: Array[Node3D] = []
var _spin := 0.0
var _body_cs: CollisionShape3D
var _int_cs: CollisionShape3D


func _ready() -> void:
	_def = PuzzleCatalog.STATIONS[type]
	var path := "res://assets/models/%s.glb" % _def["model"]
	if ResourceLoader.exists(path):
		_model = Models.make(path.get_file().get_basename())
		add_child(_model)
	var box: Array = _def["box"]
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = box[0]
	cs.shape = sh
	cs.position = box[1]
	body.add_child(cs)
	add_child(body)
	_body_cs = cs
	# Отдельная зона для луча взаимодействия (слой 2).
	var ib := StaticBody3D.new()
	ib.collision_layer = 2
	ib.collision_mask = 0
	ib.set_meta("interact_owner", self)
	var ics := CollisionShape3D.new()
	var ish := BoxShape3D.new()
	ish.size = (box[0] as Vector3) + Vector3(0.04, 0.04, 0.04)
	ics.shape = ish
	ics.position = box[1]
	ib.add_child(ics)
	_int_cs = ics
	add_child(ib)
	# Лампочка: мигает красным, после решения горит зелёным.
	_led_mat = StandardMaterial3D.new()
	_led_mat.emission_enabled = true
	_led_mat.albedo_color = Color(0.2, 0.02, 0.0)
	_led_mat.emission = Color(1.0, 0.12, 0.05)
	_led_mat.emission_energy_multiplier = 3.0
	var led := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.016
	sm.height = 0.032
	led.mesh = sm
	led.material_override = _led_mat
	led.position = _def["led"]
	add_child(led)
	_led_light = OmniLight3D.new()
	_led_light.light_color = Color(1.0, 0.15, 0.05)
	_led_light.light_energy = 0.25
	_led_light.omni_range = 1.4
	_led_light.light_specular = 0.0
	_led_light.position = (_def["led"] as Vector3) + Vector3(0, 0, 0.15)
	add_child(_led_light)
	if type == PuzzleCatalog.Type.DOSAGE:
		_add_patient_tag()


func _process(delta: float) -> void:
	_t += delta
	if not is_solved:
		var on := fmod(_t, 1.4) < 0.7
		_led_mat.emission_energy_multiplier = 3.0 if on else 0.3
		_led_light.light_energy = 0.25 if on else 0.03
	if _spin > 0.0:
		_spin = maxf(_spin - delta, 0.0)
		for i in _spin_parts.size():
			_spin_parts[i].rotate_object_local(Vector3.FORWARD, delta * (2.5 if i % 2 == 0 else -2.0) * _spin)


func _add_patient_tag() -> void:
	var lbl := Label3D.new()
	lbl.text = str(params.get("patient", ""))
	lbl.font = PuzzleOverlay.OSWALD
	lbl.font_size = 48
	lbl.pixel_size = 0.0012
	lbl.modulate = Color(0.1, 0.1, 0.1)
	lbl.outline_size = 0
	lbl.shaded = true
	lbl.position = Vector3(0, 1.88, 0.115)
	add_child(lbl)


func can_interact() -> bool:
	return not is_solved


func get_prompt() -> String:
	return tr("ACT_PZ_%s" % PuzzleCatalog.type_name(type).to_upper())


func interact(_player: Node) -> void:
	if is_solved:
		return
	var o := PuzzleCatalog.make_overlay(type)
	var p := params.duplicate(true)
	var flags := []
	for c in clues:
		flags.append(is_instance_valid(c) and c.is_read)
	PuzzleCatalog.apply_memo(type, p, clue_data, flags)
	o.params = p
	o.difficulty = difficulty
	o.finished.connect(_on_finished)
	if o is PzWires:
		(o as PzWires).shocked.connect(_on_shock)
	PuzzleOverlay.show_over(o, self)


func _on_shock() -> void:
	Game.set_health(Game.health - 6.0)
	Audio.play_3d("pz_spark", global_position + Vector3(0, 1.4, 0.2), self, 2.0)
	var l := OmniLight3D.new()
	l.light_color = Color(0.7, 0.85, 1.0)
	l.light_energy = 3.0
	l.omni_range = 4.0
	l.position = Vector3(0, 1.4, 0.4)
	add_child(l)
	var tw := create_tween()
	tw.tween_property(l, "light_energy", 0.0, 0.35)
	tw.tween_callback(l.queue_free)
	get_tree().call_group("hud", "toast", tr("TOAST_SHOCK"))


func _on_finished(ok: bool) -> void:
	if not ok or is_solved:
		return
	is_solved = true
	_led_mat.emission = Color(0.2, 1.0, 0.35)
	_led_mat.emission_energy_multiplier = 3.0
	_led_light.light_color = Color(0.3, 1.0, 0.4)
	_led_light.light_energy = 0.35
	_int_cs.disabled = true
	if _def.has("loot"):
		# Дверца открыта: коллизия только у задней стенки, чтобы луч доставал до лута.
		var b := _body_cs.shape as BoxShape3D
		var full: Vector3 = b.size
		var nb := BoxShape3D.new()
		nb.size = Vector3(full.x, full.y, 0.06)
		_body_cs.shape = nb
		_body_cs.position.z = 0.03
	_animate_solved()
	solved.emit()


## Клип из Blender (если есть). Возвращает true, если проигран.
func _play_clip(clip: String) -> bool:
	if _model == null:
		return false
	var ap: AnimationPlayer = _model.find_child("AnimationPlayer", true, false)
	if ap and ap.has_animation(clip):
		ap.play(clip)
		return true
	return false


func _part(n: String) -> Node3D:
	return Models.part(_model, n) if _model else null


func _animate_solved() -> void:
	var pos := global_position + Vector3(0, 1.2, 0)
	match type:
		PuzzleCatalog.Type.SAFE:
			var door := _part("Door")
			if not _play_clip("DoorOpen") and door:
				create_tween().tween_property(door, "rotation:y", deg_to_rad(-105.0), 1.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			Audio.play_3d("pz_safe_open", global_position + Vector3(0, 0.4, 0.4), self, 0.0)
			_spawn_loot()
		PuzzleCatalog.Type.DOSAGE:
			var door := _part("Door")
			if not _play_clip("DoorOpen") and door:
				create_tween().tween_property(door, "rotation:y", deg_to_rad(-100.0), 1.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			Audio.play_3d("pz_cabinet_open", pos, self, 0.0)
			_spawn_loot()
		PuzzleCatalog.Type.VALVES:
			for i in 4:
				var w := _part("Wheel%d" % i)
				if w:
					_spin_parts.append(w)
			_spin = 2.0
			Audio.play_3d("pz_steam_release", pos, self, 2.0)
			_steam_puff()
		PuzzleCatalog.Type.RUNES:
			for i in 4:
				var r := _part("Ring%d" % i)
				if r:
					_spin_parts.append(r)
			_spin = 2.5
			Audio.play_3d("pz_stone", pos + Vector3(0, 0.25, 0), self, 4.0, 0.6)
			var l := OmniLight3D.new()
			l.light_color = Color(1.0, 0.25, 0.1)
			l.light_energy = 0.0
			l.omni_range = 4.0
			l.position = Vector3(0, 1.45, 0.6)
			add_child(l)
			create_tween().tween_property(l, "light_energy", 1.2, 1.5)
		PuzzleCatalog.Type.LIGHTS, PuzzleCatalog.Type.WIRES:
			Audio.play_3d("pz_power_up", pos, self, 0.0)
		PuzzleCatalog.Type.PIPES:
			Audio.play_3d("pz_water", pos, self, 0.0)
		_:
			Audio.play_3d("pz_success", pos, self, -2.0)


func _steam_puff() -> void:
	var p := GPUParticles3D.new()
	p.amount = 40
	p.lifetime = 1.6
	p.one_shot = true
	p.explosiveness = 0.6
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0.4)
	pm.spread = 25.0
	pm.initial_velocity_min = 0.6
	pm.initial_velocity_max = 1.4
	pm.gravity = Vector3(0, 0.3, 0)
	pm.scale_min = 0.6
	pm.scale_max = 1.6
	p.process_material = pm
	var qm := QuadMesh.new()
	qm.size = Vector2(0.35, 0.35)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1, 1, 1, 0.18)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.material = mat
	p.draw_pass_1 = qm
	p.position = Vector3(0, 1.75, 0.3)
	add_child(p)
	p.emitting = true
	get_tree().create_timer(3.0).timeout.connect(p.queue_free)


func _spawn_loot() -> void:
	if loot.is_empty():
		return
	var base: Vector3 = _def.get("loot", Vector3(0, 0.1, 0.2))
	var n := loot.size()
	for k in n:
		var it: Dictionary = loot[k]
		var pk := Pickup.new().setup(it["id"], int(it.get("amount", 1)))
		pk.position = base + Vector3((k - (n - 1) * 0.5) * 0.14, 0, 0)
		add_child(pk)
	loot = []
