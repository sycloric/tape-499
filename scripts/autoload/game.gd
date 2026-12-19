extends Node
## Общее состояние забега: на какой двери игрок, деньги, здоровье, вещи,
## точки сохранения и переходы между сценами с затемнением.
## Всего 500 дверей (0–499), каждые 100 дверей — новая зона.

signal inventory_changed
signal money_changed(amount: int)
signal health_changed(value: float)
signal flashlight_changed

const SAVE_PATH := "user://save.cfg"
const INTRO := "res://scenes/intro/studio_intro.tscn"
const MENU := "res://scenes/menu/main_menu.tscn"
const GAME := "res://scenes/game/game.tscn"

const TOTAL_DOORS := 500        ## Двери 0–499, за последней — выход.
const DOORS_PER_ZONE := 100
const SHOP_EVERY := 25          ## Магазин в комнатах 25, 50, 75…
const CHECKPOINT_EVERY := 100   ## Сохранение только в начале локации: 0, 100, 200…
const BAG_SIZE := 5             ## Ячейки 2–6 хотбара (1-я — всегда фонарик).
const MAX_HEALTH := 100.0

## Описание предметов. kind: uses — расходуется по одному (отмычка),
## stack — лежат стопкой, charge — заряд в процентах.
const ITEMS := {
	"lockpick": {"name": "ITEM_LOCKPICK", "desc": "ITEM_LOCKPICK_DESC", "model": "lockpick", "kind": "uses", "max": 3, "price": 40},
	"battery": {"name": "ITEM_BATTERY", "desc": "ITEM_BATTERY_DESC", "model": "battery", "kind": "stack", "max": 4, "price": 25},
	"vitamins": {"name": "ITEM_VITAMINS", "desc": "ITEM_VITAMINS_DESC", "model": "vitamins", "kind": "stack", "max": 3, "price": 35},
	"nvg": {"name": "ITEM_NVG", "desc": "ITEM_NVG_DESC", "model": "nvg", "kind": "charge", "max": 100, "price": 80},
	"flashlight_pro": {"name": "ITEM_FLASHLIGHT_PRO", "desc": "ITEM_FLASHLIGHT_PRO_DESC", "model": "flashlight_pro", "kind": "upgrade", "max": 1, "price": 90},
	"key": {"name": "ITEM_KEY", "desc": "ITEM_KEY_DESC", "model": "key", "kind": "stack", "max": 1, "price": 0},
}
const SHOP_POOL := ["lockpick", "battery", "vitamins", "nvg", "flashlight_pro"]

## Зоны по 100 дверей: название и частота монстров (через сколько дверей).
const ZONES := [
	{"name": "ZONE_0", "monster_every": Vector2i(6, 8)},
	{"name": "ZONE_1", "monster_every": Vector2i(5, 7)},
	{"name": "ZONE_2", "monster_every": Vector2i(5, 6)},
	{"name": "ZONE_3", "monster_every": Vector2i(4, 6)},
	{"name": "ZONE_4", "monster_every": Vector2i(3, 5)},
]

# ---- забег
var room := 0                 ## Комната, в которой игрок (её выход — дверь с этим номером).
var money := 0
var health := MAX_HEALTH
var bag: Array = []           ## BAG_SIZE ячеек: null или {"id": String, "value": float}
var flashlight_charge := 100.0
var flashlight_pro := false
var deaths := 0
var bosses_beaten: Array = []   ## Боссы, которых прошли в этом забеге ("concierge", "rift").
var cutscenes_seen: Array = []  ## Катсцены, уже показанные в этом забеге.
var total_time := 0.0
var run_active := false
var run_finished := false

# ---- сохранение (точка, с которой продолжаем после смерти)
var checkpoint := {}
var best_room := 0
var admin_unlocked := false
var just_unlocked_admin := false  ## разблокировали в этом прохождении: титры скажут об этом   ## игра пройдена хотя бы раз: в настройках можно включить админ-панель

