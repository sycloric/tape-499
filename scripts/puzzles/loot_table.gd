class_name LootTable
extends RefCounted
## Что лежит в сундуках, сейфах и шкафах. Цены в магазине 25–90 монет,
## в обычной тумбочке 2–8 монет: обычный сундук чуть богаче тумбочки,
## запертый — заметная награда (≈ полпредмета из магазина + вещь),
## сейф или шкаф за головоломку — лучше всего.

## tier: "wood" — обычный сундук, "iron" — запертый, "safe" — за головоломку.
static func roll(tier: String, zone: int, rng: RandomNumberGenerator) -> Array:
	var out := []
	match tier:
		"wood":
			# Мало: немного монет и изредка мелочь.
			if rng.randf() < 0.8:
				out.append({"id": "money", "amount": rng.randi_range(3, 9) + zone * 2})
			var r := rng.randf()
			if r < 0.16:
				out.append({"id": "battery", "amount": 1})
			elif r < 0.24:
				out.append({"id": "vitamins", "amount": 1})
			elif r < 0.28:
				out.append({"id": "lockpick", "amount": 1})
			if out.is_empty():
				out.append({"id": "money", "amount": rng.randi_range(2, 5)})
		"iron":
			# Больше и лучше: монеты всегда, 1–2 вещи, редкие дорогие.
			out.append({"id": "money", "amount": rng.randi_range(14, 26) + zone * 5})
			var items := 1 + (1 if rng.randf() < 0.45 else 0)
			for i in items:
				out.append({"id": _good_item(zone, rng), "amount": 1})
		"safe":
			out.append({"id": "money", "amount": rng.randi_range(22, 38) + zone * 6})
			out.append({"id": _good_item(zone, rng), "amount": 1})
			if rng.randf() < 0.5:
				out.append({"id": _good_item(zone, rng), "amount": 1})
		"medcab":
			out.append({"id": "vitamins", "amount": 1})
			if rng.randf() < 0.6:
				out.append({"id": "vitamins", "amount": 1})
			out.append({"id": "money", "amount": rng.randi_range(8, 16) + zone * 3})
	return out


static func _good_item(zone: int, rng: RandomNumberGenerator) -> String:
	var r := rng.randf()
	var nvg := 0.05 + 0.02 * zone
	var pro := 0.03 + 0.01 * zone
	if r < nvg:
		return "nvg"
	if r < nvg + pro:
		return "flashlight_pro"
	r = rng.randf()
	if r < 0.36:
		return "battery"
	if r < 0.68:
		return "vitamins"
	return "lockpick"


## При открытии: улучшенный фонарик второй раз не нужен — меняем на монеты.
static func resolve(items: Array) -> Array:
	var out := []
	for it in items:
		if it["id"] == "flashlight_pro" and Game.flashlight_pro:
			out.append({"id": "money", "amount": 45})
		else:
			out.append(it)
	return out
