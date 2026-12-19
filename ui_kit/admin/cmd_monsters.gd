extends RefCounted
## Админ-панель: команды вкладок «Монстры» (monsters.*) и «Головоломки» (puzzles.*).
## Монстры и боссы вызываются собственными функциями игры (scripts/game.gd),
## поэтому предупреждения, звуки и смерть работают как в обычной игре.
## Флаги, которые читает игра, — в AdminState и AdminMonstersAgent;
## маленькие правки игрового кода — в ui_kit/admin/hooks_monsters.patch.

## Монстры, которых можно вызвать, и функция игры, которая их создаёт.
const SPAWNERS := {
	"draft": "_warn_draft",
	"echo": "_warn_echo",
	"rage": "_spawn_rage",
	"mannequin": "_spawn_mannequin",
	"puppeteer": "_spawn_puppeteer",
	"tenant": "",        # в шкафу комнаты (как _maybe_tenant, но без случайности)
	"changeling": "",    # из ложной двери (или из двери за спиной)
}
## Поле игры, где хранится монстр этого вида (чтобы проверить, что он появился).
const FIELDS := {"draft": "_monster", "echo": "_monster", "rage": "_rage", "mannequin": "_mannequin", "puppeteer": "_puppeteer"}
const BOSSES := ["concierge", "rift"]


static func register_all() -> void:
	var spawn_opts := []
	for id in SPAWNERS:
		spawn_opts.append({"id": id, "name": "MONSTER_" + String(id).to_upper()})
	AdminRegistry.register({
		"id": "monsters.spawn", "tab": "monsters", "kind": "choice",
		"name": "ADM_MON_SPAWN", "hint": "ADM_MON_SPAWN_HINT",
		"options": spawn_opts, "run": spawn,
	})
	var boss_opts := []
	for b in BOSSES:
		boss_opts.append({"id": b, "name": "MONSTER_" + b.to_upper()})
	AdminRegistry.register({
		"id": "monsters.boss", "tab": "monsters", "kind": "choice",
		"name": "ADM_MON_BOSS", "hint": "ADM_MON_BOSS_HINT",
		"options": boss_opts, "run": boss, "danger": true,
	})
	AdminRegistry.register({
		"id": "monsters.enabled", "tab": "monsters", "kind": "toggle",
		"name": "ADM_MON_ENABLED", "hint": "ADM_MON_ENABLED_HINT", "game_only": false,
		"run": func(on: bool) -> void: AdminState.no_monsters = not on,
		"get": func() -> bool: return not AdminState.no_monsters,
	})
	AdminRegistry.register({
		"id": "monsters.clear", "tab": "monsters", "kind": "button",
		"name": "ADM_MON_CLEAR", "hint": "ADM_MON_CLEAR_HINT", "run": clear,
	})
	AdminRegistry.register({
		"id": "monsters.freeze", "tab": "monsters", "kind": "toggle",
		"name": "ADM_MON_FREEZE", "hint": "ADM_MON_FREEZE_HINT", "game_only": false,
		"run": set_frozen,
		"get": func() -> bool: return AdminMonstersAgent.frozen,
	})
	var js_opts := []
	for id in MonsterAtlas.DATA:
		if MonsterAtlas.has_clip(id, "jumpscare"):
			js_opts.append({"id": id, "name": "ADM_MON_KEEPER" if id == "keeper" else "MONSTER_" + String(id).to_upper()})
	if not js_opts.is_empty():
		AdminRegistry.register({
			"id": "monsters.jumpscare", "tab": "monsters", "kind": "choice",
			"name": "ADM_MON_JUMPSCARE", "hint": "ADM_MON_JUMPSCARE_HINT",
			"options": js_opts, "run": jumpscare,
		})
	AdminRegistry.register({
		"id": "monsters.next_in", "tab": "monsters", "kind": "int",
		"name": "ADM_MON_NEXT_IN", "hint": "ADM_MON_NEXT_IN_HINT",
		"min": 1, "max": 99, "step": 1, "default": 1,
		"run": set_next_in, "get": get_next_in,
	})
	AdminRegistry.register({
		"id": "puzzles.solutions", "tab": "puzzles", "kind": "toggle",
		"name": "ADM_PZ_SOLUTIONS", "hint": "ADM_PZ_SOLUTIONS_HINT", "game_only": false,
		"run": set_solutions,
		"get": func() -> bool: return AdminState.show_solutions,
	})
	AdminRegistry.register({
		"id": "puzzles.solve", "tab": "puzzles", "kind": "button",
		"name": "ADM_PZ_SOLVE", "hint": "ADM_PZ_SOLVE_HINT", "run": solve,
	})
	AdminRegistry.register({
		"id": "puzzles.mark_items", "tab": "puzzles", "kind": "toggle",
		"name": "ADM_PZ_MARK_ITEMS", "hint": "ADM_PZ_MARK_ITEMS_HINT", "game_only": false,
		"run": set_mark_items,
		"get": func() -> bool: return AdminMonstersAgent.mark_items,
	})


