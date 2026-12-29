"""Loops of the road and of the world outside, cut from real recordings (links and licences: audio/SOURCES.md).
usage: <python with numpy, e.g. Blender's> audio/src/real.py <folder with the recordings as mp3> [names]
Needs ffmpeg. Every loop ends with GUARD frames of its start, as audio/src/synth.py does it."""
import os, subprocess, sys, wave
import numpy as np

RAW = sys.argv[1]
ONLY = sys.argv[2:]
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "wav")
GUARD = 16
rng = np.random.default_rng(7)

def load(n, sr, ch):
    b = subprocess.run(["ffmpeg", "-v", "error", "-i", os.path.join(RAW, n + ".mp3"), "-ac", str(ch), "-ar", str(sr), "-f", "f32le", "-"], capture_output=True).stdout
    return np.frombuffer(b, np.float32).reshape(-1, ch).astype(np.float64)

def eq(x, sr, pts):
    """gain in dB at given Hz, straight lines between them on a log scale"""
    f = np.fft.rfftfreq(len(x), 1 / sr)
    g = np.interp(np.log(np.maximum(f, 1)), np.log([p[0] for p in pts]), [p[1] for p in pts])
    return np.fft.irfft(np.fft.rfft(x, axis=0) * (10 ** (g / 20))[:, None], len(x), axis=0)

def heard(x, sr):
    """loudness as the ear weighs it (A curve), rms"""
    f = np.fft.rfftfreq(len(x), 1 / sr); q = f * f
    a = 1.2589 * 12194 ** 2 * q * q / ((q + 20.6 ** 2) * np.sqrt((q + 107.7 ** 2) * (q + 737.9 ** 2)) * (q + 12194 ** 2))
    return np.sqrt((np.abs(np.fft.rfft(x, axis=0) * a[:, None]) ** 2).sum(0).mean() * 2) / len(x)

def soft(x, top=0.89):
    k = 0.6 * top
    a = np.abs(x)
    return np.where(a < k, x, np.sign(x) * (k + (top - k) * np.tanh((a - k) / (top - k))))

