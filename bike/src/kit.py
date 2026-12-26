"""Small numpy modelling kit for the bike. Everything works on triangle soups in Godot's frame: metres, +X right, +Y up, -Z forward.
A soup is a dict(V [t,3,3], G [t] smooth group, pal, uy [t,3] free value for UV.y, slide 0/1). No downloads, no source meshes."""
import bpy, json, struct, math, time
import numpy as np
from mathutils.bvhtree import BVHTree
from mathutils.geometry import tessellate_polygon
from mathutils import Vector

T0 = time.time()
def log(*a): print("[bike %.1fs]" % (time.time() - T0), *a, flush=True)
_gid = [0]
def gid(): _gid[0] += 1; return _gid[0]
A = lambda x: np.array(x, float)

def nrm(v): return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)
def soup(V, G=None, pal=0, uy=0., slide=0.):
    V = np.asarray(V, float).reshape(-1, 3, 3); G = np.full(len(V), gid()) if G is None else np.asarray(G)
    U = np.full((len(V), 3), float(uy)) if np.isscalar(uy) else np.asarray(uy, float).reshape(-1, 3)
    ok = np.linalg.norm(np.cross(V[:, 1] - V[:, 0], V[:, 2] - V[:, 0]), axis=1) > 1e-10
    return dict(V=V[ok], G=G[ok], uy=U[ok], pal=pal, slide=slide)
def mirror(s, keep_groups=False):
    V = s["V"][:, ::-1] * A([-1, 1, 1]); G = s["G"] if keep_groups else s["G"] + 100000
    return dict(s, V=V.copy(), G=G.copy(), uy=s["uy"][:, ::-1].copy())
def both(s, weld=False): return [s, mirror(s, weld)]
def move(s, M=None, t=(0, 0, 0)):
    V = s["V"] if M is None else s["V"] @ np.asarray(M).T; return dict(s, V=V + A(t))
def rot(axis, ang):
    a = nrm(A(axis)); c, s = math.cos(ang), math.sin(ang); x, y, z = a
    return A([[c + x * x * (1 - c), x * y * (1 - c) - z * s, x * z * (1 - c) + y * s], [y * x * (1 - c) + z * s, c + y * y * (1 - c), y * z * (1 - c) - x * s], [z * x * (1 - c) - y * s, z * y * (1 - c) + x * s, c + z * z * (1 - c)]])

def curve(P, n, at=None):
    """cubic through the points, chord-length parameter, n+1 samples (or at given 0..1 places)"""
    P = A(P); d = np.r_[0, np.cumsum(np.maximum(np.linalg.norm(np.diff(P, axis=0), axis=1), 1e-9))]; d /= d[-1]
    t = np.linspace(0, 1, n + 1) if at is None else np.asarray(at, float)
    if len(P) == 2: return P[0] + (P[1] - P[0]) * t[:, None]
    h = np.diff(d)[:, None]; s = np.diff(P, axis=0) / h; T = np.empty_like(P)
    T[1:-1] = (s[:-1] * h[1:] + s[1:] * h[:-1]) / (h[1:] + h[:-1]); T[0] = 1.5 * s[0] - .5 * T[1]; T[-1] = 1.5 * s[-1] - .5 * T[-2]
    i = np.clip(np.searchsorted(d, t, "right") - 1, 0, len(P) - 2); H = h[i]; u = (t - d[i])[:, None] / H
    return (2 * u ** 3 - 3 * u ** 2 + 1) * P[i] + (u ** 3 - 2 * u ** 2 + u) * H * T[i] + (-2 * u ** 3 + 3 * u ** 2) * P[i + 1] + (u ** 3 - u ** 2) * H * T[i + 1]

