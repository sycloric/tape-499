class_name ReviveShrine
extends Node3D
## Онлайн: «Возвращение» в лавке Отто. Старый столик у стены рядом с прилавком:
## свечи, фотография в траурной рамке, табличка на стене с ценой.
## Живой игрок платит монетами — и мёртвый товарищ возвращается в эту комнату.
## Сама сетевая часть — Net.session.buy_revive(); здесь только предмет и оплата.
## Лицо (к игроку) смотрит в +Z, стена — сзади (−Z). Ставится через place_in().

const OSWALD := preload("res://assets/fonts/Oswald-Variable.ttf")
const GRIME := preload("res://assets/textures/grime.png")
const WARM := Color(1.0, 0.74, 0.46)
const INK := Color(0.16, 0.08, 0.04)
const RED_INK := Color(0.5, 0.07, 0.04)

## Столик: ширина (вдоль стены), глубина, высота столешницы.
const W := 0.72
const D := 0.44
const TOP_Y := 0.74
## Отступ задней кромки столика от стены.
const WALL_GAP := 0.03
## Ширина строки на табличке (м) и обычный размер шрифта строки «Вернуть: …».
const SIGN_TEXT_W := 1.0
const WHO_SIZE := 96
## Пока выкупленный игрок не исчез из списка мёртвых, второй раз за него не берём (с).
const PENDING_TIME := 6.0

## Комната (номер), где стоит столик: туда и возвращается игрок.
var room := -1
## Для проверок без сети можно подставить свой объект с тем же API, что у NetSession.
var session: Object = null

var _font: FontFile
var _shop: Node
var _candles: Array[Dictionary] = []   ## {root, flame, core, light, wax, lit, k, seed}
var _title: Label3D
var _who: Label3D
var _price: Label3D
var _coins: Label3D
var _sign_light: OmniLight3D
var _poll_t := 0.0
var _cool := 0.0
var _flare := 0.0
var _t := 0.0
var _dead: Array = []
var _cost := 0
var _pending := {}                     ## id → сколько секунд ещё не брать за него деньги
var _calm_k := 1.0


# ------------------------------------------------------------------ размещение

## Ставит «Возвращение» в лавку c (только в онлайн-забеге). Вызывать после постройки комнаты.
static func place_in(c: Chamber) -> ReviveShrine:
	if c == null or not Net.active or c.kind != Chamber.Kind.SHOP:
		return null
	return spawn(c)


## Без проверки сети (для отладки): ставит столик в комнату c.
static func spawn(c: Chamber) -> ReviveShrine:
	var s := ReviveShrine.new()
	s.name = "ReviveShrine"
	s.room = c.index
	var spot := spot_for(c)
	s.position = Vector3(spot.x, 0.0, spot.z)
	s.rotation.y = spot.y
	c.add_child(s)
	return s


## Место в координатах комнаты: (x, поворот по Y, z).
## Лавка Отто стоит у левой стены (x0 + 1.4) и занимает 3.6 м вдоль Z посередине
## комнаты. Столик — у той же левой стены, в простенке между задним торцом лавки
## и задней стеной (по пути к выходу его видно прямо перед собой). Проход от входа
## (entry_x, z_front) к выходу (exit_x, z_back) идёт по середине и не задевается.
## Если вдруг там тесно или рядом выход — в простенок у передней стены.
static func spot_for(c: Chamber) -> Vector3:
	var half_t := LevelGenerator.T * 0.5
	var zc := (c.z_front + c.z_back) * 0.5
	var booth_half := 1.9          # половина длины лавки (стеллаж 3.6 м) + зазор
	var x := c.x0 + half_t + WALL_GAP + D * 0.5
	var exit_x: float = c.get_meta("exit_x", c.entry_x)
	var far_x := x + D * 0.5 + 0.6  # дальняя кромка столика + место, чтобы встать
	var z_back_spot := (c.z_back + half_t + zc - booth_half) * 0.5
	var z_front_spot := (c.z_front - half_t + zc + booth_half) * 0.5
	var room_back := (zc - booth_half) - (c.z_back + half_t)
	var back_ok := room_back >= W + 0.3 and absf(exit_x - x) > 1.0 + D * 0.5 + 0.2
	var z := z_back_spot
	if not back_ok:
		z = z_front_spot
	elif far_x > exit_x - 1.0 and z - W * 0.5 < c.z_back + 1.9:
		z = z_front_spot
	return Vector3(x, PI * 0.5, z)


# ------------------------------------------------------------------ постройка

