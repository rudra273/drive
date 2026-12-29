"""Drive Odyssey Formula GP single-seater open-wheel race car.
Run:  HEAVY_MAX=280 tools/heavy.sh blender -P formula/src/make_formula.py -- <high|medium|low|cockpit|shadow|rival|tex|all>
An original single-seater (no real team, sponsor or maker): smooth panels through control points (surf), a real cockpit opening,
sidepods with high inlets and a deep undercut, four-element front wing, rear wing with rolled tips, halo, fenced floor and diffuser,
18-inch slicks on spoked wheels, and a rival in one mesh.
Working frame (buslib.py): +Y front, +X right, +Z up, origin on ground midway between axles -> GLB Y up, -Z front."""
import sys, os, math
sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
OUT = os.path.join(ROOT, "formula")
os.makedirs(OUT, exist_ok=True)
sys.path.insert(0, os.path.join(ROOT, "bus", "src"))
from buslib import *

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["all"]

# ---------------------------------------------------------------- dimensions
AX = 1.70                      # half wheelbase -> wheelbase = 3.40 m
R_T = 0.360                    # 18-inch F1 tyre outer radius (720 mm diameter)
TW_F = 0.335                   # front tyre width (rear scaled 1.18x in visual -> 0.395 m)
TRF, TRR = 1.66, 1.62          # front & rear track widths (outer width ~ 2.00 m)
YF, YR = 2.66, -2.46           # front wing nose tip, rear wing endplate tail (length = 5.12 m)
ARM_X = 0.26                   # inner monocoque wishbone pivot X
EYE = (0.0, -0.14, 0.675)      # helmet visor camera position (+Y front -> Godot z = +0.14)
TCAM = (0.0, -0.34, 0.99)      # broadcast TV-pod camera above airbox
WHEEL_C = A(0.0, 0.28, 0.555)  # steering wheel centre in working frame (+Y front)
WHEEL_A = math.radians(72.0)   # steering column tilt from vertical

# Palette indices matching formula_visual.gd _apply_palette (16 slots)
P = dict(carbon=0, gloss=1, titanium=2, mesh=3, accent=4, rubber=5, alu=6, mirror=7,
         caliper=8, suede=9, exhaust=10, seat=11, suit=12, helmet=13, dial_r=14, dial_b=15)

TIERS = dict(
    # ny/nk: samples along / around a body panel, wing/foil: along / around a wing, seg: wheel, tube: struts
    high=dict(ny=52, nk=22, wing=20, foil=9, seg=48, tube=10, spokes=10, limbs=2),
    medium=dict(ny=31, nk=14, wing=10, foil=6, seg=26, tube=6, spokes=10, limbs=2),
    low=dict(ny=17, nk=9, wing=6, foil=4, seg=20, tube=4, spokes=0, limbs=1),
    rival=dict(ny=11, nk=6, wing=4, foil=3, seg=14, tube=3, spokes=0, limbs=1),
)