def grid(P, out, pal=0, G=None, uy=None, slide=0.):
    """P [a,b,3] -> triangles whose normals mostly look along / away as `out` says: a direction, or a callable centre -> direction"""
    a, b = P.shape[:2]; i, j = np.meshgrid(np.arange(a - 1), np.arange(b - 1), indexing="ij"); i, j = i.ravel(), j.ravel()
    q = [P[i, j], P[i + 1, j], P[i + 1, j + 1], P[i, j + 1]]; W = np.broadcast_to(np.linspace(0, 1, b), (a, b)) if uy is None else uy; w = [W[i, j], W[i + 1, j], W[i + 1, j + 1], W[i, j + 1]]
    d1 = np.linalg.norm(q[0] - q[2], axis=1) <= np.linalg.norm(q[1] - q[3], axis=1); V, U = [], []
    for m, tr in ((d1, ((0, 1, 2), (0, 2, 3))), (~d1, ((0, 1, 3), (1, 2, 3)))):
        for t in tr: V.append(np.stack([q[k][m] for k in t], 1)); U.append(np.stack([w[k][m] for k in t], 1))
    V, U = np.concatenate(V), np.concatenate(U); n = np.cross(V[:, 1] - V[:, 0], V[:, 2] - V[:, 0]); c = V.mean(1)
    d = np.array([out(x) for x in c]) if callable(out) else A(out)
    if (n * d).sum() < 0: V, U = V[:, ::-1], U[:, ::-1]
    return soup(V, np.full(len(V), gid() if G is None else G), pal, U, slide)

def skin(lines, nu, nv, crease=(), out=(1, 0, 0), pal=0, sub=None, lift=0., slide=0., bulge=None):
    """Surface through longitudinal character lines. crease: indices of lines that stay sharp. sub=(u0,u1,v0,v1) takes a region
    (v counted in strips), lift raises it along the normal: how lamps, vents and decals sit exactly on a panel."""
    m = len(lines); u = np.linspace(0, 1, nu + 1); v0, v1 = 0., m - 1.
    if sub: u = np.linspace(sub[0], sub[1], nu + 1); v0, v1 = sub[2], sub[3]
    C = np.stack([curve(l, 0, u) for l in lines]); res = []; g = gid()
    def tang(k, side):
        if k == 0: return C[1] - C[0]
        if k == m - 1: return C[-1] - C[-2]
        if k in crease: return C[k + 1] - C[k] if side > 0 else C[k] - C[k - 1]
        return (C[k + 1] - C[k - 1]) * .5
    def at(v):
        k = min(int(v), m - 2); w = v - k; t0, t1 = tang(k, 1), tang(k + 1, -1)
        p = (2 * w ** 3 - 3 * w ** 2 + 1) * C[k] + (w ** 3 - 2 * w ** 2 + w) * t0 + (-2 * w ** 3 + 3 * w ** 2) * C[k + 1] + (w ** 3 - w ** 2) * t1
        if bulge and bulge[k]: p = p + nrm(np.cross(np.gradient(C[k], axis=0), C[k + 1] - C[k])) * bulge[k] * 4 * w * (1 - w)
        return p
    for k in range(m - 1):
        if k in crease: g = gid()
        a, b = max(v0, k), min(v1, k + 1)
        if b - a < 1e-6: continue
        nn = nv[k] if isinstance(nv, (list, tuple)) else nv
        vs = np.linspace(a, b, max(1, round(nn * (b - a) if sub is None else nn)) + 1); P = np.stack([at(min(v, k + 1 - 1e-9)) for v in vs], 1)
        s = grid(P, out, pal, g, np.broadcast_to((vs - v0) / (v1 - v0), P.shape[:2]), slide)
        if lift: n = normals([s])[0]; s = dict(s, V=s["V"] + n * lift)
        res.append(s)
    return res

