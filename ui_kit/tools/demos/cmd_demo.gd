extends RefCounted
## ТОЛЬКО ДЛЯ СТЕНДА: набор фальшивых команд админ-панели всех видов
## (в игру не идёт; настоящие команды — ui_kit/admin/cmd_*.gd).

static var god := false
static var noclip := false
static var stamina := false
static var battery := false
static var fog := true
static var lights := true
static var solutions := false
static var no_monsters := false
static var speed := 100
static var door := 0
static var coins := 135
static var hp := 100
static var monster := "draft"


## Подпись на языке стенда (в демо-командах нет ключей перевода).
static func _n(en: String, ru: String) -> String:
	return ru if TranslationServer.get_locale().begins_with("ru") else en


static func register_all() -> void:
	var R := AdminRegistry
	var noop := func(_v = null): pass
	# --- игрок
	R.register({"id": "player.god", "tab": "player", "name": _n("God mode", "Бессмертие"), "hint": _n("Ignore all damage and monster kills", "Урон и монстры не убивают"),
		"kind": "toggle", "game_only": false, "run": func(on: bool): god = on, "get": func(): return god, "hotkey": KEY_G})
	R.register({"id": "player.noclip", "tab": "player", "name": _n("Noclip", "Полёт сквозь стены"), "hint": _n("Fly through walls (Space/Ctrl up/down)", "Пробел/Ctrl — вверх/вниз"),
		"kind": "toggle", "game_only": false, "run": func(on: bool): noclip = on, "get": func(): return noclip})
	R.register({"id": "player.stamina", "tab": "player", "name": _n("Infinite stamina", "Бесконечная выносливость"), "hint": "",
		"kind": "toggle", "game_only": false, "run": func(on: bool): stamina = on, "get": func(): return stamina})
	R.register({"id": "player.speed", "tab": "player", "name": _n("Walk speed %", "Скорость ходьбы, %"), "hint": _n("100 = normal, Shift ±10", "100 — обычная, Shift ±10"),
		"kind": "int", "min": 25, "max": 500, "step": 5, "default": 100, "game_only": false,
		"run": func(v: int): speed = v, "get": func(): return speed})
	R.register({"id": "player.heal", "tab": "player", "name": _n("Heal to full", "Вылечить полностью"), "hint": _n("Health back to 100", "Здоровье снова 100"),
		"kind": "button", "game_only": false, "run": func(): hp = 100})
	R.register({"id": "player.set_hp", "tab": "player", "name": _n("Set health", "Задать здоровье"), "hint": _n("0 kills the player", "0 — смерть игрока"),
		"kind": "int", "min": 0, "max": 100, "default": 50, "game_only": false, "run": func(v: int): hp = v, "get": func(): return hp})
	R.register({"id": "player.tp_door", "tab": "player", "name": _n("Teleport to door", "Телепорт к двери"), "hint": _n("Rebuilds rooms around door N", "Перестроит комнаты у двери N"),
		"kind": "int", "min": 0, "max": 499, "default": 120, "run": func(v: int): door = v})
	R.register({"id": "player.kill", "tab": "player", "name": _n("Kill player", "Убить игрока"), "hint": _n("Test the death screen", "Проверить экран смерти"),
		"kind": "button", "danger": true, "game_only": false, "run": func(): hp = 0})
	R.register({"id": "player.respawn", "tab": "player", "name": _n("Respawn at checkpoint", "Возродиться на точке сохранения"), "hint": "",
		"kind": "button", "run": noop})
	# --- мир
	R.register({"id": "world.lights", "tab": "world", "name": _n("Lights on", "Свет включён"), "hint": _n("All lamps in loaded rooms", "Все лампы в загруженных комнатах"),
		"kind": "toggle", "game_only": false, "run": func(on: bool): lights = on, "get": func(): return lights})
	R.register({"id": "world.fog", "tab": "world", "name": _n("Fog", "Туман"), "hint": "",
		"kind": "toggle", "game_only": false, "run": func(on: bool): fog = on, "get": func(): return fog})
	R.register({"id": "world.open_doors", "tab": "world", "name": _n("Open all doors", "Открыть все двери"), "hint": _n("In loaded rooms", "В загруженных комнатах"),
		"kind": "button", "game_only": false, "run": noop})
	R.register({"id": "world.time_scale", "tab": "world", "name": _n("Time scale %", "Скорость времени, %"), "hint": "Engine.time_scale",
		"kind": "int", "min": 10, "max": 400, "step": 10, "default": 100, "game_only": false, "run": noop})
	# --- вещи
	R.register({"id": "items.give_coins", "tab": "items", "name": _n("Give coins", "Дать монеты"), "hint": _n("Adds to the wallet", "Добавит в кошелёк"),
		"kind": "int", "min": 1, "max": 9999, "default": 500, "game_only": false, "run": func(v: int): coins += v})
	R.register({"id": "items.give", "tab": "items", "name": _n("Give item", "Дать предмет"), "hint": _n("Into the first free slot", "В первую свободную ячейку"),
		"kind": "choice", "game_only": false, "run": noop, "options": [
			{"id": "lockpick", "name": "ITEM_LOCKPICK"}, {"id": "battery", "name": "ITEM_BATTERY"},
			{"id": "vitamins", "name": "ITEM_VITAMINS"}, {"id": "nvg", "name": "ITEM_NVG"}, {"id": "key", "name": "ITEM_KEY"}]})
	R.register({"id": "items.battery", "tab": "items", "name": _n("Infinite battery", "Вечная батарейка"), "hint": _n("Flashlight and NVG never drain", "Фонарик и ПНВ не садятся"),
		"kind": "toggle", "game_only": false, "run": func(on: bool): battery = on, "get": func(): return battery})
	R.register({"id": "items.clear_bag", "tab": "items", "name": _n("Empty the bag", "Очистить сумку"), "hint": "",
		"kind": "button", "danger": true, "game_only": false, "run": noop})
	# --- монстры
	R.register({"id": "monsters.spawn", "tab": "monsters", "name": _n("Spawn monster", "Вызвать монстра"), "hint": _n("Right now, next to you", "Прямо сейчас, рядом"),
		"kind": "choice", "game_only": false, "run": func(id: String): monster = id, "get": func(): return monster, "options": [
			{"id": "draft", "name": "Draft"}, {"id": "echo", "name": "Echo"}, {"id": "rage", "name": "Rage"},
			{"id": "mannequin", "name": "Mannequin"}, {"id": "puppeteer", "name": "Puppeteer"}]})
	R.register({"id": "monsters.none", "tab": "monsters", "name": _n("No monsters", "Без монстров"), "hint": _n("New monsters don't appear", "Новые монстры не появляются"),
		"kind": "toggle", "game_only": false, "run": func(on: bool): no_monsters = on, "get": func(): return no_monsters})
	R.register({"id": "monsters.kill_all", "tab": "monsters", "name": _n("Remove all monsters", "Убрать всех монстров"), "hint": "",
		"kind": "button", "run": noop})
	R.register({"id": "monsters.freeze", "tab": "monsters", "name": _n("Freeze monsters", "Заморозить монстров"), "hint": _n("They stop where they are", "Стоят на месте"),
		"kind": "toggle", "run": noop, "get": func(): return false})
	# --- головоломки
	R.register({"id": "puzzles.solve", "tab": "puzzles", "name": _n("Solve puzzle in this room", "Решить головоломку в комнате"), "hint": _n("Fuses, levers, codes", "Пробки, рычаги, коды"),
		"kind": "button", "game_only": false, "run": noop})
	R.register({"id": "puzzles.show", "tab": "puzzles", "name": _n("Show solutions", "Показывать решения"), "hint": _n("Overlay with the answer", "Ответ поверх экрана"),
		"kind": "toggle", "game_only": false, "run": func(on: bool): solutions = on, "get": func(): return solutions})
	# --- забег
	R.register({"id": "run.restart", "tab": "run", "name": _n("Restart run here", "Начать забег заново"), "hint": _n("New seed, door 0, no lobby", "Новое зерно, дверь 0, без лобби"),
		"kind": "button", "danger": true, "game_only": false, "run": noop})
	R.register({"id": "run.restart_room", "tab": "run", "name": _n("Restart this room", "Перезапустить комнату"), "hint": "",
		"kind": "button", "run": noop})
	R.register({"id": "run.boss", "tab": "run", "name": _n("Start boss fight", "Начать бой с боссом"), "hint": "",
		"kind": "choice", "game_only": false, "run": noop, "options": [{"id": "concierge", "name": "Concierge"}, {"id": "rift", "name": "Rift"}]})
	R.register({"id": "run.to_menu", "tab": "run", "name": _n("Quit to main menu", "Выйти в главное меню"), "hint": "",
		"kind": "button", "danger": true, "game_only": false, "run": noop})
