#!/usr/bin/env python3
"""Offline sound synthesis for Drive Odyssey (standard library only). Writes audio/wav/*.wav.

Engine: 8 cylinders, flat-plane crank, two exhaust banks. Every rpm band is rendered with exactly CYC
samples per engine cycle, i.e. at the common reference of 4000 rpm, but designed at its own real sample
rate. So all bands share pitch and phase, can be mixed sample-locked, and formants are correct when a
band is played back at its own rpm. Filters are run over the periodic excitation until steady state,
which makes the loop seam exact by construction.
"""
import math, random, struct, wave, os, sys
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "wav")
SR = 44100; CYC = 1323; NCYC = 48; N = CYC * NCYC
BANDS = [1000, 2300, 4000, 5800, 7700]

class BQ:
    def __init__(s, kind, f, q, fs, gain=0.0):
        f = min(f, fs * 0.45); w = 2 * math.pi * f / fs; a = math.sin(w) / (2 * q); c = math.cos(w)
        if kind == "bp": b = (a, 0.0, -a); d = (1 + a, -2 * c, 1 - a)
        elif kind == "lp": b = ((1 - c) / 2, 1 - c, (1 - c) / 2); d = (1 + a, -2 * c, 1 - a)
        elif kind == "hp": b = ((1 + c) / 2, -(1 + c), (1 + c) / 2); d = (1 + a, -2 * c, 1 - a)
        else:
            A = 10 ** (gain / 40); b = (1 + a * A, -2 * c, 1 - a * A); d = (1 + a / A, -2 * c, 1 - a / A)
        s.k = [b[0] / d[0], b[1] / d[0], b[2] / d[0], d[1] / d[0], d[2] / d[0]]
    def run(s, x, warm=1):
        b0, b1, b2, a1, a2 = s.k; z1 = z2 = 0.0
        for p in range(warm + 1):
            y = []; ap = y.append
            for v in x:
                o = b0 * v + z1; z1 = b1 * v - a1 * o + z2; z2 = b2 * v - a2 * o; ap(o)
        return y

def chain(x, *fs):
    for f in fs: x = f.run(x)
    return x
def rms(x): return math.sqrt(sum(v * v for v in x) / len(x))
def mix(*p):
    out = [0.0] * len(p[0][0])
    for x, g in p:
        for i, v in enumerate(x): out[i] += v * g
    return out
def norm(x, target):
    g = target / max(rms(x), 1e-9); return [v * g for v in x]
def sat(x, drive=1.0): return [math.tanh(v * drive) / drive for v in x]
GUARD = 16  # loop start repeated after the end: the mixer interpolates past loop_end
def write(name, x, sr=SR, peak=0.89, loop=False):
    m = max(abs(v) for v in x)
    if m > peak: x = [v * peak / m for v in x]
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(sr)
        w.writeframes(b"".join(struct.pack("<h", int(round(v * 32767))) for v in (x + x[:GUARD] if loop else x)))
    return x

def pipe(x, delay, refl, damp):
    """Exhaust pipe: open-end reflection (inverting) with a lossy loop."""
    buf = [0.0] * delay; i = 0; lp = 0.0
    for p in range(3):
        y = []
        for v in x:
            lp += damp * (buf[i] - lp); o = v + refl * lp; buf[i] = o; i = (i + 1) % delay; y.append(o)
    return y

