class_name AdminAccess
extends RefCounted
## Кто может пользоваться админ-панелью (ui_kit/admin/admin_panel.gd).
##
## Доступ к панели («допуск») есть, если выполнено ЛЮБОЕ:
##   1) игра запущена из редактора или это отладочная сборка (OS.is_debug_build());
##   2) игру запустили с аргументом --admin (если ALLOW_CMD_ARG = true);
##   3) рядом с exe или в user:// лежит файл admin.key, в котором записан ключ,
##      чей SHA-256 есть в KEY_HASHES.
## У обычного покупателя (релизная сборка, без ключа) допуска нет: строки
## в настройках не видно, Insert ничего не делает.
##
## Дальше настройка Settings "admin_panel" (по умолчанию выкл.) решает, открывает ли
## Insert панель. Её переключатель («Админ-панель (Insert)», вкладка «Игра»)
## показывается только при допуске.
##
## Как сменить ключ: придумать новую строку, посчитать её SHA-256
##   echo -n "НОВЫЙ-КЛЮЧ" | sha256sum      (или AdminAccess.hash_key("НОВЫЙ-КЛЮЧ"))
## и вписать хэш в KEY_HASHES (старый удалить). Сам ключ в код не кладём.
##
## Подключение (одна строка, например в конце Game._ready() в scripts/autoload/game.gd):
##   AdminAccess.install(get_tree())
## Это добавит в корень дерева постоянный узел AdminPanel, который слушает Insert
## во всех сценах (меню, игра).

## SHA-256 (hex, строчные) допустимых ключей из admin.key.
const KEY_HASHES: PackedStringArray = [
	"6930bde23a36e01610f85423d9f9d2aff30f4e359923a694163275221133967c",
]
## Имя файла-ключа.
const KEY_FILE := "admin.key"
## Разрешать ли аргумент запуска --admin. Для публичного релиза лучше false:
## аргумент знает любой, кто прочитал этот файл, а ключ — нет.
const ALLOW_CMD_ARG := false   # выключено: репозиторий публичный, аргумент знает любой
## Настройка, которая включает открытие по Insert.
const SETTING := "admin_panel"

static var _checked := false
static var _granted := false
static var _reason := ""


## Допуск: игра пройдена хотя бы раз (финальный босс побеждён, выход найден)
## или это отладочная сборка / запуск из редактора (для разработчика).
static func granted() -> bool:
	if OS.is_debug_build():
		_reason = "debug"
		return true
	if bool(Game.get("admin_unlocked")):
		_reason = "unlocked"
		return true
	_reason = ""
	return false


## Почему дан допуск: "debug", "arg", "key" или "" (нет допуска).
static func reason() -> String:
	granted()
	return _reason


## Допуск есть и панель включена в настройках.
static func enabled() -> bool:
	if not granted():
		return false
	if OS.is_debug_build():
		return true  # разработчику — без переключателя
	return bool(Settings.get_value(SETTING))


## Можно ли открыть панель прямо сейчас: допуск, включено в настройках и,
## если идёт сетевая игра, мы — хост (клиентам панель не открывается).
static func can_use() -> bool:
	if not enabled():
		return false
	return is_host()


## true, если сетевой игры нет или мы её хост (в онлайне — лидер комнаты).
static func is_host() -> bool:
	if Net.active:
		return Net.is_leader()
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return true
	var mp := tree.get_multiplayer()
	if mp != null and mp.has_multiplayer_peer() and not mp.is_server():
		return false
	return true


## SHA-256 строки ключа (как его ищет проверка): пробелы и переводы строк по краям отрезаются.
static func hash_key(text: String) -> String:
	return text.strip_edges().sha256_text()


## Ставит админ-панель в корень дерева (один раз). Узел живёт во всех сценах.
## Без допуска ничего не делает, так что вызывать можно всегда.
static func install(tree: SceneTree) -> void:
	# Узел ставим всегда: допуск может появиться посреди сессии (после титров).
	# Открывается панель только когда can_use() — пройдено и включено.
	if tree == null:
		return
	if tree.root.get_node_or_null("AdminPanel") != null:
		return
	var p: Node = load("res://ui_kit/admin/admin_panel.gd").new()
	p.name = "AdminPanel"
	tree.root.add_child.call_deferred(p)
	AdminRegistry.route = _send


# ------------------------------------------------------------------ онлайн
## Команды раздаёт только лидер комнаты с открытой панелью. Остальные игроки
## выполняют то, что пришло от лидера (NetSession, сообщение «adm»).

static var _touched := false    ## лидер что-то включил у нас

