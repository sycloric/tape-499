class_name ShopItemCard
extends Control
## Карточка товара ночного магазина (часть ShopPanel): живое 3D-превью,
## название, описание, цена счётчиком плёнки и кнопка КУПИТЬ.
## Выбрана — приподнимается, вокруг янтарные уголки. Куплена — вспыхивает
## зелёным штампом. Не выбрана при покупке — сгорает в помехах и схлопывается.

signal picked(card: ShopItemCard)
signal hovered(card: ShopItemCard)

const W := 248.0
const H := 370.0
const CUT := 14.0

var item_id := ""
var price := 0
var index := 0
## Ключ причины, почему купить нельзя ("" — можно).
var reason := ""
var selected := false

var _body: Control
var _fx: Control
var _preview: OsdItemPreview
var _name: Label
var _desc: Label
var _reason: Label
var _buy: OsdButton
var _lift := 0.0
var _appear := 0.0
var _flash := 0.0
var _stamp := 0.0
var _bought := false
var _burn := 0.0
var _shake := 0.0
var _t := 0.0
var _rng := RandomNumberGenerator.new()


func _init(id := "", cost := 0, idx := 0) -> void:
	item_id = id
	price = cost
	index = idx


func _ready() -> void:
	UIStyle.ensure_strings()
	custom_minimum_size = Vector2(W, H)
	mouse_filter = Control.MOUSE_FILTER_PASS
	_body = Control.new()
	_body.size = Vector2(W, H)
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.draw.connect(_draw_body)
	add_child(_body)

	_preview = OsdItemPreview.new()
	_preview.position = Vector2(10, 30)
	_preview.size = Vector2(W - 20, 116)
	_preview.spin_speed = 0.55
	_preview.item_id = item_id
	_body.add_child(_preview)

	_name = Label.new()
	_name.text = tr(Game.item_def(item_id).get("name", item_id))
	_name.uppercase = true
	_name.add_theme_font_override("font", UIStyle.heading(600, 2))
	_name.add_theme_font_size_override("font_size", 21)
	_name.add_theme_color_override("font_color", UIStyle.BONE)
	_name.add_theme_constant_override("line_spacing", -7)
	_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_name.max_lines_visible = 2
	_name.clip_text = true
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_name.position = Vector2(14, 150)
	_name.size = Vector2(W - 28, 60)
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(_name)

	_desc = UIStyle.osd_label(tr(Game.item_def(item_id).get("desc", "")), 12, UIStyle.BONE_DIM)
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc.position = Vector2(14, 212)
	_desc.size = Vector2(W - 28, 64)
	_desc.max_lines_visible = 4
	_desc.clip_text = true
	_desc.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_desc.add_theme_constant_override("line_spacing", -1)
	_body.add_child(_desc)

	_buy = OsdButton.new("UI_BUY")
	_buy.font_size = 19
	_buy.press_sound = "buy"
	_buy.position = Vector2(8, 314)
	_buy.size = Vector2(W - 16, 36)
	_buy.custom_minimum_size = Vector2(W - 16, 36)
	_buy.pressed.connect(func(): picked.emit(self))
	_buy.mouse_entered.connect(func(): hovered.emit(self))
	_body.add_child(_buy)

	_reason = UIStyle.osd_label("", 11, UIStyle.SIGNAL_RED, true)
	_reason.position = Vector2(10, 350)
	_reason.size = Vector2(W - 20, 18)
	_reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reason.clip_text = true
	_reason.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_body.add_child(_reason)

	# Слой эффектов поверх содержимого: уголки, штамп, помехи.
	_fx = Control.new()
	_fx.size = Vector2(W, H)
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx.draw.connect(_draw_fx)
	_body.add_child(_fx)

	mouse_entered.connect(func(): hovered.emit(self))
	set_reason(reason)


## Кнопка КУПИТЬ (для фокуса с клавиатуры).
func buy_button() -> OsdButton:
	return _buy


## Задаёт причину запрета ("" — можно купить) и обновляет вид.
func set_reason(key: String) -> void:
	reason = key
	if _buy == null or _bought or _burn > 0.0:
		return
	_buy.disabled = key != "" or _bought
	_reason.text = tr(key).to_upper() if key != "" else ""
	var sold := key == "UI_SHOP_SOLD_OUT"
	_reason.add_theme_color_override("font_color", Color(UIStyle.BONE_DIM, 0.8) if sold else Color(UIStyle.SIGNAL_RED, 0.9))
	_preview.tint = Color(0.45, 0.43, 0.38, 0.8) if sold else Color.WHITE
	_body.queue_redraw()


func can_buy() -> bool:
	return reason == "" and not _bought and _burn <= 0.0


func set_selected(on: bool) -> void:
	if on == selected:
		return
	selected = on
	_preview.spin_speed = 1.3 if on else 0.55
	if on:
		_preview.nudge()


## Появление карточки (с задержкой — лесенкой).
func appear(delay: float) -> void:
	_appear = 0.0
	var tw := create_tween()
	tw.tween_interval(delay)
	tw.tween_property(self, "_appear", 1.0, 0.32).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)


