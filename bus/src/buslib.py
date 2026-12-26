"""Small mesh kit for make_bus.py: triangle soups, crease normals, constrained triangulation, occlusion, GLB and PNG writers.
Working frame: +Y = bus front, +X = bus right, Z up, metres. The GLBs are written Y up, front -Z."""
import bpy, bmesh, json, math, os, struct, time
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.geometry import delaunay_2d_cdt

T0 = time.time()
def log(*a): print("[bus %.1fs]" % (time.time() - T0), *a, flush=True)
A = lambda *v: np.array(v, float)

# ---------------------------------------------------------------- soups
def face_n(V):
    n = np.cross(V[:, 1] - V[:, 0], V[:, 2] - V[:, 0]); return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)

def smooth(V, angle=38.):
    """area weighted normals, creased where faces meet at more than `angle`"""
    fn = np.cross(V[:, 1] - V[:, 0], V[:, 2] - V[:, 0]); ln = np.linalg.norm(fn, axis=1); ok = ln > 1e-11; V, fn, ln = V[ok], fn[ok], ln[ok]
    un = fn / ln[:, None]; key = np.round(V.reshape(-1, 3) * 1e5).astype(np.int64); _, inv = np.unique(key, axis=0, return_inverse=True); inv = inv.reshape(-1)
    order = np.argsort(inv, kind="stable"); cuts = np.flatnonzero(np.diff(inv[order])) + 1; N = np.repeat(un, 3, 0); c = math.cos(math.radians(angle)); fi = np.arange(len(V) * 3) // 3
    for g in np.split(order, cuts):
        if len(g) < 2: continue
        f = fi[g]; m = ((un[f] @ un[f].T) > c) @ fn[f]; l = np.linalg.norm(m, axis=1); q = l > 1e-12; N[g[q]] = m[q] / l[q][:, None]
    return V, N.reshape(-1, 3, 3)

def outward(V):
    """turns a closed soup inside out if its signed volume is negative"""
    c = V.reshape(-1, 3).mean(0); vol = ((V[:, 0] - c) * np.cross(V[:, 1] - c, V[:, 2] - c)).sum()
    return V if vol >= 0 else V[:, ::-1]

def hull(pts):
    bm = bmesh.new()
    for p in pts: bm.verts.new(p)
    bmesh.ops.convex_hull(bm, input=bm.verts); bmesh.ops.triangulate(bm, faces=bm.faces)
    V = np.array([[v.co[:] for v in f.verts] for f in bm.faces]); bm.free(); return outward(V)

def box(c, h, bevel=0., rot=None):
    """box with chamfered edges; c centre, h half sizes, rot 3x3 (columns = local axes)"""
    c, h = np.array(c, float), np.array(h, float); P = []
    for s in np.ndindex(2, 2, 2):
        s = np.array(s) * 2 - 1
        if bevel <= 0: P.append(s * h)
        else:
            for k in range(3): q = s * (h - bevel); q[k] = s[k] * h[k]; P.append(q)
    P = np.array(P)
    if rot is not None: P = P @ np.array(rot).T
    if bevel <= 0:
        f = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]; return outward(np.array([[P[a], P[b], P[d]] for q in f for a, b, d in ((q[0], q[1], q[2]), (q[0], q[2], q[3]))]) + c)
    return hull(P + c)

def rx(a): c, s = math.cos(a), math.sin(a); return A([1, 0, 0], [0, c, -s], [0, s, c])
def rz(a): c, s = math.cos(a), math.sin(a); return A([c, -s, 0], [s, c, 0], [0, 0, 1])

def inset(p, d):
    """moves a closed CCW polygon inwards by d"""
    a, b = np.roll(p, 1, 0), np.roll(p, -1, 0); e0 = p - a; e1 = b - p; e0 /= np.maximum(np.linalg.norm(e0, axis=1, keepdims=True), 1e-9); e1 /= np.maximum(np.linalg.norm(e1, axis=1, keepdims=True), 1e-9)
    n0, n1 = np.stack([-e0[:, 1], e0[:, 0]], 1), np.stack([-e1[:, 1], e1[:, 0]], 1); m = n0 + n1; k = np.maximum((m * n0).sum(1), .35); return p + m / k[:, None] * d

