"""Hill Town: an Indian-style hill station on a ridge, two ghat roads with hairpins, tea gardens, a waterfall and a misty river valley."""
from ow import *
w = World("hills", seed=17, suns=[(-.37, .559, 47.9), (-.62, .78, 17.), (.93, .36, 7.5), (-.4, .9, 40.7), (-.37, .559, 47.9)]); T = smoothstep; RS = np.random.RandomState(31)
# ------------------------------------------------------------------ 1. road graph
w.road_class("ghat", hw=3.9, walk=0., sh=1.7, r=12., rank=3, grade=.125, l=26., vd=12., bmax=.045, centre='white', edge=1, lanes=1, look=0, surface=0); w.road_class("bazaar", hw=4.1, walk=2.2, r=8.5, l=30., rank=3, grade=.09)
w.road_class("gali", hw=2.9, walk=0., sh=1.1, r=7., l=26., rank=2, centre='none', grade=.12); w.road_class("lane", hw=2.4, walk=0., sh=.9, r=10., grade=.13, l=26., vd=10., bmax=.03, centre='none', edge=0, rank=2); w.road_class("dirt", hw=2.6, sh=1.6, r=9., grade=.12, l=40.)
for k in ("highway", "avenue", "street", "country"): del w.net.cls[k]
ND = dict(V0=(-884, 850, 78), V1=(-250, 1075, 63), V2=(430, 905, 60), TW=(-330, 30, 226), TC=(-70, -10, 231), TB=(175, -62, 231), TE=(352, -20, 227), EG=(640, 52, 209), E1=(430, -410, 247), E2=(250, -770, 261), N1=(-70, -1010, 266), W1=(-560, -890, 262), VP=(-640, -215, 252), K1=(-130, -470, 266), L1=(1010, -265, 206))
for n, (x, z, y) in ND.items(): w.node(n, x, z, y=float(y))
def belt(a, b, C):
    """road line through bends (x, z, r). |r| < 40: a circle round x, z, + = right-hand, for hairpins. Larger: the corner at x, z rounded with that radius. Returns points and the bend radius at each"""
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
LINE = {}
def R(a, b, cls, C=(), name=None, ys=None, smooth=5.):
    """ys: heights at circles, None = evenly climbing, flatter in the tight bends"""
    P, K = belt(ND[a][:2], ND[b][:2], C); s = np.r_[0, np.cumsum(np.hypot(*np.diff(P, axis=0).T))]; f = np.where(np.minimum(K[1:], K[:-1]) < 40, .55, 1.); f = np.where((s[1:] < 24) | (s[1:] > s[-1] - 24), .5, f); c = np.r_[0, np.cumsum(np.diff(s) * f)]; c /= c[-1]; h = [ND[a][2]] + [q for _, q in (ys or [])] + [ND[b][2]]; hs = [0.] + [q for q, _ in (ys or [])] + [1.]; y = np.interp(c, hs, h); LINE[a, b] = (P, y, s)
    i = np.linspace(0, len(P) - 1, min(len(P), 400)).astype(int); return w.road(a, b, cls, [tuple(q) for q in P[1:-1]], name=name or a + "-" + b, smooth=smooth, ys=list(zip(s / s[-1], y)))
# main loop: valley, west ghat, bazaar, east ghat
R("V1", "V0", "ghat", [(-430, 1085, 120), (-640, 1000, 120), (-862, 985, 75)], "Valley Road", ys=[(.5, 65.5)])
R("V0", "TW", "ghat", [(-878, 757, 48), (-592, 775, -19), (-872, 694, 19), (-602, 612, -19), (-884, 524, 20), (-690, 420, -70), (-560, 262, 60), (-520, 72, 60)], "West Ghat")
R("TW", "TC", "bazaar", [(-200, 30, -160)], "Bazaar Road"); R("TC", "TB", "bazaar", [(50, -60, 200)], "Clock Tower Road"); R("TB", "TE", "bazaar", [], "Station Road")
R("TE", "EG", "ghat", [(470, 60, -90)], "East Ghat"); R("EG", "V2", "ghat", [(846, 130, 21), (560, 222, -20), (905, 330, 21), (596, 436, -20), (850, 560, 90), (590, 705, -80)], "Forest Ghat")
R("V2", "V1", "ghat", [(262, 938, -140), (60, 1062, 170)], "River Road")
# upper loop: tea gardens, waterfall, viewpoint
R("TB", "E1", "ghat", [(330, -210, -110), (380, -320, 80)], "Estate Road"); R("E1", "E2", "ghat", [(380, -560, -90), (330, -680, 60)], "Factory Road"); R("E2", "N1", "ghat", [(90, -850, -90)], "Pine Road")
R("N1", "W1", "ghat", [(-250, -1000, -120), (-400, -900, 90)], "Ridge Road"); R("W1", "VP", "ghat", [(-790, -760, -80), (-940, -560, -70), (-860, -400, -60)], "Waterfall Road", ys=[(.55, 239.)]); R("VP", "TW", "ghat", [(-520, -90, -60), (-374, -96, 60)], "Viewpoint Road")
# narrow ones
R("TW", "TE", "gali", [(-314, 126, -46), (-60, 128, -140), (180, 90, 120), (290, 60, -40)], "Lower Lane", ys=[(.30, 213.), (.62, 213.)])
R("TC", "K1", "lane", [(-40, -190, -80), (-150, -330, 70)], "School Lane"); R("K1", "E2", "lane", [(30, -560, 60), (90, -690, -60)], "Garden Lane"); R("K1", "W1", "lane", [(-330, -480, 60), (-400, -680, -70)], "Silver Oak Lane")
R("E1", "L1", "lane", [(600, -470, 60), (720, -340, -50), (880, -390, 60)], "Lower Garden Lane"); R("L1", "EG", "lane", [(1020, -90, 45), (800, -60, 60)], "Spice Lane"); R("V2", "L1", "dirt", [(720, 905, -90), (1020, 830, -80), (1130, 560, 120), (1110, 150, -120), (1170, -130, 70)], "Forest Track")
w.exit("south", "V2", (470, 1345), 174., y=80., to="country", to_exit="north", col=(.62, .58, .50, 1.), verge=(.44, .41, .30)); w.exit("north", "N1", (-92, -1335), 357., to="snow", to_exit="south", col=(.60, .58, .54, 1.), verge=(.44, .41, .30))
# ------------------------------------------------------------------ 2. ground before roads: a smooth field through the roads and chosen heights
WL = 54.; LC = (110., 825.); STP = [(-430, -625), (-600, -590), (-730, -545), (-812, -520), (-846, -512), (-868, -506), (-915, -492), (-985, -455), (-1045, -340), (-1075, -120), (-1085, 160), (-1090, 420), (-1065, 660), (-1010, 880), (-930, 1035), (-800, 1070), (-705, 1015), (-640, 915), (-500, 868), (-320, 868), (-170, 835), (0, 828)]; ST = spline(STP, 6.); SLEN = np.r_[0, np.cumsum(np.hypot(*np.diff(ST, axis=0).T))]
_k = lambda *p: float(SLEN[np.hypot(ST[:, 0] - p[0], ST[:, 1] - p[1]).argmin()])
FTOP, FBOT = _k(-846, -512), _k(-852, -510)      # lip and foot of the waterfall
SK = [0, _k(-600, -590), FTOP, FBOT + 3, _k(-915, -492), _k(-985, -455), _k(-1045, -340), _k(-1085, 160), _k(-1090, 420), _k(-1010, 880), _k(-800, 1070), _k(-640, 915), _k(-320, 868), _k(-170, 835), SLEN[-1]]; SV = [304, 292, 281, 237.5, 231, 216, 190, 150, 118, 72, 61, 57.5, 55, WL + .1, WL]
def slev(s): return np.interp(s, SK, SV)
def lakef(x, z): return np.hypot((x - LC[0]) / 235., (z - LC[1]) / 98.) + .10 * noise(x / 90, z / 90, 5)
C = []
for P, y, s in LINE.values(): q = np.linspace(20, s[-1] - 20, max(int(s[-1] / 42), 2)); C += list(np.c_[np.interp(q, s, P[:, 0]), np.interp(q, s, P[:, 1]), np.interp(q, s, y)])
for n, (x, z, y) in ND.items(): C.append((x, z, y))
C += [(150, -480, 284), (-430, -540, 318), (-300, -760, 300), (-330, -280, 292), (640, -640, 268), (520, -230, 262), (820, -560, 262), (180, -240, 252), (560, -900, 300), (-1180, -760, 330), (-1230, -300, 300), (-1250, 200, 250), (-1220, 700, 180), (1240, -500, 240), (1250, 0, 220), (1270, 500, 170), (-820, 60, 175), (-1000, -60, 170), (1200, 1050, 90), (0, 480, 118), (-250, 480, 120), (250, 480, 122), (-60, 690, 72), (200, 690, 73), (-330, 740, 74), (110, 825, 53), (300, 830, 55), (-60, 830, 55), (-700, -560, 298), (-560, -560, 312), (-60, 270, 178), (200, 250, 172), (-330, 260, 175),
      (-900, 1230, 110), (-500, 1230, 100), (200, 1230, 95), (600, 1230, 90), (-100, 1230, 82), (300, -1250, 310), (-400, -1250, 320), (900, -1200, 300), (-1000, -1200, 360)]
