"""Картонные коробки для LIMINAL (единичный куб 1×1×1, в игре масштабируется).
Запуск: /root/venv/bpy/bin/python prop_models.py OUTDIR"""
import math
import sys
sys.path.insert(0, __file__.rsplit("/", 1)[0])
import models as M
from models import mat, box, cyl, join, reset

M.OUT = sys.argv[-1] if len(sys.argv) > 1 else "/tmp/models"


def crate(name, open_top):
    reset()
    card = mat("Cardboard", (0.50, 0.38, 0.23), 0.0, 0.85)
    tape = mat("Tape", (0.62, 0.52, 0.34), 0.0, 0.35)
    ink = mat("Ink", (0.08, 0.06, 0.05), 0.0, 0.8)
    p = [box("Body", (1.0, 1.0, 0.98), (0, 0, 0.49), card, bevel=0.025, segs=2)]
    if open_top:
        # Открытые клапаны торчат вверх и в стороны.
        p.append(box("flap_a", (1.0, 0.02, 0.42), (0, -0.5, 1.12), card, bevel=0.01, rot=(math.radians(-28), 0, 0)))
        p.append(box("flap_b", (1.0, 0.02, 0.42), (0, 0.5, 1.1), card, bevel=0.01, rot=(math.radians(32), 0, 0)))
        p.append(box("flap_c", (0.02, 0.9, 0.36), (-0.5, 0, 1.08), card, bevel=0.01, rot=(0, math.radians(24), 0)))
        p.append(box("hole", (0.94, 0.94, 0.02), (0, 0, 0.97), ink, bevel=0.0))
    else:
        p.append(box("seam", (0.01, 1.0, 0.004), (0, 0, 0.982), ink, bevel=0.0))
        p.append(box("tape_top", (0.2, 1.02, 0.006), (0, 0, 0.985), tape, bevel=0.002))
        p.append(box("tape_f", (0.2, 0.006, 0.26), (0, -0.503, 0.86), tape, bevel=0.002))
        p.append(box("tape_b", (0.2, 0.006, 0.26), (0, 0.503, 0.86), tape, bevel=0.002))
    # Маркировка «верх» и номер партии на боку.
    p.append(box("label", (0.3, 0.004, 0.18), (0.24, -0.502, 0.5), mat("Label", (0.82, 0.78, 0.66), 0.0, 0.7), bevel=0.0))
    for i in range(3):
        p.append(box("line", (0.22, 0.003, 0.012), (0.24, -0.505, 0.55 - i * 0.04), ink, bevel=0.0))
    p.append(box("arrow", (0.03, 0.003, 0.12), (-0.25, -0.503, 0.55), ink, bevel=0.0))
    join("Crate", p, origin=(0, 0, 0))
    M.export(name)


