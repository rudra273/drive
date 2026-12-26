"""Shared helpers for the open-world generators: PNG, noise, mesh builder, raw pack. numpy only."""
import numpy as np, zlib, struct, os, json
HERE = os.path.dirname(os.path.abspath(__file__))
RAW = os.path.join(HERE, "raw")
WORLDS = os.path.dirname(HERE)
SIZE = 3072.0; N = 1024; CELL = 3.0; ORG = -1536.0      # height grid: vertex i sits at ORG + CELL * i

def write_png(path, a):
    a = np.asarray(a)
    if a.dtype != np.uint8:
        a = (np.clip(a, 0, 1) * 255 + .5).astype(np.uint8)
    if a.ndim == 2: a = a[..., None]
    h, w, c = a.shape
    ct = {1: 0, 2: 4, 3: 2, 4: 6}[c]
    raw = np.zeros((h, w * c + 1), np.uint8); raw[:, 0] = 1
    f = a.reshape(h, -1).astype(np.int16); d = f.copy(); d[:, c:] -= f[:, :-c]
    raw[:, 1:] = (d & 255).astype(np.uint8)
    def ch(t, b): return struct.pack(">I", len(b)) + t + b + struct.pack(">I", zlib.crc32(t + b))
    open(path, "wb").write(b"\x89PNG\r\n\x1a\n" + ch(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, ct, 0, 0, 0))
        + ch(b"IDAT", zlib.compress(raw.tobytes(), 6)) + ch(b"IEND", b""))

def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)

def gauss_closed(a, sigma_samples):
    """Periodic gaussian filter along axis 0."""
    n = a.shape[0]; f = np.fft.rfftfreq(n)
    g = np.exp(-2 * (np.pi * f * sigma_samples) ** 2)
    A = np.fft.rfft(a, axis=0)
    return np.fft.irfft(A * (g if a.ndim == 1 else g[:, None]), n, axis=0)

def blur2(a, s):
    """Gaussian blur of a 2D (or HxWxC) array, edge clamped."""
    r = max(1, int(s * 3)); k = np.exp(-.5 * (np.arange(-r, r + 1) / s) ** 2); k /= k.sum()
    pad = [(r, r), (0, 0)] + [(0, 0)] * (a.ndim - 2)
    b = np.pad(a, pad, mode="edge"); o = np.zeros_like(a, dtype=np.float32)
    for i, w in enumerate(k): o += w * b[i:i + a.shape[0]]
    pad = [(0, 0), (r, r)] + [(0, 0)] * (a.ndim - 2)
    b = np.pad(o, pad, mode="edge"); o2 = np.zeros_like(o)
    for i, w in enumerate(k): o2 += w * b[:, i:i + a.shape[1]]
    return o2

_perm = np.random.RandomState(7).permutation(4096)
def _h(ix, iz, seed):
    return _perm[(_perm[(ix + seed * 131) & 4095] + iz) & 4095]
def noise(x, z, seed=0):
    """2D gradient noise, about -1..1."""
    x = np.asarray(x, np.float64); z = np.asarray(z, np.float64)
    ix = np.floor(x).astype(np.int64); iz = np.floor(z).astype(np.int64)
    fx = x - ix; fz = z - iz
    u = fx ** 3 * (fx * (fx * 6 - 15) + 10); v = fz ** 3 * (fz * (fz * 6 - 15) + 10)
    def g(i, j):
        a = _h(ix + i, iz + j, seed) * (2 * np.pi / 4096)
        return np.cos(a) * (fx - i) + np.sin(a) * (fz - j)
    return ((g(0, 0) * (1 - u) + g(1, 0) * u) * (1 - v) + (g(0, 1) * (1 - u) + g(1, 1) * u) * v) * 1.5
def fbm(x, z, octs=5, seed=0, gain=.5, lac=2.03):
    s = 0; a = 1; t = 0
    for o in range(octs):
        s = s + a * noise(x, z, seed + o * 17); t += a; a *= gain; x = x * lac + 13.7; z = z * lac - 7.3
    return s / t
def ridged(x, z, octs=5, seed=0, gain=.5, lac=2.07):
    s = 0; a = 1; t = 0; w = 1
    for o in range(octs):
        n = (1 - np.abs(noise(x, z, seed + o * 19))) ** 2 * w
        s = s + a * n; t += a; a *= gain; w = np.clip(n * 1.6, 0, 1); x = x * lac + 5.1; z = z * lac + 9.2
    return s / t

