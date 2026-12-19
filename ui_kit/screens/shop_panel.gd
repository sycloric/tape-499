class_name ShopPanel
extends CanvasLayer
## «Ночной магазин»: окно поверх игры, когда игрок подходит к прилавку.
## Три карточки товара, купить можно только одну. Сама панель деньги и вещи
## НЕ трогает: она лишь шлёт bought(item_id), а покупку делает вызывающий
## (ShopStand.buy). Проверки «хватает ли монет / есть ли место» панель делает
## сама — только чтобы заранее погасить кнопку и показать причину.
##
## Мышь: при открытии курсор становится видимым, при закрытии снова
## захватывается (Input.MOUSE_MODE_CAPTURED). Паузу панель не ставит.
## Клавиши (перехватываются в _input, до игры и меню паузы):
##   A/D или ←/→ — выбор карточки, E/Enter/Пробел — купить, Esc/Tab — уйти.

signal bought(item_id: String)
## Попытка купить то, что нельзя (reason — ключ причины, как у карточки).
signal refused(item_id: String, reason: String)
signal closed

## Портрет лавочника для шапки (кадр idle из атласа монстров).
const KEEPER_PORTRAIT := "res://assets/monsters/keeper/portrait.png"

## Закрыть панель сама после покупки (через ~1.6 с).
var auto_close_after_buy := true
## Вернуть захват мыши при закрытии.
var capture_mouse_on_close := true

var offers: Array[String] = []
var prices: Array[int] = []
var sold := false

var _dim: Control
var _panel: OsdPanel
var _cards: Array[ShopItemCard] = []
var _coins: Control
var _coins_shown := 0.0
var _coins_flash := 0.0
var _coins_delta := 0
var _leave: OsdButton
var _sel := 0
var _busy := false
var _closing := false
var _t := 0.0
var _fade := 0.0
var _quote: Label
var _keeper_line := ""


## Открывает магазин. offers — id предметов, prices — цены (по порядку).
static func open(tree: SceneTree, offer_ids: Array[String], offer_prices: Array[int], already_sold := false) -> ShopPanel:
	var p := ShopPanel.new()
	p.offers = offer_ids.duplicate()
	p.prices = offer_prices.duplicate()
	p.sold = already_sold
	var host: Node = tree.current_scene if tree.current_scene else tree.root
	host.add_child(p)
	return p


func _ready() -> void:
	UIStyle.ensure_strings()
	layer = 62  # выше VHS-слоя (60): мелкий текст остаётся чётким
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("ui_modal")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	# Затемнение кадра + строки развёртки; съедает клики мимо окна.
	_dim = Control.new()
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim.draw.connect(_draw_dim)
	add_child(_dim)
	# Раскладка под кадр 960×720 — по центру экрана (в 16:9 с полями), затемнение на всю ширину.
	var frame := Settings.frame_43(_dim)

	_panel = OsdPanel.new("CH-25", "UI_SHOP")
	_panel.custom_minimum_size = Vector2(816, 640)
	_panel.size = Vector2(816, 640)
	_panel.position = Vector2(72, 40)
	frame.add_child(_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	_panel.add_child(vb)

	# Шапка: лавочник Отто (портрет, имя, реплика) и кошелёк.
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	top.custom_minimum_size.y = 84
	vb.add_child(top)
	top.add_child(_keeper_portrait())
	var who := VBoxContainer.new()
	who.add_theme_constant_override("separation", 0)
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_child(who)
	var name_l := Label.new()
	name_l.text = "%s · %s" % [tr("KEEPER_NAME").to_upper(), tr("KEEPER_TITLE")]
	name_l.add_theme_font_override("font", UIStyle.heading(600, 2))
	name_l.add_theme_font_size_override("font_size", 17)
	name_l.add_theme_color_override("font_color", UIStyle.AMBER)
	who.add_child(name_l)
	_quote = Label.new()
	_quote.add_theme_font_override("font", UIStyle.hand(600))
	_quote.add_theme_font_size_override("font_size", 24)
	_quote.add_theme_color_override("font_color", UIStyle.BONE)
	_quote.add_theme_constant_override("line_spacing", -12)
	_quote.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_quote.max_lines_visible = 2
	_quote.custom_minimum_size = Vector2(400, 70)
	who.add_child(_quote)
	if _keeper_line != "":
		set_keeper_line(_keeper_line)
	_coins = Control.new()
	_coins.custom_minimum_size = Vector2(210, 34)
	_coins.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_coins.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_coins.draw.connect(_draw_coins)
	top.add_child(_coins)
	_coins_shown = float(Game.money)

	# Правило лавки — крупно и заметно: купить можно только одну вещь.
	var rule := UIStyle.osd_label(tr("UI_SHOP_ONE_BIG").to_upper(), 15, UIStyle.AMBER, true)
	rule.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rule.custom_minimum_size.y = 26
	rule.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rule.draw.connect(func(): UIStyle.draw_brackets(rule, Rect2(Vector2.ZERO, rule.size), 8.0, 1.0, Color(UIStyle.AMBER, 0.6)))
	vb.add_child(rule)

	# Карточки.
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(row)
	for i in offers.size():
		var c := ShopItemCard.new(offers[i], prices[i] if i < prices.size() else 0, i)
		c.picked.connect(_on_picked)
		c.hovered.connect(func(card: ShopItemCard): _select(_cards.find(card), false))
		row.add_child(c)
		_cards.append(c)

	# Нижняя строка: подсказки клавиш и «Уйти».
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 8)
	bottom.custom_minimum_size.y = 38
	vb.add_child(bottom)
	_hint(bottom, ["A", "D"], "UI_SELECT")
	_hint(bottom, ["E"], "UI_BUY")
	_hint(bottom, ["Esc"], "UI_LEAVE")
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(sp)
	_leave = OsdButton.new("UI_LEAVE")
	_leave.quiet = true
	_leave.press_sound = "back"
	_leave.font_size = 22
	_leave.custom_minimum_size = Vector2(170, 36)
	_leave.pressed.connect(close)
	bottom.add_child(_leave)

	refresh()
	_open_anim()