def prism(p, x0, x1, bevel=0., caps=True):
    """closed polygon p (y, z) extruded along X"""
    p = np.array(p, float); ar = (p[:, 0] * np.roll(p[:, 1], -1) - np.roll(p[:, 0], -1) * p[:, 1]).sum()
    if ar < 0: p = p[::-1]
    R = [(x0, p), (x1, p)] if bevel <= 0 else [(x0, inset(p, bevel)), (x0 + bevel, p), (x1 - bevel, p), (x1, inset(p, bevel))]; T = []; n = len(p); P3 = [np.c_[np.full(n, x), q] for x, q in R]
    for a, b in zip(P3[:-1], P3[1:]):
        for i in range(n): j = (i + 1) % n; T += [(a[i], b[i], b[j]), (a[i], b[j], a[j])]
    if caps:
        v, f = cdt([R[0][1]], []); f = [t for t in f if inside(v[list(t)].mean(0)[None], R[0][1])[0]]
        for x, q in (R[0], R[-1]): T += [[(x, *q[k]) for k in (t if x == x0 else t[::-1])] for t in f if max(t) < n]
    return outward(np.array(T))

def tube(path, r, seg=8, caps=True, closed=False):
    P = np.array(path, float); n = len(P); r = np.broadcast_to(r, (n,)); t = np.gradient(P, axis=0) if not closed else np.roll(P, -1, 0) - np.roll(P, 1, 0); t /= np.linalg.norm(t, axis=1, keepdims=True)
    u = np.cross(t[0], A(0, 0, 1) if abs(t[0, 2]) < .9 else A(1, 0, 0)); R = []; a = np.linspace(0, 2 * math.pi, seg + 1)[:-1]
    for i in range(n): u = u - t[i] * (u @ t[i]); u /= np.linalg.norm(u); w = np.cross(t[i], u); R.append(P[i] + r[i] * (np.cos(a)[:, None] * u + np.sin(a)[:, None] * w))
    T = []
    for i in range(n if closed else n - 1):
        q, s = R[i], R[(i + 1) % n]
        for k in range(seg): j = (k + 1) % seg; T += [(q[k], q[j], s[j]), (q[k], s[j], s[k])]
    if caps and not closed:
        for k in range(1, seg - 1): T += [(R[0][0], R[0][k + 1], R[0][k]), (R[-1][0], R[-1][k], R[-1][k + 1])]
    return np.array(T)

def lathe(prof, seg, a0=0., a1=2 * math.pi):
    """prof: (x, r) list, axis X; outward = left of travel. Returns V and per corner (angle 0..1, profile index)"""
    pr = np.array(prof, float); a = np.linspace(a0, a1, seg + 1); P = np.stack([np.broadcast_to(pr[:, 0, None], (len(pr), seg + 1)), pr[:, 1, None] * np.cos(a), pr[:, 1, None] * np.sin(a)], -1); T, U = [], []
    for i in range(len(pr) - 1):
        for k in range(seg):
            for tri in (((i, k), (i + 1, k), (i + 1, k + 1)), ((i, k), (i + 1, k + 1), (i, k + 1))): T.append([P[q] for q in tri]); U.append([(q[1] / seg, q[0]) for q in tri])
    return np.array(T), np.array(U, float)

def strip(pts, nrm, half, depth, lift=0.):
    """bar lying on a surface: along pts, `half` wide across, standing `depth` proud along nrm"""
    P, M = np.array(pts, float), np.array(nrm, float); t = np.gradient(P, axis=0); t /= np.linalg.norm(t, axis=1, keepdims=True); s = np.cross(t, M); s /= np.linalg.norm(s, axis=1, keepdims=True); P = P + M * lift
    R = [P - s * half, P - s * half * .85 + M * depth, P + s * half * .85 + M * depth, P + s * half]; T = []
    for i in range(len(P) - 1):
        for k in range(3): T += [(R[k][i], R[k][i + 1], R[k + 1][i + 1]), (R[k][i], R[k + 1][i + 1], R[k + 1][i])]
    for i in (0, -1): T += [(R[0][i], R[1][i], R[2][i]), (R[0][i], R[2][i], R[3][i])]
    V = np.array(T); mid = P.mean(0); f = face_n(V); c = V.mean(1); j = np.linalg.norm(c[:, None] - P[None], axis=2).argmin(1); core = P[j] + M[j] * depth * .4
    bad = (f * (c - core)).sum(1) < 0; V[bad] = V[bad][:, ::-1]; return V

def quads(rows):
    """grid of points [m][n][3] -> triangles"""
    P = np.array(rows, float); a, b, c, d = P[:-1, :-1], P[1:, :-1], P[1:, 1:], P[:-1, 1:]; return np.concatenate([np.stack([a, b, c], 2).reshape(-1, 3, 3), np.stack([a, c, d], 2).reshape(-1, 3, 3)])

# ---------------------------------------------------------------- 2D
def inside(p, poly):
    p, q = np.asarray(p, float), np.asarray(poly, float); x, y = p[:, 0], p[:, 1]; r = np.zeros(len(p), bool); j = len(q) - 1
    for i in range(len(q)):
        a, b = q[i], q[j]; j = i
        if a[1] == b[1]: continue
        k = (a[1] > y) != (b[1] > y); r ^= k & (x < (b[0] - a[0]) * (y - a[1]) / (b[1] - a[1]) + a[0])
    return r

