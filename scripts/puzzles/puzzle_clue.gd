class_name PuzzleClue
extends Node3D
## Подсказка на стене: стикер, чек, схема, лист назначений, роспись или
## нацарапанный код. Рисуется в маленький SubViewport один раз и висит
## на стене как текстура. E — прочитать крупно (PzNote).
## Лицевая сторона смотрит в +Z, нижний край на высоте y.

signal read(clue: Dictionary)

const OSWALD := preload("res://assets/fonts/Oswald-Variable.ttf")
const MONO := preload("res://assets/fonts/PTMono-Regular.ttf")

## Размер (метры) для каждого вида.
const SIZES := {
	"sticky": Vector2(0.27, 0.27), "receipt": Vector2(0.3, 0.42), "schematic": Vector2(0.62, 0.46),
	"chart": Vector2(0.6, 0.44), "mural": Vector2(1.3, 1.0), "scratch": Vector2(0.5, 0.34),
	"text": Vector2(0.5, 0.36),
}

var clue := {}
var height := 1.45
var is_read := false
var _vp: SubViewport


static func make(c: Dictionary, h := 1.45) -> PuzzleClue:
	var n := PuzzleClue.new()
	n.clue = c
	n.height = h
	return n


func _ready() -> void:
	var kind: String = clue.get("kind", "text")
	var size: Vector2 = SIZES.get(kind, Vector2(0.5, 0.36))
	if kind == "sticky":
		# Стикер собран из обычной 3D-геометрии и Label3D, без SubViewport:
		# ему нечему «не отрисоваться», и цифры видны всегда.
		_build_sticky(size)
		_add_body(Vector3(0, height + size.y * 0.5, 0.012), size)
		return
	var px := Vector2i(int(size.x * 900.0), int(size.y * 900.0))
	if kind == "mural":
		px = Vector2i(780, 600)
	_vp = SubViewport.new()
	_vp.size = px
	_vp.transparent_bg = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_vp.disable_3d = true
	add_child(_vp)
	var cv := Control.new()
	cv.size = Vector2(px)
	cv.draw.connect(func(): PuzzleClue.draw_clue(cv, clue, Rect2(Vector2.ZERO, Vector2(px)), false))
	_vp.add_child(cv)
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = size
	mi.mesh = qm
	var m := StandardMaterial3D.new()
	m.albedo_texture = _vp.get_texture()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.3
	m.roughness = 0.92
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(0, height + size.y * 0.5, 0.012)
	mi.rotation.z = float(clue.get("tilt", 0.0))
	add_child(mi)
	_add_body(mi.position, size)
	# Текстура рисуется один раз. Если кадр с отрисовкой пропал (комната
	# строилась за кадром, окно свернули, пауза), просим перерисовать ещё раз.
	_refresh_later()
	# Слабый свет над росписью, чтобы её было видно в темноте.
	if kind == "mural":
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.35, 0.2)
		l.light_energy = 0.35
		l.omni_range = 2.4
		l.light_specular = 0.0
		l.position = mi.position + Vector3(0, 0.2, 0.7)
		add_child(l)


func _add_body(center: Vector3, size: Vector2) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	body.set_meta("interact_owner", self)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(maxf(size.x, 0.22), maxf(size.y, 0.22), 0.06)
	cs.shape = sh
	cs.position = center + Vector3(0, 0, 0.02)
	body.add_child(cs)
	add_child(body)


func _refresh_later() -> void:
	for wait in [2, 20, 90]:
		for f in wait:
			await get_tree().process_frame
			if not is_inside_tree():
				return
		if _vp:
			_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and _vp and is_visible_in_tree():
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


