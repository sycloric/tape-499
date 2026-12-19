extends SceneTree
## Собирает тему интерфейса (ui/theme.tres): шрифты, кнопки, слайдеры,
## выпадающие списки. Запуск: godot --headless --script res://tools/build_theme.gd

const OSWALD := "res://assets/fonts/Oswald-Variable.ttf"
const MONO := "res://assets/fonts/PTMono-Regular.ttf"

const TEXT := Color(0.86, 0.83, 0.72)
const TEXT_DIM := Color(0.62, 0.6, 0.52)
const ACCENT := Color(0.96, 0.86, 0.5)
const PANEL := Color(0.04, 0.04, 0.035, 0.88)


func _sb(bg: Color, border := Color(0, 0, 0, 0), bw := 0, margin := 10.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.content_margin_left = margin
	s.content_margin_right = margin
	s.content_margin_top = margin * 0.5
	s.content_margin_bottom = margin * 0.5
	s.anti_aliasing = false
	return s


func _init() -> void:
	var t := Theme.new()
	var oswald := FontVariation.new()
	oswald.base_font = load(OSWALD)
	oswald.variation_opentype = {"wght": 450}
	var oswald_bold := FontVariation.new()
	oswald_bold.base_font = load(OSWALD)
	oswald_bold.variation_opentype = {"wght": 650}
	var mono: Font = load(MONO)
	t.default_font = oswald
	t.default_font_size = 22

	# Кнопки: без фона, при наведении — полоса слева и яркий текст.
	var empty := _sb(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 12.0)
	var hover := _sb(Color(1, 1, 1, 0.06), ACCENT, 0, 12.0)
	hover.border_width_left = 3
	var pressed := hover.duplicate()
	pressed.bg_color = Color(1, 1, 1, 0.12)
	var focus := _sb(Color(0, 0, 0, 0), Color(ACCENT, 0.6), 0, 12.0)
	focus.border_width_left = 3
	for type in ["Button", "MenuButton", "OptionButton", "CheckButton", "CheckBox"]:
		t.set_stylebox("normal", type, empty)
		t.set_stylebox("hover", type, hover)
		t.set_stylebox("pressed", type, pressed)
		t.set_stylebox("hover_pressed", type, pressed)
		t.set_stylebox("focus", type, focus)
		t.set_stylebox("disabled", type, empty)
		t.set_color("font_color", type, TEXT)
		t.set_color("font_hover_color", type, ACCENT)
		t.set_color("font_pressed_color", type, ACCENT)
		t.set_color("font_hover_pressed_color", type, ACCENT)
		t.set_color("font_focus_color", type, ACCENT)
		t.set_color("font_disabled_color", type, Color(TEXT_DIM, 0.5))
	var opt_normal := _sb(Color(1, 1, 1, 0.05), Color(1, 1, 1, 0.12), 1, 10.0)
	var opt_hover := _sb(Color(1, 1, 1, 0.1), ACCENT, 1, 10.0)
	t.set_stylebox("normal", "OptionButton", opt_normal)
	t.set_stylebox("hover", "OptionButton", opt_hover)
	t.set_stylebox("pressed", "OptionButton", opt_hover)
	t.set_stylebox("focus", "OptionButton", opt_hover)
	t.set_font_size("font_size", "OptionButton", 19)
	t.set_font_size("font_size", "CheckButton", 20)

	# Выпадающее меню.
	t.set_stylebox("panel", "PopupMenu", _sb(Color(0.07, 0.07, 0.06, 0.98), Color(1, 1, 1, 0.15), 1, 6.0))
	t.set_stylebox("hover", "PopupMenu", _sb(Color(ACCENT, 0.18)))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", ACCENT)
	t.set_font("font", "PopupMenu", oswald)
	t.set_font_size("font_size", "PopupMenu", 19)

	# Слайдеры.
	var track := _sb(Color(1, 1, 1, 0.14), Color(0, 0, 0, 0), 0, 0.0)
	track.content_margin_top = 2
	track.content_margin_bottom = 2
	var fill := _sb(Color(ACCENT, 0.85), Color(0, 0, 0, 0), 0, 0.0)
	fill.content_margin_top = 2
	fill.content_margin_bottom = 2
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	var grab := Image.create(14, 14, false, Image.FORMAT_RGBA8)
	grab.fill(Color(0, 0, 0, 0))
	for y in 14:
		for x in 14:
			if Vector2(x - 6.5, y - 6.5).length() < 6.0:
				grab.set_pixel(x, y, ACCENT)
	var grab_tex := ImageTexture.create_from_image(grab)
	t.set_icon("grabber", "HSlider", grab_tex)
	t.set_icon("grabber_highlight", "HSlider", grab_tex)

	# Панели, вкладки, подписи.
	t.set_stylebox("panel", "PanelContainer", _sb(PANEL, Color(1, 1, 1, 0.1), 1, 18.0))
	t.set_stylebox("panel", "Panel", _sb(PANEL, Color(1, 1, 1, 0.1), 1, 18.0))
	t.set_color("font_color", "Label", TEXT)
	t.set_font_size("font_size", "Label", 20)
	var tab_sel := _sb(Color(1, 1, 1, 0.08), ACCENT, 0, 14.0)
	tab_sel.border_width_bottom = 3
	var tab_un := _sb(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 14.0)
	var tab_hov := _sb(Color(1, 1, 1, 0.05), Color(ACCENT, 0.5), 0, 14.0)
	tab_hov.border_width_bottom = 2
	t.set_stylebox("tab_selected", "TabBar", tab_sel)
	t.set_stylebox("tab_unselected", "TabBar", tab_un)
	t.set_stylebox("tab_hovered", "TabBar", tab_hov)
	t.set_stylebox("tab_focus", "TabBar", tab_hov)
	t.set_color("font_selected_color", "TabBar", ACCENT)
	t.set_color("font_unselected_color", "TabBar", TEXT_DIM)
	t.set_color("font_hovered_color", "TabBar", TEXT)
	t.set_font("font", "TabBar", oswald_bold)
	t.set_font_size("font_size", "TabBar", 21)
	t.set_stylebox("panel", "TabContainer", _sb(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 4.0))
	t.set_stylebox("tabbar_background", "TabContainer", _sb(Color(0, 0, 0, 0), Color(1, 1, 1, 0.1), 0, 0.0))
	var sc := _sb(Color(1, 1, 1, 0.04), Color(0, 0, 0, 0), 0, 0.0)
	var grabber := _sb(Color(1, 1, 1, 0.25), Color(0, 0, 0, 0), 0, 0.0)
	t.set_stylebox("scroll", "VScrollBar", sc)
	t.set_stylebox("grabber", "VScrollBar", grabber)
	t.set_stylebox("grabber_highlight", "VScrollBar", _sb(Color(ACCENT, 0.6)))
	t.set_stylebox("grabber_pressed", "VScrollBar", _sb(Color(ACCENT, 0.8)))
	t.set_type_variation("MonoLabel", "Label")
	t.set_font("font", "MonoLabel", mono)
	t.set_font_size("font_size", "MonoLabel", 17)
	t.set_color("font_color", "MonoLabel", TEXT_DIM)
	t.set_type_variation("TitleLabel", "Label")
	t.set_font("font", "TitleLabel", oswald_bold)
	t.set_font_size("font_size", "TitleLabel", 34)
	t.set_color("font_color", "TitleLabel", TEXT)
	DirAccess.make_dir_recursive_absolute("res://ui")
	var err := ResourceSaver.save(t, "res://ui/theme.tres")
	print("theme saved: ", err)
	quit()