def cdt(loops, lines, pts=()):
    v, e = [], []
    for l in loops: n = len(v); v += [tuple(q) for q in l]; e += [(n + i, n + (i + 1) % len(l)) for i in range(len(l))]
    for l in lines: n = len(v); v += [tuple(q) for q in l]; e += [(n + i, n + i + 1) for i in range(len(l) - 1)]
    v += [tuple(q) for q in pts]; r = delaunay_2d_cdt([Vector(q) for q in v], e, [], 0, 1e-5, False); return np.array([q[:] for q in r[0]]), [tuple(f) for f in r[2]]

def rrect(x0, y0, x1, y1, r, k=4):
    r = min(r, (x1 - x0) / 2, (y1 - y0) / 2); o = []
    if k == 0 or r <= 0: return A([x0, y0], [x1, y0], [x1, y1], [x0, y1])
    for cx, cy, a in ((x1 - r, y0 + r, -90), (x1 - r, y1 - r, 0), (x0 + r, y1 - r, 90), (x0 + r, y0 + r, 180)):
        for q in np.radians(np.linspace(a, a + 90, k + 1)): o.append((cx + r * math.cos(q), cy + r * math.sin(q)))
    return np.array(o)

def round_poly(p, r, k=4):
    """rounds the corners of a polygon"""
    p = np.array(p, float); o = []; n = len(p); r = np.broadcast_to(r, (n,))
    for i in range(n):
        a, b, c = p[i - 1], p[i], p[(i + 1) % n]; u, v = a - b, c - b; lu, lv = np.linalg.norm(u), np.linalg.norm(v); d = min(r[i], lu * .45, lv * .45)
        if k == 0 or d <= 1e-6: o.append(b); continue
        s, e = b + u / lu * d, b + v / lv * d
        for t in np.linspace(0, 1, k + 1): o.append((1 - t) ** 2 * s + 2 * t * (1 - t) * b + t * t * e)
    return np.array(o)

def dense(p, step, closed=True):
    p = np.array(p, float); o = []; n = len(p)
    for i in range(n if closed else n - 1):
        a, b = p[i], p[(i + 1) % n]; m = max(1, int(math.ceil(abs(b[0] - a[0]) / step))); o += [a + (b - a) * k / m for k in range(m)]
    if not closed: o.append(p[-1])
    return np.array(o)

# ---------------------------------------------------------------- text
def text(s, size, space=1.05, res=2, offset=0.):
    """triangles [t,3,2], centred"""
    cu = bpy.data.curves.new("t", "FONT"); cu.body = s; cu.size = size; cu.align_x = "CENTER"; cu.align_y = "CENTER"; cu.space_character = space; cu.resolution_u = res; cu.offset = offset
    ob = bpy.data.objects.new("t", cu); bpy.context.scene.collection.objects.link(ob); bpy.context.view_layer.update(); me = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh(); me.calc_loop_triangles()
    co = np.array([v.co[:2] for v in me.vertices]); t = np.array([q.vertices[:] for q in me.loop_triangles]); bpy.data.objects.remove(ob); return co[t]

def raster(tris, X, Y):
    m = np.zeros(X.shape, bool)
    for a, b, c in tris:
        lo, hi = np.minimum(np.minimum(a, b), c), np.maximum(np.maximum(a, b), c); k = (X >= lo[0]) & (X <= hi[0]) & (Y >= lo[1]) & (Y <= hi[1])
        if not k.any(): continue
        x, y = X[k], Y[k]; e = lambda p, q: (q[0] - p[0]) * (y - p[1]) - (q[1] - p[1]) * (x - p[0]); s1, s2, s3 = e(a, b), e(b, c), e(c, a); m[k] |= ((s1 >= 0) & (s2 >= 0) & (s3 >= 0)) | ((s1 <= 0) & (s2 <= 0) & (s3 <= 0))
    return m

# ---------------------------------------------------------------- occlusion
def bvh_of(vs):
    v = np.concatenate(vs).reshape(-1, 3); return BVHTree.FromPolygons(v.tolist(), np.arange(len(v)).reshape(-1, 3).tolist(), all_triangles=True)
