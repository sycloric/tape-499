class_name PzNote
extends PuzzleOverlay
## Записка крупным планом: нажми E на любой подсказке, чтобы прочитать её
## спокойно (крупный текст удобно читать и при плохом зрении).
## params: {"clue": словарь подсказки (см. PuzzleClue)}

var clue := {}


func _build() -> void:
	title_key = "PZ_NOTE_TITLE"
	hint_key = ""
	show_leave = false
	clue = params.get("clue", {})
	Audio.play_2d("pz_paper", -4.0, randf_range(0.95, 1.05))


func _on_key(e: InputEventKey) -> bool:
	if e.physical_keycode in [KEY_E, KEY_SPACE, KEY_ENTER]:
		close(true)
		return true
	return false


func _on_click(_p: Vector2, b: int) -> void:
	if b == MOUSE_BUTTON_LEFT:
		close(true)


func _draw_puzzle(cv: Control) -> void:
	var r := Rect2(150, 110, 660, 480)
	cv.draw_set_transform_matrix(_xf * Transform2D(-0.015, r.get_center()) * Transform2D(0.0, -r.get_center()))
	PuzzleClue.draw_clue(cv, clue, r, true)
	cv.draw_set_transform_matrix(_xf)
	text(Vector2(0, 640), tr("PZ_NOTE_CLOSE"), 15, Color(0.75, 0.72, 0.65), HORIZONTAL_ALIGNMENT_CENTER, VIEW.x)
