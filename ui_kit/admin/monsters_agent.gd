class_name AdminMonstersAgent
extends Node
## Админ-панель: служебный узел вкладок «Монстры» и «Головоломки».
## Живёт в корне дерева (переживает смену сцены) и каждый кадр:
##  • держит монстров замороженными (monsters.freeze);
##  • показывает экранную подсказку-решение и 3D-метки к ней (puzzles.solutions);
##  • ставит метки над предметами, монетами, ящиками и сундуками (puzzles.mark_items).
## Вне забега ничего не делает и всё прячет.

static var frozen := false        ## монстры стоят и не вредят
static var mark_items := false    ## метки над предметами в комнате

const META_PM := "adm_freeze_pm"  ## сохранённый process_mode замороженного узла
const REFRESH := 0.25

static var _agent: AdminMonstersAgent

var _overlay: AdminSolutionOverlay
var _sol_marks := {}    ## ключ → маркер (решение)
var _item_marks := {}   ## ключ → маркер (предметы)
var _t := 0.0
var _frozen_nodes: Array = []
var _tags: AdminTags    ## подписи к меткам (2D, поверх VHS-слоя)


## Найти или создать агента в корне дерева.
static func ensure() -> AdminMonstersAgent:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	if _agent and is_instance_valid(_agent):
		return _agent
	_agent = AdminMonstersAgent.new()
	_agent.name = "AdminMonstersAgent"
	# Корень может быть занят добавлением сцены — добавляем отложенно.
	tree.root.add_child.call_deferred(_agent)
	return _agent


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_tags = AdminTags.new()
	_tags.agent = self
	add_child(_tags)


func _process(delta: float) -> void:
	var g := AdminRegistry.game()
	_apply_freeze(g)
	_tags.game = g
	_tags.redraw()
	_t -= delta
	if _t > 0.0:
		return
	_t = REFRESH
	_update_solutions(g)
	_update_items(g)


## Сразу пересчитать всё (после команды), не дожидаясь таймера.
func poke() -> void:
	_t = 0.0


# ------------------------------------------------------------ заморозка

func _apply_freeze(g: Node) -> void:
	if g:
		if frozen:
			g.set_meta("admin_freeze", true)
		elif g.has_meta("admin_freeze"):
			g.remove_meta("admin_freeze")
	if not frozen or g == null:
		_unfreeze_all()
		return
	var want: Array = []
	for m in get_tree().get_nodes_in_group("monsters"):
		if m is Monster and (m as Monster).id != "keeper":
			want.append(m)
	for t in get_tree().get_nodes_in_group("tenants"):
		want.append(t)
	var boss = g.get("_boss")
	if boss is Node and is_instance_valid(boss):
		want.append(boss)
	for n in want:
		var node := n as Node
		if not node.has_meta(META_PM):
			node.set_meta(META_PM, node.process_mode)
			node.process_mode = Node.PROCESS_MODE_DISABLED
			_frozen_nodes.append(weakref(node))


func _unfreeze_all() -> void:
	for w in _frozen_nodes:
		var node := (w as WeakRef).get_ref() as Node
		if node and node.has_meta(META_PM):
			node.process_mode = node.get_meta(META_PM)
			node.remove_meta(META_PM)
	_frozen_nodes.clear()


# ------------------------------------------------------------ решения

func _update_solutions(g: Node) -> void:
	var on := AdminState.show_solutions and g != null
	if not on:
		if _overlay:
			_overlay.queue_free()
			_overlay = null
		_sync_marks(_sol_marks, [], "sol")
		return
	if _overlay == null or not is_instance_valid(_overlay):
		_overlay = AdminSolutionOverlay.new()
		add_child(_overlay)
	_overlay.refresh(g)
	_sync_marks(_sol_marks, AdminSolutionOverlay.targets(g), "sol")


## Текст, который сейчас показывает подсказка (для тестов и онлайна).
func overlay_rows() -> Array:
	var g := AdminRegistry.game()
	return AdminSolutionOverlay.describe(g) if g else []


