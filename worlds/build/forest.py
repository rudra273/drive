"""Forest Trails: conifer forest with a river from a gorge to a lake, a paved loop, and gravel, dirt and mud trails with fords, jumps and an old timber bridge."""
from ow import *
from owshape import *
w = World("forest", seed=23, suns=[(-.37, .559, 47.9), (.80, -.42, 25.), (-.86, -.20, 11.), (-.4, .9, 40.7), (-.37, .559, 47.9)]); T = smoothstep; RS = np.random.RandomState(41); STAGE = os.environ.get("STAGE", "")
# ------------------------------------------------------------------ 1. river, road graph
w.road_class("forest", hw=3.9, walk=0., sh=1.7, r=12., rank=3, grade=.115, l=34., vd=15., bmax=.05, centre='white', edge=1, lanes=1, look=0, surface=0)
w.road_class("gravel", hw=3.0, walk=0., sh=1.6, r=9., rank=2, grade=.12, l=28., vd=14., bmax=.06, centre='none', edge=0, lanes=1, look=1.2, surface=2)
w.road_class("trail", hw=2.5, walk=0., sh=1.5, r=8., rank=1, grade=.13, l=20., vd=13., bmax=.09, centre='none', edge=0, lanes=1, look=1.0, surface=2)
w.road_class("mud", hw=2.6, walk=0., sh=1.5, r=8., rank=1, grade=.12, l=20., vd=10., bmax=.05, centre='none', edge=0, lanes=1, look=1.4, surface=2)
w.net.even = True
for k in ("highway", "avenue", "street", "country", "dirt"): del w.net.cls[k]
WL = 40.; LC = (-430., 590.)
RV = River([(1150, -935, 141, 2.5, .5), (1040, -905, 134, 4, .6), (930, -858, 130.5, 7, .7), (830, -822, 129, 7, .8), (720, -775, 124, 5.5, 1.), (610, -712, 112, 5, 1.1), (520, -640, 99, 5, 1.2), (430, -560, 86, 5.5, 1.2), (330, -480, 74, 6, 1.2), (240, -360, 66.5, 8, 1.2), (130, -215, 61, 10, 1.3), (70, -110, 58, 10, 1.4), (5, 5, 53, 10, 1.1), (-80, 110, 49, 10, 1.), (-170, 215, 45.5, 11, 1.1), (-235, 320, 42.2, 13, 1.1), (-290, 415, 40.15, 17, 1.4), (-360, 500, WL, 24, 2.)])
BR = River([(-960, 235, 78, 1.0, .3), (-885, 275, 70, 1.6, .35), (-800, 335, 60, 2.4, .4), (-740, 385, 49, 2.6, .45), (-690, 425, WL + .05, 4., .6), (-600, 480, WL, 8, 1.)])      # brook from the west
def lakef(x, z): c, s = np.cos(.55), np.sin(.55); u = (x - LC[0]) * c + (z - LC[1]) * s; v = -(x - LC[0]) * s + (z - LC[1]) * c; return np.hypot(u / 300., v / 185.) + .12 * noise(x / 95, z / 95, 5) + .05 * noise(x / 35, z / 35, 6)
ND = dict(RS=(-905, 610, 57), JW=(-965, -90, 96), NW=(-640, -800, 131), NN=(60, -985, 141), NE=(520, -960, 143), JE=(1010, -430, 128), SE=(985, 330, 98), SS=(420, 905, 63), SL=(-330, 960, 49),
          SAW=(610, 420, 87), C1=(280, 150, 70), C2=(-200, -250, 82), LOG=(-450, -520, 116), CAMP=(-640, 235, 63), JET=(-85, 640, 45), DELTA=(20, 380, 50), GV=(470, -672, 135), GS=(600, -470, 122))
for n, (x, z, y) in ND.items(): w.node(n, x, z, y=float(y))
LINE = {}; FORDS = []; JUMPS = []
def R(a, b, cls, C=(), name=None, ys=None, smooth=5., ford=None, jumps=(), **kw):
    """ford: (river, half length of the wet part). jumps: shares of the length where the trail has a hump"""
    P, K = belt(ND[a][:2], ND[b][:2], C); s = np.r_[0, np.cumsum(np.hypot(*np.diff(P, axis=0).T))]; f = np.where((s[1:] < 24) | (s[1:] > s[-1] - 24), .5, 1.); c = np.r_[0, np.cumsum(np.diff(s) * f)]; c /= c[-1]
    q = [(0., ND[a][2])] + list(ys or [])
    if ford:      # where the trail meets the river
        rv, half = ford; d = np.hypot(P[:, None, 0] - rv.p[None, :, 0], P[:, None, 1] - rv.p[None, :, 1]); i, j = np.unravel_index(d.argmin(), d.shape); lv = rv.pin(*rv.p[j], half=20., ramp=26.); FORDS.append(dict(a=a, b=b, rv=rv, p=rv.p[j], y=lv, half=half)); q.append((c[i], lv + .3))
    q = sorted(q) + [(1., ND[b][2])]; y = np.interp(c, *zip(*q)); LINE[a, b, name] = (P, y, s); e = w.road(a, b, cls, [tuple(q) for q in P[1:-1]], name=name or a + "-" + b, smooth=smooth, ys=list(zip(s / s[-1], y)), **kw)
    if jumps: JUMPS.append((e, jumps))
    return e
