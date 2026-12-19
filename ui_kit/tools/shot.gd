extends Node
## Стенд для скриншотов интерфейса (в экспорт не входит).
## godot --path . res://ui_kit/tools/shot.tscn -- --demo=widgets --out=/tmp/shots [--lang=ru]
## Демо — скрипт ui_kit/tools/demos/<имя>.gd с функцией run(stand) (корутина),
## которая строит интерфейс и вызывает await stand.shot("имя").

var out := "/tmp/ui_shots"
var lang := "en"
var root_ui: Control


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var demo := "widgets"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--demo="): demo = a.substr(7)
		elif a.begins_with("--out="): out = a.substr(6)
		elif a.begins_with("--lang="): lang = a.substr(7)
	DirAccess.make_dir_recursive_absolute(out)
	if Engine.has_singleton("Settings") or get_node_or_null("/root/Settings"):
		get_node("/root/Settings").set_value("language", lang)
	TranslationServer.set_locale(lang)
	UIStyle.ensure_strings()
	root_ui = Control.new()
	root_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root_ui)
	var script: GDScript = load("res://ui_kit/tools/demos/%s.gd" % demo)
	var d: Object = script.new()
	await d.run(self)
	print("DEMO DONE ", demo)
	get_tree().quit()


func wait(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout


func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var p := out.path_join("%s_%s.png" % [name, lang])
	img.save_png(p)
	print("SHOT ", p)


## Фон-заглушка, похожий на кадр игры (жёлтая комната в полутьме).
func fake_bg() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	var sh := Shader.new()
	sh.code = "shader_type canvas_item;\nvoid fragment(){ vec2 uv=UV; float v=0.35+0.25*sin(uv.x*40.0)*0.1; vec3 c=mix(vec3(0.42,0.37,0.18),vec3(0.08,0.07,0.04),smoothstep(0.2,1.1,length(uv-vec2(0.55,0.4)))); c*=0.85+0.15*step(0.5,fract(uv.x*14.0)); COLOR=vec4(c,1.0);}"
	var m := ShaderMaterial.new()
	m.shader = sh
	bg.material = m
	root_ui.add_child(bg)
