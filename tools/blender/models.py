"""Модели для LIMINAL. Запуск: blender -b -P tools/blender/models.py -- assets/models
Каждая модель строится в пустой сцене и выгружается в .glb.
Перед моделью смотрит на -Y Blender (после экспорта это +Z в Godot)."""
import math
import sys
import bpy
import bmesh
from mathutils import Vector

OUT = sys.argv[-1] if len(sys.argv) > 1 else "/tmp/models"
_mats = {}


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _mats.clear()


def mat(name, color, metal=0.0, rough=0.6, emit=None, emit_strength=0.0):
    if name in _mats:
        return _mats[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Metallic"].default_value = metal
    bsdf.inputs["Roughness"].default_value = rough
    if emit:
        bsdf.inputs["Emission Color"].default_value = (*emit, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emit_strength
    _mats[name] = m
    return m


def _finish(obj, m, bevel=0.0, segs=2, smooth=True):
    if m:
        obj.data.materials.append(m)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    if bevel > 0:
        mod = obj.modifiers.new("Bevel", "BEVEL")
        mod.width = bevel
        mod.segments = segs
        mod.limit_method = "ANGLE"
        mod.angle_limit = math.radians(40)
        bpy.ops.object.modifier_apply(modifier=mod.name)
    if smooth:
        try:
            bpy.ops.object.shade_auto_smooth(angle=math.radians(35))
        except Exception:
            bpy.ops.object.shade_smooth()
    obj.select_set(False)
    return obj


def box(name, size, loc, m, bevel=0.004, segs=2, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    o.scale = size
    return _finish(o, m, bevel, segs)


def cyl(name, r, depth, loc, m, rot=(0, 0, 0), verts=24, bevel=0.0, r2=None):
    if r2 is None:
        bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=depth, location=loc, rotation=rot)
    else:
        bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r, radius2=r2, depth=depth, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    return _finish(o, m, bevel, 2)


def torus(name, R, r, loc, m, rot=(0, 0, 0), major=24, minor=10):
    bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, location=loc, rotation=rot,
                                     major_segments=major, minor_segments=minor)
    o = bpy.context.active_object
    o.name = name
    return _finish(o, m, 0.0)


def sphere(name, r, loc, m, scale=(1, 1, 1), segs=24):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segs, ring_count=segs // 2, radius=r, location=loc)
    o = bpy.context.active_object
    o.name = name
    o.scale = scale
    return _finish(o, m, 0.0)


def join(name, objs, origin=None):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    o = bpy.context.active_object
    o.name = name
    o.data.name = name
    if origin is not None:
        bpy.context.scene.cursor.location = origin
        bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    o.select_set(False)
    return o


def export(name):
    path = f"{OUT}/{name}.glb"
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_apply=True,
                              use_selection=False, export_yup=True)
    print("EXPORTED", path)


# ------------------------------------------------------------------ мебель

