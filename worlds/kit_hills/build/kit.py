"""Hill town kit: raw/kit.bin and kit.json. Every piece is fn(b, lod); front -Z, origin on the ground in front level. Houses stand on deep stone plinths, for steep slopes.
Mesh helpers come from the nature kit (nlib.py), the texture layers from atlas.py here. Run with Blender's Python (numpy)."""
import sys, os; sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__)); KIT = os.path.dirname(HERE); sys.path.insert(0, os.path.join(KIT, "..", "kit_nature", "build"))
import nlib, kitlib, json; from nlib import *
HERE = os.path.dirname(os.path.abspath(__file__)); KIT = os.path.dirname(HERE)      # again: the star import brings the nature kit's own paths
STONE, LEAF, WHITE, CORR, TIMBER, PAINT, BEAM, W_A, _1, W_B, _2, DOOR, SHUT, S_GEN, _3, S_CLO, _4, S_TEA, _5, SG1, SG2, SG3, SG4, AWN, CLOCK, PLANK, KERB, TIMES = range(28)
nlib.M = {STONE: 2.2, LEAF: 1.5, WHITE: 3., CORR: 2.6, TIMBER: 1.9, PAINT: 3., BEAM: 1.3, PLANK: 1.4, DOOR: 1., AWN: 2., SHUT: 2.6, KERB: 1.}; nlib.TIMBER, nlib.BEAM, nlib.PAINT = TIMBER, BEAM, PAINT
kitlib.RAW = os.path.join(HERE, "raw"); DK = (.24, .24, .26, 1); WD = (.72, .60, .48, 1); SL = (STONE, (1.0, .98, .94, 1)); CON = (.80, .79, .76, 1)
def sg(i): y = i % 4 / 4; return SG1 + i // 4, [(.004, y + .248), (.004, y + .002), (.996, y + .002), (.996, y + .248)]
def sign(b, w, x0, x1, y0, y1, i, d=.1, l=0):
    m, uv = sg(i); b.f([w.P(x0, y0, d), w.P(x0, y1, d), w.P(x1, y1, d), w.P(x1, y0, d)], m, W1, 0, uv=uv, out=w.n)
    if not l: b.f([w.P(x0, y1, 0), w.P(x0, y1, d), w.P(x1, y1, d), w.P(x1, y1, 0)], PAINT, DK, out=UP); [b.f([w.P(x, y0, 0), w.P(x, y1, 0), w.P(x, y1, d), w.P(x, y0, d)], PAINT, DK, out=w.r * o) for x, o in ((x0, -1), (x1, 1))]
def plinth(b, l, x0, x1, z0, z1, y=0., g=-5.):
    for i, q in enumerate(walls(b, x0, x1, z0, z1)): q.q(0, g, q.w, y, STONE, (.62, .62, .60, 1), c1=(.92, .92, .88, 1))
def awn(b, w, x0, x1, y, dep, drop, m=AWN, c=W1, k=0):
    A, B, C, D = w.P(x0, y - drop, dep), w.P(x0, y, 0), w.P(x1, y, 0), w.P(x1, y - drop, dep); n = (x1 - x0) / 2.; uv = [(0, 1), (0, 0), (n, 0), (n, 1)]; b.f([A, B, C, D], m, c, k, uv=uv, out=UP + w.n * .3); b.f([A, B, C, D], m, mul(c, .5), k, uv=uv, out=-UP); b.f([w.P(x0, y - drop - .22, dep), A, D, w.P(x1, y - drop - .22, dep)], m, mul(c, .9), k, uv=[(0, .2), (0, 0), (n, 0), (n, .2)], out=w.n)
def front(b, w, l, x0, x1, kind, sgn, y=0., k=4, a=True):
    """one shop front: dark opening with goods, posts, awning, board"""
    w.q(x0 + .12, y + .12, x1 - .12, y + 2.55, kind, W1, 0 if kind == SHUT else k, .02, True)
    if sgn is not None: sign(b, w, x0 + .1, x1 - .1, y + 2.72, y + 2.72 + (x1 - x0 - .2) / 4, sgn, .12, l)
    if a and l < 2: awn(b, w, x0 + .05, x1 - .05, y + 2.70, 1.25, .5, *(a if isinstance(a, tuple) else ()))
    if not l: w.bx(x0, y, x1, y + .14, 0, .5, WHITE, CON)
def body(b, l, x0, x1, z0, z1, h, c=W1, k=1, y0=0., bands=()):
    W = walls(b, x0, x1, z0, z1)
    for q in W: (q.q(0, y0, q.w, y0 + .8, WHITE, mul(c, .72), k, c1=c), q.q(0, y0 + .8, q.w, h, WHITE, c, k, c1=mul(c, .92))) if l < 2 else q.q(0, y0, q.w, h, WHITE, mul(c, .92), k)
    return W
