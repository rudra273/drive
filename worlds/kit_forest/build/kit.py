"""Forest kit: raw/kit.bin and kit.json. Every piece is fn(b, lod); front -Z, origin on the ground. Mesh helpers and textures come from the nature kit (nlib.py, village.tres).
Run with Blender's Python (numpy)."""
import sys, os; sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__)); KIT = os.path.dirname(HERE); sys.path.insert(0, os.path.join(KIT, "..", "kit_nature", "build"))
import nlib, kitlib, json; from nlib import *
HERE = os.path.dirname(os.path.abspath(__file__)); KIT = os.path.dirname(HERE)      # again: the star import brings the nature kit's own paths
kitlib.RAW = os.path.join(HERE, "raw"); os.makedirs(kitlib.RAW, exist_ok=True)
BARK = (.62, .52, .42, 1); CUT = (1.25, 1.05, .78, 1); MOSS = (.55, .80, .28, 1); GREY = (.72, .70, .66, 1); DARK = (.42, .36, .30, 1); PL = (.86, .76, .62, 1)
def trunk(b, p, q, r0, r1, n, c=BARK, moss=0., ends=True, wob=0., seg=1, seed=0):
    """a lying or leaning log from p to q. moss: how far the upper side is green"""
    p, q = V(*p), V(*q); d = nz(q - p); s = nz(np.cross(d, UP)) if abs(d[1]) < .95 else V(1, 0, 0); u = np.cross(s, d); L = np.linalg.norm(q - p); rs = np.random.RandomState(seed); R = [p + (q - p) * i / seg + (rs.uniform(-wob, wob, 3) if 0 < i < seg else 0) for i in range(seg + 1)]
    rad = [r0 + (r1 - r0) * i / seg for i in range(seg + 1)]; an = np.arange(n + 1) / n * 2 * np.pi; o = [s * np.cos(a) + u * np.sin(a) for a in an]
    for i in range(seg):
        for j in range(n):
            P = [R[i] + o[j] * rad[i], R[i + 1] + o[j] * rad[i + 1], R[i + 1] + o[j + 1] * rad[i + 1], R[i] + o[j + 1] * rad[i]]; k = [np.clip((o[a][1] * 1.4 - .1 + .5 * (moss - .5)) * 2, 0, 1) * (moss > 0) for a in (j, j, j + 1, j + 1)]; C = [np.array(c) * (.62 + .38 * (o[a][1] * .5 + .5)) * (1 - t) + np.array(MOSS) * t for t, a in zip(k, (j, j, j + 1, j + 1))]
            for q_ in C: q_[3] = 1
            b.f(P, BEAM, C, uv=[(i * L / seg / 1.3, j / n * 2), ((i + 1) * L / seg / 1.3, j / n * 2), ((i + 1) * L / seg / 1.3, (j + 1) / n * 2), (i * L / seg / 1.3, (j + 1) / n * 2)], nrm=np.array([o[j], o[j], o[j + 1], o[j + 1]]), out=o[j] + o[j + 1])
    if ends: [b.f([c0 + x * r for x in o[:-1]], BEAM, CUT, out=g) for c0, r, g in ((R[0], r0, -d), (R[-1], r1, d))]
def log(b, l):      # 9 m fallen trunk with stubs of branches and a root plate
    n = (8, 5, 3)[l]; trunk(b, (-4.6, .34, 0), (4.4, .30, .2), .42, .24, n, moss=.75, wob=.05, seg=(3, 1, 1)[l], ends=l < 2, seed=1)
    if l > 1: return
    for x, a, h in ((-1.2, .7, .9), (.9, -.8, 1.1), (2.6, .5, .8)): trunk(b, (x, .5, 0), (x + .35, .5 + h, a), .08, .03, 4 if not l else 3, ends=False)
    if not l:
        for a in np.linspace(.2, 2.9, 7): trunk(b, (-4.5, .4, 0), (-5.0, .4 + 1.05 * np.sin(a), 1.05 * np.cos(a)), .13, .03, 4, DARK, ends=False)
def log_short(b, l): trunk(b, (-1.9, .24, 0), (1.9, .26, 0), .30, .27, (8, 5)[min(l, 1)], moss=.6)
def stump(b, l):
    n = 8 if not l else 5; b.cyl(0, 0, .52, .38, -.15, .55, n, BEAM, MOSS, c1=BARK); b.cyl(0, 0, .36, .36, .54, .57, n, BEAM, CUT)
    if not l: [trunk(b, (.3 * np.cos(a), .12, .3 * np.sin(a)), (.95 * np.cos(a), -.1, .95 * np.sin(a)), .14, .05, 4, MOSS, ends=False) for a in (.4, 1.9, 3.3, 4.9)]
