extends SceneTree
## Рендер логотипа из SVG в PNG (прозрачный фон).
## godot --headless --path . --script res://ui_kit/tools/render_logo.gd [-- --preview=/tmp/dir]
## Пишет ui_kit/branding/logo_en.png, logo_ru.png (~1600 px), icon_256.png.
## --preview: дополнительно кладёт копии на тёмном и светлом фоне и мелкие версии.

const DIR := "res://ui_kit/branding/"
const LOGO_WIDTH := 1600.0


func _init() -> void:
	var preview := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--preview="):
			preview = a.substr(10)
	if preview != "":
		DirAccess.make_dir_recursive_absolute(preview)
	for lang in ["en", "ru"]:
		var svg := FileAccess.get_file_as_string(DIR + "logo_%s.svg" % lang)
		var probe := Image.new()
		probe.load_svg_from_string(svg, 1.0)
		var sc := LOGO_WIDTH / float(probe.get_width())
		var img := Image.new()
		var err := img.load_svg_from_string(svg, sc)
		if err != OK:
			push_error("svg error %s" % lang)
			continue
		img.save_png(ProjectSettings.globalize_path(DIR + "logo_%s.png" % lang))
		print("logo_%s.png %dx%d" % [lang, img.get_width(), img.get_height()])
		if preview != "":
			_previews(img, preview, "logo_" + lang)
	var isvg := FileAccess.get_file_as_string(DIR + "icon.svg")
	var icon := Image.new()
	icon.load_svg_from_string(isvg, 1.0)
	icon.save_png(ProjectSettings.globalize_path(DIR + "icon_256.png"))
	print("icon_256.png %dx%d" % [icon.get_width(), icon.get_height()])
	if preview != "":
		_previews(icon, preview, "icon")
		for s in [64, 32]:
			var small := icon.duplicate() as Image
			small.resize(s, s, Image.INTERPOLATE_LANCZOS)
			var bg := _bg(Vector2i(s * 4, s * 2), Color(0.18, 0.18, 0.2))
			bg.blend_rect(small, Rect2i(Vector2i.ZERO, small.get_size()), Vector2i(8, 8))
			bg.save_png(preview.path_join("icon_%d.png" % s))
	quit()


func _bg(size: Vector2i, c: Color) -> Image:
	var bg := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	bg.fill(c)
	return bg


func _previews(img: Image, dir: String, name: String) -> void:
	var pad := 60
	var dark := _bg(img.get_size() + Vector2i(pad * 2, pad * 2), Color(0.04, 0.035, 0.03))
	dark.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(pad, pad))
	dark.save_png(dir.path_join(name + "_dark.png"))
	var lite := _bg(img.get_size() + Vector2i(pad * 2, pad * 2), Color(0.42, 0.37, 0.2))
	lite.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(pad, pad))
	lite.save_png(dir.path_join(name + "_olive.png"))
	# мелкая версия ~300 px
	var small := img.duplicate() as Image
	var w := 300
	small.resize(w, int(float(img.get_height()) * w / img.get_width()), Image.INTERPOLATE_LANCZOS)
	var sb := _bg(small.get_size() + Vector2i(40, 40), Color(0.04, 0.035, 0.03))
	sb.blend_rect(small, Rect2i(Vector2i.ZERO, small.get_size()), Vector2i(20, 20))
	sb.save_png(dir.path_join(name + "_300.png"))
