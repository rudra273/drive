"""tex/hills.png: 28 layers of 256 px (7 x 4 sheet, imported as a texture array). System python3 with PIL. All names on the signs are invented. Font: Inter from Blender (SIL OFL).
Plain materials come from the nature kit's sheet; windows, shutters, shops and signs are drawn here."""
import os, random
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageChops
HERE = os.path.dirname(os.path.abspath(__file__)); KIT = os.path.dirname(HERE); ROOT = os.path.abspath(os.path.join(HERE, "..", "..", "..")); P = 256; S = 1024
FONT = os.path.join(ROOT, ".tools/blender/Blender.app/Contents/Resources/5.3/datafiles/fonts/Inter.woff2"); SRC = Image.open(os.path.join(ROOT, "worlds/kit_nature/tex/village.png")).convert("RGB"); R = random.Random(4)
def lay(i): return SRC.crop((i % 7 * P, i // 7 * P, i % 7 * P + P, i // 7 * P + P))
def font(z, w="Bold"): f = ImageFont.truetype(FONT, z); f.set_variation_by_name(w); return f
GRAIN = lay(2).convert("L").resize((S, S), Image.LANCZOS)
def grain(im, k=.35):
    """a little dirt over a drawing"""
    g = GRAIN.point(lambda v: int(255 * min(1, 1 - k + k * v / 226.))); return ImageChops.multiply(im, Image.merge("RGB", (g, g, g)))
def streaks(im, n, a):
    m = Image.new("L", (S, S), 0); d = ImageDraw.Draw(m)
    for _ in range(n): x = R.randrange(S); y = R.choice((0, 0, R.randrange(S))); w = R.randrange(4, 26); d.rectangle((x, y, x + w, y + R.randrange(120, 700)), fill=R.randrange(20, a))
    return Image.composite(Image.new("RGB", (S, S), (70, 66, 56)), im, m.filter(ImageFilter.GaussianBlur(12)))
def new(c): im = Image.new("RGB", (S, S), c); return im, ImageDraw.Draw(im)
def glow(im, box, on):
    """glass: dark with a soft sky reflection, or warm light"""
    x0, y0, x1, y1 = box; h = y1 - y0
    for y in range(y0, y1): t = (y - y0) / h; c = (int(255 - 40 * t), int(196 - 60 * t), int(110 - 50 * t)) if on else (int(66 - 34 * t), int(78 - 40 * t), int(88 - 44 * t)); ImageDraw.Draw(im).line((x0, y, x1, y), fill=c)
def window(on, frame, shutter=None, bars=True):
    im, d = new((206, 200, 186) if not on else (120, 112, 98)); k = .55 if on else 1.; q = lambda c: tuple(int(v * k) for v in c)
    x0, x1 = (200, 824) if shutter else (70, 954); glow(im, (x0, 80, x1, 944), on); d.rectangle((x0, 80, x1, 944), outline=q(frame), width=44); m = (x0 + x1) // 2; d.rectangle((m - 20, 80, m + 20, 944), fill=q(frame)); d.rectangle((x0, 330, x1, 366), fill=q(frame))
    if bars: [d.rectangle((x0 + 44, y, x1 - 44, y + 9), fill=q((60, 58, 54))) for y in range(420, 930, 84)]
    if shutter:
        for a in (16, 840):
            d.rectangle((a, 70, a + 168, 954), fill=q(shutter))
            for y in range(104, 930, 40): d.rectangle((a + 22, y, a + 146, y + 20), fill=q(tuple(int(v * .66) for v in shutter)))
    return grain(im)
def door():
    im, d = new((235, 235, 232)); d.rectangle((0, 0, S, S), outline=(120, 118, 112), width=60)
    for x in (110, 540):
        for y0, y1 in ((120, 430), (490, 900)): d.rectangle((x, y0, x + 370, y1), outline=(150, 150, 146), width=16); d.rectangle((x + 30, y0 + 30, x + 340, y1 - 30), fill=(212, 212, 208))
    d.rectangle((504, 60, 520, 964), fill=(90, 88, 84)); d.ellipse((450, 520, 486, 556), fill=(170, 140, 60)); return grain(im)
def shutter():
    im, d = new((178, 184, 188))
    for y in range(0, S, 44): d.rectangle((0, y, S, y + 12), fill=(112, 118, 122)); d.rectangle((0, y + 12, S, y + 20), fill=(212, 218, 220))
    d.rectangle((0, 0, 34, S), fill=(92, 94, 96)); d.rectangle((S - 34, 0, S, S), fill=(92, 94, 96)); d.rectangle((0, S - 60, S, S), fill=(120, 122, 122)); return streaks(grain(im), 26, 90)
def dim(c, on): return tuple(int(min(255, v * m)) for v, m in zip(c, (1.05, .86, .60))) if on else tuple(int(v * .62) for v in c)
def shop(kind, on):
    """the open front of a shop: shelves with goods in the shade, or lit"""
    im, d = new(dim((150, 128, 100), on)); W = [(226, 60, 50), (240, 180, 40), (60, 140, 90), (50, 110, 170), (236, 230, 214), (230, 120, 60), (150, 70, 130), (90, 170, 180)]
    if kind == 0:      # general stores: shelves of tins, packets hanging in strips
        for j, y in enumerate((130, 290, 450, 610)):
            d.rectangle((40, y + 128, 984, y + 146), fill=dim((96, 70, 46), on)); x = 52
            while x < 950: w = R.randrange(34, 78); h = R.randrange(64, 118); d.rectangle((x, y + 128 - h, min(x + w - 7, 972), y + 127), fill=dim(R.choice(W), on)); d.rectangle((x, y + 128 - h // 2, min(x + w - 7, 972), y + 128 - h // 2 + 14), fill=dim((240, 236, 222), on)); x += w
        for x in range(70, 960, 66): [d.rectangle((x, y, x + 40, y + 34), fill=dim(R.choice(W), on)) for y in range(20, 20 + 44 * R.randrange(2, 6), 42)]
        d.rectangle((30, 770, 994, S), fill=dim((168, 120, 70), on)); d.rectangle((30, 770, 994, 796), fill=dim((214, 170, 110), on))
    elif kind == 1:      # cloth: hanging lengths and folded stacks
        x = 40
        while x < 970:
            w = R.randrange(70, 120); c = R.choice(W); h = R.randrange(470, 640); d.rectangle((x, 60, x + w, h), fill=dim(c, on)); [d.rectangle((x + q, 60, x + q + 8, h), fill=dim(tuple(int(v * .72) for v in c), on)) for q in range(12, w - 8, 26)]; d.rectangle((x, h - 34, x + w, h - 14), fill=dim((236, 200, 90), on)); x += w + 6
        for x in range(40, 960, 118): [d.rectangle((x, y, x + 106, y + 26), fill=dim(R.choice(W), on)) for y in range(700, 990, 30)]
    else:      # tea stall: jars of biscuits, glasses, a stove with a kettle
        d.rectangle((40, 90, 984, 560), fill=dim((92, 72, 54), on))
        for y in (330, 550):
            d.rectangle((40, y, 984, y + 18), fill=dim((170, 120, 70), on))
            for x in range(70, 940, 108): c = R.choice([(214, 160, 80), (180, 110, 60), (236, 214, 160), (200, 80, 60)]); d.rounded_rectangle((x, y - 150, x + 84, y), 16, fill=dim((206, 214, 210), on)); d.rectangle((x + 8, y - 112, x + 76, y - 6), fill=dim(c, on)); d.rectangle((x + 4, y - 168, x + 80, y - 146), fill=dim((190, 50, 40), on))
        d.rectangle((0, 700, S, S), fill=dim((60, 132, 150), on)); d.rectangle((0, 690, S, 724), fill=dim((220, 224, 220), on)); d.ellipse((640, 560, 820, 700), fill=dim((190, 194, 196), on)); d.rectangle((690, 530, 770, 566), fill=dim((150, 154, 156), on)); d.line((640, 640, 590, 580), fill=dim((190, 194, 196), on), width=22)
        for x in range(110, 560, 62): d.rectangle((x, 640, x + 36, 692), fill=dim((196, 130, 74), on))
    d.rectangle((0, 0, S, S), outline=dim((110, 92, 72), on), width=34); im = grain(im, .2)
    if not on: sh = Image.linear_gradient("L").resize((S, S)).point(lambda v: 150 + v * 105 // 255); im = ImageChops.multiply(im, Image.merge("RGB", (sh,) * 3))
    return im
def signs(rows):
    im, d = new((0, 0, 0))
    for i, (t, bg, fg, sub) in enumerate(rows):
        y = i * 256; d.rectangle((0, y, S, y + 255), fill=bg); d.rectangle((14, y + 14, S - 15, y + 241), outline=fg, width=7); z = 128
        while font(z, "ExtraBold").getlength(t) > 920: z -= 4
        d.text((S // 2, y + (108 if sub else 128)), t, font=font(z, "ExtraBold"), fill=fg, anchor="mm")
        if sub: d.text((S // 2, y + 204), sub, font=font(42, "SemiBold"), fill=fg, anchor="mm")
    return streaks(grain(im, .25), 8, 60)
CR, NV, RD, GN, YL, BL, WH, MR = (250, 240, 214), (28, 44, 84), (176, 38, 34), (22, 92, 62), (246, 196, 52), (36, 106, 160), (246, 246, 240), (108, 28, 52)
SG = [[("HILL TOWN", YL, (30, 30, 34), "BUS STAND  ·  1868 m"), ("MISTY STORES", RD, CR, "provisions  ·  umbrellas  ·  torches"), ("BLUE FERN BAKERY", BL, WH, "varkey  ·  buns  ·  plum cake"), ("RIDGE TEA STALL", GN, YL, "hot tea  ·  snacks")],
      [("KAVERI CLOTH HOUSE", MR, YL, "shawls and sweaters"), ("SILVER OAK LODGE", CR, GN, "rooms with a view"), ("CARDAMOM CORNER", GN, CR, "spices  ·  tea  ·  honey"), ("SUNRISE MEDICALS", WH, RD, None)],
      [("THE LITTLE BOOK SHOP", NV, CR, "old and new"), ("NEELA STUDIO", (92, 60, 140), WH, "photos in one hour"), ("HILLTOP SWEETS", YL, RD, "fudge  ·  laddu  ·  chips"), ("MONSOON TAILORS", (30, 128, 128), WH, None)],
      [("GREEN VALLEY TEA FACTORY", GN, WH, None), ("CLOUD VIEW HOTEL", (226, 110, 40), WH, "meals ready"), ("RAIN & SHINE", (240, 240, 232), BL, "raincoats  ·  boots"), ("CYCLE WORKS", (60, 66, 72), YL, "repairs  ·  hire")]]
def awning(): im, d = new((250, 248, 240)); [d.rectangle((x, 0, x + 127, S), fill=(206, 206, 206) if 0 else (214, 84, 62)) for x in range(0, S, 256)]; return streaks(grain(im), 14, 60)
def clock():
    im, d = new((236, 230, 214)); d.ellipse((40, 40, 984, 984), fill=(60, 48, 40)); d.ellipse((74, 74, 950, 950), fill=(250, 248, 240)); import math
    for i in range(60): a = i * math.pi / 30; r = 350 if i % 5 == 0 else 392; d.line((512 + r * math.sin(a), 512 - r * math.cos(a), 512 + 416 * math.sin(a), 512 - 416 * math.cos(a)), fill=(30, 30, 34), width=26 if i % 5 == 0 else 8)
    for a, r, w in ((math.radians(312), 220, 34), (math.radians(60), 330, 22)): d.line((512 - 50 * math.sin(a), 512 + 50 * math.cos(a), 512 + r * math.sin(a), 512 - r * math.cos(a)), fill=(20, 20, 24), width=w)
    d.ellipse((480, 480, 544, 544), fill=(20, 20, 24)); return grain(im, .15)
def board():
    """timetable, notices"""
    im, d = new((54, 74, 92)); d.rectangle((40, 40, 984, 190), fill=(246, 196, 52)); d.text((512, 116), "BUS TIMES", font=font(96, "ExtraBold"), fill=(30, 30, 34), anchor="mm")
    for i, (a, b) in enumerate((("Lake View", "7.15"), ("Tea Factory", "8.40"), ("Waterfall", "10.05"), ("Valley Bridge", "12.30"), ("Forest Gate", "3.20"), ("Last bus", "6.45"))): y = 260 + i * 118; d.rectangle((40, y - 46, 984, y + 50), fill=(240, 238, 226)); d.text((70, y + 2), a, font=font(66), fill=(30, 34, 44), anchor="lm"); d.text((954, y + 2), b, font=font(66), fill=(170, 40, 34), anchor="rm")
    return grain(im, .2)
def kerb():
    """painted parapet: white with a black middle"""
    im, d = new((238, 236, 226)); d.rectangle((340, 0, 684, S), fill=(38, 38, 40)); return streaks(grain(im, .5), 40, 120)
def tin(): im = lay(9).resize((S, S), Image.LANCZOS); g = im.convert("L").point(lambda v: min(255, int(v * 1.42 + 14))); return Image.blend(Image.merge("RGB", (g,) * 3), Image.eval(im, lambda v: min(255, int(v * 1.4))), .55)
def leaves():
    """clipped tea seen close: small bright leaves over dark ones, tiles"""
    im, d = new((44, 66, 26)); import math
    for i in range(5200):
        t = i / 5200; x, y, a, l = R.random() * S, R.random() * S, R.random() * 6.3, R.uniform(16, 30); c = tuple(int(v * R.uniform(.8, 1.15)) for v in ((58 + 78 * t), (86 + 88 * t), (30 + 26 * t))); u, v = math.cos(a), math.sin(a)
        for ox in (-S, 0, S):
            for oy in (-S, 0, S):
                if -40 < x + ox < S + 40 and -40 < y + oy < S + 40: X_, Y_ = x + ox, y + oy; d.polygon([(X_ - u * l, Y_ - v * l), (X_ - v * l * .42, Y_ + u * l * .42), (X_ + u * l, Y_ + v * l), (X_ + v * l * .42, Y_ - u * l * .42)], fill=c)
    return im
TEAL, BRN = (62, 128, 132), (120, 74, 44)
L = [lay(11), leaves(), lay(2), tin(), lay(3), lay(14), lay(13), window(0, (240, 238, 228)), window(1, (240, 238, 228)), window(0, TEAL, (72, 140, 120)), window(1, TEAL, (72, 140, 120)), door(), shutter(), shop(0, 0), shop(0, 1), shop(1, 0), shop(1, 1), shop(2, 0), shop(2, 1), *[signs(q) for q in SG], awning(), clock(), lay(25), kerb(), board()]
assert len(L) == 28; o = Image.new("RGB", (7 * P, 4 * P))
for i, im in enumerate(L): o.paste(im.resize((P, P), Image.LANCZOS), (i % 7 * P, i // 7 * P))
o.save(os.path.join(KIT, "tex", "hills.png"), optimize=True)
q = os.path.join(KIT, "tex", "hills.png.import")
if not os.path.exists(q): open(q, "w").write('[remap]\n\nimporter="2d_array_texture"\ntype="CompressedTexture2DArray"\n\n[deps]\n\nsource_file="res://worlds/kit_hills/tex/hills.png"\n\n[params]\n\ncompress/mode=2\ncompress/high_quality=false\nmipmaps/generate=true\nslices/horizontal=7\nslices/vertical=4\n')