## Стикер: цветной листок, тёмная полоска клея сверху, кусочек скотча,
## крупные цифры кода и подпись. Чуть светится, чтобы был заметен в темноте.
func _build_sticky(size: Vector2) -> void:
	var col: Color = clue.get("color", Color(0.98, 0.88, 0.35))
	var tilt := float(clue.get("tilt", 0.0))
	var pivot := Node3D.new()
	pivot.name = "Sticky"
	pivot.position = Vector3(0, height + size.y * 0.5, 0.012)
	pivot.rotation.z = tilt
	add_child(pivot)
	var paper := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = size
	paper.mesh = qm
	var pm := StandardMaterial3D.new()
	pm.albedo_color = col.darkened(0.22)
	pm.roughness = 0.95
	pm.emission_enabled = true
	pm.emission = col
	pm.emission_energy_multiplier = 0.12
	paper.material_override = pm
	paper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(paper)
	var band := MeshInstance3D.new()
	var bm := QuadMesh.new()
	bm.size = Vector2(size.x, size.y * 0.13)
	band.mesh = bm
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = col.darkened(0.25)
	bmat.roughness = 0.95
	band.material_override = bmat
	band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	band.position = Vector3(0, size.y * 0.435, 0.001)
	pivot.add_child(band)
	var tape := MeshInstance3D.new()
	var tm := QuadMesh.new()
	tm.size = Vector2(size.x * 0.42, size.y * 0.16)
	tape.mesh = tm
	var tmat := StandardMaterial3D.new()
	tmat.albedo_color = Color(0.92, 0.9, 0.82, 0.55)
	tmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tmat.roughness = 0.4
	tape.material_override = tmat
	tape.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tape.position = Vector3(size.x * 0.05, size.y * 0.5, 0.002)
	tape.rotation.z = -tilt * 1.5 + 0.08
	pivot.add_child(tape)
	# Код — по клеткам: в каждой своя цифра или прочерк, чтобы было видно,
	# какая это по счёту цифра.
	var code := Node3D.new()
	code.name = "Code"
	code.position = Vector3(0, -size.y * 0.02, 0.003)
	pivot.add_child(code)
	var slots := str(clue.get("text", "")).split(" ", false)
	var slot_w := size.x * 0.86 / maxf(1.0, slots.size())
	for i in slots.size():
		var known: bool = slots[i] != "_"
		var lb := Label3D.new()
		lb.text = slots[i] if known else "–"
		lb.font = OSWALD
		lb.font_size = 240 if known else 170
		lb.pixel_size = size.x / 900.0
		lb.modulate = Color(0.06, 0.04, 0.06) if known else Color(0.06, 0.04, 0.06, 0.8)
		lb.outline_size = 0
		lb.shaded = false   # чернила не выцветают в луче фонарика
		lb.double_sided = false
		lb.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS if known else Label3D.ALPHA_CUT_DISABLED
		lb.position = Vector3((i - (slots.size() - 1) * 0.5) * slot_w, 0, 0)
		code.add_child(lb)
	if clue.has("sub"):
		var sub := Label3D.new()
		sub.text = str(clue["sub"])
		sub.font = MONO
		sub.font_size = 60
		sub.pixel_size = size.x / 900.0
		sub.modulate = Color(0.2, 0.16, 0.18)
		sub.outline_size = 0
		sub.shaded = false
		sub.double_sided = false
		sub.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
		sub.position = Vector3(0, -size.y * 0.33, 0.003)
		sub.width = 860.0
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		pivot.add_child(sub)


func can_interact() -> bool:
	return true


func get_prompt() -> String:
	return tr("ACT_READ_NOTE")


func interact(_player: Node) -> void:
	var o := PzNote.new()
	o.params = {"clue": clue}
	if PuzzleOverlay.show_over(o, self):
		is_read = true
		read.emit(clue)


# ------------------------------------------------------------ рисунок

static func _tr(k: String) -> String:
	return String(TranslationServer.translate(k))


static func _t(ci: CanvasItem, p: Vector2, s: String, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0, font: Font = null) -> void:
	ci.draw_string(font if font else MONO, p, s, align, w, size, col)


static func _paper(ci: CanvasItem, r: Rect2, col: Color, lines := false) -> void:
	ci.draw_rect(Rect2(r.position + Vector2(4, 6), r.size), Color(0, 0, 0, 0.25))
	ci.draw_rect(r, col)
	# Пятна и потёртость.
	var rng := RandomNumberGenerator.new()
	rng.seed = int(r.size.x * 7 + r.size.y)
	for i in 6:
		ci.draw_circle(r.position + Vector2(rng.randf() * r.size.x, rng.randf() * r.size.y), rng.randf_range(6, 30) * r.size.x / 600.0, Color(0.45, 0.35, 0.15, 0.06))
	if lines:
		var y := r.position.y + r.size.y * 0.2
		while y < r.end.y - 8:
			ci.draw_line(Vector2(r.position.x + 8, y), Vector2(r.end.x - 8, y), Color(0.4, 0.5, 0.75, 0.25), 1.0)
			y += r.size.y * 0.09


