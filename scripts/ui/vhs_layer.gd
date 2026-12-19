class_name VhsLayer
extends CanvasLayer
## VHS-эффект поверх картинки и надписи «видеокамеры» (REC, счётчик, дата).
## Сила берётся из настроек, stress и rewind меняет игра.

const MATERIAL := preload("res://materials/vhs_material.tres")
const MONO := preload("res://assets/fonts/PTMono-Regular.ttf")
const MONTHS := ["JAN.", "FEB.", "MAR.", "APR.", "MAY", "JUN.", "JUL.", "AUG.", "SEP.", "OCT.", "NOV.", "DEC."]

var show_camera_text := true
var stress := 0.0
var rewind := 0.0
var _screen: ColorRect
var _mat: ShaderMaterial
var _hud: Control
var _rec: Label
var _counter: Label
var _clock: Label
var _rew: Label
var _t := 0.0


func _ready() -> void:
	layer = 60
	_screen = ColorRect.new()
	_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = MATERIAL.duplicate()
	_screen.material = _mat
	add_child(_screen)

	_hud = Control.new()
	_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hud)
	# Надписи привязаны к настоящим углам экрана (в 16:9 — к краям широкого кадра).
	# Отступы те же, что в кадре 960×720: REC (48,36), SP (830,36), счётчик (48,660), часы 640–912.
	_rec = _label("●REC", Vector2(0, 0), Vector2(48, 36), Vector2(260, 40), 26, Color(1, 1, 1, 0.92))
	_counter = _label("", Vector2(0, 1), Vector2(48, -60), Vector2(260, 34), 22, Color(1, 1, 1, 0.85))
	_clock = _label("", Vector2(1, 1), Vector2(-320, -90), Vector2(272, 60), 22, Color(1, 1, 1, 0.85))
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_label("SP", Vector2(1, 0), Vector2(-130, 36), Vector2(82, 34), 22, Color(1, 1, 1, 0.85))
	_rew = _label("", Vector2(0.5, 0.5), Vector2(-100, -30), Vector2(200, 60), 40, Color(1, 1, 1, 0.95))
	_rew.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	get_viewport().size_changed.connect(_fit_tape)
	_fit_tape()
	Settings.changed.connect(_apply)
	_apply()


## Метка с якорем anchor (0..1 по экрану) и смещением pos от него.
func _label(text: String, anchor: Vector2, pos: Vector2, box: Vector2, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.anchor_left = anchor.x
	l.anchor_right = anchor.x
	l.anchor_top = anchor.y
	l.anchor_bottom = anchor.y
	l.offset_left = pos.x
	l.offset_top = pos.y
	l.offset_right = pos.x + box.x
	l.offset_bottom = pos.y + box.y
	l.add_theme_font_override("font", MONO)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(l)
	return l


func _apply() -> void:
	var on := bool(Settings.get_value("vhs"))
	_screen.visible = on
	_hud.visible = on and show_camera_text
	_mat.set_shader_parameter("effect_strength", float(Settings.get_value("vhs_strength")))


## «Плёнка» шейдера: 640 строк по ширине для 4:3, шире кадр — больше столбцов,
## чтобы зерно и размытие по строке были одинаковыми в 4:3 и 16:9.
func _fit_tape() -> void:
	var vs := get_viewport().get_visible_rect().size
	var aspect := vs.x / maxf(vs.y, 1.0)
	_mat.set_shader_parameter("tape_resolution", Vector2(640.0 * aspect / (4.0 / 3.0), 360.0))


func set_enabled(on: bool) -> void:
	Settings.set_value("vhs", on)


func _process(delta: float) -> void:
	_t += delta
	# щадящий режим: стресс и перемотка мягче, без мерцающих полос
	var calm := Settings.calm()
	_mat.set_shader_parameter("calm", 1.0 if calm else 0.0)
	_mat.set_shader_parameter("stress", stress * (0.35 if calm else 1.0))
	_mat.set_shader_parameter("rewind", rewind * (0.4 if calm else 1.0))
	if not _hud.visible:
		return
	if rewind > 0.05:
		_rew.text = tr("REWIND")
		_rew.visible = fmod(_t, 0.6) < 0.4
		_rec.visible = false
	else:
		_rew.visible = false
		_rec.visible = fmod(_t, 1.0) < 0.6
	var s := int(_t)
	_counter.text = "%d:%02d:%02d" % [s / 3600, (s / 60) % 60, s % 60]
	var dt := Time.get_datetime_dict_from_system()
	var hour: int = dt["hour"]
	var h12 := hour % 12
	if h12 == 0:
		h12 = 12
	_clock.text = "%s %d:%02d\n%s %d %d" % ["AM" if hour < 12 else "PM", h12, int(dt["minute"]),
		MONTHS[int(dt["month"]) - 1], int(dt["day"]), 1997]
