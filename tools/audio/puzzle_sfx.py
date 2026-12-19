"""Синтез звуков головоломок LIMINAL (numpy). Результат: WAV, потом ffmpeg → OGG.
Все звуки сделаны с нуля, кроме тех, где подмешаны Kenney CC0 (указано в KENNEY)."""
import numpy as np, wave, subprocess, os, sys
SR = 44100
OUT = sys.argv[1]
KDIR = sys.argv[2]   # папка с Kenney ogg из проекта
rng = np.random.default_rng(7)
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
def click(d=0.006, fc=4000, ring=3000, rd=0.01):
    c = hpf(noise(d), fc)*env(int(SR*d),0.0002,d/3)
    r = sine(ring, rd*4)*env(int(SR*rd*4),0.0002,rd)
    return mix((0,c),(0,r*0.5))
def bell(f, d=1.6, partials=((1,1,1),(2.76,0.5,0.45),(5.40,0.3,0.25),(8.93,0.15,0.12),(13.3,0.06,0.08))):
    y = np.zeros(int(SR*d))
    for r, a, dd in partials:
        y += a*sine(f*r, d)*env(len(y), 0.001, d*dd*0.6)
    return y
def knock(f=180, d=0.12, n=0.4):
    b = sine(f, d)*env(int(SR*d),0.001,d/4) + lpf(noise(d),1200)*env(int(SR*d),0.0005,d/8)*n
    return b

# ---- интерфейс оверлея
w = lpf(noise(0.3), 2500)*np.sin(np.pi*np.linspace(0,1,int(SR*0.3)))**2
save("pz_open", mix((0,hpf(w,300)*0.6),(0.05,click(0.004,3000,1800,0.01)*0.6)), 0.5)
save("pz_close", hpf(w[::-1],300)*0.6, 0.4)
# Успех: арпеджио колоколов.
s = mix((0,bell(1046.5,1.8)),(0.09,bell(1318.5,1.7)),(0.18,bell(1568,1.6)),(0.27,bell(2093,1.4)*0.6))
save("pz_success", s, 0.8, (1.2, 0.35))
# Ошибка: глухой «бззз».
d=0.38; sq = np.sign(sine(110,d))*0.5 + np.sign(sine(113,d))*0.4
save("pz_error", lpf(sq,1800)*env(int(SR*d),0.005,0.25)*(0.7+0.3*sine(18,d)), 0.6)
# ---- кодовый замок
save("pz_key_beep", mix((0,sine(1480,0.09)*env(int(SR*0.09),0.002,0.05)+0.25*sine(2960,0.09)*env(int(SR*0.09),0.002,0.03)),(0,click(0.004,5000,4200,0.006)*0.5)), 0.55)
ok = mix((0,sine(1175,0.1)*env(int(SR*0.1),0.002,0.08)),(0.11,sine(1568,0.18)*env(int(SR*0.18),0.002,0.12)),(0.32,knock(120,0.2,0.8)),(0.33,click(0.01,2000,900,0.03)))
save("pz_keypad_ok", ok, 0.8, (0.6,0.2))
d=0.5; bz = np.sign(sine(220,d))*0.6+np.sign(sine(233,d))*0.4
save("pz_keypad_bad", lpf(bz,2500)*env(int(SR*d),0.003,0.35)*(sine(12,d)>-0.2), 0.55)
# ---- тумблер, ток, провода
sw = kenney("switch_002.ogg")
save("pz_switch", mix((0,sw*0.8),(0,click(0.003,6000,2500,0.008)*0.6)), 0.6)
d=1.8; tt=t(d)
hum = sum(np.sin(2*np.pi*(50*k)*tt + 3*np.sin(2*np.pi*0.5*tt))/k for k in (1,2,3,4,6)) * np.minimum(1,tt/0.9)*np.exp(-np.maximum(0,tt-1.0)/0.5)
buzz = hpf(noise(d),3000)*0.05*np.minimum(1,tt/1.2)*np.exp(-np.maximum(0,tt-1.0)/0.4)
pu = mix((0,knock(90,0.35,1.0)*1.2),(0.02,click(0.02,1500,600,0.04)),(0.15,hum*0.35+buzz))
save("pz_power_up", pu, 0.85, (0.8,0.25))
save("pz_plug", mix((0,click(0.006,2500,1400,0.015)),(0.005,knock(260,0.08,0.6)*0.7)), 0.6)
d=0.7; sp = np.zeros(int(SR*d))
for i in range(36):
    o = int(rng.uniform(0, d*0.85)*SR); L = int(rng.uniform(0.002,0.02)*SR)
    sp[o:o+L] += hpf(rng.standard_normal(L),2000)[:len(sp[o:o+L])]*rng.uniform(0.3,1)
