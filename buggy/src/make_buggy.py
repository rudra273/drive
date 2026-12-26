"""Drive Odyssey desert buggy. Run:  HEAVY_MAX=280 tools/heavy.sh blender -P buggy/src/make_buggy.py -- <high|medium|low|cockpit|shadow|rival|tex|all>
An original weathered fastback racer, modelled entirely by this script: no source files, no real maker's shapes, names or logos.
Two smooth shells, each (y along the car, h up the side 0..1 and on to the centre line 1..2): the lower body L and the cabin G. Arches, windows
and vents are polygons on them, cut out by a constrained triangulation; nose and tail are caps cut the same way in (x, z).
Vertex data: COLOR.r = ambient occlusion everywhere. Paint: UV = place in tex_body.png, COLOR.g = extra wear. Trim and interior: UV.x = palette
index + .5 (colours in buggy_visual.gd). Lamps: UV across the lamp, COLOR.g = kind / 10. Wheel: COLOR = (occlusion, part / 4, aux).
Rival: one mesh; COLOR.g = part / 8 (see RIVAL), COLOR.b = wheel number / 8, lamp kind / 10 or the strip of cloth.
Working frame: +Y front, +X right, Z up. The mesh kit is the bus's (bus/src/buslib.py)."""
import sys, os
sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.dirname(os.path.dirname(HERE)); OUT = os.path.join(ROOT, "buggy")
sys.path.insert(0, os.path.join(ROOT, "bus", "src"))
from buslib import *
from mathutils.kdtree import KDTree
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["all"]

# ---------------------------------------------------------------- dimensions
YF, YR, YC, YB = 2.24, -2.16, .68, -2.00                 # nose, tail, cowl, end of the fastback
AX, R_T, TW, TRF, TRR = 1.40, .46, .34, 1.84, 1.92       # half wheelbase, tyre radius and width, track
ARCH, AZ = .575, .50                                     # wheel arch: radius, height of its centre
DX = -.35; EYE = (DX, -.34, 1.40); WHEEL_C = A(DX, .13, 1.14); WHEEL_A = math.radians(66); RW = .165
ARM_X = .36                                              # inner pivots of the suspension arms
POLE = A(-.60, -1.90, 1.24); POLE_H = 1.72; FLAG_L, FLAG_H = .86, .50
P = dict(plastic=0, gloss=1, steel=2, mesh=3, chrome=4, mirror=5, rubber=6, mat=7, plate=8, text=9, alu=10, spring=11, cage=12, exhaust=13, cover=14, canvas=15)
I = dict(plastic=0, gloss=1, steel=2, seat=3, belt=4, skin=5, alu=6, suit=7, helmet=8, visor=9, cage=10, floor=11, rubber=12, dash=13, white=14, red=15)
HEAD, TAIL, REV, RALLY, MARK = 0, 1, 2, 3, 4
RIVAL = dict(paint=0, trim=1, light=2, cloth=3, tyre=4, rim=5, pole=6, glass=7)
T = dict(high=dict(ny=46, nh=[.10, .24, .42, .58, .72, .84, .94, 1.0, 1.05, 1.14, 1.30, 1.46, 1.56, 1.64, 1.72, 1.86], gy=26, gh=[.25, .5, .72, .88, .96, 1.0, 1.05, 1.14, 1.35, 1.6, 1.8], arch=26, seg=48, tube=8, rnd=4),
         medium=dict(ny=24, nh=[.12, .42, .72, .92, 1.0, 1.08, 1.30, 1.56, 1.70], gy=14, gh=[.5, .88, 1.0, 1.12, 1.5], arch=16, seg=30, tube=6, rnd=2),
         low=dict(ny=13, nh=[.42, .74, 1.0, 1.10, 1.60], gy=9, gh=[.6, 1.0, 1.2], arch=10, seg=18, tube=4, rnd=1),
         rival=dict(ny=12, nh=[.42, .74, 1.0, 1.10, 1.6], gy=8, gh=[.6, 1.0, 1.2], arch=9, seg=16, tube=3, rnd=1))

# ---------------------------------------------------------------- the two shells
def pch(xk, Y, x, flat=False):
    """monotone cubic through knots xk (last axis of Y), evaluated at x; flat: level at the last knot"""
    xk = np.asarray(xk, float); Y = np.asarray(Y, float); x = np.asarray(x, float); h = np.diff(xk); d = np.diff(Y, axis=-1) / h; m = np.zeros(Y.shape); a, b = d[..., :-1], d[..., 1:]; w1, w2 = 2 * h[1:] + h[:-1], h[1:] + 2 * h[:-1]; ok = a * b > 0
    m[..., 1:-1] = np.where(ok, (w1 + w2) / (w1 / np.where(ok, a, 1) + w2 / np.where(ok, b, 1)), 0); m[..., 0] = d[..., 0]; m[..., -1] = 0 if flat else d[..., -1]
    k = np.clip(np.searchsorted(xk, x, side="right") - 1, 0, len(xk) - 2); t = np.clip((x - xk[k]) / h[k], 0, 1); g = lambda Z, j: np.take_along_axis(np.broadcast_to(Z, x.shape + Z.shape[-1:]), j[..., None], -1)[..., 0]
    y0, y1, m0, m1 = g(Y, k), g(Y, k + 1), g(m, k) * h[k], g(m, k + 1) * h[k]; return (2 * t ** 3 - 3 * t * t + 1) * y0 + (t ** 3 - 2 * t * t + t) * m0 + (3 * t * t - 2 * t ** 3) * y1 + (t ** 3 - t * t) * m1
ss = lambda a, b, v: (lambda k: k * k * (3 - 2 * k))(np.clip((np.asarray(v, float) - a) / (b - a), 0, 1))
KY = [-2.16, -1.80, -1.40, -.88, -.30, .40, .90, 1.40, 1.82, 2.24]
KL = dict(z0=[.82, .78, .66, .53, .50, .50, .53, .64, .72, .77], xs=[.73, .81, .86, .81, .78, .78, .81, .85, .83, .74], xw=[.81, .89, .950, .885, .825, .825, .880, .930, .905, .82], zw=[1.08, 1.12, 1.15, 1.02, .93, .94, 1.04, 1.11, 1.10, 1.05],
          xh=[.755, .82, .880, .79, .755, .760, .810, .855, .835, .76], zh=[1.20, 1.235, 1.270, 1.165, 1.100, 1.110, 1.160, 1.205, 1.200, 1.150], zc=[1.215, 1.235, 1.24, 1.20, 1.15, 1.165, 1.195, 1.210, 1.205, 1.165])
def ky(k, y): return pch(KY, np.array(KL[k]), y)
def plan(x, z, y):
    """nose and tail are bowed in plan and lean"""
    f, r = ss(1.60, YF, y), ss(-1.62, YR, y); return y - f * (.15 * (np.abs(x) / .8) ** 2.6 - .28 * (z - 1.0)) + r * (.10 * (np.abs(x) / .8) ** 2.4 - .16 * (z - 1.0))
def L0(side, y, h):
    y, h = np.broadcast_arrays(np.asarray(y, float), np.asarray(h, float)); m = np.where(h > 2, -1., 1.); h = np.where(h > 2, 4 - h, np.maximum(h, 0)); v = {k: ky(k, y) for k in KL}; zm = v["z0"] + .45 * (v["zw"] - v["z0"])
    X = np.stack([v["xs"], v["xs"] + .012, v["xw"] - .040, v["xw"], v["xh"], v["xh"] - .045, v["xh"] * .55, 0 * y], -1); Z = np.stack([v["z0"], v["z0"] + .05, zm, v["zw"], v["zh"], v["zh"] + .012, v["zh"] + .012 + (v["zc"] - v["zh"] - .012) * .7, v["zc"]], -1); K = [0, .12, .42, .72, 1., 1.1, 1.5, 2.]
    x, z = pch(K, X, h), pch(K, Z, h, True); z = z + .060 * ss(.62, .90, y) * ss(2.24, 1.95, y) * ss(.36, .30, x) * (h > 1); return np.stack([x * side * m, plan(x, z, y), z], -1)
GY = [-2.00, -1.58, -.85, -.45, -.12, .10, .40, .68]
KG = dict(zr=[1.215, 1.390, 1.625, 1.675, 1.665, 1.610, 1.400, 1.16], ze=[1.205, 1.360, 1.57, 1.615, 1.605, 1.555, 1.362, 1.15], xe=[.60, .570, .545, .54, .54, .545, .595, .655], xb=[.68, .72, .735, .705, .695, .695, .70, .70])
def Lz(y, x):
    """height of the lower body at half width x, on top"""
    hs = np.linspace(1., 2., 60); q = L0(1, np.asarray(y, float)[..., None], hs); return np.array([np.interp(a, r[::-1, 0], r[::-1, 2]) for a, r in zip(np.ravel(np.broadcast_to(x, np.shape(y))), q.reshape(-1, 60, 3))]).reshape(np.shape(y))
_gy = np.linspace(YB, YC, 160); _zb = Lz(_gy, pch(GY, np.array(KG["xb"]), _gy)) - .015
def G0(side, y, h):
    y, h = np.broadcast_arrays(np.asarray(y, float), np.asarray(h, float)); m = np.where(h > 2, -1., 1.); h = np.where(h > 2, 4 - h, np.maximum(h, 0)); v = {k: pch(GY, np.array(KG[k]), y) for k in KG}; zb = np.minimum(np.interp(y, _gy, _zb), v["ze"] - .012)
    X = np.stack([v["xb"], (v["xb"] + v["xe"]) / 2 + .018, v["xe"] + .012, v["xe"] - .055, v["xe"] * .5, 0 * y], -1); Z = np.stack([zb, (zb + v["ze"]) / 2, v["ze"], v["ze"] + (v["zr"] - v["ze"]) * .42, v["ze"] + (v["zr"] - v["ze"]) * .86, v["zr"]], -1); K = [0, .5, 1., 1.12, 1.55, 2.]
    x, z = pch(K, X, h), pch(K, Z, h, True); return np.stack([x * side * m, y, z], -1)
def surf(F):
    def f(side, y, h):
        e = .012; y, h = np.broadcast_arrays(np.asarray(y, float), np.asarray(h, float)); a = F(side, y + e, h) - F(side, y - e, h); b = F(side, y, h + e * 2) - F(side, y, np.maximum(h - e * 2, 0)); n = np.cross(a, b) * side; n = n / np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-12); return F(side, y, h), n
    return f
S, G = surf(L0), surf(G0)
_hs = np.linspace(0, 1, 80); _ht = np.linspace(1, 2, 80)
def inv(F, y, val, top):
    """h where the shell has height val (side) or half width val (top)"""
    t = _ht if top else _hs; q = F(1, np.asarray(y, float)[..., None], t); return np.array([np.interp(a, r[::-1, 0], t[::-1]) if top else np.interp(a, r[:, 2], t) for a, r in zip(np.ravel(val), q.reshape(-1, 80, 3))]).reshape(np.shape(val))
def poly_h(F, p, top=False, step=.06):
    """polygon in (y, z) or (y, x) -> dense polygon in (y, h)"""
    p = np.array(p, float); o = []
    for a, b in zip(p, np.roll(p, -1, 0)): n = max(1, int(np.linalg.norm(b - a) / step)); o += [a + (b - a) * k / n for k in range(n)]
    o = np.array(o); return np.stack([o[:, 0], inv(F, o[:, 0], o[:, 1], top)], 1)

