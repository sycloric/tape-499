"""Модели головоломок и сундуков LIMINAL.
Запуск: blender -b -P tools/blender/puzzle_models.py -- assets/models
(или python с модулем bpy: python tools/blender/puzzle_models.py assets/models)
Помощники (box, cyl, mat, join, export...) берутся из models.py рядом.
Лицо модели смотрит на -Y Blender (после экспорта это +Z в Godot),
начало координат — у стены на полу (y = 0 — плоскость стены)."""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import models as M  # noqa: E402
from models import box, cyl, torus, sphere, mat, join, export, reset  # noqa: E402

PI = math.pi


def _mats():
    return {
        "steel": mat("Steel", (0.42, 0.43, 0.44), 1.0, 0.42),
        "dark": mat("DarkMetal", (0.08, 0.08, 0.085), 0.6, 0.55),
        "paint": mat("PaintGrey", (0.45, 0.47, 0.44), 0.2, 0.6),
        "beige": mat("Beige", (0.62, 0.58, 0.5), 0.1, 0.55),
        "rubber": mat("Rubber", (0.04, 0.04, 0.04), 0.0, 0.8),
        "brass": mat("Brass", (0.78, 0.6, 0.3), 1.0, 0.3),
        "yellow": mat("Hazard", (0.88, 0.66, 0.08), 0.0, 0.5),
        "red": mat("Red", (0.6, 0.08, 0.05), 0.1, 0.5),
        "screen": mat("Screen", (0.02, 0.06, 0.03), 0.0, 0.2, emit=(0.1, 0.6, 0.25), emit_strength=0.8),
        "glass": mat("ShelfGlass", (0.6, 0.75, 0.78), 0.0, 0.1),
        "white": mat("WhiteEnamel", (0.85, 0.87, 0.85), 0.1, 0.35),
        "wood": mat("Wood", (0.30, 0.19, 0.11), 0.0, 0.55),
        "wood_dark": mat("WoodDark", (0.17, 0.10, 0.06), 0.0, 0.6),
        "iron": mat("Iron", (0.16, 0.15, 0.15), 1.0, 0.5),
        "rust": mat("Rust", (0.36, 0.17, 0.08), 0.5, 0.8),
        "stone": mat("Stone", (0.30, 0.27, 0.29), 0.0, 0.85),
        "stone2": mat("StoneDark", (0.2, 0.18, 0.2), 0.0, 0.9),
        "blood": mat("RedPaint", (0.4, 0.03, 0.02), 0.0, 0.6),
        "copper": mat("Copper", (0.72, 0.4, 0.22), 1.0, 0.35),
    }


def glassy(name, color, alpha=0.3):
    g = mat(name, color, 0.0, 0.05)
    bsdf = g.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Alpha"].default_value = alpha
    try:
        g.blend_method = "BLEND"
    except Exception:
        pass
    try:
        g.surface_render_method = "BLENDED"
    except Exception:
        pass
    return g


def keyframes(obj, action, keys, axis=0):
    """Анимация поворота детали: keys = [(кадр, градусы), ...] по оси axis (0=X, 1=Y, 2=Z).
    В Godot это клип action у AnimationPlayer модели (30 кадров/с)."""
    import bpy
    bpy.context.scene.render.fps = 30
    obj.animation_data_create()
    act = bpy.data.actions.new(action)
    obj.animation_data.action = act
    base = list(obj.rotation_euler)
    for frame, deg in keys:
        r = list(base)
        r[axis] = base[axis] + math.radians(deg)
        obj.rotation_euler = r
        obj.keyframe_insert(data_path="rotation_euler", frame=frame)
    obj.rotation_euler = base
    try:
        for fc in act.fcurves:
            for kp in fc.keyframe_points:
                kp.interpolation = "BEZIER"
    except Exception:
        pass
    bpy.context.scene.frame_start = 1
    bpy.context.scene.frame_end = max(k[0] for k in keys)


def conduit(m, x, z0, z1, y=-0.03, r=0.012):
    """Труба-кабелепровод по стене вверх."""
    return [cyl("conduit", r, z1 - z0, (x, y, (z0 + z1) / 2), m["steel"], verts=12),
            box("clamp", (0.04, 0.03, 0.015), (x, y + 0.005, (z0 + z1) / 2), m["dark"], bevel=0.002)]


# ------------------------------------------------------------------ станции

