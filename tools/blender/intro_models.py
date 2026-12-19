"""Модели и анимации вступительной катсцены LIMINAL (лес → провал → подвал).

Запуск (из папки проекта):
    blender -b -P tools/blender/intro_models.py -- assets/intro
    (или python с модулем bpy: python tools/blender/intro_models.py assets/intro)

Делает четыре файла в assets/intro/:
  intro_forest.glb  — лес, тропа, земля с дырой, куски земли Chunk_01..16,
                      трещины Crack_1..8, шахта провала с корнями.
  intro_arms.glb    — две руки (кожа + рукава куртки) на скелете "Arms",
                      клипы: Idle, Reach (правая рука тянется и хватает камеру),
                      Wipe (левая рука рукавом протирает объектив).
  intro_camera.glb  — пустышка CamRig с клипом Intro: весь путь камеры
                      (прогулка, провал, падение, камера лежит на полу, её
                      поднимают). 30 кадров/с, 1140 кадров = 38 с.
  intro_source.blend — всё то же в одном .blend, чтобы править руками.

Система координат: Godot (x, y, z) = Blender (x, z, -y). Камера в Blender
«смотрит» вдоль +Y своей пустышки (в Godot это -Z, как у Camera3D).
Руки — в пространстве камеры: начало координат = объектив, камера смотрит вдоль +Y.
"""
import math
import os
import random
import sys

import bpy
import bmesh
from mathutils import Euler, Matrix, Vector

PI = math.pi
FPS = 30
OUT = sys.argv[-1] if len(sys.argv) > 1 and not sys.argv[-1].endswith(".py") else "/tmp/intro"
os.makedirs(OUT, exist_ok=True)
_mats = {}


def G(x, y, z):
    """Точка из координат Godot в координаты Blender."""
    return Vector((x, -z, y))


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _mats.clear()
    bpy.context.scene.render.fps = FPS


def mat(name, color, metal=0.0, rough=0.7, emit=None, emit_strength=0.0):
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


def new_obj(name, bm, materials):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for m in materials:
        me.materials.append(m)
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    for p in me.polygons:
        p.use_smooth = True
    return o


def bm_cone(bm, r1, r2, depth, base, segs=8, mat_index=0, rot=None, jitter=0.0, rng=None):
    """Конус/цилиндр в bmesh: от base вверх (по +Z Blender) на depth."""
    m = Matrix.Translation(base + Vector((0, 0, depth / 2)))
    if rot is not None:
        m = Matrix.Translation(base) @ rot.to_matrix().to_4x4() @ Matrix.Translation((0, 0, depth / 2))
    res = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r1, radius2=r2, depth=depth, matrix=m)
    for v in res["verts"]:
        if jitter and rng:
            v.co += Vector((rng.uniform(-jitter, jitter), rng.uniform(-jitter, jitter), rng.uniform(-jitter, jitter) * 0.5))
    for f in {f for v in res["verts"] for f in v.link_faces}:
        f.material_index = mat_index
    return res


def keyframe_all(obj, data_path, frame, value, interp="BEZIER"):
    setattr(obj, data_path, value)
    obj.keyframe_insert(data_path=data_path, frame=frame)


def set_interp(action, interp="BEZIER"):
    try:
        curves = action.fcurves
    except Exception:
        curves = []
        for layer in action.layers:
            for strip in layer.strips:
                for bag in strip.channelbags:
                    curves.extend(bag.fcurves)
    for fc in curves:
        for kp in fc.keyframe_points:
            kp.interpolation = interp


def export(name, anim_mode="ACTIONS"):
    path = f"{OUT}/{name}.glb"
    bpy.ops.object.select_all(action="SELECT")
    kw = dict(filepath=path, export_format="GLB", export_apply=True, use_selection=False, export_yup=True,
              export_animations=True, export_animation_mode=anim_mode, export_force_sampling=True,
              export_frame_range=False, export_anim_single_armature=True)
    try:
        bpy.ops.export_scene.gltf(**kw)
    except TypeError:
        kw.pop("export_anim_single_armature", None)
        bpy.ops.export_scene.gltf(**kw)
    print("EXPORTED", path)


# ============================================================ лес

HOLE_Z = -28.0        # центр дыры (Godot z)
HOLE_HALF = 1.6       # дыра 3.2 × 3.2 м
SHAFT_R = 2.5
SHAFT_BOTTOM = -27.1  # верх потолка подвала (Godot y)
STEP = 0.8