# the paved loop
R("RS", "JW", "forest", [(-1015, 420, 120), (-1010, 180, 150)], "West Shore Road", ys=[(.35, 66)])
R("JW", "NW", "forest", [(-935, -330, -110), (-1010, -560, 120), (-820, -740, 110)], "Spruce Road")
R("NW", "NN", "forest", [(-430, -900, 130), (-260, -800, -120), (-90, -960, -100)], "North Road", ys=[(.5, 146)])
R("NN", "NE", "forest", [(240, -1010, 150), (380, -925, -140)], "North Road", ys=[(.5, 150)])
R("NE", "JE", "forest", [(620, -880, 80), (680, -690, -90), (850, -590, 100), (960, -540, 120)], "Gorge Road", ys=[(.30, 140), (.62, 139)])
R("JE", "SE", "forest", [(1050, -250, 120), (950, -60, -130), (1005, 140, 130)], "East Road", ys=[(.5, 118)])
R("SE", "SS", "forest", [(930, 560, 120), (800, 690, -110), (700, 880, 110)], "Mill Road", ys=[(.45, 86)])
R("SS", "SL", "forest", [(250, 850, -130), (60, 960, 150), (-140, 900, -140)], "Lake Road", ys=[(.45, 55)])
R("SL", "RS", "forest", [(-520, 935, 110), (-690, 880, -120), (-860, 790, 90)], "Lake Road", ys=[(.5, 47)])
# gravel roads for timber lorries
R("SE", "SAW", "gravel", [(850, 330, -90), (740, 440, 90)], "Sawmill Road"); R("SAW", "C1", "gravel", [(500, 330, 80), (390, 250, -80)], "Timber Road")
R("C1", "C2", "gravel", [(225, 20, -70), (140, -85, -90), (0, -148, 90), (-110, -205, 100)], "Old Bridge Road", ys=[(.44, 63.4), (.60, 64.2)])
R("C2", "LOG", "gravel", [(-290, -300, 80), (-340, -430, -70)], "Timber Road"); R("LOG", "NW", "gravel", [(-540, -590, 80), (-560, -700, -80)], "Log Road"); R("CAMP", "RS", "gravel", [(-725, 295, 70), (-830, 385, -90), (-870, 500, 80)], "Camp Road", ford=(BR, 5.))
# trails
R("C2", "CAMP", "trail", [(-300, -140, -60), (-290, -20, 60), (-430, 40, -70), (-590, 95, 70)], "Fern Trail", jumps=(.30, .62))
R("LOG", "JW", "trail", [(-560, -430, 60), (-650, -300, -60), (-790, -290, 60), (-860, -150, -60)], "Ridge Trail", ys=[(.5, 118)], jumps=(.17, .36))
R("C1", "DELTA", "trail", [(190, 200, 60), (170, 300, -60), (70, 320, 60)], "River Trail"); R("DELTA", "JET", "trail", [(-15, 440, 60), (-60, 540, -60)], "River Trail"); R("JET", "SL", "trail", [(-50, 750, 60), (-150, 825, 70), (-315, 850, -60)], "Lake Trail", jumps=(.55,))
R("DELTA", "CAMP", "mud", [(-60, 330, 60), (-166, 250, 200), (-190, 196, 200), (-300, 160, -70), (-430, 215, 70), (-540, 255, -60)], "Mud Trail", ford=(RV, 13.))
R("SAW", "SS", "trail", [(590, 530, -60), (480, 600, 60), (520, 720, 60), (430, 790, -60)], "Creek Trail", ys=[(.28, 82), (.58, 80)], jumps=(.36, .51))
R("LOG", "GV", "trail", [(-330, -590, 60), (-210, -560, -60), (-60, -680, 60), (80, -640, -60), (170, -740, 60), (330, -700, -60)], "Rim Trail", ys=[(.5, 128)], jumps=(.28, .50, .72)); R("GV", "NE", "trail", [(530, -770, -60), (465, -865, 60)], "Rim Trail")
R("JE", "GS", "trail", [(900, -370, 60), (800, -440, 60), (710, -420, -60)], "South Rim Trail"); R("GS", "C1", "trail", [(500, -440, -60), (430, -385, -60), (440, -250, 60), (370, -170, -60), (370, -50, 60)], "South Rim Trail", ys=[(.3, 104), (.44, 103)], jumps=(.37,))
R("NE", "JE", "trail", [(640, -985, 60), (780, -950, 60), (866, -868, 200), (892, -806, -120), (1000, -760, 60), (1080, -640, 60), (1055, -520, 60)], "Source Trail", ford=(RV, 9.5), jumps=(.78,))
R("CAMP", "JW", "mud", [(-760, 185, 60), (-850, 90, 60), (-870, -10, -60)], "Moss Trail")
w.exit("west", "JW", (-1338, -120), 275., to="snow", to_exit="east", y=108., col=(.60, .58, .54, 1.), verge=(.36, .33, .25)); w.exit("east", "SE", (1338, 335), 91., to="city", to_exit="north", y=112., col=(.60, .58, .54, 1.), verge=(.36, .33, .25))
_layout = w.net.layout
def layout():      # fords and humps need the final lines
    _layout()
    for f in FORDS:
        e = [e for e in w.net.edges if {e.a, e.b} == {f['a'], f['b']} and e.cls != "forest"][0]; i = np.hypot(e.p[:, 0] - f['p'][0], e.p[:, 1] - f['p'][1]).argmin(); e.shape.append(("ford", float(e.s[i]), f['y'] - .20, f['half'], 20.)); f['e'] = e; f['s'] = float(e.s[i])
    for e, js in JUMPS: e.shape += [("bump", j * e.L, .75, 12.) for j in js]
w.net.layout = layout
# ------------------------------------------------------------------ 2. ground before roads
C = []
for P, y, s in LINE.values(): q = np.linspace(20, s[-1] - 20, max(int(s[-1] / 42), 2)); C += list(np.c_[np.interp(q, s, P[:, 0]), np.interp(q, s, P[:, 1]), np.interp(q, s, y)])
for n, (x, z, y) in ND.items(): C.append((x, z, y))
C += [(-330, -390, 122), (-720, -520, 146), (-820, -480, 140), (0, -480, 112), (-100, -380, 100), (120, -560, 122), (430, -780, 138), (700, -300, 138), (800, -180, 142), (640, -80, 126), (700, 180, 118), (480, 20, 100), (450, 480, 84), (300, 600, 78), (170, 720, 72), (720, 560, 98), (-500, -100, 104), (-700, -50, 108), (-420, -230, 110), (-830, 60, 96), (-120, -60, 72), (-300, 90, 66), (-1130, 300, 110), (-1140, -300, 150), (-1130, 700, 90), (-600, 1110, 80), (0, 1120, 88), (600, 1090, 110), (1130, -100, 160), (1130, 650, 140), (1130, -700, 165), (850, -1080, 180), (0, -1140, 180), (-500, -1100, 185), (-1000, -950, 180), (LC[0], LC[1], 39), (-250, 640, 41), (-600, 640, 41), (-745, 560, 47), (-745, 660, 47), (-620, 790, 46), (-420, 760, 42), (-330, 430, 41), (-560, 430, 42)]
for rv, k_ in ((RV, lambda x: x < 300 or x > 740), (BR, lambda x: x < -760)): C += [(x, z, float(rv.level(s_)) + 2.6) for (x, z), s_ in zip(rv.p[::8], rv.s[::8]) if k_(x) and min(np.hypot(x - q[0], z - q[1]) for q in C) > 30]
FLD = tps(C); w.log("field %d points, %.0f .. %.0f" % (len(C), FLD.min(), FLD.max()))
def edgef(x, z): return (np.abs(x / 1500.) ** 5 + np.abs(z / 1500.) ** 5) ** .2 * 1500 + 60 * fbm(x / 430, z / 430, 2, 41) + 20 * fbm(x / 110, z / 110, 2, 42)
def rimh(x, z): a = np.arctan2(-x, z); return (135 + 55 * noise(x / 500, z / 500, 6)) * (1 - .4 * np.exp(-((a - .5) / .5) ** 2))      # lower beyond the lake
def base(x, z): x, z = np.asarray(x, float), np.asarray(z, float); return samp(FLD, x, z) + rimh(x, z) * T(1225, 1480, edgef(x, z))
w.solve_roads(base); X, Z = w.X.astype(float), w.Z.astype(float)
for e in w.net.edges + w.net.exits:
    i = np.abs(e.slope).argmax(); k = np.abs(e.k); print('  %-16s %-6s L %4.0f steepest %4.1f%% at %4.0f  y %.0f..%.0f  min radius %.0f' % (e.name, e.cls, e.L, e.slope[i] * 100, e.s[i], e.y[0], e.y[-1], 1 / max(k[(e.s > e.lead0 + 30) & (e.s < e.L - e.lead1 - 30)].max(initial=1e-4), 1e-4)))