def flat(b, l, x0, x1, z0, z1, h, k=0):
    b.f([V(x0, h, z0), V(x0, h, z1), V(x1, h, z1), V(x1, h, z0)], WHITE, (.60, .59, .56, 1), out=UP)
    if l < 2: [q.bx(-.12, h - .12, q.w + .12, h + .5, -.12, .12, WHITE, (.97, .96, .93, 1), k) for q in walls(b, x0, x1, z0, z1)]
def tinroof(b, l, x0, x1, z0, z1, h, rise, ax="x", ov=.7, vg=.5, k=-1):
    q = len(b.Q); roof(b, l, x0, x1, z0, z1, h, rise, CORR, ax, ov, vg, .06, trim=(PAINT, (.92, .92, .9, 1)))
    for i in range(q, len(b.Q)):
        p = b.Q[i]
        if p[3][0][0] == CORR: b.Q[i] = (p[0], p[1], p[2], np.tile((CORR, k), (len(p[0]), 1)).astype(float), p[4])
    if not l: a = (x0 - vg, x1 + vg) if ax == "x" else (z0 - vg, z1 + vg); m = (z0 + z1) / 2 if ax == "x" else (x0 + x1) / 2; f = (lambda s: (s, h + rise + .1, m)) if ax == "x" else (lambda s: (m, h + rise + .1, s)); b.beam(f(a[0]), f(a[1]), .34, .08, PAINT, (.8, .8, .78, 1), k)
def gab(w, h, rise, k=1): w.b.f([w.P(0, h), w.P(w.w / 2, h + rise), w.P(w.w, h)], WHITE, [mul(W1, .95), mul(W1, .72), mul(W1, .95)], k, out=w.n)
def rail(b, l, p, q, y, c=(.32, .40, .44, 1)):
    if l > 1: return
    b.beam((*p, 0)[:1] + (y + .95,) + (p[1],), (q[0], y + .95, q[1]), .07, .07, PAINT, c, caps=False)
    if l: return
    n = max(2, int(np.hypot(q[0] - p[0], q[1] - p[1]) / .42))
    for i in range(n + 1): t = i / n; x, z = p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t; b.box(x - .02, x + .02, y, y + .95, z - .02, z + .02, PAINT, c, skip="tb")
# ---------------------------------------------------------------- shops: rows along a street, 0.1 m apart
def shop_a(b, l):      # 1 storey, 2 fronts, tin lean-to
    plinth(b, l, -4., 4., 0., 6.); w = body(b, l, -4., 4., 0., 6., 3.5); front(b, w[0], l, .15, 3.95, S_GEN, 1, k=4); front(b, w[0], l, 4.05, 7.85, S_TEA, 3, k=5, a=(CORR, W1, -1))
    b.f([V(-4.4, 4.7, 6.4), V(4.4, 4.7, 6.4), V(4.4, 3.72, -.3), V(-4.4, 3.72, -.3)], CORR, W1, -1, out=UP); b.f([V(-4.4, 3.5, -.3), V(-4.4, 3.72, -.3), V(4.4, 3.72, -.3), V(4.4, 3.5, -.3)], PAINT, (.9, .9, .88, 1), out=(0, 0, -1))
    if l < 2: [b.f([V(x, 3.5, -.02), V(x, 3.76, 0), V(x, 4.64, 6.), V(x, 3.5, 6.)], WHITE, mul(W1, .85), 1, out=(x, 0, 0)) for x in (-4., 4.)]
