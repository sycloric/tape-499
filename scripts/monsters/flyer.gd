class_name FlyerMonster
extends Monster
## Монстр, который пролетает комнаты по пути через двери.
## СКВОЗНЯК (draft): один раз вперёд, перед ним мигает свет и гудит.
## ЭХО (echo): вперёд, через 3 секунды назад, ещё через 3 секунды вперёд;
## издалека звучит одним звуком, вблизи — другим, свет не мигает.

signal finished

var path: Array[Vector3] = []
var doors: Array[Door] = []
var speed := 17.0
var legs: Array[int] = [1]     ## Направления проходов: 1 — вперёд, -1 — назад.
var pause_between := 3.0
var lead_in := 0.0             ## Метры подлёта издалека до первой комнаты пути (его слышно заранее).
var lead_speed := 10.0         ## Скорость на подлёте.
var near_distance := 45.0      ## Как далеко слышен звук монстра.
const DOOR_OPEN_AHEAD := 7.0   ## За сколько метров до двери она распахивается.

var _cum: Array[float] = []
var _total := 0.0
var _dist := 0.0
var _leg := 0
var _wait := 0.0
var _near: AudioStreamPlayer3D
var _trail_t := 0.0
var _cue: ReturnCue
var lamps_on_path: Array = []  ## Лампы на пути (для знака возврата); можно не задавать.

const TRAIL_EVERY := 0.035     ## Как часто оставляет «след» — копию себя.
const SHAKE_RANGE := 16.0      ## С какого расстояния трясёт экран.


func _init() -> void:
	height = 3.0


func _ready() -> void:
	super._ready()
	if lead_in > 0.0 and not path.is_empty():
		# Подлёт: прямо из темноты позади первой двери пути.
		path.insert(0, path[0] + Vector3(0, 0, lead_in))
	_cum.clear()
	_total = 0.0
	_cum.append(0.0)
	for i in range(1, path.size()):
		_total += path[i].distance_to(path[i - 1])
		_cum.append(_total)
	_near = AudioStreamPlayer3D.new()
	_near.bus = &"SFX"
	var snd := "res://assets/audio/sfx/el_draft_pass.ogg" if id == "draft" else "res://assets/audio/sfx/el_echo_near.ogg"
	var st: AudioStream = load(snd)
	if st is AudioStreamOggVorbis:
		st = st.duplicate()
		(st as AudioStreamOggVorbis).loop = true
	_near.stream = st
	_near.unit_size = 7.0
	_near.max_distance = near_distance
	_near.volume_db = -4.5 if id == "echo" else 0.0
	_near.attenuation_filter_cutoff_hz = 8000.0
	add_child(_near)
	# Звук глуше за стенами и закрытыми дверями (звуковой движок Sfx).
	if get_node_or_null("/root/Sfx"):
		get_node("/root/Sfx").track(_near)
	visual.position.y = 0.25
	_start_leg()


func _start_leg() -> void:
	if _cue and is_instance_valid(_cue):
		_cue.queue_free()
	_cue = null
	var dir: int = legs[_leg]
	_dist = 0.0 if dir > 0 else _total
	global_position = _sample(_dist)
	visible = true
	visual.spike(1.0)
	_near.play()


func _physics_process(delta: float) -> void:
	if _wait > 0.0:
		_wait -= delta
		if _wait <= 0.0:
			_start_leg()
		return
	var dir: int = legs[_leg]
	var v := lead_speed if (dir > 0 and _leg == 0 and _dist < lead_in) else speed
	_dist += dir * v * delta
	var done := (dir > 0 and _dist >= _total) or (dir < 0 and _dist <= 0.0)
	_dist = clampf(_dist, 0.0, _total)
	global_position = _sample(_dist)
	visual.smear = 0.9
	_trail_and_shake(delta)
	# Двери на пути распахиваются.
	for d in doors:
		if is_instance_valid(d) and not d.is_open and d.global_position.distance_to(global_position) < DOOR_OPEN_AHEAD:
			d.open()
	if done:
		visible = false
		_near.stop()
		_leg += 1
		if _leg >= legs.size():
			finished.emit()
			queue_free()
		else:
			_wait = pause_between
			_show_return_cue()


func _sample(d: float) -> Vector3:
	if path.size() < 2:
		return path[0] if not path.is_empty() else global_position
	for i in range(1, _cum.size()):
		if d <= _cum[i]:
			var seg := _cum[i] - _cum[i - 1]
			var k := 0.0 if seg <= 0.0001 else (d - _cum[i - 1]) / seg
			return path[i - 1].lerp(path[i], k)
	return path[path.size() - 1]


func is_active() -> bool:
	return visible and _wait <= 0.0


## След за монстром и тряска экрана, пока он рядом.
func _trail_and_shake(delta: float) -> void:
	var parent := get_parent()
	var view := get_viewport().get_camera_3d()
	_trail_t -= delta
	if _trail_t <= 0.0 and parent and view and view.global_position.distance_squared_to(global_position)<576.0:
		_trail_t = 0.105 if Settings.calm() or Settings.light_density() < 0.75 else 0.062
		visual.make_afterimage(parent, 0.32, 0.38, Monster.COLORS.get(id, Color.WHITE))
	var game := get_tree().get_first_node_in_group("game")
	if game == null or game.get("player") == null:
		return
	var cam: Camera3D = game.player.camera
	var d := cam.global_position.distance_to(global_position)
	if d < SHAKE_RANGE:
		var k := 1.0 - d / SHAKE_RANGE
		CamShake.add(cam, 0.35 + 0.65 * k * k)


## Пролетел, но вернётся: показываем это без слов.
func _show_return_cue() -> void:
	_cue = ReturnCue.new()
	_cue.color = Monster.COLORS.get(id, Color(0.3, 0.95, 0.9))
	_cue.duration = pause_between
	_cue.source = visual
	_cue.lamps = lamps_on_path if not lamps_on_path.is_empty() else _lamps_near_path()
	var parent := get_parent() as Node3D
	_cue.transform = Transform3D(Basis.IDENTITY, parent.to_local(global_position) if parent else global_position)
	get_parent().add_child(_cue)


func _lamps_near_path() -> Array:
	var out := []
	var game := get_tree().get_first_node_in_group("game")
	if game == null or game.get("gen") == null or game.get("current") == null:
		return out
	var cur: int = game.current.index
	for c in game.gen.chambers:
		if c.index >= cur - 2 and c.index <= cur + 1:
			out.append_array(c.lamps)
	return out


func _exit_tree() -> void:
	if _cue and is_instance_valid(_cue):
		_cue.queue_free()
