class_name NetWorld
extends RefCounted
## Общий мир кооператива: двери, рычаги, щитки, предохранители, тумбочки,
## сундуки, головоломки и подобранные вещи.
##
## Комнаты у всех строятся одинаково, поэтому у каждого предмета есть общий
## номер «комната:порядковый номер» (порядок обхода дерева сразу после
## постройки комнаты). Раз в кадр сравниваем состояние каждого предмета с
## прошлым и рассылаем изменения. Чужие изменения применяем «без игрока»:
## дверь просто открывается, ящик выдвигается, головоломка становится решённой.
## Состояния только «вперёд»: открыть, отпереть, решить. Закрыть и запереть
## каждый делает у себя (дверь за спиной закрывает NetSession).

var session: Node
var game: Node
var objs := {}            ## nid → Node
var last := {}            ## nid → Dictionary (последнее известное состояние)
var pending := {}         ## nid → Dictionary (пришло раньше, чем комната построилась)
var taken := {}           ## nid подобранных вещей
var pickups := {}         ## nid → Pickup
var sums := {}            ## комната → контрольная сумма (своя)
var remote_sums := {}     ## комната → контрольная сумма хоста
var desync_rooms := {}
var applying := false
## Номер построенного уровня. Админ-панель перестраивает уровень у всех;
## сообщения о старом уровне отбрасываем, о будущем — откладываем.
var epoch := 0
var later: Array = []

var _scanned := {}
var _pk_count := {}
var _dummy := Node.new()  ## «Игрок» для щитка, когда его включил напарник.


func setup(s: Node, g: Node) -> void:
	session = s
	game = g
	g.get_tree().node_added.connect(_on_node_added)


func cleanup() -> void:
	if game and game.is_inside_tree() and game.get_tree().node_added.is_connected(_on_node_added):
		game.get_tree().node_added.disconnect(_on_node_added)
	if is_instance_valid(_dummy):
		_dummy.free()


func tx(t: String, d: Dictionary) -> void:
	d["w"] = epoch
	Net.send(t, d)


## true — сообщение про уровень, который сейчас построен.
func current_epoch(from: int, t: String, d: Dictionary) -> bool:
	var w := int(d.get("w", 0))
	if w > epoch:
		later.append([from, t, d])
	return w == epoch


## Старый уровень убран, дальше строится новый.
func reset() -> void:
	epoch += 1
	for d in [objs, last, pending, taken, pickups, sums, remote_sums, desync_rooms, _scanned, _pk_count]:
		d.clear()


static func tracked(n: Node) -> bool:
	return n is Door or n is GateLever or n is Breaker or n is FusePickup or n is Nightstand \
		or n is Chest or n is PuzzleStation or n is Wardrobe


## Каждый кадр: новые комнаты и изменения состояний.
func tick() -> void:
	for c in game.gen.chambers:
		if is_instance_valid(c) and not _scanned.has(c.index):
			_scan(c)
	for nid in objs.keys():
		var o = objs[nid]
		if not is_instance_valid(o) or o.is_queued_for_deletion():
			objs.erase(nid)
			last.erase(nid)
			continue
		var s := snapshot(o)
		if s != last.get(nid, {}):
			last[nid] = s
			tx("obj", {"n": nid, "s": s})


func _scan(c: Chamber) -> void:
	_scanned[c.index] = true
	var list: Array[Node] = []
	_collect(c, list)
	var h := PackedStringArray()
	for i in list.size():
		var o := list[i]
		var nid := "%d:%d" % [c.index, i]
		o.set_meta("net_id", nid)
		objs[nid] = o
		h.append("%s@%.1f,%.1f" % [_kind(o), o.position.x, o.position.z])
		if o is FusePickup:
			o.tree_exiting.connect(_on_fuse_gone.bind(nid, o, c))
		if pending.has(nid):
			apply(nid, pending[nid])
			pending.erase(nid)
		last[nid] = snapshot(o)
	var sum := ",".join(h).hash()
	sums[c.index] = sum
	tx("sum", {"r": c.index, "h": sum})
	_check_sum(c.index)


func _collect(n: Node, out: Array[Node]) -> void:
	for ch in n.get_children():
		if tracked(ch):
			out.append(ch)
		_collect(ch, out)


static func _kind(o: Node) -> String:
	if o is Door: return "door"
	if o is GateLever: return "lever"
	if o is Breaker: return "breaker"
	if o is FusePickup: return "fuse"
	if o is Nightstand: return "stand"
	if o is Chest: return "chest"
	if o is PuzzleStation: return "station"
	if o is Wardrobe: return "wardrobe"
	return "?"


func on_remote_sum(r: int, h: int) -> void:
	remote_sums[r] = h
	_check_sum(r)


## Комната у хоста и у нас должна совпадать до сантиметра. Не совпала —
## пишем в лог и показываем один раз (значит, разные сборки игры).
func _check_sum(r: int) -> void:
	if not sums.has(r) or not remote_sums.has(r):
		return
	if sums[r] != remote_sums[r] and not desync_rooms.has(r):
		desync_rooms[r] = true
		push_warning("[net] room %d differs from the host (different game builds?)" % r)
		session.toast(tr("NET_DESYNC_FMT") % r)


## Состояние предмета: только то, что может поменяться у одного и должно
## поменяться у всех.
static func snapshot(o: Node) -> Dictionary:
	if o is Door:
		return {"o": o.is_open, "p": o.padlocked, "l": o.locked}
	if o is GateLever:
		return {"u": o.used}
	if o is Breaker:
		return {"f": o.has_fuse, "on": o.is_on}
	if o is Nightstand:
		return {"lk": o.locked, "o0": o._open[0], "o1": o._open[1]}
	if o is Chest:
		return {"lk": o.lock != Chest.Lock.NONE, "op": o.opened}
	if o is PuzzleStation:
		return {"sv": o.is_solved}
	if o is Wardrobe:
		# Только своё: сижу ли я в этом шкафу.
		return {"me": o.occupied}
	return {}


