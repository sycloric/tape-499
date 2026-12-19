"""Голос лавочника Отто — без слов: довольное «м-хм», смешок «хе-хе»,
отказ «ц-ц… м-м». Всё синтезировано с нуля (импульсы голосовой щели +
форманты), без чужих записей. Пишет .ogg в assets/audio/v2/items/.
Запуск: /root/venv/bpy/bin/python tools/audio/keeper_voice.py assets/audio/v2/items
"""
import os
import subprocess
import sys
import numpy as np
from scipy import signal

SR = 44100
OUT = sys.argv[1] if len(sys.argv) > 1 else "/tmp/keeper_voice"
os.makedirs(OUT, exist_ok=True)


def bp(x, f, q):
    lo, hi = f / (1 + 0.5 / q), f * (1 + 0.5 / q)
    return signal.sosfilt(signal.butter(2, [lo, hi], "bandpass", fs=SR, output="sos"), x)


def lp(x, f):
    return signal.sosfilt(signal.butter(2, f, "lowpass", fs=SR, output="sos"), x)


def hp(x, f):
    return signal.sosfilt(signal.butter(2, f, "highpass", fs=SR, output="sos"), x)


def glottal(f0, rng, jitter=0.012, shimmer=0.08):
    """Источник: пила с дрожью высоты и громкости (старческий голос)."""
    n = len(f0)
    wob = signal.sosfilt(signal.butter(1, 6, "lowpass", fs=SR, output="sos"), rng.normal(0, 1, n))
    wob /= max(np.abs(wob).max(), 1e-9)
    f = f0 * (1 + jitter * wob + 0.01 * np.sin(np.arange(n) / SR * 2 * np.pi * 5.5))
    ph = np.cumsum(f / SR)
    saw = 2 * (ph % 1) - 1
    amp = 1 + shimmer * wob
    src = lp(saw * amp, 2600)
    breath = hp(rng.normal(0, 1, n), 900) * 0.06
    return src + breath


def formants(x, fs_q_g):
    y = np.zeros_like(x)
    for f, q, g in fs_q_g:
        y += bp(x, f, q) * g
    return y


def envelope(n, segs):
    """segs: [(начало, конец, атака, спад)] в секундах — слоги."""
    e = np.zeros(n)
    t = np.arange(n) / SR
    for a, b, att, rel in segs:
        e = np.maximum(e, np.clip((t - a) / att, 0, 1) * np.clip((b - t) / rel, 0, 1))
    return e ** 1.4


def contour(n, pts):
    t = np.arange(n) / SR
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    return np.interp(t, xs, ys)


def room(x, mix=0.16):
    rng = np.random.default_rng(3)
    d = 0.5
    ir = rng.uniform(-1, 1, int(SR * d)) * np.exp(-np.linspace(0, 8, int(SR * d)))
    ir = lp(ir, 3500)
    wet = signal.fftconvolve(x, ir)[:len(x) + int(SR * 0.3)]
    wet /= max(np.abs(wet).max(), 1e-9)
    dry = np.concatenate([x, np.zeros(len(wet) - len(x))])
    return dry * (1 - mix) + wet * mix * np.abs(dry).max()


def save(name, x, peak=0.8):
    x = room(x)
    x = x / max(np.abs(x).max(), 1e-9) * peak
    fade = int(SR * 0.02)
    x[-fade:] *= np.linspace(1, 0, fade)
    wav = f"/tmp/{name}.wav"
    from scipy.io import wavfile
    wavfile.write(wav, SR, (x * 32767).astype(np.int16))
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", "5",
                    f"{OUT}/{name}.ogg"], check=True)
    os.remove(wav)
    print("saved", name)


NASAL_M = [(260, 3.0, 1.0), (1050, 4.0, 0.12), (2300, 5.0, 0.05)]
VOWEL_E = [(480, 4.0, 1.0), (1750, 6.0, 0.45), (2550, 7.0, 0.22)]
VOWEL_A = [(700, 4.0, 1.0), (1150, 5.0, 0.5), (2500, 7.0, 0.15)]


