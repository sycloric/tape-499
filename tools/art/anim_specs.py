"""Описание анимаций для Blender: для каждого монстра — набор клипов, для каждой
части — функция t∈[0,1) → (dx, dy, rot_deg, sx, sy). t зациклен для idle.
Плюс параметры «ветра» (смещение шумом) для волос, дыма и лохмотьев.
"""
import math

TAU = math.tau


def s(t, f=1.0, ph=0.0):
    return math.sin(TAU * (t * f + ph))


def jitter(t, seed, f=7.0):
    # детерминированная «дрожь» — сумма синусов с некратными частотами
    return (math.sin(TAU * (t * f + seed * 0.37)) * 0.5 + math.sin(TAU * (t * f * 2 + seed * 0.71)) * 0.3
            + math.sin(TAU * (t * f * 3 + seed * 1.3)) * 0.2)


def ease(x):
    x = max(0.0, min(1.0, x))
    return x * x * (3 - 2 * x)


# ---- лавочник Отто (keeper): веки и свечение очков «приклеены» к голове
_KH = (500, 520)   # шарнир головы (шея)


def _follow(head, piv, extra=None):
    """Часть двигается вместе с головой, хотя крутится вокруг своего шарнира.
    extra(t) -> (sx, sy) — свой масштаб (веки)."""
    vx, vy = piv[0] - _KH[0], piv[1] - _KH[1]

    def f(t):
        dx, dy, rot, sx, sy = head(t)
        a = math.radians(rot)
        ux, uy = vx, -vy
        rx, ry = ux * math.cos(a) - uy * math.sin(a), ux * math.sin(a) + uy * math.cos(a)
        ex = extra(t) if extra else (1.0, 1.0)
        return (dx + rx - ux, dy - (ry - uy), rot, ex[0], ex[1])
    return f


def _bump(t, c, w):
    x = max(0.0, 1.0 - abs(t - c) / w)
    return x * x * (3 - 2 * x)


def _k_idle_head(t):
    tilt = 7.0 * (_bump(t, 0.58, 0.2))
    return (3 * s(t, 1, .1), 2 * s(t, 2), 3 * s(t, 1, .1) + tilt, 1, 1)


def _k_idle_lids(t):
    b = max(_bump(t, 0.33, 0.035), _bump(t, 0.84, 0.03), _bump(t, 0.90, 0.03))
    return (1.0, 0.1 + 0.9 * b)


def _k_nod_head(t):
    n = abs(math.sin(TAU * t))
    return (0, 14 * n, -3 * n, 1, 1)


def _k_deny_head(t):
    w = math.sin(TAU * t * 3) * math.sin(math.pi * t)
    return (6 * w, 3 * math.sin(math.pi * t), 8 * w, 1, 1)


