"""ОТТО — ночной лавочник за прилавком. Высокий худой старик с длинным
лицом, в зелёном целлулоидном козырьке-«глазозащитнике», в круглых очках,
за которыми глаза кажутся слишком большими. Улыбка добрая, но зубов в ней
чуть больше, чем нужно. Горчичный вязаный кардиган, рубашка, узкий галстук,
цепочка часов. Длинные пальцы лежат на прилавке.
Части: aura, body, hand_l, hand_r, head, lids (веки, для моргания), eyes (свечение).
Линия прилавка на рисунке — y≈870 (ниже неё всё прячется за стойкой).

Запуск (из /root/art/tools_art, чтобы нашлись paint.py и kit.py):
  PYTHONPATH=/root/art/tools_art python m_keeper.py 1024 out/keeper
"""
import sys, math
import numpy as np, cv2
from paint import *
from kit import Sheet

N = int(sys.argv[1]) if len(sys.argv) > 1 else 1024
K = Sheet(N, sys.argv[2] if len(sys.argv) > 2 else "out/keeper")
S, W, H = K.S, K.W, K.H
INK = (0.03, 0.02, 0.01)
AMBER = (1.0, 0.72, 0.36)
# Тёплый ключевой свет сверху-слева (лампа над прилавком), холодный контровой справа,
# тёплый отражённый снизу (от прилавка).
LIGHTS = [((-0.35, -0.55, 0.75), (1.0, 0.86, 0.66), 0.9),
          ((0.95, -0.15, 0.25), (0.55, 0.62, 0.78), 0.42),
          ((-0.2, 0.9, 0.35), (1.0, 0.6, 0.3), 0.22)]
SKIN = (0.84, 0.73, 0.64)
SKIN_VAR = (0.07, 0.06, 0.05)
KNIT = (0.50, 0.37, 0.13)
COUNTER_Y = 870

# ---------------------------------------------------------------- аура: тёплая пыль
K.save("aura", K.smoke([(500, 80), (800, 260), (900, 620), (820, 900), (180, 900), (100, 620), (200, 260)],
                       (0.06, 0.04, 0.02), (0.55, 0.42, 0.25), seed=301, density=0.5, light_amt=0.16,
                       sparks=((1.0, 0.85, 0.55), 45)))

# ---------------------------------------------------------------- тело: кардиган, рубашка, галстук
body = K.L()
bm = K.mask([(470, 545), (530, 545), (600, 568), (676, 604), (716, 668), (734, 790), (742, 1000),
             (258, 1000), (266, 790), (284, 668), (324, 604), (400, 568)], seed=302, wob=2)
rel = Relief(W, H)
rel.dome(bm, 46 * S, 120 * S)
# вязка: вертикальные рубчики
for k in range(-16, 17):
    x = 500 + k * 15
    rel.groove(K.P([(x, 600), (x + k * 1.2, 1000)]), 8 * S, 1.2 * S, seed=310 + k, wob=0.4)
# складки у подмышек и на животе
for side in (-1, 1):
    rel.groove(K.P([(500 + side * 190, 700), (500 + side * 150, 800), (500 + side * 170, 950)]), 24 * S, 14 * S, seed=330 + side)
    rel.ridge(K.P([(500 + side * 60, 560), (500 + side * 110, 700), (500 + side * 105, 1000)]), 30 * S, 10 * S, seed=332 + side)
rel.noise(2 * S, 90, 3, seed=303, mask=bm)
alb = mottled(H, W, KNIT, (0.06, 0.05, 0.02), seed=304)
render_relief(body, bm, rel, alb, LIGHTS, ink=0.25, seed=305, ambient=0.12, hatch_amt=0.12, hatch_spacing=int(6 * S))
# V-вырез: рубашка
vm = K.mask([(455, 548), (545, 548), (560, 600), (530, 760), (500, 800), (470, 760), (440, 600)], seed=306, wob=1)
rs = Relief(W, H)
rs.dome(vm, 18 * S, 40 * S)
rs.groove(K.P([(500, 560), (500, 800)]), 5 * S, 4 * S, seed=307)
render_relief(body, vm, rs, mottled(H, W, (0.80, 0.76, 0.64), (0.04, 0.04, 0.03), seed=308), LIGHTS,
              ink=0.8, seed=309, ambient=0.12, hatch_amt=0.2)
