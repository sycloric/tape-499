"""Модели лавки Отто (магазин каждые 25 дверей).
Запуск: cd tools/blender && /root/venv/bpy/bin/python shop_models.py ../../assets/models
Общие помощники (box, cyl, mat, export…) берём из models.py.
Перед моделью смотрит на -Y Blender (после экспорта это +Z в Godot).
Сторона продавца у прилавка — +Y Blender (−Z в Godot)."""
import math
import random
import sys
import os

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy  # noqa: E402
import models as M  # noqa: E402
from models import box, cyl, torus, sphere, join, reset, mat  # noqa: E402


def glass(name, color, alpha=0.45, rough=0.08, emit=None, emit_strength=0.0):
    m = mat(name, color, 0.0, rough, emit, emit_strength)
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Alpha"].default_value = alpha
    m.blend_method = "BLEND" if hasattr(m, "blend_method") else None
    return m


# ------------------------------------------------------------------ размеры
CW, CD, CH = 3.3, 0.7, 1.0          # прилавок: длина, глубина, высота
ITEM_X = (-1.05, 0.0, 1.05)          # места товаров на прилавке
SHELF_Y = 1.22                       # центр стеллажа (Blender +Y — к стене)
SHELF_D = 0.34
SHELF_W = 3.5
SHELF_H = 2.25
GATE_X = 1.72


def _materials():
    return {
        "wood": mat("Walnut", (0.20, 0.11, 0.06), 0.0, 0.45),
        "wood2": mat("WalnutDark", (0.10, 0.055, 0.03), 0.0, 0.35),
        "top": mat("Top", (0.07, 0.04, 0.025), 0.0, 0.25),
        "felt": mat("Felt", (0.04, 0.13, 0.08), 0.0, 0.95),
        "brass": mat("Brass", (0.80, 0.58, 0.26), 1.0, 0.28),
        "iron": mat("Iron", (0.10, 0.10, 0.11), 0.8, 0.5),
        "paper": mat("Paper", (0.80, 0.74, 0.60), 0.0, 0.85),
        "card": mat("Card", (0.45, 0.32, 0.18), 0.0, 0.8),
    }


def _counter(m):
    p = []
    p.append(box("body", (CW, CD, CH - 0.06), (0, 0, (CH - 0.06) / 2), m["wood"], bevel=0.008))
    p.append(box("top", (CW + 0.08, CD + 0.1, 0.06), (0, -0.02, CH - 0.03), m["top"], bevel=0.015, segs=3))
    p.append(box("topedge", (CW + 0.09, 0.025, 0.02), (0, -CD / 2 - 0.07, CH - 0.05), m["brass"], bevel=0.004))
    p.append(box("kick", (CW + 0.02, 0.06, 0.12), (0, -CD / 2 + 0.01, 0.06), m["wood2"], bevel=0.006))
    p.append(box("kickbrass", (CW + 0.02, 0.01, 0.02), (0, -CD / 2 - 0.022, 0.125), m["brass"], bevel=0.003))
    # филёнки спереди: рамки и вставки
    n = 4
    pw = (CW - 0.16) / n
    for i in range(n):
        x = -CW / 2 + 0.08 + pw * (i + 0.5)
        p.append(box("frame", (pw - 0.06, 0.02, CH - 0.36), (x, -CD / 2 - 0.008, 0.55), m["wood2"], bevel=0.006))
        p.append(box("inset", (pw - 0.16, 0.02, CH - 0.48), (x, -CD / 2 - 0.016, 0.55), m["wood"], bevel=0.01, segs=3))
    for x in (-CW / 2 + 0.03, CW / 2 - 0.03):
        p.append(box("pilaster", (0.07, 0.05, CH - 0.2), (x, -CD / 2 - 0.01, 0.52), m["wood2"], bevel=0.008))
    # сукно под товары
    for x in ITEM_X:
        p.append(box("felt", (0.42, 0.36, 0.006), (x, -0.08, CH + 0.003), m["felt"], bevel=0.002))
    return p


def _gates(m):
    """Низкие дверцы по краям — за прилавок не пройти."""
    p = []
    y0, y1 = CD / 2, SHELF_Y + SHELF_D / 2
    for sx in (-1, 1):
        x = sx * GATE_X
        p.append(box("gate", (0.05, y1 - y0, CH - 0.1), (x, (y0 + y1) / 2, (CH - 0.1) / 2), m["wood"], bevel=0.006))
        p.append(box("gatetop", (0.09, y1 - y0, 0.05), (x, (y0 + y1) / 2, CH - 0.075), m["top"], bevel=0.01))
        p.append(box("gatepost", (0.09, 0.09, CH + 0.02), (x, y0 + 0.04, (CH + 0.02) / 2), m["wood2"], bevel=0.01))
        p.append(sphere("knob", 0.05, (x, y0 + 0.04, CH + 0.06), m["brass"]))
    return p


