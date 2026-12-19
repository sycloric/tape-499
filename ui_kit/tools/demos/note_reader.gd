extends RefCounted
## Демо чтения записок: страницы 1 и 2, вторая записка.

func run(s) -> void:
	s.fake_bg()
	var pages: Array[String] = ["UI_NOTE1_P1", "UI_NOTE1_P2", "UI_NOTE1_P3"]
	var n := NoteReader.open(s.get_tree(), "UI_NOTE1_TITLE", pages)
	n.capture_mouse_on_close = false
	await s.wait(0.25)
	await s.shot("note_opening")
	await s.wait(1.1)
	await s.shot("note_p1")
	n.turn(1)
	await s.wait(0.12)
	await s.shot("note_turning")
	await s.wait(0.9)
	n._arrows[1].set_meta("hot", 1.0)
	await s.wait(0.3)
	await s.shot("note_p2")
	n.close()
	await s.wait(0.5)
	var pages2: Array[String] = ["UI_NOTE2_P1", "UI_NOTE2_P2"]
	var n2 := NoteReader.open(s.get_tree(), "UI_NOTE2_TITLE", pages2)
	n2.capture_mouse_on_close = false
	await s.wait(1.2)
	await s.shot("note2_p1")
	n2.close()
	await s.wait(0.5)
