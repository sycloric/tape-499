class_name Hotbar
extends Control
## Хотбар внизу экрана: 6 скошенных ячеек «NIGHT SHIFT OSD», в каждой — живая
## 3D-модель предмета. 1-я ячейка — фонарик (заряд в процентах), остальные — сумка.
## Выбор: клавиши 1–6 или колесо мыши. Выбранная ячейка приподнимается,
## вокруг защёлкиваются янтарные уголки, над хотбаром — подпись предмета.

signal selected_changed(index: int)

const SLOTS := 6
const SLOT_SIZE := 58
const GAP := 8
const TOTAL_W := SLOTS * SLOT_SIZE + (SLOTS - 1) * GAP
const CUT := 11.0
const CAPTION_MAX := 420.0

var selected := 0
## На сколько пикселей поднять подпись (HUD ставит, когда видны индикаторы).
var caption_lift := 0.0
var _slots: Array[Dictionary] = []
var _caption: PanelContainer
var _cap_name: Label
var _cap_desc: Label
var _name_time := 10.0
var _lift_shown := 0.0
var _t := 0.0
var _built := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UIStyle.ensure_strings()
	# Привязка: низ-центр экрана, над нижним отступом 48 px.
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 1.0
	anchor_bottom = 1.0
	offset_left = -TOTAL_W * 0.5
	offset_right = TOTAL_W * 0.5
	offset_top = -48.0 - SLOT_SIZE
	offset_bottom = -48.0
	for i in SLOTS:
		_slots.append(_make_slot(i, Vector2(i * (SLOT_SIZE + GAP), 0)))
	_make_caption()
	Game.inventory_changed.connect(refresh)
	Game.flashlight_changed.connect(refresh)
	refresh()
	_select(0, false)
	_built = true


func _make_slot(i: int, pos: Vector2) -> Dictionary:
	var holder := Control.new()
	holder.position = pos
	holder.size = Vector2(SLOT_SIZE, SLOT_SIZE)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)

	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.position = Vector2(4, 3)
	svc.size = Vector2(SLOT_SIZE - 8, SLOT_SIZE - 8)
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(svc)
	var vp := SubViewport.new()
	vp.size = Vector2i(120, 120)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_2X
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	svc.add_child(vp)
	var pivot := Node3D.new()
	vp.add_child(pivot)
	var cam := Camera3D.new()
	cam.fov = 28.0
	cam.position = Vector3(0, 0, 1)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.72, 0.66)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	cam.environment = env
	vp.add_child(cam)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(-0.7, 0.6, 0)
	key.light_energy = 1.6
	key.light_color = Color(1.0, 0.92, 0.8)
	vp.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation = Vector3(-0.2, 2.8, 0)
	rim.light_energy = 0.9
	rim.light_color = Color(0.7, 0.8, 1.0)
	vp.add_child(rim)

	# Поверх модели: уголки, номер, количество, полоска прочности.
	var over := Control.new()
	over.set_anchors_preset(Control.PRESET_FULL_RECT)
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(over)
	holder.draw.connect(_draw_slot_back.bind(i))
	over.draw.connect(_draw_slot_front.bind(i))
	return {"holder": holder, "over": over, "vp": vp, "pivot": pivot, "cam": cam, "model": null, "id": "",
		"ratio": -1.0, "segs": 8, "count": "", "lift": 0.0, "snap": 0.0, "flash": 0.0}


func _make_caption() -> void:
	_caption = PanelContainer.new()
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := UIStyle.panel_box(Color(UIStyle.INK, 0.86), 0.16, 0.0)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 6
	sb.content_margin_bottom = 8
	_caption.add_theme_stylebox_override("panel", sb)
	add_child(_caption)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.add_child(v)
	_cap_name = UIStyle.title_label("", 17, UIStyle.AMBER)
	_cap_name.add_theme_font_override("font", UIStyle.heading(600, 3))
	_cap_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cap_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_cap_name)
	_cap_desc = UIStyle.osd_label("", 14, UIStyle.BONE_DIM)
	_cap_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cap_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_cap_desc)
	_caption.draw.connect(_draw_caption)
	_caption.modulate.a = 0.0