def two(b, l, hw, dep, fr, sgs, win, roof_tin, h=6.5, hotel=None, bal=True):
    plinth(b, l, -hw, hw, 0., dep); w = body(b, l, -hw, hw, 0., dep, h); n = len(fr); s = 2 * hw / n
    for i, f in enumerate(fr): front(b, w[0], l, i * s + .12, (i + 1) * s - .12, f, sgs[i], k=4 + i, a=((AWN, (1., 1., 1., 1)) if i % 2 == 0 else (AWN, (.62, 1.1, .95, 1))) if f != SHUT else False)
    fl = [3.9] if h < 8 else [3.9, 6.9]
    for j, y in enumerate(fl):
        for i in range(int(2 * hw / 2.1)): x = (i + .5) * 2 * hw / int(2 * hw / 2.1); (w[0].win(x, y + .75, 1.25, 1.35, win, l, (WHITE, (.95, .94, .9, 1))) if (i + j) % 3 != 1 or not bal else w[0].door(x, 1., 2.1, DOOR, l, (.42, .62, .60, 1), y=y + .05, step=False))
        if bal and l < 2: w[0].bx(.1, y - .14, 2 * hw - .1, y, 0, 1.0, WHITE, CON, bot=True); rail(b, l, (hw - .12, -.95), (-hw + .12, -.95), y); [rail(b, 1, (s_ * (hw - .12), -.95), (s_ * (hw - .12), 0), y) for s_ in (1, -1)]
    if l < 2: [w[i].win(dep / 2, y + .8, 1.1, 1.2, win, l, None) for i in (1, 3) for y in fl]; [w[2].win(x, y + .8, 1.1, 1.2, win, l, (WHITE, (.95, .94, .9, 1))) for x in (hw * .4, hw * 1., hw * 1.6) for y in fl]
    if l < 2:
        dress(b, l, w, h, (.88, .86, .82, 1), 3.55); w[2].door(hw * .5, 1.05, 2.1, DOOR, l, (.44, .52, .46, 1), step=False); w[2].win(hw * 1.4, 1.1, 1.1, 1.1, win, l, (WHITE, (.95, .94, .9, 1)))
        if h > 8: [w[i].bx(0, 6.55, w[i].w, 6.71, 0, .07, WHITE, (.88, .86, .82, 1)) for i in (1, 2, 3)]
    if hotel is not None: sign(b, w[0], .5, 2 * hw - .5, h - .1, h - .1 + (2 * hw - 1) / 4, hotel, .16, l)
    if roof_tin: gab(w[1], h, 1.7), gab(w[3], h, 1.7), tinroof(b, l, -hw, hw, 0., dep, h, 1.7)
    else:
        flat(b, l, -hw, hw, 0., dep, h)
        if l < 2: b.box(hw - 2.4, hw - .4, h, h + 2., dep - 2.4, dep - .4, WHITE, (.9, .89, .86, 1), 1); b.cyl(-hw + 1.4, dep - 1.5, .62, .62, h + .5, h + 1.7, 10 if not l else 6, PAINT, (.12, .13, .15, 1))
def shop_b(b, l): two(b, l, 4., 7., (S_CLO, S_GEN), (4, 6), W_B, True)
def shop_c(b, l): two(b, l, 4.5, 8., (S_GEN, SHUT, S_CLO), (8, 11, 14), W_A, False, 9.6, bal=True)
def shop_d(b, l): two(b, l, 3.2, 7., (S_GEN,), (2,), W_A, False, 6.6)
def shop_e(b, l): two(b, l, 4.2, 7., (S_CLO, SHUT), (9, 7), W_B, True, 6.5, bal=False)
def shop_f(b, l): two(b, l, 3.4, 7., (S_GEN,), (10,), W_B, True, 6.6)
def hotel(b, l): two(b, l, 6.2, 9., (S_TEA, S_GEN, SHUT), (3, 6, 15), W_A, False, 9.6, hotel=13)
def lodge(b, l):
    two(b, l, 5.4, 8., (S_GEN, S_CLO), (8, 14), W_B, True, 9.4)
# ---------------------------------------------------------------- houses
def dress(b, l, w, h, c, mid=None):
    """trim that turns bare walls into built ones: base band, floor band, corner strips, a rain pipe at the back"""
    for i in (1, 2, 3):
        q = w[i]; q.bx(0, .0, q.w, .55, 0, .05, WHITE, mul(c, .72))
        if mid: q.bx(0, mid, q.w, mid + .16, 0, .07, WHITE, c)
        if not l: [q.bx(a, .55, a + .26, h, 0, .05, WHITE, c) for a in (0., q.w - .26)]
    if not l: w[2].bx(w[2].w * .5 - .05, .1, w[2].w * .5 + .05, h, .02, .12, PAINT, (.40, .42, .44, 1))