def _shelves(m, rng):
    p = []
    y = SHELF_Y
    hw = SHELF_W / 2
    p.append(box("back", (SHELF_W, 0.03, SHELF_H), (0, y + SHELF_D / 2 - 0.015, SHELF_H / 2), m["wood2"], bevel=0.004))
    for x in (-hw, hw):
        p.append(box("side", (0.05, SHELF_D, SHELF_H), (x, y, SHELF_H / 2), m["wood"], bevel=0.006))
    p.append(box("cornice", (SHELF_W + 0.12, SHELF_D + 0.06, 0.07), (0, y - 0.02, SHELF_H + 0.035), m["wood2"], bevel=0.012))
    levels = [0.12, 0.62, 1.08, 1.52, 1.95]
    for z in levels:
        p.append(box("shelf", (SHELF_W - 0.04, SHELF_D, 0.035), (0, y, z), m["wood"], bevel=0.005))
        p.append(box("lip", (SHELF_W - 0.04, 0.012, 0.012), (0, y - SHELF_D / 2 + 0.006, z + 0.022), m["brass"], bevel=0.002))
    # хлам на полках
    pal = [(0.42, 0.18, 0.12), (0.18, 0.28, 0.22), (0.5, 0.42, 0.25), (0.2, 0.22, 0.32), (0.55, 0.5, 0.42),
           (0.32, 0.12, 0.2), (0.16, 0.16, 0.14)]
    mats = [mat("Junk%d" % i, c, 0.0, 0.7) for i, c in enumerate(pal)]
    jar = glass("JarGlass", (0.55, 0.62, 0.45), 0.5)
    amber = glass("AmberGlass", (0.55, 0.3, 0.08), 0.6)
    tin = mat("Tin", (0.55, 0.55, 0.52), 0.9, 0.35)
    for li, z in enumerate(levels[1:] + [SHELF_H + 0.07]):
        x = -hw + 0.12
        while x < hw - 0.15:
            kind = rng.choice(["books", "jar", "bottle", "box", "tin", "clock", "gap", "books", "jar", "radio", "candle"])
            zz = z + 0.018 if li < 4 else z
            if kind == "books":
                n = rng.randint(3, 7)
                for k in range(n):
                    h = rng.uniform(0.18, 0.28)
                    w = rng.uniform(0.03, 0.05)
                    tilt = math.radians(rng.uniform(-6, 6)) if k == n - 1 else 0
                    p.append(box("book", (w, rng.uniform(0.16, 0.22), h), (x + w / 2, y, zz + h / 2), rng.choice(mats), bevel=0.003, rot=(0, tilt, 0)))
                    x += w + 0.004
            elif kind == "jar":
                r = rng.uniform(0.045, 0.07)
                h = rng.uniform(0.12, 0.2)
                p.append(cyl("jar", r, h, (x + r, y - 0.02, zz + h / 2), jar, verts=16))
                p.append(cyl("lid", r * 1.02, 0.025, (x + r, y - 0.02, zz + h + 0.012), tin, verts=16))
                p.append(cyl("pickle", r * 0.7, h * 0.7, (x + r, y - 0.02, zz + h * 0.38), rng.choice(mats), verts=10))
                x += r * 2 + 0.03
            elif kind == "bottle":
                for k in range(rng.randint(1, 3)):
                    r = rng.uniform(0.025, 0.035)
                    h = rng.uniform(0.16, 0.26)
                    m2 = amber if rng.random() < 0.6 else jar
                    p.append(cyl("bottle", r, h * 0.7, (x + r, y - 0.03, zz + h * 0.35), m2, verts=12))
                    p.append(cyl("neck", r * 0.4, h * 0.3, (x + r, y - 0.03, zz + h * 0.85), m2, verts=10))
                    x += r * 2 + 0.02
            elif kind == "box":
                w = rng.uniform(0.14, 0.26)
                h = rng.uniform(0.08, 0.2)
                p.append(box("box", (w, rng.uniform(0.18, 0.26), h), (x + w / 2, y, zz + h / 2), m["card"], bevel=0.004))
                if rng.random() < 0.5:
                    h2 = rng.uniform(0.05, 0.1)
                    p.append(box("box", (w * 0.8, 0.16, h2), (x + w / 2, y, zz + h + h2 / 2), rng.choice(mats), bevel=0.004))
                x += w + 0.03
            elif kind == "tin":
                for k in range(rng.randint(1, 3)):
                    p.append(cyl("can", 0.04, 0.11, (x + 0.04, y - 0.02, zz + 0.055 + 0.112 * k), tin, verts=14))
                x += 0.11
            elif kind == "clock":
                p.append(box("clockbody", (0.2, 0.1, 0.22), (x + 0.1, y, zz + 0.11), m["wood2"], bevel=0.02, segs=3))
                p.append(cyl("clockface", 0.07, 0.012, (x + 0.1, y - 0.055, zz + 0.13), m["paper"], rot=(math.pi / 2, 0, 0)))
                p.append(torus("clockrim", 0.072, 0.008, (x + 0.1, y - 0.062, zz + 0.13), m["brass"], rot=(math.pi / 2, 0, 0)))
                x += 0.24
            elif kind == "radio":
                p.append(box("radio", (0.3, 0.16, 0.18), (x + 0.15, y, zz + 0.09), m["wood"], bevel=0.02, segs=3))
                p.append(box("grill", (0.14, 0.01, 0.1), (x + 0.1, y - 0.083, zz + 0.1), m["card"], bevel=0.003))
                p.append(cyl("knob", 0.022, 0.02, (x + 0.24, y - 0.085, zz + 0.1), m["brass"], rot=(math.pi / 2, 0, 0), verts=12))
                x += 0.34
            elif kind == "candle":
                p.append(cyl("holder", 0.05, 0.02, (x + 0.05, y - 0.03, zz + 0.01), m["brass"], verts=14))
                p.append(cyl("candle", 0.018, rng.uniform(0.08, 0.16), (x + 0.05, y - 0.03, zz + 0.07), mat("Wax", (0.85, 0.8, 0.66), 0, 0.6), verts=10))
                x += 0.12
            else:
                x += rng.uniform(0.06, 0.16)
    return p


