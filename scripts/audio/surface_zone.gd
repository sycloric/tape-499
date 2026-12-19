class_name SurfaceZone
extends Node3D
## Участок пола со своим звуком шагов: лужа, металлическая решётка,
## плиточный пол в ковровой комнате. Просто прямоугольник, без физики.
##
## Пример (в генераторе комнат):
##   var z := SurfaceZone.make("water", Vector3(x, 0, z), Vector3(2.0, 0.5, 1.5))
##   chamber.add_child(z)

@export_enum("carpet", "wood", "concrete", "tile", "metal", "water") var surface := "water"
## Размер по X, Y, Z в метрах (центр — позиция узла).
@export var size := Vector3(2, 0.6, 2)
## Если зоны пересекаются, побеждает зона с большим приоритетом.
@export var priority := 0.0
## Петля звука (например, "ambience/drips_loop" у лужи). Пусто — без звука.
@export var loop_event := ""
@export var loop_volume_db := 0.0

var _loop: AudioStreamPlayer3D


static func make(surf: String, pos: Vector3, box: Vector3, loop := "") -> SurfaceZone:
	var z := SurfaceZone.new()
	z.surface = surf
	z.position = pos
	z.size = box
	z.loop_event = loop
	return z


func _ready() -> void:
	add_to_group("surface_zone")
	if loop_event != "":
		_loop = Sfx.loop_on(loop_event, self, Vector3(0, 0.2, 0), {"vol": loop_volume_db})


func contains_point(p: Vector3) -> bool:
	var l := to_local(p)
	var h := size * 0.5
	return absf(l.x) <= h.x and absf(l.z) <= h.z and l.y >= -h.y and l.y <= h.y + 1.0
