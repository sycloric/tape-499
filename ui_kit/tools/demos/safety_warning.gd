extends RefCounted
## Демо экрана предупреждения: начало (кнопка заполняется), после задержки,
## со включённым щадящим режимом.

func run(s) -> void:
	var st: Node = s.get_node("/root/Settings")
	st.set_value("reduce_flashing", false)
	var w := SafetyWarning.new()
	s.root_ui.add_child(w)
	await s.wait(0.9)
	await s.shot("safety_initial")
	await s.wait(1.6)
	await s.shot("safety_ready")
	w._toggle.button_pressed = true
	await s.wait(0.5)
	print("CALM AFTER TOGGLE ", st.calm())
	await s.shot("safety_calm_on")
	st.set_value("reduce_flashing", false)
