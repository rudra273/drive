"""Snow Mountains: a high valley with a village, a frozen lake, a spruce forest and a switchback pass, ringed by peaks."""
from ow import *
from owprops import _extrude, _posts, CONC, STEEL
w = World("snow", seed=8); w.fixed_places = True; T = lambda a, b, x: smoothstep(a, b, x)
# ------------------------------------------------------------------ 1. road graph
LV = 41.; LC = (-430., 110.); LR = (330., 225.)      # lake level, centre, radii
w.road_class("country", grade=.115, r=9.); w.road_class("village", hw=4.0, walk=2.4, r=7., l=30.)
w.road_class("track", **CLASSES['dirt']); w.road_class("track", grade=.125)
for n, x, z in (("W1", -860, 560), ("V2", -330, 552), ("VW", -60, 500), ("VC", 100, 480), ("VE", 300, 440), ("VN", 120, 340), ("VS", 90, 640), ("E1", 760, 420), ("S1", 850, -410), ("P1", 706, -262), ("N1", -110, -850), ("W2", -870, -420), ("WL", -900, 70), ("L1", 60, -90), ("F1", -400, 960), ("F2", 330, 930), ("H1", -1130, -760)): w.node(n, x, z, y=205. if n == "P1" else None)
w.road("W1", "V2", "country", [(-640, 520), (-470, 560)], name="Valley Road"); w.road("V2", "VW", "country", [(-190, 522)], name="Village Road")
w.road("VW", "VC", "village", name="West Street"); w.road("VC", "VE", "village", name="Main Street"); w.road("VN", "VC", "village", name="Chapel Street"); w.road("VC", "VS", "village", [(104, 560)], name="Mill Lane")
w.road("VE", "VN", "village", [(262, 330)], name="Upper Lane"); w.road("VW", "VS", "village", [(-30, 610)], name="Back Lane")
w.road("VE", "E1", "country", [(460, 410), (610, 455)], name="East Road")
R, Q = [], [(1125, 205), (752, 92), (1118, -22), (748, -136), (1105, -250)]      # hairpin apexes, right / left
for i, (x, z) in enumerate(Q): d = 1 if i % 2 == 0 else -1; R += [(x - d * 34, z + 25), (x - d * 8, z + 17), (x, z), (x - d * 8, z - 17), (x - d * 34, z - 25)]
w.road("E1", "S1", "country", [(900, 335)] + R + [(985, -330)], name="Eagle Pass", smooth=7.)
TN = [(470 - 270 * t, -800 - 62 * t) for t in np.linspace(0, 1, 7)]
w.road("S1", "N1", "country", [(745, -555), (640, -720)] + TN + [(60, -868)], name="Summit Road", tunnel=[(612, 792)])
w.road("S1", "P1", "track", [(775, -335)], name="Viewpoint")
w.road("N1", "W2", "country", [(-270, -850), (-430, -800), (-590, -730), (-690, -560)], name="Gorge Road")
w.road("W2", "WL", "country", [(-930, -250), (-880, -90)], name="Lake Shore"); w.road("WL", "W1", "country", [(-880, 220), (-930, 390)])
w.road("VN", "L1", "country", [(180, 210), (70, 60)], name="Lake Road"); w.road("L1", "N1", "country", [(80, -270), (-30, -420), (60, -570), (-60, -710)], name="Forest Climb")
w.road("L1", "WL", "track", [(-60, -70), (-230, 30), (-470, 60), (-720, 20), (-810, 55)], name="Ice Road")
w.road("W1", "F1", "country", [(-810, 760), (-620, 880), (-520, 1010)], name="Spruce Road"); w.road("F1", "F2", "country", [(-240, 900), (-90, 1010), (110, 1030), (220, 930)], name="Spruce Road East"); w.road("F2", "E1", "country", [(500, 900), (610, 760), (570, 620), (690, 540)], name="Mill Road")
w.road("VS", "F2", "country", [(130, 760), (260, 830)]); w.road("F1", "V2", "track", [(-345, 840), (-400, 740), (-330, 640)], name="Sledge Track"); w.road("W2", "H1", "track", [(-1000, -480), (-1060, -620)], name="Hut Track")
w.exit("east", "E1", (1190, 835), 133., to="forest", to_exit="west", y=66., mids=[(906, 565), (1050, 703)], r=2.4, col=(.62, .63, .65, 1.), verge=(.66, .68, .70)); w.exit("south", "F2", (330, 1208), 180., to="hills", to_exit="north", y=82., mids=[(330, 1020)], col=(.62, .63, .65, 1.), verge=(.66, .68, .70))
# ------------------------------------------------------------------ 2. ground before roads: a smooth field through chosen heights
C = [(-860, 560, 47), (-60, 500, 46), (100, 480, 47), (300, 440, 48), (120, 340, 47), (90, 640, 50), (760, 420, 54), (60, -90, 45), (-900, 70, 44), (70, 60, 46), (180, 210, 48), (770, -335, 211), (706, -262, 204), (-60, -75, 42.5), (-870, -420, 66), (-110, -850, 118), (-430, -800, 96), (-400, 960, 66), (330, 930, 68), (0, 1200, 92), (-800, 1100, 88), (900, 1000, 86), (-1130, -760, 88), (-1060, -620, 82), (-990, -480, 73), (-1250, 100, 70), (-1250, 700, 70), (1250, 600, 76),
     (640, -300, 209), (850, -410, 212), (740, -560, 200), (640, -720, 185), (470, -800, 169), (200, -862, 144), (60, -868, 130), (-20, -860, 123), (0, -90, 43.5), (95, -40, 46), (75, -190, 49), (80, -270, 57), (30, -500, 92), (300, -250, 110), (430, 100, 74), (-650, -650, 90), (-430, -400, 66), (-430, -1200, 170), (300, -1250, 220), (1250, -900, 240), (-1250, -1250, 170), (560, 700, 72), (-600, 760, 58)]