## Квадратный портрет лавочника в рамке (голова из первого кадра idle).
func _keeper_portrait() -> Control:
	var box := Control.new()
	box.custom_minimum_size = Vector2(72, 72)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(KEEPER_PORTRAIT):
		var tex: Texture2D = load(KEEPER_PORTRAIT)
		var at := AtlasTexture.new()
		at.atlas = tex
		var k := tex.get_width() / 1000.0
		at.region = Rect2(320 * k, 110 * k, 360 * k, 360 * k)
		var tr_ := TextureRect.new()
		tr_.texture = at
		tr_.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr_.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr_.position = Vector2(3, 3)
		tr_.size = Vector2(66, 66)
		tr_.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(tr_)
	box.draw.connect(func():
		box.draw_rect(Rect2(Vector2.ZERO, box.size), Color(UIStyle.INK, 0.9))
		UIStyle.draw_brackets(box, Rect2(Vector2.ZERO, box.size), 10.0, 1.5, UIStyle.AMBER))
	return box


## Реплика лавочника в шапке (ключ перевода), печатается по буквам.
func set_keeper_line(key: String) -> void:
	_keeper_line = key
	if _quote == null:
		return
	_quote.text = "«%s»" % tr(key) if TranslationServer.get_locale().begins_with("ru") else "“%s”" % tr(key)
	_quote.visible_ratio = 0.0
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_property(_quote, "visible_ratio", 1.0, clampf(_quote.text.length() * 0.015, 0.25, 0.8))


func _hint(parent: Control, keys: Array, label_key: String) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	for k in keys:
		var kc := KeyCap.new(k, 13)
		kc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(kc)
	var l := UIStyle.osd_label(tr(label_key).to_lower(), 13, UIStyle.BONE_DIM)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	var gap := Control.new()
	gap.custom_minimum_size.x = 10
	h.add_child(gap)
	parent.add_child(h)


func _open_anim() -> void:
	_fade = 0.0
	create_tween().tween_property(self, "_fade", 1.0, 0.25)
	_panel.open()
	for i in _cards.size():
		_cards[i].appear(0.22 + i * 0.08)
	await get_tree().create_timer(0.3, true, false, true).timeout
	if is_instance_valid(self) and not _closing:
		_select(_first_buyable(), true)


func _first_buyable() -> int:
	for i in _cards.size():
		if _cards[i].can_buy():
			return i
	return 0


## Пересчитывает, какие товары можно купить (монеты, место в сумке, продано).
func refresh() -> void:
	for c in _cards:
		c.set_reason(_reason_for(c))
	_coins.queue_redraw()


func _reason_for(c: ShopItemCard) -> String:
	if sold:
		return "UI_SHOP_SOLD_OUT"
	if Game.money < c.price:
		return "UI_SHOP_NO_MONEY"
	if not Game.has_room_for(c.item_id):
		return "UI_SHOP_BAG_FULL"
	return ""


func _select(i: int, focus_button := true) -> void:
	if _busy or _closing or i < 0 or i >= _cards.size():
		return
	var changed := i != _sel
	_sel = i
	for k in _cards.size():
		_cards[k].set_selected(k == i)
	if focus_button:
		var b := _cards[i].buy_button()
		if not b.disabled:
			b.grab_focus()
		else:
			var f := _dim.get_viewport().gui_get_focus_owner()
			if f:
				f.release_focus()
	if changed:
		UIStyle.sfx("hover")


