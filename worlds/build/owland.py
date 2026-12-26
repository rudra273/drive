"""Height field, cliffs, baked light, tiles of static meshes."""
from owutil import *
from owroads import *
TILE = 128.0; NT = 24
class Tiles:
    """static meshes grouped per material in 128 m tiles (lod 0) and 384 m tiles (lod 1)"""
    def __init__(s): s.t = {}
    def _mb(s, mat, lod, x, z):
        c = TILE if lod == 0 else TILE * 3; k = (mat, lod, int(np.clip((x - ORG) // c, 0, SIZE / c - 1)), int(np.clip((z - ORG) // c, 0, SIZE / c - 1)))
        if k not in s.t: s.t[k] = MB()
        return s.t[k]
    def mesh(s, mat, lod, mb, at):
        """at = (x, z) used to choose the tile. lod None = the same mesh near and far"""
        a = mb.out() if isinstance(mb, MB) else mb
        if a is None: return
        for l in ((0, 1) if lod is None else (lod,)): s._mb(mat, l, at[0], at[1]).add(a[0], a[1], a[2], a[5], a[4], a[3])
    def strip(s, mat, lod, V, Nn, UV=(0, 0), C=(1, 1, 1, 1), UV2=(0, 0), flip=False, skip=None):
        """V[rows, cols, 3] cut into tiles along the rows. skip[rows - 1] drops segments"""
        c = TILE if lod == 0 else TILE * 3; r, m = V.shape[:2]; mid = (V[:-1].mean(1) + V[1:].mean(1)) / 2; k = np.floor((mid[:, [0, 2]] - ORG) / c).astype(int); f = lambda q, w: np.broadcast_to(np.asarray(q, np.float32), (r, m, w)); Nn, UV, C, UV2 = f(Nn, 3), f(UV, 2), f(C, 4), f(UV2, 2)
        i = 0
        while i < r - 1:
            j = i + 1
            while j < r - 1 and (k[j] == k[i]).all() and not (skip is not None and skip[j]): j += 1
            if not (skip is not None and skip[i]): s._mb(mat, lod, *(mid[i][[0, 2]])).grid(V[i:j + 1], Nn[i:j + 1], UV[i:j + 1], C[i:j + 1], UV2[i:j + 1], flip)
            i = j
    def pack(s, fields={}):
        o = {}; tri = {}
        for (mat, lod, i, j), mb in s.t.items():
            if not mb.k: continue
            c = TILE if lod == 0 else TILE * 3; a = mb.out(); ctr = (ORG + (i + .5) * c, float(a[0][:, 1].mean()), ORG + (j + .5) * c); o.setdefault(mat, {"near": [], "far": []})["near" if lod == 0 else "far"].append({"i": i, "j": j, "pos": list(ctr), "m": Mesh(a, ctr, fields.get(mat, "nutc"))}); q = tri.setdefault(mat, [0, 0, 0, 0]); q[lod] += len(a[5]) // 3; q[2 + lod] += len(a[0])
        for m, q in tri.items(): print("  tiles %-10s near %6d tris %6d verts   far %6d tris %6d verts" % (m, q[0], q[2], q[1], q[3]))
        return o

def contours(S, level=0., min_len=60.):
    """iso lines of an N x N grid as closed / open polylines in world x, z, high side on the right hand"""
    A = S - level; b = A > 0; n = S.shape[0]; ed = {}
    J, I = np.where((b[:-1, :-1] != b[:-1, 1:]) | (b[:-1, :-1] != b[1:, :-1]) | (b[:-1, :-1] != b[1:, 1:]))
    def cr(j, i, h):      # crossing on the horizontal (h) or vertical edge starting at vertex j, i
        a, c = A[j, i], (A[j, i + 1] if h else A[j + 1, i]); t = a / (a - c); return (i + t, j) if h else (i, j + t)
    nxt = {}; pos = {}
    for j, i in zip(J.tolist(), I.tolist()):
        q = (b[j, i], b[j, i + 1], b[j + 1, i + 1], b[j + 1, i]); E = [(j, i, 1), (j, i + 1, 0), (j + 1, i, 1), (j, i, 0)]; ent = []; ext = []
        for k in range(4):
            u, v = q[k], q[(k + 1) % 4]
            if u != v: (ext if u else ent).append(E[k])
        for x, y in zip(ent, ext): nxt[x] = y
    seen = set(); out = []; starts = [k for k in nxt if k not in set(nxt.values())] + list(nxt)
    for k in starts:
        if k in seen: continue
        l = [k]; seen.add(k); c = nxt.get(k)
        while c is not None and c not in seen: l.append(c); seen.add(c); c = nxt.get(c)
        closed = c == k; p = np.array([cr(*q[:2], q[2]) for q in l]) * CELL + ORG
        if closed: p = np.vstack([p, p[:1]])
        if len(p) > 3 and np.linalg.norm(np.diff(p, axis=0), axis=1).sum() > min_len: out.append((p, closed))
    return out

def stamp_roads(R, rad=22):
    """R = Net.samples(). distance to centre line, index of the closest sample, blended road-plane height"""
    D = np.full(N * N, 1e9); K = np.full(N * N, np.iinfo(np.int64).max); W = np.zeros(N * N); WY = np.zeros(N * N); x, y, z, tx, tz, sl, bk = R[:, :7].T; M = len(R)
    ci = np.round((x - ORG) / CELL).astype(int); cj = np.round((z - ORG) / CELL).astype(int); ids = np.arange(M)
    for dj in range(-rad, rad + 1):
        for di in range(-rad, rad + 1):
            if di * di + dj * dj > rad * rad: continue
            i = ci + di; j = cj + dj; k = (i >= 0) & (j >= 0) & (i < N) & (j < N); c = (j * N + i)[k]; dx = (ORG + i * CELL - x)[k]; dz = (ORG + j * CELL - z)[k]; al = dx * tx[k] + dz * tz[k]; la = -dx * tz[k] + dz * tx[k]
            d2 = la * la + np.maximum(np.abs(al) - 1., 0) ** 2; w = (d2 + .3) ** -4.; np.add.at(W, c, w); np.add.at(WY, c, w * (y[k] + sl[k] * al - bk[k] * la)); np.minimum.at(K, c, (np.sqrt(d2) * 4096).astype(np.int64) * M + ids[k])
    ok = W > 0; ix = np.zeros(N * N, int); ix[ok] = K[ok] % M; D[ok] = (K[ok] // M) / 4096.; Y = np.zeros(N * N); Y[ok] = WY[ok] / W[ok]
    # far distances on a coarse grid
    n = N // 4; g = ORG + np.arange(n) * CELL * 4; X, Z = np.meshgrid(g, g); q = R[::4]; o = np.empty(n * n, np.float32); xx = X.ravel().astype(np.float32); zz = Z.ravel().astype(np.float32); qx = q[:, 0].astype(np.float32); qz = q[:, 2].astype(np.float32)
    for a in range(0, n * n, 8192): o[a:a + 8192] = np.sqrt(((xx[a:a + 8192, None] - qx) ** 2 + (zz[a:a + 8192, None] - qz) ** 2).min(1))
    X, Z = grid_xz(); far = samp(o.reshape(n, n), X.ravel(), Z.ravel()); D = np.where(ok & (D < 55), D, np.maximum(far, 55.)); return D.reshape(N, N).astype(np.float32), ix.reshape(N, N), Y.reshape(N, N)

def minf(A, r):
    o = A.copy()
    for d in range(1, r + 1):
        for ax in (0, 1): pass
    for ax in (0, 1):
        b = o.copy()
        for d in range(1, r + 1):
            s = [slice(None)] * 2; t = [slice(None)] * 2; s[ax] = slice(d, None); t[ax] = slice(None, -d); s = tuple(s); t = tuple(t); b[t] = np.minimum(b[t], o[s]); b[s] = np.minimum(b[s], o[t])
        o = b
    return o

def march(H, x, y, z, L, dist=900., soft=.012, step=4.):
    """sun visibility of points against the height field, 0..1"""
    h = np.hypot(L[0], L[2]); hx, hz, tan = L[0] / h, L[2] / h, L[1] / h; v = np.ones(np.shape(x), np.float32); k = step; top = H.max()
    while k < dist and k * tan < top - np.min(y):
        i = np.clip(np.round((x + hx * k - ORG) / CELL).astype(np.int32), 0, N - 1); j = np.clip(np.round((z + hz * k - ORG) / CELL).astype(np.int32), 0, N - 1)
        v = np.minimum(v, np.clip(.5 - (H[j, i] - y - k * tan) / (k * soft * 2 + 1.2), 0, 1)); k = k * 1.02 + 1.6
    return v
def shadow_grid(H, L, soft=.012, dist=1100.):
    """the same for every grid vertex, by shifting the grid"""
    h = np.hypot(L[0], L[2]); hx, hz, tan = L[0] / h, L[2] / h, L[1] / h; lit = np.ones((N, N), np.float32); k = 1.5; H = H.astype(np.float32); rng = H.max() - H.min()
    while k * CELL < dist and k * CELL * tan < rng:
        sx = int(round(hx * k)); sz = int(round(hz * k)); d = np.hypot(sx, sz) * CELL; src = H[max(0, sz):N + min(0, sz), max(0, sx):N + min(0, sx)]; dst = (slice(max(0, -sz), N - max(0, sz)), slice(max(0, -sx), N - max(0, sx)))
        lit[dst] = np.minimum(lit[dst], np.clip(.5 - ((src - H[dst]) - d * tan) / (d * soft * 2 + 1.2), 0, 1)); k = k * 1.012 + .5
    return blur2(lit, .7)
