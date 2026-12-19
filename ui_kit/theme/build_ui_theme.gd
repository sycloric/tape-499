extends SceneTree
## Собирает тему «NIGHT SHIFT OSD» в ui_kit/theme/osd_theme.tres.
## Это база для штатных контролов (списки, вкладки, прокрутка, подписи);
## главные кнопки, панели, ползунки и переключатели рисуют себя сами (ui_kit/widgets).
## Запуск: godot --headless --path . --script res://ui_kit/theme/build_ui_theme.gd

const OUT := "res://ui_kit/theme/osd_theme.tres"


func _sb(bg: Color, border := Color(0, 0, 0, 0), bw := 0, mx := 12.0, my := 6.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.content_margin_left = mx
	s.content_margin_right = mx
	s.content_margin_top = my
	s.content_margin_bottom = my
	s.anti_aliasing = false
	return s


func _tex(w: int, h: int, painter: Callable) -> ImageTexture:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	painter.call(img)
	return ImageTexture.create_from_image(img)


func _init() -> void:
	var B := UIStyle.BONE
	var D := UIStyle.BONE_DIM
	var A := UIStyle.AMBER
	var I := UIStyle.INK
	var t := Theme.new()
	t.default_font = UIStyle.heading(480, 1)
	t.default_font_size = 21

	# --- Подписи
	t.set_color("font_color", "Label", B)
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.6))
	t.set_constant("shadow_offset_x", "Label", 1)
	t.set_constant("shadow_offset_y", "Label", 2)
	t.set_font_size("font_size", "Label", 20)
	t.set_type_variation("MonoLabel", "Label")
	t.set_font("font", "MonoLabel", UIStyle.mono())
	t.set_font_size("font_size", "MonoLabel", 15)
	t.set_color("font_color", "MonoLabel", D)
	t.set_type_variation("TitleLabel", "Label")
	t.set_font("font", "TitleLabel", UIStyle.heading(620, 4))
	t.set_font_size("font_size", "TitleLabel", 34)
	t.set_color("font_color", "TitleLabel", B)
	t.set_type_variation("OsdCaption", "Label")
	t.set_font("font", "OsdCaption", UIStyle.mono(true))
	t.set_font_size("font_size", "OsdCaption", 13)
	t.set_color("font_color", "OsdCaption", D)

	# --- Обычные кнопки (там, где не OsdButton): текст + янтарная полоса слева.
	var empty := _sb(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 12.0)
	var hover := _sb(Color(A, 0.16), A, 0, 12.0)
	hover.border_width_left = 3
	var pressed := _sb(Color(A, 0.85), A, 0, 12.0)
	var focus := _sb(Color(0, 0, 0, 0), Color(A, 0.7), 0, 12.0)
	focus.border_width_left = 3
	for type in ["Button", "MenuButton", "CheckButton", "CheckBox", "LinkButton"]:
		t.set_stylebox("normal", type, empty)
		t.set_stylebox("hover", type, hover)
		t.set_stylebox("pressed", type, pressed)
		t.set_stylebox("hover_pressed", type, pressed)
		t.set_stylebox("focus", type, focus)
		t.set_stylebox("disabled", type, empty)
		t.set_color("font_color", type, B)
		t.set_color("font_hover_color", type, A)
		t.set_color("font_pressed_color", type, I)
		t.set_color("font_hover_pressed_color", type, I)
		t.set_color("font_focus_color", type, A)
		t.set_color("font_disabled_color", type, Color(D, 0.45))
		t.set_font("font", type, UIStyle.heading(540, 2))

	# --- Выпадающий список: ячейка-«дисплей» с кареткой ▼.
	var o_norm := _sb(Color(I, 0.65), Color(B, 0.2), 1, 12.0, 5.0)
	var o_hov := _sb(Color(I, 0.8), A, 1, 12.0, 5.0)
	var o_press := _sb(Color(A, 0.2), A, 1, 12.0, 5.0)
	t.set_stylebox("normal", "OptionButton", o_norm)
	t.set_stylebox("hover", "OptionButton", o_hov)
	t.set_stylebox("pressed", "OptionButton", o_press)
	t.set_stylebox("hover_pressed", "OptionButton", o_press)
	t.set_stylebox("focus", "OptionButton", o_hov)
	t.set_stylebox("disabled", "OptionButton", _sb(Color(I, 0.4), Color(B, 0.08), 1, 12.0, 5.0))
	t.set_font("font", "OptionButton", UIStyle.mono(true))
	t.set_font_size("font_size", "OptionButton", 15)
	t.set_color("font_color", "OptionButton", B)
	t.set_color("font_hover_color", "OptionButton", A)
	t.set_color("font_pressed_color", "OptionButton", A)
	t.set_color("font_focus_color", "OptionButton", A)
	t.set_color("font_disabled_color", "OptionButton", Color(D, 0.45))
	t.set_icon("arrow", "OptionButton", _tex(12, 8, func(img: Image):
		for y in 6:
			for x in range(y, 11 - y):
				img.set_pixel(x, y + 1, A)))
	t.set_constant("arrow_margin", "OptionButton", 10)

	# --- Выпадающее меню.
	var pm := _sb(Color(0.055, 0.05, 0.04, 0.98), Color(A, 0.55), 1, 6.0, 6.0)
	t.set_stylebox("panel", "PopupMenu", pm)
	t.set_stylebox("hover", "PopupMenu", _sb(A, Color(0, 0, 0, 0), 0, 6.0, 2.0))
	t.set_color("font_color", "PopupMenu", B)
	t.set_color("font_hover_color", "PopupMenu", I)
	t.set_color("font_disabled_color", "PopupMenu", Color(D, 0.4))
	t.set_font("font", "PopupMenu", UIStyle.mono(true))
	t.set_font_size("font_size", "PopupMenu", 15)
	t.set_constant("v_separation", "PopupMenu", 8)
	var radio_on := _tex(10, 10, func(img: Image):
		img.fill_rect(Rect2i(1, 1, 8, 8), A))
	var radio_off := _tex(10, 10, func(img: Image):
		for i in 10:
			img.set_pixel(i, 0, Color(B, 0.4)); img.set_pixel(i, 9, Color(B, 0.4))
			img.set_pixel(0, i, Color(B, 0.4)); img.set_pixel(9, i, Color(B, 0.4)))
	t.set_icon("radio_checked", "PopupMenu", radio_on)
	t.set_icon("radio_unchecked", "PopupMenu", radio_off)
	t.set_icon("checked", "PopupMenu", radio_on)
	t.set_icon("unchecked", "PopupMenu", radio_off)

	# --- Ползунки (штатные; TapeSlider рисует себя сам).
	var track := _sb(Color(UIStyle.MILDEW, 0.5), Color(0, 0, 0, 0), 0, 0.0, 3.0)
	var fill := _sb(Color(A, 0.9), Color(0, 0, 0, 0), 0, 0.0, 3.0)
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	var grab := _tex(6, 20, func(img: Image): img.fill(A))
	t.set_icon("grabber", "HSlider", grab)
	t.set_icon("grabber_highlight", "HSlider", grab)

	# --- Панели.
	t.set_stylebox("panel", "PanelContainer", UIStyle.panel_box())
	t.set_stylebox("panel", "Panel", UIStyle.panel_box())
	t.set_stylebox("panel", "TooltipPanel", _sb(Color(0.055, 0.05, 0.04, 0.97), Color(A, 0.6), 1, 10.0, 6.0))
	t.set_font("font", "TooltipLabel", UIStyle.mono())
	t.set_font_size("font_size", "TooltipLabel", 14)
	t.set_color("font_color", "TooltipLabel", B)

	# --- Вкладки: как главы на кассете, выбранная — янтарный «ярлык».
	var tab_sel := _sb(Color(A, 1.0), Color(0, 0, 0, 0), 0, 14.0, 5.0)
	var tab_un := _sb(Color(0, 0, 0, 0), Color(B, 0.18), 0, 14.0, 5.0)
	tab_un.border_width_bottom = 1
	var tab_hov := _sb(Color(A, 0.14), A, 0, 14.0, 5.0)
	tab_hov.border_width_bottom = 2
	t.set_stylebox("tab_selected", "TabBar", tab_sel)
	t.set_stylebox("tab_unselected", "TabBar", tab_un)
	t.set_stylebox("tab_hovered", "TabBar", tab_hov)
	t.set_stylebox("tab_focus", "TabBar", _sb(Color(0, 0, 0, 0), B, 1, 14.0, 5.0))
	t.set_stylebox("tab_disabled", "TabBar", tab_un)
	t.set_color("font_selected_color", "TabBar", I)
	t.set_color("font_unselected_color", "TabBar", D)
	t.set_color("font_hovered_color", "TabBar", B)
	t.set_font("font", "TabBar", UIStyle.mono(true))
	t.set_font_size("font_size", "TabBar", 15)
	t.set_constant("h_separation", "TabBar", 4)
	t.set_stylebox("panel", "TabContainer", _sb(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 4.0, 10.0))
	t.set_stylebox("tabbar_background", "TabContainer", _sb(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0.0, 0.0))
	t.set_stylebox("tab_selected", "TabContainer", tab_sel)
	t.set_stylebox("tab_unselected", "TabContainer", tab_un)
	t.set_stylebox("tab_hovered", "TabContainer", tab_hov)
	t.set_stylebox("tab_focus", "TabContainer", _sb(Color(0, 0, 0, 0), B, 1, 14.0, 5.0))
	t.set_color("font_selected_color", "TabContainer", I)
	t.set_color("font_unselected_color", "TabContainer", D)
	t.set_color("font_hovered_color", "TabContainer", B)
	t.set_font("font", "TabContainer", UIStyle.mono(true))
	t.set_font_size("font_size", "TabContainer", 15)

	# --- Прокрутка: тонкая «плёнка» с янтарной головкой.
	for sb_type in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", sb_type, _sb(Color(B, 0.05), Color(0, 0, 0, 0), 0, 3.0, 3.0))
		t.set_stylebox("scroll_focus", sb_type, _sb(Color(B, 0.08), Color(0, 0, 0, 0), 0, 3.0, 3.0))
		t.set_stylebox("grabber", sb_type, _sb(Color(B, 0.3)))
		t.set_stylebox("grabber_highlight", sb_type, _sb(Color(A, 0.7)))
		t.set_stylebox("grabber_pressed", sb_type, _sb(A))

	# --- Разделители: пунктир «таймкода».
	var sep := StyleBoxLine.new()
	sep.color = Color(B, 0.14)
	sep.thickness = 1
	t.set_stylebox("separator", "HSeparator", sep)
	t.set_constant("separation", "HSeparator", 14)

	# --- Поля ввода.
	t.set_stylebox("normal", "LineEdit", o_norm)
	t.set_stylebox("focus", "LineEdit", o_hov)
	t.set_font("font", "LineEdit", UIStyle.mono())
	t.set_color("font_color", "LineEdit", B)
	t.set_color("caret_color", "LineEdit", A)
	t.set_color("selection_color", "LineEdit", Color(A, 0.35))

	var err := ResourceSaver.save(t, OUT)
	print("osd theme saved: ", err)
	quit()