var skip_intro_once := false
## «Уровень» для старого кода = зона + 1.
var level: int:
	get: return zone_of(room) + 1

var _fade_layer: CanvasLayer
var _fade: ColorRect
var _busy := false
var _quitting := false
## Зерно забега: в каждой новой игре комнаты, мебель и головоломки свои.
## После смерти зерно то же, поэтому комната с чекпоинта не меняется.
var run_seed := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Закрытие окна проходит через safe_quit(): так игра не зависает на выходе.
	get_tree().set_auto_accept_quit(false)
	_fade_layer = CanvasLayer.new()
	_fade_layer.layer = 128
	add_child(_fade_layer)
	_fade = ColorRect.new()
	_fade.color = Color.BLACK
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.modulate.a = 0.0
	_fade_layer.add_child(_fade)
	_clear_bag()
	load_progress()
	# Админ-панель (Insert): без доступа ничего не делает, у покупателей её нет.
	AdminAccess.install(get_tree())

	# Отладочные скриншоты (папка tools в сборку не входит).
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--capture") and ResourceLoader.exists("res://tools/capture_driver.gd"):
			var d: Node = load("res://tools/capture_driver.gd").new()
			add_child.call_deferred(d)
			break


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_fullscreen"):
		Settings.set_value("fullscreen", not bool(Settings.get_value("fullscreen")))
	elif event.is_action_pressed("toggle_fps"):
		Settings.set_value("show_fps", not bool(Settings.get_value("show_fps")))


# ------------------------------------------------------------ зоны и комнаты

static func zone_of(r: int) -> int:
	return clampi(r / DOORS_PER_ZONE, 0, ZONES.size() - 1)


static func is_shop_room(r: int) -> bool:
	return r > 0 and r % SHOP_EVERY == 0 and r < TOTAL_DOORS - 1


static func is_checkpoint_room(r: int) -> bool:
	return r % CHECKPOINT_EVERY == 0


# ------------------------------------------------------------ вещи

func _clear_bag() -> void:
	bag.clear()
	for i in BAG_SIZE:
		bag.append(null)


static func item_def(id: String) -> Dictionary:
	return ITEMS.get(id, {})


## Кладёт предмет в сумку. Возвращает false, если места нет.
func add_item(id: String, value := -1.0) -> bool:
	var def := item_def(id)
	if def.is_empty():
		return false
	if id == "flashlight_pro":
		flashlight_pro = true
		flashlight_charge = 100.0
		flashlight_changed.emit()
		inventory_changed.emit()
		return true
	var kind: String = def["kind"]
	if value < 0.0:
		value = 1.0 if kind == "stack" else float(def["max"])
	if kind == "stack":
		for s in bag:
			if s != null and s["id"] == id and s["value"] < def["max"]:
				s["value"] += value
				inventory_changed.emit()
				return true
	for i in bag.size():
		if bag[i] == null:
			bag[i] = {"id": id, "value": value}
			inventory_changed.emit()
			return true
	return false


func has_room_for(id: String) -> bool:
	if id == "flashlight_pro":
		return not flashlight_pro
	var def := item_def(id)
	if def.get("kind", "") == "stack":
		for s in bag:
			if s != null and s["id"] == id and s["value"] < def["max"]:
				return true
	return bag.has(null)


func find_item(id: String) -> int:
	for i in bag.size():
		if bag[i] != null and bag[i]["id"] == id:
			return i
	return -1


func has_item(id: String) -> bool:
	return find_item(id) >= 0


## Тратит одну единицу предмета (одну попытку отмычки, одну батарейку…).
func spend(id: String, amount := 1.0) -> void:
	var i := find_item(id)
	if i < 0:
		return
	bag[i]["value"] -= amount
	if bag[i]["value"] <= 0.001:
		bag[i] = null
	inventory_changed.emit()


func set_item_value(slot: int, value: float) -> void:
	if slot < 0 or slot >= bag.size() or bag[slot] == null:
		return
	bag[slot]["value"] = value
	inventory_changed.emit()


