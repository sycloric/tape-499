"""Синтез звуков вступительной катсцены LIMINAL (numpy). WAV → ffmpeg → OGG. Всё с нуля, CC0.
Запуск: python tools/audio/intro_sfx.py assets/intro/audio"""
import numpy as np, wave, subprocess, os, sys
SR = 44100
OUT = sys.argv[1]
KDIR = sys.argv[2] if len(sys.argv) > 2 else "."
rng = np.random.default_rng(499)
os.makedirs(OUT, exist_ok=True)

def t(d): return np.arange(int(SR*d))/SR
def env(n, a=0.002, d=0.1):
    x = np.arange(n)/SR
    return np.minimum(1, x/max(a,1e-6)) * np.exp(-x/d)
def noise(d): return rng.standard_normal(int(SR*d))
def lp(x, fc):
    # однополюсный ФНЧ, 2 прохода
    a = np.exp(-2*np.pi*fc/SR)
    for _ in range(2):
        y = np.zeros_like(x); acc = 0.0
        for i in range(len(x)):
            acc = (1-a)*x[i] + a*acc; y[i] = acc
        x = y
    return x
def lpf(x, fc):
    # быстрый ФНЧ через FFT
    X = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1/SR)
    X *= 1/np.sqrt(1+(f/fc)**4)
    return np.fft.irfft(X, len(x))
def hpf(x, fc):
    X = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1/SR)
    X *= 1/np.sqrt(1+(fc/np.maximum(f,1))**4)
    return np.fft.irfft(X, len(x))
def bpf(x, fc, q=4):
    X = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1/SR)
    X *= np.exp(-((f-fc)/(fc/q))**2)
    return np.fft.irfft(X, len(x))
def pad(x, d):
    n = int(SR*d)
    return np.concatenate([x, np.zeros(max(0, n-len(x)))])[:max(n, len(x))] if n > len(x) else x
def mix(*parts):
    n = max(len(p[1])+int(p[0]*SR) for p in parts)
    y = np.zeros(n)
    for off, s in parts:
        o = int(off*SR); y[o:o+len(s)] += s
    return y
def reverb(x, size=0.6, wet=0.25, damp=3000):
    ir = noise(size) * np.exp(-t(size)/ (size/5))
    ir = lpf(ir, damp); ir /= np.abs(ir).sum()**0.5 * 6
    y = np.convolve(x, ir)[:len(x)+int(size*SR)]
    return mix((0, x*(1-wet*0.3)), (0, y*wet*8))
def norm(x, peak=0.89):
    m = np.abs(x).max()
    return x/m*peak if m > 0 else x
def kenney(name):
    p = os.path.join(KDIR, name)
    raw = subprocess.run(["ffmpeg","-v","quiet","-i",p,"-f","f32le","-ac","1","-ar",str(SR),"-"], capture_output=True).stdout
    return np.frombuffer(raw, dtype=np.float32).astype(float)
def pitch(x, r):
    idx = np.arange(0, len(x)-1, r)
    return np.interp(idx, np.arange(len(x)), x)
def save(name, x, peak=0.89, rev=None):
    if rev: x = reverb(x, *rev)
    x = norm(x, peak)
    # мягкий фейд в конце
    f = min(len(x), int(0.01*SR)); x[-f:] *= np.linspace(1,0,f)
    w = os.path.join(OUT, name+".wav")
    with wave.open(w, "w") as wf:
        wf.setnchannels(1); wf.setsampwidth(2); wf.setframerate(SR)
        wf.writeframes((np.clip(x,-1,1)*32767).astype(np.int16).tobytes())
    subprocess.run(["ffmpeg","-v","quiet","-y","-i",w,"-c:a","libvorbis","-q:a","5",os.path.join(OUT,name+".ogg")], check=True)
    os.remove(w); print("ok", name, round(len(x)/SR,2))


