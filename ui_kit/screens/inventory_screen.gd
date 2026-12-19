class_name InventoryScreen
extends CanvasLayer
## Экран инвентаря «опись вещей» (открывается по Tab).
## Вверху — шапка «дело №», счётчики: дверь, зона, монеты, здоровье.
## Ниже — ячейка фонарика и Game.BAG_SIZE ячеек сумки (скошенные карточки
## с живым превью и сегментными индикаторами), под ними — описание выбранной.
## Читает состояние из Game и обновляется по Game.inventory_changed и др.
##
## Ввод (перехватывается в _input, до игры): Tab / I / Esc — закрыть,
## A/D или ←/→ и 1–6 — выбор ячейки. Нужно действие "inventory" = Tab
## (если его нет в InputMap, экран сам слушает клавишу Tab).
## Мышь: при открытии курсор виден, при закрытии снова захвачен.
## Игру на паузу экран не ставит (pause_game = true — поставит).

signal closed
## Игрок выбрал ячейку (клик или клавиши) — можно синхронизировать хотбар.
signal slot_selected(index: int)

const SLOTS := 1 + Game.BAG_SIZE

## Ставить ли дерево на паузу, пока экран открыт.
var pause_game := false
## Вернуть захват мыши при закрытии.
var capture_mouse_on_close := true
## Ячейка, выбранная при открытии.
var start_slot := 0

var _dim: Control
var _panel: OsdPanel
var _case: Control
var _stats: Control
var _cards: Array[InvSlotCard] = []
var _name: Label
var _desc: Label
var _meter: Control
var _sel := 0
var _closing := false
var _t := 0.0
var _fade := 0.0
var _coins_shown := 0.0
var _health_shown := 0.0
var _was_paused := false


## Открыть/закрыть экран (для клавиши Tab). Возвращает экран, если открыли.
static func toggle(tree: SceneTree, slot := 0) -> InventoryScreen:
	var cur := current(tree)
	if cur:
		cur.close()
		return null
	return open(tree, slot)


static func open(tree: SceneTree, slot := 0) -> InventoryScreen:
	var cur := current(tree)
	if cur:
		return cur
	var s := InventoryScreen.new()
	s.start_slot = slot
	var host: Node = tree.current_scene if tree.current_scene else tree.root
	host.add_child(s)
	return s


## Открытый сейчас экран (или null).
static func current(tree: SceneTree) -> InventoryScreen:
	for n in tree.get_nodes_in_group("inventory_screen"):
		if n is InventoryScreen and not (n as InventoryScreen)._closing:
			return n
	return null


func _ready() -> void:
	UIStyle.ensure_strings()
	layer = 62  # выше VHS-слоя (60): мелкий текст остаётся чётким
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("ui_modal")
	add_to_group("inventory_screen")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if pause_game:
		_was_paused = get_tree().paused
		get_tree().paused = true

	_dim = Control.new()
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim.draw.connect(_draw_dim)
	add_child(_dim)
	# Раскладка под кадр 960×720 — по центру экрана (в 16:9 с полями), затемнение на всю ширину.
	var frame := Settings.frame_43(_dim)

	_panel = OsdPanel.new("CH-06", "UI_INVENTORY")
	_panel.custom_minimum_size = Vector2(816, 530)
	_panel.size = Vector2(816, 530)
	_panel.position = Vector2(72, 90)
	frame.add_child(_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	_panel.add_child(vb)

	_case = Control.new()
	_case.custom_minimum_size = Vector2(0, 40)
	_case.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_case.draw.connect(_draw_case)
	vb.add_child(_case)

	_stats = Control.new()
	_stats.custom_minimum_size = Vector2(0, 56)
	_stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stats.draw.connect(_draw_stats)
	vb.add_child(_stats)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 13)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.custom_minimum_size.y = InvSlotCard.H + 6
	vb.add_child(row)
	for i in SLOTS:
		var c := InvSlotCard.new(i)
		c.size_flags_vertical = Control.SIZE_SHRINK_END
		c.hovered.connect(func(card: InvSlotCard): _select(card.slot, false))
		c.clicked.connect(func(card: InvSlotCard):
			_select(card.slot)
			UIStyle.sfx("click"))
		row.add_child(c)
		_cards.append(c)

	# Описание выбранной ячейки.
	var detail := HBoxContainer.new()
	detail.add_theme_constant_override("separation", 20)
	detail.custom_minimum_size.y = 104
	vb.add_child(detail)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 2)
	left.custom_minimum_size.x = 470
	detail.add_child(left)
	_name = UIStyle.title_label("", 26)
	_name.clip_text = true
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_name.custom_minimum_size = Vector2(470, 38)
	left.add_child(_name)
	_desc = UIStyle.osd_label("", 14, UIStyle.BONE_DIM)
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc.custom_minimum_size = Vector2(470, 60)
	_desc.max_lines_visible = 3
	_desc.clip_text = true
	_desc.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	left.add_child(_desc)
	_meter = Control.new()
	_meter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_meter.draw.connect(_draw_meter)
	detail.add_child(_meter)

	# Подсказки.
	var hints := HBoxContainer.new()
	hints.add_theme_constant_override("separation", 6)
	hints.custom_minimum_size.y = 30
	vb.add_child(hints)
	_hint(hints, ["1", "–", "6"], "")
	_hint(hints, ["A", "D"], "UI_SELECT")
	_hint(hints, ["Tab", "Esc"], "UI_CLOSE")

	Game.inventory_changed.connect(refresh)
	Game.flashlight_changed.connect(refresh)
	Game.money_changed.connect(_on_money)
	Game.health_changed.connect(_on_health)
	_coins_shown = float(Game.money)
	_health_shown = Game.health
	refresh()
	_open_anim()