def tube(path, r, seg, n, pal=0, cap=True, e=2., up=(0, 1, 0), slide=0., uy=0., straight=False):
    """swept ellipse/superellipse. r: number, or keys [(ra, rb), ...] along the path; ra is across `up`, rb along it"""
    P = curve(path, n) if not straight else A(path); n = len(P) - 1
    R = np.broadcast_to(A(r), (2,))[None].repeat(2, 0) if np.ndim(r) == 0 else A([(x, x) if np.ndim(x) == 0 else x for x in r])
    R = curve(np.c_[R, np.linspace(0, 1, len(R)) * 1.][:, :], n)[:, :2] if len(R) > 2 and not straight else np.stack([np.interp(np.linspace(0, 1, n + 1), np.linspace(0, 1, len(R)), R[:, i]) for i in (0, 1)], 1)
    T = nrm(np.gradient(P, axis=0)); u = A(up); a = np.linspace(0, 2 * math.pi, seg + 1); rings = []
    if e != 2: ca, sa = np.sign(np.cos(a)) * np.abs(np.cos(a)) ** (2 / e), np.sign(np.sin(a)) * np.abs(np.sin(a)) ** (2 / e)
    else: ca, sa = np.cos(a), np.sin(a)
    for p, t, q in zip(P, T, R):
        s = nrm(np.cross(t, u)); w = np.cross(s, t); rings.append(p + s * q[0] * ca[:, None] + w * q[1] * sa[:, None])
    S = np.stack(rings); S[:, -1] = S[:, 0]; mid = P
    out = [grid(S, lambda c: c - mid[np.argmin(((mid - c) ** 2).sum(1))], pal, None, np.full(S.shape[:2], float(uy)), slide)]
    if cap:
        for i, d in ((0, -T[0]), (-1, T[-1])):
            c = S[i, :-1]; V = np.stack([np.repeat(P[i][None], len(c), 0), c, np.roll(c, -1, 0)], 1)
            if (np.cross(V[:, 1] - V[:, 0], V[:, 2] - V[:, 0]) @ d).sum() < 0: V = V[:, ::-1]
            out.append(soup(V, None, pal, uy, slide))
    return out

def lathe(prof, seg, axis=(1, 0, 0), at=(0, 0, 0), pal=0, split=(), slide=0., uy=None, arc=None):
    """prof: [(along axis, radius)], in order so that outside is left of travel is not required: orientation is fixed per band.
    split: profile indices with a hard edge"""
    ax = nrm(A(axis)); h = A([0, 1, 0]) if abs(ax[1]) < .9 else A([0, 0, 1]); s = nrm(np.cross(h, ax)); w = np.cross(ax, s)
    a = np.linspace(*(arc or (0, 2 * math.pi)), seg + 1); D = np.cos(a)[:, None] * w + np.sin(a)[:, None] * s; res = []
    pr = A(prof); cuts = [0, *split, len(pr) - 1]; cen = pr.mean(0)
    for i0, i1 in zip(cuts[:-1], cuts[1:]):
        q = pr[i0:i1 + 1]; P = A(at) + q[:, 0][:, None, None] * ax + q[:, 1][:, None, None] * D[None]
        if arc is None: P[:, -1] = P[:, 0]
        d = q[-1] - q[0]; mid = q.mean(0); nn = A([-d[1], d[0]])
        if nn @ (mid - cen) < 0: nn = -nn
        def out(c, nn=nn): r = c - A(at); r = r - ax * (r @ ax); return ax * nn[0] + nrm(r) * nn[1]
        U = np.full(P.shape[:2], 0.) if uy is None else np.broadcast_to(A(uy[i0:i1 + 1])[:, None], P.shape[:2])
        res.append(grid(P, out, pal, None, U, slide))
    return res

def hull(pts, pal=0, slide=0., smooth=.985):
    """convex solid, flat shaded, coplanar faces share a group"""
    import bmesh
    b = bmesh.new()
    for p in np.unique(np.round(A(pts), 5), axis=0): b.verts.new(p)
    bmesh.ops.convex_hull(b, input=b.verts); b.faces.ensure_lookup_table(); b.normal_update(); V, F = [], []
    for f in b.faces:
        v = [x.co[:] for x in f.verts]
        for k in range(1, len(v) - 1): V.append([v[0], v[k], v[k + 1]])
    b.free(); V = A(V); c = V.reshape(-1, 3).mean(0); n = nrm(np.cross(V[:, 1] - V[:, 0], V[:, 2] - V[:, 0])); fl = (n * (V.mean(1) - c)).sum(1) < 0; V[fl] = V[fl][:, ::-1]; n[fl] *= -1
    G = np.zeros(len(V), int); reps = []
    for i, m in enumerate(n):
        for r, g in reps:
            if r @ m > smooth: G[i] = g; break
        else: g = gid(); reps.append((m, g)); G[i] = g
    return soup(V, G, pal, 0., slide)