def sine(f, d, ph=0): return np.sin(2*np.pi*f*t(d)+ph)
def fade(x, a=0.05, b=0.05):
    x = x.copy(); na = int(a*SR); nb = int(b*SR)
    if na: x[:na] *= np.linspace(0, 1, na)
    if nb: x[-nb:] *= np.linspace(1, 0, nb)
    return x
def loopify(x, xf=1.5):
    """Петля без щелчка: конец плавно перетекает в начало."""
    n = int(xf*SR)
    head = x[:n].copy(); tail = x[-n:].copy()
    w = np.linspace(0, 1, n)
    out = x[n:].copy()
    out[-n:] = tail*(1-w) + head*w
    return out
def crackle(d, rate=60, fc=2500, q=1.5, dec=0.004):
    """Хруст: случайные короткие щелчки, отфильтрованные полосой."""
    n = int(SR*d); y = np.zeros(n)
    k = rng.poisson(rate*d)
    for _ in range(k):
        i = rng.integers(0, max(1, n-400)); L = rng.integers(60, 400)
        y[i:i+L] += rng.standard_normal(L)*np.exp(-np.arange(L)/SR/dec)*rng.uniform(0.2, 1)
    return bpf(y, fc, q)
def thump(f=55, d=0.6, drop=0.5):
    tt = t(d); fr = f*(1+drop*np.exp(-tt*18))
    return np.sin(2*np.pi*np.cumsum(fr)/SR)*np.exp(-tt*6)

# ---------------------------------------------------------- лес
def forest_bed(d=32.0):
    tt = t(d)
    wind = lpf(noise(d), 380)*(0.55+0.45*np.sin(2*np.pi*tt/9.0+1)*np.sin(2*np.pi*tt/4.3))
    wind += bpf(noise(d), 900, 1.2)*0.18*(0.5+0.5*np.sin(2*np.pi*tt/6.1))
    leaves = np.zeros_like(tt)
    for _ in range(14):
        s = rng.uniform(0, d-3); L = rng.uniform(1.0, 2.6)
        seg = bpf(noise(L), rng.uniform(2500, 4500), 1.5)*np.sin(np.pi*t(L)/L)**2
        i = int(s*SR); leaves[i:i+len(seg)] += seg*0.35
    crick = np.zeros_like(tt)
    for c in range(3):
        f = rng.uniform(4300, 5200); per = rng.uniform(0.55, 0.9); off = rng.uniform(0, per)
        gate = ((tt+off) % per < 0.12).astype(float)*(np.sin(2*np.pi*tt*38) > 0)
        crick += np.sin(2*np.pi*f*tt)*lpf(gate, 300)*0.05*(0.6+0.4*np.sin(2*np.pi*tt/(7+c)))
    birds = np.zeros_like(tt)
    for _ in range(7):
        s = rng.uniform(0.5, d-2); n = rng.integers(2, 5)
        for k in range(n):
            L = rng.uniform(0.08, 0.2); f0 = rng.uniform(2200, 3400); f1 = f0*rng.uniform(0.7, 1.4)
            fr = np.linspace(f0, f1, int(L*SR)); seg = np.sin(2*np.pi*np.cumsum(fr)/SR)*np.sin(np.pi*t(L)/L)
            i = int((s+k*rng.uniform(0.15, 0.3))*SR); birds[i:i+len(seg)] += seg*0.06
    owl = np.zeros_like(tt)
    for s in (6.0, 21.5):
        for k, L in ((0, 0.35), (0.55, 0.6)):
            seg = sine(380, L)*np.sin(np.pi*t(L)/L)**1.5 + sine(760, L)*0.15*np.sin(np.pi*t(L)/L)
            i = int((s+k)*SR); owl[i:i+len(seg)] += lpf(seg, 900)*0.09
    x = wind*0.9 + leaves + crick + birds + reverb(owl, 1.4, 0.5)[:len(tt)]
    return loopify(x)