def grid_xz(n=N):
    c = ORG + np.arange(n) * (CELL * N / n); return np.meshgrid(c.astype(np.float32), c.astype(np.float32))   # X[iz,ix], Z[iz,ix]
def samp(A, x, z):
    """bilinear sample of an N x N vertex grid at world x, z"""
    c = SIZE / A.shape[0]
    fx = np.clip((np.asarray(x, float) - ORG) / c, 0, A.shape[1] - 1.001); fz = np.clip((np.asarray(z, float) - ORG) / c, 0, A.shape[0] - 1.001)
    i = fx.astype(int); j = fz.astype(int); u = fx - i; v = fz - j
    if A.ndim == 3: u = u[..., None]; v = v[..., None]
    return (A[j, i] * (1 - u) + A[j, i + 1] * u) * (1 - v) + (A[j + 1, i] * (1 - u) + A[j + 1, i + 1] * u) * v
def polyline_dist(x, z, pts, closed=False):
    """distance from grid points to a polyline, and distance along it at the closest point"""
    p = np.asarray(pts, float); d = np.full(np.shape(x), 1e9, np.float32); s = np.zeros(np.shape(x), np.float32); acc = 0.
    for i in range(len(p) - (0 if closed else 1)):
        a = p[i]; e = p[(i + 1) % len(p)] - a; l = np.hypot(*e)
        if l < 1e-6: continue
        t = np.clip(((x - a[0]) * e[0] + (z - a[1]) * e[1]) / (l * l), 0, 1); q = np.hypot(x - a[0] - t * e[0], z - a[1] - t * e[1])
        k = q < d; d = np.where(k, q, d); s = np.where(k, acc + t * l, s); acc += l
    return d, s
def poly_sdf(x, z, pts):
    """signed distance to a closed polygon, + inside"""
    p = np.asarray(pts, float); d, _ = polyline_dist(x, z, p, True); ins = np.zeros(np.shape(x), bool)
    for i in range(len(p)):
        a, b = p[i], p[(i + 1) % len(p)]
        if a[1] == b[1]: continue
        ins ^= ((a[1] <= z) != (b[1] <= z)) & (x < a[0] + (z - a[1]) * (b[0] - a[0]) / (b[1] - a[1]))
    return np.where(ins, d, -d)
def spline(pts, step=2.0, smooth=0.0):
    """centripetal Catmull-Rom through pts, resampled to about `step` m, optional gaussian smoothing (m), ends fixed"""
    p = np.asarray(pts, float)
    if len(p) == 2: q = p[0] + (p[1] - p[0]) * np.linspace(0, 1, 200)[:, None]
    else:
        p = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]]); o = []
        for i in range(1, len(p) - 2):
            a, b, c, d = p[i - 1:i + 3]; t0 = 0.; t1 = t0 + np.linalg.norm(b - a) ** .5; t2 = t1 + np.linalg.norm(c - b) ** .5; t3 = t2 + np.linalg.norm(d - c) ** .5
            t = np.linspace(t1, t2, max(8, int(np.linalg.norm(c - b))), endpoint=False)[:, None]
            A1 = (t1 - t) / (t1 - t0) * a + (t - t0) / (t1 - t0) * b; A2 = (t2 - t) / (t2 - t1) * b + (t - t1) / (t2 - t1) * c; A3 = (t3 - t) / (t3 - t2) * c + (t - t2) / (t3 - t2) * d
            B1 = (t2 - t) / (t2 - t0) * A1 + (t - t0) / (t2 - t0) * A2; B2 = (t3 - t) / (t3 - t1) * A2 + (t - t1) / (t3 - t1) * A3
            o.append((t2 - t) / (t2 - t1) * B1 + (t - t1) / (t2 - t1) * B2)
        q = np.vstack(o + [p[-2:-1]])
    q = resample(q, step)
    if smooth > 0 and len(q) > 4: q = resample(smooth_open(q, smooth / step), step)
    return q
def resample(q, step, n=None):
    s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))]; n = n or max(3, int(round(s[-1] / step)) + 1)
    t = np.linspace(0, s[-1], n); return np.stack([np.interp(t, s, q[:, k]) for k in range(q.shape[1])], -1)