# ------------------------------------------------------------ метки предметов

func _update_items(g: Node) -> void:
	var want := []
	if mark_items and g != null and g.get("_boss") == null:
		var c: Chamber = g.get("current")
		if c and is_instance_valid(c):
			want = item_targets(c)
	_sync_marks(_item_marks, want, "item")


static func _tr(k: String) -> String:
	return String(TranslationServer.translate(k))


## Предметы, монеты, ящики с добычей и закрытые сундуки в комнате.
static func item_targets(c: Chamber) -> Array:
	var out := []
	for n in c.find_children("*", "Pickup", true, false):
		var p := n as Pickup
		if p.item_id == "money":
			out.append({"node": p, "text": _tr("ADM_MARK_COINS_FMT") % p.amount, "color": UIStyle.BONE, "y": 0.35, "small": true})
		else:
			var def := Game.item_def(p.item_id)
			out.append({"node": p, "text": _tr(def.get("name", p.item_id)), "color": UIStyle.BONE, "y": 0.35, "small": true})
	for n in c.find_children("*", "FusePickup", true, false):
		out.append({"node": n, "text": _tr("ADM_MARK_FUSE"), "color": UIStyle.BONE, "y": 0.4, "small": true})
	for ns in c.nightstands:
		if not is_instance_valid(ns):
			continue
		var dr: Array = ns.get("_drawers")
		for i in ns.contents.size():
			var items = ns.contents[i]
			if not (items is Array) or (items as Array).is_empty():
				continue
			var names := []
			for it in items:
				var id: String = it.get("id", "")
				if id == "money":
					names.append(_tr("ADM_MARK_COINS_FMT") % int(it.get("amount", 1)))
				else:
					names.append(_tr(Game.item_def(id).get("name", id)))
			var dn: Node3D = dr[i] if i < dr.size() and dr[i] != null else ns
			var label := (_tr("ADM_MARK_LOCKED") + " · " if ns.locked else "") + ", ".join(names)
			out.append({"node": ns, "text": label, "color": UIStyle.BONE, "y": 0.95 - i * 0.12, "small": true, "outline": dn, "key": "d%d" % i})
	for n in c.find_children("*", "Chest", true, false):
		var ch := n as Chest
		if ch.opened:
			continue
		var txt := _tr("ADM_MARK_CHEST")
		if ch.lock == Chest.Lock.COMBO:
			txt += " · " + ch.code
		elif ch.lock == Chest.Lock.PADLOCK:
			txt += " · " + _tr("ADM_MARK_LOCKED")
		out.append({"node": ch, "text": txt, "color": UIStyle.BONE, "y": 0.9, "small": true})
	var st := AdminSolutionOverlay.station_of(c)
	if st and not st.loot.is_empty():
		out.append({"node": st, "text": _tr("ADM_MARK_LOOT"), "color": UIStyle.BONE, "y": 0.1, "small": true})
	return out


# ------------------------------------------------------------ маркеры

func _sync_marks(store: Dictionary, want: Array, tag: String) -> void:
	var keep := {}
	for w in want:
		var node: Node3D = w.get("node")
		if node == null or not is_instance_valid(node) or not node.is_inside_tree():
			continue
		var key := "%s:%d:%s:%s" % [tag, node.get_instance_id(), w.get("key", ""), w["text"]]
		keep[key] = true
		var mk = store.get(key)
		if mk == null or not is_instance_valid(mk):
			mk = AdminMarker.make(node, w)
			store[key] = mk
	for key in store.keys():
		if not keep.has(key):
			var mk = store[key]
			if mk != null and is_instance_valid(mk):
				(mk as Node).queue_free()
			store.erase(key)


func _exit_tree() -> void:
	_unfreeze_all()
	for store in [_sol_marks, _item_marks]:
		for mk in store.values():
			if mk != null and is_instance_valid(mk):
				(mk as Node).queue_free()
		store.clear()


