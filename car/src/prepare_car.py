"""Drive Odyssey car pipeline. Run:  tools/heavy.sh blender -P car/src/prepare_car.py -- <tier|all|aux>
Reads assets_src/car/CarConcept.glb (Khronos "Car Concept", CC-BY 4.0) and writes game-ready meshes to car/.
  tiers: high, medium, low -> car/car_<tier>.glb ; aux -> cockpit, tyre map, contact shadow, dims
Working frame here: +Y = car front, +X = car right, Z up, origin on the ground midway between axles (metres).
The GLBs are written directly (Y up, front -Z). All logos are dropped: no source texture is ever exported,
the steering badge and licence plate geometry are deleted, tyres are rebuilt from scratch.
Vertex data:  UV0 = (palette index, aux) or real UV;  COLOR = (ambient occlusion, aux, aux)
"""
import bpy, bmesh, sys, os, json, struct, math, re, time
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "car")
SRC = os.path.join(ROOT, "assets_src/car/CarConcept.glb")
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["all"]
T0 = time.time()
def log(*a): print("[car %.1fs]" % (time.time() - T0), *a, flush=True)

WIDTH_SCALE = 0.93          # the concept is 2.22 m wide; bring it to supercar width (wheels are not scaled)
TYRE_R, TYRE_W, RIM_R = 0.38, 0.268, 0.300
# palette indices, colours live in car_visual.gd
P = dict(plastic=0, gloss=1, mech=2, leather=3, accent_leather=4, suede=5, alu=6, mirror=7, caliper=8, mat=9, rubber=10, plate=11, text=12, panel=13, carbon=14)

# object-name regex, material name (or None) -> group, palette
DROP = re.compile(r"Emblem|License|^Engine|^Axles|^Wheel|Wipers$")
RULES = [
    (r"Steering(Wheel|Cylinder)", "steer", None), (r"SteeringDash$", "interior", "plastic"),
    (r"^BodyUnderside", "trim", "mech"), (r"Gasket", "trim", "rubber"), (r"TaillightsPanels|Handle01", "trim", "gloss"),
    (r"Mirror$", "trim", "mirror"), (r"Wipers|HoodInterior|HoodUnder", "trim", "plastic"),
    (r"Seats?Color1|DashSides|DoorR0[345]|DoorL0[345]", "interior", "accent_leather"),
    (r"SeatsColor2|Cage|Pillar$", "interior", "suede"), (r"Floormats|PedalAccel$|PedalBrake$", "interior", "mat"),
    (r"PedalAccelArm|PedalBrakeArm|SteeringHandle|Door[LR]06", "interior", "alu"),
    (r"InteriorMid", "interior", "panel"), (r"DashMid|Door[LR]0[12]|RearPanels", "interior", "leather"),
    (r"^Interior", "interior", "plastic"),
]
# triangle ratios per tier (small parts that are wildly over-tessellated get their own)
RATIO = {
    "high":   dict(paint=.95, accent=.62, trim=.60, glass=.55, light=1.0, interior=.50, steer=.55, wipers=.12, rim=.38, caliper=.22),
    "medium": dict(paint=.50, accent=.24, trim=.24, glass=.28, light=.7, interior=.13, steer=.30, wipers=.05, rim=.16, caliper=.09),
    "low":    dict(paint=.215, accent=.10, trim=.10, glass=.13, light=.45, interior=.05, steer=.10, wipers=.0, rim=.05, caliper=.035),
}
WHEEL_SEG = dict(high=72, medium=48, low=28)

# ---------------------------------------------------------------- load
def load():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=SRC)
    bpy.context.view_layer.update()
    parts = []; wheel = {}; pivot = None
    W = {o.name: o.matrix_world.copy() for o in bpy.data.objects}
    # neutral steering wheel: the source has it (and the front wheels) turned
    cyl = "InteriorSteeringCylinder"
    axis = W[cyl].col[2].xyz.normalized(); org = W[cyl].translation.copy()
    neutral = Matrix((Vector((1, 0, 0)), axis.cross(Vector((1, 0, 0))), axis)).transposed().to_4x4(); neutral.translation = org
    fix = neutral @ W[cyl].inverted()
    hubs = {n: W[n].translation.copy() for n in ("WheelFrontL", "WheelFrontR", "WheelRearL", "WheelRearR")}
    yf = (hubs["WheelFrontL"].y + hubs["WheelFrontR"].y) / 2; yr = (hubs["WheelRearL"].y + hubs["WheelRearR"].y) / 2
    mid = (yf + yr) / 2
    conv = Matrix.Scale(-1, 4, (1, 0, 0)) @ Matrix.Scale(-1, 4, (0, 1, 0)) @ Matrix.Translation((0, -mid, 0))
    widen = Matrix.Scale(WIDTH_SCALE, 4, (1, 0, 0))
    def soup(o, M, mat):
        me = o.data; me.calc_loop_triangles()
        idx = [t.loops[:] for t in me.loop_triangles if mat is None or t.material_index == mat]
        if not idx: return None
        idx = np.array(idx, dtype=np.int64)
        co = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get("co", co); co = co.reshape(-1, 3)
        lv = np.empty(len(me.loops), np.int32); me.loops.foreach_get("vertex_index", lv)
        nr = np.empty(len(me.loops) * 3, np.float32); me.corner_normals.foreach_get("vector", nr); nr = nr.reshape(-1, 3)
        m = np.array(M); nm = np.linalg.inv(m[:3, :3]).T
        v = co[lv[idx]] @ m[:3, :3].T + m[:3, 3]; n = nr[idx] @ nm.T
        n /= np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-9)
        return v.astype(np.float64), n.astype(np.float64)
    for o in list(bpy.data.objects):
        if o.type != "MESH": continue
        par = o.parent.name if o.parent else ""
        if par == "WheelFrontL":            # one master wheel in hub space, outer face at local -X (left wheel)
            for si, sl in enumerate(o.material_slots):
                nm = sl.material.name if sl.material else ""
                if nm.startswith("Tire"): continue
                M = Matrix.Translation(-hubs["WheelFrontL"]) @ W[o.name]
                loc = W["WheelFrontL"].inverted() @ W[o.name]
                c2 = Matrix.Scale(-1, 4, (1, 0, 0)) @ Matrix.Scale(-1, 4, (0, 1, 0))
                wheel[nm] = soup(o, c2 @ loc, si)
            continue
        if DROP.search(o.name) or par.startswith("Wheel"): continue
        nm0 = o.name
        for si, sl in enumerate(o.material_slots):
            mn = sl.material.name if sl.material else ""
            if mn.startswith("Paint 1"): g, p = "paint", None
            elif mn.startswith("Paint 2"): g, p = "accent", "carbon"
            elif mn == "Glass": g, p = "glass", None
            elif mn in ("Headlight", "Brakelight", "Signallight"): g, p = "light:" + mn, None
            else:
                for rx, g, p in RULES:
                    if re.search(rx, nm0): break
                else: g, p = "trim", "plastic"
            if g == "steer":
                s = soup(o, conv @ fix @ W[nm0], si); p = "accent_leather" if mn.startswith("Interior 3") else ("alu" if nm0.endswith("Wheel04") else "leather" if mn == "Interior 1" or "Cylinder" in nm0 else "panel")
            else:
                s = soup(o, widen @ conv @ W[nm0], si)
            if s is None: continue
            parts.append(dict(name=nm0, group=g, pal=p, src=s, mat=mn))
    dims = dict(hub_f=Vector((abs(hubs["WheelFrontL"].x) * WIDTH_SCALE, (yr - yf) / 2, hubs["WheelFrontL"].z)),
                hub_r=Vector((abs(hubs["WheelRearL"].x) * WIDTH_SCALE, -(yr - yf) / 2, hubs["WheelRearL"].z)))
    dims["steer_pivot"] = conv @ org; dims["steer_axis"] = (conv.to_3x3() @ axis).normalized()   # points towards the driver
    for o in list(bpy.data.objects): bpy.data.objects.remove(o)
    return parts, wheel, dims