func _ready() -> void:
	_font = OSWALD.duplicate()
	_font.multichannel_signed_distance_field = true
	_font.msdf_pixel_range = 12
	_font.msdf_size = 64
	_build_table()
	_build_shelf_junk()
	_build_candles()
	_build_photo()
	_build_sign()
	_build_bodies()
	_shop = _find_shop()
	_refresh(true)


func _mat(col: Color, rough := 0.8, grime := true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	if grime:
		m.albedo_texture = GRIME
		m.uv1_triplanar = true
		m.uv1_scale = Vector3(1.6, 1.6, 1.6)
	return m


func _mesh(mesh: Mesh, mat: Material, pos: Vector3, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	(parent if parent else self).add_child(mi)
	return mi


func _box(size: Vector3, mat: Material, pos: Vector3, parent: Node3D = null) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _mesh(b, mat, pos, parent)


func _cyl(r_top: float, r_bot: float, h: float, mat: Material, pos: Vector3, parent: Node3D = null, seg := 16) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return _mesh(c, mat, pos, parent)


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


## Старый столик: потёртая тёмная столешница, царга, точёные ножки, полка внизу, салфетка.
func _build_table() -> void:
	var wood := _mat(Color(0.27, 0.16, 0.09), 0.62)
	var wood_dark := _mat(Color(0.17, 0.1, 0.06), 0.7)
	_box(Vector3(W, 0.04, D), wood, Vector3(0, TOP_Y - 0.02, 0))
	# Скол на углу столешницы — светлее, «стёртый лак».
	_box(Vector3(0.12, 0.041, 0.08), _mat(Color(0.38, 0.25, 0.15), 0.85), Vector3(W * 0.5 - 0.07, TOP_Y - 0.02, D * 0.5 - 0.05))
	_box(Vector3(W - 0.08, 0.09, D - 0.08), wood_dark, Vector3(0, TOP_Y - 0.085, 0))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var p := Vector3(sx * (W * 0.5 - 0.055), 0.0, sz * (D * 0.5 - 0.055))
			_cyl(0.022, 0.014, TOP_Y - 0.13, wood_dark, p + Vector3(0, (TOP_Y - 0.13) * 0.5, 0), null, 8)
			_box(Vector3(0.05, 0.06, 0.05), wood_dark, p + Vector3(0, TOP_Y - 0.16, 0))
	_box(Vector3(W - 0.1, 0.022, D - 0.1), wood, Vector3(0, 0.2, 0))
	# Кружевная салфетка (потемневшая от времени).
	var lace := _mat(Color(0.8, 0.76, 0.66), 0.95)
	lace.emission_enabled = true
	lace.emission = Color(0.8, 0.76, 0.66)
	lace.emission_energy_multiplier = 0.05
	var doily := _cyl(0.2, 0.2, 0.003, lace, Vector3(0.05, TOP_Y + 0.0015, 0.03), null, 24)
	doily.scale = Vector3(1.15, 1, 0.82)


## На нижней полке: стопка старых конвертов и огарок.
func _build_shelf_junk() -> void:
	var paper := _mat(Color(0.72, 0.66, 0.52), 0.95)
	for i in 4:
		var e := _box(Vector3(0.22, 0.012, 0.13), paper, Vector3(-0.12 + randf_range(-0.01, 0.01), 0.218 + i * 0.012, 0.02))
		e.rotation.y = randf_range(-0.25, 0.25)
	var tie := _box(Vector3(0.012, 0.055, 0.14), _mat(Color(0.45, 0.08, 0.06), 0.6, false), Vector3(-0.12, 0.24, 0.02))
	tie.rotation.y = 0.1
	var stub := _cyl(0.022, 0.024, 0.05, _mat(Color(0.78, 0.72, 0.6), 0.5), Vector3(0.17, 0.236, -0.02))
	stub.rotation.z = PI * 0.5


## Три свечи на латунных блюдцах: первая горит, если мёртв хоть один товарищ,
## вторая — если двое, третья — если трое.
func _build_candles() -> void:
	# [место, высота свечи, радиус, высота подсвечника]
	var specs := [
		[Vector3(0.1, TOP_Y, 0.04), 0.2, 0.032, 0.15],
		[Vector3(0.25, TOP_Y, 0.06), 0.13, 0.03, 0.0],
		[Vector3(0.27, TOP_Y, -0.1), 0.09, 0.028, 0.0],
	]
	var brass := _mat(Color(0.55, 0.42, 0.2), 0.35, false)
	brass.metallic = 0.7
	for i in specs.size():
		var pos: Vector3 = specs[i][0]
		var h: float = specs[i][1]
		var r: float = specs[i][2]
		var stick: float = specs[i][3]
		var root := Node3D.new()
		root.position = pos
		add_child(root)
		if stick > 0.0:
			# Латунный подсвечник: основание, ножка, чашечка.
			_cyl(0.05, 0.065, 0.02, brass, Vector3(0, 0.01, 0), root, 20)
			_cyl(0.013, 0.02, stick - 0.03, brass, Vector3(0, 0.02 + (stick - 0.03) * 0.5, 0), root, 12)
			_mesh(_sphere(0.022), brass, Vector3(0, stick * 0.45, 0), root)
			root = _sub(root, Vector3(0, stick - 0.012, 0))
		_cyl(r + 0.035, r + 0.03, 0.012, brass, Vector3(0, 0.006, 0), root, 20)
		var wax := _mat(Color(0.86, 0.8, 0.66), 0.45, false)
		wax.emission_enabled = true
		wax.emission = Color(1.0, 0.62, 0.3)
		wax.emission_energy_multiplier = 0.0
		_cyl(r * 0.92, r, h, wax, Vector3(0, 0.012 + h * 0.5, 0), root, 14)
		# Потёки воска.
		for k in 3:
			var a := float(k) * 2.1 + i
			var drip := _cyl(0.006, 0.008, h * randf_range(0.25, 0.55), wax, Vector3(cos(a) * r * 0.95, 0.012 + h - h * 0.2, sin(a) * r * 0.95), root, 6)
			drip.position.y = 0.012 + h - (drip.mesh as CylinderMesh).height * 0.5
		var pool := _cyl(r + 0.012, r + 0.012, 0.006, wax, Vector3(0, 0.015, 0), root, 14)
		pool.scale = Vector3(1.0, 1.0, 0.85)
		_cyl(0.0018, 0.0018, 0.016, _mat(Color(0.05, 0.04, 0.03), 0.9, false), Vector3(0, 0.012 + h + 0.008, 0), root, 4)
		# Пламя: мягкая оболочка и яркая сердцевина.
		# Пламя непрозрачное и «самосветящееся»: его видно и в луче фонарика.
		var fm := StandardMaterial3D.new()
		fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fm.albedo_color = Color(1.0, 0.42, 0.08)
		var flame := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.5
		sm.height = 1.0
		sm.radial_segments = 12
		sm.rings = 6
		flame.mesh = sm
		flame.material_override = fm
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flame.position = Vector3(0, 0.012 + h + 0.055, 0)
		root.add_child(flame)
		var cm := fm.duplicate() as StandardMaterial3D
		cm.albedo_color = Color(1.0, 0.86, 0.45)
		var core := MeshInstance3D.new()
		core.mesh = sm
		core.material_override = cm
		core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		core.scale = Vector3(0.62, 0.62, 0.62)
		core.position = Vector3(0, -0.16, 0.0)
		flame.add_child(core)
		# Ореол вокруг огонька: мягкое свечение, видно издалека.
		var halo := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.26, 0.26) if i == 0 else Vector2(0.18, 0.18)
		halo.mesh = q
		var hm := StandardMaterial3D.new()
		hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		hm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		hm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		hm.albedo_texture = _glow_tex()
		hm.albedo_color = Color(1.0, 0.55, 0.22, 0.85)
		halo.material_override = hm
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		halo.position = flame.position
		root.add_child(halo)
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.62, 0.3)
		l.omni_range = 2.4 if i == 0 else 1.2
		l.omni_attenuation = 1.3
		l.light_energy = 0.0
		l.shadow_enabled = i == 0 and Settings.shadows_enabled()
		l.position = Vector3(0, 0.012 + h + 0.06, 0)
		root.add_child(l)
		_candles.append({"root": root, "flame": flame, "core": core, "light": l, "wax": wax, "halo": halo, "halo_mat": hm,
			"lit": 0.0, "want": 0.0, "k": 1.0, "seed": randf() * 100.0, "base": 0.75 if i == 0 else 0.3})
		flame.visible = false
		halo.visible = false


