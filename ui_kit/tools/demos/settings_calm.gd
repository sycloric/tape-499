extends RefCounted
## Демо: настройки, вкладка «Игра» со строкой «Уменьшить мигание».

func run(s) -> void:
	s.fake_bg()
	var st: Node = s.get_node("/root/Settings")
	st.set_value("reduce_flashing", true)
	var m: SettingsMenu = load("res://scripts/ui/settings_menu.gd").new()
	s.root_ui.add_child(m)
	m.open()
	await s.wait(0.6)
	m._tabs.current_tab = 3
	await s.wait(0.2)
	(m._rows["reduce_flashing"] as Control).grab_focus()
	await s.wait(0.4)
	await s.shot("settings_game_calm")
	st.set_value("reduce_flashing", false)