## Обновляет ячейки по содержимому сумки.
func refresh() -> void:
	for i in SLOTS:
		var s := _slots[i]
		var id := ""
		var value := 0.0
		if i == 0:
			id = "flashlight_pro" if Game.flashlight_pro else "flashlight"
			value = Game.flashlight_charge
		else:
			var item = Game.bag[i - 1]
			if item != null:
				id = item["id"]
				value = item["value"]
		if s["id"] != id:
			_set_model(s, id)
			s["flash"] = 1.0
			if i == selected and id != "" and _built:
				_show_caption()
		# Подпись количества и сегменты прочности/заряда.
		s["count"] = ""
		s["ratio"] = -1.0
		s["segs"] = 8
		if id != "":
			if i == 0:
				s["ratio"] = value / 100.0
				s["count"] = "%d%%" % int(round(value))
			else:
				var def := Game.item_def(id)
				match def.get("kind", ""):
					"uses":
						s["ratio"] = value / float(def["max"])
						s["segs"] = int(def["max"])
						s["count"] = "%d/%d" % [int(value), int(def["max"])]
					"charge":
						s["ratio"] = value / 100.0
						s["count"] = "%d%%" % int(round(value))
					"stack":
						if value > 1.0:
							s["count"] = "×%d" % int(value)
		(s["holder"] as Control).queue_redraw()
		(s["over"] as Control).queue_redraw()
	if _caption and _caption.modulate.a > 0.0:
		_fill_caption(_slots[selected]["id"])


func _set_model(s: Dictionary, id: String) -> void:
	s["id"] = id
	var pivot: Node3D = s["pivot"]
	for c in pivot.get_children():
		pivot.remove_child(c)
		c.queue_free()
	s["model"] = null
	var vp: SubViewport = s["vp"]
	if id == "":
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		return
	var m := Models.item(id)
	m.scale = Vector3.ONE
	pivot.add_child(m)
	# Кладём предмет красиво: вытянутые — по диагонали.
	match id:
		"flashlight":
			m.rotation = Vector3(0, PI * 0.5, 0)
		"flashlight_pro", "battery", "vitamins", "lockpick", "key":
			m.rotation = Vector3(0, 0, -0.75)
		"nvg":
			m.rotation = Vector3(0.35, 0.5, 0)
	# Подгоняем камеру под размер модели.
	var b := Models.bounds(pivot)
	var center := b.get_center()
	m.position -= center
	var radius := b.size.length() * 0.5
	var cam: Camera3D = s["cam"]
	cam.position = Vector3(0, 0, radius / tan(deg_to_rad(cam.fov * 0.5)) * 1.08)
	cam.near = 0.002
	s["model"] = m
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _select(i: int, show_name := true) -> void:
	selected = clampi(i, 0, SLOTS - 1)
	for k in SLOTS:
		var s := _slots[k]
		var on := k == selected
		var vp: SubViewport = s["vp"]
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		if not on and s["model"] != null:
			(s["pivot"] as Node3D).rotation = Vector3.ZERO
		if on:
			s["snap"] = 1.0
	if show_name:
		_show_caption()
	selected_changed.emit(selected)


func _show_caption() -> void:
	var id: String = _slots[selected]["id"]
	_name_time = 0.0
	if id == "":
		_name_time = 10.0
		return
	_fill_caption(id)
	_caption.modulate.a = 1.0