C += [(x, z, float(v) + 3.) for x, z, v, q in zip(ST[::9, 0], ST[::9, 1], slev(SLEN[::9]), SLEN[::9]) if q > FBOT + 60 and x < -100]
C = np.array(C, float); P_ = C[:, :2] / 1000.
def _u(r2): return .5 * r2 * np.log(r2 + 1e-9)
def _tps(reg=6e-4):
    n = len(P_); K = _u(((P_[:, None] - P_[None]) ** 2).sum(-1)) + np.eye(n) * reg; A = np.block([[K, np.ones((n, 1)), P_], [np.ones((1, n)), np.zeros((1, 3))], [P_.T, np.zeros((2, 3))]]); s = np.linalg.solve(A, np.r_[C[:, 2], 0, 0, 0])
    g = np.clip(ORG + np.arange(257) * 12., -1330, 1330) / 1000; X, Z = np.meshgrid(g, g); o = s[n] + s[n + 1] * X + s[n + 2] * Z
    for i in range(n): o = o + s[i] * _u((X - P_[i, 0]) ** 2 + (Z - P_[i, 1]) ** 2)
    c = np.arange(N) * .25; x, z = np.meshgrid(c, c); i = x.astype(int); j = z.astype(int); u, v = x - i, z - j; return blur2(((o[j, i] * (1 - u) + o[j, i + 1] * u) * (1 - v) + (o[j + 1, i] * (1 - u) + o[j + 1, i + 1] * u) * v).astype(np.float32), 3.)
FLD = _tps(); w.log("field %d points, %.0f .. %.0f" % (len(C), FLD.min(), FLD.max()))
def edgef(x, z): return (np.abs(x / 1500.) ** 5 + np.abs(z / 1500.) ** 5) ** .2 * 1500 + 70 * fbm(x / 430, z / 430, 2, 41) + 22 * fbm(x / 110, z / 110, 2, 42)
def rimh(x, z): a = np.arctan2(-x, z); return (150 + 60 * noise(x / 500, z / 500, 6)) * (1 - .45 * np.exp(-((a - .75) / .5) ** 2))      # lower in the south-west, where the view goes out
def base(x, z): x, z = np.asarray(x, float), np.asarray(z, float); return samp(FLD, x, z) + rimh(x, z) * T(1255, 1500, edgef(x, z))
w.solve_roads(base); X, Z = w.X.astype(float), w.Z.astype(float)
for e in w.net.edges + w.net.exits:
    i = np.abs(e.slope).argmax(); k = np.abs(e.k); print('  %-18s %-6s L %4.0f steepest %4.1f%% at %4.0f  y %.0f..%.0f  min radius %.0f' % (e.name, e.cls, e.L, e.slope[i] * 100, e.s[i], e.y[0], e.y[-1], 1 / max(k[(e.s > e.lead0 + 30) & (e.s < e.L - e.lead1 - 30)].max(initial=1e-4), 1e-4)))
STAGE = os.environ.get("STAGE", "")
if STAGE == "layout":
    out = sys.argv[1]; H = w.H; w.color[:] = np.where((np.floor(H / 10) % 2 == 0)[..., None], (.42, .52, .30), (.36, .46, .26)); w.color[polyline_dist(X, Z, ST[::3])[0] < 6] = (.2, .4, .6); w.color[lakef(X, Z) < 1] = (.2, .4, .6); w.lightmap = np.ones((N, N, 4), np.float32); w.hole = np.zeros((N, N), bool); w.preview(os.path.join(out, "layout.png")); sys.exit()
# ------------------------------------------------------------------ 3. shape the land
def erode(U, fix, h, cap, cell, K, m=.45, it=34):
    """stream-power erosion (as in snow.py): uplift U per step where not fixed, water cuts down, slopes stay under cap"""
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
_d = np.maximum(np.hypot((X + 792) / 1.25, Z + 524) - 42, 0); FLD = np.maximum(FLD, 287.5 - .85 * _d + 2.5 * noise(X / 24, Z / 24, 16)); FLD = blur2(FLD.astype(np.float32), 1.)      # a shoulder of high ground: the stream falls over its edge
EN = 420; EC = 9.6; EO = -2016.; g_ = EO + np.arange(EN) * EC; Xe, Ze = np.meshgrid(g_, g_)      # wider than the map: the far ring starts from it
De = samp(w.Dall, Xe, Ze) + np.maximum(np.maximum(np.abs(Xe), np.abs(Ze)) - 1536, 0); sd_, ss_ = polyline_dist(X, Z, ST[::2]); SL = slev(ss_); lk = lakef(X, Z); low = samp(FLD, Xe, Ze); me = edgef(Xe, Ze); up = T(1215, 1420, me); rh = rimh(Xe, Ze)
U = 6. * up * T(10, 60, De) * rh / 150 * (1 + .5 * noise(Xe / 260, Ze / 260, 50)) + 1.3 * T(26, 90, De) * T(20, 60, samp(sd_, Xe, Ze)) * T(1., 1.4, samp(lk, Xe, Ze)); fix = U < .12
cap = (.95 + .25 * noise(Xe / 170, Ze / 170, 51) + .2 * fbm(Xe / 60, Ze / 60, 2, 49)) * (.35 + .65 * T(8, 110, De)); EH = low + 5. * fbm(Xe / 95, Ze / 95, 3, 47) * T(14, 70, De) * T(1., 1.3, samp(lk, Xe, Ze)); EH = erode(U, fix, EH, cap, EC, np.full_like(Xe, .55)); w.log("eroded, top %.0f" % EH.max()); EH = blur2(EH.astype(np.float32), .7)
def esamp(x, z):
    fx = np.clip((x - EO) / EC, 0, EN - 1.001); fz = np.clip((z - EO) / EC, 0, EN - 1.001); i = fx.astype(int); j = fz.astype(int); u, v = fx - i, fz - j; return (EH[j, i] * (1 - u) + EH[j, i + 1] * u) * (1 - v) + (EH[j + 1, i] * (1 - u) + EH[j + 1, i + 1] * u) * v
mt = blur2((esamp(X, Z) - FLD).astype(np.float32), 1.2) * T(5, 34, w.D); w.H = FLD + mt + (1.1 * fbm(X / 38, Z / 38, 3, 12) + .5 * fbm(X / 13, Z / 13, 2, 13)) * T(5, 30, w.E) * T(1., 1.3, lk)
# the stream: a gully above the fall, a gorge below it, wider and gentler in the valley
bw = np.interp(ss_, SK, [1.6, 1.8, 2.2, 8.5, 4.2, 3.6, 3.6, 4, 4.5, 5, 6, 6.5, 8, 14, 20]) + .8 * noise(ss_ / 30, ss_ * 0, 14); bs = np.interp(ss_, SK, [.5, .5, .55, 1.5, .8, .7, .6, .5, .5, .4, .35, .35, .3, .2, .15]); bed = SL - .7 + np.maximum(sd_ - bw, 0) * bs + .9 * noise(X / 11, Z / 11, 15) * T(1, 8, sd_ - bw)
w.H = np.minimum(w.H, bed + .006 * np.maximum(sd_ - 45, 0) ** 2); fl = T(FBOT + 22, FBOT - 2, ss_) * T(26, 10, sd_)
k = T(1.10, .55, lk); w.H = np.where(lk < 1.10, np.minimum(w.H, WL + 6 * T(1., 1.1, lk)) * (1 - T(1.08, .98, lk)) + (WL - .25 - 3.2 * k) * T(1.08, .98, lk), w.H)
for x in w.exits:      # open cuttings to the tunnels, not trenches
    e_ = x['e']; d_, s_ = polyline_dist(X, Z, e_.p[::4].tolist() + [e_.p[-1].tolist()]); al = (X - x['p'][0]) * x['d'][0] + (Z - x['p'][1]) * x['d'][1]; w.H = np.minimum(w.H, np.interp(s_, e_.s, e_.y) + 2.5 + .62 * np.maximum(d_ - 11, 0) + .0022 * np.maximum(d_ - 50, 0) ** 2 + .8 * np.maximum(al - 3, 0))