# воротник рубашки
for side in (-1, 1):
    col = K.mask([(500, 552), (500 + side * 48, 540), (500 + side * 62, 590), (500 + side * 12, 600)], seed=311 + side, wob=1)
    rc = Relief(W, H)
    rc.dome(col, 10 * S, 14 * S)
    render_relief(body, col, rc, mottled(H, W, (0.86, 0.82, 0.70), (0.03, 0.03, 0.02), seed=312), LIGHTS, ink=1.0, seed=313, ambient=0.14, hatch_amt=0)
# узкий галстук
tie = K.mask([(492, 585), (508, 585), (514, 610), (512, 790), (500, 810), (488, 790), (486, 610)], seed=314, wob=0.6)
rt = Relief(W, H)
rt.dome(tie, 8 * S, 10 * S)
render_relief(body, tie, rt, mottled(H, W, (0.28, 0.07, 0.06), (0.04, 0.02, 0.02), seed=315), LIGHTS, ink=0.9, seed=316, ambient=0.1, hatch_amt=0)
body.put(K.mask([(490, 580), (510, 580), (512, 598), (488, 598)], seed=317, wob=0.5), (0.2, 0.05, 0.04))
# планка кардигана и пуговицы
for side in (-1, 1):
    band = K.stroke([(500 + side * 48, 560), (500 + side * 64, 640), (500 + side * 34, 780), (500 + side * 26, 1000)], 22, seed=318 + side, taper=(0, 0), wob=1)
    body.tint(band, (0.62, 0.48, 0.2), 0.35, "screen")
    body.tint(K.stroke([(500 + side * 60, 560), (500 + side * 76, 640), (500 + side * 46, 780), (500 + side * 38, 1000)], 3, seed=320 + side, taper=(0, 0)), INK, 0.6)
for k in range(4):
    y = 800 + k * 60
    body.put(K.dot(470, y, 11), (0.16, 0.10, 0.06))
    body.put(K.dot(467, y - 3, 4), (0.55, 0.45, 0.32), 0.8)
# нагрудный карман с карандашами
pk = K.mask([(590, 700), (660, 696), (664, 770), (594, 774)], seed=321, wob=1)
body.tint(pk, (0.3, 0.22, 0.08), 0.35, "multiply")
body.tint(K.stroke([(590, 700), (660, 696)], 4, seed=322, taper=(0, 0)), INK, 0.7)
for k, c in enumerate([(0.75, 0.6, 0.15), (0.2, 0.35, 0.6)]):
    x = 612 + k * 22
    body.put(K.stroke([(x, 700), (x + 2, 650)], 9, seed=323 + k, taper=(0, 0.25)), c)
    body.put(K.stroke([(x + 2, 652), (x + 2, 640)], 5, seed=325 + k, taper=(0, 0.9)), (0.85, 0.75, 0.6))
# цепочка часов
chain = K.stroke([(520, 830), (560, 858), (610, 862), (640, 845)], 3.5, seed=327, taper=(0, 0), wob=1)
body.put(chain, (0.85, 0.66, 0.28))
body.put(K.dot(640, 845, 7), (0.95, 0.8, 0.4))
K.save("body", body, pivot=(500, 940))


