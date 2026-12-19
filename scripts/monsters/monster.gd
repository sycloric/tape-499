class_name Monster
extends Node3D
## Базовый монстр: рисованный 2D-спрайт с анимацией (MonsterVisual),
## всегда повёрнут к камере, с глитчем, частицами и свечением.
## Кадры лежат в assets/monsters/<id>/ (атласы из Blender).

const COLORS := {
	"draft": Color(0.75, 0.8, 1.0),
	"echo": Color(0.45, 0.8, 1.0),
	"rage": Color(1.0, 0.18, 0.08),
	"mannequin": Color(1.0, 0.92, 0.8),
	"tenant": Color(0.55, 0.85, 0.55),
	"puppeteer": Color(1.0, 0.12, 0.08),
	"concierge": Color(1.0, 0.82, 0.45),
	"rift": Color(0.75, 0.5, 1.0),
	"changeling": Color(1.0, 0.1, 0.05),
}

var id := "draft"
var height := 2.3            ## Высота кадра в метрах (фигура чуть меньше).
var visual: MonsterVisual
var glow: OmniLight3D
var sprite: MonsterVisual    ## Старое имя — для совместимости.


## Портрет монстра (для экрана смерти и меню).
static func texture_for(monster_id: String) -> Texture2D:
	var p := "res://assets/monsters/%s/portrait.png" % monster_id
	if ResourceLoader.exists(p):
		return load(p)
	for ext in ["png", "jpg", "jpeg", "webp"]:
		var q := "res://assets/monsters/%s.%s" % [monster_id, ext]
		if ResourceLoader.exists(q):
			return load(q)
	return PlaceholderTexture2D.new()


func _ready() -> void:
	add_to_group("monsters")
	visual = MonsterVisual.new()
	visual.id = id
	visual.height = height
	add_child(visual)
	glow = visual.light
	sprite = visual


## Появиться из дыма.
func materialize(time := 0.5) -> void:
	visual.set_dissolve(1.0)
	visual.spike(1.0)
	var tw := create_tween()
	tw.tween_method(visual.set_dissolve, 1.0, 0.0, time)


## Раствориться в дым и удалиться.
func vanish(time := 0.6, then_free := true) -> Tween:
	visual.spike(0.8)
	var tw := create_tween()
	tw.tween_method(visual.set_dissolve, 0.0, 1.0, time)
	if then_free:
		tw.tween_callback(queue_free)
	return tw


## Видит ли монстр голову игрока (ничего не загораживает).
func can_see(player: Node3D, eye: Vector3) -> bool:
	if not is_inside_tree():
		return false
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(global_position, eye, 1)
	q.collide_with_areas = false
	var hit := space.intersect_ray(q)
	return hit.is_empty() or hit.get("collider") == player


## Смотрит ли игрок на точку (в пределах угла и без преград).
static func player_looks_at(player: Player, point: Vector3, max_angle := 32.0) -> bool:
	var eye := player.camera.global_position
	var fwd := -player.camera.global_basis.z
	var to := point - eye
	var dist := to.length()
	if dist < 0.01:
		return true
	var ang := rad_to_deg(acos(clampf(fwd.dot(to / dist), -1.0, 1.0)))
	if ang > max_angle:
		return false
	var space := player.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(eye, point, 1)
	q.exclude = [player.get_rid()]
	return space.intersect_ray(q).is_empty()