w.bridges(gap=2.4, min_len=12., margin=4., skip=(), area=sd_ < 26); w.carve(); E, D = w.E, w.Dall
def leaks():
    """can a car climb out of the hills? flood fill over slopes under 34 degrees"""
    q = w.H[::2, ::2]; ok = blur2(np.hypot(*np.gradient(q, 6.)).astype(np.float32), .7) < .67; f = np.zeros_like(ok); f[int((-10 - ORG) // 6), int((-70 - ORG) // 6)] = True; n = 0
    f |= (w.D[::2, ::2] < 3) & ok
    while f.sum() != n:
        n = f.sum()
        for _ in range(12): f[1:] |= f[:-1]; f[:-1] |= f[1:]; f[:, 1:] |= f[:, :-1]; f[:, :-1] |= f[:, 1:]; f &= ok
    j, i = np.where(f); m = np.maximum(np.abs(ORG + i * 6), np.abs(ORG + j * 6)); k = m > 1490; print("reachable %.0f %%, points at the map edge: %d" % (f.mean() * 100, k.sum()), [(int(ORG + a * 6), int(ORG + b * 6)) for a, b in list(zip(i[k], j[k]))[::max(1, k.sum() // 8)]])
leaks()
if STAGE == "land":
    out = sys.argv[1]; w.color[:] = (.36, .46, .24); sl_ = w.slope(); w.color[sl_ > .8] = (.45, .42, .36); w.color[(sd_ < bw + 1) | (lk < 1)] = (.2, .4, .6); w.light(); w.preview(os.path.join(out, "land.png"), 0); sys.exit()
# ------------------------------------------------------------------ 4. level places, retaining walls
NAMED = {e.name: e for e in w.net.edges}
def spot(name, f, side, off):
    """point beside a road: f = share of its length, side +1 right / -1 left, off = metres outside the asphalt"""
    e = NAMED[name]; p, t, _ = w.net.at(e, np.array([f * e.L])); r = rgt(t[0]) * side; return p[0, [0, 2]] + r * (e.c['hw'] + off), t[0], r, float(p[0, 1])
def lpad(c, u, hl, hw_, y, blend=9., g=0.):
    """rectangle beside a road: centre, direction, half length, half width, climb g along the road. Level with the road at its edge"""
    v = np.array([-u[1], u[0]]); a = np.abs((X - c[0]) * u[0] + (Z - c[1]) * u[1]) - hl; b = np.abs((X - c[0]) * v[0] + (Z - c[1]) * v[1]) - hw_; d = np.maximum(a, b); al = (X - c[0]) * u[0] + (Z - c[1]) * u[1]; yp = y + g * np.clip(al, -hl - 6, hl + 6); near_ = np.abs(w.YR - yp) < 6; yp = np.where(near_, w.YR - .05 + (yp - w.YR + .05) * T(1.5, 8., E), yp); k = T(blend, 0, d) * T(1.0, 2.8, E); w.H = w.H * (1 - k) + yp * k; return d
PADS = np.full((N, N), 1e3)
def climb(name, f, half): e = NAMED[name]; p, _, _ = w.net.at(e, np.clip([f * e.L - half, f * e.L + half], 0, e.L)); return float(p[1, 1] - p[0, 1]) / (2 * half)
gy = lambda q: float(w.ground(q[0], q[1]))
q, t_, r_, y_ = spot("Station Road", .52, -1, 19.); STAND = (q, t_, r_, y_); PADS = np.minimum(PADS, lpad(q, t_, 31, 16.5, y_ + .06, 14., climb("Station Road", .52, 30)))      # bus stand: room for a full circle
q, t_, r_, y_ = spot("Clock Tower Road", .20, 1, 17.); SQ = (q, t_, r_, y_); PADS = np.minimum(PADS, lpad(q, t_, 17, 14.5, y_ - .02, 10.))      # clock square, open to the valley
STOPS = [("West Ghat", .60, 1), ("Forest Ghat", .86, 1), ("Estate Road", .72, -1), ("Factory Road", .80, 1), ("Ridge Road", .50, -1), ("River Road", .55, -1), ("Valley Road", .28, 1), ("Waterfall Road", .60, 1)]; LAY = []
for n_, f_, s_ in STOPS: q, t_, r_, y_ = spot(n_, f_, s_, 4.2); LAY.append((q, t_, r_, y_)); PADS = np.minimum(PADS, lpad(q, t_, 12.5, 3.4, y_ - .06, 7., climb(n_, f_, 12)))
q, t_, r_, y_ = spot("Viewpoint Road", .045, 1, 9.); VIEW = (q, t_, r_, y_); PADS = np.minimum(PADS, lpad(q, t_, 17, 7.5, y_ - .06, 6., climb("Viewpoint Road", .045, 14)))      # viewpoint terrace
q, t_, r_, y_ = spot("Factory Road", .97, 1, 24.); FAC = (q, t_, r_, y_); PADS = np.minimum(PADS, lpad(q, t_, 30, 17, y_ - .02, 14.))
WALLS = []; OCC = np.zeros((N, N), bool); STONE = (.60, .58, .53, 1.); nat = w.nat; eid = w.R[w.IX][..., 8].astype(int)
for e in w.net.edges:
    if e.cls not in ("ghat", "lane"): continue
    S = np.arange(e.cut0 + 16, e.L - e.cut1 - 16, 4.); P_, t, b = w.net.at(e, S); kk = np.interp(S, e.s, smooth_open(e.k, 4.) if e.n > 12 else e.k); w0 = e.c['hw'] + 2.7
    for sd in (1, -1):
        r = rgt(t) * sd; q = P_[:, [0, 2]] + r * (w0 + 5); rise = samp(nat, q[:, 0], q[:, 1]) - P_[:, 1]; pad = samp(np.minimum(PADS, 60).astype(np.float32), q[:, 0], q[:, 1]); inner = kk * sd > 1 / 45.      # curving towards this side
        q2 = P_[:, [0, 2]] + r * w0; ok = (rise > (1.7 if e.cls == "ghat" else 2.4)) & ~inner & (pad > 9) & (np.interp(S, e.s, e.br.astype(float)) < .01) & (samp(sd_, q[:, 0], q[:, 1]) > 26) & (w.net_dist(q, e) > 9); ok = smooth_open(ok.astype(float), 2.) > .55; i = 0
        while i < len(S):
            if not ok[i]: i += 1; continue
            j = i
            while j + 1 < len(S) and ok[j + 1]: j += 1
            if j - i >= 7:
                k = slice(i, j + 1); h = smooth_open(np.clip(rise[k] * .85, 1.3, 3.6), 2.); m = len(h); en = np.minimum(np.arange(m), np.arange(m)[::-1]) * 4.; h = .55 + (h - .55) * T(0, 14, en); sk = S[k]; WALLS.append((e, sd, np.r_[sk[0], sk[0] + .6, sk[1:-1], sk[-1] - .6, sk[-1]], np.r_[-.5, h, -.5], w0))      # the ends dive into the bank
            i = j + 1
for e, sd, S, h, w0 in WALLS:      # flat up to the wall, high ground behind it. The grid is coarse, so the ground is raised a little farther back and a grass strip closes the gap
    P_, _, _ = w.net.at(e, S); lo, hi = P_[:, [0, 2]].min(0) - 30, P_[:, [0, 2]].max(0) + 30; i0, j0 = np.clip((lo - ORG) // CELL, 0, N - 1).astype(int); i1, j1 = np.clip((hi - ORG) // CELL + 1, 0, N - 1).astype(int); W_ = (slice(j0, j1), slice(i0, i1)); x_, z_ = X[W_], Z[W_]
    ia, ib = max(int(S[0] / 2) - 9, 0), min(int(S[-1] / 2) + 10, e.n - 1); d, s = polyline_dist(x_, z_, e.p[ia:ib + 1:2] if ib - ia > 4 else e.p[ia:ib + 1]); s = s + e.s[ia]; i = np.clip(s / e.L * (e.n - 1), 0, e.n - 1).astype(int); la = ((x_ - e.p[i, 0]) * -e.t[i, 1] + (z_ - e.p[i, 1]) * e.t[i, 0]) * sd; ins = (s > S[0]) & (s < S[-1]) & (la > 0) & (d < 34); yr = np.interp(s, e.s, e.y); hh = np.interp(s, S, h)
    H_ = w.H[W_]; top = yr + hh + .08 * (d - w0 - 4.4); target = np.maximum(H_, np.minimum(top + .62 * np.maximum(d - w0 - 4.4, 0), np.maximum(nat[W_], top))); target = np.where(d < w0 + 10, np.minimum(target, top + .5 * np.maximum(d - w0 - 4.4, 0)), target)
    H_ = np.where(ins & (d >= w0 + 4.3), target, H_); H_ = np.where(ins & (d < w0 + 4.3) & (d > e.c['hw'] + .4), np.minimum(H_, yr - .12 - .02 * (d - e.c['hw'])), H_); w.H[W_] = H_; OCC[W_] |= ins & (d < w0 + 8) & (d > w0 - 1)
print("retaining walls %d, %.0f m" % (len(WALLS), sum(q[2][-1] - q[2][0] for q in WALLS)))
wk_ = w.R[w.IX][..., 9]; w.H = np.where((wk_ > 1) & (E > 1.4) & (E < 6.5), np.maximum(w.H, w.YR + .03 + .045 * np.clip(E - 1.4, 0, 3.)), w.H); w.H = np.where((wk_ <= 0) & (E < 1.0) & (np.abs(w.H - w.YR) < 1), np.minimum(w.H, w.YR - .15), w.H)      # pavements end level, nothing pokes through an edge
w.quant()
# ------------------------------------------------------------------ 5. colours, tea, forest
sl = w.slope(); sb = blur2(sl.astype(np.float32), 1.5); f1 = fbm(X / 190, Z / 190, 4, 71) * .5 + .5; f2 = fbm(X / 40, Z / 40, 3, 72) * .5 + .5; hf = w.H.astype(np.float32); curv = np.clip((blur2(hf, 7.) - hf) * .12, -1, 1); me_ = edgef(X, Z)
town = T(1.12, .92, np.hypot((X - 5) / 400., (Z - 20) / 150.)); upE = np.full((N, N), 1e9, np.float32); vg = np.maximum(np.maximum(T(150, 60, np.hypot(X + 890, Z + 505)), T(34, 20, sd_) * (ss_ < SK[6] + 200)), 0)
forest = np.maximum(T(.50, .62, f1 + .35 * np.clip(curv, -.2, .8) + .18 * T(.55, .8, sb) + .22 * T(1120, 1300, me_) - .10 * T(300, 360, hf)), vg); fg = T(1.25, .95, np.hypot((X - 760) / 330., (Z - 420) / 420.)); forest = np.maximum(forest * (1 - .4 * fg), fg * T(.30, .42, f2 * .6 + f1 * .5))
hillside = T(1.15, .9, np.hypot((X + 730) / 270., (Z - 520) / 330.)); forest = np.maximum(forest, hillside * T(.38, .50, f2 * .55 + f1 * .45) * .9)
zone = fbm(X / 260, Z / 260, 3, 73) * .5 + .5; tz = T(175, 195, hf) * T(335, 300, hf) * T(.36, .44, zone + .12) * T(1080, 1010, me_); lowt = T(66, 72, hf) * T(168, 150, hf) * T(1.35, 1.0, np.hypot((X - 40) / 430., (Z - 590) / 200.)) * T(.40, .48, zone + .08); tz = np.maximum(tz, lowt)
tz = np.maximum(tz, T(1.1, .9, np.hypot((X - 330) / 330., (Z + 560) / 270.)) * T(.2, .3, zone))      # always round the factory
tea = tz * T(.85, .66, sb) * T(.05, .10, sb) * T(6.5, 8.0, E) * (1 - T(.05, .5, town)) * T(16, 24, sd_) * T(1.25, 1.4, lk) * T(3, 6, PADS) * (1 - T(.35, .55, forest * (1 - .55 * T(.5, .62, zone)))); tea = np.where(OCC, 0, tea)
paths = np.minimum(np.abs(noise(X / 75, Z / 75, 74)), np.abs(noise(X / 110 + 9, Z / 110, 75))); tea = tea * T(.018, .035, paths); tea = np.where(blur2((tea > .5).astype(np.float32), 1.5) > .35, tea, 0); forest = forest * (1 - T(.1, .5, tea)) * (1 - T(.05, .4, town)) * T(1.05, 1.2, lk); teab = (tea > .5)
w.paint_ground((.40, .50, .23), (.42, .40, .33), rock_at=(1.02, 1.40), verge=(.45, .42, .30)); mixin = lambda c, t: w.color * (1 - t[..., None]) + np.asarray(c, np.float32) * t[..., None]
w.color = mixin((.52, .55, .28), T(.55, .8, f1) * .55 * (1 - w.rock)); w.color = mixin((.33, .43, .20), T(.55, .35, f2) * .5 * (1 - w.rock)); w.color = mixin((.21, .30, .14), forest * .8); plot = np.floor(noise(X / 75, Z / 75, 74) * 3 + 7 * (noise(X / 110 + 9, Z / 110, 75) > 0)); pv = np.sin(plot * 12.9898) * 43758.5453 % 1
for c, a_, b_ in (((.45, .60, .19), -.1, .4), ((.38, .54, .17), .4, .75), ((.52, .62, .24), .75, 1.1)): w.color = mixin(c, tea * ((pv > a_) & (pv <= b_)))
w.color = mixin((.50, .40, .27), T(.03, .015, paths) * tz * (forest < .3) * T(7, 9, E) * (1 - town) * .7 * T(.9, .7, sb)); w.color = np.clip(w.color * (1 - .22 * np.clip(curv, 0, 1) + .08 * np.clip(-curv, 0, 1))[..., None], 0, 1).astype(np.float32)
w.gravel = np.maximum(w.gravel, T(1.5, 0, PADS)); pave = np.maximum(T(1.5, .3, np.where(np.minimum(np.hypot(X - SQ[0][0], Z - SQ[0][1]) - 24, np.hypot(X - VIEW[0][0], Z - VIEW[0][1]) - 22) < 0, PADS, 9)), np.where(w.R[w.IX][..., 9] > 1, T(8., 6.4, E), 0)); w.color = mixin((.62, .60, .55), pave); w.color = mixin((.47, .45, .40), T(1.5, 0, PADS) * (1 - pave) * .85)
w.rock[:] = np.maximum(w.rock, T(.75, .95, blur2(sl.astype(np.float32), .8)) * T(60, 30, np.hypot(X + 846, Z + 512))); bedk = T(bw + 2.5, bw - .5, sd_); w.rock[:] = np.maximum(w.rock * (1 - .0), bedk * .8); w.color = mixin((.36, .35, .30), bedk); shore = T(1.10, 1.02, lk); w.color = mixin((.40, .36, .26), shore)
w.rock[:] = np.maximum(w.rock * (1 - pave), pave); w.gravel[:] = np.maximum(w.gravel, pave); w.sand[:] = tea; w.surface[:] = SURF['grass']; w.surface[(PADS < 2)] = SURF['asphalt'] if 'asphalt' in SURF else 0
w.info.update(base_layers=[1, 0], layers=[2, 3, 3], strata=[[.40, .39, .34], [.37, .36, .32], [.43, .41, .36], [.38, .37, .33], [.42, .40, .34], [.44, .42, .37]], strata_h=11., verge_col=[.43, .41, .29], dirt_col=[.56, .42, .29], dust=True, dust_floor=58., shaders=dict(terrain="hills_terrain", road="hills_road", cliff="desert_cliff", backdrop="desert_backdrop"), tod={
    "0": dict(e=.90, amb=.70, dust=[.0016, 34., .00016, 5.], dust_col=[.70, .79, .88], dust_sun=[.92, .93, .92], fog=.0002, fogc=[.70, .79, .88]),
    "1": dict(sun=[1., .80, .54], e=1.12, gain=.78, scatter=.2, fog=.0003, fogc=[.76, .74, .74], fill=[.74, .74, .76, .55], dust=[.0040, 34., .00026, 9.], dust_col=[.66, .70, .78], dust_sun=[1., .83, .58], halo=.7, rays=.30),
    "2": dict(sun=[1., .58, .36], e=.95, scatter=.25, fog=.0003, fogc=[.56, .50, .56], fill=[.58, .54, .66, .55], dust=[.0030, 34., .00030, 7.], dust_col=[.46, .44, .56], dust_sun=[.98, .62, .42], halo=.6, rays=.15),
    "3": dict(dust=[.0034, 60., .00085, 8.], dust_col=[.74, .78, .80], dust_sun=[.78, .81, .82], fog=.0008, fogc=[.74, .78, .80]),
    "4": dict(e=.36, amb=.95, dust=[.0020, 34., .00025, 6.], dust_col=[.075, .085, .125], dust_sun=[.10, .11, .15])})
# ------------------------------------------------------------------ 6. town
KJ = json.load(open(os.path.join(WORLDS, "kit_nature", "kit.json")))['pieces']; KH = json.load(open(os.path.join(WORLDS, "kit_hills", "kit.json")))['pieces']
def kit(n, ranges, solid=True, piece=None, first=0, **k):
    p = (KH if (piece or n) in KH else KJ)[piece or n]; cl = [("box", c['pos'], [q / 2 for q in c['size']]) if c['type'] == 'box' else ("cyl", c['pos'], c['radius'], c['height']) for c in p['colliders']] if solid else []; m = len(p['lods']) - first; return w.kind(n, p['lods'][first:], mat="keep", ranges=[list(r)[:m - 1] + [r[-1]] if m < len(r) else r for r in ranges], collider=cl, **k)
SHOPS = dict(shop_a=(4.05, 6.), shop_b=(4.05, 7.), shop_c=(4.55, 8.), shop_d=(3.25, 7.), shop_e=(4.25, 7.), shop_f=(3.45, 7.), hotel=(6.25, 9.), lodge=(5.45, 8.)); HOUSES = dict(house_a=(4.7, 3.3, 5.), house_b=(3.7, 2.9, 4.5), house_c=(4.3, 3.5, 7.5), bungalow=(7.5, 5.4, 6.5)); HT = dict(shop_a=4.4, shop_b=8, shop_c=10, shop_d=7, shop_e=8, shop_f=8, hotel=10.5, lodge=11)
for n in SHOPS: kit(n, ((0, 60, 480), (48, 0, 900), (60, 0, 1400)))      # two levels each: the street needs few draws more than few triangles
for n in HOUSES: kit(n, ((0, 62, 520), (50, 0, 1000), (62, 0, 1500)))
kit("factory", ((900,), (1600,), (2400,))); kit("clock_tower", ((0, 800), (100, 1500), (130, 2200))); kit("bandstand", ((0, 60, 300), (45, 0, 500), (60, 0, 700))); kit("tea_stall", ((0, 160), (40, 260), (55, 380))); kit("bus_shelter", ((0, 180), (40, 300), (55, 450))); kit("fruit_cart", ((70,), (110,), (160,))); kit("bunting", ((90,), (150,), (220,)), shadow=False); kit("pole", ((0, 120), (34, 200), (45, 300)), shadow=False); kit("milestone", ((14, 60), (20, 90), (28, 130)), shadow=False); kit("bend_sign", ((90,), (150,), (220,)), shadow=False); kit("parapet", ((16, 190), (30, 340), (44, 520)), shadow=False)
BOX = []; HP = []; POOL = []; ctr = [0]
def rects_hit(c, u, hw, hd, m=.05):
    v = np.array([-u[1], u[0]])
    for c2, u2, a2, b2 in BOX:
        if np.hypot(*(c2 - c)) > hw + hd + a2 + b2: continue
        v2 = np.array([-u2[1], u2[0]]); d = c2 - c
        if all(abs(d @ ax) < hw * abs(u @ ax) + hd * abs(v @ ax) + a2 * abs(u2 @ ax) + b2 * abs(v2 @ ax) - m for ax in (u, v, u2, v2)): return True
    return False
def seed(): ctr[0] += 1; return ((ctr[0] * 97) % 255 + 1) / 255.
RB = w.net.samples(True)
def road_gap(q): return (np.hypot(RB[:, 0] - q[0], RB[:, 2] - q[1]) - RB[:, 7] - RB[:, 9]).min()
def build_at(n, x, z, f, y, hw, hd, back, h, road=.05):
    """front face centre at x, z looking along f; the body reaches `back` metres behind it"""
    f = np.asarray(f, float) / np.hypot(*f); u = np.array([-f[1], f[0]]); c = np.array([x, z]) - f * back / 2; hd = back / 2
    if rects_hit(c, u, hw, hd): return False
    if min(road_gap(c + u * a * hw + f * b * hd) for a in (-1, 0, 1) for b in (-1, 0, 1)) < road: return False
    return c, u, f, hd
def shop(n, q, f, y):
    hw, dep = SHOPS[n]; o = build_at(n, q[0], q[1], f, y, hw, dep / 2, dep, 6)
    if not o: return False
    c, u, f, hd = o; w.put(n, q[0], q[1], np.arctan2(-f[0], -f[1]), y=y, custom=seed()); w.occluder(c[0], c[1], hw, hd, np.arctan2(-f[0], -f[1]), HT[n]); BOX.append((c, u, hw, hd)); HP.append(c); POOL.append((*(np.asarray(q) + f * 2.2), 7.)); return True
def house(n, q, f, tol=4.6):
    hw, hd, h = HOUSES[n]; f = np.asarray(f, float) / np.hypot(*f); q = np.asarray(q, float); o = build_at(n, *(q + f * (hd + 1.7)), f, 0, hw + .5, hd, 2 * hd + 2.2, h, 1.2)
    if not o: return False
    u = o[1]; g = np.array([w.ground(*(q + u * a * hw + f * b)) for a in (-1, 0, 1) for b in (-hd, 0, hd + 1.7)]).reshape(3, 3); y = float(g[:, 2].max() + .08)
    if y - g.min() > tol or g.max() - y > 2.4 or samp(np.minimum(PADS, 50).astype(np.float32), *q) < hw + 2 or samp(lk, *q) < 1.25 or samp(sd_, *q) < 22: return False
    yaw = np.arctan2(-f[0], -f[1]); w.put(n, q[0], q[1], yaw, y=y, custom=seed()); w.occluder(q[0], q[1], hw, hd, yaw, h); BOX.append((q, u, hw + .5, hd + 1.1)); HP.append(q); POOL.append((*(q + f * (hd + 2.5)), 5.)); return True
BOX.append((SQ[0], SQ[1], 18.5, 15.5)); BOX.append((STAND[0], STAND[1], 32, 17.5)); shops = 0
def gutter(e, s, sd, off): p, t, b = w.net.at(e, np.array([s])); r = rgt(t[0]) * sd; return p[0, [0, 2]] + r * (e.c['hw'] + off), r, float(p[0, 1])
for nm in ("Bazaar Road", "Clock Tower Road", "Station Road"):      # rows of shops, wall to wall with a lane now and then
    e = NAMED[nm]
    for sd in (1, -1):
        s = e.cut0 + 7; last = None; run = 0
        while s < e.L - e.cut1 - 7:
            n = RS.choice([k for k in SHOPS if k != last], p=(lambda v: v / v.sum())(np.array([dict(shop_a=1.1, shop_b=1.3, shop_c=.8, shop_d=1.1, shop_e=1., shop_f=1.2, hotel=.7, lodge=.8)[k] for k in SHOPS if k != last]))); hw = SHOPS[n][0]; q, r, y = gutter(e, s + hw, sd, e.c['walk'] + .55)
            if s + 2 * hw < e.L - e.cut1 - 4 and shop(n, q, -r, y + .12): s += 2 * hw + .06; last = n; run += 1; shops += 1; s += 3.6 if run % 5 == 4 else 0
            else: s += 1.5
houses = 0
def lane_houses(nm, sides, step, off, names, a=0., b=1e9):
    global houses
    e = NAMED[nm]
    for sd in sides:
        s = max(e.cut0 + 10, a) + 4 * RS.rand()
        while s < min(e.L - e.cut1 - 10, b):
            n = names[RS.randint(len(names))]; hw, hd, _ = HOUSES[n]; q, r, y = gutter(e, s, sd, max(e.c['walk'], 1.) + hd + 1.7 + off + 1.8 * RS.rand()); j = RS.uniform(-.09, .09); f = -r; f = np.array([f[0] * np.cos(j) - f[1] * np.sin(j), f[0] * np.sin(j) + f[1] * np.cos(j)]); k = house(n, q, f); houses += k; s += 2 * hw + step * (.4 + RS.rand()) if k else 3.
HN = ("house_a", "house_b", "house_c", "house_b"); lane_houses("Lower Lane", (1, -1), 3.5, 1.2, HN); lane_houses("School Lane", (1, -1), 10, 2.6, HN, b=230); lane_houses("Estate Road", (1, -1), 16, 4.6, HN, b=170); lane_houses("Viewpoint Road", (1, -1), 14, 4.6, HN, a=300); lane_houses("East Ghat", (-1, 1), 16, 4.6, HN, b=170); lane_houses("Garden Lane", (1,), 26, 5, ("house_b",), a=150, b=330); lane_houses("River Road", (1, -1), 30, 6., ("house_a", "house_b"), a=360, b=600)
for z_ in np.arange(-250, 330, 12.5):      # houses stepped down the slope between the streets
    for x_ in np.arange(-390, 400, 14.):
        q = np.array([x_ + 5 * RS.rand() + (z_ // 12.5 % 2) * 7, z_ + 4 * RS.rand()]); t = np.hypot((q[0] - 5) / 400., (q[1] - (45 if q[1] > 0 else 0)) / (170. if q[1] > 0 else 215.))
        if t > .55 + .55 * RS.rand() or RS.rand() < (.18 if q[1] > 0 else .5): continue
        gx = w.ground(q[0] + 6, q[1]) - w.ground(q[0] - 6, q[1]); gz = w.ground(q[0], q[1] + 6) - w.ground(q[0], q[1] - 6); g = np.array([gx, gz]) / np.hypot(gx, gz) if np.hypot(gx, gz) > .01 else np.array([0., 1.]); f = g if RS.rand() < .7 else np.array([g[1], -g[0]]); houses += house(HN[RS.randint(4)], q, f)
q, t_, r_, y_ = FAC; w.put("factory", *(q + r_ * 4), np.arctan2(r_[0], r_[1]), y=y_ + .05, custom=.31); w.occluder(*(q + r_ * 4), 17, 6, np.arctan2(r_[0], r_[1]), 12); BOX.append((q + r_ * 4, t_, 29, 8)); POOL.append((*(q - r_ * 6), 14.))
for x_, z_, f_ in ((330, -905, (-.4, 1)), (-250, -905, (.3, -1)), (900, -470, (.2, 1)), (-560, -600, (1, .4))):      # planters' bungalows
    print("bungalow", x_, z_, next(((round(x_ + a), round(z_ + b)) for a, b in sorted(((i * 9, j * 9) for i in range(-9, 10) for j in range(-9, 10)), key=lambda o: np.hypot(*o)) if house("bungalow", (x_ + a, z_ + b), f_, 2.8)), "NO PLACE"))
print("shops %d, houses %d" % (shops, houses))
q, t_, r_, y_ = SQ; yaw_ = np.arctan2(r_[0], r_[1]); w.put("clock_tower", *(q - t_ * 6 + r_ * 1), yaw_, y=y_ + .02); w.occluder(*(q - t_ * 6 + r_), 1.8, 1.8, yaw_, 14); w.put("bandstand", *(q + t_ * 8 + r_ * 5), yaw_, y=y_ + .02)
for a, b in ((-13.5, -9), (13, -9.5), (2, -10)): w.put("fruit_cart", *(q + t_ * a + r_ * b), yaw_ + .2 * a, y=y_)
POOL += [(*q, 15.)]; q, t_, r_, y_ = STAND; yaw_ = np.arctan2(r_[0], r_[1])
for a in (-17, -7, 3): w.put("bus_shelter", *(q + t_ * a + r_ * 14), yaw_, y=gy(q + t_ * a + r_ * 14))
w.put("tea_stall", *(q + t_ * 13 + r_ * 13.6), yaw_, y=gy(q + t_ * 13 + r_ * 13.6), custom=.2); w.put("tea_stall", *(q + t_ * 20 + r_ * 13.6), yaw_, y=gy(q + t_ * 20 + r_ * 13.6), custom=.5); w.put("fruit_cart", *(q + t_ * 26 + r_ * 11.5), yaw_ + .8, y=gy(q + t_ * 26 + r_ * 11.5)); POOL += [(*(q + r_ * 6 + t_ * a), 13.) for a in (-15, 15)]
for i, (q, t_, r_, y_) in enumerate(LAY):
    w.put("bus_shelter", *(q + r_ * 1.9), np.arctan2(r_[0], r_[1]), y=gy(q + r_ * 1.9)); POOL.append((*q, 8.))
    if i in (0, 1, 3, 6): w.put("tea_stall", *(q + t_ * 8 + r_ * 2.2), np.arctan2(r_[0], r_[1]), y=gy(q + t_ * 8 + r_ * 2.2), custom=.13 * i + .1)
q, t_, r_, y_ = VIEW; w.put("tea_stall", *(q - t_ * 13 + r_ * 3.5), np.arctan2(r_[0], r_[1]), y=gy(q - t_ * 13 + r_ * 3.5), custom=.77)
for nm in ("Bazaar Road", "Clock Tower Road", "Station Road"):
    e = NAMED[nm]
    for s in np.arange(e.cut0 + 24, e.L - e.cut1 - 15, 46.): p, t, _ = w.net.at(e, np.array([s])); w.put("bunting", p[0, 0], p[0, 2], np.arctan2(t[0, 0], t[0, 1]), y=p[0, 1] + .5)
poles = w.along("pole", edges=("Bazaar Road", "Clock Tower Road", "Station Road"), step=30, off=.55, side=1, yaw=-np.pi / 2, clear=12, sink=0.); poles += w.along("pole", edges=("Lower Lane",), step=36, off=.5, side=1, yaw=-np.pi / 2, clear=14, sink=0.); poles += w.along("pole", edges=("Estate Road", "East Ghat", "Viewpoint Road"), step=46, off=2.3, side=-1, yaw=np.pi / 2, clear=26, sink=0.)
POOL += [(*(q[[0, 2]]), 11.) for r in poles for q in r[3]]; pl = np.array(POOL)
for rad in np.unique(pl[:, 2]): w.lamp_pools(pl[pl[:, 2] == rad][:, :2], float(rad), (1., .74, .44), .62)
if w.pool is not None: w.pool[:] = np.minimum(w.pool, .85)
# ------------------------------------------------------------------ 7. walls, parapets, signs on the ghats
for e, sd, S, h, w0 in WALLS:
    for a in range(0, len(S) - 1, 14):
        k = slice(a, min(a + 15, len(S)));
        if len(S[k]) < 2: continue
        P_, t, b = w.net.at(e, S[k]); r = rgt(t) * sd; hh = h[k]; q = lambda l: P_[:, [0, 2]] + r * l; yb = P_[:, 1] - .7; yt = P_[:, 1] + hh; R3 = np.stack([r[:, 0], 0 * r[:, 0], r[:, 1]], -1); A = lambda l, y: np.stack([q(l)[:, 0], y, q(l)[:, 1]], -1); far = q(w0 + 7.6); yg = np.maximum(w.ground(far[:, 0], far[:, 1]) - .25, 0); mid = q(w0 + 4.2); ym = np.maximum(yt + .10, w.ground(mid[:, 0], mid[:, 1]) + .06); s_ = S[k]
        for lod in (0, 1):
            i = np.arange(len(s_)) if lod == 0 else np.unique(np.r_[0, 1, np.arange(0, len(s_), 3), len(s_) - 2, len(s_) - 1]); mb = MB(); V_ = np.stack([A(w0 - .10, yb), A(w0 + .14, yt), A(w0 + .55, yt + .02)], 1)[i]; n_ = np.stack([-R3 + [0, .1, 0], -R3 * .8 + [0, .5, 0], R3 * 0 + [0, 1, 0]], 1)[i]; n_ = n_ / np.linalg.norm(n_, axis=-1)[..., None]
            uv = np.stack([np.stack([s_[i]] * 3, 1), np.stack([-yb[i] + yt[i], 0 * yt[i], 0 * yt[i] - .4], 1)], -1); c_ = np.ones((len(i), 3, 4)) * STONE; c_[:, 0, :3] *= .62; c_[:, 2, :3] *= 1.12; mb.grid(V_, n_, uv, c_, (5, 0), flip=np.dot(np.cross(V_[1, 0] - V_[0, 0], V_[0, 1] - V_[0, 0]), n_[0, 0]) > 0)
            V2 = np.stack([A(w0 + .5, yt - .05), A(w0 + 4.2, ym), A(w0 + 7.6, yg)], 1)[i]; e1 = V2[:, 1:] - V2[:, :-1]; al_ = np.gradient(V2[:, 1], axis=0)[:, None]; n2 = np.cross(np.broadcast_to(al_, e1.shape), e1); n2 *= np.sign(n2[..., 1:2]); n2 /= np.linalg.norm(n2, axis=-1)[..., None]; n2 = np.stack([n2[:, 0], n2.mean(1), n2[:, 1]], 1); n2 /= np.linalg.norm(n2, axis=-1)[..., None]; col = np.stack([np.stack([samp(w.color[..., c], *q(l).T) for c in range(3)] + [np.ones(len(s_))], -1) for l in (w0 + 5., w0 + 5., w0 + 7.6)], 1)[i]; mb.grid(V2, n2, V2[..., [0, 2]] * .64, col, (1, 0), flip=np.dot(np.cross(V2[1, 0] - V2[0, 0], V2[0, 1] - V2[0, 0]), [0, 1, 0]) > 0)
            w.tiles.mesh('struct', lod, mb, P_[len(P_) // 2, [0, 2]])
            if lod == 0:
                so = MB(); so.grid(V_[:, :2], n_[:, :2], uv[:, :2], c_[:, :2], (5, 0), flip=False); w.solid(so); so = MB(); so.grid(V2, n2, V2[..., [0, 2]], col, (1, 0), flip=False); w.solid(so, surface=3)
def row(n, x, z, dx, dz, y, sl_, custom=0.): [q for q in w.kinds if q['name'] == n][0]['rows'].append(np.c_[x, y, z, np.arctan2(-dz, dx), np.ones(len(x)), -sl_ * dx, -sl_ * dz, np.full(len(x), custom), np.ones((len(x), 3))])
npar = 0; nb = 0
for e in w.net.edges:
    if e.cls == "dirt": continue
    for sd in (1, -1):
        off = e.c['hw'] + (1.25 if e.c['walk'] <= 0 else e.c['walk'] + .35); S = np.arange(e.cut0 + 9, e.L - e.cut1 - 9, 1.); P_, t, b = w.net.at(e, S); r = rgt(t) * sd; q = P_[:, [0, 2]] + r * off; run = np.r_[0, np.cumsum(np.hypot(*np.diff(q, axis=0).T))]; drop = P_[:, 1] - np.minimum(w.ground(*(P_[:, [0, 2]] + r * (off + 9)).T), w.ground(*(P_[:, [0, 2]] + r * (off + 15)).T) + 2.)
        ok = (drop > (2.0 if e.cls != "gali" else 2.6)) & (samp(np.minimum(PADS, 40).astype(np.float32), *q.T) > 1.) & (w.net_dist(q, e) > 1.2); ok = smooth_open(ok.astype(float), 4.) > .4; ok &= np.interp(S, e.s, e.br.astype(float)) < .01
        for a0, a1 in e.bridge: ok |= (np.abs(S - a0) < 14) & (S < a0 - .8) | (np.abs(S - a1) < 14) & (S > a1 + .8)
        for a0, a1 in e.bridge: ok &= (S < a0 - .8) | (S > a1 + .8)
        i = 0
        while i < len(S):
            if not ok[i]: i += 1; continue
            j = i
            while j + 1 < len(S) and ok[j + 1]: j += 1
            m = int((run[j] - run[i]) / 3.02)
            if m >= 4:
                s = run[i] + (run[j] - run[i]) / m * (np.arange(m) + .5); g = lambda v, o=0.: np.interp(s + o, run, v); d = np.stack([g(q[:, 0], .8) - g(q[:, 0], -.8), g(q[:, 1], .8) - g(q[:, 1], -.8)], -1); d /= np.linalg.norm(d, axis=1)[:, None]; yy = P_[:, 1] - b * sd * (e.c['hw'] * 0) ; x_, z_ = g(q[:, 0]), g(q[:, 1]); y_ = w.ground(x_, z_); sl_ = (w.ground(x_ + d[:, 0] * 1.2, z_ + d[:, 1] * 1.2) - w.ground(x_ - d[:, 0] * 1.2, z_ - d[:, 1] * 1.2)) / 2.4; d = d * sd; row("parapet", x_, z_, d[:, 0], d[:, 1], y_ + .02, sl_ * sd); npar += m      # the road is on the piece's -Z side
            i = j + 1
    if e.cls == "ghat":      # a yellow board before every hairpin, from both sides
        k = np.abs(smooth_open(e.k, 3.)); hp = k > 1 / 30.; i = 0
        while i < e.n:
            if not hp[i]: i += 1; continue
            j = i
            while j + 1 < e.n and hp[j + 1]: j += 1
            if e.s[j] - e.s[i] > 24:
                nb += 1
                for s, d in ((e.s[i] - 26, 1), (e.s[j] + 26, -1)): p, t, _ = w.net.at(e, np.array([s])); r = rgt(t[0]) * d; q = p[0, [0, 2]] + r * (e.c['hw'] + 1.75); w.put("bend_sign", *q, np.arctan2(t[0, 0] * d, t[0, 1] * d), y=float(w.ground(*q)))
            i = j + 1
print("parapet pieces %d, hairpins %d" % (npar, nb))
for e in w.net.edges:
    if e.cls == "ghat":
        for s in np.arange(120, e.L - 60, 250.): p, t, _ = w.net.at(e, np.array([s])); q = p[0, [0, 2]] + rgt(t[0]) * -(e.c['hw'] + 1.6); (w.put("milestone", *q, np.arctan2(-t[0, 0], -t[0, 1]), y=float(w.ground(*q))) if np.interp(s, e.s, e.br.astype(float)) < .01 else None)
# ------------------------------------------------------------------ 8. tea rows, trees
w.light()
if STAGE == "map": w.preview(os.path.join(sys.argv[1], "hills_map.png"), 0); sys.exit()
hb = np.array([(*c, a + b) for c, _, a, b in BOX]); clearh = np.ones((N, N), np.float32)
for x, z, r in hb: i0, i1, j0, j1 = [int(np.clip((q - ORG) / CELL, 0, N - 1)) for q in (x - r - 9, x + r + 12, z - r - 9, z + r + 12)]; W_ = (slice(j0, j1), slice(i0, i1)); clearh[W_] = np.minimum(clearh[W_], T(.75 * r + .5, .75 * r + 4, np.hypot(X[W_] - x, Z[W_] - z)))
clearh = np.where(OCC, 0, clearh) * T(1.5, 5, PADS)
vq, vt, vr, vy = VIEW; va = (X - vq[0]) * vr[0] + (Z - vq[1]) * vr[1]; vb = np.abs((X - vq[0]) * vt[0] + (Z - vq[1]) * vt[1]); ea = np.exp(-(np.maximum(vb - 22 - .9 * np.maximum(va, 0), 0) / 25) ** 2) * T(-2, 6, va) * T(420, 260, va); openv = 1 - np.clip(ea, 0, 1)      # nothing in front of the viewpoint
sqv = (X - SQ[0][0]) * SQ[2][0] + (Z - SQ[0][1]) * SQ[2][1]; sqb = np.abs((X - SQ[0][0]) * SQ[1][0] + (Z - SQ[0][1]) * SQ[1][1]); openv = np.minimum(openv, 1 - T(4, 12, sqv) * T(30 + .4 * np.maximum(sqv, 0), 18 + .3 * np.maximum(sqv, 0), sqb) * T(170, 110, sqv))
kit("tea_row", ((0, 46), (14, 82), (24, 135)), shadow=False, solid=False)
Hw = w.H; rows = []; mask = (tea > .5) & (D < 125) & (clearh > .8) & (E > 6.8); sl2 = w.slope(); tm = mask.astype(np.float32)
for ax in (0, 1):      # one bush row piece on every grid line a contour crosses, so the pieces lie exactly on the painted rows
    A = Hw if ax == 0 else Hw.T; M = mask if ax == 0 else mask.T; Gs = sl2 if ax == 0 else sl2.T; a, b = A[:, :-1], A[:, 1:]; gm = (A[2:, 1:-1] - A[:-2, 1:-1]) / 6; gl = (A[1:-1, 2:] - A[1:-1, :-2]) / 6; dom = np.zeros_like(M); dom[1:-1, 1:-1] = (np.abs(gl) >= np.abs(gm)) if ax == 0 else (np.abs(gl) > np.abs(gm)); ok = M[:, :-1] & M[:, 1:] & dom[:, :-1]
    for dh, cl in ((.6, Gs[:, :-1] < .38), (1.2, Gs[:, :-1] >= .38)):
        lo = np.ceil(np.minimum(a, b) / dh)
        for n_ in range(4):
            L_ = (lo + n_) * dh; k = ok & cl & (L_ < np.maximum(a, b)); j, i = np.where(k)
            if not len(j): continue
            f = (L_[k] - a[k]) / (b[k] - a[k]); u_ = ORG + (i + f) * CELL; v_ = ORG + j * CELL; j_ = np.clip(j, 1, N - 2); i_ = np.clip(i, 1, N - 2); g0 = (A[j_, i_ + 1] - A[j_, i_ - 1]) / 6; g1 = (A[j_ + 1, i_] - A[j_ - 1, i_]) / 6; nm = np.hypot(g0, g1) + 1e-9; du, dv = -g1 / nm, g0 / nm      # along the contour
            x_, z_, dx, dz = (u_, v_, du, dv) if ax == 0 else (v_, u_, dv, du); rows.append(np.c_[x_, L_[k], z_, dx, dz, np.abs(dv), np.full(len(x_), dh)])
R_ = np.vstack(rows); keep = (R_[:, 5] > .5) & (RS.rand(len(R_)) > .025); R_ = R_[keep]; tn = 1 + .16 * (RS.rand(len(R_)) - .5); pv_ = samp(w.color, R_[:, 0], R_[:, 2]) if w.color.ndim == 2 else np.stack([samp(w.color[..., c], R_[:, 0], R_[:, 2]) for c in range(3)], -1); cc = np.clip(pv_ / np.array([.45, .60, .19]), .75, 1.35) * tn[:, None] * np.array([1.12, 1.06, .95])
[q for q in w.kinds if q['name'] == "tea_row"][0]['rows'].append(np.c_[R_[:, 0], R_[:, 1] - .04, R_[:, 2], np.arctan2(-R_[:, 4], R_[:, 3]), 1.0 + .10 * RS.rand(len(R_)), np.zeros((len(R_), 2)), RS.rand(len(R_)), cc]); [q for q in w.kinds if q['name'] == "tea_row"][0]['colors'] = True; print("tea %.0f ha, %d row pieces, %.0f km" % (teab.sum() * 9 / 1e4, len(R_), len(R_) * 3.1 / 1000))
kit("poplar", ((0, 22, 900), (18, 54, 1500), (27, 95, 2300)), density=(.8, 1., 1.)); kit("oak", ((0, 20, 700), (16, 48, 1500), (25, 88, 2300)), density=(.7, .9, 1.)); kit("tree_broad", ((0, 20, 600), (18, 58, 1300), (30, 98, 2100)), density=(.7, .9, 1.)); kit("oak_far", ((12, 600), (24, 1400), (38, 2200)), piece="oak", first=1, shadow=False, density=(.5, .8, 1.)); TREES = []
near = T(75, 40, D) ; fp = forest * clearh * openv * T(8, 14, sd_ - bw); col = lambda q, c: [k for k in w.kinds if k['name'] == q][0]['rows'][-1].__setitem__((slice(None), slice(8, 11)), [k for k in w.kinds if k['name'] == q][0]['rows'][-1][:, 8:11] * np.array(c))
TREES.append((w.scatter("poplar", .13 * fp * (D < 420), step=9.5, road=4.6, slope_max=1.05, sizes=(.62, 1.12), tilt=0., sink=.25), 16.)); col("poplar", (.98, 1.04, 1.02))
TREES.append((w.scatter("oak", .24 * fp * near, step=9, road=5.0, slope_max=.95, sizes=(.55, 1.05), tilt=0., sink=.2), 10.)); TREES.append((w.scatter("tree_broad", .16 * fp * near, step=9, road=5.5, slope_max=.95, sizes=(.6, 1.1), tilt=0., sink=.2), 9.)); TREES.append((w.scatter("oak_far", .42 * fp * (1 - near) * T(1480, 1400, np.maximum(np.abs(X), np.abs(Z))), step=9.5, road=20, slope_max=1.15, sizes=(.6, 1.15), tilt=0., sink=.3, cap=17000), 10.)); col("oak_far", (.92, 1.0, .92))
TREES.append((w.scatter("poplar", .62 * (tea > .5) * clearh * openv * (D < 420), step=21, road=5.5, slope_max=.8, sizes=(.58, .95), tilt=0., sink=.2), 16.)); col("poplar", (1.0, 1.06, 1.08))      # silver oaks standing in the tea
TREES.append((w.scatter("tree_broad", .20 * T(.1, .5, town) * clearh * openv * T(4, 8, E), step=13, road=4.5, slope_max=.7, sizes=(.5, .85), tilt=0., sink=.15), 9.)); TREES.append((w.scatter("poplar", .10 * T(1.45, 1.1, lk) * T(1.1, 1.16, lk) * openv, step=9, road=6, slope_max=.5, sizes=(.6, 1.), tilt=0., sink=.2), 16.))
e = NAMED["Pine Road"]; [TREES.append((np.vstack([np.c_[r[3][:, [0, 2]], np.full(len(r[3]), .9)] for r in w.along("poplar", edges=(nm,), step=15, off=6.8, side=sd, clear=24, sink=.2)] or [np.zeros((0, 3))]), 16.)) for nm, sd in (("Pine Road", 1), ("Pine Road", -1))]
for t in range(3):      # soft tree shadows in the baked light, on every quality level
    sh = np.zeros((N, N), np.float32); L_ = w.sun(t); L_ = L_ / L_[1]
    for q, h in TREES:
        for f, a_ in ((.35, 1.), (.62, .9), (.85, .5)):
            x = (q[:, 0] - L_[0] * h * q[:, 2] * f - ORG) / CELL; z = (q[:, 1] - L_[2] * h * q[:, 2] * f - ORG) / CELL; i = np.floor(x).astype(int); j = np.floor(z).astype(int); u, v = x - i, z - j
            for di, dj, ww in ((0, 0, (1 - u) * (1 - v)), (1, 0, u * (1 - v)), (0, 1, (1 - u) * v), (1, 1, u * v)): k = (i + di >= 0) & (j + dj >= 0) & (i + di < N) & (j + dj < N); np.add.at(sh, (j[k] + dj, i[k] + di), (a_ * ww)[k])
    w.lightmap[..., t] *= 1 - .62 * (1 - np.exp(-1.1 * blur2(sh, .7)))
w.lightmap[..., 3] *= 1 - .14 * forest; w.lightmap[..., :3] = np.maximum(w.lightmap[..., :3], np.array([.0, .10, .10], np.float32))
# ------------------------------------------------------------------ 9. water, rocks, undergrowth
V = "res://world/gen/veg.res:"; RK = dict(tex="rocks", tex_n="rocks_n", params=dict(tint=[.80, .84, .76], sat=.35, gain=1.1))
for i, (hx, hy, hz) in ((0, (1.1, .40, .52)), (1, (1.12, .92, 1.1))): w.kind("boulder%d" % i, [V + "rock%d_0" % i, V + "rock%d_1" % i], mat="rock", ranges=((0, 80), (26, 150), (34, 240)), collider=[("box", (0, hy * .8, 0), (hx * .8, hy * .8, hz * .8))], **RK)
bk = T(bw + 5, bw + .5, sd_) * T(bw - 2.5, bw - .3, sd_); fz = T(34, 12, np.hypot(X + 858, Z + 508)); w.scatter("boulder1", (.34 * bk * (ss_ < SK[9]) + .5 * fz * (sd_ > 1.5)) * T(5, 9, E), step=4.6, road=5, slope_max=2.5, sizes=(.5, 1.7), power=1.6, sink=.35); w.scatter("boulder0", (.4 * bk + .4 * fz * (sd_ > 1.) + .012 * T(.6, .8, sb) * T(200, 60, D)) * T(3.5, 6, E), step=4.6, road=4, slope_max=1.4, sizes=(.5, 1.7), power=1.8, sink=.15)
lp = resample(contours(blur2((1.05 - lk).astype(np.float32), 1.), 0., 200.)[0][0], 9.); w.water.append(dict(kind="lake", shader="hills_water", level=WL, poly=np.c_[lp[:, 0], np.full(len(lp), WL), lp[:, 1]], deep=[.07, .15, .14], shallow=[.22, .30, .22]))
def strip(s0, s1, st, wd, lift):
    ss = np.linspace(s0, s1, max(int((s1 - s0) / st), 3)); c = np.stack([np.interp(ss, SLEN, ST[:, i]) for i in (0, 1)], -1); t = np.gradient(c, axis=0); t /= np.linalg.norm(t, axis=1)[:, None]; r = rgt(t); y = slev(ss) + lift; b = np.interp(ss, SK, wd); L_ = np.c_[c[:, 0] + r[:, 0] * b, y, c[:, 1] + r[:, 1] * b]; Q_ = np.c_[c[:, 0] - r[:, 0] * b, y, c[:, 1] - r[:, 1] * b]; return np.vstack([L_, Q_[::-1]])
WD = [2.2, 2.4, 2.8, 9.5, 5.4, 4.8, 4.8, 5.2, 5.8, 6.4, 7.5, 8, 9.5, 14, 18]; stream = dict(kind="lake", shader="hills_water", level=-900., deep=[.10, .16, .14], shallow=[.24, .30, .24])
w.water.append(dict(stream, poly=strip(30., FTOP - 1.5, 9., WD, 0.))); w.water.append(dict(stream, poly=strip(FBOT + 4., SLEN[-1] - 40, 11., WD, .02)))
u_ = ST[np.searchsorted(SLEN, FTOP + 3)] - ST[np.searchsorted(SLEN, FTOP - 6)]; u_ = u_ / np.hypot(*u_); v_ = np.array([-u_[1], u_[0]]); o_ = np.array([np.interp(FTOP - 2.5, SLEN, ST[:, i]) for i in (0, 1)]); yt_, yb_ = float(slev(FTOP - 2.5)) + .15, float(slev(FBOT + 6)) - .3; tt = np.linspace(0, 1, 9); y_ = yt_ - (yt_ - yb_) * np.maximum(tt - .03, 0) ** 1.15; b_ = 2.4 + 1.6 * tt; ds_ = np.arange(0, 34, .5); gd = np.max([w.ground(*(o_ + u_ * ds_[:, None] + v_ * a).T) for a in (-4, -2, 0, 2, 4)], 0); of = np.maximum.accumulate([max(ds_[np.argmax(gd < y - .1)], 1.) + 1.1 for y in y_]); of[0] = 1.; pr = o_ + u_ * of[:, None]
w.water.append(dict(stream, poly=np.vstack([np.c_[pr[:, 0] + v_[0] * b_, y_, pr[:, 1] + v_[1] * b_], np.c_[pr[:, 0] - v_[0] * b_, y_, pr[:, 1] - v_[1] * b_][::-1]]))); print("waterfall %.0f m at %s, foot %s" % (yt_ - yb_, np.round(o_), np.round(pr[-1])))
w.water_level = lambda: np.maximum(np.where(lk < 1.12, WL, -1e3), np.where(sd_ < 9, SL, -1e3))
kit("fern", ((20,), (32,), (44,)), first=1, solid=False, shadow=False, density=(.4, .7, 1.)); kit("flowers", ((22,), (40,), (55,)), solid=False, shadow=False, density=(.4, .8, 1.)); kit("bush_tropical", ((18, 60), (28, 100), (40, 150)), solid=False, shadow=False, density=(.5, .8, 1.))
inn = clearh * (tea < .3) * (lk > 1.12) * (sd_ > bw + 1); w.scatter("fern", (.30 * forest + .22 * OCC + .10) * inn * T(30, 14, D), step=3., road=1.9, slope_max=1.5, sizes=(.7, 1.4), sink=.06, cap=11000); w.scatter("flowers", .5 * T(.56, .66, f2) * inn * T(26, 10, D) * (forest < .4), step=2.8, road=1.7, slope_max=.7, sizes=(.6, 1.), sink=.04, cap=6000); w.scatter("bush_tropical", (.34 * forest + .05) * inn * T(70, 30, D), step=5.5, road=2.9, slope_max=1.2, sizes=(.5, 1.15), sink=.1, cap=9000)
w.cover[:] = np.clip(1.25 * T(.44, .62, fbm(X / 9, Z / 9, 2, 83) * .5 + .5) * (1 - .8 * forest) * (tea < .3) * (1 - w.rock) * T(.6, 2.4, w.E) * T(1.06, 1.14, lk) * T(1, 3, PADS) * (1 - pave), 0, 1); w.ground_cover("tufts", V + "grass_1", range=(0, 28, 42), per_m2=1.9, cells=(2, 3), tex="ground_veg", tint=(1.15, 1.36, .74), scale=(.16, .62), wind=.8)
w.structures(pier=1000., col=(.62, .60, .55, 1.), parapet=.85, rails=False)
for (mt, *_), mb in w.tiles.t.items():
    if mt == 'struct': mb.uv2 = [np.where(np.asarray(q) == 6, 5, q).astype(np.float32) for q in mb.uv2]      # stone, not concrete
# ------------------------------------------------------------------ 10. places, far land
w.place_on("Hill Town", "TC", "TW", .22, back=False); w.place_on("Bus Stand", "TB", "TE", .30); w.place_on("Tea Factory", "E1", "E2", .72); w.place_on("Misty Falls", "W1", "VP", .37); w.place_on("Ridge View", "VP", "TW", .02); w.views["Ridge View"] = (-0.9397, 0.3420); w.place_on("Hairpin Ghat", "V0", "TW", .30); w.place_on("Lake Road", "V2", "V1", .30); w.place_on("Forest Ghat", "EG", "V2", .12)
def back(x, z):
    r = np.hypot(x, z); q = np.maximum(np.abs(x), np.abs(z)); s_ = np.maximum(q / 1960, 1.); ed = np.where(q < 1537, samp(w.H, x, z), blurE(x / s_, z / s_)); a = np.arctan2(-x, z); low_ = np.exp(-((a - .75) / .55) ** 2)
    rg = lambda f, s: 1 - np.abs(noise(x / f, z / f, s)) * 1.6; h = 60 + T(1900, 2900, r) * (150 + 210 * rg(1300, 90) + 60 * rg(420, 91)) * (1 - .62 * low_) + T(3200, 5200, r) * (190 + 260 * rg(2400, 92) + 80 * rg(700, 93)) + T(5600, 9000, r) * (330 + 330 * rg(3600, 94)); k = T(1537, 2500, q); return ed * (1 - k) + h * k
def blurE(x, z): return esamp(x, z)
mix = lambda a, b, t: np.asarray(a) * (1 - t[..., None]) + np.asarray(b) * t[..., None]
w.backdrop(back, lambda x, z, y, ny: mix((.27, .37, .20), (.40, .40, .34), T(.72, .5, ny)), rings=17)
w.coarse = (250., 4)
w.write(["V1", "V0", "TW", "TC", "TB", "TE", "EG", "V2"], spawn=2480.)