# ---------------------------------------------------------------- руки в рукавах
def hand(lay, wr, sx, seed):
    """Кисть лежит на прилавке тыльной стороной вверх, пальцы тянутся к середине."""
    rng = np.random.default_rng(seed)
    dx = -sx                      # куда смотрят пальцы
    kx = wr[0] + dx * 78          # костяшки
    palm = K.mask([(wr[0], wr[1] - 30), (kx, wr[1] - 32), (kx + dx * 8, wr[1] + 2), (kx, wr[1] + 24),
                   (wr[0], wr[1] + 22), (wr[0] - dx * 10, wr[1] - 4)], seed=seed, wob=1.5)
    m = palm.copy()
    rel = Relief(W, H)
    rel.dome(palm, 16 * S, 26 * S)
    fingers = []
    for k in range(4):
        y0 = wr[1] - 20 + k * 12
        ln = [74, 86, 82, 66][k]
        ang = math.radians(8 + k * 6)
        p0 = (kx, y0)
        p1 = (kx + dx * ln * 0.45, y0 + 6 + k * 2)
        p2 = (kx + dx * ln * 0.8, y0 + 14 + k * 3)
        p3 = (kx + dx * ln, y0 + 24 + k * 3)
        f = K.stroke([p0, p1, p2, p3], 19 - k * 0.8, seed=seed + 10 + k, taper=(0, 0.3), wob=0.6)
        m = np.maximum(m, f)
        rel.dome(f, 8 * S, 6 * S)
        for q in (p0, p1, p2):
            rel.blob(q[0] * S, q[1] * S, 9 * S, 8 * S, 5 * S)
        fingers.append((p3, f))
        # сухожилия на тыльной стороне
        rel.ridge(K.P([(wr[0] + dx * 10, wr[1] - 8 + k * 6), (kx - dx * 4, y0)]), 6 * S, 1.2 * S, seed=seed + 20 + k)
    # большой палец — сверху, прижат
    th = K.stroke([(wr[0] + dx * 20, wr[1] - 26), (wr[0] + dx * 52, wr[1] - 40), (wr[0] + dx * 82, wr[1] - 40)], 18, seed=seed + 30, taper=(0, 0.4))
    m = np.maximum(m, th)
    rel.dome(th, 8 * S, 6 * S)
    rel.noise(1.2 * S, 60, 3, seed=seed + 31, mask=m)
    alb = mottled(H, W, SKIN, SKIN_VAR, seed=seed + 32)
    hl = K.L()
    rel.smooth(1.2 * S)
    render_relief(hl, m, rel, alb, LIGHTS, ink=0.45, ink_r=2.0 * S, seed=seed + 33, ambient=0.14, hatch_amt=0.1,
                  hatch_spacing=int(5 * S), spec=0.25)
    for p3, f in fingers:   # ногти
        nx = p3[0] - dx * 8
        hl.put(K.ell(nx, p3[1] - 2, 7, 5) * f, (0.86, 0.76, 0.66), 0.8)
    # тень под ладонью на «стойке» не рисуем — её даст сама стойка в игре
    lay.over(hl)


