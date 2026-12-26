"""Drive Odyssey bus. Run:  HEAVY_MAX=280 tools/heavy.sh blender -P bus/src/make_bus.py -- <high|medium|low|cockpit|shadow|tex|all>
An original single-deck intercity coach, modelled entirely by this script: no source files, no real maker's shapes, names or logos.
Body: one smooth shell S(side, t, h). t = metres along the outline from the front centre to the rear centre, h = height (metres up to
the shoulder, then along the roof curve). Windows, doors, lamps and arches are polygons in (t, h); a constrained triangulation cuts
them out, so their edges are crisp and the shading stays that of the smooth shell.
Vertex data: trim/interior UV.x = palette index + .5 (colours in bus_visual.gd); paint UV = (round the bus 0..1, height 0..1);
lamps COLOR.g = lamp kind / 10, COLOR.b = side. COLOR.r is always ambient occlusion."""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from buslib import *

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))); OUT = os.path.join(ROOT, "bus")
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["all"]

# ---------------------------------------------------------------- dimensions
W, YC, YR, FD, RD = 1.25, 4.53, -5.05, .62, .30          # half width, where the nose and the tail curves start, their depths
AXF, AXR, R_T, TW = 2.8, -2.8, .50, .30                  # axles, tyre radius and width
TRF, TRR = 2.08, 1.77                                    # track; a rear "wheel" is a pair, so its centre sits further in
ARCH, HB, HS, RS, FE = .615, .32, 2.72, .24, math.radians(82)      # arch radius, sill, shoulder height, shoulder radius and sweep
HE = HS + RS * FE; HMAX = 3.2; CROWN = .07
FLOOR = 1.13; DX = -.62; EYE = (DX, 3.92, 1.93); WHEEL_C = A(DX, 4.47, 1.53); WHEEL_A = math.radians(31)
P = dict(plastic=0, gloss=1, steel=2, mesh=3, chrome=4, mirror=5, rubber=6, mat=7, plate=8, text=9, grey=10)
I = dict(plastic=0, gloss=1, steel=2, seat=3, seat2=4, ceiling=5, alu=6, wall=7, rail=8, floor=9, rubber=10, dash=11, white=12, cover=15)
HEAD, TAIL, IND, MARK, BOARD, STOP3, FOG, REFL = 0, 1, 2, 3, 4, 5, 6, 7
PLACES = ["DRIVE ODYSSEY", "COAST CIRCUIT", "DESERT CANYON", "RED CROSSROADS", "GORGE BRIDGE", "NIGHT CITY", "CENTRAL AVENUE", "OLD TOWN", "SNOW MOUNTAINS", "EAGLE PASS", "FROZEN LAKE",
          "TROPICAL ISLAND", "HARBOUR VILLAGE", "PALM BEACH", "GREEN COUNTRYSIDE", "ORCHARD FARM"]
T = dict(high=dict(nf=16, nr=9, arch=32, rnd=5, arc=7, off=1., seg=64, rows=9), medium=dict(nf=8, nr=5, arch=16, rnd=2, arc=3, off=1., seg=32, rows=9), low=dict(nf=7, nr=4, arch=13, rnd=2, arc=3, off=1., seg=22, rows=9))

# ---------------------------------------------------------------- the shell
def quarter(n, d):
    """superellipse quarter, arc length table: s, x / W, depth fraction"""
    a = np.linspace(0, .97, 1500); x = np.r_[a, (1 - np.linspace(.03 ** .25, 0, 1500) ** 4)]; x = np.unique(x); y = np.maximum(1 - x ** n, 0) ** (1 / n); s = np.r_[0, np.cumsum(np.hypot(np.diff(x) * W, np.diff(y) * d))]; return s, x, y
QF, QR = quarter(2.8, FD), quarter(4., RD); TF, TR = QF[0][-1], QR[0][-1]; LS = YC - YR; TT = TF + LS + TR
_h = np.linspace(HB, HE, 1200); _p = np.clip((_h - HS) / RS, 0, None)
def _tab(pts, top): v = np.interp(_h, *zip(*pts)) - top * (1 - np.cos(_p)); k = np.exp(-.5 * (np.arange(-30, 31) / 12.) ** 2); k /= k.sum(); e = np.r_[2 * v[0] - v[30:0:-1], v, 2 * v[-1] - v[-2:-32:-1]]; return np.convolve(e, k, "valid")
TAB = dict(w=_tab([(HB, 1.205), (.58, 1.25), (1.35, 1.25), (HS, 1.185)], RS), f=_tab([(HB, .57), (.62, .62), (1.2, .62), (HS, .33)], .20), r=_tab([(HB, .27), (.62, .30), (1.4, .30), (HS, .22)], .16), z=np.where(_h < HS, _h, HS + RS * np.sin(_p)))
def S0(side, t, h):
    t, h = np.broadcast_arrays(np.asarray(t, float), np.asarray(h, float)); w, f, r, z = (np.interp(h, _h, TAB[k]) for k in "wfrz"); ta = np.abs(t); u = TT - t
    x = np.where(ta < TF, np.interp(ta, QF[0], QF[1]) * np.sign(t + 1e-12), np.where(u < TR, np.interp(np.abs(u), QR[0], QR[1]) * np.sign(u + 1e-12), 1.)) * w
    y = np.where(ta < TF, YC + f * np.interp(ta, QF[0], QF[2]), np.where(u < TR, YR - r * np.interp(np.abs(u), QR[0], QR[2]), YC - (t - TF))); return np.stack([x * side, y, z], -1)
def S(side, t, h):
    """position and outward normal"""
    e = .004; h = np.asarray(h, float); a = S0(side, np.asarray(t) + e, h) - S0(side, np.asarray(t) - e, h); b = S0(side, t, np.minimum(h + e, HE)) - S0(side, t, np.maximum(h - e, HB)); n = np.cross(b, a) * side; return S0(side, t, h), n / np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-12)
ty = lambda y: TF + YC - y
tx = lambda x: float(np.interp(x / W, QF[1], QF[0]))
trx = lambda x: TT - float(np.interp(x / W, QR[1], QR[0]))
front_y = lambda x, h: YC + np.interp(h, _h, TAB["f"]) * max(1 - (abs(x) / np.interp(h, _h, TAB["w"])) ** 2.8, 0) ** (1 / 2.8)

def ribbon(lo, hi): return np.array(list(lo) + list(hi)[::-1], float)
def lamp_uv(lo, hi):
    lo, hi = np.array(lo, float), np.array(hi, float); t0, t1 = min(lo[0, 0], hi[0, 0]), max(lo[-1, 0], hi[-1, 0])
    def f(q): b, a = np.interp(q[:, 0], lo[:, 0], lo[:, 1]), np.interp(q[:, 0], hi[:, 0], hi[:, 1]); return np.stack([(q[:, 0] - t0) / (t1 - t0), np.clip((q[:, 1] - b) / np.maximum(a - b, .005), 0, 1)], 1)
    return f
def rect_uv(t0, h0, t1, h1, flip): return lambda q: np.stack([(t1 - q[:, 0]) / (t1 - t0) if flip else (q[:, 0] - t0) / (t1 - t0), (q[:, 1] - h0) / (h1 - h0)], 1)

HEAD_LO = [(tx(.50), .86), (tx(.80), .83), (tx(1.08), .85), (TF - .02, .92), (TF + .13, 1.01)]
HEAD_HI = [(tx(.50), .92), (tx(.80), .985), (tx(1.08), 1.03), (TF - .02, 1.06), (TF + .13, 1.065)]
IND_LO = [(tx(.62), .775), (tx(.9), .765), (tx(1.12), .785), (TF + .0, .85)]
IND_HI = [(tx(.62), .805), (tx(.9), .80), (tx(1.12), .825), (TF + .0, .885)]
def windows(side):
    """glass panes along one side: (y0, y1) front to rear"""
    ys = np.linspace(3.24, -4.78, 7) if side > 0 else np.linspace(3.24, -4.78, 7); return [(a - .035, b + .035) for a, b in zip(ys[:-1], ys[1:])]
def pane(y0, y1, h0=1.44, h1=2.60):
    """the last pane is cut off along a rising line: the bus's own little kick at the back"""
    lim = lambda y: h0 + max(0., (-3.72 - y)) * .62
    p = [(ty(y0), lim(y0))] + ([(ty(-3.72), h0)] if y0 > -3.72 > y1 else []) + [(ty(y1), lim(y1)), (ty(y1), h1), (ty(y0), h1)]; return p