AMP = [1.0, .72, .97, .80, 1.10, .70, .90, .84]; TIM = [0, 4.0, -2.2, 3.0, 1.2, -3.6, 1.8, -1.6]
def engine(rpm, on):
    rng = random.Random(rpm * 2 + on); fs = SR * rpm / 4000.0; deg = CYC / 720.0; hi = (rpm - 1000) / 6700.0
    banks = [[0.0] * N, [0.0] * N]; intake = [0.0] * N
    tau = (9 + 4 * hi if on else 15 + 7 * hi) * deg
    wob = 0.05 if on else 0.13
    for c in range(NCYC):
        for k in range(8):
            a = AMP[k] * (1 + rng.gauss(0, wob * (1.2 - 0.8 * hi)))
            t0 = c * CYC + (k * 90 + TIM[k] * (1.3 - .6 * hi) + rng.gauss(0, .5)) * deg
            i0 = math.ceil(t0); b = banks[k & 1]; n = int(tau * 9)
            for j in range(n):
                u = (i0 + j - t0) / tau; b[(i0 + j) % N] += a * u * math.exp(1 - u)
            t1 = t0 + 200 * deg; i1 = math.ceil(t1); w = 95 * deg
            for j in range(int(w)):
                u = (i1 + j - t1) / w; intake[(i1 + j) % N] -= a * math.sin(math.pi * u) ** 2
    noise = [rng.gauss(0, 1) for _ in range(N)]
    A = pipe(banks[0], max(2, int(.0061 * fs)), -.5, .55); B = pipe(banks[1], max(2, int(.0070 * fs)), -.5, .55)
    ex = mix((A, 1.0), (B, .88)); flow = [abs(v) for v in ex]; m = sum(flow) / N
    ns = [n * (0.25 + 0.75 * f / m) for n, f in zip(noise, flow)]
    dc = BQ("hp", 38, .7, fs)
    ex = norm(dc.run(ex), 1.0)
    body = BQ("lp", 420 + 500 * hi if on else 300 + 250 * hi, .8, fs).run(ex)
    parts = [(norm(body, 1), .36 - .16 * hi if on else .55 - .10 * hi)]
    forms = [(260, 2.2, .50), (520, 2.6, .55), (980, 2.0, .40 + .22 * hi), (1750, 1.8, .22 + .24 * hi), (3100, 1.6, .08 + .12 * hi)] if on \
        else [(230, 2.0, .50), (430, 2.4, .42), (820, 2.0, .22), (1500, 2.0, .10)]
    for f, q, g in forms:
        if f < fs * .42: parts.append((norm(BQ("bp", f, q, fs).run(ex), 1), g))
    it = dc.run(intake)
    parts.append((norm(mix((BQ("bp", 340, 1.6, fs).run(it), 1), (BQ("bp", 760, 2.2, fs).run(it), .8)), 1), (.30 + .15 * hi) if on else .08))
    hiss = mix((BQ("bp", 1300, .9, fs).run(ns), 1), (BQ("bp", min(3600, fs * .4), .8, fs).run(ns), .6))
    parts.append((norm(hiss, 1), (.10 + .06 * hi) if on else .07))
    y = norm(mix(*parts), .8 if on else .55)
    y = sat(y, 1.1 if on else .8)
    if on and fs * .42 > 1500: y = BQ("peq", 1500, .5, fs, 3 + 6 * hi).run(y)
    y = chain(y, BQ("hp", 45 + 170 * hi, .7, fs), BQ("lp", min(6500, fs * .44), .7, fs))
    return norm(y, .20 if on else .15)

def noise(n, seed): r = random.Random(seed); return [r.gauss(0, 1) for _ in range(n)]
def bandmix(src, fs, bands): return mix(*[(norm(BQ("bp", f, q, fs).run(src), 1), g) for f, q, g in bands])
def lfo(n, seed, cyc, depth):
    r = random.Random(seed); ph = [(c, r.uniform(0, 6.28)) for c in cyc]
    return [1 + depth * sum(math.sin(2 * math.pi * c * i / n + p) for c, p in ph) / len(ph) for i in range(n)]

def loops():
    fs = 32000; n = fs * 3; o = {}
    # Tyre squeal: a stick-slip tone cluster (frequency wobbles) over scrubbed noise.
    y = [0.0] * n; r = random.Random(5)
    for f, g in [(742, 1.0), (806, .7), (1113, .35), (1484, .42), (1612, .25), (2226, .16), (2410, .10)]:
        wob = lfo(n, int(f), [3, 7, 11, 19], 1.0); amp = lfo(n, int(f) + 1, [5, 13, 23, 31], .6)
        ph = 0.0; phs = []
        for i in range(n): phs.append(ph); ph += f * (1 + .020 * (wob[i] - 1)) / fs
        k = round(ph) / ph  # whole number of cycles: no click at the seam
        for i in range(n): y[i] += g * amp[i] * math.sin(2 * math.pi * phs[i] * k)
    scrub = bandmix(noise(n, 6), fs, [(780, 3, 1), (1500, 2, .6), (3000, 1.2, .35)])
    o["squeal"] = norm(chain(mix((norm(y, 1), .75), (scrub, .55)), BQ("lp", 4200, .7, fs)), .18)
    o["asphalt"] = norm(bandmix(noise(n, 7), fs, [(95, .8, 1), (210, 1.0, .8), (480, .9, .45), (1050, .8, .25), (2300, .7, .10)]), .17)
    # Loose ground: rumble plus sparse stone grains
    g = [0.0] * n; r = random.Random(8)
    for _ in range(900):
        p = r.randrange(n); a = r.random() ** 2.5; f = r.uniform(900, 4200); d = r.uniform(25, 90)
        for j in range(int(d * 5)): g[(p + j) % n] += a * math.exp(-j / d) * math.sin(2 * math.pi * f * j / fs)
    o["gravel"] = norm(mix((norm(g, 1), .7), (bandmix(noise(n, 9), fs, [(120, .8, 1), (420, .8, .6), (1600, .7, .35)]), .7)), .17)
    w = bandmix(noise(n, 10), fs, [(140, .6, .7), (420, .6, 1), (900, .7, .5), (2100, .6, .18)])
    o["wind"] = norm([a * b for a, b in zip(w, lfo(n, 11, [1, 2, 5, 9], .45))], .16)
    k = [0.0] * n; r = random.Random(12)  # 24 rib hits per loop = 8 Hz at pitch 1
    nz = noise(4000, 13)
    for h in range(24):
        p = h * n // 24; a = r.uniform(.8, 1)
        for j in range(3600): k[(p + j) % n] += a * (math.exp(-j / 700) * math.sin(2 * math.pi * 88 * j / fs + 2 * math.exp(-j / 200)) + .25 * nz[j] * math.exp(-j / 260))
    o["kerb"] = norm(BQ("lp", 1400, .7, fs).run(k), .20)
    return fs, o