C += [(x, z, 58 + .27 * (300 - z)) for x in (740, 940, 1140) for z in (260, 140, 20, -100, -220)] + [(LC[0] + LR[0] * a, LC[1] + LR[1] * b, LV) for a, b in ((0, 0), (.9, 0), (-.9, 0), (0, .9), (0, -.9))]
C = np.array(C, float); P = C[:, :2] / 1000.
def _u(r2): return .5 * r2 * np.log(r2 + 1e-9)
def _tps():
    """thin-plate spline through C, solved on a 12 m grid, then resampled to the height grid"""
    n = len(P); K = _u(((P[:, None] - P[None]) ** 2).sum(-1)) + np.eye(n) * 2e-4; A = np.block([[K, np.ones((n, 1)), P], [np.ones((1, n)), np.zeros((1, 3))], [P.T, np.zeros((2, 3))]]); s = np.linalg.solve(A, np.r_[C[:, 2], 0, 0, 0])
    g = np.clip(ORG + np.arange(257) * 12., -1300, 1300) / 1000; X, Z = np.meshgrid(g, g); o = s[n] + s[n + 1] * X + s[n + 2] * Z
    for i in range(n): o = o + s[i] * _u((X - P[i, 0]) ** 2 + (Z - P[i, 1]) ** 2)
    c = np.arange(N) * .25; x, z = np.meshgrid(c, c); i = x.astype(int); j = z.astype(int); u, v = x - i, z - j
    return blur2(((o[j, i] * (1 - u) + o[j, i + 1] * u) * (1 - v) + (o[j + 1, i] * (1 - u) + o[j + 1, i + 1] * u) * v).astype(np.float32), 5.)
FLD = _tps()
def lake(x, z): return np.hypot((x - LC[0]) / LR[0], (z - LC[1]) / LR[1]) + .10 * noise(x / 150, z / 150, 5) + .035 * noise(x / 47, z / 47, 6)
def base(x, z): k = T(1.24, 1.01, lake(x, z)); return np.maximum(samp(FLD, x, z), LV + .6) * (1 - k) + LV * k
w.solve_roads(base)
for e in w.net.edges:
    i = np.abs(e.slope).argmax(); print('  %-18s L %4.0f steepest %4.1f%% at %4.0f  y %.0f..%.0f' % (e.name, e.L, e.slope[i] * 100, e.s[i], e.y[0], e.y[-1]))
X, Z, D = w.X, w.Z, w.Dall
# ------------------------------------------------------------------ 3. shape the land
lk = lake(X, Z); ice = lk < 1.01; offl = T(1.02, 1.22, lk)
def erode(U, fix, h, cap, cell, K, m=.45, it=42):
    """stream-power erosion: uplift U per step where not fixed, rivers cut down, slopes stay under cap. Gives real ridges and side valleys"""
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
def blob(cx, cz, rx, rz, rot=0.): c, s = np.cos(rot), np.sin(rot); dx, dz = Xe - cx, Ze - cz; return np.clip(1 - np.hypot((dx * c + dz * s) / rx, (-dx * s + dz * c) / rz), 0, 1)
EN = 504; EC = 8.; EO = -2016.; g_ = EO + np.arange(EN) * EC; Xe, Ze = np.meshgrid(g_, g_)      # wider than the map, the far ring starts from it
De = samp(D, Xe, Ze) + np.maximum(np.maximum(np.abs(Xe), np.abs(Ze)) - 1536, 0); Oe = samp(offl, Xe, Ze); Ve = np.hypot(Xe - 110, Ze - 490); fe = fbm(Xe / 520, Ze / 520, 4, 41)
ed = 1536 - (np.abs(Xe) ** 4 + np.abs(Ze) ** 4) ** .25; el = np.abs(1536 - np.maximum(np.abs(Xe), np.abs(Ze))); low = np.maximum(samp(FLD, Xe, Ze), LV)
rim = np.maximum(T(470, 300, ed + 260 * fe), T(260, 190, 1536 - np.maximum(np.abs(Xe), np.abs(Ze)))); kopf = np.maximum(T(.18, .5, blob(390, -350, 380, 430, .3) + .25 * fe), T(.25, .6, blob(335, -850, 170, 330) + .1 * fe))
free = T(9, 40, De) * Oe * T(210, 330, Ve); knoll = 62 * T(.02, .55, fbm(Xe / 290, Ze / 290, 3, 47)) * T(10, 130, De) * T(1.05, 1.5, samp(lk, Xe, Ze)) * T(210, 380, Ve)
hn = fbm(Xe / 60, Ze / 60, 3, 49); U = 12. * np.maximum(rim, kopf) * free * (1 + .5 * noise(Xe / 260, Ze / 260, 50)); cap = (1.0 + .38 * noise(Xe / 170, Ze / 170, 51) + .22 * hn + .55 * T(400, 200, np.abs(1536 - np.maximum(np.abs(Xe), np.abs(Ze))))) * (.25 + .75 * T(8, 120, De)); EH = low + knoll + hn * 2.5 * T(10, 60, De) * Oe
EH = erode(U, U < .25, EH, cap, EC, 2.5 * (.04 + .96 * T(90, 260, el))); w.log("eroded, top %.0f" % EH.max()); EH = blur2(EH.astype(np.float32), .8)
def esamp(x, z):
    fx = np.clip((x - EO) / EC, 0, EN - 1.001); fz = np.clip((z - EO) / EC, 0, EN - 1.001); i = fx.astype(int); j = fz.astype(int); u, v = fx - i, fz - j; return (EH[j, i] * (1 - u) + EH[j, i + 1] * u) * (1 - v) + (EH[j + 1, i] * (1 - u) + EH[j + 1, i + 1] * u) * v