def box(c, size, bev=.004, pal=0, M=None, slide=0.):
    h = A(size) / 2; P = []
    for sx in (-1, 1):
        for sy in (-1, 1):
            for sz in (-1, 1):
                s = A([sx, sy, sz])
                if bev <= 0: P.append(s * h)
                else: P += [s * (h - bev * (1 - np.eye(3)[k])) for k in range(3)]
    P = A(P) if M is None else A(P) @ np.asarray(M).T
    return hull(P + A(c), pal, slide)
def plate(outline, x0, x1, bev=.003, pal=0, slide=0.):
    """outline in (z, y), extruded along x with chamfered rims; may be concave"""
    o = A(outline); area = (o[:, 0] * np.roll(o[:, 1], -1) - np.roll(o[:, 0], -1) * o[:, 1]).sum()
    if area < 0: o = o[::-1]
    d0 = nrm(o - np.roll(o, 1, 0)); d1 = nrm(np.roll(o, -1, 0) - o); nn = nrm(A(np.stack([-(d0 + d1)[:, 1], (d0 + d1)[:, 0]], 1))); ins = o + nn * bev
    ring = lambda q, x: np.stack([np.full(len(q), x), q[:, 1], q[:, 0]], 1)
    lv = [ring(ins, x0), ring(o, x0 + bev), ring(o, x1 - bev), ring(ins, x1)] if bev > 0 else [ring(o, x0), ring(o, x1)]
    V, G = [], []; cy = o.mean(0)
    for k in range(len(o)):
        j = (k + 1) % len(o); m = -nn[k] - nn[j]; side = A([0, m[1], m[0]])
        for a, b in zip(lv[:-1], lv[1:]):
            q = [a[k], a[j], b[j], b[k]]; n = np.cross(q[1] - q[0], q[2] - q[0]); q = q if n @ side >= 0 else q[::-1]; g = gid(); V += [[q[0], q[1], q[2]], [q[0], q[2], q[3]]]; G += [g, g]
    for L, s in ((lv[0], -1), (lv[-1], 1)):
        g = gid(); tris = tessellate_polygon([[Vector(p) for p in L]])
        for t in tris:
            q = A([L[i] for i in t]); n = np.cross(q[1] - q[0], q[2] - q[0]); V.append(q if n[0] * s > 0 else q[::-1]); G.append(g)
    return soup(A([np.stack(v) for v in V]), G, pal, 0., slide)

def normals(parts):
    """area-weighted, welded by position and smooth group"""
    V = np.concatenate([p["V"] for p in parts]); G = np.concatenate([p["G"] for p in parts]); f = np.cross(V[:, 1] - V[:, 0], V[:, 2] - V[:, 0])
    k = np.concatenate([np.round(V.reshape(-1, 3) * 2e4), np.repeat(G, 3)[:, None]], 1).astype(np.int64); _, inv = np.unique(k, axis=0, return_inverse=True); inv = inv.reshape(-1)
    S = np.zeros((inv.max() + 1, 3)); np.add.at(S, inv, np.repeat(f, 3, 0)); N = nrm(S)[inv].reshape(-1, 3, 3); fn = nrm(f); bad = (N * fn[:, None]).sum(2) < .05
    N[bad] = np.repeat(fn[:, None], 3, 1)[bad]; out = []; i = 0
    for p in parts: out.append(N[i:i + len(p["V"])]); i += len(p["V"])
    return out

# ---------------------------------------------------------------- occlusion
def bvh(Vs):
    v = np.concatenate([x.reshape(-1, 3) for x in Vs]); return BVHTree.FromPolygons(v.tolist(), np.arange(len(v)).reshape(-1, 3).tolist(), all_triangles=True)