def nightstand():
    reset()
    wood = mat("Wood", (0.30, 0.19, 0.11), 0.0, 0.55)
    wood_dark = mat("WoodDark", (0.19, 0.12, 0.07), 0.0, 0.6)
    inner = mat("WoodInner", (0.42, 0.31, 0.20), 0.0, 0.8)
    brass = mat("Brass", (0.80, 0.62, 0.30), 1.0, 0.3)
    W, D, H = 0.52, 0.42, 0.62
    leg = 0.08
    t = 0.022
    parts = []
    # Ножки (слегка сужаются).
    for sx in (-1, 1):
        for sy in (-1, 1):
            parts.append(cyl("leg", 0.022, leg, (sx * (W / 2 - 0.04), sy * (D / 2 - 0.04), leg / 2), wood_dark, r2=0.016, verts=12))
    z0 = leg
    body_h = H - leg
    # Короб: боковины, спинка, дно, крышка с выступом, перегородка.
    parts.append(box("side", (t, D, body_h), (-W / 2 + t / 2, 0, z0 + body_h / 2), wood))
    parts.append(box("side", (t, D, body_h), (W / 2 - t / 2, 0, z0 + body_h / 2), wood))
    parts.append(box("back", (W, t, body_h), (0, D / 2 - t / 2, z0 + body_h / 2), wood))
    parts.append(box("bottom", (W, D, t), (0, 0, z0 + t / 2), wood))
    parts.append(box("top", (W + 0.04, D + 0.03, 0.03), (0, -0.01, H + 0.015), wood_dark, bevel=0.008, segs=3))
    parts.append(box("rail", (W - 2 * t, t, t), (0, -D / 2 + t / 2, z0 + body_h / 2), wood))
    parts.append(box("plinth", (W - 0.02, 0.02, 0.05), (0, -D / 2 + 0.01, z0 + 0.025), wood_dark))
    body = join("Body", parts)

    def drawer(name, zc, h):
        dw = W - 2 * t - 0.012
        dd = D - t - 0.02
        ps = []
        ps.append(box("front", (dw + 0.008, 0.022, h - 0.008), (0, -D / 2 + 0.011, zc), wood, bevel=0.005, segs=3))
        # Филёнка на фасаде.
        ps.append(box("panel", (dw - 0.08, 0.006, h - 0.09), (0, -D / 2 - 0.002, zc), wood_dark, bevel=0.002))
        ps.append(box("dside", (0.012, dd, h - 0.05), (-dw / 2 + 0.006, -D / 2 + 0.02 + dd / 2, zc - 0.01), inner, bevel=0.0))
        ps.append(box("dside", (0.012, dd, h - 0.05), (dw / 2 - 0.006, -D / 2 + 0.02 + dd / 2, zc - 0.01), inner, bevel=0.0))
        ps.append(box("dback", (dw, 0.012, h - 0.05), (0, -D / 2 + 0.02 + dd, zc - 0.01), inner, bevel=0.0))
        ps.append(box("dbottom", (dw, dd, 0.01), (0, -D / 2 + 0.02 + dd / 2, zc - h / 2 + 0.03), inner, bevel=0.0))
        # Ручка-скоба из латуни.
        ps.append(cyl("knob", 0.009, 0.03, (-0.05, -D / 2 - 0.02, zc), brass, rot=(math.pi / 2, 0, 0), verts=12))
        ps.append(cyl("knob", 0.009, 0.03, (0.05, -D / 2 - 0.02, zc), brass, rot=(math.pi / 2, 0, 0), verts=12))
        ps.append(cyl("bar", 0.007, 0.12, (0, -D / 2 - 0.035, zc), brass, rot=(0, math.pi / 2, 0), verts=12))
        # Замочная скважина.
        ps.append(cyl("plate", 0.016, 0.004, (0, -D / 2 - 0.004, zc + h * 0.3), brass, rot=(math.pi / 2, 0, 0), verts=16))
        return join(name, ps, origin=(0, -D / 2, zc))

    hh = (body_h - t) / 2
    drawer("DrawerTop", z0 + t + hh * 1.5, hh)
    drawer("DrawerBottom", z0 + t + hh * 0.5, hh)
    # Навесной замок на верхнем ящике.
    steel = mat("Steel", (0.55, 0.56, 0.58), 1.0, 0.28)
    lz = z0 + t + hh * 1.5 + hh * 0.3
    lp = [
        box("lbody", (0.045, 0.02, 0.04), (0, -D / 2 - 0.03, lz - 0.035), brass, bevel=0.006, segs=3),
        torus("shackle", 0.014, 0.0035, (0, -D / 2 - 0.03, lz - 0.01), steel, rot=(math.pi / 2, 0, 0), major=16, minor=6),
    ]
    join("Padlock", lp)
    export("nightstand")


