class_name CutscenePlayer
extends CanvasLayer
## Проигрывает катсцену (видео .ogv, отрендерено в Godot) поверх игры.
## Удерживай E (или Esc/Пробел), чтобы пропустить. Нет файла — сразу finished.

signal finished

const DIR := "res://assets/cutscenes/"
const SCENE_DIR := "res://scenes/cutscenes/"   ## Катсцены «в движке»: <имя>.tscn с сигналом finished.
const SKIP_HOLD := 0.8

var cutscene := "intro"
var caption := ""          ## Подпись внизу (ключ строки), необязательно.
var _video: VideoStreamPlayer
var _scene: Node
var _hold := 0.0
var _skip_bar: ColorRect
var _skip_label: Label
var _done := false
## Онлайн: общая катсцена (NetCutscene). Пропуск — голосованием, конец — вместе.
var shared: Node
var _ended := false
## Онлайн: катсцена загружена, но стоит за чёрным экраном, пока не готовы все.
var held := false
var _curtain: ColorRect
var _scene_mode := Node.PROCESS_MODE_INHERIT
var _run_t := 0.0
var _limit := 0.0          ## Видео: страховочный предел длины.


static func exists(name: String) -> bool:
	return ResourceLoader.exists(SCENE_DIR + name + ".tscn") or ResourceLoader.exists(DIR + name + ".ogv")


func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not exists(cutscene):
		_finish.call_deferred()
		return
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	if ResourceLoader.exists(SCENE_DIR + cutscene + ".tscn"):
		# Сцена в движке (например, вступление в лесу): сама шлёт finished.
		_scene = (load(SCENE_DIR + cutscene + ".tscn") as PackedScene).instantiate()
		add_child(_scene)
		_scene.finished.connect(_natural_end)
		_watch_scene()
	else:
		_video = VideoStreamPlayer.new()
		_video.stream = load(DIR + cutscene + ".ogv")
		_video.expand = true
		_video.bus = &"SFX"
		_video.volume_db = -3.5 if cutscene.begins_with("boss_") else -1.5
		add_child(_video)
		Settings.center_43(_video) # видео 4:3 не растягиваем на широкий экран
		_video.finished.connect(_natural_end)
		_video.play()
		# Страховка: если видео застряло (нет звуковой карты, слабый ПК), катсцена
		# всё равно закончится чуть позже своей длины.
		var length := _video.get_stream_length()
		if length <= 0.0:
			length = 12.0
		_limit = length + 1.5
	# Та же VHS-плёнка, что и в игре, поверх видео.
	var vhs := VhsLayer.new()
	vhs.layer = layer + 1
	vhs.stress = 0.25
	add_child(vhs)
	var box := Settings.frame_43(self) # подписи — в координатах кадра 960×720
	if caption != "":
		var cap := Label.new()
		cap.text = tr(caption)
		cap.position = Vector2(0, 640)
		cap.size = Vector2(960, 40)
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cap.add_theme_font_override("font", preload("res://assets/fonts/PressStart2P-Regular.ttf"))
		cap.add_theme_font_size_override("font_size", 18)
		cap.add_theme_color_override("font_color", Color(0.95, 0.9, 0.8))
		box.add_child(cap)
	_skip_label = Label.new()
	_skip_label.text = tr("CUTSCENE_SKIP")
	_skip_label.position = Vector2(0, 690)
	_skip_label.size = Vector2(936, 20)
	_skip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_skip_label.add_theme_font_size_override("font_size", 12)
	_skip_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.5))
	box.add_child(_skip_label)
	_skip_bar = ColorRect.new()
	_skip_bar.color = Color(1, 1, 1, 0.7)
	_skip_bar.position = Vector2(760, 712)
	_skip_bar.size = Vector2(0, 3)
	box.add_child(_skip_bar)


## Wait until the in-engine scene ends by itself; leave only if its clock stops.
func _watch_scene() -> void:
	var seen := -1.0
	while not _done and is_instance_valid(_scene):
		await get_tree().create_timer(6.0, true, false, true).timeout
		if _done or not is_instance_valid(_scene):
			return
		if held:
			seen = -1.0
			continue
		var now := float(_scene.get("time"))
		if now <= seen:
			_natural_end()
			return
		seen = now


func _process(delta: float) -> void:
	if _done or held or (_video == null and _scene == null):
		return
	if _video:
		_run_t += delta / maxf(Engine.time_scale, 0.01)
		if _run_t > _limit:
			_natural_end()
	var held := Input.is_action_pressed("interact") or Input.is_action_pressed("pause") or Input.is_action_pressed("jump")
	_hold = _hold + delta if held else maxf(_hold - delta * 2.0, 0.0)
	_skip_bar.size.x = 176.0 * clampf(_hold / SKIP_HOLD, 0.0, 1.0)
	if _hold >= SKIP_HOLD:
		if is_instance_valid(shared):
			shared.vote()
		else:
			_finish()


## Остановить в самом начале (сразу после показа).
func hold() -> void:
	held = true
	if _scene:
		_scene_mode = _scene.process_mode
		_scene.process_mode = Node.PROCESS_MODE_DISABLED
	if _video:
		_video.paused = true
	_curtain = ColorRect.new()
	_curtain.color = Color.BLACK
	_curtain.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_curtain)


func release() -> void:
	if not held:
		return
	held = false
	if _scene:
		_scene.process_mode = _scene_mode
	if _video:
		_video.paused = false
	_curtain.queue_free()


func set_skip_text(t: String) -> void:
	if _skip_label and _skip_label.text != t:
		_skip_label.text = t


## Досмотрели до конца. В онлайне ждём на последнем кадре остальных.
func _natural_end() -> void:
	if _done or _ended:
		return
	if is_instance_valid(shared):
		_ended = true
		shared.local_end()
	else:
		_finish()


func _finish() -> void:
	if _done:
		return
	_done = true
	if _video:
		_video.stop()
	finished.emit()
	queue_free()