# ------------------------------------------------------------ общее

static func _tr(k: String) -> String:
	return String(TranslationServer.translate(k))


static func _toast(g: Node, key: String, arg = null) -> void:
	if g == null:
		return
	var hud = g.get("hud")
	if hud and is_instance_valid(hud) and hud.has_method("toast"):
		var s := _tr(key)
		hud.toast(s % arg if arg != null else s)


## Игра в состоянии, когда можно что-то делать (не смерть, не финал, не катсцена).
static func _live_game() -> Node:
	var g := AdminRegistry.game()
	if g == null or not is_instance_valid(g):
		return null
	if g.get("_dead") or g.get("_finished") or g.get("_cutscene") != null:
		return null
	if g.get("player") == null or g.get("current") == null:
		return null
	return g


# ------------------------------------------------------------ монстры

## Вызвать монстра в комнату игрока.
static func spawn(kind) -> void:
	var g := _live_game()
	var k := str(kind)
	if g == null or not SPAWNERS.has(k):
		return
	if g.get("_boss") != null:
		_toast(g, "ADM_TOAST_BOSS_BUSY")
		return
	var name := _tr("MONSTER_" + k.to_upper())
	match k:
		"tenant":
			if _spawn_tenant(g):
				_toast(g, "ADM_TOAST_SPAWNED_FMT", name)
			else:
				_toast(g, "ADM_TOAST_NO_SPOT")
			return
		"changeling":
			if _spawn_changeling(g):
				_toast(g, "ADM_TOAST_SPAWNED_FMT", name)
			else:
				_toast(g, "ADM_TOAST_NO_SPOT")
			return
	# Одновременно в игре живёт один монстр — прежнего убираем.
	if g.call("_busy_monster"):
		clear_monsters(g, false)
	# Учёт как в spawn_monster(): вид последнего монстра и счётчик встреч.
	g.set("_monster_kind", k)
	var seen: Dictionary = g.get("_monsters_seen")
	seen[k] = int(seen.get(k, 0)) + 1
	g.call(SPAWNERS[k])
	var m = g.get(FIELDS[k])
	if m != null and is_instance_valid(m):
		if AdminRegistry.sharing:
			Net.monster_spawned(k)  # онлайн: монстр один на всех
		_toast(g, "ADM_TOAST_SPAWNED_FMT", name)
	else:
		_toast(g, "ADM_TOAST_NO_SPOT")


## Жилец в свободном шкафу текущей комнаты (тот же код, что в _maybe_tenant).
static func _spawn_tenant(g: Node) -> bool:
	var c: Chamber = g.get("current")
	var free: Array = []
	for w in c.wardrobes:
		if is_instance_valid(w) and not w.has_meta("tenant") and not w.occupied:
			free.append(w)
	if free.is_empty():
		return false
	var w: Wardrobe = free.pick_random()
	var t := TenantMonster.new()
	t.wardrobe = w
	t.player = g.get("player")
	w.add_child(t)
	if AdminRegistry.sharing:
		Net.tenant_placed(w)
	return true


## Подменыш: ложная дверь комнаты открывается (обычный путь игры), а если
## её нет — он бросается из двери за спиной.
static func _spawn_changeling(g: Node) -> bool:
	if g.get("_rewinding"):
		return false
	var c: Chamber = g.get("current")
	for d in c.exit_doors:
		if is_instance_valid(d) and d.fake and not d.is_open and not d.locked:
			d.open()
			return true
	var e: Door = c.entry_door
	if e and is_instance_valid(e):
		g.call("_on_wrong_door", c, e)
		return true
	return false


## Убрать всех монстров: летящих, Ярость, Манекена, Кукольника, Подменыша
## (и Жильцов, если tenants), погасить красный свет и предупреждения.
static func clear_monsters(g: Node, tenants := true) -> int:
	var n := 0
	for f in ["_monster", "_rage", "_mannequin", "_puppeteer"]:
		var m = g.get(f)
		if m != null and is_instance_valid(m):
			(m as Node).queue_free()
			n += 1
		g.set(f, null)
	for m in g.get_tree().get_nodes_in_group("monsters"):
		if m is Monster and (m as Monster).id == "changeling" and m.get_parent() == g and not m.is_queued_for_deletion():
			m.queue_free()
			n += 1
	if tenants:
		for t in g.get_tree().get_nodes_in_group("tenants"):
			var tm := t as TenantMonster
			if tm == null or tm.is_queued_for_deletion():
				continue
			if tm.wardrobe and is_instance_valid(tm.wardrobe):
				tm.wardrobe.remove_meta("tenant")
			tm.queue_free()
			n += 1
	g.set("_warning", false)
	g.call("_set_red", false)
	var hud = g.get("hud")
	if hud and is_instance_valid(hud):
		hud.set_rage(0.0)
	return n


