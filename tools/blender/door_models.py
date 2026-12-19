"""Двери для LIMINAL: полотно с филёнками, фурнитура и наличник.
Запуск: /root/venv/bpy/bin/python door_models.py OUTDIR
Оси Blender: x = x в Godot, -Y = +Z в Godot (сторона игрока), Z = высота."""
import math
import sys
sys.path.insert(0, __file__.rsplit("/", 1)[0])
import models as M
from models import mat, box, cyl, torus, sphere, join, reset

M.OUT = sys.argv[-1] if len(sys.argv) > 1 else "/tmp/models"

LW, LH, LT = 0.935, 2.11, 0.045     # полотно: ширина, высота, толщина
Y0 = 0.01                           # зазор под полотном


def _panel(name, x0, x1, z0, z1, side, wood, trim):
    """Филёнка: выпуклая доска с фаской и рамка-калёвка вокруг неё."""
    s = -1 if side > 0 else 1        # сторона игрока = -Y
    face = s * LT / 2
    w, h = x1 - x0, z1 - z0
    cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
    out = [box(name, (w - 0.05, 0.012, h - 0.05), (cx, face + s * 0.003, cz), wood, bevel=0.018, segs=3)]
    m = 0.016
    out.append(box(name + "_t", (w + m, 0.01, m), (cx, face + s * 0.004, z1), trim, bevel=0.005, segs=2))
    out.append(box(name + "_b", (w + m, 0.01, m), (cx, face + s * 0.004, z0), trim, bevel=0.005, segs=2))
    out.append(box(name + "_l", (m, 0.01, h + m), (x0, face + s * 0.004, cz), trim, bevel=0.005, segs=2))
    out.append(box(name + "_r", (m, 0.01, h + m), (x1, face + s * 0.004, cz), trim, bevel=0.005, segs=2))
    return out


def door():
    reset()
    wood = mat("DoorWood", (0.55, 0.47, 0.35), 0.0, 0.55)
    trim = mat("DoorTrim", (0.47, 0.39, 0.28), 0.0, 0.5)
    steel = mat("Steel", (0.62, 0.62, 0.6), 0.9, 0.28)
    brass = mat("BrassDark", (0.55, 0.42, 0.22), 0.9, 0.4)
    dark = mat("Dark", (0.02, 0.02, 0.02), 0.0, 0.9)
    # --- полотно
    slab = [box("slab", (LW, LT, LH), (LW / 2, 0, Y0 + LH / 2), wood, bevel=0.004, segs=2)]
    for side in (1, -1):
        slab += _panel("pl", 0.12, LW - 0.12, Y0 + 0.16, Y0 + 0.92, side, wood, trim)
        slab += _panel("pm", 0.12, LW - 0.12, Y0 + 1.04, Y0 + 1.48, side, wood, trim)
        slab += _panel("pu", 0.12, LW - 0.12, Y0 + 1.82, Y0 + LH - 0.12, side, wood, trim)
    join("Slab", slab, origin=(0, 0, 0))
    # --- фурнитура: ручки-нажимы, розетки, накладка с личинкой, петли, отбойник
    hw = []
    hx, hz = LW - 0.085, Y0 + 1.0
    for side in (1, -1):
        s = -1 if side > 0 else 1
        f = s * LT / 2
        hw.append(box("plate", (0.05, 0.008, 0.24), (hx, f + s * 0.004, hz - 0.04), steel, bevel=0.003))
        hw.append(cyl("rose", 0.026, 0.012, (hx, f + s * 0.012, hz), steel, rot=(math.pi / 2, 0, 0), verts=28, bevel=0.003))
        hw.append(cyl("neck", 0.009, 0.05, (hx, f + s * 0.04, hz), steel, rot=(math.pi / 2, 0, 0), verts=14))
        hw.append(box("lever", (0.13, 0.018, 0.02), (hx - 0.06, f + s * 0.062, hz), steel, bevel=0.007, segs=3))
        hw.append(sphere("tip", 0.012, (hx - 0.125, f + s * 0.062, hz), steel, segs=12))
        hw.append(cyl("keyhole", 0.006, 0.004, (hx, f + s * 0.0085, hz - 0.12), dark, rot=(math.pi / 2, 0, 0), verts=10))
        hw.append(box("kick", (LW - 0.06, 0.004, 0.16), (LW / 2, f + s * 0.002, Y0 + 0.1), brass, bevel=0.002))
    for z in (Y0 + 0.24, Y0 + 1.05, Y0 + LH - 0.24):
        hw.append(cyl("hinge", 0.011, 0.1, (-0.004, -LT / 2 + 0.006, z), steel, verts=12))
        hw.append(cyl("cap", 0.0125, 0.008, (-0.004, -LT / 2 + 0.006, z + 0.054), steel, verts=12))
    join("Hardware", hw, origin=(0, 0, 0))
    M.export("door")


def door_casing():
    """Наличник одной стороны проёма (для двери шириной 1.0 и высотой 2.15)."""
    reset()
    trim = mat("Casing", (0.33, 0.26, 0.18), 0.0, 0.45)
    W, H = 1.0, 2.15
    p = []
    cw, ct = 0.085, 0.022
    for sx in (-1, 1):
        x = sx * (W / 2 + cw / 2)
        p.append(box("side", (cw, ct, H + 0.01), (x, -ct / 2, (H + 0.01) / 2), trim, bevel=0.006, segs=3))
        p.append(box("bead", (0.012, 0.008, H), (x - sx * (cw / 2 - 0.012), -ct - 0.002, H / 2), trim, bevel=0.003))
        p.append(box("plinth", (cw + 0.012, ct + 0.008, 0.16), (x, -(ct + 0.008) / 2, 0.08), trim, bevel=0.005, segs=2))
    hw = W + 2 * cw
    p.append(box("head", (hw + 0.03, ct + 0.006, 0.1), (0, -(ct + 0.006) / 2, H + 0.06), trim, bevel=0.006, segs=3))
    p.append(box("crown", (hw + 0.06, ct + 0.022, 0.025), (0, -(ct + 0.022) / 2, H + 0.12), trim, bevel=0.006, segs=3))
    join("Casing", p, origin=(0, 0, 0))
    M.export("door_casing")


if __name__ == "__main__":
    import os
    os.makedirs(M.OUT, exist_ok=True)
    door()
    door_casing()
