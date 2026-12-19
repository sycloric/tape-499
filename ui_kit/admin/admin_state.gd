class_name AdminState
extends RefCounted
## Флаги читов. Их читают игровые скрипты через маленькие правки (см. README).
## Всё сбрасывается при перезапуске игры (не сохраняется).

static var god := false            ## бессмертие: kill() и урон не действуют
static var noclip := false         ## полёт сквозь стены
static var no_monsters := false    ## новые монстры не появляются
static var infinite_stamina := false
static var infinite_battery := false
static var show_solutions := false ## подсказки-решения головоломок поверх экрана
static var speed_mult := 1.0       ## множитель скорости ходьбы/полёта


static func reset() -> void:
	god = false
	noclip = false
	no_monsters = false
	infinite_stamina = false
	infinite_battery = false
	show_solutions = false
	speed_mult = 1.0