## Отказ: короткая тряска.
func shake() -> void:
	_shake = 1.0


## Куплено: зелёная вспышка и штамп КУПЛЕНО.
func play_bought() -> void:
	_bought = true
	_buy.disabled = true
	_buy.visible = false
	_reason.text = ""
	_flash = 1.0
	var tw := create_tween()
	tw.tween_property(self, "_stamp", 1.0, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Не выбрана: сгорает в помехах и схлопывается в полоску.
func play_burn(delay := 0.15) -> void:
	_buy.disabled = true
	_reason.text = ""
	var tw := create_tween()
	tw.tween_interval(delay)
	tw.tween_property(self, "_burn", 1.0, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		_body.pivot_offset = Vector2(W, H) * 0.5
		_preview.set_live(false))
	tw.tween_property(_body, "scale", Vector2(1.06, 0.015), 0.16).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	tw.tween_property(_body, "scale", Vector2(0.0, 0.015), 0.12)
	tw.parallel().tween_property(_body, "modulate:a", 0.0, 0.12)


func _process(delta: float) -> void:
	_t += delta
	var target := 1.0 if selected and not _bought and _burn <= 0.0 else 0.0
	_lift = move_toward(_lift, target, delta * (7.0 if target > _lift else 9.0))
	_flash = move_toward(_flash, 0.22 if _bought else 0.0, delta * 1.6)
	_shake = move_toward(_shake, 0.0, delta * 3.5)
	var e := ease(_lift, -2.4)
	var sx := sin(_t * 70.0) * 6.0 * _shake
	var drop := (1.0 - ease(_appear, -2.0)) * 40.0
	_body.position = Vector2(sx, -10.0 * e + drop)
	_body.modulate.a = _appear if _burn <= 0.0 else _body.modulate.a
	_body.queue_redraw()
	_fx.queue_redraw()


# ------------------------------------------------------------------ рисование

func _kind_text() -> String:
	var def := Game.item_def(item_id)
	match def.get("kind", ""):
		"uses": return "%s %d" % [tr("UI_USES"), int(def["max"])]
		"stack": return "%s ×1" % tr("UI_COUNT")
		"charge": return "%s %d%%" % [tr("UI_CHARGE"), int(def["max"])]
		"upgrade": return tr("UI_UPGRADE")
	return ""


func _draw_body() -> void:
	var r := Rect2(Vector2.ZERO, Vector2(W, H))
	var e := ease(_lift, -2.4)
	var fill := Color(0.075, 0.068, 0.055, 0.96).lerp(Color(0.12, 0.1, 0.07, 0.97), e)
	var border := Color(UIStyle.BONE, 0.2).lerp(Color(UIStyle.AMBER, 0.75), e)
	if _bought:
		border = Color(UIStyle.PHOSPHOR, 0.9)
	UIStyle.draw_chamfer(_body, r, CUT, fill, border, 1.0)
	# Шапка: код позиции и тип предмета.
	var f := UIStyle.mono(true)
	var hc := Color(UIStyle.AMBER, 0.95) if e > 0.5 and not _bought else UIStyle.BONE_DIM
	_body.draw_rect(Rect2(CUT + 2, 1, W - CUT - 3, 22), Color(UIStyle.BONE, 0.05))
	_body.draw_rect(Rect2(1, 23, W - 2, 1), Color(UIStyle.BONE, 0.12))
	_body.draw_string(f, Vector2(CUT + 6, 16), "A%d" % (index + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, hc)
	var kt := _kind_text().to_upper()
	_body.draw_string(UIStyle.mono(), Vector2(60, 16), kt, HORIZONTAL_ALIGNMENT_RIGHT, W - 72, 11, Color(UIStyle.BONE_DIM, 0.85))
	# Подставка под превью: «экран» с рамкой и сеткой.
	var pr := Rect2(10, 30, W - 20, 116)
	_body.draw_rect(pr, Color(0, 0, 0, 0.35))
	var gc := Color(UIStyle.BONE, 0.035)
	var gx := pr.position.x + 19.0
	while gx < pr.end.x:
		_body.draw_rect(Rect2(gx, pr.position.y, 1, pr.size.y), gc)
		gx += 19.0
	var gy := pr.position.y + 19.0
	while gy < pr.end.y:
		_body.draw_rect(Rect2(pr.position.x, gy, pr.size.x, 1), gc)
		gy += 19.0
	# Пятно света под предметом.
	var c := pr.get_center() + Vector2(0, 40)
	for i in 5:
		var k := 1.0 - i / 5.0
		_body.draw_set_transform(c, 0.0, Vector2(1.0, 0.22))
		_body.draw_circle(Vector2.ZERO, 26.0 + i * 12.0, Color(UIStyle.AMBER, 0.035 * k * (0.6 + 0.4 * e)))
	_body.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	UIStyle.draw_brackets(_body, pr.grow(-4), 8.0, 1.0, Color(UIStyle.BONE, 0.3))
	# Разделитель и цена — счётчик плёнки.
	_body.draw_rect(Rect2(14, 279, W - 28, 1), Color(UIStyle.BONE, 0.12))
	var mf := UIStyle.mono()
	_body.draw_string(mf, Vector2(14, 302), tr("UI_PRICE").to_upper(), HORIZONTAL_ALIGNMENT_LEFT, 100, 11, UIStyle.BONE_DIM)
	var no_money := reason == "UI_SHOP_NO_MONEY"
	var pc := UIStyle.SIGNAL_RED if no_money else (UIStyle.PHOSPHOR if _bought else UIStyle.BONE)
	var pt := "₵ " + str(price).pad_zeros(3)
	UIStyle.draw_split_text(_body, f, Vector2(60, 305), pt, 24, pc, 0.8, W - 74, HORIZONTAL_ALIGNMENT_RIGHT)
	UIStyle.draw_scanlines(_body, r.grow(-1), 0.05, 3.0)


func _draw_fx() -> void:
	var r := Rect2(Vector2.ZERO, Vector2(W, H))
	var e := ease(_lift, -2.4)
	# Янтарные уголки видоискателя у выбранной карточки.
	if e > 0.01:
		UIStyle.draw_brackets(_fx, r.grow(3.0 + 5.0 * e), 18.0, 2.0, Color(UIStyle.AMBER, e))
	# Покупка: зелёный фосфор и штамп.
	if _bought:
		_fx.draw_rect(r, Color(UIStyle.PHOSPHOR, 0.28 * _flash))
		UIStyle.draw_brackets(_fx, r.grow(6.0), 18.0, 2.0, UIStyle.PHOSPHOR)
		var s := lerpf(1.9, 1.0, _stamp)
		var center := Vector2(W * 0.5, 88)
		_fx.draw_set_transform(center, deg_to_rad(-7.0), Vector2(s, s))
		var font := UIStyle.heading(650, 4)
		var txt := tr("UI_SHOP_BOUGHT").to_upper()
		var fs := 34
		var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if tw > W - 60:
			fs = int(fs * (W - 60) / tw)
			tw = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var box := Rect2(-tw * 0.5 - 14, -fs * 0.72, tw + 28, fs * 1.3)
		var a := clampf(_stamp * 1.4, 0.0, 1.0)
		_fx.draw_rect(box, Color(UIStyle.INK, 0.82 * a))
		_fx.draw_rect(box, Color(UIStyle.PHOSPHOR, a), false, 2.0)
		_fx.draw_rect(box.grow(-4), Color(UIStyle.PHOSPHOR, 0.45 * a), false, 1.0)
		UIStyle.draw_split_text(_fx, font, Vector2(-tw * 0.5, fs * 0.36), txt, fs, Color(UIStyle.PHOSPHOR, a), 2.0 * (1.0 - _stamp) + 0.6)
		_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# На месте кнопки — зелёная плашка «в сумке».
		var bar := Rect2(8, 316, W - 16, 32)
		_fx.draw_rect(bar, Color(UIStyle.PHOSPHOR, 0.12 + 0.3 * _flash))
		_fx.draw_rect(bar, Color(UIStyle.PHOSPHOR, 0.8), false, 1.0)
		var ck := PackedVector2Array([Vector2(22, 332), Vector2(28, 338), Vector2(40, 325)])
		_fx.draw_polyline(ck, UIStyle.PHOSPHOR, 2.5)
		var bf := UIStyle.heading(560, 3)
		_fx.draw_string(bf, Vector2(50, 339), txt, HORIZONTAL_ALIGNMENT_LEFT, W - 70, 18, UIStyle.PHOSPHOR)
	# Сгорание: помехи, рваные полосы, темнота.
	if _burn > 0.0:
		_rng.seed = int(_t * (2.0 if TapeFx.calm() else 60.0)) * 7919 + index  # щадящий режим: помехи меняются редко
		_fx.draw_rect(r, Color(UIStyle.INK, 0.7 * _burn))
		var n := int(260.0 * _burn)
		for i in n:
			var p := Vector2(_rng.randf() * W, _rng.randf() * H)
			var sz := Vector2(_rng.randf_range(2.0, 12.0), _rng.randf_range(1.0, 3.0))
			var cc := UIStyle.BONE if _rng.randf() < 0.6 else UIStyle.INK
			_fx.draw_rect(Rect2(p, sz), Color(cc, _rng.randf_range(0.25, 0.9) * _burn))
		for i in 4:
			var y := _rng.randf() * H
			_fx.draw_rect(Rect2(0, y, W, _rng.randf_range(2.0, 7.0)), Color(UIStyle.BONE, 0.35 * _burn))
		if _burn > 0.35:
			var gf := UIStyle.mono(true)
			var gt := tr("UI_SHOP_GONE").to_upper()
			var blink := 1.0 if fmod(_t, 0.16) < 0.1 or TapeFx.calm() else 0.4  # щадящий режим: не мигает
			UIStyle.draw_split_text(_fx, gf, Vector2(0, H * 0.5), gt, 18, Color(UIStyle.BONE, blink), 2.5, W, HORIZONTAL_ALIGNMENT_CENTER)
