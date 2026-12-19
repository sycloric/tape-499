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
	# Онлайн: команды идут через точку входа Net.admin() к лидеру комнаты.
	# Выполняем только свои же команды: чужое сообщение «admin» от другого
	# игрока ничего не делает (панель открывается только у лидера с ключом).
	AdminRegistry.route = func(id: String, v) -> void:
		if Net.active:
			Net.admin(id, {"v": v})
		else:
			AdminRegistry.execute_local(id, v)
	if not Net.admin_command.is_connected(_on_net_admin):
		Net.admin_command.connect(_on_net_admin)


static func _on_net_admin(cmd: String, args: Dictionary, from_id: int) -> void:
	if not Net.active:
		AdminRegistry.execute_local(cmd, args.get("v"))
	elif from_id == Net.my_id and Net.is_leader() and can_use():
		AdminRegistry.execute_local(cmd, args.get("v"))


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