zap = sine(1,d)*0
for k in range(3):
    o=rng.uniform(0,0.4); dd=0.12; f=np.linspace(3000,400,int(SR*dd))
    zap = mix((0,zap),(o,np.sin(2*np.pi*np.cumsum(f)/SR)*env(len(f),0.001,0.05)*0.4))
save("pz_spark", mix((0,sp),(0,zap[:len(sp)] if len(zap)>len(sp) else zap)), 0.9, (0.5,0.2))
# ---- вентили
d=0.42; tt=t(d); f = 950+250*np.sin(2*np.pi*3*tt)+rng.uniform(-30,30)
sq = np.sin(2*np.pi*np.cumsum(f)/SR + 2*np.sin(2*np.pi*f*1.5*tt))*np.sin(np.pi*tt/d)**0.7
metal = kenney("impactMetal_000.ogg")
save("pz_valve", mix((0,sq*0.35),(0,lpf(noise(d),900)*0.25*np.sin(np.pi*tt/d)),(0,pitch(metal,1.5)[:int(SR*0.3)]*0.25)), 0.7, (0.6,0.25))
save("pz_valve_stuck", mix((0,pitch(metal,0.7)*0.9),(0,knock(110,0.2,0.6))), 0.7, (0.6,0.2))
d=2.4; tt=t(d)
hiss = hpf(noise(d),1800)*np.minimum(1,tt/0.08)*np.exp(-tt/0.9)
rum = lpf(noise(d),200)*np.exp(-tt/0.6)*1.5
save("pz_steam_release", mix((0,hiss+rum),(0,knock(70,0.4,1)*0.8)), 0.85, (1.0,0.3))
# ---- сейф
save("pz_dial_tick", click(0.003,5000,3400,0.004), 0.35)
save("pz_dial_heavy", mix((0,click(0.008,1800,900,0.03)),(0.002,knock(320,0.07,1.0)*0.8)), 0.75)
save("pz_dial_set", mix((0,click(0.004,4000,2500,0.008)),(0.06,click(0.006,2000,1200,0.02)),(0.06,knock(200,0.12,0.5)*0.5)), 0.6)
latch = kenney("metalLatch.ogg"); creak = kenney("creak1.ogg")
so = mix((0,knock(90,0.25,1)),(0.12,knock(110,0.25,1)),(0.24,knock(100,0.25,1)),(0.3,latch*0.8),(0.45,pitch(creak,0.75)*0.8),(0.5,lpf(noise(1.2),400)*env(int(SR*1.2),0.3,0.4)*0.4))
save("pz_safe_open", so, 0.9, (0.9,0.3))
save("pz_safe_bad", mix(*[(i*0.07, knock(140+rng.uniform(-20,20),0.12,0.9)*(1-i*0.15)) for i in range(5)]), 0.75, (0.5,0.2))
# ---- звонки портье
for i, f in enumerate((1320, 1560, 1760, 2090)):
    save("pz_bell_%d" % i, mix((0,click(0.004,3000,f*2,0.004)*0.3),(0.003,bell(f,1.5,((1,1,1),(2.41,0.4,0.5),(3.86,0.22,0.3),(5.6,0.12,0.2))))), 0.7, (0.7,0.2))