print({c: round(sum(e.L for e in w.net.edges if e.cls == c)) for c in w.net.cls}, "fords", [(f['e'].name, np.round(f['p']).tolist(), round(f['y'], 2)) for f in FORDS])
sd_, ss_ = polyline_dist(X, Z, RV.p[::2]); bd_, bs_ = polyline_dist(X, Z, BR.p[::2]); lk = lakef(X, Z)
if STAGE == "layout":
    out = sys.argv[1]; H = w.H; w.color[:] = np.where((np.floor(H / 10) % 2 == 0)[..., None], (.42, .52, .30), (.36, .46, .26)); w.color[(sd_ < RV.half(ss_)) | (bd_ < 4)] = (.2, .4, .6); w.color[lk < 1] = (.2, .4, .6); w.lightmap = np.ones((N, N, 4), np.float32); w.hole = np.zeros((N, N), bool); w.preview(os.path.join(out, "layout.png")); sys.exit()
# ------------------------------------------------------------------ 3. shape the land
WI = Wide(); Xe, Ze = WI.X, WI.Z; De = samp(w.Dall, Xe, Ze) + np.maximum(np.maximum(np.abs(Xe), np.abs(Ze)) - 1536, 0); me = edgef(Xe, Ze); rh = rimh(Xe, Ze); sde = samp(np.minimum(sd_, bd_ + 6), Xe, Ze); lke = samp(lk, Xe, Ze)
U = 4.6 * T(1190, 1400, me) * T(10, 60, De) * rh / 140 * (1 + .5 * noise(Xe / 260, Ze / 260, 50)) + 1.2 * T(26, 90, De) * T(30, 80, sde) * T(1.05, 1.4, lke); cap = (.85 + .25 * noise(Xe / 170, Ze / 170, 51) + .2 * fbm(Xe / 60, Ze / 60, 2, 49)) * (.35 + .65 * T(8, 110, De))
WI.H = samp(FLD, Xe, Ze) + 5. * fbm(Xe / 95, Ze / 95, 3, 47) * T(14, 70, De) * T(1.05, 1.35, lke); WI.H = blur2(erode(U, U < .12, WI.H, cap, WI.c, np.full_like(Xe, .55)).astype(np.float32), .7); w.log("eroded, top %.0f" % WI.H.max())
mt = blur2((WI.at(X, Z) - FLD).astype(np.float32), 1.2) * T(5, 34, w.D); w.H = FLD + mt + (1.2 * fbm(X / 38, Z / 38, 3, 12) + .5 * fbm(X / 13, Z / 13, 2, 13)) * T(5, 30, w.E) * T(1.03, 1.3, lk)
SL = RV.level(ss_); hw_ = RV.half(ss_) + 1.2 * noise(ss_ / 26, ss_ * 0, 14); dp_ = np.minimum(RV.depth(ss_), .85); g0, g1 = RV.near(760, -795), RV.near(300, -440)
gorge = T(g0 - 40, g0 + 40, ss_) * T(g1 + 60, g1 - 60, ss_); bs = .42 + 1.05 * gorge; q = np.maximum(sd_ - hw_, 0); bed = SL - dp_ + q * bs + (1.1 + 1.6 * gorge) * noise(X / 13, Z / 13, 15) * T(1, 8, q)
w.H = np.minimum(w.H, bed + .006 * np.maximum(sd_ - 45, 0) ** 2); bank = SL + .45 + .25 * noise(X / 9, Z / 9, 16); w.H = np.where((q > 2.4) & (sd_ < 60), np.maximum(w.H, np.minimum(bank, SL - dp_ + q * bs + .3)), w.H)      # the banks always stand above the water
BL = BR.level(bs_); bh = BR.half(bs_); q2 = np.maximum(bd_ - bh, 0); bb = BL - .35 + q2 * .45 + .5 * noise(X / 9, Z / 9, 17) * T(1, 6, q2); w.H = np.minimum(w.H, bb + .01 * np.maximum(bd_ - 25, 0) ** 2); w.H = np.where((q2 > 1.5) & (bd_ < 26), np.maximum(w.H, np.minimum(BL + .35, bb + .3)), w.H)
k = T(1.10, .55, lk); lake_ = T(1.08, .98, lk); w.H = np.minimum(w.H, WL + 38 * np.maximum(lk - .995, 0) + 300 * np.maximum(lk - 1.12, 0) ** 2) * (1 - lake_) + (WL - .22 - 4.2 * k) * lake_; w.H = np.where((lk > 1.075) & (lk < 1.5) & (sd_ > 30) & (bd_ > 16), np.maximum(w.H, WL + .30 + .2 * noise(X / 9, Z / 9, 18)), w.H)
for x in w.exits:      # open cuttings to the tunnels, not trenches
    e_ = x['e']; d_, s_ = polyline_dist(X, Z, e_.p[::4].tolist() + [e_.p[-1].tolist()]); al = (X - x['p'][0]) * x['d'][0] + (Z - x['p'][1]) * x['d'][1]; w.H = np.minimum(w.H, np.interp(s_, e_.s, e_.y) + 2.5 + .62 * np.maximum(d_ - 11, 0) + .0022 * np.maximum(d_ - 50, 0) ** 2 + .8 * np.maximum(al - 3, 0))
w.bridges(gap=2.0, min_len=14., margin=4., skip=(), area=(sd_ < 40) | (bd_ < 6))
WB = []
for e in w.net.edges:      # the timber bridge is made of 3 m pieces
    if e.cls == "forest" or not e.bridge: continue
    e.br[:] = False
    for i, (a0, a1) in enumerate(e.bridge): m = int(np.ceil((a1 - a0) / 3)); c = (a0 + a1) / 2; e.bridge[i] = (c - 1.5 * m, c + 1.5 * m); e.br |= (e.s >= c - 1.5 * m) & (e.s <= c + 1.5 * m); WB.append((e, c - 1.5 * m, m))