def wardrobe():
    reset()
    wood = mat("Wood", (0.27, 0.17, 0.10), 0.0, 0.55)
    wood_dark = mat("WoodDark", (0.17, 0.10, 0.06), 0.0, 0.6)
    inner = mat("Inner", (0.08, 0.06, 0.05), 0.0, 0.9)
    brass = mat("Brass", (0.78, 0.60, 0.30), 1.0, 0.32)
    W, D, H = 1.12, 0.62, 2.1
    t = 0.03
    parts = [
        box("side", (t, D, H - 0.08), (-W / 2 + t / 2, 0, 0.08 + (H - 0.08) / 2), wood),
        box("side", (t, D, H - 0.08), (W / 2 - t / 2, 0, 0.08 + (H - 0.08) / 2), wood),
        box("back", (W, t, H - 0.08), (0, D / 2 - t / 2, 0.08 + (H - 0.08) / 2), inner),
        box("bottom", (W, D, 0.04), (0, 0, 0.1), wood),
        box("plinth", (W + 0.02, D + 0.02, 0.08), (0, 0, 0.04), wood_dark, bevel=0.006),
        box("top", (W - 2 * t, D, t), (0, 0, H - t / 2), wood),
        box("crown", (W + 0.08, D + 0.06, 0.06), (0, -0.01, H + 0.03), wood_dark, bevel=0.01, segs=3),
        box("crown2", (W + 0.04, D + 0.03, 0.03), (0, -0.005, H + 0.075), wood, bevel=0.008, segs=3),
        box("inner_l", (0.005, D - 0.04, H - 0.2), (-W / 2 + t + 0.003, 0.0, H / 2 + 0.03), inner, bevel=0.0),
        box("inner_r", (0.005, D - 0.04, H - 0.2), (W / 2 - t - 0.003, 0.0, H / 2 + 0.03), inner, bevel=0.0),
        cyl("rod", 0.012, W - 2 * t, (0, 0.05, H - 0.25), brass, rot=(0, math.pi / 2, 0), verts=12),
    ]
    # Боковины не гладкие: рамка, две выпуклые филёнки и угловые стойки.
    for sx in (-1, 1):
        fx = sx * (W / 2 + 0.006)
        for zc, ph in ((0.62, 0.86), (1.58, 0.78)):
            parts.append(box("spanel", (0.012, D - 0.16, ph), (fx, 0, zc), wood_dark, bevel=0.01, segs=3))
            parts.append(box("sbead", (0.008, D - 0.12, 0.018), (fx, 0, zc + ph / 2 + 0.02), wood, bevel=0.004))
            parts.append(box("sbead", (0.008, D - 0.12, 0.018), (fx, 0, zc - ph / 2 - 0.02), wood, bevel=0.004))
        for yy in (-D / 2 + 0.03, D / 2 - 0.03):
            parts.append(box("post", (0.05, 0.05, H - 0.08), (sx * (W / 2 - 0.02), yy, 0.08 + (H - 0.08) / 2), wood_dark, bevel=0.008, segs=2))
    join("Body", parts)
    dh = H - 0.18
    dw = (W - 2 * t) / 2 - 0.004
    for side, name in ((-1, "DoorL"), (1, "DoorR")):
        hinge_x = side * (W / 2 - t)
        cx = hinge_x - side * dw / 2
        y = -D / 2 + 0.012
        zc = 0.12 + dh / 2
        ps = []
        st = 0.06
        # Рама створки.
        ps.append(box("stile", (st, 0.024, dh), (hinge_x - side * st / 2, y, zc), wood, bevel=0.006))
        ps.append(box("stile", (st, 0.024, dh), (cx - side * (dw / 2 - st / 2) * -1 if False else hinge_x - side * (dw - st / 2), y, zc), wood, bevel=0.006))
        ps.append(box("rail", (dw, 0.024, 0.09), (cx, y, 0.12 + 0.045), wood, bevel=0.006))
        ps.append(box("rail", (dw, 0.024, 0.09), (cx, y, 0.12 + dh - 0.045), wood, bevel=0.006))
        ps.append(box("rail", (dw, 0.024, 0.07), (cx, y, 0.12 + dh * 0.42), wood, bevel=0.006))
        # Жалюзи в верхней части: сквозь щели видно комнату.
        top0 = 0.12 + dh * 0.42 + 0.035
        top1 = 0.12 + dh - 0.09
        n = 13
        step = (top1 - top0) / n
        for i in range(n):
            z = top0 + step * (i + 0.5)
            ps.append(box("slat", (dw - 2 * st + 0.01, 0.006, step * 0.62), (cx, y, z), wood_dark, bevel=0.0, rot=(math.radians(-35), 0, 0)))
        # Нижняя глухая филёнка.
        bot0 = 0.12 + 0.09
        bot1 = 0.12 + dh * 0.42 - 0.035
        ps.append(box("panel", (dw - 2 * st + 0.01, 0.016, bot1 - bot0), (cx, y, (bot0 + bot1) / 2), wood_dark, bevel=0.004))
        ps.append(box("bead", (dw - 2 * st - 0.03, 0.006, bot1 - bot0 - 0.05), (cx, y - 0.01, (bot0 + bot1) / 2), wood, bevel=0.003))
        # Ручка у притвора.
        hx = hinge_x - side * (dw - 0.04)
        ps.append(cyl("handle", 0.01, 0.16, (hx, y - 0.03, zc + 0.05), brass, verts=12))
        ps.append(box("hplate", (0.025, 0.006, 0.2), (hx, y - 0.014, zc + 0.05), brass, bevel=0.003))
        ps.append(cyl("hstand", 0.006, 0.02, (hx, y - 0.02, zc + 0.12), brass, rot=(math.pi / 2, 0, 0), verts=8))
        ps.append(cyl("hstand", 0.006, 0.02, (hx, y - 0.02, zc - 0.02), brass, rot=(math.pi / 2, 0, 0), verts=8))
        join(name, ps, origin=(hinge_x, y, zc))
    export("wardrobe")