func _fill_caption(id: String) -> void:
	if id == "":
		return
	var nm := ""
	var desc := ""
	if id == "flashlight" or id == "flashlight_pro":
		nm = tr("ITEM_FLASHLIGHT" if id == "flashlight" else "ITEM_FLASHLIGHT_PRO")
		desc = "%s %03d%%" % [tr("UI_CHARGE"), int(Game.flashlight_charge)]
	else:
		var def := Game.item_def(id)
		nm = tr(def.get("name", id))
		desc = tr(def.get("desc", ""))
	_cap_name.text = nm
	_cap_desc.text = desc
	_cap_desc.visible = desc != ""
	var wn := UIStyle.heading(600, 3).get_string_size(nm.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	var wd := UIStyle.mono().get_string_size(desc, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	var w := clampf(maxf(wn, wd) + 4.0, 120.0, CAPTION_MAX - 28.0)
	_cap_name.custom_minimum_size.x = w
	_cap_desc.custom_minimum_size.x = w
	_caption.reset_size()


## Подписи предмета (для старого кода): «Имя · описание».
func _item_name(id: String) -> String:
	if id == "":
		return ""
	if id == "flashlight":
		return tr("ITEM_FLASHLIGHT") + "  ·  %d%%" % int(Game.flashlight_charge)
	if id == "flashlight_pro":
		return tr("ITEM_FLASHLIGHT_PRO") + "  ·  %d%%" % int(Game.flashlight_charge)
	return tr(Game.item_def(id).get("name", id)) + "  ·  " + tr(Game.item_def(id).get("desc", ""))


func selected_item_id() -> String:
	return _slots[selected]["id"]


func select_next(dir: int) -> void:
	_select(wrapi(selected + dir, 0, SLOTS))
	Audio.ui("hover", -8.0)


func select_slot(i: int) -> void:
	if i == selected:
		return
	_select(i)
	Audio.ui("hover", -8.0)


var _preview_time := 0.0

func _process(delta: float) -> void:
	_t += delta
	var s := _slots[selected]
	_preview_time += delta
	if _preview_time >= 1.0/30.0:
		if s["model"] != null and is_visible_in_tree():
			(s["pivot"] as Node3D).rotation.y += _preview_time * 1.1
			(s["vp"] as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE
		_preview_time = 0.0
	for k in SLOTS:
		var sl := _slots[k]
		var target := 1.0 if k == selected else 0.0
		if absf(sl["lift"]-target)<0.0005 and sl["snap"]<=0.0 and sl["flash"]<=0.0:
			if sl["ratio"]>=0.0 and sl["ratio"]<0.25:
				(sl["over"] as Control).queue_redraw()
			continue
		sl["lift"] = lerpf(sl["lift"], target, 1.0 - exp(-16.0 * delta))
		sl["snap"] = move_toward(sl["snap"], 0.0, delta * 4.5)
		sl["flash"] = move_toward(sl["flash"], 0.0, delta * 3.0)
		var h: Control = sl["holder"]
		h.position.y = -8.0 * sl["lift"]
		h.queue_redraw()
		(sl["over"] as Control).queue_redraw()
	# Подпись: висит 2.5 с и гаснет; держится над индикаторами HUD.
	_name_time += delta
	if _name_time > 2.5:
		_caption.modulate.a = move_toward(_caption.modulate.a, 0.0, delta * 1.5)
	if _caption.modulate.a <= 0.0 and _name_time > 2.5:
		return
	_lift_shown = lerpf(_lift_shown, caption_lift, 1.0 - exp(-10.0 * delta))
	_caption.reset_size()
	_caption.position = Vector2((TOTAL_W - _caption.size.x) * 0.5, -24.0 - _lift_shown - _caption.size.y)
	_caption.queue_redraw()


# ------------------------------------------------------------ рисование ячеек

func _slot_rect() -> Rect2:
	return Rect2(0, 0, SLOT_SIZE, SLOT_SIZE)


## Пунктир по ломаной (для пустых ячеек).
func _dashed(ci: CanvasItem, pts: PackedVector2Array, col: Color, on := 4.0, off := 3.0) -> void:
	var loop := pts.duplicate()
	loop.append(pts[0])
	var carry := 0.0
	var drawing := true
	for j in loop.size() - 1:
		var a := loop[j]
		var b := loop[j + 1]
		var seg_len := a.distance_to(b)
		var dir := (b - a) / maxf(seg_len, 0.001)
		var pos := 0.0
		while pos < seg_len:
			var dash := (on if drawing else off) - carry
			var end := minf(pos + dash, seg_len)
			if drawing:
				ci.draw_line(a + dir * pos, a + dir * end, col, 1.0)
			if pos + dash > seg_len:
				carry += seg_len - pos
				pos = seg_len
			else:
				pos = end
				carry = 0.0
				drawing = not drawing


func _draw_slot_back(i: int) -> void:
	var s := _slots[i]
	var h: Control = s["holder"]
	var r := _slot_rect()
	var k: float = s["lift"]
	var empty: String = s["id"]
	var pts := UIStyle.chamfer_points(r, CUT)
	if empty == "":
		h.draw_colored_polygon(pts, Color(UIStyle.INK, 0.35 + 0.3 * k))
		_dashed(h, pts, Color(UIStyle.BONE, 0.38 + 0.4 * k))
	else:
		var fill := Color(UIStyle.INK, 0.66).lerp(Color(0.13, 0.095, 0.05, 0.86), k)
		h.draw_colored_polygon(pts, fill)
		# Тёплое пятно под моделью у выбранной ячейки.
		if k > 0.01:
			for j in 4:
				h.draw_circle(r.get_center() + Vector2(0, 8), SLOT_SIZE * (0.14 + 0.08 * j), Color(UIStyle.AMBER, 0.035 * k))
	UIStyle.draw_scanlines(h, r.grow(-1), 0.1, 3.0)


func _draw_slot_front(i: int) -> void:
	var s := _slots[i]
	var o: Control = s["over"]
	var r := _slot_rect()
	var on := i == selected
	var k: float = s["lift"]
	var id: String = s["id"]
	var pts := UIStyle.chamfer_points(r, CUT)
	var loop := pts.duplicate()
	loop.append(pts[0])
	if id != "":
		o.draw_polyline(loop, Color(UIStyle.BONE, 0.22).lerp(Color(UIStyle.AMBER, 0.9), k), 1.0 + k)
	# Вспышка при смене предмета.
	var fl: float = s["flash"]
	if fl > 0.0:
		o.draw_colored_polygon(pts, Color(UIStyle.BONE, 0.25 * fl))
	# Янтарные уголки защёлкиваются вокруг выбранной ячейки.
	if on:
		var g := lerpf(4.0, 14.0, ease(s["snap"], 2.0))
		UIStyle.draw_brackets(o, r.grow(g), 9.0, 2.0, Color(UIStyle.AMBER, clampf(k * 1.3, 0.0, 1.0)))
	# Номер ячейки — маленький язычок над верхней кромкой.
	var mono := UIStyle.mono(true)
	var tab := Rect2(CUT + 1.0, -11.0, 16.0, 11.0)
	o.draw_rect(tab, Color(UIStyle.INK, 0.8).lerp(UIStyle.AMBER, k))
	o.draw_string(mono, Vector2(tab.position.x, -1.0), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, tab.size.x, 11,
		Color(UIStyle.BONE_DIM).lerp(UIStyle.INK, k))
	if id == "":
		return
	# Сегменты прочности / заряда.
	var ratio: float = s["ratio"]
	if ratio >= 0.0:
		var low := ratio < 0.25
		var col := UIStyle.SIGNAL_RED if low else UIStyle.BONE
		if low:
			col.a = 0.6 + 0.4 * sin(_t * 8.0)
		var mr := Rect2(6, SLOT_SIZE - 7, SLOT_SIZE - 12, 3)
		o.draw_rect(mr.grow(1), Color(0, 0, 0, 0.5))
		UIStyle.draw_segments(o, mr, ratio, s["segs"], 2.0, col, Color(UIStyle.MILDEW, 0.6))
	# Количество / заряд моноширинным.
	var cnt: String = s["count"]
	if cnt != "":
		var fs := 12
		var tw := mono.get_string_size(cnt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var p := Vector2(SLOT_SIZE - 5 - tw, SLOT_SIZE - 11)
		o.draw_rect(Rect2(p.x - 2, p.y - 9, tw + 4, 11), Color(UIStyle.INK, 0.55))
		o.draw_string(mono, p + Vector2(1, 1), cnt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.8))
		o.draw_string(mono, p, cnt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIStyle.BONE)


func _draw_caption() -> void:
	var sz := _caption.size
	UIStyle.draw_scanlines(_caption, Rect2(Vector2(1, 1), sz - Vector2(2, 2)), 0.06, 3.0)
	UIStyle.draw_brackets(_caption, Rect2(Vector2(-3, -3), sz + Vector2(6, 6)), 9.0, 2.0, UIStyle.AMBER)
	# Зубчик снизу указывает на выбранную ячейку.
	var cx := selected * (SLOT_SIZE + GAP) + SLOT_SIZE * 0.5 - _caption.position.x
	cx = clampf(cx, 10.0, sz.x - 10.0)
	_caption.draw_colored_polygon(PackedVector2Array([Vector2(cx - 6, sz.y), Vector2(cx + 6, sz.y),
		Vector2(cx, sz.y + 6)]), UIStyle.AMBER)
