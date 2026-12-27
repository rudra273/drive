"""Green Countryside: rolling fields between hedges and dry stone walls, a village with a square, three farms, an oak wood, a stream with stone bridges and a lake."""
from ow import *
w = World("country", seed=12); T = smoothstep; RS = np.random.RandomState(21)
# ------------------------------------------------------------------ 1. road graph
w.road_class("country", hw=3.4, sh=1.6, r=11., rank=3, grade=.10, l=40.); w.road_class("village", hw=3.7, walk=2.0, r=6.5, l=30., rank=3)
w.road_class("lane", hw=2.3, walk=0., sh=.9, r=10., grade=.12, l=28., vd=11., bmax=.03, centre='none', edge=0, rank=2); w.road_class("dirt", hw=2.4, sh=1.6, r=9.)
for k in ("highway", "avenue", "street"): del w.net.cls[k]
for n, x, z in (("V1", -205, 98), ("VC", -10, 60), ("V3", 178, 104), ("VN", 22, -130), ("VS", -38, 262), ("E1", 650, 150), ("K1", 900, -440), ("N1", 170, -1010), ("P1", -640, -900), ("F1", -1120, -170), ("HF", -640, 20),
                ("L1", 470, 820), ("S1", -60, 900), ("S2", -760, 830), ("H1", -428, -492), ("R1", 1150, 330), ("L2", 1080, 900), ("M1", 5, -560)): w.node(n, x, z)
R = w.road
R("V1", "VC", "village", name="West Street"); R("VC", "V3", "village", name="High Street"); R("VC", "VN", "village", name="Church Street"); R("VC", "VS", "village", [(-30, 160)], name="Mill Street")
R("V3", "E1", "country", [(320, 92), (490, 150)], name="Bridge Road"); R("E1", "K1", "country", [(662, 5), (715, -140), (820, -300)], name="Wood Road"); R("K1", "N1", "country", [(880, -660), (660, -830), (420, -930)], name="Oak Wood Road")
R("N1", "P1", "country", [(-30, -1080), (-230, -980), (-430, -1010)], name="North Road"); R("P1", "F1", "country", [(-850, -830), (-1040, -650), (-1020, -400)], name="Down Road"); R("F1", "HF", "country", [(-940, 10), (-790, -10)], name="West Road"); R("HF", "V1", "country", [(-520, 60), (-360, 125)], name="Farm Road")
R("E1", "L1", "country", [(640, 330), (500, 480), (525, 660)], name="Lake Road"); R("L1", "S1", "country", [(300, 826), (120, 872)], name="South Road"); R("S1", "S2", "country", [(-260, 975), (-500, 900)], name="Orchard Road"); R("S2", "F1", "country", [(-970, 700), (-1130, 470), (-1080, 170)], name="Long Hill")
R("VN", "M1", "lane", [(75, -330)], name="Chapel Lane"); R("M1", "N1", "lane", [(40, -800)], name="Chapel Lane North"); R("VS", "S1", "lane", [(35, 430), (-95, 660)], name="Green Lane"); R("P1", "H1", "lane", [(-560, -800), (-575, -640)], name="Beacon Lane"); R("H1", "VN", "lane", [(-330, -450), (-170, -212)], name="Beacon Hill")
R("E1", "R1", "lane", [(850, 190), (1000, 320)], name="Brook Lane"); R("K1", "R1", "lane", [(1080, -390), (1195, -160), (1130, 90)], name="East Lane"); R("R1", "L2", "lane", [(1200, 560), (1165, 740)], name="Mere Lane"); R("L2", "L1", "lane", [(880, 965), (660, 862)], name="Water Lane")
R("HF", "H1", "dirt", [(-690, -130), (-705, -300), (-585, -400)], name="Beacon Track"); R("VS", "S2", "dirt", [(-260, 325), (-470, 470), (-600, 680)], name="Harvest Track"); R("M1", "K1", "dirt", [(250, -500), (560, -520), (740, -430)], name="Ford Track"); R("S1", "L1", "dirt", [(10, 1070), (240, 1130), (480, 1020)], name="Down Track")
w.exit("west", "F1", (-1330, -194), 276.52, to="desert", to_exit="east", y=50., col=(.62, .58, .50, 1.), verge=(.46, .43, .32))
w.exit("north", "N1", (212, -1330), 4., to="hills", to_exit="south", y=55., col=(.62, .58, .50, 1.), verge=(.46, .43, .32))
# ------------------------------------------------------------------ 2. ground before roads
WL = 22.; LC = (805., 600.); ST = spline([(500, -1400), (560, -1180), (500, -1030), (545, -880), (470, -720), (500, -520), (400, -300), (425, -80), (385, 120), (440, 300), (545, 420), (660, 520), (720, 570)], 6.); SLEN = np.linalg.norm(np.diff(ST, axis=0), axis=1).sum()
def slev(s): return np.interp(s / SLEN, [0, .28, .70, .93, 1], [88, 58, 38.5, WL + .1, WL])
def lakef(x, z): return np.hypot((x - LC[0]) / 175., (z - LC[1]) / 125.) + .10 * noise(x / 90, z / 90, 5)
def edgef(x, z): return (np.abs(x / 1500.) ** 5 + np.abs(z / 1500.) ** 5) ** .2 * 1500 + 95 * fbm(x / 430, z / 430, 2, 41) + 22 * fbm(x / 110, z / 110, 2, 42)
VQ = lambda x, z: np.hypot((x + 10) / 250., (z - 70) / 215.)
FARMS = [((-612., 88.), (-640., 20.)), ((2., 836.), (-20., 888.)), ((1082., 392.), (1070., 336.))]      # yard centre, where its drive meets the road
def base0(x, z):
    h = 50 + 24 * fbm(x / 610, z / 610, 3, 2) + 6 * fbm(x / 210, z / 210, 2, 3) + 47 * np.exp(-((x + 480) / 370) ** 2 - ((z + 520) / 330) ** 2) - 11 * np.exp(-((x + 285) / 105) ** 2 - ((z + 350) / 95) ** 2) + 26 * np.exp(-((x + 930) / 300) ** 2 - ((z - 560) / 300) ** 2) + 22 * np.exp(-((x - 1160) / 240) ** 2 - ((z + 260) / 300) ** 2) + 20 * np.exp(-((x - 180) / 380) ** 2 - ((z - 1120) / 200) ** 2)
    k = T(1.55, .75, VQ(x, z)); h = h * (1 - k) + (43.5 + .008 * x) * k; d, s = polyline_dist(x, z, ST[::4]); k = T(250, 26, d); h = h * (1 - k) + np.maximum(np.minimum(h, slev(s) + 3.7), slev(s) + 3.7) * k
    k = T(2.3, 1.03, lakef(x, z)); h = h * (1 - k) + (WL + 1.3) * k; m = edgef(x, z); return h + (88 + 34 * noise(x / 420, z / 420, 6)) * T(1235, 1500, m)
VP = (-398., -461.); FY = [float(base0(np.array([c[0]]), np.array([c[1]]))[0]) for c, _ in FARMS]; VY = float(base0(np.array([VP[0]]), np.array([VP[1]]))[0]) + 1.5
def base(x, z):
    x, z = np.asarray(x, float), np.asarray(z, float); h = base0(x, z)
    for (c, _), y in zip(FARMS, FY): k = T(95, 42, np.hypot(x - c[0], z - c[1])); h = h * (1 - k) + y * k
    k = T(48, 19, np.hypot(x - VP[0], z - VP[1])); return h * (1 - k) + VY * k
