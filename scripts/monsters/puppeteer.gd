class_name PuppeteerMonster
extends Monster
## КУКОЛЬНИК: спускается с потолка на нитях. Время от времени нити
## начинают дрожать (звук струн, красный свет) — в это время нельзя
## двигаться. Шаг во время дрожи — и он дёргает за нити. Шкаф тоже спасает.

signal finished
signal warning_started
signal warning_ended

const MOVE_LIMIT := 0.45       ## Скорость, выше которой «ты двигаешься».
const DESCEND := 1.6

var player: Player
var chamber: Chamber
var cycles := 3
var trembling := false
var _state := "descend"
var _t := 0.0
var _gone := false
var _strings_snd: AudioStreamPlayer
var _grace := 0.0
var _hang_y := 0.0


func _ready() -> void:
	id = "puppeteer"
	height = 3.2
	super._ready()
	_hang_y = position.y
	position.y += 3.0
	visual.play("idle")
	visual.glow_energy = 1.8
	_strings_snd = AudioStreamPlayer.new()
	_strings_snd.bus = &"SFX"
	_strings_snd.stream = Audio.stream("res://assets/audio/sfx/mon_puppeteer_tremble.ogg")
	_strings_snd.volume_db = -60.0
	add_child(_strings_snd)
	Audio.play_3d("mon_puppeteer_descend", global_position, get_parent(), 2.0, 1.0, 40.0)
	var tw := create_tween()
	tw.tween_property(self, "position:y", _hang_y, DESCEND).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	materialize(0.6)


## Возвращает true, если игрок попался (двигался во время дрожи).
func tick(delta: float) -> bool:
	if _gone or player == null:
		return false
	_t += delta
	match _state:
		"descend":
			if _t > DESCEND + 1.0:
				_set_state("calm")
		"calm":
			if _t > randf_range(2.2, 3.0):
				if cycles <= 0:
					leave()
				else:
					_set_state("tremble")
		"tremble":
			_grace = maxf(_grace - delta, 0.0)
			var v := Vector2(player.velocity.x, player.velocity.z).length()
			if _grace <= 0.0 and not player.hidden and v > MOVE_LIMIT:
				return true
			if _t > 4.2:
				cycles -= 1
				_set_state("calm")
	return false


func _set_state(s: String) -> void:
	_state = s
	_t = 0.0
	if s == "tremble":
		trembling = true
		_grace = 0.35        # реакция: игрок слышит звук и успевает встать
		visual.play("tremble")
		visual.spike(1.0)
		visual.set_tint(Color(1.4, 0.7, 0.7))
		_strings_snd.play()
		create_tween().tween_property(_strings_snd, "volume_db", 2.0, 0.25)
		warning_started.emit()
	elif s == "calm":
		if trembling:
			trembling = false
			visual.play("idle")
			visual.set_tint(Color.WHITE)
			var tw := create_tween()
			tw.tween_property(_strings_snd, "volume_db", -60.0, 0.6)
			tw.tween_callback(_strings_snd.stop)
			warning_ended.emit()


func leave() -> void:
	if _gone:
		return
	_gone = true
	if trembling:
		warning_ended.emit()
	trembling = false
	Audio.play_3d("mon_puppeteer_descend", global_position, get_parent(), 0.0, 0.8, 40.0)
	var tw := create_tween()
	tw.tween_property(self, "position:y", position.y + 4.0, 1.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		finished.emit()
		queue_free())
