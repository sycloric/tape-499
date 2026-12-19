#!/usr/bin/env python3
"""Генератор логотипа TAPE 499 / ПЛЁНКА 499 (векторный SVG, без шрифтов).

Каждая буква собрана из своих многоугольников по одной сетке:
высота прописной H=100, ширина ножки S, толщина перекладин B, трафаретный
зазор G в местах стыков, срезанный верхний левый угол C (как у слотов OSD).
Потом весь знак режется горизонтальной «полосой трекинга»: нижняя полоса
сдвигается вправо и получает тонкие красный/голубой края.

Запуск:  python3 ui_kit/tools/logo_gen.py   (пишет ui_kit/branding/*.svg)
PNG делает Godot: ui_kit/tools/render_logo.gd.
"""
import math
import os

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "branding")

BONE = "#EDE3C7"
BONE_DIM = "#A39C86"
AMBER = "#FFB547"
AMBER_DEEP = "#C9731E"
INK = "#0B0A08"
RED = "#F0402E"
CYAN = "#33BFFF"

# --------------------------------------------------------------- сетка букв
H = 100.0     # высота прописной
S = 21.0      # ножка
B = 18.0      # перекладина
G = 4.0       # трафаретный зазор
C = 11.0      # срез угла
W = 60.0      # ширина буквы
TRACK = 9.0   # расстояние между буквами
MID = 39.0    # верх средних перекладин (низ = MID+B = 57)

TEAR_Y = 63.0     # линия срыва (доля ~0.6 высоты)
TEAR_GAP = 2.6    # прозрачная щель срыва
TEAR_DX = 7.0     # сдвиг нижней полосы вправо
GHOST = 2.6       # ширина цветных краёв


def rect(x0, y0, x1, y1, tl=0.0, tr=0.0, br=0.0, bl=0.0):
    pts = []
    pts += [(x0, y0 + tl), (x0 + tl, y0)] if tl else [(x0, y0)]
    pts += [(x1 - tr, y0), (x1, y0 + tr)] if tr else [(x1, y0)]
    pts += [(x1, y1 - br), (x1 - br, y1)] if br else [(x1, y1)]
    pts += [(x0 + bl, y1), (x0, y1 - bl)] if bl else [(x0, y1)]
    return pts


def glyph(ch):
    """Многоугольники буквы в локальных координатах (0..w, 0..H) и ширина."""
    w = W
    p = []
    if ch == "T":
        p.append(rect(0, 0, w, B, tl=C))
        p.append(rect(w / 2 - S / 2, B + G, w / 2 + S / 2, H))
    elif ch in ("A", "А"):
        k = 20.0  # скос плеч
        m = w / 2
        p.append([(0, k), (k, 0), (m - G / 2, 0), (m - G / 2, B), (S, B), (S, H), (0, H)])
        p.append([(m + G / 2, 0), (w - k, 0), (w, k), (w, H), (w - S, H), (w - S, B), (m + G / 2, B)])
        p.append(rect(S, MID + 4, w - S, MID + 4 + B - 2))
    elif ch == "P":
        bowl = 60.0
        p.append(rect(0, 0, S, H, tl=C))
        p.append(rect(S + G, 0, w, B, tr=8))
        p.append(rect(w - S, 0, w, bowl, tr=8, br=8))
        p.append(rect(S + G, bowl - B, w - 4, bowl, br=8))
    elif ch in ("E", "Е", "Ё"):
        w = W - 6
        p.append(rect(0, 0, S, H, tl=C))
        p.append(rect(S + G, 0, w, B))
        p.append(rect(S + G, MID, w - 7, MID + B))
        p.append(rect(S + G, H - B, w, H))
        if ch == "Ё":
            d = 13.0
            y0 = -d - 7.0
            x1 = S + G
            p.append(rect(x1, y0, x1 + d, y0 + d, tl=4))
            p.append(rect(w - d, y0, w, y0 + d, tl=4))
    elif ch == "П":
        p.append([(0, C), (C, 0), (w - S - G, 0), (w - S - G, B), (S, B), (S, H), (0, H)])
        p.append(rect(w - S, 0, w, H))
    elif ch == "Н":
        p.append(rect(0, 0, S, H, tl=C))
        p.append(rect(w - S, 0, w, H))
        p.append(rect(S + G, MID, w - S - G, MID + B))
    elif ch == "Л":
        lx = 10.0  # нога вверху стоит правее, внизу «заваливается» влево
        k = 70.0   # где начинается излом ноги
        p.append([(lx, C), (lx + C, 0), (w - S - G, 0), (w - S - G, B), (lx + S, B),
                  (lx + S, k), (S, H), (0, H), (lx, k)])
        p.append(rect(w - S, 0, w, H))
    elif ch == "К":
        p.append(rect(0, 0, S, H, tl=C))
        j = S + G
        # рука и нога одной «галочкой» <, отделённой от ножки зазором
        p.append([(w - 24, 0), (w, 0), (j + 17, 49), (w, H), (w - 24, H), (j, 61), (j, 37)])
    elif ch == "4":
        p.append(rect(0, 0, S, 62, tl=C))
        p.append(rect(S, 62 - B, w, 62))
        p.append(rect(w - S, 0, w, H))
    elif ch == "9":
        p.append(rect(0, 0, w, B, tl=C))
        p.append(rect(0, B, S, 60))
        p.append(rect(S, 60 - B, w - S, 60))
        p.append(rect(w - S, B, w, H))
        p.append(rect(0, H - B, w - S, H))
    return p, w