def _sign(m):
    """Вывеска над стеллажом: доска в латунной рамке. Текст — Label3D в игре."""
    y = SHELF_Y - SHELF_D / 2 - 0.02
    p = [box("board", (2.7, 0.04, 0.5), (0, y, SHELF_H + 0.34), m["wood2"], bevel=0.01, segs=2)]
    for z in (SHELF_H + 0.09, SHELF_H + 0.59):
        p.append(box("rail", (2.74, 0.05, 0.025), (0, y - 0.005, z), m["brass"], bevel=0.004))
    for x in (-1.37, 1.37):
        p.append(box("rail", (0.025, 0.05, 0.52), (x, y - 0.005, SHELF_H + 0.34), m["brass"], bevel=0.004))
    return p


def shop_booth():
    reset()
    rng = random.Random(25)
    m = _materials()
    p = _counter(m) + _gates(m)
    join("Counter", p)
    join("Shelves", _shelves(m, rng) + _sign(m))
    M.export("shop_booth")


def shop_lamp():
    """Подвесная лампа: шнур, зелёный эмалированный абажур, лампочка. Начало — у потолка."""
    reset()
    enamel = mat("Enamel", (0.08, 0.26, 0.16), 0.2, 0.35)
    inside = mat("EnamelIn", (0.9, 0.85, 0.7), 0.0, 0.5)
    brass = mat("Brass", (0.80, 0.58, 0.26), 1.0, 0.28)
    cord = mat("Cord", (0.03, 0.03, 0.03), 0.0, 0.8)
    bulb = mat("Bulb", (1.0, 0.85, 0.55), 0.0, 0.3, emit=(1.0, 0.72, 0.38), emit_strength=6.0)
    L = 0.6
    p = [cyl("rose", 0.05, 0.03, (0, 0, -0.015), brass, verts=16),
         cyl("cord", 0.006, L, (0, 0, -L / 2), cord, verts=6),
         cyl("cap", 0.035, 0.06, (0, 0, -L - 0.02), brass, verts=16),
         cyl("shade", 0.2, 0.16, (0, 0, -L - 0.11), enamel, verts=28, r2=0.04),
         cyl("shadein", 0.19, 0.15, (0, 0, -L - 0.115), inside, verts=28, r2=0.035),
         torus("rim", 0.2, 0.008, (0, 0, -L - 0.19), brass, major=28, minor=6)]
    join("Lamp", p)
    b = sphere("Bulb", 0.045, (0, 0, -L - 0.17), bulb, segs=16)
    M.export("shop_lamp")