w.solve_roads(base); X, Z = w.X.astype(float), w.Z.astype(float)
# ------------------------------------------------------------------ 3. shape the land
DS_, SS = polyline_dist(X, Z, ST[::2]); lk = lakef(X, Z); SL = slev(SS)
w.H = w.H + (.55 * fbm(X / 46, Z / 46, 2, 12) + .9 * fbm(X / 120, Z / 120, 2, 13)) * T(3, 16, w.E) * T(1.0, 1.4, VQ(X, Z)) * T(1., 1.3, lk)
bw = 3.6 + 1.9 * noise(SS / 45, SS * 0, 14); ch = T(bw + 10.5, bw, DS_) * (lk > .9); w.H = w.H * (1 - ch) + (SL - .55) * ch
k = T(1.06, .55, lk); w.H = np.where(lk < 1.06, w.H * (1 - T(1.06, .97, lk)) + (WL - .25 - 3.2 * k) * T(1.06, .97, lk), w.H)
w.bridges(gap=2., min_len=12., margin=4., skip=(), area=DS_ < 30); w.carve(); E, D = w.E, w.Dall
q = w.net.at(w.edge("H1", "VN"), np.array([591. if w.edge("H1", "VN").a == "H1" else w.edge("H1", "VN").L - 591.]))[0][0]; w.H = w.H - .13 * T(16, 11, np.hypot(X - q[0], Z - q[2])) * T(5, 2.5, E)      # the grid stood 2 mm proud of the lane here
q = w.net.at(w.edge("H1", "VN"), np.arange(0, 600, 6.))[0][:, [0, 2]]; k = T(24, 14, polyline_dist(X, Z, q)[0]) * T(2.5, 5, E); w.H = w.H * (1 - k) + blur2(w.H.astype(np.float32), 1.) * k; w.quant()      # softer banks on the hill lane
sq_u = np.array([-195., 38.]) / np.hypot(195, 38); sq_v = np.array([-sq_u[1], sq_u[0]]) * -1; VCP = np.array([-10., 60.]); sq = lambda u, v: VCP + sq_u * u + sq_v * v
SU = (X - VCP[0]) * sq_u[0] + (Z - VCP[1]) * sq_u[1]; SV = (X - VCP[0]) * sq_v[0] + (Z - VCP[1]) * sq_v[1]; square = T(3, -1, np.maximum(np.maximum(5.5 - SU, SU - 58), np.maximum(5.5 - SV, SV - 46)))
# ------------------------------------------------------------------ 4. zones and fields
m = edgef(X, Z); n1 = fbm(X / 70, Z / 70, 3, 15); wood = np.maximum(T(.10, -.06, np.hypot((X - 850) / 310, (Z + 590) / 235) - 1 + .16 * n1), T(1225, 1262, m + 26 * n1))
for x, z, r in ((-820, -590, 75), (300, -720, 80), (-1010, 330, 70), (250, 620, 62), (-360, 700, 70), (930, 60, 70), (-300, -760, 60), (640, 1090, 85), (-900, 1010, 90)): wood = np.maximum(wood, T(.14, -.10, np.hypot(X - x, Z - z) / r - 1 + .35 * n1))
wood = wood * T(14, 24, DS_) * T(1.10, 1.25, lk)
yard = np.zeros((N, N)); fz = np.full((N, N), 1e3)
for c, g in FARMS: yard = np.maximum(yard, T(34, 29, np.hypot(X - c[0], Z - c[1]) + 5 * n1)); yard = np.maximum(yard, T(4.5, 2.8, polyline_dist(X, Z, [c, g])[0])); fz = np.minimum(fz, np.minimum(np.hypot(X - c[0], Z - c[1]) - 47, polyline_dist(X, Z, [c, g])[0] - 9))
top = np.hypot(X - VP[0], Z - VP[1]); vz = (VQ(X, Z) - .98) * 215
ZONE = np.minimum.reduce([fz, vz, (.5 - wood) * 40, DS_ - 17, (lk - 1.12) * 140, top - 38])      # metres outside everything that is not a field
eid = w.R[w.IX, 8].astype(int); OFFC = {e.id: dict(country=4.3, lane=2.7, dirt=3.4, village=6.)[e.cls] for e in w.net.edges}; OFF = np.vectorize(OFFC.get)(np.arange(len(w.net.edges)))[eid]
free = ((ZONE > 0) & (E > 1.5)).ravel(); lab = np.zeros(N * N, np.int32); cnt = 0
for q in np.where(free)[0][::97].tolist():      # connected areas between the roads
    if lab[q]: continue
    cnt += 1; st = [q]; lab[q] = cnt
    while st:
        a = st.pop()
        for b in (a - 1, a + 1, a - N, a + N):
            if 0 <= b < N * N and free[b] and not lab[b]: lab[b] = cnt; st.append(b)
FID = lab.reshape(N, N); xs, zs = X.ravel(), Z.ravel(); FLD = {}; LINES = []; nid = [cnt + 1]
def fid(x, z): return FID[np.clip(np.round((np.asarray(z) - ORG) / CELL).astype(int), 0, N - 1), np.clip(np.round((np.asarray(x) - ORG) / CELL).astype(int), 0, N - 1)]
def divide(px, me, hp, lim):
    """cut an area across its long side until the pieces have field size; the cuts become hedges and walls"""
    x, z = xs[px], zs[px]; A = len(px) * 9; c = np.cov(np.stack([x - x.mean(), z - z.mean()])) if len(px) > 3 else np.eye(2); ev, evec = np.linalg.eigh(c); u = evec[:, 1]; k = int(np.round(np.arctan2(u[1], u[0]) / (np.pi / 16))) % 16; ks = [(int(np.round(np.arctan2(h[0][1], h[0][0]) / (np.pi / 16))) + o) % 16 for h in hp[-3:] for o in (0, 8)]; dk = lambda q: min((q - k) % 16, (k - q) % 16); k = min(ks, key=dk) if ks and dk(min(ks, key=dk)) <= 3 else k; th = k * np.pi / 16; u = np.array([np.cos(th), np.sin(th)]); ln = np.sqrt(ev[1] * 12); wd = np.sqrt(max(ev[0], 1) * 12)
    if A < lim or A < 9000 and ln < 230: FLD[me] = dict(px=px, k=k, A=A, hp=hp, c=(x.mean(), z.mean())); return
    t = x * u[0] + z * u[1]; c = np.quantile(t, RS.uniform(.40, .60)); n = u; d = np.array([-u[1], u[0]]); s = x * d[0] + z * d[1]; S = np.arange(s.min(), s.max(), 1.); P = n * c + d * S[:, None]; ok = (fid(*(P + n * 4.5).T) == me) & (fid(*(P - n * 4.5).T) == me); i = 0
    while i < len(S):
        if not ok[i]: i += 1; continue
        j = i
        while j + 1 < len(S) and ok[j + 1]: j += 1
        if j - i > 14:
            q = [S[i], S[j]]
            for e_, sg in ((0, -1), (1, 1)):
                for _ in range(16):
                    p = n * c + d * (q[e_] + sg)
                    if samp(E, *p) < samp(OFF, *p) + .3 or samp(ZONE, *p) < -.5 or any((p @ h[0] - h[1]) * h[2] < .3 for h in hp): break
                    q[e_] += sg
            LINES.append((n * c + d * q[0], n * c + d * q[1]))
        i = j + 1
    for sd in (1, -1): k_ = (t > c) if sd > 0 else (t <= c); nw = nid[0]; nid[0] += 1; p2 = px[k_]; FID.ravel()[p2] = nw; divide(p2, nw, hp + [(n, c, sd)], RS.uniform(17000, 38000))