# --------------------------------------------------------------- геометрия
def clip_half(poly, y, keep_above):
    """Отрезает многоугольник полуплоскостью y<=Y (или y>=Y)."""
    def inside(pt):
        return pt[1] <= y if keep_above else pt[1] >= y

    out = []
    n = len(poly)
    for i in range(n):
        a = poly[i]
        b = poly[(i + 1) % n]
        ia, ib = inside(a), inside(b)
        if ia:
            out.append(a)
        if ia != ib:
            t = (y - a[1]) / (b[1] - a[1])
            out.append((a[0] + (b[0] - a[0]) * t, y))
    return out if len(out) >= 3 else None


def transform(poly, dx=0.0, dy=0.0, sc=1.0, rot=0.0, cx=0.0, cy=0.0):
    ca, sa = math.cos(rot), math.sin(rot)
    res = []
    for x, y in poly:
        x, y = x * sc, y * sc
        x, y = x - cx, y - cy
        x, y = x * ca - y * sa, x * sa + y * ca
        res.append((x + cx + dx, y + cy + dy))
    return res


def cw(poly):
    """Все контуры по часовой (в экранных координатах), чтобы nonzero их объединял."""
    a = 0.0
    for i in range(len(poly)):
        x0, y0 = poly[i]
        x1, y1 = poly[(i + 1) % len(poly)]
        a += x0 * y1 - x1 * y0
    return poly if a > 0 else list(reversed(poly))


def circle(cx, cy, r, n=20):
    return [(cx + r * math.cos(i * 2 * math.pi / n), cy + r * math.sin(i * 2 * math.pi / n)) for i in range(n)]


def rounded(x0, y0, x1, y1, r, n=6):
    pts = []
    for cx, cy, a0 in ((x1 - r, y0 + r, -90), (x1 - r, y1 - r, 0), (x0 + r, y1 - r, 90), (x0 + r, y0 + r, 180)):
        for i in range(n + 1):
            a = math.radians(a0 + 90.0 * i / n)
            pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts


class Mark:
    """Набор слоёв: (многоугольник, цвет, рвётся ли, есть ли цветной край)."""

    def __init__(self, shadow=True):
        self.items = []
        self.shadow = shadow

    def add(self, poly, color, tear=True, ghost=True, opacity=1.0):
        self.items.append((poly, color, tear, ghost, opacity))

    def word(self, text, x0, y0=0.0, sc=1.0, color=BONE, tear=True):
        x = x0
        for ch in text:
            polys, w = glyph(ch)
            for poly in polys:
                self.add(transform(poly, x, y0, 1.0) if sc == 1.0 else
                         [(x + px * sc, y0 + py * sc) for px, py in poly], color, tear)
            x += (w + TRACK) * sc
        return x - TRACK * sc

    def bounds(self):
        xs = [p[0] for it in self.items for p in it[0]]
        ys = [p[1] for it in self.items for p in it[0]]
        return min(xs), min(ys), max(xs) + TEAR_DX + GHOST, max(ys)

    def svg(self, pad=6.0, extra=""):
        x0, y0, x1, y1 = self.bounds()
        x0 -= pad; y0 -= pad; x1 += pad; y1 += pad
        top, bot, ghosts_r, ghosts_c, shadowed = [], [], [], [], []
        for poly, color, tear, ghost, op in self.items:
            if not tear:
                top.append((poly, color, op))
                if op >= 1.0 and color in (BONE, AMBER):
                    shadowed.append((poly, color, op))
                continue
            up = clip_half(poly, TEAR_Y - TEAR_GAP / 2, True)
            lo = clip_half(poly, TEAR_Y + TEAR_GAP / 2, False)
            if up:
                top.append((up, color, op))
                shadowed.append((up, color, op))
            if lo:
                lo = transform(lo, TEAR_DX)
                bot.append((lo, color, op))
                shadowed.append((lo, color, op))
                if ghost:
                    ghosts_r.append(transform(lo, -GHOST))
                    ghosts_c.append(transform(lo, GHOST))

        def path(poly):
            return "M" + " L".join("%.2f %.2f" % (px, py) for px, py in poly) + " Z"

        out = ['<svg xmlns="http://www.w3.org/2000/svg" viewBox="%.1f %.1f %.1f %.1f" width="%.0f" height="%.0f">'
               % (x0, y0, x1 - x0, y1 - y0, x1 - x0, y1 - y0)]
        out.append('<!-- TAPE 499 / ПЛЁНКА 499 — RINOX STUDIO. Сгенерировано ui_kit/tools/logo_gen.py -->')
        if self.shadow:
            # мягкая тёмная подложка: знак читается и на светлом фоне
            sh = [transform(pp, 3.0, 4.0) for pp, _c, _o in shadowed]
            out.append('<path fill="%s" fill-opacity="0.55" d="%s"/>' % (INK, " ".join(path(cw(pp)) for pp in sh)))
        for col, polys in ((RED, ghosts_r), (CYAN, ghosts_c)):
            if polys:
                out.append('<path fill="%s" d="%s"/>' % (col, " ".join(path(cw(p)) for p in polys)))
        # Соседние куски одного цвета пишем одним path: так стыки не дают
        # светлых «швов» сглаживания, а все контуры заранее одного обхода.
        for layer in (top, bot):
            run = []
            for poly, color, op in layer + [(None, None, None)]:
                if run and (color != run[0][1] or op != run[0][2]):
                    o = '' if run[0][2] >= 1.0 else ' fill-opacity="%.2f"' % run[0][2]
                    out.append('<path fill="%s"%s d="%s"/>' % (run[0][1], o, " ".join(path(cw(r[0])) for r in run)))
                    run = []
                if poly is not None:
                    run.append((poly, color, op))
        out.append(extra)
        out.append("</svg>")
        return "\n".join(out)


