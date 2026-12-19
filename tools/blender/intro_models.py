"""Лес и путь камеры вступительной катсцены LIMINAL.

    blender -b -P tools/blender/intro_models.py -- assets/intro

  intro_forest.glb — лес, тропа, ленты плёнки, Watcher (силуэт), Void (пустота под землёй);
  intro_camera.glb — пустышка CamRig с клипом Intro, 30 кадров/с, 31,4 с.
Исходники .blend — tools/blender/intro_source.
Координаты: Godot (x, y, z) = Blender (x, z, -y).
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
    bm.normal_update()
    for e in bm.edges:
        if e.is_manifold and e.calc_face_angle() > 0.92:
            e.smooth = False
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


def in_sight(x, z):
    """Линия взгляда от поворота тропы к первому силуэту."""
    a, b = Vector((0.0, -16.6)), Vector(WATCHER_A)
    d = b - a
    k = min(1.1, max(0.12, (Vector((x, z)) - a).dot(d) / d.length_squared))
    return (Vector((x, z)) - a - d * k).length < 1.5


WATCHER_A = (-5.9, -21.9)


def forest():
    reset()
    rng = random.Random(499)
    moss = mat("ForestFloor", (0.155, 0.15, 0.09), 0.0, 0.95)
    dirt = mat("PathDirt", (0.205, 0.165, 0.115), 0.0, 0.95)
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
            f = bm.faces.new((verts[(ix, iz)], verts[(ix + 1, iz)], verts[(ix + 1, iz + 1)], verts[(ix, iz + 1)]))
            f.material_index = 1 if abs(cx - path_x(cz)) < 1.0 + 0.25 * math.sin(cz * 1.3) else 0
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for f in bm.faces:
        if f.normal.z < 0:
            f.normal_flip()
    for f in bm.faces:
        f.material_index = 0
    ground = new_obj("Ground", bm, [moss])
    # Тропа плавно переходит в мох: цвет лежит в вершинах.
    col = ground.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    for v in ground.data.vertices:
        x, z = v.co.x, -v.co.y
        d = abs(x - path_x(z)) + 0.35 * math.sin(z * 1.3) * math.sin(x * 2.1 + z * 0.7)
        k = min(1.0, max(0.0, (d - 0.35) / 1.5))
        col.data[v.index].color = (*[a + (b - a) * k for a, b in zip((0.205, 0.165, 0.115), (0.145, 0.142, 0.088))], 1)
    nt = moss.node_tree
    vc = nt.nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "Col"
    nt.links.new(vc.outputs[0], nt.nodes["Principled BSDF"].inputs["Base Color"])

    # --- Пустота под лесом: чёрная труба, сверху виден удаляющийся лес.
    bm = bmesh.new()
    rings = [[bm.verts.new(G(math.cos(k / 24 * 2 * PI) * r, y, HOLE_Z + math.sin(k / 24 * 2 * PI) * r)) for k in range(24)]
             for y, r in ((-0.6, 9.0), (-4.0, 7.0), (SHAFT_BOTTOM + 0.05, 6.5))]
    for a, b in zip(rings, rings[1:]):
        for k in range(24):
            bm.faces.new((a[k], b[k], b[(k + 1) % 24], a[(k + 1) % 24]))
    bm.normal_update()
    f = next(iter(bm.faces))
    c = f.calc_center_median()
    if f.normal.dot(Vector((c.x, c.y + HOLE_Z, 0))) > 0:
        bmesh.ops.reverse_faces(bm, faces=list(bm.faces))
    new_obj("Void", bm, [mat("VoidBlack", (0.0, 0.0, 0.0), 0.0, 1.0)])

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
        if in_sight(x, z) or any((x - sx) ** 2 + (z - sz) ** 2 < 2.4 ** 2 for sx, sz, _ in spots):
            continue
        kind = "pine" if rng.random() < 0.52 else ("birch" if rng.random() < 0.3 else "dead")
        spots.append((x, z, kind))
    for x, z, kind in spots:
        base = G(x, ground_height(x, z) - 0.1, z)
        lean = Euler((rng.uniform(-0.05, 0.05), rng.uniform(-0.05, 0.05), 0))
        if kind == "pine":
            h = rng.uniform(9, 15)
            r = rng.uniform(0.16, 0.3)
            bm_cone(trees_bm, r, r * 0.25, h, base, segs=7, mat_index=0, rot=lean)
            axis = lean.to_matrix() @ Vector((0, 0, 1))
            layers = rng.randint(9, 13)
            for li in range(layers):
                t = li / layers
                c = base + axis * h * (0.24 + 0.74 * t)
                rad = (1.0 - t) ** 0.8 * rng.uniform(1.5, 2.5) + 0.22
                n = rng.randint(6, 9)
                for bi in range(n):
                    if rng.random() < 0.16:
                        continue                      # обломанные ветки
                    a = bi / n * 2 * PI + li * 1.9 + rng.uniform(-0.25, 0.25)
                    d = Vector((math.cos(a), math.sin(a), 0))
                    side = Vector((-d.y, d.x, 0))
                    ln = rad * rng.uniform(0.7, 1.12)
                    w = 0.20 + ln * 0.15
                    if abs(x - path_x(z)) < 10 and c.z < 8:
                        # Вблизи лапа из отдельных веточек с хвоей.
                        for q in range(1, 15):
                            g = q / 15
                            m = c + d * ln * g - Vector((0, 0, 0.46 * ln * g ** 1.6))
                            l2 = w * 1.25 * (1 - g) ** 0.7 * rng.uniform(0.7, 1.15) + 0.05
                            for s in (-1, 1):
                                tip = m + side * s * l2 + d * l2 * 0.7 - Vector((0, 0, l2 * rng.uniform(0.25, 0.6)))
                                trees_bm.faces.new([trees_bm.verts.new(v) for v in (m - d * 0.035, m + d * 0.035, tip)]).material_index = 1
                        continue
                    pts = []
                    for q, ww, drop in ((0.0, 0.25, 0.0), (0.4, 1.0, 0.10), (0.75, 0.75, 0.30), (1.0, 0.04, 0.46)):
                        m = c + d * ln * q - Vector((0, 0, drop * ln))
                        jj = rng.uniform(-0.05, 0.05)
                        pts.append([trees_bm.verts.new(m + side * w * ww - Vector((0, 0, 0.16 * w * ww + abs(jj)))), trees_bm.verts.new(m + Vector((0, 0, 0.03))),
                                    trees_bm.verts.new(m - side * w * ww - Vector((0, 0, 0.16 * w * ww - jj)))])
                    for e, g2 in zip(pts, pts[1:]):
                        for k in (0, 1):
                            trees_bm.faces.new((e[k], e[k + 1], g2[k + 1], g2[k])).material_index = 1
        elif kind == "birch":
            h = rng.uniform(8, 12)
            r = rng.uniform(0.1, 0.17)
            bm_cone(trees_bm, r, r * 0.3, h, base, segs=7, mat_index=2, rot=lean)
            for bi in range(rng.randint(4, 7)):
                zz = rng.uniform(h * 0.4, h * 0.9)
                tilt = Euler((rng.uniform(0.7, 1.2), 0, rng.uniform(0, 2 * PI)))
                bm_cone(trees_bm, 0.04, 0.01, rng.uniform(1.2, 2.6), base + Vector((0, 0, zz)), segs=5, mat_index=2, rot=tilt)
            for ci in range(0):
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
    # Дальний план закрывает край поля. Тонкие стволы отдельными группами.
    detail = random.Random(4199)
    for k in range(115):
        x = detail.uniform(-22,22)
        z = detail.uniform(-49,-35)
        if abs(x) < 1.7: continue
        bm_cone(trees_bm,detail.uniform(.075,.26),.04,detail.uniform(9,18),
                G(x,ground_height(x,z)-.24,z),segs=6,rot=Euler((.03,detail.uniform(-.13,.13),0)))
    # Ветви, расходящиеся от стволов к земле
    for x,z,kind in spots:
        if abs(x)>13 or z < -42: continue
        for k in range(8):
            a = k*2.4 + x
            start = G(x,ground_height(x,z)+detail.uniform(1.25,4.8),z)
            d = Vector((math.cos(a),math.sin(a),detail.uniform(-.42,.35))) * detail.uniform(.55,1.45)
            bm_cone(trees_bm,.047,.008,d.length,start,segs=5,rot=d.to_track_quat('Z','Y'))
            for sign in [-1,1]:
                v = d*.47 + Vector((-d.y*sign*.26,d.x*sign*.26,.17))
                bm_cone(trees_bm,.017,.002,v.length,start+d*.55,segs=4,rot=v.to_track_quat('Z','Y'))
    meadow = bmesh.new()
    for k in range(2600):
        z = detail.uniform(-35,3)
        x = path_x(z) + detail.choice((-1,1))*detail.uniform(.76,7.6)
        foot = G(x, ground_height(x,z)-.036, z)
        for j in range(5):
            a = detail.random()*PI*2
            d = Vector((math.cos(a),math.sin(a),0))
            p = foot + d*detail.random()*.135
            side = Vector((-d.y,d.x,0))*.023
            tip = p+d*detail.uniform(.04,.22)+Vector((0,0,detail.uniform(.1,.39)))
            pts=[meadow.verts.new(co) for co in [p-side,p+side,tip]]
            meadow.faces.new(pts).material_index=k%3
    new_obj("Understory",meadow,[mat("Fern",(.105,.146,.052)),mat("Straw",(.34,.25,.113)),mat("Reed",(.15,.185,.075))])
    # Камни, хвоя и опавшие листья разбивают прямую границу тропы.
    floor = bmesh.new()
    for k in range(1250):
        z = detail.uniform(-36,2)
        x = path_x(z)+detail.uniform(-2.35,2.35)
        a = detail.uniform(0,PI)
        co = G(x,ground_height(x,z)+.005,z)
        v = Matrix.Translation(co) @ Matrix.Rotation(a,4,'Z') @ Matrix.Diagonal((1,.47,.13,1))
        res=bmesh.ops.create_icosphere(floor,subdivisions=1,radius=detail.uniform(.018,.108),matrix=v)
        for p in res["verts"]:
            for f in p.link_faces: f.material_index=k%3
    new_obj("LeafLitter",floor,[soil,bark,mat("Ochre",(.23,.12,.05))])
    new_obj("Trees", trees_bm, [bark, needles, birch, leaves])

    # --- Кусты и папоротник по краям тропы, камни, упавшее бревно.
    # Папоротник: дугой расходящиеся перистые листья.
    bm = bmesh.new()
    for k in range(330):
        z = rng.uniform(-46, 4)
        x = path_x(z) + rng.choice((-1, 1)) * rng.uniform(1.7, 9.0)
        if in_sight(x, z):
            continue
        foot = G(x, ground_height(x, z) - 0.03, z)
        size = rng.uniform(0.45, 1.0)
        for fr in range(rng.randint(7, 11)):
            a = fr * 2.4 + rng.uniform(-0.3, 0.3)
            d = Vector((math.cos(a), math.sin(a), 0))
            side = Vector((-d.y, d.x, 0))
            ln, rise = size * rng.uniform(0.7, 1.1), rng.uniform(0.45, 0.85)
            for q in range(1, 10):
                t = q / 10
                c = foot + d * ln * t + Vector((0, 0, ln * rise * math.sin(t * 2.5)))
                w = 0.30 * ln * math.sin(PI * min(1, t * 0.9 + 0.12)) ** 0.8
                for s in (-1, 1):
                    tip = c + side * s * w + d * w * 0.45 - Vector((0, 0, 0.25 * w))
                    f = bm.faces.new([bm.verts.new(v) for v in (c - d * ln * 0.035, c + d * ln * 0.04, tip)])
                    f.material_index = 1 if (k % 3 == 0) else 0
    new_obj("Ferns", bm, [leaves, mat("DeadFern", (0.16, 0.10, 0.05), 0.0, 0.95)])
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
    watcher()
    tapes(spots, random.Random(77))
    export("intro_forest")
    return spots


def tube_path(bm, pts, radii, segs=8):
    prev = None
    for i, (p, r) in enumerate(zip(pts, radii)):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        q = d.to_track_quat("Z", "Y")
        ring = [bm.verts.new(p + q @ Vector((math.cos(k / segs * 2 * PI) * r, math.sin(k / segs * 2 * PI) * r, 0))) for k in range(segs)]
        if prev:
            for k in range(segs):
                bm.faces.new((prev[k - 1], prev[k], ring[k], ring[k - 1]))
        else:
            bm.faces.new(ring[::-1])
        prev = ring
    bm.faces.new(prev)


def watcher():
    """Высокая неподвижная фигура, 2,9 м. Расставляет её Godot (Watcher)."""
    bm = bmesh.new()
    V = Vector
    tube_path(bm, [V((0, 0, 1.45)), V((0, .02, 1.7)), V((0, .03, 2.0)), V((0, 0, 2.28)), V((.01, -.03, 2.42)), V((.03, -.06, 2.52))], [.10, .085, .135, .155, .06, .045], 12)
    tube_path(bm, [V((.03, -.05, 2.48)), V((.05, -.08, 2.56)), V((.085, -.09, 2.68)), V((.115, -.08, 2.80)), V((.13, -.07, 2.86))], [.035, .068, .085, .070, .02], 12)
    for s in (-1, 1):
        tube_path(bm, [V((.05 * s, 0, 1.52)), V((.11 * s, .03, .95)), V((.10 * s, -.02, .78)), V((.12 * s, 0, .05)), V((.12 * s, .10, .0))], [.085, .05, .055, .032, .03])
        low = .12 if s > 0 else 0
        tube_path(bm, [V((.10 * s, 0, 2.30)), V((.23 * s, 0, 2.26)), V((.31 * s, .02, 1.66)), V((.30 * s, .10, .98 - low)), V((.29 * s, .12, .84 - low))], [.06, .062, .036, .026, .034])
        for k in range(4):
            x = .29 * s + (k - 1.5) * .022
            tube_path(bm, [V((x, .12, .85 - low)), V((x + (k - 1.5) * .012, .15, .68 - low)), V((x + (k - 1.5) * .006, .13, .50 - low))], [.011, .009, .003], 5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    new_obj("Watcher", bm, [mat("WatcherSkin", (.012, .011, .011), 0.0, 0.75)])


def tapes(spots, rng):
    """Магнитная лента с кассет, намотанная между стволами вдоль тропы."""
    bm = bmesh.new()
    near = sorted((s for s in spots if abs(s[0] - path_x(s[1])) < 6.5 and -44 < s[1] < -9), key=lambda s: s[1])
    for i, (x, z, _k) in enumerate(near):
        for x2, z2, _ in near[i + 1:i + 4]:
            ln = math.hypot(x - x2, z - z2)
            if ln > 6.5 or rng.random() < 0.35 or (x > 0) != (x2 > 0):
                continue
            a, b = G(x, rng.uniform(1.5, 3.2), z), G(x2, rng.uniform(1.5, 3.2), z2)
            sag, tw, prev = rng.uniform(.25, .9), rng.uniform(3, 9), None
            for j in range(25):
                t = j / 24
                p = a.lerp(b, t) - Vector((0, 0, 4 * sag * t * (1 - t)))
                n = Vector((math.sin(t * tw) * .3, math.sin(t * tw + 1) * .3, math.cos(t * tw))).normalized() * .011
                cur = (bm.verts.new(p + n), bm.verts.new(p - n))
                if prev:
                    bm.faces.new((prev[0], prev[1], cur[1], cur[0]))
                prev = cur
        for k in range(rng.randint(1, 4)):             # свисающие концы
            a = rng.uniform(0, 2 * PI)
            p = G(x, rng.uniform(1.9, 3.4), z) + Vector((math.cos(a), math.sin(a), 0)) * .3
            ln, prev = rng.uniform(.6, 1.7), None
            for j in range(13):
                t = j / 12
                q = p + Vector((.05 * math.sin(t * 5 + a), .05 * math.cos(t * 4), -ln * t))
                n = Vector((math.cos(t * 7 + a), math.sin(t * 7 + a), 0)) * .009
                cur = (bm.verts.new(q + n), bm.verts.new(q - n))
                if prev:
                    bm.faces.new((prev[0], prev[1], cur[1], cur[0]))
                prev = cur
    new_obj("Tapes", bm, [mat("TapeRibbon", (.035, .022, .018), 0.3, 0.22)])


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
        # Прогулка: взгляд под ноги (видно тело), треск слева, силуэт.
        (0.0, (0.1, eye, -8.0), (2, -4, 0)),
        (2.2, (0.25, eye, -10.9), (-3, -6, 0)),
        (3.2, (0.32, eye, -12.2), (-2, -57, 1)),
        (4.1, (0.28, eye, -13.4), (0, -56, 0)),
        (5.0, (0.2, eye, -14.7), (3, -4, 0)),
        (5.7, (0.1, eye, -15.8), (44, 1, 2)),
        (6.4, (0.05, eye, -16.4), (49, 1, 1)),
        (7.7, (0.02, eye, -16.7), (48, 2, 1)),
        (8.3, (0.0, eye, -17.2), (30, 0, 0)),
        (9.0, (0.0, eye, -18.4), (-12, -4, -1)),      # быстрее, озирается
        (9.8, (0.0, eye, -20.2), (6, -5, 0)),
        (11.0, (0.0, eye, -22.8), (0, -3, 0)),
        (11.9, (0.0, eye, -24.3), (0, -1, 0)),        # впереди кто-то стоит
        (13.3, (0.0, eye, -24.7), (0, 0, 0)),
        (14.4, (0.0, eye + 0.01, -24.2), (0, 2, 0)),  # пятится
        (14.9, (0.0, eye - 0.02, -24.1), (-2, -30, -1)),
        (15.4, (0.0, eye - 0.04, -24.1), (-2, -60, 0)),   # под ногами
        (15.95, (0.0, eye - 0.42, -24.1), (0, -64, 0)),   # земля засасывает
    ]
    # Земля перестаёт держать: 16.0–18.4 с, свободное падение до пола подвала.
    t0, t1 = 16.0, 18.4
    y0 = eye - 0.42
    y_end = floor + 0.11
    zf = (-24.1, -27.75)
    for i in range(1, 25):
        k = i / 24
        t = t0 + (t1 - t0) * k
        y = y0 - (y0 - y_end) * (0.10 * k + 0.90 * k * k)
        up = min(1, max(0, (k - 0.24) / 0.22))
        up = up * up * (3 - 2 * up)                   # вниз на ноги -> вверх на лес
        end = max(0, (k - 0.66) / 0.34)
        pitch = -66 + 4 * math.sin(k * 40) + up * 128 - 130 * end * end
        yaw = 10 * math.sin(k * 6) + 170 * end
        roll = 14 * math.sin(k * 9) + 342 * end * end
        keys.append((t, (0.30 * k, y, zf[0] + (zf[1] - zf[0]) * k), (yaw, pitch, roll)))
    # Удар, отскок. Камера лежит с наклоном и смотрит на упавшего человека.
    keys += [
        (18.55, (0.38, floor + 0.30, -27.85), (176, 24, 330)),
        (18.8, (0.46, floor + 0.12, -27.92), (172, 2, 352)),
        (19.05, (0.5, floor + 0.10, -27.95), (170, 5, 345)),
        (22.6, (0.5, floor + 0.10, -27.95), (170, 5, 345)),
        # Одно слитное движение: подхватили, выровняли, поднесли к глазам.
        (23.3, (0.49, floor + 0.17, -27.94), (170, 3, 349)),
        (24.3, (0.46, floor + 0.62, -27.88), (171, -8, 357)),
        (25.3, (0.42, floor + 1.20, -27.80), (173, -10, 361)),
        (26.3, (0.38, floor + 1.55, -27.71), (175, -5, 361)),
        (27.1, (0.36, floor + 1.60, -27.66), (176, -2, 360)),
        # Осматривается: влево, потом на дверь.
        (28.3, (0.34, floor + 1.60, -27.62), (158, -3, 359)),
        (29.7, (0.33, floor + 1.60, -27.56), (178, -1, 360)),
        (31.4, (0.32, floor + 1.60, -27.50), (180, -1, 360)),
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
    bpy.context.scene.frame_end = 1 + round(31.4 * FPS)
    track = rig.animation_data.nla_tracks.new()
    track.name = "Intro"
    track.strips.new("Intro", 1, act)
    rig.animation_data.action = None
    export("intro_camera", anim_mode="ACTIONS")


if __name__ == "__main__":
    SRC = os.path.join(os.path.dirname(os.path.abspath(__file__)), "intro_source")
    forest()
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(SRC, "intro_forest_source.blend"), compress=True)
    camera_path()
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(SRC, "intro_camera_source.blend"), compress=True)
