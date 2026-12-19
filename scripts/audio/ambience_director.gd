class_name AmbienceDirector
extends Node
## Фон для каждой зоны: постоянный слой (гул, вентиляция, ветер) + случайные
## далёкие звуки вокруг игрока (трубы, шаги, скрипы, лифт, пищание приборов).
## Темнота, магазин и шкаф меняют слои. Пугалки (hold) на время глушат случайные звуки.
##
## Использование (game.gd):
##   ambience = AmbienceDirector.new()
##   add_child(ambience)
##   ambience.bind(player)
##   ambience.set_zone(zone)        # в _on_new_room
##   ambience.set_room(current)     # при входе в комнату (размер, свет, магазин)
##   ambience.set_hidden(true/false)# шкаф
##   ambience.hold(8.0)             # во время предупреждения монстра

const BEDS := ["z0_office_bed", "z1_warehouse_bed", "z2_hotel_bed", "z3_hospital_bed", "z4_depth_bed"]

## Старые фоны зон из основной игры (если есть) — тихий второй слой под новым фоном.
## Выключить: use_old_zone_layers = false.
const OLD_ZONE_LAYERS := ["res://assets/audio/ambience/zone_offices.ogg", "res://assets/audio/ambience/zone_storage.ogg",
	"res://assets/audio/ambience/zone_hotel.ogg", "res://assets/audio/ambience/zone_ward.ogg", "res://assets/audio/ambience/zone_deep.ogg"]
@export var use_old_zone_layers := true
@export var old_layer_db := -10.0

## Случайные звуки зоны: событие -> вес.
const ONESHOTS := [
	{"light_buzz": 3, "vent_rattle": 2, "pipe_knock": 2, "distant_steps": 1, "distant_knock": 1, "floor_creak": 1, "distant_thud": 1},
	{"chain_rattle": 3, "metal_ping": 2, "pipe_groan": 2, "distant_thud": 2, "wind_gust": 2, "distant_steps": 1, "pipe_knock": 1},
	{"elevator_ding": 2, "floor_creak": 3, "radiator_ticks": 2, "distant_knock": 2, "music_box_far": 1, "distant_steps": 1, "pipe_knock": 1},
	{"monitor_beeps": 3, "gurney_squeak": 2, "pa_static": 2, "light_buzz": 2, "pipe_knock": 1, "distant_steps": 1, "vent_rattle": 1},
	{"deep_groan": 3, "stone_fall": 2, "wind_gust": 2, "pipe_groan": 2, "chain_rattle": 1, "distant_thud": 1, "metal_ping": 1},
]
## В темноте чаще слышны шаги и скрипы (кажется, что кто-то рядом).
const DARK_EXTRA := {"distant_steps": 3, "floor_creak": 2, "distant_knock": 1}
## Пауза между случайными звуками, сек (делится на 1 + 0.12 * зона).
@export var interval := Vector2(14.0, 30.0)
@export var bed_volume_db := 0.0
## Звуки, которые не стоит повторять подряд (запоминаем последние два).
var _recent: Array[String] = []

var player: Node3D
var zone := -1
var powered := true
var in_shop := false
var hidden := false
var _timer := 6.0
var _hold := 0.0


func bind(p: Node3D) -> void:
	player = p


func _ready() -> void:
	_timer = randf_range(5.0, 9.0)


## Новая зона: плавно меняем фон.
func set_zone(z: int) -> void:
	z = clampi(z, 0, BEDS.size() - 1)
	if z == zone:
		return
	zone = z
	Sfx.zone = z
	_apply_beds(4.0)


## Вход в комнату. Принимает Chamber (или любой узел с x0/x1/z_front/z_back/powered/kind).
func set_room(c: Node) -> void:
	if c == null:
		return
	if "zone" in c and int(c.zone) != zone:
		set_zone(int(c.zone))
	var w := absf(float(c.x1) - float(c.x0))
	var d := absf(float(c.z_front) - float(c.z_back))
	var surf: String = String(c.get_meta("surface", ""))
	var big := w * d > 250.0
	Sfx.set_room(w, d, surf, zone, 3.6 if big else 3.0)
	var was_shop := in_shop
	in_shop = "kind" in c and int(c.kind) == Chamber.Kind.SHOP
	if in_shop and not was_shop:
		Sfx.play("items/shop_bell")
	powered = bool(c.powered) if "powered" in c else true
	_apply_beds(2.0)