def breaker_box():
    """Электрощиток: корпус с отбортовкой, монтажная панель с DIN-рейками,
    автоматы, жгут проводов, табличка с молнией; дверца отдельно (Door, петля слева).
    Перед щитка смотрит в -Y Blender (= +Z в Godot), низ корпуса на высоте 0.97."""
    reset()
    steel = mat("Steel", (0.46, 0.5, 0.47), 0.7, 0.45)
    paint = mat("Paint", (0.40, 0.43, 0.40), 0.15, 0.7)
    back = mat("Back", (0.16, 0.17, 0.17), 0.2, 0.8)
    rail = mat("Rail", (0.7, 0.7, 0.68), 0.9, 0.3)
    white = mat("Breaker", (0.86, 0.85, 0.8), 0.0, 0.45)
    black = mat("Black", (0.04, 0.04, 0.04), 0.0, 0.6)
    yel = mat("Yellow", (0.92, 0.72, 0.08), 0.0, 0.45)
    wires = [mat("WireR", (0.6, 0.08, 0.05), 0.0, 0.5), mat("WireB", (0.08, 0.2, 0.55), 0.0, 0.5),
             mat("WireY", (0.75, 0.65, 0.1), 0.0, 0.5), mat("WireK", (0.05, 0.05, 0.05), 0.0, 0.5)]
    W, H, D = 0.56, 0.76, 0.14
    cz = 1.35
    body = []
    # Короб: задняя стенка и четыре борта (внутри пусто — видно начинку).
    body.append(box("back", (W, 0.01, H), (0, -0.005, cz), steel, bevel=0.002))
    body.append(box("side_l", (0.012, D, H), (-W / 2 + 0.006, -D / 2, cz), steel, bevel=0.003))
    body.append(box("side_r", (0.012, D, H), (W / 2 - 0.006, -D / 2, cz), steel, bevel=0.003))
    body.append(box("top", (W, D, 0.012), (0, -D / 2, cz + H / 2 - 0.006), steel, bevel=0.003))
    body.append(box("bottom", (W, D, 0.012), (0, -D / 2, cz - H / 2 + 0.006), steel, bevel=0.003))
    # Отбортовка по переднему краю.
    for (sx, sz, px, pz) in ((W + 0.02, 0.02, 0, cz + H / 2), (W + 0.02, 0.02, 0, cz - H / 2),
                             (0.02, H + 0.02, -W / 2, cz), (0.02, H + 0.02, W / 2, cz)):
        body.append(box("flange", (sx, 0.008, sz), (px, -D - 0.002, pz), steel, bevel=0.002))
    # Сальники снизу.
    for x in (-0.15, -0.05, 0.05):
        body.append(cyl("gland", 0.018, 0.03, (x, -D * 0.55, cz - H / 2 - 0.012), black, verts=16))
    join("Body", body, origin=(0, 0, 0))
    inner = []
    inner.append(box("plate", (W - 0.05, 0.006, H - 0.06), (0, -0.016, cz), back, bevel=0.0))
    # Две DIN-рейки с автоматами (верхняя — 7 шт., нижняя — 3 и место под рубильник).
    for row, (zr, n, x0) in enumerate(((cz + 0.2, 7, -0.21), (cz - 0.02, 3, -0.21))):
        inner.append(box("din", (W - 0.08, 0.008, 0.035), (0, -0.024, zr), rail, bevel=0.001))
        for i in range(n):
            x = x0 + i * 0.07
            inner.append(box("mcb", (0.06, 0.07, 0.11), (x, -0.06, zr), white, bevel=0.004))
            inner.append(box("tog", (0.016, 0.03, 0.022), (x, -0.1, zr + 0.012 * (1 if (i + row) % 3 else -1)), black, bevel=0.003))
            inner.append(box("lbl", (0.05, 0.002, 0.012), (x, -0.096, zr - 0.04), yel, bevel=0.0))
    # Жгуты проводов сверху вниз по левому краю.
    for k, m in enumerate(wires):
        x = -W / 2 + 0.04 + k * 0.012
        inner.append(cyl("wire", 0.004, H - 0.12, (x, -0.03, cz), m, verts=8))
        inner.append(box("tie", (0.06, 0.012, 0.008), (-W / 2 + 0.058, -0.03, cz + 0.25 - k * 0.12), black, bevel=0.0))
    join("Inner", inner, origin=(0, 0, 0))
    # Табличка над щитком: жёлтая эмаль с чёрной каймой и молнией (текст пишет игра).
    sign = [box("plate", (0.66, 0.008, 0.11), (0, -0.006, cz + H / 2 + 0.1), yel, bevel=0.003),
            box("rim", (0.67, 0.006, 0.12), (0, -0.002, cz + H / 2 + 0.1), black, bevel=0.002)]
    bolt = [(0.0, 0.045), (-0.02, 0.0), (-0.003, 0.0), (-0.018, -0.045), (0.022, 0.008), (0.004, 0.008), (0.018, 0.045)]
    import bpy, bmesh
    me = bpy.data.meshes.new("bolt")
    bm = bmesh.new()
    vs = [bm.verts.new((-0.285 + x, -0.0115, cz + H / 2 + 0.1 + z)) for x, z in bolt]
    bm.faces.new(vs)
    bm.to_mesh(me)
    ob = bpy.data.objects.new("bolt", me)
    bpy.context.collection.objects.link(ob)
    ob.data.materials.append(black)
    sign.append(ob)
    join("Sign", sign, origin=(0, 0, 0))
    # Дверца на левой петле; в игре поворачивается вокруг своего начала.
    door = [box("leaf", (W, 0.015, H), (W / 2, -0.0075, 0), paint, bevel=0.004),
            box("rib", (W - 0.08, 0.006, 0.02), (W / 2, -0.017, 0.25), paint, bevel=0.002),
            box("handle", (0.025, 0.03, 0.1), (W - 0.05, -0.03, 0), black, bevel=0.006),
            box("vent", (0.2, 0.004, 0.08), (W / 2, -0.016, -0.25), black, bevel=0.0)]
    for z in (0.25, -0.25):
        door.append(cyl("hinge", 0.008, 0.06, (0, -0.008, z), steel, verts=10))
    join("Door", door, origin=(0, 0, 0))
    M.export("breaker_box")


if __name__ == "__main__":
    import os
    os.makedirs(M.OUT, exist_ok=True)
    crate("crate_closed", False)
    crate("crate_open", True)
    breaker_box()