mt = np.maximum(blur2((esamp(X, Z) - np.maximum(FLD, LV)).astype(np.float32), 1.3), 0); hi_ = T(20, 90, mt); mt = mt * T(5, 30, w.D) + hi_ * (3.2 * fbm(X / 21, Z / 21, 3, 52) + 4. * (np.abs(noise(X / 33, Z / 33, 53)) - .3))
hills = 1.3 * fbm(X / 34, Z / 34, 2, 13) * T(6, 45, D) * T(20, 90, np.hypot(X - 110, Z - 490) - 210)
drift = .32 * noise((X * .8 + Z * .6) / 34, (-X * .6 + Z * .8) / 9., 14) * T(4, 12, w.E) * offl      # wind-blown waves
w.H = np.where(ice, LV, w.H + (mt + hills) * offl + drift)
# gorge with a frozen stream
gorge, gs = polyline_dist(X, Z, spline([(-330, -1330), (-400, -1130), (-420, -960), (-405, -800), (-450, -640), (-430, -470), (-470, -330), (-440, -190), (-450, -100)])); gw = 13 + 6 * noise(gs / 70, gs * 0, 21) + 4 * noise(X / 18, Z / 18, 22); gd = 30 * T(0, 240, gs) * T(1230, 820, gs) + 1.5 * T(1290, 1200, gs); high = w.H.copy(); w.H = w.H - gd * T(gw + 32, gw + 14, gorge)
w.bridges(area=gorge < 42); D = w.Dall
br_ = [w.net.at(e, np.array([(a0 + a1) / 2]))[0][0, [0, 2]] for e in w.net.edges for a0, a1 in e.bridge][0]; bz = np.hypot(X - br_[0], Z - br_[1]); k_ = T(190, 70, bz); gw = gw * (1 - k_) + (34 + .35 * (gw - 13)) * k_      # the gorge opens out so that its walls stand at the bridge ends
for e in w.net.edges:      # nothing of the rock rim may stand above a bridge deck
    for a0, a1 in e.bridge: P_, _, _ = w.net.at(e, np.arange(max(a0 - 60, 0), min(a1 + 60, e.L), 2.)); bd, bs = polyline_dist(X, Z, P_[:, [0, 2]]); high = np.where(bd < 70, high - np.maximum(high - np.interp(bs, np.arange(len(P_)) * 2., P_[:, 1]) + 1.3 + .06 * np.maximum(bd - 6, 0), 0) * T(70, 34, bd), high)