def step_leaves(i):
    d = 0.42
    body = bpf(noise(d), rng.uniform(900, 1400), 0.8)*env(int(SR*d), 0.01, 0.08)
    cr = crackle(d, rate=rng.uniform(120, 220), fc=rng.uniform(2400, 3600), q=1.2)*np.exp(-t(d)/0.12)
    low = thump(rng.uniform(70, 90), d, 0.2)*0.4
    return mix((0, body*0.6), (0.01, cr*1.4), (0, low))

def twig_snap():
    d = 0.5
    snap = hpf(noise(0.02), 1500)*env(int(SR*0.02), 0.0002, 0.004)
    sp = crackle(0.25, 200, 3000, 1.0)*np.exp(-t(0.25)/0.05)
    return reverb(mix((0, snap*2), (0.006, sp)), 1.2, 0.35)

# ---------------------------------------------------------- провал
def rumble(d=3.4):
    tt = t(d)
    x = lpf(noise(d), 70)*4 + lpf(noise(d), 160)*np.linspace(0.3, 1.5, len(tt))
    x *= np.linspace(0.2, 1, len(tt))**1.5 * (1+0.3*np.sin(2*np.pi*tt*1.7))
    return fade(x, 0.4, 0.3)

def ground_crack(d=2.6):
    parts = []
    for k in range(9):
        s = k*0.26 + rng.uniform(-0.05, 0.05)
        L = rng.uniform(0.25, 0.5)
        c = crackle(L, rng.uniform(250, 500), rng.uniform(1200, 2600), 1.0)*np.exp(-t(L)/0.15)
        parts.append((s, c*(0.6+k*0.06)))
        if k % 3 == 2:
            parts.append((s, thump(rng.uniform(45, 70), 0.5, 0.4)*0.8))
    return mix(*parts, (0, rumble(d)*0.5))

def collapse():
    d = 2.2
    boom = thump(42, 1.2, 0.8)*1.6 + lpf(noise(1.2), 300)*np.exp(-t(1.2)/0.25)
    debris = crackle(d, 700, 1800, 0.8)*np.exp(-t(d)/0.7)*1.4
    snap = hpf(noise(0.04), 800)*env(int(SR*0.04), 0.0003, 0.01)*2
    return reverb(mix((0, snap), (0.01, boom), (0.05, debris)), 1.6, 0.4, 2000)

def fall_wind(d=2.6):
    tt = t(d)
    n = noise(d)
    # Сдвигаем полосу вверх по ходу падения.
    out = np.zeros_like(tt); seg = int(0.1*SR)
    for i in range(0, len(tt), seg):
        k = i/len(tt)
        chunk = n[i:i+seg]
        out[i:i+len(chunk)] = bpf(np.pad(chunk, (0, seg-len(chunk))), 300+1500*k, 0.8)[:len(chunk)]
    out *= np.linspace(0.2, 1.0, len(tt))**1.2
    roar = lpf(noise(d), 120)*np.linspace(0.3, 1.2, len(tt))*3
    return fade(out*2.5 + roar, 0.3, 0.04)

def impact():
    d = 1.4
    body = mix((0, thump(60, 0.9, 1.0)*2.2), (0, lpf(noise(0.5), 500)*np.exp(-t(0.5)/0.06)*1.5))
    plastic = bpf(noise(0.08), 2200, 2)*env(int(SR*0.08), 0.0002, 0.012)*2.5
    glass = mix((0, sine(5400, 0.3)*np.exp(-t(0.3)/0.03)*0.4), (0, sine(7900, 0.25)*np.exp(-t(0.25)/0.02)*0.25))
    dust = crackle(1.0, 300, 2500, 1.2)*np.exp(-t(1.0)/0.3)*0.6
    return reverb(mix((0, body), (0.002, plastic), (0.004, glass), (0.03, dust)), 1.1, 0.35, 2500)