# ---------------------------------------------------------------- geometry helpers (triangle soups: V,N [t,3,3])
def bvh_of(vs):
    v = np.concatenate(vs).reshape(-1, 3)
    return BVHTree.FromPolygons(v.tolist(), np.arange(len(v)).reshape(-1, 3).tolist(), all_triangles=True)

def decimate(src, ratio, hold=0.):
    V, N = src
    if ratio >= .999: return V.copy(), N.copy()
    n = len(V); me = bpy.data.meshes.new("d")
    q = np.round(V.reshape(-1, 3), 5); u, inv = np.unique(q, axis=0, return_inverse=True); f = inv.reshape(-1, 3)
    f = f[(f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 0] != f[:, 2])]
    me.from_pydata(u.tolist(), [], f.tolist()); me.validate()
    ob = bpy.data.objects.new("d", me); bpy.context.scene.collection.objects.link(ob)
    if hold > 0:             # panel outlines and creases resist collapsing, so shut lines stay straight
        E = np.sort(np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]]), 1); fi = np.tile(np.arange(len(f)), 3); o = np.lexsort((E[:, 1], E[:, 0])); E, fi = E[o], fi[o]
        same = (E[1:] == E[:-1]).all(1); fnn = np.cross(u[f[:, 1]] - u[f[:, 0]], u[f[:, 2]] - u[f[:, 0]]); fnn /= np.maximum(np.linalg.norm(fnn, axis=1, keepdims=True), 1e-12)
        soft = np.zeros(len(E), bool); ok = same & ((fnn[fi[1:]] * fnn[fi[:-1]]).sum(1) > .8); soft[1:] |= ok; soft[:-1] |= ok
        edge = np.unique(E[~soft]); inner = np.setdiff1d(np.arange(len(u)), edge); vg = ob.vertex_groups.new(name="w"); vg.add(inner.tolist(), 1., "REPLACE"); vg.add(edge.tolist(), 1. - hold, "REPLACE")
    m = ob.modifiers.new("d", "DECIMATE"); m.ratio = max(ratio, 8 / n)
    if hold > 0: m.vertex_group = "w"; m.vertex_group_factor = 1.; m.use_collapse_triangulate = True
    ev = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()); em = ev.to_mesh(); em.calc_loop_triangles()
    co = np.empty(len(em.vertices) * 3, np.float32); em.vertices.foreach_get("co", co); co = co.reshape(-1, 3).astype(np.float64)
    t = np.empty(len(em.loop_triangles) * 3, np.int32); em.loop_triangles.foreach_get("vertices", t); t = t.reshape(-1, 3)
    ev.to_mesh_clear(); bpy.data.objects.remove(ob); bpy.data.meshes.remove(me)
    co = np.clip(co, V.reshape(-1, 3).min(0) - .002, V.reshape(-1, 3).max(0) + .002); V2 = co[t]; fn = np.cross(V2[:, 1] - V2[:, 0], V2[:, 2] - V2[:, 0]); l = np.linalg.norm(fn, axis=1); keep = l > 1e-10
    V2, fn = V2[keep], fn[keep] / l[keep][:, None]
    # re-project the original smooth normals, corner by corner, looking slightly inside the face so creases stay crisp
    bv = bvh_of([V]); N2 = np.repeat(fn[:, None, :], 3, 1); cen = V2.mean(1)
    sf = np.cross(V[:, 1] - V[:, 0], V[:, 2] - V[:, 0]); sf /= np.maximum(np.linalg.norm(sf, axis=1, keepdims=True), 1e-12)
    for i in range(len(V2)):
        for k in range(3):
            pt = V2[i, k] * .85 + cen[i] * .15
            best = None
            loc, nn, idx, d = bv.find_nearest(pt.tolist())
            if idx is not None and sf[idx] @ fn[i] > .55: best = (idx, loc)
            else:
                bd = 1e9
                for loc, nn, idx, d in bv.find_nearest_range(pt.tolist(), .012):
                    if sf[idx] @ fn[i] > .55 and d < bd: bd = d; best = (idx, loc)
            if best is None: continue
            idx, _ = best
            a, b, c = V[idx]; p = V2[i, k]; v0, v1, v2 = b - a, c - a, p - a
            d00, d01, d11, d20, d21 = v0 @ v0, v0 @ v1, v1 @ v1, v2 @ v0, v2 @ v1; den = d00 * d11 - d01 * d01
            if den < 1e-18: continue
            y = (d11 * d20 - d01 * d21) / den; z = (d00 * d21 - d01 * d20) / den
            w = np.clip([1 - y - z, y, z], 0, 1); w /= w.sum()
            nv = w @ N[idx]; ln = np.linalg.norm(nv)
            if ln > 1e-6 and nv @ fn[i] > .2 * ln: N2[i, k] = nv / ln
    # every corner looked the source up on its own: average the ones meeting in a vertex, or big triangles show as facets
    _, inv = np.unique(np.round(V2.reshape(-1, 3), 5), axis=0, return_inverse=True); inv = inv.reshape(-1); order = np.argsort(inv, kind="stable"); cuts = np.flatnonzero(np.diff(inv[order])) + 1
    flat, fc, res = N2.reshape(-1, 3), np.repeat(fn, 3, 0), N2.reshape(-1, 3).copy()
    for g in np.split(order, cuts):
        if len(g) < 2: continue
        near = ((flat[g] @ flat[g].T) > .86) & ((fc[g] @ fc[g].T) > .5); m = near @ flat[g]; res[g] = m / np.maximum(np.linalg.norm(m, axis=1, keepdims=True), 1e-9)
    return V2, res.reshape(-1, 3, 3)

def remesh(V, voxel, tris):
    """closed voxel skin around a soup, smooth normals"""
    me = bpy.data.meshes.new("r"); me.from_pydata(V.reshape(-1, 3).tolist(), [], np.arange(len(V) * 3).reshape(-1, 3).tolist()); ob = bpy.data.objects.new("r", me); bpy.context.scene.collection.objects.link(ob)
    so = ob.modifiers.new("s", "SOLIDIFY"); so.thickness = voxel * 1.5; so.offset = -1
    m = ob.modifiers.new("v", "REMESH"); m.mode = "VOXEL"; m.voxel_size = voxel
    ev = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()); n = sum(len(p.vertices) - 2 for p in ev.data.polygons)
    d = ob.modifiers.new("d", "DECIMATE"); d.ratio = tris / max(n, 1); ev = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()); em = ev.to_mesh(); em.calc_loop_triangles()
    co = np.array([v.co[:] for v in em.vertices]); no = np.array([v.normal[:] for v in em.vertices]); t = np.array([t.vertices[:] for t in em.loop_triangles]); bpy.data.objects.remove(ob); log("remesh", n, "->", len(t)); return co[t], no[t]

def hemi(n):       # cosine-weighted fibonacci directions around +Z
    i = np.arange(n) + .5; r = np.sqrt(i / n); a = i * math.pi * (3 - math.sqrt(5))
    return np.stack([r * np.cos(a), r * np.sin(a), np.sqrt(1 - r * r)], 1)
def frame(n):
    a = np.array([0., 0, 1]) if abs(n[2]) < .9 else np.array([1., 0, 0]); t = np.cross(a, n); t /= np.linalg.norm(t); return np.stack([t, np.cross(n, t), n])

