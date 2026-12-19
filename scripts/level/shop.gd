class_name ShopStand
extends Node3D
## Лавка Отто: прилавок с тремя товарами (купить можно только один),
## живой лавочник за стойкой, стеллаж с хламом, вывеска, лампы, звонок.
## Передняя сторона (к игроку) смотрит в +Z, стена — сзади (−Z).
## Модели — tools/blender/shop_models.py, лавочник — tools/art/m_keeper.py.

const OSWALD := preload("res://assets/fonts/Oswald-Variable.ttf")
## Места товаров на прилавке (x) и глубина (z).
const ITEM_X := [-1.05, 0.0, 1.05]
const ITEM_Z := 0.06
const COUNTER_H := 1.0
## Где стоит лавочник и какой высоты кадр (линия прилавка на рисунке — y≈880 из 1000).
const KEEPER_Z := -0.14
const KEEPER_H := 1.28
const KEEPER_COUNTER_V := 0.88
const WARM := Color(1.0, 0.74, 0.46)
const INK := Color(0.16, 0.08, 0.04)

var offers: Array[ShopOffer] = []
var sold := false
var rng := RandomNumberGenerator.new()
var keeper: MonsterVisual

var _panel: ShopPanel
var _font: FontFile
var _greeted := false
var _chat_t := 0.0
var _hello_key := "KEEPER_HELLO_1"


func _ready() -> void:
	_font = OSWALD.duplicate()
	_font.multichannel_signed_distance_field = true
	_font.msdf_pixel_range = 12
	_font.msdf_size = 64
	add_child(Models.make("shop_booth"))
	_add_colliders()
	_add_keeper()
	_add_offers()
	_add_sign()
	_add_notice()
	_add_props()
	_add_lights()
	_hello_key = "KEEPER_HELLO_%d" % rng.randi_range(1, 3)
	_chat_t = rng.randf_range(12.0, 20.0)


# ------------------------------------------------------------------ постройка

func _box(size: Vector3, pos: Vector3) -> void:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.position = pos
	body.add_child(cs)
	add_child(body)


func _add_colliders() -> void:
	_box(Vector3(3.4, COUNTER_H, 0.82), Vector3(0, COUNTER_H * 0.5, -0.02))   # прилавок
	_box(Vector3(3.6, 2.3, 0.36), Vector3(0, 1.15, -1.22))                    # стеллаж
	for sx in [-1.0, 1.0]:                                                     # дверцы по бокам
		_box(Vector3(0.1, COUNTER_H, 1.05), Vector3(sx * 1.72, COUNTER_H * 0.5, -0.87))


func _add_keeper() -> void:
	keeper = MonsterVisual.new()
	keeper.id = "keeper"
	keeper.height = KEEPER_H
	keeper.glitch = 0.0
	keeper.glow_energy = 0.3
	keeper.position = Vector3(0, COUNTER_H + (KEEPER_COUNTER_V - 0.5) * KEEPER_H, KEEPER_Z)
	add_child(keeper)
	keeper.light.omni_range = 2.5
	keeper.light.position = Vector3(0, 0.5, 0.6)
	keeper.particles.amount = 14
	keeper.set_brightness(1.65)
	keeper.clip_finished.connect(func(_c: String): keeper.play("idle"))


func _add_offers() -> void:
	var pool: Array = Game.SHOP_POOL.duplicate()
	if Game.flashlight_pro:
		pool.erase("flashlight_pro")
	# Перемешиваем своим генератором, чтобы магазин в комнате был одинаковым.
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	for k in 3:
		var o := ShopOffer.new()
		o.shop = self
		o.item_id = pool[k]
		o.price = int(Game.item_def(pool[k])["price"])
		o.position = Vector3(ITEM_X[k], COUNTER_H, ITEM_Z)
		add_child(o)
		offers.append(o)


func label(text: String, size: int, px: float, col: Color, outline := 0, outline_col := Color.BLACK) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = _font
	l.font_size = size
	l.pixel_size = px
	l.modulate = col
	l.outline_size = outline
	l.outline_modulate = outline_col
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


## Вывеска над стеллажом: имя лавки крупно и строка под ним.
func _add_sign() -> void:
	var z := -0.985
	var big := label(tr("KEEPER_SIGN"), 150, 0.0016, Color(1.0, 0.8, 0.45), 18, Color(0.08, 0.04, 0.02))
	big.position = Vector3(0, 2.64, z)
	add_child(big)
	var sub := label(tr("KEEPER_SIGN_SUB").to_upper(), 72, 0.00125, Color(1.0, 0.93, 0.78), 8, Color(0.05, 0.025, 0.01))
	sub.position = Vector3(0, 2.44, z)
	add_child(sub)
	var sl := OmniLight3D.new()
	sl.light_color = Color(1.0, 0.75, 0.45)
	sl.light_energy = 0.9
	sl.omni_range = 1.6
	sl.position = Vector3(0, 2.25, -0.55)
	add_child(sl)