func _hint(parent: Control, keys: Array, label_key: String) -> void:
	for k in keys:
		if k == "–":
			var dash := UIStyle.osd_label("–", 13, UIStyle.BONE_DIM)
			dash.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			parent.add_child(dash)
			continue
		var kc := KeyCap.new(k, 13)
		kc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		parent.add_child(kc)
	if label_key != "":
		var l := UIStyle.osd_label(tr(label_key).to_lower(), 13, UIStyle.BONE_DIM)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		parent.add_child(l)
	var gap := Control.new()
	gap.custom_minimum_size.x = 14
	parent.add_child(gap)


func _open_anim() -> void:
	_fade = 0.0
	create_tween().tween_property(self, "_fade", 1.0, 0.22)
	_panel.open()
	for i in _cards.size():
		_cards[i].appear(0.2 + i * 0.05)
	_select(clampi(start_slot, 0, SLOTS - 1), false, true)


## Перечитывает Game и обновляет ячейки и описание.
func refresh() -> void:
	for i in _cards.size():
		var id := ""
		var v := 0.0
		if i == 0:
			id = "flashlight_pro" if Game.flashlight_pro else "flashlight"
			v = Game.flashlight_charge
		else:
			var it = Game.bag[i - 1] if i - 1 < Game.bag.size() else null
			if it != null:
				id = String(it["id"])
				v = float(it["value"])
		_cards[i].set_content(id, v)
	_update_detail()