H_CULL = hemi(40)
H_CULL = H_CULL[np.argsort((np.arange(40) * 17) % 40)]
def visible_outside(V, N, bv):
    """faces with at least one unobstructed ray to the outside from their front side"""
    keep = np.zeros(len(V), bool); fn = np.cross(V[:, 1] - V[:, 0], V[:, 2] - V[:, 0]); fn /= np.maximum(np.linalg.norm(fn, axis=1, keepdims=True), 1e-12)
    for i in range(len(V)):
        c = V[i].mean(0); D = H_CULL @ frame(fn[i])
        for j, d in enumerate(D):
            o = c if j % 2 == 0 else c * .3 + V[i, (j // 2) % 3] * .7
            if bv.ray_cast((o + fn[i] * .0015).tolist(), d.tolist(), 9.)[0] is None: keep[i] = True; break
    return keep

def ao(V, N, bv, dist, rays=28, power=1.):
    key = np.round(np.concatenate([V.reshape(-1, 3) * 2000, N.reshape(-1, 3) * 8], 1)).astype(np.int64)
    u, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    vv, nn = V.reshape(-1, 3), N.reshape(-1, 3); H = hemi(rays); res = np.ones(len(u))
    cen = np.repeat(V.mean(1), 3, 0)
    for j, i in enumerate(first):
        n = nn[i]; o = (vv[i] * .94 + cen[i] * .06 + n * .003).tolist(); s = 0.
        for d in H @ frame(n):
            h = bv.ray_cast(o, d.tolist(), dist)
            if h[0] is not None: s += 1 - (h[3] / dist) ** 1.5
        res[j] = 1 - s / rays
    return (res[inv.reshape(-1)] ** power).reshape(-1, 3)

# ---------------------------------------------------------------- own geometry
def lathe(profile, seg, cap=False):
    """profile: list of (x, r, nx, nr, u?, v) ; axis X ; returns V,N,UV with u = angle 0..1"""
    pr = np.array(profile, dtype=np.float64); a = np.linspace(0, 2 * math.pi, seg + 1); V, N, U = [], [], []
    def pt(i, k):
        x, r, nx, nr, v = pr[i]; c, s = math.cos(a[k]), math.sin(a[k])
        return (x, r * c, r * s), (nx, nr * c, nr * s), (k / seg, v)
    for i in range(len(pr) - 1):
        for k in range(seg):
            q = [pt(i, k), pt(i + 1, k), pt(i + 1, k + 1), pt(i, k + 1)]
            for t in ((0, 1, 2), (0, 2, 3)):
                V.append([q[j][0] for j in t]); N.append([q[j][1] for j in t]); U.append([q[j][2] for j in t])
    V, N, U = map(np.array, (V, N, U)); N /= np.maximum(np.linalg.norm(N, axis=-1, keepdims=True), 1e-9)
    fn = np.cross(V[:, 1] - V[:, 0], V[:, 2] - V[:, 0]); flip = (fn * N.mean(1)).sum(1) < 0
    for A in (V, N, U): A[flip] = A[flip][:, ::-1]
    ok = np.linalg.norm(np.cross(V[:, 1] - V[:, 0], V[:, 2] - V[:, 0]), axis=1) > 1e-12
    return V[ok], N[ok], U[ok]

TREAD_V = 0.75      # tyre map: v 0..0.75 tread across the width, 0.75..1 sidewall (bead -> shoulder)
def tyre(tier):
    hw = TYRE_W / 2; R = TYRE_R; b = RIM_R - .004; seg = WHEEL_SEG[tier]
    side = [(hw - .022, b), (hw - .008, b + .012), (hw + .001, b + .03), (hw + .002, b + .046), (hw - .004, R - .02), (hw - .012, R - .010)]
    tread = [(hw - .012, R - .010), (hw - .024, R - .003), (hw * .55, R), (0, R + .001)]
    if tier == "low": side = [side[0], side[2], side[4], side[5]]; tread = [tread[0], tread[1], tread[3]]
    half = side + tread[1:]; full = half + [(-x, r) for x, r in half[-2::-1]]
    p = np.array(full); t = np.gradient(p, axis=0); nx, nr = -t[:, 1], t[:, 0]
    l = np.hypot(nx, nr); nx, nr = nx / l, nr / l
    if nr[len(p) // 2] < 0: nx, nr = -nx, -nr
    ns = len(side); out = []
    def vside(r): return TREAD_V + .012 + (1 - TREAD_V - .024) * (r - b) / (R - .010 - b)
    def vt(x): return TREAD_V * (x / TYRE_W + .5)
    s1 = [(p[i, 0], p[i, 1], nx[i], nr[i], vside(p[i, 1])) for i in range(ns)]
    tr = [(p[i, 0], p[i, 1], nx[i], nr[i], vt(p[i, 0])) for i in range(ns - 1, len(p) - ns + 1)]
    s2 = [(p[i, 0], p[i, 1], nx[i], nr[i], vside(p[i, 1])) for i in range(len(p) - ns, len(p))]
    for pr, rep, kind in ((s1, 2, 0.), (tr, 6, 1.), (s2, 2, 0.)):
        V, N, U = lathe(pr, seg); U = U.copy(); U[..., 0] *= rep; out.append((V, N, U, np.full(V.shape[:2], kind)))
    return [np.concatenate([o[i] for o in out]) for i in range(4)]

def build_wheel(tier, wheel):
    """left wheel, outer face -X. COLOR = (ao, part id, aux): id 0 tyre, .25 dark rim, .5 polished rim, .75 disc, 1 blur ring"""
    r = RATIO[tier]["rim"]; S = []
    V, N, U, kind = tyre(tier); S.append(("tyre", V, N, U, 0., kind))
    for nm, pid in (("Rim1", .25), ("Rim2", .5)):
        V, N = decimate(wheel[nm], r); S.append((nm, V, N, np.zeros(V.shape[:2] + (2,)), pid, None))
    dv = wheel["Disc"][0].reshape(-1, 3); x0, x1 = dv[:, 0].min(), dv[:, 0].max(); dr = np.hypot(dv[:, 1], dv[:, 2]).max()
    seg = WHEEL_SEG[tier] // 2
    V, N, U = lathe([(x0, .085, -1, 0, .085), (x0, dr, -1, 0, dr)], seg); S.append(("disc", V, N, U, .75, None))
    if tier == "high":
        V, N, U = lathe([(x0, dr, 0, 1, dr), (x1, dr, 0, 1, dr)], seg); S.append(("disc", V, N, U, .75, None))
    V, N, U = lathe([(x1 + .02, .06, -1, 0, 0), (x1 + .02, RIM_R - .02, -1, 0, 0)], max(seg // 2, 10)); S.append(("back", V, N, U * 0, .25, None)) # closes the view through the barrel
    bv = bvh_of([s[1] for s in S]); out = []
    for nm, V, N, U, pid, kind in S:
        if nm in ("Rim1", "Rim2"): k = visible_outside(V, N, bv); V, N, U = V[k], N[k], U[k]
        a = ao(V, N, bv, .12, 24) if nm != "back" else np.full(V.shape[:2], .12)
        aux = kind if kind is not None else np.zeros(V.shape[:2])
        out.append((V, N, U, np.stack([a, np.full(a.shape, pid), aux], -1)))
    # rotational average of the rim, seen from outside: used as the motion-blurred wheel
    rb = {k: bvh_of([wheel[k][0]]) for k in ("Rim1", "Rim2")}; rad = np.linspace(.0, RIM_R + .002, dict(high=16, medium=12, low=8)[tier]); prof = []
    for q in rad:
        hit = ch = 0; xs = []; m = 180
        for k in range(m):
            an = 2 * math.pi * k / m; h = [rb[s].ray_cast((-.5, q * math.cos(an), q * math.sin(an)), (1, 0, 0), 1.) for s in ("Rim1", "Rim2")]
            d = [x[3] if x[0] is not None else 9 for x in h]; x = min(d) - .5
            if x < .02: hit += 1; xs.append(x); ch += d[1] < d[0]
        prof.append((q, hit / m, ch / m, np.percentile(xs, 25) if xs else -.05))
    pr = np.array(prof); dx = np.gradient(pr[:, 3], np.maximum(rad, 1e-4)); dx = np.clip(dx, -1.2, 1.2)
    base = [(pr[i, 3] - .001, max(rad[i], 1e-4), -1, dx[i], i) for i in range(len(rad))]
    V, N, U = lathe(base, WHEEL_SEG[tier] // 2 if tier != "low" else 20); ii = np.round(U[..., 1]).astype(int)
    log("blur profile r/cover/chrome/x", [tuple(np.round(p, 2)) for p in prof][::3])
    U[..., 1] = rad[ii]; out.append((V, N, U, np.stack([pr[ii, 1], np.ones(ii.shape), pr[ii, 2]], -1)))
    return [np.concatenate([o[i] for o in out]) for i in range(4)]

def build_caliper(tier, wheel, rear):
    V, N = wheel["Brake"]; c = V.reshape(-1, 3).mean(0); a = math.atan2(c[2], c[1])          # angle in the Y(front)/Z plane
    want = math.radians(22 if rear else 158); d = want - a; cs, sn = math.cos(d), math.sin(d); M = np.array([[1, 0, 0], [0, cs, -sn], [0, sn, cs]])
    V, N = decimate((V, N), RATIO[tier]["caliper"]); return V @ M.T, N @ M.T

# ---------------------------------------------------------------- GLB writer (Z-up front +Y  ->  Y-up front -Z)
def write_glb(path, nodes):
    """nodes: [(name, translation, [(material, V, N, UV, C)])]"""
    buf = bytearray(); js = dict(asset=dict(version="2.0", generator="prepare_car.py", copyright="Based on 'Car Concept' (c) 2024 Darmstadt Graphics Group GmbH / Eric Chadwick, CC-BY 4.0, modified, logos removed"),
        scene=0, scenes=[dict(nodes=[])], nodes=[], meshes=[], materials=[], accessors=[], bufferViews=[], buffers=[]); mats = {}
    def acc(a, ct, ty, target, norm=False, mm=False):
        while len(buf) % 4: buf.append(0)
        b = a.tobytes(); js["bufferViews"].append(dict(buffer=0, byteOffset=len(buf), byteLength=len(b), target=target)); buf.extend(b)
        d = dict(bufferView=len(js["bufferViews"]) - 1, componentType=ct, count=len(a), type=ty)
        if norm: d["normalized"] = True
        if mm: d["min"] = a.min(0).tolist(); d["max"] = a.max(0).tolist()
        js["accessors"].append(d); return len(js["accessors"]) - 1
    total = {}
    for name, tr, prims in nodes:
        pj = []
        for mat, V, N, U, C in prims:
            if not len(V): continue
            g = lambda a: np.stack([a[..., 0], a[..., 2], -a[..., 1]], -1).reshape(-1, 3).astype(np.float32)
            v, n = g(V), g(N); u = U.reshape(-1, 2).astype(np.float32); c = np.clip(np.round(C.reshape(-1, 3) * 255), 0, 255).astype(np.uint8); c = np.concatenate([c, np.full((len(c), 1), 255, np.uint8)], 1)
            key = np.concatenate([np.round(v * 1e5), np.round(n * 200), np.round(u * 4096), c], 1).astype(np.int64)
            _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True); inv = inv.reshape(-1).astype(np.uint32)
            if mat not in mats: mats[mat] = len(js["materials"]); js["materials"].append(dict(name=mat))
            pj.append(dict(attributes=dict(POSITION=acc(v[first], 5126, "VEC3", 34962, mm=True), NORMAL=acc(n[first], 5126, "VEC3", 34962), TEXCOORD_0=acc(u[first], 5126, "VEC2", 34962), COLOR_0=acc(c[first], 5121, "VEC4", 34962, norm=True)),
                           indices=acc(inv, 5125, "SCALAR", 34963), material=mats[mat]))
            total[f"{name}/{mat}"] = len(V)
        js["meshes"].append(dict(name=name, primitives=pj)); js["nodes"].append(dict(name=name, mesh=len(js["meshes"]) - 1, translation=[float(tr[0]), float(tr[2]), -float(tr[1])])); js["scenes"][0]["nodes"].append(len(js["nodes"]) - 1)
    while len(buf) % 4: buf.append(0)
    js["buffers"].append(dict(byteLength=len(buf))); j = json.dumps(js).encode(); j += b" " * (-len(j) % 4)
    with open(path, "wb") as f: f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(j) + len(buf)) + struct.pack("<II", len(j), 0x4E4F534A) + j + struct.pack("<II", len(buf), 0x004E4942) + buf)
    log("wrote", os.path.basename(path), len(buf) // 1024, "KB", total)
    return total

def const(V, *c): return np.broadcast_to(np.array(c, float), V.shape[:2] + (len(c),)).copy()

def plate_text(tier):
    """our own rear nameplate lettering, as geometry (no texture needed)"""
    cu = bpy.data.curves.new("t", "FONT"); cu.body = "DRIVE ODYSSEY"; cu.size = .046; cu.align_x = "CENTER"; cu.align_y = "CENTER"; cu.space_character = 1.35; cu.resolution_u = 2 if tier == "high" else 1; cu.offset = .0004
    ob = bpy.data.objects.new("t", cu); bpy.context.scene.collection.objects.link(ob); me = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh(); me.calc_loop_triangles()
    co = np.array([v.co[:] for v in me.vertices]); t = np.array([t.vertices[:] for t in me.loop_triangles]); bpy.data.objects.remove(ob); return co[t]

# ---------------------------------------------------------------- tiers
def cull_source(parts):
    """drop faces nobody outside can see BEFORE decimating, so the triangle budget goes to visible surfaces"""
    solid = bvh_of([p["src"][0] for p in parts if p["group"] not in ("glass", "steer")]); full = bvh_of([p["src"][0] for p in parts if p["group"] != "steer"]); n0 = n1 = 0
    for p in parts:
        g = p["group"].split(":")[0]
        if g in ("light", "steer") or p["name"].endswith("Wipers"): p["ext"] = p["src"]; continue
        V, N = p["src"]; k = visible_outside(V, N, full if g == "glass" else solid); p["ext"] = (V[k], N[k]); p["hidden"] = (V[~k], N[~k]); n0 += len(V); n1 += k.sum()
    log("visible from outside", n1, "of", n0)

def reduce_parts(parts, tier):
    out = []
    for p in parts:
        if not len(p["ext"][0]): continue
        g = p["group"].split(":")[0]; r = RATIO[tier]["wipers" if p["name"].endswith("Wipers") else g]
        if r <= 0: continue
        n = len(p["ext"][0])
        if n < 200 or "Handle" in p["name"]: r = max(r, min(1., (60 if n < 200 else 170) / n))
        V, N = decimate(p["ext"], min(1., r), (.2 if tier == "low" else HOLD) if g in ("paint", "accent") else 0.); out.append(dict(p, V=V, N=N))
    return out

def light_uv(p):
    """u along each lamp (0 = inboard, 1 = outboard), v across it (0 bottom, 1 top)"""
    V = p["V"]; U = np.zeros(V.shape[:2] + (2,)); src = p["src"][0]
    for s in (-1, 1):
        m = np.sign(V[..., 0].mean(1)) == s; ms = np.sign(src[..., 0].mean(1)) == s; pts = src[ms].reshape(-1, 3); x = np.abs(pts[:, 0]); lo, hi = x.min(), x.max(); u = (x - lo) / (hi - lo)
        ax = 2 if p["mat"] == "Headlight" else 1; bins = np.linspace(0, 1, 13); zc = pts[:, ax]; cen = (bins[1:] + bins[:-1]) / 2; lo_z, hi_z, cc = [], [], []
        for a, b, c in zip(bins[:-1], bins[1:], cen):
            q = (u >= a - .03) & (u <= b + .03)
            if q.sum() >= 2 : lo_z.append(zc[q].min()); hi_z.append(zc[q].max()); cc.append(c)
        uu = (np.abs(V[m][..., 0]) - lo) / (hi - lo); a = np.interp(uu, cc, lo_z); b = np.interp(uu, cc, hi_z)
        U[m, :, 0] = uu; U[m, :, 1] = np.clip((V[m][..., ax] - a) / np.maximum(b - a, .002), 0, 1)
    return U

def near_bvh(ps, name):
    """everything but this part (its neighbours across the shut lines)"""
    return bvh_of([q["V"] for q in ps if q["name"] != name and q["group"] in ("paint", "accent", "trim", "glass")])

def tube(c, r, l, seg):
    """exhaust tip pointing backwards (-Y): outer skin, rolled lip, dark bore"""
    pr = [(0, r, 0, 1, 0), (l, r, .3, 1, 0), (l + .004, r - .003, 1, 0, 0), (l, r - .006, .3, -1, 0), (l * .4, r - .007, 0, -1, 0)]; V, N, _ = lathe(pr, seg); W, M, _ = lathe([(l * .4, 1e-4, 1, 0, 0), (l * .4, r - .007, 1, 0, 0)], seg)
    f = lambda A: np.stack([A[..., 1], -A[..., 0], A[..., 2]], -1); return f(V) + c, f(N), f(W) + c, f(M)

def box(p, w, h):
    """closed strip along the polyline p (points, with up vectors in h); w = half width"""
    p = np.array(p, float); V, N = [], []
    for a, b, ha, hb in zip(p[:-1], p[1:], h[:-1], h[1:]):
        d = (b - a) / np.linalg.norm(b - a); s = np.cross(d, ha); s = s / np.linalg.norm(s) * w; A = [a - s, a + s, a + s * .4 + ha, a - s * .4 + ha]; B = [b - s, b + s, b + s * .4 + hb, b - s * .4 + hb]; c = (a + b + ha * .8 + hb * .8) / 2 - ha * .0
        for i in range(4):
            q = [A[i], A[(i + 1) % 4], B[(i + 1) % 4], B[i]]; n = np.cross(q[1] - q[0], q[3] - q[0]); n /= max(np.linalg.norm(n), 1e-9)
            if n @ (np.mean(q, 0) - (a + b) / 2 - (ha + hb) / 4) < 0: n = -n; q = q[::-1]
            for t in ((0, 1, 2), (0, 2, 3)): V.append([q[j] for j in t]); N.append([n] * 3)
    return np.array(V), np.array(N)

def wiper(parts, tier):
    """one clean arm and blade parked along the base of the windscreen (the source one is a 24k tangle)"""
    glass = bvh_of([p["src"][0] for p in parts if re.search(r"BodyWindshield$", p["name"])]); out = []
    def foot(x, up):            # lowest outer glass point at this x, then `up` metres further up the glass
        ys = [y for y in np.arange(1.9, .9, -.004) if glass.ray_cast((x, y, 2.), (0, 0, -1), 2.)[0] is not None]
        if not ys: return None
        h = glass.ray_cast((x, ys[0] - up, 2.), (0, 0, -1), 2.); n = np.array(h[1]); n = n if n[2] > 0 else -n; return np.array(h[0]), n
    k = 14 if tier == "high" else 9 if tier == "medium" else 6
    b = [foot(x, .045) for x in np.linspace(-.50, .40, k)]; b = [q for q in b if q]; pts = [q[0] + q[1] * .002 for q in b]; up = [q[1] * .013 for q in b]; up[0] = up[0] * .3; up[-1] = up[-1] * .3; out.append(box(pts, .0035, up))
    a = [foot(x, u) for x, u in zip(np.linspace(-.34, -.03, max(k // 2, 4)), np.linspace(.004, .045, max(k // 2, 4)))]; a = [q for q in a if q]; out.append(box([q[0] + q[1] * .014 for q in a], .008, [q[1] * .010 for q in a]))
    return [np.concatenate(x) for x in zip(*out)]

def build_tier(tier, parts, wheel, dims):
    ps = reduce_parts(parts, tier); log(tier, "decimated", sum(len(p["V"]) for p in ps))
    solid = bvh_of([p["V"] for p in ps if p["group"] not in ("glass", "steer")]); full = bvh_of([p["V"] for p in ps if p["group"] != "steer"])
    groups = {}; culled = []
    for p in ps:
        g = p["group"].split(":")[0]; V, N = p["V"], p["N"]
        U = light_uv(p) if g == "light" else None
        if "hidden" in p and g in ("trim", "paint", "accent"): culled.append((*p["hidden"], p["pal"] or "plastic"))
        dist = dict(paint=.16, accent=.22, trim=.25, glass=.1, light=.05, interior=.55, steer=.3)[g]
        a = ao(V, N, solid, dist, 28 if tier != "low" else 20)
        if g in ("paint", "accent"):
            a = np.maximum(a, a.max(1, keepdims=True) * .62)     # a dark corner must not bleed across an open panel
            # folded panel edges inside a shut line are thinner than a pixel: black, or they sparkle
            e = np.linalg.norm(np.roll(V, -1, 1) - V, axis=2); alt = np.linalg.norm(np.cross(V[:, 1] - V[:, 0], V[:, 2] - V[:, 0]), axis=1) / np.maximum(e.max(1), 1e-9)
            others = near_bvh(ps, p["name"]); cand = np.flatnonzero(alt < .010)
            f = np.cross(V[:, 1] - V[:, 0], V[:, 2] - V[:, 0]); f /= np.maximum(np.linalg.norm(f, axis=1, keepdims=True), 1e-12); face = np.flatnonzero(alt >= .010); fb = bvh_of([V[face]]) if len(face) else None
            for i in cand:
                j = fb.find_nearest(V[i].mean(0).tolist())[2] if fb else None
                if j is not None and f[i] @ f[face[j]] < .72 and all(others.find_nearest(v.tolist(), .014)[0] is not None for v in V[i]): a[i] = 0.
        chan = {"Headlight": 0., "Brakelight": .5, "Signallight": 1.}.get(p["mat"], 0.)
        if U is None: U = const(V, 0., 0.)
        idx = P[p["pal"]] if p["pal"] else 0
        if g in ("trim", "interior", "steer"): U[..., 0] = idx + .5
        if g == "accent" and tier == "low": g = "trim"; U[..., 0] = P["carbon"] + .5
        C = np.stack([a, np.full(a.shape, chan), np.zeros(a.shape)], -1)
        groups.setdefault(g, []).append((V, N, U, C))
    wv, wn = wiper(parts, tier); groups["trim"].append((wv, wn, const(wv, P["rubber"] + .5, 0), const(wv, .9, 0, 0)))
    rear = lambda x, z: full.ray_cast((x, -4., z), (0, 1, 0), 5.)[0]
    for x in (-.40, -.29, .29, .40):       # exhausts
        h = rear(x, EXH_Z); tv, tn, bv_, bn = tube(np.array([x, h.y + .03, EXH_Z]), .046, .062, dict(high=28, medium=18, low=12)[tier]); groups["trim"] += [(tv, tn, const(tv, P["alu"] + .5, 0), const(tv, .9, 0, 0)), (bv_, bn, const(bv_, P["mat"] + .5, 0), const(bv_, .1, 0, 0))]
    for x in (-.16, -.08, 0., .08, .16):    # diffuser blades
        zs = [.115, .15, .19, .225]; q = [rear(x, z) for z in zs]
        if any(v is None for v in q): log("no fin at", x); continue
        dep = [.075, .070, .050, .012]; fv, fnn = box([np.array([x, v.y + .01, z]) for v, z in zip(q, zs)], .0045, [np.array([0, -d - .01, 0]) for d in dep]); groups["trim"].append((fv, fnn, const(fv, P["plastic"] + .5, 0), const(fv, .8, 0, 0)))
    if True:        # dark arch liners: the source is open to the sky above the tyres
        for h in ("hub_f", "hub_r"):
            for s in (-1, 1):
                c = np.array(dims[h]) * (s, 1, 1); a = np.radians(np.linspace(-12, 192, 17)); L = LINER_R; x0, x1 = s * (abs(c[0]) - .30), s * (abs(c[0]) + .06); T, M = [], []
                pt = lambda x, k, q=1.: (x, c[1] + L * q * math.cos(a[k]), c[2] + L * q * math.sin(a[k]))
                for k in range(16):
                    n0, n1 = (0, -math.cos(a[k]), -math.sin(a[k])), (0, -math.cos(a[k + 1]), -math.sin(a[k + 1])); T += [[pt(x0, k), pt(x1, k), pt(x1, k + 1)], [pt(x0, k), pt(x1, k + 1), pt(x0, k + 1)]]; M += [[n0, n0, n1], [n0, n1, n1]]
                    T.append([(x0, c[1], c[2]), pt(x0, k), pt(x0, k + 1)]); M.append([(s, 0, 0)] * 3)
                T, M = np.array(T), np.array(M, float); f = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]); fl = (f * M.mean(1)).sum(1) < 0
                for A in (T, M): A[fl] = A[fl][:, ::-1]
                groups["trim"].append((T, M, const(T, P["mat"] + .5, 0), const(T, .22, 0, 0)))
    # rear calipers do not steer: part of the trim
    for s in (-1, 1):
        V, N = build_caliper(tier, wheel, True); h = np.array(dims["hub_r"]) * (s, 1, 1)
        if s > 0: V, N = V * (-1, 1, 1), N * (-1, 1, 1); V, N = V[:, ::-1], N[:, ::-1]
        U = const(V, P["caliper"] + .5, 0); groups["trim"].append((V + h, N, U, const(V, .75, 0, 0)))
    if tier != "low":
        t = plate_text(tier); ys = PLATE; V = np.stack([t[..., 0], np.full(t.shape[:2], 0.), t[..., 1] + ys[2]], -1)
        # project onto the rear bumper
        for i in range(len(V)):
            for k in range(3):
                h = full.ray_cast((V[i, k, 0], -4., V[i, k, 2]), (0, 1, 0), 5.); V[i, k, 1] = h[0].y - .0025 if h[0] else -2.
        fn = np.cross(V[:, 1] - V[:, 0], V[:, 2] - V[:, 0]);
        if fn[:, 1].mean() > 0: V = V[:, ::-1]
        groups["trim"].append((V, const(V, 0., -1., 0.), const(V, P["text"] + .5, 0), const(V, 1, 0, 0)))
    piv = np.array(dims["steer_pivot"]); cat = lambda L: [np.concatenate([l[i] for l in L]) for i in range(4)]
    prims = [(m, *cat(groups[m])) for m in ("paint", "accent", "trim", "light", "glass") if m in groups]
    st = cat(groups["steer"]); st[0] = st[0] - piv
    w = build_wheel(tier, wheel); cv, cn = build_caliper(tier, wheel, False); cb = bvh_of([cv])
    cal = ("trim", cv, cn, const(cv, P["caliper"] + .5, 0), np.stack([ao(cv, cn, cb, .06, 20) * .85, np.zeros(cv.shape[:2]), np.zeros(cv.shape[:2])], -1))
    z = np.zeros(3)
    tot = write_glb(f"{OUT}/car_{tier}.glb", [("Body", z, prims), ("Interior", z, [("interior", *cat(groups["interior"]))]), ("Steering", piv, [("interior", *st)]), ("Wheel", z, [("wheel", *w)]), ("CaliperL", z, [cal])])
    n = sum(v for k, v in tot.items() if not k.startswith(("Wheel", "Cal"))) + 4 * sum(v for k, v in tot.items() if k.startswith("Wheel")) + 2 * sum(v for k, v in tot.items() if k.startswith("Cal"))
    log("TOTAL", tier, n); return ps, culled, tot

HOLD = .8
EXH_Z = .205
LINER_R = .428
PLATE = (0, 0, .315)

def build_cockpit(parts, dims, high_ps, culled, wheel):
    """interior as seen from the driver's eye, at source detail; plus trim faces the exterior mesh dropped"""
    eye = np.array(EYE); rng = np.random.default_rng(3); eyes = [eye] + [eye + rng.uniform(-1, 1, 3) * (.12, .12, .05) for _ in range(9)]
    S = []
    for p in parts:
        if p["group"] != "interior" or p["mat"] == "Dashboard": continue
        n = len(p["src"][0]); V, N = p["src"]; S.append((V, N, p["pal"]))
    for p in parts:
        if p["mat"] == "Dashboard": dash = p
        if re.search(r"BodyPillars|RoofPanel|RearPanelsColor1|Door[LR]Color1", p["name"]):      # inside of the outer skin, closes slits round the pillars
            V, N = decimate(p["ext"], .3); S.append((V[:, ::-1] - N[:, ::-1] * .004, -N[:, ::-1], "mat"))
    S += [(V, N, pal) for V, N, pal in culled]; S.append((dash["src"][0], dash["src"][1], "plastic"))
    occ = bvh_of([s[0] for s in S] + [p["V"] for p in high_ps if p["group"] in ("trim", "paint", "accent")]); L = []; D = []
    for V, N, pal in S:
        fn = np.cross(V[:, 1] - V[:, 0], V[:, 2] - V[:, 0]); fn /= np.maximum(np.linalg.norm(fn, axis=1, keepdims=True), 1e-12); keep = np.zeros(len(V), bool); c = V.mean(1)
        for i in range(len(V)):
            for e in eyes:
                if (e - c[i]) @ fn[i] <= 0: continue
                for q in (c[i], c[i] * .25 + V[i, 0] * .75, c[i] * .25 + V[i, 1] * .75, c[i] * .25 + V[i, 2] * .75):
                    q = q + fn[i] * .001; d = e - q; l = np.linalg.norm(d)
                    if occ.ray_cast(q.tolist(), (d / l).tolist(), l)[0] is None: keep[i] = True; break
                if keep[i]: break
        V, N = V[keep], N[keep]
        if not len(V): continue
        a = ao(V, N, occ, .5, 40); L.append((V, N, const(V, P[pal] + .5, 0), np.stack([a, a * 0, a * 0], -1)))
    # dark box behind the dashboard and doors: nothing outside may show through panel seams
    lo, hi = np.array([-.93, -.9, .10]), np.array([.93, 1.72, .80]); q = lambda a, b, c: np.array([(hi if s else lo)[i] for i, s in enumerate((a, b, c))])
    for f, n in (([(0, 1, 0), (1, 1, 0), (1, 1, 1), (0, 1, 1)], (0, -1, 0)), ([(0, 0, 0), (0, 1, 0), (0, 1, 1), (0, 0, 1)], (1, 0, 0)), ([(1, 0, 0), (1, 1, 0), (1, 1, 1), (1, 0, 1)], (-1, 0, 0)), ([(0, 0, 0), (1, 0, 0), (1, 1, 0), (0, 1, 0)], (0, 0, 1))):
        c = [q(*x) for x in f]; V = np.array([[c[0], c[1], c[2]], [c[0], c[2], c[3]]]); fl = np.cross(V[0, 1] - V[0, 0], V[0, 2] - V[0, 0]) @ np.array(n) < 0
        if fl: V = V[:, ::-1]
        L.append((V, const(V, *n), const(V, P["mat"] + .5, 0), const(V, .15, 0, 0)))
    for s in (-1, 1):       # corner where dash, pillar and screen seal meet
        c = [np.array([s * x, y, z]) for x, y, z in ((.90, .95, .78), (.90, 1.5, .78), (.90, 1.5, .860), (.90, .95, .860))]; V = np.array([[c[0], c[1], c[2]], [c[0], c[2], c[3]]])
        if np.cross(V[0, 1] - V[0, 0], V[0, 2] - V[0, 0])[0] * s > 0: V = V[:, ::-1]
        L.append((V, const(V, -s, 0., 0.), const(V, P["mat"] + .5, 0), const(V, .15, 0, 0)))
    cat = lambda L: [np.concatenate([l[i] for l in L]) for i in range(4)]
    # display: a clean quad lying on the instrument face
    V, N = dash["src"]; fn = N.mean(1); b = np.array(dims["steer_axis"]); facing = fn @ np.array([0, -1., 0.3]); ctr = V[facing > .8].reshape(-1, 3)
    if not len(ctr): ctr = V[facing > .5].reshape(-1, 3)
    log("display face pts", len(ctr), ctr.min(0), ctr.max(0), "n", fn[facing > .8].mean(0) if (facing > .8).any() else None)
    S = [p for p in parts if p["group"] == "steer"]; st = []
    for p in S:
        V, N = p["src"]; st.append((V, N, P[p["pal"]]))
    sb = bvh_of([s[0] for s in st]); piv = np.array(dims["steer_pivot"])
    st = [(V - piv, N, const(V, i + .5, 0), np.stack([ao(V, N, sb, .1, 32)] + [np.zeros(V.shape[:2])] * 2, -1)) for V, N, i in st]
    c = cat(L)
    write_glb(f"{OUT}/car_cockpit.glb", [("Cockpit", np.zeros(3), [("interior", *c), ("display", *display_quad(dash))]), ("SteeringHi", piv, [("interior", *cat(st))])])

def display_quad(dash):
    V, N = dash["src"]; fn = np.cross(V[:, 1] - V[:, 0], V[:, 2] - V[:, 0]); ar = np.linalg.norm(fn, axis=1) / 2; fn /= np.maximum(2 * ar[:, None], 1e-12)
    # the largest group of coplanar faces looking back at the driver is the screen
    best = max(range(len(V)), key=lambda i: ar[(fn @ fn[i] > .995) & (np.abs((V.mean(1) - V[i].mean(0)) @ fn[i]) < .003)].sum() if fn[i][1] < -.5 else 0)
    n = fn[best]; m = (fn @ n > .995) & (np.abs((V.mean(1) - V[best].mean(0)) @ n) < .003); p = V[m].reshape(-1, 3); right = np.array([1., 0, 0]); up = np.cross(right, n) * -1; up = up / np.linalg.norm(up)
    if up[2] < 0: up = -up
    c = p.mean(0); x, y = (p - c) @ right, (p - c) @ up; o = c + n * .0012; q = lambda a, b: o + right * a + up * b
    log("display size", x.max() - x.min(), y.max() - y.min(), "n", n, "c", c)
    T = [(.012, .0), (.988, .0), (.84, 1), (.16, 1)]; Q = [q(x.min() + a * np.ptp(x), y.min() + b * np.ptp(y)) for a, b in T]      # trapezoid, like the bezel
    V2 = np.array([[Q[0], Q[1], Q[2]], [Q[0], Q[2], Q[3]]]); U2 = np.array([[T[0], T[1], T[2]], [T[0], T[2], T[3]]], float)
    f = np.cross(V2[0, 1] - V2[0, 0], V2[0, 2] - V2[0, 0])
    if f @ n < 0: V2, U2 = V2[:, ::-1], U2[:, ::-1]
    return V2, const(V2, *n), U2, const(V2, 1, 0, 0)

EYE = (0., .30, .975)

def build_shadow(parts, wheel, dims):
    """shadow-caster proxy (shrunk, so it never self-shadows the paint) and the baked contact shadow under the car"""
    src = [p for p in parts if p["group"] in ("paint", "accent", "glass") or p["name"].startswith(("BodyUnderside",))]
    out = []
    for p in src:
        V, N = decimate(p["src"], .06); out.append((V, N))
    L = []; V, N = remesh(np.concatenate([p["src"][0] for p in src if "Mirror" not in p["name"]]), .035, 2600)
    L.append((V - N * .035, N, const(V, 0, 0), const(V, 1, 1, 1)))
    for p in src:
        if "MirrorColor2" in p["name"]: V, N = decimate(p["src"], .06); L.append((V - N * .006, N, const(V, 0, 0), const(V, 1, 1, 1)))
    hubs = [np.array(dims[h]) * (s, 1, 1) for h in ("hub_f", "hub_r") for s in (-1, 1)]; hw = TYRE_W / 2 - .02; ty = []
    for h in hubs:
        V, N, U = lathe([(-hw, 1e-4, -1, 0, 0), (-hw, TYRE_R - .015, -1, 0, 0), (-hw, TYRE_R - .015, 0, 1, 0), (hw, TYRE_R - .015, 0, 1, 0), (hw, TYRE_R - .015, 1, 0, 0), (hw, 1e-4, 1, 0, 0)], 16)
        hh = h.copy(); hh[2] = TYRE_R; ty.append(V + hh); L.append((V + hh, N, const(V, 0, 0), const(V, 1, 1, 1)))
    write_glb(f"{OUT}/car_shadow.glb", [("ShadowProxy", np.zeros(3), [("shadow", *[np.concatenate([l[i] for l in L]) for i in range(4)])])])
    occ = bvh_of([v for v, _ in out] + ty); W, H = 96, 192; sx, sy = 3.2, 6.2; img = np.zeros((H, W)); D = hemi(72)
    for j in range(H):
        for i in range(W // 2, W):
            o = ((i + .5) / W * sx - sx / 2, (j + .5) / H * sy - sy / 2, .002); s = 0
            for d in D:
                if occ.ray_cast(o, d.tolist(), 6.)[0] is not None: s += 1
            img[j, i] = img[j, W - 1 - i] = s / len(D)
    e = np.minimum.outer(np.minimum(np.arange(H), np.arange(H)[::-1]) / H, np.ones(W)); f = np.minimum(np.arange(W), np.arange(W)[::-1]) / W
    img = np.clip(img - .03, 0, 1) * np.clip(np.minimum(e * 9, np.broadcast_to(f, img.shape) * 7), 0, 1)
    save_png(f"{OUT}/tex_contact.png", np.repeat(img[..., None], 3, 2))      # row 0 = rear of the car
    log("contact shadow max", img.max())

def save_png(path, a):
    """a: [h,w,3] 0..1, row 0 at the image bottom, stored without colour management"""
    h, w, _ = a.shape; im = bpy.data.images.new("x", w, h, alpha=False, float_buffer=False); im.colorspace_settings.name = "Non-Color"
    im.pixels.foreach_set(np.concatenate([np.clip(a, 0, 1), np.ones((h, w, 1))], 2).astype(np.float32).ravel()); im.filepath_raw = path; im.file_format = "PNG"; im.save()

def tyre_map():
    """our own tread and sidewall. RG = tangent-space normal, B = cavity (1 = raised). Height is in millimetres."""
    W, H = 2048, 512; tv = int(H * TREAD_V); u, v = np.meshgrid((np.arange(W) + .5) / W, (np.arange(tv) + .5) / tv); mmx = 2 * math.pi * TYRE_R / 6 * 1000 / W; mmy = TYRE_W * 1000 / tv
    ss = lambda e0, e1, x: np.clip((x - e0) / (e1 - e0), 0, 1) ** 2 * (3 - 2 * np.clip((x - e0) / (e1 - e0), 0, 1)); h = np.full((tv, W), 6.)
    x = (v - .5) * TYRE_W * 1000; ax = np.abs(x); L = W * mmx
    def groove(d, w, depth): return depth * (1 - ss(w * .5 - .6, w * .5 + .6, np.abs(d)))
    cut = np.zeros_like(h)
    for c in (0., 34.): cut = np.maximum(cut, groove(ax - c, 9 if c else 8, 6))
    y = u * L; wrap = lambda q, per: (q + per / 2) % per - per / 2
    per = L / 12; cut = np.maximum(cut, groove(wrap(y - ax * .75, per), 5, 5.5) * ss(38, 42, ax)); cut = np.maximum(cut, groove(wrap(y - ax * .9 + per * .4, per), 3.2, 4.5) * ss(4, 8, ax) * (1 - ss(24, 28, ax)))
    cut = np.maximum(cut, groove(wrap(y - ax * .75 + per * .5, per), 1.4, 2.5) * ss(46, 52, ax) * (1 - ss(100, 108, ax))); tread = h - cut
    sh = H - tv; v2 = np.linspace(0, 1, sh)[:, None] * np.ones((1, W)); side = np.zeros((sh, W)); smm = (TYRE_R - .010 - RIM_R + .004) * 1000; r = v2 * smm; SL = math.pi * (TYRE_R - .04) * 1000; y2 = (np.arange(W) + .5) / W * SL
    ridge = lambda c, w, a: a * (1 - ss(w * .5 - .4, w * .5 + .4, np.abs(r - c)))
    side += ridge(6, 2.2, 1.) + ridge(12, 1.2, .5) + ridge(56, 1.6, .7) + ridge(61, 1.2, .5) + ridge(68, 4, .8)
    band = ss(17, 18, r) * (1 - ss(20, 21, r)); side += band * .35 * (np.sin(y2 / 1.3)[None] > 0)
    for t, cx, size, rr in (("DRIVE ODYSSEY", .27, 21, 38), ("SPORT  255/35 ZR 20", .75, 12.5, 38)):
        cu = bpy.data.curves.new("t", "FONT"); cu.body = t; cu.size = size * 1.35; cu.align_x = "CENTER"; cu.align_y = "CENTER"; cu.space_character = 1.15; cu.resolution_u = 3; ob = bpy.data.objects.new("t", cu); bpy.context.scene.collection.objects.link(ob)
        me = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh(); me.calc_loop_triangles(); co = np.array([p.co[:2] for p in me.vertices]); ext = co[:, 0].max() - co[:, 0].min(); mask = np.zeros((sh, W))
        for tr in me.loop_triangles:
            a, b, c = [co[i] for i in tr.vertices]; px = lambda p: (np.array([p[0] + cx * SL, p[1] + rr]) / (SL / W, smm / sh)); a, b, c = px(a), px(b), px(c); lo = np.floor(np.minimum(np.minimum(a, b), c)).astype(int); hi = np.ceil(np.maximum(np.maximum(a, b), c)).astype(int) + 1
            lo = np.maximum(lo, 0); hi = np.minimum(hi, (W, sh)); gx, gy = np.meshgrid(np.arange(lo[0], hi[0]) + .5, np.arange(lo[1], hi[1]) + .5)
            e = lambda p, q: (q[0] - p[0]) * (gy - p[1]) - (q[1] - p[1]) * (gx - p[0]); s1, s2, s3 = e(a, b), e(b, c), e(c, a); ins = ((s1 >= 0) & (s2 >= 0) & (s3 >= 0)) | ((s1 <= 0) & (s2 <= 0) & (s3 <= 0)); mask[lo[1]:hi[1], lo[0]:hi[0]] = np.maximum(mask[lo[1]:hi[1], lo[0]:hi[0]], ins)
        bpy.data.objects.remove(ob); side += mask * 1.1; log("tyre text", t, "mm wide", ext)
    def nrm(hh, mx, my):
        hh = (hh + np.roll(hh, 1, 1) + np.roll(hh, -1, 1)) / 3; gx = (np.roll(hh, -1, 1) - np.roll(hh, 1, 1)) / (2 * mx); gy = np.gradient(hh, my, axis=0); l = np.sqrt(gx ** 2 + gy ** 2 + 1); return -gx / l * .5 + .5, -gy / l * .5 + .5
    a = np.zeros((H, W, 3)); a[:tv, :, 0], a[:tv, :, 1] = nrm(tread, mmx, mmy); a[:tv, :, 2] = tread / 6; a[tv:, :, 0], a[tv:, :, 1] = nrm(side, SL / W, smm / sh); a[tv:, :, 2] = .55 + np.clip(side, 0, 1.1) * .4
    save_png(f"{OUT}/tex_tyre.png", a)

def main():
    parts, wheel, dims = load()
    log("parts", len(parts), "tris", sum(len(p["src"][0]) for p in parts), "wheel", {k: len(v[0]) for k, v in wheel.items()}, {k: tuple(np.round(v, 3)) for k, v in dims.items()})
    want = ARGS[0]
    if want in ("high", "medium", "low", "cockpit", "all"): cull_source(parts)
    allv = np.concatenate([p["src"][0].reshape(-1, 3) for p in parts]); body = np.concatenate([p["src"][0].reshape(-1, 3) for p in parts if p["group"] in ("paint", "accent") and "Mirror" not in p["name"]])
    d = dict(wheelbase=dims["hub_f"].y - dims["hub_r"].y, track_front=2 * dims["hub_f"].x, track_rear=2 * dims["hub_r"].x, radius_front=TYRE_R, radius_rear=TYRE_R, length=float(np.ptp(body[:, 1])), width=float(np.ptp(body[:, 0])), height=float(allv[:, 2].max()),
             tyre_width=TYRE_W, width_mirrors=float(np.ptp(allv[:, 0])), front_overhang_z=-float(body[:, 1].max()), rear_z=-float(body[:, 1].min()), steer_pivot=[dims["steer_pivot"].x, dims["steer_pivot"].z, -dims["steer_pivot"].y], steer_axis=[dims["steer_axis"].x, dims["steer_axis"].z, -dims["steer_axis"].y], eye=[EYE[0], EYE[2], -EYE[1]])
    json.dump({k: ([round(float(x), 4) for x in v] if isinstance(v, list) else round(float(v), 4)) for k, v in d.items()}, open(f"{OUT}/car_dims.json", "w"), indent=1)
    if want in ("tyre", "aux", "all"): tyre_map()
    if want in ("shadow", "aux", "all"): build_shadow(parts, wheel, dims)
    for t in ("medium", "low"):
        if want in (t, "all"): build_tier(t, parts, wheel, dims)
    if want in ("high", "cockpit", "all"):
        ps, culled, _ = build_tier("high", parts, wheel, dims)
        build_cockpit(parts, dims, ps, culled, wheel)
main()