## Фотография в рамке, прислонённая к стене; на уголке — траурная ленточка.
func _build_photo() -> void:
	var frame := Node3D.new()
	frame.position = Vector3(-0.17, TOP_Y, -D * 0.5 + 0.07)
	frame.rotation.x = deg_to_rad(-12.0)
	frame.rotation.y = deg_to_rad(8.0)
	add_child(frame)
	var fw := 0.24
	var fh := 0.3
	var wood := _mat(Color(0.12, 0.07, 0.04), 0.5)
	_box(Vector3(fw, fh, 0.02), wood, Vector3(0, fh * 0.5, 0), frame)
	# Снимок: выцветшая сепия и тёмный силуэт человека.
	var photo := _mat(Color(0.66, 0.55, 0.4), 0.9)
	photo.emission_enabled = true
	photo.emission = Color(0.66, 0.55, 0.4)
	photo.emission_energy_multiplier = 0.12
	_box(Vector3(fw - 0.05, fh - 0.05, 0.002), photo, Vector3(0, fh * 0.5, 0.0105), frame)
	var shade := _mat(Color(0.2, 0.13, 0.08), 0.95, false)
	var head := _mesh(_sphere(0.04), shade, Vector3(0, fh * 0.5 + 0.035, 0.0125), frame)
	head.scale = Vector3(0.85, 1.05, 0.08)
	var body := _mesh(_sphere(0.085), shade, Vector3(0, fh * 0.5 - 0.085, 0.0125), frame)
	body.scale = Vector3(1.0, 0.7, 0.05)
	# Нижнюю часть «плеч» обрезает край снимка — закрываем полоской паспарту.
	_box(Vector3(fw - 0.05, 0.03, 0.003), wood, Vector3(0, 0.02, 0.012), frame)
	var ribbon := _box(Vector3(0.022, 0.11, 0.004), _mat(Color(0.03, 0.03, 0.03), 0.6, false), Vector3(fw * 0.5 - 0.035, fh - 0.035, 0.014), frame)
	ribbon.rotation.z = deg_to_rad(45.0)
	# Подпорка сзади.
	var leg := _box(Vector3(0.03, 0.2, 0.01), wood, Vector3(0, 0.1, -0.05), frame)
	leg.rotation.x = deg_to_rad(28.0)