def cut(outer, R, lines, pos, clip=None, lip=.03):
    """R: dicts poly, mat (None = hole), d depth. -> [(region or None, V, N, q)], walls, frames of the holes"""
    fix = lambda p: np.clip(p, *clip) if clip else p; loops = [np.array(outer, float)] + [fix(np.array(r["poly"], float)) for r in R]; keep = []
    for l in loops: keep.append(l[np.abs(np.diff(np.r_[l, l[:1]], axis=0)).sum(1) > 1e-5])
    v, f = cdt(keep, lines); f = np.array(f); c = v[f].mean(1); ar = np.abs(np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])); ok = (ar > 1e-8) & inside(c, keep[0]); f, c = f[ok], c[ok]; rid = np.full(len(f), -1)
    for i, r in enumerate(R): rid[(rid < 0) & inside(c, loops[i + 1])] = i
    Pv, Nv = pos(v); V = Pv[f]; fl = (face_n(V) * Nv[f].sum(1)).sum(1) < 0; f[fl] = f[fl][:, ::-1]; dep = np.array([lip if r["mat"] is None else r.get("d", 0.) for r in R] + [0.]); out = []
    for i in range(-1, len(R)):
        m = rid == i
        if m.any() and not (i >= 0 and R[i]["mat"] is None): g = f[m]; out.append((R[i] if i >= 0 else None, Pv[g] - Nv[g] * dep[i], Nv[g], v[g]))
    E = {}; wall = []
    for j, t in enumerate(f):
        for a, b in ((t[0], t[1]), (t[1], t[2]), (t[2], t[0])): E.setdefault((min(a, b), max(a, b)), []).append(j)
    for (a, b), l in E.items():
        if len(l) != 2 or abs(dep[rid[l[0]]] - dep[rid[l[1]]]) < 1e-5: continue
        d0, d1 = sorted((dep[rid[l[0]]], dep[rid[l[1]]])); deep = l[0] if dep[rid[l[0]]] > dep[rid[l[1]]] else l[1]; A0, B0, A1, B1 = Pv[a] - Nv[a] * d0, Pv[b] - Nv[b] * d0, Pv[a] - Nv[a] * d1, Pv[b] - Nv[b] * d1; w = np.array([(A0, B0, B1), (A0, B1, A1)])
        if (face_n(w).sum(0) @ (Pv[f[deep]].mean(0) - (A0 + B0) / 2)) < 0: w = w[:, ::-1]
        wall += list(w)
    return out, np.array(wall).reshape(-1, 3, 3)

# ---------------------------------------------------------------- collected parts
class Bag:
    def __init__(s): s.g = {}; s.occ = []; s.skin = []
    def add(s, mat, V, N=None, pal=None, U=None, C=None, angle=38., occ=True, dist=.25):
        V = np.asarray(V, float)
        if not len(V): return
        if N is None: V, N = smooth(V, angle)
        if U is None: U = const(V, (pal or 0) + .5, 0.)
        if C is None: C = const(V, 0., 0.)
        if occ: s.occ.append(V)
        s.g.setdefault(mat, []).append((V, N, U, C, dist))
    def paint(s, V, wear=.25, N=None, angle=38., dist=.25, wfn=None):
        V = np.asarray(V, float)
        if N is None: V, N = smooth(V, angle)
        C = const(V, wear, 0.)
        if wfn is not None: C[..., 0] = wfn(V)
        s.add("paint", V, N, U=const(V, *luv(0., .50)), C=C, dist=dist)
    def out(s, mats, extra=(), rays=24):
        bv = bvh_of(s.occ + list(extra)); r = []
        for m in mats:
            if m not in s.g: continue
            K = []
            for V, N, U, C, d in s.g[m]:
                a = ao(V, N, bv, d, rays) if d > 0 else np.full(V.shape[:2], -d if d < 0 else 1.)
                if m == "paint": a = np.maximum(a, a.max(1, keepdims=True) * .70)
                K.append((V, N, U, np.concatenate([a[..., None], C], -1)))
            r.append((m, *[np.concatenate([l[i] for l in K]) for i in range(4)]))
        return r
def luv(y, h): return (YF - np.asarray(y, float)) / (YF - YR) * .5, np.asarray(h, float) / 2
def guv(y, h): return .5 + (YC - np.asarray(y, float)) / (YC - YB) * .5, np.asarray(h, float) / 2
def facing(V, n): V = np.asarray(V, float); return V if (face_n(V) @ np.array(n, float)).sum() > 0 else V[:, ::-1]
def turn(V, M, c=(0, 0, 0)): return V @ np.array(M).T + np.array(c, float)
AY = A([0, 1, 0], [1, 0, 0], [0, 0, 1])                  # lathe axis X -> Y (mirrors: turn faces round)
def ring_y(prof, seg, c):
    """lathe about an axis along Y; prof (y, r) running so that the outside is lit"""
    V, U = lathe(prof, seg); return turn(V, AY, c)[:, ::-1], U[:, ::-1]
def disc_uv(c, r, y, n, front=1):
    a = np.linspace(0, 2 * math.pi, n + 1); V = []; U = []
    for p, q in zip(a[:-1], a[1:]): V.append([(c[0], y, c[1]), (c[0] + r * math.cos(p), y, c[1] + r * math.sin(p)), (c[0] + r * math.cos(q), y, c[1] + r * math.sin(q))]); U.append([(.5, .5), (.5 + .5 * math.cos(p), .5 + .5 * math.sin(p)), (.5 + .5 * math.cos(q), .5 + .5 * math.sin(q))])
    V, U = np.array(V), np.array(U); return (V, U) if face_n(V)[0, 1] * front > 0 else (V[:, ::-1], U[:, ::-1])
def smoothpath(p, n): p = np.array(p, float); t = np.r_[0, np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))]; u = np.linspace(0, t[-1], n); return np.stack([pch(t, p[:, k], u) for k in range(3)], 1)

# ---------------------------------------------------------------- outlines on the shells
WIN = [(.30, 1.250), (.045, 1.505), (-.10, 1.545), (-.50, 1.555), (-.66, 1.510), (-.66, 1.250)]
QUART = [(-.76, 1.275), (-.76, 1.490), (-1.12, 1.385), (-1.30, 1.320), (-1.26, 1.290)]
LOUV = [(-.78, .435), (-1.80, .505), (-1.80, -.2), (-.78, -.2)]
SCREEN = [(.605, .565), (.13, .485), (.13, -.2), (.605, -.2)]
def lower_regions(tier):
    R = []
    for y0 in (AX, -AX): a = np.linspace(0, math.pi, T[tier]["arch"] + 1); p = [(y0 + ARCH, .30)] + [(y0 + ARCH * math.cos(q), AZ + ARCH * math.sin(q)) for q in a] + [(y0 - ARCH, .30)]; p = np.array(p); h = inv(L0, p[:, 0], p[:, 1], False); h[[0, -1]] = -.05; h[p[:, 1] < ky("z0", p[:, 0])] = -.05; R.append(dict(poly=np.stack([p[:, 0], h], 1), mat=None))
    if tier in ("high", "medium"): R.append(dict(poly=poly_h(L0, round_poly([(.70, .86), (.50, .84), (.60, 1.02), (.70, 1.02)], .03, T[tier]["rnd"])), mat="trim", pal="mesh", d=.04))
    return R
def cabin_regions(tier):
    k = T[tier]["rnd"]; f = lambda p, r: round_poly(p, r, k); R = [dict(poly=poly_h(G0, f(WIN, .05)), mat=None, name="win"), dict(poly=poly_h(G0, f(SCREEN, [.05, .05, 0, 0]), True), mat="glass", d=.012), dict(poly=poly_h(G0, f(LOUV, [.04, .04, 0, 0]), True), mat="trim", pal="mat", d=.045)]
    for r in R[1:]: m = np.array(LOUV if r["mat"] == "trim" else SCREEN)[:, 0]; r["poly"] = np.r_[r["poly"][r["poly"][:, 1] < 1.985], [(m.min(), 2.), (m.max(), 2.)]]; r["poly"] = _order(r["poly"], m)
    if tier != "rival": R.append(dict(poly=poly_h(G0, f(QUART, .03)), mat="trim", pal="mesh", d=.03))
    return R
def _order(p, m):
    """front edge up, along the outer edge, back down; the centre line closes it"""
    q = p[p[:, 1] < 1.9999]; o = np.argsort(np.arctan2(q[:, 1] - 2., q[:, 0] - (m.min() + m.max()) / 2)); return np.r_[q[o], [(m.max(), 2.), (m.min(), 2.)]]

def shells(B, tier, inner=None):
    q = T[tier]; walls = []
    for side in (1, -1):
        ys = np.linspace(YR, YF, q["ny"] + 1)[1:-1]; pos = lambda v: S(side, v[:, 0], v[:, 1]); lines = [A([y, 0], [y, 2]) for y in ys] + [A([YR, h], [YF, h]) for h in q["nh"]]
        parts, w = cut([(YR, 0), (YF, 0), (YF, 2), (YR, 2)], lower_regions(tier), lines, pos, ((YR, 0), (YF, 2))); walls.append(w)
        for r, V, N, uv in parts:
            # hidden under the cabin
            if r is None:
                c = uv.mean(1); m = (c[:, 0] < YC - .10) & (c[:, 0] > -1.76) & (np.abs(V.mean(1)[:, 0]) < .60); B.skin.append((V[~m], N[~m], uv[~m], "L")); V, N, uv = V[~m], N[~m], uv[~m]
                B.add("paint", V, N, U=np.stack(luv(uv[..., 0], uv[..., 1]), -1))
            else: B.add(r["mat"], V, N, pal=P[r["pal"]])
        ys = np.linspace(YB, YC, q["gy"] + 1)[1:-1]; pos = lambda v: G(side, v[:, 0], v[:, 1]); lines = [A([y, 0], [y, 2]) for y in ys] + [A([YB, h], [YC, h]) for h in q["gh"]]
        parts, w = cut([(YB, 0), (YC, 0), (YC, 2), (YB, 2)], cabin_regions(tier), lines, pos, ((YB, 0), (YC, 2))); walls.append(w)
        for r, V, N, uv in parts:
            if r is None: B.add("paint", V, N, U=np.stack(guv(uv[..., 0], uv[..., 1]), -1)); B.skin.append((V, N, uv, "G"))
            elif r["mat"] == "glass": B.add("glass", V, N, C=const(V, 0., 0.), occ=False, dist=0.); B.glass = getattr(B, "glass", []) + [V]
            else: B.add("trim", V, N, pal=P[r["pal"]], dist=.12); B.skin.append((V, N, uv, "V")) if r["pal"] == "mat" else None
    for w in walls:
        if len(w): B.add("trim", w, pal=P["plastic"], occ=False, dist=.10)

