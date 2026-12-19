# LIMINAL — модель напарника. Сборка целиком кодом в Blender (bpy 5.3):
# тело из Skin-модификатора + сабдив, одежда отдельными мешами, скелет,
# свои веса (по расстоянию до костей своей цепочки), анимации, экспорт .glb.
# Персонаж смотрит в -Y (Blender), в Godot модель поворачивается на PI.
import bpy, bmesh, math, sys, os
from mathutils import Vector, Matrix, Euler, Quaternion

OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "/root/work/char/out"
os.makedirs(OUT, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.fps = 30

# ------------------------------------------------------------------ материалы
def mat(name, col, rough=0.8, metal=0.0, emit=None, emit_k=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*col, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if emit:
        b.inputs["Emission Color"].default_value = (*emit, 1)
        b.inputs["Emission Strength"].default_value = emit_k
    return m

def srgb(r, g, b):
    f = lambda c: (c / 255.0) ** 2.2
    return (f(r), f(g), f(b))

M = {
    "Skin": mat("Skin", srgb(196, 150, 122), 0.6),
    "Jacket": mat("Jacket", srgb(62, 68, 52), 0.85),
    "JacketDark": mat("JacketDark", srgb(38, 41, 33), 0.9),
    "Pants": mat("Pants", srgb(44, 46, 54), 0.9),
    "Boots": mat("Boots", srgb(34, 26, 20), 0.55),
    "Sole": mat("Sole", srgb(18, 18, 18), 0.9),
    "Gloves": mat("Gloves", srgb(28, 28, 30), 0.7),
    "Accent": mat("Accent", srgb(255, 180, 70), 0.35, emit=srgb(255, 180, 70), emit_k=0.6),
    "Backpack": mat("Backpack", srgb(70, 58, 44), 0.8),
    "Strap": mat("Strap", srgb(30, 30, 30), 0.8),
    "Metal": mat("Metal", srgb(40, 40, 42), 0.35, 0.8),
    "Lens": mat("Lens", srgb(240, 232, 210), 0.1, emit=srgb(255, 235, 190), emit_k=0.0),
    "Hair": mat("Hair", srgb(40, 28, 20), 0.75),
    "Eye": mat("Eye", srgb(20, 16, 14), 0.2),
    "EyeWhite": mat("EyeWhite", srgb(200, 192, 180), 0.35),
    "Brow": mat("Brow", srgb(45, 32, 24), 0.9),
    "Knit": mat("Knit", srgb(120, 34, 30), 0.95),
    "Cap": mat("Cap", srgb(30, 40, 70), 0.8),
    "Zip": mat("Zip", srgb(150, 150, 150), 0.3, 0.9),
}

# ------------------------------------------------------------------ скелет (точки)
P = {
    "hips": Vector((0, 0.0, 0.96)), "spine": Vector((0, 0.0, 1.08)),
    "chest": Vector((0, -0.005, 1.25)), "neck": Vector((0, 0.01, 1.47)),
    "head": Vector((0, 0.0, 1.565)), "head_top": Vector((0, 0.0, 1.80)),
}
for s, sx in (("L", 1), ("R", -1)):
    P["thigh." + s] = Vector((0.095 * sx, 0.0, 0.94))
    P["shin." + s] = Vector((0.105 * sx, -0.012, 0.52))
    P["foot." + s] = Vector((0.11 * sx, 0.03, 0.095))
    P["toe." + s] = Vector((0.115 * sx, -0.115, 0.03))
    P["shoulder." + s] = Vector((0.035 * sx, 0.01, 1.43))
    P["upper_arm." + s] = Vector((0.185 * sx, 0.015, 1.44))
    P["forearm." + s] = Vector((0.30 * sx, 0.03, 1.185))
    P["hand." + s] = Vector((0.385 * sx, 0.0, 0.96))
    P["hand_tip." + s] = Vector((0.42 * sx, -0.01, 0.855))

BONES = [  # имя, голова, хвост, родитель
    ("hips", "hips", "spine", None),
    ("spine", "spine", "chest", "hips"),
    ("chest", "chest", "neck", "spine"),
    ("neck", "neck", "head", "chest"),
    ("head", "head", "head_top", "neck"),
]
for s in ("L", "R"):
    BONES += [
        ("thigh." + s, "thigh." + s, "shin." + s, "hips"),
        ("shin." + s, "shin." + s, "foot." + s, "thigh." + s),
        ("foot." + s, "foot." + s, "toe." + s, "shin." + s),
        ("shoulder." + s, "shoulder." + s, "upper_arm." + s, "chest"),
        ("upper_arm." + s, "upper_arm." + s, "forearm." + s, "shoulder." + s),
        ("forearm." + s, "forearm." + s, "hand." + s, "upper_arm." + s),
        ("hand." + s, "hand." + s, "hand_tip." + s, "forearm." + s),
    ]

arm_data = bpy.data.armatures.new("Rig")
rig = bpy.data.objects.new("Rig", arm_data)
scene.collection.objects.link(rig)
bpy.context.view_layer.objects.active = rig
rig.select_set(True)
bpy.ops.object.mode_set(mode="EDIT")
for name, h, t, par in BONES:
    eb = arm_data.edit_bones.new(name)
    eb.head = P[h]
    eb.tail = P[t]
    # Ось Z кости — вперёд (-Y), чтобы крутить предсказуемо.
    eb.align_roll(Vector((0, -1, 0)) if abs((P[t] - P[h]).normalized().y) < 0.9 else Vector((0, 0, 1)))
    if par:
        eb.parent = arm_data.edit_bones[par]
        eb.use_connect = (P[h] - arm_data.edit_bones[par].tail).length < 1e-4
bpy.ops.object.mode_set(mode="OBJECT")
rig.data.display_type = "STICK"

def seg_info(bname):
    b = arm_data.bones[bname]
    return Vector(b.head_local), Vector(b.tail_local)

# ------------------------------------------------------------------ утилиты мешей
def link(obj):
    scene.collection.objects.link(obj)
    return obj

def skin_object(name, pts, edges, radii, root=0, sub=2):
    me = bpy.data.meshes.new(name + "_src")
    me.from_pydata([tuple(p) for p in pts], edges, [])
    ob = link(bpy.data.objects.new(name + "_src", me))
    mod = ob.modifiers.new("Skin", "SKIN")
    mod.use_smooth_shade = True
    mod.branch_smoothing = 0.6
    sv = me.skin_vertices[0].data
    for i, r in enumerate(radii):
        sv[i].radius = r
        sv[i].use_root = (i == root)
    ss = ob.modifiers.new("Sub", "SUBSURF")
    ss.levels = sub
    ss.render_levels = sub
    dg = bpy.context.evaluated_depsgraph_get()
    ev = ob.evaluated_get(dg)
    nm = bpy.data.meshes.new_from_object(ev)
    nob = link(bpy.data.objects.new(name, nm))
    bpy.data.objects.remove(ob)
    for p in nm.polygons:
        p.use_smooth = True
    return nob

def add_mat(ob, m):
    if m.name not in [s.name for s in ob.data.materials if s]:
        ob.data.materials.append(m)
    return list(ob.data.materials).index(m)

def prim(kind, name, m, loc=(0, 0, 0), rot=(0, 0, 0), scale=(1, 1, 1), **kw):
    bm = bmesh.new()
    if kind == "sphere":
        bmesh.ops.create_uvsphere(bm, u_segments=kw.get("u", 16), v_segments=kw.get("v", 10), radius=1.0)
    elif kind == "cyl":
        bmesh.ops.create_cone(bm, cap_ends=True, segments=kw.get("seg", 16), radius1=kw.get("r1", 1.0),
                              radius2=kw.get("r2", 1.0), depth=kw.get("depth", 1.0))
    elif kind == "cube":
        bmesh.ops.create_cube(bm, size=1.0)
    elif kind == "torus":
        R, r = kw.get("R", 1.0), kw.get("r", 0.2)
        su, sv = kw.get("su", 24), kw.get("sv", 8)
        verts = []
        for i in range(su):
            a = 2 * math.pi * i / su
            row = []
            for j in range(sv):
                b = 2 * math.pi * j / sv
                row.append(bm.verts.new(((R + r * math.cos(b)) * math.cos(a), (R + r * math.cos(b)) * math.sin(a), r * math.sin(b))))
            verts.append(row)
        for i in range(su):
            for j in range(sv):
                bm.faces.new((verts[i][j], verts[(i + 1) % su][j], verts[(i + 1) % su][(j + 1) % sv], verts[i][(j + 1) % sv]))
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = link(bpy.data.objects.new(name, me))
    ob.data.materials.append(m)
    ob.location = loc
    ob.rotation_euler = rot
    ob.scale = scale
    if kw.get("bevel"):
        bv = ob.modifiers.new("Bevel", "BEVEL")
        bv.width = kw["bevel"]
        bv.segments = 2
    if kw.get("smooth", True):
        for p in me.polygons:
            p.use_smooth = True
    return ob

def bake(ob):
    """Применить трансформ и модификаторы — меш в координатах мира."""
    dg = bpy.context.evaluated_depsgraph_get()
    ev = ob.evaluated_get(dg)
    nm = bpy.data.meshes.new_from_object(ev)
    nm.transform(ob.matrix_world)
    nob = link(bpy.data.objects.new(ob.name, nm))
    bpy.data.objects.remove(ob)
    nob.name = nm.name = nob.name.split(".")[0]
    return nob

# ------------------------------------------------------------------ тело
parts = {}   # объект -> список костей своей цепочки (для весов)

# Торс + голова одной цепочкой: таз(штаны) -> куртка -> шея -> голова.
tp = [Vector((0, 0.005, 0.86)), Vector((0, 0.0, 0.96)), Vector((0, 0.0, 1.06)), Vector((0, -0.01, 1.2)),
      Vector((0, -0.005, 1.33)), Vector((0, 0.01, 1.43)), Vector((0, 0.014, 1.51)), Vector((0, -0.006, 1.588)),
      Vector((0, -0.01, 1.645)), Vector((0, 0.004, 1.71)), Vector((0, 0.01, 1.772))]
tr = [(0.15, 0.10), (0.165, 0.115), (0.16, 0.115), (0.175, 0.125), (0.19, 0.13), (0.17, 0.115),
      (0.047, 0.05), (0.06, 0.07), (0.079, 0.092), (0.088, 0.1), (0.058, 0.064)]
torso = skin_object("Body", tp, [(i, i + 1) for i in range(len(tp) - 1)], tr, root=1)
parts[torso] = ["hips", "spine", "chest", "neck", "head"]

legs = []
boots = []
for s, sx in (("L", 1), ("R", -1)):
    lp = [Vector((0.07 * sx, 0.005, 0.92)), P["thigh." + s] + Vector((0.01 * sx, 0, -0.08)),
          Vector((0.103 * sx, -0.01, 0.72)), P["shin." + s], Vector((0.108 * sx, 0.0, 0.32)),
          P["foot." + s] + Vector((0, 0, 0.09))]
    lr = [(0.1, 0.1), (0.095, 0.095), (0.08, 0.085), (0.068, 0.072), (0.064, 0.068), (0.066, 0.07)]
    lg = skin_object("Leg." + s, lp, [(i, i + 1) for i in range(len(lp) - 1)], lr, root=0)
    parts[lg] = ["hips", "thigh." + s, "shin." + s]
    legs.append(lg)
    # Ботинок: голенище, пятка, носок — своей цепочкой (голень + стопа).
    f = P["foot." + s]
    bpt = [f + Vector((0, 0.0, 0.11)), f + Vector((0, 0.005, 0.03)), f + Vector((0.002 * sx, 0.03, -0.04)),
           f + Vector((0.002 * sx, -0.06, -0.045)), f + Vector((0.004 * sx, -0.14, -0.05))]
    bedges = [(0, 1), (1, 2), (1, 3), (3, 4)]
    brad = [(0.07, 0.074), (0.066, 0.075), (0.05, 0.045), (0.058, 0.05), (0.05, 0.036)]
    bo = skin_object("Boot." + s, bpt, bedges, brad, root=0)
    parts[bo] = ["shin." + s, "foot." + s]
    boots.append(bo)

arms = []
for s, sx in (("L", 1), ("R", -1)):
    ap = [Vector((0.1 * sx, 0.01, 1.42)), P["upper_arm." + s], (P["upper_arm." + s] + P["forearm." + s]) * 0.5,
          P["forearm." + s], (P["forearm." + s] + P["hand." + s]) * 0.5, P["hand." + s] + Vector((-0.008 * sx, 0, 0.03)),
          P["hand." + s], P["hand." + s] * 0.45 + P["hand_tip." + s] * 0.55, P["hand_tip." + s]]
    ar = [(0.075, 0.08), (0.075, 0.075), (0.066, 0.066), (0.058, 0.058), (0.054, 0.054), (0.058, 0.058),
          (0.04, 0.028), (0.045, 0.024), (0.034, 0.02)]
    edges = [(i, i + 1) for i in range(len(ap) - 1)]
    # большой палец
    ap.append(P["hand." + s] + Vector((-0.01 * sx, -0.035, -0.035)))
    ar.append((0.017, 0.017))
    edges.append((6, len(ap) - 1))
    am = skin_object("Arm." + s, ap, edges, ar, root=0)
    parts[am] = ["chest", "shoulder." + s, "upper_arm." + s, "forearm." + s, "hand." + s]
    arms.append(am)

# Материалы тела по зонам.
def zone_mats(ob, fn):
    idx = {}
    for p in ob.data.polygons:
        c = ob.matrix_world @ p.center
        m = fn(c)
        if m not in idx:
            idx[m] = add_mat(ob, M[m])
        p.material_index = idx[m]

zone_mats(torso, lambda c: "Skin" if c.z > 1.505 else ("Jacket" if c.z > 0.9 else "Pants"))
for lg in legs:
    zone_mats(lg, lambda c: "Pants")
for bo in boots:
    zone_mats(bo, lambda c: "Sole" if c.z < 0.022 else "Boots")
for am in arms:
    def fa(c, am=am):
        sx = 1 if am.name.endswith("L") else -1
        wrist_z = P["hand.L"].z + 0.06
        return "Gloves" if c.z < wrist_z else "Jacket"
    zone_mats(am, fa)

# ------------------------------------------------------------------ одежда и детали
rigid = {}   # объект -> кость (жёсткая привязка)
extra_chain = {}

# Манжеты, подол куртки, воротник, молния, карманы, светоотражающая полоса.
for s, sx in (("L", 1), ("R", -1)):
    d = (P["hand." + s] - P["forearm." + s]).normalized()
    c = P["hand." + s] + Vector((-0.008 * sx, 0, 0.07))
    cuff = prim("cyl", "Cuff." + s, M["JacketDark"], r1=0.064, r2=0.064, depth=0.05, seg=16)
    cuff.location = c
    cuff.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
    rigid[bake(cuff)] = "forearm." + s
    # Светоотражающая полоса на рукаве цветом игрока.
    c2 = P["upper_arm." + s] * 0.55 + P["forearm." + s] * 0.45
    d2 = (P["forearm." + s] - P["upper_arm." + s]).normalized()
    band = prim("cyl", "ArmBand." + s, M["Accent"], r1=0.08, r2=0.077, depth=0.035, seg=16, smooth=True)
    band.location = c2
    band.rotation_euler = d2.to_track_quat("Z", "Y").to_euler()
    rigid[bake(band)] = "upper_arm." + s

hem = prim("cyl", "Hem", M["JacketDark"], r1=1.0, r2=1.0, depth=1.0, seg=24, loc=(0, 0.0, 0.93), scale=(0.172, 0.124, 0.04))
extra_chain[bake(hem)] = ["hips", "spine"]
band = prim("cyl", "ChestBand", M["Accent"], r1=1.0, r2=1.0, depth=1.0, seg=28, loc=(0, -0.006, 1.17), scale=(0.183, 0.131, 0.022))
extra_chain[bake(band)] = ["spine", "chest"]
zip_ = prim("cube", "Zip", M["Zip"], loc=(0, -0.132, 1.2), scale=(0.008, 0.006, 0.52), bevel=0.002)
extra_chain[bake(zip_)] = ["hips", "spine", "chest"]
for sx in (1, -1):
    pk = prim("cube", "Pocket", M["JacketDark"], loc=(0.09 * sx, -0.118, 1.02), rot=(0.1, 0, 0.2 * sx), scale=(0.075, 0.018, 0.085), bevel=0.008)
    extra_chain[bake(pk)] = ["hips", "spine"]
    flap = prim("cube", "Flap", M["Jacket"], loc=(0.09 * sx, -0.13, 1.06), rot=(0.25, 0, 0.2 * sx), scale=(0.08, 0.01, 0.025), bevel=0.005)
    extra_chain[bake(flap)] = ["hips", "spine"]

# Капюшон опущен (на спине) и воротник.
collar = prim("torus", "Collar", M["Jacket"], R=0.078, r=0.03, su=24, sv=8, loc=(0, 0.012, 1.475), scale=(1.15, 1.0, 1.25))
extra_chain[bake(collar)] = ["chest", "neck"]
hood = prim("sphere", "HoodDown", M["Jacket"], u=20, v=12, loc=(0, 0.11, 1.42), rot=(0.5, 0, 0), scale=(0.15, 0.07, 0.11))
rigid[bake(hood)] = "chest"

# Пояс и пряжка.
belt = prim("cyl", "Belt", M["Strap"], r1=1.0, r2=1.0, depth=1.0, seg=24, loc=(0, 0.0, 0.895), scale=(0.158, 0.11, 0.025))
extra_chain[bake(belt)] = ["hips"]

# Наколенники-складки и шнуровка опускаю: ботинки — рант и язычок.
for s, sx in (("L", 1), ("R", -1)):
    cuffb = prim("cyl", "BootTop." + s, M["Boots"], r1=0.074, r2=0.077, depth=0.035, seg=18, loc=(0.11 * sx, 0.03, 0.2))
    rigid[bake(cuffb)] = "shin." + s
    for k in range(3):   # шнуровка
        lc = prim("cube", "Lace", M["Sole"], loc=(0.11 * sx, -0.035 - 0.022 * k, 0.165 - 0.035 * k), rot=(-0.6, 0, 0), scale=(0.045, 0.006, 0.006))
        rigid[bake(lc)] = "foot." + s if k else "shin." + s

# Рюкзак со стропами.
bp = prim("cube", "Backpack", M["Backpack"], loc=(0, 0.2, 1.22), scale=(0.29, 0.15, 0.38), bevel=0.035)
rigid[bake(bp)] = "chest"
bp2 = prim("cube", "BackpackPocket", M["Backpack"], loc=(0, 0.282, 1.13), scale=(0.21, 0.05, 0.16), bevel=0.02)
rigid[bake(bp2)] = "chest"
bpl = prim("cube", "BackpackLid", M["JacketDark"], loc=(0, 0.2, 1.41), scale=(0.3, 0.16, 0.05), bevel=0.02)
rigid[bake(bpl)] = "chest"
refl = prim("cube", "BackpackStripe", M["Accent"], loc=(0, 0.308, 1.13), scale=(0.17, 0.006, 0.02), bevel=0.003)
rigid[bake(refl)] = "chest"
for sx in (1, -1):
    st = prim("cube", "Strap", M["Strap"], loc=(0.095 * sx, -0.05, 1.28), rot=(0.05, 0, 0.12 * sx), scale=(0.04, 0.25, 0.32), bevel=0.01)
    # стропа: тонкая лента, обхватывающая плечо — делаем как изогнутый тор-сегмент
    bpy.data.objects.remove(st)
    pts = []
    for i in range(13):
        a = math.pi * (0.05 + 0.9 * i / 12)
        pts.append(Vector((0.1 * sx, 0.012 + 0.13 * math.cos(a), 1.35 + 0.13 * math.sin(a) - (0.25 if i in (0,) else 0))))
    me = bpy.data.meshes.new("StrapM")
    bm = bmesh.new()
    vs = []
    for p in pts:
        vs.append((bm.verts.new(p + Vector((-0.02, 0, 0))), bm.verts.new(p + Vector((0.02, 0, 0)))))
    for i in range(len(vs) - 1):
        bm.faces.new((vs[i][0], vs[i][1], vs[i + 1][1], vs[i + 1][0]))
    bm.to_mesh(me)
    bm.free()
    so = link(bpy.data.objects.new("Strap", me))
    so.data.materials.append(M["Strap"])
    sol = so.modifiers.new("Solid", "SOLIDIFY")
    sol.thickness = 0.012
    extra_chain[bake(so)] = ["spine", "chest"]
    # спуск стропы по груди
    st2 = prim("cube", "StrapFront", M["Strap"], loc=(0.1 * sx, -0.128, 1.26), rot=(-0.08, 0, 0), scale=(0.04, 0.012, 0.2))
    extra_chain[bake(st2)] = ["spine", "chest"]

# Лицо: нос, уши, глаза, брови, волосы сзади.
nose = prim("sphere", "Nose", M["Skin"], u=10, v=8, loc=(0, -0.094, 1.66), rot=(-0.35, 0, 0), scale=(0.013, 0.016, 0.024))
rigid[bake(nose)] = "head"
for sx in (1, -1):
    ear = prim("sphere", "Ear", M["Skin"], u=10, v=8, loc=(0.086 * sx, 0.012, 1.67), scale=(0.011, 0.02, 0.028))
    rigid[bake(ear)] = "head"
    white = prim("sphere", "EyeWhite", M["EyeWhite"], u=12, v=8, loc=(0.033 * sx, -0.079, 1.69), scale=(0.017, 0.008, 0.011))
    rigid[bake(white)] = "head"
    eye = prim("sphere", "Eye", M["Eye"], u=10, v=8, loc=(0.031 * sx, -0.0855, 1.689), scale=(0.008, 0.004, 0.008))
    rigid[bake(eye)] = "head"
    lid = prim("sphere", "Lid", M["Skin"], u=12, v=8, loc=(0.033 * sx, -0.08, 1.697), scale=(0.019, 0.009, 0.007))
    rigid[bake(lid)] = "head"
    brow = prim("cube", "Brow", M["Brow"], loc=(0.036 * sx, -0.088, 1.71), rot=(0, 0.12 * sx, 0.1 * sx), scale=(0.028, 0.008, 0.007), bevel=0.003)
    rigid[bake(brow)] = "head"
mouth = prim("cube", "Mouth", M["Brow"], loc=(0, -0.082, 1.622), scale=(0.03, 0.006, 0.005), bevel=0.002)
rigid[bake(mouth)] = "head"

# Фонарик в правой руке (вдоль кисти, линза вперёд по пальцам).
hR, tR = P["hand.R"], P["hand_tip.R"]
fdir = (tR - hR).normalized()
fq = fdir.to_track_quat("Z", "Y")
fc = hR * 0.4 + tR * 0.6 + Vector((0.005, -0.03, 0))
for nm, m, r1, r2, dep, off in (("TorchBody", M["Metal"], 0.022, 0.022, 0.15, 0.0), ("TorchHead", M["Metal"], 0.024, 0.034, 0.05, 0.095),
                                  ("TorchLens", M["Lens"], 0.03, 0.03, 0.006, 0.122)):
    o = prim("cyl", nm, m, r1=r1, r2=r2, depth=dep, seg=20)
    o.location = fc + fdir * off
    o.rotation_euler = fq.to_euler()
    rigid[bake(o)] = "hand.R"
# Пустышка — точка, откуда светит фонарик (для BoneAttachment в Godot).
torch_tip = fc + fdir * 0.13

# ------------------------------------------------------------------ варианты головных уборов
VAR = {}
# 0 — вязаная шапка
b = prim("sphere", "Var0_Beanie", M["Knit"], u=24, v=14, loc=(0, 0.008, 1.738), scale=(0.098, 0.106, 0.085))
bb = bmesh.new(); bb.from_mesh(b.data)
bmesh.ops.delete(bb, geom=[v for v in bb.verts if v.co.z < -0.15], context="VERTS"); bb.to_mesh(b.data); bb.free()
VAR[0] = [bake(b)]
fold = prim("torus", "Var0_Fold", M["Knit"], R=0.096, r=0.017, su=28, sv=8, loc=(0, 0.008, 1.73), scale=(1.0, 1.08, 1.1))
VAR[0].append(bake(fold))
# 1 — кепка с козырьком
c = prim("sphere", "Var1_Cap", M["Cap"], u=24, v=14, loc=(0, 0.008, 1.72), scale=(0.096, 0.104, 0.078))
cb = bmesh.new(); cb.from_mesh(c.data)
bmesh.ops.delete(cb, geom=[v for v in cb.verts if v.co.z < -0.05], context="VERTS"); cb.to_mesh(c.data); cb.free()
VAR[1] = [bake(c)]
brim = prim("cyl", "Var1_Brim", M["Cap"], r1=1.0, r2=1.0, depth=1.0, seg=24, loc=(0, -0.1, 1.725), rot=(0.12, 0, 0), scale=(0.085, 0.07, 0.006))
VAR[1].append(bake(brim))
hair1 = prim("sphere", "Var1_Hair", M["Hair"], u=16, v=10, loc=(0, 0.04, 1.68), scale=(0.093, 0.078, 0.08))
VAR[1].append(bake(hair1))
# 2 — капюшон на голове
hu = prim("sphere", "Var2_HoodUp", M["Jacket"], u=24, v=16, loc=(0, 0.018, 1.685), scale=(0.118, 0.125, 0.135))
hb = bmesh.new(); hb.from_mesh(hu.data)
# вырез под лицо
bmesh.ops.delete(hb, geom=[v for v in hb.verts if v.co.y < -0.45 and -0.62 < v.co.z < 0.6 and abs(v.co.x) < 0.7], context="VERTS")
hb.to_mesh(hu.data); hb.free()
sol = hu.modifiers.new("Solid", "SOLIDIFY"); sol.thickness = 0.012
VAR[2] = [bake(hu)]
hdraw = prim("cyl", "Var2_Drawstring", M["Accent"], r1=0.004, r2=0.004, depth=0.09, seg=8, loc=(0.035, -0.112, 1.555))
VAR[2].append(bake(hdraw))
hdraw2 = prim("cyl", "Var2_Drawstring2", M["Accent"], r1=0.004, r2=0.004, depth=0.08, seg=8, loc=(-0.035, -0.112, 1.56))
VAR[2].append(bake(hdraw2))
# 3 — короткие волосы и налобный фонарь
h3 = prim("sphere", "Var3_Hair", M["Hair"], u=24, v=14, loc=(0, 0.012, 1.71), scale=(0.097, 0.106, 0.088))
h3b = bmesh.new(); h3b.from_mesh(h3.data)
bmesh.ops.delete(h3b, geom=[v for v in h3b.verts if v.co.z < -0.2 or (v.co.y < -0.6 and v.co.z < 0.35)], context="VERTS")
h3b.to_mesh(h3.data); h3b.free()
VAR[3] = [bake(h3)]
strap = prim("torus", "Var3_Strap", M["Strap"], R=0.097, r=0.009, su=28, sv=6, loc=(0, 0.005, 1.718), scale=(1.0, 1.1, 1.0))
VAR[3].append(bake(strap))
lamp = prim("cube", "Var3_Lamp", M["Metal"], loc=(0, -0.108, 1.722), scale=(0.035, 0.02, 0.022), bevel=0.006)
VAR[3].append(bake(lamp))
lamp_l = prim("cyl", "Var3_LampLens", M["Accent"], r1=0.012, r2=0.012, depth=0.005, seg=14, loc=(0, -0.119, 1.722), rot=(math.pi / 2, 0, 0))
VAR[3].append(bake(lamp_l))
for k, obs in VAR.items():
    for o in obs:
        rigid[o] = "head"

# ------------------------------------------------------------------ веса
def seg_dist(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
    return (p - (a + ab * t)).length

def skin_to(ob, chain):
    for bn in set(chain):
        if bn not in ob.vertex_groups:
            ob.vertex_groups.new(name=bn)
    segs = [(bn, *seg_info(bn)) for bn in chain]
    for v in ob.data.vertices:
        p = ob.matrix_world @ v.co
        ws = []
        for bn, a, b in segs:
            d = seg_dist(p, a, b)
            ws.append((bn, 1.0 / (d + 0.012) ** 5))
        ws.sort(key=lambda x: -x[1])
        ws = ws[:3]
        tot = sum(w for _, w in ws)
        for bn, w in ws:
            if w / tot > 0.02:
                ob.vertex_groups[bn].add([v.index], w / tot, "REPLACE")

def bind(ob):
    ob.parent = rig
    md = ob.modifiers.new("Armature", "ARMATURE")
    md.object = rig

for ob, chain in list(parts.items()) + list(extra_chain.items()):
    skin_to(ob, chain)
    bind(ob)
for ob, bn in rigid.items():
    vg = ob.vertex_groups.new(name=bn)
    vg.add([v.index for v in ob.data.vertices], 1.0, "REPLACE")
    bind(ob)

# Сливаем всё, кроме вариантов, в один меш «Body» (меньше draw calls).
def join(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = name
    o.data.name = name
    return o

var_objs = {o for obs in VAR.values() for o in obs}
base = [o for o in scene.objects if o.type == "MESH" and o not in var_objs]
body = join(base, "Body")
var_joined = {}
for k, obs in VAR.items():
    var_joined[k] = join(obs, "Var%d" % k)
for o in [body] + list(var_joined.values()):
    # один модификатор арматуры
    mods = [m for m in o.modifiers if m.type == "ARMATURE"]
    for m in mods[1:]:
        o.modifiers.remove(m)
    if not mods:
        bind(o)
    o.data.shade_smooth() if hasattr(o.data, "shade_smooth") else None

# Точка фонарика: кость-пустышка у кончика (экспортируется как узел скелета).
bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode="EDIT")
tb = arm_data.edit_bones.new("torch_tip")
tb.head = torch_tip
tb.tail = torch_tip + fdir * 0.05
tb.parent = arm_data.edit_bones["hand.R"]
bpy.ops.object.mode_set(mode="OBJECT")

print("TRIS body", sum(len(p.vertices) - 2 for p in body.data.polygons))

# ------------------------------------------------------------------ анимации
def rot_world(axis, deg):
    return Matrix.Rotation(math.radians(deg), 3, axis)

REST = {b.name: b.matrix_local.to_3x3() for b in arm_data.bones}

def set_pose(pose):
    """pose: кость -> список (ось, градусы) в осях мира (X — наклон вперёд/назад,
    Y — скрутка вокруг оси «вперёд», Z — поворот вокруг вертикали), и 'loc' для таза."""
    for pb in rig.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = Quaternion()
        pb.location = Vector()
    for bn, rots in pose.items():
        if bn == "loc":
            continue
        R = Matrix.Identity(3)
        for ax, deg in rots:
            R = rot_world(ax, deg) @ R
        Mr = REST[bn]
        loc_rot = Mr.inverted() @ R @ Mr
        rig.pose.bones[bn].rotation_quaternion = loc_rot.to_quaternion()
    if "loc" in pose:
        hb = arm_data.bones["hips"]
        rig.pose.bones["hips"].location = REST["hips"].inverted() @ Vector(pose["loc"])

def key_all(f):
    for pb in rig.pose.bones:
        pb.keyframe_insert("rotation_quaternion", frame=f)
        pb.keyframe_insert("location", frame=f)

# Знаки: ось X, отрицательный угол — конечность вперёд (к -Y). Для рук «вперёд» так же.
# Руки в покое опущены вдоль тела (из A-позы прижать: ось Y).
def arms_down(sx_deg=14.0):
    return {"upper_arm.L": [("Y", sx_deg + 6)], "upper_arm.R": [("Y", -sx_deg)]}

def torch_arm(extra=0.0, bob=0.0):
    # правая рука держит фонарик перед собой: плечо вперёд, локоть согнут
    return {"upper_arm.R": [("Y", -6), ("X", -35 - extra + bob)], "forearm.R": [("X", -50 - extra * 0.5), ("Z", 28)],
            "hand.R": [("X", 12)]}

def merge(*ds):
    out = {}
    for d in ds:
        for k, v in d.items():
            out.setdefault(k, [])
            if k == "loc":
                out[k] = v
            else:
                out[k] = out[k] + v
    return out

def leg_cycle(ph, amp_th, amp_kn, lift, crouch=0.0):
    """Фаза ph 0..1 для левой ноги; правая со сдвигом 0.5."""
    pose = {}
    for s, off in (("L", 0.0), ("R", 0.5)):
        a = 2 * math.pi * (ph + off)
        th = -amp_th * math.sin(a)               # вперёд/назад
        kn = amp_kn * max(0.0, math.sin(a - 1.2)) + 6  # колено сгибается при переносе
        ft = -8 * math.sin(a)
        pose["thigh." + s] = [("X", th - crouch)]
        pose["shin." + s] = [("X", kn + crouch * 1.9)]
        pose["foot." + s] = [("X", ft - crouch * 0.9)]
    return pose

ACTIONS = []

def ground(lift=0.0):
    """Опустить/поднять таз так, чтобы нижняя точка тела стояла на полу."""
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    ev = body.evaluated_get(dg)
    me = ev.to_mesh()
    mz = min((body.matrix_world @ v.co).z for v in me.vertices)
    ev.to_mesh_clear()
    dz = lift - mz
    pb = rig.pose.bones["hips"]
    pb.location = Vector(pb.location) + REST["hips"].inverted() @ Vector((0, 0, dz))

def make_action(name, frames, fn, loop=True, lift=None):
    act = bpy.data.actions.new(name)
    rig.animation_data_create()
    rig.animation_data.action = act
    step = 1 if frames <= 40 else 2
    fs = list(range(0, frames + 1, step))
    if fs[-1] != frames:
        fs.append(frames)
    for f in fs:
        t = 0.0 if (loop and f == frames) else f / frames
        set_pose(fn(t))
        ground(lift(t) if lift else 0.0)
        key_all(f)
    ACTIONS.append((name, act, frames))
    rig.animation_data.action = None

def idle(t):
    br = math.sin(2 * math.pi * t)
    return merge(arms_down(), torch_arm(bob=br * 1.5),
                 {"chest": [("X", 1.5 * br)], "spine": [("Y", 1.2 * math.sin(2 * math.pi * t + 1))],
                  "head": [("Z", 4 * math.sin(2 * math.pi * t * 1.0 + 0.5))],
                  "upper_arm.L": [("X", 3 * br)], "forearm.L": [("X", -10)],
                  "loc": (0, 0, -0.004 * (1 + br))})

def walk(t):
    a = 2 * math.pi * t
    return merge(leg_cycle(t, 30, 50, 0.04), arms_down(),
                 torch_arm(bob=3 * math.sin(2 * a)),
                 {"upper_arm.L": [("X", 22 * math.sin(a))], "forearm.L": [("X", -15)],
                  "spine": [("Z", 5 * math.sin(a))], "chest": [("Z", -6 * math.sin(a)), ("X", 3)],
                  "hips": [("Z", -4 * math.sin(a))],
                  "loc": (0, 0, -0.025 + 0.025 * abs(math.cos(a)))})

def run(t):
    a = 2 * math.pi * t
    return merge(leg_cycle(t, 48, 90, 0.08), arms_down(),
                 {"upper_arm.R": [("Y", -4), ("X", -20 - 38 * math.sin(a))], "forearm.R": [("X", -75)], "hand.R": [("X", 10)],
                  "upper_arm.L": [("X", 45 * math.sin(a))], "forearm.L": [("X", -80)],
                  "spine": [("X", 8), ("Z", 7 * math.sin(a))], "chest": [("X", 6), ("Z", -9 * math.sin(a))],
                  "head": [("X", -8)], "hips": [("Z", -6 * math.sin(a))],
                  "loc": (0, -0.03, -0.05 + 0.05 * abs(math.cos(a)))})

CR = 55  # насколько присесть
def crouch_idle(t):
    br = math.sin(2 * math.pi * t)
    return merge(leg_cycle(0.0, 0, 0, 0, crouch=CR), arms_down(), torch_arm(extra=8, bob=br),
                 {"hips": [("X", 18)], "thigh.L": [("X", -18)], "thigh.R": [("X", -18)], "spine": [("X", 12)], "chest": [("X", 10 + br)], "head": [("X", -20)],
                  "upper_arm.L": [("X", -15)], "forearm.L": [("X", -40)],
                  "loc": (0, 0.05, -0.33 - 0.004 * br)})

def crouch_walk(t):
    a = 2 * math.pi * t
    return merge(leg_cycle(t, 20, 30, 0.02, crouch=CR), arms_down(), torch_arm(extra=8, bob=2 * math.sin(2 * a)),
                 {"hips": [("X", 18)], "thigh.L": [("X", -18)], "thigh.R": [("X", -18)], "spine": [("X", 14), ("Z", 4 * math.sin(a))], "chest": [("X", 10)], "head": [("X", -22)],
                  "upper_arm.L": [("X", -15 + 12 * math.sin(a))], "forearm.L": [("X", -40)],
                  "loc": (0, 0.05, -0.33 + 0.015 * abs(math.cos(a)))})

def ease(x):
    x = max(0.0, min(1.0, x))
    return x * x * (3 - 2 * x)

def lerp_pose(p0, p1, k):
    # линейно по углам (оба словаря одной структуры не обязательно): берём по осям
    out = {}
    keys = set(p0) | set(p1)
    for bn in keys:
        if bn == "loc":
            a = Vector(p0.get("loc", (0, 0, 0))); b = Vector(p1.get("loc", (0, 0, 0)))
            out["loc"] = tuple(a.lerp(b, k))
            continue
        acc = {}
        for ax, d in p0.get(bn, []):
            acc[ax] = acc.get(ax, 0) + d * (1 - k)
        for ax, d in p1.get(bn, []):
            acc[ax] = acc.get(ax, 0) + d * k
        out[bn] = [(ax, d) for ax, d in acc.items()]
    return out

def wardrobe_enter(t):
    # шаг вперёд, разворот на 180°, пригнуться и сесть внутрь (сдвиг назад в шкаф).
    st = idle(0.0)
    turn = ease((t - 0.15) / 0.45)
    duck = ease((t - 0.35) / 0.45)
    step = ease(t / 0.4)
    p = lerp_pose(st, crouch_idle(0.0), duck * 0.6)
    p = merge(p, {"hips": [("Z", 180 * turn)], "upper_arm.L": [("X", -50 * (1 - abs(2 * duck - 1)))],
                  "forearm.L": [("X", -30 * duck)]})
    L = Vector((0, -0.45 * step, 0)) + Vector(p.get("loc", (0, 0, 0)))
    p["loc"] = tuple(L)
    return p

def wardrobe_exit(t):
    out = ease(t / 0.7)
    p = lerp_pose(crouch_idle(0.0), idle(0.0), ease((t - 0.2) / 0.6))
    p = merge(p, {"upper_arm.L": [("X", -45 * (1 - out))]})
    p["loc"] = tuple(Vector(p.get("loc", (0, 0, 0))) + Vector((0, 0.35 * (1 - out), 0)))
    return p

def death(t):
    # толчок назад, колени подгибаются, падение на спину, руки раскинуты
    hit = ease(t / 0.15)
    knees = ease((t - 0.1) / 0.35)
    fall = ease((t - 0.35) / 0.5)
    p = idle(0.0)
    p = merge(p, {"chest": [("X", -20 * hit + 10 * knees)], "head": [("X", -25 * hit + 10 * knees), ("Z", 25 * fall)],
                  "upper_arm.L": [("Y", -50 * hit - 25 * fall), ("X", -20 * knees + 10 * fall)],
                  "upper_arm.R": [("Y", 45 * hit + 20 * fall), ("X", 35 * fall)],
                  "forearm.L": [("X", -30 * hit + 20 * fall)], "forearm.R": [("X", 30 * fall)],
                  "spine": [("X", 15 * knees - 10 * fall)],
                  "thigh.L": [("X", -55 * knees + 60 * fall)], "thigh.R": [("X", -35 * knees + 44 * fall), ("Y", 8 * fall)],
                  "shin.L": [("X", 95 * knees - 80 * fall)], "shin.R": [("X", 70 * knees - 58 * fall)],
                  "hips": [("X", -88 * fall), ("Y", 6 * fall)]})
    p["loc"] = (0, 0.12 * knees + 0.35 * fall, 0)
    return p

make_action("idle", 60, idle)
make_action("walk", 30, walk)
make_action("run", 20, run, lift=lambda t: 0.04 * max(0.0, math.sin(4 * math.pi * t)))
make_action("crouch_idle", 60, crouch_idle)
make_action("crouch_walk", 36, crouch_walk)
make_action("wardrobe_enter", 30, wardrobe_enter, loop=False)
make_action("wardrobe_exit", 24, wardrobe_exit, loop=False)
make_action("death", 48, death, loop=False)

# В NLA-дорожки, по одной на анимацию.
ad = rig.animation_data
for name, act, frames in ACTIONS:
    tr_ = ad.nla_tracks.new()
    tr_.name = name
    stp = tr_.strips.new(name, 0, act)
    stp.name = name
    tr_.mute = True
ad.action = None
set_pose({})

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "teammate.blend"))
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "teammate.glb"), export_format="GLB",
                          export_animation_mode="NLA_TRACKS", export_skins=True, export_apply=False,
                          export_yup=True, export_materials="EXPORT")
print("EXPORTED")
