"""Логотип REWIND 499: стрелки перемотки, надпись и счётчик кассеты."""
import sys
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageChops
import numpy as np
OUT = sys.argv[1]
F = "/root/game/assets/fonts/"
W, H = 1400, 520
S = 2  # рисуем в 2 раза крупнее, потом уменьшаем
def font(name, size, wght=None):
    f = ImageFont.truetype(F + name, size * S)
    if wght:
        try: f.set_variation_by_axes([wght])
        except Exception: pass
    return f
big = font("Oswald-Variable.ttf", 300, 700)
pix = font("PressStart2P-Regular.ttf", 70)
small = font("PressStart2P-Regular.ttf", 20)

def layer():
    return Image.new("L", (W * S, H * S), 0)

# Слово REWIND
word = layer(); d = ImageDraw.Draw(word)
text = "REWIND"
bx = d.textbbox((0, 0), text, font=big)
tw = bx[2] - bx[0]
x0 = (W * S - tw) // 2 + 70 * S
y0 = 20 * S - bx[1]
d.text((x0, y0), text, font=big, fill=255)
# Стрелки перемотки слева от слова
arrows = layer(); d2 = ImageDraw.Draw(arrows)
cy = (bx[3] - bx[1]) // 2 + 20 * S
ax = x0 - 40 * S
for k in range(2):
    tip = ax - 230 * S + k * 110 * S
    d2.polygon([(tip, cy), (tip + 120 * S, cy - 105 * S), (tip + 120 * S, cy + 105 * S)], fill=255)
# Строки развёртки: прорези через буквы
cuts = layer(); dc = ImageDraw.Draw(cuts)
rng = np.random.default_rng(7)
for y in range(0, H * S, 14 * S):
    dc.rectangle([0, y, W * S, y + 3 * S], fill=255)
for _ in range(5):
    y = int(rng.uniform(40, 330)) * S
    dc.rectangle([0, y, W * S, y + int(rng.uniform(4, 10)) * S], fill=255)
word_c = ImageChops.subtract(word, cuts)
arrows_c = ImageChops.subtract(arrows, cuts)
# Сдвиг одной полосы букв (сбой трекинга)
wa = np.asarray(word_c).copy()
for _ in range(3):
    y = int(rng.uniform(60, 300)) * S; h = int(rng.uniform(10, 28)) * S; sh = int(rng.uniform(-26, 26)) * S
    wa[y:y + h] = np.roll(wa[y:y + h], sh, axis=1)
word_c = Image.fromarray(wa)

# Счётчик 499
cnt = layer(); dn = ImageDraw.Draw(cnt)
num = "499"
nb = dn.textbbox((0, 0), num, font=pix)
nw, nh = nb[2] - nb[0], nb[3] - nb[1]
boxw, boxh = nw + 70 * S, nh + 56 * S
bx0 = x0 + tw - boxw + 10 * S
by0 = 340 * S
box = layer(); db = ImageDraw.Draw(box)
db.rectangle([bx0, by0, bx0 + boxw, by0 + boxh], fill=255)
dn.text((bx0 + 35 * S - nb[0], by0 + 28 * S - nb[1]), num, font=pix, fill=255)
tag = layer(); dt = ImageDraw.Draw(tag)
dt.text((x0 + 6 * S, by0 + 22 * S), "DOORS  TO  GO", font=small, fill=255)
dt.text((x0 + 6 * S, by0 + 62 * S), "TAPE  01  SP", font=small, fill=255)

def rgba(mask, col, a=1.0):
    m = np.asarray(mask.resize((W, H), Image.LANCZOS)).astype(np.float32) / 255.0 * a
    out = np.zeros((H, W, 4), np.float32)
    out[..., :3] = col; out[..., 3] = m
    return out
def over(dst, src):
    a = src[..., 3:4]
    dst[..., :3] = src[..., :3] * a + dst[..., :3] * (1 - a)
    dst[..., 3:4] = a + dst[..., 3:4] * (1 - a)
img = np.zeros((H, W, 4), np.float32)
cream = np.array([0.96, 0.91, 0.76]); red = np.array([0.92, 0.12, 0.08]); cyan = np.array([0.15, 0.75, 1.0])
def shifted(mask, dx):
    return ImageChops.offset(mask, dx * S, 0)
# Свечение
glow = word_c.filter(ImageFilter.GaussianBlur(18 * S))
over(img, rgba(glow, cream, 0.25))
over(img, rgba(shifted(word_c, -7), red, 0.75))
over(img, rgba(shifted(word_c, 7), cyan, 0.6))
over(img, rgba(word_c, cream))
over(img, rgba(arrows.filter(ImageFilter.GaussianBlur(14 * S)), red, 0.35))
over(img, rgba(shifted(arrows_c, 5), cyan, 0.4))
over(img, rgba(arrows_c, red))
over(img, rgba(box, np.array([0.06, 0.05, 0.05]), 0.92))
over(img, rgba(ImageChops.subtract(box, box.filter(ImageFilter.MinFilter(5 * S + 1))), red))
over(img, rgba(cnt.filter(ImageFilter.GaussianBlur(6 * S)), red, 0.6))
over(img, rgba(cnt, np.array([1.0, 0.3, 0.2])))
over(img, rgba(tag, cream, 0.7))
# Зерно
noise = rng.normal(0, 0.05, (H, W, 1)).astype(np.float32)
img[..., :3] = np.clip(img[..., :3] + noise * (img[..., 3:4] > 0.05), 0, 1)
im = Image.fromarray((img * 255).astype(np.uint8), "RGBA")
im = im.crop(im.getchannel("A").point(lambda v: 255 if v > 6 else 0).getbbox())
pad = 24
c = Image.new("RGBA", (im.width + pad * 2, im.height + pad * 2), (0, 0, 0, 0)); c.paste(im, (pad, pad))
c.save(OUT); print(OUT, c.size)
