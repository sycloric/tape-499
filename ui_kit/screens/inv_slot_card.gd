class_name InvSlotCard
extends Control
## Ячейка экрана инвентаря (часть InventoryScreen): скошенная карточка с
## номером-язычком, живым превью предмета, названием и сегментным
## индикатором (заряд / попытки / количество). Пустая — пунктир и «пусто».

signal hovered(card: InvSlotCard)
signal clicked(card: InvSlotCard)

const W := 118.0
const H := 172.0
const CUT := 12.0

## Номер ячейки 0..5 (0 — фонарик).
var slot := 0
var item_id := ""
var value := 0.0
var selected := false

var _body: Control
var _preview: OsdItemPreview
var _name: Label
var _lift := 0.0
var _appear := 1.0
var _pulse := 0.0
var _t := 0.0


func _init(idx := 0) -> void:
	slot = idx


func _ready() -> void:
	UIStyle.ensure_strings()
	custom_minimum_size = Vector2(W, H)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_body = Control.new()
	_body.size = Vector2(W, H)
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.draw.connect(_draw_body)
	add_child(_body)
	_preview = OsdItemPreview.new()
	_preview.position = Vector2(6, 24)
	_preview.size = Vector2(W - 12, 78)
	_preview.spin = false
	_preview.spin_speed = 1.1
	_body.add_child(_preview)
	_name = Label.new()
	_name.uppercase = true
	_name.add_theme_font_override("font", UIStyle.heading(560, 1))
	_name.add_theme_font_size_override("font_size", 14)
	_name.add_theme_color_override("font_color", UIStyle.BONE)
	_name.add_theme_constant_override("line_spacing", -6)
	_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_name.max_lines_visible = 2
	_name.clip_text = true
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_name.position = Vector2(8, 103)
	_name.size = Vector2(W - 16, 41)
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(_name)
	# Отдельный слой поверх превью для уголков выбора.
	var fx := Control.new()
	fx.size = Vector2(W, H)
	fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx.draw.connect(_draw_fx.bind(fx))
	fx.name = "Fx"
	_body.add_child(fx)
	mouse_entered.connect(func(): hovered.emit(self))
	_apply()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		clicked.emit(self)
		accept_event()


## Задать содержимое ячейки.
func set_content(id: String, v: float) -> void:
	var changed := id != item_id
	item_id = id
	value = v
	if _preview == null:
		return
	if changed:
		_preview.set_item(id)
		_pulse = 1.0
	_apply()


func _apply() -> void:
	if _name == null:
		return
	_name.text = _item_name()
	_name.visible = item_id != ""
	_preview.spin = selected
	_preview.set_live(selected or item_id != "" and not _preview.has_model())
	_body.queue_redraw()


func _item_name() -> String:
	if item_id == "":
		return ""
	var def := Game.item_def(item_id)
	if def.is_empty():
		return tr("ITEM_FLASHLIGHT")
	return tr(def.get("name", item_id))


func set_selected(on: bool) -> void:
	if on == selected:
		return
	selected = on
	if _preview:
		_preview.spin = on
		_preview.set_live(true)
		if on:
			_preview.nudge()
		else:
			# Не выбрана — модель встаёт ровно и замирает.
			var tw := create_tween()
			tw.tween_interval(0.05)
			tw.tween_callback(func(): if not selected: _preview.set_live(false))


## Появление с задержкой (лесенкой).
func appear(delay: float) -> void:
	_appear = 0.0
	var tw := create_tween()
	tw.tween_interval(delay)
	tw.tween_property(self, "_appear", 1.0, 0.3).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)


## Индикатор: доля 0..1, число сегментов и подпись. Пусто — ratio < 0.
func meter() -> Dictionary:
	if item_id == "":
		return {"ratio": -1.0, "segments": 1, "text": "", "label": ""}
	if slot == 0:
		return {"ratio": value / 100.0, "segments": 10, "text": "%s%%" % str(int(value)).pad_zeros(3), "label": "UI_CHARGE"}
	var def := Game.item_def(item_id)
	var mx := float(def.get("max", 1))
	match def.get("kind", ""):
		"uses":
			return {"ratio": value / mx, "segments": int(mx), "text": "%d/%d" % [int(value), int(mx)], "label": "UI_USES"}
		"charge":
			return {"ratio": value / 100.0, "segments": 10, "text": "%s%%" % str(int(value)).pad_zeros(3), "label": "UI_CHARGE"}
		"stack":
			return {"ratio": value / mx, "segments": int(mx), "text": "×%d" % int(value), "label": "UI_COUNT"}
	return {"ratio": 1.0, "segments": 1, "text": "", "label": ""}


func _process(delta: float) -> void:
	_t += delta
	var target := 1.0 if selected else 0.0
	_lift = move_toward(_lift, target, delta * (8.0 if target > _lift else 10.0))
	_pulse = move_toward(_pulse, 0.0, delta * 2.0)
	var drop := (1.0 - ease(_appear, -2.0)) * 30.0
	_body.position = Vector2(0, -6.0 * ease(_lift, -2.4) + drop)
	_body.modulate.a = _appear
	_body.queue_redraw()
	_body.get_node("Fx").queue_redraw()


