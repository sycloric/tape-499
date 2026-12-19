"""Картонные коробки для LIMINAL (единичный куб 1×1×1, в игре масштабируется).
Запуск: /root/venv/bpy/bin/python prop_models.py OUTDIR"""
import math
import sys
sys.path.insert(0, __file__.rsplit("/", 1)[0])
import models as M
from models import mat, box, join, reset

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


if __name__ == "__main__":
    import os
    os.makedirs(M.OUT, exist_ok=True)
    crate("crate_closed", False)
    crate("crate_open", True)