## 3D-метка: янтарная рамка и заливка вокруг цели (видны сквозь стены);
## подпись к ней рисует AdminTags на экране.
class AdminMarker extends Node3D:
	var text := ""
	var color := UIStyle.AMBER
	var small := false
	var tag_y := 1.0        ## высота точки подписи над целью (м)

	## Точка подписи в мире.
	func tag_point() -> Vector3:
		return global_position + Vector3(0, tag_y, 0)

	static func make(target: Node3D, w: Dictionary) -> AdminMarker:
		var m := AdminMarker.new()
		m.name = "AdmMarker"
		var col: Color = w.get("color", UIStyle.AMBER)
		var small: bool = w.get("small", false)
		var y: float = w.get("y", 1.0)
		var outline_node: Node3D = w.get("outline", target)
		target.add_child(m)
		# Рамка вокруг цели (или её части — например, ящика тумбочки).
		var box := _local_aabb(outline_node, target)
		if box.size != Vector3.ZERO:
			m.add_child(_frame(box.grow(0.03), col))
			m.add_child(_fill(box.grow(0.03), col))
		# Подпись рисуется в 2D поверх VHS-слоя (AdminTags): в 3D её съедает туман.
		m.text = String(w["text"]).to_upper()
		m.color = col
		m.small = small
		m.tag_y = y
		return m

	static func _mat(col: Color) -> StandardMaterial3D:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = col
		mat.no_depth_test = true
		mat.render_priority = 18
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.set("disable_fog", true)   # туман не гасит метку (если свойство есть)
		return mat

	## Рамка из 12 рёбер коробки: тонкие брусья (линии в 1 пиксель съедает VHS-фильтр).
	static func _frame(b: AABB, col: Color) -> Node3D:
		var root := Node3D.new()
		# Янтарный брус с тёмной каймой: виден и на светлой, и на тёмной стене.
		for pass_i in 2:
			var mat := _mat(Color(UIStyle.INK, 0.75) if pass_i == 0 else Color(col, 0.95))
			mat.render_priority = 17 + pass_i
			_edges(root, b, 0.036 if pass_i == 0 else 0.018, mat)
		return root

	static func _edges(root: Node3D, b: AABB, th: float, mat: Material) -> void:
		var p := b.position
		var e := b.end
		var c := b.get_center()
		var edges := [
			[Vector3(b.size.x, th, th), [Vector3(c.x, p.y, p.z), Vector3(c.x, e.y, p.z), Vector3(c.x, p.y, e.z), Vector3(c.x, e.y, e.z)]],
			[Vector3(th, b.size.y, th), [Vector3(p.x, c.y, p.z), Vector3(e.x, c.y, p.z), Vector3(p.x, c.y, e.z), Vector3(e.x, c.y, e.z)]],
			[Vector3(th, th, b.size.z), [Vector3(p.x, p.y, c.z), Vector3(e.x, p.y, c.z), Vector3(p.x, e.y, c.z), Vector3(e.x, e.y, c.z)]],
		]
		for ed in edges:
			var bm := BoxMesh.new()
			bm.size = ed[0]
			for pos in ed[1]:
				var mi := MeshInstance3D.new()
				mi.mesh = bm
				mi.position = pos
				mi.material_override = mat
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				root.add_child(mi)

	## Полупрозрачная заливка коробки: цель видно и в темноте.
	static func _fill(b: AABB, col: Color) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = b.size
		mi.mesh = bm
		mi.position = b.get_center()
		var mat := _mat(Color(col, 0.16))
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return mi

	## Габарит видимых мешей узла n в координатах узла space.
	static func _local_aabb(n: Node3D, space: Node3D) -> AABB:
		var out := AABB()
		var first := true
		var inv := space.global_transform.affine_inverse()
		var list: Array = [n]
		list.append_array(n.find_children("*", "VisualInstance3D", true, false))
		for v in list:
			var vi := v as VisualInstance3D
			if vi == null or not vi.visible or vi is Light3D or vi is Label3D or vi is GPUParticles3D:
				continue
			# Свои метки не считаем.
			var skip := false
			var q: Node = vi
			while q and q != space:
				if q is AdminMarker:
					skip = true
					break
				q = q.get_parent()
			if skip:
				continue
			var a := (inv * vi.global_transform) * vi.get_aabb()
			if a.size.length() < 0.001 or a.size.length() > 12.0:
				continue
			if first:
				out = a
				first = false
			else:
				out = out.merge(a)
		return out


