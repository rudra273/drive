"""Forest conifers from two scanned trees (Poly Haven, CC0): photographed branch cards, light meshes that follow the real branches, far pictures.
tools/heavy.sh blender -P worlds/kit_trees/build/trees.py   ->  raw/trees.{bin,json}, ../tex/{trees,imp,imp_n}.png   (then bake.gd, see build.sh)"""
import sys, os
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.abspath(os.path.join(HERE, "../../..")); VEG = os.path.join(ROOT, "world/build/veg.py")
sys.path.insert(0, HERE); sys.path.insert(0, os.path.dirname(VEG)); __file__ = VEG
exec(compile(open(VEG).read().split("\ndef main():")[0], VEG, "exec"))      # its render helpers: obj mat shoot dilate clear img_np resize
import scan
HERE = os.path.dirname(os.path.abspath(scan.__file__))      # the helpers above bring their own HERE, which is the race world
OUT = os.path.join(HERE, "../tex"); RAWD = os.path.join(HERE, "raw"); os.makedirs(OUT, exist_ok=True); os.makedirs(RAWD, exist_ok=True); rs = np.random.RandomState(9)
nrm = lambda a: a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1e-9)
def smooth(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
class Tree:
    def __init__(s, name, node, H, wide, wood):
        T = scan.tree(name, node); s.name = name; y1 = max(q['v'][:, 1].max() for q in T.values()); base = np.concatenate([q['v'] for k, q in T.items() if not k.startswith(('twig', 'dead'))]); foot = base[base[:, 1] < .3]; c = foot.mean(0) * [1, 0, 1]
        s.k = np.array([wide, 1, wide]) * (H / y1); s.H = H; s.T = T; s.wood = wood
        for q in T.values(): q['v'] = (q['v'] - c) * s.k; q['n'] = nrm(q['n'] / s.k)
        s.tw = [k for k in T if k.startswith('twig')][0]; v = T[s.tw]['v']; h = v[:, 1]; r = np.hypot(v[:, 0], v[:, 2]); b = np.linspace(0, H, 25); k = np.clip(np.digitize(h, b) - 1, 0, 23); s.R = np.array([np.percentile(r[k == i][::7], 92) if (k == i).sum() > 50 else np.nan for i in range(24)]); g = np.isnan(s.R); s.R[g] = np.interp(np.flatnonzero(g), np.flatnonzero(~g), s.R[~g]); s.R = np.convolve(np.pad(s.R, 1, 'edge'), [.25, .5, .25], 'valid'); s.lo = h.min()
    def shade(s, p):
        """how much daylight reaches a point of the crown: dark at the trunk and under the boughs, bright at the tips"""
        r = np.hypot(p[..., 0], p[..., 2]) / np.interp(p[..., 1], (np.arange(24) + .5) * s.H / 24, s.R); f = np.clip((p[..., 1] - s.lo) / (s.H - s.lo), 0, 1); return (.40 + .62 * np.clip(r, 0, 1.15) ** 1.2) * (.80 + .24 * f)
    def crown_n(s, p): f = p[..., 1:2] / s.H; q = np.concatenate([p[..., :1], np.interp(p[..., 1:2], (np.arange(24) + .5) * s.H / 24, s.R) * (.35 + .4 * f), p[..., 2:]], -1); return nrm(q)
    def texture(s, k): k = {'dead_branches': 'bark', 'branches_dead': 'branches', 'trunk_c': 'trunk_b'}.get(k, k); return os.path.join(scan.SRC, s.name, "textures", f"{s.name}_{k}_diff_2k.jpg")
    def branches(s):
        """the real boughs: base, middle and tip of the wood and the needles that belong to each"""
        q = s.T[s.wood]; l = scan.parts(q['i'], len(q['v'])); u, inv, c = np.unique(l, return_inverse=True, return_counts=True); B = []
        for j in range(len(u)):
            p = q['v'][inv == j]
            if np.ptp(p[:, 1]) > .5 * s.H: continue
            r = np.hypot(p[:, 0], p[:, 2]); o = np.argsort(r); a = p[o[:5]].mean(0); t = p[o[-5:]].mean(0); L = np.linalg.norm(t - a)
            if L > .25: B.append((a, p[o[len(o) // 2 - 3:len(o) // 2 + 3]].mean(0), t))
        s.B = np.array(B); w = s.T[s.tw]; tri = w['v'][w['i'][:, 0]]; best = np.full(len(tri), 1e9, np.float32); s.own = np.zeros(len(tri), np.int32)
        for j, (a, m, t) in enumerate(s.B):
            for p0, p1 in ((a, m), (m, t + (t - m) * .2)):
                d = p1 - p0; f = np.clip((tri - p0) @ d / (d @ d), 0, 1); e = np.linalg.norm(tri - p0 - f[:, None] * d, axis=1).astype(np.float32); k = e < best; best[k] = e[k]; s.own[k] = j
        return s
fix = lambda a: a / max(a.mean(), 1e-6)
def snap(v, i, uv, cc, tex, w, h, cx, cy, px, py):
    obj(v, i, uv, cc).data.materials.append(mat('tex', tex)); a = shoot((cx, cy, 0), w, h, px, py); clear(); return a
def sub(q, tri): u, inv = np.unique(q['i'][tri], return_inverse=True); return u, inv.reshape(-1, 3)
def boughs(t):
    """base, middle, tip of every piece of wood of a big scan, longest first"""
    q = t.T[t.wood]; l = scan.parts(q['i'], len(q['v'])); u, inv = np.unique(l, return_inverse=True); o = np.argsort(inv, kind='stable'); B = []
    for k in np.split(o, np.cumsum(np.bincount(inv))[:-1]):
        p = q['v'][k]; r = np.hypot(p[:, 0], p[:, 2]); s_ = np.argsort(r); a, m, e = p[s_[:5]].mean(0), p[s_[len(s_) // 2 - 3:len(s_) // 2 + 3]].mean(0), p[s_[-5:]].mean(0)
        if r.min() < .45 and np.linalg.norm(e - a) > .8: B.append((a, m, e))
    B = np.array(B); return B[np.argsort(-np.linalg.norm(B[:, 2] - B[:, 0], axis=1))]
def fullest(t, B, n):
    """the boughs that carry most needles for their size, of n different lengths, longest first"""
    q = t.T[t.tw]; c = q['v'][q['i'][::9, 0]]; S_ = []
    for a, m, e in B:
        d = nrm(e - a); L = np.linalg.norm(e - a) * 1.1; s_ = nrm(np.cross(d, [0, 1, 0])); v = c - a; y = v @ d; x = v @ s_; k = (y > 0) & (y < L) & (np.abs(x) < .24 * L) & (np.abs(v @ np.cross(s_, d)) < .17 * L); h = np.histogram2d(y[k] / L, x[k] / L, bins=(12, 6), range=((0, 1), (-.24, .24)))[0]; S_.append((h > 12).mean())
    S_ = np.array(S_); o = []
    for g in np.array_split(np.arange(len(B)), n): o.append(g[np.argmax(S_[g])])
    print("boughs taken", o, S_[o].round(2)); return o
def bough_card(t, bough, tone, w=512, h=1024):
    """all needles round one bough of the big scan, seen from above its own plane, base at the bottom edge"""
    a, m, e = bough; d = nrm(e - a); s_ = nrm(np.cross(d, [0, 1, 0])); up = np.cross(s_, d); q = t.T[t.tw]; L = np.linalg.norm(e - a) * 1.10; c = q['v'][q['i'][:, 0]] - a; x, y, z = c @ s_, c @ d, c @ up; an = np.sin(y / L * 34 + bough[0, 1] * 7)
    half = L * (.235 + .035 * an) * np.sqrt(np.clip(np.minimum(y / L * 5., (1.02 - y / L) * 2.3), 0, 1)) * .93; keep = (y > .02 * L) & (y < 1.03 * L) & (np.abs(x) < half) & (np.abs(z) < .17 * L); u, i = sub(q, keep); p = q['v'][u] - a; X = p @ s_; Y = p @ d; Z = p @ up
    nn = np.abs(q['n'][u] @ up); dep = np.clip(Z / (.30 * L) + .5, 0, 1); lit = (.30 + .62 * dep + .26 * nn) * (.84 + .24 * Y / L); obj(np.c_[X, Y, Z], i, q['uv'][u], np.clip(lit, .15, 1.35)[:, None] * tone).data.materials.append(mat('tex', t.texture(t.tw)))
    wood = np.array([[0, 0], [(m - a) @ s_, (m - a) @ d], [(e - a) @ s_, (e - a) @ d]]); wv = []; wi = []
    for k, r in ((0, .024), (1, .014)):
        n_ = len(wv); g = nrm(wood[k + 1] - wood[k]) * r * L / 3; o = np.array([-g[1], g[0]]); wv += [[*(wood[k] - o), -.05], [*(wood[k] + o), -.05], [*(wood[k + 1] + o * .6), -.05], [*(wood[k + 1] - o * .6), -.05]]; wi += [[n_, n_ + 1, n_ + 2], [n_, n_ + 2, n_ + 3]]
    obj(wv, wi, None, np.tile([.20, .15, .10], (len(wv), 1))).data.materials.append(mat('col')); full = L * 1.06; A = shoot((0, full / 2 - .02 * L, 0), full / 2, full, w, h); clear(); print("  bough length %.2f, needles %dk, filled %.2f" % (L, len(i) // 1000, (A[..., 3] > .4).mean())); return A, L
def mip_fill(a): return dilate(a, 24)
def far(t, size, tone, wood_tone, cell=(256, 512)):
    """eight views of the whole scan: colour with crown shade, and normals (x right, y up, z to the camera)"""
    C = np.zeros((cell[1], cell[0] * 8, 4), np.float32); Nn = np.zeros((cell[1], cell[0] * 8, 3), np.float32); w = size[0] / .97; h = size[1] / .976; cy = -.2 - .0123 * size[1] + h / 2; sq = max(w, h)
    mb = MB(); trunk(mb, [[0, -.6, 0], [0, .5, 0], [0, t.H * .5, 0], [0, t.H * .95, 0]], [.29, .22, .12, .02], 12); tv, tn, _, _, _, ti = mb.out(); ti = np.asarray(ti).reshape(-1, 3)      # as thick as the near mesh, the scans are young trees
    for what in 'cn':
        for k, q in t.T.items():
            twig = k == t.tw; i = q['i']; v = q['v']; nw = nrm(t.crown_n(v) * 1. + q['n'] * np.sign((q['n'] * t.crown_n(v)).sum(1, keepdims=True)) * .55) if twig else q['n']; sh = (t.shade(v) * (.82 + .22 * np.clip(q['n'][:, 1] * np.sign((q['n'] * t.crown_n(v)).sum(1)), -.5, 1)))[:, None] if twig else np.clip(.45 + v[:, 1:2] * .03, .45, .62)
            if what == 'c': o = obj(v, i, q['uv'], np.clip(sh * (tone if twig else wood_tone), 0, 1.6)); o.data.materials.append(mat('tex', t.texture(k)))
            else: o = obj(v, i, None, nw * .5 + .5); o.data.materials.append(mat('col'))
        if t.wood == 'branches': obj(tv, ti, None, np.tile([.125, .10, .083], (len(tv), 1)) * np.clip(.7 + tv[:, 1:2] * .03, .7, 1.1) if what == 'c' else tn * .5 + .5).data.materials.append(mat('col'))
        for k in range(8):
            az = k * np.pi / 4; S = int(cell[1] * 2); a = shoot((0, cy, 0), sq, sq, S, S, az); m = int(round(S * w / sq)); m += m % 2; x0 = (S - m) // 2; n_ = int(round(S * h / sq)); y0 = (S - n_) // 2; a = a[y0:y0 + n_, x0:x0 + m].copy()
            if what == 'n': f = a[..., :3] * 2 - 1; d = np.array([np.sin(az), 0, np.cos(az)]); r = np.cross([0, 1, 0], d); a = np.dstack([f @ r, f[..., 1], f @ d, a[..., 3]])
            p = a.copy(); p[..., :3] *= p[..., 3:]; p = area(p, cell[1], cell[0]); p[..., :3] /= np.maximum(p[..., 3:], 1e-3)
            if what == 'c': p[..., 3] = np.clip(p[..., 3] * 1.45, 0, 1); C[:, k * cell[0]:(k + 1) * cell[0]] = mip_fill(p)
            else: g = nrm(p[..., :3] + [0, 0, 1e-3]); g[p[..., 3] < .05] = [0, .3, .95]; Nn[:, k * cell[0]:(k + 1) * cell[0]] = g * .5 + .5
        clear()
    return C, Nn
def area(a, h, w):
    """exact box average to any smaller size"""
    for ax, n in ((0, h), (1, w)):
        a = np.moveaxis(a, ax, 0); N = len(a); c = np.concatenate([np.zeros((1,) + a.shape[1:]), np.cumsum(a, 0, dtype=np.float64)]); e = np.arange(n + 1) * N / n; k = np.minimum(e.astype(int), N - 1); f = (e - k).reshape(-1, *[1] * (a.ndim - 1)); I = c[k] + a[k] * f; a = np.moveaxis((I[1:] - I[:-1]) * n / N, 0, ax)
    return a.astype(np.float32)
# ---------------------------------------------------------------- meshes. uv2 = shade, wind
def trunk(mb, pts, rad, sides):
    pts = np.asarray(pts, float); a = np.linspace(0, 2 * np.pi, sides + 1); R = []; Nn = []; U = []; L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))]; L /= L[-1]
    for k in range(len(pts)): q = np.c_[np.cos(a), a * 0, np.sin(a)]; R.append(pts[k] + q * rad[k]); Nn.append(q); U.append(np.c_[.51 + .48 * np.arange(sides + 1) / sides, np.full(sides + 1, .99 - .48 * L[k])])
    R = np.array(R); Nn = np.array(Nn); fl = np.dot(np.cross(R[1, 1] - R[0, 0], R[1, 0] - R[0, 0]), Nn[0, 0] + Nn[0, 1]) < 0; mb.grid(R, Nn, np.array(U), (1, 1, 1, 1), np.stack([np.clip(.50 + R[..., 1] * .035, .5, .85), R[..., 1] * 0], -1), flip=fl)
def quad(mb, P, N_, UV, S_): mb.add(P, N_, UV, [0, 1, 2, 0, 2, 3], (1, 1, 1, 1), S_)
def fir(t, cards, lod, rs):
    mb = MB(); H = t.H; trunk(mb, [[0, -.6, 0], [0, .5, 0], [0, H * .5, 0], [0, H * .97, 0]] if lod == 0 else [[0, -.6, 0], [0, H * .9, 0]], [.31, .23, .13, .015] if lod == 0 else [.26, .02], 6 if lod == 0 else 3)
    # the scan's own boughs, then what a card tree needs more of: a pointed top and full, hanging skirts
    X = []; n_t, n_s = 16, 20
    for k in range(n_t): f = (k + .5) / n_t; y = H * (.74 + .24 * f); L = 2.15 * (1 - f) ** .8 + .42; g = k * 2.4 + rs.uniform(-.3, .3); X.append((y, L, g, .30 + .75 * f))
    for k in range(n_s): f = (k + .5) / n_s; y = 2.1 + 7.6 * f; L = np.interp(y, (np.arange(24) + .5) * H / 24, t.R) * rs.uniform(.82, 1.02); g = k * 2.4 + 1.1 + rs.uniform(-.3, .3); X.append((y, L, g, -.34 + .22 * f))
    E_ = np.array([[(0, y, 0), (np.cos(g) * L * .5, y + s_ * L * .5 + .05 * L, np.sin(g) * L * .5), (np.cos(g) * L, y + s_ * L * .8, np.sin(g) * L)] for y, L, g, s_ in X]); BB = np.concatenate([t.B, E_]); own = len(t.B)
    ln = np.linalg.norm(BB[:, 2] - BB[:, 0], axis=1); J = np.arange(len(BB)); wide = 1.16; sd_ = rs.randint(1 << 30, size=len(BB))      # each branch has its own random numbers: the light mesh leaves branches out, the others stay as they are
    if lod: J = np.r_[J[:own][np.argsort(-ln[:own] * (.6 + .8 * t.B[:, 0, 1] / H))][:30], J[own:]]; wide = 1.24
    for j in J:
        rs = np.random.RandomState(sd_[j]); a, m, e = BB[j]; k = min(range(len(cards)), key=lambda q: abs(np.log(cards[q][1] / (ln[j] * 1.12))) + rs.rand() * .5); L = ln[j] * 1.13 * (1.04 if lod else 1.); e = a + nrm(e - a) * L; m = a + (e - a) * .5 + (m - (a + (BB[j][2] - a) * .5)) * .9; s_ = nrm(np.cross(e - a, [0, 1, 0])); hw = L * .255 * 1.02 * wide * rs.uniform(.92, 1.12); an = np.radians(rs.uniform(24, 46) if a[1] > 6 else rs.uniform(10, 26)); roll = np.radians(rs.uniform(-14, 14)); u0 = k * .25
        for sd in (-1, 1):
            o = s_ * sd * np.cos(an) * hw + np.array([0, -np.sin(an) + sd * np.sin(roll) * .5, 0]) * hw; ux = lambda f, z: (u0 + .125 + sd * z * .1225, .4995 - (.01 + f * .98) * .499)
            for p0, p1, f0, f1 in (((a, m, 0, .5), (m, e, .5, 1)) if lod == 0 and ln[j] > 1.7 else ((a, e, 0, 1),)):
                P = np.array([p0, p1, p1 + o, p0 + o]); up = np.array([0, .55, 0]); N_ = nrm(t.crown_n(P) + up * .5 + nrm(np.cross(e - a, o) * sd) * .28); sh = t.shade(P) / .86; sh = sh * np.array([1, 1, .93, .93]) * rs.uniform(.90, 1.10); quad(mb, P, N_, [ux(f0, 0), ux(f1, 0), ux(f1, 1), ux(f0, 1)], np.c_[sh, .28 * L * np.array([f0, f1, f1, f0]) + np.array([0, 0, .1, .1])])
    for a_ in (0, np.pi / 2):    # leader: upright boughs make the pointed top
        tall, hw = (3.4, .80) if lod == 0 else (4.6, 1.10); s_ = np.array([np.cos(a_), 0, np.sin(a_)]) * hw; b = np.array([0, H - tall, 0]); q = np.array([0, H + .15, 0]); quad(mb, np.array([b - s_, q - s_, q + s_, b + s_]), nrm(np.array([[-s_[0], .4, -s_[2]], [-s_[0], .8, -s_[2]], [s_[0], .8, s_[2]], [s_[0], .4, s_[2]]])), [(.252, .40), (.252, .004), (.498, .004), (.498, .40)], [[.95, .2]] * 4)
    return mb
def clumps(t, n, rs):
    """groups of needles of the pine: k-means over a sample; centre and radius"""
    q = t.T[t.tw]; p = q['v'][rs.choice(len(q['v']), 30000)].astype(np.float32); c = p[rs.choice(len(p), n, replace=False)]
    for _ in range(18): l = ((p[:, None] - c[None]) ** 2).sum(-1).argmin(1); c = np.array([p[l == k].mean(0) if (l == k).any() else c[k] for k in range(n)])
    return c, np.array([np.percentile(np.linalg.norm(p[l == k] - c[k], axis=1), 88) for k in range(n)])
def clump_card(t, c, r, tone, px=512, back=None):
    q = t.T[t.tw]; ce = q['v'][q['i'][:, 0]]; d = np.linalg.norm(ce - c, axis=1); an = np.arctan2(ce[:, 1] - c[1], ce[:, 0] - c[0]); u, i = sub(q, d < r * (1.02 + .13 * np.sin(an * 5 + c[0] * 9) + .07 * np.sin(an * 11))); v = q['v'][u] - c
    lit = .60 + .34 * np.clip(v[:, 1] / r * .5 + .5, 0, 1) + .22 * np.clip(v[:, 2] / r * .5 + .5, 0, 1); 
    if back is not None: d2 = np.linalg.norm(ce - back, axis=1); u2, i2 = sub(q, d2 < r * .95); w2 = q['v'][u2] - back; obj(np.c_[-w2[:, 2], w2[:, 1], w2[:, 0] - r * 2], i2, q['uv'][u2], np.repeat((.42 + .30 * np.clip(w2[:, 1:2] / r * .5 + .5, 0, 1)), 3, 1) * tone).data.materials.append(mat('tex', t.texture(t.tw)))
    A = snap(v, i, q['uv'][u], lit[:, None] * tone, t.texture(t.tw), r * 2.3, r * 2.3, 0, 0, px, px); print("  clump r %.2f filled %.2f" % (r, (A[..., 3] > .4).mean())); return A
def pine(t, C_, R_, nq, sides, rs):
    mb = MB(); q = t.T[[k for k in t.T if k.startswith('trunk')][0]]['v']; ys = [-.6, .4, t.H * .33, t.H * .62, t.H * .93]; ax = [q[np.abs(q[:, 1] - np.clip(y, .1, q[:, 1].max() - .1)) < .3].mean(0) * [1, 0, 1] + [0, y, 0] for y in ys]; trunk(mb, ax, [.30, .22, .16, .10, .02], sides)
    for j, (c, r) in enumerate(zip(C_, R_)):
        k = j % 4; u0 = (k % 2) * .25; v0 = .5 + (k // 2) * .25; r = r * 1.15 * 1.18; a0 = rs.rand() * np.pi; axis = np.interp(c[1], ys, [q[0] for q in ax]), np.interp(c[1], ys, [q[2] for q in ax])
        for n in range(nq):
            a = a0 + n * np.pi / nq; tl = rs.uniform(-.5, .5); u = np.array([np.cos(a), 0, np.sin(a)]); w = np.array([-np.sin(a) * np.sin(tl), np.cos(tl), np.cos(a) * np.sin(tl)]); P = np.array([c - u * r - w * r, c - u * r + w * r, c + u * r + w * r, c + u * r - w * r]); out = np.array([c[0] - axis[0], (c[1] - t.H * .6) * .5, c[2] - axis[1]]); N_ = nrm(nrm(out + 1e-4) * .7 + (P - c) / r * .5 + [0, .25, 0]); sh = t.shade(c[None])[0] / .84 * np.array([.80, 1.06, 1.06, .80]); quad(mb, P, N_, [(u0 + .003, v0 + .247), (u0 + .003, v0 + .003), (u0 + .247, v0 + .003), (u0 + .247, v0 + .247)], np.c_[sh, np.full(4, .3)])
    return mb
def main():
    A = np.zeros((2048, 2048, 4), np.float32); f = open(os.path.join(RAWD, "trees.bin"), "wb"); man = []
    def save(name, mb):
        e = dict(name=name)
        for k, a in zip("vnuwci", mb.out()):
            a = np.ascontiguousarray(a, np.int32 if k == "i" else np.float32); e[k] = [f.tell(), a.nbytes]; f.write(a.tobytes())
        man.append(e); print(name, "triangles", e["i"][1] // 12)
    G = np.array([.98, 1.06, .82]); big = Tree("fir_tree_01", "a_LOD0", 18.9, 1., "bark"); BB = boughs(big); ln = np.linalg.norm(BB[:, 2] - BB[:, 0], axis=1); print("big scan boughs", len(BB), ln[[0, len(ln) // 2, -1]].round(2)); cards = []
    for k, j in enumerate(fullest(big, BB, 4)): a, L = bough_card(big, BB[j], G); A[:1024, k * 512:k * 512 + 512] = mip_fill(a); cards.append((k, L))
    del big; firs = [Tree("fir_sapling_medium", n + "_LOD0", 18.5, w, "branches").branches() for n, w in (("a", .74), ("b", .78), ("c", .66))]
    P = Tree("pine_tree_01", "b_LOD0", 12.6, 1.18, "bark"); C_, R_ = clumps(P, 24, rs); GP = np.array([.98, 1.06, .80])
    for k, j in enumerate(np.argsort(-R_)[[2, 6, 10, 14]]): A[1024 + (k // 2) * 512:1536 + (k // 2) * 512, (k % 2) * 512:(k % 2) * 512 + 512] = mip_fill(clump_card(P, C_[j], R_[j], GP, back=C_[(j + 7) % 24]))
    b = resize(img_np(firs[0].texture("branches")), 1024, 1024)[..., :3]; b = b * .75 + b.mean(-1, keepdims=True) * .25; A[1024:, 1024:, :3] = np.clip(b * (.27 / b.mean()), 0, 1); A[1024:, 1024:, 3] = 1
    m = A[:1024][A[:1024, :, 3] > .5][:, :3].mean(0); mp = A[1024:, :1024][A[1024:, :1024, 3] > .5][:, :3].mean(0); print("mean colour fir", m.round(3), "pine", mp.round(3)); gf = .30 / m[1]; gp = .33 / mp[1]; A[:1024, :, :3] *= gf; A[1024:, :1024, :3] *= gp; gap = 1 - .62 * (1 - smooth(.15, .75, A[..., 3:])); A[..., :3] *= gap      # dark between the needles, so the small mipmaps keep depth
    write_png(os.path.join(OUT, "trees.png"), np.clip(A, 0, 1))
    for n, F in zip("abc", firs): s_ = ord(n) * 7; save("fir_%s_0" % n, fir(F, cards, 0, np.random.RandomState(s_))); save("fir_%s_1" % n, fir(F, cards, 1, np.random.RandomState(s_)))
    save("pine_1", pine(P, C_, R_, 2, 3, np.random.RandomState(5))); f.close(); json.dump(man, open(os.path.join(RAWD, "trees.json"), "w"))
    if os.environ.get('MESH_ONLY'): return
    I = np.zeros((2048, 2048, 4), np.float32); J = np.zeros((2048, 2048, 3), np.float32); wood = np.array([.8, .75, .7])
    for k, F in enumerate(firs + [P]):
        a = k * 512; I[a:a + 512], J[a:a + 512] = far(F, (9.6, 14.) if F is P else (9.6, 19.2), GP * gp if F is P else G * gf, wood); f_ = (.245 if F is P else .232) / I[a:a + 512][I[a:a + 512, :, 3] > .5][:, 1].mean(); I[a:a + 512, :, :3] *= f_ * np.array([1.03, 1.11, 1.08])      # the same brightness as the near mesh: card colour x mean crown shade
    write_png(os.path.join(OUT, "imp.png"), np.clip(I, 0, 1)); write_png(os.path.join(OUT, "imp_n.png"), np.clip(J, 0, 1)); print("done")
main()