def arm(flip, seed):
    sx = -1 if flip else 1
    sh = (500 + sx * 178, 640)
    el = (500 + sx * 246, 790)
    wr = (500 + sx * 168, 846)
    lay = K.L()
    cuff = (wr[0] + sx * 10, wr[1] - 4)
    sm = K.stroke([sh, (sh[0] + sx * 58, 712), el, cuff], 76, seed=seed + 5, taper=(0, 0.06), wob=2)
    sm = np.maximum(sm, K.dot(sh[0], sh[1] + 10, 44))
    rr = Relief(W, H)
    rr.dome(sm, 30 * S, 40 * S)
    for k in range(5):
        t = 0.2 + k * 0.15
        px = sh[0] + (el[0] - sh[0]) * t * 1.6 if t < 0.6 else el[0] + (cuff[0] - el[0]) * (t - 0.6) * 2.4
        py = sh[1] + (el[1] - sh[1]) * t * 1.6 if t < 0.6 else el[1] + (cuff[1] - el[1]) * (t - 0.6) * 2.4
        rr.groove(K.P([(px - 30, py - 8), (px, py + 4), (px + 30, py - 6)]), 10 * S, 7 * S, seed=seed + 10 + k)
    rr.noise(2 * S, 90, 3, seed=seed + 6, mask=sm)
    render_relief(lay, sm, rr, mottled(H, W, KNIT, (0.06, 0.05, 0.02), seed=seed + 7), LIGHTS, ink=1.1, seed=seed + 8,
                  ambient=0.07, hatch_amt=0.35, hatch_spacing=int(6 * S))
    hand(lay, wr, sx, seed + 40)
    # манжета — светлый рубчик поверх запястья
    cm = K.stroke([(cuff[0] + sx * 4, cuff[1] - 40), (cuff[0] - sx * 2, cuff[1] + 34)], 24, seed=seed + 9, taper=(0.1, 0.1))
    rc = Relief(W, H)
    rc.dome(cm, 10 * S, 12 * S)
    for k in range(6):
        rc.groove(K.P([(cuff[0] - 14, cuff[1] - 34 + k * 12), (cuff[0] + 14, cuff[1] - 32 + k * 12)]), 3 * S, 2 * S, seed=seed + 50 + k)
    render_relief(lay, cm, rc, mottled(H, W, (0.58, 0.44, 0.17), (0.04, 0.03, 0.02), seed=seed + 11), LIGHTS, ink=0.9,
                  seed=seed + 12, ambient=0.09, hatch_amt=0.2)
    return lay


K.save("hand_l", arm(True, 340), pivot=(322, 640))
K.save("hand_r", arm(False, 360), pivot=(678, 640))

# ---------------------------------------------------------------- голова
head = K.L()
hp = [(500, 150), (560, 158), (608, 194), (626, 258), (624, 330), (612, 396), (586, 450), (546, 490), (500, 504),
      (454, 490), (414, 450), (388, 396), (376, 330), (374, 258), (392, 194), (440, 158)]
hm = K.mask(hp, seed=380)
ears = np.maximum(K.ell(372, 330, 24, 50, ang=-8), K.ell(628, 330, 24, 50, ang=8))
neck = K.mask([(472, 470), (528, 470), (534, 556), (466, 556)], seed=381, wob=1)
fm = np.clip(np.maximum(np.maximum(hm, ears), neck), 0, 1)
rel = Relief(W, H)
rel.dome(hm, 60 * S, 110 * S)
rel.dome(ears, 14 * S, 16 * S)
rel.dome(neck, 26 * S, 30 * S)
rel.ridge(K.P([(500, 495), (503, 520), (500, 548)]), 16 * S, 8 * S, seed=382)    # кадык
for side in (-1, 1):
    rel.pit(K.ell(500 + side * 128, 330, 10, 26), 10 * S, 6 * S)   # ушная раковина
    rel.groove(K.P([(500 + side * 18, 480), (500 + side * 26, 520), (500 + side * 22, 560)]), 10 * S, 6 * S, seed=383 + side)
    # впалые щёки и скулы
    rel.groove(K.P([(500 + side * 92, 380), (500 + side * 100, 430), (500 + side * 78, 470)]), 40 * S, 18 * S, seed=385 + side)
    rel.blob((500 + side * 96) * S, 368 * S, 32 * S, 18 * S, 12 * S)
    # носогубные складки
    rel.groove(K.P([(500 + side * 30, 400), (500 + side * 58, 430), (500 + side * 76, 452)]), 12 * S, 10 * S, seed=387 + side)
    # гусиные лапки
    for k in range(3):
        rel.groove(K.P([(500 + side * 96, 310 + k * 14), (500 + side * 118, 300 + k * 22)]), 5 * S, 4 * S, seed=389 + k + side * 7)