def shop_bell():
    reset()
    brass = mat("Brass", (0.85, 0.62, 0.26), 1.0, 0.18)
    dark = mat("BellBase", (0.08, 0.05, 0.03), 0.0, 0.4)
    p = [cyl("base", 0.075, 0.02, (0, 0, 0.01), dark, verts=28, bevel=0.004),
         sphere("dome", 0.06, (0, 0, 0.025), brass, scale=(1, 1, 0.8), segs=28),
         cyl("stem", 0.006, 0.03, (0, 0, 0.085), brass, verts=8),
         sphere("button", 0.012, (0, 0, 0.1), brass, segs=12)]
    join("Bell", p)
    M.export("shop_bell")


def shop_register():
    """Старый кассовый аппарат с клавишами."""
    reset()
    body = mat("RegBody", (0.42, 0.30, 0.14), 0.85, 0.35)
    dark = mat("RegDark", (0.06, 0.05, 0.04), 0.3, 0.5)
    key = mat("RegKey", (0.85, 0.80, 0.68), 0.0, 0.4)
    win = mat("RegWin", (0.9, 0.85, 0.6), 0.0, 0.3, emit=(1.0, 0.8, 0.4), emit_strength=0.6)
    p = [box("drawer", (0.42, 0.36, 0.1), (0, 0, 0.05), dark, bevel=0.01),
         box("body", (0.4, 0.3, 0.16), (0, 0.02, 0.18), body, bevel=0.02, segs=3, rot=(math.radians(-18), 0, 0)),
         box("top", (0.3, 0.16, 0.12), (0, 0.08, 0.32), body, bevel=0.02, segs=3),
         box("window", (0.22, 0.01, 0.06), (0, -0.0, 0.34), win, bevel=0.003),
         cyl("crank", 0.012, 0.14, (0.25, 0.05, 0.18), dark, rot=(0, math.pi / 2, 0)),
         sphere("crankknob", 0.025, (0.33, 0.05, 0.18), key)]
    for r in range(3):
        for c in range(6):
            p.append(cyl("key", 0.014, 0.02, (-0.13 + c * 0.052, -0.08 + r * 0.05, 0.2 + r * 0.03), key, verts=10,
                         rot=(math.radians(-18), 0, 0)))
    join("Register", p)
    M.export("shop_register")


def shop_tag():
    """Ценник: картонка на латунной подставке, почти лёжа (60°), чтобы не закрывать товар.
    Лицевая сторона — к −Y; карточка 0.42×0.2, центр на высоте 0.085 м."""
    reset()
    paper = mat("Paper", (0.86, 0.80, 0.66), 0.0, 0.9)
    brass = mat("Brass", (0.80, 0.58, 0.26), 1.0, 0.28)
    wood = mat("TagBase", (0.1, 0.055, 0.03), 0.0, 0.4)
    tilt = math.radians(-60)
    p = [box("base", (0.3, 0.12, 0.015), (0, 0.02, 0.0075), wood, bevel=0.004),
         box("card", (0.42, 0.005, 0.2), (0, 0.0, 0.085), paper, bevel=0.002, rot=(tilt, 0, 0)),
         box("cardback", (0.43, 0.004, 0.21), (0, 0.005, 0.0825), brass, bevel=0.001, rot=(tilt, 0, 0))]
    join("Tag", p)
    M.export("shop_tag")


def shop_plinth():
    """Подставка под товар: ножка из тёмного дерева и бархатная подушечка, верх на 0.2 м."""
    reset()
    wood = mat("Walnut", (0.12, 0.065, 0.035), 0.0, 0.35)
    velvet = mat("Velvet", (0.35, 0.07, 0.08), 0.0, 1.0)
    brass = mat("Brass", (0.80, 0.58, 0.26), 1.0, 0.28)
    p = [cyl("foot", 0.12, 0.025, (0, 0, 0.0125), wood, verts=32, bevel=0.006),
         cyl("column", 0.035, 0.13, (0, 0, 0.09), wood, verts=20),
         torus("ring", 0.04, 0.008, (0, 0, 0.1), brass, major=20, minor=6),
         cyl("dish", 0.14, 0.03, (0, 0, 0.165), wood, verts=32, r2=0.12),
         torus("rim", 0.14, 0.007, (0, 0, 0.18), brass, major=32, minor=6),
         sphere("cushion", 0.13, (0, 0, 0.18), velvet, scale=(1, 1, 0.16), segs=24)]
    join("Plinth", p)
    M.export("shop_plinth")