SPECS = {
    "rage": {
        "wind": {"hair": 9, "aura": 12, "body": 3},
        "clips": {
            "idle": {"frames": 24, "loop": True, "parts": {
                "head": lambda t: (jitter(t, 1, 2) * 3, s(t) * 4, s(t, 1, .25) * 3 + jitter(t, 2, 4) * 1.5, 1 + s(t) * 0.015, 1 - s(t) * 0.015),
                "jaw": lambda t: (0, 8 + 8 * (0.5 + 0.5 * s(t, 2)), jitter(t, 3, 3) * 2, 1, 1),
                "mouth": lambda t: (0, 6 + 6 * (0.5 + 0.5 * s(t, 2)), 0, 1, 1 + 0.15 * (0.5 + 0.5 * s(t, 2))),
                "eyes": lambda t: (jitter(t, 1, 2) * 3, s(t) * 4, 0, 1 + 0.08 * jitter(t, 5, 6), 1 + 0.08 * jitter(t, 5, 6)),
                "hand_l": lambda t: (0, 0, -6 + s(t, 1, .1) * 8 + jitter(t, 7, 5) * 2, 1, 1),
                "hand_r": lambda t: (0, 0, 6 - s(t, 1, .6) * 8 + jitter(t, 8, 5) * 2, 1, 1),
                "body": lambda t: (0, s(t) * 3, 0, 1 + s(t) * 0.02, 1),
                "hair": lambda t: (0, s(t) * 4, s(t, 1, .3) * 2, 1, 1 + 0.04 * s(t, 2)),
            }},
            "attack": {"frames": 16, "loop": False, "parts": {
                "head": lambda t: (jitter(t, 1, 9) * 8 * t, -30 * ease(t), jitter(t, 2, 9) * 6 * t, 1 + 0.25 * ease(t), 1 + 0.25 * ease(t)),
                "jaw": lambda t: (0, -30 * ease(t) + 90 * ease(t * 1.5), 0, 1 + 0.25 * ease(t), 1 + 0.6 * ease(t * 1.5)),
                "mouth": lambda t: (0, -30 * ease(t) + 60 * ease(t * 1.5), 0, 1 + 0.25 * ease(t), 1 + 1.2 * ease(t * 1.5)),
                "eyes": lambda t: (jitter(t, 1, 9) * 8 * t, -30 * ease(t), 0, 1 + 0.6 * ease(t), 1 + 0.6 * ease(t)),
                "hand_l": lambda t: (-40 * ease(t), -60 * ease(t), -35 * ease(t), 1 + 0.2 * t, 1 + 0.2 * t),
                "hand_r": lambda t: (40 * ease(t), -60 * ease(t), 35 * ease(t), 1 + 0.2 * t, 1 + 0.2 * t),
                "hair": lambda t: (0, -40 * ease(t), 0, 1 + 0.2 * t, 1 + 0.5 * ease(t)),
            }},
        }},
    "draft": {
        "wind": {"hair": 13, "body": 17, "aura": 15},
        "clips": {
            "idle": {"frames": 16, "loop": True, "parts": {
                "head": lambda t: (jitter(t, 1, 3) * 6, jitter(t, 2, 3) * 4, jitter(t, 3, 2) * 4, 1 - 0.03 * s(t, 2), 1 + 0.05 * s(t, 2)),
                "eyes": lambda t: (jitter(t, 1, 3) * 6, jitter(t, 2, 3) * 4, 0, 1 + 0.15 * jitter(t, 4, 8), 1 + 0.15 * jitter(t, 4, 8)),
                "hair": lambda t: (jitter(t, 1, 3) * 6, 0, s(t, 2) * 3, 1, 1 + 0.06 * s(t, 2)),
                "body": lambda t: (0, 0, s(t, 1) * 2, 1 + 0.05 * s(t, 2), 1 + 0.04 * s(t, 1, .3)),
            }},
            "attack": {"frames": 16, "loop": False, "parts": {
                "head": lambda t: (jitter(t, 1, 12) * 10 * t, -20 * ease(t), jitter(t, 3, 9) * 8 * t, 1 + 0.3 * ease(t), 1 + 0.45 * ease(t)),
                "eyes": lambda t: (jitter(t, 1, 12) * 10 * t, -20 * ease(t), 0, 1 + 0.6 * ease(t), 1 + 0.6 * ease(t)),
                "hair": lambda t: (0, -30 * ease(t), 0, 1 + 0.3 * t, 1 + 0.5 * t),
                "body": lambda t: (0, 0, 0, 1 + 0.4 * t, 1 + 0.2 * t),
            }},
        }},
    "echo": {
        "wind": {"aura": 11, "rings": 4},
        "clips": {
            "idle": {"frames": 24, "loop": True, "parts": {
                "head": lambda t: (0, s(t) * 3, s(t, 1, .2) * 4, 1, 1),
                "eyes": lambda t: (0, s(t) * 3, 0, 1 + 0.1 * jitter(t, 2, 6), 1 + 0.1 * jitter(t, 2, 6)),
                "ghost1": lambda t: (s(t, 1) * 35, s(t, 1, .25) * 18, s(t, 1) * 8, 1.04, 1.04),
                "ghost2": lambda t: (-s(t, 1, .5) * 50, -s(t, 1, .75) * 24, -s(t, 1) * 10, 1.08, 1.08),
                "rings": lambda t: (0, 0, t * 30, 1 + 0.12 * (t % 1), 1 + 0.12 * (t % 1)),
                "body": lambda t: (0, s(t) * 2, 0, 1, 1),
            }},
            "attack": {"frames": 16, "loop": False, "parts": {
                "head": lambda t: (0, -25 * ease(t), jitter(t, 1, 10) * 10 * t, 1 + 0.3 * ease(t), 1 + 0.3 * ease(t)),
                "eyes": lambda t: (0, -25 * ease(t), 0, 1 + 0.5 * ease(t), 1 + 0.5 * ease(t)),
                "ghost1": lambda t: (60 * (1 - t), -25 * ease(t), 0, 1 + 0.4 * t, 1 + 0.4 * t),
                "ghost2": lambda t: (-80 * (1 - t), -25 * ease(t), 0, 1 + 0.5 * t, 1 + 0.5 * t),
                "rings": lambda t: (0, 0, 0, 1 + t, 1 + t),
            }},
        }},
    "mannequin": {
        "wind": {"aura": 5},
        # Позы: манекен не двигается плавно — он «перескакивает» между ними.
        "clips": {
            "poses": {"frames": 6, "loop": False, "step": True, "parts": {
                "head": lambda t: (0, 0, [0, 25, -18, 40, -8, 70][int(t * 6)], 1, 1),
                "eyes": lambda t: (0, 0, [0, 25, -18, 40, -8, 70][int(t * 6)], 1, 1),
                "arm_l": lambda t: (0, 0, [0, -40, 15, -110, -20, 30][int(t * 6)], 1, 1),
                "arm_r": lambda t: (0, 0, [0, 30, 100, 10, 140, -15][int(t * 6)], 1, 1),
                "torso": lambda t: (0, 0, [0, 4, -6, 8, -3, 10][int(t * 6)], 1, 1),
            }},
            "attack": {"frames": 12, "loop": False, "parts": {
                "head": lambda t: (0, -30 * ease(t), 90 * ease(t * 2) - 30 * ease(t), 1 + 0.4 * ease(t), 1 + 0.4 * ease(t)),
                "eyes": lambda t: (0, -30 * ease(t), 90 * ease(t * 2) - 30 * ease(t), 1 + 0.4 * ease(t), 1 + 0.4 * ease(t)),
                "arm_l": lambda t: (0, 0, -150 * ease(t * 1.5), 1, 1),
                "arm_r": lambda t: (0, 0, 150 * ease(t * 1.5), 1, 1),
            }},
        }},
    "tenant": {
        "wind": {"hair_back": 3, "aura": 6},
        "clips": {
            "idle": {"frames": 24, "loop": True, "parts": {
                "head": lambda t: (0, s(t) * 3, s(t, 1, .3) * 6 + jitter(t, 1, 5) * 1.5, 1, 1),
                "eyes": lambda t: (0, s(t) * 3, s(t, 1, .3) * 6, 1, 1),
                "hand_l": lambda t: (0, 0, s(t, 1) * 3 + jitter(t, 2, 6) * 1.5, 1, 1),
                "hand_r": lambda t: (0, 0, -s(t, 1, .5) * 3 + jitter(t, 3, 6) * 1.5, 1, 1),
                "hair_back": lambda t: (0, 0, s(t, 1, .3) * 3, 1, 1),
            }},
            "attack": {"frames": 16, "loop": False, "parts": {
                "head": lambda t: (jitter(t, 1, 12) * 10 * t, -30 * ease(t), 35 * ease(t), 1 + 0.35 * ease(t), 1 + 0.35 * ease(t)),
                "eyes": lambda t: (jitter(t, 1, 12) * 10 * t, -30 * ease(t), 35 * ease(t), 1 + 0.35 * ease(t), 1 + 0.35 * ease(t)),
                "hand_l": lambda t: (60 * ease(t), -40 * ease(t), 25 * ease(t), 1 + 0.2 * t, 1 + 0.2 * t),
                "hand_r": lambda t: (-60 * ease(t), -40 * ease(t), -25 * ease(t), 1 + 0.2 * t, 1 + 0.2 * t),
            }},
        }},
    "changeling": {
        "wind": {"aura": 10},
        "clips": {
            "idle": {"frames": 24, "loop": True, "parts": {
                "head": lambda t: (jitter(t, 1, 3) * 2, s(t) * 3, 14 + s(t, 1, .2) * 6 + jitter(t, 2, 9) * 2, 1, 1),
                "eyes": lambda t: (jitter(t, 1, 3) * 2, s(t) * 3, 14 + s(t, 1, .2) * 6 + jitter(t, 2, 9) * 2, 1, 1),
                "body": lambda t: (0, s(t) * 3, 0, 1 + s(t) * 0.015, 1),
                "hand_l": lambda t: (0, 0, s(t, 1, .1) * 3 + jitter(t, 7, 8) * 1.5, 1, 1),
                "hand_r": lambda t: (0, 0, -s(t, 1, .6) * 3 + jitter(t, 8, 8) * 1.5, 1, 1),
            }},
            "attack": {"frames": 16, "loop": False, "parts": {
                "head": lambda t: (jitter(t, 1, 14) * 10 * t, 60 * ease(t), 14 - 14 * ease(t) + jitter(t, 2, 14) * 6 * t, 1 + 0.45 * ease(t), 1 + 0.45 * ease(t)),
                "eyes": lambda t: (jitter(t, 1, 14) * 10 * t, 60 * ease(t), 14 - 14 * ease(t) + jitter(t, 2, 14) * 6 * t, 1 + 0.45 * ease(t), 1 + 0.45 * ease(t)),
                "body": lambda t: (0, 30 * ease(t), 0, 1 + 0.2 * ease(t), 1 + 0.1 * ease(t)),
                "hand_l": lambda t: (90 * ease(t), 160 * ease(t), -40 * ease(t), 1 + 0.2 * t, 1 + 0.2 * t),
                "hand_r": lambda t: (-90 * ease(t), 160 * ease(t), 40 * ease(t), 1 + 0.2 * t, 1 + 0.2 * t),
            }},
        }},
    "puppeteer": {
        "wind": {"aura": 9},
        "clips": {
            "idle": {"frames": 24, "loop": True, "parts": {
                "head": lambda t: (0, 0, s(t, 1) * 8, 1, 1),
                "jaw": lambda t: (0, 4 + 4 * max(0, s(t, 2)), s(t, 1) * 8, 1, 1),
                "eyes": lambda t: (0, 0, s(t, 1) * 8, 1, 1),
                "arm_l": lambda t: (0, 0, s(t, 1, .1) * 14, 1, 1),
                "arm_r": lambda t: (0, 0, s(t, 1, .6) * 14, 1, 1),
                "leg_l": lambda t: (0, 0, s(t, 1, .35) * 10, 1, 1),
                "leg_r": lambda t: (0, 0, s(t, 1, .85) * 10, 1, 1),
                "torso": lambda t: (0, s(t, 2) * 4, s(t, 1, .2) * 3, 1, 1),
            }},
            "tremble": {"frames": 16, "loop": True, "parts": {
                "strings": lambda t: (jitter(t, 1, 16) * 4, 0, 0, 1, 1),
                "head": lambda t: (jitter(t, 2, 14) * 4, jitter(t, 3, 14) * 3, 15 + jitter(t, 4, 16) * 6, 1, 1),
                "jaw": lambda t: (jitter(t, 2, 14) * 4, 14 + 10 * abs(jitter(t, 5, 16)), 15 + jitter(t, 4, 16) * 6, 1, 1),
                "eyes": lambda t: (jitter(t, 2, 14) * 4, jitter(t, 3, 14) * 3, 15 + jitter(t, 4, 16) * 6, 1.2, 1.2),
                "arm_l": lambda t: (0, 0, -35 + jitter(t, 6, 16) * 10, 1, 1),
                "arm_r": lambda t: (0, 0, 35 + jitter(t, 7, 16) * 10, 1, 1),
                "leg_l": lambda t: (0, 0, jitter(t, 8, 16) * 8, 1, 1),
                "leg_r": lambda t: (0, 0, jitter(t, 9, 16) * 8, 1, 1),
                "torso": lambda t: (jitter(t, 10, 14) * 3, 0, jitter(t, 11, 14) * 2, 1, 1),
            }},
            "attack": {"frames": 16, "loop": False, "parts": {
                "head": lambda t: (0, -40 * ease(t), 0, 1 + 0.4 * ease(t), 1 + 0.4 * ease(t)),
                "jaw": lambda t: (0, -40 * ease(t) + 50 * ease(t * 1.5), 0, 1 + 0.4 * ease(t), 1 + 0.4 * ease(t)),
                "eyes": lambda t: (0, -40 * ease(t), 0, 1 + 0.7 * ease(t), 1 + 0.7 * ease(t)),
                "arm_l": lambda t: (0, 0, -120 * ease(t), 1, 1),
                "arm_r": lambda t: (0, 0, 120 * ease(t), 1, 1),
            }},
        }},
    "concierge": {
        "wind": {"aura": 10},
        "clips": {
            "idle": {"frames": 24, "loop": True, "parts": {
                "head": lambda t: (0, s(t) * 5, s(t, 1, .3) * 3, 1, 1),
                "eyes": lambda t: (0, s(t) * 5, s(t, 1, .3) * 3, 1 + 0.06 * jitter(t, 1, 8), 1 + 0.06 * jitter(t, 1, 8)),
                "arm_l": lambda t: (0, 0, s(t, 1, .1) * 6, 1, 1),
                "arm_r": lambda t: (0, 0, -s(t, 1, .6) * 6, 1, 1),
                "coat": lambda t: (0, s(t) * 3, 0, 1 + 0.01 * s(t), 1),
            }},
            "attack": {"frames": 16, "loop": False, "parts": {
                "head": lambda t: (0, -50 * ease(t), jitter(t, 1, 10) * 6 * t, 1 + 0.4 * ease(t), 1 + 0.4 * ease(t)),
                "eyes": lambda t: (0, -50 * ease(t), 0, 1 + 0.8 * ease(t), 1 + 0.8 * ease(t)),
                "arm_l": lambda t: (0, 0, -70 * ease(t), 1, 1),
                "arm_r": lambda t: (0, 0, 70 * ease(t), 1, 1),
            }},
        }},
    "keeper": {
        "wind": {"aura": 6},
        "clips": {
            "idle": {"frames": 48, "loop": True, "parts": {
                "head": _k_idle_head,
                "eyes": _follow(_k_idle_head, (500, 500)),
                "lids": _follow(_k_idle_head, (500, 296), _k_idle_lids),
                "body": lambda t: (0, 2 * s(t, 2), 0, 1 + 0.012 * s(t, 2), 1 + 0.006 * s(t, 2)),
                "hand_l": lambda t: (0, 1.5 * s(t, 2), 1.2 * s(t, 1, .2), 1, 1),
                "hand_r": lambda t: (0, 1.5 * s(t, 2), -1.2 * s(t, 1, .7) - 2.5 * _bump(t, 0.2, 0.04) - 2.5 * _bump(t, 0.27, 0.04), 1, 1),
            }},
            "nod": {"frames": 16, "loop": False, "parts": {
                "head": _k_nod_head,
                "eyes": _follow(_k_nod_head, (500, 500)),
                "lids": _follow(_k_nod_head, (500, 296), lambda t: (1.0, 0.1 + 0.55 * abs(math.sin(TAU * t)))),
                "body": lambda t: (0, 4 * math.sin(math.pi * t), 0, 1, 1),
                "hand_l": lambda t: (0, 0, 4 * math.sin(math.pi * t), 1, 1),
                "hand_r": lambda t: (0, -8 * math.sin(math.pi * t), -16 * math.sin(math.pi * t), 1, 1),
            }},
            "deny": {"frames": 16, "loop": False, "parts": {
                "head": _k_deny_head,
                "eyes": _follow(_k_deny_head, (500, 500)),
                "lids": _follow(_k_deny_head, (500, 296), lambda t: (1.0, 0.1 + 0.3 * math.sin(math.pi * t))),
                "hand_l": lambda t: (0, 0, 0, 1, 1),
                "hand_r": lambda t: (0, -10 * math.sin(math.pi * t), -26 * math.sin(math.pi * t) + 5 * math.sin(TAU * t * 4) * math.sin(math.pi * t), 1, 1),
            }},
        }},
    "rift": {
        "wind": {"aura": 15, "edge": 5, "inside": 7},
        "clips": {
            "idle": {"frames": 24, "loop": True, "parts": {
                "hands": lambda t: (jitter(t, 1, 3) * 6, jitter(t, 2, 3) * 6, s(t, 1) * 3, 1 + 0.04 * s(t, 2), 1 + 0.04 * s(t, 2)),
                "faces": lambda t: (0, s(t, 1) * 10, 0, 1, 1),
                "edge": lambda t: (0, 0, 0, 1 + 0.03 * s(t, 2), 1),
                "inside": lambda t: (0, 0, 0, 1 + 0.03 * s(t, 2), 1),
                "eyes": lambda t: (0, s(t, 1) * 10, 0, 1, 1),
            }},
            "attack": {"frames": 16, "loop": False, "parts": {
                "hands": lambda t: (0, 0, 0, 1 + 0.6 * ease(t), 1 + 0.6 * ease(t)),
                "faces": lambda t: (0, 0, 0, 1 + 0.3 * ease(t), 1 + 0.3 * ease(t)),
                "edge": lambda t: (0, 0, 0, 1 + 0.8 * ease(t), 1 + 0.1 * t),
                "inside": lambda t: (0, 0, 0, 1 + 0.8 * ease(t), 1 + 0.1 * t),
                "eyes": lambda t: (0, 0, 0, 1 + 0.3 * ease(t), 1 + 0.3 * ease(t)),
            }},
        }},
}

# Кадр скримера: откуда камера наезжает (центр в единицах 0..1000 и размер кадра по высоте)
JUMP = {
    "rage": ((500, 390), 760, 470),
    "draft": ((500, 420), 800, 500),
    "echo": ((500, 380), 720, 450),
    "mannequin": ((500, 150), 520, 260),
    "tenant": ((500, 360), 760, 480),
    "puppeteer": ((500, 200), 520, 280),
    "concierge": ((500, 280), 760, 470),
    "rift": ((500, 480), 1000, 620),
    "changeling": ((500, 330), 720, 460),
}
