"""ПОДМЕНЫШ — стоит за ложными дверями. Высокая серая фигура заполняет весь
проём: голова склонена набок, вместо лица натянутая кожа с улыбкой от уха до
уха и слишком большим числом человеческих зубов, глаза — красные точки глубоко
в провалах. Длинные пальцы держатся за косяк сверху с двух сторон."""
import sys, math
import numpy as np, cv2
from paint import *
from kit import Sheet

N = int(sys.argv[1]) if len(sys.argv) > 1 else 1024
K = Sheet(N, sys.argv[2] if len(sys.argv) > 2 else "out/changeling")
S, W, H = K.S, K.W, K.H
INK = (0.02, 0.005, 0.005)
LIGHTS = [((0.0, -0.5, 0.85), (0.80, 0.82, 0.86), 0.55),
          ((0.96, 0.1, 0.2), (1.0, 0.3, 0.2), 0.4),
          ((-0.96, 0.1, 0.2), (0.85, 0.25, 0.18), 0.3)]

K.save("aura", K.smoke([(500, 40), (840, 220), (930, 640), (780, 1000), (220, 1000), (70, 640), (160, 220)],
                       (0.05, 0.0, 0.0), (0.55, 0.08, 0.05), seed=201, density=0.45, light_amt=0.3,
                       sparks=((1.0, 0.3, 0.15), 40)))

# ---- тело: узкие плечи, длинная шея, рёбра под кожей
bm = K.mask([(470, 470), (530, 470), (545, 560), (640, 600), (700, 640), (720, 760), (700, 1000),
             (300, 1000), (280, 760), (300, 640), (360, 600), (455, 560)], seed=202)
rel = Relief(W, H)
rel.dome(bm, 40 * S, 90 * S)
for k in range(6):
    y = 680 + k * 48
    for side in (-1, 1):
        rel.ridge(K.P([(500 + side * 30, y), (500 + side * 120, y + 14), (500 + side * 185, y + 40)]), 16 * S, 9 * S, seed=210 + k * 2 + (side > 0))
rel.groove(K.P([(500, 600), (500, 760), (500, 980)]), 18 * S, 12 * S, seed=230)
for side in (-1, 1):
    rel.ridge(K.P([(500 + side * 18, 480), (500 + side * 26, 560), (500 + side * 80, 615)]), 14 * S, 10 * S, seed=232 + side)
rel.noise(2 * S, 60, 3, seed=233, mask=bm)
alb = mottled(H, W, (0.30, 0.30, 0.31), (0.06, 0.05, 0.05), seed=234)
body = K.L()
render_relief(body, bm, rel, alb, LIGHTS, ink=1.2, ink_r=2.5 * S, seed=235, ambient=0.04, hatch_spacing=int(6 * S), spec=0.25, wet=0.1)
body.tint(body.a * np.clip(K.yy * 2.0 - 1.1, 0, 1), INK, 0.9, "multiply")
K.save("body", body, pivot=(500, 560))

# ---- голова: вытянутая, лысая, натянутая кожа
hp = [(500, 90), (575, 105), (625, 165), (642, 255), (636, 350), (612, 430), (565, 485), (500, 505), (435, 485),
      (388, 430), (364, 350), (358, 255), (375, 165), (425, 105)]
hm = K.mask(hp, seed=240)
rel = Relief(W, H)
rel.dome(hm, 60 * S, 120 * S)
eyes_c = [(448, 270), (552, 268)]
sock = np.zeros((H, W), np.float32)
for i, (cx, cy) in enumerate(eyes_c):
    m = K.ell(cx, cy, 40, 36, blur=4)
    rel.pit(m, 34 * S, 10 * S)
    rel.ridge(K.P([(cx - 50, cy - 40), (cx, cy - 50), (cx + 50, cy - 38)]), 24 * S, 12 * S, seed=241 + i)
    sock = np.maximum(sock, m)
# улыбка от уха до уха
smile_pts = [(370, 360), (410, 398), (460, 418), (500, 422), (540, 418), (590, 398), (630, 358)]
lip_lo = [(378, 368), (420, 430), (470, 458), (500, 462), (530, 458), (580, 430), (622, 366)]
mouth = K.mask(smile_pts + lip_lo[::-1], wob=2, seed=245, blur=1)
rel.pit(mouth, 22 * S, 6 * S)
for side in (-1, 1):
    rel.ridge(K.P([(500 + side * 120, 300), (500 + side * 150, 360), (500 + side * 135, 420)]), 30 * S, 12 * S, seed=246 + side)
rel.noise(2 * S, 60, 3, seed=248, mask=hm)
alb = mottled(H, W, (0.66, 0.65, 0.63), (0.07, 0.06, 0.06), seed=249)
vein = np.zeros((H, W), np.float32)
rng = np.random.default_rng(250)
for k in range(10):
    x0 = rng.uniform(400, 600); y0 = rng.uniform(120, 220)
    vein = np.maximum(vein, K.stroke([(x0, y0), (x0 + rng.uniform(-40, 40), y0 + 60), (x0 + rng.uniform(-60, 60), y0 + 120)], 2.2, seed=260 + k, taper=(0.2, 0.8)))
alb = alb * (1 - vein[..., None] * 0.35) + np.array([0.25, 0.08, 0.12])[None, None] * vein[..., None] * 0.35
head = K.L()
render_relief(head, hm, rel, alb, LIGHTS, ink=1.15, ink_r=2.5 * S, seed=251, ambient=0.05, hatch_spacing=int(6 * S), spec=0.35, wet=0.2)
head.put(sock, INK, 0.92)
head.put(mouth, (0.04, 0.0, 0.0))
# слишком много зубов: два ряда
K.teeth(head, smile_pts, 34, (24, 40), (0.86, 0.82, 0.70), seed=270, up=False, gap=0.05, width=5)
K.teeth(head, lip_lo, 30, (14, 24), (0.82, 0.78, 0.66), seed=271, up=True, gap=0.08, width=5)
head.tint(mouth * volume(mouth, 10 * S), (0.5, 0.05, 0.05), 0.35, "multiply")
K.save("head", head, pivot=(500, 500))

# ---- руки держатся за косяк сверху
LH = LIGHTS
hl = K.bony_hand((330, 620), (170, 420), (120, 150), (0.2, -1), [120, 160, 175, 160, 100], 60, (0.40, 0.38, 0.37), LH, seed=280, flip=1, thick=40)
hr = K.bony_hand((670, 620), (830, 420), (880, 150), (-0.2, -1), [120, 160, 175, 160, 100], 60, (0.40, 0.38, 0.37), LH, seed=290, flip=-1, thick=40)
K.save("hand_l", hl, pivot=(330, 620))
K.save("hand_r", hr, pivot=(670, 620))
K.order = ["aura", "hand_l", "hand_r", "body", "head"]
eyes = K.L()
for cx, cy in eyes_c:
    K.glow_eye(eyes, cx, cy + 6, 4, (1.0, 0.1, 0.05), core=(1.0, 0.85, 0.75), halo=0.55)
K.save("eyes", eyes, add=True)
K.finish({"kind": "changeling"})
print("changeling ok")