def steady(x, sr, sec, fade, lo=0.0, hi=1e9):
    """the evenest stretch between lo and hi seconds, its end faded into what came before its start"""
    n, m = int(sec * sr), int(fade * sr)
    h = sr // 10
    y = eq(x.mean(1, keepdims=True), sr, [(60, -40), (150, 0), (6000, 0), (12000, -20)])[:, 0]
    lev = 10 * np.log10((y[:len(y) // h * h].reshape(-1, h) ** 2).mean(1) + 1e-10)
    w = (n + m) // h + 1
    a, b = int(lo * 10), min(int(hi * 10), len(lev)) - w
    best = min(range(a, max(b, a) + 1), key=lambda i: lev[i:i + w].std() + 0.5 * (lev[i:i + w].max() - np.median(lev[i:i + w])))
    c = x[best * h:best * h + n + m]
    t = np.linspace(0, np.pi / 2, m)[:, None]
    o = c[m:].copy()
    o[-m:] = o[-m:] * np.cos(t) + c[:m] * np.sin(t)
    print("   from %.1f s, level varies %.1f dB" % (best / 10, lev[best:best + w].std()))
    return o

def woven(x, sr, sec, spots, near=0.7, grain=0.36):
    """an even rush out of short moments: grains round the times when the cars were closest, all as loud, laid over each other in a ring"""
    n, g = int(sec * sr), int(grain * sr)
    o = np.zeros((n, x.shape[1])); win = np.sin(np.linspace(0, np.pi, g))[:, None]
    for at in range(0, n, g // 4):
        s = int((spots[rng.integers(len(spots))] + rng.uniform(-near, near)) * sr)
        c = x[s:s + g]
        o[(at + np.arange(g)) % n] += c / (np.sqrt((c ** 2).mean()) + 1e-6) * win
    return o

def peaks(x, sr, count, gap=5.0):
    y = eq(x.mean(1, keepdims=True), sr, [(200, -40), (600, 0)])[:, 0]
    h = sr // 20
    lev = np.convolve((y[:len(y) // h * h].reshape(-1, h) ** 2).mean(1), np.ones(5) / 5, "same"); o = []
    while len(o) < count:
        i = int(lev.argmax()); o.append(i / 20); lev[max(0, i - int(gap * 20)):i + int(gap * 20)] = 0
    return sorted(o)

def save(name, x, sr, loop=True):
    if loop: x = np.concatenate([x, x[:GUARD]])
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(x.shape[1]); w.setsampwidth(2); w.setframerate(sr)
        w.writeframes((np.clip(x, -1, 1) * 32767).round().astype("<i2").tobytes())
    print(name, "%.1f s, heard %.3f, peak %.2f" % (len(x) / sr, heard(x, sr), np.abs(x).max()))

def level(x, sr, a): return soft(x * a / heard(x, sr))

R = 32000
ROAD, LOOSE = 0.115, 0.14 # as loud to the ear as the made loops they replace
LOW = [(30, -40), (60, -12), (110, 0)]
def asphalt():
    a = steady(eq(load("asphalt", R, 1), R, LOW + [(400, 2), (1000, 9), (4000, 14), (9000, 10)]), R, 8, 1.5)
    p = load("pass", R, 1)
    b = woven(eq(p, R, [(150, -30), (500, 0), (9000, 0)]), R, 8, peaks(p, R, 4, 10), 0.35)
    return a / heard(a, R) + 0.55 * b / heard(b, R)
def wet():
    x = load("wet", R, 1); return woven(eq(x, R, [(120, -30), (400, 0), (5000, 3)]), R, 8, peaks(x, R, 4, 6), 0.5)
def snow():
    x = load("snowroad", R, 1); return woven(eq(x, R, LOW + [(800, 0), (5000, 4)]), R, 8, peaks(x, R, 6, 5), 0.8)
ROADS = {"road_asphalt": (asphalt, ROAD), "road_wet": (wet, ROAD), "road_snow": (snow, LOOSE),
    "road_gravel": (lambda: steady(eq(load("gravel", R, 1), R, LOW + [(8000, 0)]), R, 9, 1.5), LOOSE),
    "road_dirt": (lambda: steady(eq(load("dirt", R, 1), R, [(40, -40), (120, -14), (350, 0), (1500, 6), (6000, 8)]), R, 10, 1.5), LOOSE)}
# name: recording, rate, seconds, fade, from, to, tone
OUTSIDE = {
    "out_city": ("city", 24000, 24, 3, 0, 200, [(40, -30), (120, 0), (1000, 3), (4000, 5)]),
    "out_forest": ("forest", R, 20, 3, 1, 25, [(80, -30), (300, -10), (900, 0)]),
    "out_sea": ("sea", R, 24, 3, 1, 44, [(40, -30), (120, -3), (500, 0)]),
    "out_jungle": ("jungle", R, 20, 3, 3, 29, [(150, -30), (500, -4), (1200, 0)]),
    "out_desert": ("desert", 24000, 16, 2.5, 11, 31, [(80, -30), (200, 0), (900, 0), (4000, -6)]),
    "out_snow": ("snowwind", 24000, 24, 3, 1, 200, [(50, -30), (120, 0), (1000, 2)]),
    "out_cicadas": ("cicadas", R, 16, 2, 1, 47, [(500, -30), (1500, 0), (6000, 0), (9000, -12), (15000, -24)]),
    "out_crowd": ("crowd", 24000, 14, 3, 1, 20, [(100, -30), (300, 0), (3000, 0), (8000, -4)])}

for n, (f, a) in ROADS.items():
    if not ONLY or n in ONLY: print(n); save(n, level(f(), R, a), R)
for n, (src, sr, sec, fade, lo, hi, tone) in OUTSIDE.items():
    if not ONLY or n in ONLY: print(n); save(n, level(steady(eq(load(src, sr, 2), sr, tone), sr, sec, fade, lo, hi), sr, 0.05), sr)
if not ONLY or "whoosh" in ONLY: # the car is closest 0.7 s after the start
    x = load("pass", R, 1); y = eq(x, R, [(100, -30), (250, -6), (700, 0)])
    for i, t in enumerate(peaks(x, R, 3, 10)):
        s = int((t - 0.7) * R); c = y[s:s + int(1.8 * R)].copy(); u = np.arange(len(c)) / R
        c *= (np.clip(u / 0.45, 0, 1) ** 1.5 * np.clip((1.8 - u) / 0.8, 0, 1) ** 1.5)[:, None]
        print("   at %.1f s" % t); save("whoosh%d" % i, soft(c * 0.8 / np.abs(c).max()), R, False)