def ground_height(x, z):
    h = 0.22 * math.sin(x * 0.31 + 1.3) * math.cos(z * 0.27 - 0.4)
    h += 0.12 * math.sin(x * 0.83 + z * 0.51)
    h += 0.05 * math.sin(x * 2.3 - z * 1.7)
    d = abs(x - path_x(z))
    flat = min(1.0, max(0.0, (d - 1.2) / 2.5))
    near_hole = math.hypot(x, z - HOLE_Z)
    flat *= min(1.0, max(0.0, (near_hole - 2.6) / 3.0))
    return h * flat + (0.25 * flat * min(1.0, d / 12.0))


def path_x(z):
    # Тропа слегка петляет, у дыры — прямая.
    k = min(1.0, max(0.0, (z - HOLE_Z - 3.0) / 10.0))
    return 0.55 * math.sin(z * 0.17) * k


def forest():
    reset()
    rng = random.Random(499)
    moss = mat("ForestFloor", (0.2, 0.2, 0.1), 0.0, 0.95)
    dirt = mat("PathDirt", (0.32, 0.23, 0.15), 0.0, 0.95)
    soil = mat("Soil", (0.13, 0.09, 0.06), 0.0, 1.0)
    rock = mat("ShaftRock", (0.16, 0.14, 0.13), 0.0, 0.95)
    bark = mat("PineBark", (0.24, 0.17, 0.12), 0.0, 0.9)
    needles = mat("PineNeedles", (0.08, 0.15, 0.08), 0.0, 0.9)
    birch = mat("BirchBark", (0.62, 0.60, 0.55), 0.0, 0.8)
    leaves = mat("BushLeaves", (0.14, 0.19, 0.08), 0.0, 0.9)
    crack = mat("Crack", (0.05, 0.035, 0.025), 0.0, 1.0)
    root_m = mat("Roots", (0.18, 0.12, 0.08), 0.0, 0.9)

    # --- Земля: сетка с шагом 0.8 м, дыра 3.2 × 3.2 точно по линиям сетки.
    bm = bmesh.new()
    x0, x1 = -40.0, 40.0
    z0, z1 = 12.0, -52.0
    nx = int((x1 - x0) / STEP)
    nz = int((z0 - z1) / STEP)
    verts = {}
    for iz in range(nz + 1):
        for ix in range(nx + 1):
            x = x0 + ix * STEP
            z = z0 - iz * STEP
            verts[(ix, iz)] = bm.verts.new(G(x, ground_height(x, z), z))
    for iz in range(nz):
        for ix in range(nx):
            cx = x0 + (ix + 0.5) * STEP
            cz = z0 - (iz + 0.5) * STEP
            if abs(cx) < HOLE_HALF and abs(cz - HOLE_Z) < HOLE_HALF:
                continue  # дыра
            f = bm.faces.new((verts[(ix, iz)], verts[(ix + 1, iz)], verts[(ix + 1, iz + 1)], verts[(ix, iz + 1)]))
            f.material_index = 1 if abs(cx - path_x(cz)) < 1.0 + 0.25 * math.sin(cz * 1.3) else 0
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for f in bm.faces:
        if f.normal.z < 0:
            f.normal_flip()
    ground = new_obj("Ground", bm, [moss, dirt])

    # --- Куски земли над дырой: 4 × 4 с неровными внутренними вершинами.
    jit = {}
    for j in range(5):
        for i in range(5):
            x = -HOLE_HALF + i * STEP
            z = HOLE_Z - HOLE_HALF + j * STEP
            if 0 < i < 4 and 0 < j < 4:
                x += rng.uniform(-0.22, 0.22)
                z += rng.uniform(-0.22, 0.22)
            jit[(i, j)] = (x, z)
    n = 0
    for j in range(4):
        for i in range(4):
            n += 1
            corners = [jit[(i, j)], jit[(i + 1, j)], jit[(i + 1, j + 1)], jit[(i, j + 1)]]
            cx = sum(c[0] for c in corners) / 4
            cz = sum(c[1] for c in corners) / 4
            th = rng.uniform(0.28, 0.4)
            bm = bmesh.new()
            top = [bm.verts.new(G(x - cx, 0.0, z - cz)) for x, z in corners]
            bot = [bm.verts.new(G((x - cx) * 0.85, -th, (z - cz) * 0.85)) for x, z in corners]
            ft = bm.faces.new(top)
            ft.material_index = 0
            fb = bm.faces.new(list(reversed(bot)))
            fb.material_index = 1
            for k in range(4):
                fs = bm.faces.new((top[k], bot[k], bot[(k + 1) % 4], top[(k + 1) % 4]))
                fs.material_index = 1
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            o = new_obj("Chunk_%02d" % n, bm, [dirt, soil])
            for p in o.data.polygons:
                p.use_smooth = False
            o.location = G(cx, 0.0, cz)

    # --- Трещины: ломаные полосы от центра дыры по кускам и за край.
    for k in range(8):
        a = k * TAU8 + rng.uniform(-0.3, 0.3)
        length = rng.uniform(1.6, 3.2)
        pts = []
        r = 0.05
        ang = a
        while r < length:
            pts.append((math.cos(ang) * r, math.sin(ang) * r))
            r += rng.uniform(0.18, 0.35)
            ang += rng.uniform(-0.35, 0.35)
        bm = bmesh.new()
        prev = None
        for idx, (px, pz) in enumerate(pts):
            w = 0.018 * (1.0 - idx / len(pts)) + 0.005
            if idx + 1 < len(pts):
                dx, dz = pts[idx + 1][0] - px, pts[idx + 1][1] - pz
            else:
                dx, dz = px - pts[idx - 1][0], pz - pts[idx - 1][1]
            ln = math.hypot(dx, dz) or 1.0
            nxv, nzv = -dz / ln * w, dx / ln * w
            gx, gz = px, HOLE_Z + pz
            y = (ground_height(gx, gz) if (abs(gx) >= HOLE_HALF or abs(gz - HOLE_Z) >= HOLE_HALF) else 0.0) + 0.012
            a1 = bm.verts.new(G(gx + nxv, y, gz + nzv))
            a2 = bm.verts.new(G(gx - nxv, y, gz - nzv))
            if prev:
                bm.faces.new((prev[0], prev[1], a2, a1))
            prev = (a1, a2)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        for f in bm.faces:
            if f.normal.z < 0:
                f.normal_flip()
        new_obj("Crack_%d" % (k + 1), bm, [crack])

    # --- Шахта провала: неровная труба, нормали внутрь, корни сверху.
    bm = bmesh.new()
    segs = 18
    rings = []
    y = -0.05
    ring_i = 0
    while y > SHAFT_BOTTOM - 0.01:
        ring = []
        for s in range(segs):
            ang = s / segs * 2 * PI
            r = SHAFT_R + 0.35 * math.sin(ang * 3 + y * 0.7) + rng.uniform(-0.2, 0.2) + (0.4 if ring_i == 0 else 0.0)
            ring.append(bm.verts.new(G(math.cos(ang) * r, y, HOLE_Z + math.sin(ang) * r)))
        rings.append(ring)
        y -= 1.5
        ring_i += 1
        if y < SHAFT_BOTTOM:
            y = SHAFT_BOTTOM
            ring = []
            for s in range(segs):
                ang = s / segs * 2 * PI
                ring.append(bm.verts.new(G(math.cos(ang) * SHAFT_R, y, HOLE_Z + math.sin(ang) * SHAFT_R)))
            rings.append(ring)
            break
    for i in range(len(rings) - 1):
        for s in range(segs):
            f = bm.faces.new((rings[i][s], rings[i][(s + 1) % segs], rings[i + 1][(s + 1) % segs], rings[i + 1][s]))
            f.material_index = 0 if i < 3 else 1
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    # Нормали — внутрь шахты.
    for f in bm.faces:
        c = f.calc_center_median()
        out = Vector((c.x, c.y - (-HOLE_Z), 0))
        if f.normal.dot(out) > 0:
            f.normal_flip()
    # Кольцо земли между краем дыры и шахтой (сверху вниз «срез» почвы).
    new_obj("Shaft", bm, [soil, rock])
    bm = bmesh.new()
    for k in range(26):
        ang = rng.uniform(0, 2 * PI)
        r = SHAFT_R - 0.1
        top = G(math.cos(ang) * r, rng.uniform(-0.3, -1.5), HOLE_Z + math.sin(ang) * r)
        ln = rng.uniform(0.6, 2.2)
        tilt = Euler((rng.uniform(-0.4, 0.4), rng.uniform(-0.4, 0.4), 0))
        bm_cone(bm, 0.012, rng.uniform(0.03, 0.06), ln, top - Vector((0, 0, ln)), segs=5, rot=tilt)
    new_obj("Roots", bm, [root_m])

    # --- Деревья: сосны, берёзы, сухие стволы. Склеены по материалу.
    trees_bm = bmesh.new()
    spots = []
    tries = 0
    while len(spots) < 240 and tries < 6000:
        tries += 1
        x = rng.uniform(-36, 36)
        z = rng.uniform(-50, 10)
        if abs(x - path_x(z)) < 2.4 + rng.uniform(0, 1.5):
            continue
        if math.hypot(x, z - HOLE_Z) < 4.5:
            continue
        if any((x - sx) ** 2 + (z - sz) ** 2 < 2.4 ** 2 for sx, sz, _ in spots):
            continue
        kind = "pine" if rng.random() < 0.62 else ("birch" if rng.random() < 0.7 else "dead")
        spots.append((x, z, kind))
    for x, z, kind in spots:
        base = G(x, ground_height(x, z) - 0.1, z)
        lean = Euler((rng.uniform(-0.05, 0.05), rng.uniform(-0.05, 0.05), 0))
        if kind == "pine":
            h = rng.uniform(9, 15)
            r = rng.uniform(0.16, 0.3)
            bm_cone(trees_bm, r, r * 0.25, h, base, segs=7, mat_index=0, rot=lean)
            layers = rng.randint(5, 8)
            for li in range(layers):
                t = li / layers
                zz = h * (0.3 + 0.68 * t)
                rad = (1.0 - t) * rng.uniform(1.5, 2.3) + 0.3
                bm_cone(trees_bm, rad, 0.05, rad * 1.25, base + Vector((0, 0, zz - rad * 0.3)), segs=8, mat_index=1,
                        rot=Euler((lean.x, lean.y, rng.uniform(0, 3.14))), jitter=0.12, rng=rng)
        elif kind == "birch":
            h = rng.uniform(8, 12)
            r = rng.uniform(0.1, 0.17)
            bm_cone(trees_bm, r, r * 0.3, h, base, segs=7, mat_index=2, rot=lean)
            for bi in range(rng.randint(4, 7)):
                zz = rng.uniform(h * 0.4, h * 0.9)
                tilt = Euler((rng.uniform(0.7, 1.2), 0, rng.uniform(0, 2 * PI)))
                bm_cone(trees_bm, 0.04, 0.01, rng.uniform(1.2, 2.6), base + Vector((0, 0, zz)), segs=5, mat_index=2, rot=tilt)
            # Редкая крона — пара «облаков» листвы.
            for ci in range(rng.randint(2, 4)):
                c = base + Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(h * 0.65, h)))
                res = bmesh.ops.create_icosphere(trees_bm, subdivisions=1, radius=rng.uniform(1.0, 1.7),
                                                 matrix=Matrix.Translation(c) @ Matrix.Diagonal((1, 1, 0.7, 1)))
                for f in {f for v in res["verts"] for f in v.link_faces}:
                    f.material_index = 3
        else:
            h = rng.uniform(5, 9)
            r = rng.uniform(0.12, 0.22)
            bm_cone(trees_bm, r, r * 0.4, h, base, segs=6, mat_index=0, rot=Euler((rng.uniform(-0.12, 0.12), rng.uniform(-0.12, 0.12), 0)))
            for bi in range(rng.randint(3, 6)):
                zz = rng.uniform(h * 0.3, h * 0.95)
                tilt = Euler((rng.uniform(0.5, 1.3), 0, rng.uniform(0, 2 * PI)))
                bm_cone(trees_bm, 0.05, 0.01, rng.uniform(0.8, 2.0), base + Vector((0, 0, zz)), segs=5, mat_index=0, rot=tilt)
    new_obj("Trees", trees_bm, [bark, needles, birch, leaves])

    # --- Кусты и папоротник по краям тропы, камни, упавшее бревно.
    bm = bmesh.new()
    for k in range(170):
        z = rng.uniform(-48, 10)
        side = rng.choice((-1, 1))
        x = path_x(z) + side * rng.uniform(1.4, 9.0)
        if math.hypot(x, z - HOLE_Z) < 3.4:
            continue
        r = rng.uniform(0.35, 0.9)
        c = G(x, ground_height(x, z) + r * 0.25, z)
        bmesh.ops.create_icosphere(bm, subdivisions=1, radius=r, matrix=Matrix.Translation(c) @ Matrix.Diagonal((1.0, rng.uniform(0.8, 1.2), 0.55, 1)))
    for v in bm.verts:
        v.co += Vector((rng.uniform(-0.08, 0.08), rng.uniform(-0.08, 0.08), rng.uniform(-0.05, 0.05)))
    new_obj("Bushes", bm, [leaves])
    bm = bmesh.new()
    for k in range(40):
        z = rng.uniform(-48, 10)
        x = path_x(z) + rng.choice((-1, 1)) * rng.uniform(1.3, 12.0)
        if math.hypot(x, z - HOLE_Z) < 3.4:
            continue
        r = rng.uniform(0.15, 0.6)
        bmesh.ops.create_icosphere(bm, subdivisions=1, radius=r,
                                   matrix=Matrix.Translation(G(x, ground_height(x, z), z)) @ Matrix.Diagonal((1.3, 1.0, 0.6, 1)))
    for v in bm.verts:
        v.co += Vector((rng.uniform(-0.06, 0.06),) * 3)
    log_base = G(2.3, ground_height(2.3, -14) + 0.18, -14)
    bm_cone(bm, 0.24, 0.2, 5.5, log_base, segs=8, rot=Euler((PI / 2, 0, 0.5)))
    new_obj("Rocks", bm, [rock])
    for o in bpy.data.objects:
        if o.name.startswith("Rocks"):
            for p in o.data.polygons:
                p.use_smooth = False
    export("intro_forest")
    return spots