def lever():
    """Деревянный рычаг на железной пластине. Ручка (Handle) вращается вокруг оси pivot."""
    reset()
    iron = mat("Iron", (0.16, 0.15, 0.14), 1.0, 0.55)
    rust = mat("Rust", (0.34, 0.16, 0.07), 0.4, 0.85)
    wood = mat("Wood", (0.36, 0.22, 0.12), 0.0, 0.62)
    wood_dark = mat("WoodDark", (0.2, 0.12, 0.06), 0.0, 0.7)
    yellow = mat("Yellow", (0.85, 0.62, 0.08), 0.0, 0.5)
    parts = [
        box("plate", (0.24, 0.035, 0.46), (0, 0.0, 1.3), iron, bevel=0.01, segs=3),
        box("plate_rust", (0.2, 0.004, 0.08), (0, -0.019, 1.12), rust, bevel=0.0),
        box("slot", (0.05, 0.01, 0.32), (0, -0.02, 1.3), mat("Dark", (0.02, 0.02, 0.02), 0.0, 0.9), bevel=0.0),
        box("stripe", (0.25, 0.004, 0.03), (0, -0.019, 1.52), yellow, bevel=0.0),
    ]
    for sx in (-1, 1):
        for sz in (-1, 1):
            parts.append(sphere("rivet", 0.012, (sx * 0.09, -0.02, 1.3 + sz * 0.2), iron, scale=(1, 0.5, 1), segs=10))
        parts.append(box("ear", (0.03, 0.07, 0.08), (sx * 0.05, -0.05, 1.3), iron, bevel=0.006))
    parts.append(cyl("pivot", 0.022, 0.14, (0, -0.07, 1.3), iron, rot=(0, math.pi / 2, 0), verts=16))
    join("Base", parts)
    h = [
        box("arm", (0.04, 0.04, 0.38), (0, -0.07, 1.3 + 0.19), wood, bevel=0.008, segs=2),
        cyl("grip", 0.03, 0.14, (0, -0.07, 1.3 + 0.42), wood_dark, verts=16, bevel=0.006),
        cyl("band", 0.032, 0.02, (0, -0.07, 1.3 + 0.35), iron, verts=16),
        cyl("band2", 0.025, 0.02, (0, -0.07, 1.3 + 0.03), iron, verts=16),
    ]
    join("Handle", h, origin=(0, -0.07, 1.3))
    export("lever")


