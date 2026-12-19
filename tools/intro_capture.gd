extends Node
## Кадры вступительной катсцены: INTRO_OUT — папка, INTRO_TIMES — секунды через запятую.
var times: Array = []
var out := ""
var cp: CutscenePlayer
var scene: Node
var t0 := 0

func _ready() -> void:
	out = OS.get_environment("INTRO_OUT")
	for s in OS.get_environment("INTRO_TIMES").split(","):
		times.append(float(s))
	cp = CutscenePlayer.new()
	cp.cutscene = "intro"
	add_child(cp)
	cp.finished.connect(func(): print("FINISHED at ", Time.get_ticks_msec() - t0); get_tree().quit())
	await get_tree().process_frame
	scene = cp._scene
	t0 = Time.get_ticks_msec()
	print("scene ", scene)

func _process(_d: float) -> void:
	if scene == null or not is_instance_valid(scene) or times.is_empty():
		return
	var tt: float = scene.time
	if tt >= float(times[0]):
		var at: float = times.pop_front()
		get_viewport().get_texture().get_image().save_png("%s/intro_%05.1f.png" % [out, at])
		print("SHOT ", at, " (scene t ", snappedf(tt, 0.01), ", fps ", Engine.get_frames_per_second(), ")")