def shots():
    fs = 32000; o = {}
    def mk(d, f): return [f(i / fs) for i in range(int(d * fs))]
    def fade(x, a=32, b=400):
        n = len(x)
        for i in range(min(a, n)): x[i] *= i / a
        for i in range(min(b, n)): x[n - 1 - i] *= i / b
        return x
    def nshot(d, seed, env, bands):
        z = noise(int(d * fs), seed); return [v * env(i / fs) for i, v in enumerate(bandmix(z, fs, bands))]
    o["shift"] = mix((mk(.16, lambda t: math.exp(-t * 38) * math.sin(2 * math.pi * (95 * t + 1.2 * (1 - math.exp(-t * 60))))), .8),
                     (nshot(.16, 21, lambda t: math.exp(-t * 90) + .5 * math.exp(-abs(t - .045) * 240), [(1500, 2, .5), (2900, 2, .3), (500, 1, .4)]), .28))
    o["impact"] = mix((mk(.55, lambda t: math.exp(-t * 11) * math.sin(2 * math.pi * (62 * t + 1.6 * (1 - math.exp(-t * 30))))), .9),
                      (nshot(.55, 22, lambda t: math.exp(-t * 17), [(320, 1, .8), (870, 3, .5), (1730, 4, .3), (2600, 4, .2)]), .5))
    o["scrape"] = nshot(.5, 23, lambda t: math.exp(-t * 7) * (.7 + .3 * math.sin(t * 190)), [(1100, 5, .6), (2350, 7, .5), (3700, 5, .3), (500, 1, .4)])
    for i in range(3):
        f = (165, 210, 140)[i]
        o["pop%d" % i] = mix((mk(.14, lambda t: math.exp(-t * 55) * math.sin(2 * math.pi * (f * t + 1.5 * (1 - math.exp(-t * 90))))), .8),
                             (nshot(.14, 30 + i, lambda t: math.exp(-t * 75), [(520, 1.2, .8), (1250, 1.2, .6), (2700, 1, .3)]), .6))
    o["ui_tick"] = mix((mk(.045, lambda t: math.exp(-t * 130) * math.sin(2 * math.pi * 1250 * t)), .5), (nshot(.045, 40, lambda t: math.exp(-t * 400), [(3000, 1, 1)]), .12))
    o["ui_ok"] = mk(.16, lambda t: .4 * math.exp(-t * 28) * (math.sin(2 * math.pi * 660 * t) + .7 * math.sin(2 * math.pi * 990 * t) * (1 - math.exp(-t * 60))))
    o["light"] = mk(.22, lambda t: .45 * min(1, (.22 - t) * 25) * (math.sin(2 * math.pi * 520 * t) + .2 * math.sin(2 * math.pi * 1040 * t)))
    o["go"] = mk(.6, lambda t: .45 * math.exp(-t * 4) * (math.sin(2 * math.pi * 1040 * t) + .2 * math.sin(2 * math.pi * 2080 * t)))
    return fs, {k: fade(v) for k, v in o.items()}, 

def dft(x, fs, f):
    c = s = 0.0; w = 2 * math.pi * f / fs
    for i, v in enumerate(x): c += v * math.cos(w * i); s += v * math.sin(w * i)
    return 2 * math.hypot(c, s) / len(x)
def report(name, x):
    d = [abs(x[i] - x[i - 1]) for i in range(1, len(x))]; seam = abs(x[0] - x[-1])
    print("%-9s peak %.3f rms %.3f crest %.1f seam/maxstep %.2f dc %+.4f" % (name, max(map(abs, x)), rms(x), max(map(abs, x)) / rms(x), seam / max(d), sum(x) / len(x)), end="")

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for rpm in BANDS:
        for on in (1, 0):
            nm = "eng_%d_%s" % (rpm, "on" if on else "off"); x = write(nm, engine(rpm, on), loop=True); report(nm, x)
            print("  orders dB:", " ".join("%g:%.0f" % (o, 20 * math.log10(dft(x[:CYC * 16], CYC * 2, o * 4) + 1e-6)) for o in (.5, 1, 2, 4, 6, 8, 12, 16, 24, 32)))
    fs, o = loops()
    for k, v in o.items(): report(k, write(k, v, fs, loop=True)); print()
    fs, o = shots()
    for k, v in o.items(): report(k, write(k, v, fs)); print()