static var _glow: GradientTexture2D

static func _glow_tex() -> GradientTexture2D:
	if _glow == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.35, Color(1, 1, 1, 0.35))
		_glow = GradientTexture2D.new()
		_glow.gradient = g
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5, 0.5)
		_glow.fill_to = Vector2(1.0, 0.5)
		_glow.width = 64
		_glow.height = 64
	return _glow


func _sub(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n


func _sphere(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 16
	s.rings = 8
	return s


## Табличка на стене над столиком: кусок картона, надписи от руки.
func _build_sign() -> void:
	var sw := 1.12
	var sh := 0.82
	var y := 1.52
	var z := -D * 0.5 - WALL_GAP + 0.012
	var board := _mat(Color(0.78, 0.7, 0.53), 0.95)
	board.uv1_scale = Vector3(0.9, 0.9, 0.9)
	# Бумага чуть светится, чтобы надписи читались и без свечей.
	board.emission_enabled = true
	board.emission = Color(0.78, 0.7, 0.53)
	board.emission_energy_multiplier = 0.22
	var card := _box(Vector3(sw, sh, 0.006), board, Vector3(0, y, z))
	card.rotation.z = deg_to_rad(-1.2)
	# Нарисованная рамка (красные чернила).
	var ink := _mat(Color(0.45, 0.07, 0.04), 0.9, false)
	ink.emission_enabled = true
	ink.emission = Color(0.45, 0.07, 0.04)
	ink.emission_energy_multiplier = 0.2
	for b in [[Vector3(sw - 0.06, 0.008, 0.002), Vector3(0, sh * 0.5 - 0.03, 0)], [Vector3(sw - 0.06, 0.008, 0.002), Vector3(0, -sh * 0.5 + 0.03, 0)],
			[Vector3(0.008, sh - 0.06, 0.002), Vector3(sw * 0.5 - 0.03, 0, 0)], [Vector3(0.008, sh - 0.06, 0.002), Vector3(-sw * 0.5 + 0.03, 0, 0)]]:
		_box(b[0], ink, b[1] + Vector3(0, 0, 0.004), card)
	# Скотч по углам.
	var tape := _mat(Color(0.85, 0.8, 0.6, 0.75), 0.4, false)
	tape.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for c in [Vector2(-1, 1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, -1)]:
		var t := _box(Vector3(0.12, 0.035, 0.002), tape, Vector3(c.x * (sw * 0.5 - 0.02), c.y * (sh * 0.5 - 0.02), 0.005), card)
		t.rotation.z = deg_to_rad(-38.0 * c.x * c.y)
	var lz := 0.006
	_title = label(tr("NET_REVIVE_SIGN").to_upper(), 160, 0.0013, RED_INK, 14, RED_INK)
	_title.position = Vector3(0, 0.235, lz)
	card.add_child(_title)
	_who = label("", WHO_SIZE, 0.0014, INK, 10, INK)
	_who.position = Vector3(0, 0.04, lz)
	_who.width = 760.0
	_who.autowrap_mode = TextServer.AUTOWRAP_OFF
	card.add_child(_who)
	_price = label("", 150, 0.0014, RED_INK, 12, RED_INK)
	_price.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_price.position = Vector3(-0.015, -0.2, lz)
	card.add_child(_price)
	_coins = label("", 88, 0.0013, INK, 9, INK)
	_coins.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_coins.position = Vector3(0.015, -0.222, lz)
	card.add_child(_coins)
	# Тусклая лампочка над табличкой: её видно издалека и при погасших свечах.
	_sign_light = OmniLight3D.new()
	_sign_light.light_color = WARM
	_sign_light.light_energy = 0.4
	_sign_light.omni_range = 1.4
	_sign_light.position = Vector3(0, y + 0.6, z + 0.45)
	add_child(_sign_light)


func _build_bodies() -> void:
	# Сам столик — твёрдый (через него не пройти).
	var solid := StaticBody3D.new()
	var scs := CollisionShape3D.new()
	var ssh := BoxShape3D.new()
	ssh.size = Vector3(W, TOP_Y, D)
	scs.shape = ssh
	scs.position = Vector3(0, TOP_Y * 0.5, 0)
	solid.add_child(scs)
	add_child(solid)
	# Для взаимодействия: столик, свечи и табличка на стене.
	var body := StaticBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	body.set_meta("interact_owner", self)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(W + 0.12, 1.9, D + 0.1)
	cs.shape = sh
	cs.position = Vector3(0, 0.95, 0.02)
	body.add_child(cs)
	add_child(body)


func _find_shop() -> Node:
	var p := get_parent()
	if p == null:
		return null
	var found := p.find_children("*", "ShopStand", false, false)
	return found[0] if not found.is_empty() else null


# ------------------------------------------------------------------ состояние

func _session() -> Object:
	if session != null:
		return session if is_instance_valid(session) else null
	if not Net.active or Net.session == null or not is_instance_valid(Net.session):
		return null
	return Net.session


## Кого можно выкупить: мёртвые товарищи по порядку, кроме только что выкупленных.
func _buyable() -> Array:
	var out := []
	for id in _dead:
		if not _pending.has(int(id)):
			out.append(int(id))
	return out


func _refresh(force := false) -> void:
	var s := _session()
	var dead: Array = []
	var cost := 0
	if s != null:
		dead = s.call("dead_teammates")
		cost = int(s.call("revive_price"))
	if not force and dead == _dead and cost == _cost:
		return
	_dead = dead.duplicate()
	_cost = cost
	for id in _pending.keys():
		if not _dead.has(id):
			_pending.erase(id)
	var n := _dead.size()
	for i in _candles.size():
		_candles[i]["want"] = 1.0 if i < n else 0.0
	_update_sign()


func _update_sign() -> void:
	if _who == null:
		return
	var buy := _buyable()
	if _session() == null:
		_who.text = ""
		_price.text = ""
		_coins.text = ""
		return
	if buy.is_empty():
		_who.text = tr("NET_REVIVE_SIGN_NOBODY").to_upper()
	else:
		var nick := Net.nick_of(buy[0])
		if nick.length() > 16:
			nick = nick.left(15) + "…"
		_who.text = (tr("NET_REVIVE_SIGN_WHO_FMT") % nick).to_upper()
	_fit(_who, WHO_SIZE, SIGN_TEXT_W)
	_price.text = str(_cost)
	_coins.text = ShopStand.coins_word(_cost).to_upper()


## Длинный ник не вылезает за табличку: уменьшаем шрифт строки.
func _fit(l: Label3D, base: int, max_w: float) -> void:
	l.font_size = base
	var w := _font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, base).x * l.pixel_size
	if w > max_w:
		l.font_size = maxi(24, int(base * max_w / w))


func _process(delta: float) -> void:
	_t += delta
	_cool = maxf(0.0, _cool - delta)
	for id in _pending.keys():
		if not _pending.has(id):
			continue
		_pending[id] -= delta
		if _pending[id] <= 0.0:
			_pending.erase(id)
			_refresh(true)
	_poll_t -= delta
	if _poll_t <= 0.0:
		_poll_t = 0.2
		_refresh()
	_flare = maxf(0.0, _flare - delta)
	var calm := Settings.calm()
	for c in _candles:
		var want: float = c["want"]
		if _flare > 0.0 and want <= 0.0 and c == _candles[0]:
			want = 1.0   # вспышка последней свечи после покупки
		c["lit"] = move_toward(c["lit"], want, delta * (1.6 if want > c["lit"] else 0.9))
		var lit: float = c["lit"]
		var flame: MeshInstance3D = c["flame"]
		var light: OmniLight3D = c["light"]
		var wax: StandardMaterial3D = c["wax"]
		var halo: MeshInstance3D = c["halo"]
		flame.visible = lit > 0.02
		halo.visible = flame.visible
		if not flame.visible:
			light.light_energy = 0.0
			wax.emission_energy_multiplier = 0.0
			continue
		var s: float = c["seed"]
		var f: float
		if calm:
			f = 0.94 + 0.06 * sin(_t * 1.3 + s)
		else:
			f = 0.86 + 0.08 * sin(_t * 11.0 + s) + 0.05 * sin(_t * 23.7 + s * 2.0) + 0.04 * sin(_t * 3.3 + s)
			if randf() < delta * 0.6:
				c["k"] = randf_range(0.55, 0.8)   # редкий «вздох» сквозняка
			c["k"] = move_toward(c["k"], 1.0, delta * 2.5)
			f *= c["k"]
		var boost := 1.0 + (_flare / 1.2) * (1.2 if calm else 2.4)
		var sway := 0.0 if calm else sin(_t * 5.0 + s) * 0.12
		flame.scale = Vector3(0.042, 0.1 * f * boost, 0.042) * lit
		flame.rotation.z = sway * 0.6
		light.light_energy = c["base"] * f * lit * boost
		halo.scale = Vector3.ONE * lit * (0.85 + 0.15 * f) * (1.0 + (boost - 1.0) * 0.5)
		(c["halo_mat"] as StandardMaterial3D).albedo_color.a = 0.85 * lit * f
		wax.emission_energy_multiplier = 0.35 * f * lit


# ------------------------------------------------------------------ взаимодействие

func can_interact() -> bool:
	var s := _session()
	if s == null:
		return false
	return not bool(s.get("local_dead"))


func get_prompt() -> String:
	var buy := _buyable()
	if buy.is_empty():
		return tr("NET_REVIVE_NOBODY") if _dead.is_empty() else tr("NET_REVIVE_COMING")
	return tr("NET_REVIVE_BUY_FMT") % [Net.nick_of(buy[0]), _cost, ShopStand.coins_word(_cost)]


func interact(_player: Node) -> void:
	if _cool > 0.0:
		return
	_cool = 0.8
	var s := _session()
	if s == null or bool(s.get("local_dead")):
		return
	_refresh(true)
	var buy := _buyable()
	if buy.is_empty():
		Sfx.play("items/shop_deny", {"vol": -10.0})
		_toast(tr("NET_REVIVE_NOBODY") if _dead.is_empty() else tr("NET_REVIVE_COMING"))
		return
	var id: int = buy[0]
	var price := int(s.call("revive_price"))
	if Game.money < price:
		Sfx.play("items/shop_deny")
		_keeper("deny", "keeper_tsk")
		_toast(tr("NET_REVIVE_NO_MONEY_FMT") % [price, ShopStand.coins_word(price)])
		return
	Game.add_money(-price)
	if not bool(s.call("buy_revive", id, room)):
		Game.add_money(price)   # не вышло — деньги назад
		Sfx.play("items/shop_deny")
		_toast(tr("NET_REVIVE_FAILED"))
		return
	_pending[id] = PENDING_TIME
	Audio.play_2d("el_register", -2.0)
	Sfx.play("items/shop_coins_count", {"vol": -4.0})
	_flare = 1.2
	_update_sign()
	await get_tree().create_timer(0.35).timeout
	if is_instance_valid(self):
		_keeper("nod", "keeper_hum")


func _keeper(clip: String, voice: String) -> void:
	if _shop and is_instance_valid(_shop) and _shop.has_method("keeper_react"):
		_shop.keeper_react(clip, voice)


func _toast(text: String) -> void:
	get_tree().call_group("hud", "toast", text)
