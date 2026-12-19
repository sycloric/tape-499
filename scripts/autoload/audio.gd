extends Node
## Звук: короткие звуки интерфейса, 2D-звуки и фоновые петли (гул, жужжание ламп).
## Все файлы взяты из бесплатных паков Kenney (CC0), см. CREDITS.md.

const SFX := "res://assets/audio/sfx/"
const AMB := "res://assets/audio/ambience/"
## Папка с музыкой. Файл трека: <имя>.ogg (menu, explore, dark, danger, credits).
## Если файла нет, музыка просто молчит, игра от этого не ломается.
const MUSIC := "res://assets/audio/music/"
## Громкость каждого трека, если какой-то получился громче других.
const MUSIC_VOLUME := {"menu": -4.0, "explore": -7.0, "dark": -5.0, "danger": -5.0, "credits": -3.0}

const UI_SOUNDS := {
	"hover": ["el_ui_hover"],
	"click": ["el_ui_click"],
	"back": ["el_ui_back"],
	"confirm": ["confirmation_001"],
	"error": ["error_004"],
	"toggle": ["switch_002", "switch_003"],
}

var _cache := {}
var _ui_players: Array[AudioStreamPlayer] = []
var _ui_index := 0
var _amb_players := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 6:
		var p := AudioStreamPlayer.new()
		p.bus = &"UI"
		add_child(p)
		_ui_players.append(p)


func stream(path_or_name: String) -> AudioStream:
	var path := path_or_name
	if not path.begins_with("res://"):
		path = SFX + path_or_name + ".ogg"
	if not _cache.has(path):
		_cache[path] = load(path)
	return _cache[path]


## Звук интерфейса по имени из UI_SOUNDS.
func ui(kind: String, volume_db := 0.0) -> void:
	var names: Array = UI_SOUNDS.get(kind, [kind])
	play_2d(names.pick_random(), volume_db, randf_range(0.97, 1.03), &"UI")


func play_2d(sound: String, volume_db := 0.0, pitch := 1.0, bus := &"SFX") -> AudioStreamPlayer:
	var p := _ui_players[_ui_index]
	_ui_index = (_ui_index + 1) % _ui_players.size()
	p.stop()
	p.stream = stream(sound)
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.bus = bus
	p.play()
	return p


## Звук в точке мира. Узел удаляется сам после проигрывания.
func play_3d(sound: String, where: Vector3, parent: Node, volume_db := 0.0, pitch := 1.0, max_distance := 30.0) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = stream(sound)
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.bus = &"SFX"
	p.max_distance = max_distance
	p.unit_size = 4.0
	p.attenuation_filter_cutoff_hz = 6000.0
	parent.add_child(p)
	p.global_position = where
	p.finished.connect(p.queue_free)
	p.play()
	# Звук за стеной или закрытой дверью станет тише и глуше (см. Sfx).
	var sfx := get_node_or_null("/root/Sfx")
	if sfx:
		sfx.track(p)


## Включает петлю фона с плавным нарастанием.
func ambience(key: String, file: String, volume_db := -8.0, fade := 2.0) -> void:
	var p: AudioStreamPlayer = _amb_players.get(key)
	if p == null:
		p = AudioStreamPlayer.new()
		p.bus = &"Ambience"
		add_child(p)
		_amb_players[key] = p
	var s := stream(AMB + file + ".ogg")
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = true
	if p.stream != s or not p.playing:
		p.stream = s
		p.volume_db = -60.0
		p.play()
	var tw := create_tween()
	tw.tween_property(p, "volume_db", volume_db, fade)


## Эхо помещения на шине SFX: 0 — тесная комната, 1 — огромный зал.
func set_reverb(room: float, time := 3.0) -> void:
	var idx := AudioServer.get_bus_index(&"SFX")
	if idx < 0 or AudioServer.get_bus_effect_count(idx) == 0:
		return
	var rv := AudioServer.get_bus_effect(idx, 0) as AudioEffectReverb
	if rv == null:
		return
	var tw := create_tween()
	tw.tween_property(rv, "room_size", clampf(room, 0.0, 1.0), time)
	tw.parallel().tween_property(rv, "wet", lerpf(0.12, 0.3, room), time)


func ambience_volume(key: String, volume_db: float, time := 1.0) -> void:
	var p: AudioStreamPlayer = _amb_players.get(key)
	if p:
		create_tween().tween_property(p, "volume_db", volume_db, time)


func stop_ambience(key := "", fade := 1.5) -> void:
	for k in _amb_players.keys():
		if key != "" and k != key:
			continue
		var p: AudioStreamPlayer = _amb_players[k]
		var tw := create_tween()
		tw.tween_property(p, "volume_db", -60.0, fade)
		tw.tween_callback(p.stop)


var _music_players: Array[AudioStreamPlayer] = []
var _music_active := 0
var _music_track := ""


## Плавно переключает музыку на трек name (пустая строка выключает музыку).
func music(track_name: String, fade := 2.5) -> void:
	if track_name == _music_track:
		return
	if _music_players.is_empty():
		for i in 2:
			var mp := AudioStreamPlayer.new()
			mp.bus = &"Music"
			add_child(mp)
			_music_players.append(mp)
	var path := MUSIC + track_name + ".ogg"
	var has_track := track_name != "" and ResourceLoader.exists(path)
	_music_track = track_name if has_track else ""
	var old := _music_players[_music_active]
	if old.playing:
		var tw_out := create_tween()
		tw_out.tween_property(old, "volume_db", -60.0, fade)
		tw_out.tween_callback(old.stop)
	if not has_track:
		return
	_music_active = 1 - _music_active
	var p := _music_players[_music_active]
	var s := stream(path)
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = true
	p.stream = s
	p.volume_db = -60.0
	p.play()
	create_tween().tween_property(p, "volume_db", float(MUSIC_VOLUME.get(track_name, -5.0)), fade)


func current_music() -> String:
	return _music_track


## Глушит звуки мира, пока открыта пауза.
func muffle(on: bool) -> void:
	var idx := AudioServer.get_bus_index("SFX")
	if idx >= 0:
		AudioServer.set_bus_effect_enabled(idx, 1, on)
		var lp := AudioServer.get_bus_effect(idx, 1) as AudioEffectLowPassFilter
		if lp:
			lp.cutoff_hz = 900.0 if on else 20000.0
	var amb := AudioServer.get_bus_index("Ambience")
	if amb >= 0:
		AudioServer.set_bus_volume_db(amb, linear_to_db(maxf(float(Settings.get_value("ambience")) * (0.4 if on else 1.0), 0.0001)))
	var mus := AudioServer.get_bus_index("Music")
	if mus >= 0:
		AudioServer.set_bus_volume_db(mus, linear_to_db(maxf(float(Settings.get_value("music")) * (0.5 if on else 1.0), 0.0001)))


## Подключает звуки наведения и нажатия ко всем кнопкам внутри узла.
func wire_buttons(root: Node) -> void:
	for n in root.find_children("*", "BaseButton", true, false):
		var b := n as BaseButton
		if b.has_meta("audio_wired"):
			continue
		b.set_meta("audio_wired", true)
		b.mouse_entered.connect(func(): if not b.disabled: ui("hover", -10.0))
		b.focus_entered.connect(func(): if not b.disabled and b.get_viewport().gui_get_focus_owner() == b and not b.is_hovered(): ui("hover", -12.0))
		if b is OptionButton or b is CheckButton or b is CheckBox:
			b.pressed.connect(func(): ui("toggle", -6.0))
		else:
			b.pressed.connect(func(): ui("click", -4.0))