def regions(side, tier):
    k = T[tier]["rnd"]; hi = tier != "low"; o = T[tier]["off"]; R = []
    def add(name, poly, mat, pal=0, d=0., uv=None, kind=0): R.append(dict(name=name, poly=np.array(poly, float), mat=mat, pal=pal, d=d * o, uv=uv, kind=kind))
    for y in (AXF, AXR): n = T[tier]["arch"]; a = np.linspace(math.pi, 0, n); add("hole", [(ty(y) - ARCH, HB - .02)] + [(ty(y) + ARCH * math.cos(q), .5 + ARCH * math.sin(q)) for q in a] + [(ty(y) + ARCH, HB - .02)], None)
    # front
    add("board", rrect(-.8, 2.41, tx(.80), 2.60, 0), "light", d=.012, uv=lambda q: np.stack([.5 - side * np.interp(q[:, 0], QF[0], QF[1]) * W / 1.6, (q[:, 1] - 2.41) / .19], 1), kind=BOARD)
    ws = round_poly([(-.6, 1.32), (TF - .10, 1.32), (TF - .03, 2.35), (-.6, 2.35)], [0, .13, .10, 0], k); add("wind", ws, "glass", d=.012, kind=0)
    add("head", ribbon(HEAD_LO, HEAD_HI), "light", d=.006, uv=lamp_uv(HEAD_LO, HEAD_HI), kind=HEAD)
    add("ind", ribbon(IND_LO, IND_HI), "light", d=.004, uv=lamp_uv(IND_LO, IND_HI), kind=IND)
    add("intake", round_poly([(-.6, .47), (tx(.66), .47), (tx(.74), .64), (-.6, .64)], [0, .04, .04, 0], k), "trim", P["mesh"], .05)
    add("fog", rrect(tx(.86), .50, tx(1.02), .60, .03, k), "light", d=.02, uv=rect_uv(tx(.86), .50, tx(1.02), .60, False), kind=FOG)
    if hi: add("clear", rrect(tx(.80), 2.775, tx(.93), 2.805, 0), "light", uv=rect_uv(tx(.80), 2.775, tx(.93), 2.805, False), kind=MARK)
    # mask: one black visor from the lamps to the roof edge, running into the side windows
    top = 2.665
    mask = [(-.6, 1.05), (tx(.42), 1.045), (tx(1.0), 1.12), (TF + .02, 1.20), (TF + .16, 1.27)]
    if side > 0:
        d0, d1 = ty(4.33), ty(3.50)
        for a, b, r in ((1.27, 2.53, .07), (.56, 1.17, .07)): add("doorglass", rrect(d0 + .075, a, d1 - .075, b, r, k), "glass", d=.016, kind=2)
        add("door", rrect(d0, .40, d1, 2.60, .05, k), "trim", P["gloss"], .010)
        band = mask + [(ty(3.36), 1.27), (ty(3.27), 1.385), (ty(-3.70), 1.385), (ty(-4.93), 2.13), (ty(-4.93), top), (-.6, top)]
    else:
        add("driverglass", round_poly([(ty(4.42), 1.30), (ty(3.36), 1.30), (ty(3.36), 2.60), (ty(4.37), 2.60)], .07, k), "glass", d=.012, kind=1)
        band = mask + [(ty(3.42), 1.235), (ty(3.24), 1.385), (ty(-3.70), 1.385), (ty(-4.93), 2.13), (ty(-4.93), top), (-.6, top)]
    ps = windows(side); y0 = ps[0][0]; add("sideboard", rrect(ty(y0) + .06, 2.36, ty(y0) + 1.02, 2.52, 0), "light", d=.012, uv=rect_uv(ty(y0) + .06, 2.36, ty(y0) + 1.02, 2.52, side > 0), kind=BOARD)
    for i, (a, b) in enumerate(ps): add("side", round_poly(pane(a, b), .06, k), "glass", d=.012, kind=2)
    # rear
    add("rearboard", rrect(trx(.36), 2.44, TT + .8, 2.58, 0), "light", d=.012, uv=lambda q: np.stack([.5 + side * np.interp(np.clip(TT - q[:, 0], 0, 9), QR[0], QR[1]) * W / .72, (q[:, 1] - 2.44) / .14], 1), kind=BOARD)
    add("rearglass", round_poly([(trx(1.00), 1.86), (TT + .6, 1.78), (TT + .6, 2.38), (trx(.98), 2.38)], [.10, 0, 0, .10], k), "glass", d=.012, kind=2)
    lo, up = [(trx(1.17), 1.02), (trx(1.03), 1.02)], [(trx(1.17), 1.64), (trx(1.03), 1.64)]
    add("tail", round_poly(ribbon([(trx(1.18), 1.02), (trx(1.02), 1.04)], [(trx(1.18), 1.70), (trx(1.02), 1.62)]), .03, k), "light", d=.004, uv=rect_uv(trx(1.18), 1.02, trx(1.02), 1.70, False), kind=TAIL)
    add("stop3", rrect(trx(.42), 2.625, TT + .6, 2.65, 0), "light", uv=rect_uv(trx(.42), 2.625, TT + .42, 2.65, False), kind=STOP3)
    add("rearmask", round_poly([(trx(1.10), 1.74), (TT + .6, 1.69), (TT + .6, 2.68), (trx(1.06), 2.68)], [.08, 0, 0, .06], k), "trim", P["gloss"], .004)
    add("engine", round_poly([(trx(.84), .70), (TT + .6, .70), (TT + .6, 1.44), (trx(.90), 1.44)], [.05, 0, 0, .05], k), "trim", P["mesh"], .035)
    add("plate", rrect(trx(.27), .50, TT + .6, .61, 0), "trim", P["plate"], .008)
    add("reflect", rrect(trx(1.10), .49, trx(.90), .535, 0), "light", uv=rect_uv(trx(1.10), .49, trx(.90), .535, False), kind=REFL)
    # sides
    if side < 0: add("vent", rrect(ty(-3.78), .82, ty(-4.78), 1.24, .03, k), "trim", P["mesh"], .03)
    if hi:
        for y in (1.55, 0., -1.55): add("marker", rrect(ty(y) - .055, .60, ty(y) + .055, .635, 0), "light", uv=rect_uv(ty(y) - .055, .60, ty(y) + .055, .635, False), kind=MARK)
    add("band", round_poly(band, [0] + [.10] * (len(band) - 3) + [.05, 0], k if k < 3 else 3), "trim", P["gloss"], .0)
    add("sill", [(-.6, HB - .02), (TT + .6, HB - .02), (TT + .6, .435), (-.6, .435)], "trim", P["plastic"], .006)
    return R

def shell(side, tier):
    """[(region or None for paint, q [n,3,2], V, N)] plus wall quads between regions of different depth"""
    q = T[tier]; R = regions(side, tier); outer = A([0, HB], [TT, HB], [TT, HE], [0, HE]); step = TF / q["nf"]
    curved = lambda p: dense(p, step) if (p[:, 0].min() < TF + .1 or p[:, 0].max() > TT - TR - .1) else p
    loops = [outer] + [np.clip(curved(r["poly"]), [0, HB], [TT, HE]) for r in R]; keep = []
    for l in loops:
        d = np.abs(np.diff(np.r_[l, l[:1]], axis=0)).sum(1) > 1e-6; keep.append(l[d])
    rows = [.58, 1.35 if tier != "low" else 1.25, HS] + list(HS + (HE - HS) * np.arange(1, q["arc"]) / q["arc"]); lines = [A([0, h], [TT, h]) for h in rows]
    cf = np.linspace(0, TF, q["nf"] + 1)[1:]; cr = TT - np.linspace(0, TR, q["nr"] + 1)[1:]
    for c in list(cf) + list(cr) + ([ty(y) for y in np.arange(4., -5., -1.)] if tier != "low" else [ty(y) for y in (1.4, 0, -1.4)]): lines.append(A([c, HB], [c, HE]))
    v, f = cdt(keep, lines); f = np.array(f); c = v[f].mean(1); area = np.abs(np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])); ok = (area > 1e-9) & (c[:, 0] > 0) & (c[:, 0] < TT); f, c = f[ok], c[ok]
    rid = np.full(len(f), -1)
    for i, r in enumerate(R): m = (rid < 0) & inside(c, r["poly"]); rid[m] = i
    f = f[:, ::-1] if side > 0 else f
    # shell triangles, each pushed in to its region's depth
    out = []; dep = np.array([(.055 * (1 if q["off"] else .6) if r["mat"] is None else r["d"]) for r in R] + [0.]); Pv, Nv = S(side, v[:, 0], v[:, 1])
    for i in range(-1, len(R)):
        m = rid == i
        if not m.any() or (i >= 0 and R[i]["mat"] is None): continue
        g = f[m]; out.append((R[i] if i >= 0 else None, v[g], Pv[g] - Nv[g] * dep[i], Nv[g]))
    # walls
    E = {}
    for j, t in enumerate(f):
        for a, b in ((t[0], t[1]), (t[1], t[2]), (t[2], t[0])): E.setdefault((min(a, b), max(a, b)), []).append((j, a, b))
    wall = []; frame = []
    for (_, _), l in E.items():
        if len(l) != 2: continue
        (j, a, b), (k, _, _) = l; d0, d1 = dep[rid[j]], dep[rid[k]]
        gl = [rid[x] >= 0 and R[rid[x]]["mat"] == "glass" for x in (j, k)]; ho = [rid[x] >= 0 and R[rid[x]]["mat"] is None for x in (j, k)]
        if gl[0] != gl[1] and not any(ho): frame.append((a, b) if gl[1] else (b, a))
        if abs(d0 - d1) < 1e-5: continue
        if d0 > d1: a, b, d0, d1 = b, a, d1, d0       # a->b runs along the shallower triangle; the wall faces into the deep side
        A0, B0, A1, B1 = Pv[a] - Nv[a] * d0, Pv[b] - Nv[b] * d0, Pv[a] - Nv[a] * d1, Pv[b] - Nv[b] * d1; wall += [(B0, A0, A1), (B0, A1, B1)]
    fr = []
    for a, b in frame:                                 # reveal between the glass and the inner skin
        A0, B0, A1, B1 = Pv[a] - Nv[a] * .012, Pv[b] - Nv[b] * .012, Pv[a] - Nv[a] * .055, Pv[b] - Nv[b] * .055; fr += [(B0, A0, A1), (B0, A1, B1)]
    ring = np.unique(np.round(v[np.abs(v[:, 1] - HE) < 1e-6][:, 0], 6)); return out, np.array(wall).reshape(-1, 3, 3), np.array(fr).reshape(-1, 3, 3), ring