w.H = np.minimum(w.H, high - gd * T(gw + 32, gw + 14, gorge)); S1 = np.where((gs > 30) & (gs < 1120) & (gd > 5), np.minimum(gorge - gw, 95 - gorge), -50.); w.cliffs(S1, high, lean=5., rows=8, talus=.16, talus_w=9, rough=1.3, seed=1)
# tunnel: enough rock over both mouths
te = w.edge("S1", "N1"); o_, u_, r_, hl_, hw_, tg_, _, _ = w._tube_boxes()[0]; al = (X - o_[0]) * u_[0] + (Z - o_[2]) * u_[1]; la = (X - o_[0]) * r_[0] + (Z - o_[2]) * r_[1]
back = hl_ - 2 - np.abs(al); hump = np.minimum(8.5 + .8 * np.maximum(back, 0), 19 + 2.5 * noise(X / 30, Z / 30, 64)) + 1.6 * noise(X / 9, Z / 9, 65) * T(3, 12, back) - .6 * np.maximum(np.abs(la) - 7, 0)
y0_ = o_[1] + tg_ * al; w.H = np.where((back > 0) & (np.abs(la) < 80), np.maximum(w.H, y0_ + hump), w.H); w.H = np.where((back > 0) & (np.abs(la) < 20), np.minimum(w.H, y0_ + 9. + 1.1 * back + .5 * np.abs(la)), w.H); over = (back > -4) & (np.abs(la) < 45)
va = -.66 * (X - 706) + .75 * (Z + 262); vb = np.abs(.75 * (X - 706) + .66 * (Z + 262)); k_ = T(-6, 9, va) * T(95 + .5 * np.maximum(va, 0), 45 + .4 * np.maximum(va, 0), vb) * T(330, 200, va); w.H = w.H * (1 - k_) + np.minimum(w.H, 204.3 - .62 * np.maximum(va - 13.5, 0)) * k_      # open view from the summit
k_ = T(-9, -4, va) * T(18, 14, va) * T(15, 9, vb); w.H = w.H * (1 - k_) + 204.3 * k_      # level place to stop
w.carve()
def leaks():
    """can a car climb out of the valley? flood fill over slopes under 34 degrees"""
    q = w.H[::2, ::2]; ok = blur2(np.hypot(*np.gradient(q, 6.)).astype(np.float32), .7) < .67; f = np.zeros_like(ok); f[np.clip((560 - 0 - int(ORG)) // 6, 0, 511), 246] = True; ok |= f; n = 0
    while f.sum() != n:
        n = f.sum()
        for _ in range(12): f[1:] |= f[:-1]; f[:-1] |= f[1:]; f[:, 1:] |= f[:, :-1]; f[:, :-1] |= f[:, 1:]; f &= ok
    j, i = np.where(f); m = np.maximum(np.abs(ORG + i * 6), np.abs(ORG + j * 6)); k = m > 1490; print("reachable %.0f %%, points at the map edge: %d" % (f.mean() * 100, k.sum()), [(int(ORG + a * 6), int(ORG + b * 6)) for a, b in list(zip(i[k], j[k]))[::max(1, k.sum() // 8)]])
leaks()
# ------------------------------------------------------------------ 4. colours, layers, surfaces
f1 = fbm(X / 190, Z / 190, 4, 71) * .5 + .5; f2 = fbm(X / 40, Z / 40, 3, 72) * .5 + .5; sl = w.slope(); vill = np.hypot((X - 110) / 290, (Z - 490) / 225)
forest = T(.36, .52, f1 + .30 * T(600, 760, Z) + .16 * T(-300, -520, Z) * (X < 400) + .10 * T(-600, -900, X)) * T(218, 165, w.H) * T(1.0, .72, blur2(sl.astype(np.float32), 2.)) * T(1.05, 1.28, vill) * T(1.12, 1.26, lk) * T(16, 34, gorge - gw); forest = forest * T(0, .3, forest) * T(.8, 1.15, np.hypot((X - 640) / 130, (Z + 130) / 190))
w.paint_ground((.80, .835, .875), (.70, .73, .77), rock_at=(.95, 1.35), verge=(.66, .68, .70))
curv = np.clip((blur2(w.H.astype(np.float32), 4.) - w.H) * .10, -.6, 1.); w.color *= (1 - .16 * np.clip(curv, 0, 1) + .05 * np.clip(-curv, 0, 1))[..., None]; m = lambda c, t: w.color * (1 - t[..., None]) + np.asarray(c, np.float32) * t[..., None]
w.color = m((.70, .735, .78), forest * .6); w.color = np.clip(m((.68, .69, .71), T(1.0, .8, vill) * .5 * f2), 0, 1).astype(np.float32)
strm = T(17, 12, gorge + 5 * (f2 - .5)) * (gs < 1190); forest = forest * (1 - T(82, 66, gorge) * T(230, 170, bz))      # open rim around the bridge
# masks for snow_terrain: rock, dirty snow, forest (tints the distance beyond the trees), ice
trk = w.R[w.IX][..., 10] > 0; w.gravel[:] = np.clip(T(6., .5, w.E + 2.5 * (f2 - .5)) * ~over * np.where(trk, .12, .9) + T(3, 0, np.hypot(X - 137, Z - 524) - 25) * .5, 0, 1); w.sand[:] = forest; w.cover[:] = np.maximum(ice * T(1.02, .97, lk), strm); hf = w.H.astype(np.float32); ridge = np.clip((hf - blur2(hf, 3.)) * .22 + (hf - blur2(hf, 9.)) * .05, -.45, .5)
w.rock[:] = T(.76, 1.16, blur2(sl.astype(np.float32), .8) * (.72 + .42 * f1) + ridge * 1.5 + .22 * (f2 - .5)) * (1 - strm) * np.where(over & (back > 0), 1, T(2, 9, w.E)); w.surface[:] = SURF['grass']
w.info.update(strata=[[.36, .37, .39], [.33, .34, .36], [.39, .395, .405], [.345, .35, .37], [.37, .37, .38], [.41, .41, .42]], strata_h=17., dust=True, dust_floor=70., tod={ # thin, dry air: blue in the distance, gold only round a low sun; shade stays cold
    "0": dict(e=.86, dust=[.0006, 90., .00009, 4.], dust_col=[.66, .77, .90], dust_sun=[.90, .94, .97], fog=.0001, fogc=[.66, .77, .90], fill=[.66, .78, .94, .34]),
    "1": dict(sun=[1., .78, .50], e=1.02, gain=.78, scatter=.2, fog=.0002, fogc=[.80, .78, .78], fill=[.66, .74, .90, .48], dust=[.0014, 80., .00016, 7.], dust_col=[.66, .74, .86], dust_sun=[1., .84, .62], halo=.7, rays=.30),
    "2": dict(sun=[1., .58, .42], e=.80, scatter=.25, fog=.0002, fogc=[.60, .52, .60], fill=[.52, .56, .76, .52], dust=[.0015, 80., .0002, 7.], dust_col=[.50, .52, .70], dust_sun=[1., .62, .46], halo=.7, rays=.22),
    "3": dict(amb=1.22, e=.34, gain=.72, exp=1.36, fog=.00013, fogc=[.70, .75, .81], dust=[.0009, 90., .00013, 6.], dust_col=[.70, .755, .815], dust_sun=[.74, .785, .83]),
    "4": dict(e=.26, amb=.78, dust=[.0010, 80., .00016, 5.], dust_col=[.08, .105, .17], dust_sun=[.12, .145, .21], fogc=[.08, .105, .17])}, base_layers=[4, 4], verge_col=[.66, .68, .71], dirt_col=[.70, .725, .76], shaders=dict(terrain="snow_terrain", road="snow_road", cliff="snow_cliff", backdrop="snow_backdrop"))
# ------------------------------------------------------------------ 5. village
KJ = json.load(open(os.path.join(WORLDS, "kit_nature", "kit.json")))['pieces']
def kit(n, ranges, solid=True, name=None, use=slice(None), **k):
    p = KJ[n]; ranges = [list(q) + [0] * (len(p['lods']) - len(q)) for q in ranges] if name is None else ranges; cl = [("box", c['pos'], [q / 2 for q in c['size']]) if c['type'] == 'box' else ("cyl", c['pos'], c['radius'], c['height']) for c in p['colliders']] if solid else []; return w.kind(name or n, p['lods'][use], mat="keep", ranges=ranges, collider=cl, **k)
kit("alpine_a", ((40, 130, 420), (62, 200, 700), (85, 260, 900))); kit("alpine_b", ((36, 110, 380), (52, 170, 650), (75, 230, 850))); kit("chapel", ((60, 500), (90, 800), (130, 1100)))
kit("lantern_snow", ((0, 110), (30, 170), (40, 220)), shadow=False); kit("signpost_snow", ((0, 90), (27, 150), (40, 200)), shadow=False)
houses = []; SQ = np.array([137., 524.])
def house(n, x, z, f, hw, hd, h):
    """front (-Z) looks along f"""
    f = np.asarray(f, float) / np.hypot(*f); yaw = np.arctan2(-f[0], -f[1]); r = np.array([-f[1], f[0]]); q = np.array([[x, z] + r * a * hw + f * b * hd for a in (-1, 0, 1) for b in (-1, 0, 1)]); g = w.ground(q[:, 0], q[:, 1])
    if np.ptp(g) > 1.7: return False
    w.put(n, x, z, yaw, y=max(g.min() + .25, g.mean() - .15), custom=((len(houses) * 97) % 255 + 1) / 255.); w.occluder(x, z, hw, hd, yaw, h); houses.append((x, z, *f)); return True
house("chapel", SQ[0] + 27, SQ[1] - 6, (-1, .15), 3, 4.4, 8)
for x, z in ((SQ[0] + 24, SQ[1] + 22), (SQ[0] + 3, SQ[1] + 34)): house("alpine_a", x, z, SQ - (x, z), 5, 4.6, 7.5)
RS = np.random.RandomState(4)
for a, b, st in (("VW", "VC", 17), ("VC", "VE", 17), ("VN", "VC", 18), ("VC", "VS", 17), ("VE", "VN", 19), ("VW", "VS", 20), ("VW", "V2", 26), ("VE", "E1", 27)):
    e = w.edge(a, b); far = 200 if e.cls == "country" else 1e9
    for sd in (1, -1):
        s = (e.cut0 if e.a == a else e.cut1) + 15 + 5 * RS.rand()
        while s < min(e.L - 16, far):
            p, t, _ = w.net.at(e, np.array([s if e.a == a else e.L - s])); r = rgt(t[0]) * sd; big = RS.rand() < .55; off = e.c['hw'] + e.c['walk'] + (7.6 if big else 5.4) + 2.5 * RS.rand() + (4 if e.cls == "country" else 0); q = p[0, [0, 2]] + r * off; s += st * (1 if big else .85) + 5 * RS.rand()
            if np.hypot(*(q - SQ)) < 36 or w.net_dist(q[None], e)[0] < 11 or any(np.hypot(q[0] - h[0], q[1] - h[1]) < 14.5 for h in houses): continue
            y = RS.rand() * .16 - .08; f = -r; house("alpine_a" if big else "alpine_b", q[0], q[1], (f[0] * np.cos(y) - f[1] * np.sin(y), f[0] * np.sin(y) + f[1] * np.cos(y)), *((5, 4.6, 7.5) if big else (3.6, 3, 5)))
ED = [(w.net.at(e, np.arange(0, e.L, 2.))[0][:, [0, 2]], e.c['hw']) for e in w.net.edges]
def free(x, z): return min(np.hypot(P_[:, 0] - x, P_[:, 1] - z).min() - hw for P_, hw in ED)      # metres to the nearest road edge
RING = sorted(((q * np.cos(a), q * np.sin(a)) for q in (0, 2, 4, 6, 8, 11, 14, 18, 22, 27, 32) for a in np.arange(0, 6.28, .52)), key=lambda o: np.hypot(*o))
for x, z, f in ((-1118, -735, (1, .3)), (-1146, -738, (.6, 1)), (668, -292, (-.2, 1)), (-70, -128, (-1, .8)), (-950, 118, (1, 0)), (-775, 250, (1, -.3)), (-120, 290, (-1, -.5))): print("hut", x, z, next(((round(x + a), round(z + b)) for a, b in RING if free(x + a, z + b) > 6.5 and all(np.hypot(x + a - h[0], z + b - h[1]) > 15 for h in houses) and house("alpine_b", x + a, z + b, f, 3.6, 3, 5)), "NO PLACE"))
print("houses", len(houses)); hp = np.array(houses); lamps = [r[3][:, [0, 2]] for r in w.along("lantern_snow", classes=("village",), step=30, off=.55, side=0, clear=9)]
sq = np.array([SQ + 15 * np.array([np.cos(a), np.sin(a)]) for a in (.6, 2.2, 3.8, 5.4)]); w.put("lantern_snow", sq[:, 0], sq[:, 1]); w.lamp_pools(np.vstack(lamps + [sq]), 14., (1., .72, .42), .52); w.lamp_pools(hp[:, :2] + hp[:, 2:] * 7.5, 8., (1., .66, .34), .38)
for x, z, y in ((112, 497, .6), (-84, 480, 2.), (742, 440, .4), (872, -392, 1.), (-890, -400, 0.), (-880, 545, 1.5), (-420, 938, .2)): a, b = next(o for o in RING if free(x + o[0], z + o[1]) > 1.6); w.put("signpost_snow", x + a, z + b, y)
w.light(); w.preview(os.path.join(sys.argv[1] if len(sys.argv) > 1 else RAW, "snow_map.png"), 0)
# ------------------------------------------------------------------ 6. things
kit("spruce_snow_a", ((0, 22, 420), (12, 62, 800), (15, 74, 1100)), density=(.62, .85, 1.)); kit("spruce_snow_b", ((0, 18, 260), (0, 48, 480), (11, 56, 650)), density=(.55, .8, 1.)); kit("birch_bare", ((0, 30, 300), (20, 70, 500), (30, 100, 700)), density=(.6, .8, 1.))
deep = slice(1, 3); kit("spruce_snow_a", ((0, 420), (52, 800), (70, 1100)), name="deep_a", use=deep, density=(.62, .85, 1.), shadow=False); kit("spruce_snow_b", ((0, 260), (44, 480), (52, 650)), name="deep_b", use=deep, density=(.55, .8, 1.), shadow=False)
kit("snow_pole", ((0, 100), (24, 150), (30, 210)), shadow=False); kit("snowbank", ((0, 110), (30, 180), (40, 240)), shadow=False, colors=True); [kit("snowbank_end_" + q, ((0, 110), (24, 150), (30, 200)), shadow=False, colors=True, solid=False) for q in "rl"]; kit("fence_wood", ((0, 90), (24, 140), (34, 200)), shadow=False)
clearh = 1 - T(-15, 0, va) * T(75, 50, vb) * T(190, 130, va)      # nothing in front of the viewpoint
for h in houses: clearh = np.minimum(clearh, T(9, 14, np.hypot(X - h[0], Z - h[1])))
near = T(170, 40, D); fp = forest * clearh
rd = (D < 34).astype(np.float32); trees = []      # trees near a road have the full mesh, the others start with the lighter one
for n, q, st in (("a", fp * (.42 + .16 * near), 7.4), ("b", fp * (.10 + .26 * near) + .05 * T(.3, .55, f1) * T(230, 180, w.H) * offl * clearh * (vill > .95), 7.0)):
    for m_, k in (("spruce_snow_", rd), ("deep_", 1 - rd)): trees.append((w.scatter(m_ + n, q * k, step=st, road=5.5 if n == "a" else 4.3, slope_max=.95, sizes=(.62, 1.22) if n == "a" else (.35, 1.2), tilt=0., sink=.15), 16.8 if n == "a" else 9.3))
q = [(a, b) for a in np.arange(-hl_ + 20, hl_ - 19, 7.5) for b in np.arange(-26, 27, 7.5)]; q = np.array(q) + np.random.RandomState(9).rand(len(q), 2) * 5; q = q[np.random.RandomState(8).rand(len(q)) < .7]; sc = .6 + .5 * np.random.RandomState(7).rand(len(q)); tx = o_[0] + q[:, 0] * u_[0] + q[:, 1] * r_[0]; tz = o_[2] + q[:, 0] * u_[1] + q[:, 1] * r_[1]
w.put("spruce_snow_a", tx, tz, q[:, 0] * 7, sc, sink=.25); trees.append((np.c_[tx, tz, sc], 16.8))      # forest goes on over the tunnel
w.scatter("birch_bare", (.10 * T(.02, .3, forest) * T(.9, .5, forest) + .30 * T(1.42, 1.25, lk) * T(1.12, 1.18, lk) + .10 * T(1.35, 1.1, vill) * T(.5, .8, vill)) * clearh * T(120, 90, w.H), step=11, road=5, slope_max=.6, sizes=(.6, 1.1), tilt=0., sink=.1)
for t in range(3):      # soft tree shadows in the baked light, they work on every quality level
    sh = np.zeros((N, N), np.float32); L_ = w.sun(t); L_ = L_ / L_[1]
    for q, h in trees:
        for f, a_ in ((.18, 1.), (.42, .8), (.68, .5)):
            x = (q[:, 0] - L_[0] * h * q[:, 2] * f - ORG) / CELL; z = (q[:, 1] - L_[2] * h * q[:, 2] * f - ORG) / CELL; i = np.floor(x).astype(int); j = np.floor(z).astype(int); u, v = x - i, z - j
            for di, dj, ww in ((0, 0, (1 - u) * (1 - v)), (1, 0, u * (1 - v)), (0, 1, (1 - u) * v), (1, 1, u * v)): k = (i + di >= 0) & (j + dj >= 0) & (i + di < N) & (j + dj < N); np.add.at(sh, (j[k] + dj, i[k] + di), (a_ * ww)[k])
    w.lightmap[..., t] *= 1 - .72 * (1 - np.exp(-1.5 * blur2(sh, .55)))
w.lightmap[..., 3] *= 1 - .16 * forest
V = "res://world/gen/veg.res:"; RK = dict(tex="rocks", tex_n="rocks_n", params=dict(tint=[.80, .84, .90], sat=.1, gain=1.25))
for i, (hx, hy, hz) in ((0, (1.1, .40, .52)), (1, (1.12, .92, 1.1))): w.kind("boulder%d" % i, [V + "rock%d_0" % i, V + "rock%d_1" % i], mat="rock", ranges=((0, 90), (30, 170), (34, 260)), collider=[("box", (0, hy * .8, 0), (hx * .8, hy * .8, hz * .8))], **RK)
steep = np.clip(blur2((w.rock > .4).astype(np.float32), 5.) * 2, 0, 1); ncl = np.clip(blur2(w.cliff_zone.astype(np.float32), 5.) * 2.5, 0, 1) * (1 - w.cliff_zone)
w.scatter("boulder1", (.05 * steep + .16 * ncl) * T(60, 110, bz) * T(260, 60, D) * (1 - strm), step=10, road=5, slope_max=1.1, sizes=(.5, 2.), power=2., sink=.3); w.scatter("boulder0", (.05 * steep + .25 * ncl + .01 * T(40, 10, D)) * T(200, 60, D) * offl * T(60, 110, bz), step=8, road=3.5, slope_max=1.1, sizes=(.4, 1.8), power=1.8, sink=.15)
nb = 0; BC = (1.10, 1.07, 1.0)
for e in w.net.edges:      # ploughed banks in runs, always with gaps to drive out
    if e.cls != "country": continue
    for sd in (1, -1):
        s = e.cut0 + 16 + 20 * RS.rand()
        while s < e.L - e.cut1 - 30:
            run = 4 * RS.randint(3, 9); S = np.arange(s, min(s + run, e.L - e.cut1 - 14), 3.8); s += run + 26 + 70 * RS.rand()
            if not len(S) or np.interp(S, e.s, (e.br | e.tu).astype(float)).max() > 0 or np.abs(np.interp(S, e.s, e.k)).max() > 1 / 45.: continue
            P_, t, _ = w.net.at(e, S); r = rgt(t) * sd; q = P_[:, [0, 2]] + r * (e.c['hw'] + 2.5); drop = P_[:, 1] - w.ground(q[:, 0] + r[:, 0] * 8, q[:, 1] + r[:, 1] * 8)
            if drop.max() > 2.6 or np.hypot(q[:, 0] - br_[0], q[:, 1] - br_[1]).min() < 105 or w.net_dist(q, e).min() < 7 or min(np.hypot(q[:, 0] - h[0], q[:, 1] - h[1]).min() for h in houses) < 9: continue
            yw = np.arctan2(r[:, 0], r[:, 1]); w.put("snowbank", q[:, 0], q[:, 1], yw, 1., sink=.05, col=BC); nb += len(S)
            for i, k in ((-1, 1), (0, -1)): c = q[i] + t[i] * k * 2.; w.put("snowbank_end_" + ("r" if k * sd > 0 else "l"), c[0], c[1], yw[i], 1., sink=.05, col=BC)
print("snowbanks", nb)
w.structures(col=(.70, .71, .73, 1.), parapet=.16)
for e in w.net.edges:      # thin steel railing on the bridge kerbs, you look through it into the gorge
    for a0, a1 in e.bridge:
        S = _posts(e, a0, a1, 4.); P_, t, b = w.net.at(e, S); m0 = MB(); m1 = MB(); so = MB(); q_ = P_[len(P_) // 2, [0, 2]]
        for sd in (1, -1):
            l = (e.c['hw'] + .47) * sd
            for h, d in ((.52, .03), (.98, .05)): _extrude(m0, P_, t, b, [(l - d, h), (l + d, h), (l + d, h + 2 * d), (l - d, h + 2 * d)][::-1], STEEL, uvs=0., closed=True); _extrude(m1, P_[::4], t[::4], b[::4], [(l, h), (l, h + 2 * d)], STEEL, uvs=0.); _extrude(m1, P_[::4], t[::4], b[::4], [(l, h + 2 * d), (l, h)], STEEL, uvs=0.)
            _extrude(so, P_, t, b, [(l, 0), (l, 1.1)], STEEL)
            for p_, tt in zip(P_, t): R_ = np.array([rgt(tt)[0], 0, rgt(tt)[1]]); m0.box(p_ + R_ * l + [0, .55, 0], R_ * .04, (0, .47, 0), np.array([tt[0], 0, tt[1]]) * .04, STEEL)
        w.tiles.mesh('prop', 0, m0, q_); w.tiles.mesh('prop', 1, m1, q_); w.solid(so)
for sg in (1, -1):      # wing walls: they hold the hill back on both sides of a portal and step down with it
    n_ = np.array([u_[0], 0, u_[1]]) * sg; R_ = np.array([r_[0], 0, r_[1]]); mb = MB(); f_ = np.array([o_[0], o_[1], o_[2]]) + n_ * (hl_ + .95) + [0, tg_ * hl_ * sg, 0]
    for sd in (1, -1):
        L_ = np.arange(hw_ + 2.9, hw_ + 17., 2.); top = 9.0 - .60 * np.maximum(L_ - 7, 0)
        for i in range(len(L_) - 1):
            p = f_ + R_ * sd * (L_[i] + L_[i + 1]) / 2; h0, h1 = top[i], top[i + 1]; c0 = f_ + R_ * sd * L_[i]; c1 = f_ + R_ * sd * L_[i + 1]; bk = -n_ * 1.6; up = lambda q, h: q + np.array([0, h, 0])
            def face(a, b_, c, d, nn, uv): w_ = [a, b_, c, d]; w_, uv = (w_, uv) if np.dot(np.cross(d - a, b_ - a), nn) > 0 else (w_[::-1], uv[::-1]); mb.quad(*w_, uv, (.70, .71, .73, 1.), (6, 0))
            face(up(c0, -1.5), up(c0, h0), up(c1, h1), up(c1, -1.5), n_, ((L_[i], 0), (L_[i], h0 + 1.5), (L_[i + 1], h1 + 1.5), (L_[i + 1], 0))); mb_up = np.array([0, 1., 0]); face(up(c0, h0), up(c0, h0) + bk, up(c1, h1) + bk, up(c1, h1), mb_up, ((L_[i], 0), (L_[i], 1.6), (L_[i + 1], 1.6), (L_[i + 1], 0)))
        e1 = f_ + R_ * sd * L_[-1]; face(up(e1, -1.5), up(e1, top[-1]), up(e1, top[-1]) + bk, up(e1, -1.5) + bk, R_ * sd, ((0, 0), (0, top[-1] + 1.5), (1.6, top[-1] + 1.5), (1.6, 0)))
    for l in (0, 1): w.tiles.mesh('struct', l, mb, f_[[0, 2]])
    w.solid(mb)
w.rails(drop=3.0)
w.along("fence_wood", edges=("Village Road", "East Road", "Lake Road"), step=3., off=5.2, side=1, yaw=np.pi / 2, clear=30, sink=.1); w.put("spruce_snow_a", SQ[0] - 2, SQ[1] + 2, 0., .95, sink=.1)
w.along("snow_pole", classes=("country",), step=40, off=1.5, side=0, sink=.0); w.along("snow_pole", classes=("track",), step=34, off=1.2, side=0, sink=.0)
w.kind("sign_bend", warning_sign("bend"), ranges=((120,), (180,), (260,)), shadow=False, collider=[("cyl", (0, 1.2, 0), .06, 2.4)]); w.along("sign_bend", classes=("country",), step=70, off=2.9, bend=60., clear=30)
w.place_on("Village Square", "VW", "VC", .70); w.place("Frozen Lake", -250, 190, (-700, -150)); w.place_on("Eagle Pass", "E1", "S1", .47); w.place("Summit Viewpoint", 706 - .66 * 8.5, -262 + .75 * 8.5, (-250, 190))
def before(a, b, mask, m):      # fraction of the road that lies m metres before the first point of the mask
    e = w.edge(a, b); L_ = e.L - e.cut0 - e.cut1; u = (e.s if e.a == a else e.L - e.s) - (e.cut0 if e.a == a else e.cut1); return max(u[mask(e).astype(bool)].min() - m, 8.) / L_
w.place_on("Summit Tunnel", "S1", "N1", before("S1", "N1", lambda e: e.tu, 48)); w.place_on("Gorge Bridge", "N1", "W2", before("N1", "W2", lambda e: e.br, 1)); w.place_on("Spruce Forest", "F1", "F2", .35); w.place_on("Mountain Hut", "W2", "H1", .7)
# ------------------------------------------------------------------ 7. far peaks
def back(x, z):
    r = np.hypot(x, z); h = 0.; a = 1.; u, v = x / 2300., z / 2300.
    for o in range(5): h = h + a * (1 - np.abs(noise(u, v, 90 + o)) * 1.6); a *= .47; u, v = u * 2.1 + 3.3, v * 2.1 - 1.7
    q = np.where(np.maximum(np.abs(x), np.abs(z)) < 1537, samp(w.H, x, z), esamp(x, z)); k = T(1750, 2600, r); return q * (1 - k) + k * (230 + 620 * np.clip(h - .55, 0, 2) * T(1500, 4200, r))
def backmesh(na=240, rings=30, r1=11000.):
    a = np.linspace(0, 2 * np.pi, na + 1); r = np.r_[.985, 1.0, 1.02, 1.05 * (r1 / 1536 / 1.05) ** np.linspace(0, 1, rings)]; dx, dz = np.cos(a), np.sin(a); sq_ = 1 / np.maximum(np.abs(dx), np.abs(dz)); k = T(3.2, 1., r)[:, None]; f = 1536 * r[:, None] * (sq_ * k + 1 - k); x, z = f * dx, f * dz; y = np.asarray(back(x, z), float).copy(); y[0] -= 30; y[1] -= 6
    V_ = np.stack([x, y, z], -1); n = grid_normals(V_); n = -n if n[..., 1].mean() < 0 else n; up = np.cross(V_[1, 1] - V_[1, 0], V_[2, 0] - V_[1, 0])[1]; mb = MB(); mb.grid(V_, n, (0, 0), (.85, .85, .85, 1), flip=bool(up < 0)); w.backdrop_mesh = Mesh(mb, fields="nc", compress=False)
backmesh()
w.write(["W1", "V2", "VW", "VC", "VE", "E1", "S1", "N1", "W2", "WL"], spawn=420.)
