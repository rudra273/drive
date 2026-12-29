"""Night City: downtown grid with a diagonal avenue and a circle, old town, flats, warehouses, a park, a river with bridges, a harbour and a ring highway.
Buildings and street furniture are only placement lists here; worlds/city/city_blocks.gd merges the kit pieces per block when the car comes near."""
from ow import *
from owprops import _extrude
KIT = os.path.join(WORLDS, "kit_city"); PC = json.load(open(os.path.join(KIT, "kit.json")))["pieces"]
w = World("city", seed=12); w.fixed_places = True; rs = np.random.RandomState(77)
w.road_class("avenue", hw=7.0, walk=4.6, r=9.); w.road_class("street", hw=4.8, walk=3.6, r=7.5)
w.road_class("ring", hw=7.6, walk=0., sh=2.4, r=13., grade=.06, l=60., vd=28., bmax=.04, surface=0, centre='double', edge=1, lanes=2, look=0, rank=5)
w.road_class("circle", hw=5.6, walk=4.2, r=9., grade=.05, centre='none', lanes=1, rank=4)
# ------------------------------------------------------------------ 1. streets. Columns B .. K from west to east, rows 2 .. 9 from north to south
CX = dict(B=-660, C=-486, D=-322, E=-172, F=-20, G=132, H=286, I=450, J=612, K=784); RZ = {2: -716, 3: -556, 4: -400, 5: -248, 6: -96, 7: 60, 8: 304, 9: 462}
JIT = dict(B3=(8, 6), C2=(-6, 8), C3=(5, -9), D3=(-7, 5), D2=(4, -8), E2=(5, 6), E3=(-4, -7), G2=(6, -5), G3=(7, 8), H3=(-5, -4), H2=(4, 9), J2=(9, -6), J3=(-8, 7), K2=(-8, 6), K3=(9, -5), E5=(-5, 4), E6=(6, -6), D5=(-6, -5), D6=(4, 6), G5=(0, 0), H6=(0, 0), H5=(8, -6), J5=(-7, 6), J6=(9, -8), K5=(7, 9), K6=(-9, 4), B8=(0, 6), C8=(8, -5), C9=(-9, 6), D8=(-5, 4), D9=(6, -8), E8=(4, -6), E9=(-7, 5), G8=(6, 5), G9=(-7, -6), H9=(0, 7), J8=(-9, -4), J9=(8, 6), K8=(4, 5), K9=(-6, -8))
def P(n): j = JIT.get(n, (0, 0)); return CX[n[0]] + j[0], RZ[int(n[1:])] + j[1]
CIR = np.array([-20., -400.]); CR = 64.
def nd(n):
    if n not in w.net.nodes: w.node(n, *P(n), r=6.5 if n in ("G5", "H6") else None)      # the diagonal meets the grid at 45 degrees: tighter corners keep the crossing compact
    return n
def line(names, cls, mids={}, name=None):
    q = names.split()
    for a, b in zip(q[:-1], q[1:]): w.road(nd(a) if a not in w.net.nodes else a, nd(b) if b not in w.net.nodes else b, cls, mids.get(a, ()), **({"name": name} if name else {}))
for n, x, z in (("RN1", -322, -868), ("RN2", -20, -874), ("RN3", 450, -868), ("RW4", -850, -400), ("RW7", -850, 60), ("RW8", -846, 304), ("RS1", -322, 640), ("RS2", -20, 644), ("RS3", 450, 640), ("RE4", 950, -400), ("RE7", 950, 60), ("RE8", 946, 304)): w.node(n, x, z)
for n, a in (("XN", -90), ("XE", 0), ("XD", 45), ("XS", 90), ("XW", 180)): w.node(n, *(CIR + CR * np.array([np.cos(np.radians(a)), np.sin(np.radians(a))])))
def arc(a, b, k): return [tuple(CIR + CR * np.array([np.cos(q), np.sin(q)])) for q in np.radians(np.linspace(a, b, k + 2)[1:-1])]
for a, b, p, q in (("XN", "XE", -90, 0), ("XE", "XD", 0, 45), ("XD", "XS", 45, 90), ("XS", "XW", 90, 180), ("XW", "XN", 180, 270)): w.road(a, b, "circle", arc(p, q, 5 if q - p > 50 else 3), name="Grand Circle", smooth=3.)
line("RN2 F2 F3 XN", "avenue", name="Central Avenue"); line("XS F5 F6 F7 F8 F9 RS2", "avenue", name="Central Avenue")
line("RW4 B4 D4 E4 XW", "avenue", {"B4": [(-500, -404)]}, name="Grand Avenue"); line("XE G4 H4 I4 J4 K4 RE4", "avenue", name="Grand Avenue")
line("RN3 I2 I3 I4 I5 I6 I7 I8 I9 RS3", "avenue", name="East Avenue")
line("RW7 B7 C7 D7 E7 F7 G7 H7 I7 J7 K7 RE7", "avenue", name="Riverside")
line("XD G5 H6 I7", "avenue", name="Diagonal")
line("B2 C2 D2 E2 F2 G2", "street"); line("H2 I2 J2 K2", "street"); line("B3 C3 D3 E3 F3 G3 H3 I3", "street"); line("J3 K3", "street")
line("D5 E5 F5 G5", "street"); line("H5 I5 J5 K5", "street"); line("D6 E6 F6", "street"); line("H6 I6 J6 K6", "street"); line("B6 C6 D6", "street")
line("RW8 B8 C8 D8 E8 F8 G8 I8 J8 K8 RE8", "street", {"G8": [(290, 300)]}); line("B9 C9 D9 E9 F9 G9 I9 J9 K9", "street", {"G9": [(290, 468)]})
line("B2 B3 B4", "street"); line("B4 B5 B6 B7 B8 B9", "street"); line("C2 C3", "street"); line("C6 C7", "street"); line("C8 C9", "street")
line("RN1 D2 D3 D4 D5 D6 D7", "street"); line("D8 D9 RS1", "street"); line("E2 E3 E4 E5 E6 E7", "street"); line("E8 E9", "street")
line("G2 G3 G4 G5 G7", "street"); line("G8 G9", "street"); line("H2 H3 H4 H5 H6 H7", "street"); line("J2 J3 J4 J5 J6 J7", "street"); line("J8 J9", "street"); line("K2 K3 K4 K5 K6 K7", "street"); line("K8 K9", "street")
PM = (-500., -236.); w.node("PM", *PM); line("B5 PM", "street", {"B5": [(-610, -262), (-555, -214)]}, name="Park Drive"); line("PM D5", "street", {"PM": [(-440, -262), (-385, -258)]}, name="Park Drive"); line("PM C6", "street", {"PM": [(-512, -170)]}, name="Park Drive")
R = dict(cls="ring", name="Ring Highway")
line("RW4 RN1", "ring", {"RW4": [(-852, -560), (-850, -690), (-818, -800), (-740, -858), (-600, -870)]}, "Ring Highway"); line("RN1 RN2", "ring", {"RN1": [(-170, -876)]}, "Ring Highway"); line("RN2 RN3", "ring", {"RN2": [(200, -866)]}, "Ring Highway")
line("RN3 RE4", "ring", {"RN3": [(700, -870), (850, -850), (926, -780), (950, -660), (950, -540)]}, "Ring Highway"); line("RE4 RE7", "ring", {"RE4": [(954, -170)]}, "Coast Highway"); line("RE7 RE8", "ring", {}, "Coast Highway")
line("RE8 RS3", "ring", {"RE8": [(946, 430), (925, 540), (850, 620), (720, 642)]}, "Ring Highway"); line("RS3 RS2", "ring", {"RS3": [(220, 646)]}, "Ring Highway"); line("RS2 RS1", "ring", {"RS2": [(-180, 640)]}, "Ring Highway")
line("RS1 RW8", "ring", {"RS1": [(-560, 642), (-740, 628), (-822, 556), (-846, 440)]}, "Ring Highway"); line("RW8 RW7", "ring", {}, "Ring Highway"); line("RW7 RW4", "ring", {"RW7": [(-856, -170)]}, "Ring Highway")
w.exit("north", "RN2", (-20, -978), 0., to="forest", to_exit="east", col=(.66, .64, .60, 1.), verge=(.36, .36, .28)); w.exit("south", "RS2", (-20, 748), 180., to="island", to_exit="north", col=(.66, .64, .60, 1.), verge=(.36, .36, .28)); w.exit("west", "RW4", (-958, -400), 270., to="circuit", to_exit="north", col=(.66, .64, .60, 1.), verge=(.36, .36, .28))
# ------------------------------------------------------------------ 2. ground before roads: a river plain that rises gently to the north and west
SEA = 0.
def base(x, z): return 6.2 + 7.5 * smoothstep(20, -900, z) + 2.5 * smoothstep(-250, -900, x) + 1.2 * smoothstep(330, 700, z) + .5 * noise(x / 330., z / 330., 3)
_corners0 = w.net._corners
def corners(n):
    """sharp arms push all mouths of a crossing far out; the wide corners between the others then use the whole mouth, so a sweeping turn stays on the road"""
    _corners0(n)
    if n['name'] not in ("G5", "H6"): return
    for c in n['corners']:
        a, b, th = c['a'], c['b'], c['th']
        if not np.radians(80) < th < np.radians(170): continue
        ua, ub = a['u'], b['u']; ta, tb = np.linalg.solve(np.stack([ua, -ub], 1), c['Eb'] - c['Ea']); T = min(a['cut'] - ta, b['cut'] - tb) - .4; r = T * np.tan(th / 2); h = 4 / 3 * np.tan((np.pi - th) / 4) * r
        p0 = c['Ea'] + ua * (ta + T); p3 = c['Eb'] + ub * (tb + T); p1 = p0 - ua * h; p2 = p3 - ub * h; t = np.linspace(0, 1, 14)[:, None]
        z = (1 - t) ** 3 * p0 + 3 * (1 - t) ** 2 * t * p1 + 3 * (1 - t) * t * t * p2 + t ** 3 * p3; d = 3 * (1 - t) ** 2 * (p1 - p0) + 6 * (1 - t) * t * (p2 - p1) + 3 * t * t * (p3 - p2)
        z = np.vstack([c['Ea'] + ua * a['cut'], z, c['Eb'] + ub * b['cut']]); d = np.vstack([-ua, d / np.linalg.norm(d, axis=1)[:, None], ub]); no = np.stack([d[:, 1], -d[:, 0]], -1)
        c.update(da=ta + T, db=tb + T, h=h, P=z, nout=no if no[0] @ rgt(ua) > 0 else -no); f = np.r_[0, np.cumsum(np.linalg.norm(np.diff(z, axis=0), axis=1))]; c['f'] = f / f[-1]