def seg_dist(p, ring):
    a, b = ring, np.roll(ring, -1, 0); d = b - a; L = np.maximum((d * d).sum(1), 1e-12); r = np.full(len(p), 9.)
    for i in range(len(a)): u = np.clip(((p - a[i]) @ d[i]) / L[i], 0, 1); r = np.minimum(r, np.linalg.norm(p - a[i] - u[:, None] * d[i], axis=1))
    return r
def roof(tier, rr, rl):
    a, b = S0(1, rr, HE), S0(-1, rl, HE); ring = np.concatenate([a, b[::-1][1:-1]])[:, :2]; z0 = a[0, 2]; k = dict(high=[.97, .86, .62, .32], medium=[.93, .72, .36], low=[.75])[tier]
    pts = [(s * f * 1.04, y) for y in np.linspace(4.45, -4.9, dict(high=11, medium=7, low=4)[tier]) for f in k for s in (-1, 1)] + [(0, y) for y in np.linspace(4.6, -5., dict(high=11, medium=7, low=4)[tier])]
    v, f = cdt([ring], [], pts); f = [t for t in f if inside(v[list(t)].mean(0)[None], ring)[0]]; H = lambda p: z0 + CROWN * (1 - (1 - np.minimum(seg_dist(p, ring) / .95, 1)) ** 2); e = .01
    z = H(v); on = seg_dist(v, ring) < 1e-4; g = np.stack([(H(v + A(e, 0)) - H(v - A(e, 0))) / (2 * e), (H(v + A(0, e)) - H(v - A(0, e))) / (2 * e)], 1); n = np.c_[-g, np.ones(len(v))]
    c = v[on] * .995; dv = v[on] - c; dv /= np.maximum(np.linalg.norm(dv, axis=1, keepdims=True), 1e-9); q = np.zeros(on.sum())
    # on the rim take the shell's own normal, so no seam shows
    allp = np.concatenate([a, b]); alln = np.concatenate([S(1, rr, HE)[1], S(-1, rl, HE)[1]]); j = np.linalg.norm(v[on][:, None] - allp[None, :, :2], axis=2).argmin(1); n[on] = alln[j]; n /= np.linalg.norm(n, axis=1, keepdims=True)
    P3 = np.c_[v, z]; f = np.array(f); V, N = P3[f], n[f]; fl = face_n(V)[:, 2] < 0; V[fl], N[fl] = V[fl][:, ::-1], N[fl][:, ::-1]
    U = np.stack([.5 + V[..., 0] * 0 + np.sign(V[..., 0].mean(1, keepdims=True)) * ty(V[..., 1]) / (2 * TT), np.full(V.shape[:2], (HE + .1 - HB) / (HMAX - HB))], -1); return V, N, U

# ---------------------------------------------------------------- collected parts
class Bag:
    def __init__(s): s.g = {}; s.occ = []
    def add(s, mat, V, N=None, pal=None, U=None, C=None, angle=38., occ=True, dist=.30):
        V = np.asarray(V, float)
        if not len(V): return
        if N is None: V, N = smooth(V, angle)
        if U is None: U = const(V, (pal or 0) + .5, 0.)
        if C is None: C = const(V, 0., 0.)
        if occ: s.occ.append(V)
        s.g.setdefault(mat, []).append((V, N, U, C, dist))
    def out(s, mats, extra=(), rays=24):
        bv = bvh_of(s.occ + list(extra)); r = []
        for m in mats:
            if m not in s.g: continue
            L = []
            for V, N, U, C, d in s.g[m]:
                a = ao(V, N, bv, d, rays) if d > 0 else np.full(V.shape[:2], -d if d < 0 else 1.)      # d < 0: one even shade, for long thin triangles
                if m == "paint": a = np.maximum(a, a.max(1, keepdims=True) * .72)
                L.append((V, N, U, np.concatenate([a[..., None], C], -1)))
            r.append((m, *[np.concatenate([l[i] for l in L]) for i in range(4)]))
        return r

def paint_uv(side, q): return np.stack([.5 + side * q[..., 0] / (2 * TT), (q[..., 1] - HB) / (HMAX - HB)], -1)
def on(side, t, h, lift=0.): p, n = S(side, t, h); return p + n * lift, n
def bar(side, ts, hs, half, depth, lift=0.): p, n = S(side, np.array(ts, float), np.array(hs, float)); return strip(p, n, half, depth, lift)
def fbar(x0, x1, h, half, depth, n, lift=0.):
    """bar across the front from x0 to x1 (- = left)"""
    xs = np.linspace(x0, x1, n); hs = np.broadcast_to(h, (n,)); q = [S(1 if x >= 0 else -1, tx(abs(x)), k) for x, k in zip(xs, hs)]; return strip([a[0] for a in q], [a[1] for a in q], half, depth, lift)
def rbar(x0, x1, h, half, depth, n, lift=0.):
    xs = np.linspace(x0, x1, n); q = [S(1 if x >= 0 else -1, trx(abs(x)), h) for x in xs]; return strip([a[0] for a in q], [a[1] for a in q], half, depth, lift)

