# Модели боссов: blender -b -P boss_models.py -- <папка assets/models> [картинка-превью]
# Лицо смотрит в -Y (в Godot это +Z). Материалы раскрашиваются в игре по именам.
import bpy, math, sys, random
from mathutils import Vector, noise

args = sys.argv[sys.argv.index("--") + 1:]
OUT = args[0]
PREVIEW = args[1] if len(args) > 1 else ""
random.seed(499)

COLORS = {
    "Skin": (0.16, 0.10, 0.07, 1, 0.0, 0.62), "Coat": (0.20, 0.018, 0.022, 1, 0.0, 0.85),
    "CoatDark": (0.07, 0.008, 0.012, 1, 0.0, 0.9), "Brass": (0.72, 0.46, 0.16, 1, 0.95, 0.32),
    "Eye": (1.0, 0.82, 0.42, 1, 0.0, 0.3), "Maw": (0.03, 0.004, 0.002, 1, 0.0, 0.4),
    "Tooth": (0.78, 0.70, 0.52, 1, 0.0, 0.45), "Bone": (0.62, 0.52, 0.36, 1, 0.0, 0.6),
    "Leather": (0.16, 0.07, 0.03, 1, 0.0, 0.55), "Iron": (0.12, 0.12, 0.13, 1, 0.8, 0.5),
    "Candle": (1.0, 0.75, 0.4, 1, 0.0, 0.5), "Cloth": (0.28, 0.20, 0.12, 1, 0.0, 0.9),
}


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def mat(name):
    m = bpy.data.materials.get(name)
    if m:
        return m
    c = COLORS[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = c[:4]
    b.inputs["Metallic"].default_value = c[4]
    b.inputs["Roughness"].default_value = c[5]
    if name in ("Eye", "Candle"):
        b.inputs["Emission Color"].default_value = c[:4]
        b.inputs["Emission Strength"].default_value = 3.0
    m.diffuse_color = c[:4]
    return m


def obj(name, verts, faces, material, parent=None, at=(0, 0, 0), smooth=True):
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.materials.append(mat(material))
    me.validate()
    for p in me.polygons:
        p.use_smooth = smooth
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    o.parent = parent
    o.location = at
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    o.select_set(False)
    return o


def empty(name, parent=None, at=(0, 0, 0)):
    o = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(o)
    o.parent = parent
    o.location = at
    return o


def loft(rings, n=48, power=2.0, wobble=None, cap=True):
    """rings: (z, rx, ry, cx, cy). Сечение — суперэллипс."""
    v, f = [], []
    for ri, (z, rx, ry, cx, cy) in enumerate(rings):
        for i in range(n):
            a = math.tau * i / n
            c, s = math.cos(a), math.sin(a)
            x = math.copysign(abs(c) ** (2 / power), c) * rx
            y = math.copysign(abs(s) ** (2 / power), s) * ry
            p = Vector((x + cx, y + cy, z))
            if wobble:
                p = wobble(p, a, ri / (len(rings) - 1))
            v.append(tuple(p))
    for r in range(len(rings) - 1):
        for i in range(n):
            j = (i + 1) % n
            f.append((r * n + i, r * n + j, (r + 1) * n + j, (r + 1) * n + i))
    if cap:
        f.append(tuple(range(n - 1, -1, -1)))
        f.append(tuple(range((len(rings) - 1) * n, len(rings) * n)))
    return v, f


def smooth_rings(keys, count):
    """Сглаженная интерполяция опорных колец (Катмулл — Ром)."""
    out = []
    m = len(keys) - 1
    for k in range(count):
        t = k / (count - 1) * m
        i = min(int(t), m - 1)
        u = t - i
        p = [keys[max(0, min(m, i + d))] for d in (-1, 0, 1, 2)]
        out.append(tuple(0.5 * (2 * p[1][q] + (p[2][q] - p[0][q]) * u + (2 * p[0][q] - 5 * p[1][q] + 4 * p[2][q] - p[3][q]) * u * u
                                + (3 * p[1][q] - p[0][q] - 3 * p[2][q] + p[3][q]) * u ** 3) for q in range(5)))
    return out


def ball(r, n=20, sx=1.0, sy=1.0, sz=1.0):
    rings = []
    for k in range(n // 2 + 1):
        a = -math.pi / 2 + math.pi * k / (n // 2)
        rings.append((math.sin(a) * r * sz, max(math.cos(a), 0.02) * r * sx, max(math.cos(a), 0.02) * r * sy, 0, 0))
    return loft(rings, n)


def tube(points, radii, n=12):
    v, f = [], []
    for k, p in enumerate(points):
        p = Vector(p)
        d = (Vector(points[min(k + 1, len(points) - 1)]) - Vector(points[max(k - 1, 0)])).normalized()
        u = d.cross(Vector((0.13, 0.31, 0.94))).normalized()
        w = d.cross(u)
        for i in range(n):
            a = math.tau * i / n
            v.append(tuple(p + (u * math.cos(a) + w * math.sin(a)) * radii[k]))
    for r in range(len(points) - 1):
        for i in range(n):
            j = (i + 1) % n
            f.append((r * n + i, r * n + j, (r + 1) * n + j, (r + 1) * n + i))
    f.append(tuple(range(n - 1, -1, -1)))
    f.append(tuple(range((len(points) - 1) * n, len(points) * n)))
    return v, f


def torus(R, r, n=40, m=10, rx=1.0, rz=1.0):
    """Кольцо в плоскости XZ (смотрит в -Y)."""
    v, f = [], []
    for i in range(n):
        a = math.tau * i / n
        for j in range(m):
            b = math.tau * j / m
            q = R + r * math.cos(b)
            v.append((math.cos(a) * q * rx, r * math.sin(b), math.sin(a) * q * rz))
    for i in range(n):
        for j in range(m):
            f.append((i * m + j, ((i + 1) % n) * m + j, ((i + 1) % n) * m + (j + 1) % m, i * m + (j + 1) % m))
    return v, f


def box(sx, sy, sz, bevel=0.0):
    x, y, z = sx / 2, sy / 2, sz / 2
    v = [(-x, -y, -z), (x, -y, -z), (x, y, -z), (-x, y, -z), (-x, -y, z), (x, -y, z), (x, y, z), (-x, y, z)]
    return v, [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]


def bev(o, w=0.02, s=2):
    m = o.modifiers.new("b", "BEVEL")
    m.width = w
    m.segments = s
    m.limit_method = "ANGLE"
    return o


def join(objs, name):
    """Склеить мелочи в один меш: меньше вызовов отрисовки."""
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        for m in list(o.modifiers):
            bpy.ops.object.modifier_apply(modifier=m.name)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    objs[0].name = name
    bpy.ops.object.select_all(action="DESELECT")
    return objs[0]


def export(name):
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=f"{OUT}/{name}.glb", export_format="GLB", export_apply=True, export_yup=True, export_animations=False)
    tris = sum(len(p.vertices) - 2 for o in bpy.data.objects if o.type == "MESH" for p in o.data.polygons)
    print("MODEL", name, "tris", tris)


def preview(tag, cam, look, size=(700, 800)):
    if not PREVIEW:
        return
    s = bpy.context.scene
    s.render.engine = "BLENDER_WORKBENCH"
    s.display.shading.light = "STUDIO"
    s.display.shading.color_type = "MATERIAL"
    s.display.shading.show_cavity = True
    s.render.resolution_x, s.render.resolution_y = size
    cd = bpy.data.cameras.new("c")
    co = bpy.data.objects.new("c", cd)
    s.collection.objects.link(co)
    co.location = cam
    co.rotation_euler = (Vector(look) - Vector(cam)).to_track_quat("-Z", "Y").to_euler()
    s.camera = co
    s.render.filepath = f"{PREVIEW}/{tag}.png"
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(co)


# ---------------------------------------------------------------- Консьерж

def concierge():
    reset()
    root = empty("Concierge")

    def coat(p, a, t):
        fold = math.cos(a * 9 + p.z * 0.7) * 0.085 * max(0.0, 0.75 - t) + noise.noise(p * 1.1) * 0.07
        out = Vector((p.x, p.y, 0)).normalized()
        q = p + out * fold
        if t < 0.02:      # рваный подол
            q.z += noise.noise(Vector((math.cos(a) * 4, math.sin(a) * 4, 3))) * 0.9
        return q

    keys = [(-3.0, 0.95, 0.62, 0, 0.35), (-2.0, 1.15, 0.80, 0, 0.18), (-1.1, 1.22, 0.86, 0, 0.05), (-0.2, 1.42, 0.92, 0, 0),
            (0.45, 1.72, 0.90, 0, 0), (0.86, 1.66, 0.74, 0, 0.02), (1.12, 1.10, 0.60, 0, 0.0), (1.28, 0.62, 0.50, 0, -0.04)]
    body = obj("Body", *loft(smooth_rings(keys, 44), 72, 2.5, coat), "Coat", root)
    parts = []
    # борта и пуговицы
    for s in (-1, 1):
        pts = [(s * 0.50, -0.80, 1.02), (s * 0.30, -0.95, 0.55), (s * 0.16, -0.99, 0.0), (s * 0.14, -0.95, -0.8), (s * 0.20, -0.86, -1.7)]
        parts.append(obj("lapel", *tube(pts, [0.13, 0.15, 0.10, 0.08, 0.07], 10), "CoatDark", root))
        for k in range(5):
            z = 0.42 - k * 0.42
            y = -1.0 + 0.02 * k
            parts.append(obj("btn", *ball(0.075, 14, 1, 0.5, 1), "Brass", root, (s * 0.42, y, z)))
        # погоны с бахромой
        ep = obj("ep", *ball(0.50, 24, 1.15, 0.95, 0.26), "Brass", root, (s * 1.48, 0.0, 0.93))
        parts.append(ep)
        for k in range(15):
            a = math.tau * k / 15
            p = Vector((s * 1.48 + math.cos(a) * 0.52, math.sin(a) * 0.43, 0.90))
            parts.append(obj("fr", *tube([p, p + Vector((math.cos(a) * 0.05, math.sin(a) * 0.05, -0.16)), p + Vector((math.cos(a) * 0.03, math.sin(a) * 0.03, -0.34 - random.random() * 0.06))], [0.032, 0.028, 0.014], 6), "Brass", root))
    # аксельбант и связка ключей
    parts.append(obj("cord", *tube([(-1.2, -0.62, 0.78), (-1.0, -0.98, 0.25), (-0.55, -1.10, 0.02), (-0.35, -1.04, 0.45)], [0.035] * 4, 8), "Brass", root))
    kr = obj("ring", *torus(0.16, 0.022, 24, 8), "Iron", root, (0.85, -0.98, -0.75))
    parts.append(kr)
    for k in range(4):
        x = 0.74 + k * 0.075
        parts.append(obj("key", *tube([(x, -1.0, -0.88), (x + (k - 1.5) * 0.03, -1.02, -1.22 - 0.05 * (k % 2))], [0.022, 0.018], 6), "Brass", root))
        parts.append(bev(obj("bit", *box(0.10, 0.025, 0.08), "Brass", root, (x + 0.04 + (k - 1.5) * 0.03, -1.02, -1.18)), 0.006))
    parts.append(bev(obj("tag", *box(0.46, 0.04, 0.15), "Brass", root, (0.95, -0.96, 0.42)), 0.012))
    # стоячий воротник
    parts.append(obj("collar", *loft([(1.05, 0.74, 0.62, 0, -0.03), (1.25, 0.70, 0.60, 0, -0.05), (1.46, 0.82, 0.70, 0, -0.08), (1.42, 0.70, 0.58, 0, -0.08), (1.22, 0.56, 0.46, 0, -0.05)], 40, 2, None, False), "CoatDark", root))
    join([body] + parts, "Body")

    # голова: вытянутый купол, похожий на гостиничный звонок
    head = empty("Head", root, (0, -0.10, 1.22))

    def skin(p, a, t):
        d = Vector((p.x, p.y, p.z * 0.4)).normalized()
        crease = math.sin(p.z * 13 + noise.noise(p * 1.6) * 5) * 0.022 * (0.4 + abs(math.sin(a)))
        lump = noise.noise(p * 1.7 + Vector((7, 1, 2))) * 0.10 + noise.noise(p * 5.0) * 0.030
        # глазница
        g = math.exp(-((p.x) ** 2 + (p.z - 1.30) ** 2) / 0.22) if p.y < 0 else 0.0
        # впадина рта
        m = math.exp(-((p.x / 0.40) ** 2 + ((p.z - 0.42) / 0.30) ** 2)) if p.y < 0 else 0.0
        return p + d * (crease + lump) + Vector((0, 0.26 * g + 0.24 * m, 0))

    hk = [(-0.12, 0.40, 0.42, 0, 0.02), (0.12, 0.80, 0.74, 0, 0.0), (0.45, 1.06, 0.92, 0, -0.06), (0.9, 1.02, 0.94, 0, -0.04),
          (1.35, 1.00, 0.96, 0, 0.0), (1.75, 0.90, 0.88, 0, 0.04), (2.02, 0.62, 0.62, 0, 0.06), (2.12, 0.20, 0.20, 0, 0.06)]
    skull = obj("Skull", *loft(smooth_rings(hk, 60), 84, 2.2, skin), "Skin", head)
    bits = [obj("rim", *torus(0.47, 0.085, 48, 12), "Brass", head, (0, -0.88, 1.30)), obj("rim2", *torus(0.57, 0.035, 48, 8), "Brass", head, (0, -0.80, 1.30))]
    for k in range(8):
        a = math.tau * (k + 0.5) / 8
        bits.append(obj("rv", *ball(0.04, 10), "Brass", head, (math.cos(a) * 0.53, -0.90, 1.30 + math.sin(a) * 0.53)))
    # верхняя губа и зубы
    bits.append(obj("lip", *tube([(-0.46, -0.86, 0.40), (-0.36, -0.96, 0.60), (0, -1.02, 0.70), (0.36, -0.96, 0.60), (0.46, -0.86, 0.40)], [0.05, 0.085, 0.10, 0.085, 0.05], 12), "Skin", head))
    for k in range(9):
        x = -0.34 + k * 0.085
        L = 0.16 + 0.10 * (k % 2) + random.random() * 0.04
        z = 0.64 - abs(x) * 0.45
        bits.append(obj("t", *tube([(x, -0.95, z), (x * 0.96, -0.97, z - L * 0.6), (x * 0.9, -0.93, z - L)], [0.042, 0.030, 0.004], 8), "Tooth", head))
    join([skull] + bits, "Skull")
    obj("MawGlow", *ball(0.40, 20, 1.0, 0.30, 0.72), "Maw", head, (0, -0.70, 0.40))
    obj("Eye", *ball(0.43, 28, 1, 0.42, 1), "Eye", head, (0, -0.84, 1.30))
    jaw = empty("Jaw", head, (0, -0.40, 0.18))
    jb = [obj("lip2", *tube([(-0.46, -0.44, 0.20), (-0.34, -0.60, 0.02), (0, -0.66, -0.06), (0.34, -0.60, 0.02), (0.46, -0.44, 0.20)], [0.05, 0.10, 0.13, 0.10, 0.05], 12), "Skin", jaw)]
    for k in range(8):
        x = -0.30 + k * 0.086
        L = 0.14 + 0.08 * ((k + 1) % 2)
        z = 0.0 + abs(x) * 0.40
        jb.append(obj("t2", *tube([(x, -0.58, z), (x * 0.96, -0.58, z + L * 0.6), (x * 0.9, -0.54, z + L)], [0.040, 0.028, 0.004], 8), "Tooth", jaw))
    join(jb, "JawMesh")
    # фуражка коридорного
    cap = empty("Cap", head, (0.10, 0.05, 1.93))
    cap.rotation_euler = (0.05, 0.14, 0)
    cb = [obj("c", *loft([(-0.10, 0.80, 0.78, 0, 0), (0.0, 0.83, 0.81, 0, 0), (0.50, 0.90, 0.88, 0, 0), (0.56, 0.86, 0.84, 0, 0), (0.60, 0.40, 0.40, 0, 0), (0.60, 0.03, 0.03, 0, 0)], 56), "Coat", cap)]
    for z, r in ((0.04, 0.845), (0.13, 0.858), (0.48, 0.905)):
        cb.append(obj("br", *loft([(z - 0.03, r, r * 0.975, 0, 0), (z - 0.02, r + 0.02, r * 0.975 + 0.02, 0, 0), (z + 0.02, r + 0.02, r * 0.975 + 0.02, 0, 0), (z + 0.03, r, r * 0.975, 0, 0)], 56, 2, None, False), "Brass", cap))
    cb.append(obj("bd", *ball(0.16, 18, 1, 0.35, 1), "Brass", cap, (0, -0.88, 0.31)))
    join(cb, "CapMesh")
    export("boss_concierge")
    preview("concierge_front", (0.0, -11.0, 0.6), (0, 0, 0.5))
    preview("concierge_side", (6.5, -8.0, 1.6), (0, 0, 0.7))


# ---------------------------------------------------------------- костяная рука

def bone():
    reset()
    # сегмент длиной 1 вдоль +Z (в Godot — +Y), толщина подбирается масштабом
    ks = [(0.0, 0.20, 0.18, 0, 0), (0.05, 0.30, 0.26, 0, 0), (0.14, 0.27, 0.24, 0, 0), (0.30, 0.155, 0.15, 0.01, 0), (0.55, 0.135, 0.13, 0.02, 0),
          (0.75, 0.16, 0.15, 0.01, 0), (0.88, 0.26, 0.22, 0, 0), (0.96, 0.29, 0.25, 0, 0), (1.02, 0.18, 0.16, 0, 0)]
    obj("Segment", *loft(smooth_rings(ks, 22), 18, 2, lambda p, a, t: p + Vector((p.x, p.y, 0)) * noise.noise(p * 4) * 0.35), "Bone")
    export("bone_segment")

    reset()
    # кисть: ладонь в начале координат, пальцы вперёд по +Z, ладонь смотрит в -Y
    root = empty("Hand")
    palm = [obj("wr", *ball(0.20, 18, 1.0, 0.8, 0.8), "Bone", root, (0, 0, 0))]
    for k in range(4):
        x = (k - 1.5) * 0.15
        palm.append(obj("mc", *tube([(x * 0.55, 0, 0.05), (x * 0.85, 0.02, 0.28), (x * 1.15, 0, 0.56)], [0.085, 0.06, 0.085], 12), "Bone", root))
    palm.append(obj("web", *ball(0.26, 18, 1.05, 0.30, 1.0), "Bone", root, (0, 0.02, 0.28)))
    join(palm, "Palm")
    for k in range(5):
        thumb = k == 4
        L = 0.34 if thumb else [0.36, 0.42, 0.40, 0.32][k]
        x = (k - 1.5) * 0.15 * 1.15
        a = empty(f"F{k}A", root, (0.20, -0.02, 0.16) if thumb else (x, 0, 0.58))
        a.rotation_euler = (0.15, 0.95, 0) if thumb else (0, (k - 1.5) * 0.13, 0)
        obj(f"f{k}a", *tube([(0, 0, 0), (0, 0.01, L * 0.5), (0, 0, L)], [0.072, 0.046, 0.064], 12), "Bone", a)
        b = empty(f"F{k}B", a, (0, 0, L))
        M = L * 0.85
        tip = [obj("m", *tube([(0, 0, 0), (0, 0.01, M * 0.5), (0, 0, M)], [0.060, 0.038, 0.050], 12), "Bone", b),
               obj("cl", *tube([(0, 0, M), (0, -0.05, M + 0.16), (0, -0.16, M + 0.30)], [0.050, 0.034, 0.003], 10), "Bone", b)]
        join(tip, f"f{k}b")
    export("bone_hand")
    preview("hand", (1.3, -2.6, 1.6), (0, 0, 0.6), (600, 600))


# ---------------------------------------------------------------- люстра и тележка

def chandelier():
    reset()
    root = empty("Chandelier")
    p = [obj("st", *loft(smooth_rings([(-0.55, 0.03, 0.03, 0, 0), (-0.45, 0.13, 0.13, 0, 0), (-0.2, 0.06, 0.06, 0, 0), (0.1, 0.20, 0.20, 0, 0), (0.35, 0.07, 0.07, 0, 0), (0.9, 0.05, 0.05, 0, 0)], 26), 18), "Brass", root)]
    ringv, ringf = torus(1.05, 0.035, 48, 8)
    ring = obj("r", [(x, z, y) for x, y, z in ringv], ringf, "Brass", root)
    p.append(ring)
    for k in range(10):
        a = math.tau * k / 10
        c, s = math.cos(a), math.sin(a)
        p.append(obj("arm", *tube([(c * 0.1, s * 0.1, 0.05), (c * 0.45, s * 0.45, -0.22), (c * 0.85, s * 0.85, -0.18), (c * 1.05, s * 1.05, 0.06)], [0.035, 0.028, 0.026, 0.03], 8), "Brass", root))
        p.append(obj("cup", *loft([(0.05, 0.03, 0.03, 0, 0), (0.10, 0.11, 0.11, 0, 0), (0.14, 0.12, 0.12, 0, 0)], 14), "Brass", root, (c * 1.05, s * 1.05, 0)))
        for q in range(3):
            b = a + (q + 0.5) * math.tau / 30
            p.append(obj("dr", *ball(0.045, 8, 1, 1, 1.9), "Brass", root, (math.cos(b) * 1.05, math.sin(b) * 1.05, -0.13 - 0.05 * (q == 1))))
        p.append(obj("cd", *loft([(0.12, 0.04, 0.04, 0, 0), (0.34, 0.038, 0.038, 0, 0)], 10), "Cloth", root, (c * 1.05, s * 1.05, 0)))
        p.append(obj("fl", *ball(0.05, 10, 1, 1, 1.7), "Candle", root, (c * 1.05, s * 1.05, 0.42)))
    join(p, "ChandelierMesh")
    export("boss_chandelier")
    preview("chandelier", (0, -4.2, 1.2), (0, 0, 0), (600, 450))

    reset()
    root = empty("Cart")
    p = [bev(obj("pl", *box(1.05, 1.75, 0.10), "Brass", root, (0, 0, 0.26)), 0.03), bev(obj("rug", *box(0.97, 1.66, 0.03), "Coat", root, (0, 0, 0.325)), 0.01)]
    for x in (-0.46, 0.46):
        for y in (-0.78, 0.78):
            w = torus(0.085, 0.045, 18, 8)
            p.append(obj("w", [(b, a, c) for a, b, c in w[0]], w[1], "Iron", root, (x * 0.9, y * 0.9, 0.12)))
            p.append(obj("post", *tube([(x, y, 0.3), (x, y, 1.45), (x * 0.95, y * 0.8, 1.80), (x * 0.6, y * 0.3, 1.98), (0, 0, 2.02)], [0.032] * 5, 10), "Brass", root))
    p.append(obj("kn", *ball(0.07, 14), "Brass", root, (0, 0, 2.06)))
    for sx, sy, sz, x, y, z, r, m in [(0.80, 0.55, 0.34, 0, -0.45, 0.51, 0.05, "Leather"), (0.70, 0.75, 0.30, 0.04, 0.35, 0.49, -0.08, "Cloth"), (0.62, 0.50, 0.28, -0.04, -0.40, 0.83, -0.16, "CoatDark"), (0.60, 0.48, 0.42, 0.0, 0.38, 0.86, 0.12, "Leather"), (0.42, 0.34, 0.22, 0.02, -0.38, 1.09, 0.3, "Leather")]:
        s = bev(obj("s", *box(sx, sy, sz), m, root, (x, y, z)), 0.035, 3)
        s.rotation_euler = (0, 0, r)
        p.append(s)
        for q in (-0.28, 0.28):
            b = bev(obj("bl", *box(0.05, sy + 0.015, sz + 0.015), "Brass", root, (x + math.cos(r) * q * sx, y + math.sin(r) * q * sx, z)), 0.006)
            b.rotation_euler = (0, 0, r)
            p.append(b)
    join(p, "CartMesh")
    export("boss_cart")
    preview("cart", (2.6, -3.4, 2.2), (0, 0, 0.8), (600, 600))


concierge()
bone()
chandelier()
