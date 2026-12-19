class_name SoundBank
extends RefCounted
## Таблица звуковых событий для автозагрузки Sfx.
##
## Имя события = "папка/имя" без номера варианта: файлы drawer_open_1.ogg,
## drawer_open_2.ogg, drawer_open_3.ogg — это одно событие "items/drawer_open",
## и Sfx каждый раз берёт другой вариант (без повтора подряд).
## Чтобы добавить звук, положи файл в res://assets/audio/v2/<папка>/ —
## он подхватится сам. Здесь задаются только громкость, разброс высоты,
## шина и дальность слышимости, если нужны не по умолчанию.

const ROOT := "res://assets/audio/v2/"

## Настройки по умолчанию для каждой папки.
## vol — дБ, pitch — [мин, макс], bus — шина, dist — дальность в метрах (для 3D),
## unit — unit_size для 3D (больше = слышно громче вдали).
const FOLDER_DEFAULTS := {
	"ambience": {"vol": -12.0, "pitch": [1.0, 1.0], "bus": "Ambience", "dist": 18.0, "unit": 3.0},
	"oneshots": {"vol": -8.0, "pitch": [0.92, 1.06], "bus": "SFX", "dist": 45.0, "unit": 8.0},
	"footsteps": {"vol": -3.0, "pitch": [0.93, 1.07], "bus": "Foley", "dist": 20.0, "unit": 3.0},
	"items": {"vol": -3.0, "pitch": [0.96, 1.04], "bus": "SFX", "dist": 22.0, "unit": 4.0},
	"ui": {"vol": 0.0, "pitch": [0.98, 1.02], "bus": "UI", "dist": 10.0, "unit": 4.0},
}

## Отдельные события, которым нужна своя громкость/шина/высота.
const EVENTS := {
	# окружение
	"oneshots/pipe_knock": {"vol": -6.0},
	"oneshots/pipe_groan": {"vol": -7.0},
	"oneshots/distant_steps": {"vol": -9.0, "pitch": [0.97, 1.03]},
	"oneshots/distant_knock": {"vol": -6.0, "pitch": [0.97, 1.03]},
	"oneshots/light_buzz": {"vol": -14.0, "dist": 14.0, "unit": 3.0},
	"oneshots/vent_rattle": {"vol": -10.0},
	"oneshots/distant_thud": {"vol": -4.0, "dist": 60.0},
	"oneshots/metal_ping": {"vol": -12.0},
	"oneshots/chain_rattle": {"vol": -10.0},
	"oneshots/elevator_ding": {"vol": -12.0, "pitch": [0.97, 1.0]},
	"oneshots/music_box_far": {"vol": -14.0, "pitch": [0.97, 1.0]},
	"oneshots/monitor_beeps": {"vol": -15.0, "pitch": [1.0, 1.0]},
	"oneshots/gurney_squeak": {"vol": -13.0},
	"oneshots/pa_static": {"vol": -12.0, "pitch": [0.95, 1.0]},
	"oneshots/wind_gust": {"vol": -9.0},
	"oneshots/deep_groan": {"vol": -5.0, "dist": 60.0},
	"oneshots/stone_fall": {"vol": -8.0},
	"oneshots/floor_creak": {"vol": -9.0},
	"oneshots/radiator_ticks": {"vol": -13.0, "dist": 25.0},
	"oneshots/power_down": {"vol": -2.0, "pitch": [1.0, 1.0]},
	# предметы
	"items/drawer_locked": {"vol": -4.0},
	"items/drawer_rummage": {"vol": -8.0},
	"items/chest_open_locked": {"vol": 0.0, "pitch": [1.0, 1.0]},
	"items/loot_reveal_common": {"vol": -8.0, "bus": "Foley"},
	"items/loot_reveal_rare": {"vol": -6.0, "bus": "Foley", "pitch": [1.0, 1.0]},
	"items/pick_insert": {"vol": -6.0, "bus": "Foley"},
	"items/pick_tick": {"vol": -8.0, "bus": "Foley", "pitch": [0.9, 1.15]},
	"items/pick_set": {"vol": -4.0, "bus": "Foley"},
	"items/pick_slip": {"vol": -5.0, "bus": "Foley"},
	"items/pick_break": {"vol": -2.0, "bus": "Foley"},
	"items/pick_tension_loop": {"vol": -14.0, "bus": "Foley"},
	"items/lock_open": {"vol": -2.0, "bus": "Foley"},
	"items/key_pickup": {"vol": -5.0, "bus": "Foley"},
	"items/key_insert": {"vol": -5.0},
	"items/key_turn": {"vol": -3.0},
	"items/coin_pickup": {"vol": -5.0, "bus": "Foley"},
	"items/cash_pickup": {"vol": -6.0, "bus": "Foley"},
	"items/coin_drop": {"vol": -6.0},
	"items/battery_pickup": {"vol": -5.0, "bus": "Foley"},
	"items/battery_insert": {"vol": -4.0, "bus": "Foley"},
	"items/flashlight_on": {"vol": -6.0, "bus": "Foley"},
	"items/flashlight_off": {"vol": -7.0, "bus": "Foley"},
	"items/flashlight_flicker": {"vol": -10.0, "bus": "Foley"},
	"items/flashlight_dead": {"vol": -6.0, "bus": "Foley"},
	"items/nvg_on": {"vol": -4.0, "bus": "Foley", "pitch": [1.0, 1.0]},
	"items/nvg_off": {"vol": -5.0, "bus": "Foley", "pitch": [1.0, 1.0]},
	"items/nvg_loop": {"vol": -24.0, "bus": "Foley"},
	"items/pills_shake": {"vol": -5.0, "bus": "Foley"},
	"items/pills_open": {"vol": -5.0, "bus": "Foley"},
	"items/pills_swallow": {"vol": -8.0, "bus": "Foley"},
	"items/wardrobe_enter": {"vol": -7.0},
	"items/wardrobe_exit": {"vol": -9.0},
	"items/wardrobe_creak": {"vol": -12.0, "bus": "Foley"},
	"items/lever_pull": {"vol": 0.0},
	"items/lever_stuck": {"vol": -2.0},
	"items/gate_stop": {"vol": 0.0, "dist": 35.0},
	"items/gate_chain_loop": {"vol": -6.0, "dist": 30.0},
	"items/item_pickup": {"vol": -5.0, "bus": "Foley"},
	"items/item_equip": {"vol": -8.0, "bus": "Foley"},
	"items/item_drop": {"vol": -5.0},
	"items/note_pickup": {"vol": -6.0, "bus": "Foley"},
	"items/note_read": {"vol": -7.0, "bus": "Foley"},
	"items/shop_bell": {"vol": -6.0, "pitch": [0.99, 1.01]},
	"items/shop_deny": {"vol": -6.0, "bus": "Foley"},
	"items/shop_coins_count": {"vol": -5.0, "bus": "Foley"},
	# интерфейс
	"ui/ui_hover": {"vol": -10.0},
	"ui/ui_slider": {"vol": -8.0, "pitch": [0.95, 1.1]},
	"ui/ui_type": {"vol": -10.0, "pitch": [0.92, 1.1]},
	"ui/ui_zone_title": {"vol": -2.0, "pitch": [1.0, 1.0]},
	"ui/ui_door_number": {"vol": -8.0, "pitch": [1.0, 1.0]},
	"ui/ui_objective": {"vol": -6.0, "pitch": [1.0, 1.0]},
	"ui/ui_save": {"vol": -6.0, "pitch": [1.0, 1.0]},
}

