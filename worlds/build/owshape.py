"""Land shaping shared by newer worlds (forest): road lines through bends, a smooth height field through chosen points, erosion, rivers. numpy only."""
from owutil import *
def belt(a, b, C):
    """road line from a to b through bends (x, z, r). |r| < 40: a circle round x, z, + = right-hand, for hairpins. Larger: the corner at x, z rounded with that radius. Returns points and the bend radius at each"""
    C = [list(map(float, c)) for c in C]; V = [np.array(c[:2]) for c in C]; big = [abs(c[2]) >= 40 for c in C]; want = [abs(c[2]) for c in C]
    for i, g in enumerate(big):
        if g: C[i][2] = 0.
    for it in range(9):
        P = [(*a, 0.)] + C + [(*b, 0.)]; tan = []
        for (x0, z0, r0), (x1, z1, r1) in zip(P[:-1], P[1:]):
            d = np.array([x1 - x0, z1 - z0], float); L = np.hypot(*d); d /= L; s = (r1 - r0) / L; assert abs(s) < 1, ("circles overlap", (x0, z0, r0), (x1, z1, r1))
            u = np.sqrt(1 - s * s) * d - s * np.array([-d[1], d[0]]); n = np.array([-u[1], u[0]]); tan.append((np.array([x0, z0]) - n * r0, np.array([x1, z1]) - n * r1, u))
        if it == 8: break
        for i, g in enumerate(big):
            if not g: continue
            p = tan[i][0] if i == 0 or not big[i - 1] else V[i - 1]; q = tan[i + 1][1] if i == len(C) - 1 or not big[i + 1] else V[i + 1]; u, v = V[i] - p, q - V[i]; lu, lv = np.hypot(*u), np.hypot(*v); u, v = u / lu, v / lv
            an = np.arctan2(u[0] * v[1] - u[1] * v[0], u @ v); h = np.tan(abs(an) / 2) + 1e-6; r = min(want[i], .47 * min(lu, lv) / h); m = v - u; m /= np.hypot(*m) + 1e-9; c = V[i] + m * r / np.cos(an / 2) if abs(an) > .02 else V[i]; C[i] = [c[0], c[1], np.sign(an) * r if abs(an) > .02 else 0.]
    Q = []; K = []
    for i, (p, q, u) in enumerate(tan):
        m = max(int(np.hypot(*(q - p)) / 14), 1); t = np.linspace(0, 1, m + 1)[1 if i else 0:-1 if i < len(tan) - 1 else None]; Q += [p + (q - p) * v for v in t]; K += [1e9] * len(t)
        if i < len(tan) - 1:
            x, z, r = P[i + 1]; c = np.array([x, z]); v = tan[i + 1][2]; an = np.arctan2(u[0] * v[1] - u[1] * v[0], u @ v)
            if not big[i] and an * r < 0: an += 2 * np.pi * np.sign(r)
            if abs(an * r) < 2: Q.append(q); K.append(1e9); continue
            m = max(int(abs(an * r) / (5. if abs(r) < 40 else 10.)), 2); o = q - c
            for f in np.linspace(0, 1, m + 1): cs, sn = np.cos(an * f), np.sin(an * f); Q.append(c + np.array([o[0] * cs - o[1] * sn, o[0] * sn + o[1] * cs])); K.append(abs(r))
    return np.array(Q), np.array(K)
def tps(C, reg=6e-4, blur=3.):
    """N x N smooth field through rows of x, z, height: thin-plate spline on a 12 m grid, resampled"""
    C = np.array(C, float); P = C[:, :2] / 1000.; f = lambda r2: .5 * r2 * np.log(r2 + 1e-9); n = len(P)
    K = f(((P[:, None] - P[None]) ** 2).sum(-1)) + np.eye(n) * reg; A = np.block([[K, np.ones((n, 1)), P], [np.ones((1, n)), np.zeros((1, 3))], [P.T, np.zeros((2, 3))]]); s = np.linalg.solve(A, np.r_[C[:, 2], 0, 0, 0])
    g = np.clip(ORG + np.arange(257) * 12., -1330, 1330) / 1000; X, Z = np.meshgrid(g, g); o = s[n] + s[n + 1] * X + s[n + 2] * Z
    for i in range(n): o = o + s[i] * f((X - P[i, 0]) ** 2 + (Z - P[i, 1]) ** 2)
    c = np.arange(N) * .25; x, z = np.meshgrid(c, c); i = x.astype(int); j = z.astype(int); u, v = x - i, z - j; return blur2(((o[j, i] * (1 - u) + o[j, i + 1] * u) * (1 - v) + (o[j + 1, i] * (1 - u) + o[j + 1, i + 1] * u) * v).astype(np.float32), blur)