static func clear() -> void:
	var g := AdminRegistry.game()
	if g == null or not is_instance_valid(g) or g.get("player") == null:
		return
	clear_monsters(g, true)
	_toast(g, "ADM_TOAST_CLEARED")


## Начать бой с боссом прямо сейчас (с его катсценой).
static func boss(kind) -> void:
	var g := _live_game()
	var k := str(kind)
	if g == null or not BOSSES.has(k):
		return
	if g.get("_boss") != null:
		_toast(g, "ADM_TOAST_BOSS_BUSY")
		return
	if g.get("_rewinding"):
		return
	g.call("start_boss", k)


static func set_frozen(on) -> void:
	AdminMonstersAgent.frozen = bool(on)
	var a := AdminMonstersAgent.ensure()
	if a and a.is_inside_tree():
		a._apply_freeze(AdminRegistry.game())


## Скример монстра без смерти: тот же слой, что на экране смерти.
static func jumpscare(id) -> void:
	var g := AdminRegistry.game()
	var k := str(id)
	if g == null or not is_instance_valid(g) or not MonsterAtlas.has_clip(k, "jumpscare"):
		return
	if g.has_meta("adm_jumpscare") and is_instance_valid(g.get_meta("adm_jumpscare")):
		return
	var js := JumpscareLayer.new()
	js.monster_id = k
	g.add_child(js)
	g.set_meta("adm_jumpscare", js)
	js.finished.connect(func():
		var tw := js.create_tween()
		tw.tween_interval(0.25)
		tw.tween_callback(js.queue_free))


static func get_next_in() -> int:
	var g := AdminRegistry.game()
	if g == null:
		return 0
	return maxi(int(g.get("_next_monster")) - int(g.get("_doors_since")), 0)


## Сколько новых дверей до следующего монстра (1 — уже за следующей).
static func set_next_in(v) -> void:
	var g := AdminRegistry.game()
	if g == null:
		return
	g.set("_next_monster", int(g.get("_doors_since")) + clampi(int(v), 1, 99))


# ------------------------------------------------------------ головоломки

static func set_solutions(on) -> void:
	AdminState.show_solutions = bool(on)
	var a := AdminMonstersAgent.ensure()
	if a:
		a.poke()


static func set_mark_items(on) -> void:
	AdminMonstersAgent.mark_items = bool(on)
	var a := AdminMonstersAgent.ensure()
	if a:
		a.poke()


## Решить загадку текущей комнаты её же путём успеха (двери открываются как обычно).
static func solve() -> void:
	var g := _live_game()
	if g == null:
		return
	if g.get("_boss") != null:
		_toast(g, "ADM_TOAST_BOSS_BUSY")
		return
	if solve_room(g):
		_toast(g, "ADM_TOAST_SOLVED")
		var a := AdminMonstersAgent.ensure()
		if a:
			a.poke()
	else:
		_toast(g, "ADM_TOAST_NOTHING")


static func solve_room(g: Node) -> bool:
	var c: Chamber = g.get("current")
	var player: Node = g.get("player")
	if c == null or player == null:
		return false
	match c.kind:
		Chamber.Kind.PUZZLE:
			var st := AdminSolutionOverlay.station_of(c)
			if st == null or st.is_solved:
				return false
			var cb := Callable(st, "_on_finished")
			var act := PuzzleOverlay.active
			if act and is_instance_valid(act):
				if act.finished.is_connected(cb):
					act.solve()     # открытая миниигра этой станции: штамп и закрытие
					return true
				act.close(false)
			st.call("_on_finished", true)
			return true
		Chamber.Kind.BREAKER, Chamber.Kind.FUSE:
			var b := c.breaker
			if c.powered or b == null or b.is_on:
				return false
			if b.needs_fuse and not b.has_fuse:
				player.set_meta("has_fuse", true)
				b.interact(player)          # вставить предохранитель
				for f in c.find_children("*", "FusePickup", true, false):
					f.queue_free()
			b.interact(player)              # поднять рубильник
			return true
		Chamber.Kind.GATE:
			if c.lever and not c.lever.used:
				c.lever.interact(player)
				return true
			return false
		Chamber.Kind.LOCKED:
			var door: Door = c.exit_doors[0] if not c.exit_doors.is_empty() else null
			if door == null or not door.padlocked:
				return false
			# Ключ из тумбочки больше не нужен — убираем, чтобы не было лишнего.
			var ks := AdminSolutionOverlay.key_stand(c)
			if not ks.is_empty():
				var ns: Nightstand = ks[0]
				ns.contents[int(ks[1])] = (ns.contents[int(ks[1])] as Array).filter(func(it): return it.get("id", "") != "key")
			Audio.play_3d("el_key_unlock", door.global_position + Vector3(0, 1, 0.2), door, 0.0)
			door.call("_drop_padlock")
			return true
		Chamber.Kind.CHOICE:
			for d in c.exit_doors:
				if is_instance_valid(d) and not d.fake and not d.is_open:
					d.open()
					return true
			return false
	return false