## Уже существующие в игре звуки (ElevenLabs), которые подмешиваются как ещё
## один вариант события: [путь, поправка громкости в дБ].
const EXTRA_VARIANTS := {
	"items/drawer_open": [["res://assets/audio/sfx/el_drawer_open.ogg", 0.0]],
	"items/drawer_close": [["res://assets/audio/sfx/el_drawer_close.ogg", -1.0]],
	"items/drawer_locked": [["res://assets/audio/sfx/el_drawer_locked.ogg", 6.0]],
	"items/coin_pickup": [["res://assets/audio/sfx/el_coins.ogg", -6.0]],
	"items/item_pickup": [["res://assets/audio/sfx/el_pickup.ogg", -6.0]],
	"items/battery_insert": [["res://assets/audio/sfx/el_battery.ogg", 4.0]],
	"items/pills_shake": [["res://assets/audio/sfx/el_pills.ogg", -4.0]],
	"items/pick_tick": [["res://assets/audio/sfx/el_pick_tick.ogg", 0.0]],
	"items/pick_break": [["res://assets/audio/sfx/el_pick_break.ogg", 0.0]],
	"items/lock_open": [["res://assets/audio/sfx/el_padlock_open.ogg", 3.0]],
	"items/chest_unlock": [["res://assets/audio/sfx/el_padlock_open.ogg", 3.0]],
	"items/lever_pull": [["res://assets/audio/sfx/el_lever.ogg", -1.0]],
	"items/key_turn": [["res://assets/audio/sfx/el_key_unlock.ogg", -2.0]],
}

## Шаги: громкость по действию (поверх папки footsteps).
const STEP_ACTION_VOL := {"walk": 0.0, "run": 1.5, "crouch": 0.0, "land": 1.0}

## Какое покрытие пола в зоне, если на полу нет пометки surface.
## 0 — жёлтые офисы (ковролин), 1 — склад (бетон), 2 — отель (ковёр),
## 3 — больница (плитка), 4 — глубина (бетон, местами вода).
const ZONE_SURFACE := ["carpet", "concrete", "carpet", "tile", "concrete"]
const SURFACES := ["carpet", "wood", "concrete", "tile", "metal", "water"]


static func settings_for(event: String) -> Dictionary:
	var folder := event.get_slice("/", 0)
	if event.begins_with("res://"):
		folder = "ambience" if event.contains("/ambience/") else "items"
	var s: Dictionary = FOLDER_DEFAULTS.get(folder, FOLDER_DEFAULTS["items"]).duplicate()
	var over: Dictionary = EVENTS.get(event, {})
	for k in over:
		s[k] = over[k]
	return s