def pile(b, l, n, rows, L):
    r = .27; rs = np.random.RandomState(3); y = r
    for i in range(rows):
        for j in range(n - i): x = (j - (n - i - 1) / 2) * r * 2.04; z = rs.uniform(-.22, .22); trunk(b, (x, y, -L / 2 + z), (x, y, L / 2 + z), r * rs.uniform(.92, 1.02), r * rs.uniform(.84, .98), (7, 5, 3)[l], mul(BARK, rs.uniform(.85, 1.2)))
        y += r * 1.76
    if l < 2: [b.box(s * (n * r + .12) - .06, s * (n * r + .12) + .06, -.1, 1.7, z - .06, z + .06, BEAM, DARK) for s in (-1, 1) for z in (-L * .3, L * .3)]
def log_pile(b, l):
    if l < 2: pile(b, l, 7, 4 if not l else 4, 6.)
    else: b.f([V(-1.9, 0, -3), V(-1.0, 1.75, -3), V(1.0, 1.75, -3), V(1.9, 0, -3)], BEAM, CUT, out=(0, 0, -1)); b.f([V(-1.9, 0, 3), V(-1.0, 1.75, 3), V(1.0, 1.75, 3), V(1.9, 0, 3)], BEAM, CUT, out=(0, 0, 1)); [b.f([V(s * 1.9, 0, -3), V(s * 1.0, 1.75, -3), V(s * 1.0, 1.75, 3), V(s * 1.9, 0, 3)], BEAM, BARK, out=(s, .5, 0)) for s in (-1, 1)]; b.f([V(-1, 1.75, -3), V(1, 1.75, -3), V(1, 1.75, 3), V(-1, 1.75, 3)], BEAM, BARK, out=UP)
def cabin_(b, l, hw, d, h, rise, porch, win):
    b.box(-hw - .15, hw + .15, -1.6, .06, -d - .15 - porch, d + .15, RUBBLE, (.80, .78, .72, 1), ao=.6); W = walls(b, -hw, hw, -d, d)
    for i, w in enumerate(W):
        w.wall(0, .06, w.w, h, LOG, (.92, .80, .64, 1), l)
        if i % 2: gable(w, h, rise, BOARD, (.80, .68, .52, 1))
        if not l:
            for x in (0, w.w):
                for k in range(int(h / .5)): b.box(*sorted((w.P(x, 0)[0] - .16, w.P(x, 0)[0] + .16)), .1 + k * .5, .40 + k * .5, w.P(x, 0)[2] - .16, w.P(x, 0)[2] + .16, BEAM, (.74, .62, .48, 1), skip="b") if i in (0, 2) else None
    n = max(2, int(hw / 1.4)); x_ = [(i + .5) * 2 * hw / n for i in range(n)]
    for i, x in enumerate(x_):
        if i == n // 2: W[0].door(x, 1.05, 2.1, PLANK, l, (.70, .80, .62, 1))
        else: W[0].win(x, 1.0, 1.15, 1.15, win, l, (BEAM, (.95, .92, .84, 1)))
        W[2].win(x, 1.0, 1.1, 1.1, win, l, None)
    [W[i].win(d, 1.0, 1.1, 1.1, win, l, None) for i in (1, 3)]
    roof(b, l, -hw, hw, -d, d, h, rise, SLATE, "x", .55, .6, .14, (.52, .62, .44, 1), trim=(BEAM, (.62, .52, .40, 1)))
    if porch:
        y0 = h + .1; y1 = h - .45; P = [V(-hw - .3, y0, -d), V(hw + .3, y0, -d), V(hw + .3, y1, -d - porch - .3), V(-hw - .3, y1, -d - porch - .3)]; b.f(P, SLATE, (.50, .60, .42, 1), out=UP)
        if l < 2: b.f(P, TIMBER, (.55, .48, .40, 1), out=-UP); [b.box(x - .09, x + .09, 0, y1 + .05, -d - porch - .05, -d - porch + .13, BEAM, PL, skip="tb") for x in np.linspace(-hw + .1, hw - .1, 4 if not l else 2)]
        if not l: [b.beam((x0, .95, -d - porch + .04), (x1, .95, -d - porch + .04), .08, .08, BEAM, PL) for x0, x1 in ((-hw + .1, -hw * .33), (hw * .33, hw - .1))]
    chimney(b, l, hw * .5, d * .35, h, h + rise + 1.0, RUBBLE, .9, .7, (.86, .84, .78, 1), 0)