save("pz_bells_bad", mix((0,bell(1320,1.2)),(0,bell(1395,1.2)),(0,knock(400,0.1,0.5))), 0.7, (0.7,0.2))
save("pz_bells_ok", mix(*[(i*0.12, bell(f,1.6)*0.8) for i,f in enumerate((1320,1560,1760,2090,2640))]), 0.8, (1.0,0.3))
# ---- кардиомонитор
save("pz_ecg_beep", sine(1000,0.11)*env(int(SR*0.11),0.003,0.2)*np.minimum(1,(0.11-t(0.11))/0.01), 0.55)
save("pz_ecg_flat", sine(1000,0.8)*np.minimum(1,t(0.8)/0.01)*np.minimum(1,(0.8-t(0.8))/0.03)*0.7, 0.5)
save("pz_pulse_ok", mix((0,sine(1000,0.09)),(0.15,sine(1000,0.09)),(0.3,sine(1300,0.25)*env(int(SR*0.25),0.003,0.2)),(0.45,bell(1568,1.4)*0.7)), 0.7, (0.8,0.25))
# ---- лекарства
d=0.12; tt=t(d)
save("pz_syringe", mix((0,np.sin(2*np.pi*np.cumsum(2400+600*tt/d)/SR)*np.sin(np.pi*tt/d)*0.3),(0,hpf(noise(d),4000)*0.2*np.sin(np.pi*tt/d))), 0.45)
gl = mix(*[(rng.uniform(0,0.25), bell(rng.uniform(2800,4200),0.5,((1,1,1),(2.1,0.4,0.5)))*0.4) for _ in range(5)])
save("pz_cabinet_open", mix((0,click(0.01,2000,1500,0.02)),(0.05,gl),(0.05,pitch(kenney("creak2.ogg"),1.25)*0.5)), 0.75, (0.6,0.25))
# ---- камень
d=0.55; tt=t(d); gr = lpf(noise(d),500)*(0.6+0.4*np.abs(np.sin(2*np.pi*23*tt)))*np.sin(np.pi*tt/d)**0.5
save("pz_stone", mix((0,gr*1.4),(0,lpf(noise(d),120)*np.sin(np.pi*tt/d)*1.5)), 0.85, (0.9,0.35,1500))
d=3.0; tt=t(d)
swell = hpf(noise(d),2500)*np.minimum(1,tt/1.4)**3*np.exp(-np.maximum(0,tt-1.4)/0.2)*0.4
chord = sum(np.sin(2*np.pi*f*tt) for f in (55,82.4,110,130.8))*np.exp(-np.maximum(0,tt-1.4)/0.8)*np.minimum(1,np.maximum(0,tt-1.35)/0.05)*0.3
save("pz_runes_ok", mix((0,swell),(0,chord),(1.4,knock(60,0.6,1.5))), 0.9, (1.6,0.4,1800))
# ---- трубы и вода
save("pz_pipe_turn", mix((0,pitch(metal,1.9)[:int(SR*0.25)]*0.7),(0,click(0.005,3000,1700,0.02))), 0.6, (0.4,0.2))
d=2.6; tt=t(d); water = bpf(noise(d),900,1.5)*0.6*np.minimum(1,tt/0.2)*np.exp(-np.maximum(0,tt-1.8)/0.4)
bub = np.zeros(int(SR*d))
for i in range(40):
    o=rng.uniform(0,2.2); dd=rng.uniform(0.02,0.06); f0=rng.uniform(300,900)
    ch = np.sin(2*np.pi*np.cumsum(np.linspace(f0,f0*2.2,int(SR*dd)))/SR)*env(int(SR*dd),0.002,dd/3)
    bub = mix((0,bub),(o,ch*0.5))[:len(bub)]
save("pz_water", mix((0,water),(0,bub),(0,knock(150,0.15,0.6))), 0.8, (0.8,0.3))
# ---- сундуки
save("pz_combo_open", mix((0,click(0.004,4000,2600,0.01)),(0.05,click(0.004,4000,2900,0.01)),(0.12,latch*0.9)), 0.75, (0.4,0.15))
save("pz_chest_rattle", mix(*[(i*0.055, knock(rng.uniform(160,240),0.09,1.0)*(1-i*0.12)) for i in range(6)], (0,pitch(metal,2.2)[:int(SR*0.2)]*0.3)), 0.75, (0.4,0.2))
save("pz_chest_open", mix((0,click(0.01,1500,700,0.03)),(0.04,pitch(kenney("creak3.ogg"),0.85)*0.9),(0.55,knock(95,0.3,1.2)*0.8)), 0.85, (0.6,0.25))
# ---- бумага
pp = np.zeros(int(SR*0.5))
for i in range(14):
    o=int(rng.uniform(0,0.4)*SR); L=int(rng.uniform(0.01,0.05)*SR)
    pp[o:o+L] += bpf(rng.standard_normal(L),rng.uniform(2500,6000),2)[:len(pp[o:o+L])]*rng.uniform(0.3,1)
save("pz_paper", pp, 0.5)