def gate():
    """Железная дверь-решётка на петлях. Створка (Leaf) вращается вокруг левой петли."""
    reset()
    iron = mat("Iron", (0.15, 0.14, 0.13), 1.0, 0.5)
    rust = mat("Rust", (0.36, 0.17, 0.08), 0.5, 0.8)
    brass = mat("Brass", (0.6, 0.45, 0.22), 1.0, 0.4)
    dark = mat("Dark", (0.02, 0.02, 0.02), 0.0, 0.9)
    W, H = 1.12, 2.2
    x0 = -W / 2
    p = []
    # Рама створки из полосы.
    p.append(box("stile_l", (0.06, 0.045, H), (x0 + 0.03, 0, H / 2), iron, bevel=0.006))
    p.append(box("stile_r", (0.06, 0.045, H), (x0 + W - 0.03, 0, H / 2), iron, bevel=0.006))
    p.append(box("rail_t", (W, 0.045, 0.06), (0, 0, H - 0.03), iron, bevel=0.006))
    p.append(box("rail_b", (W, 0.05, 0.1), (0, 0, 0.05), rust, bevel=0.006))
    for z in (0.75, 1.5):
        p.append(box("rail", (W, 0.05, 0.05), (0, 0, z), iron, bevel=0.006))
        for i in range(8):
            x = x0 + 0.08 + (W - 0.16) * i / 7
            p.append(sphere("rivet", 0.011, (x, -0.027, z), iron, scale=(1, 0.5, 1), segs=8))
    # Прутья с остриями сверху.
    n = 8
    for i in range(n):
        x = x0 + 0.1 + (W - 0.2) * i / (n - 1)
        p.append(cyl("bar", 0.014, H - 0.12, (x, 0, H / 2), iron, verts=10))
    # Диагональная распорка от нижней петли к верхнему углу.
    diag = math.hypot(W - 0.1, 0.72)
    p.append(box("brace", (diag, 0.03, 0.04), (0, 0.006, 1.12), rust, bevel=0.004, rot=(0, -math.atan2(0.72, W - 0.1), 0)))
    # Замок со скважиной и скоба-ручка у свободного края.
    p.append(box("lockbox", (0.14, 0.07, 0.22), (x0 + W - 0.12, 0, 1.05), iron, bevel=0.01, segs=2))
    p.append(cyl("keyhole", 0.01, 0.01, (x0 + W - 0.12, -0.037, 1.07), dark, rot=(math.pi / 2, 0, 0), verts=10))
    p.append(torus("ring", 0.05, 0.008, (x0 + W - 0.12, -0.07, 0.95), brass, rot=(0, 0, 0), major=20, minor=8))
    # Ушки петель на створке.
    for z in (0.35, H - 0.35):
        p.append(cyl("knuckle", 0.025, 0.12, (x0, 0, z), iron, verts=12))
    join("Leaf", p, origin=(x0, 0, 0))
    # Неподвижная часть петель на стене.
    q = []
    for z in (0.35, H - 0.35):
        q.append(cyl("pin", 0.018, 0.26, (x0, 0, z), iron, verts=10))
        q.append(box("strap", (0.1, 0.03, 0.06), (x0 - 0.06, 0.02, z), iron, bevel=0.004))
    join("Hinges", q)
    export("gate")