def erode(U, fix, h, cap, cell, K, m=.45, it=34):
    """stream-power erosion: uplift U per step where not fixed, water cuts down, slopes stay under cap. Gives ridges and side valleys"""
    n = h.shape[0]; h = h.astype(float); idx = np.arange(n * n).reshape(n, n); fx = fix.ravel().tolist(); u = U.ravel().tolist(); cp = cap.ravel().tolist(); kk = K.ravel().tolist()
    for _ in range(it):
        best = np.zeros((n, n)); rec = idx.copy(); dst = np.ones((n, n)); q = np.pad(h, 1, constant_values=1e9)
        for dj in (-1, 0, 1):
            for di in (-1, 0, 1):
                if di or dj: d = cell * np.hypot(di, dj); g = (h - q[1 + dj:n + 1 + dj, 1 + di:n + 1 + di]) / d; k = g > best; best[k] = g[k]; rec[k] = (idx + dj * n + di)[k]; dst[k] = d
        o = np.argsort(h.ravel(), kind="stable").tolist(); rc = rec.ravel().tolist(); ds = dst.ravel().tolist(); H = h.ravel().tolist(); A = [1.] * (n * n)
        for i in reversed(o):
            if rc[i] != i: A[rc[i]] += A[i]
        for i in o:
            if fx[i]: continue
            j = rc[i]
            if j == i: H[i] += u[i]; continue
            f = kk[i] * A[i] ** m / ds[i]; v = (H[i] + u[i] + f * H[j]) / (1 + f); t = H[j] + cp[i] * ds[i]; H[i] = v if v < t else t
        h = np.array(H).reshape(n, n)
    return h
class Wide:
    """a height grid larger than the map (n x n, cell c, from o), for the hills at the edge and the far ring that starts from them"""
    def __init__(s, n=420, c=9.6, o=-2016.): s.n, s.c, s.o = n, c, o; g = o + np.arange(n) * c; s.X, s.Z = np.meshgrid(g, g); s.H = None
    def at(s, x, z):
        fx = np.clip((x - s.o) / s.c, 0, s.n - 1.001); fz = np.clip((z - s.o) / s.c, 0, s.n - 1.001); i = fx.astype(int); j = fz.astype(int); u, v = fx - i, fz - j; H = s.H; return (H[j, i] * (1 - u) + H[j, i + 1] * u) * (1 - v) + (H[j + 1, i] * (1 - u) + H[j + 1, i + 1] * u) * v
class River:
    """a stream along a line of (x, z, water level, half width, depth). level() and half() by metres along it"""
    def __init__(s, pts, step=6.):
        P = np.array(pts, float); s.p = spline(P[:, :2], step); s.s = np.r_[0, np.cumsum(np.hypot(*np.diff(s.p, axis=0).T))]; s.L = s.s[-1]; s.k = np.array([s.near(*q[:2]) for q in P]); s.k[0] = 0; s.k[-1] = s.L; s.v, s.w, s.dp = P[:, 2], P[:, 3], P[:, 4]; s.pins = []
    def near(s, x, z): return float(s.s[np.hypot(s.p[:, 0] - x, s.p[:, 1] - z).argmin()])
    def pin(s, x, z, half=16., ramp=22., width=None):
        """level water around x, z, for a ford. Returns its height"""
        q = s.near(x, z); y = float(np.interp(q, s.k, s.v)); s.pins.append((q, y, half, ramp, width)); return y
    def level(s, d):
        v = np.interp(d, s.k, s.v)
        for q, y, h, r, _ in s.pins: k = 1 - smoothstep(h, h + r, np.abs(d - q)); v = v * (1 - k) + y * k
        return v
    def half(s, d):
        v = np.interp(d, s.k, s.w)
        for q, _, h, r, w in s.pins:
            if w: k = 1 - smoothstep(h * .5, h + r, np.abs(d - q)); v = v * (1 - k) + w * k
        return v
    def depth(s, d): return np.interp(d, s.k, s.dp)
    def strip(s, s0, s1, st, extra):
        """water surface as a band: rows of left and right points, triangles (clockwise from above), centre line"""
        ss = np.linspace(s0, s1, max(int((s1 - s0) / st), 2) + 1); c = np.stack([np.interp(ss, s.s, s.p[:, i]) for i in (0, 1)], -1); t = np.gradient(c, axis=0); t /= np.linalg.norm(t, axis=1)[:, None]; r = np.stack([-t[:, 1], t[:, 0]], -1); y = s.level(ss); b = (s.half(ss) + (extra(ss) if callable(extra) else extra))[:, None]; m = len(ss)
        V = np.empty((2 * m, 3)); V[0::2, [0, 2]] = c - r * b; V[1::2, [0, 2]] = c + r * b; V[:, 1] = np.repeat(y, 2); i = np.arange(m - 1) * 2; I = np.stack([i, i + 2, i + 3, i, i + 3, i + 1], -1).ravel(); return V, I, np.c_[c[:, 0], y, c[:, 1]], b[:, 0]
