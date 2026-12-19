class_name Chamber
extends Node3D
## Одна комната уровня и её загадка. Хранит лампы, двери, щиток и
## сообщает игре, какая сейчас цель (objective_changed).

signal objective_changed(key: String)
signal wrong_door(chamber: Chamber, door: Door)

enum Kind { START, PLAIN, BREAKER, FUSE, CHOICE, EXIT, BIG, GATE, LOCKED, SHOP, PUZZLE }

var kind: Kind = Kind.PLAIN
var index := 0
var x0 := 0.0
var x1 := 0.0
var z_front := 0.0    ## Граница со стороны входа (большее z).
var z_back := 0.0     ## Граница со стороны выхода (меньшее z).
var entry_x := 0.0
var entry_door: Door
var exit_doors: Array[Door] = []
var lamps: Array[Lamp] = []
var breaker: Breaker
var lever: GateLever
var gate: Gate
var wardrobes: Array[Wardrobe] = []
var nightstands: Array[Nightstand] = []
var zone := 0
var powered := true
var visited := false
var objective := "OBJ_FIND_EXIT"


func contains_z(z: float) -> bool:
	return z <= z_front and z > z_back


func spawn_point() -> Vector3:
	return Vector3(entry_x, 0.05, z_front - 1.6)


func setup_logic() -> void:
	match kind:
		Kind.BREAKER, Kind.FUSE:
			powered = false
			objective = "OBJ_DARK"
			for d in exit_doors:
				d.set_locked(true)
			if breaker:
				breaker.set_needs_fuse(kind == Kind.FUSE)
				breaker.powered.connect(_on_powered)
		Kind.CHOICE:
			objective = "OBJ_CHOOSE"
			for d in exit_doors:
				if d.fake:
					d.opened.connect(func(door: Door): _on_fake_opened(door))
		Kind.GATE:
			objective = "OBJ_GATE"
			if lever and gate:
				lever.pulled.connect(gate.raise)
				gate.raised.connect(func():
					objective = "OBJ_GATE_OPEN"
					objective_changed.emit(objective))
		Kind.LOCKED:
			objective = "OBJ_LOCKED"
		Kind.SHOP:
			objective = "OBJ_SHOP"
		Kind.PUZZLE:
			PuzzleRooms.setup_logic(self)
		_:
			objective = "OBJ_FIND_EXIT"


## Безопасная комната: сюда монстры не приходят.
func is_safe() -> bool:
	return kind == Kind.START or kind == Kind.SHOP or kind == Kind.EXIT


## Точки пути через комнату для пролетающего монстра: вход, середина, выход.
func path_points(y := 1.35) -> Array[Vector3]:
	var pts: Array[Vector3] = []
	var gx := global_position.x
	var gz := global_position.z
	pts.append(Vector3(entry_x + gx, y, z_front + gz + 0.2))
	pts.append(Vector3(entry_x + gx, y, z_front + gz - 1.5))
	var ex: float = get_meta("exit_x", entry_x)
	pts.append(Vector3((entry_x + ex) * 0.5 + gx, y, (z_front + z_back) * 0.5 + gz))
	pts.append(Vector3(ex + gx, y, z_back + gz + 1.5))
	pts.append(Vector3(ex + gx, y, z_back + gz - 0.1))
	return pts


func on_enter() -> void:
	if not visited:
		visited = true
	objective_changed.emit(objective)


func on_fuse_taken() -> void:
	objective = "OBJ_FUSE_FOUND"
	objective_changed.emit(objective)


func on_breaker_used_without_fuse() -> void:
	if objective == "OBJ_DARK":
		objective = "OBJ_FUSE"
		objective_changed.emit(objective)


func _on_powered() -> void:
	powered = true
	objective = "OBJ_POWER_ON"
	objective_changed.emit(objective)
	var origin := breaker.global_position
	for l in lamps:
		var d := l.global_position.distance_to(origin)
		l.switch_on(0.25 + d * 0.09 + randf() * 0.1)
	var far := 0.0
	for l in lamps:
		far = maxf(far, l.global_position.distance_to(origin))
	get_tree().create_timer(0.6 + far * 0.09).timeout.connect(func():
		for d in exit_doors:
			d.set_locked(false)
			Audio.play_3d("el_door_unlock", d.global_position + Vector3(0, 1.2, 0), self, 0.0)
	)


func _on_fake_opened(door: Door) -> void:
	get_tree().create_timer(0.9).timeout.connect(func(): wrong_door.emit(self, door))