## Бумажное объявление на передней стенке прилавка: «одна вещь в одни руки».
func _add_notice() -> void:
	var paper := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.92, 0.36)
	paper.mesh = q
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.86, 0.8, 0.64)
	m.roughness = 0.9
	# Бумага чуть светится, чтобы объявление читалось в тени прилавка.
	m.emission_enabled = true
	m.emission = Color(0.86, 0.8, 0.64)
	m.emission_energy_multiplier = 0.35
	paper.material_override = m
	paper.position = Vector3(0, 0.6, 0.392)
	paper.rotation.z = deg_to_rad(-1.5)
	add_child(paper)
	var t := label(tr("SHOP_ONE_RULE"), 72, 0.00125, Color(0.55, 0.08, 0.05))
	t.line_spacing = -10.0
	t.position = Vector3(0, 0.6, 0.396)
	t.rotation.z = paper.rotation.z
	t.outline_size = 6
	t.outline_modulate = Color(0.55, 0.08, 0.05)
	add_child(t)
	# Кнопки-кнопки по углам
	for c in [Vector2(-0.42, 0.14), Vector2(0.42, 0.14)]:
		var pin := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.012
		s.height = 0.016
		pin.mesh = s
		var pm := StandardMaterial3D.new()
		pm.albedo_color = Color(0.6, 0.1, 0.08)
		pm.roughness = 0.4
		pin.material_override = pm
		pin.position = Vector3(c.x, 0.6 + c.y, 0.4)
		add_child(pin)


func _add_props() -> void:
	var reg := Models.make("shop_register")
	reg.position = Vector3(-1.52, COUNTER_H, -0.12)
	reg.rotation.y = 0.35
	add_child(reg)
	var bell := ShopBell.new()
	bell.shop = self
	bell.position = Vector3(1.5, COUNTER_H, 0.18)
	add_child(bell)
	var rug := Models.make("shop_rug")
	rug.position = Vector3(0, 0.0, 1.45)
	add_child(rug)


func _add_lights() -> void:
	for x in [-1.25, 1.25]:
		var lamp := Models.make("shop_lamp")
		lamp.position = Vector3(x, LevelGenerator.H, 0.02)
		add_child(lamp)
		var l := OmniLight3D.new()
		l.light_color = WARM
		l.light_energy = 1.5
		l.omni_range = 4.2
		l.omni_attenuation = 1.4
		l.position = Vector3(x, LevelGenerator.H - 0.82, 0.02)
		l.shadow_enabled = x < 0.0 and Settings.shadows_enabled()
		add_child(l)
	# Тёплая подсветка стеллажа за спиной лавочника.
	var back := OmniLight3D.new()
	back.light_color = Color(1.0, 0.66, 0.38)
	back.light_energy = 0.8
	back.omni_range = 2.4
	back.position = Vector3(0, 1.7, -0.75)
	add_child(back)


# ------------------------------------------------------------------ лавочник

func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or keeper == null:
		return
	var d := cam.global_position.distance_to(global_position + global_basis * Vector3(0, 1.5, 0.6))
	if not _greeted and d < 4.2:
		_greeted = true
		keeper_react("nod", "keeper_greet")
	if d < 5.0:
		_chat_t -= delta
		if _chat_t <= 0.0:
			_chat_t = rng.randf_range(14.0, 24.0)
			if not is_instance_valid(_panel):
				_voice("keeper_chuckle", -8.0)


## Реакция лавочника: клип анимации и голос.
func keeper_react(clip: String, voice: String) -> void:
	if keeper:
		keeper.play(clip)
	if voice != "":
		_voice(voice)


func _voice(ev: String, vol := -4.0) -> void:
	var at := keeper.global_position + Vector3.UP * 0.3 if keeper else global_position
	Sfx.play_at("items/" + ev, at, null, {"vol": vol})


func ring_bell() -> void:
	Sfx.play_at("items/shop_bell", global_position + global_basis * Vector3(1.5, 1.1, 0.18), null, {"vol": -2.0})
	await get_tree().create_timer(0.45).timeout
	if is_instance_valid(self):
		keeper_react("nod", "keeper_hum")
		if is_instance_valid(_panel):
			_panel.set_keeper_line("KEEPER_BELL")


# ------------------------------------------------------------------ покупка

