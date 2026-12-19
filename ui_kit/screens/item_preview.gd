class_name OsdItemPreview
extends Control
## Живое превью предмета: 3D-модель (Models.item) крутится в своём SubViewport,
## как в хотбаре. Нет модели — рисуем иконку UIStyle.icon(id), нет и её —
## простой значок-заглушку. Используется в магазине и инвентаре.

## Крутить модель.
@export var spin := true
## Скорость вращения (рад/с).
@export var spin_speed := 0.9
## Перерисовывать каждый кадр (false — один кадр и стоп, дешевле).
@export var live := true
## Множитель яркости/цвета картинки (для «погасших» ячеек).
@export var tint := Color.WHITE:
	set(v):
		tint = v
		if _tex:
			_tex.modulate = v
		queue_redraw()

var item_id := ""

var _vp: SubViewport
var _tex: TextureRect
var _pivot: Node3D
var _cam: Camera3D
var _model: Node3D
var _has_model := false
var _wobble := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_vp = SubViewport.new()
	_vp.size = Vector2i(256, 256)
	_vp.transparent_bg = true
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_vp)
	_pivot = Node3D.new()
	_vp.add_child(_pivot)
	_cam = Camera3D.new()
	_cam.fov = 28.0
	_cam.position = Vector3(0, 0, 1)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.78, 0.74, 0.66)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_cam.environment = env
	_vp.add_child(_cam)
	# Тёплый «натриевый» ключевой свет и холодный контровой.
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(-0.7, 0.6, 0)
	key.light_energy = 1.7
	key.light_color = Color(1.0, 0.86, 0.66)
	_vp.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation = Vector3(-0.2, 2.8, 0)
	rim.light_energy = 1.0
	rim.light_color = Color(0.7, 0.8, 1.0)
	_vp.add_child(rim)
	_tex = TextureRect.new()
	_tex.texture = _vp.get_texture()
	_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tex.modulate = tint
	add_child(_tex)
	resized.connect(_fit_viewport)
	_fit_viewport()
	if item_id != "":
		set_item(item_id)


func _fit_viewport() -> void:
	if _vp == null:
		return
	# Рендерим с запасом по разрешению — края моделей не «лесенкой».
	var s := size * 1.5
	_vp.size = Vector2i(maxi(int(s.x), 16), maxi(int(s.y), 16))
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if live else SubViewport.UPDATE_ONCE


## Показать предмет (пустая строка — ничего).
func set_item(id: String) -> void:
	item_id = id
	if _pivot == null:
		return
	for c in _pivot.get_children():
		c.queue_free()
	_model = null
	_has_model = false
	_pivot.rotation = Vector3.ZERO
	if id != "":
		var m := Models.item(id)
		if m.find_children("*", "MeshInstance3D", true, false).is_empty():
			m.free()
		else:
			m.scale = Vector3.ONE
			_pivot.add_child(m)
			_frame(m, id)
			_model = m
			_has_model = true
	_tex.visible = _has_model
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if live else SubViewport.UPDATE_ONCE
	queue_redraw()


## Есть ли настоящая 3D-модель (иначе рисуется иконка).
func has_model() -> bool:
	return _has_model


func set_live(on: bool) -> void:
	live = on
	if _vp:
		_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_ONCE


## Короткое «покачивание» модели (например при выборе).
func nudge() -> void:
	_wobble = 1.0


func _frame(m: Node3D, id: String) -> void:
	# Кладём красиво: вытянутые предметы — по диагонали (как в хотбаре).
	match id:
		"flashlight":
			m.rotation = Vector3(0, PI * 0.5, 0)
		"flashlight_pro", "battery", "vitamins", "lockpick", "key":
			m.rotation = Vector3(0, 0, -0.75)
		"nvg":
			m.rotation = Vector3(0.35, 0.5, 0)
	var b := Models.bounds(_pivot)
	m.position -= b.get_center()
	var radius := maxf(b.size.length() * 0.5, 0.001)
	_cam.position = Vector3(0, 0, radius / tan(deg_to_rad(_cam.fov * 0.5)) * 0.95)
	_cam.near = 0.002


func _process(delta: float) -> void:
	if not _has_model or not live:
		return
	if spin:
		_pivot.rotation.y += delta * spin_speed
	if _wobble > 0.0:
		_wobble = move_toward(_wobble, 0.0, delta * 2.5)
		_pivot.rotation.z = sin(_wobble * 18.0) * 0.12 * _wobble
	else:
		_pivot.rotation.z = 0.0


func _draw() -> void:
	if _has_model or item_id == "":
		return
	# Запасной вариант: нарисованная иконка или простой значок.
	var tex := UIStyle.icon(item_id)
	var r := Rect2(Vector2.ZERO, size)
	var side := minf(size.x, size.y) * 0.62
	var ir := Rect2(r.get_center() - Vector2(side, side) * 0.5, Vector2(side, side))
	if tex:
		draw_texture_rect(tex, ir, false, Color(UIStyle.BONE, tint.a) * Color(tint, 1.0))
		return
	var col := Color(UIStyle.BONE_DIM, 0.8 * tint.a)
	UIStyle.draw_chamfer(self, ir.grow(-side * 0.12), side * 0.14, Color(0, 0, 0, 0), col, 2.0)
	var f := UIStyle.mono(true)
	var letter := item_id.substr(0, 1).to_upper()
	var fs := int(side * 0.4)
	draw_string(f, Vector2(ir.position.x, ir.get_center().y + fs * 0.36), letter,
		HORIZONTAL_ALIGNMENT_CENTER, ir.size.x, fs, col)