TAU8 = 2 * PI / 8


# ============================================================ руки

SKIN = (0.62, 0.45, 0.36)
SLEEVE = (0.10, 0.11, 0.13)


def arms():
    reset()
    skin = mat("Skin", SKIN, 0.0, 0.62)
    sleeve = mat("JacketSleeve", SLEEVE, 0.0, 0.85)
    cuff = mat("JacketCuff", (0.07, 0.07, 0.08), 0.0, 0.9)

    arm_data = bpy.data.armatures.new("Arms")
    rig = bpy.data.objects.new("Arms", arm_data)
    bpy.context.scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones
    root = eb.new("Root")
    root.head = (0, 0, 0)
    root.tail = (0, 0.1, 0)
    fingers = {"Index": (-0.028, 0.045, 0.026), "Middle": (-0.009, 0.05, 0.029), "Ring": (0.01, 0.046, 0.026), "Pinky": (0.028, 0.038, 0.02)}
    for side, sgn in (("R", 1.0), ("L", -1.0)):
        ctrl = eb.new(f"{side}_Arm")         # управляющая кость: точка хвата у ладони
        ctrl.head = (0, 0.25, 0)
        ctrl.tail = (0, 0.35, 0)
        ctrl.parent = root
        fore = eb.new(f"{side}_Fore")
        fore.head = (0, 0.62, 0)
        fore.tail = (0, 0.33, 0)
        fore.parent = ctrl
        hand = eb.new(f"{side}_Hand")
        hand.head = (0, 0.33, 0)
        hand.tail = (0, 0.25, 0)
        hand.parent = fore
        hand.use_connect = True
        for fname, (fx, l1, l2) in fingers.items():
            fx *= sgn
            b1 = eb.new(f"{side}_{fname}1")
            b1.head = (fx, 0.25, 0)
            b1.tail = (fx, 0.25 - l1 * 0.55, 0)
            b1.parent = hand
            b2 = eb.new(f"{side}_{fname}2")
            b2.head = b1.tail
            b2.tail = (fx, 0.25 - l1 * 0.55 - l2, 0)
            b2.parent = b1
            b2.use_connect = True
        t1 = eb.new(f"{side}_Thumb1")
        t1.head = (-0.036 * sgn * -1 if False else 0.04 * sgn * -1, 0.3, -0.008)
        t1.tail = (0.058 * sgn * -1, 0.27, -0.012)
        t1.parent = hand
        t2 = eb.new(f"{side}_Thumb2")
        t2.head = t1.tail
        t2.tail = (0.07 * sgn * -1, 0.24, -0.014)
        t2.parent = t1
        t2.use_connect = True
    # Правая рука: большой палец со стороны +X (рука ладонью вниз, к камере).
    bpy.ops.object.mode_set(mode="OBJECT")

    # Меш: каждая часть целиком «прибита» к своей кости (жёсткая привязка).
    parts = []

    def part(bone, bm_fn, m):
        bm = bmesh.new()
        bm_fn(bm)
        o = new_obj(bone + "_mesh", bm, [m])
        vg = o.vertex_groups.new(name=bone)
        vg.add([v.index for v in o.data.vertices], 1.0, "REPLACE")
        parts.append(o)
        return o

    def tube(bm, a, b, r1, r2, segs=10):
        a = Vector(a)
        b = Vector(b)
        d = b - a
        rot = d.to_track_quat("Z", "Y")
        m = Matrix.Translation(a) @ rot.to_matrix().to_4x4() @ Matrix.Translation((0, 0, d.length / 2))
        bmesh.ops.create_cone(bm, cap_ends=True, segments=segs, radius1=r1, radius2=r2, depth=d.length, matrix=m)

    def ball(bm, c, r, scale=(1, 1, 1)):
        bmesh.ops.create_uvsphere(bm, u_segments=10, v_segments=6, radius=r,
                                  matrix=Matrix.Translation(Vector(c)) @ Matrix.Diagonal((*scale, 1)))

    for side, sgn in (("R", 1.0), ("L", -1.0)):
        long_sleeve = side == "L"   # левой рукой трут объектив рукавом
        # Рукав (на предплечье), манжета.
        end = 0.27 if long_sleeve else 0.345
        part(f"{side}_Fore", lambda bm, e=end: tube(bm, (0, 0.75, 0), (0, e, 0), 0.06, 0.047, 14), sleeve)
        part(f"{side}_Fore", lambda bm, e=end: tube(bm, (0, e + 0.03, 0), (0, e - 0.005, 0), 0.051, 0.05, 14), cuff)
        # Локоть и плечо уходят за кадр, чтобы не было видно обрезанного рукава.
        part(f"{side}_Fore", lambda bm: (ball(bm, (0, 0.75, 0), 0.062), tube(bm, (0, 0.75, 0), (0.12 * sgn, 1.9, 0.45), 0.064, 0.075, 14)), sleeve)
        if long_sleeve:
            # Свисающий край рукава закрывает ладонь.
            part(f"{side}_Hand", lambda bm: tube(bm, (0, 0.27, 0), (0, 0.215, 0.004), 0.05, 0.046, 14), sleeve)
        # Ладонь.
        def palm(bm):
            bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation((0, 0.29, 0)) @ Matrix.Diagonal((0.085, 0.085, 0.028, 1)))
            bmesh.ops.bevel(bm, geom=list(bm.verts) + list(bm.edges), offset=0.009, segments=2, affect="EDGES")
        part(f"{side}_Hand", palm, skin)
        part(f"{side}_Hand", lambda bm: tube(bm, (0, 0.345, 0), (0, 0.325, 0), 0.034, 0.038, 12), skin)  # запястье
        for fname, (fx, l1, l2) in fingers.items():
            fx *= sgn
            r = 0.0095 if fname != "Pinky" else 0.008
            y0 = 0.25
            y1 = 0.25 - l1 * 0.55
            y2 = y1 - l2
            part(f"{side}_{fname}1", lambda bm, a=y0, b=y1, x=fx, rr=r: (tube(bm, (x, a + 0.008, 0), (x, b, 0), rr, rr * 0.95, 8), ball(bm, (x, b, 0), rr * 0.95)), skin)
            part(f"{side}_{fname}2", lambda bm, a=y1, b=y2, x=fx, rr=r: (tube(bm, (x, a, 0), (x, b, 0), rr * 0.95, rr * 0.85, 8), ball(bm, (x, b, 0), rr * 0.85, (1, 1.15, 0.8))), skin)
        tx = -sgn
        part(f"{side}_Thumb1", lambda bm, s=tx: (tube(bm, (0.03 * s, 0.305, -0.006), (0.058 * s, 0.27, -0.012), 0.012, 0.011, 8), ball(bm, (0.058 * s, 0.27, -0.012), 0.011)), skin)
        part(f"{side}_Thumb2", lambda bm, s=tx: (tube(bm, (0.058 * s, 0.27, -0.012), (0.07 * s, 0.24, -0.014), 0.011, 0.0095, 8), ball(bm, (0.07 * s, 0.24, -0.014), 0.0095, (1, 1.1, 0.8))), skin)

    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    body = bpy.context.active_object
    body.name = "ArmsMesh"
    body.data.name = "ArmsMesh"
    for p in body.data.polygons:
        p.use_smooth = True
    mod = body.modifiers.new("Armature", "ARMATURE")
    mod.object = rig
    body.parent = rig

    # --- Клипы. Позы: (кадр, {кость: (loc, rot_deg)}).
    rig.animation_data_create()
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="POSE")
    pb = rig.pose.bones
    for b in pb:
        b.rotation_mode = "XYZ"
    away = (0, 0.6, -2.5)

    def finger_curl(side, deg, thumb=None):
        out = {}
        for fname in fingers:
            out[f"{side}_{fname}1"] = (None, (-deg, 0, 0))
            out[f"{side}_{fname}2"] = (None, (-deg * 1.2, 0, 0))
        t = deg * 0.6 if thumb is None else thumb
        out[f"{side}_Thumb1"] = (None, (0, 0, t * 0.5 * (1 if side == "R" else -1)))
        out[f"{side}_Thumb2"] = (None, (-t * 0.8, 0, 0))
        return out

    def pose(frame, items):
        for name, (loc, rot) in items.items():
            b = pb[name]
            if loc is not None:
                b.location = Vector(loc) - Vector((0, 0.25, 0)) if name.endswith("_Arm") else Vector(loc)
                b.keyframe_insert("location", frame=frame)
            if rot is not None:
                b.rotation_euler = Euler([math.radians(a) for a in rot])
                b.keyframe_insert("rotation_euler", frame=frame)

    def make_action(name, keys):
        act = bpy.data.actions.new(name)
        act.use_fake_user = True
        rig.animation_data.action = act
        for b in pb:
            b.location = (0, 0, 0)
            b.rotation_euler = (0, 0, 0)
        for frame, items in keys:
            pose(frame, items)
        set_interp(act, "BEZIER")
        track = rig.animation_data.nla_tracks.new()
        track.name = name
        track.strips.new(name, 1, act)
        rig.animation_data.action = None
        return act

    idle = {"R_Arm": (away, (0, 0, 0)), "L_Arm": (away, (0, 0, 0))}
    make_action("Idle", [(1, idle), (10, idle)])

    # Reach: правая рука ладонью вниз тянется к объективу из глубины кадра и
    # хватает корпус камеры (уходит за край кадра снизу слева). 2.6 с.
    reach = [
        (1, {"R_Arm": ((-0.45, 1.3, 0.75), (40, 0, -22)), "L_Arm": (away, (0, 0, 0)), **finger_curl("R", 12)}),
        (22, {"R_Arm": ((-0.28, 0.9, 0.42), (36, 0, -16)), **finger_curl("R", 8)}),
        (42, {"R_Arm": ((-0.12, 0.5, 0.16), (30, -8, -10)), **finger_curl("R", 2, thumb=-10)}),
        (56, {"R_Arm": ((-0.06, 0.3, 0.07), (26, -12, -6)), **finger_curl("R", 18)}),
        (66, {"R_Arm": ((-0.05, 0.2, 0.1), (24, -14, -4)), **finger_curl("R", 62)}),
        (78, {"R_Arm": ((-0.05, 0.19, 0.11), (24, -14, -4)), **finger_curl("R", 72)}),
    ]
    make_action("Reach", reach)

    # Wipe: левая рука, пальцы вверх, ладонь (в рукаве) к камере, два прохода
    # по объективу слева направо и обратно. 4 с.
    up = (-90, 0, 0)
    wipe = [
        (1, {"L_Arm": ((-0.7, 0.4, -0.45), (-70, 0, 25)), "R_Arm": (away, (0, 0, 0)), **finger_curl("L", 55, thumb=40)}),
        (14, {"L_Arm": ((-0.2, 0.17, -0.01), (-88, 0, 12))}),
        (30, {"L_Arm": ((0.17, 0.15, 0.04), (-92, -18, -8))}),
        (46, {"L_Arm": ((-0.14, 0.15, 0.03), (-90, 16, 12))}),
        (62, {"L_Arm": ((0.16, 0.155, 0.045), (-92, -14, -10))}),
        (76, {"L_Arm": ((0.0, 0.17, 0.0), (-88, 6, 4))}),
        (96, {"L_Arm": ((0.45, 0.35, -0.45), (-70, -10, -25))}),
        (120, {"L_Arm": ((0.8, 0.5, -0.8), (-60, -10, -30))}),
    ]
    make_action("Wipe", wipe)
    bpy.ops.object.mode_set(mode="OBJECT")
    export("intro_arms", anim_mode="ACTIONS")