def hum(seed, base=104.0, dur=0.95):
    """Довольное «м-хм»: два слога, второй выше."""
    rng = np.random.default_rng(seed)
    n = int(SR * dur)
    f0 = contour(n, [(0, base), (0.2, base * 0.96), (0.34, base * 0.92), (0.42, base * 1.18), (0.62, base * 1.12), (dur, base * 0.9)])
    x = formants(glottal(f0, rng), NASAL_M)
    e = envelope(n, [(0.02, 0.3, 0.04, 0.08), (0.38, dur - 0.05, 0.03, 0.25)])
    return lp(x * e, 1800)


def chuckle(seed, base=128.0, k=3):
    """Тихий смешок «хе-хе-хе»: придыхание + гласная."""
    rng = np.random.default_rng(seed)
    dur = 0.2 + k * 0.17
    n = int(SR * dur)
    f0 = contour(n, [(0, base * 1.1), (dur, base * 0.85)])
    voiced = formants(glottal(f0, rng, jitter=0.02, shimmer=0.15), VOWEL_E)
    breath = formants(rng.normal(0, 1, n), VOWEL_E) * 0.9
    segs = [(0.03 + i * 0.17, 0.03 + i * 0.17 + 0.11, 0.012, 0.06) for i in range(k)]
    e = envelope(n, segs)
    # «х» в начале каждого слога — шум, затем голос
    t = np.arange(n) / SR
    hfrac = np.zeros(n)
    for a, b, _, _ in segs:
        hfrac = np.maximum(hfrac, np.clip(1 - (t - a) / 0.04, 0, 1) * (t >= a) * (t < b))
    x = (voiced * (1 - hfrac) * 0.8 + breath * (0.25 + hfrac)) * e
    return lp(x, 3200)


def tsk(seed):
    """Цоканье языком «ц-ц» и короткое «м-м» вниз: нет, так не пойдёт."""
    rng = np.random.default_rng(seed)
    dur = 1.05
    n = int(SR * dur)
    x = np.zeros(n)
    for a in (0.03, 0.2):
        i = int(a * SR)
        cl = rng.normal(0, 1, int(SR * 0.018)) * np.exp(-np.linspace(0, 6, int(SR * 0.018)))
        cl = bp(cl, 3200, 2.0) * 0.9 + bp(cl, 1500, 3.0) * 0.4
        x[i:i + len(cl)] += cl
    base = 112.0
    f0 = contour(n, [(0, base), (0.42, base * 1.08), (0.6, base * 0.86), (0.7, base * 1.0), (dur, base * 0.8)])
    m = formants(glottal(f0, rng), NASAL_M)
    e = envelope(n, [(0.4, 0.62, 0.03, 0.06), (0.68, dur - 0.04, 0.03, 0.2)])
    return x + lp(m * e, 1600) * 1.2


def ahh(seed, base=98.0):
    """Протяжное «а-а…» при встрече — как узнал старого знакомого."""
    rng = np.random.default_rng(seed)
    dur = 1.1
    n = int(SR * dur)
    f0 = contour(n, [(0, base * 1.15), (0.3, base * 1.2), (dur, base * 0.88)])
    x = formants(glottal(f0, rng, jitter=0.015), VOWEL_A)
    br = formants(rng.normal(0, 1, n), VOWEL_A) * 0.25
    e = envelope(n, [(0.05, dur - 0.05, 0.12, 0.5)])
    return lp((x + br) * e, 2600)


if __name__ == "__main__":
    save("keeper_hum_1", hum(1, 104))
    save("keeper_hum_2", hum(2, 96, 1.0))
    save("keeper_hum_3", hum(3, 110, 0.9))
    save("keeper_chuckle_1", chuckle(4, 128, 3))
    save("keeper_chuckle_2", chuckle(5, 120, 4))
    save("keeper_tsk_1", tsk(6))
    save("keeper_tsk_2", tsk(7))
    save("keeper_greet_1", ahh(8, 98))
    save("keeper_greet_2", ahh(9, 106))