def ss(a, b, v):
    t = np.clip((np.asarray(v, float) - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)

def mirror_x(V):
    """Mirror triangles across X = 0 with flipped winding."""
    M = V.copy()
    M[..., 0] *= -1.0
    return np.concatenate([V, M[:, ::-1]], axis=0)

def both_x(V):
    return mirror_x(V)

def loft_profile(sec_list, closed_ring=True, caps=True):
    """sec_list: list of [M, 3] rings with identical M. Returns triangle soup."""
    P = np.array(sec_list, float)
    if closed_ring:
        P = np.concatenate([P, P[:, :1]], axis=1)
    V = quads(P)
    if caps and closed_ring:
        for idx, rev in ((0, True), (-1, False)):
            ring = P[idx, :-1]
            ctr = ring.mean(0)
            tris = []
            for k in range(len(ring)):
                a, b = ring[k], ring[(k + 1) % len(ring)]
                tris.append((ctr, b, a) if rev else (ctr, a, b))
            V = np.concatenate([V, np.array(tris, float)], axis=0)
    return outward(V)

# ---------------------------------------------------------------- smooth surfaces through control points
def pchip(xk, yk, x):
    """Smooth curve through (xk, yk[...]) that never overshoots: no dents or bulges between the stations."""
    xk, yk, x = np.asarray(xk, float), np.asarray(yk, float), np.asarray(x, float)
    if xk[0] > xk[-1]:
        xk, yk = xk[::-1], yk[::-1]
    sh = (-1,) + (1,) * (yk.ndim - 1)
    h = np.diff(xk).reshape(sh)
    d = np.diff(yk, axis=0) / h
    m = np.zeros_like(yk)
    if len(xk) > 2:
        w1, w2 = 2 * h[1:] + h[:-1], h[1:] + 2 * h[:-1]
        same = d[:-1] * d[1:] > 0
        with np.errstate(divide="ignore", invalid="ignore"):
            m[1:-1] = np.where(same, (w1 + w2) / (w1 / np.where(same, d[:-1], 1) + w2 / np.where(same, d[1:], 1)), 0.0)
    m[0], m[-1] = d[0], d[-1]
    i = np.clip(np.searchsorted(xk, x, side="right") - 1, 0, len(xk) - 2)
    hh = (xk[i + 1] - xk[i]).reshape((-1,) + (1,) * (yk.ndim - 1))
    t = (x - xk[i]).reshape(hh.shape) / hh
    return (yk[i] * (2 * t ** 3 - 3 * t ** 2 + 1) + m[i] * hh * (t ** 3 - 2 * t ** 2 + t)
            + yk[i + 1] * (3 * t ** 2 - 2 * t ** 3) + m[i + 1] * hh * (t ** 3 - t ** 2))

def tab(y, ys, vs):
    return pchip(ys, vs, np.atleast_1d(y))

def surf(ys, net, at, nk):
    """net [station][k](x, z) -> grid [len(at)][nk][3], smooth both ways."""
    g = pchip(ys, np.array(net, float), at)
    k = g.shape[1]
    g = np.moveaxis(pchip(np.arange(k), np.moveaxis(g, 1, 0), np.linspace(0, k - 1, nk)), 0, 1)
    return np.concatenate([g[..., :1], np.broadcast_to(np.asarray(at, float)[:, None, None], g.shape[:2] + (1,)), g[..., 1:]], -1)

def facing(V, axis):
    """Turns an open panel so that it looks away from axis(y) -> (x, z), a line inside the body."""
    c, n = V.mean(1), face_n(V)
    a = np.array([axis(y) for y in c[:, 1]], float)
    return V if ((c[:, 0] - a[:, 0]) * n[:, 0] + (c[:, 2] - a[:, 1]) * n[:, 2]).sum() >= 0 else V[:, ::-1]

def curve(pts, n):
    p = np.array(pts, float)
    return pchip(np.arange(len(p)), p, np.linspace(0, len(p) - 1, n))

def blade(path, a, b, axis, seg=8, n=0):
    """Strut with an oval section: half chord `a` along `axis`, half thickness `b`. For wishbones, the halo and wing mounts."""
    if n: a, b = (curve(np.array(v, float)[:, None], n)[:, 0] if np.ndim(v) else v for v in (a, b))
    P = curve(path, n) if n else np.array(path, float)
    t = np.gradient(P, axis=0); t /= np.linalg.norm(t, axis=1, keepdims=True)
    ax = np.broadcast_to(np.asarray(axis, float), P.shape)
    u = ax - t * (ax * t).sum(1, keepdims=True); u /= np.linalg.norm(u, axis=1, keepdims=True); w = np.cross(t, u)
    a, b = np.broadcast_to(a, (len(P),)), np.broadcast_to(b, (len(P),))
    q = np.linspace(0, 2 * math.pi, seg, endpoint=False)
    return loft_profile([P[i] + a[i] * np.cos(q)[:, None] * u[i] + b[i] * np.sin(q)[:, None] * w[i] for i in range(len(P))])

def foil(stations, cfg, camber=.05, thick=.055):
    """Wing: stations of (x, z, nx, nz, y_le, y_te, h_le, h_te). (x, z) runs along the span, (nx, nz) is up across it: a tip may roll over."""
    nu = cfg["foil"]
    t = 0.5 * (1 - np.cos(np.linspace(0, math.pi, nu)))
    y5 = 5 * thick * (.2969 * np.sqrt(t) - .1260 * t - .3516 * t ** 2 + .2843 * t ** 3 - .1036 * t ** 4)
    cam = -camber * 4 * t * (1 - t)          # racing wings push down: hollow side up
    ts, off = np.concatenate([t, t[-2:0:-1]]), np.concatenate([cam + y5, (cam - y5)[-2:0:-1]])
    R = []
    for x, z, nx, nz, yl, yt, hl, ht in stations:
        c = abs(yl - yt)
        h = hl + (ht - hl) * ts + off * c
        R.append(np.stack([x + nx * h, yl + (yt - yl) * ts, z + nz * h], -1))
    return loft_profile(R)

# ---------------------------------------------------------------- bodywork
COCK_B, COCK_F = -0.335, 0.50   # cockpit opening, back and front
def rim(y):
    """Half width of the cockpit opening."""
    m = 0.02
    y = np.asarray(y, float)
    t = np.where(y < m, (m - y) / (m - COCK_B), (y - m) / (COCK_F - m))
    return 0.232 * np.sqrt(np.clip(1 - np.clip(t, 0, 1) ** np.where(y < m, 4.0, 2.2), 0, 1))

CH_Y = [2.545, 2.52, 2.44, 2.30, 2.00, 1.70, 1.35, 1.00, 0.75, 0.50, 0.10, -0.30, -0.60]
CH = dict(zb=[.180, .163, .150, .152, .180, .215, .200, .165, .130, .100, .090, .090, .090],
          zt=[.196, .213, .232, .268, .375, .490, .562, .604, .622, .632, .642, .655, .655],
          w=[.020, .055, .088, .108, .126, .158, .188, .225, .265, .305, .328, .328, .315],
          wb=[.010, .040, .066, .080, .086, .088, .100, .135, .185, .235, .270, .280, .270],
          wt=[.014, .042, .070, .088, .102, .126, .150, .182, .218, .262, .288, .290, .280])

def chassis_ys(cfg):
    n = cfg["ny"]
    ends = [COCK_B + e for e in (0, .004, .015, .04, .08)] + [COCK_F - e for e in (0, .006, .025, .06, .12)]
    nose = [2.545, 2.535, 2.52, 2.48]
    if n < 20:
        ends = [COCK_B, COCK_B + .02, COCK_F, COCK_F - .03]; nose = [2.545, 2.51]
    return np.unique(np.concatenate([np.linspace(-.60, 2.42, n), ends, nose]))

def build_chassis(cfg):
    """Nose and survival cell in one skin with a real opening for the driver. Returns the skin and the well inside it."""
    ys = chassis_ys(cfg)
    c = {k: tab(ys, CH_Y, v) for k, v in CH.items()}
    r = rim(ys); r[(ys <= COCK_B) | (ys >= COCK_F)] = 0
    rows, well = [], []
    for i, y in enumerate(ys):
        zb, zt, w, wb, wt = (c[k][i] for k in ("zb", "zt", "w", "wb", "wt")); h = zt - zb
        inn = min(r[i], wt * .93)
        pts = [(0, zb), (wb * .75, zb), (wb, zb + .07 * h), (w, zb + .46 * h), (w * .985, zb + .74 * h), (wt, zt - .035 * h), (inn + (wt - inn) * .45, zt), (inn, zt + (.006 if inn else .012))]
        rows.append(pts)
        d = .40 * min(1, inn / .10)
        well.append([(inn, zt + .006), (inn * .97, zt - .02 * min(1, inn / .1)), (inn * .95, zt - d * .55), (inn * .72, zt - d), (0, zt - d)])
    V = facing(quads(surf(ys, rows, ys, cfg["nk"])), lambda y: (0.0, float(tab(y, CH_Y, [(a + b) / 2 for a, b in zip(CH["zb"], CH["zt"])])[0])))
    W = np.concatenate([np.array(well, float)[..., :1], np.repeat(ys[:, None, None], 5, 1), np.array(well, float)[..., 1:]], -1)
    k = r > 0; k = k | np.roll(k, 1) | np.roll(k, -1)
    W = quads(W[k]); n = face_n(W); mid = W.mean(1)                          # looks inwards
    if ((A(0, .05, .55) - mid) * n).sum() < 0: W = W[:, ::-1]
    return both_x(V), both_x(W)

CO_Y = [-.40, -.60, -.90, -1.25, -1.60, -1.95, -2.10]
CO = [[(0, .915), (.050, .910), (.078, .87), (.112, .79), (.205, .670), (.300, .42), (.24, .15)],
      [(0, .930), (.055, .922), (.084, .875), (.132, .775), (.235, .640), (.305, .40), (.24, .15)],
      [(0, .895), (.034, .885), (.062, .835), (.120, .725), (.235, .580), (.290, .38), (.22, .15)],
      [(0, .825), (.018, .812), (.036, .765), (.082, .650), (.185, .500), (.230, .34), (.17, .15)],
      [(0, .735), (.013, .722), (.024, .680), (.050, .580), (.122, .440), (.160, .31), (.11, .16)],
      [(0, .640), (.012, .628), (.020, .595), (.036, .510), (.082, .400), (.102, .30), (.07, .18)],
      [(0, .590), (.010, .580), (.017, .550), (.030, .480), (.066, .390), (.082, .30), (.05, .20)]]

def oval(y, w, h, zc, m, p=.8, tri=0.):
    a = np.linspace(0, 2 * math.pi, m, endpoint=False); c, s = np.cos(a), np.sin(a)
    z = np.sign(s) * np.abs(s) ** p * h
    return np.stack([np.sign(c) * np.abs(c) ** p * w * (1 - tri * (z / h)), np.full(m, y), zc + z], -1)

def build_cover(cfg):
    """Engine cover, roll hoop with its air intake and the fin. Returns paint, dark inside, accent."""
    ys = np.linspace(-2.10, -.40, max(8, cfg["ny"] * 3 // 5))
    g = surf(CO_Y, CO, ys, max(7, cfg["nk"] * 4 // 5))
    V = both_x(facing(quads(g), lambda y: (0.0, .35)))
    f = g[-1]; b = g[0]                                                       # front (behind the head) and tail
    front = np.array([(A(0, -.40, .40), f[i], f[i + 1]) for i in range(len(f) - 1)]); tail = np.array([(A(0, -2.10, .40), b[i], b[i + 1]) for i in range(len(b) - 1)])
    if face_n(front)[:, 1].sum() < 0: front = front[:, ::-1]
    if face_n(tail)[:, 1].sum() > 0: tail = tail[:, ::-1]
    m = max(8, cfg["nk"])
    ring = [oval(-.72, .070, .050, .872, m), oval(-.55, .098, .072, .872, m, tri=.10), oval(-.36, .100, .076, .872, m, tri=.16), oval(-.315, .096, .072, .872, m, tri=.18), oval(-.303, .088, .064, .872, m, tri=.18), oval(-.312, .080, .056, .872, m, tri=.18)]
    ring = np.array(ring); hoop = quads(np.concatenate([ring, ring[:, :1]], 1))
    if (face_n(hoop) * (hoop.mean(1) - np.stack([np.zeros(len(hoop)), hoop.mean(1)[:, 1], np.full(len(hoop), .872)], -1))).sum() < 0: hoop = hoop[:, ::-1]
    duct = np.array([oval(-.312, .080, .056, .872, m, tri=.18), oval(-.46, .062, .042, .872, m, tri=.1)])
    duct = quads(np.concatenate([duct, duct[:, :1]], 1))
    if (face_n(duct) * (duct.mean(1) - np.stack([np.zeros(len(duct)), duct.mean(1)[:, 1], np.full(len(duct), .872)], -1))).sum() > 0: duct = duct[:, ::-1]
    back = oval(-.46, .062, .042, .872, m, tri=.1)
    lid = np.array([(A(0, -.46, .872), back[(i + 1) % m], back[i]) for i in range(m)])
    if face_n(lid)[:, 1].sum() < 0: lid = lid[:, ::-1]
    split = prism([(-.32, .812), (-.46, .812), (-.46, .932), (-.335, .932)], -.0035, .0035)
    fin = round_poly([(-.80, .84), (-.92, .905), (-1.86, .865), (-1.97, .66), (-1.90, .60), (-1.30, .74)], [.02, .06, .05, .02, .01, .01], 3 if cfg["ny"] > 20 else 1)
    F = prism(fin, -.005, .005)
    return np.concatenate([V, front, tail, hoop]), np.concatenate([duct, lid]), F, split

POD_Y = [.56, .50, .35, .0, -.40, -.80, -1.20, -1.55, -1.82]
POD = [[(.26, .583), (.45, .590), (.635, .575), (.705, .505), (.665, .435), (.52, .405), (.38, .385), (.26, .365)],
       [(.26, .588), (.45, .596), (.650, .580), (.728, .500), (.685, .418), (.53, .380), (.39, .350), (.26, .318)],
       [(.26, .594), (.46, .598), (.670, .578), (.755, .486), (.705, .385), (.545, .320), (.40, .260), (.27, .190)],
       [(.25, .602), (.46, .592), (.690, .556), (.775, .452), (.715, .325), (.555, .230), (.42, .150), (.29, .080)],
       [(.23, .610), (.43, .572), (.660, .510), (.750, .400), (.700, .268), (.565, .165), (.45, .105), (.30, .070)],
       [(.18, .590), (.35, .520), (.560, .435), (.655, .338), (.630, .226), (.530, .138), (.42, .092), (.28, .068)],
       [(.12, .525), (.24, .448), (.395, .362), (.470, .283), (.455, .198), (.390, .130), (.31, .095), (.20, .075)],
       [(.07, .455), (.145, .395), (.235, .325), (.280, .255), (.272, .190), (.235, .142), (.19, .118), (.12, .100)],
       [(.04, .415), (.095, .370), (.145, .315), (.170, .260), (.166, .205), (.145, .165), (.11, .145), (.06, .130)]]

def build_pods(cfg):
    """Sidepods: letterbox inlet up high, deep undercut below it, sloping down into the narrow tail. Returns paint, dark inlet."""
    ys = np.unique(np.concatenate([np.linspace(-1.82, .50, max(9, cfg["ny"] * 3 // 4)), [.53, .56]]))
    g = surf(POD_Y, POD, ys, max(9, cfg["nk"] + 3))
    V = facing(quads(g), lambda y: (float(tab(y, POD_Y, [.42, .42, .44, .46, .44, .38, .27, .16, .1])[0]), float(tab(y, POD_Y, [.49, .48, .44, .38, .33, .29, .27, .25, .25])[0])))
    f = g[-1]; c = f.mean(0)
    def shrink(sx, sz, dy): q = c + (f - c) * A(sx, 1, sz); q[:, 1] = f[:, 1] + dy; return q
    lip = np.array([f, shrink(.985, .955, .014), shrink(.955, .87, .010)]); hole = np.array([shrink(.955, .87, .010), shrink(.90, .74, -.10), shrink(.80, .62, -.26)])
    close = lambda P: quads(np.concatenate([P, P[:, :1]], 1))
    L, H = close(lip), close(hole); mid = lambda V: V.mean(1) - np.stack([np.full(len(V), c[0]), V.mean(1)[:, 1], np.full(len(V), c[2])], -1)
    n = face_n(L)
    if n[:, 1].sum() < 0: L = L[:, ::-1]
    if (face_n(H) * mid(H)).sum() > 0: H = H[:, ::-1]
    e = hole[-1]; lid = np.array([(e.mean(0), e[i], e[(i + 1) % len(e)]) for i in range(len(e))])
    if face_n(lid)[:, 1].sum() < 0: lid = lid[:, ::-1]
    vane = np.zeros((0, 3, 3))
    if cfg["ny"] > 20: vane = np.concatenate([prism([(.545, .41), (.36, .40), (.36, .585), (.545, .58)], x - .003, x + .003) for x in (.40, .54)])
    return both_x(np.concatenate([V, L])), both_x(np.concatenate([H, lid, vane]))

FL_Y = [1.02, .98, .88, .70, .45, .0, -.90, -1.12, -1.28, -1.50, -2.20]
FL_X = [.30, .40, .54, .68, .755, .79, .79, .765, .640, .560, .535]
def build_floor(cfg):
    """Floor with raised throat, curled edge, fences, edge wing and the diffuser."""
    big = cfg["ny"] > 20
    ys = np.unique(np.concatenate([np.linspace(-2.20, 1.02, max(9, cfg["ny"] * 2 // 3)), [.98, .9, -1.12, -1.2, -1.28]]))
    xw = tab(ys, FL_Y, FL_X)
    zb = tab(ys, [1.02, .85, .55, -1.35, -1.70, -2.20], [.150, .112, .058, .052, .115, .300])
    R = []
    for y, x, z in zip(ys, xw, zb):
        lift = .022 * float(ss(.75, .3, y) * ss(-1.4, -1.0, y)) ; q = [(0, z), (x * .90, z), (x, z + lift), (x, z + lift + .010), (x * .90, z + .012), (0, z + .012)]
        ring = [(a, y, b) for a, b in q] + [(-a, y, b) for a, b in q[::-1]]
        R.append([p for i, p in enumerate(ring) if i not in (6, 11)])
    P = [loft_profile(R)]
    for x0, x1, h in ((.345, .30, .245), (.470, .43, .205), (.590, .565, .170))[:3 if big else 2]:               # fences that split the air under the floor
        n = 5 if big else 2; y = np.linspace(1.07 - (x0 - .345) * .55, .55, n); x = x0 + (x1 - x0) * np.linspace(0, 1, n) ** 2
        top = .10 + (h - .10) * np.sqrt(np.linspace(1, .05, n)); P.append(both_x(loft_profile([[(a - .003, b, .070), (a + .003, b, .070), (a + .003, b, t), (a - .003, b, t)] for a, b, t in zip(x, y, top)])))
    if big:
        P.append(both_x(blade([(.80, .30, .098), (.822, .0, .104), (.822, -.55, .104), (.80, -.88, .098)], .020, .0035, (1, 0, .35), cfg["tube"], 9)))
        for y in (.15, -.2, -.55, -.80): P.append(both_x(box((.803, y, .092), (.012, .002, .012))))
    side = [(-1.50, .075), (-2.20, .10), (-2.205, .335), (-1.95, .235), (-1.66, .135)]
    P.append(both_x(prism(side, .533, .541)))
    for x in ((.20, .37) if big else (.28,)): P.append(both_x(prism([(-1.55, .072), (-2.19, .13), (-2.19, .30), (-1.75, .155)], x, x + .006)))
    # gearbox tail and crash structure
    m = max(6, cfg["tube"]); P.append(loft_profile([oval(y, w, h, z, m, .6) for y, w, h, z in ((-1.75, .085, .085, .30), (-2.05, .062, .060, .315), (-2.30, .040, .046, .325), (-2.345, .036, .042, .325))]))
    return np.concatenate(P)

def build_front_wing(cfg):
    """Four stacked elements that hang off the nose and sweep up into the endplates. Returns carbon, paint, accent."""
    H = .952; n = cfg["wing"]
    def part(e):
        f0, f1 = ((.0, .37), (.385, .60), (.615, .80), (.815, 1.0))[e]
        xs = np.linspace(-H, H, 2 * n + 1) if e == 0 else np.linspace(.055 if e < 2 else .10, H, n + 1)
        s = np.abs(xs) / H
        le, te = 2.655 - .205 * s ** 1.9, 2.02 + .115 * ss(.52, .74, s)
        base = .083 + .030 * ss(.02, .22, s) * ss(.75, .40, s) + .020 * ss(.80, 1, s)
        rise = .215 * ss(.02, .22, s) * (1 - .38 * ss(.45, 1, s)) + .10 * (1 - ss(.02, .22, s))
        hh = lambda f: rise * f ** 1.45 + .010 * e
        return foil([(x, b, 0, 1, a + (c - a) * f0, a + (c - a) * f1, hh(f0)[i] if np.ndim(hh(f0)) else hh(f0), hh(f1)[i]) for i, (x, b, a, c) in enumerate(zip(xs, base, le, te))], cfg, .06, .032 if e == 0 else .040)
    E = [part(0)] + [both_x(part(e)) for e in (1, 2, 3)]
    ep = round_poly([(2.50, .072), (2.12, .066), (2.085, .10), (2.095, .315), (2.18, .318), (2.36, .235), (2.51, .125)], [.02, .02, .02, .03, .05, .10, .03], 4 if n > 8 else 1)
    plate = prism(ep, H - .004, H + .005)
    k = np.clip((2.32 - plate[..., 1]) / .25, 0, 1); plate[..., 0] += .030 * k ** 2 * np.clip((plate[..., 2] - .06) / .2, 0, 1)      # flares out towards the tyre
    foot = foil([(H + .004 + d, .072 + .010 * d / .04, 0, 1, 2.44 - d * 1.2, 2.12, 0, .012) for d in np.linspace(0, .038, 3)], cfg)
    return np.concatenate([E[0], E[1], both_x(foot)]), np.concatenate([E[2], both_x(plate)]), E[3]

def build_rear_wing(cfg):
    """Main plane with rolled tips, flap, beam wing, endplates and swan-neck mounts. Returns carbon, paint, accent."""
    n = cfg["wing"]; X, r = .503, .085; big = n > 8
    X -= .020                                                                 # the rolled tip has thickness: keep it inside the endplate
    path = [(x, .735, 0, 1) for x in np.linspace(0, X - r, max(3, n // 2))]
    for a in np.linspace(0, math.pi / 2, 6 if big else 3)[1:]: path.append((X - r + r * math.sin(a), .735 - r * (1 - math.cos(a)), math.sin(a), math.cos(a)))
    path.append((X, .56, 1, 0))
    full = [(-x, z, -a, b) for x, z, a, b in path[:0:-1]] + path
    st = []
    for x, z, a, b in full:
        k = min(1, abs(x) / (X - r)); dip = -.022 * (1 - k ** 2)          # spoon shape: lower in the middle
        st.append((x, z + dip * b, a, b, -1.985, -2.290, .0 + .012 * (1 - b), .075 * b + .012 * (1 - b)))
    main = foil(st, cfg, .085, .055); X += .020
    flap = foil([(x, .735, 0, 1, -2.262, -2.452, .088 - .012 * (1 - (x / X) ** 2), .186) for x in np.linspace(-X + .004, X - .004, n + 1)], cfg, .06, .05)
    beam = np.concatenate([foil([(x, z, 0, 1, a, b, 0, c) for x in np.linspace(-.525, .525, max(4, n // 2) + 1)], cfg, .07, .05) for z, a, b, c in ((.395, -2.06, -2.20, .045), (.450, -2.17, -2.29, .060))])
    ep = round_poly([(-1.985, .345), (-1.955, .56), (-1.955, .80), (-2.055, .925), (-2.462, .925), (-2.462, .73), (-2.375, .58), (-2.345, .335)], [.02, .15, .10, .08, .02, .10, .10, .02], 5 if big else 1)
    plate = both_x(prism(ep, X + .001, X + .010))
    k = np.clip((.62 - plate[..., 2]) / .28, 0, 1); plate[..., 0] += np.sign(plate[..., 0]) * .022 * k ** 1.5                           # meets the wider diffuser
    neck = both_x(blade([(.055, -2.06, .40), (.055, -1.965, .56), (.055, -1.915, .70), (.055, -1.935, .800), (.055, -2.01, .835), (.055, -2.085, .800), (.055, -2.105, .735)], .026, .0065, (0, 1, .25), cfg["tube"], 14 if big else 6))
    P = [neck, main, beam]
    if big: P += [loft_profile([oval(y, w, h, .838, 8) for y, w, h in ((-2.02, .006, .006), (-2.07, .018, .017), (-2.20, .018, .018), (-2.27, .008, .008))]), box((0, -2.30, .862), (.006, .045, .016), bevel=.002)]
    return np.concatenate(P), plate, flap

def build_halo_and_details(cfg):
    """Halo, camera, mirrors, exhaust, lamps, aerials. Returns carbon, painted, mirror glass, exhaust, dark, lamps."""
    big = cfg["ny"] > 20; t = cfg["tube"]
    hoop = curve([(0, .335, .790), (.060, .331, .792), (.125, .300, .795), (.215, .185, .797), (.272, .0, .785), (.292, -.20, .755), (.290, -.36, .700), (.280, -.44, .645)], 18 if big else 7)
    half = np.concatenate([hoop[:0:-1] * A(-1, 1, 1), hoop])
    C = [blade(half, .027, .021, (0, 0, 1), max(4, t)),
         blade([(0, .490, .628), (0, .440, .690), (0, .375, .760), (0, .335, .790)], [.034, .026, .024, .026], [.013, .0105, .011, .017], (0, 1, 0), max(4, t), 8 if big else 3)]
    # camera on the roll hoop, front camera pods beside the nose, aerial, speed probe
    C += [box((0, -.455, .957), (.012, .045, .014), bevel=.003), loft_profile([oval(y, w, h, .982, 8 if big else 4) for y, w, h in ((-.385, .050, .006), (-.40, .062, .013), (-.47, .062, .013), (-.51, .050, .005))])]
    if big:
        C += [tube([(0, 1.20, .575), (0, 1.17, .665)], [.004, .002], 5), tube([(0, .74, .625), (0, .755, .668), (0, .80, .672)], .0035, 5),
              both_x(blade([(.10, 2.03, .335), (.155, 2.03, .345)], .022, .005, (0, 1, 0), 6)), both_x(loft_profile([oval(y, w, h, .347, 8) + A(.178, 0, 0) for y, w, h in ((2.085, .010, .009), (2.07, .024, .017), (1.99, .024, .017), (1.965, .012, .010))]))]
    m = max(6, t + 2)
    MB = both_x(loft_profile([oval(y, w, h, .700, m, .62) + A(.565, 0, 0) for y, w, h in ((.372, .040, .010), (.355, .072, .026), (.315, .086, .034), (.268, .088, .035))]))
    MG = both_x(box((.565, .2665, .700), (.076, .0015, .027)))
    C += [both_x(blade([(.300, .30, .615), (.42, .315, .655), (.505, .315, .688)], .017, .004, (0, 1, 0), max(4, t - 2), 5 if big else 0)), both_x(blade([(.600, .315, .560), (.590, .315, .672)], .017, .004, (0, 1, 0), max(4, t - 2)))]
    ex, _ = lathe([(-2.02, .040), (-2.33, .050), (-2.335, .050), (-2.335, .045), (-2.12, .040)], 20 if big else 8)
    EX = np.stack([-ex[..., 1], ex[..., 0], ex[..., 2] + .425], -1)
    g, _ = lathe([(-2.13, .041), (-2.13, .0005)], 12); DK = np.stack([-g[..., 1], g[..., 0], g[..., 2] + .425], -1)
    if face_n(DK)[:, 1].sum() > 0: DK = DK[:, ::-1]
    lamp = np.concatenate([box((0, -2.352, .325), (.022, .008, .044), bevel=.003 if big else 0)])
    wing_l = both_x(box((.516, -2.464, .60 + .19), (.004, .003, .085))) if big else np.zeros((0, 3, 3))
    front = both_x(box((.178, 2.088, .347), (.013, .004, .008)))
    return np.concatenate(C), MB, MG, EX, DK, np.concatenate([lamp, wing_l]), front

def build_driver(cfg):
    """Driver low in the car: shoulders, belts, arms, gloves, helmet with visor; padding round the head."""
    big = cfg["ny"] > 20; seg = max(8, cfg["seg"] // 2)
    pad = blade([(.205, .20, .640), (.226, .02, .652), (.222, -.16, .664), (.165, -.285, .680), (0, -.325, .690)], .030, .042, (0, 0, 1), max(5, cfg["tube"]), 14 if big else 6)
    pad = np.concatenate([pad, mirror_x(pad)[len(pad):]])
    seat = box((0, -.20, .30), (.20, .20, .06), bevel=.015)
    suit = np.concatenate([loft_profile([oval(0, w, h, 0, 12, .8)[:, [0, 2, 1]] + A(0, y, z) for z, y, w, h in ((.30, -.18, .150, .10), (.45, -.17, .195, .105), (.525, -.17, .185, .085), (.560, -.165, .09, .065))]),
        both_x(blade([(.175, -.15, .510), (.215, .02, .485), (.150, .225, .540)], [.048, .040, .030], [.046, .038, .028], (0, 0, 1), max(6, cfg["tube"]), 8 if big else 3))])
    glove = both_x(loft_profile([oval(y, w, h, .553, 8) + A(.135, 0, 0) for y, w, h in ((.205, .022, .026), (.235, .030, .040), (.275, .028, .040), (.300, .014, .024))]))
    belts = both_x(blade([(.075, -.10, .575), (.070, -.055, .53), (.055, -.045, .43)], .022, .004, (1, 0, 0), 4)) if big else np.zeros((0, 3, 3))
    # helmet: rows from chin to crown, (z, half width, front, back)
    rows = np.array([(.545, .070, .050, .060), (.560, .100, .108, .098), (.600, .120, .140, .122), (.650, .128, .146, .136), (.700, .125, .132, .140), (.745, .106, .100, .122), (.775, .070, .062, .080), (.788, .020, .018, .022)])
    n = 18 if big else 8; q = np.linspace(0, len(rows) - 1, n); R = pchip(np.arange(len(rows)), rows, q)
    a = np.linspace(0, 2 * math.pi, seg, endpoint=False)
    def ring(z, w, f, b, g=1.0): return np.stack([np.cos(a) * w * g, -.155 + np.where(np.sin(a) > 0, f, b) * np.sin(a) * g, np.full(seg, z)], -1)
    helmet = loft_profile([ring(*r) for r in R])
    va = np.linspace(-1.12, 1.12, 13 if big else 7); V = []
    for z in np.linspace(.632, .714, 6 if big else 3):
        _, w, f, _ = pchip(rows[:, 0], rows, np.array([z]))[0]; V.append(np.stack([np.sin(va) * w * 1.018, -.155 + np.cos(va) * f * 1.018, np.full(len(va), z)], -1))
    visor = quads(V); visor = visor if (face_n(visor)[:, 1]).sum() > 0 else visor[:, ::-1]
    tail = foil([(x, .742, 0, 1, -.245, -.305, 0, .012) for x in np.linspace(-.055, .055, 4)], cfg) if big else np.zeros((0, 3, 3))
    return pad, seat, suit, glove, belts, np.concatenate([helmet, tail]), visor

def build_steering(hi=True):
    """Racing wheel, centred on the origin and tilted like the column. Local frame: +X right, +Y up the wheel, +Z towards the driver.
    Returns a list of (palette slot, triangles) and the screen (V, UV)."""
    tilt = rx(math.pi * .5 - WHEEL_A)
    turn = lambda V: V[..., [1, 2, 0]]                                       # built along X, wanted along Z
    def plate(p, z0, z1, r, bev=0.): return turn(prism(round_poly(np.array(p, float), r, 4 if hi else 1), z0, z1, bevel=bev if hi else 0.))
    half = [(0, .078), (.082, .078), (.112, .066), (.098, .030), (.098, -.020), (.108, -.052), (.075, -.078), (0, -.082)]
    ring = [(x, y) for x, y in half] + [(-x, y) for x, y in half[-2:0:-1]]
    out = [(P["carbon"], plate(ring, -.012, .010, .012, .003)),
           (P["carbon"], tube([(0, 0, -.15), (0, 0, -.012)], .019, 10 if hi else 6)),
           (P["suede"], both_x(blade([(.094, .068, -.002), (.124, .058, .0), (.137, .020, .002), (.137, -.022, .002), (.122, -.060, .0), (.090, -.076, -.002)], .0175, .0135, (0, 0, 1), 10 if hi else 5, 12 if hi else 5))),
           (P["gloss"], plate([(-.070, .000), (.070, .000), (.070, .066), (-.070, .066)], .010, .015, .006, .0015))]
    if hi:
        def knob(x, y, r, h, slot, n=14):
            v, _ = lathe([(.009, r), (.009 + h * .8, r), (.009 + h, r * .82), (.009 + h, .0004)][::-1], n); out.append((slot, outward(turn(v)) + A(x, y, 0)))
        for x, y, c in ((-.084, .050, "dial_r"), (.084, .050, "dial_b"), (-.084, .026, "alu"), (.084, .026, "accent"), (-.084, .003, "dial_b"), (.084, .003, "dial_r")): knob(x, y, .0062, .007, P[c]); knob(x, y, .0085, .002, P["gloss"])
        for x, y, c in ((-.056, -.030, "accent"), (0, -.036, "alu"), (.056, -.030, "accent")):
            knob(x, y, .0135, .008, P["gloss"], 18); knob(x, y, .0098, .015, P[c], 10); out.append((P["suit"], box((x, y + .006, .0245), (.0011, .004, .0006))))
        for x in (-.028, .028): knob(x, -.060, .0055, .006, P["alu"])
        out.append((P["titanium"], both_x(turn(prism(round_poly(A([.030, .022], [.092, .040], [.092, -.030], [.040, -.020]), .006, 2), -.032, -.029)))))
    dw, dh, z = .064, .0295, .0156
    q = A([-dw, .033 - dh, z], [dw, .033 - dh, z], [dw, .033 + dh, z], [-dw, .033 + dh, z]) @ tilt.T
    return [(c, V @ tilt.T) for c, V in out], (A([q[0], q[1], q[2]], [q[0], q[2], q[3]]), A([(0, 0), (1, 0), (1, 1)], [(0, 0), (1, 1), (0, 1)]))

# ---------------------------------------------------------------- Wheel & Suspension Arm
def build_wheel(cfg):
    """Left wheel at the origin, outer face at -X, rolling round X. COLOR = (ao, part/4, aux): 0 slick tyre, 1 rim and spokes, 2 nut, 3 brake drum."""
    seg, hw, R0, big = cfg["seg"], TW_F * .5, .230, cfg["seg"] > 24
    side = [(.80, R0 + .001), (.90, R0 + .012), (.985, R0 + .045), (1.0, R0 + .075), (.985, R_T - .030), (.93, R_T - .012), (.80, R_T - .003), (.50, R_T)] if big else [(.80, R0 + .001), (.98, R0 + .040), (.985, R_T - .030), (.88, R_T - .007), (.50, R_T)]
    plain = seg < 18                                                          # the rivals: rival.gdshader draws spokes and nut
    if plain: side = [(.84, R0 + .001), (1.0, R0 + .060), (.90, R_T - .009), (.55, R_T)]
    tyre = [(hw * a, r) for a, r in side] + [(-hw * a, r) for a, r in side[::-1]]
    Vt, Ut = lathe(tyre, seg)
    face = -hw * .60
    if cfg["spokes"]:
        rim = [(-hw * .80, R0 + .002), (-hw * .875, R0 - .001), (-hw * .875, R0 - .008), (-hw * .80, R0 - .015), (-hw * .55, R0 - .024), (hw * .55, R0 - .026), (hw * .82, R0 - .010), (hw * .82, R0 + .002)]
        Vr, _ = lathe(rim, seg); R = [Vr]
        for i in range(cfg["spokes"]):                                       # slim spokes in pairs, falling in towards the hub
            for sgn in (-1, 1)[:cfg["limbs"]]:
                T = []
                for r, a, w, x, d in ((.040, .10, .013, face + .030, .022), (.105, .075, .0085, face + .020, .018), (.165, .085, .0075, face - .002, .015), (R0 - .012, .125, .0100, -hw * .74, .014)):
                    t = i * 2 * math.pi / cfg["spokes"] + sgn * a; e, f = A(0, math.cos(t), math.sin(t)), A(0, -math.sin(t), math.cos(t)); c = e * r + A(x, 0, 0)
                    T.append([c - f * w + A(d, 0, 0), c - f * w * .55, c + f * w * .55, c + f * w + A(d, 0, 0)])
                R.append(loft_profile(T))
        hub, _ = lathe([(face + .034, .062), (face + .012, .056), (face + .004, .040), (face + .004, .0005)][::-1], max(16, seg // 2)); R.append(outward(hub))
        Vr = np.concatenate(R)
        drum = [(face + .050, .0005), (face + .050, .176), (face + .062, .188), (hw * .70, .188), (hw * .74, .170), (hw * .74, .0005)]
    else:
        Vr, _ = lathe([(-hw * .80, R0 + .002), (-hw * .87, R0 - .004), (-hw * .70, R0 - .018), (face + .010, .150), (face + .016, .040), (face + .016, .0005)], seg)
        if plain: Vr, _ = lathe([(-hw * .84, R0 + .001), (-hw * .70, R0 - .018), (face + .016, .0005)], seg)
        n, _ = lathe([(hw * .72, .0005), (hw * .84, R0 + .001)] if plain else [(hw * .70, .0005), (hw * .74, R0 - .010), (hw * .82, R0 + .002)], seg); Vr = np.concatenate([Vr, n]); drum = None
    # every ring must look outwards, away from the tyre's own middle circle
    def out(V, r, x=0.):
        c = V.mean(1); k = c[:, 1:] / np.maximum(np.linalg.norm(c[:, 1:], axis=1, keepdims=True), 1e-6) * r
        return V if (face_n(V) * (c - np.c_[np.full(len(c), x), k])).sum() >= 0 else V[:, ::-1]
    Vt = out(Vt, .30)
    nut, Un = lathe([(face + .006, .0005), (face - .028, .0005), (face - .030, .016), (face - .024, .021), (face + .006, .024)], 12 if big else 8); nut = outward(nut)
    if drum: Vd, Ud = lathe(drum, max(20, seg * 2 // 3)); Vd = outward(Vd)
    else: Vd, Ud = np.zeros((0, 3, 3)), np.zeros((0, 3, 2))
    if plain: nut, Un = Vd, Ud
    return (Vt, Ut), (Vr, np.zeros(Vr.shape[:2] + (2,))), (nut, Un), (Vd, Ud)

def build_arm(cfg):
    """Right side wishbones, pushrod and brake duct, from the inner mounts out to dx = 0.56 (ARM_REACH in formula_visual.gd). The inner ends go on into the body."""
    n, r = max(4, cfg["tube"] - 2), .56; f = (0, 1, 0)
    def rod(a, b, c, t): return blade([a, b], c, t, f, n)
    V = [rod((-.13, .30, .085), (r, .015, .125), [.026, .017], [.007, .006]), rod((-.13, -.27, .085), (r, -.015, .125), [.026, .017], [.007, .006]),
         rod((-.13, .32, -.075), (r, .02, -.115), [.028, .018], [.007, .006]), rod((-.13, -.30, -.075), (r, -.02, -.115), [.028, .018], [.007, .006]),
         rod((-.12, .06, .130), (r, .0, -.085), [.017, .014], [.007, .007]), rod((-.13, .16, .035), (r, .105, .040), [.018, .014], [.006, .005])]
    q = np.linspace(0, 2 * math.pi, 6 if n < 5 else 14, endpoint=False)
    V.append(loft_profile([np.stack([np.full(len(q), x), np.cos(q) * w, np.sin(q) * w], -1) for x, w in ((r - .075, .120), (r - .060, .170), (r + .02, .176))]))      # drum lid: closes the wheel from inside
    if n > 5: V.append(loft_profile([np.stack([np.full(4, r - .070 - k * .055), A(.10, .17 + .02 * k, .17 + .02 * k, .10), A(-.05, -.05, .07, .07)], -1) for k in (0, 1)]))          # cooling scoop
    return np.concatenate(V)

# ---------------------------------------------------------------- Assembly & Export Helpers
def pack_prim(mat, V, uv_val=(0.5, 0.5), col_gb=(0.0, 0.0), bv=None, ao_dist=0.55, angle=38.0, U_explicit=None):
    V, N = smooth(V, angle)
    occ = ao(V, N, bv, ao_dist, rays=20) if bv is not None else np.ones(V.shape[:2])
    U = U_explicit if U_explicit is not None else const(V, uv_val[0], uv_val[1])
    C = np.stack([occ, np.full_like(occ, col_gb[0]), np.full_like(occ, col_gb[1])], axis=-1)
    return (mat, V, N, U, C)

def merge_prims(prims):
    """Combine primitives sharing the same material name so each material is 1 surface / 1 draw call."""
    order, by_mat = [], {}
    for mat, V, N, U, C in prims:
        if not len(V):
            continue
        if mat not in by_mat:
            order.append(mat)
            by_mat[mat] = ([], [], [], [])
        by_mat[mat][0].append(V)
        by_mat[mat][1].append(N)
        by_mat[mat][2].append(U)
        by_mat[mat][3].append(C)
    return [(m, np.concatenate(by_mat[m][0]), np.concatenate(by_mat[m][1]), np.concatenate(by_mat[m][2]), np.concatenate(by_mat[m][3])) for m in order]

def parts_of(cfg):
    skin, well = build_chassis(cfg); cover, duct, fin, split = build_cover(cfg); pods, inlet = build_pods(cfg); floor = build_floor(cfg)
    fc, fp, fa = build_front_wing(cfg); rc, rp, ra = build_rear_wing(cfg); hc, mb, mg, ex, dk, lt, lf = build_halo_and_details(cfg)
    return dict(paint=[skin, cover, pods], wingp=[fp, rp], accent=[fin, fa, ra, mb], carbon=[floor, fc, rc, hc, split], dark=[duct, inlet, dk], well=well, glass=mg, exhaust=ex, tail=lt, front=lf)

def slot(name): return (P[name] + .5, .5)

def cockpit_light(V, floor=.24, top=.66):
    """Darker the deeper it lies, on top of what the rays find."""
    return np.clip((V[..., 2] - floor) / (top - floor), .12, 1)

def export_tier(name):
    cfg = TIERS[name]; q = parts_of(cfg)
    pad, seat, suit, glove, belts, helm, visor = build_driver(cfg)
    # ray traced shade on every level: it is stored in the points, so it costs the phone nothing
    bv = bvh_of(q["paint"] + q["wingp"] + q["accent"] + q["carbon"] + [q["well"], helm, suit, pad])
    body = [pack_prim("paint", V, (0, 0), (0, 0), bv, .45) for V in q["paint"]] + [pack_prim("paint", V, (0, 0), (.25, 0)) for V in q["wingp"]]
    body += [pack_prim("paint", V, (0, 1), (.5, 0), bv if i == 3 else None, .35) for i, V in enumerate(q["accent"])] + [pack_prim("carbon", V, (0, 0), (0, 0), bv, .45) for V in q["carbon"]]
    body += [pack_prim("trim", V, slot("mesh")) for V in q["dark"]] + [pack_prim("trim", q["glass"], slot("mirror")), pack_prim("trim", q["exhaust"], slot("exhaust"), bv=bv)]
    body += [pack_prim("light", q["tail"], (.5, .5), (.5, 0)), pack_prim("light", q["front"], (.5, .5), (0, 0))]
    inside = [pack_prim("interior", V, slot(n), bv=bv, ao_dist=.30) for V, n in ((q["well"], "carbon"), (pad, "suede"), (seat, "seat"), (suit, "suit"), (glove, "accent"), (belts, "accent"), (helm, "helmet"))]
    inside.append(pack_prim("glass", visor))
    rim, (Vs, Us) = build_steering(False)
    steer = [pack_prim("trim", V, (c + .5, .5)) for c, V in rim] + [pack_prim("display", Vs, U_explicit=Us)]
    (Vt, Ut), (Vr, Ur), (Vn, Un), (Vd, Ud) = build_wheel(cfg); bw = bvh_of([Vt, Vr, Vn] + ([Vd] if len(Vd) else []))
    wheel = [pack_prim("wheel", Vt, col_gb=(0, .8), bv=bw, ao_dist=.12, U_explicit=Ut), pack_prim("wheel", Vr, col_gb=(.25, 0), bv=bw, ao_dist=.10, U_explicit=Ur), pack_prim("wheel", Vn, col_gb=(.5, 0), U_explicit=Un)]
    if len(Vd): wheel.append(pack_prim("wheel", Vd, col_gb=(.75, 0), bv=bw, ao_dist=.10, U_explicit=Ud))
    O = (0, 0, 0)
    write_glb(os.path.join(OUT, f"formula_{name}.glb"), [("Body", O, merge_prims(body)), ("Interior", O, merge_prims(inside)), ("Steering", O, merge_prims(steer)),
        ("Wheel", O, merge_prims(wheel)), ("Arm", O, merge_prims([pack_prim("carbon", build_arm(cfg))]))])

def export_cockpit():
    cfg = TIERS["high"]; _, well = build_chassis(cfg); pad, seat, *_ = build_driver(cfg)
    dash = np.concatenate([blade([(-.20, .36, .600), (-.10, .425, .612), (0, .440, .616), (.10, .425, .612), (.20, .36, .600)], .030, .010, (0, 1, 0), 10, 14),
        both_x(box((.215, .10, .47), (.010, .055, .030), bevel=.004))])
    bv = bvh_of([well, pad, seat, dash])
    ck = [pack_prim("interior", V, slot(n), bv=bv, ao_dist=.35) for V, n in ((well, "carbon"), (pad, "suede"), (seat, "seat"), (dash, "carbon"))]
    ck += [pack_prim("interior", both_x(box((.215, .10 + d, .505), (.007, .007, .005), bevel=.002)), slot(c)) for d, c in ((-.03, "dial_r"), (0, "alu"), (.03, "accent"))]
    rim, (Vs, Us) = build_steering(True); bs = bvh_of([V for _, V in rim])
    st = [pack_prim("interior", V, (c + .5, .5), bv=bs, ao_dist=.03) for c, V in rim] + [pack_prim("display", Vs, U_explicit=Us)]
    write_glb(os.path.join(OUT, "formula_cockpit.glb"), [("Cockpit", (0, 0, 0), merge_prims(ck)), ("SteeringHi", (0, 0, 0), merge_prims(st))])

def export_shadow():
    cfg = TIERS["rival"]; q = parts_of(cfg)
    V = [q["paint"][0], q["paint"][2], q["accent"][0], box((0, 2.30, .16), (.95, .20, .05)), box((0, -2.22, .82), (.51, .22, .09)), box((0, -.45, .07), (.78, 1.35, .02)), q["paint"][1]]
    V.append(blade([(-.28, -.44, .645), (-.29, -.10, .77), (-.13, .30, .795), (.13, .30, .795), (.29, -.10, .77), (.28, -.44, .645)], .027, .021, (0, 0, 1), 4))
    for side in (-1, 1):
        for front, y, tr in ((True, AX, TRF / 2), (False, -AX, TRR / 2)):
            hw = .160 if front else .19; w, _ = lathe([(-hw, .001), (-hw, R_T * .96), (hw, R_T * .96), (hw, .001)], 12); V.append(outward(w) + A(side * tr, y, R_T))
    write_glb(os.path.join(OUT, "formula_shadow.glb"), [("ShadowProxy", (0, 0, 0), [pack_prim("trim", np.concatenate(V))])])

def export_rival():
    """The whole rival in one mesh and one draw. COLOR.g = part / 8: 0 paint, 1 accent, 2 carbon, 3 lamp, 4 wheel (COLOR.b = which / 8), 5 wing ends, 6 dark, 7 visor."""
    cfg = TIERS["rival"]; q = parts_of(cfg); pad, _, suit, _, _, helm, visor = build_driver(cfg); arm = build_arm(cfg); arms = []
    for side in (-1, 1):
        for y in (AX, -AX):
            a = arm.copy()
            if side < 0: a[..., 0] *= -1; a = a[:, ::-1]
            arms.append(a + A(side * ARM_X, y, R_T))
    group = [(0, q["paint"]), (1, q["accent"] + [helm]), (2, q["carbon"][:4] + arms + [suit, pad, q["exhaust"], q["glass"]]), (5, q["wingp"]), (3, [q["tail"], q["front"]]), (6, q["dark"] + [q["well"]]), (7, [visor])]
    bv = bvh_of([V for k, g in group if k in (0, 1, 2, 5) for V in g])
    prims = [pack_prim("rival", V, (0, 0), (k / 8, 0), bv if k in (0, 2) else None, .4) for k, g in group for V in g if len(V)]
    (Vt, _), (Vr, _), (Vn, _), _ = build_wheel(cfg); W = np.concatenate([Vt, Vr, Vn])
    for w in range(4):
        v = W.copy()
        if w & 1: v[..., :2] *= -1
        prims.append(pack_prim("rival", v, (0, 0), (.5, w / 8)))
    log("rival parts", {n: sum(len(v) for v in (g if isinstance(g, list) else [g])) for n, g in q.items()}, "carbon", [len(v) for v in q["carbon"]], "arms", len(arm) * 4, "wheels", len(W) * 4, "man", len(suit) + len(helm) + len(pad) + len(visor))
    write_glb(os.path.join(OUT, "formula_rival.glb"), [("Rival", (0, 0, 0), merge_prims(prims))])

def export_tex_and_dims():
    """Soft contact-shadow texture under the F1 floor, wings and four open slick tyres + formula_dims.json."""
    H, W = 128, 64
    y = np.linspace(-3.1, 3.1, H)[:, None]   # along car (-Y tail .. +Y nose; PlaneMesh Z = -Y!)
    x = np.linspace(-1.7, 1.7, W)[None, :]
    # Floor & sidepod shadow + front/rear wing shadows + 4 open tyre blobs
    floor_s = ss(0.88, 0.52, np.abs(x)) * ss(-2.25, -1.75, -y) * ss(1.65, 1.10, -y)
    nose_s = ss(0.28, 0.08, np.abs(x)) * ss(-2.60, -1.10, y) * ss(2.70, 2.35, y)
    fwing_s = ss(1.02, 0.76, np.abs(x)) * np.exp(-((y - 2.25) / 0.30) ** 2) * 0.75
    rwing_s = ss(0.58, 0.36, np.abs(x)) * np.exp(-((y + 2.15) / 0.32) ** 2) * 0.70
    tyres_s = np.zeros_like(floor_s)
    for sx, tr, ay in ((-1, TRF * 0.5, AX), (1, TRF * 0.5, AX), (-1, TRR * 0.5, -AX), (1, TRR * 0.5, -AX)):
        tyres_s = np.maximum(tyres_s, np.exp(-(((x - sx * tr) / 0.24) ** 2 + ((y - ay) / 0.42) ** 2)) * 0.92)
    # Note: in Godot PlaneMesh, +Z is rear (-Y in working frame), so flip row order so nose is at -Z!
    sh = np.clip(np.maximum(np.maximum(floor_s * 0.95, nose_s * 0.7), np.maximum(np.maximum(fwing_s, rwing_s), tyres_s)), 0.0, 1.0)
    sh = sh[::-1]
    save_png(os.path.join(OUT, "tex_contact.png"), np.repeat(sh[..., None], 3, axis=2))

    # Steering axis in Godot coords (+X right, +Y up, -Z front): steering shaft leans up & back (+Y, +Z)
    st_ax = [0.0, round(math.cos(WHEEL_A), 4), round(math.sin(WHEEL_A), 4)]
    st_piv = [round(float(WHEEL_C[0]), 4), round(float(WHEEL_C[2]), 4), round(float(-WHEEL_C[1]), 4)]
    dims = dict(
        wheelbase=round(AX * 2.0, 4),
        track_front=TRF,
        track_rear=TRR,
        radius_front=R_T,
        radius_rear=R_T,
        length=round(YF - YR, 4),
        width=2.00,
        height=0.98,
        tyre_width=0.38,
        width_mirrors=2.00,
        arm_x=ARM_X,
        front_overhang_z=round(-YF, 4),
        rear_z=round(-YR, 4),
        steer_pivot=st_piv,
        steer_axis=st_ax,
        eye=[0.0, 0.705, 0.13],
    )
    with open(os.path.join(OUT, "formula_dims.json"), "w") as f:
        json.dump(dims, f, indent=2)
    log("wrote formula_dims.json and tex_contact.png")

for target in ARGS:
    if target in ("high", "all"): export_tier("high")
    if target in ("medium", "all"): export_tier("medium")
    if target in ("low", "all"): export_tier("low")
    if target in ("cockpit", "all"): export_cockpit()
    if target in ("shadow", "all"): export_shadow()
    if target in ("rival", "all"): export_rival()
    if target in ("tex", "all"): export_tex_and_dims()