def hemi(n): i = np.arange(n) + .5; r = np.sqrt(i / n); a = i * math.pi * (3 - math.sqrt(5)); return np.stack([r * np.cos(a), r * np.sin(a), np.sqrt(1 - r * r)], 1)
def frame(n): a = A(0, 0, 1) if abs(n[2]) < .9 else A(1, 0, 0); t = np.cross(a, n); t /= np.linalg.norm(t); return np.stack([t, np.cross(n, t), n])
def ao(V, N, bv, dist, rays=24):
    key = np.round(np.concatenate([V.reshape(-1, 3) * 1000, N.reshape(-1, 3) * 6], 1)).astype(np.int64); u, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    vv, nn, cen = V.reshape(-1, 3), N.reshape(-1, 3), np.repeat(V.mean(1), 3, 0); H = hemi(rays); res = np.ones(len(u))
    for j, i in enumerate(first):
        n = nn[i]; d0 = cen[i] - vv[i]; l = np.linalg.norm(d0); o = (vv[i] + d0 * min(.06, .02 / max(l, 1e-6)) + n * .004).tolist(); s = 0.
        for d in H @ frame(n):
            h = bv.ray_cast(o, d.tolist(), dist)
            if h[0] is not None: s += 1 - (h[3] / dist) ** 1.5
        res[j] = 1 - s / rays
    return res[inv.reshape(-1)].reshape(-1, 3)

# ---------------------------------------------------------------- writers
def const(V, *c): return np.broadcast_to(np.array(c, float), V.shape[:2] + (len(c),)).copy()

def write_glb(path, nodes):
    """nodes: [(name, translation, [(material, V, N, UV, C)])]"""
    buf = bytearray(); js = dict(asset=dict(version="2.0", generator="make_bus.py"), scene=0, scenes=[dict(nodes=[])], nodes=[], meshes=[], materials=[], accessors=[], bufferViews=[], buffers=[]); mats = {}; total = {}
    def acc(a, ct, ty, target, norm=False, mm=False):
        while len(buf) % 4: buf.append(0)
        b = a.tobytes(); js["bufferViews"].append(dict(buffer=0, byteOffset=len(buf), byteLength=len(b), target=target)); buf.extend(b); d = dict(bufferView=len(js["bufferViews"]) - 1, componentType=ct, count=len(a), type=ty)
        if norm: d["normalized"] = True
        if mm: d["min"] = a.min(0).tolist(); d["max"] = a.max(0).tolist()
        js["accessors"].append(d); return len(js["accessors"]) - 1
    for name, tr, prims in nodes:
        pj = []
        for mat, V, N, U, C in prims:
            if not len(V): continue
            g = lambda a: np.stack([a[..., 0], a[..., 2], -a[..., 1]], -1).reshape(-1, 3).astype(np.float32)
            v, n = g(V), g(N); u = U.reshape(-1, 2).astype(np.float32); c = np.clip(np.round(C.reshape(-1, 3) * 255), 0, 255).astype(np.uint8); c = np.concatenate([c, np.full((len(c), 1), 255, np.uint8)], 1)
            key = np.concatenate([np.round(v * 1e4), np.round(n * 100), np.round(u * 4096), c // 2], 1).astype(np.int64); _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True); inv = inv.reshape(-1).astype(np.uint32)
            if mat not in mats: mats[mat] = len(js["materials"]); js["materials"].append(dict(name=mat))
            pj.append(dict(attributes=dict(POSITION=acc(v[first], 5126, "VEC3", 34962, mm=True), NORMAL=acc(n[first], 5126, "VEC3", 34962), TEXCOORD_0=acc(u[first], 5126, "VEC2", 34962), COLOR_0=acc(c[first], 5121, "VEC4", 34962, norm=True)), indices=acc(inv, 5125, "SCALAR", 34963), material=mats[mat])); total[f"{name}/{mat}"] = len(V)
        js["meshes"].append(dict(name=name, primitives=pj)); js["nodes"].append(dict(name=name, mesh=len(js["meshes"]) - 1, translation=[float(tr[0]), float(tr[2]), -float(tr[1])])); js["scenes"][0]["nodes"].append(len(js["nodes"]) - 1)
    while len(buf) % 4: buf.append(0)
    js["buffers"].append(dict(byteLength=len(buf))); j = json.dumps(js).encode(); j += b" " * (-len(j) % 4)
    with open(path, "wb") as f: f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(j) + len(buf)) + struct.pack("<II", len(j), 0x4E4F534A) + j + struct.pack("<II", len(buf), 0x004E4942) + buf)
    log("wrote", os.path.basename(path), len(buf) // 1024, "KB", total); return total

def save_png(path, a):
    """a: [h,w,3] 0..1, row 0 at the image bottom, stored without colour management"""
    h, w, _ = a.shape; im = bpy.data.images.new("x", w, h, alpha=False, float_buffer=False); im.colorspace_settings.name = "Non-Color"
    im.pixels.foreach_set(np.concatenate([np.clip(a, 0, 1), np.ones((h, w, 1))], 2).astype(np.float32).ravel()); im.filepath_raw = path; im.file_format = "PNG"; im.save()
