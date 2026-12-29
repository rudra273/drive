#!/usr/bin/env python3
"""Offline sound synthesis for Drive Odyssey (standard library only). Writes audio/wav/*.wav.

Engines: see KINDS. The car has 8 cylinders, a flat-plane crank and two exhaust banks. Every rpm band is rendered with
exactly `cyc` samples per engine cycle, i.e. at the reference rpm of its kind (4000 for the car), but designed at its own real sample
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
# The other vehicles. fire: crank angle of each cylinder. tau: length of a pulse in degrees, on and off the throttle. pipe: s and
# reflection. form/off: (Hz, Q, level at low rpm, added at high rpm). knock: diesel clatter. whine: turbo, as an engine order.
KINDS = {
    "bike": dict(ref=4000, bands=[1400, 3400, 5600, 7800, 9800], cycles=48, fire=[0, 270], amp=[1.0, .93], tau=((13, 8), (20, 8)), wob=(.05, .14), pipe=(.0046, -.55),
        body=((330, 420), (240, 220)), blevel=(.44, .44), form=[(210, 2.0, .55, 0), (470, 2.4, .55, 0), (930, 2.0, .38, .20), (1900, 1.8, .18, .26), (3500, 1.6, .06, .14)],
        off=[(190, 2.0, .50, 0), (410, 2.4, .40, 0), (900, 2.0, .20, .05), (1700, 2.0, .08, .04)], intake=(420, 980, .34, .24, .09), hiss=(.09, .08), knock=0, whine=None, hp=(55, 150), top=7200, drive=1.2, peq=(1900, 2, 6)),
    # Old cross-plane V8 with short open pipes: the pulses reach each side unevenly, which is the burble, and there is little to muffle them.
    "buggy": dict(ref=3000, bands=[800, 1800, 3000, 4300, 5700], cycles=48, fire=[0, 86, 183, 268, 357, 455, 537, 634], amp=[1.0, .66, .90, 1.12, .62, .98, .74, 1.08], tau=((13, 6), (21, 8)), wob=(.10, .22), pipe=(.0052, -.60),
        body=((260, 380), (200, 200)), blevel=(.50, .56), form=[(120, 1.8, .55, 0), (245, 2.2, .60, 0), (520, 2.2, .46, .08), (1080, 1.8, .30, .22), (2300, 1.6, .12, .20)],
        off=[(115, 1.8, .55, 0), (235, 2.2, .45, 0), (560, 2.0, .26, .05), (1300, 1.8, .12, .05)], intake=(300, 720, .22, .16, .08), hiss=(.17, .12), knock=0, whine=None, hp=(36, 90), top=6800, drive=1.9, peq=(1500, 3, 6)),
    "bus": dict(ref=1500, bands=[600, 1000, 1500, 1950, 2400], cycles=24, fire=[0, 120, 240, 360, 480, 600], amp=[1.0, .90, 1.06, .93, 1.03, .88], tau=((22, 6), (28, 6)), wob=(.05, .09), pipe=(.0125, -.45),
        body=((190, 120), (160, 90)), blevel=(.62, .60), form=[(75, 1.6, .60, 0), (150, 2.0, .55, 0), (310, 2.0, .34, .10), (680, 1.6, .16, .10)],
        off=[(75, 1.6, .55, 0), (150, 2.0, .45, 0), (320, 2.0, .24, .05)], intake=(170, 420, .16, .16, .05), hiss=(.10, .12), knock=(.34, .20), whine=(41, .012, .060), hp=(32, 22), top=5200, drive=1.0, peq=(900, 1, 3)),
    # High-revving 72-degree V10 Grand Prix engine: ten crisp short-collector pulses per 720 deg, brassy 5th-order shriek and straight-cut gear whine.
    "formula": dict(ref=8000, bands=[2600, 5200, 8000, 10800, 13400], cycles=64, fire=[0, 72, 144, 216, 288, 360, 432, 504, 576, 648], amp=[1.0, .91, .97, .89, 1.03, .92, .98, .88, 1.01, .90], tau=((7.5, 3.0), (12.0, 4.5)), wob=(.025, .07), pipe=(.0022, -.58),
        body=((460, 620), (340, 320)), blevel=(.32, .30), form=[(340, 2.2, .42, .05), (680, 2.6, .56, .16), (1360, 2.4, .44, .32), (2750, 2.0, .24, .38), (4900, 1.8, .10, .28)],
        off=[(310, 2.0, .40, 0), (640, 2.4, .44, .06), (1320, 2.2, .24, .10), (2600, 1.8, .10, .08)], intake=(780, 1850, .36, .34, .10), hiss=(.08, .10), knock=0, whine=(29, .018, .055), hp=(95, 220), top=11500, drive=1.55, peq=(2650, 3, 7)),
}
def engine_of(kind, rpm, on):
    k = KINDS[kind]; cyc = SR * 120 // k["ref"]; n = cyc * k["cycles"]; o = 0 if on else 1
    rng = random.Random(rpm * 2 + on); fs = SR * rpm / k["ref"]; deg = cyc / 720.0; hi = (rpm - k["bands"][0]) / (k["bands"][-1] - k["bands"][0])
    ex = [0.0] * n; intake = [0.0] * n; clat = [0.0] * n; tau = (k["tau"][o][0] + k["tau"][o][1] * hi) * deg
    for c in range(k["cycles"]):
        for ang, amp in zip(k["fire"], k["amp"]):
            a = amp * (1 + rng.gauss(0, k["wob"][o] * (1.2 - .8 * hi))); t0 = c * cyc + (ang + rng.gauss(0, .6)) * deg
            i0 = math.ceil(t0)
            for j in range(int(tau * 9)):
                u = (i0 + j - t0) / tau; ex[(i0 + j) % n] += a * u * math.exp(1 - u)
            t1 = t0 + 200 * deg; i1 = math.ceil(t1); w = 95 * deg
            for j in range(int(w)):
                u = (i1 + j - t1) / w; intake[(i1 + j) % n] -= a * math.sin(math.pi * u) ** 2
            if k["knock"]:  # the bang of late, hard combustion, heard through the block
                i2 = math.ceil(t0 - 8 * deg); d = .0016 * fs; b = a * rng.uniform(.55, 1.25)
                for j in range(int(d * 6)): clat[(i2 + j) % n] += b * rng.gauss(0, 1) * math.exp(-j / d)
    noise = [rng.gauss(0, 1) for _ in range(n)]
    ex = pipe(ex, max(2, int(k["pipe"][0] * fs)), k["pipe"][1], .55); flow = [abs(v) for v in ex]; m = sum(flow) / n
    ns = [v * (.25 + .75 * f / m) for v, f in zip(noise, flow)]
    dc = BQ("hp", 25 if kind == "bus" else 38, .7, fs); ex = norm(dc.run(ex), 1.0)
    parts = [(norm(BQ("lp", k["body"][o][0] + k["body"][o][1] * hi, .8, fs).run(ex), 1), k["blevel"][o] - .12 * hi)]
    for f, q, g, gh in k["form" if on else "off"]:
        if f < fs * .42: parts.append((norm(BQ("bp", f, q, fs).run(ex), 1), g + gh * hi))
    it = dc.run(intake); f1, f2, g0, g1, goff = k["intake"]
    parts.append((norm(mix((BQ("bp", f1, 1.6, fs).run(it), 1), (BQ("bp", f2, 2.2, fs).run(it), .8)), 1), g0 + g1 * hi if on else goff))
    hiss = mix((BQ("bp", 1300, .9, fs).run(ns), 1), (BQ("bp", min(3600, fs * .4), .8, fs).run(ns), .6))
    parts.append((norm(hiss, 1), (k["hiss"][0] + k["hiss"][1] * hi) * (1 if on else .7)))
    if k["knock"]:
        cl = mix((BQ("bp", 1150, 1.4, fs).run(clat), 1), (BQ("bp", 2300, 1.6, fs).run(clat), .8), (BQ("bp", 3900, 1.2, fs).run(clat), .35))
        parts.append((norm(cl, 1), (k["knock"][0] + (k["knock"][1] - k["knock"][0]) * hi) * (1 if on else .8)))
    if k["whine"] and on:  # whole turns per cycle, so it loops
        od, w0, w1 = k["whine"]; parts.append(([math.sin(2 * math.pi * od * i / cyc + .8 * math.sin(2 * math.pi * 3 * i / n)) for i in range(n)], (w0 + (w1 - w0) * hi) * 1.4))
    y = sat(norm(mix(*parts), .8 if on else .55), k["drive"] if on else .8)
    pf, p0, p1 = k["peq"]
    if on and fs * .42 > pf: y = BQ("peq", pf, .5, fs, p0 + p1 * hi).run(y)
    y = chain(y, BQ("hp", k["hp"][0] + k["hp"][1] * hi, .7, fs), BQ("lp", min(k["top"], fs * .44), .7, fs))
    return norm(y, .20 if on else .15)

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
    # Nitro: a roaring jet. Low burble you feel, a throaty band, and a hiss on top that flutters.
    burn = bandmix(noise(n, 14), fs, [(70, 1.1, .9), (165, 1.3, 1), (390, 1.0, .75), (880, .9, .45)])
    hiss = bandmix(noise(n, 15), fs, [(2400, .8, 1), (4600, .8, .7)])
    burn = [a * b for a, b in zip(burn, lfo(n, 16, [41, 58, 77, 97], .55))]
    hiss = [a * b for a, b in zip(hiss, lfo(n, 17, [23, 37, 61], .35))]
    whine = [0.0] * n
    for f, g in [(612, 1), (918, .5), (1530, .3)]:   # whole cycles per loop: no click at the seam
        c = round(f * n / fs)
        for i in range(n): whine[i] += g * math.sin(2 * math.pi * c * i / n + .6 * math.sin(2 * math.pi * 12 * i / n))
    o["nitro"] = norm(sat(norm(mix((norm(burn, 1), .80), (norm(hiss, 1), .16), (norm(whine, 1), .05)), .4), 1.4), .19)
    # Water round a tyre: a broad rush that swells and falls, with bubbles in it.
    rush = bandmix(noise(n, 18), fs, [(260, .8, .55), (700, .7, .9), (1700, .7, 1), (3900, .7, .7), (7200, .8, .35)])
    rush = [a * b for a, b in zip(rush, lfo(n, 19, [7, 11, 17, 26, 43], .7))]
    b = [0.0] * n; r = random.Random(20)
    for _ in range(420):  # each bubble rings a little higher as it closes
        p = r.randrange(n); a = r.random() ** 2; f = r.uniform(380, 1500); d = r.uniform(120, 420)
        for j in range(int(d * 4)): b[(p + j) % n] += a * math.exp(-j / d) * min(1, j / 20) * math.sin(2 * math.pi * f * (j + j * j * .00012) / fs)
    o["splash"] = norm(mix((norm(rush, 1), .85), (norm(b, 1), .45)), .17)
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
    # Into the water: a low slap, then the sheet of water coming down again
    o["plunge"] = mix((mk(.75, lambda t: min(1, t * 200) * math.exp(-t * 16) * math.sin(2 * math.pi * (78 * t + 1.1 * (1 - math.exp(-t * 26))))), .55),
                      (nshot(.75, 60, lambda t: min(1, t * 120) * (math.exp(-t * 9) + .45 * math.exp(-((t - .30) / .13) ** 2)), [(420, .7, .7), (1300, .7, 1), (3300, .7, .8), (6500, .8, .4)]), .30))
    # Air brakes: a hard valve click, then the pressure rushing out and dying away
    air = nshot(.62, 50, lambda t: min(1, t * 160) * (math.exp(-t * 6.5) + .5 * math.exp(-t * 28)), [(1700, .8, .6), (3600, .7, 1), (6800, .8, .7)])
    o["air_brake"] = norm(mix((air, 1), (nshot(.62, 51, lambda t: math.exp(-t * 130), [(420, 1.5, 1), (1100, 2, .6)]), .8)), .13)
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
    if len(sys.argv) > 1:  # only these: loops, shots or a vehicle's engine, e.g. synth.py nitro bus air_brake
        for k in sys.argv[1:]:
            if k in KINDS:
                for rpm in KINDS[k]["bands"]:
                    for on in (1, 0): nm = "%s_%d_%s" % (k, rpm, "on" if on else "off"); report(nm, write(nm, engine_of(k, rpm, on), loop=True)); print()
                continue
            for make, lp in ((loops, True), (shots, False)):
                fs, o = make()[:2]
                if k in o: report(k, write(k, o[k], fs, loop=lp)); print()
        sys.exit()
    for k in KINDS:
        for rpm in KINDS[k]["bands"]:
            for on in (1, 0): nm = "%s_%d_%s" % (k, rpm, "on" if on else "off"); report(nm, write(nm, engine_of(k, rpm, on), loop=True)); print()
    for rpm in BANDS:
        for on in (1, 0):
            nm = "eng_%d_%s" % (rpm, "on" if on else "off"); x = write(nm, engine(rpm, on), loop=True); report(nm, x)
            print("  orders dB:", " ".join("%g:%.0f" % (o, 20 * math.log10(dft(x[:CYC * 16], CYC * 2, o * 4) + 1e-6)) for o in (.5, 1, 2, 4, 6, 8, 12, 16, 24, 32)))
    fs, o = loops()
    for k, v in o.items(): report(k, write(k, v, fs, loop=True)); print()
    fs, o = shots()
    for k, v in o.items(): report(k, write(k, v, fs)); print()