func set_power(on: bool, with_sound := true) -> void:
	if on == powered:
		return
	powered = on
	if not on and with_sound:
		Sfx.play("oneshots/power_down")
	_apply_beds(1.5 if on else 0.6)


func set_hidden(on: bool) -> void:
	hidden = on
	Sfx.set_muffled(on)
	if on:
		Sfx.set_room_closet()
		Sfx.loop_2d("amb_hide", "ambience/wardrobe_bed", 0.0, 0.6)
	else:
		Sfx.stop_loop_2d("amb_hide", 0.8)
	_apply_beds(0.6)


## Тишина случайных звуков на seconds (например, пока летит монстр).
func hold(seconds: float) -> void:
	_hold = maxf(_hold, seconds)


func _apply_beds(fade: float) -> void:
	if zone < 0:
		return
	var bed: String = "ambience/" + BEDS[zone]
	var main := bed_volume_db
	var off := -60.0
	var shop_v := -60.0
	if in_shop:
		main = bed_volume_db - 18.0
		shop_v = 0.0
	elif not powered:
		main = bed_volume_db - 20.0
		off = 0.0
	if hidden:
		main -= 4.0
	Sfx.loop_2d("amb_bed", bed, main, fade)
	var old_path: String = OLD_ZONE_LAYERS[zone]
	if use_old_zone_layers and ResourceLoader.exists(old_path):
		Sfx.loop_2d("amb_old", old_path, main + old_layer_db, fade)
	else:
		Sfx.stop_loop_2d("amb_old", fade)
	if off > -59.0:
		Sfx.loop_2d("amb_dark", "ambience/power_off_bed", off, fade)
	else:
		Sfx.stop_loop_2d("amb_dark", fade)
	if shop_v > -59.0:
		Sfx.loop_2d("amb_shop", "ambience/shop_bed", shop_v, fade)
	else:
		Sfx.stop_loop_2d("amb_shop", fade)


func _process(delta: float) -> void:
	if player == null or not is_instance_valid(player) or zone < 0 or get_tree().paused:
		return
	_hold = maxf(_hold - delta, 0.0)
	_timer -= delta
	if _timer > 0.0:
		return
	var k := 1.0 + 0.12 * zone
	if not powered:
		k *= 1.4
	_timer = randf_range(interval.x, interval.y) / k
	if _hold > 0.0 or in_shop:
		return
	_spawn_random()


func _spawn_random() -> void:
	var table: Dictionary = (ONESHOTS[zone] as Dictionary).duplicate()
	if not powered:
		for k in DARK_EXTRA:
			table[k] = int(table.get(k, 0)) + int(DARK_EXTRA[k])
	for r in _recent:
		table.erase(r)
	var total := 0
	for k in table:
		total += int(table[k])
	if total <= 0:
		return
	var roll := randi() % total
	var pick := ""
	for k in table:
		roll -= int(table[k])
		if roll < 0:
			pick = k
			break
	_recent.append(pick)
	if _recent.size() > 2:
		_recent.pop_front()
	var ev := "oneshots/" + pick
	if not Sfx.has(ev):
		return
	# Далёкие звуки — вокруг игрока, но не ближе 8 м; гудение лампы — над головой.
	var pos: Vector3
	if pick == "light_buzz":
		pos = player.global_position + Vector3(randf_range(-3, 3), 2.7, randf_range(-3, 3))
	else:
		var dir := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
		pos = player.global_position + dir * randf_range(8.0, 18.0) + Vector3(0, randf_range(0.5, 2.8), 0)
	Sfx.play_at(ev, pos, get_parent())


func _exit_tree() -> void:
	# Вышли из игры (меню, смерть, перезапуск) — фон и глушение не должны остаться.
	for k in ["amb_bed", "amb_old", "amb_dark", "amb_shop", "amb_hide", "nvg"]:
		Sfx.stop_loop_2d(k, 0.8)
	Sfx.set_muffled(false, 0.2)