static func _send(id: String, v) -> void:
	if not Net.active:
		AdminRegistry.execute_local(id, v)
		return
	if not Net.is_leader() or not can_use():
		AdminPanel.log_line(TranslationServer.translate("ADM_LOG_HOST_ONLY"), "err")
		return
	match id:
		"world.skip_door":
			# У босса — победа (она общая), иначе все вместе в следующую комнату.
			var g := AdminRegistry.game()
			if g and g.get("_boss") != null:
				AdminRegistry.execute_local(id)
				return
			id = "run.finish" if Game.room >= Game.TOTAL_DOORS - 1 else "world.goto_door"
			v = Game.room + 1 if id == "world.goto_door" else null
		"world.next_zone":
			id = "world.goto_door"
			v = mini((Game.zone_of(Game.room) + 1) * Game.DOORS_PER_ZONE, Game.TOTAL_DOORS - 1)
		"world.zone":
			id = "world.goto_door"
			v = clampi(int(v) - 1, 0, Game.ZONES.size() - 1) * Game.DOORS_PER_ZONE
	var msg := {"c": id, "v": v}
	var to := AdminRegistry.target
	match AdminRegistry.scope_of(id):
		"room":
			Net.send("adm", msg)
			AdminRegistry.execute_local(id, v)
			return
		"leader":
			AdminRegistry.execute_local(id, v)
			return
	if to == AdminRegistry.TO_ME or to == Net.my_id:
		AdminRegistry.execute_local(id, v)
	elif to == AdminRegistry.TO_ALL:
		if id == "monsters.spawn":
			# Один общий монстр, а не по своему у каждого.
			AdminRegistry.sharing = true
			AdminRegistry.execute_local(id, v)
			AdminRegistry.sharing = false
			return
		for pid in Net.peers:
			if pid != Net.my_id:
				AdminRegistry.remember(pid, id, v)
		Net.send("adm", msg)
		AdminRegistry.execute_local(id, v)
	elif Net.peers.has(to):
		AdminRegistry.remember(to, id, v)
		Net.send_to(to, "adm", msg)


## Игрок получил команду от лидера. Значение проверяем: оно пришло по сети.
static func run_remote(id: String, v, from: int) -> void:
	var c := AdminRegistry.get_cmd(id)
	if c.is_empty() or AdminRegistry.scope_of(id) == "leader":
		return
	var g := AdminRegistry.game()
	if g == null:
		return
	UIStyle.ensure_strings()
	var text: String = TranslationServer.translate("ADM_KILL_PLAYER" if id == "player.kill_self" else str(c.get("name", id)))
	match str(c["kind"]):
		"toggle":
			v = v == true
			text += " · " + TranslationServer.translate("ON" if v else "OFF")
		"int":
			if not (v is int):
				return
			v = clampi(v, int(c.get("min", 0)), int(c.get("max", 999)))
			text += " · %d" % v
		"choice":
			var found := false
			for o in c.get("options", []):
				if str(o["id"]) == str(v):
					found = true
					text += " · " + TranslationServer.translate(str(o.get("name", v)))
			if not found:
				return
			v = str(v)
		_:
			v = null
	_touched = true
	g.hud.toast(TranslationServer.translate("ADM_REMOTE_FMT") % [Net.nick_of(from), text])
	AdminRegistry.execute_local(id, v)


## Забег по сети закончился: то, что включил нам лидер, в одиночную игру не берём.
static func online_over() -> void:
	AdminRegistry.target = AdminRegistry.TO_ME
	AdminRegistry.remote.clear()
	if not _touched:
		return
	_touched = false
	AdminState.reset()
	AdminCmdPlayer.set_noclip(false)
	AdminCmdPlayer.set_time_scale(1.0)
	Engine.time_scale = 1.0
	AdminMonstersAgent.frozen = false
	AdminMonstersAgent.mark_items = false


## Сбросить кеш (для тестов: положили ключ и проверяем снова).
static func recheck() -> void:
	_checked = false


static func _check() -> bool:
	_reason = ""
	if OS.is_debug_build():
		_reason = "debug"
		return true
	if ALLOW_CMD_ARG:
		var args := OS.get_cmdline_user_args()
		args.append_array(OS.get_cmdline_args())
		if args.has("--admin"):
			_reason = "arg"
			return true
	var paths := [OS.get_executable_path().get_base_dir().path_join(KEY_FILE), "user://" + KEY_FILE]
	for p in paths:
		if _key_ok(p):
			_reason = "key"
			return true
	return false


static func _key_ok(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var text := f.get_as_text()
	f.close()
	# В файле может быть несколько строк: годится любая.
	for line in text.split("\n"):
		var k := line.strip_edges()
		if k != "" and KEY_HASHES.has(k.sha256_text()):
			return true
	return false


static func _settings() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("Settings")