## Окно лавки (ui_kit/screens/shop_panel.gd): три карточки и реплика Отто;
## покупка идёт через buy(), как и раньше.
func open_panel() -> void:
	if is_instance_valid(_panel) and not _panel._closing:
		return
	var ids: Array[String] = []
	var costs: Array[int] = []
	for o in offers:
		ids.append(o.item_id)
		costs.append(o.price)
	_panel = ShopPanel.open(get_tree(), ids, costs, sold)
	_panel.set_keeper_line("KEEPER_SOLD" if sold else _hello_key)
	_panel.bought.connect(func(id: String):
		for o in offers:
			if o.item_id == id:
				buy(o)
				return)
	_panel.refused.connect(_on_refused)
	if not sold:
		_voice("keeper_hum", -6.0)


## В окне попытались купить то, что нельзя: Отто качает головой и объясняет.
func _on_refused(_id: String, reason: String) -> void:
	if not is_instance_valid(_panel):
		return
	match reason:
		"UI_SHOP_NO_MONEY":
			_panel.set_keeper_line("KEEPER_POOR")
			keeper_react("deny", "keeper_tsk")
		"UI_SHOP_BAG_FULL":
			_panel.set_keeper_line("KEEPER_FULL")
			keeper_react("deny", "keeper_tsk")
		_:
			_panel.set_keeper_line("KEEPER_SOLD")


func buy(offer: ShopOffer) -> void:
	if sold:
		return
	if Game.money < offer.price:
		Sfx.play("items/shop_deny")
		keeper_react("deny", "keeper_tsk")
		get_tree().call_group("hud", "toast", tr("TOAST_NO_MONEY"))
		return
	if not Game.has_room_for(offer.item_id):
		Audio.ui("error", -4.0)
		keeper_react("deny", "keeper_tsk")
		get_tree().call_group("hud", "toast", tr("TOAST_BAG_FULL"))
		return
	sold = true
	Game.add_money(-offer.price)
	Game.add_item(offer.item_id)
	Audio.play_2d("el_register", -2.0)
	Sfx.play("items/shop_coins_count", {"vol": -4.0})
	get_tree().call_group("hud", "toast", tr("TOAST_BOUGHT_FMT") % tr(Game.item_def(offer.item_id)["name"]))
	for o in offers:
		o.vanish(o == offer)
	if is_instance_valid(_panel):
		_panel.set_keeper_line("KEEPER_THANKS_%d" % rng.randi_range(1, 2))
	await get_tree().create_timer(0.35).timeout
	if is_instance_valid(self):
		keeper_react("nod", "keeper_hum")


## «монета / монеты / монет» по числу (для английского все три — coin/coins).
static func coins_word(n: int) -> String:
	var a := absi(n) % 100
	var b := a % 10
	if a >= 11 and a <= 14:
		return TranslationServer.translate("SHOP_COIN_MANY")
	if b == 1:
		return TranslationServer.translate("SHOP_COIN_ONE")
	if b >= 2 and b <= 4:
		return TranslationServer.translate("SHOP_COIN_FEW")
	return TranslationServer.translate("SHOP_COIN_MANY")


# ------------------------------------------------------------------ товар на прилавке