def padlock_big():
    reset()
    brass = mat("Brass", (0.72, 0.55, 0.26), 1.0, 0.35)
    steel = mat("Steel", (0.6, 0.6, 0.62), 1.0, 0.25)
    p = [
        box("body", (0.11, 0.05, 0.1), (0, 0, 0.0), brass, bevel=0.015, segs=3),
        torus("shackle", 0.035, 0.008, (0, 0, 0.065), steel, rot=(math.pi / 2, 0, 0), major=20, minor=8),
        cyl("hole", 0.008, 0.006, (0, -0.026, -0.01), mat("Dark", (0.02, 0.02, 0.02), 0, 0.9), rot=(math.pi / 2, 0, 0), verts=12),
        cyl("hasp", 0.01, 0.16, (0, 0.035, 0.09), steel, rot=(0, math.pi / 2, 0), verts=10),
    ]
    join("Padlock", p)
    export("padlock")


# ------------------------------------------------------------------ предметы

def lockpick():
    reset()
    steel = mat("Steel", (0.75, 0.76, 0.78), 1.0, 0.2)
    grip = mat("Grip", (0.10, 0.10, 0.11), 0.0, 0.6)
    red = mat("Red", (0.6, 0.08, 0.05), 0.0, 0.5)
    p = [
        box("handle", (0.012, 0.004, 0.06), (0, 0, 0.03), grip, bevel=0.002),
        box("shaft", (0.003, 0.0015, 0.075), (0, 0, 0.095), steel, bevel=0.0),
        box("hook", (0.006, 0.0015, 0.004), (0.0015, 0, 0.133), steel, bevel=0.0),
        box("hook2", (0.0025, 0.0015, 0.006), (0.004, 0, 0.13), steel, bevel=0.0),
        cyl("ring", 0.004, 0.0045, (0, 0, 0.003), steel, rot=(math.pi / 2, 0, 0), verts=12),
        box("wrench", (0.004, 0.0015, 0.07), (0.018, 0, 0.045), steel, bevel=0.0, rot=(0, math.radians(8), 0)),
        box("wrench_tip", (0.012, 0.0015, 0.004), (0.024, 0, 0.081), steel, bevel=0.0),
        box("wrench_grip", (0.006, 0.004, 0.03), (0.016, 0, 0.018), red, bevel=0.001),
    ]
    join("Lockpick", p, origin=(0.008, 0, 0.06))
    export("lockpick")


def battery():
    reset()
    body = mat("Label", (0.06, 0.06, 0.07), 0.2, 0.45)
    band = mat("Band", (0.95, 0.55, 0.05), 0.1, 0.4)
    steel = mat("Steel", (0.78, 0.78, 0.8), 1.0, 0.2)
    p = [
        cyl("body", 0.017, 0.06, (0, 0, 0.03), body, verts=32, bevel=0.0015),
        cyl("band", 0.0172, 0.018, (0, 0, 0.046), band, verts=32),
        cyl("cap", 0.0168, 0.002, (0, 0, 0.061), steel, verts=32),
        cyl("nub", 0.0055, 0.003, (0, 0, 0.0635), steel, verts=16),
        cyl("bottom", 0.0165, 0.0015, (0, 0, -0.0005), steel, verts=32),
    ]
    join("Battery", p, origin=(0, 0, 0.032))
    export("battery")


def vitamins():
    reset()
    bottle = mat("Bottle", (0.55, 0.32, 0.12), 0.0, 0.25)
    cap = mat("Cap", (0.92, 0.92, 0.9), 0.0, 0.5)
    label = mat("Label", (0.9, 0.86, 0.72), 0.0, 0.7)
    cross = mat("Cross", (0.75, 0.08, 0.06), 0.0, 0.5)
    p = [
        cyl("bottle", 0.022, 0.06, (0, 0, 0.03), bottle, verts=32, bevel=0.003),
        cyl("neck", 0.016, 0.008, (0, 0, 0.064), bottle, verts=24),
        cyl("cap", 0.019, 0.016, (0, 0, 0.074), cap, verts=32, bevel=0.002),
        cyl("label", 0.0223, 0.032, (0, 0, 0.03), label, verts=32),
        box("cross_v", (0.006, 0.002, 0.018), (0, -0.0225, 0.03), cross, bevel=0.0),
        box("cross_h", (0.018, 0.002, 0.006), (0, -0.0225, 0.03), cross, bevel=0.0),
    ]
    for i in range(24):
        a = i / 24 * math.tau
        p.append(box("ridge", (0.002, 0.002, 0.014), (math.cos(a) * 0.0195, math.sin(a) * 0.0195, 0.074), cap, bevel=0.0, rot=(0, 0, a)))
    join("Vitamins", p, origin=(0, 0, 0.04))
    export("vitamins")