## Все живые метки (для слоя подписей).
func markers() -> Array:
	var out := []
	for store in [_sol_marks, _item_marks]:
		for mk in store.values():
			if mk != null and is_instance_valid(mk) and (mk as Node).is_inside_tree():
				out.append(mk)
	return out


## Подписи к 3D-меткам в стиле OSD: плашка с рамкой цвета метки и
## тонкая линия-выноска к цели. Над VHS-слоем, как надписи HUD.
class AdminTags extends CanvasLayer:
	var agent: Node
	var game: Node
	var _cv: Control

	func _ready() -> void:
		layer = 61
		_cv = Control.new()
		_cv.set_anchors_preset(Control.PRESET_FULL_RECT)
		_cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_cv.draw.connect(_draw_tags)
		add_child(_cv)

	func redraw() -> void:
		_cv.queue_redraw()

	func _draw_tags() -> void:
		if agent == null or game == null or not is_instance_valid(game):
			return
		var player = game.get("player")
		if player == null:
			return
		var cam: Camera3D = player.get("camera")
		if cam == null or not cam.is_inside_tree():
			return
		var f := UIStyle.mono(true)
		var view := _cv.size
		var t := Time.get_ticks_msec() / 1000.0
		var placed: Array[Rect2] = []
		# Панель решения занята: подписи под ней уходят выше.
		var ov = agent.get("_overlay")
		if ov and is_instance_valid(ov) and ov.get("_panel") is Control:
			placed.append((ov.get("_panel") as Control).get_global_rect())
		var seen := {}
		for mk in agent.markers():
			# Одна и та же подпись на одной цели (решение + предмет) — один раз.
			var dkey := "%d|%s" % [mk.get_parent().get_instance_id(), mk.text]
			if seen.has(dkey):
				continue
			seen[dkey] = true
			var p: Vector3 = mk.tag_point()
			if cam.is_position_behind(p):
				continue
			var sp := cam.unproject_position(p)
			var fs := 12 if mk.small else 14
			var tw := f.get_string_size(mk.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var box := Rect2(sp + Vector2(-tw * 0.5 - 8, -fs - 22), Vector2(tw + 16, fs + 10))
			box.position.x = clampf(box.position.x, 8.0, view.x - box.size.x - 8.0)
			box.position.y = clampf(box.position.y, 8.0, view.y - box.size.y - 8.0)
			# Плашки не налезают друг на друга: сдвигаем вверх.
			for k in 8:
				var hit := false
				for r in placed:
					if r.intersects(box.grow(2)):
						hit = true
						box.position.y = r.position.y - box.size.y - 6.0
				if not hit:
					break
			placed.append(box)
			var col: Color = mk.color
			# Выноска: от плашки к точке, с пульсирующей точкой на конце.
			var tip := Vector2(clampf(sp.x, 4.0, view.x - 4.0), clampf(sp.y, 4.0, view.y - 4.0))
			_cv.draw_line(Vector2(box.get_center().x, box.end.y), tip, Color(col, 0.7), 1.0)
			_cv.draw_circle(tip, 2.5 + 1.0 * sin(t * 5.0), col)
			_cv.draw_rect(box, Color(UIStyle.INK, 0.86))
			_cv.draw_rect(box, Color(col, 0.9), false, 1.0)
			UIStyle.draw_brackets(_cv, box.grow(2), 5.0, 1.5, col)
			_cv.draw_string(f, box.position + Vector2(8, fs + 3), mk.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col.lightened(0.1))