def plate(m, x, y, h, rot_deg=-3.0, tear=False):
    """Дверная табличка с номером 499: янтарная пластина, чёрные цифры, два шурупа."""
    dsc = (h - 30.0) / H            # масштаб цифр
    dw = W * dsc
    gap = TRACK * dsc
    digits_w = 3 * dw + 2 * gap
    side = 24.0                    # поле под шуруп
    pw = digits_w + 2 * side
    ph = h
    cx, cy = x + pw / 2, y + ph / 2
    rot = math.radians(rot_deg)

    def put(poly, color, ghost=True):
        # табличка — «настоящий предмет», её срыв не задевает
        m.add(transform(poly, 0, 0, 1.0, rot, cx, cy), color, tear, ghost)

    put(rounded(x, y, x + pw, y + ph, 10), AMBER)
    m.plate_poly = transform(rounded(x, y, x + pw, y + ph, 10), 0, 0, 1.0, rot, cx, cy)
    # тонкая внутренняя рамка (чеканка)
    inset = 5.0
    frame = rounded(x + inset, y + inset, x + pw - inset, y + ph - inset, 6)
    inner = rounded(x + inset + 2.2, y + inset + 2.2, x + pw - inset - 2.2, y + ph - inset - 2.2, 4)
    put(frame, AMBER_DEEP, False)
    put(inner, AMBER, False)
    dy = y + (ph - H * dsc) / 2
    dx = x + side
    for ch in "499":
        polys, _ = glyph(ch)
        for poly in polys:
            put([(dx + px * dsc, dy + py * dsc) for px, py in poly], INK, False)
        dx += dw + gap
    for sx in (x + side / 2 + 0.5, x + pw - side / 2 - 0.5):
        put(circle(sx, cy, 4.4), INK, False)
        put(rect(sx - 3.2, cy - 0.8, sx + 3.2, cy + 0.8), AMBER_DEEP, False)
    return pw


def seg_digit(m, ch, x, y, h, color):
    """Цифра счётчика «как на табло» (7 сегментов), для строки 0:04:99."""
    t = h * 0.16
    w = h * 0.52
    segs = {
        "a": rect(x + t * 0.6, y, x + w - t * 0.6, y + t),
        "b": rect(x + w - t, y + t * 0.6, x + w, y + h / 2 - t * 0.3),
        "c": rect(x + w - t, y + h / 2 + t * 0.3, x + w, y + h - t * 0.6),
        "d": rect(x + t * 0.6, y + h - t, x + w - t * 0.6, y + h),
        "e": rect(x, y + h / 2 + t * 0.3, x + t, y + h - t * 0.6),
        "f": rect(x, y + t * 0.6, x + t, y + h / 2 - t * 0.3),
        "g": rect(x + t * 0.6, y + h / 2 - t / 2, x + w - t * 0.6, y + h / 2 + t / 2),
    }
    on = {"0": "abcdef", "4": "bcfg", "9": "abcdfg", "1": "bc"}[ch]
    for s in on:
        m.add(segs[s], color, tear=False, ghost=False)
    return w


def counter_line(m, x, y, h, x_end):
    """Строка «● REC  0:04:99 ──▶» под словом."""
    m.add(circle(x + h / 2, y + h / 2, h * 0.42), RED, tear=False, ghost=False)
    cx = x + h * 1.5
    for ch in "0:04:99":
        if ch == ":":
            d = h * 0.15
            m.add(rect(cx, y + h * 0.25, cx + d, y + h * 0.25 + d), BONE_DIM, False, False)
            m.add(rect(cx, y + h * 0.62, cx + d, y + h * 0.62 + d), BONE_DIM, False, False)
            cx += d + h * 0.25
        else:
            cx += seg_digit(m, ch, cx, y, h, BONE_DIM) + h * 0.2
    # «лента»: сегментная шкала как у батареи камеры — 499 из 500,
    # последний сегмент янтарный (последняя дверь)
    lx = cx + h * 0.5
    end = x_end - h * 1.2
    n = max(6, int((end - lx) / 15.0))
    step = (end - lx) / n
    for i in range(n):
        sx = lx + i * step
        last = i == n - 1
        m.add(rect(sx, y + h * 0.25, sx + step - 4.0, y + h * 0.75),
              AMBER if last else BONE_DIM, False, False, 1.0 if last else 0.6)
    tx = x_end - h * 0.75
    m.add([(tx, y + h * 0.1), (tx + h * 0.75, y + h / 2), (tx, y + h * 0.9)], AMBER, False, False)