func _draw_body() -> void:
	var r := Rect2(Vector2.ZERO, Vector2(W, H))
	var e := ease(_lift, -2.4)
	var empty := item_id == ""
	var fill := Color(0.075, 0.068, 0.055, 0.95).lerp(Color(0.13, 0.105, 0.07, 0.97), e)
	if empty:
		fill = Color(0.05, 0.046, 0.038, 0.75).lerp(Color(0.09, 0.075, 0.05, 0.9), e)
	var border := Color(UIStyle.BONE, 0.22).lerp(Color(UIStyle.AMBER, 0.85), e)
	border = border.lerp(UIStyle.PHOSPHOR, _pulse * 0.8)
	if empty and e < 0.5:
		_body.draw_colored_polygon(UIStyle.chamfer_points(r, CUT), fill)
		_dashed_chamfer(r, Color(UIStyle.BONE, 0.2))
	else:
		UIStyle.draw_chamfer(_body, r, CUT, fill, border, 1.0)
	# Язычок с номером (клавиша хотбара).
	var f := UIStyle.mono(true)
	var tab := Rect2(W - 30, 0, 30, 18)
	_body.draw_rect(tab, Color(UIStyle.AMBER, 0.9) if e > 0.5 else Color(UIStyle.BONE, 0.12))
	_body.draw_string(f, Vector2(tab.position.x, 13), UIStyle.code(slot + 1), HORIZONTAL_ALIGNMENT_CENTER, tab.size.x, 11,
		UIStyle.INK if e > 0.5 else UIStyle.BONE_DIM)
	if slot == 0:
		_body.draw_string(UIStyle.mono(), Vector2(CUT + 4, 13), tr("UI_LIGHT").to_upper(), HORIZONTAL_ALIGNMENT_LEFT,
			W - CUT - 40, 10, UIStyle.BONE_DIM)
	# Подложка превью.
	var pr := Rect2(6, 24, W - 12, 78)
	_body.draw_rect(pr, Color(0, 0, 0, 0.3 if not empty else 0.15))
	var c := pr.get_center() + Vector2(0, 26)
	_body.draw_set_transform(c, 0.0, Vector2(1.0, 0.25))
	for i in 4:
		_body.draw_circle(Vector2.ZERO, 14.0 + i * 9.0, Color(UIStyle.AMBER, (0.03 + 0.03 * e) * (1.0 - i / 4.0)))
	_body.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if empty:
		var t := tr("UI_EMPTY_SLOT").to_lower()
		_body.draw_string(UIStyle.mono(), Vector2(pr.position.x, pr.get_center().y + 4), t, HORIZONTAL_ALIGNMENT_CENTER,
			pr.size.x, 12, Color(UIStyle.MILDEW, 0.95))
		UIStyle.draw_scanlines(_body, r.grow(-1), 0.05, 3.0)
		return
	# Индикатор: сегменты + значение.
	var m := meter()
	var ratio: float = m["ratio"]
	if ratio >= 0.0:
		var col := UIStyle.BONE
		if (m["label"] == "UI_CHARGE") and ratio < 0.25:
			col = UIStyle.SIGNAL_RED
		elif e > 0.5:
			col = UIStyle.AMBER
		var segs: int = m["segments"]
		UIStyle.draw_segments(_body, Rect2(8, 148, W - 16, 6), ratio, segs, 2.0 if segs <= 10 else 1.0, col)
		_body.draw_string(f, Vector2(8, 167), String(m["text"]), HORIZONTAL_ALIGNMENT_RIGHT, W - 16, 12, col)
		_body.draw_string(UIStyle.mono(), Vector2(8, 167), tr(String(m["label"])).to_upper(), HORIZONTAL_ALIGNMENT_LEFT,
			W - 56, 9, Color(UIStyle.BONE_DIM, 0.8))
	UIStyle.draw_scanlines(_body, r.grow(-1), 0.05, 3.0)


func _dashed_chamfer(r: Rect2, col: Color) -> void:
	var pts := UIStyle.chamfer_points(r, CUT)
	pts.append(pts[0])
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var seg_len := a.distance_to(b)
		var d := 0.0
		while d < seg_len:
			var e := minf(d + 5.0, seg_len)
			_body.draw_line(a.lerp(b, d / seg_len), a.lerp(b, e / seg_len), col, 1.0)
			d += 9.0


func _draw_fx(fx: Control) -> void:
	var e := ease(_lift, -2.4)
	if e > 0.01:
		UIStyle.draw_brackets(fx, Rect2(Vector2.ZERO, Vector2(W, H)).grow(2.0 + 4.0 * e), 12.0, 2.0, Color(UIStyle.AMBER, e))
