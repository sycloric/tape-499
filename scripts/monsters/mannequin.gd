class_name MannequinMonster
extends Monster
## МАНЕКЕН: стоит в комнате. Пока на него смотрят (и он освещён) — замирает.
## Стоит отвернуться, погаснуть свету или моргнуть фонарику — перескакивает
## ближе, каждый раз в новой позе. Подойдёт вплотную — убьёт.
## Спасение: держать его в поле зрения и пятиться к выходу, или шкаф.

signal finished
signal caught

const STEP := 1.15            ## На сколько метров прыгает за раз.
const STEP_TIME := 0.42       ## Как часто прыгает, когда не видят.
const KILL_DIST := 1.25
const LOOK_ANGLE := 34.0

var player: Player
var chamber: Chamber
var lifetime := 28.0
var _age := 0.0
var _step_t := 0.0
var _gone := false
var _lost_interest := 0.0
var _flash: Flashlight


func _ready() -> void:
	id = "mannequin"
	height = 2.6
	super._ready()
	visual.position.y = 1.05
	visual.play("poses")
	visual.set_paused(true)
	visual.set_frame(0)
	visual.glitch = 0.05
	visual.glow_energy = 0.35
	visual.light.omni_range = 3.0
	if player:
		_flash = player.find_child("Flashlight", true, false) as Flashlight
	materialize(0.8)
	Audio.play_3d("mon_mannequin_appear", global_position + Vector3(0, 1.2, 0), get_parent(), 0.0, 1.0, 30.0)


func _lit() -> bool:
	if chamber and chamber.powered:
		return true
	if _flash and _flash.is_on:
		return true
	var game := get_tree().get_first_node_in_group("game")
	return game != null and game.get("_nvg_on") == true


## Наблюдают ли за ним прямо сейчас.
func observed() -> bool:
	if player == null or player.hidden:
		return false
	if not _lit():
		return false
	return Monster.player_looks_at(player, global_position + Vector3(0, 1.2, 0), LOOK_ANGLE)


## Возвращает true, если поймал игрока.
func tick(delta: float) -> bool:
	if _gone or player == null:
		return false
	_age += delta
	if player.hidden:
		_lost_interest += delta
		if _lost_interest > 5.0:
			leave()
		return false
	_lost_interest = 0.0
	if _age > lifetime:
		leave()
		return false
	if observed():
		_step_t = 0.0
		visual.glitch = 0.03
		return false
	visual.glitch = 0.2
	_step_t += delta
	if _step_t >= STEP_TIME:
		_step_t = 0.0
		_hop()
	var flat := Vector2(global_position.x - player.global_position.x, global_position.z - player.global_position.z)
	return flat.length() < KILL_DIST and clear_path(global_position,player.global_position)


func _hop() -> void:
	var to := player.global_position - global_position
	to.y = 0.0
	var d := to.length()
	if d < 0.01:
		return
	var step := clampf(d - 0.4,0.0,STEP)
	var next := global_position + to / d * step
	# Не выходить за пределы комнаты.
	if chamber:
		var gp := chamber.global_position
		next.x = clampf(next.x, chamber.x0 + gp.x + 0.5, chamber.x1 + gp.x - 0.5)
		next.z = clampf(next.z, chamber.z_back + gp.z + 0.5, chamber.z_front + gp.z - 0.5)
	global_position = walking_target(next)
	visual.set_frame(randi_range(1, maxi(visual.frame_count() - 1, 1)))
	visual.spike(0.6)
	Audio.play_3d("mon_mannequin_step", global_position + Vector3(0, 0.5, 0), get_parent(), 1.0, randf_range(0.85, 1.15), 25.0)


## Проверка на высоте корпуса исключает убийства сквозь перегородки.
func clear_path(a: Vector3,b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a+Vector3.UP*0.92,b+Vector3.UP*0.92,1)
	q.exclude = [player.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func walking_target(next: Vector3) -> Vector3:
	var delta := next-global_position
	if delta.length_squared()<0.0001:
		return global_position
	for angle in [0.0,0.68,-0.68,1.28,-1.28]:
		var step := delta.rotated(Vector3.UP,angle)
		var end := global_position+step
		var side := step.normalized().cross(Vector3.UP)*0.21
		var edge := end+step.normalized()*0.23
		if clear_path(global_position,edge) and clear_path(global_position+side,edge+side) and clear_path(global_position-side,edge-side):
			return end
	return global_position


func leave() -> void:
	if _gone:
		return
	_gone = true
	finished.emit()
	vanish(0.9)
