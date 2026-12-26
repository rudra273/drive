"""Draws the nitro button into ui/art/nitro.png: three faces side by side (ready, pressed but empty, burning).
Matches the handbrake badge of tools/make_controls.py. The level ring is drawn by the game over the dark channel.
usage: python3 ui/src/make_nitro.py   (needs Pillow)"""
import math, os
from PIL import Image, ImageChops, ImageDraw, ImageFilter
os.chdir(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
S, K = 216, 4          # face in pixels, supersampling
R = 90                 # radius of the button; the rest is shadow
N = S * K; C = N / 2

def disc(r): m = Image.new('L', (N, N)); ImageDraw.Draw(m).ellipse([C - r * K, C - r * K, C + r * K, C + r * K], fill=255); return m
def shade(stops, cx=.4, cy=.3, rad=.8, r=R):
    """radial gradient over a disc of radius r"""
    n = 128; g = Image.new('RGB', (n, n)); px = g.load()
    for y in range(n):
        for x in range(n):
            t = min(math.hypot(x / n - cx, y / n - cy) / rad, 1.); a, b = [(p, q) for p, q in zip(stops, stops[1:]) if t <= q[0]][0]; k = (t - a[0]) / (b[0] - a[0]); px[x, y] = tuple(round(u + (v - u) * k) for u, v in zip(a[1], b[1]))
    o = Image.new('RGB', (N, N)); o.paste(g.resize((int(2 * r * K),) * 2, Image.BICUBIC), (int(C - r * K),) * 2); return o
def spline(pts, n=14):
    o = []; m = len(pts)
    for i in range(m):
        a, b, c, d = (pts[(i + j) % m] for j in (-1, 0, 1, 2)); sharp = b[2:] or c[2:]
        for k in range(n):
            t = k / n
            if sharp: a2 = b if b[2:] else a; d2 = c if c[2:] else d
            else: a2, d2 = a, d
            o.append(tuple(.5 * (2 * b[q] + (c[q] - a2[q]) * t + (2 * a2[q] - 5 * b[q] + 4 * c[q] - d2[q]) * t * t + (3 * b[q] - a2[q] - 3 * c[q] + d2[q]) * t ** 3) for q in (0, 1)))
    return o
# third value: a pointed corner
FLAME = [(3, -46, 1), (10, -30), (24, -10), (30, 10), (24, 30), (0, 41), (-24, 30), (-30, 10), (-24, -8), (-16, -20, 1), (-10, -4), (-3, -18)]
INNER = [(3, -8, 1), (10, 6), (14, 18), (10, 30), (0, 35), (-11, 30), (-14, 18), (-8, 8)]
def blob(p, s=1.): m = Image.new('L', (N, N)); ImageDraw.Draw(m).polygon([(C + x * s * K, C + (y * s + 1) * K) for x, y in spline(p)], fill=255); return m

def face(kind):
    o = Image.new('RGBA', (N, N)); sh = ImageChops.offset(disc(R), 0, 4 * K).filter(ImageFilter.GaussianBlur(6 * K)).point(lambda v: int(v * .6)); o.putalpha(sh)
    def lay(img, m): o.alpha_composite(Image.merge('RGBA', (*img.split()[:3], m)))
    alu = Image.new('RGB', (1, 100)); [alu.putpixel((0, y), tuple(int(v * (1 - abs(y / 100 - .05) * .55)) for v in (233, 237, 240))) for y in range(100)]
    lay(alu.resize((N, N)), disc(R)); lay(Image.new('RGB', (N, N), (8, 10, 12)), disc(R - 5))
    lay(Image.new('RGB', (N, N), (34, 40, 45)), ImageChops.subtract(disc(R - 8), disc(R - 21)))
    on = kind == 2
    lay(shade([(0, (44, 110, 176)), (1, (8, 26, 52))] if on else [(0, (75, 81, 87)), (1, (13, 15, 17))], r=R - 24), disc(R - 24))
    f = blob(FLAME)
    if on: lay(Image.new('RGB', (N, N), (255, 120, 30)), f.filter(ImageFilter.GaussianBlur(8 * K)).point(lambda v: int(v * .8)))
    g = Image.new('RGB', (1, 100)); a, b = {0: ((255, 255, 255), (226, 231, 234)), 1: ((150, 158, 163), (130, 138, 143)), 2: ((255, 84, 24), (255, 190, 40))}[kind]
    for y in range(100): g.putpixel((0, y), tuple(int(p + (q - p) * max(0, min(1, (y - 28) / 44))) for p, q in zip(a, b)))
    lay(g.resize((N, N)), f); lay(Image.new('RGB', (N, N), (255, 246, 214) if on else (38, 43, 47)), blob(INNER))
    return o.resize((S, S), Image.LANCZOS)

sheet = Image.new('RGBA', (S * 3, S))
for i in range(3): sheet.paste(face(i), (S * i, 0))
sheet.save('ui/art/nitro.png', optimize=True); print('ui/art/nitro.png', sheet.size)