def cabin(b, l): cabin_(b, l, 3.9, 2.7, 2.7, 2.0, 1.9, W_COT)
def lodge(b, l):
    cabin_(b, l, 7.2, 3.6, 3.1, 2.9, 2.4, W_COT)
    if l < 2: b.cyl(-6.6, -7.2, .07, .05, 0, 7.5, 6, PAINT, (.8, .8, .78, 1)); b.f([V(-6.55, 6.2, -7.2), V(-6.55, 7.3, -7.2), V(-4.9, 7.1, -7.0), V(-4.9, 6.0, -7.0)], PAINT, (.20, .46, .24, 1), out=(0, 0, -1)); b.f([V(-6.55, 6.2, -7.2), V(-6.55, 7.3, -7.2), V(-4.9, 7.1, -7.0), V(-4.9, 6.0, -7.0)], PAINT, (.18, .42, .22, 1), out=(0, 0, 1))
def tower(b, l):      # ranger lookout, 11 m
    H = 8.; s0, s1 = 2.1, 1.6
    for x in (-1, 1):
        for z in (-1, 1): b.beam((x * s0, -.4, z * s0), (x * s1, H, z * s1), .22, .22, BEAM, PL, caps=False)
    if l < 2:
        for y0, y1 in ((.3, 2.9), (2.9, 5.5), (5.5, 7.9)) if not l else ((.3, 7.9),):
            a, c = [s0 + (s1 - s0) * y / H for y in (y0, y1)]
            for i in range(4): R = [(-1, -1), (1, -1), (1, 1), (-1, 1)]; p, q = R[i], R[(i + 1) % 4]; b.beam((p[0] * a, y0, p[1] * a), (q[0] * c, y1, q[1] * c), .10, .10, BEAM, DARK, caps=False); b.beam((p[0] * c, y1, p[1] * c), (q[0] * c, y1, q[1] * c), .10, .10, BEAM, DARK, caps=False)
    b.box(-2.5, 2.5, H, H + .16, -2.5, 2.5, TIMBER, PL, skip="")
    for w in walls(b, -1.7, 1.7, -1.7, 1.7): w.q(0, H + .16, w.w, H + 1.1, BOARD, (.80, .70, .54, 1)); w.q(0, H + 1.1, w.w, H + 2.1, W_COT, W1, 3, 0, True); w.q(0, H + 2.1, w.w, H + 2.5, BOARD, (.80, .70, .54, 1))
    for w in walls(b, -2.4, 2.4, -2.4, 2.4):
        if l < 2: b.beam(w.P(0, H + 1.1), w.P(w.w, H + 1.1), .08, .08, BEAM, PL, caps=False)
        if not l: [b.beam(w.P(x, H + .1), w.P(x, H + 1.1), .06, .06, BEAM, PL, caps=False) for x in np.linspace(0, w.w, 5)[:-1]]
    t = V(0, H + 4.0, 0); R = [V(-2.5, H + 2.45, -2.5), V(2.5, H + 2.45, -2.5), V(2.5, H + 2.45, 2.5), V(-2.5, H + 2.45, 2.5)]
    for i in range(4): b.f([R[i], R[(i + 1) % 4], t], SLATE, (.52, .62, .44, 1), out=R[i] + R[(i + 1) % 4] + UP * 3 - V(0, 2 * H + 4.9, 0)); b.f([R[i], R[(i + 1) % 4], t], TIMBER, DARK, out=-UP) if l < 2 else None
def saw_shed(b, l):      # open timber hall 18 x 9 m with a log deck and a stack of boards
    hw, d, h = 9., 4.5, 4.2
    for x in np.linspace(-hw, hw, 5 if l < 2 else 2): [b.box(x - .14, x + .14, -1., h, z - .14, z + .14, BEAM, PL, skip="tb") for z in (-d, d)]
    w = walls(b, -hw, hw, -d, d); w[2].wall(0, -.6, w[2].w, h, BOARD, (.82, .70, .54, 1), l); w[2].q(0, -.6, w[2].w, h, BOARD, (.5, .43, .34, 1), d=-.05) if l > 1 else b.f([V(-hw, -.6, d - .06), V(-hw, h, d - .06), V(hw, h, d - .06), V(hw, -.6, d - .06)], BOARD, (.52, .45, .35, 1), out=(0, 0, -1))
    roof(b, l, -hw, hw, -d, d, h, 2.3, CORR, "x", .7, .6, .08, (.70, .74, .70, 1), trim=(BEAM, PL)); [gable(w[i], h, 2.3, BOARD, (.80, .68, .52, 1)) for i in (1, 3)]
    b.box(-5.5, 5.5, .0, .9, -1.2, .2, TIMBER, PL)
    if l < 2: trunk(b, (-5.2, 1.2, -.5), (.6, 1.2, -.5), .32, .30, 7 if not l else 5); b.box(1., 1.25, .2, 2.4, -1.0, .1, PAINT, (.72, .30, .16, 1)); [b.box(5.8, 8.4, .1 + i * .32, .36 + i * .32, 1.0, 3.6, TIMBER, (1.15, 1.0, .74, 1)) for i in range(5 if not l else 1)]
