# Звук LIMINAL, вторая версия — авторы и лицензии

Все файлы в `assets/audio/v2/` сделаны 18 декабря 2026 для этой игры (RINOX STUDIO).

**Лицензия всех файлов из `assets/audio/v2/`: CC0 1.0** (общественное достояние). Их можно
использовать в коммерческой игре без указания авторства. Указывать Kenney — по желанию, но вежливо.

Как они сделаны:
- **Синтез с нуля** — сгенерированы кодом на Python (numpy, scipy): шум, фильтры, резонаторы,
  синтетическая реверберация. Исходники генераторов: `tools/sound_synth/` (можно пересобрать).
- **Сведено из Kenney** — взяты короткие звуки из бесплатных паков Kenney (CC0 1.0,
  https://kenney.nl, лицензия: https://creativecommons.org/publicdomain/zero/1.0/),
  затем смешаны, сдвинуты по высоте, отфильтрованы и пропущены через реверберацию.
  Сайт kenney.nl из облака недоступен, поэтому файлы скачаны с публичных зеркал на GitHub
  (точный адрес каждого исходного файла — в `tools/sound_synth/kenney_sources.txt`).

Использованные паки Kenney (CC0):
- Kenney Impact Sounds — 65 исходных звуков
- Kenney Interface Sounds — 24 исходных звуков
- Kenney RPG Audio — 22 исходных звуков

Звуки из ElevenLabs, которые уже были в игре (`assets/audio/sfx/el_*.ogg`), не копировались:
Sfx подмешивает их как ещё один вариант некоторых событий (список — `SoundBank.EXTRA_VARIANTS`).
Их условия описаны в общем CREDITS.md игры.

## Все файлы

| Файл | Что это | Сек | | Откуда |
|---|---|---|---|---|
| ambience/drips_loop.ogg | Water dripping into a puddle (3D loop) | 45.0 | петля | синтез с нуля (numpy/scipy), без чужих записей |
| ambience/electrical_box_loop.ogg | Electrical box buzz (3D loop) | 45.0 | петля | синтез с нуля (numpy/scipy), без чужих записей |
| ambience/power_off_bed.ogg | Lights off: dead quiet room tone, faint ear-ringing | 45.0 | петля | синтез с нуля (numpy/scipy), без чужих записей |
| ambience/shop_bed.ogg | Shop: warm quiet hum, old refrigerator | 45.0 | петля | синтез с нуля (numpy/scipy), без чужих записей |
| ambience/tube_flicker_loop.ogg | Faulty fluorescent tube sputter (3D loop) | 45.0 | петля | синтез с нуля (numpy/scipy), без чужих записей |
| ambience/wardrobe_bed.ogg | Inside a wardrobe: muffled close air | 45.0 | петля | синтез с нуля (numpy/scipy), без чужих записей |
| ambience/z0_office_bed.ogg | Zone 1 offices: fluorescent hum + air conditioning + room tone | 45.0 | петля | синтез с нуля (numpy/scipy), без чужих записей |
| ambience/z1_warehouse_bed.ogg | Zone 2 warehouse: huge empty space, low wind, far rumble | 45.0 | петля | синтез с нуля (numpy/scipy), без чужих записей |
| ambience/z2_hotel_bed.ogg | Zone 3 hotel: muffled heavy room, old radiator hum, carpeted | 45.0 | петля | синтез с нуля (numpy/scipy), без чужих записей |
| ambience/z3_hospital_bed.ogg | Zone 4 hospital: bright tube hum, electronic whine, ventilation | 45.0 | петля | синтез с нуля (numpy/scipy), без чужих записей |
| ambience/z4_depth_bed.ogg | Zone 5 depth: sub drone, cave wind, far drips | 45.0 | петля | синтез с нуля (numpy/scipy), без чужих записей |
| footsteps/carpet_crouch_1.ogg | footstep carpet crouch | 0.1 |  | сведено из Kenney (CC0): footstep_carpet_001 + обработка и синтез |
| footsteps/carpet_crouch_2.ogg | footstep carpet crouch | 0.2 |  | сведено из Kenney (CC0): footstep_carpet_000 + обработка и синтез |
| footsteps/carpet_crouch_3.ogg | footstep carpet crouch | 0.2 |  | сведено из Kenney (CC0): footstep_carpet_001 + обработка и синтез |
| footsteps/carpet_crouch_4.ogg | footstep carpet crouch | 0.1 |  | сведено из Kenney (CC0): footstep_carpet_003 + обработка и синтез |
| footsteps/carpet_land_1.ogg | footstep carpet land | 0.6 |  | сведено из Kenney (CC0): footstep_carpet_001, footstep_carpet_002, impactSoft_heavy_002 + обработка и синтез |
| footsteps/carpet_land_2.ogg | footstep carpet land | 0.6 |  | сведено из Kenney (CC0): footstep_carpet_003, footstep_carpet_004, impactSoft_heavy_002 + обработка и синтез |
| footsteps/carpet_run_1.ogg | footstep carpet run | 0.2 |  | сведено из Kenney (CC0): cloth3, footstep_carpet_001, footstep_carpet_004 + обработка и синтез |
| footsteps/carpet_run_2.ogg | footstep carpet run | 0.2 |  | сведено из Kenney (CC0): cloth3, footstep_carpet_000, footstep_carpet_002 + обработка и синтез |
| footsteps/carpet_run_3.ogg | footstep carpet run | 0.2 |  | сведено из Kenney (CC0): cloth3, footstep_carpet_001, footstep_carpet_002 + обработка и синтез |
| footsteps/carpet_run_4.ogg | footstep carpet run | 0.2 |  | сведено из Kenney (CC0): cloth2, footstep_carpet_003, footstep_carpet_004 + обработка и синтез |
| footsteps/carpet_run_5.ogg | footstep carpet run | 0.2 |  | сведено из Kenney (CC0): cloth2, footstep_carpet_001, footstep_carpet_003 + обработка и синтез |
| footsteps/carpet_walk_1.ogg | footstep carpet walk | 0.1 |  | сведено из Kenney (CC0): footstep_carpet_002 + обработка и синтез |
| footsteps/carpet_walk_2.ogg | footstep carpet walk | 0.1 |  | сведено из Kenney (CC0): footstep_carpet_004 + обработка и синтез |
| footsteps/carpet_walk_3.ogg | footstep carpet walk | 0.1 |  | сведено из Kenney (CC0): footstep_carpet_004 + обработка и синтез |
| footsteps/carpet_walk_4.ogg | footstep carpet walk | 0.1 |  | сведено из Kenney (CC0): footstep_carpet_003 + обработка и синтез |
| footsteps/carpet_walk_5.ogg | footstep carpet walk | 0.1 |  | сведено из Kenney (CC0): footstep_carpet_003 + обработка и синтез |
| footsteps/carpet_walk_6.ogg | footstep carpet walk | 0.2 |  | сведено из Kenney (CC0): footstep_carpet_002 + обработка и синтез |
| footsteps/concrete_crouch_1.ogg | footstep concrete crouch | 0.1 |  | сведено из Kenney (CC0): footstep_concrete_004 + обработка и синтез |
| footsteps/concrete_crouch_2.ogg | footstep concrete crouch | 0.1 |  | сведено из Kenney (CC0): footstep_concrete_002 + обработка и синтез |
| footsteps/concrete_crouch_3.ogg | footstep concrete crouch | 0.1 |  | сведено из Kenney (CC0): footstep_concrete_000 + обработка и синтез |
| footsteps/concrete_crouch_4.ogg | footstep concrete crouch | 0.1 |  | сведено из Kenney (CC0): footstep_concrete_002 + обработка и синтез |
| footsteps/concrete_land_1.ogg | footstep concrete land | 0.6 |  | сведено из Kenney (CC0): footstep_concrete_000, footstep_concrete_001, impactSoft_heavy_002 + обработка и синтез |
| footsteps/concrete_land_2.ogg | footstep concrete land | 0.5 |  | сведено из Kenney (CC0): footstep_concrete_000, impactSoft_heavy_000 + обработка и синтез |
| footsteps/concrete_run_1.ogg | footstep concrete run | 0.2 |  | сведено из Kenney (CC0): cloth1, footstep_concrete_000, footstep_concrete_002 + обработка и синтез |
| footsteps/concrete_run_2.ogg | footstep concrete run | 0.2 |  | сведено из Kenney (CC0): cloth3, footstep_concrete_000, footstep_concrete_003 + обработка и синтез |
| footsteps/concrete_run_3.ogg | footstep concrete run | 0.2 |  | сведено из Kenney (CC0): cloth1, footstep_concrete_002 + обработка и синтез |
| footsteps/concrete_run_4.ogg | footstep concrete run | 0.2 |  | сведено из Kenney (CC0): cloth4, footstep_concrete_003 + обработка и синтез |
| footsteps/concrete_run_5.ogg | footstep concrete run | 0.2 |  | сведено из Kenney (CC0): cloth3, footstep_concrete_002, footstep_concrete_003 + обработка и синтез |
| footsteps/concrete_walk_1.ogg | footstep concrete walk | 0.1 |  | сведено из Kenney (CC0): footstep_concrete_000 + обработка и синтез |
| footsteps/concrete_walk_2.ogg | footstep concrete walk | 0.1 |  | сведено из Kenney (CC0): footstep_concrete_004 + обработка и синтез |
| footsteps/concrete_walk_3.ogg | footstep concrete walk | 0.1 |  | сведено из Kenney (CC0): footstep_concrete_003 + обработка и синтез |
| footsteps/concrete_walk_4.ogg | footstep concrete walk | 0.1 |  | сведено из Kenney (CC0): footstep_concrete_003 + обработка и синтез |
| footsteps/concrete_walk_5.ogg | footstep concrete walk | 0.1 |  | сведено из Kenney (CC0): footstep_concrete_001 + обработка и синтез |
| footsteps/concrete_walk_6.ogg | footstep concrete walk | 0.1 |  | сведено из Kenney (CC0): footstep_concrete_000 + обработка и синтез |
| footsteps/metal_crouch_1.ogg | footstep metal crouch | 0.6 |  | сведено из Kenney (CC0): footstep_concrete_000, impactMetal_light_004, impactPlate_light_000 + обработка и синтез |
| footsteps/metal_crouch_2.ogg | footstep metal crouch | 0.7 |  | сведено из Kenney (CC0): footstep_concrete_000, impactMetal_light_001, impactPlate_light_004 + обработка и синтез |
| footsteps/metal_crouch_3.ogg | footstep metal crouch | 0.7 |  | сведено из Kenney (CC0): footstep_concrete_004, impactMetal_light_000, impactPlate_light_001 + обработка и синтез |
| footsteps/metal_crouch_4.ogg | footstep metal crouch | 0.6 |  | сведено из Kenney (CC0): footstep_concrete_002, impactMetal_light_001, impactPlate_light_000 + обработка и синтез |
| footsteps/metal_land_1.ogg | footstep metal land | 0.9 |  | сведено из Kenney (CC0): footstep_concrete_002, footstep_concrete_004, impactMetal_light_001, impactMetal_light_002, impactPlate_light_004, impactSoft_heavy_001 + обработка и синтез |
| footsteps/metal_land_2.ogg | footstep metal land | 0.7 |  | сведено из Kenney (CC0): footstep_concrete_001, footstep_concrete_002, impactMetal_light_003, impactMetal_light_004, impactPlate_light_000, impactPlate_light_001, impactSoft_heavy_004 + обработка и синтез |
| footsteps/metal_run_1.ogg | footstep metal run | 0.7 |  | сведено из Kenney (CC0): cloth4, footstep_concrete_001, footstep_concrete_002, impactMetal_light_002, impactMetal_light_004, impactPlate_light_002, impactPlate_light_004 + обработка и синтез |
| footsteps/metal_run_2.ogg | footstep metal run | 0.7 |  | сведено из Kenney (CC0): cloth2, footstep_concrete_002, footstep_concrete_003, impactMetal_light_001, impactMetal_light_004, impactPlate_light_001, impactPlate_light_002 + обработка и синтез |
| footsteps/metal_run_3.ogg | footstep metal run | 0.7 |  | сведено из Kenney (CC0): cloth1, footstep_concrete_000, footstep_concrete_001, impactMetal_light_000, impactMetal_light_001, impactPlate_light_004 + обработка и синтез |
| footsteps/metal_run_4.ogg | footstep metal run | 0.7 |  | сведено из Kenney (CC0): cloth4, footstep_concrete_000, impactMetal_light_001, impactMetal_light_002, impactPlate_light_001, impactPlate_light_003 + обработка и синтез |
| footsteps/metal_run_5.ogg | footstep metal run | 0.7 |  | сведено из Kenney (CC0): cloth4, footstep_concrete_000, footstep_concrete_001, impactMetal_light_000, impactPlate_light_000, impactPlate_light_004 + обработка и синтез |
| footsteps/metal_walk_1.ogg | footstep metal walk | 0.7 |  | сведено из Kenney (CC0): footstep_concrete_004, impactMetal_light_003, impactPlate_light_000 + обработка и синтез |
| footsteps/metal_walk_2.ogg | footstep metal walk | 0.6 |  | сведено из Kenney (CC0): footstep_concrete_000, impactMetal_light_002, impactPlate_light_002 + обработка и синтез |
| footsteps/metal_walk_3.ogg | footstep metal walk | 0.6 |  | сведено из Kenney (CC0): footstep_concrete_000, impactMetal_light_004, impactPlate_light_000 + обработка и синтез |
| footsteps/metal_walk_4.ogg | footstep metal walk | 0.7 |  | сведено из Kenney (CC0): footstep_concrete_003, impactMetal_light_000, impactPlate_light_004 + обработка и синтез |
| footsteps/metal_walk_5.ogg | footstep metal walk | 0.6 |  | сведено из Kenney (CC0): footstep_concrete_004, impactMetal_light_001, impactPlate_light_004 + обработка и синтез |
| footsteps/metal_walk_6.ogg | footstep metal walk | 0.6 |  | сведено из Kenney (CC0): footstep_concrete_000, impactMetal_light_001, impactPlate_light_002 + обработка и синтез |
| footsteps/tile_crouch_1.ogg | footstep tile crouch | 0.2 |  | сведено из Kenney (CC0): footstep_concrete_004 + обработка и синтез |
| footsteps/tile_crouch_2.ogg | footstep tile crouch | 0.2 |  | сведено из Kenney (CC0): footstep_concrete_004 + обработка и синтез |
| footsteps/tile_crouch_3.ogg | footstep tile crouch | 0.2 |  | сведено из Kenney (CC0): footstep_concrete_004 + обработка и синтез |
| footsteps/tile_crouch_4.ogg | footstep tile crouch | 0.2 |  | сведено из Kenney (CC0): footstep_concrete_002 + обработка и синтез |
| footsteps/tile_land_1.ogg | footstep tile land | 0.5 |  | сведено из Kenney (CC0): footstep_concrete_000, footstep_concrete_002, impactSoft_heavy_000 + обработка и синтез |
| footsteps/tile_land_2.ogg | footstep tile land | 0.6 |  | сведено из Kenney (CC0): footstep_concrete_001, footstep_concrete_002, impactSoft_heavy_002 + обработка и синтез |
| footsteps/tile_run_1.ogg | footstep tile run | 0.2 |  | сведено из Kenney (CC0): cloth3, footstep_concrete_001, footstep_concrete_003 + обработка и синтез |
| footsteps/tile_run_2.ogg | footstep tile run | 0.2 |  | сведено из Kenney (CC0): cloth4, footstep_concrete_004 + обработка и синтез |
| footsteps/tile_run_3.ogg | footstep tile run | 0.2 |  | сведено из Kenney (CC0): cloth1, footstep_concrete_001, footstep_concrete_002 + обработка и синтез |
| footsteps/tile_run_4.ogg | footstep tile run | 0.2 |  | сведено из Kenney (CC0): cloth2, footstep_concrete_002 + обработка и синтез |
| footsteps/tile_run_5.ogg | footstep tile run | 0.2 |  | сведено из Kenney (CC0): cloth3, footstep_concrete_001, footstep_concrete_002 + обработка и синтез |
| footsteps/tile_walk_1.ogg | footstep tile walk | 0.2 |  | сведено из Kenney (CC0): footstep_concrete_001 + обработка и синтез |
| footsteps/tile_walk_2.ogg | footstep tile walk | 0.2 |  | сведено из Kenney (CC0): footstep_concrete_002 + обработка и синтез |
| footsteps/tile_walk_3.ogg | footstep tile walk | 0.2 |  | сведено из Kenney (CC0): footstep_concrete_004 + обработка и синтез |
| footsteps/tile_walk_4.ogg | footstep tile walk | 0.2 |  | сведено из Kenney (CC0): footstep_concrete_001 + обработка и синтез |
| footsteps/tile_walk_5.ogg | footstep tile walk | 0.2 |  | сведено из Kenney (CC0): footstep_concrete_002 + обработка и синтез |
| footsteps/tile_walk_6.ogg | footstep tile walk | 0.2 |  | сведено из Kenney (CC0): footstep_concrete_000 + обработка и синтез |
| footsteps/water_crouch_1.ogg | footstep water crouch | 0.4 |  | сведено из Kenney (CC0): footstep_concrete_000 + обработка и синтез |
| footsteps/water_crouch_2.ogg | footstep water crouch | 0.4 |  | сведено из Kenney (CC0): footstep_concrete_000 + обработка и синтез |
| footsteps/water_crouch_3.ogg | footstep water crouch | 0.4 |  | сведено из Kenney (CC0): footstep_concrete_004 + обработка и синтез |
| footsteps/water_crouch_4.ogg | footstep water crouch | 0.4 |  | сведено из Kenney (CC0): footstep_concrete_003 + обработка и синтез |
| footsteps/water_land_1.ogg | footstep water land | 0.7 |  | сведено из Kenney (CC0): footstep_concrete_001, footstep_concrete_003, impactSoft_heavy_004 + обработка и синтез |
| footsteps/water_land_2.ogg | footstep water land | 0.8 |  | сведено из Kenney (CC0): footstep_concrete_003, impactSoft_heavy_004 + обработка и синтез |
| footsteps/water_run_1.ogg | footstep water run | 0.6 |  | сведено из Kenney (CC0): cloth2, footstep_concrete_001, footstep_concrete_002 + обработка и синтез |
| footsteps/water_run_2.ogg | footstep water run | 0.6 |  | сведено из Kenney (CC0): cloth4, footstep_concrete_000, footstep_concrete_003 + обработка и синтез |
| footsteps/water_run_3.ogg | footstep water run | 0.6 |  | сведено из Kenney (CC0): cloth2, footstep_concrete_001, footstep_concrete_003 + обработка и синтез |
| footsteps/water_run_4.ogg | footstep water run | 0.6 |  | сведено из Kenney (CC0): cloth4, footstep_concrete_000, footstep_concrete_001 + обработка и синтез |
| footsteps/water_run_5.ogg | footstep water run | 0.6 |  | сведено из Kenney (CC0): cloth1, footstep_concrete_001, footstep_concrete_003 + обработка и синтез |
| footsteps/water_walk_1.ogg | footstep water walk | 0.4 |  | сведено из Kenney (CC0): footstep_concrete_000 + обработка и синтез |
| footsteps/water_walk_2.ogg | footstep water walk | 0.4 |  | сведено из Kenney (CC0): footstep_concrete_003 + обработка и синтез |
| footsteps/water_walk_3.ogg | footstep water walk | 0.4 |  | сведено из Kenney (CC0): footstep_concrete_001 + обработка и синтез |
| footsteps/water_walk_4.ogg | footstep water walk | 0.4 |  | сведено из Kenney (CC0): footstep_concrete_000 + обработка и синтез |
| footsteps/water_walk_5.ogg | footstep water walk | 0.4 |  | сведено из Kenney (CC0): footstep_concrete_004 + обработка и синтез |
| footsteps/water_walk_6.ogg | footstep water walk | 0.4 |  | сведено из Kenney (CC0): footstep_concrete_001 + обработка и синтез |
| footsteps/wood_crouch_1.ogg | footstep wood crouch | 0.3 |  | сведено из Kenney (CC0): footstep_wood_004 + обработка и синтез |
| footsteps/wood_crouch_2.ogg | footstep wood crouch | 0.3 |  | сведено из Kenney (CC0): footstep_wood_003 + обработка и синтез |
| footsteps/wood_crouch_3.ogg | footstep wood crouch | 0.2 |  | сведено из Kenney (CC0): footstep_wood_004 + обработка и синтез |
| footsteps/wood_crouch_4.ogg | footstep wood crouch | 0.3 |  | сведено из Kenney (CC0): footstep_wood_003 + обработка и синтез |
| footsteps/wood_land_1.ogg | footstep wood land | 0.5 |  | сведено из Kenney (CC0): footstep_wood_000, impactSoft_heavy_003 + обработка и синтез |
| footsteps/wood_land_2.ogg | footstep wood land | 0.6 |  | сведено из Kenney (CC0): footstep_wood_002, impactSoft_heavy_001 + обработка и синтез |
| footsteps/wood_run_1.ogg | footstep wood run | 0.3 |  | сведено из Kenney (CC0): cloth2, footstep_wood_001, footstep_wood_004 + обработка и синтез |
| footsteps/wood_run_2.ogg | footstep wood run | 0.3 |  | сведено из Kenney (CC0): cloth2, footstep_wood_001, footstep_wood_002 + обработка и синтез |
| footsteps/wood_run_3.ogg | footstep wood run | 0.3 |  | сведено из Kenney (CC0): cloth4, footstep_wood_001, footstep_wood_002 + обработка и синтез |
| footsteps/wood_run_4.ogg | footstep wood run | 0.3 |  | сведено из Kenney (CC0): cloth2, footstep_wood_000, footstep_wood_004 + обработка и синтез |
| footsteps/wood_run_5.ogg | footstep wood run | 0.3 |  | сведено из Kenney (CC0): cloth2, footstep_wood_003, footstep_wood_004 + обработка и синтез |
| footsteps/wood_walk_1.ogg | footstep wood walk | 0.3 |  | сведено из Kenney (CC0): footstep_wood_004 + обработка и синтез |
| footsteps/wood_walk_2.ogg | footstep wood walk | 0.3 |  | сведено из Kenney (CC0): footstep_wood_003 + обработка и синтез |
| footsteps/wood_walk_3.ogg | footstep wood walk | 0.3 |  | сведено из Kenney (CC0): footstep_wood_001 + обработка и синтез |
| footsteps/wood_walk_4.ogg | footstep wood walk | 0.3 |  | сведено из Kenney (CC0): footstep_wood_003 + обработка и синтез |
| footsteps/wood_walk_5.ogg | footstep wood walk | 0.2 |  | сведено из Kenney (CC0): footstep_wood_002 + обработка и синтез |
| footsteps/wood_walk_6.ogg | footstep wood walk | 0.2 |  | сведено из Kenney (CC0): footstep_wood_002 + обработка и синтез |
| items/battery_insert_1.ogg | flashlight cap off, battery in, cap snaps on | 0.4 |  | синтез с нуля (numpy/scipy), без чужих записей |
| items/battery_insert_2.ogg | flashlight cap off, battery in, cap snaps on | 0.4 |  | синтез с нуля (numpy/scipy), без чужих записей |
| items/battery_pickup_1.ogg | battery picked up | 0.2 |  | сведено из Kenney (CC0): handleSmallLeather + обработка и синтез |
| items/battery_pickup_2.ogg | battery picked up | 0.2 |  | сведено из Kenney (CC0): handleSmallLeather + обработка и синтез |
| items/cash_pickup_1.ogg | paper money taken | 0.5 |  | сведено из Kenney (CC0): bookFlip2, cloth1 + обработка и синтез |
| items/cash_pickup_2.ogg | paper money taken | 0.3 |  | сведено из Kenney (CC0): bookFlip3, cloth2 + обработка и синтез |
| items/chest_close_1.ogg | chest lid drops shut | 0.8 |  | сведено из Kenney (CC0): creak3, impactPlank_medium_002, impactWood_heavy_003 + обработка и синтез |
| items/chest_close_2.ogg | chest lid drops shut | 0.9 |  | сведено из Kenney (CC0): creak2, impactPlank_medium_004, impactWood_heavy_003 + обработка и синтез |
| items/chest_locked_1.ogg | padlocked chest rattles | 0.8 |  | сведено из Kenney (CC0): impactMetal_light_001, impactMetal_light_003, impactWood_medium_000, impactWood_medium_001, impactWood_medium_002, metalLatch + обработка и синтез |
| items/chest_locked_2.ogg | padlocked chest rattles | 0.9 |  | сведено из Kenney (CC0): impactMetal_light_000, impactMetal_light_001, impactMetal_light_004, impactWood_medium_000, impactWood_medium_001, impactWood_medium_004, metalLatch + обработка и синтез |
| items/chest_open_1.ogg | wooden chest lid opens on old hinges | 1.9 |  | сведено из Kenney (CC0): creak3, doorOpen_2, impactWood_heavy_001, metalLatch + обработка и синтез |
| items/chest_open_2.ogg | wooden chest lid opens on old hinges | 1.9 |  | сведено из Kenney (CC0): creak1, doorOpen_2, impactWood_heavy_001, metalLatch + обработка и синтез |
| items/chest_open_locked.ogg | locked chest finally opens: heavy lid, low thump, faint glint | 2.5 |  | сведено из Kenney (CC0): creak2, doorOpen_2, impactWood_heavy_001 + обработка и синтез |
| items/chest_unlock.ogg | heavy padlock springs open | 0.7 |  | сведено из Kenney (CC0): metalClick, metalLatch + обработка и синтез |
| items/coin_drop_1.ogg | coin drops and spins on the floor | 0.9 |  | синтез с нуля (numpy/scipy), без чужих записей |
| items/coin_drop_2.ogg | coin drops and spins on the floor | 0.9 |  | синтез с нуля (numpy/scipy), без чужих записей |
| items/coin_pickup_1.ogg | coins scooped up | 0.8 |  | сведено из Kenney (CC0): handleCoins + обработка и синтез |
| items/coin_pickup_2.ogg | coins scooped up | 0.3 |  | сведено из Kenney (CC0): handleCoins2 + обработка и синтез |
| items/coin_pickup_3.ogg | coins scooped up | 0.8 |  | сведено из Kenney (CC0): handleCoins + обработка и синтез |
| items/drawer_close_1.ogg | drawer pushed shut | 0.5 |  | сведено из Kenney (CC0): impactWood_medium_002 + обработка и синтез |
| items/drawer_close_2.ogg | drawer pushed shut | 0.6 |  | сведено из Kenney (CC0): impactWood_medium_001 + обработка и синтез |
| items/drawer_close_3.ogg | drawer pushed shut | 0.6 |  | сведено из Kenney (CC0): impactWood_medium_004 + обработка и синтез |
| items/drawer_locked_1.ogg | locked drawer rattles | 0.6 |  | сведено из Kenney (CC0): impactWood_light_001, impactWood_light_003, impactWood_light_004, metalLatch + обработка и синтез |
| items/drawer_locked_2.ogg | locked drawer rattles | 0.6 |  | сведено из Kenney (CC0): impactWood_light_000, impactWood_light_003, impactWood_light_004, metalLatch + обработка и синтез |
| items/drawer_open_1.ogg | drawer slides open | 0.6 |  | сведено из Kenney (CC0): handleSmallLeather, impactWood_light_002 + обработка и синтез |
| items/drawer_open_2.ogg | drawer slides open | 0.6 |  | сведено из Kenney (CC0): handleSmallLeather2, impactWood_light_000 + обработка и синтез |
| items/drawer_open_3.ogg | drawer slides open | 0.6 |  | сведено из Kenney (CC0): handleSmallLeather, impactWood_light_000 + обработка и синтез |
| items/drawer_rummage_1.ogg | hand rummaging inside a drawer | 0.7 |  | сведено из Kenney (CC0): bookFlip3, cloth3 + обработка и синтез |
| items/drawer_rummage_2.ogg | hand rummaging inside a drawer | 0.7 |  | сведено из Kenney (CC0): bookFlip3, cloth1 + обработка и синтез |
| items/flashlight_dead.ogg | battery runs out: click and dying whine | 0.6 |  | синтез с нуля (numpy/scipy), без чужих записей |
| items/flashlight_flicker.ogg | loose contact crackle when the beam flickers | 0.5 |  | синтез с нуля (numpy/scipy), без чужих записей |
| items/flashlight_off_1.ogg | flashlight switch off (lower) | 0.1 |  | синтез с нуля (numpy/scipy), без чужих записей |
| items/flashlight_off_2.ogg | flashlight switch off (lower) | 0.1 |  | синтез с нуля (numpy/scipy), без чужих записей |
| items/flashlight_on_1.ogg | flashlight switch on | 0.1 |  | синтез с нуля (numpy/scipy), без чужих записей |
| items/flashlight_on_2.ogg | flashlight switch on | 0.1 |  | синтез с нуля (numpy/scipy), без чужих записей |
| items/gate_chain_loop.ogg | chain + gear rattle while bars rise (loop) | 3.6 | петля | сведено из Kenney (CC0): impactMetal_light_000, impactMetal_light_001, impactMetal_light_002, impactMetal_light_003, impactMetal_light_004 + обработка и синтез |
| items/gate_stop.ogg | bars slam into the top of the frame | 1.8 |  | сведено из Kenney (CC0): impactMetal_heavy_000, impactPlate_heavy_001 + обработка и синтез |
| items/item_drop_1.ogg | item dropped | 0.3 |  | сведено из Kenney (CC0): dropLeather, impactWood_light_001 + обработка и синтез |
| items/item_drop_2.ogg | item dropped | 0.3 |  | сведено из Kenney (CC0): dropLeather, impactWood_light_000 + обработка и синтез |
| items/item_equip_1.ogg | switch to item in hotbar | 0.2 |  | сведено из Kenney (CC0): beltHandle1 + обработка и синтез |
| items/item_equip_2.ogg | switch to item in hotbar | 0.4 |  | сведено из Kenney (CC0): beltHandle2 + обработка и синтез |
| items/item_pickup_1.ogg | item picked up | 0.3 |  | сведено из Kenney (CC0): cloth4, handleSmallLeather + обработка и синтез |
| items/item_pickup_2.ogg | item picked up | 0.3 |  | сведено из Kenney (CC0): cloth2, handleSmallLeather2 + обработка и синтез |
| items/item_pickup_3.ogg | item picked up | 0.3 |  | сведено из Kenney (CC0): cloth2, handleSmallLeather + обработка и синтез |
| items/key_insert.ogg | key slides into a lock | 0.4 |  | синтез с нуля (numpy/scipy), без чужих записей |
| items/key_pickup_1.ogg | ring of keys picked up | 0.7 |  | синтез с нуля (numpy/scipy), без чужих записей |
| items/key_pickup_2.ogg | ring of keys picked up | 0.6 |  | синтез с нуля (numpy/scipy), без чужих записей |
| items/key_turn.ogg | key turns, bolt slides | 0.4 |  | сведено из Kenney (CC0): metalClick + обработка и синтез |
| items/lever_pull_1.ogg | heavy ratchet lever thrown | 0.8 |  | сведено из Kenney (CC0): impactMetal_heavy_000, impactMetal_medium_000, metalLatch + обработка и синтез |
| items/lever_pull_2.ogg | heavy ratchet lever thrown | 0.9 |  | сведено из Kenney (CC0): impactMetal_heavy_001, impactMetal_medium_002, metalLatch + обработка и синтез |
| items/lever_stuck.ogg | lever jams, will not move | 0.7 |  | сведено из Kenney (CC0): impactMetal_light_003, impactMetal_medium_001, metalLatch + обработка и синтез |
| items/lock_open.ogg | lock gives way | 0.5 |  | сведено из Kenney (CC0): metalClick, metalLatch + обработка и синтез |
| items/loot_reveal_common.ogg | rummage, common loot | 0.4 |  | сведено из Kenney (CC0): cloth2 + обработка и синтез |
| items/loot_reveal_rare.ogg | rare loot: low swell with a cold metallic shimmer | 2.7 |  | синтез с нуля (numpy/scipy), без чужих записей |
| items/note_pickup_1.ogg | paper note picked up | 0.7 |  | сведено из Kenney (CC0): bookFlip1, bookPlace1 + обработка и синтез |
| items/note_pickup_2.ogg | paper note picked up | 0.4 |  | сведено из Kenney (CC0): bookFlip2, bookPlace1 + обработка и синтез |
| items/note_read.ogg | unfold a note | 0.1 |  | сведено из Kenney (CC0): bookOpen + обработка и синтез |
| items/nvg_loop.ogg | night vision electronics whine (loop, keep quiet) | 5.5 | петля | синтез с нуля (numpy/scipy), без чужих записей |
| items/nvg_off.ogg | goggles off: whine falls, click | 0.6 |  | синтез с нуля (numpy/scipy), без чужих записей |
| items/nvg_on.ogg | goggles down: click and capacitor charge whine | 1.0 |  | сведено из Kenney (CC0): metalClick + обработка и синтез |
| items/pick_break.ogg | lockpick snaps, tip tinkles on the floor | 0.8 |  | синтез с нуля (numpy/scipy), без чужих записей |
| items/pick_insert_1.ogg | pick slides into the keyway | 0.3 |  | синтез с нуля (numpy/scipy), без чужих записей |
| items/pick_insert_2.ogg | pick slides into the keyway | 0.3 |  | синтез с нуля (numpy/scipy), без чужих записей |
| items/pick_set_1.ogg | pin sets with a crisp click | 0.3 |  | сведено из Kenney (CC0): metalClick + обработка и синтез |
| items/pick_set_2.ogg | pin sets with a crisp click | 0.3 |  | сведено из Kenney (CC0): metalClick + обработка и синтез |
| items/pick_set_3.ogg | pin sets with a crisp click | 0.3 |  | сведено из Kenney (CC0): metalClick + обработка и синтез |
| items/pick_slip_1.ogg | pick slips, pins drop | 0.4 |  | сведено из Kenney (CC0): metalClick + обработка и синтез |
| items/pick_slip_2.ogg | pick slips, pins drop | 0.4 |  | сведено из Kenney (CC0): metalClick + обработка и синтез |
| items/pick_tension_loop.ogg | metal tension scrape while picking (loop) | 3.5 | петля | синтез с нуля (numpy/scipy), без чужих записей |
| items/pick_tick_1.ogg | pin tapped | 0.1 |  | синтез с нуля (numpy/scipy), без чужих записей |
| items/pick_tick_2.ogg | pin tapped | 0.1 |  | синтез с нуля (numpy/scipy), без чужих записей |
| items/pick_tick_3.ogg | pin tapped | 0.1 |  | синтез с нуля (numpy/scipy), без чужих записей |
| items/pick_tick_4.ogg | pin tapped | 0.1 |  | синтез с нуля (numpy/scipy), без чужих записей |
| items/pills_open.ogg | child-proof cap pops off | 0.5 |  | синтез с нуля (numpy/scipy), без чужих записей |
| items/pills_shake_1.ogg | pill bottle shaken | 0.6 |  | синтез с нуля (numpy/scipy), без чужих записей |
| items/pills_shake_2.ogg | pill bottle shaken | 0.7 |  | синтез с нуля (numpy/scipy), без чужих записей |
| items/pills_swallow.ogg | dry swallow | 0.1 |  | синтез с нуля (numpy/scipy), без чужих записей |
| items/shop_bell.ogg | little bell over the shop door | 1.6 |  | синтез с нуля (numpy/scipy), без чужих записей |
| items/shop_coins_count.ogg | coins counted onto the counter | 0.7 |  | сведено из Kenney (CC0): handleCoins, handleCoins2 + обработка и синтез |
| items/shop_deny.ogg | not enough money: dull thud | 0.4 |  | синтез с нуля (numpy/scipy), без чужих записей |
| items/wardrobe_creak_1.ogg | small creak of the wardrobe while hiding | 1.1 |  | сведено из Kenney (CC0): creak1 + обработка и синтез |
| items/wardrobe_creak_2.ogg | small creak of the wardrobe while hiding | 0.5 |  | сведено из Kenney (CC0): creak3 + обработка и синтез |
| items/wardrobe_enter_1.ogg | climb into wardrobe: hinge creak, coats brush, door pulled to | 1.0 |  | сведено из Kenney (CC0): cloth4, creak3, impactSoft_medium_004, impactWood_medium_001 + обработка и синтез |
| items/wardrobe_enter_2.ogg | climb into wardrobe: hinge creak, coats brush, door pulled to | 1.0 |  | сведено из Kenney (CC0): cloth1, creak2, impactSoft_medium_003, impactWood_medium_003 + обработка и синтез |
| items/wardrobe_exit_1.ogg | push the wardrobe door open, step out | 1.0 |  | сведено из Kenney (CC0): cloth1, creak1, impactWood_light_003 + обработка и синтез |
| items/wardrobe_exit_2.ogg | push the wardrobe door open, step out | 0.8 |  | сведено из Kenney (CC0): cloth4, creak3, impactWood_light_003 + обработка и синтез |
| items/keeper_chuckle_1.ogg | Shopkeeper Otto: quiet chuckle | 1.25 | | синтез с нуля (numpy/scipy, `tools/audio/keeper_voice.py`), без чужих записей |
| items/keeper_chuckle_2.ogg | Shopkeeper Otto: quiet chuckle | 1.3 | | синтез с нуля (numpy/scipy, `tools/audio/keeper_voice.py`), без чужих записей |
| items/keeper_greet_1.ogg | Shopkeeper Otto: long 'ah…' greeting | 1.35 | | синтез с нуля (numpy/scipy, `tools/audio/keeper_voice.py`), без чужих записей |
| items/keeper_greet_2.ogg | Shopkeeper Otto: long 'ah…' greeting | 1.35 | | синтез с нуля (numpy/scipy, `tools/audio/keeper_voice.py`), без чужих записей |
| items/keeper_hum_1.ogg | Shopkeeper Otto: pleased 'mm-hm' | 1.01 | | синтез с нуля (numpy/scipy, `tools/audio/keeper_voice.py`), без чужих записей |
| items/keeper_hum_2.ogg | Shopkeeper Otto: pleased 'mm-hm' | 1.18 | | синтез с нуля (numpy/scipy, `tools/audio/keeper_voice.py`), без чужих записей |
| items/keeper_hum_3.ogg | Shopkeeper Otto: pleased 'mm-hm' | 1.4 | | синтез с нуля (numpy/scipy, `tools/audio/keeper_voice.py`), без чужих записей |
| items/keeper_tsk_1.ogg | Shopkeeper Otto: tongue click 'tsk-tsk', 'mm-mm' no | 1.4 | | синтез с нуля (numpy/scipy, `tools/audio/keeper_voice.py`), без чужих записей |
| items/keeper_tsk_2.ogg | Shopkeeper Otto: tongue click 'tsk-tsk', 'mm-mm' no | 1.2 | | синтез с нуля (numpy/scipy, `tools/audio/keeper_voice.py`), без чужих записей |
| oneshots/chain_rattle_1.ogg | ambience one-shot: chain_rattle | 4.2 |  | сведено из Kenney (CC0): impactMetal_light_000, impactMetal_light_001, impactMetal_light_002, impactMetal_light_003, impactMetal_light_004 + обработка и синтез |
| oneshots/chain_rattle_2.ogg | ambience one-shot: chain_rattle | 4.3 |  | сведено из Kenney (CC0): impactMetal_light_000, impactMetal_light_001, impactMetal_light_002, impactMetal_light_003, impactMetal_light_004 + обработка и синтез |
| oneshots/chain_rattle_3.ogg | ambience one-shot: chain_rattle | 4.3 |  | сведено из Kenney (CC0): impactMetal_light_000, impactMetal_light_001, impactMetal_light_002, impactMetal_light_003, impactMetal_light_004 + обработка и синтез |
| oneshots/deep_groan_1.ogg | ambience one-shot: deep_groan | 6.5 |  | синтез с нуля (numpy/scipy), без чужих записей |
| oneshots/deep_groan_2.ogg | ambience one-shot: deep_groan | 8.3 |  | синтез с нуля (numpy/scipy), без чужих записей |
| oneshots/deep_groan_3.ogg | ambience one-shot: deep_groan | 7.9 |  | синтез с нуля (numpy/scipy), без чужих записей |
| oneshots/deep_groan_4.ogg | ambience one-shot: deep_groan | 7.0 |  | синтез с нуля (numpy/scipy), без чужих записей |
| oneshots/distant_knock_1.ogg | ambience one-shot: distant_knock | 2.2 |  | сведено из Kenney (CC0): impactWood_heavy_001 + обработка и синтез |
| oneshots/distant_knock_2.ogg | ambience one-shot: distant_knock | 2.5 |  | сведено из Kenney (CC0): impactWood_heavy_004 + обработка и синтез |
| oneshots/distant_knock_3.ogg | ambience one-shot: distant_knock | 2.3 |  | сведено из Kenney (CC0): impactWood_heavy_002 + обработка и синтез |
| oneshots/distant_steps_1.ogg | ambience one-shot: distant_steps | 4.0 |  | сведено из Kenney (CC0): footstep_concrete_000, footstep_concrete_001, footstep_concrete_004 + обработка и синтез |
| oneshots/distant_steps_2.ogg | ambience one-shot: distant_steps | 5.6 |  | сведено из Kenney (CC0): footstep_concrete_001, footstep_concrete_002, footstep_concrete_003, footstep_concrete_004 + обработка и синтез |
| oneshots/distant_steps_3.ogg | ambience one-shot: distant_steps | 6.2 |  | сведено из Kenney (CC0): footstep_concrete_000, footstep_concrete_001, footstep_concrete_002, footstep_concrete_003 + обработка и синтез |
| oneshots/distant_thud_1.ogg | ambience one-shot: distant_thud | 4.2 |  | сведено из Kenney (CC0): impactPunch_medium_004, impactSoft_heavy_003 + обработка и синтез |
| oneshots/distant_thud_2.ogg | ambience one-shot: distant_thud | 4.0 |  | сведено из Kenney (CC0): impactPunch_medium_004, impactSoft_heavy_004 + обработка и синтез |
| oneshots/distant_thud_3.ogg | ambience one-shot: distant_thud | 4.3 |  | сведено из Kenney (CC0): impactPunch_medium_000, impactSoft_heavy_003 + обработка и синтез |
| oneshots/distant_thud_4.ogg | ambience one-shot: distant_thud | 4.2 |  | сведено из Kenney (CC0): impactPunch_medium_003, impactSoft_heavy_001 + обработка и синтез |
| oneshots/elevator_ding_1.ogg | ambience one-shot: elevator_ding | 4.6 |  | синтез с нуля (numpy/scipy), без чужих записей |
| oneshots/elevator_ding_2.ogg | ambience one-shot: elevator_ding | 4.6 |  | синтез с нуля (numpy/scipy), без чужих записей |
| oneshots/floor_creak_1.ogg | ambience one-shot: floor_creak | 1.2 |  | сведено из Kenney (CC0): creak1 + обработка и синтез |
| oneshots/floor_creak_2.ogg | ambience one-shot: floor_creak | 1.5 |  | сведено из Kenney (CC0): creak2 + обработка и синтез |
| oneshots/floor_creak_3.ogg | ambience one-shot: floor_creak | 1.3 |  | сведено из Kenney (CC0): creak1 + обработка и синтез |
| oneshots/gurney_squeak_1.ogg | ambience one-shot: gurney_squeak | 4.1 |  | синтез с нуля (numpy/scipy), без чужих записей |
| oneshots/gurney_squeak_2.ogg | ambience one-shot: gurney_squeak | 4.6 |  | синтез с нуля (numpy/scipy), без чужих записей |
| oneshots/gurney_squeak_3.ogg | ambience one-shot: gurney_squeak | 4.5 |  | синтез с нуля (numpy/scipy), без чужих записей |
| oneshots/light_buzz_1.ogg | ambience one-shot: light_buzz | 1.5 |  | синтез с нуля (numpy/scipy), без чужих записей |
| oneshots/light_buzz_2.ogg | ambience one-shot: light_buzz | 1.7 |  | синтез с нуля (numpy/scipy), без чужих записей |
| oneshots/light_buzz_3.ogg | ambience one-shot: light_buzz | 1.8 |  | синтез с нуля (numpy/scipy), без чужих записей |
| oneshots/light_buzz_4.ogg | ambience one-shot: light_buzz | 1.6 |  | синтез с нуля (numpy/scipy), без чужих записей |
| oneshots/metal_ping_1.ogg | ambience one-shot: metal_ping | 3.7 |  | синтез с нуля (numpy/scipy), без чужих записей |
| oneshots/metal_ping_2.ogg | ambience one-shot: metal_ping | 3.9 |  | синтез с нуля (numpy/scipy), без чужих записей |
| oneshots/metal_ping_3.ogg | ambience one-shot: metal_ping | 4.1 |  | синтез с нуля (numpy/scipy), без чужих записей |
| oneshots/monitor_beeps_1.ogg | ambience one-shot: monitor_beeps | 2.3 |  | синтез с нуля (numpy/scipy), без чужих записей |
| oneshots/monitor_beeps_2.ogg | ambience one-shot: monitor_beeps | 2.5 |  | синтез с нуля (numpy/scipy), без чужих записей |
| oneshots/monitor_beeps_3.ogg | ambience one-shot: monitor_beeps | 2.8 |  | синтез с нуля (numpy/scipy), без чужих записей |
| oneshots/music_box_far_1.ogg | ambience one-shot: music_box_far | 5.2 |  | синтез с нуля (numpy/scipy), без чужих записей |
| oneshots/music_box_far_2.ogg | ambience one-shot: music_box_far | 4.9 |  | синтез с нуля (numpy/scipy), без чужих записей |
| oneshots/music_box_far_3.ogg | ambience one-shot: music_box_far | 4.1 |  | синтез с нуля (numpy/scipy), без чужих записей |
| oneshots/pa_static_1.ogg | ambience one-shot: pa_static | 3.5 |  | синтез с нуля (numpy/scipy), без чужих записей |
| oneshots/pa_static_2.ogg | ambience one-shot: pa_static | 3.5 |  | синтез с нуля (numpy/scipy), без чужих записей |
| oneshots/pa_static_3.ogg | ambience one-shot: pa_static | 3.2 |  | синтез с нуля (numpy/scipy), без чужих записей |
| oneshots/pipe_groan_1.ogg | ambience one-shot: pipe_groan | 4.2 |  | синтез с нуля (numpy/scipy), без чужих записей |
| oneshots/pipe_groan_2.ogg | ambience one-shot: pipe_groan | 4.1 |  | синтез с нуля (numpy/scipy), без чужих записей |
| oneshots/pipe_groan_3.ogg | ambience one-shot: pipe_groan | 4.2 |  | синтез с нуля (numpy/scipy), без чужих записей |
| oneshots/pipe_groan_4.ogg | ambience one-shot: pipe_groan | 3.9 |  | синтез с нуля (numpy/scipy), без чужих записей |
| oneshots/pipe_knock_1.ogg | ambience one-shot: pipe_knock | 2.5 |  | синтез с нуля (numpy/scipy), без чужих записей |
| oneshots/pipe_knock_2.ogg | ambience one-shot: pipe_knock | 2.0 |  | синтез с нуля (numpy/scipy), без чужих записей |
| oneshots/pipe_knock_3.ogg | ambience one-shot: pipe_knock | 2.4 |  | синтез с нуля (numpy/scipy), без чужих записей |
| oneshots/pipe_knock_4.ogg | ambience one-shot: pipe_knock | 2.9 |  | синтез с нуля (numpy/scipy), без чужих записей |
| oneshots/pipe_knock_5.ogg | ambience one-shot: pipe_knock | 2.7 |  | синтез с нуля (numpy/scipy), без чужих записей |
| oneshots/power_down_1.ogg | ambience one-shot: power_down | 1.8 |  | сведено из Kenney (CC0): impactMetal_heavy_002 + обработка и синтез |
| oneshots/radiator_ticks_1.ogg | ambience one-shot: radiator_ticks | 2.2 |  | синтез с нуля (numpy/scipy), без чужих записей |
| oneshots/radiator_ticks_2.ogg | ambience one-shot: radiator_ticks | 3.1 |  | синтез с нуля (numpy/scipy), без чужих записей |
| oneshots/radiator_ticks_3.ogg | ambience one-shot: radiator_ticks | 3.3 |  | синтез с нуля (numpy/scipy), без чужих записей |
| oneshots/stone_fall_1.ogg | ambience one-shot: stone_fall | 4.8 |  | сведено из Kenney (CC0): impactMining_001, impactMining_003, impactMining_004 + обработка и синтез |
| oneshots/stone_fall_2.ogg | ambience one-shot: stone_fall | 4.8 |  | сведено из Kenney (CC0): impactMining_000, impactMining_002, impactMining_003, impactMining_004 + обработка и синтез |
| oneshots/stone_fall_3.ogg | ambience one-shot: stone_fall | 4.3 |  | сведено из Kenney (CC0): impactMining_001, impactMining_003, impactMining_004 + обработка и синтез |
| oneshots/vent_rattle_1.ogg | ambience one-shot: vent_rattle | 2.3 |  | сведено из Kenney (CC0): impactTin_medium_003 + обработка и синтез |
| oneshots/vent_rattle_2.ogg | ambience one-shot: vent_rattle | 2.1 |  | сведено из Kenney (CC0): impactTin_medium_003 + обработка и синтез |
| oneshots/vent_rattle_3.ogg | ambience one-shot: vent_rattle | 2.0 |  | сведено из Kenney (CC0): impactTin_medium_001 + обработка и синтез |
| oneshots/wind_gust_1.ogg | ambience one-shot: wind_gust | 7.6 |  | синтез с нуля (numpy/scipy), без чужих записей |
| oneshots/wind_gust_2.ogg | ambience one-shot: wind_gust | 8.3 |  | синтез с нуля (numpy/scipy), без чужих записей |
| oneshots/wind_gust_3.ogg | ambience one-shot: wind_gust | 6.2 |  | синтез с нуля (numpy/scipy), без чужих записей |
| ui/ui_back.ogg | back / cancel | 0.1 |  | сведено из Kenney (CC0): back_002 + обработка и синтез |
| ui/ui_buy.ogg | purchase confirmed | 0.8 |  | сведено из Kenney (CC0): confirmation_003, handleCoins + обработка и синтез |
| ui/ui_click_1.ogg | button pressed | 0.2 |  | сведено из Kenney (CC0): click_003, switch_004 + обработка и синтез |
| ui/ui_click_2.ogg | button pressed | 0.2 |  | сведено из Kenney (CC0): click_004, switch_005 + обработка и синтез |
| ui/ui_close.ogg | menu or panel closes | 0.3 |  | сведено из Kenney (CC0): close_002 + обработка и синтез |
| ui/ui_confirm.ogg | confirm | 0.5 |  | сведено из Kenney (CC0): confirmation_002 + обработка и синтез |
| ui/ui_door_number.ogg | door number shown on entering a room | 0.2 |  | сведено из Kenney (CC0): tick_004 + обработка и синтез |
| ui/ui_error.ogg | not allowed / not enough money | 0.2 |  | сведено из Kenney (CC0): click_005 + обработка и синтез |
| ui/ui_hotbar_1.ogg | scroll hotbar slot | 1.0 |  | сведено из Kenney (CC0): scroll_001 + обработка и синтез |
| ui/ui_hotbar_2.ogg | scroll hotbar slot | 1.0 |  | сведено из Kenney (CC0): scroll_002 + обработка и синтез |
| ui/ui_hotbar_3.ogg | scroll hotbar slot | 1.0 |  | сведено из Kenney (CC0): scroll_003 + обработка и синтез |
| ui/ui_hover_1.ogg | cursor moves onto a button | 0.0 |  | сведено из Kenney (CC0): tick_001 + обработка и синтез |
| ui/ui_hover_2.ogg | cursor moves onto a button | 0.0 |  | сведено из Kenney (CC0): tick_002 + обработка и синтез |
| ui/ui_hover_3.ogg | cursor moves onto a button | 0.1 |  | сведено из Kenney (CC0): tick_004 + обработка и синтез |
| ui/ui_inventory_full.ogg | no free slot | 0.3 |  | сведено из Kenney (CC0): error_004 + обработка и синтез |
| ui/ui_low_battery.ogg | flashlight battery low (two short beeps) | 0.3 |  | синтез с нуля (numpy/scipy), без чужих записей |
| ui/ui_notify.ogg | small popup (picked up an item) | 0.4 |  | сведено из Kenney (CC0): pluck_001 + обработка и синтез |
| ui/ui_objective.ogg | new objective appears | 1.1 |  | синтез с нуля (numpy/scipy), без чужих записей |
| ui/ui_open.ogg | menu or panel opens | 0.5 |  | сведено из Kenney (CC0): open_002 + обработка и синтез |
| ui/ui_pause_in.ogg | pause: world sound sinks | 0.4 |  | сведено из Kenney (CC0): close_003 + обработка и синтез |
| ui/ui_pause_out.ogg | unpause | 0.6 |  | сведено из Kenney (CC0): open_003 + обработка и синтез |
| ui/ui_save.ogg | progress saved | 0.7 |  | сведено из Kenney (CC0): click_002 + обработка и синтез |
| ui/ui_slider_1.ogg | slider step tick | 0.0 |  | сведено из Kenney (CC0): tick_002 + обработка и синтез |
| ui/ui_slider_2.ogg | slider step tick | 0.0 |  | сведено из Kenney (CC0): tick_004 + обработка и синтез |
| ui/ui_tab.ogg | switch tab | 0.2 |  | сведено из Kenney (CC0): switch_001 + обработка и синтез |
| ui/ui_toggle_off.ogg | checkbox off | 0.1 |  | сведено из Kenney (CC0): toggle_002 + обработка и синтез |
| ui/ui_toggle_on.ogg | checkbox on | 0.1 |  | сведено из Kenney (CC0): toggle_001 + обработка и синтез |
| ui/ui_type_1.ogg | typewriter tick for revealed text | 0.0 |  | синтез с нуля (numpy/scipy), без чужих записей |
| ui/ui_type_2.ogg | typewriter tick for revealed text | 0.0 |  | синтез с нуля (numpy/scipy), без чужих записей |
| ui/ui_type_3.ogg | typewriter tick for revealed text | 0.0 |  | синтез с нуля (numpy/scipy), без чужих записей |
| ui/ui_type_4.ogg | typewriter tick for revealed text | 0.0 |  | синтез с нуля (numpy/scipy), без чужих записей |
| ui/ui_zone_title.ogg | new zone title card: deep boom with tape warble | 4.9 |  | синтез с нуля (numpy/scipy), без чужих записей |