def exterior(tier):
    B = Bag(); hi, md = tier == "high", tier != "low"; q = T[tier]; rings = {}; skin = []
    for side in (1, -1):
        parts, wall, fr, rings[side] = shell(side, tier)
        for r, uv, V, N in parts:
            if r is None: B.add("paint", V, N, U=paint_uv(side, uv), dist=.22); skin.append((V, N, uv, None)); continue
            if r["mat"] == "glass": B.add("glass", V, N, U=uv.copy(), C=const(V, r["kind"] / 10, 0.), occ=False, dist=0.); continue
            if r["mat"] == "light": f = uv.reshape(-1, 2); B.add("light", V, N, U=r["uv"](f).reshape(uv.shape), C=const(V, r["kind"] / 10, max(side, 0)), dist=0.)
            else: B.add("trim", V, N, pal=r["pal"])
            skin.append((V, N, uv, r))
        if len(wall): B.add("trim", wall, pal=P["plastic"], occ=False, dist=.12)
        B.reveal = getattr(B, "reveal", []) + [fr]
    V, N, U = roof(tier, rings[1], rings[-1]); B.add("paint", V, N, U=U, dist=.35)
    B.skin = skin
    # roof: air conditioning pod, hatches, low rails
    pv = const(np.zeros((1, 3, 3)), .5, (HE + .12 - HB) / (HMAX - HB))
    pod = prism([(2.05, 2.98), (1.85, 3.15), (1.6, 3.2), (-1.15, 3.2), (-1.5, 3.13), (-1.7, 2.98)], -.80, .80, .06 if md else 0.); V, N = smooth(pod, 50); B.add("paint", V, N, U=np.broadcast_to(pv[:1, :1], V.shape[:2] + (2,)).copy())
    if md:
        for y in (1.0, .2, -.6): V, _ = lathe([(3.202, .30), (3.202, .001)], 20 if hi else 12); V = np.stack([V[..., 1], V[..., 2] + y, V[..., 0]], -1); V = V if face_n(V)[0, 2] > 0 else V[:, ::-1]; B.add("trim", V, pal=P["mesh"], dist=0.); V, _ = lathe([(3.195, .345), (3.215, .335), (3.215, .30), (3.200, .295)], 20 if hi else 12); V = np.stack([V[..., 1], V[..., 2] + y, V[..., 0]], -1); B.add("trim", outward(V) if False else V * 1., pal=P["plastic"], dist=0.)
        for y in (3.1, -2.9): B.add("trim", box((0, y, 3.03), (.36, .36, .035), .02), pal=P["grey"])
    # front: grille bars, name, wipers, plate
    n = dict(high=11, medium=7, low=5)[tier]
    if md:
        for h in (.505, .555, .605): B.add("trim", fbar(-.68, .68, h, .011, .035, n, -.045), pal=P["plastic"])
        B.add("trim", fbar(-.41, .41, 1.075, .004, .006, n), pal=P["chrome"], dist=0.)
        for h, k in ((.755, 0),): B.add("trim", fbar(-.60, .60, h, .004, .003, n), pal=P["mat"], dist=0.)
        g = text("DRIVE ODYSSEY", .105, 1.45, 2 if hi else 1, .001); pt = lambda x, y, s=1: S(1 if x >= 0 else -1, tx(abs(x)), 1.175 + y); V = np.array([[(lambda a: a[0] + a[1] * .004)(pt(-p[0], p[1])) for p in t] for t in g]); V = V if (face_n(V)[:, 1].mean() > 0) else V[:, ::-1]; B.add("trim", V, const(V, 0., 1., 0.), pal=P["chrome"], occ=False, dist=0.)
        g = text("ODYSSEY 1", .075, 1.2, 1); V = np.array([[(lambda a: a[0] + a[1] * -.004)(S(1 if p[0] >= 0 else -1, trx(abs(p[0])), .555 + p[1])) for p in t] for t in g]); V = V if (face_n(V)[:, 1].mean() < 0) else V[:, ::-1]; B.add("trim", V, const(V, 0., -1., 0.), pal=P["text"], occ=False, dist=0.)
        for x0, x1 in ((-.95, -.08), (.06, .93)):
            B.add("trim", fbar(x0, x1, 1.40, .012, .022, n, .004), pal=P["rubber"], occ=False, dist=0.); B.add("trim", fbar(x1 - .02, (x0 + x1) / 2, np.linspace(1.27, 1.405, n), .010, .018, n, .022), pal=P["plastic"], occ=False, dist=0.)
    # rear: louvres over the engine, bumper step, exhaust
    for h in np.linspace(.78, 1.37, dict(high=9, medium=6, low=0)[tier]): B.add("trim", rbar(-.84, .84, h, .020, .022, max(n - 4, 3), -.034), pal=P["plastic"])
    if md:
        for h in np.linspace(.87, 1.19, 6 if hi else 4): B.add("trim", bar(-1, [ty(-3.79), ty(-4.77)], [h, h], .018, .02, -.028), pal=P["plastic"])
        B.add("trim", tube([(-.78, -5.05, .30), (-.78, -5.33, .30)], .055, 14 if hi else 8, False), pal=P["steel"]); B.add("trim", tube([(-.78, -5.33, .30), (-.78, -5.12, .30)], .048, 14 if hi else 8, False)[:, ::-1], pal=P["mat"], dist=0.)
        for side in (1, -1): B.add("trim", bar(side, [ty(3.24), ty(-3.7)], [1.36, 1.36], .006, .007), pal=P["chrome"], dist=0.)      # waist line
    if md:                                                                    # door: middle split, handle
        B.add("trim", bar(1, [ty(4.30), ty(3.53)], [1.22, 1.22], .012, .012, -.01), pal=P["plastic"], dist=0.); B.add("trim", bar(1, [ty(3.585)] * 2, [1.02, 1.42], .012, .028, -.01), pal=P["chrome"], dist=0.)
    # mirrors: arms from the roof edge, hanging in front of the screen
    for s in (1, -1):
        k = dict(high=8, medium=6, low=4)[tier]; path = [(s * 1.12, 4.62, 2.63), (s * 1.24, 4.95, 2.66), (s * 1.34, 5.17, 2.60), (s * 1.36, 5.21, 2.42)]
        if hi: path = [tuple(np.array([np.interp(u, range(4), [p[c] for p in path]) for c in range(3)])) for u in np.linspace(0, 3, 9)]
        B.add("trim", tube(path, .026, k), pal=P["gloss"])
        B.add("trim", box((s * 1.36, 5.20, 2.17), (.115, .075, .26), .045 if md else 0., rz(-s * .16)), pal=P["gloss"])
        r = rz(-s * .16); f = lambda x, z: tuple(A(s * 1.36, 5.20, 2.17) + r @ A(x, -.0765, z)); V = quads([[f(-.085, -.20), f(-.085, .20)], [f(.085, -.20), f(.085, .20)]]); V = V if face_n(V)[0, 1] < 0 else V[:, ::-1]; B.add("trim", V, pal=P["mirror"], dist=0., occ=False)
    # underside and wheel wells
    zf = .36; ys = [5.0, AXF + ARCH, AXF - ARCH, AXR + ARCH, AXR - ARCH, -5.2]
    for a, b in ((ys[0], ys[1]), (ys[2], ys[3]), (ys[4], ys[5])): V = quads([[(-1.17, a, zf), (-1.17, b, zf)], [(1.17, a, zf), (1.17, b, zf)]]); V = V if face_n(V)[0, 2] < 0 else V[:, ::-1]; B.add("trim", V, pal=P["mat"], dist=0.)
    for y in (AXF, AXR):
        for s in (1, -1):
            m = dict(high=14, medium=10, low=6)[tier]; an = np.linspace(-.24, math.pi + .24, m + 1); xo, xi = s * 1.19, s * (.62 if y > 0 else .50); L = ARCH - .004
            V = quads([[(xi, y + L * math.cos(a), .5 + L * math.sin(a)), (xo, y + L * math.cos(a), .5 + L * math.sin(a))] for a in an]); c = A(0, y, .5); fl = (face_n(V) * (V.mean(1) - c) * A(0, 1, 1)).sum(1) > 0; V[fl] = V[fl][:, ::-1]
            B.add("trim", V, pal=P["mat"], occ=False, dist=0., C=None); d = np.array([[(xi, y, .3), (xi, y + L * math.cos(a), .5 + L * math.sin(a)), (xi, y + L * math.cos(b), .5 + L * math.sin(b))] for a, b in zip(an[:-1], an[1:])]); fl = face_n(d)[:, 0] * s < 0; d[fl] = d[fl][:, ::-1]; B.add("trim", d, pal=P["mat"], occ=False, dist=0.)
            if md:                                                            # rubber lip round the arch
                a = np.linspace(0, math.pi, T[tier]["arch"]); p, nn = S(s, ty(y) + (ARCH + .012) * np.cos(a), .5 + (ARCH + .012) * np.sin(a)); B.add("trim", strip(p, nn, .018, .016), pal=P["plastic"], dist=0.)
    return B

# ---------------------------------------------------------------- inside
def seat(tier, x, y, w=.43):
    """[(pal, V)] facing forward, on the floor at (x, y)"""
    f = FLOOR; o = []
    if tier == "low": return [("seat", prism([(y - .06, f + .40), (y - .30, f + 1.02), (y - .20, f + 1.02), (y + .02, f + .52), (y + .40, f + .50), (y + .40, f + .36)], x - w / 2, x + w / 2)), ("cover", prism([(y - .30, f + 1.0), (y - .33, f + 1.15), (y - .24, f + 1.16), (y - .19, f + 1.0)], x - w * .40, x + w * .40))]
    bv = .035 if tier == "high" else 0.
    back = [(y - .02, f + .40), (y - .14, f + .42), (y - .335, f + 1.10), (y - .32, f + 1.16), (y - .25, f + 1.165), (y - .215, f + 1.10), (y - .19, f + .92), (y - .08, f + .60)]; cush = [(y - .08, f + .36), (y + .36, f + .38), (y + .42, f + .44), (y + .40, f + .50), (y + .20, f + .505), (y - .06, f + .47)]
    o += [("seat", prism(back, x - w / 2, x + w / 2, bv)), ("seat", prism(cush, x - w / 2, x + w / 2, bv))]
    o.append(("cover", prism([(y - .325, f + 1.02), (y - .345, f + 1.10), (y - .325, f + 1.175), (y - .245, f + 1.18), (y - .203, f + 1.10), (y - .19, f + .98), (y - .21, f + .98), (y - .25, f + 1.0)], x - w * .36, x + w * .36, 0.)))
    if tier == "high": o.append(("seat2", prism([(y - .195, f + .90), (y - .083, f + .60), (y - .070, f + .605), (y - .180, f + .905)], x - w * .30, x + w * .30))); o.append(("steel", box((x, y + .12, f + .18), (w * .4, .04, .19))))
    return o