func _on_picked(card: ShopItemCard) -> void:
	_try_buy(_cards.find(card))


func _try_buy(i: int) -> void:
	if _busy or _closing or i < 0 or i >= _cards.size():
		return
	var c := _cards[i]
	c.set_reason(_reason_for(c))
	if not c.can_buy():
		UIStyle.sfx("error")
		c.shake()
		refused.emit(c.item_id, c.reason)
		return
	_select(i, false)
	_busy = true
	sold = true
	var before := Game.money
	bought.emit(c.item_id)
	# Вызывающий уже списал монеты — счётчик скатывается к новому значению.
	_coins_delta = Game.money - before
	if _coins_delta == 0:
		_coins_delta = -c.price
	_coins_flash = 1.0
	var tw := create_tween()
	tw.tween_property(self, "_coins_shown", float(Game.money), 0.7).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	c.play_bought()
	var d := 0.12
	for k in _cards.size():
		if k != i:
			_cards[k].play_burn(d)
			d += 0.12
	if auto_close_after_buy:
		await get_tree().create_timer(1.7, true, false, true).timeout
		if is_instance_valid(self):
			close()


## Убрать окно, не трогая мышь (смерть, катсцена): get_tree().call_group("ui_modal", "dismiss").
func dismiss() -> void:
	capture_mouse_on_close = false
	close()


## Закрывает панель (анимация, возврат мыши, сигнал closed).
func close() -> void:
	if _closing:
		return
	_closing = true
	create_tween().tween_property(self, "_fade", 0.0, 0.2)
	_panel.close()
	await _panel.closed_anim_done
	if capture_mouse_on_close:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()
	queue_free()


func _input(event: InputEvent) -> void:
	if _closing:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.physical_keycode
		match k:
			KEY_A, KEY_LEFT:
				_select(wrapi(_sel - 1, 0, _cards.size()))
			KEY_D, KEY_RIGHT:
				_select(wrapi(_sel + 1, 0, _cards.size()))
			KEY_E, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				_try_buy(_sel)
			KEY_ESCAPE, KEY_TAB:
				UIStyle.sfx("back")
				close()
			_:
				return
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_t += delta
	if _coins_flash > 0.0:
		_coins_flash = move_toward(_coins_flash, 0.0, delta * 0.8)
	_coins.queue_redraw()
	_dim.queue_redraw()


func _draw_dim() -> void:
	var r := Rect2(Vector2.ZERO, _dim.size)
	_dim.draw_rect(r, Color(UIStyle.INK, 0.62 * _fade))
	UIStyle.draw_scanlines(_dim, r, 0.12 * _fade, 3.0)
	# Бегущая полоса трекинга.
	var y := fmod(_t * 90.0, r.size.y + 120.0) - 60.0
	_dim.draw_rect(Rect2(0, y, r.size.x, 26), Color(UIStyle.BONE, 0.025 * _fade))


func _draw_coins() -> void:
	var w := _coins.size.x
	var h := _coins.size.y
	var f := UIStyle.mono(true)
	var fs := 24
	var val := "₵ " + str(int(round(_coins_shown))).pad_zeros(4)
	var vw := f.get_string_size(val, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var base := h * 0.5 + fs * 0.36
	var col := UIStyle.BONE
	if _coins_flash > 0.0 and _coins_delta < 0:
		col = UIStyle.BONE.lerp(UIStyle.SIGNAL_RED, _coins_flash)
	UIStyle.draw_split_text(_coins, f, Vector2(w - vw - 4, base), val, fs, col, 0.8 + 2.0 * _coins_flash)
	var lbl := tr("UI_COINS").to_upper()
	var lf := UIStyle.mono()
	var lw := f.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	_coins.draw_string(lf, Vector2(w - vw - 14 - lw, base - 1), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, UIStyle.BONE_DIM)
	# Всплывающая разница «-040».
	if _coins_flash > 0.0 and _coins_delta != 0:
		var dt := ("%+d" % _coins_delta)
		var a := clampf(_coins_flash * 1.5, 0.0, 1.0)
		var dy := (1.0 - _coins_flash) * 10.0
		_coins.draw_string(f, Vector2(w - vw - lw - 96, base - 1 - dy), dt, HORIZONTAL_ALIGNMENT_RIGHT, 64, 16,
			Color(UIStyle.SIGNAL_RED if _coins_delta < 0 else UIStyle.PHOSPHOR, a))
	UIStyle.draw_brackets(_coins, Rect2(w - vw - 22 - lw, 0, vw + lw + 22, h), 7.0, 1.0, Color(UIStyle.BONE, 0.35))