w.net._corners = corners
w.solve_roads(base)
X, Z, D = w.X, w.Z, w.Dall
# ------------------------------------------------------------------ 3. river, coast, hills outside the ring
def zc(x): return 183 + 16 * np.sin(np.asarray(x) / 420. + .6)
def water(x, z):      # signed metres, + in the water
    a = 50 - np.abs(z - zc(x)); b = x - 1004 + 10 * np.sin(z / 260.); h = np.clip(.5 + .5 * (b - a) / 60., 0, 1); return a * (1 - h) + b * h + 60. * h * (1 - h)
def ringsd(x, z): qx = np.abs(x - 50) - 780; qz = np.abs(z + 114) - 636; return np.hypot(np.maximum(qx, 0), np.maximum(qz, 0)) + np.minimum(np.maximum(qx, qz), 0) - 120.      # + outside the ring road
WS = water(X, Z); RS = ringsd(X, Z)
def hills(x, z):
    n = fbm(x / 260., z / 260., 4, 21); h = (58 + 46 * n) * smoothstep(50 + 16 * n, 175, ringsd(x, z)) + 34 * smoothstep(200, 520, ringsd(x, z)); return h * smoothstep(-24, -120, water(x, z))
w.H = w.H + .10 + hills(X, Z); w.H = np.where(WS > -5.2, w.H * (1 - smoothstep(-5.2, -1.2, WS)) - 5. * smoothstep(-5.2, -1.2, WS), w.H)
w.bridges(area=WS > -30)
w.carve()
bd, bi, by = stamp_roads(w.net.samples(True)); w.H = np.where((WS > -40) & (bd < w.net.samples(True)[bi, 7] + 1.5) & (w.E > .2) & (np.hypot(X * 0, bd) < w.D - .3), np.minimum(w.H, by - .4), w.H).astype(w.H.dtype); w.H = np.where((WS > -1.3) & (RS < 110), np.minimum(w.H, -5.), w.H)      # carve() rounds the pavement over the end of the open road: keep it under the bridge decks
w.quant()
w.sea(SEA, deep=(.03, .10, .14), shallow=(.06, .16, .17), shader="city_water")
def under(q, t, y, ds, land, R):
    """the same wall below a bridge deck, without a parapet"""
    lo = (ds <= 2.6) & land; i = 0
    while i < len(q):
        if not lo[i]: i += 1; continue
        j = i
        while j < len(q) - 1 and lo[j + 1]: j += 1
        if j > i:
            k = slice(i, j + 1); ry = np.array([R[(np.hypot(R[:, 0] - a, R[:, 2] - b)).argmin(), 1] for a, b in q[k]]); Q = np.c_[q[k, 0], np.minimum(ry, y[k]) - 1.25, q[k, 1]]; z = np.zeros(len(Q)); mb = MB(); _extrude(mb, Q, t[k], z, [(-6., 0.), (0., 0.)], (.42, .41, .40, 1.), uvs=.8, layer=6.); _extrude(mb, Q, t[k], z, [(0., 0.), (0., -7.8)], (.46, .45, .43, 1.), uvs=1.1, layer=5.); w.static('struct', mb, np.floor(Q[len(Q) // 2, [0, 2]] / 512.) * 512. + 256.); w.solid(mb)
        i = j + 1
def quay():
    """granite quay wall with a parapet along the water, a deck behind it that covers the coarse ground edge; open where a road crosses"""
    R = w.net.samples(True); n = 0
    for p, closed in contours(WS, 0., 80.):
        q = resample(smooth_open(resample(p, 3.), 2.5), 1.5); near = np.array([(np.hypot(R[:, 0] - a, R[:, 2] - b) - R[:, 7]).min() for a, b in q]) < 12; keep = near | (np.arange(len(q)) % 4 == 0); keep[-1] = True; q = q[keep]
        t = np.gradient(q, axis=0); t /= np.linalg.norm(t, axis=1)[:, None]; r = rgt(t)
        if water(*(q[4] + r[4] * 6)) < 0: r = -r; q = q[::-1]; t = -t[::-1]; r = rgt(t)
        y = samp(w.H, *(q - r * 10).T); y = smooth_open(y, 1.5) + .03; ds = np.array([(np.hypot(R[:, 0] - a, R[:, 2] - b) - R[:, 7]).min() for a, b in q]); land = (y < 17) & (ringsd(q[:, 0], q[:, 1]) < 110); ok = (ds > .75) & land; under(q, t, y, ds, land, R); i = 0
        while i < len(q):
            if not ok[i]: i += 1; continue
            j = i
            while j < len(q) - 1 and ok[j + 1]: j += 1
            for a in range(i, j, 16):
                k = slice(a, min(a + 16, j) + 1); Q = np.c_[q[k, 0], y[k], q[k, 1]]; z = np.zeros(len(Q))
                if len(Q) < 2: continue
                pr = [(-9., -.35), (-8.2, .0), (-.55, .0), (-.5, .92), (0., .92), (0., -9.)]; mb = MB(); _x = [(.50, .49, .47, 1.), (.62, .60, .57, 1.), (.66, .64, .60, 1.), (.74, .72, .68, 1.), (.46, .45, .43, 1.)]
                for m in range(5): _extrude(mb, Q, t[k], z, pr[m:m + 2], _x[m], uvs=.8 if m < 4 else 1.1, layer=6. if m < 4 else 5.)
                kf = np.unique(np.r_[np.arange(0, len(Q), 3), len(Q) - 1]); mf = MB()      # the distance: a third of the points
                for m in range(5): _extrude(mf, Q[kf], t[k][kf], z[kf], pr[m:m + 2], _x[m], uvs=.8 if m < 4 else 1.1, layer=6. if m < 4 else 5.)
                w.static('struct', mb, np.floor(Q[len(Q) // 2, [0, 2]] / 512.) * 512. + 256., mf); w.solid(mb); n += len(Q)
            i = j + 1
    w.log("quay %.1f km" % (n * 6 / 1000))
quay()
# ------------------------------------------------------------------ 4. what is taken: 1 m raster. 1 road and pavement, 2 keep free, 3 building
RN = 2400; RO = -1200.; occ = np.zeros((RN, RN), np.uint8)
def mark(x, z, v): i = (np.asarray(x) - RO).astype(int); j = (np.asarray(z) - RO).astype(int); k = (i >= 0) & (j >= 0) & (i < RN) & (j < RN); occ[j[k], i[k]] = v
def rd(e): return e.c['hw'] + (e.c['walk'] if e.c['walk'] > 0 else 5.5)
g1 = RO + .5 + np.arange(RN); GX, GZ = np.meshgrid(g1.astype(np.float32), g1.astype(np.float32))
occ[(GZ > 60) & (GZ < 304) & (GX > -1000)] = 2; occ[GX > 855 + 0 * GZ] = 2; occ[np.asarray(water(GX, GZ)) > -40] = 2
def poly_free(pts):
    p = np.array(pts, float); a = p.min(0); b = p.max(0); s = (slice(int(a[1] - RO), int(b[1] - RO)), slice(int(a[0] - RO), int(b[0] - RO))); occ[s] = np.where(poly_sdf(GX[s], GZ[s], p) > 0, 2, occ[s])
PARK = [(-655, -395), (-325, -395), (-325, -100), (-655, -100)]; SQUARE = [(-100, -240), (-28, -240), (-28, -104), (-100, -104)]; LOT = [(300, -238), (365, -238), (365, -172), (300, -172)]; SOUTHGREEN = [(-15, 312), (60, 312), (60, 455), (-15, 455)]
for q in (PARK, SQUARE, LOT, SOUTHGREEN): poly_free(q)
occ[np.hypot(GX - CIR[0], GZ - CIR[1]) < CR] = 2
for e in w.net.edges:
    S = np.arange(0, e.L, .6); L = np.arange(-rd(e), rd(e) + .1, .6); Pp, t, _ = w.net.at(e, S); r = rgt(t); mark(Pp[:, 0, None] + r[:, 0, None] * L, Pp[:, 2, None] + r[:, 1, None] * L, 1)
for n in w.net.nodes.values():
    if n.get('corners') and len(n['arms']) > 1:
        q = np.vstack([c['P'] + c['nout'] * 1.8 for c in n['corners']]) + n['p']; a = q.min(0) - 1; b = q.max(0) + 1; s = (slice(int(a[1] - RO), int(b[1] - RO)), slice(int(a[0] - RO), int(b[0] - RO))); occ[s] = np.where(poly_sdf(GX[s], GZ[s], q) > 0, 1, occ[s])
# ------------------------------------------------------------------ 5. buildings
FP = {k: (v['footprint'][0], v['footprint'][1]) for k, v in PC.items() if v.get('street_sides')}
B = []      # piece, x, z, yaw, sx, sz, front normal
def grid_of(W, Dp, m):  # test points of a footprint, inset by m
    a = np.linspace(-W / 2 + m, W / 2 - m, max(2, int(W / 1.2))); b = np.linspace(-Dp / 2 + m, Dp / 2 - m, max(2, int(Dp / 1.2))); a, b = np.meshgrid(a, b); return a.ravel(), b.ravel()
def world_of(x, z, yaw, a, b): c, s = np.cos(yaw), np.sin(yaw); return x + a * c + b * s, z - a * s + b * c      # Basis(UP, yaw)
def taken(x, z, yaw, W, Dp, m=.8):
    a, b = grid_of(W, Dp, m); p, q = world_of(x, z, yaw, a, b); i = np.clip((p - RO).astype(int), 0, RN - 1); j = np.clip((q - RO).astype(int), 0, RN - 1); return (occ[j, i] > 0).mean()
def build(piece, x, z, yaw, sx=1., sz=1., row=-1):
    W, Dp = FP[piece][0] * sx, FP[piece][1] * sz; a = np.arange(-W / 2, W / 2 + .1, .6); b = np.arange(-Dp / 2, Dp / 2 + .1, .6); a, b = np.meshgrid(a, b); mark(*world_of(x, z, yaw, a.ravel(), b.ravel()), 3); B.append((piece, x, z, yaw, sx, sz, row))
def yaw_to(n): return np.arctan2(-n[0], -n[1])      # front (-Z) looks along n
def district(x, z):
    if x > 230 and z > 280: return 'ware' if x > 470 or z > 440 else 'loft'
    if z > 280: return 'south'
    if np.hypot((x - 70) / 360., (z + 330) / 270.) < 1: return 'core'
    if x < -330: return 'flats'
    if x > 380: return 'old'
    return 'flats' if z < -600 else ('river' if z > -90 else 'mixed')
MIX = dict(core=dict(tower_a=5, tower_b=4, office_mid=4, stone_a=2, stone_b=1.5, garage=.5, apartment_b=1), river=dict(stone_a=3, stone_b=3, office_mid=2, apartment_b=2, brick_b=1, tower_b=1), mixed=dict(stone_a=2, stone_b=2, brick_a=2, brick_b=2, office_mid=1.5, apartment_b=1, shop_row=.5, garage=.4),
    old=dict(brick_a=4, brick_b=3, stone_a=2, stone_b=2, town_house=2.5, shop_row=1.6, apartment_a=.6), flats=dict(apartment_a=4, apartment_b=3.5, town_house=1.6, brick_b=1, stone_b=1, shop_row=.8), south=dict(town_house=3, apartment_a=3, brick_a=2, shop_row=1.4, apartment_b=1.4, stone_b=1), loft=dict(brick_b=3, brick_a=2, warehouse_b=2, shop_row=1, garage=.5), ware=dict(warehouse_a=4, warehouse_b=4, brick_b=.7, garage=.4))
CORNER = dict(core=['tower_a', 'corner', 'tower_a'], old=['corner'], mixed=['corner'], river=['corner', 'tower_a'], flats=['corner'], south=['corner'], loft=['corner'], ware=[])
GAP = .12
build('landmark', CIR[0], CIR[1], np.pi / 2)
for n in w.net.nodes.values():      # street corners first
    if len(n['arms']) < 2 or n['name'][0] == 'X': continue
    for c in n['corners']:
        a, b = c['a'], c['b']; ang = np.degrees(c['th'])
        if a['c']['walk'] <= 0 or b['c']['walk'] <= 0 or not 80 < ang < 100: continue
        ua, ub = a['u'], b['u']; ha = a['hw'] + a['c']['walk'] + GAP; hb = b['hw'] + b['c']['walk'] + GAP; k = np.linalg.solve(np.stack([ua, -ub], 1), -rgt(ub) * hb - rgt(ua) * ha); pt = n['p'] + rgt(ua) * ha + ua * k[0]; ds = district(*pt)
        # the block lies between a and b: right of a, left of b. Fronts look to a (-right of a) and to b (right of b)
        fa, fb = -rgt(ua), rgt(ub); nA = fa if np.dot(np.array([fa[1], -fa[0]]), fb) > 0 else fb      # -X side is left of the front
        for piece in [q for q in rs.permutation(CORNER[ds] or ['x'])] + ['corner']:
            if piece == 'x' or ds == 'ware': break
            W, Dp = FP[piece]; m = (ua + ub) / np.linalg.norm(ua + ub); x, z = pt + ua * W / 2 + ub * Dp / 2; yw = yaw_to(nA)
            if taken(x, z, yw, W, Dp, 1.6) < .02: build(piece, x, z, yw); break
def pick_row(L, mix, last):
    names = list(mix); p = np.array([mix[q] for q in names], float); p /= p.sum(); best = None
    for _ in range(90):
        q = []; s = 0.
        while True:
            c = names[rs.choice(len(names), p=p)]
            if q and c == q[-1] and rs.rand() < .75 and len(names) > 2: continue
            if s + FP[c][0] > L * 1.075: 
                f = [k for k in names if s + FP[k][0] <= L * 1.075]
                if not f: break
                c = f[rs.randint(len(f))]
            q.append(c); s += FP[c][0]
        if not q: return [], 1.
        v = abs(L / s - 1) + .02 * sum(a == b for a, b in zip(q[:-1], q[1:])) + (.04 if q[0] == last else 0)
        if best is None or v < best[0]: best = (v, q, L / s)
    return best[1], best[2]
nrow = 0; gaps = []
order = sorted(w.net.edges, key=lambda e: -e.c['rank'] if e.cls != 'ring' else 9)
for e in order:
    if e.cls == 'circle': continue
    for sd in (1, -1):
        ring = e.cls == 'ring'; o = e.c['hw'] + e.c['walk'] + GAP if not ring else e.c['hw'] + 17.
        S = np.arange(0, e.L, .5); Pp, t, _ = w.net.at(e, S); r = rgt(t) * sd; Q = Pp[:, [0, 2]]
        if ring:
            mid = Q[len(Q) // 2] + r[len(Q) // 2] * 30
            if ringsd(*mid) < 0: continue
        free = np.ones(len(S), bool)
        for d in (1.4, 4., 7.5, 11.): q = Q + r * (o + d); i = np.clip((q[:, 0] - RO).astype(int), 0, RN - 1); j = np.clip((q[:, 1] - RO).astype(int), 0, RN - 1); free &= occ[j, i] == 0
        i = 0; last = ''
        while i < len(S):
            if not free[i]: i += 1; continue
            j = i
            while j < len(S) - 1 and free[j + 1]: j += 1
            # length along the building line, not along the centre line
            F = Q[i:j + 1] + r[i:j + 1] * o; f = np.r_[0, np.cumsum(np.linalg.norm(np.diff(F, axis=0), axis=1))]; L = f[-1] - .2
            if L < 11.6:
                if L > 2.5: gaps.append((F[len(F) // 2], r[(i + j) // 2], L))
                i = j + 1; continue
            m = (F[0] + F[-1]) / 2 + r[(i + j) // 2] * 8; mix = dict(MIX[district(*m)])
            if ring: mix = dict(apartment_a=3, apartment_b=3, brick_b=1, office_mid=.6) if m[1] < 300 or m[0] < 200 else dict(warehouse_a=2, warehouse_b=2, brick_b=.5)
            seq, sc = pick_row(L, mix, last); used = L; sx = np.clip(sc, .9, 1.09); tot = sum(FP[q][0] for q in seq) * sx; slack = max(L - tot, 0); at = f[0] + .1; hole = rs.randint(len(seq)) if seq else 0
            for k, pc in enumerate(seq):
                if k == hole and slack > .3: 
                    if slack > 2.5: gaps.append((np.array([np.interp(at + slack / 2, f, F[:, c]) for c in (0, 1)]), r[i], slack))
                    at += slack
                W = FP[pc][0] * sx; A = np.array([np.interp(at + .02, f, F[:, c]) for c in (0, 1)]); Bb = np.array([np.interp(at + W - .02, f, F[:, c]) for c in (0, 1)]); u = (Bb - A) / max(np.linalg.norm(Bb - A), 1e-6); nr = np.array([-u[1], u[0]]); nr = nr if nr @ r[(i + j) // 2] > 0 else -nr; C = (A + Bb) / 2; bow = max(0., float(((F[(f > at) & (f < at + W)] - C) @ nr).max(initial=0.))); at += W
                if ring and rs.rand() < .22: continue
                sz = 1.
                for sz in (1., .86, .72):
                    Dp = FP[pc][1] * sz; q = C + nr * (Dp / 2 + bow); tk = taken(q[0], q[1], yaw_to(-nr), W, Dp, 1.5)
                    if tk < .02: break
                if tk < (.12 if not ring else .02): build(pc, q[0], q[1], yaw_to(-nr), sx, sz, nrow); last = pc
                else:
                    alt = [n for n in ('town_house', 'shop_row', 'brick_a', 'apartment_a') if abs(FP[n][0] / W - 1) < .35]; 
                    for n in alt:
                        s2 = W / FP[n][0]; Dp = FP[n][1] * .8; q = C + nr * (Dp / 2 + bow)
                        if .8 < s2 < 1.25 and taken(q[0], q[1], yaw_to(-nr), W, Dp, 1.5) < .1: build(n, q[0], q[1], yaw_to(-nr), s2, .8, nrow); break
            nrow += 1; i = j + 1
for _ in range(5000):      # towers behind the street fronts, for the skyline
    x, z = 70 + rs.randn() * 190, -330 + rs.randn() * 150; pc = ['tower_a', 'tower_b', 'tower_a'][rs.randint(3)]; W, Dp = FP[pc]
    if district(x, z) == 'core' and taken(x, z, 0., W + 3, Dp + 3, 0.) == 0: build(pc, x, z, rs.randint(4) * np.pi / 2 if pc == 'tower_a' else 0.)
w.log("%d buildings, %d gaps" % (len(B), len(gaps)), {k: sum(b[0] == k for b in B) for k in FP})
if "map" in sys.argv:
    col = np.array([[.35, .40, .30], [.75, .75, .75], [.45, .55, .35], [.55, .35, .25]]); im = col[occ].copy(); im[np.asarray(water(GX, GZ)) > 0] = (.2, .35, .5)
    for e in w.net.edges: q = e.p - RO; im[np.clip(q[:, 1].astype(int), 0, RN - 1), np.clip(q[:, 0].astype(int), 0, RN - 1)] = (1, 0, 0) if e.cls != 'street' else (.2, .2, .2)
    write_png(sys.argv[1] + "/city_plan.png", im[::2, ::2]); raise SystemExit
# ------------------------------------------------------------------ 6. street furniture
FX = []      # piece, x, y, z, yaw
def put(pc, x, z, n, y=None, dy=0.):
    """front (-Z) looks along n"""
    FX.append((pc, x, (float(w.ground(x, z)) + .02 if y is None else y) + dy, z, float(yaw_to(n)) if np.ndim(n) else n))
UW = (960 / 1024., 704 / 1024.); EXTRA = {}
def orient(m, p, out, col, k=0.):
    p = [np.asarray(q, float) for q in p]; n = np.cross(p[3] - p[0], p[1] - p[0]) if len(p) > 3 else np.cross(p[2] - p[0], p[1] - p[0])
    if np.dot(n, out) < 0: p = p[::-1]; n = -n
    m.add(p, n / max(np.linalg.norm(n), 1e-9), UW, [0, 1, 2, 0, 2, 3] if len(p) > 3 else [0, 1, 2], tuple(col) + (1.,), (k, 0))
PAINT, GLASS = 8., 7.      # street.gdshader: car paint and car glass, both mirror the sky. Paint is white here, city_blocks.gd makes the colours
def sheet(m, V, col, k, out=None):
    """smooth grid of points V[rows, cols], front side away from the middle of the car (or towards out)"""
    V = np.asarray(V, float); gu = np.gradient(V, axis=0); gv = np.gradient(V, axis=1); n = np.cross(gu, gv); n /= np.maximum(np.linalg.norm(n, axis=-1), 1e-9)[..., None]
    o = V - np.array([0, .55, 0]) if out is None else np.broadcast_to(np.asarray(out, float), V.shape)
    if (n * o).sum() < 0: n = -n
    f = sum(np.cross(V[i + 1, j + 1] - V[i, j], V[i + 1, j] - V[i, j]) @ n[i, j] for i in range(len(V) - 1) for j in range(V.shape[1] - 1)) < 0
    m.grid(V, n, UW, tuple(col) + (1.,), (k, 0), flip=bool(f))
SHAPES = dict(      # generic bodies. z, half width, shoulder height, front is -Z. cab: z and y of screen foot, roof front, roof rear, rear screen foot
    hatch=dict(z=[-2.02, -1.88, -1.50, -.95, 0., 1.0, 1.78, 1.98], w=[.62, .78, .85, .87, .88, .88, .84, .72], y=[.62, .74, .83, .92, .95, .97, .99, .90], cab=[(-1.08, .90), (-.22, 1.43), (1.28, 1.42), (1.84, .98)], wb=.80, wr=.60, wheels=(-1.28, 1.24), pil=(.10, .95)),
    saloon=dict(z=[-2.26, -2.10, -1.65, -1.02, 0., 1.05, 2.02, 2.24], w=[.62, .79, .87, .89, .90, .90, .85, .70], y=[.60, .72, .82, .90, .93, .95, .95, .84], cab=[(-1.14, .88), (-.24, 1.40), (.72, 1.40), (1.50, .94)], wb=.81, wr=.59, wheels=(-1.40, 1.36), pil=(.06, .42)),
    van=dict(z=[-2.42, -2.28, -2.0, -1.62, -.6, 1.0, 2.30, 2.44], w=[.70, .84, .90, .92, .93, .93, .92, .88], y=[.72, .90, 1.04, 1.10, 1.12, 1.12, 1.12, 1.10], cab=[(-1.76, 1.06), (-.98, 1.84), (2.26, 1.90), (2.43, 1.10)], wb=.87, wr=.76, wheels=(-1.58, 1.50), pil=(-.50, 9.)))
def car(shape, lod=0):
    q = SHAPES[shape]; m = MB(); van = shape == "van"; W1 = (1., 1., 1.); dk = (.045, .047, .052); gl = (.055, .065, .075); zs, wd, ty = [np.array(q[k]) for k in "zwy"]
    if lod: k = [0, 2, 5, 7]; zs, wd, ty = zs[k], np.maximum(wd[k], .74), ty[k]
    pr = lambda w, y: [(w * .93, .24), (w, .44), (w * .995, y * .52 + .22), (w * .955, y - .045), (w * .80, y + .005), (0, y + .035)] if not lod else [(w * .95, .24), (w, y * .6), (w * .86, y)]
    V = []
    for z, w, y in zip(zs, wd, ty): h = pr(w, y); V.append([(-x, v, z) for x, v in h] + [(x, v, z) for x, v in h[::-1] if x > 0 or lod])
    V = np.array(V); sheet(m, V, W1, PAINT)
    for r, o in ((0, -1.), (-1, 1.)):      # nose and tail: a band of paint over a dark lower bumper
        c = V[r]; h = len(c) // 2; L, R = c[:h + (len(c) % 2)], c[::-1][:h + (len(c) % 2)]; sheet(m, np.stack([L, R], 1), W1, PAINT, (0, 0, o))
        w = wd[r]; y0 = ty[r]; e = V[r][0, 2] + o * .012; orient(m, [(-w * .90, .25, e), (w * .90, .25, e), (w * .93, .43, e), (-w * .93, .43, e)], (0, 0, o), dk)
        for s_ in (-1, 1):
            if lod: orient(m, [(s_ * w * .55, y0 - .18, e), (s_ * w * .92, y0 - .18, e), (s_ * w * .92, y0 - .06, e), (s_ * w * .55, y0 - .06, e)], (0, 0, o), (.60, .62, .64) if o < 0 else (.42, .03, .03)); continue
            i = 1 if o < 0 else -2; h0, h1 = (y0 - .17, y0 - .04) if not (van and o > 0) else (.62, .98); z1 = zs[i]; w1 = wd[i] * 1.012; c1 = (.66, .69, .72) if o < 0 else (.50, .035, .03)
            orient(m, [(s_ * w * .56, h0, e), (s_ * w * 1.0, h0, e), (s_ * w * .97, h1, e), (s_ * w * .56, h1, e)] if not (van and o > 0) else [(s_ * w * .80, h0, e), (s_ * w * 1., h0, e), (s_ * w * .98, h1, e), (s_ * w * .80, h1, e)], (0, 0, o), c1, GLASS)
            orient(m, [(s_ * w * 1.005, h0, e), (s_ * w1, h0 + .02, z1), (s_ * w1, h1, z1), (s_ * w * .98, h1, e)], (s_, 0, o), c1, GLASS)
        if not lod:
            orient(m, [(-.25, .33 if o < 0 else .50, e + o * .006), (.25, .33 if o < 0 else .50, e + o * .006), (.25, .44 if o < 0 else .61, e + o * .006), (-.25, .44 if o < 0 else .61, e + o * .006)], (0, 0, o), (.60, .60, .57))
            if o < 0: orient(m, [(-w * .52, y0 - .16, e), (w * .52, y0 - .16, e), (w * .52, y0 - .07, e), (-w * .52, y0 - .07, e)], (0, 0, o), dk)
    # greenhouse: roof and pillars in body colour, glass as separate panes just outside of them
    (z0, y0), (z1, y1), (z2, y2), (z3, y3) = q['cab']; wb, wr = q['wb'], q['wr']
    if lod:
        sheet(m, [[(-wr, y1, z1), (wr, y1, z1)], [(-wr, y2, z2), (wr, y2, z2)]], W1, PAINT, (0, 1, 0)); orient(m, [(-wb, y0, z0), (wb, y0, z0), (wr, y1, z1), (-wr, y1, z1)], (0, .5, -1), gl, GLASS); orient(m, [(-wb, y3, z3), (wb, y3, z3), (wr, y2, z2), (-wr, y2, z2)], (0, .3, 1), W1 if van else gl, PAINT if van else GLASS)
        for s_ in (-1, 1): orient(m, [(s_ * wb, y0, z0), (s_ * wr, y1, z1), (s_ * wr, y2, z2), (s_ * wb, y3, z3)], (s_, .3, 0), W1 if van else gl, PAINT if van else GLASS)
        if van: [orient(m, [(s_ * (wb + .01), 1.12, -1.55), (s_ * (wr + .02), 1.76, -.98), (s_ * (wr + .02), 1.76, -.5), (s_ * (wb + .01), 1.12, -.5)], (s_, .2, 0), gl, GLASS) for s_ in (-1, 1)]
    else:
        zr = np.array([z1, z1 * .85 + z2 * .15, z1 * .4 + z2 * .6, z2]); yr = np.array([y1, y1 + .035, (y1 + y2) / 2 + .045, y2]); xr = np.array([-1., -.86, 0., .86, 1.]); dy = np.array([-.035, .0, .022, .0, -.035]); sheet(m, [[(x * wr * 1.03, y + d if abs(x) < 1 else np.interp(z, [z1, z2], [y1, y2]) - .035, z) for x, d in zip(xr, dy)] for z, y in zip(zr, yr)], W1, PAINT, (0, 1, 0))
        xs = np.array([-1., -.55, .55, 1.]); bow = np.array([.10, 0., 0., .10])
        for za, ya, zb_, yb, o in ((z0, y0, z1, y1 - .01, -1.), (z3, y3, z2, y2 - .01, 1.)):
            sheet(m, [[(x * wb, ya - .02, za - o * b_) for x, b_ in zip(xs, bow)], [(x * wr * 1.01, yb + (.024 if abs(x) < 1 else -.02), zb_ - o * (b_ * .5 + .012)) for x, b_ in zip(xs, bow)]], W1 if van and o > 0 else gl, PAINT if van and o > 0 else GLASS, (0, .4, o))
        if van:
            for s_ in (-1, 1): orient(m, [(s_ * .08, 1.24, 2.452), (s_ * .62, 1.24, 2.452), (s_ * .58, 1.70, 2.36), (s_ * .08, 1.70, 2.36)], (0, .1, 1), gl, GLASS)
        for s_ in (-1, 1):
            at = lambda z, t, g=0.: (s_ * ((wb * (1 - t) + wr * t) + g), 0, z)
            def P_(z, t, g=0.):      # point on the side of the cab: t 0 belt line, 1 roof
                yb = np.interp(z, [z0, z3], [y0, y3]); yt = np.interp(z, [z1, z2], [y1, y2]) - .02; return (s_ * (wb * (1 - t) + wr * 1.02 * t + g), yb * (1 - t) + yt * t, z)
            orient(m, [P_(z0 + .10, 0), P_(z1, 1), P_(z2, 1), P_(z3 - .10, 0)], (s_, .3, 0), W1, PAINT)
            lo, hi = .07, .90; fz = lambda t: z0 + .16 + (z1 - z0) * t; rz = lambda t: z3 - .20 + (z2 - z3) * t; cut = [c for c in q['pil'] if c < z3]; ed = [None] + list(cut[:1]) + [None]
            for j in range(2 if not van else 1):
                a0 = (fz(lo), fz(hi)) if j == 0 else (cut[0] + .04,) * 2; b0 = (cut[0] - .04,) * 2 if j == 0 else (rz(lo), rz(hi))
                orient(m, [P_(a0[0], lo, .008), P_(a0[1], hi, .008), P_(b0[1], hi, .008), P_(b0[0], lo, .008)], (s_, .3, 0), gl, GLASS)
            mz = z0 + .34; m.box((s_ * (wb + .13), y0 + .13, mz), (.085, 0, 0), (0, .065, 0), (0, 0, .05), W1 + (1.,), uvc=UW, uv2=(PAINT, 0))
            hy = np.interp(.3, zs, ty) - .17; orient(m, [(s_ * (np.interp(.3, zs, wd) + .004), hy, .16), (s_ * (np.interp(.3, zs, wd) + .004), hy + .03, .16), (s_ * (np.interp(.3, zs, wd) + .004), hy + .03, .34), (s_ * (np.interp(.3, zs, wd) + .004), hy, .34)], (s_, 0, 0), dk)
    for zc_ in q['wheels']:
        for s_ in (-1, 1):
            if lod: x = np.interp(zc_, zs, wd) + .02; orient(m, [(s_ * x, 0, zc_ - .24), (s_ * x, .60, zc_ - .27), (s_ * x, .60, zc_ + .27), (s_ * x, 0, zc_ + .24)], (s_, 0, 0), dk); continue
            def disc(r, g, col, a, k=0., cy=.33, follow=False):
                p = [(s_ * ((np.interp(zc_ + r * np.cos(t), zs, wd) if follow else x0) + g), cy + r * np.sin(t), zc_ + r * np.cos(t)) for t in a]
                for j in range(1, len(p) - 1): orient(m, [p[0], p[j], p[j + 1]], (s_, 0, 0), col, k)
            x0 = min(np.interp(zc_ - .3, zs, wd), np.interp(zc_ + .3, zs, wd)); full = np.arange(10) * np.pi / 5 + np.pi / 10
            disc(.425, .010, (.012, .012, .014), np.linspace(-.22, np.pi + .22, 9), follow=True); disc(.33, .026, (.05, .05, .054), full); disc(.225, .034, (.46, .47, .49), full); disc(.075, .040, (.20, .20, .21), full[::2])
            t = np.linspace(np.pi, 2 * np.pi, 6); sheet(m, [[(s_ * (x0 + .026 - d), .33 + .33 * np.sin(u), zc_ + .33 * np.cos(u)) for d in (0., .20)] for u in t], (.03, .03, .033), 0., (0, -1, 0))
    return m
def extra(name, lods, col): EXTRA[name] = dict(lods=[Mesh(q, compress=False) for q in lods], surfaces=['street'], colliders=col)
TINT = {}; CARS = []      # paint: name -> [shape, r, g, b]
for k, h in (("hatch", 1.45), ("saloon", 1.42), ("van", 1.92)):
    ms = [car(k), car(k, 1)]; print("parked %s: %s triangles" % (k, [sum(len(i) for i in q.i) // 3 for q in ms])); extra("body_" + k, ms, [dict(type="box", pos=[0, h / 2, 0], size=[1.76, h - .1, {"hatch": 4.0, "saloon": 4.5, "van": 4.85}[k]])])
for i, (k, c) in enumerate((("hatch", (.52, .53, .54)), ("saloon", (.60, .60, .58)), ("saloon", (.075, .08, .09)), ("hatch", (.46, .055, .045)), ("saloon", (.08, .15, .31)), ("hatch", (.66, .44, .08)), ("saloon", (.22, .25, .24)), ("van", (.62, .63, .62)), ("van", (.12, .19, .25)), ("hatch", (.16, .30, .33)), ("saloon", (.36, .33, .29)))): CARS.append("car%d" % i); TINT[CARS[-1]] = ["body_" + k, *c]
m = MB(); m.box((0, 3.585, .068), (2.10, 0, 0), (0, .835, 0), (0, 0, .018), (.27, .29, .30, 1.), uvc=UW, bottom=True)      # the back of a direction sign: grey plate, frame rails
for y in (3.05, 4.12): m.box((0, y, .10), (2.02, 0, 0), (0, .045, 0), (0, 0, .025), (.42, .44, .45, 1.), uvc=UW, bottom=True)
extra("sign_back", [m, m], [])
def container(c):
    m = MB(); m.box((0, 1.3, 0), (6.05, 0, 0), (0, 1.29, 0), (0, 0, 1.21), tuple(c) + (1.,), uvc=UW)
    for x in np.arange(-5.5, 5.6, 1.1):
        for s in (-1, 1): m.box((x, 1.3, s * 1.22), (.28, 0, 0), (0, 1.1, 0), (0, 0, .03), tuple(np.array(c) * .82) + (1.,), uvc=UW)
    f = MB(); f.box((0, 1.3, 0), (6.05, 0, 0), (0, 1.29, 0), (0, 0, 1.23), tuple(np.array(c) * .94) + (1.,), uvc=UW); return [m, f]
CONT = []
for i, c in enumerate(((.55, .17, .09), (.10, .25, .38), (.16, .34, .20), (.62, .60, .56), (.62, .38, .07))): CONT.append("container%d" % i); extra(CONT[-1], container(c), [dict(type="box", pos=[0, 1.3, 0], size=[12.1, 2.58, 2.44])])
LAMPS = []
def lamp(x, z, n, y=None, pc='lamp_single'): put(pc, x, z, n, y); LAMPS.append((x + n[0] * 2.2, z + n[1] * 2.2, n[0], n[1]))
def off_road(x, z, m=.3):
    R = RALL; return (np.hypot(R[:, 0] - x, R[:, 2] - z) - R[:, 7]).min() > m
RALL = w.net.samples(True)
def choose(*a): return a[rs.randint(len(a))]
nc = 0
for e in w.net.edges:
    ring = e.cls == 'ring'; ave = e.cls == 'avenue'; hw = e.c['hw']; park = e.name == "Park Drive"; s0, s1 = e.cut0 + 4., e.L - e.cut1 - 4.
    if s1 - s0 < 6: continue
    step = 42. if ring else 29. if ave else 31.; m = max(int(round((s1 - s0) / step)), 1); step = (s1 - s0) / m
    for sd in (1, -1):
        def at(s, o): P, t, b = w.net.at(e, np.array([s])); r = rgt(t[0]) * sd; q = P[0, [0, 2]] + r * (hw + o); return q, r, t[0] * sd, P[0, 1]
        onb = lambda s: any(a0 - 3 < s < a1 + 3 for a0, a1 in e.bridge)
        for k in range(m):
            half = .25 if sd > 0 or ave else .75; s = s0 + (k + half) * step
            if e.cls == 'circle' and sd > 0 and k % 2: continue
            if any(a0 < s < a1 for a0, a1 in e.bridge): q, r, t, y = at(s, .47); lamp(q[0], q[1], -r, y + .76)
            else: q, r, t, y = at(s, 3.1 if ring else .75); lamp(q[0], q[1], -r) if off_road(q[0], q[1], .5) else None
            if ring: continue
            for f in (.18, .34, .5, .66, .82):      # five places between two lamps
                s_ = s + f * step
                if s_ > s1 - 3 or s_ < s0 + 2 or onb(s_) or e.cls == 'circle': continue
                if ave:
                    if f in (.34, .66): q, r, t, y = at(s_, 1.15); put('tree_planter', q[0], q[1], rs.rand() * 6.28) if rs.rand() < .85 else None
                    elif rs.rand() < .62: q, r, t, y = at(s_, .8 if f != .5 else 1.5); pc = choose('bin', 'bench', 'hydrant', 'cabinet', 'bin', 'shrub_planter', 'bench'); put(pc, q[0], q[1], -r)
                    continue
                if f == .5 and not park and rs.rand() < .55: q, r, t, y = at(s_, 1.05); put('tree_planter', q[0], q[1], rs.rand() * 6.28)
                elif not park and rs.rand() < .5 and f in (.18, .34, .66, .82) and s_ > s0 + 7 and s_ < s1 - 8:
                    q, r, t, y = at(s_, .52); cr = CARS[rs.choice(len(CARS), p=[.14, .16, .13, .08, .10, .06, .08, .05, .03, .08, .09])]; put(cr, q[0], q[1], t * (1 if rs.rand() < .85 else -1), y - hw * 0 + .07); nc += 1
                elif rs.rand() < .12: q, r, t, y = at(s_, .8); put(choose('bin', 'hydrant', 'cabinet'), q[0], q[1], -r)
        # signs, read by the traffic on this side (right side of the road)
        t_ = lambda s: at(s, .7)
        L = s1 - s0
        if not ring and not park and L > 40 and e.cls != 'circle':
            s = (s1 - 11) if sd > 0 else (s0 + 11); q, r, t, y = at(s, .55); put('sign_crossing', q[0], q[1], -t)
            s = (s0 + 9) if sd > 0 else (s1 - 9); q, r, t, y = at(s, .55)
            if rs.rand() < .4: put(choose('sign_speed_50', 'sign_parking', 'sign_ahead'), q[0], q[1], -t)
        if (ave or ring) and L > 130: s = (s1 - 62) if sd > 0 else (s0 + 62); q, r, t, y = at(s, 2.6 if ave else 5.2); (put('sign_direction', q[0], q[1], -t), put('sign_back', q[0], q[1], -t)) if not onb(s) else None
        if ave and L > 90: s = s0 + L * .5; q, r, t, y = at(s, 2.6); put('bus_stop', q[0], q[1], -r) if not onb(s) else None
for n in w.net.nodes.values():      # traffic lights on the far right corner of every arm at large crossings, priority signs elsewhere
    A = n['arms']; big = max(a['c']['rank'] for a in A) >= 4 and len(A) > 2 and n['name'][0] != 'X'; C = n.get('corners', [])
    if len(A) < 3: continue
    for a in A:
        u = a['u']; rr = -rgt(u)      # right hand of a driver coming in along -u
        if big:
            best = None
            for c in C:
                q = c['P'][len(c['P']) // 2] + c['nout'][len(c['P']) // 2] * .9; al = -q @ u; la = q @ rr
                if la > a['hw'] * .5 and (best is None or al > best[0]): best = (al, q)
            if best is None: continue
            al, q = best; lat = q @ rr; put('traffic_light_mast' if lat < 14 else 'traffic_light_pole', *(n['p'] + q), u)
        elif a['c']['rank'] < max(b['c']['rank'] for b in A): q = u * (a['cut'] + 5.) + rr * (a['hw'] + .6); put('sign_stop', *(n['p'] + q), u)
    if n['name'][0] != 'X':
        c = C[0]; k = len(c['P']) // 2; put('sign_street_name', *(n['p'] + c['P'][k] + c['nout'][k] * 2.2), A[0]['u'])
for q, r, L in gaps:
    for k in range(int(L // 3)): t = np.array([-r[1], r[0]]); p = q + r * 1.2 + t * (k - (L // 3 - 1) / 2) * 3; put('fence_mesh', p[0], p[1], -r)
def lawn_row(pts, step, o, what):
    q = resample(np.array(pts, float), step)
    for a, b in zip(q[:-1], q[1:]):
        p = (a + b) / 2; t = (b - a) / np.linalg.norm(b - a); n = rgt(t)
        if off_road(p[0], p[1], 4.5): what(p, n)
xs = np.arange(-800, 921, 20.)
for sg, zz in ((1, lambda x: zc(x) - 62), (-1, lambda x: zc(x) + 62)):      # promenades on both banks
    P_ = [(x, zz(x)) for x in xs]; lawn_row(P_, 30, 0, lambda p, n: lamp(p[0], p[1], np.array([0., 1.]) * sg)); lawn_row([(x + 15, z - sg * 3) for x, z in P_], 15, 0, lambda p, n: put('tree_planter', p[0], p[1], rs.rand() * 6.28)); lawn_row([(x + 7, z + sg * .5) for x, z in P_], 30, 0, lambda p, n: put('bench', p[0], p[1], np.array([0., 1.]) * sg))
for x in np.arange(-94, -31, 10.5):      # market square and the green in the south
    for z in np.arange(-232, -108, 12.): put(choose('tree_planter', 'tree_planter', 'shrub_planter', 'bench'), x + rs.rand() * 2, z + rs.rand() * 2, rs.randint(4) * np.pi / 2) if not (abs(z + 172) < 14 and abs(x + 62) < 18) else None
for x in (-92, -62, -34):
    for z in (-236, -204, -140, -108): lamp(x, z, np.array([1. if x < -60 else -1., 0.]))
put('billboard_b', -62, -172, np.array([1., 0.])); put('underpass', -36, -160, np.array([1., 0.]))
for k in range(12):
    a = k * np.pi / 6 + .2; d = np.array([np.cos(a), np.sin(a)]); p = CIR + d * 47; put('tree_planter', p[0], p[1], a)
    if k % 2: p = CIR + d * 39; lamp(p[0], p[1], d)
    if k % 2 == 0: p = CIR + d * 42; put('bench', p[0], p[1], d)
for x in (308, 324, 341, 357):      # car park
    for z in np.arange(-234, -176, 2.9):
        if rs.rand() < .7: put(CARS[rs.randint(len(CARS))], x, z, np.array([1. if x in (308, 341) else -1., 0]), dy=-.02)
for x in (302, 332, 363): lamp(x, -205, np.array([1. if x < 360 else -1., 0]), pc='lamp_double' if x == 332 else 'lamp_single')
LAMPS.append((329.8, -205, -1, 0))
for x in np.arange(836, 915, 14.5):      # container yard
    for z in np.arange(332, 590, 9.):
        if ringsd(x + 7, z) > -26 or taken(x, z, 0, 14, 5, 0.) > .5 and x < 855 or rs.rand() < .3: continue
        g = float(w.ground(x, z))
        for l in range(rs.randint(1, 4)): put(CONT[rs.randint(5)], x + rs.rand() * .3, z, 0. if rs.rand() < .5 else np.pi, g + 2.59 * l)
for z in (360, 430, 500, 570): lamp(920, z, np.array([-1., 0.]))
def crane(x, z):
    m = MB(); R_ = (.34, .085, .05, 1); W_ = (.70, .69, .66, 1); g = float(w.ground(x, z)); O = np.array([x, g, z])
    for dx in (-9, 9):
        for dz in (-7, 7): m.box(O + [dx, 14, dz], (.7, 0, 0), (0, 14.5, 0), (0, 0, .7), R_)
        m.box(O + [dx, 11, 0], (.5, 0, 0), (0, .6, 0), (0, 0, 7), R_, bottom=True)
    for dz in (-7, 7): m.box(O + [0, 27.5, dz], (9, 0, 0), (0, .8, 0), (0, 0, .5), R_, bottom=True)
    for dz in (-2.2, 2.2): m.box(O + [10, 30, dz], (36, 0, 0), (0, 1.1, 0), (0, 0, .45), R_, bottom=True)
    for dz in (-7, 7): m.box(O + [0, 34, dz * .5], (.5, 0, 0), (0, 11, 0), (0, 0, .5), W_)
    m.box(O + [14, 27.4, 0], (2.2, 0, 0), (0, 1.5, 0), (0, 0, 1.6), W_, bottom=True); m.tube([O + [0, 44, 0], O + [44, 31, 0]], [.16, .16], 4, W_); m.tube([O + [0, 44, 0], O + [-24, 31, 0]], [.16, .16], 4, W_)
    for dx in (-24, 0, 24, 45): m.box(O + [dx, 31.6, 0], (.35, 0, 0), (0, .35, 0), (0, 0, .35), (1., .16, .10, 0.) if dx in (45, -24) else (1., .92, .75, 0.), bottom=True)
    w.static('prop', m, (x, z)); c = MB(); [c.box(O + [dx, 5, dz], (.7, 0, 0), (0, 6, 0), (0, 0, .7)) for dx in (-9, 9) for dz in (-7, 7)]; w.solid(c)
for z in (372, 446, 528): crane(985, z)
# ------------------------------------------------------------------ 7. shop names: neighbours never share one. Same hash as shaders/facade.gdshaderinc
F32 = np.float32
def h12(x, y): q = np.stack([x, y, x]).astype(F32) * F32(.1031); q = q - np.floor(q); d = q[0] * (q[1] + F32(33.33)) + q[1] * (q[2] + F32(33.33)) + q[2] * (q[0] + F32(33.33)); q = q + d; r = (q[0] + q[1]) * q[2]; return r - np.floor(r)
RAWK = os.path.join(KIT, "build", "raw"); buf = open(os.path.join(RAWK, "kit.bin"), "rb").read(); SIGN = {}
for e in json.load(open(os.path.join(RAWK, "kit_raw.json"))):
    k = e['name'][:-2]
    if not e['name'].endswith("_0") or k not in FP: continue
    q = e['s'][0]; g = lambda a, c: np.frombuffer(buf, F32, q[a][1] // 4, q[a][0]).reshape(-1, c); v, u, t = g('v', 3), g('u', 2), g('w', 2); kd = np.round(t[:, 1]) % 16 == 3; L = {}
    for p, a, b in zip(v[kd], u[kd], t[kd]): L.setdefault((int(b[1] // 16), int(np.floor(a[0]))), []).append(p)
    SIGN[k] = [(f, c, *np.mean(p, 0)[[0, 2]]) for (f, c), p in L.items()]
sv = lambda k: (F32(k) + F32(2)) * F32(.379); seeds = np.arange(1, 256); have = np.zeros((0, 3)); BS = []; clash = 0
for b in B:
    L = SIGN.get(b[0], [])
    if not L: BS.append(rs.randint(1, 256)); continue
    f = np.array([q[0] for q in L]); c = np.array([q[1] for q in L]); px, pz = world_of(b[1], b[2], b[3], np.array([q[2] for q in L]) * b[4], np.array([q[3] for q in L]) * b[5]); cand = rs.permutation(seeds)[:70]
    h = h12(sv(cand)[:, None] * F32(1.9) + 0 * f, np.broadcast_to(f, (70, len(f))).astype(F32)) * 15.99; sh = (np.floor(h) + c * 5) % 16; risky = (np.abs(h - np.round(h)) < .04).any(1)
    near = have[(np.abs(have[:, 0] - b[1]) < 75) & (np.abs(have[:, 1] - b[2]) < 75)]; cost = risky * 5.
    if len(near): d = np.hypot(px[:, None] - near[:, 0], pz[:, None] - near[:, 1]); same = sh[:, :, None] == near[:, 2]; cost = cost + (same * np.clip(1 - d / 48., 0, 1) ** 2 * 10).sum((1, 2))
    i = cost.argmin(); BS.append(int(cand[i])); have = np.vstack([have, np.c_[px, pz, sh[i]]])
    if len(near) and (same[i] & (d < 14)).any(): clash += 1
w.log("%d shop signs, %d pairs of the same name within 14 m" % (len(have), clash))
# ------------------------------------------------------------------ 8. ground heights, neon, roof boards, light
BX = []; drop = 0.
for i, (pc, x, z, yaw, sx, sz, row) in enumerate(B):
    W, Dp = FP[pc][0] * sx, FP[pc][1] * sz; a = np.linspace(-W / 2, W / 2, 5); p, q = world_of(x, z, yaw, a, 0 * a - Dp / 2 - .4); g = w.ground(p, q); drop = max(drop, float(np.ptp(g))); y = float(g.min()) + .01; BX.append((x, y, z, yaw, sx, sz)); w.occluder(x, z, W / 2, Dp / 2, yaw, PC[pc]['height'] * .93); ds = district(x, z); f = np.array([-np.sin(yaw), -np.cos(yaw)]); t = np.array([np.cos(yaw), -np.sin(yaw)])
    if SIGN.get(pc) and ds in ('core', 'old', 'mixed', 'river', 'south', 'loft') and rs.rand() < (.42 if ds != 'south' else .2) and pc not in ('corner', 'landmark'):
        p = np.array([x, z]) + f * (Dp / 2 + .02) + t * (W / 2 - .7) * choose(-1, 1); put(choose('neon_hotel', 'neon_bar', 'neon_cinema', 'neon_karaoke'), p[0], p[1], yaw, y + (4.9 if pc != 'shop_row' else 4.4))
    if pc in ('shop_row', 'brick_a', 'stone_b', 'town_house', 'warehouse_b') and rs.rand() < .13: c = PC[pc]['colliders'][0]; p = np.array([x, z]) + f * (Dp / 2 - 3.2); put(choose('roof_billboard_a', 'roof_billboard_b'), p[0], p[1], yaw, y + c['pos'][1] + c['size'][1] / 2)
# the roads to other worlds came later than the plan: nothing stands on them
off_link = lambda x, z, m: float(samp(np.minimum(w.Ex, 60), np.array([x]), np.array([z]))[0]) > m
lost = [f for f in FX if not off_link(f[1], f[3], 5.)]; FX[:] = [f for f in FX if off_link(f[1], f[3], 5.)]; LAMPS[:] = [q for q in LAMPS if off_link(q[0] - q[2] * 2.2, q[1] - q[3] * 2.2, 5.)]; print("cleared from the exit roads:", sorted({f[0] for f in lost}), len(lost))
def on_link(b, m=3.):      # does the footprint reach the road?
    W, Dp = FP[b[0]][0] * b[4], FP[b[0]][1] * b[5]; a, q = np.meshgrid(np.linspace(-W / 2, W / 2, 9), np.linspace(-Dp / 2, Dp / 2, 9)); return float(samp(np.minimum(w.Ex, 60), *world_of(b[1], b[2], b[3], a.ravel(), q.ravel())).min()) < m
off = {i for i, b in enumerate(B) if on_link(b)}; print("buildings taken away:", [B[i][:3] for i in sorted(off)])
FX[:] = [f for f in FX if not (f[0].startswith("roof_") and any(np.hypot(f[1] - B[i][1], f[3] - B[i][2]) < 14 for i in off))]
for q in (B, BX, BS): q[:] = [v for i, v in enumerate(q) if i not in off]
print("street front height differences up to %.2f m" % drop); w.log("%d lamps, %d furniture pieces, %d parked cars" % (len(LAMPS), len(FX), sum(f[0] in CARS for f in FX)))
w.light(ao=.8)
LP = np.array(LAMPS); w.lamp_pools(LP[:, :2], radius=23., color=(1., .78, .50), power=.52); w.lamp_pools(LP[:, :2], radius=12.5, color=(1., .80, .53), power=.90)
JP = np.array([n['p'] for n in w.net.nodes.values() if len(n['arms']) > 2]); w.lamp_pools(JP, radius=26., color=(1., .82, .58), power=.42)      # the lamps on all corners add up in the middle of a crossing
NEON = dict(neon_hotel=(1., .22, .12), neon_bar=(.25, .75, 1.), neon_cinema=(1., .25, .70), neon_karaoke=(.62, .28, 1.))
sp = np.array([(p + 0, q, 0) for p, q, _ in have]); fr = []
for b in B:
    if SIGN.get(b[0]): L = np.array(SIGN[b[0]]); n = L[:, 2:4] / np.maximum(np.abs(L[:, 2:4]).max(1), 1e-3)[:, None]; px, pz = world_of(b[1], b[2], b[3], L[:, 2] * b[4], L[:, 3] * b[5] - 0.); d = np.array([-np.sin(b[3]), -np.cos(b[3])]); front = L[:, 0] == 0; fr.append(np.c_[px, pz][front] + d * 2.2)
w.lamp_pools(np.vstack(fr), radius=8., color=(1., .90, .74), power=.26)
for k, c in NEON.items(): q = np.array([(f[1] - np.sin(f[4]) * 2.4, f[3] - np.cos(f[4]) * 2.4) for f in FX if f[0] == k]); w.lamp_pools(q, radius=11., color=c, power=.38)
w.pool = np.minimum(w.pool, 1.)
# ------------------------------------------------------------------ 9. colours, layers, surfaces
mix = lambda a, b, t: np.asarray(a) * (1 - t[..., None]) + np.asarray(b) * t[..., None]
SE_ = np.full((N, N), 1e3, np.float32); st = w.net.samples(True); stw = st[[w.net.edges[int(i)].cls != 'ring' and w.net.edges[int(i)].name != "Park Drive" for i in st[:, 8]]]; dc, _, _ = stamp_roads(np.vstack([stw])); inpark = poly_sdf(X, Z, PARK) > 0; core = np.hypot((X - 70) / 420., (Z + 330) / 330.) < 1
paved = smoothstep(52, 46, dc) * (1 - inpark); paved = np.maximum(paved, core * (1. - inpark)); prom = smoothstep(-24, -20, WS) * (np.abs(X - 80) < 960) * (np.abs(Z - 183) < 130); bankz = (np.abs(Z - 183) < 130) & (np.abs(X - 80) < 960) & (X < 800); paved = np.where(bankz, smoothstep(17, 13, dc), paved); paved = np.maximum(paved, prom); yard = (X > 800) & (Z > 290) & (Z < 620); paved = np.maximum(paved, yard * 1.); paved = np.where(RS > -16, 0, paved)
f1 = fbm(X / 120, Z / 120, 3, 71) * .5 + .5; f2 = fbm(X / 26, Z / 26, 3, 72) * .5 + .5; gcol = mix((.27, .33, .16), (.36, .38, .20), smoothstep(.35, .7, f1)); gcol = mix(gcol, (.20, .27, .12), smoothstep(.5, .75, f2) * .6); pcol = mix((.31, .305, .30), (.26, .26, .26), smoothstep(.4, .65, f1)); pcol = mix(pcol, (.37, .35, .325), prom * .9)
w.paint_ground(gcol, (.36, .34, .30), rock_at=(1.0, 1.4)); w.rock *= (1 - paved); w.color = mix(gcol, (.36, .34, .30), w.rock); w.color = mix(w.color, pcol, paved); w.gravel[:] = (1 - paved) * (1 - w.rock); w.sand[:] = 0
w.surface[:] = np.where(paved > .5, SURF['asphalt'], np.where(w.rock > .6, SURF['gravel'], SURF['grass']))
w.info["offroad_min"] = 15.      # a blind car in a street meets a facade after about 20 m
w.info.update(base_layers=[6, 6], layers=[2, 0, 3], wet=1., shaders=dict(terrain="desert_terrain", road="city_road", cliff="desert_cliff", backdrop="desert_backdrop"), asphalt=.86, join_roads=True, dust=True, dust_floor=6., tod={ # city air: blue-grey by day, gold down the avenues, a warm violet glow over the lamps
    "0": dict(e=.90, dust=[.0009, 70., .00012, 5.], dust_col=[.68, .77, .86], dust_sun=[.88, .91, .93], fog=.0002, fogc=[.68, .77, .86], fill=[.74, .82, .92, .42]),
    "1": dict(sun=[1., .80, .52], e=1.10, gain=.80, scatter=.2, fog=.0003, fogc=[.82, .74, .66], fill=[.84, .80, .80, .55], dust=[.0015, 70., .00018, 9.], dust_col=[.72, .70, .72], dust_sun=[1., .80, .54], halo=.8, rays=.34),
    "2": dict(lamps=.6, sun=[1., .56, .34], e=.92, scatter=.25, fog=.0003, fogc=[.60, .46, .48], fill=[.64, .56, .68, .55], dust=[.0020, 70., .00026, 9.], dust_col=[.48, .42, .54], dust_sun=[1., .58, .36], halo=.8, rays=.22),
    "3": dict(dust=[.0016, 90., .0004, 8.], dust_col=[.68, .715, .75], dust_sun=[.73, .76, .785], fog=.0005, fogc=[.68, .715, .75]),
    "4": dict(amb=.56, e=.16, fog=.0007, fogc=[.120, .098, .122], dust=[.0024, 60., .00036, 12.], dust_col=[.215, .165, .195], dust_sun=[.24, .185, .20])})
# ------------------------------------------------------------------ 10. trees of the park, the ring and the hills
KN = "res://worlds/kit_nature/mesh/"
for n, r in (("oak", ((0, 34, 700), (22, 64, 1100), (34, 82, 1500))), ("tree_broad", ((0, 34, 700), (22, 62, 1100), (32, 80, 1500)))): w.kind(n, [KN + n + q for q in ("_0.res", "_1.res", "_imp.res")], mat="keep", colors=True, ranges=r, collider=[("cyl", (0, 1.6, 0), .24, 3.2)], density=(.45, .85, 1.))
bmask = np.zeros((N, N), np.float32); oi = np.clip((X - RO).astype(int), 0, RN - 1); oj = np.clip((Z - RO).astype(int), 0, RN - 1); inside = (np.abs(X) < 1190) & (np.abs(Z) < 1190); bmask[inside] = (occ[oj, oi] == 3)[inside]; free = (1 - paved) * (WS < -26) * (blur2(bmask, 1.6) < .04) * (w.rock < .5)
wood = smoothstep(.35, .65, fbm(X / 90, Z / 90, 3, 91) * .5 + .5); belt = (RS < -10) & ~inpark; hill = (RS > 26) & (RS < 420); bank = (np.abs(Z - 183) < 125) & (np.abs(X - 80) < 930)
w.scatter("oak", free * (inpark * (.14 + .34 * wood) + belt * ~bank * .34 + bank * .16 + hill * (.35 + .45 * wood)), step=11.5, road=6.5, slope_max=1.6, sizes=(.7, 1.15), tilt=.1, sink=.15)
w.scatter("tree_broad", free * (inpark * .14 + belt * ~bank * .18 + hill * .35), step=12.5, road=6.5, slope_max=1.6, sizes=(.8, 1.5), tilt=.1, sink=.15)
w.structures(rails=False)
# ------------------------------------------------------------------ 11. places and output
w.place_on("Central Avenue", "F7", "F6", .25); w.place_on("Grand Circle", "F3", "XN", .4); w.place_on("Diagonal", "H6", "G5", .25); w.place_on("Old Town", "J5", "J4", .2); w.place_on("Riverside", "E7", "F7", .3); w.place_on("Park Drive", "B5", "PM", .3); w.place_on("East Bridge", "I8", "I7", .25); w.place_on("Harbour", "RE7", "RE8", .72)
def back(x, z): h = base(np.clip(x, -1536, 1536), np.clip(z, -1536, 1536)) + hills(x, z); return np.where(water(x, z) > -10, -40., h)
w.backdrop(back, lambda x, z, y, ny: np.broadcast_to(np.array([.24, .29, .16]), y.shape + (3,)), rings=11)
names = sorted(set([b[0] for b in B] + [f[0] for f in FX]))
for k in ('hatch', 'saloon', 'van'):
    c = [f for f in FX if f[0] in TINT and TINT[f[0]][0] == 'body_' + k and abs(f[1] - 612) < 8]; print('parked', k, [tuple(np.round(f[1:], 1)) for f in c[:3]])
w.ext.append({"script": "res://worlds/city/city_blocks.gd", "data": dict(names=names, extra=EXTRA, tint=TINT, bi=np.array([names.index(b[0]) for b in B], np.int32), bx=np.array(BX, F32).ravel(), bs=np.array(BS, F32) / 256., fi=np.array([names.index(f[0]) for f in FX], np.int32), fx=np.array([f[1:] for f in FX], F32).ravel())})
import gc; del GX, GZ, occ, WS, RS, gcol, pcol, paved, prom, core, f1, f2, dc, free, bmask, wood, belt, hill, bank, bd, bi, by, stw, st, have; w.nat = None; gc.collect()      # room for the packer
w.preview(os.path.join(sys.argv[1] if len(sys.argv) > 1 else RAW, "city_map.png"))
w.write("F8 F7 F6 F5 XS XD XE G4 H4 I4 J4 K4 RE4 RN3 RN2 RN1 RW4 RW7 B7 B8 C8 D8 E8".split(), spawn=300.)