def saloon(B, tier, ext, cockpit=False):
    """what is behind the glass"""
    lt = "medium" if tier == "high" else tier
    for V, N, uv, r in ext.skin:                          # inner skin: the shell again, turned inwards, so every window lines up
        m = (uv[..., 1].mean(1) > (.33 if cockpit else .80)) & (uv[..., 1].mean(1) < 2.76)
        if not m.any(): continue
        V, N, u = V[m], N[m], uv[m]; pal = np.where(u[..., 1].mean(1) < 1.35, I["wall"], I["ceiling"]); front = (u[..., 0].mean(1) < TF + .2); pal = np.where(front, I["plastic"], pal)
        q = V - N * (.055 - (r["d"] if r else 0.)); B.add("interior", q[:, ::-1], -N[:, ::-1], U=np.stack([np.repeat(pal[:, None] + .5, 3, 1), np.zeros((len(q), 3))], -1), dist=-.80)
    if tier != "low":
        for fr in ext.reveal: B.add("interior", fr, pal=I["rubber"], dist=0., occ=False)
    x = 1.16; y0, y1 = -5.05, 4.45; q = lambda a, b, c, d: quads([[a, b], [d, c]])
    def face(V, n): return V if face_n(V)[0] @ A(*n) > 0 else V[:, ::-1]
    B.add("interior", face(q((-x, 3.45, FLOOR), (x, 3.45, FLOOR), (x, y0, FLOOR), (-x, y0, FLOOR)), (0, 0, 1)), pal=I["floor"], dist=.6)
    B.add("interior", face(q((-x, 5.0, .82), (x, 5.0, .82), (x, 3.45, .82), (-x, 3.45, .82)), (0, 0, 1)), pal=I["floor"], dist=.6); B.add("interior", face(q((-x, 3.45, .82), (x, 3.45, .82), (x, 3.45, FLOOR), (-x, 3.45, FLOOR)), (0, 1, 0)), pal=I["alu"], dist=.3)
    # ceiling with a raised middle, luggage shelves with a light strip
    prof = [(-1.15, 2.64), (-.52, 2.66), (-.46, 2.73), (.46, 2.73), (.52, 2.66), (1.15, 2.64)]; yf = 4.75
    for a, b in zip(prof[:-1], prof[1:]):
        k = np.linspace(yf, y0, 7 if tier != "low" else 2); V = quads([[(a[0], y, a[1]), (b[0], y, b[1])] for y in k]); V = V if face_n(V)[0, 2] < 0 else V[:, ::-1]; B.add("interior", V, pal=I["ceiling"], dist=.5)
    for s in (1, -1):
        if tier == "low": continue
        p = [(s * 1.14, 2.42), (s * .98, 2.40), (s * .74, 2.46), (s * .72, 2.50), (s * 1.14, 2.50)]; L = np.array([[(px, y, pz) for px, pz in p] for y in (3.1, -4.9)]); V = quads(np.concatenate([L, L[:, :1]], 1)); c = L.reshape(-1, 3).mean(0); fl = (face_n(V) * (V.mean(1) - c) * A(1, 0, 1)).sum(1) < 0; V[fl] = V[fl][:, ::-1]; B.add("interior", V, pal=I["wall"], dist=.4)
        V = quads([[(s * .97, 3.1, 2.396), (s * .92, 3.1, 2.412)], [(s * .97, -4.9, 2.396), (s * .92, -4.9, 2.412)]]); V = V if face_n(V)[0, 2] < 0 else V[:, ::-1]; B.add("interior", V, pal=I["white"], dist=0., occ=False)
    rows = np.linspace(2.45, -4.45, 10)
    for r, y in enumerate(rows):
        for s in (1, -1):
            if tier == "low": it = seat("low", s * .465, y) + seat("low", s * .915, y)
            else: it = seat(lt if tier == "medium" or cockpit else tier, s * .465, y) + seat(lt if tier == "medium" or cockpit else tier, s * .915, y)
            for pal, V in it: B.add("interior", V, pal=I[pal], dist=.35, angle=50)
    if tier != "low":
        for s in (1, -1): B.add("interior", tube([(s * .24, 3.0, FLOOR), (s * .24, 3.0, 2.68)], .017, 6, False), pal=I["rail"]); B.add("interior", box((s * .70, 2.98, FLOOR + .42), (.44, .015, .42)), pal=I["wall"])