# лоб (под козырьком) — морщины
for k in range(2):
    rel.groove(K.P([(440, 214 + k * 12), (500, 210 + k * 12), (560, 214 + k * 12)]), 5 * S, 1.5 * S, seed=395 + k)
# глазницы
eyes_c = [(447, 318), (553, 318)]
for i, (cx, cy) in enumerate(eyes_c):
    rel.pit(K.ell(cx, cy, 40, 30), 14 * S, 12 * S)
    rel.groove(K.P([(cx - 34, cy + 30), (cx, cy + 40), (cx + 34, cy + 30)]), 12 * S, 8 * S, seed=400 + i)   # мешки
    rel.ridge(K.P([(cx - 44, cy - 38), (cx, cy - 48), (cx + 44, cy - 38)]), 18 * S, 8 * S, seed=402 + i)   # надбровье
# длинный крючковатый нос
rel.ridge(K.P([(500, 312), (503, 350), (508, 386), (510, 404)]), 26 * S, 22 * S, seed=405)
rel.blob(510 * S, 404 * S, 18 * S, 13 * S, 14 * S)
for side in (-1, 1):
    rel.blob((500 + side * 17) * S, 410 * S, 11 * S, 8 * S, 8 * S)
    rel.pit(K.ell(500 + side * 12, 416, 5, 2.5), 3 * S, 2 * S)
# губы и подбородок
rel.ridge(K.P([(446, 440), (500, 452), (554, 440)]), 12 * S, 6 * S, seed=406)
rel.blob(500 * S, 488 * S, 30 * S, 16 * S, 10 * S)
rel.noise(1.6 * S, 70, 3, seed=407, mask=fm)
alb = mottled(H, W, SKIN, SKIN_VAR, seed=408)
# румянец на носу и щеках, старческие пятна
blush = K.glowm(np.maximum(K.dot(510, 400, 22), np.maximum(K.dot(408, 392, 34), K.dot(592, 392, 34))), 12)
alb = alb * (1 - blush[..., None] * 0.35) + np.array([0.8, 0.42, 0.38])[None, None] * blush[..., None] * 0.35
rng = np.random.default_rng(409)
for k in range(14):
    x, y = rng.uniform(395, 605), rng.uniform(230, 470)
    sp = K.dot(x, y, rng.uniform(3, 7))
    alb = alb * (1 - sp[..., None] * 0.3) + np.array([0.45, 0.32, 0.22])[None, None] * sp[..., None] * 0.3
render_relief(head, fm, rel, alb, LIGHTS, ink=1.05, ink_r=2.5 * S, seed=410, ambient=0.08, hatch_spacing=int(6 * S),
              hatch_amt=0.35, spec=0.3, wet=0.08)
# воротник рубашки поверх шеи
for side in (-1, 1):
    col = K.mask([(500 + side * 2, 556), (500 + side * 36, 532), (500 + side * 60, 548), (500 + side * 30, 604)], seed=311 + side, wob=0.6, blur=0.8)
    rc = Relief(W, H)
    rc.dome(col, 5 * S, 10 * S)
    render_relief(head, col, rc, mottled(H, W, (0.86, 0.82, 0.70), (0.03, 0.03, 0.02), seed=312), LIGHTS, ink=0.6, seed=313, ambient=0.2, hatch_amt=0)
    head.put(K.stroke([(500 + side * 2, 556), (500 + side * 30, 604)], 2.5, seed=314 + side, taper=(0, 0)), INK, 0.5)
# тень на шее под подбородком
head.tint(neck * np.clip((540 - K.yy * 1000) / 60, 0, 1), (0.35, 0.25, 0.2), 0.6, "multiply")