def smooth_open(a, sig):
    """gaussian smoothing of an open sequence, end points and end tangents kept (point reflection)"""
    r = max(1, min(int(sig * 3), len(a) - 1)); k = np.exp(-.5 * (np.arange(-r, r + 1) / sig) ** 2); k /= k.sum(); f = a.reshape(len(a), -1)
    b = np.vstack([2 * f[0] - f[r:0:-1], f, 2 * f[-1] - f[-2:-r - 2:-1]]); o = np.stack([np.convolve(b[:, c], k, "valid") for c in range(f.shape[1])], -1)
    return o.reshape(a.shape)

LINK_IN = 5.0      # half width of the exit tunnel inside, as in worlds/link_tunnel.gd
def link_path(p, d, L=870., R=600., S0=30., C=60., M=530.):
    """centre line of the exit tunnel in the map, 1 m steps. Same numbers as in worlds/link_tunnel.gd (tests/open_world_test.gd compares them)"""
    s = np.arange(0., L) + .5; k = np.interp(s, [0, S0, S0 + C, M - C, M + C, 2 * M - S0 - C, 2 * M - S0], [0, 0, 1 / R, 1 / R, -1 / R, -1 / R, 0]); a = np.arctan2(d[0], -d[1]) + np.cumsum(k) - k / 2; q = np.stack([np.sin(a), -np.cos(a)], -1); return np.vstack([[p], np.asarray(p) + np.cumsum(q, 0)])

class MB:
    """mesh builder: positions, normals, uv, uv2, colour, indices. Godot winding (clockwise seen from the front)."""
    def __init__(s): s.v = []; s.n = []; s.uv = []; s.uv2 = []; s.c = []; s.i = []; s.k = 0
    def add(s, v, n, uv, i, c=(1, 1, 1, 1), uv2=(0, 0)):
        v = np.asarray(v, np.float32).reshape(-1, 3); m = len(v); f = lambda q, w: np.broadcast_to(np.asarray(q, np.float32), (m, w))
        s.v.append(v); s.n.append(f(n, 3)); s.uv.append(f(uv, 2)); s.c.append(f(c, 4)); s.uv2.append(f(uv2, 2)); s.i.append(np.asarray(i, np.int64).reshape(-1) + s.k); s.k += m
    def grid(s, V, NN, UV=(0, 0), C=(1, 1, 1, 1), UV2=(0, 0), flip=False):
        """V[rows, cols, 3]; front face up when rows go forward and columns go left to right"""
        r, c = V.shape[:2]; I = np.arange(r * c).reshape(r, c); a = I[:-1, :-1]; b = I[1:, :-1]; d = I[1:, 1:]; e = I[:-1, 1:]
        t = np.stack([a, b, d, a, d, e], -1) if not flip else np.stack([a, d, b, a, e, d], -1)
        f = lambda q, w: np.broadcast_to(np.asarray(q, np.float32), (r, c, w)).reshape(-1, w)
        s.add(V.reshape(-1, 3), f(NN, 3), f(UV, 2), t, f(C, 4), f(UV2, 2))
    def quad(s, a, b, c, d, uv=((0, 0),) * 4, col=(1, 1, 1, 1), uv2=(0, 0)):
        """a,b,c,d clockwise seen from the front"""
        a, b, c, d = [np.asarray(q, float) for q in (a, b, c, d)]; n = np.cross(d - a, b - a); l = np.linalg.norm(n)
        s.add([a, b, c, d], n / l if l > 0 else n, uv, [0, 1, 2, 0, 2, 3], col, uv2)
    def box(s, o, ax, ay, az, col=(1, 1, 1, 1), uvs=None, bottom=False, uvc=(0, 0), uv2=(0, 0)):
        """box centred at o with half vectors ax, ay, az. uvs = metres to uv scale, or one uv point uvc"""
        o, ax, ay, az = [np.asarray(q, float) for q in (o, ax, ay, az)]
        F = [(ax, ay, az), (-ax, ay, -az), (az, ay, -ax), (-az, ay, ax), (ay, -az, ax)] + ([(-ay, az, ax)] if bottom else [])
        for n, u, r in F:
            if np.dot(np.cross(u, r), n) < 0: r = -r
            c = o + n; p = [c - r - u, c - r + u, c + r + u, c + r - u]
            if np.dot(np.cross(p[3] - p[0], p[1] - p[0]), n) < 0: p = p[::-1]
            if uvs: L = lambda q: 2 * np.linalg.norm(q) * uvs; w, h = L(r), L(u); t = ((0, h), (0, 0), (w, 0), (w, h))
            else: t = (uvc,) * 4
            s.quad(*p, t, col, uv2)
    def tube(s, pts, rad, sides=6, col=(1, 1, 1, 1), uvc=(0, 0), uv2=(0, 0)):
        pts = np.asarray(pts, float); rad = np.broadcast_to(rad, len(pts)); R = []; Nn = []
        for k in range(len(pts)):
            t = pts[min(k + 1, len(pts) - 1)] - pts[max(k - 1, 0)]; t /= np.linalg.norm(t)
            r = np.array([1., 0, 0]) if abs(t[0]) < .8 else np.array([0, 0, 1.]); u = np.cross(t, r); u /= np.linalg.norm(u); w = np.cross(t, u)
            a = np.linspace(0, 2 * np.pi, sides + 1); q = np.cos(a)[:, None] * u + np.sin(a)[:, None] * w; R.append(pts[k] + rad[k] * q); Nn.append(q)
        R = np.array(R); Nn = np.array(Nn); a, b, d = R[0, 0], R[1, 0], R[1, 1]
        s.grid(R, Nn, uvc, col, uv2, flip=np.dot(np.cross(d - a, b - a), Nn[0, 0] + Nn[0, 1]) < 0)
    def out(s):
        if not s.k: return None
        return [np.concatenate(q) for q in (s.v, s.n, s.uv, s.uv2, s.c, s.i)]