def hemi(n): i = np.arange(n) + .5; r = np.sqrt(i / n); a = i * math.pi * (3 - math.sqrt(5)); return np.stack([r * np.cos(a), r * np.sin(a), np.sqrt(1 - r * r)], 1)
def frame(n): a = A([0, 1, 0]) if abs(n[1]) < .9 else A([1, 0, 0]); t = nrm(np.cross(a, n)); return np.stack([t, np.cross(n, t), n])
def ao(V, N, bv, dist, rays=28):
    key = np.round(np.concatenate([V.reshape(-1, 3) * 2000, N.reshape(-1, 3) * 6], 1)).astype(np.int64); _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    vv, nn, cen, H = V.reshape(-1, 3), N.reshape(-1, 3), np.repeat(V.mean(1), 3, 0), hemi(rays); res = np.ones(len(first))
    for j, i in enumerate(first):
        o = (vv[i] * .92 + cen[i] * .08 + nn[i] * .003).tolist(); s = 0.
        for d in H @ frame(nn[i]):
            h = bv.ray_cast(o, d.tolist(), dist)
            if h[0] is not None: s += 1 - (h[3] / dist) ** 1.5
        res[j] = 1 - s / rays
    return res[inv.reshape(-1)].reshape(-1, 3)

# ---------------------------------------------------------------- signed distance surfaces (rider)
def smin(a, b, k): h = np.clip(.5 + .5 * (b - a) / k, 0, 1); return b + (a - b) * h - k * h * (1 - h)
def surface_nets(f, lo, hi, vx):
    """f(points [n,3]) -> distance. Returns welded verts, quads as triangles"""
    n = np.ceil((A(hi) - A(lo)) / vx).astype(int) + 1; ax = [lo[i] + np.arange(n[i]) * vx for i in range(3)]; X = np.stack(np.meshgrid(*ax, indexing="ij"), -1)
    F = np.concatenate([f(c) for c in np.array_split(X.reshape(-1, 3), max(1, X.size // 600000))]).reshape(n); I = F < 0
    c = [F[a:n[0] - 1 + a, b:n[1] - 1 + b, d:n[2] - 1 + d] for a in (0, 1) for b in (0, 1) for d in (0, 1)]; S = np.stack(c, -1); s = S < 0; act = s.any(-1) & ~s.all(-1); idx = np.full(act.shape, -1); idx[act] = np.arange(act.sum())
    cs = A([(a, b, d) for a in (0, 1) for b in (0, 1) for d in (0, 1)]); Q = S[act]; acc = np.zeros((len(Q), 3)); cnt = np.zeros(len(Q))
    for i in range(8):
        for j in range(i + 1, 8):
            if np.abs(cs[i] - cs[j]).sum() != 1: continue
            m = (Q[:, i] < 0) != (Q[:, j] < 0); t = np.where(m, Q[:, i] / np.where(m, Q[:, i] - Q[:, j], 1), 0); acc += m[:, None] * (cs[i] + (cs[j] - cs[i]) * t[:, None]); cnt += m
    V = A(lo) + (np.argwhere(act) + acc / cnt[:, None]) * vx; T = []
    for a in range(3):
        b, d = (a + 1) % 3, (a + 2) % 3; e = [slice(None)] * 3; e2 = list(e); e[a] = slice(0, -1); e2[a] = slice(1, None); cr = I[tuple(e)] != I[tuple(e2)]; P = np.argwhere(cr); P = P[(P[:, b] > 0) & (P[:, d] > 0) & (P[:, b] < n[b] - 1) & (P[:, d] < n[d] - 1)]
        eb, ed = np.eye(3, dtype=int)[b], np.eye(3, dtype=int)[d]; q = [idx[tuple((P - o).T)] for o in (eb + ed, ed, 0 * eb, eb)]; ins = I[tuple(P.T)]; q = np.stack(q, 1); q[~ins] = q[~ins][:, ::-1]; T += [q[:, [0, 1, 2]], q[:, [0, 2, 3]]]
    return V, np.concatenate(T)
def grad(f, P, e=1.5e-3):
    return nrm(np.stack([f(P + d) - f(P - d) for d in np.eye(3) * e], -1))
def sdf_mesh(f, lo, hi, vx, tris):
    V, T = surface_nets(f, lo, hi, vx)
    for _ in range(2): V = V - grad(f, V) * f(V)[:, None] * .7
    me = bpy.data.meshes.new("d"); me.from_pydata(V.tolist(), [], T.tolist()); ob = bpy.data.objects.new("d", me); bpy.context.scene.collection.objects.link(ob); m = ob.modifiers.new("d", "DECIMATE"); m.ratio = min(1., tris / len(T))
    ev = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()); em = ev.to_mesh(); em.calc_loop_triangles(); co = A([v.co[:] for v in em.vertices]); t = np.array([q.vertices[:] for q in em.loop_triangles]); ev.to_mesh_clear(); bpy.data.objects.remove(ob); bpy.data.meshes.remove(me)
    N = grad(f, co, 3e-3); P = co[t]; fn = np.cross(P[:, 1] - P[:, 0], P[:, 2] - P[:, 0])
    if (fn * N[t].sum(1)).sum() < 0: t = t[:, ::-1]
    return co, N, t

# ---------------------------------------------------------------- files
def write_glb(path, nodes, joints=None):
    """nodes: [(name, translation, material, V [n,3,3], N, UV, C, tangent or None, (bones, weights) or None)]; joints: [(name, position)]"""
    buf = bytearray(); js = dict(asset=dict(version="2.0", generator="Drive Odyssey make_bike.py"), scene=0, scenes=[dict(nodes=[])], nodes=[], meshes=[], materials=[], accessors=[], bufferViews=[], buffers=[]); mats = {}; tot = {}
    def acc(a, ct, ty, target=None, norm=False, mm=False):
        while len(buf) % 4: buf.append(0)
        b = a.tobytes(); bv = dict(buffer=0, byteOffset=len(buf), byteLength=len(b))
        if target: bv["target"] = target
        js["bufferViews"].append(bv); buf.extend(b); d = dict(bufferView=len(js["bufferViews"]) - 1, componentType=ct, count=len(a), type=ty)
        if norm: d["normalized"] = True
        if mm: d["min"] = a.min(0).tolist(); d["max"] = a.max(0).tolist()
        js["accessors"].append(d); return len(js["accessors"]) - 1
    def add(n): js["nodes"].append(n); return len(js["nodes"]) - 1
    if joints:
        ids = [add(dict(name=n, translation=[float(x) for x in p])) for n, p in joints]; rig = add(dict(name="Rig", children=ids)); js["scenes"][0]["nodes"].append(rig)
        ib = np.tile(np.eye(4, dtype=np.float32), (len(joints), 1, 1))
        for i, (_, p) in enumerate(joints): ib[i, 3, :3] = -A(p)
        js["skins"] = [dict(joints=ids, inverseBindMatrices=acc(ib.reshape(-1, 16), 5126, "MAT4"))]
    for name, tr, mat, V, N, U, C, TG, W in nodes:
        v, n, u = (V - A(tr)).reshape(-1, 3).astype(np.float32), nrm(N).reshape(-1, 3).astype(np.float32), U.reshape(-1, 2).astype(np.float32); c = np.clip(np.round(C.reshape(-1, 3) * 255), 0, 255).astype(np.uint8); c = np.concatenate([c, np.full((len(c), 1), 255, np.uint8)], 1)
        key = [np.round(v * 1e5), np.round(n * 200), np.round(u * 4096), c]; key = np.concatenate(key, 1).astype(np.int64); _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True); inv = inv.reshape(-1).astype(np.uint32)
        if mat not in mats: mats[mat] = len(js["materials"]); js["materials"].append(dict(name=mat))
        at = dict(POSITION=acc(v[first], 5126, "VEC3", 34962, mm=True), NORMAL=acc(n[first], 5126, "VEC3", 34962), TEXCOORD_0=acc(u[first], 5126, "VEC2", 34962), COLOR_0=acc(c[first], 5121, "VEC4", 34962, norm=True))
        if TG is not None: at["TANGENT"] = acc(TG.reshape(-1, 4).astype(np.float32)[first], 5126, "VEC4", 34962)
        nd = dict(name=name, mesh=len(js["meshes"]))
        if W is not None: at["JOINTS_0"] = acc(W[0].reshape(-1, 4).astype(np.uint8)[first], 5121, "VEC4", 34962); at["WEIGHTS_0"] = acc(W[1].reshape(-1, 4).astype(np.float32)[first], 5126, "VEC4", 34962); nd["skin"] = 0
        else: nd["translation"] = [float(x) for x in tr]
        js["meshes"].append(dict(name=name, primitives=[dict(attributes=at, indices=acc(inv, 5125, "SCALAR", 34963), material=mats[mat])])); js["scenes"][0]["nodes"].append(add(nd)); tot[name] = len(V)
    while len(buf) % 4: buf.append(0)
    js["buffers"].append(dict(byteLength=len(buf))); j = json.dumps(js).encode(); j += b" " * (-len(j) % 4)
    with open(path, "wb") as f: f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(j) + len(buf)) + struct.pack("<II", len(j), 0x4E4F534A) + j + struct.pack("<II", len(buf), 0x004E4942) + buf)
    log("wrote", path.split("/")[-1], len(buf) // 1024, "KB", tot, "sum", sum(tot.values())); return tot
def save_png(path, a):
    """a [h,w,3] 0..1, row 0 = top of the picture (v = 0 in Godot)"""
    h, w, _ = a.shape; im = bpy.data.images.new("x", w, h, alpha=False, float_buffer=False); im.colorspace_settings.name = "Non-Color"
    im.pixels.foreach_set(np.concatenate([np.clip(a[::-1], 0, 1), np.ones((h, w, 1))], 2).astype(np.float32).ravel()); im.filepath_raw = path; im.file_format = "PNG"; im.save(); bpy.data.images.remove(im)
def text_mask(shape, txt, cx, cy, size, sx=1., slant=0., spacing=1.1):
    """lettering as a 0..1 mask [h,w]; centre and cap height in pixels, y down; sx < 0 mirrors"""
    cu = bpy.data.curves.new("t", "FONT"); cu.body = txt; cu.size = size * 1.4; cu.align_x = "CENTER"; cu.align_y = "CENTER"; cu.space_character = spacing; cu.offset = size * .018; cu.resolution_u = 4; ob = bpy.data.objects.new("t", cu); bpy.context.scene.collection.objects.link(ob)
    me = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh(); me.calc_loop_triangles(); co = A([p.co[:2] for p in me.vertices]); tr = [t.vertices[:] for t in me.loop_triangles]; co = np.stack([(co[:, 0] + co[:, 1] * slant) * sx + cx, cy - co[:, 1]], 1); bpy.data.objects.remove(ob)
    S = 3; h, w = shape; M = np.zeros((h * S, w * S), bool); co = co * S
    for t in tr:
        a, b, c = co[list(t)]; lo = np.maximum(np.floor(np.minimum(np.minimum(a, b), c)).astype(int), 0); hi = np.minimum(np.ceil(np.maximum(np.maximum(a, b), c)).astype(int) + 1, (w * S, h * S))
        if (hi <= lo).any(): continue
        gx, gy = np.meshgrid(np.arange(lo[0], hi[0]) + .5, np.arange(lo[1], hi[1]) + .5); e = lambda p, q: (q[0] - p[0]) * (gy - p[1]) - (q[1] - p[1]) * (gx - p[0]); s1, s2, s3 = e(a, b), e(b, c), e(c, a); M[lo[1]:hi[1], lo[0]:hi[0]] |= ((s1 >= 0) & (s2 >= 0) & (s3 >= 0)) | ((s1 <= 0) & (s2 <= 0) & (s3 <= 0))
    return M.reshape(h, S, w, S).mean((1, 3))