# глаза за очками: слишком большие (линза увеличивает), бледная радужка, точка-зрачок
for i, (cx, cy) in enumerate(eyes_c):
    e = K.ell(cx, cy, 29, 21, blur=1.2)
    head.put(e, (0.88, 0.85, 0.76))
    head.tint(e * (1 - volume(e, 12 * S)), (0.55, 0.4, 0.35), 0.75, "multiply")
    ix = cx + (4 if i == 0 else -4)
    iris = K.dot(ix, cy + 1, 15)
    head.put(iris * e, (0.42, 0.55, 0.55))
    head.put(K.dot(ix, cy + 1, 6) * e, (0.02, 0.02, 0.02))
    head.put(K.dot(ix - 5, cy - 5, 3), (1, 1, 1), 0.9)
    head.tint(K.stroke([(cx - 30, cy - 6), (cx, cy - 20), (cx + 30, cy - 6)], 4, seed=411 + i, taper=(0.2, 0.2)), INK, 0.7)
# рот: широкая улыбка, приоткрыта, мелких зубов многовато
mouth = K.mask([(436, 434), (470, 444), (500, 448), (530, 444), (564, 434), (556, 446), (530, 460), (500, 466),
                (470, 460), (444, 446)], seed=412, wob=0.8, blur=1.0)
head.put(mouth, (0.12, 0.03, 0.03))
head.tint(mouth * np.clip((K.yy * 1000 - 450) / 14, 0, 1), (0.25, 0.06, 0.06), 0.8)
K.teeth(head, [(440, 438), (500, 450), (560, 438)], 22, (8, 13), (0.86, 0.82, 0.62), seed=413, gap=0.02, width=3.2)
K.teeth(head, [(452, 450), (500, 462), (548, 450)], 14, (5, 8), (0.78, 0.74, 0.56), seed=414, up=True, gap=0.1, width=2.8)
for side in (-1, 1):
    head.tint(K.stroke([(500 + side * 64, 436), (500 + side * 74, 428)], 4, seed=415 + side, taper=(0.1, 0.6)), INK, 0.8)
head.tint(K.stroke([(436, 434), (500, 446), (564, 434)], 3, seed=417, taper=(0.15, 0.15)), INK, 0.7)
# седые клочья волос у висков и кустистые брови
K.strands(head, lambda r: (382 + r.uniform(-8, 6), 232 + r.uniform(0, 60)), 26, (40, 90), (-0.85, 0.35),
          lambda r: (0.86 + r.uniform(-.06, .04),) * 3, seed=418, width=(2, 5), curl=12, opacity=(.6, .95))
K.strands(head, lambda r: (618 + r.uniform(-6, 8), 232 + r.uniform(0, 60)), 26, (40, 90), (0.85, 0.35),
          lambda r: (0.86 + r.uniform(-.06, .04),) * 3, seed=419, width=(2, 5), curl=12, opacity=(.6, .95))
for i, (cx, cy) in enumerate(eyes_c):
    sgn = -1 if i == 0 else 1
    K.strands(head, lambda r, cx=cx, cy=cy: (cx + r.uniform(-34, 34), cy - 52 + r.uniform(-4, 4)), 22, (18, 34),
              (sgn * 0.8, -0.3), lambda r: (0.9, 0.88, 0.84), seed=420 + i, width=(2, 4), curl=6, opacity=(.7, 1))
# очки: латунная оправа, перемычка, дужки
for i, (cx, cy) in enumerate(eyes_c):
    ring = np.clip(K.ell(cx, cy, 45, 41, blur=0.8) - K.ell(cx, cy, 39, 35, blur=0.8), 0, 1)
    rr = Relief(W, H)
    rr.dome(ring, 6 * S, 3 * S)
    render_relief(head, ring, rr, mottled(H, W, (0.72, 0.55, 0.24), (0.05, 0.04, 0.02), seed=425 + i), LIGHTS, ink=0.4,
                  seed=427 + i, ambient=0.2, hatch_amt=0, spec=0.9, shininess=40)
    lens = K.ell(cx, cy, 39, 35, blur=1)
    head.tint(lens, (1.0, 0.88, 0.62), 0.12, "screen")
    head.put(K.stroke([(cx - 24, cy - 18), (cx - 8, cy - 28)], 5, seed=429 + i, taper=(0.3, 0.3)) * lens, (1, 0.97, 0.9), 0.55)
    tx = cx + (-44 if i == 0 else 44)
    head.put(K.stroke([(tx, cy - 6), (tx + (-1 if i == 0 else 1) * 74, cy - 2)], 4, seed=431 + i, taper=(0, 0)), (0.6, 0.46, 0.2))