func _on_money(_amount: int) -> void:
	create_tween().tween_property(self, "_coins_shown", float(Game.money), 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _on_health(_v: float) -> void:
	create_tween().tween_property(self, "_health_shown", Game.health, 0.4)


func _select(i: int, emit := true, silent := false) -> void:
	if _closing:
		return
	i = clampi(i, 0, SLOTS - 1)
	var changed := i != _sel
	_sel = i
	for k in _cards.size():
		_cards[k].set_selected(k == i)
	_update_detail()
	if changed and not silent:
		UIStyle.sfx("hover")
	if emit and changed:
		slot_selected.emit(i)


func _update_detail() -> void:
	if _name == null:
		return
	var c := _cards[_sel]
	if c.item_id == "":
		_name.text = tr("UI_EMPTY_SLOT")
		_name.add_theme_color_override("font_color", UIStyle.MILDEW)
		_desc.text = tr("UI_INV_EMPTY_DESC")
	else:
		_name.add_theme_color_override("font_color", UIStyle.BONE)
		var def := Game.item_def(c.item_id)
		if c.slot == 0:
			_name.text = tr(def.get("name", "ITEM_FLASHLIGHT"))
			_desc.text = tr("UI_INV_FLASHLIGHT_DESC")
			if Game.flashlight_pro:
				_desc.text = tr("ITEM_FLASHLIGHT_PRO_DESC") + ". " + tr("UI_INV_FLASHLIGHT_DESC")
		else:
			_name.text = tr(def.get("name", c.item_id))
			_desc.text = tr(def.get("desc", ""))
	_meter.queue_redraw()


## Убрать окно, не трогая мышь (смерть, катсцена): get_tree().call_group("ui_modal", "dismiss").
func dismiss() -> void:
	capture_mouse_on_close = false
	close()


## Закрыть экран (анимация, возврат мыши, сигнал closed).
func close() -> void:
	if _closing:
		return
	_closing = true
	create_tween().tween_property(self, "_fade", 0.0, 0.16)
	_panel.close()
	await _panel.closed_anim_done
	if pause_game:
		get_tree().paused = _was_paused
	if capture_mouse_on_close:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()
	queue_free()


func _input(event: InputEvent) -> void:
	if _closing:
		return
	if InputMap.has_action("inventory") and event.is_action_pressed("inventory") and not event.is_echo():
		close()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.physical_keycode
		match k:
			KEY_A, KEY_LEFT:
				_select(wrapi(_sel - 1, 0, SLOTS))
			KEY_D, KEY_RIGHT:
				_select(wrapi(_sel + 1, 0, SLOTS))
			KEY_TAB, KEY_I, KEY_ESCAPE:
				close()
			_:
				if k >= KEY_1 and k < KEY_1 + SLOTS:
					_select(k - KEY_1)
				else:
					return
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_t += delta
	_dim.queue_redraw()
	_stats.queue_redraw()
	_case.queue_redraw()


# ------------------------------------------------------------------ рисование

func _draw_dim() -> void:
	var r := Rect2(Vector2.ZERO, _dim.size)
	_dim.draw_rect(r, Color(UIStyle.INK, 0.6 * _fade))
	UIStyle.draw_scanlines(_dim, r, 0.12 * _fade, 3.0)
	var y := fmod(_t * 80.0, r.size.y + 120.0) - 60.0
	_dim.draw_rect(Rect2(0, y, r.size.x, 24), Color(UIStyle.BONE, 0.022 * _fade))


func _draw_case() -> void:
	var w := _case.size.x
	var f := UIStyle.mono(true)
	var fm := UIStyle.mono()
	# Язычок папки «ДЕЛО №».
	var title := "%s  №499-%s" % [tr("UI_CASE_FILE").to_upper(), UIStyle.code(Game.room, 3)]
	var tw := f.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	var tab := PackedVector2Array([Vector2(0, 20), Vector2(0, 2), Vector2(tw + 18, 2), Vector2(tw + 30, 20)])
	_case.draw_colored_polygon(tab, Color(UIStyle.BONE, 0.08))
	_case.draw_polyline(tab, Color(UIStyle.BONE, 0.3), 1.0)
	_case.draw_string(f, Vector2(9, 16), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UIStyle.BONE)
	_case.draw_rect(Rect2(0, 20, w - 150, 1), Color(UIStyle.BONE, 0.3))
	_case.draw_string(fm, Vector2(0, 36), tr("UI_CASE_EVIDENCE").to_upper(), HORIZONTAL_ALIGNMENT_LEFT, w - 170, 11, UIStyle.BONE_DIM)
	# Штамп «ПЛЁНКА 499», чуть повёрнут.
	var st := tr("UI_GAME_TITLE").to_upper()
	var sf := UIStyle.heading(620, 3)
	var sw := sf.get_string_size(st, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	_case.draw_set_transform(Vector2(w - 70, 20), deg_to_rad(-4.0), Vector2.ONE)
	var box := Rect2(-sw * 0.5 - 10, -14, sw + 20, 28)
	var stc := Color(UIStyle.BONE_DIM, 0.85)
	_case.draw_rect(box, stc, false, 2.0)
	_case.draw_rect(box.grow(-3), Color(stc, 0.4), false, 1.0)
	_case.draw_string(sf, Vector2(-sw * 0.5, 6), st, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, stc)
	_case.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_stats() -> void:
	var w := _stats.size.x
	var h := _stats.size.y
	var gap := 12.0
	var bw := (w - gap * 3) / 4.0
	var zone := Game.zone_of(Game.room)
	var hp := _health_shown / Game.MAX_HEALTH
	var hp_col := UIStyle.SIGNAL_RED if hp < 0.35 else UIStyle.BONE
	var boxes := [
		{"label": tr("UI_DOOR"), "value": UIStyle.code(Game.room, 3), "sub": "/ %d" % (Game.TOTAL_DOORS - 1), "col": UIStyle.BONE},
		{"label": tr("UI_ZONE"), "value": UIStyle.code(zone + 1), "sub": tr(Game.ZONES[zone]["name"]), "col": UIStyle.BONE},
		{"label": tr("UI_COINS"), "value": "₵ " + str(int(round(_coins_shown))).pad_zeros(4), "sub": "", "col": UIStyle.BONE},
		{"label": tr("UI_HEALTH"), "value": UIStyle.code(int(ceil(_health_shown)), 3), "sub": "", "col": hp_col, "bar": hp},
	]
	var f := UIStyle.mono(true)
	var fm := UIStyle.mono()
	for i in 4:
		var b: Dictionary = boxes[i]
		var r := Rect2(i * (bw + gap), 0, bw, h)
		_stats.draw_rect(r, Color(UIStyle.INK, 0.55))
		_stats.draw_rect(r, Color(UIStyle.BONE, 0.14), false, 1.0)
		UIStyle.draw_brackets(_stats, r, 7.0, 1.0, Color(UIStyle.BONE, 0.45))
		_stats.draw_string(fm, r.position + Vector2(10, 16), String(b["label"]).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, bw - 20, 10, UIStyle.BONE_DIM)
		var val := String(b["value"])
		var col: Color = b["col"]
		UIStyle.draw_split_text(_stats, f, r.position + Vector2(10, 44), val, 22, col, 0.7)
		var vw := f.get_string_size(val, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
		var sub := String(b["sub"])
		if sub != "":
			_stats.draw_string(fm, r.position + Vector2(16 + vw, 43), sub, HORIZONTAL_ALIGNMENT_LEFT, bw - vw - 26, 11, UIStyle.BONE_DIM)
		if b.has("bar"):
			var bx := 16.0 + vw
			UIStyle.draw_segments(_stats, Rect2(r.position.x + bx, r.position.y + 31, bw - bx - 10, 12), float(b["bar"]), 10, 2.0, col)
			# Мигание при низком здоровье.
			if float(b["bar"]) < 0.35 and fmod(_t, 0.8) < 0.4:
				_stats.draw_rect(r.grow(-1), Color(UIStyle.SIGNAL_RED, 0.5), false, 1.0)


func _draw_meter() -> void:
	var w := _meter.size.x
	var c := _cards[_sel]
	var f := UIStyle.mono(true)
	var fm := UIStyle.mono()
	_meter.draw_rect(Rect2(0, 6, 1, 92), Color(UIStyle.BONE, 0.14))
	var slot_t := "%s %s" % [tr("UI_BAG").to_upper() if c.slot > 0 else tr("UI_LIGHT").to_upper(), UIStyle.code(c.slot + 1)]
	_meter.draw_string(fm, Vector2(18, 20), slot_t, HORIZONTAL_ALIGNMENT_LEFT, w - 30, 11, UIStyle.BONE_DIM)
	if c.item_id == "":
		_meter.draw_string(fm, Vector2(18, 52), "— — —", HORIZONTAL_ALIGNMENT_LEFT, w - 30, 16, UIStyle.MILDEW)
		return
	var m := c.meter()
	var ratio: float = m["ratio"]
	var label := tr(String(m["label"])).to_upper()
	var txt := String(m["text"])
	var col := UIStyle.SIGNAL_RED if m["label"] == "UI_CHARGE" and ratio < 0.25 else UIStyle.AMBER
	if Game.item_def(c.item_id).get("kind", "") == "upgrade" and c.slot > 0:
		label = tr("UI_UPGRADE")
	_meter.draw_string(f, Vector2(18, 46), label, HORIZONTAL_ALIGNMENT_LEFT, w - 120, 13, UIStyle.BONE)
	UIStyle.draw_split_text(_meter, f, Vector2(18, 46), txt, 22, col, 0.8, w - 30, HORIZONTAL_ALIGNMENT_RIGHT)
	if ratio >= 0.0:
		var segs: int = m["segments"]
		UIStyle.draw_segments(_meter, Rect2(18, 58, w - 30, 14), ratio, segs, 3.0, col)