func add_money(amount: int) -> void:
	money = maxi(money + amount, 0)
	money_changed.emit(money)


func set_health(v: float) -> void:
	if AdminState.god and v < health:  # админ-панель: бессмертие — урона нет
		return
	health = clampf(v, 0.0, MAX_HEALTH)
	health_changed.emit(health)


func set_flashlight_charge(v: float) -> void:
	var before := int(flashlight_charge)
	flashlight_charge = clampf(v, 0.0, 100.0)
	if int(flashlight_charge) != before:
		flashlight_changed.emit()


# ------------------------------------------------------------ забег

func has_save() -> bool:
	return not checkpoint.is_empty() and not run_finished


func new_game() -> void:
	_reset_run()
	randomize()
	run_seed = randi()
	checkpoint = _snapshot()
	save_progress()
	change_scene(GAME)


func continue_game() -> void:
	if checkpoint.is_empty():
		new_game()
		return
	_restore(checkpoint)
	change_scene(GAME)


func _reset_run() -> void:
	room = 0
	money = 0
	health = MAX_HEALTH
	flashlight_charge = 100.0
	flashlight_pro = false
	deaths = 0
	total_time = 0.0
	run_active = true
	run_finished = false
	bosses_beaten = []
	# Катсцены, которые уже видел, не повторяем и в новом забеге.
	_clear_bag()


func _snapshot() -> Dictionary:
	return {
		"room": room, "money": money, "bag": bag.duplicate(true),
		"flashlight_charge": flashlight_charge, "flashlight_pro": flashlight_pro,
		"run_seed": run_seed,
	}


func _restore(cp: Dictionary) -> void:
	room = int(cp.get("room", 0))
	money = int(cp.get("money", 0))
	_clear_bag()
	var saved: Array = cp.get("bag", [])
	for i in mini(saved.size(), BAG_SIZE):
		bag[i] = saved[i].duplicate() if saved[i] is Dictionary else null
	flashlight_charge = float(cp.get("flashlight_charge", 100.0))
	flashlight_pro = bool(cp.get("flashlight_pro", false))
	run_seed = int(cp.get("run_seed", 0))
	health = MAX_HEALTH
	run_active = true
	run_finished = false


## Игрок вошёл в комнату r. Возвращает true, если тут сохранились.
func enter_room(r: int) -> bool:
	room = r
	best_room = maxi(best_room, r)
	if is_checkpoint_room(r) and int(checkpoint.get("room", -1)) != r:
		checkpoint = _snapshot()
		save_progress()
		return true
	return false


## Смерть: забег стирается целиком. Продолжить нельзя, только начать заново
## с двери 000 (новые случайные комнаты). Выход в меню без смерти сохраняет
## начало текущей локации.
func on_death() -> void:
	deaths += 1
	run_active = false
	checkpoint = {}
	save_progress()


func respawn() -> void:
	_reset_run()
	randomize()
	run_seed = randi()
	checkpoint = _snapshot()
	save_progress()
	change_scene(GAME, 0.4, 0.8)


func finish_run() -> void:
	run_finished = true
	just_unlocked_admin = not admin_unlocked
	admin_unlocked = true
	run_active = false
	checkpoint = {}
	save_progress()


func save_progress() -> void:
	if Net.active:
		Net.on_save()  # совместный забег: одиночное сохранение не трогаем
		return
	var cfg := ConfigFile.new()
	cfg.set_value("progress", "best_room", best_room)
	cfg.set_value("progress", "total_time", total_time)
	cfg.set_value("progress", "deaths", deaths)
	cfg.set_value("progress", "run_finished", run_finished)
	cfg.set_value("progress", "admin_unlocked", admin_unlocked)
	cfg.set_value("progress", "checkpoint", JSON.stringify(checkpoint))
	cfg.set_value("progress", "cutscenes_seen", cutscenes_seen)
	cfg.save(SAVE_PATH)