order = np.argsort(FID.ravel(), kind="stable"); sf = FID.ravel()[order]
for i in range(1, cnt + 1): px = order[np.searchsorted(sf, i):np.searchsorted(sf, i, 'right')]; (divide(px, i, [], RS.uniform(17000, 38000)) if len(px) > 60 else None)
PAST, MEAD, WHEAT, STUB, PLOU, YOUNG, ORCH = range(7); print("fields", len(FLD), "cuts", len(LINES), "%.0f ha" % (sum(f['A'] for f in FLD.values()) / 1e4))
# types: every field differs from most neighbours; the wanted ones round the route and the viewpoint are fixed
nb = {i: set() for i in FLD}
for a, b in LINES:
    d = (b - a) / np.linalg.norm(b - a); n = np.array([-d[1], d[0]])
    for t in np.arange(6, np.linalg.norm(b - a) - 5, 12): p = a + d * t; i, j = int(fid(*(p + n * 6))), int(fid(*(p - n * 6))); (nb[i].add(j), nb[j].add(i)) if i in nb and j in nb and i != j else None
FIX = {(-330, 380): WHEAT, (-450, 560): WHEAT, (-560, 480): STUB, (90, -420): WHEAT, (-300, 40): PLOU, (-250, -120): WHEAT, (150, 770): ORCH, (300, 0): MEAD, (560, 40): WHEAT, (-800, 80): STUB, (-150, 480): MEAD}
WANT = {PAST: .36, MEAD: .23, WHEAT: .15, STUB: .07, PLOU: .08, YOUNG: .11}; have = {k: 0. for k in range(7)}
for f in FLD.values(): f['t'] = -1
for p, t in FIX.items():
    i = int(fid(*p)); 
    if i in FLD and FLD[i]['t'] < 0: FLD[i]['t'] = t; have[t] += FLD[i]['A']
for i in sorted(FLD, key=lambda i: -FLD[i]['A']):
    f = FLD[i]
    if f['t'] >= 0: continue
    if f['A'] < 5500: f['t'] = PAST; continue
    tot = sum(have.values()) + 1; near_ = [FLD[j]['t'] for j in nb[i]]; sc = {k: have[k] / tot / WANT[k] + .9 * near_.count(k) + .25 * RS.rand() for k in WANT}; f['t'] = min(sc, key=sc.get); have[f['t']] += f['A']
print("hectares", {n: round(have[i] / 1e4) for i, n in enumerate(("pasture", "meadow", "wheat", "stubble", "plough", "young", "orchard"))})
TY = np.full((N, N), -1, np.int8); KD = np.zeros((N, N), np.uint8); TV = np.zeros((N, N), np.float32)
for i, f in FLD.items(): TY.ravel()[f['px']] = f['t']; KD.ravel()[f['px']] = f['k']; TV.ravel()[f['px']] = RS.rand()
def nearest_fill(it=3):      # fields reach under their hedges
    for _ in range(it):
        for ax, sh in ((0, 1), (0, -1), (1, 1), (1, -1)): k = (TY < 0) & (ZONE > -1) & (E > 1.); r = np.roll(TY, sh, ax); g = k & (r >= 0); TY[g] = r[g]; KD[g] = np.roll(KD, sh, ax)[g]; TV[g] = np.roll(TV, sh, ax)[g]
nearest_fill()
# ------------------------------------------------------------------ 5. hedges, walls, fences, gates
KJ = json.load(open(os.path.join(WORLDS, "kit_nature", "kit.json")))['pieces']
def kit(n, ranges, solid=True, piece=None, first=0, **k):
    p = KJ[piece or n]; cl = [("box", c['pos'], [q / 2 for q in c['size']]) if c['type'] == 'box' else ("cyl", c['pos'], c['radius'], c['height']) for c in p['colliders']] if solid else []; return w.kind(n, p['lods'][first:], mat="keep", ranges=ranges, collider=cl, **k)
kit("hedge", ((0, 44, 430), (17, 84, 640), (24, 112, 1050)), shadow=True); kit("wall_stone", ((0, 260), (24, 420), (32, 600)), shadow=False); kit("fence_wood", ((0, 90), (22, 150), (30, 220)), shadow=False); kit("gate", ((100,), (170,), (240,)), shadow=False)
ROWS = {}; HP = []; TREEP = []; stony = fbm(X / 420, Z / 420, 2, 51) + .9 * T(330, 120, np.hypot(X + 440, Z + 490)) + .35 * T(300, 220, np.hypot(X + 10, Z - 70))
def row(n, x, z, dx, dz, scale=1., sink=.05, custom=0.):
    """pieces along X that follow the slope lengthwise and stay upright across"""
    x, z, dx, dz = [np.atleast_1d(np.asarray(q, float)) for q in (x, z, dx, dz)]; g = (w.ground(x + dx * 2, z + dz * 2) - w.ground(x - dx * 2, z - dz * 2)) / 4; y = (w.ground(x + dx * 2, z + dz * 2) + w.ground(x - dx * 2, z - dz * 2) + 2 * w.ground(x, z)) / 4 - sink; b = lambda q: np.broadcast_to(np.asarray(q, float), x.shape)
    [q for q in w.kinds if q['name'] == n][0]['rows'].append(np.c_[x, y, z, np.arctan2(-dz, dx), b(scale), -g * dx, -g * dz, b(custom), np.ones((len(x), 3))])
STEP = dict(hedge=3.9, wall_stone=3.96, fence_wood=2.97)
def barrier(P, dr, kind, gaps, keep=None, inward=None, trees=0.):
    """P: points one piece apart, dr: directions. gaps: piece numbers where a gate stands open"""
    k = np.ones(len(P), bool); need = 3 if kind == "fence_wood" else 2
    for g in gaps: k[g:g + need] = False
    if keep is not None: k &= keep
    if not k.any(): return
    hs = 1.0 + .24 * (noise(P[:, 0] / 23, P[:, 1] / 23, 52) * .5 + .5) if kind == "hedge" else 1.; row(kind, P[k, 0], P[k, 1], dr[k, 0], dr[k, 1], hs[k] if kind == "hedge" else 1.); HP.append(np.c_[P[k], np.full(k.sum(), dict(hedge=1.9, wall_stone=1.2, fence_wood=.3)[kind]), dr[k]])
    for g in gaps:
        if inward is None or g + need >= len(P): continue
        a = P[g] - dr[g] * (STEP[kind] / 2 - .9); q = -1 if inward[g] @ np.array([-dr[g][1], dr[g][0]]) < 0 else 1; s, c = np.sin(1.75), np.cos(1.75); d = dr[g] * c + np.array([-dr[g][1], dr[g][0]]) * q * s; o = a + d * 2.05; row("gate", o[0], o[1], d[0], d[1], sink=.0)
    if trees > 0:
        s = RS.uniform(4, 16)
        while s < len(P): 
            i = int(s); s += RS.uniform(.5, 1.6) * trees
            if k[i]: TREEP.append(P[i])
def style(a, b, road=None):
    h = np.sin(a * 12.9898 + b * 78.233) * 43758.5453 % 1; return h