def cap(B, tier, front):
    """nose or tail: the end section closed by a flat-ish panel with the lamps and grille cut into it"""
    y = YF if front else YR; hs = np.linspace(0, 2, dict(high=33, medium=19, low=11, rival=9)[tier]) if tier != "x" else 0; E = L0(1, y, hs); edge = np.stack([E[:, 0], E[:, 2]], 1); out = np.r_[edge, (edge * A(-1, 1))[::-1][1:]]; out[[0, -1]] = out[[0, -1]]; md = tier in ("high", "medium"); k = T[tier]["rnd"]; R = []
    def pos(v): p = np.stack([v[:, 0], plan(v[:, 0], v[:, 1], np.full(len(v), y)), v[:, 1]], 1); n = np.broadcast_to(A(0, 1. if front else -1., .06), p.shape).copy(); n[:, 0] = np.sign(v[:, 0]) * np.abs(v[:, 0]) ** 1.4 * .45; return p, n / np.linalg.norm(n, axis=1, keepdims=True)
    circ = lambda x, z, r, n: [(x + r * math.cos(a), z + r * math.sin(a)) for a in np.linspace(0, 2 * math.pi, n + 1)[:-1]]
    if front:
        n = dict(high=20, medium=12, low=8, rival=6)[tier]
        for s in (1, -1):
            for x, r in ((.545, .092), (.335, .070)): R.append(dict(poly=circ(s * x, .985, r, n), mat="light", kind=HEAD, d=.035, c=(s * x, .985), r=r))
        R.append(dict(poly=round_poly([(-.670, .875), (.670, .875), (.690, 1.100), (-.690, 1.100)], .045, k), mat="trim", pal="mat", d=.075))
    else:
        for s in (1, -1):
            for z0, z1, kind in ((1.045, 1.105, TAIL), (.945, 1.005, TAIL)): p = [(s * .30, z0), (s * .635, z0), (s * (.655 if z0 > 1 else .645), z1), (s * .335, z1)]; R.append(dict(poly=p, mat="light", kind=kind, d=.018, box=(.30, z0, .655, z1)))
            p = [(s * .215, .955), (s * .262, .955), (s * .292, 1.095), (s * .245, 1.095)]; R.append(dict(poly=p, mat="light", kind=REV, d=.018, box=(.215, .955, .292, 1.095)))
        R.append(dict(poly=round_poly([(-.665, .905), (.665, .905), (.685, 1.140), (-.685, 1.140)], .035, k), mat="trim", pal="gloss", d=.030))
    lines = [A([x, .5], [x, 1.4]) for x in (np.linspace(-.7, .7, 9) if md else [-.4, 0, .4])]; lines = [np.array([(l[0, 0], z) for z in (.70, 1.30)]) for l in lines]; parts, w = cut(out, R, lines, pos)
    for r, V, N, uv in parts:
        if r is None: q = np.stack([uv[..., 0] * 0 + (YF - .04 if front else YR + .04), .15 + uv[..., 1] * 0], -1); B.add("paint", V, N, U=np.stack(luv(q[..., 0], q[..., 1]), -1), C=const(V, .45, 0.))
        elif r["mat"] == "light":
            if "r" in r: U = (uv - np.array(r["c"])) / r["r"] * .5 + .5
            else: b = r["box"]; U = np.stack([(np.abs(uv[..., 0]) - b[0]) / (b[2] - b[0]), (uv[..., 1] - b[1]) / (b[3] - b[1])], -1)
            B.add("light", V, N, U=U, C=const(V, r["kind"] / 10, 0.), dist=0.)
        else: B.add("trim", V, N, pal=P[r["pal"]])
    B.add("trim", w, pal=P["plastic"], occ=False, dist=0.); at = lambda x, z, d=0.: pos(A([x, z]))[0][0] + pos(A([x, z]))[1][0] * d
    if front and md:
        for s in (1, -1):
            for x, r in ((.545, .092), (.335, .070)): c = at(s * x, .985, -.02); V, _ = ring_y([(-.03, r + .012), (.012, r + .010), (.016, r + .003), (-.02, r - .002)], 24 if tier == "high" else 12, c); B.add("trim", V, pal=P["chrome"], dist=0.)
        for z in np.linspace(.90, 1.075, 6 if tier == "high" else 4): B.add("trim", strip([at(x, z, -.055) for x in np.linspace(-.66, .66, 9)], [(0, 1, 0)] * 9, .008, .03), pal=P["steel"], dist=.1)
    if not front:
        n = 7 if md else 3
        if md:                                           # thin frame round the lamp panel and a plate between the lamps
            B.add("trim", box(at(0, 1.035, -.018), (.155, .006, .062), .0), pal=P["plate"], dist=0.)
            g = text("DO 273", .085, 1.05, 1 if tier == "medium" else 2, .003); V = np.stack([g[..., 0], np.full(g.shape[:2], at(0, 1.035)[1] + .0105), g[..., 1] + 1.035], -1); V[..., 1] = at(0, 1.035, -.018)[1] - .0075; B.add("trim", facing(V, (0, -1, 0)), pal=P["text"], occ=False, dist=0.)
        pts = [at(x, 1.225, .0) + A(0, .015, .0) for x in np.linspace(-.72, .72, n)]; w_ = np.linspace(-1, 1, n); V = []
        rows = []                                        # duck tail
        for p, u in zip(pts, w_): t = 1 - .35 * abs(u) ** 3; z = float(Lz(A(YR + .16), A(abs(p[0])))[0]); rows.append([(p[0], p[1] + .20, z - .01), (p[0], p[1] + .06, z + .040 * t), (p[0], p[1] - .055, z + .085 * t), (p[0], p[1] - .065, z + .072 * t), (p[0], p[1] - .015, z + .005), (p[0], p[1] + .02, z - .04)])
        rows = np.array(rows); V = quads(rows); V = V if face_n(V)[:, 2].mean() > 0 else V[:, ::-1]; B.paint(V, .55, angle=50)
        for r, d in ((rows[0], -1), (rows[-1], 1)): B.paint(facing([[r[0], r[i], r[i + 1]] for i in range(1, 5)], (d, 0, 0)), .5)