def boards(b, l):      # sawn boards, stacked
    n = 5 if not l else 1; H = 1.7
    for i in range(n): b.box(-1.2, 1.2, .08 + i * H / n, .02 + (i + .86) * H / n if n > 1 else H, -2.4, 2.4, TIMBER, mul((1.15, 1.0, .74, 1), 1 - .05 * (i % 2)))
def tent(b, l, c=W1):      # ridge tent, 2.4 m; colour per instance comes from the world
    A = [V(-1.15, 0, -1.4), V(-.95, .55, -1.35), V(0, 1.55, -1.3)]; Q = [V(1, 1, -1) * p for p in A]
    for s in (-1, 1): S = V(-s, 1, 1); [b.f([A[i] * S, A[i + 1] * S, Q[i + 1] * S, Q[i] * S], PAINT, mul(W1, (.72, .95)[i]), out=(s, .5, 0)) for i in (0, 1)]
    for z, o in ((-1.3, -1), (1.3, 1)): b.f([V(-1.15, 0, z), V(-.95, .55, z), V(0, 1.55, z), V(.95, .55, z), V(1.15, 0, z)], PAINT, mul(W1, .60), out=(0, 0, o))
    if not l: b.f([V(-.42, 0, -1.33), V(0, 1.25, -1.33), V(.42, 0, -1.33)], PAINT, (.12, .12, .13, 1), out=(0, 0, -1))
def picnic(b, l):
    b.box(-.95, .95, .72, .79, -.42, .42, TIMBER, PL, skip=""); [b.box(-.95, .95, .42, .48, z - .15, z + .15, TIMBER, PL, skip="") for z in (-.82, .82)]
    if not l: [b.beam((x, 0, s * .78), (x, .74, -s * .25), .09, .06, BEAM, DARK, caps=False) for x in (-.65, .65) for s in (-1, 1)]; [b.beam((x, .42, -.9), (x, .42, .9), .08, .06, BEAM, DARK, caps=False) for x in (-.65, .65)]
def campfire(b, l):
    n = 9 if not l else 5; [b.cyl(.62 * np.cos(a), .62 * np.sin(a), .17, .08, -.05, .20, 5, RUBBLE, (.62, .60, .56, 1)) for a in np.arange(n) / n * 6.283]
    b.cyl(0, 0, .5, .5, 0, .04, 7, PAINT, (.10, .09, .08, 1)); [trunk(b, (.42 * np.cos(a), .06, .42 * np.sin(a)), (-.05 * np.cos(a), .48, -.05 * np.sin(a)), .06, .05, 4, DARK, ends=False) for a in (.3, 1.7, 3.1, 4.6)]
    if not l: [trunk(b, (s * 1.9, .2, -.9), (s * 1.9, .2, .9), .2, .2, 7, moss=.3) for s in (-1, 1)]
def bridge(b, l):      # 3 m of a timber bridge along z, 6.4 m wide. y = 0 is the road plane, the planks lie just above it
    W = 3.38; n = 10 if not l else 1; rs = np.random.RandomState(5)
    if not l:
        for i in range(n): z = -1.5 + (i + .5) * 3 / n; c = mul(PL, rs.uniform(.82, 1.12)); b.box(-W, W, -.06, .03, z - .14, z + .14, TIMBER, c, skip="b", rot=True)
    else: b.f([V(-W, .03, -1.5), V(-W, .03, 1.5), V(W, .03, 1.5), V(W, .03, -1.5)], TIMBER, PL, out=UP)
    for s in (-1, 1):
        b.box(s * W - .12, s * W + .12, .03, .28, -1.5, 1.5, BEAM, mul(PL, .9), skip="fk"); b.beam((s * W, 1.02, -1.5), (s * W, 1.02, 1.5), .16, .14, BEAM, PL, caps=False); b.beam((s * (W - .7), -.35, -1.5), (s * (W - .7), -.35, 1.5), .3, .5, BEAM, DARK, caps=False)
        if l < 2: b.box(s * W - .08, s * W + .08, -.5, 1.0, -.08, .08, BEAM, PL, skip="b"); b.beam((s * W, .62, -1.5), (s * W, .62, 1.5), .08, .12, BEAM, PL, caps=False)
        if not l: b.beam((s * (W + .7), -.5, 0), (s * (W + .06), .7, 0), .1, .1, BEAM, DARK, caps=False)
    if l < 2: b.box(-W - .75, W + .75, -.72, -.46, -.13, .13, BEAM, DARK, skip="")