def cam_clatter():
    parts = []
    for k, (s, a) in enumerate(((0, 1.0), (0.21, 0.55), (0.34, 0.3), (0.42, 0.18))):
        c = bpf(noise(0.05), rng.uniform(1600, 2600), 2.5)*env(int(SR*0.05), 0.0002, 0.01)
        c = mix((0, c), (0, sine(rng.uniform(700, 900), 0.08)*np.exp(-t(0.08)/0.015)*0.5))
        parts.append((s, c*a))
    slide = bpf(noise(0.3), 1200, 1)*np.linspace(0.3, 0, int(0.3*SR))*0.3
    return reverb(mix(*parts, (0.45, slide)), 0.8, 0.3)

def static_burst(d=1.6):
    tt = t(d)
    x = hpf(noise(d), 800)*0.8 + bpf(noise(d), 3500, 0.7)*0.6
    x += (np.sin(2*np.pi*60*tt) > 0.6)*0.25 + np.sin(2*np.pi*120*tt)*0.08
    gate = np.repeat(rng.uniform(0.3, 1.0, int(d*40)+1), int(SR/40))[:len(tt)]
    return fade(x*gate, 0.005, 0.3)

# ---------------------------------------------------------- камера в руках
def pickup():
    d = 0.9
    rust = bpf(noise(d), 1500, 0.8)*np.sin(np.pi*t(d)/d)**2*0.5
    grip = mix((0.1, bpf(noise(0.05), 2000, 3)*env(int(SR*0.05), 0.0005, 0.012)),
               (0.35, bpf(noise(0.06), 1700, 3)*env(int(SR*0.06), 0.0005, 0.015)*0.8))
    creak = np.sin(2*np.pi*np.cumsum(np.linspace(420, 380, int(0.25*SR)))/SR)*np.sin(np.pi*t(0.25)/0.25)*0.12
    return mix((0, rust), (0, grip), (0.45, creak))

def wipe(d=0.55):
    tt = t(d)
    rub = bpf(noise(d), 2200, 1.2)*np.sin(np.pi*tt/d)**1.5
    f = 1800 + 600*np.sin(np.pi*tt/d)
    sq = np.sin(2*np.pi*np.cumsum(f)/SR)*(np.sin(np.pi*tt/d)**4)*0.12*(rng.uniform() > 0.3)
    return rub*0.8 + sq

def rec_beep():
    b = sine(2400, 0.07)*env(int(SR*0.07), 0.002, 0.05)
    return mix((0, b), (0.12, sine(3000, 0.09)*env(int(SR*0.09), 0.002, 0.06)))

def tape_whirr(d=1.3):
    tt = t(d)
    f = 90 + 40*np.minimum(1, tt/0.4)
    m = np.sin(2*np.pi*np.cumsum(f)/SR) + 0.4*np.sin(2*np.pi*np.cumsum(f*3)/SR)
    hiss = hpf(noise(d), 3000)*0.15
    return fade(lpf(m, 900)*0.3 + hiss, 0.05, 0.3)

if __name__ == "__main__":
    save("in_forest_bed", forest_bed(), 0.6)
    for i in range(1, 7):
        save(f"in_step_leaves_{i}", step_leaves(i), 0.7)
    save("in_twig_snap", twig_snap(), 0.8)
    save("in_rumble", rumble(), 0.85)
    save("in_ground_crack", ground_crack(), 0.85)
    save("in_collapse", collapse(), 0.95)
    save("in_fall_wind", fall_wind(), 0.85)
    save("in_impact", impact(), 0.98)
    save("in_cam_clatter", cam_clatter(), 0.7)
    save("in_static", static_burst(), 0.5)
    save("in_pickup", pickup(), 0.7)
    for i in range(1, 4):
        save(f"in_wipe_{i}", wipe(), 0.55)
    save("in_rec_beep", rec_beep(), 0.5)
    save("in_tape_whirr", tape_whirr(), 0.5)
