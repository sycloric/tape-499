class_name RageMonster
extends Monster
## ЯРОСТЬ: появляется в комнате и висит у стены. Слегка тянет взгляд
## к себе. Пока на неё смотришь — постепенно ранит. Спасение — отвернуться
## или спрятаться в шкаф.

signal finished

const DPS := 12.0
const LOOK_ANGLE := 24.0

var lifetime := 12.0
var intensity := 0.0      ## 0..1: насколько сильно действует сейчас.
var _age := 0.0
var _whisper: AudioStreamPlayer
var _leaving := false


func _ready() -> void:
	id = "rage"
	height = 3.0
	super._ready()
	glow.omni_range = 7.0
	visual.glow_energy = 2.0
	_whisper = AudioStreamPlayer.new()
	_whisper.bus = &"SFX"
	var st: AudioStream = load("res://assets/audio/sfx/el_rage_whisper.ogg")
	if st is AudioStreamOggVorbis:
		st = st.duplicate()
		(st as AudioStreamOggVorbis).loop = true
	_whisper.stream = st
	_whisper.volume_db = -40.0
	add_child(_whisper)
	_whisper.play()
	Audio.play_3d("el_rage_appear", global_position, get_parent(), -3.5, 1.0, 40.0)
	materialize(0.6)


## Обновляет действие на игрока. Возвращает урон за этот кадр.
func affect(player: Player, delta: float) -> float:
	_age += delta
	if _age >= lifetime and not _leaving:
		leave()
	if _leaving:
		intensity = move_toward(intensity, 0.0, delta * 2.0)
		return 0.0
	var eye := player.camera.global_position
	var sees := not player.hidden and can_see(player, eye)
	var looking := 0.0
	if sees:
		var fwd := -player.camera.global_basis.z
		var to := (global_position - eye).normalized()
		var ang := rad_to_deg(acos(clampf(fwd.dot(to), -1.0, 1.0)))
		looking = clampf(1.0 - (ang - LOOK_ANGLE * 0.5) / LOOK_ANGLE, 0.0, 1.0)
		# Слегка тянет камеру к себе.
		player.pull_view(global_position, 0.55, delta)
	intensity = move_toward(intensity, looking, delta * 3.0)
	# Чем дольше на неё смотришь — тем сильнее она «рвётся» и раскрывает пасть.
	visual.glitch = 0.1 + intensity * 0.6
	if intensity > 0.6 and visual.clip != "attack":
		visual.play("attack")
	elif intensity < 0.2 and visual.clip == "attack":
		visual.play("idle")
	_whisper.volume_db = lerpf(-30.0, -1.5, intensity) if sees else -40.0
	return DPS * intensity * delta


func leave() -> void:
	if _leaving:
		return
	_leaving = true
	Audio.play_3d("el_rage_leave", global_position, get_parent(), -3.0, 1.0, 40.0)
	var tw := vanish(0.5, false)
	tw.tween_callback(func():
		finished.emit()
		queue_free())