def nvg():
    reset()
    body = mat("Olive", (0.16, 0.18, 0.12), 0.2, 0.55)
    black = mat("Black", (0.03, 0.03, 0.03), 0.0, 0.5)
    lens = mat("Lens", (0.05, 0.25, 0.08), 0.0, 0.05, emit=(0.2, 1.0, 0.3), emit_strength=2.0)
    strap = mat("Strap", (0.07, 0.07, 0.06), 0.0, 0.9)
    p = [
        box("bridge", (0.11, 0.04, 0.035), (0, 0, 0.0), body, bevel=0.008, segs=3),
        box("mount", (0.03, 0.03, 0.05), (0, 0.02, 0.03), black, bevel=0.005),
    ]
    for sx in (-1, 1):
        p.append(cyl("tube", 0.018, 0.075, (sx * 0.032, -0.03, 0.0), body, rot=(math.pi / 2, 0, 0), verts=24, bevel=0.002))
        p.append(cyl("ring", 0.02, 0.012, (sx * 0.032, -0.068, 0.0), black, rot=(math.pi / 2, 0, 0), verts=24))
        p.append(cyl("lens", 0.0155, 0.004, (sx * 0.032, -0.075, 0.0), lens, rot=(math.pi / 2, 0, 0), verts=24))
        p.append(cyl("eyecup", 0.017, 0.02, (sx * 0.032, 0.025, 0.0), black, rot=(math.pi / 2, 0, 0), verts=24, r2=0.02))
    p.append(cyl("knob", 0.008, 0.012, (0.062, 0.0, 0.008), black, rot=(0, math.pi / 2, 0), verts=12))
    p.append(torus("strap", 0.07, 0.006, (0, 0.06, 0.0), strap, rot=(0, 0, 0), major=24, minor=6))
    join("NVG", p, origin=(0, 0, 0))
    export("nvg")


def key():
    reset()
    brass = mat("Brass", (0.82, 0.64, 0.30), 1.0, 0.3)
    p = [
        torus("bow", 0.014, 0.0035, (0, 0, 0.0), brass, rot=(math.pi / 2, 0, 0), major=20, minor=8),
        cyl("shaft", 0.0028, 0.06, (0, 0, -0.045), brass, verts=10),
        box("bit1", (0.012, 0.003, 0.006), (0.006, 0, -0.068), brass, bevel=0.0),
        box("bit2", (0.008, 0.003, 0.005), (0.004, 0, -0.058), brass, bevel=0.0),
        cyl("collar", 0.0045, 0.004, (0, 0, -0.016), brass, verts=12),
    ]
    join("Key", p, origin=(0, 0, -0.03))
    export("key")


def coins():
    reset()
    gold = mat("Coin", (0.86, 0.68, 0.30), 1.0, 0.28)
    silver = mat("Silver", (0.75, 0.75, 0.76), 1.0, 0.3)
    p = []
    for i in range(6):
        p.append(cyl("coin", 0.012, 0.003, (0.001 * (i % 2), 0.0008 * i, 0.0016 + i * 0.0032), gold if i % 3 else silver, verts=24, rot=(0.04 * (i - 2), 0.03 * i, 0)))
    p.append(cyl("coin", 0.012, 0.003, (0.022, -0.004, 0.0016), silver, verts=24))
    p.append(cyl("coin", 0.012, 0.003, (0.012, 0.018, 0.0016), gold, verts=24))
    join("Coins", p, origin=(0.008, 0.004, 0.008))
    export("coins")