## Рисует подсказку в прямоугольник r. big — крупный режим для чтения.
static func draw_clue(ci: CanvasItem, c: Dictionary, r: Rect2, big: bool) -> void:
	var k := r.size.x / 600.0
	var ink := Color(0.12, 0.1, 0.12)
	match c.get("kind", "text"):
		"sticky":
			var col: Color = c.get("color", Color(0.98, 0.88, 0.35))
			var sq := Rect2(r.position, Vector2(minf(r.size.x, r.size.y), minf(r.size.x, r.size.y)))
			sq.position.x += (r.size.x - sq.size.x) * 0.5
			_paper(ci, sq, col)
			ci.draw_rect(Rect2(sq.position, Vector2(sq.size.x, sq.size.y * 0.12)), col.darkened(0.12))
			var kk := sq.size.x / 600.0
			_t(ci, sq.position + Vector2(0, sq.size.y * 0.58), str(c.get("text", "")), int(150 * kk), ink, HORIZONTAL_ALIGNMENT_CENTER, sq.size.x, OSWALD)
			if c.has("sub"):
				_t(ci, sq.position + Vector2(0, sq.size.y * 0.86), str(c["sub"]), int(64 * kk), ink.lightened(0.25), HORIZONTAL_ALIGNMENT_CENTER, sq.size.x, MONO)
		"receipt", "text":
			_paper(ci, r, Color(0.92, 0.9, 0.82), c.get("kind") == "text")
			var lines: Array = c.get("lines", [])
			var fs := int(clampf(minf(r.size.y / (lines.size() + 2.5), r.size.x / 17.0), 10, 60))
			for i in lines.size():
				var ln := str(lines[i])
				var bold := ln.begins_with("!")
				if bold:
					ln = ln.substr(1)
				_t(ci, r.position + Vector2(r.size.x * 0.06, r.size.y * 0.06 + (i + 1.1) * fs * 1.12), ln, fs, Color(0.55, 0.1, 0.08) if bold else ink, HORIZONTAL_ALIGNMENT_LEFT, r.size.x * 0.9, OSWALD if bold else MONO)
		"schematic":
			_paper(ci, r, Color(0.78, 0.84, 0.92))
			# Сетка чертежа.
			var g := 30.0 * k
			var x := r.position.x
			while x < r.end.x:
				ci.draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), Color(0.3, 0.4, 0.7, 0.2), 1.0)
				x += g
			var y := r.position.y
			while y < r.end.y:
				ci.draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(0.3, 0.4, 0.7, 0.2), 1.0)
				y += g
			_t(ci, r.position + Vector2(0, 56 * k), _tr("CLUE_SCHEMATIC_TITLE"), int(40 * k), Color(0.1, 0.15, 0.4), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, OSWALD)
			var cols: Array = c.get("colors", [])
			var syms: Array = c.get("symbols", [])
			var n := cols.size()
			for i in n:
				var yy := r.position.y + r.size.y * (0.3 + 0.62 * (i + 0.5) / n)
				var a := Vector2(r.position.x + r.size.x * 0.12, yy)
				var b := Vector2(r.position.x + r.size.x * 0.72, yy)
				ci.draw_line(a, b, Color(0.1, 0.1, 0.12), 18.0 * k)
				ci.draw_line(a, b, PzDraw.WIRE_COLORS[int(cols[i])], 12.0 * k)
				ci.draw_circle(b, 12 * k, Color(0.1, 0.1, 0.12))
				PzDraw.shape(ci, int(syms[i]), Vector2(r.position.x + r.size.x * 0.84, yy), 26 * k, Color(0.1, 0.12, 0.35), 5.0 * k)
				if big:
					_t(ci, a + Vector2(0, -16 * k), _tr(PzDraw.WIRE_NAMES[int(cols[i])]), int(26 * k), Color(0.1, 0.1, 0.2), HORIZONTAL_ALIGNMENT_LEFT, -1, OSWALD)
		"chart":
			_paper(ci, r, Color(0.95, 0.95, 0.92))
			ci.draw_rect(Rect2(r.position, Vector2(r.size.x, 64 * k)), Color(0.75, 0.12, 0.1))
			_t(ci, r.position + Vector2(0, 46 * k), _tr("CLUE_CHART_TITLE"), int(38 * k), Color(1, 1, 1), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, OSWALD)
			var drugs: Array = c.get("drugs", [0, 1, 2])
			var rows: Array = c.get("rows", [])
			var cw := r.size.x / 4.0
			var fy := r.position.y + 120 * k
			_t(ci, Vector2(r.position.x, fy), _tr("CLUE_CHART_PATIENT"), int(28 * k), ink, HORIZONTAL_ALIGNMENT_CENTER, cw, OSWALD)
			for j in 3:
				_t(ci, Vector2(r.position.x + cw * (j + 1), fy), _tr("PZ_DRUG_%d" % int(drugs[j])), int(26 * k), PzDosage.DRUG_COLS[int(drugs[j]) % 5].darkened(0.3), HORIZONTAL_ALIGNMENT_CENTER, cw, OSWALD)
			for i in rows.size():
				var row: Array = rows[i]
				var yy := fy + (i + 1) * 62 * k * (4.0 / maxf(rows.size(), 4.0))
				ci.draw_line(Vector2(r.position.x + 10, yy - 44 * k), Vector2(r.end.x - 10, yy - 44 * k), Color(0, 0, 0, 0.2), 1.0)
				_t(ci, Vector2(r.position.x, yy), str(row[0]), int(32 * k), ink, HORIZONTAL_ALIGNMENT_CENTER, cw, MONO)
				for j in 3:
					_t(ci, Vector2(r.position.x + cw * (j + 1), yy), _tr("PZ_ML_FMT") % int(row[j + 1]), int(32 * k), ink, HORIZONTAL_ALIGNMENT_CENTER, cw, MONO)
		"mural":
			# Роспись красной краской прямо по стене.
			var paint := Color(0.55, 0.05, 0.04, 0.92)
			var tg: Array = c.get("target", [])
			var n2 := tg.size()
			var cx := r.get_center()
			ci.draw_arc(cx, r.size.y * 0.46, 0, TAU, 64, paint, 10.0 * k)
			var span := r.size.y * 0.78
			for i in n2:
				var p := cx + Vector2((i - (n2 - 1) * 0.5) * span / maxf(n2, 1), -r.size.y * 0.05)
				PzDraw.glyph(ci, int(tg[i]), p, 40 * k, paint, 0.0, 8.0 * k)
				_t(ci, p + Vector2(-30 * k, 86 * k), str(i + 1), int(34 * k), paint, HORIZONTAL_ALIGNMENT_CENTER, 60 * k, OSWALD)
			# Подтёки краски.
			var rng := RandomNumberGenerator.new()
			rng.seed = 77
			for i in 8:
				var p := cx + Vector2(rng.randf_range(-1, 1) * r.size.x * 0.3, rng.randf_range(0.05, 0.4) * r.size.y)
				ci.draw_line(p, p + Vector2(0, rng.randf_range(20, 70) * k), paint, 4.0 * k)
			_t(ci, Vector2(r.position.x, r.end.y - 8 * k), _tr("CLUE_MURAL_TEXT"), int(30 * k), paint, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, OSWALD)
			if big:
				ci.draw_rect(r, Color(0.25, 0.22, 0.24), false, 3.0)
		"scratch":
			var gouge := Color(0.18, 0.14, 0.1, 0.9)
			var code := str(c.get("text", "000"))
			_t(ci, r.position + Vector2(0, r.size.y * 0.62), " ".join(code.split("")), int(r.size.y * 0.5), gouge, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, OSWALD)
			# Значок сундука рядом.
			var b := Rect2(r.position + Vector2(r.size.x * 0.04, r.size.y * 0.7), Vector2(r.size.x * 0.16, r.size.y * 0.2))
			ci.draw_rect(b, gouge, false, 4.0 * k)
			ci.draw_line(b.position + Vector2(0, b.size.y * 0.4), b.position + Vector2(b.size.x, b.size.y * 0.4), gouge, 4.0 * k)
			for i in 5:
				var p := r.position + Vector2(r.size.x * (0.25 + i * 0.13), r.size.y * 0.85)
				ci.draw_line(p, p + Vector2(18, -6) * k, gouge, 3.0 * k)
	if big and c.has("caption"):
		_t(ci, Vector2(r.position.x, r.end.y + 34), str(c["caption"]), 18, Color(0.9, 0.86, 0.75), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, OSWALD)