## Применить чужое состояние.
func release_cover(peer: int) -> void:
	for node in objs.values():
		if is_instance_valid(node) and node is Wardrobe and node.get_meta("occupant_peer",0)==peer:
			node.set_meta("occupant_peer",0)
			node.taken_by_remote = false
	for key in pending.keys():
		if pending[key].get("peer",0)==peer:
			pending.erase(key)


func apply(nid: String, s: Dictionary) -> void:
	var o = objs.get(nid)
	if not is_instance_valid(o):
		if s.get("gone", false) or not s.is_empty():
			pending[nid] = s
		return
	applying = true
	if s.get("gone", false):
		if o is FusePickup:
			o.set_meta("net_gone", true)
			o.queue_free()
		applying = false
		return
	if o is Door:
		var d := o as Door
		if s.has("p") and not s["p"] and d.padlocked:
			d._drop_padlock()
		var sealed := str(d.get_meta("lock_prompt", "")) == "ACT_FAKE_SEALED"
		if s.has("l") and not s["l"] and d.locked and not sealed:
			d.set_locked(false)
		if s.get("o", false) and not d.is_open and not sealed:
			if d.locked:
				d.set_locked(false)
			d.open()
	elif o is GateLever:
		if s.get("u", false) and not o.used:
			o.interact(null)
	elif o is Breaker:
		var b := o as Breaker
		if s.get("f", false) and not b.has_fuse:
			b.has_fuse = true
			if b._fuse_mesh:
				b._fuse_mesh.visible = true
			if b._label_fuse:
				b._label_fuse.visible = false
			Audio.play_3d("el_fuse_insert", b.global_position + Vector3(0, 1.3, 0.2), b, -2.0)
		if s.get("on", false) and not b.is_on:
			b.has_fuse = true
			b.interact(_dummy)
	elif o is Nightstand:
		var ns := o as Nightstand
		if s.has("lk") and not s["lk"] and ns.locked:
			ns.unlock()
		for i in 2:
			var want: bool = s.get("o%d" % i, ns._open[i])
			if want != ns._open[i] and not ns.locked:
				if want:
					ns._open_drawer(i)
				else:
					ns._close(i)
	elif o is Chest:
		var ch := o as Chest
		if s.has("lk") and not s["lk"] and ch.lock != Chest.Lock.NONE:
			ch._unlock()
		if s.get("op", false) and not ch.opened:
			ch.lock = Chest.Lock.NONE
			ch.open()
	elif o is Wardrobe:
		var w := o as Wardrobe
		var peer := int(s.get("peer",0))
		var other := int(w.get_meta("occupant_peer",0))
		if s.get("me",false):
			if (not w.occupied or peer < Net.my_id) and (other == 0 or peer < other):
				if w.occupied:
					game.yield_cover(w)
					tx("obj",{"n":nid,"s":{"me":false}})
				w.set_meta("occupant_peer",peer)
				w.taken_by_remote = true
				w.open_for(0.56,"items/wardrobe_enter")
			elif w.occupied:
				tx("obj",{"n":nid,"s":{"me":true}})
		elif other==peer and w.taken_by_remote:
			w.set_meta("occupant_peer",0)
			w.taken_by_remote = false
			w.open_for(0.47,"items/wardrobe_exit")
	elif o is PuzzleStation:
		if s.get("sv", false) and not o.is_solved:
			# Если головоломку решали и у нас открыто её окно — закрываем.
			if PuzzleOverlay.active and is_instance_valid(PuzzleOverlay.active):
				PuzzleOverlay.active.close(false)
			o._on_finished(true)
	last[nid] = snapshot(o)
	applying = false


func _on_fuse_gone(nid: String, f: Node, c: Chamber) -> void:
	# Комнату убрали позади или предохранитель забрал напарник — молчим.
	if f.has_meta("net_gone") or not is_instance_valid(c) or c.is_queued_for_deletion() or not c.is_inside_tree():
		return
	if not game.is_inside_tree() or game.is_queued_for_deletion():
		return
	tx("obj", {"n": nid, "s": {"gone": true}})


# ------------------------------------------------------------ вещи

func _on_node_added(n: Node) -> void:
	if not (n is Pickup):
		return
	# Номер вещи: владелец (тумбочка, сундук, станция или комната) и порядок.
	var key := ""
	var p := n.get_parent()
	while p:
		if p.has_meta("net_id"):
			key = str(p.get_meta("net_id"))
			break
		if p is Chamber:
			key = "r%d" % (p as Chamber).index
			break
		p = p.get_parent()
	if key == "":
		return
	var k := int(_pk_count.get(key, 0))
	_pk_count[key] = k + 1
	var nid := "%s/p%d" % [key, k]
	n.set_meta("net_pk", nid)
	pickups[nid] = n
	(n as Pickup).taken.connect(func(_pk): _on_taken(nid))
	if taken.has(nid):
		n.queue_free.call_deferred()


func _on_taken(nid: String) -> void:
	taken[nid] = true
	pickups.erase(nid)
	tx("take", {"n": nid})


func on_remote_take(nid: String) -> void:
	taken[nid] = true
	var p = pickups.get(nid)
	pickups.erase(nid)
	if p and is_instance_valid(p) and not p.is_queued_for_deletion():
		p.queue_free()