def shop_rug():
    reset()
    red = mat("RugRed", (0.30, 0.07, 0.06), 0.0, 1.0)
    gold = mat("RugGold", (0.55, 0.38, 0.14), 0.0, 1.0)
    dark = mat("RugDark", (0.08, 0.04, 0.04), 0.0, 1.0)
    W, D = 2.6, 1.5
    p = [box("rug", (W, D, 0.008), (0, 0, 0.004), red, bevel=0.002)]
    for i, (w, d, m) in enumerate([(W - 0.12, D - 0.12, gold), (W - 0.2, D - 0.2, dark), (W - 0.34, D - 0.34, red)]):
        p.append(box("band", (w, d, 0.008), (0, 0, 0.0045 + i * 0.0005), m, bevel=0.0))
    p.append(box("medal", (0.9, 0.5, 0.008), (0, 0, 0.006), gold, rot=(0, 0, 0)))
    p.append(box("medal2", (0.7, 0.32, 0.008), (0, 0, 0.0065), dark))
    join("Rug", p)
    M.export("shop_rug")


def shop_junk():
    """Хлам у противоположной стены: ящики, чемоданы, напольные часы."""
    reset()
    crate = mat("Crate", (0.36, 0.25, 0.14), 0.0, 0.8)
    crate2 = mat("Crate2", (0.26, 0.18, 0.1), 0.0, 0.8)
    leather = mat("Leather", (0.25, 0.12, 0.07), 0.0, 0.55)
    leather2 = mat("Leather2", (0.12, 0.14, 0.12), 0.0, 0.55)
    brass = mat("Brass", (0.80, 0.58, 0.26), 1.0, 0.28)
    wood = mat("Walnut", (0.12, 0.065, 0.035), 0.0, 0.35)
    paper = mat("Paper", (0.82, 0.76, 0.6), 0.0, 0.85)
    p = []

    def crate_at(x, y, z, s, m, rz=0.0):
        p.append(box("crate", (s, s * 0.9, s * 0.8), (x, y, z + s * 0.4), m, bevel=0.006, rot=(0, 0, rz)))
        for k in (-1, 1):
            p.append(box("slat", (s * 1.01, 0.02, 0.06), (x, y - s * 0.45 - 0.01, z + s * 0.4 + k * s * 0.22), crate2, bevel=0.003, rot=(0, 0, rz)))
    crate_at(-0.5, 0.0, 0.0, 0.6, crate, 0.05)
    crate_at(0.15, 0.05, 0.0, 0.5, crate2, -0.08)
    crate_at(-0.45, 0.02, 0.48, 0.45, crate2, 0.12)
    # чемоданы
    p.append(box("case", (0.6, 0.2, 0.42), (0.75, 0.0, 0.21), leather, bevel=0.03, segs=3))
    p.append(box("case2", (0.5, 0.18, 0.34), (0.75, -0.02, 0.59), leather2, bevel=0.03, segs=3, rot=(0, 0, 0.1)))
    for z in (0.21, 0.59):
        p.append(box("strap", (0.03, 0.22, 0.4 if z < 0.4 else 0.32), (0.62, -0.01, z), wood, bevel=0.004))
    p.append(torus("handle", 0.05, 0.01, (0.75, 0.0, 0.79), brass, rot=(math.pi / 2, 0, 0)))
    # напольные часы
    p.append(box("clock", (0.42, 0.3, 1.9), (1.45, 0.05, 0.95), wood, bevel=0.02, segs=3))
    p.append(box("clockhood", (0.5, 0.34, 0.12), (1.45, 0.05, 1.96), wood, bevel=0.02, segs=3))
    p.append(cyl("clockface", 0.15, 0.012, (1.45, -0.105, 1.62), paper, rot=(math.pi / 2, 0, 0), verts=32))
    p.append(torus("clockrim", 0.155, 0.012, (1.45, -0.112, 1.62), brass, rot=(math.pi / 2, 0, 0), major=32))
    p.append(box("clockwin", (0.24, 0.01, 0.7), (1.45, -0.105, 0.9), glass("ClockGlass", (0.3, 0.28, 0.2), 0.35), bevel=0.002))
    p.append(cyl("pendulum", 0.06, 0.01, (1.45, -0.09, 0.75), brass, rot=(math.pi / 2, 0, 0), verts=20))
    p.append(box("rod", (0.01, 0.005, 0.45), (1.45, -0.09, 1.0), brass))
    join("Junk", p)
    M.export("shop_junk")


if __name__ == "__main__":
    os.makedirs(M.OUT, exist_ok=True)
    only = os.environ.get("ONLY", "")
    for f in (shop_booth, shop_lamp, shop_bell, shop_register, shop_tag, shop_plinth, shop_rug, shop_junk):
        if not only or f.__name__ in only.split(","):
            f()
