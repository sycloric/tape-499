class_name Chest
extends Node3D
## Сундук. Деревянный открыт и почти пуст; железный заперт — на навесном
## замке (отмычка, миниигра) или на кодовом (код нацарапан рядом).
## Внутри появляются предметы (Pickup), их берут по одному.
## Передняя сторона смотрит в +Z.

enum Lock { NONE, PADLOCK, COMBO }

const SIZES := {"wood": Vector3(0.72, 0.44, 0.44), "iron": Vector3(0.84, 0.52, 0.52)}

var tier := "wood"
var lock := Lock.NONE
var code := ""
var loot: Array = []
var clue: PuzzleClue          ## Для кодового замка: где нацарапан код.
var opened := false

var _model: Node3D
var _lid: Node3D
var _padlock: Node3D
var _combo: Node3D
var _int_cs: CollisionShape3D
var _glint: OmniLight3D


func _ready() -> void:
	var path := "res://assets/models/chest_%s.glb" % tier
	if ResourceLoader.exists(path):
		_model = Models.make(path.get_file().get_basename())
		add_child(_model)
		_lid = Models.part(_model, "Lid")
		_padlock = Models.part(_model, "Padlock")
		_combo = Models.part(_model, "Combo")
		if _padlock:
			_padlock.visible = lock == Lock.PADLOCK
		if _combo:
			_combo.visible = lock == Lock.COMBO
	var sz: Vector3 = SIZES[tier]
	# Коллизия: дно и стенки до края (луч сверху видит то, что внутри).
	var body := StaticBody3D.new()
	var t := 0.04
	for spec in [
		[Vector3(sz.x, 0.08, sz.z), Vector3(0, 0.04, 0)],
		[Vector3(sz.x, sz.y, t), Vector3(0, sz.y * 0.5, sz.z * 0.5 - t * 0.5)],
		[Vector3(sz.x, sz.y, t), Vector3(0, sz.y * 0.5, -sz.z * 0.5 + t * 0.5)],
		[Vector3(t, sz.y, sz.z), Vector3(sz.x * 0.5 - t * 0.5, sz.y * 0.5, 0)],
		[Vector3(t, sz.y, sz.z), Vector3(-sz.x * 0.5 + t * 0.5, sz.y * 0.5, 0)],
	]:
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = spec[0]
		cs.shape = sh
		cs.position = spec[1]
		body.add_child(cs)
	add_child(body)
	var ib := StaticBody3D.new()
	ib.collision_layer = 2
	ib.collision_mask = 0
	ib.set_meta("interact_owner", self)
	_int_cs = CollisionShape3D.new()
	var ish := BoxShape3D.new()
	ish.size = sz + Vector3(0.04, 0.1, 0.04)
	_int_cs.shape = ish
	_int_cs.position = Vector3(0, sz.y * 0.5 + 0.04, 0)
	ib.add_child(_int_cs)
	add_child(ib)
	# Железный сундук чуть поблёскивает, чтобы его заметили в полутьме.
	if tier == "iron":
		_glint = OmniLight3D.new()
		_glint.light_color = Color(1.0, 0.8, 0.45)
		_glint.light_energy = 0.18
		_glint.omni_range = 1.3
		_glint.light_specular = 0.6
		_glint.position = Vector3(0, sz.y + 0.35, 0.45)
		add_child(_glint)


func can_interact() -> bool:
	return not opened


func get_prompt() -> String:
	match lock:
		Lock.PADLOCK:
			return tr("ACT_UNLOCK_PICK") if Game.has_item("lockpick") else tr("ACT_CHEST_LOCKED")
		Lock.COMBO:
			return tr("ACT_CHEST_COMBO")
	return tr("ACT_OPEN_CHEST")


func interact(_player: Node) -> void:
	if opened:
		return
	match lock:
		Lock.PADLOCK:
			if Game.has_item("lockpick"):
				var game := get_tree().get_first_node_in_group("game")
				if game and game.has_method("start_lockpick"):
					game.start_lockpick(func(ok: bool): if ok: _unlock())
			else:
				_rattle()
				get_tree().call_group("hud", "toast", tr("TOAST_NEED_LOCKPICK"))
		Lock.COMBO:
			var o := PzCombo.new()
			var p := {"code": code}
			if clue and is_instance_valid(clue) and clue.is_read:
				p["memo"] = [tr("PZ_MEMO_CHEST_FMT") % code]
			o.params = p
			o.finished.connect(func(ok: bool): if ok: _unlock())
			PuzzleOverlay.show_over(o, self)
		_:
			open()


func _rattle() -> void:
	Audio.play_3d("pz_chest_rattle", global_position + Vector3(0, 0.4, 0.2), self, -2.0, randf_range(0.95, 1.05))
	if _lid:
		var tw := create_tween()
		tw.tween_property(_lid, "rotation:x", -0.05, 0.05)
		tw.tween_property(_lid, "rotation:x", 0.0, 0.08)


func _unlock() -> void:
	var part := _padlock if lock == Lock.PADLOCK else _combo
	lock = Lock.NONE
	Audio.play_3d("el_padlock_open", global_position + Vector3(0, 0.4, 0.3), self, 0.0)
	if part:
		var tw := create_tween()
		tw.tween_property(part, "position", part.position + Vector3(0.04, -0.3, 0.12), 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(part.hide)
		tw.tween_interval(0.15)
		tw.tween_callback(open)
	else:
		open()


func open() -> void:
	if opened:
		return
	opened = true
	_int_cs.disabled = true
	Audio.play_3d("pz_chest_open", global_position + Vector3(0, 0.4, 0.2), self, 0.0, randf_range(0.95, 1.05))
	# Анимация крышки сделана в Blender (клип LidOpen); если её нет — твин.
	var ap: AnimationPlayer = _model.find_child("AnimationPlayer", true, false) if _model else null
	if ap and ap.has_animation("LidOpen"):
		ap.play("LidOpen")
	elif _lid:
		create_tween().tween_property(_lid, "rotation:x", deg_to_rad(-108.0), 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if _glint:
		create_tween().tween_property(_glint, "light_energy", 0.0, 1.0)
	var items := LootTable.resolve(loot)
	loot = []
	var sz: Vector3 = SIZES[tier]
	var n := items.size()
	for k in n:
		var it: Dictionary = items[k]
		var pk := Pickup.new().setup(it["id"], int(it.get("amount", 1)))
		pk.position = Vector3((k - (n - 1) * 0.5) * minf(0.16, (sz.x - 0.16) / maxf(n - 1, 1)), 0.09, 0.0)
		add_child(pk)
	if n > 0:
		# Лёгкий отблеск изнутри.
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.85, 0.55)
		l.light_energy = 0.5
		l.omni_range = 0.9
		l.position = Vector3(0, 0.3, 0)
		add_child(l)
		create_tween().tween_property(l, "light_energy", 0.12, 1.5)