def trestle(b, l):      # legs under the bridge, 6 m tall below the road plane: the ground hides the rest
    for x in (-2.3, 0, 2.3) if not l else (-2.3, 2.3): trunk(b, (x * 1.35, -7, 0), (x, -.7, 0), .2, .17, 6 if not l else 4, DARK, ends=False)
    if not l: b.beam((-2.7, -3.2, .2), (2.4, -.9, .2), .2, .1, BEAM, DARK); b.beam((2.7, -3.2, -.2), (-2.4, -.9, -.2), .2, .1, BEAM, DARK)
def trail_post(b, l):      # a post with a yellow band and an arrow board
    b.box(-.07, .07, -.2, 1.35, -.07, .07, BEAM, PL); b.box(-.08, .08, 1.02, 1.16, -.08, .08, PAINT, (.95, .72, .12, 1), skip="tb")
    if not l: P = [V(-.35, .72, -.09), V(-.35, .94, -.09), V(.28, .94, -.09), V(.42, .83, -.09), V(.28, .72, -.09)]; b.f(P, TIMBER, (1.1, .98, .74, 1), out=(0, 0, -1)); b.f(P, TIMBER, (.7, .6, .46, 1), out=(0, 0, 1))
def bx(w, h, d, y=0., z=0., x=0.): return dict(type="box", pos=[x, y + h / 2, z], size=[w, h, d])
P = dict(log=(log, [bx(9, .72, .7)]), log_short=(log_short, [bx(3.8, .52, .55)]), stump=(stump, [bx(.75, .55, .75)]), log_pile=(log_pile, [bx(3.4, 1.7, 6)]), cabin=(cabin, [bx(7.8, 4, 5.4), bx(7.8, .1, 7.3, -.04, -.95)]), lodge=(lodge, [bx(14.4, 4.6, 7.2), bx(14.4, .1, 9.6, -.04, -1.2)]), tower=(tower, [bx(4.2, 11, 4.2)]),
         saw_shed=(saw_shed, [bx(18, 4.5, .3, 0, 4.5), bx(11, 1.4, 1.5, 0, -.5), bx(2.8, 1.7, 2.8, 0, 2.3, 7.1)] + [bx(.3, 4.2, .3, 0, z, x) for x in (-9, -4.5, 0, 4.5, 9) for z in (-4.5, 4.5)]), boards=(boards, [bx(2.4, 1.7, 4.8)]), tent=(tent, [bx(2., 1.3, 2.6)]), picnic=(picnic, [bx(1.9, .8, 1.9)]), campfire=(campfire, []),
         bridge=(bridge, []), trestle=(trestle, []), trail_post=(trail_post, []))
if __name__ == "__main__":
    assert KIT.endswith("kit_forest") and kitlib.RAW.endswith("kit_forest/build/raw"), KIT
    o = Out(); D = {}; R_ = "res://worlds/kit_forest/mesh/"
    for n, (f, col) in P.items():
        T = []; L = []; v = None
        for l in range(3):
            b = N()
            try: f(b, l)
            except IndexError: continue
            t = b.tris()
            if l and t >= T[-1] * .75: continue
            T.append(o.mesh("%s_%d" % (n, len(T)), [("village", b)])); L.append(R_ + "%s_%d.res" % (n, len(L))); v = b.out()[0] if v is None else v
        lo, hi = v.min(0), v.max(0); D[n] = dict(lods=L, tris=T, colliders=col, bounds=[[round(float(q), 2) for q in lo], [round(float(q), 2) for q in hi]]); print("%-12s %-18s %s" % (n, T, D[n]['bounds']))
    o.close(); json.dump(dict(version=1, front="-Z", materials=dict(village="res://worlds/kit_nature/village.tres"), pieces=D), open(os.path.join(KIT, "kit.json"), "w"), indent=1)
