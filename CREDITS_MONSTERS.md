# CREDITS — монстры, скримеры, боссы, катсцены (часть LIMINAL)

Всё в этой части сделано с нуля в облаке, без сторонних ассетов и без нейросетевых картинок.

## Рисунки монстров
- 8 существ (Сквозняк, Эхо, Ярость, Манекен, Жилец, Кукольник, Консьерж, Прореха) нарисованы слоями
  собственным «кистевым» движком на Python (numpy/OpenCV): мазки с нажимом, лепка объёма картой высот,
  освещение, штриховка, тушь, сухая кисть, зерно. Исходники: `tools/art/m_*.py`, `b_*.py`, `paint.py`, `kit.py`.
- Лавочник Отто (не монстр — хозяин лавки каждые 25 дверей) нарисован тем же движком: `tools/art/m_keeper.py`,
  анимации idle / nod / deny — в `tools/art/anim_specs.py` (запись "keeper"). Его голос («м-хм», смешок,
  «ц-ц») синтезирован с нуля: `tools/audio/keeper_voice.py`. Мебель лавки — Blender: `tools/blender/shop_models.py`.
- Лицензия: принадлежит проекту (RINOX STUDIO), без ограничений.

## Анимации и катсцены
- Cut-out риги и анимации собраны и отрендерены в Blender 5.3 (модуль bpy, Cycles): `tools/art/blender_anim.py`,
  `anim_specs.py`, файлы `*_rig.blend`.
- Катсцены — сцены Blender (Cycles): `tools/art/blender_cutscenes.py`, файлы `*.blend` в `tools/art/cutscenes/`.

## Звуки
- 26 звуков (`assets/audio/sfx/mon_*.ogg` и звук катсцен) синтезированы с нуля на numpy/scipy: `tools/art/synth.py`.
  Сэмплов из интернета нет, лицензия — CC0 / собственность проекта.
- В коде боссов дополнительно используются уже существующие в проекте звуки (`el_gate_rise`, `el_fuse_insert`,
  `el_pickup`, `el_drawer_locked`, `el_door_slam_distant`, `el_hurt`, `bong_001`, `forceField_001`) — их авторство
  уже указано в основном `CREDITS.md`.

## Инструменты
- Godot 4.8 (MIT), Blender 5.3 bpy (GPL — касается только инструмента, не результатов), numpy/scipy/OpenCV (BSD/Apache), ffmpeg (LGPL).