def dash(B, tier):
    """dashboard; full detail for the driver's view only"""
    full = tier == "cockpit"; n = 25 if full else 9 if tier != "low" else 5; G = []; ss = lambda a, b, v: (lambda k: k * k * (3 - 2 * k))(np.clip((v - a) / (b - a), 0, 1))
    for x in np.linspace(-1.15, 1.15, n):
        zt = 1.46 - .17 * ss(.02, .34, x); yd = 4.70 + .06 * ss(.02, .34, x); yf = front_y(x, zt) - .045; yd = min(yd, yf - .10); G.append([(x, yf, zt - .05), (x, max(yf - .09, yd + .06), zt), (x, yd + .05, zt), (x, yd + .012, zt - .012), (x, yd, zt - .045), (x, yd + .035, zt - .30), (x, yd + .16, .82)])
    V = quads(G); m = face_n(V)[len(V) // 2]; V = V if (face_n(V)[:, 2].mean() - face_n(V)[:, 1].mean()) > 0 else V[:, ::-1]; B.add("interior", V, pal=I["dash"], dist=.4, angle=60)
    hood = [(4.66, 1.40), (4.702, 1.42), (4.792, 1.595), (4.715, 1.612), (4.72, 1.632), (4.82, 1.640), (4.92, 1.56), (4.95, 1.40)]; B.add("interior", prism(hood, DX - .30, DX + .30, 0.), pal=I["dash"], dist=.25)
    if not full: return
    # instrument screen
    a, b = A(4.7035, 1.4225), A(4.788, 1.587); nn = A(-(b - a)[1], (b - a)[0]); nn /= np.linalg.norm(nn); a, b = a + nn * .003, b + nn * .003; c = [(DX - .245, *a), (DX + .245, *a), (DX + .245, *b), (DX - .245, *b)]; V = np.array([[c[0], c[1], c[2]], [c[0], c[2], c[3]]]); uv = A([0, 0], [1, 0], [1, 1], [0, 1]); B.add("display", V, const(V, 0., *nn), U=np.array([uv[[0, 1, 2]], uv[[0, 2, 3]]]), dist=0.)
    # angled wing panel right of the wheel: switches and a dark screen, plus two round vents
    r = rz(-.42) @ rx(-.45); o = A(DX + .455, 4.70, 1.475); B.add("interior", box(o, (.145, .05, .095), .012, r), pal=I["plastic"], dist=.2); put = lambda x, z, d=0.: o + r @ A(x, -.052 - d, z)
    B.add("interior", box(put(0, .035), (.115, .003, .040), .002, r), pal=I["gloss"], dist=0.)
    for i in range(6):
        for j in range(2): B.add("interior", box(put(-.10 + .04 * i, -.030 - .032 * j), (.0165, .005, .0125), .003, r), pal=I["wall"] if (i + j) % 5 else I["rail"] if j else I["seat2"], dist=0.)
        for j in range(2): B.add("interior", box(put(-.10 + .04 * i, -.030 - .032 * j, .0052), (.006, .0006, .0012), 0, r), pal=I["white"], dist=0.)
    for x in (.18, .50, .82):
        yy = 4.765; c = A(x, yy - .002, 1.20); V, _ = lathe([(0, .052), (-.012, .050), (-.012, .040), (.004, .036)], 24); V = np.stack([V[..., 1], V[..., 0], V[..., 2]], -1) + c; V = V if (face_n(V)[:, 1].mean() < 0) else V[:, ::-1]; B.add("interior", V, pal=I["alu"], dist=0.)
        for k in (-.018, 0, .018): B.add("interior", box(c + A(0, -.002, k), (.036, .004, .004)), pal=I["plastic"], dist=0.)
    B.add("interior", fbox := box((.46, 4.752, 1.26), (.62, .006, .008), .002), pal=I["alu"], dist=0.)
    # tray, ticket printer and its screen on the passenger side of the dash
    B.add("interior", box((.02, 4.60, 1.37), (.085, .075, .11), .015, rz(.35)), pal=I["plastic"], dist=.15); B.add("interior", box((.02 + .026, 4.60 - .072, 1.395), (.055, .003, .035), 0., rz(.35)), pal=I["gloss"], dist=0.)
    # side console with parking brake and switches, armrest
    B.add("interior", prism([(4.58, .82), (4.58, 1.23), (4.50, 1.255), (3.50, 1.255), (3.46, 1.23), (3.46, .82)], -1.16, -.97, .012), pal=I["dash"], dist=.3); B.add("interior", tube([(-1.06, 4.18, 1.25), (-1.06, 4.17, 1.315)], .012, 8), pal=I["steel"], dist=0.); B.add("interior", box((-1.06, 4.168, 1.325), (.02, .02, .018), .008), pal=I["rail"], dist=0.)
    for i in range(5): B.add("interior", box((-1.065, 4.28 + .045 * i, 1.258), (.028, .016, .006), .003), pal=I["wall"], dist=0.)
    # column, stalks
    ax = A(0, -math.sin(WHEEL_A), math.cos(WHEEL_A)); B.add("interior", tube([WHEEL_C - ax * .05, WHEEL_C - ax * .22, A(DX, 4.80, 1.05)], [.045, .05, .07], 14), pal=I["plastic"], dist=.2)
    for s in (1, -1): B.add("interior", tube([WHEEL_C - ax * .075, WHEEL_C - ax * .06 + A(s * .19, .03, .02)], [.009, .011], 8), pal=I["plastic"], dist=0.)
    # rails by the door, inside mirror, blind
    B.add("interior", tube([(1.02, 3.47, .85), (1.02, 3.47, 1.75), (1.05, 3.40, 1.85), (1.13, 3.36, 1.88)], .016, 8, False), pal=I["rail"]); B.add("interior", tube([(.50, 4.55, .85), (.50, 4.55, 1.55), (.56, 4.62, 1.62), (.95, 4.62, 1.62)], .016, 8, False), pal=I["rail"])
    B.add("interior", box((.10, 4.62, 2.36), (.17, .018, .065), .012, rx(-.12)), pal=I["plastic"], dist=0.); B.add("interior", box((.10, 4.602, 2.358), (.155, .002, .052), 0, rx(-.12)), pal=I["alu"], dist=0.)

def steering(tier):
    """local frame: Z towards the driver, +Y up the rim; origin at the hub"""
    o = []; k, m = dict(cockpit=(64, 12), high=(24, 6), medium=(16, 5), low=(10, 3))[tier]; R = .235; a = np.linspace(0, 2 * math.pi, k + 1)[:-1]; o.append(("rubber", tube(np.stack([R * np.cos(a), R * np.sin(a), 0 * a + .012], 1), .0165, m, closed=True)))
    lz = lambda pr, n: (lambda V: outward(np.stack([V[..., 1], V[..., 2], V[..., 0]], -1)))(lathe(pr, n)[0])
    full = tier == "cockpit"; o.append(("plastic", lz([(-.05, .035), (-.02, .075), (.004, .082), (.012, .070), (.014, .001)], 28 if full else 10)))
    for q in ((-8, 188, -65, -115) if full else (-8, 188)):
        q = math.radians(q); c, s = math.cos(q), math.sin(q); r = A([c, -s, 0], [s, c, 0], [0, 0, 1]); o.append(("plastic" if full else "steel", box(r @ A(.152, 0, .002), (.082, .017 if abs(math.cos(q)) > .5 else .013, .006), .004 if full else 0., r)))
        if full and abs(c) > .5: o.append(("alu", box(r @ A(.150, 0, .0085), (.060, .004, .001), 0, r)))
    if full:
        o.append(("alu", lz([(.0125, .034), (.0155, .033), (.0155, .029), (.013, .028)], 32))); g = text("DO", .030, 1.05, 2); V = np.concatenate([g, np.full(g.shape[:2] + (1,), .0152)], -1); o.append(("alu", V if face_n(V)[:, 2].mean() > 0 else V[:, ::-1]))
        for s in (1, -1):
            for i in range(3): o.append(("wall", box((s * (.055 + .0), -.022 + .02 * i, .0125), (.009, .007, .004), .002)))
    M = rx(-0.); up = A(0, math.cos(WHEEL_A), math.sin(WHEEL_A)); ax = A(0, -math.sin(WHEEL_A), math.cos(WHEEL_A)); M = np.stack([A(1, 0, 0), up, ax], 1); B = Bag()
    for pal, V in o: B.add("interior", V @ M.T, pal=I[pal], dist=.08, angle=45)
    return B.out(["interior"], rays=20)

def driver_seat(B, tier):
    for V, p in ((prism([(3.50, 1.02), (3.40, 1.06), (3.27, 1.78), (3.30, 1.90), (3.39, 1.90), (3.43, 1.78), (3.50, 1.30)], DX - .24, DX + .24, .03 if tier == "high" else 0.), "seat"), (prism([(3.42, 1.10), (3.95, 1.13), (3.98, 1.20), (3.90, 1.24), (3.45, 1.22)], DX - .25, DX + .25, .03 if tier == "high" else 0.), "seat"), (box((DX, 3.68, .96), (.16, .16, .15)), "plastic")): B.add("interior", V, pal=I[p], dist=.3, angle=50)

# ---------------------------------------------------------------- wheels. Left wheel: outer face at -X, origin at the hub
RIM = .287
def wheel(tier, rear):
    """COLOR = (occlusion, part: 0 tyre .25 rim .5 polished 1 blurred rim, tread flag)"""
    seg = T[tier]["seg"]; hi, md = tier == "high", tier != "low"; L = []; cx = -.16 if rear else 0.
    def tyre(c, full):
        hw = TW / 2; side = [(hw - .025, RIM - .006), (hw - .006, RIM + .02), (hw + .001, RIM + .07), (hw - .002, RIM + .135), (hw - .014, R_T - .028), (hw - .030, R_T - .010)] if hi else [(hw - .025, RIM - .006), (hw, RIM + .05), (hw - .004, R_T - .06), (hw - .030, R_T - .010)] if md else [(hw - .02, RIM - .006), (hw - .002, R_T - .10), (hw - .030, R_T - .010)]
        vs = lambda r: .765 + .22 * (r - RIM + .006) / (R_T - .010 - RIM + .006); tread = [(-(hw - .030), R_T - .010), (-(hw - .055), R_T - .001), (hw - .055, R_T - .001), (hw - .030, R_T - .010)] if md else [(-(hw - .030), R_T - .010), (hw - .030, R_T - .010)]
        for pr, kind in ([([(-x, r) for x, r in side], 0)] if True else []) + [(tread, 1)] + ([(side[::-1], 0)] if full else []):
            V, U = lathe([(x + c, r) for x, r in pr], seg); fl = (face_n(V) * (V.mean(1) - A(c, 0, 0)) * (A(1, 1, 1))).sum(1) < 0; V[fl], U[fl] = V[fl][:, ::-1], U[fl][:, ::-1]; i = U[..., 1].astype(int); arr = np.array(pr); vv = vs(arr[i, 1]) if not kind else .75 * ((arr[i, 0]) / TW + .5); uu = U[..., 0] * (12 if kind else 3); V2, N = V, None
            mid = np.array([0., 0, 0]); N = np.zeros_like(V); t = np.gradient(arr, axis=0); nx, nr = -t[:, 1], t[:, 0]; l = np.hypot(nx, nr); nx, nr = nx / l, nr / l; ang = np.arctan2(V[..., 2], V[..., 1]); N = np.stack([nx[i], nr[i] * np.cos(ang), nr[i] * np.sin(ang)], -1); s = np.sign((N.mean(1) * face_n(V)).sum(1)); N *= s[:, None, None]
            L.append(("tyre", V, N, np.stack([uu, vv], -1), 0., float(kind)))
    if rear: tyre(-.16, md); tyre(.16, False)
    else: tyre(0., md)
    # dished steel disc with ten hand holes
    dish = [(.0, -.09), (.115, -.09), (.125, -.055), (.205, -.050), (.262, .0), (.283, .02)] if rear else [(.0, -.135), (.112, -.135), (.120, -.118), (.200, -.118), (.258, -.070), (.283, -.06)]; dr = np.array(dish); X = lambda r: np.interp(r, dr[:, 0], dr[:, 1]) + (cx + .02 if rear else 0.)
    circ = lambda r, m, a0=0.: [(r * math.cos(2 * math.pi * k / m + a0), r * math.sin(2 * math.pi * k / m + a0)) for k in range(m)]; hs = []; m = dict(high=40, medium=24, low=12)[tier]
    if md:
        for k in range(10):
            a = 2 * math.pi * (k + .5) / 10; c, s = math.cos(a), math.sin(a); j = 12 if hi else 7; hs.append([(.230 * c + .021 * math.cos(q) * c - .030 * math.sin(q) * s, .230 * s + .021 * math.cos(q) * s + .030 * math.sin(q) * c) for q in np.linspace(0, 2 * math.pi, j + 1)[:-1]])
    v, f = cdt([circ(.283, m)] + [circ(r, m) for r in ((.115, .125, .203, .258) if hi else (.120, .203, .258) if md else (.120, .21))] + hs, [], [(0, 0)]); f = np.array([t for t in f if np.linalg.norm(v[list(t)].mean(0)) < .283 and not any(inside(v[list(t)].mean(0)[None], h)[0] for h in hs)])
    P3 = np.stack([X(np.linalg.norm(v, axis=1)), v[:, 0], v[:, 1]], 1); V = P3[f]; fl = face_n(V)[:, 0] > 0; V[fl] = V[fl][:, ::-1]; L.append(("rim", V, None, None, .25, 0.))
    if hi:
        for h in hs:
            h = np.array(h); r = np.linalg.norm(h, axis=1); V = quads([[(X(q), a, b), (X(q) + .02, a, b)] for q, (a, b) in zip(np.r_[r, r[0]], np.r_[h, h[:1]])]); c = np.r_[0, h.mean(0)]; g = (face_n(V) * (c - V.mean(1)) * A(0, 1, 1)).sum(1) < 0; V[g] = V[g][:, ::-1]; L.append(("rim", V, None, None, .25, 0.))
    lx = cx - TW / 2; rimp = [(lx + .018, RIM + .004), (lx + .010, RIM - .002), (lx + .012, RIM - .016), (lx + .03, RIM - .020), (X(.283) + .004, .272)] if md else [(lx + .014, RIM), (X(.283), .272)]
    V, _ = lathe(rimp, m); g = (face_n(V) * V.mean(1) * A(0, 1, 1)).sum(1) > 0; V[g] = V[g][:, ::-1]; L.append(("rim", V, None, None, .5, 0.))
    V, _ = lathe([(X(.2) + .06, .28), (X(.2) + .06, .001)], max(m // 2, 8)); V = V if face_n(V)[0, 0] < 0 else V[:, ::-1]; L.append(("back", V, None, None, .25, 0.))
    # hub and wheel nuts
    x0 = X(.05); hub = [(x0, .098), (x0 - .055, .090), (x0 - .070, .070), (x0 - .072, .001)] if rear else [(x0, .088), (x0 - .018, .082), (x0 - .026, .060), (x0 - .028, .001)]
    V, _ = lathe(hub, 24 if hi else 14 if md else 8); g = (face_n(V) * (V.mean(1) - A(x0 + .05, 0, 0))).sum(1) < 0; V[g] = V[g][:, ::-1]; L.append(("rim", V, None, None, .5, 0.))
    if md:
        for k in range(10):
            a = 2 * math.pi * k / 10; c = A(X(.165), .165 * math.cos(a), .165 * math.sin(a)); V, _ = lathe([(.0, .0145), (-.022, .0135), (-.024, .001)], 6 if hi else 4); g = (face_n(V) * (V.mean(1) - A(.02, 0, 0))).sum(1) < 0; V[g] = V[g][:, ::-1]; L.append(("rim", V + c, None, None, .5, 0.))
    bv = bvh_of([l[1] for l in L]); out = []
    for nm, V, N, U, pid, aux in L:
        if N is None: V, N = smooth(V, 32)
        if U is None: U = np.zeros(V.shape[:2] + (2,)); U[..., 1] = np.hypot(V[..., 1], V[..., 2])
        a = ao(V, N, bv, .14, 20) if nm != "back" else np.full(V.shape[:2], .10); out.append((V, N, U, np.stack([a, np.full(a.shape, pid), np.full(a.shape, aux)], -1)))
    if md:                                                                    # the same disc spun: holes and nuts smeared into rings
        rr = [.283, .258, .230, .203, .165, .100]; V, U = lathe([(X(r) - .001 - (.012 if abs(r - .165) < .01 else 0), r) for r in rr], m); g = face_n(V)[:, 0] > 0; V[g], U[g] = V[g][:, ::-1], U[g][:, ::-1]; ii = U[..., 1].astype(int); V2, N = smooth(V, 60); cov = np.array([.95, .80, .42, .92, .98, 1.])[ii]; U2 = np.zeros(V.shape[:2] + (2,)); U2[..., 1] = np.array(rr)[ii]
        if len(V2) == len(V): out.append((V, N, U2, np.stack([cov, np.ones(cov.shape), cov * 0], -1)))
    return [np.concatenate([o[i] for o in out]) for i in range(4)]

# ---------------------------------------------------------------- outputs
def tier_glb(tier):
    ext = exterior(tier); log(tier, "exterior", {k: sum(len(p[0]) for p in v) for k, v in ext.g.items()}); body = ext.out(["paint", "trim", "light", "glass"], rays=28 if tier != "low" else 16)
    inn = Bag(); saloon(inn, tier, ext); dash(inn, tier); driver_seat(inn, tier); st = steering(tier)
    if tier == "low": V, N, U, C = st[0][1:]; inn.g["interior"].append((V + WHEEL_C, N, U, C[..., 1:], 0.)); st = []
    log(tier, "interior", {k: sum(len(p[0]) for p in v) for k, v in inn.g.items()}); shellocc = [V for V, N, uv, r in ext.skin]
    nodes = [("Body", A(0, 0, 0), body), ("Interior", A(0, 0, 0), inn.out(["interior"], shellocc, 16))] + ([("Steering", WHEEL_C, st)] if st else []) + [("WheelF", A(0, 0, 0), [("wheel", *wheel(tier, False))]), ("WheelR", A(0, 0, 0), [("wheel", *wheel(tier, True))])]
    tot = write_glb(f"{OUT}/bus_{tier}.glb", nodes); log("TOTAL", tier, sum(v * (2 if k.startswith("Wheel") else 1) for k, v in tot.items())); return ext
def cockpit_glb():
    ext = exterior("high"); B = Bag(); saloon(B, "high", ext, True); dash(B, "cockpit"); write_glb(f"{OUT}/bus_cockpit.glb", [("Cockpit", A(0, 0, 0), B.out(["interior", "display"], [V for V, N, uv, r in ext.skin], 28)), ("SteeringHi", WHEEL_C, steering("cockpit"))])

def shadow():
    """shadow caster, a little smaller than the bus so it never shadows its own paint, and the soft contact shadow under it"""
    L = []; hs = [.40, .62, 1.35, HS, HS + .17, HE]; ts = np.r_[np.linspace(0, TF, 5), ty(0.), TT - np.linspace(TR, 0, 4)]
    for s in (1, -1): p, n = S(s, ts[:, None], np.array(hs)[None]); V = quads(p - n * .04); V = V if (face_n(V) * V.mean(1) * A(1, 0, 0)).sum() > 0 else V[:, ::-1]; L.append(V)
    top = S0(1, ts, HE) - A(0, 0, .035); V = quads([[(-q[0], q[1], q[2]), (q[0], q[1], q[2])] for q in top]); L.append(V if face_n(V)[:, 2].mean() > 0 else V[:, ::-1]); V = quads([[(-1.1, y, .40), (1.1, y, .40)] for y in (5.0, -5.2)]); L.append(V if face_n(V)[0, 2] < 0 else V[:, ::-1]); L.append(box((0, .17, 3.06), (.75, 1.75, .10)))
    for s in (1, -1): L.append(box((s * 1.36, 5.20, 2.17), (.09, .06, .22)))
    ty_ = []
    for y, tr, w in ((AXF, TRF, TW), (AXR, TRR, TW + .32)):
        for s in (1, -1): V = outward(lathe([(-w / 2 + .03, .001), (-w / 2 + .03, R_T - .02), (w / 2 - .03, R_T - .02), (w / 2 - .03, .001)], 14)[0]) + A(s * tr / 2, y, R_T); ty_.append(V); L.append(V)
    V, N = smooth(np.concatenate(L), 40); write_glb(f"{OUT}/bus_shadow.glb", [("ShadowProxy", A(0, 0, 0), [("shadow", V, N, const(V, 0, 0), const(V, 1, 1, 1))])])
    occ = bvh_of(L[:5] + ty_); w, h, sx, sy = 64, 224, 4.0, 13.0; img = np.zeros((h, w)); D = hemi(96)
    for j in range(h):
        for i in range(w // 2, w): o = ((i + .5) / w * sx - sx / 2, (j + .5) / h * sy - sy / 2 + .10, .002); img[j, i] = img[j, w - 1 - i] = sum(occ.ray_cast(o, d.tolist(), 6.)[0] is not None for d in D) / len(D)
    e = np.minimum(np.arange(h), np.arange(h)[::-1])[:, None] / h; f = np.minimum(np.arange(w), np.arange(w)[::-1])[None] / w; img = np.clip(img - .03, 0, 1) * np.clip(np.minimum(e * 14, f * 6), 0, 1); save_png(f"{OUT}/tex_contact.png", np.repeat(img[..., None], 3, 2)); log("contact", img.max())

LETTER = [("ODYSSEY", .46, ty(-.1), 1.02), ("INTERCITY", .13, ty(3.95), 2.80 - .0)]
def textures():
    HH, WW = 256, 2048; hh = HB + (np.arange(HH) + .5) / HH * (HMAX - HB); u = (np.arange(WW) + .5) / WW; tt = (u - .5) * 2 * TT; TT2, H2 = np.meshgrid(tt, hh); side = np.sign(TT2); t = np.abs(TT2)
    # detail map: R distance to the nearest shut line (0..8 cm), G lettering (signed distance), B handles and flaps (signed distance)
    seg = []; hl = lambda y0, y1, h, s=0: seg.append((ty(y0), h, ty(y1), h, s)); vl = lambda y, h0, h1, s=0: seg.append((ty(y), h0, ty(y), h1, s)); y0, y1 = AXF - ARCH - .10, AXR + ARCH + .10
    hl(y0, y1, 1.275); hl(y0, y1, .475)
    for y in np.linspace(y0, y1, 5): vl(y, .475, 1.275)
    hl(-3.55, -4.92, 1.32); vl(-3.55, .475, 1.32); vl(-4.92, .475, 1.32)
    seg += [(0., .73, tx(1.10), .73, 0), (tx(1.10), .73, TF + .05, .80, 0), (TF + .05, .80, ty(4.36), .435, 0)]; seg += [(trx(.98), .665, TT, .665, 0), (trx(.98), .665, trx(1.0), 1.50, 0), (trx(1.0), 1.50, TT, 1.50, 0)]; hl(3.2, -4.95, HS + .02)
    seg += [(ty(2.05), .60, ty(1.80), .60, -1), (ty(2.05), .85, ty(1.80), .85, -1), (ty(2.05), .60, ty(2.05), .85, -1), (ty(1.80), .60, ty(1.80), .85, -1)]
    d = np.full(t.shape, 9.)
    for a, b, c, e, s in seg:
        v = A(c - a, e - b); L = max(v @ v, 1e-9); k = np.clip(((t - a) * v[0] + (H2 - b) * v[1]) / L, 0, 1); q = np.hypot(t - a - k * v[0], H2 - b - k * v[1]); d = np.minimum(d, np.where((s == 0) | (side == s), q, 9.))
    # lettering: rasterised four times finer, then a distance to its edge
    ss_ = 4; m = np.zeros((HH * ss_, WW * ss_), bool); fx, fy = 2 * TT / (WW * ss_), (HMAX - HB) / (HH * ss_)
    for word, size, tc, hc in LETTER:
        g = text(word, size, 1.12, 3, .004)
        for s in (1, -1):
            q = np.stack([s * tc - g[..., 0] * (1 if s > 0 else -1) * (1) * s if False else s * tc + (-g[..., 0] if s > 0 else -g[..., 0]), hc + g[..., 1]], -1); lo, hi = q.reshape(-1, 2).min(0), q.reshape(-1, 2).max(0); i0, i1 = int((lo[0] + TT) / fx) - 2, int((hi[0] + TT) / fx) + 3; j0, j1 = int((lo[1] - HB) / fy) - 2, int((hi[1] - HB) / fy) + 3; X, Y = np.meshgrid((np.arange(i0, i1) + .5) * fx - TT, (np.arange(j0, j1) + .5) * fy + HB); m[j0:j1, i0:i1] |= raster(q, X, Y); log("lettering", word, s, lo, hi)
    r = 14; g = np.full(m.shape, 1., np.float32); inv = np.full(m.shape, 1., np.float32); ys, xs = np.where(m); box_ = (slice(max(ys.min() - 20, 0), ys.max() + 20), slice(max(xs.min() - 20, 0), xs.max() + 20)); M = m[box_]; do = np.full(M.shape, 9., np.float32); di = np.full(M.shape, 9., np.float32)
    for a in range(-r, r + 1):
        for b in range(-r, r + 1):
            l = math.hypot(a * fy, b * fx)
            if l > .045: continue
            q = np.roll(np.roll(M, a, 0), b, 1); do = np.where(q, np.minimum(do, l), do); di = np.where(~q, np.minimum(di, l), di)
    sd = np.full(m.shape, -1., np.float32); sd[box_] = np.where(M, np.minimum(di, .045), -np.minimum(do, .045)); sd = np.clip(sd, -.045, .045); sd = sd.reshape(HH, ss_, WW, ss_).mean((1, 3))
    hd = np.full(t.shape, -1.)
    for y in np.linspace(y0, y1, 5)[:-1] - (y0 - y1) / 8 * -1 * 1.: hd = np.maximum(hd, np.minimum(.075 - np.abs(t - ty(y)), .014 - np.abs(H2 - 1.24)))
    save_png(f"{OUT}/tex_detail.png", np.stack([np.clip(d / .08, 0, 1), np.clip(sd / .09 + .5, 0, 1), np.clip(hd / .09 + .5, 0, 1)], -1))
    # liveries, front to rear on one side; both sides share them. Two shapes each, as signed distance over +-15 cm
    w2 = 1024; tt = (np.arange(w2) + .5) / w2 * TT; t, H2 = np.meshgrid(tt, hh); y = TF + YC - t; g1 = lambda c: np.gradient(c(tt), tt)[None]
    def below(c): return (c(t) - H2) / np.sqrt(1 + g1(c) ** 2)
    def between(a, b): return np.minimum(-below(a), below(b))
    s01 = lambda a, b, v: (lambda k: k * k * (3 - 2 * k))(np.clip((v - a) / (b - a), 0, 1)); f = {}
    c1 = lambda t: .62 + .16 * np.sin(t * .62 + .4) + 2.75 * s01(4.6, 13.2, t) ** 1.5; f["wave"] = (between(lambda t: c1(t) - .02 - .30 * s01(1, 9, t), c1), between(lambda t: c1(t) + .07, lambda t: c1(t) + .115 + .16 * s01(3, 10, t)))
    f["band"] = (below(lambda t: .69 + 0 * t), between(lambda t: .745 + 0 * t, lambda t: .80 + 0 * t))
    sl = lambda a, b, k=.62: np.minimum((t + (H2 - 1.) * k) - a, b - (t + (H2 - 1.) * k)) / math.hypot(1, k); f["slash"] = (np.maximum(np.maximum(sl(8.55, 8.85), sl(9.05, 9.75)), sl(9.95, 20.)), np.maximum(sl(8.95, 9.0) + 0, np.maximum(sl(8.30, 8.45), sl(9.80, 9.90))))
    e1 = lambda t: .88 + .20 * np.sin(t * .85 + 1.8) + .10 * np.sin(t * 1.9 + .3); e2 = lambda t: .64 + .17 * np.sin(t * .72 - .4) + .07 * np.sin(t * 1.63 + 1.); f["dunes"] = (np.minimum(below(e1), .15), below(e2))
    k = lambda t: 1.14 - .50 * s01(1.2, 3.8, t) + 0 * t; f["arrow"] = (np.maximum(np.minimum(below(k), 9), -below(lambda t: 2.67 + 0 * t)), between(lambda t: k(t) + .03, lambda t: k(t) + .075))
    for n, (a, b) in f.items(): save_png(f"{OUT}/livery_{n}.png", np.stack([np.clip(a / .30 + .5, 0, 1), np.clip(b / .30 + .5, 0, 1), np.zeros_like(a)], -1))
    # destination boards: one row of 128 x 16 dots for each place
    n = len(PLACES); im = np.zeros((16 * n, 128)); X, Y = np.meshgrid((np.arange(128 * 3) + .5) / 3 - 64, (np.arange(48) + .5) / 3 - 8)
    for i, w in enumerate(PLACES):
        g = text(w, 14.5, 1.05, 3, .10); lo, hi = g.reshape(-1, 2).min(0), g.reshape(-1, 2).max(0); k = min(1., 118 / (hi[0] - lo[0])); g = (g - (lo + hi) / 2) * A(k, 11.5 / (hi[1] - lo[1])); q = raster(g, X, Y).reshape(16, 3, 128, 3).mean((1, 3)); im[(n - 1 - i) * 16:(n - i) * 16] = q > .42
    save_png(f"{OUT}/tex_board.png", np.repeat(im[..., None], 3, 2))
    # tyre: tread and sidewall. RG normal, B cavity
    w, h = 1024, 256; tv = 192; U, V = np.meshgrid((np.arange(w) + .5) / w, (np.arange(tv) + .5) / tv); mx, my = 2 * math.pi * R_T / 12 * 1000 / w, TW * 1000 / tv; x = (V - .5) * 300; y = U * w * mx; ax = np.abs(x); L = w * mx
    gr = lambda d, wd: 1 - np.clip((np.abs(d) - wd / 2 + 1) / 2, 0, 1); wrap = lambda q, p: (q + p / 2) % p - p / 2; z = np.sin(y * 2 * math.pi / (L / 7)) * 2.5; cut = np.maximum.reduce([gr(x + z, 9), gr(ax - 52 + z, 9), gr(ax - 97, 7) * .7, gr(wrap(y - ax * .35, L / 7), 5) * (ax > 97), gr(wrap(y, L / 14), 1.8) * (ax < 95) * .5]); hm = -cut * 7
    sh = h - tv; r = np.linspace(0, 1, sh)[:, None] * 205; y2 = U[:1] * 2 * math.pi * 400 / 3 * 1.; rg = lambda c, wd, a: a * np.exp(-((r - c) / wd) ** 2); sd = np.broadcast_to(rg(8, 5, 2.) + rg(24, 2.5, 1.) + rg(150, 3, 1.) + rg(165, 2.5, .8) + rg(192, 5, 2.), (sh, w)).copy(); g = text("DRIVE ODYSSEY", 58, 1.2, 2); q = np.stack([-g[..., 0] + 420, 88 - g[..., 1] * -1.], -1); q[..., 0] = 840 - q[..., 0]; Xs, Ys = np.meshgrid(U[0] * 837, r[:, 0]); sd += raster(q, Xs, Ys) * 1.6
    def nrm(a, sx, sy): gx = (np.roll(a, -1, 1) - np.roll(a, 1, 1)) / (2 * sx); gy = np.gradient(a, sy, axis=0); l = np.sqrt(gx ** 2 + gy ** 2 + 1); return -gx / l * .5 + .5, -gy / l * .5 + .5
    o = np.zeros((h, w, 3)); o[:tv, :, 0], o[:tv, :, 1] = nrm(hm, mx, my); o[:tv, :, 2] = 1 - cut; o[tv:, :, 0], o[tv:, :, 1] = nrm(sd, 837 / w, 205 / sh); o[tv:, :, 2] = .55 + np.clip(sd, 0, 2) * .2; save_png(f"{OUT}/tex_tyre.png", o)

def dims():
    g = lambda p: [round(float(p[0]), 4), round(float(p[2]), 4), round(-float(p[1]), 4)]; ax = (0, -math.sin(WHEEL_A), math.cos(WHEEL_A))
    json.dump(dict(wheelbase=AXF - AXR, track_front=TRF, track_rear=TRR, radius_front=R_T, radius_rear=R_T, length=10.5, width=2.5, height=HMAX, tyre_width=TW, width_mirrors=2.96, front_overhang_z=-(YC + FD), rear_z=-(YR - RD), steer_pivot=g(WHEEL_C), steer_axis=g(ax), eye=g(EYE)), open(f"{OUT}/bus_dims.json", "w"), indent=1)

bpy.ops.wm.read_factory_settings(use_empty=True); want = set(ARGS); full = "all" in want; log("nose", TF, "tail", TR, "half outline", TT, "HE", HE); dims()
if full or "tex" in want: textures()
if full or "shadow" in want: shadow()
for t_ in ("low", "medium", "high"):
    if full or t_ in want: tier_glb(t_)
if full or "cockpit" in want: cockpit_glb()