def house(b, l, hw, d, h, rise, win, porch=True, g=-5.5):
    plinth(b, l, -hw, hw, -d, d, 0, g); w = body(b, l, -hw, hw, -d, d, h); gab(w[1], h, rise); gab(w[3], h, rise); tinroof(b, l, -hw, hw, -d, d, h, rise); n = max(2, int(hw * 2 / 2.6)); ys = (.95,) if h < 4 else (.95, 3.75)
    for y in ys:
        for i in range(n):
            x = (i + .5) * 2 * hw / n
            if y > 1 or i != n // 2: w[0].win(x, y, 1.2, 1.3, win, l, (WHITE, (.95, .94, .9, 1)))
            if l < 2 and (y > 1 or i): w[2].win(x, y, 1.15, 1.25, win, l, (WHITE, (.95, .94, .9, 1)))
        if l < 2: [w[i].win(d, y, 1.15, 1.25, win, l, (WHITE, (.95, .94, .9, 1))) for i in (1, 3)]
    if l < 2:      # back door with a hood, painted plinth band, corner strips, a vent in each gable: no side is a plain wall
        w[2].door(hw / n, .95, 2.05, DOOR, l, (.44, .52, .46, 1), step=False); w[2].bx(hw / n - .8, 2.3, hw / n + .8, 2.42, 0, .7, CORR, W1, bot=True); dress(b, l, w, h, (.86, .84, .80, 1), 3.35 if h > 4 else None)
        for i in (1, 3): w[i].q(d - .3, h + .35, d + .3, h + .95, SHUT, (.50, .50, .48, 1), 0, .03, True)
    w[0].door((n // 2 + .5) * 2 * hw / n, 1.05, 2.15, DOOR, l, (.36, .56, .54, 1), step=False)
    if porch and l < 2:
        b.f([V(-hw, 3.0, -d), V(hw, 3.0, -d), V(hw, 2.45, -d - 1.7), V(-hw, 2.45, -d - 1.7)], CORR, W1, -1, out=UP); b.f([V(-hw, 3.0, -d), V(hw, 3.0, -d), V(hw, 2.45, -d - 1.7), V(-hw, 2.45, -d - 1.7)], TIMBER, (.6, .58, .55, 1), out=-UP); b.box(-hw, hw, g, 0., -d - 1.7, -d, STONE, (.8, .8, .77, 1), ao=.7)
        for x in np.linspace(-hw + .1, hw - .1, 4 if not l else 2): b.box(x - .06, x + .06, 0, 2.5, -d - 1.62, -d - 1.5, PAINT, (.92, .92, .9, 1), skip="tb")
        if not l: rail(b, l, (hw - .1, -d - 1.6), (hw * .35, -d - 1.6), 0.); rail(b, l, (-hw * .35, -d - 1.6), (-hw + .1, -d - 1.6), 0.)
def house_a(b, l): house(b, l, 4.6, 3.2, 3.1, 1.9, W_B)
def house_b(b, l): house(b, l, 3.6, 2.8, 2.9, 1.6, W_A)
def house_c(b, l): house(b, l, 4.2, 3.4, 5.7, 1.9, W_B)
def bungalow(b, l):      # planter's bungalow
    house(b, l, 7.4, 4.2, 3.4, 2.8, W_A, g=-3.); W = walls(b, -2., 2., -5.6, -4.1)
    if l < 2: b.f([V(-2.3, 3., -6.2), V(0, 4.5, -6.2), V(2.3, 3., -6.2)], WHITE, W1, 1, out=(0, 0, -1)); [b.f([V(0, 4.62, -6.4), V(s * 2.6, 2.95, -6.4), V(s * 2.6, 2.95, -3.6), V(0, 4.62, -3.0)], CORR, W1, -1, out=(s, 1, 0)) for s in (-1, 1)]
    chimney(b, l, 4.2, 0, 5., 7.2, STONE, .9, .7)
def factory(b, l):      # tea factory: long white hall with rows of windows, tin roofs, a lower wing
    plinth(b, l, -17., 17., -6., 6., 0, -5.); w = body(b, l, -17., 17., -6., 6., 9.6, (.98, .97, .93, 1), 0); [gab(w[i], 9.6, 3., 0) for i in (1, 3)]; tinroof(b, l, -17., 17., -6., 6., 9.6, 3., ov=.9)
    if l < 2: [w[0].bx(0, y, 34, y + .22, 0, .1, WHITE, (.45, .62, .52, 1)) for y in (3.15, 6.35)]
    for j, y in enumerate((.9, 4.1, 7.1)):
        n = 12 if l < 2 else 6
        for i in range(n):
            x = (i + .5) * 34 / n
            if j or i not in (5, 6): w[0].win(x, y, 1.7 if l < 2 else 3.6, 1.7, W_A, 0 if l == 2 else max(l, 1))
            if l < 2: w[2].win(x, y, 1.7, 1.7, W_A, 1)
        if l < 2: [w[k].win(x, y, 1.6, 1.7, W_A, 1) for k in (1, 3) for x in (3., 9.)]
    w[0].q(14.4, 0, 19.6, 3., SHUT, (.7, .9, .85, 1), 0, .04, True); sign(b, w[0], 9.5, 24.5, 9.75, 13.2, 12, .5, l)
    a = body(b, l, 17., 27., -4., 5., 4.2, (.98, .97, .93, 1), 0); plinth(b, l, 17., 27., -4., 5., 0, -5.); tinroof(b, l, 17., 27., -4., 5., 4.2, 2.); gab(a[3], 4.2, 2., 0); [a[0].win(x, 1., 1.7, 1.7, W_A, l and 1) for x in (2., 5., 8.)]
    b.cyl(21.5, 1.5, .55, .42, 5., 15.5, 10 if not l else 5, PAINT, (.62, .60, .56, 1))
# ---------------------------------------------------------------- street things
def tea_stall(b, l):
    b.box(-2.1, 2.1, -.8, .16, -1.3, 1.5, STONE, (.9, .9, .86, 1)); w = walls(b, -1.9, 1.9, -.4, 1.4); [w[i].q(0, .16, w[i].w, 2.5, TIMBER, (.9, .85, .8, 1)) for i in (1, 2, 3)]; w[0].q(0, .16, 3.8, 2.5, S_TEA, W1, 4, 0, True); sign(b, w[0], .1, 3.7, 2.62, 3.5, 3, .35, l)
    b.f([V(-2.3, 2.85, 1.8), V(2.3, 2.85, 1.8), V(2.3, 2.45, -1.9), V(-2.3, 2.45, -1.9)], CORR, W1, -1, out=UP); b.f([V(-2.3, 2.83, 1.8), V(2.3, 2.83, 1.8), V(2.3, 2.43, -1.9), V(-2.3, 2.43, -1.9)], TIMBER, (.6, .55, .5, 1), out=-UP); [b.box(x - .05, x + .05, .1, 2.5, -1.75, -1.65, BEAM, WD, skip="tb") for x in (-2.1, 2.1)]
    if l: return
    for x, z in ((-1.2, -2.3), (1.3, -2.2)):      # benches
        b.box(x - .8, x + .8, .40, .46, z - .16, z + .16, BEAM, (.95, .8, .65, 1), skip=""); [b.box(x + q - .04, x + q + .04, -.3, .40, z - .12, z + .12, BEAM, WD) for q in (-.65, .65)]
    b.cyl(2.5, -.9, .16, .16, 0, .72, 8, PAINT, (.76, .20, .16, 1)); b.box(-2.75, -2.25, 0, .3, -1., -.5, PLANK, (1.2, 1.1, 1., 1)); lantern(b, 1.2, 1.95, -1.6, .9)
def bus_shelter(b, l):
    b.box(-3.2, 3.2, -.5, .14, -1.1, 1.2, WHITE, CON); w = walls(b, -3., 3., .9, 1.1); w[0].q(0, .1, 6, 2.7, WHITE, W1, 1); w[2].q(0, .1, 6, 2.7, WHITE, mul(W1, .9), 1)
    for x in (-3., 3.): b.f([V(x, .1, -.5), V(x, 2.55, -.5), V(x, 2.7, 1.1), V(x, .1, 1.1)], WHITE, mul(W1, .85), 1, out=(x, 0, 0)); b.f([V(x, .1, -.5), V(x, 2.55, -.5), V(x, 2.7, 1.1), V(x, .1, 1.1)], WHITE, mul(W1, .75), 1, out=(-x, 0, 0))
    b.box(-3.4, 3.4, 2.62, 2.78, -1.3, 1.3, WHITE, CON, skip=""); f = Wall(b, (3.2, -1.3), (-3.2, -1.3)); sign(b, f, 1.4, 5., 2.78, 3.66, 0, .06, l); w[0].q(3.9, .95, 5.2, 2.25, TIMES, W1, 0, .03, True)
    if not l: b.box(-2.7, 1., .5, .58, .35, .85, WHITE, (.7, .69, .66, 1), skip=""); [b.box(x - .1, x + .1, .1, .5, .4, .8, WHITE, CON) for x in (-2.4, -.9, .7)]
def clock_tower(b, l):
    b.box(-3., 3., -1.5, .35, -3., 3., STONE); b.box(-2.4, 2.4, .35, .7, -2.4, 2.4, STONE, (1.1, 1.1, 1.05, 1)); c = (.98, .93, .84, 1); R_ = (.70, .32, .26, 1)
    for y0, y1, r in ((.7, 4.6, 1.75), (4.6, 9.0, 1.5), (9.0, 11.6, 1.7)):
        for q in walls(b, -r, r, -r, r):
            q.q(0, y0, q.w, y1, WHITE, mul(c, .92), c1=c)
            if y0 == .7: q.q(q.w / 2 - .6, .7, q.w / 2 + .6, 3.2, DOOR, (.36, .50, .46, 1), 0, .03, True)
            if 4 < y0 < 9 and l < 2: q.win(q.w / 2, 5.6, 1.1, 1.9, W_A, l, None)
            if y0 == 9.: q.q(q.w / 2 - 1.15, 9.15, q.w / 2 + 1.15, 11.45, CLOCK, W1, 0, .05, True)
            if l < 2: q.bx(-.18, y1 - .22, q.w + .18, y1 + .06, 0, .2, WHITE, R_, bot=True); [q.bx(x - .02 if x else -.03, y0, x + .3, y1 - .22, 0, .07, WHITE, R_) for x in (0, q.w - .28)]
    for s in range(4):      # open belfry
        a = s * np.pi / 2 + np.pi / 4; x, z = 1.75 * np.cos(a), 1.75 * np.sin(a); b.box(x - .16, x + .16, 11.6, 13.4, z - .16, z + .16, WHITE, c, skip="tb")
    b.box(-1.65, 1.65, 13.4, 13.65, -1.65, 1.65, WHITE, R_, skip=""); b.cyl(0, 0, 2.2, 0., 13.65, 16.2, 4 if l else 8, CORR, (.66, .28, .22, 1), top=False, ph=.785 if l else .3927)
    if not l: b.cyl(0, 0, .5, .3, 12.3, 12.9, 8, PAINT, (.55, .42, .18, 1)); b.beam((0, 16., 0), (0, 17.2, 0), .06, .06, PAINT, (.8, .66, .3, 1))
def bandstand(b, l):
    n = 8 if l < 2 else 4; b.cyl(0, 0, 3.6, 3.5, -1.5, .7, n, STONE, (.95, .95, .9, 1)); R_ = 3.15
    for i in range(n): a = i / n * 2 * np.pi; b.box(R_ * np.cos(a) - .07, R_ * np.cos(a) + .07, .7, 3.5, R_ * np.sin(a) - .07, R_ * np.sin(a) + .07, PAINT, (.94, .94, .92, 1), skip="tb"); a2 = a + 2 * np.pi / n; (rail(b, l, (R_ * np.cos(a), R_ * np.sin(a)), (R_ * np.cos(a2), R_ * np.sin(a2)), .7, (.22, .44, .38, 1)) if i != 6 else None)
    b.cyl(0, 0, 4., 1.1, 3.4, 4.7, n, CORR, (.30, .50, .42, 1), top=False); b.cyl(0, 0, 1.1, 0., 4.7, 6., n, CORR, (.30, .50, .42, 1), top=False)
    if l < 2: b.f([V(3.9 * np.cos(q), 3.42, 3.9 * np.sin(q)) for q in np.arange(n) / n * 2 * np.pi], TIMBER, (.7, .65, .6, 1), out=-UP)
def fruit_cart(b, l):
    b.box(-1.0, 1.0, .62, .74, -.55, .55, PLANK, (1.2, 1.1, 1., 1), skip="")
    for x in (-.62, .62):
        for z in (-.5, .5): b.cyl(0, 0, .01, .01, 0, .01, 3, PAINT) if 0 else b.box(x - .28, x + .28, 0., .56, z - .03, z + .03, PAINT, (.16, .15, .14, 1))
    r = np.random.RandomState(2)
    for i, c in enumerate(((.95, .52, .14, 1), (.86, .22, .16, 1), (.96, .80, .24, 1), (.42, .62, .22, 1))): x = -.75 + i * .5; b.f([V(x - .24, .76, -.5), V(x - .2, 1.02, .1), V(x + .2, 1.02, .1), V(x + .24, .76, -.5)], PAINT, [mul(c, .7), c, c, mul(c, .7)], out=(0, 1, -1)); b.f([V(x - .24, .76, .5), V(x - .2, 1.02, .1), V(x + .2, 1.02, .1), V(x + .24, .76, .5)], PAINT, [mul(c, .7), c, c, mul(c, .7)], out=(0, 1, 1))
    b.box(-.025, .025, .7, 2.35, .28, .33, PAINT, (.5, .5, .5, 1), skip="tb"); b.cyl(0, .3, 1.35, 0., 2.05, 2.55, 8 if not l else 5, AWN, W1, top=False)
def parapet(b, l):      # 3 m along x: a painted block and a gap. The road side is -Z
    m = mul(W1, 1.0); x0, x1 = -1.15, 1.15; f = Wall(b, (x1, -.2), (x0, -.2)); k = Wall(b, (x0, .2), (x1, .2)); uv = [(0, 1), (0, 0), (1, 0), (1, 1)]
    for w in (f, k) if not l else (f,): b.f([w.P(0, -.7), w.P(0, .72), w.P(2.3, .72), w.P(2.3, -.7)], KERB, [mul(m, .55), m, m, mul(m, .55)], uv=uv, out=w.n)
    b.f([V(x0, .72, -.2), V(x0, .72, .2), V(x1, .72, .2), V(x1, .72, -.2)], KERB, mul(m, 1.05), uv=[(0, 0), (0, .3), (1, .3), (1, 0)], out=UP)
    if not l: [b.f([V(x, -.7, -.2), V(x, .72, -.2), V(x, .72, .2), V(x, -.7, .2)], PAINT, (.80, .79, .75, 1), out=(x, 0, 0)) for x in (x0, x1)]
def milestone(b, l):
    b.box(-.24, .24, -.3, .55, -.1, .1, PAINT, (.95, .95, .92, 1)); b.cyl(0, 0, .01, .01, 0, .01, 3, PAINT) if 0 else None; p = [V(.24 * np.cos(a), .55 + .24 * np.sin(a), 0) for a in np.linspace(0, np.pi, 6 if not l else 4)]; Y = (.96, .78, .18, 1)
    for s in (-.1, .1): b.f([q + V(0, 0, s) for q in p], PAINT, Y, out=(0, 0, s))
    for a, c in zip(p[:-1], p[1:]): b.f([a + V(0, 0, -.1), a + V(0, 0, .1), c + V(0, 0, .1), c + V(0, 0, -.1)], PAINT, Y, out=(a + c) / 2 - V(0, .55, 0))
def bend_sign(b, l):      # yellow board with a hairpin arrow
    [b.box(x - .04, x + .04, -.4, 2.3, -.04, .04, PAINT, (.55, .55, .55, 1), skip="tb") for x in (-.42, .42)]; b.box(-.6, .6, 1.2, 2.4, -.07, -.04, PAINT, (.96, .76, .12, 1), skip="")
    f = lambda q, w: [b.f([V(-(x0 + dx), y0 + dy, -.075), V(-(x0 - dx), y0 - dy, -.075), V(-(x1 - dx), y1 - dy, -.075), V(-(x1 + dx), y1 + dy, -.075)], PAINT, (.08, .08, .08, 1), out=(0, 0, -1)) for (x0, y0), (x1, y1) in zip(q[:-1], q[1:]) for dx, dy in [((y1 - y0) / np.hypot(x1 - x0, y1 - y0) * w, -(x1 - x0) / np.hypot(x1 - x0, y1 - y0) * w)]]
    f([(-.28, 1.35), (-.28, 1.9), (-.14, 2.14), (.10, 2.14), (.24, 1.9), (.24, 1.62)], .06); b.f([V(-.04, 1.64, -.075), V(-.44, 1.64, -.075), V(-.24, 1.40, -.075)], PAINT, (.08, .08, .08, 1), out=(0, 0, -1))
def pole(b, l):      # wooden power pole with a street lamp
    b.cyl(0, 0, .13, .09, -.5, 7.6, 6 if not l else 3, BEAM, (.8, .74, .66, 1)); b.beam((-.8, 6.9, 0), (.8, 6.9, 0), .09, .09, BEAM, WD); b.beam((0, 5.6, 0), (0, 6.0, -1.3), .05, .05, PAINT, (.4, .42, .44, 1)); b.box(-.14, .14, 5.88, 6., -1.75, -1.2, PAINT, (1., .82, .52, 1), 2, skip="t"); b.box(-.17, .17, 6., 6.08, -1.8, -1.15, PAINT, (.4, .42, .44, 1))
    if not l: [b.cyl(x, 0, .05, .03, 6.94, 7.1, 5, PAINT, (.9, .9, .88, 1)) for x in (-.7, -.3, .3, .7)]
def bunting(b, l):      # flags across a 13 m street, along x
    C = ((.86, .24, .18, 1), (.96, .74, .20, 1), (.18, .52, .62, 1), (.24, .56, .32, 1), (.94, .92, .88, 1)); n = 22
    for i in range(n):
        x0, x1 = -6.6 + i * .6, -6.6 + (i + .7) * .6; y = lambda x: 5.2 + .9 * (x / 6.6) ** 2; p = [V(x0, y(x0), 0), V(x1, y(x1), 0), V((x0 + x1) / 2, y((x0 + x1) / 2) - .42, 0)]; b.f(p, PAINT, C[i % 5], out=(0, 0, -1)); b.f(p, PAINT, mul(C[i % 5], .8), out=(0, 0, 1))
def tea_row(b, l):      # 3.2 m of a clipped hedge along x: a rounded, uneven table on dark sides
    n = 4 if not l else 1; r = np.random.RandomState(7); xs = np.linspace(-1.6, 1.6, n + 1); T_, M_, S_ = (1.20, 1.20, 1.02, 1), (.92, .96, .80, 1), (.32, .38, .32, 1)
    if l: P_ = [[(-.84, -.35), (-.45, .82), (.45, .82), (.84, -.35)]] * 2; N_ = [nz(V(0, .35, -1)), nz(V(0, 1, -.5)), nz(V(0, 1, .5)), nz(V(0, .35, 1))]; K = [S_, T_, T_, S_]
    else:
        P_ = []; N_ = [nz(V(0, .2, -1)), nz(V(0, .7, -1)), nz(V(0, 1, -.25)), nz(V(0, 1, .25)), nz(V(0, .7, 1)), nz(V(0, .2, 1))]; K = [S_, M_, T_, T_, M_, S_]
        for i in range(n + 1): u = (lambda a: r.uniform(-a, a)) if 0 < i < n else (lambda a: 0.); e = u(.10); h = .84 + u(.10); P_.append([(-.80 + e, -.35), (-.84 + e + u(.07), .46 + u(.10)), (-.40 + e, h), (.40 + e, h + u(.05)), (.84 + e + u(.07), .46 + u(.10)), (.80 + e, -.35)])
    for i in range(n):
        A, C = P_[i], P_[i + 1]
        for j in range(len(A) - 1): m = (len(A) - 2) / 2.; b.f([V(xs[i], A[j][1], A[j][0]), V(xs[i + 1], C[j][1], C[j][0]), V(xs[i + 1], C[j + 1][1], C[j + 1][0]), V(xs[i], A[j + 1][1], A[j + 1][0])], LEAF, [K[j], K[j], K[j + 1], K[j + 1]], uv=[(xs[i] / 1.5, j * .45), (xs[i + 1] / 1.5, j * .45), (xs[i + 1] / 1.5, j * .45 + .45), (xs[i] / 1.5, j * .45 + .45)], nrm=np.array([N_[j], N_[j], N_[j + 1], N_[j + 1]]), out=(0, 1, (j - m) * 2))
def bx(w, h, d, y=0., z=0., x=0.): return dict(type="box", pos=[x, y + h / 2, z], size=[w, h, d])
P = dict(shop_a=(shop_a, [bx(8, 4.4, 6, 0, 3)]), shop_b=(shop_b, [bx(8, 7, 7, 0, 3.5)]), shop_c=(shop_c, [bx(9, 9.6, 8, 0, 4)]), shop_d=(shop_d, [bx(6.4, 6.6, 7, 0, 3.5)]), shop_e=(shop_e, [bx(8.4, 7, 7, 0, 3.5)]), shop_f=(shop_f, [bx(6.8, 7, 7, 0, 3.5)]), hotel=(hotel, [bx(12.4, 9.6, 9, 0, 4.5)]), lodge=(lodge, [bx(10.8, 9.6, 8, 0, 4)]),
         house_a=(house_a, [bx(9.2, 4.5, 8.1, 0, -.85)]), house_b=(house_b, [bx(7.2, 4, 7.3, 0, -.85)]), house_c=(house_c, [bx(8.4, 7, 8.5, 0, -.85)]), bungalow=(bungalow, [bx(14.8, 5.5, 10.4, 0, -1.)]), factory=(factory, [bx(34, 11, 12), bx(10, 5, 9, 0, .5, 22.)]),
         tea_stall=(tea_stall, [bx(4.2, 2.8, 3.2)]), bus_shelter=(bus_shelter, [bx(6.4, 2.8, .4, 0, 1.)]), clock_tower=(clock_tower, [bx(6, .7, 6), bx(3.5, 14, 3.5)]), bandstand=(bandstand, [dict(type="cylinder", pos=[0, .9, 0], radius=3.5, height=1.8)]), fruit_cart=(fruit_cart, [bx(2., 1., 1.2)]),
         parapet=(parapet, [bx(3.02, .95, .36, -.2)]), milestone=(milestone, []), bend_sign=(bend_sign, [bx(.9, 2.3, .15)]), pole=(pole, [dict(type="cylinder", pos=[0, 3.5, 0], radius=.15, height=7)]), bunting=(bunting, []), tea_row=(tea_row, []))
if __name__ == "__main__":
    assert KIT.endswith("kit_hills"), KIT
    o = Out(); D = {}; R_ = "res://worlds/kit_hills/mesh/"
    for n, (f, col) in P.items():
        T = []; L = []; v = None
        for l in range(3):
            b = N(); f(b, l); t = b.tris()
            if l and t >= T[-1] * .75: continue
            T.append(o.mesh("%s_%d" % (n, len(T)), [("hills", b)])); L.append(R_ + "%s_%d.res" % (n, len(L))); v = b.out()[0] if v is None else v
        lo, hi = v.min(0), v.max(0); D[n] = dict(lods=L, tris=T, colliders=col, bounds=[[round(float(q), 2) for q in lo], [round(float(q), 2) for q in hi]]); print("%-12s %-18s %s" % (n, T, D[n]['bounds']))
    o.close(); json.dump(dict(version=1, front="-Z", materials=dict(hills="res://worlds/kit_hills/hills.tres"), pieces=D), open(os.path.join(KIT, "kit.json"), "w"), indent=1)