def flashlight_pro():
    reset()
    alu = mat("Alu", (0.10, 0.11, 0.12), 0.9, 0.35)
    knurl = mat("Knurl", (0.06, 0.06, 0.07), 0.8, 0.6)
    orange = mat("Orange", (0.95, 0.45, 0.05), 0.0, 0.5)
    glass = mat("Glass", (0.8, 0.85, 0.9), 0.0, 0.05, emit=(1.0, 0.95, 0.8), emit_strength=1.5)
    refl = mat("Reflector", (0.9, 0.9, 0.92), 1.0, 0.08)
    p = [
        cyl("tail", 0.0145, 0.03, (0, 0, -0.07), alu, verts=32, bevel=0.002),
        cyl("body", 0.0135, 0.09, (0, 0, -0.01), knurl, verts=32),
        cyl("neck", 0.0135, 0.02, (0, 0, 0.045), alu, verts=32, r2=0.019),
        cyl("head", 0.021, 0.035, (0, 0, 0.072), alu, verts=32, bevel=0.002),
        cyl("bezel", 0.0215, 0.006, (0, 0, 0.092), orange, verts=32),
        cyl("refl", 0.018, 0.004, (0, 0, 0.088), refl, verts=32),
        cyl("lens", 0.018, 0.002, (0, 0, 0.0955), glass, verts=32),
        cyl("button", 0.007, 0.006, (0, 0, -0.088), orange, verts=16, bevel=0.001),
        box("clip", (0.006, 0.003, 0.05), (0, 0.0155, -0.045), alu, bevel=0.001),
    ]
    for i in range(16):
        a = i / 16 * math.tau
        p.append(box("fin", (0.003, 0.003, 0.02), (math.cos(a) * 0.021, math.sin(a) * 0.021, 0.07), alu, bevel=0.0, rot=(0, 0, a)))
    for z in (-0.04, -0.02, 0.0, 0.02):
        p.append(torus("grip", 0.0138, 0.0012, (0, 0, z), alu, major=24, minor=6))
    join("FlashlightPro", p, origin=(0, 0, 0))
    export("flashlight_pro")


def shop_counter():
    reset()
    wood = mat("Wood", (0.24, 0.15, 0.09), 0.0, 0.5)
    top = mat("Top", (0.12, 0.08, 0.05), 0.0, 0.35)
    felt = mat("Felt", (0.18, 0.05, 0.05), 0.0, 0.95)
    brass = mat("Brass", (0.78, 0.6, 0.3), 1.0, 0.3)
    W, D, H = 2.6, 0.7, 1.0
    p = [
        box("base", (W, D, H - 0.05), (0, 0, (H - 0.05) / 2), wood, bevel=0.01, segs=3),
        box("top", (W + 0.06, D + 0.06, 0.05), (0, 0, H - 0.025), top, bevel=0.012, segs=3),
        box("kick", (W - 0.04, 0.02, 0.1), (0, -D / 2 - 0.005, 0.05), top, bevel=0.004),
    ]
    for i in range(3):
        x = -W / 3 + i * W / 3
        p.append(box("panel", (W / 3 - 0.14, 0.012, H - 0.3), (x, -D / 2 - 0.004, H / 2), top, bevel=0.004))
        p.append(box("felt", (0.5, 0.36, 0.008), (x, 0, H + 0.004), felt, bevel=0.002))
        p.append(cyl("bell", 0.0, 0.0, (x, 0, H), brass) if False else box("tag", (0.12, 0.004, 0.05), (x, -D / 2 - 0.035, H - 0.1), brass, bevel=0.002))
    join("Counter", p)
    export("shop_counter")


if __name__ == "__main__":
    import os
    os.makedirs(OUT, exist_ok=True)
    for f in (nightstand, wardrobe, lever, gate, padlock_big, lockpick, battery, vitamins, nvg, key, coins, flashlight_pro, shop_counter):
        f()
