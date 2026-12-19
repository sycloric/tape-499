class_name CamShake
extends Node
## Тряска камеры игрока: «травма» затухает сама. Сдвигает h/v_offset камеры,
## поэтому не мешает наклонам головы, которые делает сам игрок.

var camera: Camera3D
var trauma := 0.0
var _t := 0.0


## Встряхнуть камеру. amount 0..1 (1 — очень сильно).
static func add(cam: Camera3D, amount: float) -> void:
	if cam == null or not cam.is_inside_tree():
		return
	if Settings.calm():  # щадящий режим: тряска слабее
		amount *= 0.35
	var s: CamShake = cam.get_meta("cam_shake") if cam.has_meta("cam_shake") else null
	if s == null or not is_instance_valid(s):
		s = CamShake.new()
		s.camera = cam
		cam.add_child(s)
		cam.set_meta("cam_shake", s)
	s.trauma = clampf(maxf(s.trauma, amount), 0.0, 1.0)


func _process(delta: float) -> void:
	if camera == null or not is_instance_valid(camera):
		queue_free()
		return
	_t += delta
	trauma = move_toward(trauma, 0.0, delta * 1.4)
	var k := trauma * trauma
	camera.h_offset = (sin(_t * 41.0) * 0.6 + sin(_t * 67.0) * 0.4) * 0.16 * k
	camera.v_offset = (sin(_t * 53.0) * 0.6 + sin(_t * 29.0) * 0.4) * 0.12 * k


func _exit_tree() -> void:
	if camera and is_instance_valid(camera):
		camera.h_offset = 0.0
		camera.v_offset = 0.0