class ShopOffer:
	extends Node3D
	## Товар: подставка, крупная модель, своя лампочка и ценник с крупной ценой.
	const SIZE := 0.36
	## Наклон длинных тонких вещей на витрине (рад), чтобы читался силуэт.
	const TILT := {"lockpick": 0.7, "flashlight_pro": 0.9}
	const TOP := 0.2   ## высота подставки
	var shop: ShopStand
	var item_id := ""
	var price := 0
	var _spin: Node3D
	var _model: Node3D
	var _label: Label3D
	var _price: Label3D
	var _coins: Label3D
	var _spot: SpotLight3D
	var _glow: OmniLight3D
	var _t := randf() * 5.0

	func _ready() -> void:
		var plinth := Models.make("shop_plinth")
		add_child(plinth)
		_spin = Node3D.new()
		_spin.position.y = TOP
		add_child(_spin)
		_model = Models.item(item_id)
		var tilt := Node3D.new()
		_spin.add_child(tilt)
		tilt.add_child(_model)
		# Подгоняем размер и ставим центром на ось вращения.
		var b := Models.bounds(_model)
		var m := maxf(b.size.x, maxf(b.size.y, b.size.z))
		if m > 0.001:
			var k := SIZE / m
			# Тонкие вещи (отмычка) — крупнее, иначе их не разглядеть.
			var mid := b.size.x + b.size.y + b.size.z - m - minf(b.size.x, minf(b.size.y, b.size.z))
			if mid < m * 0.35:
				k *= 1.15
			_model.scale = Vector3.ONE * k
			_model.position = -Vector3(b.get_center().x, b.get_center().y, b.get_center().z) * k
			var half := b.size.y * k * 0.5
			var a: float = TILT.get(item_id, 0.0)
			tilt.rotation.z = a
			# После наклона нижняя точка поднимается/опускается — ставим вещь на подушку.
			tilt.position.y = half * cos(a) + b.size.x * k * 0.5 * absf(sin(a))
		# Ценник перед товаром: карточка наклонена к покупателю.
		var tag := Models.make("shop_tag")
		tag.position = Vector3(0, 0, 0.27)
		add_child(tag)
		var face := Node3D.new()
		face.position = Vector3(0, 0.085, 0.27)
		face.rotation.x = deg_to_rad(-60.0)
		add_child(face)
		_label = shop.label(tr(Game.item_def(item_id)["name"]).to_upper(), 52, 0.00078, ShopStand.INK, 7, ShopStand.INK)
		_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_label.width = 500.0
		_label.line_spacing = -8.0
		_label.position = Vector3(0, 0.05, 0.005)
		face.add_child(_label)
		_price = shop.label(str(price), 120, 0.00095, Color(0.5, 0.07, 0.04), 6, Color(0.5, 0.07, 0.04))
		_price.position = Vector3(-0.03, -0.035, 0.005)
		_price.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		face.add_child(_price)
		_coins = shop.label(ShopStand.coins_word(price).to_upper(), 44, 0.00085, ShopStand.INK, 6, ShopStand.INK)
		_coins.position = Vector3(-0.015, -0.045, 0.005)
		_coins.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		face.add_child(_coins)
		# Своя лампочка над товаром.
		_spot = SpotLight3D.new()
		_spot.light_color = Color(1.0, 0.86, 0.62)
		_spot.light_energy = 3.0
		_spot.spot_range = 1.6
		_spot.spot_angle = 20.0
		_spot.spot_attenuation = 0.6
		_spot.position = Vector3(0, 1.0, 0.25)
		_spot.rotation.x = -PI * 0.5 + 0.24
		add_child(_spot)
		var glow := OmniLight3D.new()
		glow.light_color = Color(1.0, 0.9, 0.72)
		glow.light_energy = 1.8
		glow.omni_range = 0.75
		glow.position = Vector3(0, TOP + 0.25, 0.3)
		add_child(glow)
		_glow = glow
		var body := StaticBody3D.new()
		body.collision_layer = 2
		body.collision_mask = 0
		body.set_meta("interact_owner", self)
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(0.5, 0.5, 0.65)
		cs.shape = sh
		cs.position = Vector3(0, 0.25, 0.12)
		body.add_child(cs)
		add_child(body)

	func _process(delta: float) -> void:
		_t += delta
		if _spin:
			# Покачивается лицом к покупателю (плоская отмычка не прячется «ребром»).
			_spin.rotation.y = sin(_t * 0.7) * 0.55
			_spin.position.y = TOP + 0.015 + sin(_t * 1.7) * 0.012

	func can_interact() -> bool:
		return not shop.sold

	func get_prompt() -> String:
		return tr("ACT_BUY_FMT") % [tr(Game.item_def(item_id)["name"]), price]

	func interact(_player: Node) -> void:
		shop.open_panel()

	func vanish(bought: bool) -> void:
		var tw := create_tween()
		tw.tween_property(_spin, "scale", Vector3.ONE * 0.01, 0.4 if bought else 0.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		tw.tween_callback(_spin.hide)
		create_tween().tween_property(_spot, "light_energy", 0.0, 0.8)
		create_tween().tween_property(_glow, "light_energy", 0.0, 0.8)
		_label.text = tr("SHOP_SOLD") if bought else tr("SHOP_GONE")
		_price.text = ""
		_coins.text = ""
		_label.position.y = 0.0
		_label.font_size = 80
		var c := Color(0.12, 0.42, 0.12) if bought else Color(0.4, 0.3, 0.24)
		_label.modulate = c
		_label.outline_modulate = c


# ------------------------------------------------------------------ звонок на прилавке

class ShopBell:
	extends Node3D
	var shop: ShopStand
	var _cool := 0.0

	func _ready() -> void:
		add_child(Models.make("shop_bell"))
		var body := StaticBody3D.new()
		body.collision_layer = 2
		body.collision_mask = 0
		body.set_meta("interact_owner", self)
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(0.2, 0.16, 0.2)
		cs.shape = sh
		cs.position = Vector3(0, 0.08, 0)
		body.add_child(cs)
		add_child(body)

	func _process(delta: float) -> void:
		_cool = maxf(0.0, _cool - delta)

	func can_interact() -> bool:
		return _cool <= 0.0

	func get_prompt() -> String:
		return tr("ACT_RING_BELL")

	func interact(_player: Node) -> void:
		_cool = 1.2
		shop.ring_bell()
