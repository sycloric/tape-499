"""Свои фоновые звуки зон (синтез, без чужих записей). Все петли бесшовные."""
import sys, numpy as np, wave, subprocess, os
SR = 44100
OUT = sys.argv[1]
rng = np.random.default_rng(42)

def lp(x, cutoff):
    # однополюсный фильтр низких частот
    a = np.exp(-2 * np.pi * cutoff / SR)
    y = np.empty_like(x); acc = 0.0
    b = 1 - a
    # векторно через lfilter-подобный цикл по блокам
    for i in range(len(x)):
        acc = b * x[i] + a * acc
        y[i] = acc
    return y

def lp_fast(x, cutoff, passes=2):
    # быстрая версия: скользящее среднее (несколько проходов ~ гаусс)
    n = max(1, int(SR / cutoff / 2))
    k = np.ones(n) / n
    y = x
    for _ in range(passes):
        y = np.convolve(y, k, mode="same")
    return y

def brown(n):
    w = rng.normal(0, 1, n)
    b = np.cumsum(w); b -= lp_fast(b, 5, 1)
    return b / (np.abs(b).max() + 1e-9)

def env_at(n, t, attack, decay):
    e = np.zeros(n)
    i = int(t * SR)
    a = int(attack * SR); d = int(decay * SR)
    if i >= n: return e
    seg = np.concatenate([np.linspace(0, 1, max(a, 1)), np.exp(-np.linspace(0, 6, max(d, 1)))])
    j = min(n, i + len(seg)); e[i:j] = seg[:j - i]
    return e

def loopify(x, xf=2.0):
    k = int(xf * SR)
    head, tail = x[:k], x[-k:]
    t = np.linspace(0, np.pi / 2, k)
    mixed = tail * np.cos(t) + head * np.sin(t)
    return np.concatenate([mixed, x[k:-k]])

def save(name, left, right=None):
    if right is None: right = left
    st = np.stack([left, right], 1)
    st = st / (np.abs(st).max() + 1e-9) * 0.7
    tmp = f"/tmp/{name}.wav"
    with wave.open(tmp, "wb") as w:
        w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((st * 32767).astype(np.int16).tobytes())
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", tmp, "-c:a", "libvorbis", "-q:a", "5", os.path.join(OUT, name + ".ogg")], check=True)
    print(name, len(left) / SR)

D = 40.0
N = int(D * SR)
t = np.arange(N) / SR

# 1. Офисы: вентиляция (мягкий шум) + слабый гул 50 Гц.
vent = lp_fast(rng.normal(0, 1, N), 600) + 0.6 * lp_fast(rng.normal(0, 1, N), 180)
vent *= 0.8 + 0.2 * np.sin(2 * np.pi * t / D * 3)
hum = 0.25 * np.sin(2 * np.pi * 50 * t) + 0.1 * np.sin(2 * np.pi * 100 * t)
save("zone_offices", loopify(vent + hum * 0.6), loopify(vent[::-1] + hum * 0.6))

# 2. Склад: низкий ветер в большом помещении + редкие металлические скрипы.
wind = brown(N) * (0.7 + 0.3 * np.sin(2 * np.pi * t / D * 2 + 1))
wind = lp_fast(wind, 300)
creak = np.zeros(N)
for tt in [6.0, 17.5, 29.0, 35.5]:
    f0 = rng.uniform(180, 320)
    seg_n = int(rng.uniform(0.8, 1.6) * SR)
    st = int(tt * SR)
    tt2 = np.arange(seg_n) / SR
    f = f0 * (1 + 0.15 * np.sin(2 * np.pi * 3 * tt2)) * (1 - 0.2 * tt2)
    ph = 2 * np.pi * np.cumsum(f) / SR
    s = (np.sin(ph) + 0.5 * np.sin(2.01 * ph) + 0.3 * np.sign(np.sin(3 * ph))) * np.hanning(seg_n)
    s *= 0.5 + 0.5 * (rng.random(seg_n) > 0.7)
    creak[st:st + seg_n] += s[: max(0, min(seg_n, N - st))] * 0.25
creak = lp_fast(creak, 2500)
save("zone_storage", loopify(wind + creak), loopify(np.roll(wind, SR * 3) + creak * 0.7))

# 3. Отель: старое радио где-то за стеной (глухие аккорды сквозь шипение) + тиканье батареи.
radio = np.zeros(N)
chords = [[220, 261.6, 329.6], [196, 246.9, 293.7], [174.6, 220, 261.6], [164.8, 207.7, 246.9]]
for i, ch in enumerate(chords * 3):
    st = int(i * D / 12 * SR); ln = int(D / 12 * SR)
    tt2 = np.arange(ln) / SR
    s = sum(np.sin(2 * np.pi * f * tt2 * (1 + 0.004 * np.sin(2 * np.pi * 0.7 * tt2))) for f in ch)
    s *= np.minimum(1, tt2 * 4) * np.exp(-tt2 * 0.25)
    radio[st:st + ln] += s[: N - st]
radio = lp_fast(radio, 700) * 0.35 + lp_fast(rng.normal(0, 1, N), 2500) * 0.08
radio *= 0.6 + 0.4 * (np.sin(2 * np.pi * t * 0.11) > -0.3)
tick = np.zeros(N)
for tt in np.arange(0.5, D, rng.uniform(2.5, 4.0)):
    tick += env_at(N, tt + rng.uniform(-0.3, 0.3), 0.001, 0.03) * np.sin(2 * np.pi * 1800 * t)
save("zone_hotel", loopify(radio + tick * 0.1), loopify(radio * 0.8 + tick * 0.12))

# 4. Больница: капли воды и далёкий писк монитора, ровный шум вытяжки.
air = lp_fast(rng.normal(0, 1, N), 900) * 0.35
drips = np.zeros(N)
for tt in np.sort(rng.uniform(0.5, D - 1, 26)):
    f0 = rng.uniform(900, 1600)
    e = env_at(N, tt, 0.001, 0.12)
    drips += e * np.sin(2 * np.pi * (f0 + 600 * np.exp(-(t - tt).clip(0) * 30)) * t)
beep = np.zeros(N)
for tt in np.arange(1.0, D, 1.1):
    beep += env_at(N, tt, 0.005, 0.15) * np.sin(2 * np.pi * 980 * t)
beep = lp_fast(beep, 1500) * 0.12
save("zone_ward", loopify(air + drips * 0.35 + beep), loopify(air[::-1] + drips[::-1] * 0.3 + beep))

# 5. Глубина: инфранизкий рокот, медленное «дыхание» и редкие удары вдали.
rumble = lp_fast(brown(N), 80) * 1.5
breath = lp_fast(rng.normal(0, 1, N), 400) * (0.5 + 0.5 * np.sin(2 * np.pi * t / 5.0)) ** 3 * 0.5
booms = np.zeros(N)
for tt in [8.0, 21.0, 33.0]:
    booms += env_at(N, tt, 0.02, 2.5) * np.sin(2 * np.pi * 42 * t) * 1.2
save("zone_deep", loopify(rumble + breath + booms), loopify(np.roll(rumble, SR) + breath * 0.8 + booms))