func load_progress() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	best_room = int(cfg.get_value("progress", "best_room", 0))
	total_time = float(cfg.get_value("progress", "total_time", 0.0))
	deaths = int(cfg.get_value("progress", "deaths", 0))
	run_finished = bool(cfg.get_value("progress", "run_finished", false))
	admin_unlocked = bool(cfg.get_value("progress", "admin_unlocked", false))
	bosses_beaten = Array(cfg.get_value("progress", "bosses_beaten", []))
	cutscenes_seen = Array(cfg.get_value("progress", "cutscenes_seen", []))
	var raw = cfg.get_value("progress", "checkpoint", "")
	var parsed = JSON.parse_string(raw) if raw is String and raw != "" else null
	checkpoint = parsed if parsed is Dictionary else {}
	if not checkpoint.is_empty():
		# JSON хранит числа как float: приводим ячейки сумки к нужному виду.
		var b: Array = checkpoint.get("bag", [])
		for i in b.size():
			if b[i] is Dictionary:
				b[i] = {"id": str(b[i].get("id", "")), "value": float(b[i].get("value", 0.0))}
			else:
				b[i] = null
		_restore(checkpoint)


# ------------------------------------------------------------ сцены

## Плавно затемняет экран, меняет сцену и проявляет новую.
func change_scene(path: String, fade_out := 0.6, fade_in := 0.8) -> void:
	if _busy:
		return
	_busy = true
	_fade.mouse_filter = Control.MOUSE_FILTER_STOP
	var tw := create_tween()
	tw.tween_property(_fade, "modulate:a", 1.0, fade_out)
	await tw.finished
	get_tree().paused = false
	Audio.muffle(false)
	if path == GAME:
		# Экран «перемотки плёнки», пока сцена игры грузится в фоне (ui_kit/screens/tape_transition.gd).
		var tt := TapeTransition.show_over(get_tree(), "UI_LOADING")
		# Сцена грузится в основном потоке: фоновая загрузка оставляла поток,
		# из-за которого игра зависала при выходе. Экран перемотки уже на экране.
		tt.set_progress(0.3)
		await get_tree().process_frame
		await get_tree().process_frame
		var packed := load(path) as PackedScene
		tt.set_progress(0.9)
		if packed:
			get_tree().change_scene_to_packed(packed)
		else:
			get_tree().change_scene_to_file(path)
		await get_tree().process_frame
		await get_tree().process_frame
		await tt.finish()
	else:
		get_tree().change_scene_to_file(path)
		await get_tree().process_frame
		await get_tree().process_frame
	var tw2 := create_tween()
	tw2.tween_property(_fade, "modulate:a", 0.0, fade_in)
	await tw2.finished
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_busy = false


## Быстрая вспышка темноты (например, при «перемотке»).
func flash_black(hold := 0.15, out_time := 0.5) -> void:
	_fade.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(hold)
	tw.tween_property(_fade, "modulate:a", 0.0, out_time)


func quit() -> void:
	save_progress()
	var tw := create_tween()
	tw.tween_property(_fade, "modulate:a", 1.0, 0.4)
	await tw.finished
	safe_quit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if get_tree().current_scene and get_tree().current_scene.scene_file_path == GAME:
			save_progress()
		safe_quit()


## Сначала убирает маленькие 3D-окна (превью предметов в хотбаре), потом выходит.
## Если закрыть игру вместе с ними, драйвер видеокарты может зависнуть на выходе.
func safe_quit() -> void:
	if _quitting:
		return
	_quitting = true
	# Все маленькие 3D-окна и саму сцену убираем заранее, кадром раньше выхода.
	for vp in get_tree().root.find_children("*", "SubViewport", true, false):
		if vp.get_parent() != get_tree().root:
			vp.get_parent().queue_free()
	if get_tree().current_scene:
		get_tree().current_scene.queue_free()
	# Видеокарте нужно немного времени, чтобы отпустить эти окна.
	await get_tree().create_timer(0.6, true, false, true).timeout
	get_tree().quit()