def nogap(P): return np.array([min([np.hypot(*(q - g)) for g in GATES] + [99]) for q in P])
GATES = []
for a, b in LINES:
    L = np.linalg.norm(b - a); d = (b - a) / L; kd = "wall_stone" if samp(stony, *((a + b) / 2)) > .32 else "hedge"; st = STEP[kd]; m_ = int(round((L - .4) / st))
    if m_ < 3: continue
    st = (L - .4) / m_; st = min(st, STEP[kd]); P = a + d * (.2 + st / 2 + st * np.arange(m_))[:, None]; g = [int(m_ * RS.uniform(.25, .7))] if m_ >= 7 else ([m_ // 2] if m_ >= 5 else []); dr = np.repeat(d[None], m_, 0); nrm = np.array([-d[1], d[0]]) * RS.choice((-1, 1)); barrier(P, dr, kd, g, inward=np.repeat(nrm[None], m_, 0), trees=13 if kd == "hedge" else 26)
    for q in g: GATES.append(P[q])
for e in w.net.edges:      # beside the roads, a new kind and a gate for every field
    if e.cls == "village": continue
    for sd in (1, -1):
        off = OFFC[e.id]; fine = np.arange(e.cut0 + 9, e.L - e.cut1 - 9, .5); p, t, _ = w.net.at(e, fine); r = rgt(t) * sd; Q = p[:, [0, 2]] + r * (e.c['hw'] + off); run = np.r_[0, np.cumsum(np.linalg.norm(np.diff(Q, axis=0), axis=1))]; F = fid(*(Q + r * 5).T)
        def side(kd, i0, i1):
            st = STEP[kd]; S = np.arange(run[i0] + st / 2, run[i1] - st / 2 + .2, st)
            if len(S) < 3: return
            P = np.stack([np.interp(S, run, Q[:, 0]), np.interp(S, run, Q[:, 1])], -1); d = np.stack([np.interp(S + 1, run, Q[:, 0]) - np.interp(S - 1, run, Q[:, 0]), np.interp(S + 1, run, Q[:, 1]) - np.interp(S - 1, run, Q[:, 1])], -1); d /= np.linalg.norm(d, axis=1)[:, None]; sm = np.interp(S, run, fine); rr = np.stack([np.interp(S, run, r[:, 0]), np.interp(S, run, r[:, 1])], -1)
            keep = (samp(E, P[:, 0], P[:, 1]) > off - .45) & (samp(ZONE, P[:, 0], P[:, 1]) > -1.) & (np.interp(sm, e.s, e.br.astype(float)) < .01)
            for a0, a1 in e.bridge: keep &= (sm < a0 - 9) | (sm > a1 + 9)
            n = len(S); g = [int(q) for q in np.arange(RS.uniform(.3, .6) * min(n, 34), n - 3, 30)] if n >= 8 else ([n // 2 - 1] if n >= 5 else []); g = [q for q in g if keep[max(q - 1, 0):q + 4].all()]; barrier(P, d, kd, g, keep, rr, trees=dict(country=15, lane=11, dirt=14)[e.cls] if kd == "hedge" else 0)
            for q in g: GATES.append(P[q])
        i = 0
        while i < len(fine):
            j = i
            while j + 1 < len(fine) and F[j + 1] == F[i]: j += 1
            if F[i] in FLD:
                h = style(F[i], e.id); st_ = samp(stony, *Q[(i + j) // 2]) > .32; tp = FLD[F[i]]['t']
                kd = {"lane": "wall_stone" if st_ and h < .75 else "hedge", "country": "wall_stone" if st_ else ("hedge" if h < .62 else ("fence_wood" if h < .84 or tp in (PAST, MEAD) else None)), "dirt": "hedge" if h < .28 else ("fence_wood" if tp in (PAST, MEAD) and h > .6 else None)}[e.cls]
                if kd: side(kd, i, j)
            i = j + 1
for (S_, kd, tr) in ((vz + 5, "hedge", 9), (fz - 1, "fence_wood", 0), (np.where(wood > 0, (.5 - wood) * 40, 40.) - 1.5, "wall_stone", 0)):      # round the village, the farms and the woods
    for p, closed in contours(blur2(S_.astype(np.float32), 1.5), 0., 60.):
        q = resample(resample(p, 12.), STEP[kd]); dr = np.gradient(q, axis=0); dr /= np.maximum(np.linalg.norm(dr, axis=1), 1e-6)[:, None]; oth = np.minimum.reduce([fz + (99 if kd == "fence_wood" else 0), vz + (99 if kd == "hedge" else 0), DS_ - 15, (lk - 1.1) * 140, top - 30]); keep = (samp(E, q[:, 0], q[:, 1]) > samp(OFF, q[:, 0], q[:, 1]) + .4) & (samp(oth, q[:, 0], q[:, 1]) > 0) & (samp(m, q[:, 0], q[:, 1]) < 1300) & (samp(D, q[:, 0], q[:, 1]) < (170 if kd == "wall_stone" else 1e9))
        barrier(q, dr, kd, list(range(int(RS.uniform(4, 14)), len(q) - 4, 27 if kd != "fence_wood" else 16)), keep, None, trees=tr)
HP = np.vstack(HP); TREEP = np.array(TREEP); print("hedge / wall / fence pieces", {k['name']: sum(len(r) for r in k['rows']) for k in w.kinds}, "%.1f km" % (len(HP) * 3.9 / 1000))
# can every field be reached? barriers on the 3 m grid, flood from the roads
blk = np.zeros((N, N), bool)
for t in np.arange(-2., 2.01, .8): p = HP[:, :2] + HP[:, 3:5] * t; blk[np.round((p[:, 1] - ORG) / CELL).astype(int).clip(0, N - 1), np.round((p[:, 0] - ORG) / CELL).astype(int).clip(0, N - 1)] = True
seen = (E < 0) & ~blk; ok = ~blk & (lk > 1.) & (wood < .5)
while True:
    c0 = seen.sum()
    for _ in range(40): a = seen.copy(); a[1:] |= seen[:-1]; a[:-1] |= seen[1:]; a[:, 1:] |= seen[:, :-1]; a[:, :-1] |= seen[:, 1:]; seen = a & ok
    if seen.sum() == c0: break
shut = [i for i, f in FLD.items() if seen.ravel()[f['px']].mean() < .5]; print("fields without a way in:", [(np.round(FLD[i]['c']).tolist(), FLD[i]['A']) for i in shut])
# ------------------------------------------------------------------ 6. village and farms
def mixc(a, b, t): return np.asarray(a) * (1 - t[..., None]) + np.asarray(b) * t[..., None]
kit("cottage_a", ((30, 110, 420), (50, 170, 800), (70, 230, 1200))); kit("cottage_b", ((30, 110, 420), (50, 170, 800), (70, 230, 1200))); kit("cottage_c", ((30, 110, 420), (50, 170, 800), (70, 230, 1200))); kit("church", ((50, 180, 1500), (90, 280, 2500), (110, 350, 3500))); kit("pub", ((40, 130, 600), (65, 200, 1000), (80, 250, 1500)))
kit("farmhouse", ((36, 130, 600), (60, 210, 1200), (80, 260, 1800))); kit("barn", ((40, 150, 700), (70, 240, 1500), (90, 300, 2200))); kit("silo", ((30, 120, 700), (55, 190, 1500), (70, 240, 2200))); kit("haystack", ((0, 120), (25, 190), (32, 280))); kit("bale", ((0, 80), (18, 140), (24, 220))); kit("lantern", ((0, 90), (26, 150), (34, 220)), shadow=False); kit("signpost", ((0, 90), (24, 150), (34, 220)), shadow=False)
houses = []; HS = dict(cottage_a=(4.9, 4, 7.), cottage_b=(6, 4, 6.5), cottage_c=(6, 3.8, 6.), church=(5, 11, 12), pub=(7.3, 5.6, 9.), farmhouse=(6.8, 7, 8.5), barn=(10, 6, 8.), silo=(2.4, 2.4, 11.))
def house(n, x, z, f, tol=1.9, gap=1.5):
    """front (-Z) looks along f"""
    hw, hd, h = HS[n]; f = np.asarray(f, float) / np.hypot(*f); yaw = np.arctan2(-f[0], -f[1]); r = np.array([-f[1], f[0]]); q = np.array([[x, z] + r * a * hw + f * b * hd for a in (-1, 0, 1) for b in (-1, 0, 1)]); g = w.ground(q[:, 0], q[:, 1]); R_ = min(hw, hd) + .35 * abs(hw - hd)
    if np.ptp(g) > tol or samp(E, q[:, 0], q[:, 1]).min() < 2.6 or any(np.hypot(x - o[0], z - o[1]) < R_ + o[4] + gap for o in houses): return False
    w.put(n, x, z, yaw, y=max(g.min() + .3, g.mean() - .1), custom=((len(houses) * 97) % 255 + 1) / 255.); w.occluder(x, z, hw, hd, yaw, h); houses.append((x, z, *f, R_, n)); return True
p = sq(66, 27); print("pub", house("pub", *p, -sq_u)); p = sq(33, -24); print("church", house("church", *p, sq_v)); CH = p
for u, n in ((45, "cottage_b"),): p = sq(u, 53); print(n, house(n, *p, -sq_v, gap=.1))
WALLP = []
for a, b, far in (("V1", "VC", 1e9), ("VC", "V3", 1e9), ("VC", "VN", 1e9), ("VC", "VS", 1e9), ("V1", "HF", 85), ("V3", "E1", 95), ("VN", "M1", 80), ("VN", "H1", 70), ("VS", "S1", 85)):
    e = w.edge(a, b); fw = e.a == a
    for sd in (1, -1):
        s = (e.cut0 if fw else e.cut1) + 11 + 4 * RS.rand(); s0 = s; mine = []
        while s < min(e.L - (e.cut1 if fw else e.cut0) - 9, far):
            n = ("cottage_a", "cottage_b", "cottage_c")[RS.randint(3)]; P_, t, _ = w.net.at(e, np.array([s if fw else e.L - s])); r = rgt(t[0]) * sd; q = P_[0, [0, 2]] + r * (e.c['hw'] + e.c['walk'] + HS[n][1] + 3.2 + 2.4 * RS.rand() + (2.5 if e.c['walk'] == 0 else 0)); y = RS.rand() * .12 - .06; f = -r; f = (f[0] * np.cos(y) - f[1] * np.sin(y), f[0] * np.sin(y) + f[1] * np.cos(y))
            if samp(square, *(q)) < .1 and np.hypot(*(q - CH)) > 15 and house(n, q[0], q[1], f): mine.append(s); s += 2 * HS[n][0] + 5 + 8 * RS.rand()
            else: s += 4
        S = np.arange(s0 - 3, min(e.L - 14, far + 6), 4.); P_, t, _ = w.net.at(e, S if fw else e.L - S); r = rgt(t) * sd; q = P_[:, [0, 2]] + r * (e.c['hw'] + (e.c['walk'] + .55 if e.c['walk'] else 2.9)); k = np.array([min([abs(s_ - c) for c in mine] + [99]) > 2.6 for s_ in S]) & (samp(E, q[:, 0], q[:, 1]) > (2.2 if e.c['walk'] else 2.)) & (samp(square, q[:, 0], q[:, 1]) < .02)
        if len(mine) and k.any(): k &= S < max(mine) + 11; row("wall_stone", q[k, 0], q[k, 1], t[k, 0], t[k, 1]); WALLP.append(q[k])
nv = len(houses); print("village houses", nv)
for (c, g), nm in zip(FARMS, ("Hill Farm", "Orchard Farm", "Brook Farm")):
    c = np.array(c); f = np.array(g) - c; f /= np.hypot(*f); r = np.array([-f[1], f[0]]); L_ = lambda a, b: c + r * a + f * b
    print(nm, house("farmhouse", *L_(-21, 12), f + r * .25, 3.), house("barn", *L_(20, 4), -r, 3.), house("barn", *L_(-6, -23), f, 3.), house("silo", *L_(14, -20), f, 3., .1), house("silo", *L_(19.5, -20), f, 3., .1))
    for a, b, s in ((-24, -16, 1.), (-27, -11, .85)): p = L_(a, b); w.put("haystack", p[0], p[1], RS.rand() * 6, s)
    q = np.array([L_(a, b) for a, b in ((8, -28), (9.5, -28), (6.5, -28), (27, 18), (27, 19.6))]); w.put("bale", q[:, 0], q[:, 1], np.arctan2(r[0], r[1]), 1.); p = L_(6, 33); w.put("lantern", p[0], p[1], 0.); w.lamp_pools([L_(6, 33), L_(-14, 14), L_(8, 4)], 16., (1., .74, .44), .8)
hp = np.array([h[:5] for h in houses]); lam = [r[3][:, [0, 2]] for r in w.along("lantern", classes=("village",), step=31, off=.45, side=0, clear=9)]; sql = np.array([sq(u, v) for u, v in ((8, 9), (34, 9), (56, 9), (8, 44), (56, 44), (32, 27))]); w.put("lantern", sql[:, 0], sql[:, 1]); w.lamp_pools(np.vstack(lam + [sql]), 15., (1., .74, .44), .95); w.lamp_pools(hp[:nv, :2] + hp[:nv, 2:4] * 6.5, 8., (1., .70, .38), .55)
for nm in ("VC", "E1", "K1", "N1", "P1", "F1", "HF", "S1", "S2", "L1", "R1", "L2", "VN", "VS", "H1", "M1"):
    nd = w.net.nodes[nm]; cs = [c for c in nd['corners'] if c['th'] < 2.9]
    if cs: c = max(cs, key=lambda c: abs(c['th'] - 1.9) * -1); k = len(c['P']) // 2; p = nd['p'] + c['P'][k] + c['nout'][k] * (2.2 if nm[0] != "V" else 3.0); w.put("signpost", p[0], p[1], np.arctan2(c['nout'][k][0], c['nout'][k][1]) + .4)
# ------------------------------------------------------------------ 7. trees
kit("oak", ((0, 20, 700), (18, 56, 1300), (26, 80, 2100)), density=(.8, 1., 1.)); kit("poplar", ((0, 22, 800), (20, 58, 1300), (28, 86, 2000))); kit("orchard", ((0, 20, 360), (17, 48, 620), (24, 72, 820)))
kit("oak_wood", ((9, 600), (18, 1100), (30, 1900)), piece="oak", first=1, shadow=False, density=(.6, .85, 1.)); kit("oak_road", ((0, 16, 600), (9, 42, 1100), (20, 66, 1900)), piece="oak", density=(.8, 1., 1.)); clearh = np.ones((N, N), np.float32); ways = np.ones((N, N), np.float32)
for h in houses: clearh = np.minimum(clearh, T(h[4] + 4, h[4] + 8, np.hypot(X - h[0], Z - h[1])))
view = T(420, 330, np.hypot(X + 400, Z + 462)) * T(-.25, .15, ((X + 400) * .70 + (Z + 462) * .71) / (np.hypot(X + 400, Z + 462) + 1))      # nothing tall in front of the viewpoint
inn = m < 1240; TREES = [w.scatter("oak_wood", np.where(inn, .80, .62 * T(1530, 1440, m) + .1) * (wood > .5) * clearh, step=9., road=17, slope_max=1.3, sizes=(.72, 1.25), tilt=0., sink=.25), w.scatter("oak_road", .85 * (wood > .5) * (E < 17) * clearh, step=9., road=4.6, slope_max=1.3, sizes=(.8, 1.2), tilt=0., sink=.25)]
w.scatter("poplar", .10 * (wood > .5) * inn * (DS_ < 90) + .34 * ((DS_ > 9) & (DS_ < 16)) * T(.45, .6, fbm(X / 60, Z / 60, 2, 55) * .5 + .5) + .22 * ((lk > 1.12) & (lk < 1.28)), step=7.5, road=5, slope_max=.8, sizes=(.6, 1.05), tilt=0., sink=.25)
q = TREEP[(samp(view, TREEP[:, 0], TREEP[:, 1]) < .3) & (samp(E, TREEP[:, 0], TREEP[:, 1]) > 2.6) & (samp(clearh, TREEP[:, 0], TREEP[:, 1]) > .9)]; s = RS.uniform(.52, .98, len(q)); w.put("oak", q[:, 0], q[:, 1], RS.rand(len(q)) * 6.28, s, sink=.15, custom=RS.rand(len(q))); TREES.append(np.c_[q, s]); print("hedgerow oaks", len(q))
TREES.append(w.scatter("oak", .30 * (vz < -8) * (E > 14) * clearh * (square < .01) + .02 * (TY == PAST) * (E > 12) * (1 - view), step=16, road=9, sizes=(.6, 1.), tilt=0., sink=.15)); TREES.append(w.scatter("orchard", .16 * (vz < -5) * (E > 9) * clearh * (square < .01), step=9, road=7, sizes=(.8, 1.2), tilt=0.))
p = sq(20, 27); w.put("oak", *p, 1., .85); TREES.append(np.array([[*p, .85]]))
for a, b, sd in (("HF", "V1", 1), ("L1", "S1", -1)):
    for r in w.along("poplar", edges=(w.edge(a, b).name,), step=13, off=7.5, side=sd, clear=26, sink=.2): pass
def infield(f, P, mg):
    k = (fid(P[:, 0], P[:, 1]) == f) & (samp(E, P[:, 0], P[:, 1]) > samp(OFF, P[:, 0], P[:, 1]) + mg) & (samp(ZONE, P[:, 0], P[:, 1]) > mg * .7)
    for n, c, sg in FLD[f]['hp']: k &= (P @ n - c) * sg > mg
    return k
def grid_in(f, su, sv, mg, jit=0.):
    F = FLD[f]; th = F['k'] * np.pi / 16; u = np.array([np.cos(th), np.sin(th)]); v = np.array([-u[1], u[0]]); x, z = xs[F['px']], zs[F['px']]; a, b = x * u[0] + z * u[1], x * v[0] + z * v[1]; A, B = np.meshgrid(np.arange(a.min(), a.max(), su), np.arange(b.min(), b.max(), sv)); A = A.ravel() + jit * (RS.rand(A.size) - .5); B = B.ravel() + jit * (RS.rand(B.size) - .5); P = A[:, None] * u + B[:, None] * v; return P[infield(f, P, mg)], th
kit("wheat", ((0, 50), (10, 66), (20, 100)), shadow=False, density=(.8, 1., 1.)); nw = 0
for i, f in FLD.items():
    if f['t'] == ORCH: P, th = grid_in(i, 7.5, 8.5, 5., .6); w.put("orchard", P[:, 0], P[:, 1], RS.rand(len(P)) * 6.28, RS.uniform(.85, 1.2, len(P)), custom=RS.rand(len(P))); TREES.append(np.c_[P, np.full(len(P), .4)])
    if f['t'] == STUB: P, th = grid_in(i, 27, 21, 9., 7.); w.put("bale", P[:, 0], P[:, 1], RS.rand(len(P)) * 6.28, RS.uniform(.98, 1.12, len(P)), tilt=.8, sink=.04)
    if f['t'] == WHEAT: P, th = grid_in(i, 3.35, 3.35, 2.6, .5); w.put("wheat", P[:, 0], P[:, 1], -th + np.pi / 2 * RS.randint(0, 4, len(P)), RS.uniform(1.04, 1.22, len(P)), tilt=.9, custom=.5, sink=.0); nw += len(P)
print("wheat", nw)
# ------------------------------------------------------------------ 8. light: trees, hedges and houses cast baked shadows
w.occ = np.full((N, N), -1e3) if w.occ is None else w.occ; w.occ = np.maximum(w.occ, np.where((wood > .75) & (E > 8), w.H + 9, -1e3)); H0 = w.H
def stamp(x, z, h, r):
    ci, cj = np.round((x - ORG) / CELL).astype(int), np.round((z - ORG) / CELL).astype(int)
    for dj in range(-2, 3):
        for di in range(-2, 3): i, j = (ci + di).clip(0, N - 1), (cj + dj).clip(0, N - 1); k = np.hypot(ORG + i * CELL - x, ORG + j * CELL - z) < r; np.maximum.at(w.occ, (j[k], i[k]), H0[j[k], i[k]] + np.broadcast_to(h, x.shape)[k])
t = np.vstack(TREES[2:]); stamp(t[:, 0], t[:, 1], t[:, 2] * 11, np.maximum(t[:, 2] * 5.2, 2.2)); stamp(HP[:, 0], HP[:, 1], HP[:, 2], np.full(len(HP), 1.6)); w.light(ao=.8)
ww = T(.3, .9, blur2(wood.astype(np.float32), 1.5)); w.lightmap[..., :3] *= (1 - ww * np.clip(.33 + .5 * noise(X / 7, Z / 7, 56), 0, .8))[..., None]; hd = np.zeros((N, N), np.float32); hd[np.round((HP[:, 1] - ORG) / CELL).astype(int).clip(0, N - 1), np.round((HP[:, 0] - ORG) / CELL).astype(int).clip(0, N - 1)] = (HP[:, 2] > 1); hs = np.clip(blur2(hd, .75) * 2.2, 0, 1); hn = np.clip(blur2(hd, 2.) * 5, 0, 1); w.lightmap[..., 3] *= 1 - .25 * hs
# ------------------------------------------------------------------ 9. colours, layers, surfaces
f1 = fbm(X / 190, Z / 190, 3, 71) * .5 + .5; f2 = fbm(X / 30, Z / 30, 3, 72) * .5 + .5; th = KD * np.pi / 16; ac = -np.sin(th) * X + np.cos(th) * Z
col = mixc((.335, .435, .165), (.40, .455, .20), T(.3, .7, f1)); pal = {PAST: ((.33, .45, .165), (.40, .47, .215)), MEAD: ((.41, .505, .185), (.47, .52, .235)), WHEAT: ((.70, .55, .27), (.76, .62, .33)), STUB: ((.72, .61, .37), (.77, .67, .44)), PLOU: ((.40, .285, .195), (.47, .345, .24)), YOUNG: ((.275, .43, .175), (.33, .46, .23)), ORCH: ((.34, .47, .17), (.39, .49, .20))}
for t, (a, b) in pal.items(): col = np.where((TY == t)[..., None], mixc(a, b, TV), col)
col = np.where((TY == MEAD)[..., None], col * (1 + .075 * np.clip(np.sin(ac * np.pi / 9) * 2.5, -1, 1))[..., None], col); col = np.where((TY == PAST)[..., None], mixc(col, (.46, .47, .23), T(.55, .8, f2) * .55), col); col = col * (.94 + .12 * f1)[..., None]
col = mixc(col, (.40, .43, .19), T(0, 4, 5 - E) * (TY > 1)); col = mixc(col, (.33, .27, .15), ww * .85 * T(150, 70, D)); col = mixc(col, (.265, .315, .13), ww * .9 * T(70, 150, D)); col = mixc(col, (.22, .30, .10), hs * .75); col = mixc(col, (.31, .39, .15), T(16, 9, DS_)); col = mixc(col, (.36, .33, .22), T(6.5, 4.2, DS_)); col = mixc(col, (.37, .36, .24), T(1.09, 1.0, lk))
col = mixc(col, (.36, .46, .18), (vz < -3) * (1 - np.clip(square + yard, 0, 1)) * .8); pull = T(17, 13, np.hypot(X - VP[0], Z - VP[1])); grav = np.maximum(np.maximum(yard, pull), T(1.3, .3, E + .8 * (f2 - .5))); col = mixc(col, (.52, .48, .39), np.maximum(yard, pull)); col = mixc(col, (.50, .48, .43), square); col = mixc(col, (.46, .43, .32), T(1.2, .2, E) * .6)
w.color = np.clip(np.dstack([blur2(col.astype(np.float32), .55), KD / 15.]), 0, 1).astype(np.float32); inside = T(1.5, 3., E) * (ZONE > -1) * (1 - hs * .9)
w.rock = np.maximum(((TY == WHEAT) * 1. + (TY == STUB) * .85 + (TY == YOUNG) * .8) * inside, square).astype(np.float32); w.gravel = np.maximum(grav, square).astype(np.float32); w.sand = np.clip((TY == PLOU) * inside + .8 * T(5.5, 4, DS_) + .85 * ww * T(.25, .6, f2), 0, 1).astype(np.float32)
cov = np.select([TY == PAST, TY == MEAD, TY == ORCH, TY >= 0], [.30 + .5 * T(.5, .75, f2), .72, .55, 0.], .55); cov = np.maximum(cov, .95 * T(6.5, 4., E) * (vz > 0)); cov = np.maximum(cov, hn * .95); cov = np.where(vz < 0, .25, cov); cov = np.where(ww > .5, .35, cov) * T(1.5, 2.5, E) * (1 - np.clip(grav + square, 0, 1)) * T(4.2, 6, DS_) * T(1., 1.05, lk) * clearh; w.cover = np.clip(cov, 0, 1).astype(np.float32)
w.surface[:] = SURF['grass']; w.surface[(E < 3.) | (yard > .5) | (square > .5) | (pull > .5)] = SURF['gravel']
w.info.update(base_layers=[1, 0], layers=[2, 3, 3], strata=[[.5, .48, .42]] * 6, verge_col=[.42, .41, .27], dirt_col=[.60, .50, .37], asphalt=.96, dust=True, dust_floor=45., shaders=dict(terrain="country_terrain", backdrop="country_backdrop", road="hills_road", cliff="desert_cliff"))
w.lightmap[..., 3] = np.maximum(w.lightmap[..., 3], ww * .92)      # inside the wood the sky light keeps most of its strength
# soft haze in the valley, thickest in the morning and evening; the shade is filled because the woods went nearly black with a low sun
w.info["tod"].update({
    "0": dict(e=.88, dust=[.0011, 32., .00014, 4.5], dust_col=[.70, .79, .88], dust_sun=[.92, .93, .90], fog=.0002, fogc=[.70, .79, .88], fill=[.74, .80, .84, .35]),
    "1": dict(sun=[1., .81, .55], e=1.10, gain=.78, scatter=.25, fog=.0004, fogc=[.80, .76, .68], fill=[.80, .78, .74, .55], dust=[.0030, 28., .00022, 8.], dust_col=[.76, .74, .70], dust_sun=[1., .84, .58], halo=.75, rays=.30),
    "2": dict(sun=[1., .58, .34], e=.95, scatter=.25, fog=.0004, fogc=[.58, .49, .50], fill=[.62, .57, .62, .55], dust=[.0030, 26., .00026, 7.], dust_col=[.54, .47, .52], dust_sun=[1., .62, .38], halo=.65, rays=.20),
    "3": dict(dust=[.0022, 45., .0007, 8.], dust_col=[.72, .76, .78], dust_sun=[.77, .80, .80], fog=.0008, fogc=[.72, .76, .78]),
    "4": dict(e=.36, amb=.95, dust=[.0018, 26., .00022, 6.], dust_col=[.085, .095, .14], dust_sun=[.12, .13, .18], fogc=[.085, .095, .14])})
cc = w.color; w.color = cc[..., :3]; w.preview(os.path.join(sys.argv[1] if len(sys.argv) > 1 else RAW, "country_map.png")); w.color = cc
# ------------------------------------------------------------------ 10. verges, flowers, undergrowth
V = "res://world/gen/veg.res:"; GV = dict(mat="leaf", tex="ground_veg", shadow=False)
w.kind("verge", [V + "grass_1"], ranges=((32,), (60,), (90,)), params=dict(tint=[1.15, 1.35, .85], sat=.8, cols=[2, 3, 0, 2], ucell=.25, cut=.4), density=(.45, .85, 1.), **GV); w.kind("shrub", [V + "shrub_0"], ranges=((60,), (110,), (170,)), params=dict(tint=[1.0, 1.05, .8], sat=.8, cols=[0, 1, 3, 1], ucell=.25, cut=.4), density=(.5, .85, 1.), **GV)
kit("flowers", ((26,), (45,), (62,)), solid=False, shadow=False, density=(.5, .85, 1.)); kit("fern", ((14,), (24,), (38,)), first=1, solid=False, shadow=False, density=(.4, .5, .9))
op = (1 - np.clip(square + yard + pull, 0, 1)) * (vz > 2) * T(5, 8, DS_) * (lk > 1.04)
w.scatter("verge", op * np.maximum(.75 * T(4.2, 2.6, E), .55 * hn * (E > 2) * (TY != PAST)), step=2.6, road=1.1, slope_max=.8, sizes=(.55, 1.15), sink=.05, cap=24000); w.scatter("verge", ((DS_ > 5) & (DS_ < 11)) * .8 + ((lk > 1.01) & (lk < 1.09)) * .9, step=2.6, road=2, slope_max=1.2, sizes=(.8, 1.5), sink=.05)
fl = T(.52, .68, fbm(X / 42, Z / 42, 2, 73) * .5 + .5); w.scatter("flowers", op * fl * (.75 * T(3.8, 2.4, E) + .35 * hn * (TY >= 0) * (TY != PLOU) + .16 * (TY == MEAD) * (D < 60)), step=2.4, road=1.0, slope_max=.7, sizes=(.6, 1.05), sink=.04, cap=16000)
w.scatter("shrub", (.10 * (ww > .5) + .32 * ((ww > .1) & (ww < .6)) + .10 * hn) * (D < 260) * op, step=6, road=3.2, slope_max=1., sizes=(.8, 1.9), sink=.08); w.scatter("fern", .65 * (ww > .55) * T(.35, .6, f2) * T(70, 30, D), step=2.7, road=1.6, slope_max=1., sizes=(.7, 1.35), sink=.03)
w.ground_cover("tufts", V + "grass_1", range=(0, 28, 42), per_m2=1.7, cells=(2, 3), tex="ground_veg", tint=(.88, 1.08, .62), scale=(.19, .48), wind=.8)
# ------------------------------------------------------------------ 11. water, bridges, jetty
an = np.linspace(0, 2 * np.pi, 41)[:-1]; w.lake(WL, [(LC[0] + 175 * 1.16 * np.cos(a), LC[1] + 125 * 1.16 * np.sin(a)) for a in an], deep=(.045, .13, .13), shallow=(.16, .24, .17))
ss = np.linspace(0, SLEN * .985, 150); c = np.stack([np.interp(ss, np.linspace(0, SLEN, len(ST)), ST[:, i]) for i in (0, 1)], -1); t = np.gradient(c, axis=0); t /= np.linalg.norm(t, axis=1)[:, None]; r = rgt(t); y = slev(ss); Lp = np.vstack([np.c_[c[:, 0] + r[:, 0] * 8.6, y, c[:, 1] + r[:, 1] * 8.6], np.c_[c[:, 0] - r[:, 0] * 8.6, y, c[:, 1] - r[:, 1] * 8.6][::-1]])
w.water.append(dict(kind="lake", shader="water", level=WL, poly=Lp, deep=[.08, .16, .13], shallow=[.20, .25, .17])); w.water_level = lambda: np.maximum(np.where(lk < 1.16, WL, -1e3), np.where(DS_ < 9, SL, -1e3))
STONE = (.52, .49, .42, 1.)
def stone_arch(e, a0, a1):
    """side walls with one round arch and the vault under the road"""
    S = np.linspace(a0, a1, 25); P, t, b = w.net.at(e, S); r = rgt(t); o = e.c['hw'] + .64; mid = (a0 + a1) / 2; gb = min(float(w.ground(q[0], q[2])) for q in P); crown = P[len(P) // 2, 1] - 1.3; hs_ = min((a1 - a0) / 2 - 3.2, 6.); sp = gb - .4; x = (S - mid) / hs_; arc = np.where(np.abs(x) < 1, sp + (crown - sp) * np.sqrt(np.maximum(1 - x * x, 0)), sp - 1.); mb = MB(); s_ = S - a0
    for sd in (1, -1):
        A = np.stack([P[:, 0] + r[:, 0] * o * sd, P[:, 1] - 1.0 - b * o * sd, P[:, 2] + r[:, 1] * o * sd], -1); B = A.copy(); B[:, 1] = np.minimum(arc, A[:, 1] - .02); V_ = np.stack([A, B], 1); n_ = np.stack([r[:, 0] * sd, r[:, 0] * 0, r[:, 1] * sd], -1)[:, None].repeat(2, 1); mb.grid(V_, n_, np.stack([np.stack([s_, s_], 1), -V_[..., 1]], -1), STONE, (5, 0), flip=np.dot(np.cross(V_[13, 1] - V_[12, 0], V_[13, 0] - V_[12, 0]), n_[12, 0]) < 0)
    k = np.where(np.abs(x) < 1.02)[0]; V_ = np.stack([np.stack([P[k, 0] + r[k, 0] * q, arc[k], P[k, 2] + r[k, 1] * q], -1) for q in (o, -o)], 1); n_ = np.zeros_like(V_); n_[..., 1] = -1; mb.grid(V_, n_, np.stack([np.stack([s_[k], s_[k]], 1), np.broadcast_to([0, 2 * o], (len(k), 2))], -1), (.33, .31, .27, 1), (5, 0), flip=np.dot(np.cross(V_[2, 1] - V_[1, 0], V_[2, 0] - V_[1, 0]), [0, -1, 0]) < 0); w.static('struct', mb, P[12, [0, 2]])
w.structures(pier=1000., col=STONE, rails=False)
for e in w.net.edges:
    for a0, a1 in e.bridge:
        print("bridge", e.name, round(a0), round(a1)); stone_arch(e, a0, a1)
        for sd in (1, -1):
            for lo, hi in ((a0 - 12.3, a0 - .3), (a1 + .3, a1 + 12.3)): S = np.arange(lo + 2, hi, 4.); P_, t, _ = w.net.at(e, S); fl_ = np.abs(S - (a0 if lo < a0 else a1)) / 12 * 1.8; q = P_[:, [0, 2]] + rgt(t) * sd * (e.c['hw'] + .55 + fl_)[:, None]; row("wall_stone", q[:, 0], q[:, 1], t[:, 0], t[:, 1])
for (mt, *_), mb in w.tiles.t.items():
    if mt == 'struct': mb.uv2 = [np.where(np.asarray(q) == 6, 5, q).astype(np.float32) for q in mb.uv2]      # stone, not concrete
kit("pier", ((30, 100, 300), (42, 138, 380), (42, 138, 500)), shadow=False); kit("boat_row", ((0, 90, 200), (30, 110, 300), (37, 124, 400)), shadow=False)
a = 2.75; sh_ = np.array([LC[0] + 175 * np.cos(a), LC[1] + 125 * np.sin(a)]); di = np.array(LC) - sh_; di /= np.hypot(*di)
g = np.arange(-20, 60, .5); p = sh_ + di * g[:, None]; g0 = g[np.where(w.ground(p[:, 0], p[:, 1]) < WL - .1)[0][0]]
for i in range(3): p = sh_ + di * (g0 + 1 + 6 * i); w.put("pier", p[0], p[1], np.arctan2(di[0], di[1]), y=WL)
for q, yw in ((g0 + 9, .1), (g0 + 14, -.15)): p = sh_ + di * q + np.array([-di[1], di[0]]) * 3.1; w.put("boat_row", p[0], p[1], np.arctan2(di[0], di[1]) + yw, y=WL)
# ------------------------------------------------------------------ 12. places, far land
w.place_on("Village Square", "V1", "VC", .55); w.place("Beacon Hill", VP[0] + 7, VP[1] + 9, (60, 30)); w.place_on("Oak Wood", "K1", "N1", .22); w.place_on("Stone Bridge", "V3", "E1", .30); w.place_on("Green Lane", "VS", "S1", .45); w.place_on("Lakeside", "L2", "L1", .45, back=True); w.place_on("Harvest Track", "VS", "S2", .42); w.place_on("Orchard Farm", "L1", "S1", .72)
def back(x, z):
    r = np.hypot(x, z); q = np.maximum(np.abs(x), np.abs(z)); ed = np.where(q < 1537, samp(w.H, x, z), samp(w.H, np.clip(x * 1534 / q, -1534, 1534), np.clip(z * 1534 / q, -1534, 1534))); f = 62 + 58 * fbm(x / 1100, z / 1100, 3, 90) + T(2600, 9000, r) * (90 + 190 * (fbm(x / 2700, z / 2700, 3, 91) * .5 + .5)); k = T(1537, 2150, q); return ed * (1 - k) + f * k
def backcol(x, z, y, ny): q = np.maximum(np.abs(x), np.abs(z)); c = np.empty(x.shape + (3,)); c[:] = (1, 1, 1); return c
w.backdrop(back, backcol)
b = w.backdrop_mesh.a; q = np.maximum(np.abs(b[0][:, 0]), np.abs(b[0][:, 2])); b[4] = b[4].copy(); b[4][:, 3] = np.clip(T(2100, 1600, q) * .95 + .12 + .25 * (noise(b[0][:, 0] / 1500, b[0][:, 2] / 1500, 95)), 0, 1)
w.write(["V1", "VC", "V3", "E1", "K1", "N1", "P1", "F1", "HF"], spawn=300.)