head.put(K.stroke([(486, 312), (500, 306), (514, 312)], 5, seed=433, taper=(0, 0)), (0.7, 0.53, 0.22))

# козырёк-«глазозащитник»: зелёный целлулоид на ремешке вокруг головы
band = K.stroke([(376, 262), (392, 214), (440, 196), (500, 190), (560, 196), (608, 214), (624, 262)], 14, seed=434, taper=(0, 0), wob=0.5)
head.put(band * fm, (0.08, 0.20, 0.12))
brim = K.mask([(368, 232), (410, 204), (500, 192), (590, 204), (632, 232), (624, 262), (580, 276), (500, 282),
               (420, 276), (376, 262)], seed=435, wob=0.8)
# зелёная тень от козырька на лбу и верхе очков
shadow = cv2.GaussianBlur(K.mask([(372, 236), (628, 236), (612, 296), (500, 306), (388, 296)], seed=436, wob=1), (0, 0), 12 * S)
head.tint(shadow * fm, (0.5, 0.7, 0.55), 0.5, "multiply")
head.put(brim, (0.14, 0.52, 0.30), 0.38)
head.tint(brim, (0.2, 0.6, 0.35), 0.25, "multiply")
head.put(K.stroke([(376, 262), (420, 276), (500, 282), (580, 276), (624, 262)], 3.5, seed=437, taper=(0.05, 0.05)), (0.45, 0.9, 0.6), 0.75)
head.put(K.stroke([(420, 212), (480, 204)], 4, seed=438, taper=(0.3, 0.3)), (0.8, 1.0, 0.9), 0.4)
K.save("head", head, pivot=(500, 520))

# ---------------------------------------------------------------- веки (для моргания)
lids = K.L()
for i, (cx, cy) in enumerate(eyes_c):
    lm = K.ell(cx, cy - 1, 32, 24, blur=1.0)
    rl = Relief(W, H)
    rl.dome(lm, 10 * S, 14 * S)
    render_relief(lids, lm, rl, mottled(H, W, (0.70, 0.56, 0.47), SKIN_VAR, seed=440 + i), LIGHTS, ink=0.5, seed=442 + i,
                  ambient=0.12, hatch_amt=0, spec=0.2)
    lids.put(K.stroke([(cx - 31, cy + 14), (cx, cy + 22), (cx + 31, cy + 14)], 4, seed=444 + i, taper=(0.2, 0.2)), INK, 0.85)
    # тень от линзы, чтобы веко было «за стеклом»
    lids.tint(lm, (1.0, 0.88, 0.62), 0.18, "screen")
K.save("lids", lids, pivot=(500, 296))

# ---------------------------------------------------------------- свечение линз (аддитивно)
eyes = K.L()
for cx, cy in eyes_c:
    eyes.put(K.glowm(np.clip(K.ell(cx, cy, 52, 48) - K.ell(cx, cy, 30, 22), 0, 1), 10), AMBER, 0.2)
    eyes.put(K.stroke([(cx - 24, cy - 18), (cx - 8, cy - 28)], 4, seed=450, taper=(0.3, 0.3)), (1, 0.9, 0.7), 0.35)
K.save("eyes", eyes, add=True)

K.order = ["aura", "body", "hand_l", "hand_r", "head", "lids", "eyes"]
K.finish({"kind": "keeper", "counter_y": COUNTER_Y})
print("keeper ok")