# ============================================================ путь камеры

def camera_path():
    """Ключи в координатах Godot: (сек, (x, y, z), (рысканье°, тангаж°, крен°))."""
    reset()
    rig = bpy.data.objects.new("CamRig", None)
    rig.empty_display_type = "ARROWS"
    bpy.context.scene.collection.objects.link(rig)
    cam = bpy.data.objects.new("Lens", bpy.data.cameras.new("Lens"))
    bpy.context.scene.collection.objects.link(cam)
    cam.parent = rig
    cam.rotation_euler = (PI / 2, 0, 0)    # камера Blender смотрит вдоль -Z; поворачиваем вдоль +Y пустышки
    cam.data.lens = 24
    rig.rotation_mode = "YXZ"
    rig.animation_data_create()
    act = bpy.data.actions.new("Intro")
    act.use_fake_user = True
    rig.animation_data.action = act
    eye = 1.62
    floor = -30.0
    keys = [
        # Прогулка по тропе (покачивание шагов добавляет Godot).
        (0.0, (0.1, eye, -8.0), (2, -3, 0)),
        (3.0, (0.35, eye, -12.2), (-4, -2, 0)),
        (5.5, (0.15, eye, -15.6), (14, 1, 1)),      # слева что-то хрустнуло — оглядываемся
        (7.0, (0.05, eye, -17.6), (22, 2, 1)),
        (8.6, (0.0, eye, -19.8), (-2, -3, 0)),
        (11.2, (0.0, eye, -23.6), (0, -6, 0)),
        (13.0, (0.0, eye - 0.02, -26.3), (0, -8, 0)),
        (13.6, (0.0, eye - 0.03, -26.6), (0, -12, 0)),   # гул — останавливаемся
        (14.6, (0.0, eye - 0.12, -26.9), (-3, -52, -2)),  # смотрим под ноги: трещины
        (15.8, (0.05, eye - 0.25, -27.0), (4, -64, 3)),
    ]
    # Падение (с 16.0 по 18.4 с): свободное падение до пола подвала, камера
    # выскальзывает из рук и кувыркается.
    t0, t1 = 16.0, 18.4
    y0 = eye - 0.3
    y_end = floor + 0.11
    g = 2 * (y0 - y_end) / ((t1 - t0) ** 2)
    steps = 24
    for i in range(1, steps + 1):
        t = t0 + (t1 - t0) * i / steps
        tt = t - t0
        y = y0 - 0.5 * g * tt * tt
        k = i / steps
        yaw = 4 + 160 * k * k + 18 * math.sin(k * 7)
        pitch = -64 + 150 * k + 25 * math.sin(k * 5)
        roll = 3 + 260 * k * k
        x = 0.05 + 0.35 * math.sin(k * 3.1)
        z = -27.0 - 0.6 * k
        keys.append((t, (x, y, z), (yaw, pitch, roll)))
    # Удар и отскок, камера ложится на бок.
    keys += [
        (18.55, (0.32, floor + 0.32, -27.75), (175, 70, 240)),
        (18.8, (0.45, floor + 0.13, -27.9), (172, 8, 268)),
        (19.05, (0.5, floor + 0.1, -27.95), (170, -4, 278)),
        (25.0, (0.5, floor + 0.1, -27.95), (170, -4, 278)),
        # Её поднимают: рука схватила в 27.4 с, подъём к глазам, выравнивание.
        (27.4, (0.5, floor + 0.1, -27.95), (170, -3, 278)),
        (27.9, (0.48, floor + 0.35, -27.92), (168, -10, 240)),
        (28.8, (0.42, floor + 1.0, -27.8), (166, -12, 150)),
        (29.8, (0.38, floor + 1.48, -27.7), (164, -6, 30)),
        (30.4, (0.36, floor + 1.55, -27.68), (163, -4, 4)),
        # Протирают объектив (рука в кадре), лёгкая тряска — в Godot.
        (34.4, (0.36, floor + 1.55, -27.68), (164, -3, 1)),
        # Чистый кадр: медленно поворачиваемся к коридору первой комнаты.
        (36.4, (0.34, floor + 1.58, -27.6), (178, -2, 0)),
        (38.0, (0.32, floor + 1.6, -27.5), (180, -1, 0)),
    ]
    for t, (x, y, z), (yaw, pitch, roll) in keys:
        f = 1 + round(t * FPS)
        rig.location = G(x, y, z)
        rig.rotation_euler = Euler((math.radians(pitch), math.radians(-roll), math.radians(yaw)), "YXZ")
        rig.keyframe_insert("location", frame=f)
        rig.keyframe_insert("rotation_euler", frame=f)
    set_interp(act, "BEZIER")
    # Падение — равноускоренное: ключи падения делаем линейными.
    try:
        curves = act.fcurves
    except Exception:
        curves = []
        for layer in act.layers:
            for strip in layer.strips:
                for bag in strip.channelbags:
                    curves.extend(bag.fcurves)
    for fc in curves:
        for kp in fc.keyframe_points:
            if 1 + 16.0 * FPS <= kp.co.x <= 1 + 19.05 * FPS:
                kp.interpolation = "LINEAR"
            # Без перелётов у спокойных участков.
            kp.handle_left_type = kp.handle_left_type
    bpy.context.scene.frame_start = 1
    bpy.context.scene.frame_end = 1 + 38 * FPS
    track = rig.animation_data.nla_tracks.new()
    track.name = "Intro"
    track.strips.new("Intro", 1, act)
    rig.animation_data.action = None
    export("intro_camera", anim_mode="ACTIONS")


if __name__ == "__main__":
    forest()
    bpy.ops.wm.save_as_mainfile(filepath=f"{OUT}/intro_forest_source.blend")
    arms()
    bpy.ops.wm.save_as_mainfile(filepath=f"{OUT}/intro_arms_source.blend")
    camera_path()
    bpy.ops.wm.save_as_mainfile(filepath=f"{OUT}/intro_camera_source.blend")