def keypad():
    reset(); m = _mats()
    z = 1.4
    p = [
        box("back", (0.28, 0.03, 0.4), (0, -0.015, z), m["beige"], bevel=0.008, segs=3),
        box("bezel", (0.24, 0.02, 0.36), (0, -0.035, z), m["paint"], bevel=0.006, segs=3),
        box("screen_frame", (0.19, 0.01, 0.07), (0, -0.047, z + 0.11), m["dark"], bevel=0.003),
        box("screen", (0.17, 0.004, 0.05), (0, -0.053, z + 0.11), m["screen"], bevel=0.0),
        box("label", (0.16, 0.004, 0.02), (0, -0.046, z + 0.165), m["yellow"], bevel=0.0),
    ]
    for i in range(12):
        x = -0.06 + (i % 3) * 0.06
        zz = z + 0.04 - (i // 3) * 0.05
        km = m["red"] if i == 9 else (mat("Green", (0.15, 0.4, 0.2), 0.1, 0.5) if i == 11 else m["dark"])
        p.append(box("key", (0.044, 0.014, 0.036), (x, -0.05, zz), km, bevel=0.004, segs=2))
    for sx in (-1, 1):
        for sz in (-1, 1):
            p.append(cyl("screw", 0.006, 0.006, (sx * 0.11, -0.045, z + sz * 0.17), m["steel"], rot=(PI / 2, 0, 0), verts=8))
    p += conduit(m, 0.0, z + 0.2, 2.9, y=-0.015, r=0.01)
    join("Body", p)
    export("pz_keypad")


def switchboard():
    reset(); m = _mats()
    z = 1.4
    W, Hh, D = 0.7, 0.6, 0.12
    p = [
        box("back", (W, 0.015, Hh), (0, -0.0075, z), m["paint"], bevel=0.004),
        box("l", (0.02, D, Hh), (-W / 2 + 0.01, -D / 2, z), m["paint"], bevel=0.003),
        box("r", (0.02, D, Hh), (W / 2 - 0.01, -D / 2, z), m["paint"], bevel=0.003),
        box("t", (W, D, 0.02), (0, -D / 2, z + Hh / 2 - 0.01), m["paint"], bevel=0.003),
        box("b", (W, D, 0.02), (0, -D / 2, z - Hh / 2 + 0.01), m["paint"], bevel=0.003),
        box("inner", (W - 0.06, 0.01, Hh - 0.06), (0, -0.02, z), m["dark"], bevel=0.0),
    ]
    bulb = mat("BulbWarm", (0.9, 0.75, 0.4), 0.0, 0.2, emit=(1.0, 0.7, 0.3), emit_strength=0.6)
    for i in range(9):
        x = -0.18 + (i % 3) * 0.18
        zz = z + 0.16 - (i // 3) * 0.16
        p.append(sphere("bulb", 0.018, (x, -0.04, zz + 0.035), bulb))
        p.append(box("plate", (0.05, 0.008, 0.07), (x, -0.028, zz - 0.02), m["steel"], bevel=0.002))
        p.append(box("toggle", (0.012, 0.04, 0.012), (x, -0.05, zz - 0.012), m["steel"], bevel=0.002, rot=(math.radians(25), 0, 0)))
    # Дверца приоткрыта на петлях слева.
    door = [
        box("door", (W, 0.015, Hh), (W / 2, 0, 0), m["paint"], bevel=0.004),
        box("vent", (W * 0.5, 0.004, 0.08), (W / 2, -0.008, 0.15), m["dark"], bevel=0.0),
        box("sign", (0.2, 0.004, 0.12), (W / 2, -0.009, -0.05), m["yellow"], bevel=0.0),
    ]
    d = join("Door", door, origin=(0, 0, 0))
    d.location = (-W / 2, -D - 0.008, z)
    d.rotation_euler = (0, 0, math.radians(-118))
    p += conduit(m, 0.25, z + Hh / 2, 2.9)
    join("Body", p)
    export("pz_switchboard")


def wirebox():
    reset(); m = _mats()
    z = 1.35
    W, Hh, D = 0.6, 0.7, 0.18
    p = [
        box("back", (W, 0.015, Hh), (0, -0.0075, z), m["paint"], bevel=0.004),
        box("l", (0.025, D, Hh), (-W / 2 + 0.0125, -D / 2, z), m["paint"], bevel=0.004),
        box("r", (0.025, D, Hh), (W / 2 - 0.0125, -D / 2, z), m["paint"], bevel=0.004),
        box("t", (W, D, 0.025), (0, -D / 2, z + Hh / 2 - 0.0125), m["paint"], bevel=0.004),
        box("b", (W, D, 0.025), (0, -D / 2, z - Hh / 2 + 0.0125), m["paint"], bevel=0.004),
        box("din", (W - 0.08, 0.02, 0.03), (0, -0.04, z + 0.2), m["steel"], bevel=0.002),
        box("din2", (W - 0.08, 0.02, 0.03), (0, -0.04, z - 0.2), m["steel"], bevel=0.002),
    ]
    cols = [(0.8, 0.15, 0.1), (0.15, 0.35, 0.9), (0.9, 0.75, 0.1), (0.2, 0.7, 0.3), (0.9, 0.9, 0.88)]
    for i, c in enumerate(cols):
        wm = mat("Wire%d" % i, c, 0.0, 0.5)
        x = -0.2 + i * 0.1
        p.append(cyl("wire", 0.008, 0.4, (x, -0.06, z), wm, verts=8))
        p.append(box("term", (0.05, 0.03, 0.04), (x, -0.065, z + 0.2), m["dark"], bevel=0.003))
        p.append(box("term", (0.05, 0.03, 0.04), (x, -0.065, z - 0.2), m["beige"], bevel=0.003))
    door = [
        box("door", (W, 0.018, Hh), (W / 2, 0, 0), m["paint"], bevel=0.005),
        box("stripe", (W * 0.9, 0.004, 0.05), (W / 2, -0.01, Hh / 2 - 0.06), m["yellow"], bevel=0.0),
        box("bolt", (0.03, 0.03, 0.06), (W - 0.04, -0.015, 0), m["steel"], bevel=0.004),
    ]
    # Знак молнии: треугольник из трёх брусков.
    for a, off in ((0, (0, 0)), (120, (0.03, 0.05)), (240, (-0.03, 0.05))):
        door.append(box("sign", (0.012, 0.004, 0.1), (W / 2 + off[0], -0.011, -0.04 + off[1] * 0.0), m["yellow"], bevel=0.0, rot=(0, math.radians(a), 0)))
    d = join("Door", door, origin=(0, 0, 0))
    d.location = (W / 2, -D - 0.01, z)
    d.rotation_euler = (0, 0, math.radians(180 + 110))
    p += conduit(m, -0.18, z + Hh / 2, 2.9, r=0.018)
    p += conduit(m, 0.18, z + Hh / 2, 2.9, r=0.014)
    join("Body", p)
    export("pz_wirebox")


def valves():
    reset(); m = _mats()
    pipe = m["copper"]
    p = [
        cyl("main", 0.05, 1.7, (0, -0.09, 0.75), pipe, rot=(0, PI / 2, 0), verts=24),
        cyl("cap", 0.06, 0.04, (-0.85, -0.09, 0.75), m["steel"], rot=(0, PI / 2, 0), verts=24),
        cyl("cap", 0.06, 0.04, (0.85, -0.09, 0.75), m["steel"], rot=(0, PI / 2, 0), verts=24),
    ]
    for sx in (-0.7, 0.0, 0.7):
        p.append(box("bracket", (0.06, 0.09, 0.16), (sx, -0.045, 0.75), m["dark"], bevel=0.004))
    for i, x in enumerate((-0.5, 0.0, 0.5)):
        p.append(cyl("riser", 0.035, 0.9, (x, -0.09, 1.2), pipe, verts=20))
        p.append(cyl("flange", 0.05, 0.03, (x, -0.09, 1.0), m["steel"], verts=20))
        p.append(box("valve_body", (0.1, 0.1, 0.12), (x, -0.12, 1.12), m["steel"], bevel=0.01))
        p.append(cyl("stem", 0.012, 0.12, (x, -0.2, 1.12), m["steel"], rot=(PI / 2, 0, 0), verts=12))
        # Манометр сверху.
        p.append(cyl("gauge_stem", 0.012, 0.12, (x, -0.09, 1.7), m["steel"], verts=10))
        p.append(cyl("gauge", 0.085, 0.045, (x, -0.11, 1.84), m["brass"], rot=(PI / 2, 0, 0), verts=32))
        p.append(cyl("face", 0.072, 0.004, (x, -0.134, 1.84), m["white"], rot=(PI / 2, 0, 0), verts=32))
        p.append(box("needle", (0.004, 0.003, 0.06), (x + 0.01, -0.138, 1.85), m["red"], bevel=0.0, rot=(0, math.radians(30 - i * 20), 0)))
        p.append(cyl("ceil", 0.03, 1.0, (x, -0.09, 2.4), pipe, verts=16))
        # Колесо вентиля — отдельная деталь (крутится).
        wheel = [torus("rim", 0.085, 0.012, (0, 0, 0), m["red"], rot=(PI / 2, 0, 0), major=32, minor=8)]
        for s in range(5):
            a = s * 2 * PI / 5
            wheel.append(box("spoke", (0.012, 0.012, 0.085), (math.cos(a) * 0.042, 0, math.sin(a) * 0.042), m["red"], bevel=0.0, rot=(0, -a + PI / 2, 0)))
        wheel.append(cyl("hub", 0.02, 0.03, (0, 0, 0), m["steel"], rot=(PI / 2, 0, 0), verts=12))
        w = join("Wheel%d" % i, wheel, origin=(0, 0, 0))
        w.location = (x, -0.27, 1.12)
    join("Body", p)
    export("pz_valves")


def safe():
    reset(); m = _mats()
    W, D, Hh = 0.6, 0.55, 0.72
    body = mat("SafeGreen", (0.12, 0.17, 0.14), 0.5, 0.45)
    inner = mat("SafeInner", (0.35, 0.08, 0.06), 0.0, 0.9)
    t = 0.05
    y0 = -D
    p = [
        box("back", (W, t, Hh), (0, -t / 2, Hh / 2 + 0.04), body, bevel=0.01),
        box("l", (t, D, Hh), (-W / 2 + t / 2, -D / 2, Hh / 2 + 0.04), body, bevel=0.01),
        box("r", (t, D, Hh), (W / 2 - t / 2, -D / 2, Hh / 2 + 0.04), body, bevel=0.01),
        box("top", (W, D, t), (0, -D / 2, Hh + 0.04 - t / 2), body, bevel=0.015, segs=3),
        box("bot", (W, D, t), (0, -D / 2, 0.04 + t / 2), body, bevel=0.01),
        box("felt", (W - 2 * t, D - t - 0.02, 0.01), (0, -D / 2 - 0.01, 0.04 + t + 0.005), inner, bevel=0.0),
        box("shelf", (W - 2 * t, D - t - 0.04, 0.012), (0, -D / 2 - 0.02, 0.45), inner, bevel=0.0),
        box("trim", (W + 0.01, 0.01, 0.03), (0, y0 + 0.005, Hh + 0.02), m["brass"], bevel=0.003),
    ]
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.append(cyl("foot", 0.025, 0.04, (sx * (W / 2 - 0.05), -D / 2 + sy * (D / 2 - 0.05), 0.02), m["dark"], verts=12))
    join("Body", p)
    # Дверца на петлях слева, origin на петле.
    door = [
        box("door", (W - 0.02, 0.06, Hh - 0.02), ((W - 0.02) / 2, -0.03, 0), body, bevel=0.012, segs=3),
        box("plate", (W - 0.14, 0.006, Hh - 0.16), ((W - 0.02) / 2, -0.062, 0), mat("SafePlate", (0.18, 0.24, 0.2), 0.5, 0.4), bevel=0.004),
        cyl("dial_ring", 0.075, 0.02, (W * 0.5, -0.075, 0.08), m["brass"], rot=(PI / 2, 0, 0), verts=40),
        cyl("dial", 0.062, 0.03, (W * 0.5, -0.085, 0.08), m["dark"], rot=(PI / 2, 0, 0), verts=40, bevel=0.003),
        cyl("knob", 0.022, 0.03, (W * 0.5, -0.11, 0.08), m["steel"], rot=(PI / 2, 0, 0), verts=20),
        cyl("handle_hub", 0.03, 0.03, (W * 0.5, -0.08, -0.15), m["steel"], rot=(PI / 2, 0, 0), verts=20),
    ]
    for a in (0, 120, 240):
        r = math.radians(a)
        door.append(cyl("spoke", 0.01, 0.12, (W * 0.5 + math.cos(r) * 0.06, -0.1, -0.15 + math.sin(r) * 0.06), m["steel"], rot=(0, -r + PI / 2, 0), verts=10))
        door.append(sphere("ball", 0.016, (W * 0.5 + math.cos(r) * 0.12, -0.1, -0.15 + math.sin(r) * 0.12), m["dark"]))
    for zz in (-0.25, 0.25):
        door.append(cyl("hinge", 0.018, 0.1, (0, -0.03, zz), m["steel"], verts=12))
    dj = join("Door", door, origin=(0, 0, 0))
    dj.location = (-W / 2 + 0.01, y0, Hh / 2 + 0.04)
    # Дверца: тяжёлый рывок, потом плавно до упора и лёгкий отскок.
    keyframes(dj, "DoorOpen", [(1, 0), (6, -4), (14, -70), (30, -108), (36, -103)], axis=2)
    export("pz_safe")


def bells():
    reset(); m = _mats()
    W, D, Hh = 1.4, 0.55, 1.05
    top = mat("DeskTop", (0.10, 0.06, 0.04), 0.0, 0.3)
    p = [
        box("base", (W, D, Hh - 0.05), (0, -D / 2, (Hh - 0.05) / 2), m["wood"], bevel=0.01, segs=3),
        box("top", (W + 0.06, D + 0.08, 0.05), (0, -D / 2 - 0.02, Hh - 0.025), top, bevel=0.012, segs=3),
        box("kick", (W - 0.04, 0.02, 0.08), (0, -D - 0.005, 0.04), top, bevel=0.004),
        box("plaque", (0.36, 0.01, 0.08), (0, -D - 0.01, Hh - 0.15), m["brass"], bevel=0.004),
        box("book", (0.3, 0.22, 0.03), (0.45, -D / 2, Hh + 0.015), mat("Book", (0.25, 0.06, 0.05), 0.0, 0.7), bevel=0.004, rot=(0, 0, 0.2)),
        box("pages", (0.29, 0.2, 0.01), (0.45, -D / 2, Hh + 0.035), m["white"], bevel=0.002, rot=(0, 0, 0.2)),
    ]
    for i in range(3):
        x = -0.44 + i * 0.44
        p.append(box("panel", (0.34, 0.012, Hh - 0.32), (x, -D - 0.004, Hh / 2 - 0.02), top, bevel=0.004))
    join("Body", p)
    tints = [(0.85, 0.65, 0.25), (0.75, 0.78, 0.8), (0.82, 0.45, 0.3), (0.55, 0.7, 0.45)]
    for i in range(4):
        bm = mat("Bell%d" % i, tints[i], 1.0, 0.22)
        x = -0.45 + i * 0.22
        parts = [
            cyl("base", 0.06, 0.02, (0, 0, 0.01), m["dark"], verts=32, bevel=0.003),
            sphere("dome", 0.05, (0, 0, 0.022), bm, scale=(1, 1, 0.8), segs=32),
            cyl("stem", 0.005, 0.03, (0, 0, 0.075), m["steel"], verts=8),
            sphere("knob", 0.011, (0, 0, 0.092), bm),
        ]
        b = join("Bell%d" % i, parts, origin=(0, 0, 0))
        b.location = (x, -D / 2 - 0.08, Hh)
    export("pz_bells")


def ecg():
    reset(); m = _mats()
    p = [
        box("base", (0.5, 0.42, 0.05), (0, -0.25, 0.12), m["white"], bevel=0.01),
        cyl("pole", 0.02, 0.85, (0, -0.2, 0.55), m["steel"], verts=16),
        box("shelf", (0.48, 0.36, 0.03), (0, -0.25, 0.95), m["white"], bevel=0.008),
        box("monitor", (0.46, 0.2, 0.34), (0, -0.25, 1.15), mat("MonitorCase", (0.75, 0.77, 0.74), 0.1, 0.45), bevel=0.02, segs=3),
        box("bezel", (0.4, 0.01, 0.26), (0, -0.355, 1.16), m["dark"], bevel=0.004),
        box("screen", (0.36, 0.004, 0.22), (0, -0.361, 1.16), m["screen"], bevel=0.0),
        box("handle", (0.3, 0.03, 0.02), (0, -0.25, 1.34), m["steel"], bevel=0.006),
        box("basket", (0.4, 0.3, 0.12), (0, -0.25, 0.25), mat("Basket", (0.6, 0.62, 0.6), 0.6, 0.5), bevel=0.004),
    ]
    for sx in (-1, 1):
        for sy in (-1, 1):
            x, y = sx * 0.2, -0.25 + sy * 0.15
            p.append(cyl("leg", 0.012, 0.08, (x, y, 0.07), m["steel"], verts=8))
            p.append(cyl("wheel", 0.035, 0.022, (x, y, 0.035), m["rubber"], rot=(0, PI / 2, 0), verts=16))
    # Провода к пациенту (свисают).
    cable = mat("Cable", (0.15, 0.3, 0.6), 0.0, 0.6)
    for i in range(3):
        p.append(cyl("cable", 0.004, 0.5, (0.17 - i * 0.02, -0.36, 0.78), cable, verts=6, rot=(0.15 * (i - 1), 0.1, 0)))
    join("Body", p)
    export("pz_ecg")


def medcab():
    reset(); m = _mats()
    W, Hh, D = 0.62, 0.78, 0.2
    z0 = 1.01
    zc = z0 + Hh / 2
    t = 0.02
    p = [
        box("back", (W, t, Hh), (0, -t / 2, zc), m["white"], bevel=0.004),
        box("l", (t, D, Hh), (-W / 2 + t / 2, -D / 2, zc), m["white"], bevel=0.004),
        box("r", (t, D, Hh), (W / 2 - t / 2, -D / 2, zc), m["white"], bevel=0.004),
        box("t", (W, D, t), (0, -D / 2, z0 + Hh - t / 2), m["white"], bevel=0.004),
        box("b", (W, D, t), (0, -D / 2, z0 + t / 2), m["white"], bevel=0.004),
        box("shelf", (W - 2 * t, D - t, 0.012), (0, -D / 2, z0 + 0.4), m["glass"], bevel=0.0),
        box("cross_h", (0.14, 0.012, 0.04), (0, -0.02, z0 + Hh + 0.08), m["red"], bevel=0.002),
        box("cross_v", (0.04, 0.012, 0.14), (0, -0.02, z0 + Hh + 0.08), m["red"], bevel=0.002),
        box("crossbg", (0.2, 0.01, 0.2), (0, -0.01, z0 + Hh + 0.08), m["white"], bevel=0.004),
    ]
    import random
    random.seed(5)
    cols = [(0.55, 0.32, 0.12), (0.8, 0.8, 0.82), (0.2, 0.35, 0.6), (0.55, 0.12, 0.1)]
    for row in (0.42, 0.03):
        for i in range(5):
            if random.random() < 0.25:
                continue
            x = -0.22 + i * 0.11
            h = random.uniform(0.08, 0.15)
            cm = mat("Bottle%d" % (i % 4), cols[i % 4], 0.0, 0.25)
            p.append(cyl("bottle", 0.025, h, (x, -0.1, z0 + row + 0.022 + h / 2), cm, verts=16, bevel=0.003))
            p.append(cyl("cap", 0.018, 0.02, (x, -0.1, z0 + row + 0.032 + h), m["white"], verts=16))
    join("Body", p)
    door = [
        box("frame_l", (0.04, 0.02, Hh), (0.02, 0, 0), m["white"], bevel=0.004),
        box("frame_r", (0.04, 0.02, Hh), (W - 0.02, 0, 0), m["white"], bevel=0.004),
        box("frame_t", (W, 0.02, 0.04), (W / 2, 0, Hh / 2 - 0.02), m["white"], bevel=0.004),
        box("frame_b", (W, 0.02, 0.04), (W / 2, 0, -Hh / 2 + 0.02), m["white"], bevel=0.004),
        box("glass", (W - 0.08, 0.006, Hh - 0.08), (W / 2, 0, 0), glassy("GlassPane", (0.7, 0.85, 0.85), 0.25), bevel=0.0),
        box("lock", (0.03, 0.03, 0.06), (W - 0.04, -0.02, 0), m["steel"], bevel=0.004),
    ]
    d = join("Door", door, origin=(0, 0, 0))
    d.location = (-W / 2, -D - 0.01, zc)
    keyframes(d, "DoorOpen", [(1, 0), (4, -6), (16, -95), (22, -100)], axis=2)
    export("pz_medcab")


def runes():
    reset(); m = _mats()
    zc = 1.45
    p = [
        cyl("slab", 0.66, 0.08, (0, -0.04, zc), m["stone2"], rot=(PI / 2, 0, 0), verts=64, bevel=0.01),
        box("plinth", (0.6, 0.2, 0.12), (0, -0.1, zc - 0.66), m["stone2"], bevel=0.02),
    ]
    for i in range(12):
        a = i * 2 * PI / 12
        p.append(box("tooth", (0.05, 0.06, 0.08), (math.cos(a) * 0.66, -0.06, zc + math.sin(a) * 0.66), m["stone"], bevel=0.008, rot=(0, -a, 0)))
    join("Body", p)
    radii = [0.6, 0.47, 0.34, 0.21]
    for i, R in enumerate(radii):
        sm = m["stone"] if i % 2 == 0 else mat("StoneB", (0.34, 0.3, 0.32), 0.0, 0.85)
        parts = [cyl("ring", R, 0.04, (0, 0, 0), sm, rot=(PI / 2, 0, 0), verts=64, bevel=0.006)]
        for s in range(8):
            a = s * 2 * PI / 8 + 0.2
            rr = R - 0.065
            parts.append(box("glyph", (0.05, 0.012, 0.05), (math.cos(a) * rr, -0.024, math.sin(a) * rr), m["blood"], bevel=0.004, rot=(0, -a + PI / 4, 0)))
        r = join("Ring%d" % i, parts, origin=(0, 0, 0))
        r.location = (0, -0.1 - i * 0.025, zc)
    eye = [sphere("eye", 0.08, (0, 0, 0), m["blood"], scale=(1, 0.4, 0.6))]
    e = join("Eye", eye, origin=(0, 0, 0))
    e.location = (0, -0.21, zc)
    export("pz_runes")


def pipes_panel():
    reset(); m = _mats()
    zc = 1.35
    W, Hh = 1.0, 0.9
    p = [
        box("panel", (W, 0.04, Hh), (0, -0.02, zc), m["paint"], bevel=0.008),
        box("frame", (W + 0.04, 0.02, 0.04), (0, -0.04, zc + Hh / 2), m["dark"], bevel=0.003),
        box("frame", (W + 0.04, 0.02, 0.04), (0, -0.04, zc - Hh / 2), m["dark"], bevel=0.003),
    ]
    import random
    random.seed(11)
    for gx in range(5):
        for gz in range(5):
            x = -0.36 + gx * 0.18
            z = zc - 0.36 + gz * 0.18
            p.append(box("cell", (0.16, 0.01, 0.16), (x, -0.045, z), m["dark"], bevel=0.003))
            if random.random() < 0.5:
                p.append(cyl("seg", 0.022, 0.16, (x, -0.06, z), m["copper"], rot=(0, PI / 2, 0), verts=12))
            else:
                p.append(cyl("seg", 0.022, 0.16, (x, -0.06, z), m["copper"], verts=12))
    p.append(cyl("in", 0.035, 0.3, (-0.62, -0.08, zc), m["copper"], rot=(0, PI / 2, 0), verts=16))
    p.append(torus("wheel", 0.07, 0.01, (-0.7, -0.15, zc), m["red"], rot=(PI / 2, 0, 0), major=24, minor=6))
    p.append(cyl("out", 0.035, 0.25, (0.6, -0.08, zc), m["copper"], rot=(0, PI / 2, 0), verts=16))
    p.append(cyl("drain", 0.035, zc - 0.05, (0.72, -0.08, (zc - 0.05) / 2), m["copper"], verts=16))
    join("Body", p)
    export("pz_pipes")


# ------------------------------------------------------------------ сундуки

def chest_wood():
    reset(); m = _mats()
    W, D, Hh = 0.72, 0.44, 0.44
    body_h = 0.3
    wood = mat("ChestWood", (0.36, 0.23, 0.13), 0.0, 0.6)
    plank = mat("ChestPlank", (0.29, 0.18, 0.1), 0.0, 0.65)
    t = 0.03
    p = [
        box("bottom", (W, D, t), (0, 0, t / 2 + 0.02), wood, bevel=0.004),
        box("front", (W, t, body_h), (0, -D / 2 + t / 2, body_h / 2 + 0.02), wood, bevel=0.005),
        box("back", (W, t, body_h), (0, D / 2 - t / 2, body_h / 2 + 0.02), wood, bevel=0.005),
        box("l", (t, D, body_h), (-W / 2 + t / 2, 0, body_h / 2 + 0.02), wood, bevel=0.005),
        box("r", (t, D, body_h), (W / 2 - t / 2, 0, body_h / 2 + 0.02), wood, bevel=0.005),
    ]
    for z in (0.09, 0.18, 0.27):
        p.append(box("seam", (W + 0.002, 0.004, 0.006), (0, -D / 2 - 0.001, z), plank, bevel=0.0))
    for sx in (-1, 1):
        p.append(box("batten", (0.04, 0.012, body_h), (sx * (W / 2 - 0.06), -D / 2 - 0.006, body_h / 2 + 0.02), plank, bevel=0.003))
        p.append(box("handle", (0.012, 0.1, 0.03), (sx * (W / 2 + 0.01), 0, 0.22), m["rust"], bevel=0.003))
        for sy in (-1, 1):
            p.append(box("foot", (0.06, 0.06, 0.02), (sx * (W / 2 - 0.04), sy * (D / 2 - 0.04), 0.01), plank, bevel=0.003))
    join("Body", p)
    lid_h = Hh - body_h - 0.02
    lid = [
        box("lid", (W + 0.01, D + 0.01, lid_h), (0, -D / 2, lid_h / 2), wood, bevel=0.008, segs=2),
        box("lseam", (W + 0.012, 0.004, 0.006), (0, -D - 0.004, lid_h / 2), plank, bevel=0.0),
        box("latch", (0.06, 0.012, 0.06), (0, -D - 0.006, 0.0), m["rust"], bevel=0.004),
    ]
    for sx in (-1, 1):
        lid.append(box("lbatten", (0.04, D + 0.014, 0.014), (sx * (W / 2 - 0.06), -D / 2, lid_h + 0.004), plank, bevel=0.003))
    li = join("Lid", lid, origin=(0, 0, 0))
    li.location = (0, D / 2, body_h + 0.02)
    keyframes(li, "LidOpen", [(1, 0), (4, -8), (7, -4), (18, -112), (23, -104)], axis=0)
    export("chest_wood")


def chest_iron():
    reset(); m = _mats()
    W, D, Hh = 0.84, 0.52, 0.52
    body_h = 0.34
    wood = mat("IronChestWood", (0.2, 0.12, 0.07), 0.0, 0.55)
    band = m["iron"]
    rivet = mat("Rivet", (0.5, 0.48, 0.45), 1.0, 0.35)
    t = 0.035
    p = [
        box("bottom", (W, D, t), (0, 0, t / 2 + 0.03), wood, bevel=0.004),
        box("front", (W, t, body_h), (0, -D / 2 + t / 2, body_h / 2 + 0.03), wood, bevel=0.006),
        box("back", (W, t, body_h), (0, D / 2 - t / 2, body_h / 2 + 0.03), wood, bevel=0.006),
        box("l", (t, D, body_h), (-W / 2 + t / 2, 0, body_h / 2 + 0.03), wood, bevel=0.006),
        box("r", (t, D, body_h), (W / 2 - t / 2, 0, body_h / 2 + 0.03), wood, bevel=0.006),
        box("felt", (W - 2 * t, D - 2 * t, 0.01), (0, 0, t + 0.035), mat("Felt", (0.25, 0.05, 0.06), 0.0, 0.95), bevel=0.0),
    ]
    for sx in (-1, 1):
        x = sx * (W / 2 - 0.12)
        p.append(box("band", (0.06, D + 0.012, 0.012), (x, 0, 0.035), band, bevel=0.002))
        p.append(box("bandf", (0.06, 0.012, body_h), (x, -D / 2 - 0.006, body_h / 2 + 0.03), band, bevel=0.002))
        p.append(box("bandb", (0.06, 0.012, body_h), (x, D / 2 + 0.006, body_h / 2 + 0.03), band, bevel=0.002))
        for z in (0.08, 0.18, 0.28):
            p.append(sphere("rivet", 0.007, (x, -D / 2 - 0.013, z + 0.03), rivet))
        # Уголки и ручки.
        for sy in (-1, 1):
            p.append(box("corner", (0.05, 0.05, 0.08), (sx * (W / 2 - 0.02), sy * (D / 2 - 0.02), 0.06), band, bevel=0.004))
            p.append(box("corner_t", (0.05, 0.05, 0.05), (sx * (W / 2 - 0.02), sy * (D / 2 - 0.02), body_h), band, bevel=0.004))
        p.append(torus("ring", 0.04, 0.006, (sx * (W / 2 + 0.01), 0, 0.24), band, rot=(0, PI / 2, 0), major=16, minor=6))
    p.append(box("hasp_base", (0.08, 0.012, 0.06), (0, -D / 2 - 0.008, body_h - 0.01), band, bevel=0.003))
    join("Body", p)
    # Крышка-полукруг с полосами.
    lid_r = D / 2
    lid = [cyl("dome", lid_r, W, (0, -D / 2, 0), wood, rot=(0, PI / 2, 0), verts=32)]
    import bpy
    dome = lid[0]
    # Срезаем нижнюю половину цилиндра.
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(dome.data)
    for v in [v for v in bm.verts if v.co.z < -0.001]:
        v.co.z = 0.0
    bm.to_mesh(dome.data)
    bm.free()
    for sx in (-1, 1):
        x = sx * (W / 2 - 0.12)
        b = cyl("lband", lid_r + 0.008, 0.06, (x, -D / 2, 0), band, rot=(0, PI / 2, 0), verts=32)
        bm = bmesh.new()
        bm.from_mesh(b.data)
        for v in [v for v in bm.verts if v.co.z < -0.001]:
            v.co.z = 0.0
        bm.to_mesh(b.data)
        bm.free()
        lid.append(b)
    lid.append(box("hasp", (0.05, 0.012, 0.09), (0, -D - 0.012, -0.02), band, bevel=0.003))
    li = join("Lid", lid, origin=(0, 0, 0))
    li.location = (0, D / 2, body_h + 0.03)
    keyframes(li, "LidOpen", [(1, 0), (5, -6), (9, -2), (22, -110), (27, -103)], axis=0)
    # Навесной замок.
    lock_z = body_h - 0.02
    pl = [
        box("lbody", (0.07, 0.03, 0.065), (0, -D / 2 - 0.04, lock_z - 0.05), m["brass"], bevel=0.01, segs=3),
        torus("shackle", 0.022, 0.005, (0, -D / 2 - 0.04, lock_z - 0.01), m["steel"], rot=(PI / 2, 0, 0), major=16, minor=6),
        cyl("hole", 0.006, 0.004, (0, -D / 2 - 0.056, lock_z - 0.055), m["dark"], rot=(PI / 2, 0, 0), verts=10),
    ]
    join("Padlock", pl)
    # Кодовый замок с тремя колёсиками.
    cl = [
        box("cbody", (0.1, 0.035, 0.06), (0, -D / 2 - 0.042, lock_z - 0.05), m["brass"], bevel=0.008, segs=2),
        torus("cshackle", 0.025, 0.005, (0, -D / 2 - 0.042, lock_z - 0.01), m["steel"], rot=(PI / 2, 0, 0), major=16, minor=6),
    ]
    for i in range(3):
        cl.append(cyl("cwheel", 0.014, 0.022, (-0.026 + i * 0.026, -D / 2 - 0.062, lock_z - 0.05), m["dark"], rot=(0, PI / 2, 0), verts=12))
    join("Combo", cl)
    export("chest_iron")


ALL = (keypad, switchboard, wirebox, valves, safe, bells, ecg, medcab, runes, pipes_panel, chest_wood, chest_iron)

if __name__ == "__main__":
    out = sys.argv[-1] if len(sys.argv) > 1 else "/tmp/models"
    M.OUT = out
    os.makedirs(out, exist_ok=True)
    only = os.environ.get("ONLY", "")
    for f in ALL:
        if only and f.__name__ != only:
            continue
        f()
