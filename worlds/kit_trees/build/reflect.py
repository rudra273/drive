# The row of trees that car bodies mirror (car/shaders/ground.gdshaderinc): worlds/forest/reflect.png, 64 m x 16 m, repeats sideways.  python3 worlds/kit_trees/build/reflect.py
import random
from PIL import Image, ImageFilter
random.seed(5); W, H = 1024, 256; at = Image.open('worlds/kit_trees/tex/imp.png').convert('RGBA'); C = at.size[0] // 8; R = at.size[1] // 4
out = Image.new('RGBA', (W, H), (0, 0, 0, 0))
for shade, n, lo, hi in ((.45, 22, .55, .90), (1., 13, .68, .98)):      # a dark row behind, a lit row in front
    for i in range(n):
        r = random.choice((0, 1, 2, 2, 3)); v = random.randrange(8); t = at.crop((v * C, r * R, v * C + C, r * R + R)); h = int(H * random.uniform(lo, hi)); w = int(h * C / R * random.uniform(.9, 1.1)); t = t.resize((w, h), Image.LANCZOS)
        t = Image.merge('RGBA', [c.point(lambda q: int(min(255, q * shade * 1.25))) for c in t.split()[:3]] + [t.split()[3]]); x = int((i + random.uniform(.1, .9)) * W / n) - w // 2
        for o in (-W, 0, W): out.alpha_composite(t, (max(x + o, 0), max(H - h, 0)), (max(-x - o, 0), max(h - H, 0))) if x + o < W and x + o + w > 0 else None
g = Image.new('RGBA', (W, H), (0, 0, 0, 0)); g.paste((30, 38, 20, 255), (0, H - 14, W, H)); out = Image.alpha_composite(out, g)      # undergrowth
rgb = Image.new('RGB', (W, H), (34, 48, 22)); rgb.paste(out.convert('RGB'), (0, 0), out.split()[3].point(lambda q: 255 if q > 40 else 0)); out = Image.merge('RGBA', rgb.split() + (out.split()[3],))
out.save('worlds/forest/reflect.png', optimize=True)