def flare(B, tier):
    """riveted arch extensions: they carry the stance"""
    n = {"high": 26, "medium": 14, "low": 8, "rival": 6}[tier]; md = tier in ("high", "medium")
    for y0, wide in ((AX, .115), (-AX, .135)):
        lo_f, lo_r = (.22, math.pi + .02) if y0 > 0 else (-.02, math.pi - .33)
        for s in (1, -1):
            rows = []
            for a in np.linspace(lo_f, lo_r, n + 1):
                c, d = math.cos(a), math.sin(a)
                def on(r): y, z = y0 + r * c, AZ + r * d; h = inv(L0, A(y), A(max(z, float(ky("z0", y)))), False); p = L0(1, A(y), h)[0]; return A(p[0], y, z)
                b, i = on(ARCH + .085), on(ARCH + .01); x = max(b[0], i[0]); k = .75 + .25 * d; pr = [b + A(.004, 0, 0), A(x + wide * k * .62, y0 + (ARCH + .062) * c, AZ + (ARCH + .062) * d), A(x + wide * k, y0 + (ARCH + .018) * c, AZ + (ARCH + .018) * d), A(x + wide * k, y0 + (ARCH - .016) * c, AZ + (ARCH - .016) * d), A(x + wide * k - .02, y0 + (ARCH - .014) * c, AZ + (ARCH - .014) * d), A(i[0] - .03, y0 + (ARCH - .004) * c, AZ + (ARCH - .004) * d)]
                if tier in ("low", "rival"): pr = [pr[0], pr[2], pr[3], pr[5]]
                rows.append([p * A(s, 1, 1) for p in pr])
            rows = np.array(rows); V = quads(rows); m = face_n(V); ref = V.mean(1) - A(s * .70, y0, AZ); V = V if (m * ref)[: len(V) // 2].sum() > 0 else V[:, ::-1]; rim = lambda V: .30 + .5 * (np.hypot(V[..., 1] - y0, V[..., 2] - AZ) < ARCH + .022); B.paint(V, angle=40, wfn=rim)
            for r in (rows[0], rows[-1]): B.paint(facing([[r[0], r[i], r[i + 1]] for i in range(1, len(r) - 1)], (0, np.sign(r[0][1] - y0), -.3)), .6)
            if tier == "high":
                for r in rows[1:-1:2]: p = r[0] * .72 + r[1] * .28; nn = np.cross(r[1] - r[0], A(0, 1, 0)); nn = A(s * .7, 0, .5) * 1.; nn /= np.linalg.norm(nn); B.add("trim", box(p + nn * .006, (.007, .007, .007), .003), pal=P["steel"], occ=False, dist=0.)
            m = 10 if md else 5; xi = s * .46; an = np.linspace(lo_f, lo_r, m + 1); rr = ARCH - .006      # liner
            V = quads([[(xi, y0 + rr * math.cos(a), AZ + rr * math.sin(a)), (s * .86, y0 + rr * math.cos(a), AZ + rr * math.sin(a))] for a in an]); fl = (face_n(V) * (V.mean(1) - A(0, y0, AZ)) * A(0, 1, 1)).sum(1) > 0; V[fl] = V[fl][:, ::-1]; B.add("trim", V, pal=P["mat"], occ=False, dist=0.)
            V = np.array([[(xi, y0, .80), (xi, y0 + rr * math.cos(a), max(.80, AZ + rr * math.sin(a))), (xi, y0 + rr * math.cos(b), max(.80, AZ + rr * math.sin(b)))] for a, b in zip(an[:-1], an[1:])]); B.add("trim", facing(V, (s, 0, 0)), pal=P["mat"], occ=False, dist=0.)

def tubes(B, paths, r, seg, pal, **k):
    for p in paths: B.add("trim", tube(p, r, seg), pal=P[pal], angle=60, **k)
def mir(p): p = np.array(p, float); return [p, p * A(-1, 1, 1)]

def exterior(tier):
    B = Bag(); md = tier in ("high", "medium"); hi = tier == "high"; q = T[tier]; ts = q["tube"]; shells(B, tier); cap(B, tier, True); cap(B, tier, False); flare(B, tier)
    # floor pan, underside of nose and boot
    pl = lambda y0, y1, x, z0, z1: facing(quads([[(-x, y0, z0), (x, y0, z0)], [(-x, y1, z1), (x, y1, z1)]]), (0, 0, -1))
    B.add("trim", pl(.80, -.80, .78, .495, .495), pal=P["mat"], dist=0.); B.add("trim", pl(2.12, .74, .72, .80, .80), pal=P["mat"], dist=0.); B.add("trim", pl(-.74, -2.10, .73, .82, .84), pal=P["mat"], dist=0.)
    for y, d in ((.76, 1), (-.76, -1)): B.add("trim", facing(quads([[(-.78, y, .495), (.78, y, .495)], [(-.78, y, .84), (.78, y, .84)]]), (0, d, 0)), pal=P["mat"], dist=0.)
    # frame, gearbox, engine sump, differentials
    if tier != "rival":
        for s in (1, -1): B.add("trim", box((s * .33, 0, .53), (.035, 1.80, .045)), pal=P["plastic"], dist=.2)
        for y in (AX, -AX): V, _ = ring_y([(-.15, .02), (-.13, .075), (-.05, .125), (.05, .125), (.13, .075), (.15, .02)], 14 if hi else 8, (0, y, R_T)); B.add("trim", outward(V), pal=P["steel"], angle=45, dist=.2); B.add("trim", box((0, y, .60), (.34, .05, .035), 0.), pal=P["plastic"], dist=.2)
        B.add("trim", box((0, .95, .52), (.16, .28, .11), .03 if hi else 0.), pal=P["steel"], dist=.2)
        for s in (1, -1):                                # upper shock mounts
            for y in (AX, -AX): B.add("trim", box((s * .40, y, .90), (.05, .17, .03)), pal=P["plastic"], dist=0.)
    # sliders below the doors, front skid plate
    for s in (1, -1): B.add("trim", tube(smoothpath([(s * .74, .74, .49), (s * .87, .62, .47), (s * .88, 0, .465), (s * .87, -.60, .47), (s * .74, -.74, .49)], 9 if hi else 6 if md else 4), .028, ts), pal=P["cage"], angle=60)
    V = quads([[(-.46, 2.20, .74), (.46, 2.20, .74)], [(-.42, 2.07, .62), (.42, 2.07, .62)], [(-.34, 1.62, .48), (.34, 1.62, .48)], [(-.33, .80, .47), (.33, .80, .47)]]); B.add("trim", facing(V, (0, .4, -1)), pal=P["alu"], dist=0.)
    # front bumper: chrome blade, bull bar, two covered rally lamps
    def blade(y, z, hw, h, bow, n, back):
        d = -1 if back else 1; rows = []
        for x in np.linspace(-hw, hw, n): u = abs(x) / hw; yy = y - d * bow * u ** 2.6; hh = h * (1 - .22 * u ** 3); rows.append([(x, yy - d * .045, z - hh * .80), (x, yy + d * .010, z - hh), (x, yy + d * .032, z - hh * .45), (x, yy + d * .032, z + hh * .45), (x, yy + d * .010, z + hh), (x, yy - d * .045, z + hh * .80)])
        rows = np.array(rows); V = quads(rows); V = V if face_n(V)[len(V) // 4] @ A(0, d, 0) * 1. + (face_n(V)[:, 1] * d).sum() > 0 else V[:, ::-1]; E = [facing([[r[0], r[i], r[i + 1]] for i in range(1, 5)], (np.sign(r[0][0]), 0, 0)) for r in (rows[0], rows[-1])]; return np.concatenate([V] + E)
    n = dict(high=17, medium=9, low=5, rival=5)[tier]; B.add("trim", blade(2.290, .755, .80, .066, .16, n, False), pal=P["chrome"], angle=30); B.add("trim", blade(-2.300, .800, .80, .072, .13, n, True), pal=P["chrome"], angle=30)
    if tier != "rival":
        for s in (1, -1):
            B.add("trim", box((s * .36, -2.18, .80), (.03, .10, .03)), pal=P["steel"], dist=0.); B.add("trim", box((s * .36, 2.18, .755), (.03, .10, .03)), pal=P["steel"], dist=0.)
            if md: B.add("trim", box((s * .60, -2.330, .800), (.024, .022, .098), .010), pal=P["chrome"], dist=.1)
        bar_ = smoothpath([(-.40, 2.28, .72), (-.385, 2.42, .92), (-.33, 2.42, 1.09), (0, 2.44, 1.115), (.33, 2.42, 1.09), (.385, 2.42, .92), (.40, 2.28, .72)], 19 if hi else 11 if md else 7); tubes(B, [bar_], .024, ts, "cage")
        for s in (1, -1): tubes(B, [[(s * .35, 2.42, 1.05), (s * .46, 2.12, 1.13)]], .016, ts, "cage", dist=0.)
        lamp(B, tier, (-.165, 2.40, .955), .095, 1, True); lamp(B, tier, (.165, 2.40, .955), .095, 1, True)
        tubes(B, [[(-.385, 2.415, .85), (.385, 2.415, .85)]], .014, ts, "cage", dist=0.)
    # roof: scoop, lamp bar
    n, m = dict(high=(11, 13), medium=(7, 9), low=(4, 5), rival=(3, 5))[tier]; rows = []
    roof = lambda x, y: float(np.interp(abs(x), G0(1, y, _ht)[::-1, 0], G0(1, y, _ht)[::-1, 2]))
    for y in np.linspace(.005, -.74, n):
        t = (.005 - y) / .745; w = .245 - .05 * t; H = .135 * (1 - ss(.25, 1.0, t) * .97); r = []
        for u in np.linspace(-1, 1, m): x = w * np.sign(u) * abs(u) ** .75; r.append((x, y + .05 * (1 - abs(u) ** 2), roof(x, y) - .012 + H * max(1 - abs(u) ** 5, 0) ** .5))
        rows.append(r)
    V = quads(rows); B.paint(V if face_n(V)[:, 2].mean() > 0 else V[:, ::-1], .3, angle=48); f = np.array(rows[0]); c = A(0, f[m // 2][1], roof(0, 0) + .055); inn = c + (f - c) * A(.88, 1, .84); V = quads([f, inn]); B.paint(facing(V, (0, 1, 0)), .8, dist=0.); deep = inn - A(0, .07, 0); V = quads([inn, deep]); B.add("trim", V if (face_n(V) * (c - V.mean(1))).sum() > 0 else V[:, ::-1], pal=P["plastic"], dist=0.); B.add("trim", facing([[deep[0], deep[i], deep[i + 1]] for i in range(1, m - 1)], (0, 1, 0)), pal=P["mesh"], dist=0.)
    if tier != "rival":
        tubes(B, [smoothpath([(-.56, .10, 1.565), (-.50, .15, 1.645), (0, .19, 1.680), (.50, .15, 1.645), (.56, .10, 1.565)], 9 if md else 5)], .018, ts, "cage")
        for x in (-.40, -.40 + .8 / 3, .40 - .8 / 3, .40): lamp(B, tier, (x, .20 - abs(x) * .06, 1.725 - abs(x) * .03), .066, 1, False)
    # outer cage: over the pillars and down the fastback
    for s in (1, -1):
        ys = np.linspace(.60, -1.90, dict(high=17, medium=10, low=6, rival=5)[tier]); p, nn = G(s, ys, np.full(len(ys), 1.0)); pts = p + A(s * .042, 0, .022); pts = np.r_[[(s * .80, .72, 1.10)], pts, [(s * .71, -2.08, 1.19)]]; B.add("trim", tube(pts, .025, ts), pal=P["cage"], angle=60)
        if md:
            for y in (.02, -.66, -1.25): a, _ = G(s, y, 1.0); B.add("trim", tube([a + A(s * .042, 0, .022), a - A(s * .02, 0, .01)], .014, ts, False), pal=P["cage"], dist=0.)
        # mirrors
        if tier != "rival":
            c = A(s * .90, .40, 1.27); B.add("trim", box(c, (.075, .03, .05), .018 if md else 0.), pal=P["plastic"]); B.add("trim", tube([(s * .76, .44, 1.17), c], .011, ts, False), pal=P["cage"], dist=0.); B.add("trim", facing(quads([[c + A(-.062, -.0305, -.038), c + A(-.062, -.0305, .038)], [c + A(.062, -.0305, -.038), c + A(.062, -.0305, .038)]]), (0, -1, 0)), pal=P["mirror"], occ=False, dist=0.)
    # louvres over the rear window
    n = dict(high=9, medium=8, low=6, rival=4)[tier]; k = 7 if hi else 5 if md else 3; deep = .92 / n * .74
    for y in np.linspace(-.83, -1.74, n):
        w = .425 + (-.8 - y) * .07; rows = []
        for x in np.linspace(-w, w, k): z = roof(x, y) + .002; rows.append([(x, y + .012, z - .012), (x, y, z + .004), (x, y - deep, z + .000), (x, y - deep - .002, z - .016), (x, y - deep + .012, z - .012)])
        rows = np.array(rows); V = quads(rows[:, 1:4] if tier in ("low", "rival") else rows); B.paint(V if face_n(V)[:, 2].sum() > 0 else V[:, ::-1], .50, angle=30, dist=.10)
    if md:
        rows = [[(x, y, roof(x, y) - .012), (x, y, roof(x, y) + .012)] for y in np.linspace(-.79, -1.79, 9) for x in (0.,)]
        for x0 in (-.012, .012): V = quads([[(x0, y, roof(0, y) - .03), (x0, y, roof(0, y) + .010)] for y in np.linspace(-.79, -1.79, 9)]); B.paint(facing(V, (x0, 0, 0)), .5, dist=0.)
        B.paint(facing(quads([[(-.012, y, roof(0, y) + .010), (.012, y, roof(0, y) + .010)] for y in np.linspace(-.79, -1.79, 9)]), (0, -.3, 1)), .5, dist=0.)
    # four tail pipes
    for x in (-.52, -.37, .37, .52):
        sg = dict(high=16, medium=10, low=6, rival=5)[tier]; p = [(x * .86, -1.66, .565), (x, -1.98, .600), (x, -2.36, .650)]; p = smoothpath(p, 6 if hi else 3) if md else p[1:]; B.add("trim", tube(p, .050, sg, False), pal=P["exhaust"], angle=60)
        tip = tube([p[-1], np.array(p[-1]) + A(0, -.065, .010)], [.050, .068], sg, False); B.add("trim", tip, pal=P["exhaust"], angle=60, dist=0.); e = np.array(p[-1]) + A(0, -.065, .010); V = tube([e, e + A(0, .14, -.015)], [.062, .046], sg, False)[:, ::-1]
        if md: B.add("trim", V * 1., pal=P["mat"], dist=0.); a = tube([e, e + A(0, .0005, 0)], [.068, .062], sg, False); B.add("trim", facing(a, (0, -1, 0)), pal=P["steel"], dist=0.)
        V, _ = disc_uv((e[0], e[2]), .056, e[1] + (.12 if md else .004), sg, -1); B.add("trim", V, pal=P["mat"], occ=False, dist=0.)
    if md:
        tubes(B, [[(-.62, -2.12, .73), (.62, -2.12, .73)], [(-.33, -1.74, .54), (-.24, -2.12, .73)], [(.33, -1.74, .54), (.24, -2.12, .73)]], .020, ts, "cage"); B.add("trim", box((0, -2.22, .69), (.018, .09, .035), .008), pal=P["spring"], dist=0.)
        for s in (1, -1):                                # bonnet pins, fuel cap, door handles
            for y in (2.05, .86): p, nn = S(s, A(y), inv(L0, A(y), A(.60), True)); B.add("trim", box(p[0] + A(0, 0, .010), (.016, .016, .010), .005), pal=P["steel"], occ=False, dist=0.)
            p, nn = S(s, A(-.52), inv(L0, A(-.52), A(1.00), False)); B.add("trim", box(p[0] + nn[0] * .012, (.010, .055, .012), .006), pal=P["steel"], occ=False, dist=0.)
        p, nn = S(1, A(-1.36), inv(L0, A(-1.36), A(1.225), False)); V, _ = lathe([(-.01, .055), (.012, .052), (.016, .044), (.016, .001)], 18 if hi else 10); B.add("trim", outward(turn(V, frame(nn[0])[[2, 0, 1]].T, p[0])), pal=P["steel"], dist=0.)
        # wipers
        B.add("trim", tube([(-.08, .612, 1.236), (-.52, .588, 1.238)], .007, 4), pal=P["rubber"], occ=False, dist=0.)
    return B

def lamp(B, tier, c, r, front, covered):
    n = dict(high=18, medium=10, low=6, rival=5)[tier]; c = A(*c); V, _ = ring_y([(-.075, .001), (-.072, r * .55), (-.045, r * .92), (-.01, r * 1.06), (.012, r * 1.06), (.014, r * .96)] if tier != "low" else [(-.06, .001), (-.03, r), (.012, r)], n, c); V = V if (face_n(V) * (V.mean(1) - c - A(0, -.02, 0))).sum() > 0 else V[:, ::-1]; B.add("trim", V, pal=P["plastic"], angle=50, dist=0.)
    V, U = disc_uv((c[0], c[2]), r * .97, c[1] + .010, n, 1); B.add("light", V, const(V, 0., 1., 0.), U=U, C=const(V, RALLY / 10, 1. if covered else 0.), occ=False, dist=0.)

# ---------------------------------------------------------------- suspension: one mesh for four corners, x = 0 at the inner pivot, z = 0 at hub height
def arms(tier):
    B = Bag(); hi, md = tier == "high", tier != "low"; ts = 7 if hi else 5 if md else 3; X = .56
    for s in (1, -1):
        B.add("trim", tube([(0, s * .21, -.13), (.45, s * .02, -.135)], .021, ts, md), pal=P["cage"], angle=60, dist=.15); B.add("trim", tube([(0, s * .15, .10), (.44, s * .015, .125)], .016, ts, md), pal=P["cage"], angle=60, dist=.15)
        a, b = A(.30, s * .115, -.11), A(.055, s * .165, .43)
        if md:
            d = (b - a) / np.linalg.norm(b - a); f = frame(d); L = np.linalg.norm(b - a); B.add("trim", tube([a, a + d * L * .45], .024, ts + 1), pal=P["steel"], angle=60, dist=0.); B.add("trim", tube([a + d * L * .4, b], .014, ts), pal=P["chrome"], angle=60, dist=0.)
            turns, st = (6, 9) if hi else (5, 6); u = np.linspace(0, 1, turns * st + 1); an = u * turns * 2 * math.pi; path = a + np.outer(.14 * L + u * .80 * L, d) + .043 * (np.outer(np.cos(an), f[0]) + np.outer(np.sin(an), f[1])); B.add("trim", tube(path, .0095, 4 if hi else 3, False), pal=P["spring"], angle=70, occ=False, dist=0.)
            if hi:
                for k in (.13, .95): B.add("trim", tube([a + d * L * k, a + d * L * (k + .02)], .054, 10), pal=P["steel"], dist=0.)
        else: B.add("trim", tube([a, b], .035, 4, False), pal=P["spring"], angle=80, dist=0.)
    B.add("trim", tube([(-.10, 0, 0), (.50, 0, 0)], .019, ts, False), pal=P["steel"], angle=60, dist=.15); B.add("trim", box((.45, 0, 0), (.035, .055, .165), .012 if hi else 0.), pal=P["steel"], dist=.15)
    if md:
        for x in (.02, .36): V, _ = lathe([(x, .022), (x + .01, .050), (x + .07, .040), (x + .085, .020)], ts + 3); B.add("trim", outward(V), pal=P["rubber"], angle=40, dist=0.)
    return B.out(["trim"], rays=16)

# ---------------------------------------------------------------- wheels. Left wheel: outer face at -X, origin at the hub
RIM = .245
def wheel(tier):
    """COLOR = (occlusion, part: 0 tyre .25 rim .5 beadlock .75 disc 1 blurred rim, aux: tyre 1 knob top, .5 groove floor, 0 side)"""
    q = T[tier]; seg = q["seg"]; hi, md = tier == "high", tier in ("high", "medium"); D = []; hw = TW / 2; Rg = R_T - (.026 if tier != "rival" else .018)
    def add(V, N, pid, aux, dist=.10): D.append((np.asarray(V, float), N, pid, aux, dist))
    prof = [(-(hw - .055), RIM - .004), (-(hw - .012), RIM + .018), (-(hw + .006), RIM + .075), (-(hw + .002), RIM + .140), (-(hw - .020), Rg - .012), (-(hw - .045), Rg), (hw - .045, Rg), (hw - .020, Rg - .012), (hw + .002, RIM + .140), (hw + .006, RIM + .075), (hw - .012, RIM + .018), (hw - .055, RIM - .004)] if md else [(-(hw - .05), RIM - .004), (-(hw + .004), RIM + .09), (-(hw - .03), Rg), (hw - .03, Rg), (hw + .004, RIM + .09), (hw - .05, RIM - .004)]
    V, U = lathe(prof, seg); i = U[..., 1].astype(int); arr = np.array(prof); fl = (face_n(V) * (V.mean(1) * A(1.4, 1, 1) - (lambda c: np.c_[c[:, 0] * 0, c[:, 1:] / np.linalg.norm(c[:, 1:], axis=1, keepdims=True) * .33])(V.mean(1)))).sum(1) < 0; V[fl], i[fl] = V[fl][:, ::-1], i[fl][:, ::-1]; floor = .5 * (np.abs(arr[i, 1] - Rg) < .013); V2, N = smooth(V, 50); add(V2, N, 0., floor if len(V2) == len(V) else 0.)
    # knobs: chevron pairs in the middle, big shoulder lugs that wrap round the edge
    n = dict(high=22, medium=16, low=14, rival=12)[tier]; pit = 2 * math.pi / n
    def knob(x0, x1, a0, w, skew, r0, r1, side=0):
        """block between x0 and x1, angular width w, running skew radians over its length"""
        C = []
        for r, t in ((r0, 1.), (r1, .86)):
            for x, u in ((x0, 0.), (x1, 1.)):
                for e in (-1, 1): a = a0 + skew * u + e * w * .5 * t; xx = x if t == 1. else (x0 + x1) / 2 + (x - (x0 + x1) / 2) * .92; C.append((xx, r * math.cos(a), r * math.sin(a)))
        C = np.array(C); f = [(4, 5, 7, 6), (0, 1, 5, 4), (2, 6, 7, 3), (0, 4, 6, 2), (1, 3, 7, 5)]; V = outward(np.array([[C[a], C[b], C[c]] for g in f for a, b, c in ((g[0], g[1], g[2]), (g[0], g[2], g[3]))])); m = C.mean(0); g = (face_n(V) * (V.mean(1) - m)).sum(1) < 0; V[g] = V[g][:, ::-1]; ax = (np.hypot(V[..., 1], V[..., 2]) > (r0 + r1) / 2) * .5 + .5; add(V, np.repeat(face_n(V)[:, None], 3, 1), 0., ax, .06)
    for k in range(n):
        a = k * pit
        if tier == "rival":
            for s in (1, -1): knob(s * .012, s * (hw - .020), a + (0 if s > 0 else pit / 2), pit * .56, .12, Rg - .022, R_T)
            continue
        for s in (1, -1):
            o = 0. if s > 0 else pit / 2
            knob(s * (hw - .078), s * (hw + .004 if md else hw - .020), a + o, pit * .50, s * .02, Rg - (.036 if md else .020), R_T)
            knob(s * .012, s * (hw - .095), a + o + pit * .42, pit * .46, .16, Rg - .010, R_T)
            if hi: x = s * (hw + .001); knob(s * (hw - .012), s * (hw + .014), a + o, pit * .34, 0., RIM + .125, Rg - .012)
    # beadlock ring, dished face with eight windows, hub
    xo = -(hw - .040); m = dict(high=40, medium=24, low=12, rival=8)[tier]; circ = lambda r, k, a0=0.: [(r * math.cos(2 * math.pi * j / k + a0), r * math.sin(2 * math.pi * j / k + a0)) for j in range(k)]; nw = 8
    V, _ = lathe([(xo + .03, RIM + .006), (xo - .012, RIM + .004), (xo - .016, RIM - .004), (xo - .012, RIM - .034), (xo + .012, RIM - .038)] if md else [(xo + .02, RIM + .006), (xo - .012, RIM - .006), (xo + .02, RIM - .036)], m); g = (face_n(V) * (V.mean(1) - A(xo + .015, 0, 0) - (lambda c: np.c_[c[:, 0] * 0, c[:, 1:] / np.linalg.norm(c[:, 1:], axis=1, keepdims=True) * (RIM - .015)])(V.mean(1)))).sum(1) < 0; V[g] = V[g][:, ::-1]; add(V, None, .5, 0.)
    if md:
        for k in range(16 if hi else 8): a = 2 * math.pi * k / (16 if hi else 8); add(box((xo - .018, (RIM - .018) * math.cos(a), (RIM - .018) * math.sin(a)), (.005, .0075, .0075), 0., A([1, 0, 0], [0, math.cos(a), -math.sin(a)], [0, math.sin(a), math.cos(a)])), None, .25, 0., 0.)
    dish = A([0, xo + .030], [.075, xo + .030], [.10, xo + .052], [.185, xo + .030], [.212, xo + .012]); X = lambda r: np.interp(r, dish[:, 0], dish[:, 1]); hs = []
    if tier != "rival":
        for k in range(nw):
            a = 2 * math.pi * (k + .5) / nw; c, s_ = math.cos(a), math.sin(a); p = [(.112, -.018), (.176, -.040), (.186, -.030), (.186, .030), (.176, .040), (.112, .018)] if md else [(.112, -.02), (.182, -.042), (.182, .042), (.112, .02)]; hs.append([(u * c - w * s_, u * s_ + w * c) for u, w in p])
    v, f = cdt([circ(.212, m)] + ([circ(r, m if md else 8) for r in ((.075, .100, .1955) if md else (.09,))] if tier != "rival" else []) + hs, [], [(0, 0)]); f = np.array([t for t in f if np.linalg.norm(v[list(t)].mean(0)) < .212 and not any(inside(v[list(t)].mean(0)[None], h)[0] for h in hs)]); P3 = np.stack([X(np.linalg.norm(v, axis=1)), v[:, 0], v[:, 1]], 1); V = P3[f]; g = face_n(V)[:, 0] > 0; V[g] = V[g][:, ::-1]; add(V, None, .25, 0.)
    if hi:
        for h in hs:
            h = np.array(h); r = np.linalg.norm(h, axis=1); V = quads([[(X(q), a, b), (X(q) + .022, a, b)] for q, (a, b) in zip(np.r_[r, r[0]], np.r_[h, h[:1]])]); c = np.r_[0, h.mean(0)]; g = (face_n(V) * (c - V.mean(1)) * A(0, 1, 1)).sum(1) < 0; V[g] = V[g][:, ::-1]; add(V, None, .25, 0., 0.)
    if tier != "rival":
        V, _ = lathe([(xo + .09, .205), (xo + .09, .001)], max(m // 2, 8)); add(facing(V, (-1, 0, 0)), None, .75, 0., 0.)
        V, _ = lathe([(xo + .03, .060), (xo - .006, .052), (xo - .012, .040), (xo - .012, .001)], 16 if hi else 8); g = (face_n(V) * (V.mean(1) - A(xo + .04, 0, 0))).sum(1) < 0; V[g] = V[g][:, ::-1]; add(V, None, .5, 0.)
    if md:
        V, _ = lathe([(hw - .05, RIM - .004), (hw - .06, RIM - .02), (.02, RIM - .03), (.02, .001)], m // 2); g = (face_n(V) * (V.mean(1) * A(0, 0, 0) + A(1, 0, 0) - V.mean(1) * A(0, .5, .5))).sum(1) < 0; V[g] = V[g][:, ::-1]; add(V, None, .75, 0., 0.)      # barrel seen from the inside
    else: V, _ = lathe([(hw - .06, RIM), (hw - .08, .001)], max(m // 2, 6)); add(facing(V, (1, 0, 0)), None, .75, 0., 0.)
    bv = bvh_of([d[0] for d in D]); out = []
    for V, N, pid, aux, dist in D:
        if N is None: V, N = smooth(V, 32)
        a = ao(V, N, bv, dist, 16) if dist > 0 else np.full(V.shape[:2], .35 if pid == .75 else .9); U = np.zeros(V.shape[:2] + (2,)); U[..., 0] = np.arctan2(V[..., 2], V[..., 1]) / (2 * math.pi) + .5; U[..., 1] = np.hypot(V[..., 1], V[..., 2]); out.append((V, N, U, np.stack([a, np.full(a.shape, pid), np.broadcast_to(aux, a.shape)], -1)))
    if md:                                               # the same face spun
        rr = [.212, .190, .150, .112, .075]; V, U = lathe([(X(r) - .002, r) for r in rr], m); g = face_n(V)[:, 0] > 0; V[g], U[g] = V[g][:, ::-1], U[g][:, ::-1]; ii = U[..., 1].astype(int); V2, N = smooth(V, 60); cov = np.array([1., .62, .45, .70, 1.])[ii]; U2 = np.zeros(V.shape[:2] + (2,)); U2[..., 1] = np.array(rr)[ii]; out.append((V, N, U2, np.stack([cov, np.ones(cov.shape), cov * 0], -1)))
    return [np.concatenate([o[i] for o in out]) for i in range(4)]

# ---------------------------------------------------------------- the torn flag, streaming towards the tail; the shader hangs it, bends the pole and waves the cloth
def flag(tier, two_sided=False):
    """COLOR = (occlusion, 1 cloth 0 pole, strip phase); cloth UV = along, up. Rest pose: streaming level along -Y"""
    rng = np.random.default_rng(7); nx, nz = dict(high=(16, 8), medium=(11, 6), low=(7, 4), rival=(6, 4))[tier]; o = []
    k = dict(high=9, medium=6, low=4, rival=3)[tier]; V = tube([POLE + A(0, 0, POLE_H * t) for t in np.linspace(0, 1, k)], np.linspace(.0125, .006, k), 5 if tier == "high" else 3); V, N = smooth(V, 80); o.append((V, N, const(V, 0, 0), const(V, 1., 0., 0.)))
    if tier in ("high", "medium"): V, N = smooth(box(POLE + A(0, 0, .0), (.03, .03, .035), .01), 38); o.append((V, N, const(V, 0, 0), const(V, .8, 0., 0.)))
    z1 = POLE[2] + POLE_H - .02; ln = np.interp(np.arange(nz) / max(nz - 1, 1), np.linspace(0, 1, 6), [.90, 1.0, .82, .94, .74, .88]) * (1 + rng.uniform(-.06, .06, nz)); jag = rng.uniform(-.5, .5, (nx + 1, nz + 1)); T_, U, C = [], [], []
    def pt(i, j): u = i / nx; w = j / nz; w = w + (jag[i, j] * .25 / nz if 0 < j < nz and i > nx * .45 else 0); return u, w * (1 - .16 * u) + .08 * u
    for j in range(nz):
        for i in range(nx):
            u0 = i / nx
            if u0 > ln[j]: continue
            cut_ = ((i, j) in {(int(nx * .62), nz // 2), (int(nx * .80), nz - 2)}) and tier != "low"; gap = .10 * max(0., (i + 1) / nx - .62)            # strips part towards the end
            a, b, c, d = pt(i, j), pt(i + 1, j), pt(i + 1, j + 1), pt(i, j + 1); last = (i + 1) / nx > ln[j]
            tri = [(a, b, c), (a, c, d)] if not (cut_ or last) else [(a, ((a[0] + b[0]) / 2, (b[1] + c[1]) / 2 - .02), d)] if last else [(a, b, d)]
            for t in tri: T_.append([(POLE[0], POLE[1] - p[0] * FLAG_L, z1 - FLAG_H + p[1] * FLAG_H) for p in t]); U.append(t); C.append([(1., 1., (j % 4) / 3.)] * 3)
    V, U, C = np.array(T_), np.array(U, float), np.array(C, float); N = const(V, 1., 0., 0.); o.append((V, N, U, C))
    if two_sided: o.append((V[:, ::-1], -N, U[:, ::-1], C[:, ::-1]))
    return [np.concatenate([x[i] for x in o]) for i in range(4)]

# ---------------------------------------------------------------- inside
def bucket(tier, x, y, z, full=False):
    """racing seat"""
    b = .02 if full or tier == "high" else 0.; o = [("seat", prism([(y - .02, z + .10), (y - .10, z + .14), (y - .25, z + .62), (y - .27, z + .84), (y - .20, z + .86), (y - .14, z + .62), (y - .02, z + .24), (y + .36, z + .20), (y + .38, z + .10)], x - .22, x + .22, b))]
    if tier != "low":
        for s in (1, -1): o.append(("seat", prism([(y + .36, z + .10), (y + .34, z + .30), (y + .05, z + .32), (y - .06, z + .56), (y - .16, z + .60), (y - .23, z + .58), (y - .10, z + .10)], x + s * .215 - .02, x + s * .215 + .02, 0.)))
        for s in (1, -1): o.append(("belt", prism([(y - .115, z + .63), (y - .095, z + .62), (y + .02, z + .27), (y + .0, z + .25)], x + s * .075 - .025, x + s * .075 + .025)))
    return o
def person(tier, x, y, z):
    """helmeted driver"""
    n, m = (16, 9) if tier == "high" else (10, 6) if tier == "medium" else (6, 4); c = A(x, y + .015, z + .925); a = np.linspace(0, math.pi, m); V, _ = lathe([(-.150 * math.cos(q), .127 * math.sin(q) + .0005) for q in a], n); R_ = A([0, 1, 0], [0, 0, 1], [1, 0, 0]); V = np.stack([V[..., 1], V[..., 2], V[..., 0]], -1) * A(.94, 1.12, .92); o = [("helmet", outward(V) + c)]
    hk = A(.94, 1.12, .92); q = lambda az, el, r: A(.1275 * r * math.cos(el) * math.sin(az), .1275 * r * math.cos(el) * math.cos(az), .150 * r * math.sin(el)) * hk + c
    def patch(a0, e0, e1, r, na, ne): V = quads([[q(az, el, r) for el in np.linspace(e0, e1, ne)] for az in np.linspace(-a0, a0, na)]); return V if (face_n(V) * (V.mean(1) - c)).sum() > 0 else V[:, ::-1]
    f = 2 if tier == "high" else 1; o.append(("visor", patch(1.25, -.22, .42, 1.03, 6 * f + 1, 2 * f + 1))); o.append(("cage", patch(1.05, -.75, -.25, 1.10, 4 * f + 1, 2)))
    if tier != "low": P_ = [[q(az, .46, 1.02), q(az, .60, 1.0) + A(0, .055 * math.cos(az * 1.4), .004)] for az in np.linspace(-.95, .95, 4 * f + 1)]; V = quads(P_); o.append(("helmet", np.concatenate([V, V[:, ::-1]])))
    o.append(("suit", prism([(y - .16, z + .22), (y - .20, z + .66), (y - .13, z + .80), (y - .02, z + .78), (y + .07, z + .58), (y + .06, z + .22)], x - .20, x + .20, .045 if tier != "low" else 0.)))
    k = 7 if tier == "high" else 5 if tier == "medium" else 3
    for s in (1, -1): h = A(DX + s * RW * .93, WHEEL_C[1] - .015, WHEEL_C[2] + .03); o.append(("suit", tube([(x + s * .21, y - .06, z + .70), (x + s * .27, y + .13, z + .46), h], [.062, .048, .036], k))); o.append(("rubber", box(h, (.035, .04, .045), .012 if tier != "low" else 0.)))
    for s in (1, -1): o.append(("suit", tube([(x + s * .10, y + .02, z + .26), (x + s * .11, y + .42, z + .36), (x + s * .10, y + .72, z + .10)], [.085, .07, .05], k)))
    return o
FL = .52
def interior(B, tier, ext, full=False):
    for V, N, uv, k in ext.skin:                         # inner skin: the shells turned inwards
        y, z = V[..., 1].mean(1), V[..., 2].mean(1); m = (y < .74) & (y > -.82) if k == "L" else y > -1.8
        if k == "L": m &= np.abs(V[..., 0]).min(1) > .55
        if not m.any(): continue
        V, N = V[m], N[m]; q = V - N * (.030 if k != "V" else .012); B.add("interior", q[:, ::-1], -N[:, ::-1], pal=I["skin"], dist=.35)
    f = lambda V, n, pal, d=.35: B.add("interior", facing(quads(V), n), pal=I[pal], dist=d)
    f([[(-.76, y, FL), (0, y, FL), (.76, y, FL)] for y in np.linspace(.74, -.80, 5)], (0, 0, 1), "floor"); f([[(-.76, .72, FL), (0, .72, FL), (.76, .72, FL)], [(-.74, .70, 1.19), (0, .70, 1.21), (.74, .70, 1.19)]], (0, -1, 0), "skin"); f([[(-.76, -.80, FL), (0, -.80, FL), (.76, -.80, FL)], [(-.72, -.84, 1.16), (0, -.84, 1.18), (.72, -.84, 1.16)]], (0, 1, 0), "skin")
    f([[(-.72, -.84, 1.16), (.72, -.84, 1.16)], [(-.66, -1.80, 1.20), (.66, -1.80, 1.20)]], (0, 0, 1), "plastic"); B.add("interior", box((0, -.05, FL + .10), (.10, .62, .10), 0. if not full else .03), pal=I["skin"], dist=.2)
    ts = 10 if full else dict(high=8, medium=6, low=3)[tier]; roll = [] # cage
    hoop = [(.66, -.62, FL), (.66, -.62, 1.16), (.535, -.62, 1.495), (.45, -.62, 1.570), (0, -.62, 1.600), (-.45, -.62, 1.570), (-.535, -.62, 1.495), (-.66, -.62, 1.16), (-.66, -.62, FL)]; roll.append(hoop); roll.append([(-.62, -.62, 1.22), (.62, -.62, 1.22)])
    for s in (1, -1): roll.append([(s * .66, .56, FL), (s * .655, .55, 1.10), (s * .60, .33, 1.330), (s * .515, .06, 1.495), (s * .495, -.12, 1.545), (s * .495, -.62, 1.550)]); roll.append([(s * .49, -.62, 1.53), (s * .50, -1.55, 1.25)]);
    roll.append([(-.515, .06, 1.503), (0, .07, 1.535), (.515, .06, 1.503)])
    if tier != "low" or full: roll.append([(.66, .52, .74), (.67, -.60, .98)]); roll.append([(-.66, .52, .74), (-.67, -.60, .98)]); roll.append([(-.49, -.62, 1.545), (.6, -.63, .90)])
    for p in roll: B.add("interior", tube(p, .021, ts, False), pal=I["cage"], angle=60, dist=.12)
    for x in (DX, -DX): [B.add("interior", V, pal=I[k], dist=.25, angle=50) for k, V in bucket(tier, x, -.42, FL, full)]
    if not full:
        [B.add("interior", V, pal=I[k], dist=.25, angle=60) for k, V in person(tier, DX, -.40, FL - .05)]
        B.add("interior", prism([(.70, 1.20), (.36, 1.215), (.33, 1.18), (.35, .92), (.70, .86)], -.64, .64), pal=I["dash"], dist=.25)
    if tier == "high" or full:                           # extinguisher, window net
        B.add("interior", tube([(.18, -.74, FL + .10), (.52, -.74, FL + .10)], .065, 12), pal=I["red"], angle=50, dist=.2)
    if tier != "low" or full:
        for z in np.linspace(1.24, 1.51, 5): B.add("interior", box((.655 - (z - 1.24) * .30, -.36, z), (.004, .24, .009)), pal=I["belt"], dist=0., occ=False)
        for y in np.linspace(-.58, -.14, 5): B.add("interior", box((.612, y, 1.375), (.004, .009, .14), 0., A([math.cos(.29), 0, -math.sin(.29)], [0, 1, 0], [math.sin(.29), 0, math.cos(.29)])), pal=I["belt"], dist=0., occ=False)

def cockpit(B):
    """what only the driver sees: panel, gauges, switches, column, gear lever"""
    ad = lambda V, pal, d=0., **k: B.add("interior", V, pal=I[pal], dist=d, **k); n = 25; rows = []
    for x in np.linspace(-.665, .665, n): b = .02 * (1 - (abs(x) / .665) ** 2); rows.append([(x, .690, 1.185), (x, .50, 1.205 + b * .3), (x, .385, 1.212), (x, .355, 1.196), (x, .348, 1.17), (x, .372, .93), (x, .44, .90), (x, .66, .88)])
    V = quads(rows); ad(V if face_n(V)[: len(V) // 3][:, 2].mean() - face_n(V)[:, 1].mean() > 0 else V[:, ::-1], "dash", .3, angle=45)
    py = lambda z: .348 + (1.17 - z) / .24 * .024; nrm = A(0, -.995, .10); nrm /= np.linalg.norm(nrm); up = A(0, .10, .995); at = lambda x, z, d=0.: A(x, py(z), z) + nrm * d
    # display: carbon-black pod with the live panel
    PZ = 1.190; w, h = .182, .0407; V = np.concatenate([box(at(DX, PZ, -.012), (w + .014, .046, h + .014), .010, np.stack([A(1, 0, 0), -nrm, up], 1))]); ad(V, "plastic", .1); a = [at(DX - w, PZ, .0345) - up * h, at(DX + w, PZ, .0345) - up * h, at(DX + w, PZ, .0345) + up * h, at(DX - w, PZ, .0345) + up * h]; V = np.array([[a[0], a[1], a[2]], [a[0], a[2], a[3]]]); uv = A([0, 0], [1, 0], [1, 1], [0, 1]); B.add("display", V, const(V, *nrm), U=np.array([uv[[0, 1, 2]], uv[[0, 2, 3]]]), dist=0.)
    M = np.stack([-nrm, A(1, 0, 0), up], 1); M = np.stack([nrm, A(1, 0, 0), up], 1)
    def gauge(x, z, r, ang):
        V, _ = lathe([(0, r + .006), (.014, r + .006), (.017, r + .002), (.015, r - .003), (.004, r - .004)], 28); V = turn(V, M, at(x, z)); ad(V if (face_n(V) * (V.mean(1) - at(x, z))).sum() > 0 else V[:, ::-1], "alu"); V, _ = lathe([(.004, r - .003), (.004, .0005)], 28); V = turn(V, M, at(x, z)); ad(facing(V, nrm), "gloss")
        for k in range(9): q = math.radians(220 - k * 32.5); d = A(1, 0, 0) * math.cos(q) + up * math.sin(q); e = np.cross(nrm, d); ad(box(at(x, z, .005) + d * r * .76, (r * .10, .0010, .0006), 0., np.stack([d, e, nrm], 1)), "white" if k < 7 else "red", occ=False)
        q = math.radians(ang); d = A(1, 0, 0) * math.cos(q) + up * math.sin(q); e = np.cross(nrm, d); ad(box(at(x, z, .0065) + d * r * .30, (r * .42, .0013, .0006), 0., np.stack([d, e, nrm], 1)), "red", occ=False)
    for x, z, r, an in ((-.02, 1.115, .036, 120), (.075, 1.115, .036, 80), (.17, 1.115, .036, 150)): gauge(x, z, r, an)
    ad(box(at(.075, 1.02, .002), (.155, .004, .034), .002, np.stack([A(1, 0, 0), -nrm, up], 1)), "alu")
    for k in range(7):
        x = -.045 + .040 * k; ad(turn(outward(lathe([(0, .008), (.006, .0075), (.007, .001)], 10)[0]), M, at(x, 1.022, .006)), "plastic"); ad(tube([at(x, 1.022, .010), at(x, 1.022 + (.012 if k % 3 else -.012), .030)], [.0028, .0042], 6), "steel"); ad(box(at(x, .997, .007), (.012, .0008, .0035), 0., np.stack([A(1, 0, 0), -nrm, up], 1)), "white" if k != 3 else "red", occ=False)
    ad(turn(outward(lathe([(0, .021), (.010, .020), (.016, .015), (.017, .001)], 18)[0]), M, at(.275, 1.105, .002)), "red")
    # passenger side: grab handle, road book holder
    ad(tube([at(.36, 1.13), at(.36, 1.13, .05), at(.58, 1.13, .05), at(.58, 1.13)], .009, 8), "steel"); ad(box(at(.47, 1.03, .008), (.105, .010, .050), .004, np.stack([A(1, 0, 0), -nrm, up], 1)), "plastic"); ad(box(at(.47, 1.03, .019), (.090, .0012, .040), 0., np.stack([A(1, 0, 0), -nrm, up], 1)), "white", occ=False)
    for z in (1.055, 1.040, 1.022, 1.008): ad(box(at(.455, z, .0208), (.060, .0004, .0022), 0., np.stack([A(1, 0, 0), -nrm, up], 1)), "plastic", occ=False)
    ax = A(0, -math.sin(WHEEL_A), math.cos(WHEEL_A)); ad(tube([WHEEL_C - ax * .03, WHEEL_C - ax * .16, A(DX, .56, .98)], [.022, .026, .030], 12), "plastic", .1, angle=60)
    for s in (1, -1): ad(prism([(WHEEL_C[1] + .055, WHEEL_C[2] - .05), (WHEEL_C[1] + .062, WHEEL_C[2] + .012), (WHEEL_C[1] + .055, WHEEL_C[2] + .012), (WHEEL_C[1] + .048, WHEEL_C[2] - .05)], DX + s * .10 - .020, DX + s * .10 + .020), "plastic")
    # gear lever and handbrake on the tunnel, plumb line of the cage pads, inside mirror
    ad(tube([(.0, .10, .72), (.01, .06, .98)], [.012, .009], 8), "steel"); ad(outward(turn(lathe([(-.028, .001), (-.024, .016), (0, .026), (.022, .018), (.028, .001)], 14)[0], A([0, 1, 0], [0, 0, 1], [1, 0, 0]), (.01, .058, 1.0))), "gloss", angle=60); ad(tube([(-.07, -.05, .72), (-.07, .03, 1.02)], [.014, .017], 8), "red", angle=60)
    ad(box((0, .035, 1.475), (.115, .012, .028), .010, rx(-.10)), "plastic"); ad(box((0, .0225, 1.474), (.105, .001, .022), 0., rx(-.10)), "visor", occ=False)
    ad(tube([(-.513, .06, 1.503), (-.30, .063, 1.518)], .034, 10), "seat", angle=60); ad(tube([(.30, .063, 1.518), (.513, .06, 1.503)], .034, 10), "seat", angle=60)

def steering(tier):
    """hub at the origin, posed about WHEEL_A"""
    o = []; k, m = dict(cockpit=(56, 10), high=(20, 5), medium=(14, 4))[tier]; full = tier == "cockpit"; a = np.linspace(0, 2 * math.pi, k + 1)[:-1]; o.append(("rubber", tube(np.stack([RW * np.cos(a), RW * np.sin(a) - .018 * ss(-.6, -1., np.sin(a)) * -1, 0 * a + .030], 1), .0145, m, closed=True))); lz = lambda pr, n: outward(np.stack([(q := lathe(pr, n)[0])[..., 1], q[..., 2], q[..., 0]], -1))
    o.append(("plastic", lz([(-.02, .030), (.004, .042), (.012, .040), (.014, .001)], 24 if full else 8)))
    for q in (0, 180, -90): q = math.radians(q); r = A([math.cos(q), -math.sin(q), 0], [math.sin(q), math.cos(q), 0], [0, 0, 1]); a_, b_ = r @ A(.030, 0, .006), r @ A(RW - .008, 0, .028); d = (b_ - a_) / np.linalg.norm(b_ - a_); e = r @ A(0, 1, 0); o.append(("alu", box((a_ + b_) / 2, (np.linalg.norm(b_ - a_) / 2, .017, .0022), 0., np.stack([d, e, np.cross(d, e)], 1))))
    if full:
        for s in (1, -1):
            for j, c in enumerate(("red", "white")): o.append((c, lz([(.0, .009), (.006, .008), (.007, .0005)], 12) + A(s * (.075 + .03 * j), .0, .0165 + .005 * j)))
        aa = np.linspace(math.radians(84), math.radians(96), 5); o.append(("red", tube(np.stack([RW * np.cos(aa), RW * np.sin(aa), 0 * aa + .030], 1), .0156, 10)))
        g = text("DO", .024, 1.05, 2); V = np.concatenate([g, np.full(g.shape[:2] + (1,), .0148)], -1); o.append(("white", V if face_n(V)[:, 2].mean() > 0 else V[:, ::-1]))
    M = np.stack([A(1, 0, 0), A(0, math.cos(WHEEL_A), math.sin(WHEEL_A)), A(0, -math.sin(WHEEL_A), math.cos(WHEEL_A))], 1); B = Bag()
    for pal, V in o: B.add("interior", V @ M.T, pal=I[pal], dist=.06, angle=45)
    return B.out(["interior"], rays=16)

# ---------------------------------------------------------------- outputs
def tier_glb(tier):
    ext = exterior(tier); log(tier, {k: sum(len(p[0]) for p in v) for k, v in ext.g.items()}); body = ext.out(["paint", "trim", "light", "glass"], rays=28 if tier != "low" else 16); inn = Bag(); interior(inn, tier, ext); nodes = [("Body", A(0, 0, 0), body), ("Interior", A(0, 0, 0), inn.out(["interior"], [], 14))]
    if tier != "low": nodes.append(("Steering", WHEEL_C, steering(tier)))
    nodes += [("Arm", A(0, 0, 0), arms(tier)), ("Wheel", A(0, 0, 0), [("wheel", *wheel(tier))]), ("Flag", A(0, 0, 0), [("flag", *flag(tier))])]; tot = write_glb(f"{OUT}/buggy_{tier}.glb", nodes); log("TOTAL", tier, sum(v * (4 if k[:3] in ("Arm", "Whe") else 1) for k, v in tot.items()))
def cockpit_glb():
    ext = exterior("medium"); B = Bag(); interior(B, "high", ext, True); cockpit(B); write_glb(f"{OUT}/buggy_cockpit.glb", [("Cockpit", A(0, 0, 0), B.out(["interior", "display"], [], 24)), ("SteeringHi", WHEEL_C, steering("cockpit"))])
def rival_glb():
    """everything in one surface"""
    B = exterior("rival"); [B.add("trim", V, pal=P[dict(helmet="plate", visor="gloss").get(k, "canvas")], angle=60, dist=0.) for k, V in [(k, V) for k, V in person("low", DX, -.40, FL - .05) if k in ("helmet", "suit", "visor")][:3]]; parts = B.out(["paint", "trim", "light", "glass"], rays=16); L = []
    def put(V, N, U, a, part, c): L.append((V, N, U, np.stack([a, np.full(a.shape, part / 8), np.broadcast_to(c, a.shape)], -1)))
    for m, V, N, U, C in parts: put(V, N, U, C[..., 0], RIVAL[m], C[..., 1] if m != "trim" else 0.)
    V, N, U, C = wheel("rival")
    for i, (x, y) in enumerate(((-1, 1), (1, 1), (-1, -1), (1, -1))):
        f = A(-1, -1, 1) if x > 0 else A(1, 1, 1); W, M = V * f, N * f; pid = C[..., 1]; put(W, M, np.stack([pid, C[..., 2]], -1), C[..., 0], RIVAL["tyre"], i / 8)
    V, N, U, C = flag("rival", True); cl = C[..., 1] > .5; L.append((V, N, U, np.stack([C[..., 0], np.where(cl, RIVAL["cloth"], RIVAL["pole"]) / 8, C[..., 2]], -1))); V, N, U, C = [np.concatenate([l[i] for l in L]) for i in range(4)]; tot = write_glb(f"{OUT}/buggy_rival.glb", [("Rival", A(0, 0, 0), [("rival", V, N, U, C)])]); log("TOTAL rival", len(V))

def shadow():
    L = []; hs = [0, .5, .9, 1.0, 1.4, 2.0]; ys = np.linspace(YR, YF, 9)
    for s in (1, -1):
        p, n = S(s, ys[:, None], np.array(hs)[None]); V = quads(p - n * .035); V = V if (face_n(V) * (V.mean(1) - A(0, 0, .9))).sum() > 0 else V[:, ::-1]; L.append(V); gy = np.linspace(-1.75, .55, 7); p, n = G(s, gy[:, None], np.array([0, 1., 1.3, 2.])[None]); V = quads(p - n * .035); V = V if (face_n(V) * (V.mean(1) - A(0, 0, 1.2))).sum() > 0 else V[:, ::-1]; L.append(V)
    for y, d in ((YF - .03, 1), (YR + .03, -1)): p = L0(1, y, np.array(hs)); q = np.r_[p, (p * A(-1, 1, 1))[::-1]]; L.append(facing([[q[0], q[i], q[i + 1]] for i in range(1, len(q) - 1)], (0, d, 0)))
    L.append(facing(quads([[(-.70, y, .58), (.70, y, .58)] for y in (.8, -.8)]), (0, 0, -1))); L.append(facing(quads([[(-.70, y, .82), (.70, y, .82)] for y in (2.0, -2.0)]), (0, 0, -1))); L.append(box((0, -.3, 1.70), (.17, .28, .05))); L.append(tube([POLE, POLE + A(0, 0, POLE_H)], .010, 3)); w = []
    for y, tr in ((AX, TRF), (-AX, TRR)):
        for s in (1, -1): V = outward(lathe([(-TW / 2 + .02, .001), (-TW / 2 + .02, R_T - .025), (TW / 2 - .02, R_T - .025), (TW / 2 - .02, .001)], 14)[0]) + A(s * tr / 2, y, R_T); w.append(V)
    V, N = smooth(np.concatenate(L + w), 40); write_glb(f"{OUT}/buggy_shadow.glb", [("ShadowProxy", A(0, 0, 0), [("shadow", V, N, const(V, 0, 0), const(V, 1, 1, 1))])])
    occ = bvh_of(L[:7] + w); w, h, sx, sy = 72, 128, 3.4, 6.2; img = np.zeros((h, w)); D = hemi(96)
    for j in range(h):
        for i in range(w // 2, w): o = ((i + .5) / w * sx - sx / 2, (j + .5) / h * sy - sy / 2, .002); img[j, i] = img[j, w - 1 - i] = sum(occ.ray_cast(o, d.tolist(), 6.)[0] is not None for d in D) / len(D)
    e = np.minimum(np.arange(h), np.arange(h)[::-1])[:, None] / h; f = np.minimum(np.arange(w), np.arange(w)[::-1])[None] / w; img = np.clip(img - .03, 0, 1) * np.clip(np.minimum(e * 9, f * 7), 0, 1); save_png(f"{OUT}/tex_contact.png", np.repeat(img[..., None], 3, 2)); log("contact", img.max())

def textures():
    # tex_body: R distance to the nearest shut line (0..5 cm), G distance to the nearest edge or crease (0..12 cm), B where rust starts. Left half lower body, right half cabin
    n = 512; img = np.zeros((n, 2 * n, 3)); hv = (np.arange(n) + .5) / n * 2; t = (np.arange(n) + .5) / n
    for part, (F, y0, y1) in enumerate(((L0, YF, YR), (G0, YC, YB))):
        ys = y0 + (y1 - y0) * t; Y, H = np.meshgrid(ys, hv); P3 = F(1, Y, H).reshape(-1, 3); den = lambda p: np.concatenate([np.linspace(a, b, max(2, int(np.linalg.norm(np.subtract(b, a)) / .004))) for a, b in zip(p[:-1], p[1:])]); ln = lambda p, top=False: (lambda q: F(1, q[:, 0], inv(F, q[:, 0], q[:, 1], top)))(den(p)); shut, edge = [], []
        if part == 0:
            shut = [ln([(.62, .53), (.60, .95), (.56, 1.12)]), ln([(-.66, .55), (-.70, .90), (-.62, 1.15)]), ln([(.62, .575), (-.66, .575)]), ln([(.80, .02), (.80, .58), (.90, .67), (2.12, .66), (2.15, .02)], True), ln([(-1.86, .0), (-1.86, .60), (-2.12, .62)], True)]
            for y in (AX, -AX): a = np.linspace(.05, math.pi - .05, 200); p = np.stack([y + ARCH * np.cos(a), AZ + ARCH * np.sin(a)], 1); p = p[p[:, 1] > ky("z0", p[:, 0])]; edge.append(F(1, p[:, 0], inv(F, p[:, 0], p[:, 1], False)))
            yy = np.linspace(YR, YF, 900); edge += [F(1, yy, 0 * yy), F(1, yy, 0 * yy + 1.02)]; hh = np.linspace(0, 2, 400); edge += [F(1, 0 * hh + YF, hh), F(1, 0 * hh + YR, hh)]
        else:
            shut = [ln([(-.72, 1.20), (-.72, 1.62)])]; edge = [ln(WIN + WIN[:1]), ln(QUART + QUART[:1]), ln(SCREEN[:3], True), ln(LOUV[:3], True)]; yy = np.linspace(YB, YC, 700); edge += [F(1, yy, 0 * yy + 1.03), F(1, yy, 0 * yy)]
        def dist(sets):
            q = np.concatenate(sets); kd = KDTree(len(q)); [kd.insert(p, i) for i, p in enumerate(q.tolist())]; kd.balance(); return np.array([kd.find(p)[2] for p in P3.tolist()]).reshape(n, n)
        ds, de = dist(shut), dist(edge); Z = P3[:, 2].reshape(n, n); low = 1 - ss(.55, .95, Z) if part == 0 else 1 - ss(1.2, 1.36, Z); rust = np.clip(.65 * low + .55 * np.exp(-de / .05) + .30 * np.exp(-ds / .025), 0, 1); img[:, part * n:(part + 1) * n] = np.stack([np.clip(ds / .05, 0, 1), np.clip(de / .12, 0, 1), rust], -1)
    save_png(f"{OUT}/tex_body.png", img)
    # tex_wear (tiles): R blotches, G scratches, B fine grain and streaks
    n = 512; rng = np.random.default_rng(3); fx = np.fft.fftfreq(n)[None] * n; fy = np.fft.fftfreq(n)[:, None] * n; fr = np.hypot(fx, fy)
    def noise(lo, hi, p, ax=1.): a = np.fft.fft2(rng.normal(size=(n, n))); k = np.hypot(fx * ax, fy / ax); w = np.where((k >= lo) & (k <= hi), np.maximum(k, 1) ** -p, 0); a = np.real(np.fft.ifft2(a * w)); a = (a - a.mean()) / a.std(); return .5 + .5 * np.tanh(a * .75)
    blot = noise(3, 200, 1.55); fine = .6 * noise(20, 250, .7) + .4 * noise(4, 90, .9, 3.); scr = np.zeros((n, n))
    for i in range(260):
        long = i < 60; a = rng.normal(0, .22) if rng.random() < .75 else rng.uniform(0, 3.14); l = rng.uniform(60, 200) if long else rng.uniform(10, 60); x, y = rng.uniform(0, n, 2); m = int(l * 2); u = np.linspace(0, l, m); b = rng.normal(0, .0015); px = x + u * math.cos(a) - b * u * u * math.sin(a); pz = y + u * math.sin(a) + b * u * u * math.cos(a); s = rng.uniform(.35, 1.) * np.sin(np.linspace(0, math.pi, m)) ** .4
        for ox, oz, k in ((0, 0, 1.), (0, 1, .45)): ix, iz = (px + ox).astype(int) % n, (pz + oz).astype(int) % n; np.maximum.at(scr, (iz, ix), s * k)
    save_png(f"{OUT}/tex_wear.png", np.stack([blot, scr, fine], -1))
    # digits 0-9, signed distance
    w, h, q = 48, 64, 4; o = np.zeros((h, w * 10))
    for d in range(10):
        g = text(str(d), 1., 1., 4, .035); lo, hi = g.reshape(-1, 2).min(0), g.reshape(-1, 2).max(0); g = (g - (lo + hi) / 2) * (h * .72 / (hi[1] - lo[1])); X, Y = np.meshgrid((np.arange(w * q) + .5) / q - w / 2, (np.arange(h * q) + .5) / q - h / 2); m = raster(g, X, Y); r = 5 * q; di = np.full(m.shape, 99.); do = di.copy()
        for a in range(-r, r + 1, 1):
            for b in range(-r, r + 1, 1):
                l = math.hypot(a, b) / q
                if l <= 5: s = np.roll(np.roll(m, a, 0), b, 1); do = np.where(s, np.minimum(do, l), do); di = np.where(~s, np.minimum(di, l), di)
        sd = np.where(m, np.minimum(di, 5), -np.minimum(do, 5)).reshape(h, q, w, q).mean((1, 3)); o[:, d * w:(d + 1) * w] = sd / 10 + .5
    save_png(f"{OUT}/tex_digits.png", np.repeat(o[..., None], 3, 2)); log("textures")

def dims():
    g = lambda p: [round(float(p[0]), 4), round(float(p[2]), 4), round(-float(p[1]), 4)]; ax = (0, -math.sin(WHEEL_A), math.cos(WHEEL_A))
    json.dump(dict(wheelbase=2 * AX, track_front=TRF, track_rear=TRR, radius_front=R_T, radius_rear=R_T, length=4.90, width=2.26, height=1.80, tyre_width=TW, width_mirrors=2.26, front_overhang_z=-2.46, rear_z=2.43, steer_pivot=g(WHEEL_C), steer_axis=g(ax), eye=g(EYE), arm_x=ARM_X, flag_base=g(POLE), flag_top=round(float(POLE[2] + POLE_H), 3)), open(f"{OUT}/buggy_dims.json", "w"), indent=1)

if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True); want = set(ARGS); full = "all" in want; dims()
    if full or "tex" in want: textures()
    if full or "shadow" in want: shadow()
    for t_ in ("low", "medium", "high"):
        if full or t_ in want: tier_glb(t_)
    if full or "cockpit" in want: cockpit_glb()
    if full or "rival" in want: rival_glb()
