class_name AdminRegistry
extends RefCounted
## Реестр команд админ-панели. Команды регистрируют себя сами
## (ui_kit/admin/cmd_*.gd), панель (admin_panel.gd) только показывает их.
##
## Команда — словарь:
##   id: String            — уникальный id, напр. "player.god"
##   tab: String           — вкладка: "player", "world", "items", "monsters", "puzzles", "run"
##   name: String          — ключ перевода подписи (ADM_...)
##   hint: String          — ключ перевода подсказки (может быть "")
##   kind: String          — "button" | "toggle" | "int" | "choice"
##   run: Callable         — button: run.call(); toggle: run.call(on: bool);
##                           int: run.call(value: int); choice: run.call(option_id: String)
##   get: Callable         — (необяз.) текущее значение для toggle/int/choice
##   options: Array        — для choice: [{"id": String, "name": String (ключ перевода или текст)}]
##   min, max, step: int   — для int (по умолчанию 0..999, шаг 1)
##   default: int          — для int: стартовое значение в поле
##   hotkey: int           — (необяз.) Key для быстрого вызова, пока панель открыта
##   danger: bool          — (необяз.) красная кнопка (перезапуск и т.п.)
##   game_only: bool       — работает только внутри забега (по умолчанию true)

signal changed

const TABS := ["player", "world", "items", "monsters", "puzzles", "run"]

static var _cmds: Array[Dictionary] = []
static var _by_id := {}
static var _providers_loaded := false
## Хук для онлайна: если задан, все команды идут через него
## (например, клиент отправляет RPC хосту). Сигнатура: func(id: String, value) -> void
static var route: Callable


static func register(cmd: Dictionary) -> void:
	var id: String = cmd.get("id", "")
	assert(id != "", "admin command without id")
	if _by_id.has(id):
		_cmds.erase(_by_id[id])
	cmd.merge({"hint": "", "kind": "button", "game_only": true, "danger": false}, false)
	_cmds.append(cmd)
	_by_id[id] = cmd


static func all() -> Array[Dictionary]:
	ensure_loaded()
	return _cmds


static func in_tab(tab: String) -> Array[Dictionary]:
	ensure_loaded()
	var out: Array[Dictionary] = []
	for c in _cmds:
		if c.get("tab", "") == tab:
			out.append(c)
	return out


static func get_cmd(id: String) -> Dictionary:
	ensure_loaded()
	return _by_id.get(id, {})


## Выполнить команду. value: null для button, bool/int/String для остальных.
## В онлайне клиент отдаёт команду хосту через route.
static func execute(id: String, value = null) -> void:
	if route.is_valid():
		route.call(id, value)
		return
	execute_local(id, value)


## Выполнить на этой машине (хост вызывает это, когда получил команду).
static func execute_local(id: String, value = null) -> void:
	var c := get_cmd(id)
	if c.is_empty():
		push_warning("admin: unknown command " + id)
		return
	var f: Callable = c["run"]
	if not f.is_valid():
		return
	if c["kind"] == "button":
		f.call()
	else:
		f.call(value)


## Подключает все файлы ui_kit/admin/cmd_*.gd: у каждого статическая register_all().
static func ensure_loaded() -> void:
	if _providers_loaded:
		return
	_providers_loaded = true
	var dir := DirAccess.open("res://ui_kit/admin")
	if dir == null:
		return
	for f in dir.get_files():
		var name := f.trim_suffix(".remap")
		if name.begins_with("cmd_") and name.ends_with(".gd"):
			var s: GDScript = load("res://ui_kit/admin/" + name)
			if s and s.has_method("register_all"):
				s.call("register_all")


## Текущая сцена забега (scripts/game.gd) или null, если мы не в игре.
static func game() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.current_scene == null:
		return null
	var s := tree.current_scene
	return s if s.has_method("kill") and s.get("player") != null else null