w._stamp(); w.carve(); E, D = w.E, w.Dall; print("timber bridges", [(e.name, round(a), m * 3) for e, a, m in WB])
def leaks():
    """can a car climb out of the forest? flood fill over slopes under 34 degrees"""
    q = w.H[::2, ::2]; ok = blur2(np.hypot(*np.gradient(q, 6.)).astype(np.float32), .7) < .67; f = (w.D[::2, ::2] < 3) & ok; n = 0
    while f.sum() != n:
        n = f.sum()
        for _ in range(12): f[1:] |= f[:-1]; f[:-1] |= f[1:]; f[:, 1:] |= f[:, :-1]; f[:, :-1] |= f[:, 1:]; f &= ok
    j, i = np.where(f); m = np.maximum(np.abs(ORG + i * 6), np.abs(ORG + j * 6)); k = m > 1490; print("reachable %.0f %%, points at the map edge: %d" % (f.mean() * 100, k.sum()), [(int(ORG + a * 6), int(ORG + b * 6)) for a, b in list(zip(i[k], j[k]))[::max(1, k.sum() // 8)]])
leaks()
if STAGE == "land":
    e = [e for e in w.net.edges if e.name == "Gorge Road"][0]; [print("cross", round(e.s[i]), round(e.y[i]), [round(float(samp(w.H, *(e.p[i] + rgt(e.t[i]) * o)))) for o in (-60, -40, -25, -15, 0, 15, 25, 40, 60)], round(float(samp(FLD, *e.p[i])))) for i in range(20, e.n, 40)]
if STAGE == "land":
    out = sys.argv[1]; w.color[:] = (.36, .46, .24); sl_ = w.slope(); w.color[sl_ > .8] = (.45, .42, .36); w.color[(np.where(sd_ < 30, SL, -99) > w.H) | (np.where(bd_ < 8, BL, -99) > w.H) | ((lk < 1.08) & (w.H < WL))] = (.2, .4, .6); w.light(); w.preview(os.path.join(out, "land.png"), 0); sys.exit()
# ------------------------------------------------------------------ 4. yards and clearings
NAMED = {}
for e in w.net.edges: NAMED.setdefault(e.name, []).append(e)
def ed(a, b): return [e for e in w.net.edges if {e.a, e.b} == {a, b}][0]
def spot(e, at, side, off):
    """point beside a road: at = metres along it, side +1 right / -1 left, off = metres outside its edge"""
    p, t, _ = w.net.at(e, np.array([at])); r = rgt(t[0]) * side; return p[0, [0, 2]] + r * (e.c['hw'] + off), t[0], r, float(p[0, 1])
PADS = np.full((N, N), 1e3); CLEAR = np.zeros((N, N))
def pad(e, at, side, off, hl, hd, blend=10., clear=10.):
    """level yard beside a road, half length hl along it, half depth hd. Returns centre, direction, outward, height"""
    global PADS, CLEAR
    c, u, r, y = spot(e, at, side, off + hd); pp, _, _ = w.net.at(e, np.clip([at - hl, at + hl], 0, e.L)); g = float(pp[1, 1] - pp[0, 1]) / (2 * hl); al = (X - c[0]) * u[0] + (Z - c[1]) * u[1]; ac = (X - c[0]) * r[0] + (Z - c[1]) * r[1]; d = np.maximum(np.abs(al) - hl, np.abs(ac) - hd)
    yp = y - .05 + g * np.clip(al, -hl - 6, hl + 6) * T(hd * .2, -hd, ac); yp = np.where(np.abs(w.YR - yp) < 6, w.YR - .07 + (yp - w.YR + .07) * T(1.5, 9., E), yp); k = T(blend, 0, d) * T(1.0, 2.8, E); w.H = w.H * (1 - k) + yp * k; PADS = np.minimum(PADS, d); CLEAR = np.maximum(CLEAR, T(clear, 0, d)); return c, u, r, y
gy = lambda q: float(w.ground(q[0], q[1]))
RGR = pad(ed("SL", "RS"), ed("SL", "RS").L - 85, -1 if (rgt(ed("SL", "RS").t[-40]) @ (np.array(LC) - ed("SL", "RS").p[-40])) > 0 else 1, 1.5, 26, 14)      # ranger station, on the hill side of the lake road
SAWY = pad(ed("SAW", "C1"), 75, 1, 1.5, 28, 17); LOGY = pad(ed("LOG", "NW"), 70, 1, 1.5, 24, 14); CAMPY = pad(ed("CAMP", "RS"), 62, -1, 2., 24, 20, clear=6.); GVY = pad(ed("GV", "NE"), 48, 1, 1., 11, 6, clear=14.)
JT = ed("JET", "SL"); _pj = [(lakef(*spot(JT, at, sd, 12.)[0]), at, sd) for at in np.arange(24, JT.L - 60, 6.) for sd in (1, -1)]; _, JA, JS = min(_pj); JETY = pad(JT, JA, JS, 1.5, 12, 6); LAY = [pad(e, f * e.L, sd, 1., 13, 3.4, 8., 4.) for e, f, sd in ((ed("JW", "NW"), .45, 1), (ed("NE", "JE"), .50, -1), (ed("SE", "SS"), .5, 1), (ed("SS", "SL"), .55, 1), (ed("RS", "JW"), .5, 1))]
w.H = np.where((E < 1.0) & (np.abs(w.H - w.YR) < 1), np.minimum(w.H, w.YR - .10), w.H); w.quant()
# ------------------------------------------------------------------ 5. colours, forest, light
wet = (np.where(sd_ < hw_ + 14, SL, -99) > w.H) | (np.where(bd_ < bh + 6, BL, -99) > w.H) | ((lk < 1.09) & (w.H < WL)); wetd = blur2(wet.astype(np.float32), 1.5)
sl = w.slope(); sb = blur2(sl.astype(np.float32), 1.5); f1 = fbm(X / 210, Z / 210, 4, 71) * .5 + .5; f2 = fbm(X / 40, Z / 40, 3, 72) * .5 + .5; hf = w.H.astype(np.float32); curv = np.clip((blur2(hf, 7.) - hf) * .12, -1, 1); me_ = edgef(X, Z)
valley = np.maximum(T(150, 60, sd_) * T(110, 80, hf), T(1.9, 1.3, lk)); glade = T(.70, .77, fbm(X / 105, Z / 105, 2, 75) * .5 + .5 + .06 * valley) * T(.5, .3, sb) * T(1250, 1150, me_)      # clearings, more of them in the valley
forest = np.clip(1 - glade, 0, 1) * (1 - CLEAR) * (1 - T(.02, .3, wetd)) * T(1.12, 1.22, lk) * T(1.45, 1.05, sb)
gv = GVY; va = (X - gv[0][0]) * gv[2][0] + (Z - gv[0][1]) * gv[2][1]; vb = np.abs((X - gv[0][0]) * gv[1][0] + (Z - gv[0][1]) * gv[1][1]); openv = 1 - T(-3, 4, va) * T(24 + .8 * np.maximum(va, 0), 14 + .5 * np.maximum(va, 0), vb) * T(150, 100, va)      # nothing in front of the gorge view
openv = openv * (1 - .75 * T(1.55, 1.35, lk) * T(80, 60, np.minimum(np.hypot(X - JETY[0][0], Z - JETY[0][1]), 1e3))); forest = forest * openv
w.paint_ground((.27, .32, .165), (.37, .36, .31), rock_at=(1.02, 1.40), verge=(.36, .33, .22)); mixin = lambda c, t: w.color * (1 - t[..., None]) + np.asarray(c, np.float32) * t[..., None]
w.color = mixin((.27, .225, .145), forest * T(.42, .62, f2) * .85 * (1 - w.rock)); w.color = mixin((.20, .28, .115), forest * T(.52, .34, f2) * .8 * (1 - w.rock * .4)); w.color = mixin((.36, .43, .20), glade * (1 - w.rock) * .8); w.color = mixin((.42, .42, .23), glade * T(.52, .70, f2) * .5)
w.color = np.clip(w.color * (1 - .22 * np.clip(curv, 0, 1) + .08 * np.clip(-curv, 0, 1))[..., None], 0, 1).astype(np.float32); yard = T(1.5, 0, PADS); w.color = mixin((.15, .205, .10), forest * T(50, 170, D) * .85);      # crowns beyond the drawn trees
w.gravel = np.maximum(w.gravel, yard * .9); w.color = mixin((.44, .39, .29), yard * .8)
shore = np.clip(T(.02, .25, wetd) + T(hw_ + 5, hw_ + 1, sd_) * .8, 0, 1); w.gravel = np.maximum(w.gravel, shore * (1 - gorge * .7)); w.rock[:] = np.maximum(w.rock, np.maximum(T(.70, .95, sb), shore * gorge)); w.color = mixin((.33, .31, .24), shore); w.color = mixin((.24, .32, .13), T(.35, .5, f2) * gorge * T(60, 20, sd_) * .45); w.sand[:] = 0; w.surface[:] = SURF['grass']; w.surface[(PADS < 1) | (shore > .5)] = SURF['gravel']
w.info.update(reflect=[1., 7., 15.], near_sun=[.22, .36, 32., 62.], fleck=[20., 30., .8], base_layers=[1, 0], layers=[2, 3, 3], strata=[[.38, .38, .33], [.35, .35, .30], [.41, .40, .35], [.36, .36, .31], [.40, .39, .33], [.42, .41, .35]], strata_h=9., verge_col=[.36, .33, .22], dirt_col=[.47, .36, .25], dust=True, dust_floor=44., shaders=dict(terrain="hills_terrain", road="forest_road", cliff="desert_cliff", backdrop="desert_backdrop"), tod={
    "0": dict(sun=[1., .955, .86], e=1.45, amb=.74, dust=[.0034, 24., .00026, 5.], dust_col=[.60, .72, .79], dust_sun=[.95, .95, .86], fog=.0002, fogc=[.64, .75, .82], fill=[.64, .74, .84, .40], halo=.4, rays=.45, through=.9),
    "1": dict(sun=[1., .87, .66], e=1.75, gain=.88, scatter=.25, fog=.0003, fogc=[.70, .76, .78], fill=[.60, .70, .82, .50], dust=[.0080, 19., .00030, 6.], dust_col=[.55, .65, .70], dust_sun=[1., .90, .70], halo=.8, rays=1.2, through=.95),
    "2": dict(sun=[1., .60, .34], e=1.45, scatter=.25, fog=.0003, fogc=[.50, .50, .54], fill=[.50, .56, .66, .55], dust=[.0070, 22., .00040, 7.], dust_col=[.38, .43, .52], dust_sun=[1., .66, .40], halo=.7, rays=.7, through=1.),
    "3": dict(dust=[.0050, 40., .00090, 8.], dust_col=[.66, .72, .70], dust_sun=[.72, .77, .75], fog=.0008, fogc=[.66, .72, .70]),
    "4": dict(e=.36, amb=.95, dust=[.0026, 26., .00030, 6.], dust_col=[.065, .085, .11], dust_sun=[.09, .11, .14])})
# ------------------------------------------------------------------ 6. buildings and camp things
PCS = {}
for n_ in ("kit_nature", "kit_forest"): PCS.update(json.load(open(os.path.join(WORLDS, n_, "kit.json")))['pieces'])
def kit(n, ranges, solid=True, piece=None, first=0, **k):
    p = PCS[piece or n]; cl = [("box", c['pos'], [q / 2 for q in c['size']]) if c['type'] == 'box' else ("cyl", c['pos'], c['radius'], c['height']) for c in p['colliders']] if solid else []; m = len(p['lods']) - first; return w.kind(n, p['lods'][first:], mat="keep", ranges=[list(r)[:m - 1] + [r[-1]] if m < len(r) else r for r in ranges], collider=cl, **k)
kit("lodge", ((0, 50, 420), (45, 0, 800), (60, 0, 1200))); kit("cabin", ((0, 50, 380), (45, 0, 700), (60, 0, 1000))); kit("tower", ((0, 60, 700), (45, 0, 1200), (60, 0, 1800))); kit("saw_shed", ((0, 60, 420), (45, 0, 800), (60, 0, 1200))); kit("log_pile", ((0, 40, 260), (24, 0, 420), (36, 0, 600))); kit("boards", ((0, 140), (28, 240), (40, 340)), shadow=False)
kit("tent", ((130,), (220,), (320,)), colors=True); kit("picnic", ((0, 80), (22, 130), (32, 190)), shadow=False); kit("campfire", ((0, 60), (20, 90), (30, 130)), shadow=False); kit("pier", ((0, 40, 300), (30, 80, 500), (40, 110, 700))); kit("boat_row", ((0, 24, 220), (16, 45, 380), (24, 60, 520)), colors=True); kit("trail_post", ((60,), (100,), (150,)), shadow=False); kit("fence_wood", ((0, 120), (26, 200), (38, 300)), shadow=False)
BOX = []; POOL = []
def lay(n, c, u, r, along, out, yaw=0., y=None, half=None, h=5., **k):
    """a piece in a yard: metres along the road and outwards from the yard's middle. Its front looks at the road, plus yaw"""
    q = c + u * along + r * out; a = np.arctan2(r[0], r[1]) + yaw; w.put(n, *q, a, y=gy(q) if y is None else y, **k)
    if half: w.occluder(*q, *half, a, h); BOX.append((*q, np.hypot(*half)))
    return q
c, u, r, y = RGR; q = lay("lodge", c, u, r, -4, 6, half=(7.2, 3.6), h=5.5); lay("tower", c, u, r, 19, 7, half=(1.6, 1.6), h=10); POOL += [(*(c - u * 4 - r * 1), 12.), (*(c + u * 14 - r * 2), 9.)]; lay("picnic", c, u, r, -18, 2, .4); lay("picnic", c, u, r, -20, 8, 1.4)
c, u, r, y = SAWY; lay("saw_shed", c, u, r, 2, 10, half=(9., 4.5), h=5.5); POOL.append((*(c + r * 2), 14.)); [lay("log_pile", c, u, r, a, o, np.pi / 2 + j) for a, o, j in ((-20, -8, .05), (-20, -3.6, -.04), (-19, 6, .02), (20, 9, .06))]; [lay("boards", c, u, r, a, o, np.pi / 2 * i + .06 * a) for a, o, i in ((16, -9, 1), (21, -7.5, 1), (22, -2.5, 0))]
c, u, r, y = LOGY; [lay("cabin", c, u, r, a, 8.5, j, half=(3.9, 2.7), h=4.5) for a, j in ((-15, .10), (-3.5, -.06))]; [lay("log_pile", c, u, r, a, o, np.pi / 2 + j) for a, o, j in ((9, 8, .05), (17, 8.5, -.06), (17, 3.5, .03))]; lay("campfire", c, u, r, -9, -1); POOL += [(*(c - u * 9 + r * 1), 12.)]
c, u, r, y = CAMPY; TC_ = [(1., .42, .16), (.95, .75, .18), (.22, .48, .72), (.36, .62, .30), (.82, .26, .22), (.90, .86, .74)]
for i, a in enumerate(np.linspace(.25, 5.6, 6)): q = c + u * 14 * np.cos(a) + r * (2 + 12 * np.sin(a)); d = c + r * 2 - q; w.put("tent", *q, np.arctan2(-d[0], -d[1]), y=gy(q) + .02, scale=1.15, col=TC_[i]); BOX.append((*q, 1.8))
lay("campfire", c, u, r, 0, 2); lay("picnic", c, u, r, -7, -3, .5); lay("picnic", c, u, r, 7, -4, -.4); lay("cabin", c, u, r, -17, 13, .5, half=(3.9, 2.7), h=4.5); POOL += [(*(c + r * 2), 13.)]
c, u, r, y = GVY; lay("picnic", c, u, r, -7, 1.5, .3); fx = np.arange(-4, 5) * 3.03; q = c[None] + u * fx[:, None] + r * 5.4; w.put("fence_wood", q[:, 0], q[:, 1], np.arctan2(-u[1], u[0]), y=w.ground(q[:, 0], q[:, 1])); BOX.append((*c, 12.))
c, u, r, y = JETY; dd = r if lakef(*(c + r * 40)) < lakef(*(c - r * 40)) else -r; run = next(s for s in np.arange(0, 120, 1.) if w.ground(*(c + dd * s)) < WL - .1)      # jetty: from the shore out into the lake
for i in range(6): q = c + dd * (run + 1.0 + i * 6.); w.put("pier", *q, np.arctan2(dd[0], dd[1]), y=WL)
for i, o in ((2, 2.6), (4, -2.7)): q = c + dd * (run + i * 6.) + np.array([-dd[1], dd[0]]) * o; w.put("boat_row", *q, np.arctan2(dd[0], dd[1]) + .15 * o, y=WL, col=(.9, .95, 1.))
JDIR = dd; POOL.append((*(c + dd * 2), 9.)); BOX.append((*(c + dd * run), 6.)); print("jetty", np.round(c), "shore after %d m" % run); [lay("picnic", *q, 7, .8, .2) for q in LAY]
for e, a0, m in WB:      # timber bridge
    kit("bridge", ((0, 70, 500), (40, 110, 800), (60, 160, 1100)), solid=False); kit("trestle", ((0, 300), (40, 500), (60, 700)), solid=False, shadow=False); S = a0 + 1.5 + np.arange(m) * 3.; P, t, b = w.net.at(e, S); P0, _, _ = w.net.at(e, S - 1.5); P1, _, _ = w.net.at(e, S + 1.5); g = (P1[:, 1] - P0[:, 1]) / 3
    K_ = {q['name']: q for q in w.kinds}; K_["bridge"]['rows'].append(np.c_[P, np.arctan2(t[:, 0], t[:, 1]), np.ones(m), -g * t[:, 0], -g * t[:, 1], RS.rand(m), np.ones((m, 3))]); i = np.arange(1, m, 3); K_["trestle"]['rows'].append(np.c_[P0[i], np.arctan2(t[i, 0], t[i, 1]), np.ones(len(i)), np.zeros((len(i), 3)), np.ones((len(i), 3))])
    S = np.linspace(a0, a0 + 3 * m, m + 1); P, t, b = w.net.at(e, S)
    for sd in (1, -1): mb = MB(); q = 3.30 * sd; from owprops import _extrude; [_extrude(mb, P, t, b * 0, pr, CONC) for pr in ([(q, -.3), (q, 1.05)], [(q, 1.05), (q + .16 * sd, 1.05)], [(q + .16 * sd, 1.05), (q + .16 * sd, -.3)])]; w.solid(mb)
for e in w.net.edges:      # posts at both ends of every trail
    if e.cls in ("trail", "mud"):
        for s, d in ((e.cut0 + 9, 1), (e.L - e.cut1 - 9, -1)): p, t, _ = w.net.at(e, np.array([s])); q = p[0, [0, 2]] + rgt(t[0]) * d * (e.c['hw'] + 1.1); w.put("trail_post", *q, np.arctan2(t[0, 0] * d, t[0, 1] * d), y=gy(q))
pl = np.array(POOL)
for rad in np.unique(pl[:, 2]): w.lamp_pools(pl[pl[:, 2] == rad][:, :2], float(rad), (1., .72, .40), .62)
w.pool[:] = np.minimum(w.pool, .85)
w.light()
if STAGE == "map": w.color[wet] = (.16, .28, .30); w.preview(os.path.join(sys.argv[1], "map.png"), 0); sys.exit()
# ------------------------------------------------------------------ 7. trees
clr = np.ones((N, N), np.float32)
for x, z, rr in BOX: clr = np.minimum(clr, T(rr + .5, rr + 5, np.hypot(X - x, Z - z))) if rr > 0 else clr
V = "res://world/gen/veg.res:"; KT = "res://worlds/kit_trees/"; LF = dict(mat="conifer", tex=KT + "tex/trees.png"); near = T(80, 45, D); dens = .30 + .70 * T(80, 36, D); fp = dens * forest * clr * T(1505, 1440, np.maximum(np.abs(X), np.abs(Z))); mix_ = T(.44, .60, fbm(X / 150, Z / 150, 3, 77) * .5 + .5 + .22 * valley); pin_ = T(.50, .62, fbm(X / 180, Z / 180, 3, 78) * .5 + .5) * (1 - mix_)
TREES = []; IT = dict(lod_fade=8., imp_rows=4, imp_tex=KT + "tex/imp.png", imp_tex_n=KT + "tex/imp_n.png", bark=[1., .96, .9]); IMP = dict(pine=dict(imp_row=3, imp_size=[9.6, 14.], tint=[.88, 1., .84], **IT))
# the engine draws whole 64 m cells of a level, so only the first row beside a road has the full tree. Behind it: the light mesh for a short way, then pictures
FARR = (420, 600, 820); FIRS = (("a", "", [.92, 1., .88]), ("b", "_b", [.83, .96, .93]), ("c", "_c", [1.02, 1.02, .80]))      # three scanned firs, each with its own green
for i_, (m_, n_, t_) in enumerate(FIRS):
    p_ = dict(imp_row=i_, imp_size=[9.6, 19.2], tint=t_, **IT); c_ = [("cyl", (0, 1.6, 0), .28, 3.6)]
    w.kind("spruce_row" + n_, [KT + "mesh/fir_%s_0.res" % m_, KT + "mesh/fir_%s_1.res" % m_, "impostor"], ranges=((0, 20, FARR[0]), (9, 34, FARR[1]), (15, 46, FARR[2])), collider=c_, params=p_, **LF)['shadow_lods'] = [0, 0, 2]; w.kind("spruce" + n_, [KT + "mesh/fir_%s_1.res" % m_, "impostor"], ranges=((16, FARR[0]), (22, FARR[1]), (28, FARR[2])), collider=c_, density=(.72, .85, 1.), shadow=False, params=p_, **LF)
w.kind("pine", [KT + "mesh/pine_1.res", "impostor"], ranges=((18, FARR[0]), (30, FARR[1]), (44, FARR[2])), collider=[("cyl", (0, 1.6, 0), .28, 3.6)], density=(.72, .85, 1.), shadow=False, params=IMP["pine"], **LF)
kit("poplar", ((18, FARR[0]), (28, FARR[1]), (40, FARR[2])), first=1, density=(.75, .85, 1.), colors=True, shadow=False)      # slim, birch-like
def trees(n, p, step, road, h, **k): TREES.append((w.scatter(n, p, step=step, road=road, tilt=0., sink=.25, **k), h, n))
row1 = T(7.2, 5.8, E); rest = 1 - row1; rows_ = T(26, 12, E); sp = 1 - .45 * mix_ - .55 * pin_      # the first rows stand close, so a road is a corridor of trunks
trees("spruce_row", np.clip(fp * row1 * .95, 0, 1), 5.6, 2.4, 18.8, slope_max=1.3, sizes=(.62, 1.3)); trees("spruce", np.clip(fp * rest * sp * (.70 + .5 * rows_), 0, .97), 6.4, 5., 18.8, slope_max=1.3, sizes=(.62, 1.38)); trees("pine", fp * rest * np.maximum(pin_, .12) * .78, 7.4, 5., 12.6, slope_max=1.2, sizes=(.95, 1.7)); trees("poplar", fp * (rest + .35 * row1) * np.maximum(mix_, .05) * .55, 7.4, 2.8, 17., slope_max=1.0, sizes=(.55, 1.0))
for i_, (q_, h_, n_) in enumerate(TREES):      # open shore from the Lake Jetty stop to the jetty; taken out afterwards, so every other tree stays where it was
    ab = JETY[0] - (-242., 838.); u_ = np.clip(((q_[:, 0] + 242) * ab[0] + (q_[:, 1] - 838) * ab[1]) / (ab @ ab), 0, 1); o_ = np.hypot(q_[:, 0] + 242 - ab[0] * u_, q_[:, 1] - 838 - ab[1] * u_) > 26; k_ = [q for q in w.kinds if q['name'] == n_][0]['rows']; assert len(k_[-1]) == len(q_); k_[-1] = k_[-1][o_]; TREES[i_] = (q_[o_], h_, n_); print("jetty view:", n_, int((~o_).sum()), "out")
# no two trees alike: stands of young and of old trees, a slight lean, and the three firs mixed, one of them leading in each part of the forest. Own random numbers, so nothing else moves
r_ = np.random.RandomState(64); KN = {q['name']: q for q in w.kinds}; age_ = lambda x, z: fbm(x / 46, z / 46, 3, 91)
for i_, (q_, h_, n_) in enumerate(TREES):
    if n_ == "poplar": continue
    a_ = KN[n_]['rows'][-1]; m_ = len(a_); f_ = np.clip(1 + .75 * age_(a_[:, 0], a_[:, 2]) + r_.normal(0, .13, m_), .55, 1.3); s_ = np.clip(a_[:, 4] * f_, .42, 1.42 if n_ != "pine" else 1.75); a_[:, 1] += .25 * (a_[:, 4] - s_); a_[:, 4] = s_; q_[:, 2] = s_; l_ = np.radians(np.abs(r_.normal(0, 2.0, m_)).clip(0, 5.5)); g_ = r_.rand(m_) * 2 * np.pi; a_[:, 5] = np.sin(l_) * np.cos(g_); a_[:, 6] = np.sin(l_) * np.sin(g_)
    if n_ == "pine": continue
    v_ = np.stack([fbm(a_[:, 0] / 90, a_[:, 2] / 90, 2, 95 + j) * 1.1 + r_.rand(m_) for j in range(3)]).argmax(0)
    for j, (_, x_, _) in enumerate(FIRS[1:], 1): KN[n_ + x_]['rows'].append(a_[v_ == j])
    KN[n_]['rows'][-1] = a_[v_ == 0]; print(n_, "a b c:", np.bincount(v_, minlength=3), "sizes %.2f %.2f %.2f" % tuple(np.percentile(s_, (5, 50, 95))))
c_ = [q for q in w.kinds if q['name'] == "poplar"][0]['rows'][-1]; c_[:, 8:11] *= np.array([.92, 1.0, .74])
for i in range(3):      # soft tree shadows in the baked light, on every quality level
    sh = np.zeros((N, N), np.float32); L_ = w.sun(i); L_ = L_ / L_[1]
    for q, h, n in TREES:
        for f, a_ in ((.30, 1.), (.58, .8), (.82, .4)):
            x = (q[:, 0] - L_[0] * h * q[:, 2] * f - ORG) / CELL; z = (q[:, 1] - L_[2] * h * q[:, 2] * f - ORG) / CELL; i0 = np.floor(x).astype(int); j0 = np.floor(z).astype(int); u_, v_ = x - i0, z - j0
            for di, dj, ww in ((0, 0, (1 - u_) * (1 - v_)), (1, 0, u_ * (1 - v_)), (0, 1, (1 - u_) * v_), (1, 1, u_ * v_)): k = (i0 + di >= 0) & (j0 + dj >= 0) & (i0 + di < N) & (j0 + dj < N); np.add.at(sh, (j0[k] + dj, i0[k] + di), (a_ * ww)[k])
    w.lightmap[..., i] *= 1 - .66 * (1 - np.exp(-.8 * blur2(sh, .6)))
w.lightmap[..., 3] *= 1 - .12 * forest; w.lightmap[..., :3] = np.maximum(w.lightmap[..., :3], np.array([.16, .20, .16], np.float32))      # shade stays readable
# ------------------------------------------------------------------ 8. water, rocks, undergrowth
RK = dict(tex="rocks", tex_n="rocks_n", params=dict(tint=[.70, .84, .58], sat=.55, gain=1.05))
for i, (hx, hy, hz) in ((0, (1.1, .40, .52)), (1, (1.12, .92, 1.1))): w.kind("boulder%d" % i, [V + "rock%d_0" % i, V + "rock%d_1" % i], mat="rock", ranges=((0, 80), (22, 140), (30, 220)), collider=[("box", (0, hy * .8, 0), (hx * .8, hy * .8, hz * .8))], **RK)
dry = np.ones((N, N))
for f in FORDS: dry = np.minimum(dry, T(9, 15, np.hypot(X - f['p'][0], Z - f['p'][1])))
bk = T(hw_ + 5, hw_ + .5, sd_) * T(hw_ - 3.5, hw_ - .8, sd_); inr = T(hw_ - .5, hw_ - 2., sd_) * gorge; bk2 = T(bh + 4, bh + .3, bd_) * T(bh - 1.8, bh - .3, bd_); w.scatter("boulder1", ((.30 + .3 * gorge) * bk + .16 * inr + .25 * bk2 + .010 * forest * near) * dry * T(5, 9, E), step=4.6, road=5, slope_max=2.5, sizes=(.5, 1.7), power=1.6, sink=.35); w.scatter("boulder0", (.36 * bk + .3 * bk2 + .022 * forest * near) * dry * T(3.5, 6, E), step=4.6, road=3.2, slope_max=1.6, sizes=(.5, 1.6), power=1.6, sink=.18)
lp = resample(contours(blur2((1.13 - lk).astype(np.float32), 1.), 0., 200.)[0][0], 10.); lp = lp[:-1] if np.hypot(*(lp[0] - lp[-1])) < 5 else lp; w.lake(WL, lp, deep=(.05, .12, .11), shallow=(.22, .25, .17), shader="forest_water")
def strip(rv, s0, s1, st, extra):
    P, I, c, hw = rv.strip(s0, s1, st, extra); w.water.append(dict(kind="lake", shader="forest_water", level=-900., poly=P, tris=I.astype(np.int32), deep=[.08, .14, .12], shallow=[.27, .27, .19])); return dict(p=c, w=hw.astype(np.float32))
def ex(rv, m): return lambda s: m + sum(9. * T(44, 24, np.abs(s - rv.near(*f['p']))) for f in FORDS if f['rv'] is rv)
def lake_at(rv, lim=.93): i = np.argmax(lakef(rv.p[:, 0], rv.p[:, 1]) < lim); return float(rv.s[i])
w.streams = [strip(RV, 3., lake_at(RV), 7., ex(RV, 3.2)), strip(BR, 3., lake_at(BR), 5., ex(BR, 1.8))]; w.water_scale = 4.
w.water_level = lambda: np.maximum(np.where(lk < 1.13, WL, -1e3), np.maximum(np.where(sd_ < hw_ + 14, SL, -1e3), np.where(bd_ < bh + 6, BL, -1e3)))
kit("log", ((0, 60, 160), (26, 0, 260), (40, 90, 380)), shadow=False); kit("log_short", ((0, 80), (16, 130), (24, 190)), shadow=False); kit("stump", ((0, 60), (14, 90), (22, 130)), shadow=False); und = fp * near * dry
def off(p): return p * T(2.5, 6, PADS)
w.scatter("log", off(.016 * und + .012 * bk), step=8, road=6.2, slope_max=.5, sizes=(.7, 1.15), tilt=.9, sink=.05, cap=1500); w.scatter("log_short", off(.020 * und), step=7, road=3.4, slope_max=.6, sizes=(.7, 1.2), tilt=.9, sink=.05, cap=1600); w.scatter("stump", off(.018 * und + .10 * T(60, 25, np.hypot(X - LOGY[0][0], Z - LOGY[0][1])) * T(4, 9, PADS)), step=7, road=2.6, slope_max=.6, sizes=(.6, 1.1), tilt=.5, sink=.05, cap=1800)
kit("fern", ((16,), (22,), (30,)), first=1, solid=False, shadow=False, density=(.45, .75, 1.)); kit("flowers", ((22,), (40,), (55,)), solid=False, shadow=False, density=(.4, .8, 1.)); [w.kind("shrub%d" % i, [V + "shrub_%d" % (i // 2)], ranges=((36,), (60,), (85,)), shadow=False, density=(.5, .8, 1.), mat="leaf", tex="ground_veg", params=dict(tint=[.80, .98, .62], sat=.8, cols=[0, 1, 3, 1], ucell=.25, cut=.4)) for i in (0, 2)]
def small_ferns():      # wood ferns: half the size, in twos and threes
    k = [q for q in w.kinds if q['name'] == "fern"][0]; a = k['rows'][-1]; r2 = np.random.RandomState(31); a[:, 4] *= .52; o = [a]
    for i in range(1, 3): b = a[r2.rand(len(a)) < 1.1 - .4 * i].copy(); an = r2.rand(len(b)) * 6.283; d = .5 + .9 * r2.rand(len(b)); b[:, 1] -= w.ground(b[:, 0], b[:, 2]); b[:, 0] += np.cos(an) * d; b[:, 2] += np.sin(an) * d; b[:, 1] += w.ground(b[:, 0], b[:, 2]); b[:, 3] = an * 2; b[:, 4] *= .6 + .6 * r2.rand(len(b)); o.append(b)
    k['rows'][-1] = np.vstack(o)
inn = clr * (wetd < .1) * T(1, 3, PADS); w.scatter("fern", (.46 * forest * T(.62, .42, f2) + .10 * forest + .25 * gorge * T(50, 20, sd_)) * inn * T(30, 14, D), step=3.2, road=1.4, slope_max=1.5, sizes=(.7, 1.5), sink=.06, cap=17000); small_ferns(); w.scatter("flowers", .42 * glade * T(.50, .62, f2) * inn * T(26, 10, D), step=2.8, road=1.7, slope_max=.7, sizes=(.6, 1.), sink=.04, cap=5000); [w.scatter("shrub%d" % i, (.14 * forest * (.5 + mix_) + .05) * inn * T(70, 30, D), step=5.5, road=1.9, slope_max=1.2, sizes=(.5, 1.2), sink=.1, cap=6000) for i in (0, 2)]
w.cover[:] = np.clip(1.25 * T(.47, .62, fbm(X / 8, Z / 8, 2, 79) * .5 + .5 + .05 * glade) * (1 - .55 * forest) * (1 - w.rock) * T(.6, 2.2, E) * (wetd < .12) * T(1, 3, PADS), 0, 1); w.ground_cover("tufts", V + "grass_1", range=(0, 28, 42), per_m2=2.6, cells=(2, 3), tex="ground_veg", tint=(.98, 1.08, .68), scale=(.15, .66), wind=.7)
w.structures(pier=26., col=(.60, .58, .52, 1.), parapet=.85, rails=True, skip=("gravel", "trail", "mud"))
for (mt, *_), mb in w.tiles.t.items():
    if mt == 'struct': mb.uv2 = [np.where(np.asarray(q) == 6, 5, q).astype(np.float32) for q in mb.uv2]      # stone, not concrete
w.rails(drop=3.4, classes=("forest",))
# ------------------------------------------------------------------ 9. places, far land
def place(name, e, at, back=False): P, t, _ = w.net.at(e, np.array([at])); d = t[0] * (-1 if back else 1); q = P[0, [0, 2]] + rgt(d) * e.c['hw'] * (.45 if e.cls == "forest" else .2); w.places.append((name, q[0], q[1], d))
e = ed("SL", "RS"); place("Ranger Station", e, e.L - 125); e = ed("SAW", "C1"); place("Sawmill", e, 38); e = ed("LOG", "NW"); place("Log Camp", e, 36); e = ed("CAMP", "RS"); place("Campground", e, 26); place("Lake Jetty", JT, max(JA - 26, 16.)); e, a0, m = WB[0]; place("Old Bridge", e, a0 - 34); e = ed("GV", "NE"); place("Gorge View", e, 40, True); w.views["Gorge View"] = (0.9903, -0.1392); f = FORDS[[q['b'] for q in FORDS].index("CAMP")]; place("River Ford", f['e'], f['s'] - 46)
def back(x, z):
    r = np.hypot(x, z); q = np.maximum(np.abs(x), np.abs(z)); s_ = np.maximum(q / 1960, 1.); ed_ = np.where(q < 1537, samp(w.H, x, z), WI.at(x / s_, z / s_)); a = np.arctan2(-x, z); low_ = np.exp(-((a - .5) / .55) ** 2)
    rg = lambda f, s: 1 - np.abs(noise(x / f, z / f, s)) * 1.6; h = 70 + T(1900, 2900, r) * (120 + 190 * rg(1300, 90) + 60 * rg(420, 91)) * (1 - .6 * low_) + T(3200, 5200, r) * (160 + 230 * rg(2400, 92) + 70 * rg(700, 93)) + T(5600, 9000, r) * (260 + 300 * rg(3600, 94)); k = T(1537, 2500, q); return ed_ * (1 - k) + h * k
mix = lambda a, b, t: np.asarray(a) * (1 - t[..., None]) + np.asarray(b) * t[..., None]
w.backdrop(back, lambda x, z, y, ny: mix((.17, .25, .13), (.36, .37, .31), T(.66, .45, ny)), rings=17); w.coarse = (250., 4)
for f in FORDS: g_ = [float(w.ground(*(f['e'].p[np.abs(f['e'].s - f['s'] - o).argmin()]))) for o in (-14, 0, 14)]; y_ = np.interp(f['s'], f['e'].s, f['e'].y); print("ford %s: water %.2f, road %.2f, %.0f cm deep" % (f['e'].name, f['y'], y_, (f['y'] - y_) * 100))
w.write(["RS", "JW", "NW", "NN", "NE", "JE", "SE", "SS", "SL"], spawn=300.)