def build(word):
    m = Mark()
    x_end = m.word(word, 0.0)
    pl_x = x_end + 24.0
    pw = plate(m, pl_x, 0.0, H)
    right = pl_x + pw
    counter_line(m, 2.0, H + 20.0, 17.0, right)
    # обрывки строки трекинга за краями знака
    for x0, x1 in ((-34, -22), (-18, -8), (right + 12, right + 26), (right + 30, right + 36)):
        m.add(rect(x0, TEAR_Y - 1.0, x1, TEAR_Y + 1.0), BONE, tear=False, ghost=False, opacity=0.55)
    return m


def build_icon():
    """Иконка 256×256: тёмный квадрат, рамка видоискателя, табличка 499 с разрывом."""
    m = Mark()
    sz = 256.0
    m.add(rounded(0, 0, sz, sz, 40), INK, tear=False, ghost=False)
    # уголки видоискателя
    L, t, o = 30.0, 7.0, 18.0
    for (x, y, sx, sy) in ((o, o, 1, 1), (sz - o, o, -1, 1), (o, sz - o, 1, -1), (sz - o, sz - o, -1, -1)):
        m.add(rect(min(x, x + sx * L), min(y, y + sy * t), max(x, x + sx * L), max(y, y + sy * t)), BONE, False, False, 0.85)
        m.add(rect(min(x, x + sx * t), min(y, y + sy * L), max(x, x + sx * t), max(y, y + sy * L)), BONE, False, False, 0.85)
    # REC-точка
    m.add(circle(o + 24, o + 24, 9.0), RED, tear=False, ghost=False)
    return m


def write(name, text):
    os.makedirs(OUT, exist_ok=True)
    with open(os.path.join(OUT, name), "w", encoding="utf-8") as f:
        f.write(text)
    print("wrote", name)


def icon_svg():
    global TEAR_Y, TEAR_DX, TEAR_GAP, GHOST
    m = build_icon()
    m.shadow = False
    # табличка в центре, крупно; режется своей линией срыва
    pm = Mark()
    ph = 112.0
    pw = plate(pm, 0, 0, ph, rot_deg=-5.0, tear=True)
    sc = 212.0 / pw
    ox = (256.0 - pw * sc) / 2 - 4
    oy = 128.0 - ph * sc / 2 + 4
    old = (TEAR_Y, TEAR_DX, TEAR_GAP, GHOST)
    TEAR_Y = oy + ph * sc * 0.6
    TEAR_DX, TEAR_GAP, GHOST = 9.0, 3.4, 3.2
    for poly, color, tear, ghost, op in pm.items:
        m.add([(ox + x * sc, oy + y * sc) for x, y in poly], color, tear, ghost, op)
    # строка трекинга через всю иконку
    m.add(rect(10, TEAR_Y - 1.4, 20, TEAR_Y + 1.4), BONE, False, False, 0.6)
    m.add(rect(240, TEAR_Y - 1.4, 248, TEAR_Y + 1.4), BONE, False, False, 0.6)
    svg = m.svg(pad=0.0)
    TEAR_Y, TEAR_DX, TEAR_GAP, GHOST = old
    # у иконки ровно 256×256: переписываем viewBox
    rest = svg.split("\n", 1)[1]
    head = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" width="256" height="256">'
    return head + "\n" + rest


def meta(m, pad=6.0):
    """Доли картинки: где табличка и линия срыва (для свечения в GameTitle)."""
    x0, y0, x1, y1 = m.bounds()
    x0 -= pad; y0 -= pad; x1 += pad; y1 += pad
    w, h = x1 - x0, y1 - y0
    xs = [p[0] for p in m.plate_poly]
    ys = [p[1] for p in m.plate_poly]
    return "Rect2(%.3f, %.3f, %.3f, %.3f)  tear=%.3f  word_right=%.3f" % (
        (min(xs) - x0) / w, (min(ys) - y0) / h, (max(xs) - min(xs)) / w, (max(ys) - min(ys)) / h,
        (TEAR_Y - y0) / h, (min(xs) - 24.0 - x0) / w)


if __name__ == "__main__":
    for lang, word in (("en", "TAPE"), ("ru", "ПЛЁНКА")):
        m = build(word)
        write("logo_%s.svg" % lang, m.svg())
        print("  meta", lang, meta(m))
    write("icon.svg", icon_svg())