def grid_normals(V, flip=False):
    """smooth normals of a rows x cols surface, same facing as MB.grid"""
    du = np.gradient(V, axis=0); dv = np.gradient(V, axis=1); n = np.cross(dv, du); n /= np.maximum(np.linalg.norm(n, axis=-1), 1e-9)[..., None]; return -n if flip else n

class Pack:
    """nested dict / list with numpy arrays and meshes -> <name>.bin + .json, read back by bake.gd"""
    def __init__(s, name): s.name = name; s.f = open(os.path.join(RAW, name + ".bin"), "wb")
    def arr(s, a, kind):
        t = {"v3": np.float32, "v2": np.float32, "col": np.float32, "f": np.float32, "i": np.int32, "b": np.uint8, "u16": np.uint16}[kind]
        b = np.ascontiguousarray(a, t).tobytes(); o = s.f.tell(); s.f.write(b); s.f.write(b"\0" * (-len(b) % 4)); return {"__a": [o, len(b), kind]}
    def enc(s, q):
        if isinstance(q, Mesh):
            a = q.a; k = q.fields; e = {"v": s.arr(a[0], "v3"), "i": s.arr(a[5], "i")}
            if "n" in k: e["n"] = s.arr(a[1], "v3")
            if "u" in k: e["uv"] = s.arr(a[2], "v2")
            if "t" in k: e["uv2"] = s.arr(a[3], "v2")
            if "c" in k: e["c"] = s.arr(a[4], "col")
            return {"__m": e, "z": q.compress}
        if isinstance(q, dict): return {str(k): s.enc(v) for k, v in q.items()}
        if isinstance(q, (list, tuple)): return [s.enc(v) for v in q]
        if isinstance(q, np.ndarray):
            if q.dtype == np.uint8: return s.arr(q, "b")
            if q.dtype == np.uint16: return s.arr(q, "u16")
            if q.dtype.kind in "iu": return s.arr(q, "i")
            return s.arr(q, "v3" if q.ndim == 2 and q.shape[1] == 3 else "v2" if q.ndim == 2 and q.shape[1] == 2 else "f")
        if isinstance(q, np.generic): return q.item()
        return q
    def write(s, d): j = s.enc(d); s.f.close(); json.dump(j, open(os.path.join(RAW, s.name + ".json"), "w"))
class Mesh:
    """MB (or its arrays) ready for the pack. centre is subtracted from the positions. fields: n normal, u uv, t uv2, c colour"""
    def __init__(s, mb, center=(0, 0, 0), fields="nutc", compress=True):
        a = mb.out() if isinstance(mb, MB) else list(mb); a[0] = a[0] - np.asarray(center, np.float32); s.a = a; s.fields = fields; s.compress = compress
