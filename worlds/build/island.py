"""Tropical Island: a green volcano in a turquoise lagoon. Sea all round, cliffs in the north, a harbour village in the east."""
from ow import *
w = World("island", seed=11); w.fixed_places = True; SPAWN = 4850.
C = (-60., -260.)      # volcano
KIT = "res://worlds/kit_nature/"; MAP_ONLY = "map" in sys.argv
# ------------------------------------------------------------------ 1. shape of the island
COAST = [(1120, -330), (1200, -210), (1245, -100), (1180, -10), (1075, 40), (1022, 130), (1030, 250), (1110, 350), (1165, 500), (1130, 680), (1030, 830), (890, 930), (690, 985), (450, 960), (250, 925), (60, 915), (-170, 935), (-400, 965), (-640, 900), (-850, 760), (-1050, 560),
         (-1180, 300), (-1215, 0), (-1185, -300), (-1080, -560), (-985, -740), (-950, -860), (-985, -960), (-860, -1010), (-690, -1070), (-450, -1115), (-150, -1185), (180, -1175), (480, -1105), (740, -1010), (880, -985), (935, -905), (985, -800), (1090, -600)]
ISLET = (165., 1258.)
_c = np.array(COAST, float); _c = spline(np.vstack([_c, _c[:1]]), 14.)[:-1]
def islet(x, z): a = np.arctan2(z - ISLET[1], x - ISLET[0]); return (1 + .10 * np.sin(2 * a + 1) + .06 * np.sin(3 * a) - np.hypot((x - ISLET[0]) / 168., (z - ISLET[1]) / 140.)) * 140.
def near(x, z, p, r0, r1): return smoothstep(r1, r0, np.hypot(x - p[0], z - p[1]))      # 1 inside r0, 0 outside r1
def coves(x, z): return np.maximum(near(x, z, (-950, -860), 110, 230), near(x, z, (930, -900), 110, 230))
def cliffy(x, z): return smoothstep(-640, -800, z) * (1 - coves(x, z))
# volcano profile: radius -> height, rounded
_r = np.arange(0, 1500, 4.); _h = np.interp(_r, [0, 62, 76, 124, 176, 300, 450, 600, 800, 980], [194, 196, 203, 234, 234, 168, 100, 52, 16, 0]); _h = smooth_open(_h, 2.5)
TER = (C[0] + 26, C[1] + 196)      # parking terrace below the rim
def volcano(x, z): r = np.hypot(x - C[0], z - C[1]); h = np.interp(r, _r, _h); t = near(x, z, TER, 34, 120); return h * (1 - t) + np.maximum(h, 230.) * t
def inland(x, z):
    """dry land without beaches: what the roads are laid out on"""
    r = np.hypot(x - C[0], z - C[1]); k = smoothstep(120, 330, r); h = 4.4 + 7 * smoothstep(620, 980, 1100 - np.maximum(np.abs(x), np.abs(z))) + k * (3.4 * fbm(x / 260, z / 260, 3, 4) + 1.6) * smoothstep(1150, 900, r)
    h = h + 27 * cliffy(x, z) * (1 + .25 * noise(x / 210, z / 210, 6)) + 6 * near(x, z, (1185, -120), 40, 150); h = np.maximum(h, 3.6) + volcano(x, z); v = near(x, z, (840, 180), 170, 300); return h * (1 - v) + np.minimum(h, 5. + .002 * np.maximum(900 - x, 0)) * v
# ------------------------------------------------------------------ 2. roads
w.road_class("lane", hw=3.8, walk=2.4, r=6.)
FIX = dict(R1=244., R2=239.6, V2=138., J6=47., J5=14., J7=14., N2=27., N1=25., C1=4.6, C2=4.6, L=8.6, B1=5.2, B2=5.3)
for n, x, z in (("H1", 865, 330), ("H2", 900, 150), ("H3", 960, -50), ("B1", 735, 285), ("B2", 765, 110), ("Q", 990, 168), ("L", 1165, -120), ("J1", 770, 770), ("J2", 95, 812), ("J3", -660, 735), ("J4", -1085, -30), ("J5", -775, -790), ("J6", -470, -985), ("J7", 765, -790),
        ("N1", 440, 340), ("N2", -150, 515), ("N3", -640, 330), ("V2", -381, -485), ("R1", C[0] + 26, C[1] + 146), ("R2", C[0] - 20, C[1] - 146), ("I1", 150, 1158), ("I2", 180, 1338), ("C1", -902, -872), ("C2", 878, -902), ("P1", 1088, 520), ("H0", 925, 492), ("K1", 345, 830)): w.node(n, x, z, y=FIX.get(n))
w.road("H1", "H2", "street", name="Harbour Street"); w.road("H2", "H3", "street", [(925, 50)], name="Harbour Street North"); w.road("H1", "B1", "lane"); w.road("B1", "B2", "lane", name="Back Lane"); w.road("B2", "H2", "lane"); w.road("H2", "Q", "lane", name="Quay")
w.road("H3", "J7", "country", [(1015, -230), (985, -470), (890, -660)], name="Windward Road", grade=.105, l=52.)
w.road("J7", "J6", "country", [(570, -962), (260, -1080), (-60, -1118), (-280, -1080)], name="Cliff Road", grade=.105, l=52.)
w.road("J6", "J5", "country", [(-620, -910)], grade=.105, l=50.); w.road("J5", "J4", "country", [(-900, -600), (-1040, -330)], name="West Coast Road", grade=.105, l=52.)
w.road("J4", "J3", "country", [(-1070, 220), (-930, 500)], name="Sunset Road"); w.road("J3", "J2", "country", [(-430, 838), (-170, 822)], name="Lagoon Road"); w.road("J2", "K1", "country", name="Lagoon Road East"); w.road("K1", "J1", "country", [(570, 850)]); w.road("J1", "H0", "country", [(893, 640)], name="Palm Grove Road"); w.road("H0", "H1", "country", [(905, 405)])
w.road("B2", "N1", "country", [(620, 120), (530, 250)], name="Jungle Road East", grade=.105, l=52.); w.road("N1", "N2", "country", [(300, 430), (80, 432), (-20, 470)], name="Jungle Road", grade=.105, l=52.); w.road("N2", "N3", "country", [(-300, 522), (-430, 480), (-540, 390)], name="Fern Valley", grade=.105, l=52.); w.road("N3", "J4", "country", [(-800, 230), (-900, 60)], name="Jungle Road West")
w.road("J2", "N2", "country", [(70, 710), (-108, 645)], ys=[(0, 4.8), (.1, 5.4), (.92, 26), (1, 27)]); w.road("N1", "K1", "dirt", [(430, 500), (380, 640), (335, 740)], name="Plantation Track", grade=.11, l=40.); w.road("N3", "J3", "dirt", [(-600, 450), (-680, 580)])
sp = lambda t, r: (C[0] + r * np.cos(np.radians(t)), C[1] + r * np.sin(np.radians(t))); rr = lambda t: 625 * np.exp(-.250 * np.radians(t - 108)) if t < 215 else 392 * np.exp(-.203 * np.radians(t - 215))
w.road("N2", "V2", "country", [(-168, 400)] + [sp(t, rr(t)) for t in (120, 135, 150, 165, 180, 195, 207)], name="Volcano Road", grade=.116, l=52.)
w.road("V2", "R1", "country", [sp(t, rr(t)) for t in (223, 238, 255, 272, 290, 308, 326, 344, 362, 380, 398)] + [sp(415, 214), sp(430, 206)], name="Summit Road", grade=.116, l=52.)
ring = lambda ts: [sp(t, 141.6) for t in ts]
w.road("R1", "R2", "dirt", ring((105, 130, 155, 180, 205, 235)), name="Crater Rim"); w.road("R2", "R1", "dirt", ring((290, 315, 340, 5, 30, 55)))
w.road("V2", "J6", "dirt", [sp(219.5, 448), sp(232, 466), sp(246, 482), sp(257, 512), sp(258, 556), sp(249, 588), sp(238, 618), sp(232, 690), sp(236, 760)], name="Lava Track", ys=[(0, 138), (.07, 134.5), (.94, 50), (1, 47)])
w.road("J2", "I1", "country", [(105, 900), (135, 1040)], name="Lagoon Bridge"); w.road("I1", "I2", "dirt", [(85, 1200), (70, 1275), (110, 1335)], name="Islet Track"); w.road("I2", "I1", "dirt", [(255, 1320), (275, 1245), (230, 1180)])
w.road("J5", "C1", "dirt", [(-840, -840)], name="Smugglers Cove", ys=[(0, 14), (.12, 13.3), (.9, 5), (1, 4.6)]); w.road("J7", "C2", "dirt", [(825, -850)], name="Turtle Cove", ys=[(0, 14), (.12, 13.3), (.9, 5), (1, 4.6)]); w.road("H3", "L", "dirt", [(1050, -95)], name="Lighthouse Track")
w.road("J1", "P1", "dirt", [(890, 850), (1000, 770), (1070, 640)], name="Palm Beach Track"); w.road("P1", "H0", "dirt", [(1055, 455), (990, 470)])
w.exit("north", "J7", (556, -654), 237., y=21., to="city", to_exit="south", col=(.42, .39, .37, 1.), verge=(.52, .44, .32))      # into the foot of the volcano
def roadbed(x, z): return inland(x, z)
w.solve_roads(roadbed); X, Z, D, E = w.X, w.Z, w.Dall, w.E
# ------------------------------------------------------------------ 3. land, beaches, sea bed
clm = cliffy(X, Z).astype(np.float32); harb = near(X, Z, (1010, 130), 120, 260); rocky = np.maximum(near(X, Z, (1210, -110), 90, 190), 0)
S = np.maximum(poly_sdf(X, Z, _c) + (9 * fbm(X / 95, Z / 95, 3, 14)) * (1 - harb), islet(X, Z) + 4 * noise(X / 40, Z / 40, 15)).astype(np.float32); Sm = blur2(S, 3.)
land = inland(X, Z); off = smoothstep(4, 26, E); r = np.hypot(X - C[0], Z - C[1]); th = np.arctan2(Z - C[1], X - C[0])
gul = ridged(np.cos(th) * 3.1 + r / 1600, np.sin(th) * 3.1, 3, 21) - .55; flank = smoothstep(170, 300, r) * smoothstep(900, 520, r); land = land + off * (gul * 26 * flank * smoothstep(8, 60, E) + 1.1 * fbm(X / 40, Z / 40, 3, 12) + .25 * noise(X / 11, Z / 11, 13))
lag = [(-620, 860), (-560, 1080), (-380, 1270), (-120, 1390), (160, 1445), (460, 1400), (690, 1250), (820, 1080), (860, 900), (300, 780), (-300, 800)]; lg = poly_sdf(X, Z, spline(np.vstack([lag, lag[:1]]), 20.)[:-1]) + 16 * fbm(X / 80, Z / 80, 3, 16); d = np.maximum(-S, 0)
bed_out = -np.where(d < 120, .034 * d, 4.1 + .12 * (d - 120)); bed_out = np.maximum(bed_out, -24 + 2 * fbm(X / 120, Z / 120, 2, 17)); kb = blur2(smoothstep(.15, .85, clm + rocky).astype(np.float32), 5.); bed_out = bed_out * (1 - kb) + np.maximum(-.30 * d - .4, -24) * kb
heads = smoothstep(.22, .45, fbm(X / 26, Z / 26, 3, 18)) * smoothstep(40, 90, d)      # coral
bed_lag = -np.minimum(.05 * d, 2.3 + .7 * fbm(X / 90, Z / 90, 2, 19)) + .9 * heads; reef = np.exp(-(lg / 17) ** 2) * smoothstep(.0, .3, noise(X / 60, Z / 60, 20) + .35) * smoothstep(60, 120, d)
bed_lag = bed_lag - 2.4 * smoothstep(.1, .5, fbm(X / 170, Z / 170, 2, 28)) * smoothstep(50, 110, d); kl = smoothstep(-75, 12, lg); bed = bed_out * (1 - kl) + bed_lag * kl; bed = bed * (1 - reef) + -.55 * reef; bed = np.where((X > 1000) & (harb > 0), np.maximum(bed, -4.), bed)
beach = .046 * S + .35 * np.sin(np.clip((S - 24) / 9, 0, np.pi)) * (1 - harb); beach = np.where(rocky > .3, .35 * S, beach); k = smoothstep(58, 90, Sm - 10 * noise(X / 45, Z / 45, 22)); top = beach * (1 - k) + np.maximum(land, .02 * S + 1.6) * k; dry = np.where(S > 0, np.minimum(top, np.maximum(land, 1.)), 0)
w.H = np.where(S > 0, dry, bed).astype(np.float64)
bw, bs = polyline_dist(X, Z, spline([(1215, -40), (1262, 40), (1268, 130), (1235, 205)])); w.H = np.maximum(w.H, 2.3 - .55 * np.maximum(bw - 5, 0) + .5 * noise(X / 9, Z / 9, 23))
w.bridges(area=near(X, Z, (120, 1040), 170, 190), gap=3.)
# sea cliffs: a wall along the whole coast of the northern zone; only the high part that faces the sea is kept
zone = clm > .02; ctop = w.H * (1 - clm) + land * clm; ctop = np.where(zone, np.maximum(ctop, w.H), w.H); CS = Sm + 7 * fbm(X / 40, Z / 40, 3, 24) - 8
w.H = np.where(zone & (S > 0) & (CS < 30), np.minimum(w.H, 1. + .02 * S), w.H); SeaS = np.minimum(np.where(zone, CS, -40.), blur2(np.where(zone, 60., -60.).astype(np.float32), 3.)); n0 = len(w.cliff_cols)
w.cliffs(SeaS, ctop, lean=8., rows=10, talus=.10, talus_w=14, rough=2.4, ledge=1.3, seed=1); w.H = np.where(zone & (CS >= 14), ctop, w.H); w.cliff_zone &= S < 42
for i in range(n0, len(w.cliff_cols)):
    V, Nn, skip, fl, col = w.cliff_cols[i]; q = V[:, 0, [0, 2]]; hh = V[:, -2, 1] - V[:, 0, 1]; bad = (samp(CS, q[:, 0], q[:, 1]) > 12) | (hh < 5.); w.cliff_cols[i] = (V, Nn, skip | bad[:-1] | bad[1:], fl, col)
stack = np.full((N, N), -1e3)
for x, z, rad, a in ((330, -1235, 17, .3), (372, -1262, 10, 0), (-330, -1235, 20, 1.), (-610, -1165, 12, .4), (640, -1140, 14, .8), (1300, -190, 9, 0)): c_, s_ = np.cos(a), np.sin(a); dx, dz = X - x, Z - z; stack = np.maximum(stack, (1 - np.hypot((dx * c_ + dz * s_) / rad, (-dx * s_ + dz * c_) / (rad * .75))) * rad)
w.cliffs(stack + 3 * noise(X / 13, Z / 13, 25), 15 + 9 * noise(X / 60, Z / 60, 26), lean=4., rows=9, col=4., talus=.05, talus_w=10, min_len=26, rough=1.5, seed=2)
_g = smoothstep(48, 9, E) * smoothstep(40, 70, S) * (D < 54) * (D <= w.D + .5) * .93; w.H = w.H - (w.H - w.YR) * _g      # grade the land gently towards the roads
w.carve()
_g = near(X, Z, (765, 110), 24, 36) * smoothstep(1.6, 2.6, E) * smoothstep(14, 9, E); w.H = w.H * (1 - _g) + (w.YR + .08) * _g; w.quant()      # a pavement ends here: keep the ground level with it
# ------------------------------------------------------------------ 4. colours
H = w.H; mix = lambda a, b, t: np.asarray(a, np.float32) * (1 - t[..., None]) + np.asarray(b, np.float32) * t[..., None]
f1 = fbm(X / 190, Z / 190, 4, 71) * .5 + .5; f2 = fbm(X / 36, Z / 36, 3, 72) * .5 + .5; f3 = fbm(X / 9, Z / 9, 2, 73) * .5 + .5
green = mix((.235, .335, .115), (.34, .42, .155), smoothstep(.35, .68, f1)); green = mix(green, (.19, .27, .10), smoothstep(.5, .72, f2) * .7); high = smoothstep(120, 215, H); green = mix(green, (.35, .37, .17), high * .75); green = mix(green, (.33, .26, .19), high * smoothstep(.42, .62, f2) * .85)
SR = samp(S, w.R[w.IX, 0], w.R[w.IX, 2]); seaward = smoothstep(2, 10, SR - S) * (D < 130) * (SR < 190) * (S > 0)      # between a coast road and the sea: keep the view
floor_ = smoothstep(.30, .42, fbm(X / 110, Z / 110, 3, 81) * .5 + .5) * smoothstep(52, 105, S) * (1 - high) * (1 - seaward); green = mix(green, mix((.205, .245, .10), (.27, .245, .135), smoothstep(.45, .7, f2)), floor_ * .8)
w.paint_ground(green, (.255, .235, .225), rock_at=(.72, 1.0), verge=(.52, .44, .32))
sl = w.slope(); crater = smoothstep(124, 112, r); w.rock[:] = np.maximum(w.rock, crater * .9 * smoothstep(.3, .5, f2 + .2)); w.color[:] = mix(w.color, (.27, .24, .22), crater * .8)
sandy = smoothstep(3.6, 2.7, H + 1.1 * (f2 - .5) + .5 * (f3 - .5)) * (1 - clm) * smoothstep(.4, .25, sl) * (S < 130) * (1 - smoothstep(.25, .45, rocky)); sandy = np.maximum(sandy, (S <= 2) * 1.); sandy *= smoothstep(2.5, 9, bw) ; sandy = sandy.astype(np.float32)
sand = mix((.80, .69, .505), (.715, .60, .42), smoothstep(.35, .7, f2 * .7 + f3 * .3)); wet = smoothstep(.62, .16, H + .22 * (f3 - .5)); sand = mix(sand, (.47, .39, .275), wet * .9); tide = np.exp(-((H - .95 - .3 * (f2 - .5)) / .10) ** 2) * smoothstep(.45, .7, f3); sand = mix(sand, (.42, .34, .22), tide * .7)
bedc = mix((.74, .69, .53), (.34, .36, .27), np.clip(heads * 1.2, 0, 1) * (lg > 0)); bedc = mix(bedc, (.36, .40, .33), np.clip(reef * smoothstep(.35, .6, f3 + .1), 0, 1)); bedc = mix(bedc, (.40, .44, .30), smoothstep(.62, .74, f1 + .15 * (f2 - .5)) * .7 * (lg > 0)); bedc = mix(bedc, (.16, .15, .15), np.clip(clm + rocky, 0, 1) * smoothstep(2, 12, d))
sand = np.where((H < -.35)[..., None], bedc, sand); w.color[:] = mix(w.color, sand, sandy); w.sand[:] = sandy * np.clip(1 - w.gravel * .7, 0, 1); w.rock[:] *= 1 - sandy
blk = np.clip(smoothstep(9, 3, bw) + smoothstep(.25, .45, rocky) * smoothstep(46, 26, S) + clm * smoothstep(12, 5, H) + w.cliff_zone * .8, 0, 1) * (E > 2.5); w.color[:] = mix(w.color, (.29, .27, .26), blk); w.rock[:] = np.maximum(w.rock, blk); w.sand[:] *= 1 - blk
w.surface[:] = np.where(blur2(sandy, 1.) > .5, SURF['sand'], SURF['grass']); w.surface[(w.rock > .6)] = SURF['gravel']; w.surface[E < 9] = SURF['gravel']
w.sea(0., deep=(.010, .135, .26), shallow=(.012, .405, .45), shader="island_water")
LK = 216. ; a = np.linspace(0, 2 * np.pi, 29)[:-1]; w.lake(LK, [(C[0] + 98 * np.cos(t), C[1] + 98 * np.sin(t)) for t in a], deep=(.02, .17, .16), shallow=(.08, .42, .36))
w.info.update(base_layers=[0, 1], strata=[[.38, .35, .33], [.27, .255, .25], [.45, .41, .375], [.31, .285, .275], [.50, .40, .335], [.34, .32, .31]], tint_rock=[.96, .93, .91], strata_h=3.6, verge_col=[.50, .43, .32], dirt_col=[.50, .37, .26], dust=True, dust_floor=0., shaders=dict(terrain="desert_terrain", road="hills_road", cliff="desert_cliff", backdrop="desert_backdrop"))
# clear sea air: a thin veil that only the distance shows, with a warm halo when the sun is low; the shade is filled because the woods went nearly black
w.info["tod"].update({
    "0": dict(e=.88, dust=[.00045, 40., .00007, 3.], dust_col=[.66, .80, .91], dust_sun=[.90, .95, .96], fog=.00012, fogc=[.66, .80, .91], fill=[.72, .84, .84, .38]),
    "1": dict(sun=[1., .82, .56], e=1.12, gain=.80, scatter=.2, fog=.0002, fogc=[.84, .77, .68], fill=[.86, .82, .74, .52], dust=[.0012, 40., .00013, 7.], dust_col=[.72, .76, .80], dust_sun=[1., .85, .60], halo=.7, rays=.30),
    "2": dict(sun=[1., .56, .32], e=.95, scatter=.25, fog=.0002, fogc=[.68, .52, .50], fill=[.72, .60, .64, .55], dust=[.0013, 40., .00016, 7.], dust_col=[.58, .50, .60], dust_sun=[1., .60, .36], halo=.7, rays=.20),
    "3": dict(dust=[.0012, 60., .0004, 7.], dust_col=[.70, .76, .79], dust_sun=[.75, .80, .81], fog=.0005, fogc=[.70, .76, .79]),
    "4": dict(e=.36, amb=.95, dust=[.0009, 40., .00014, 5.], dust_col=[.07, .095, .15], dust_sun=[.11, .13, .19], fogc=[.07, .095, .15])})
if MAP_ONLY:
    e = w.edge("B2", "H2")
    for s_ in (16, 26): P, t, b = w.net.at(e, np.array([float(s_)])); print("B2", P, b, [(q, round(float(w.ground(P[0, 0] + rgt(t[0])[0] * q, P[0, 2] + rgt(t[0])[1] * q)) - P[0, 1], 2), round(float(samp(E, P[0, 0] + rgt(t[0])[0] * q, P[0, 2] + rgt(t[0])[1] * q)), 1), round(float(samp(w.YR, P[0, 0] + rgt(t[0])[0] * q, P[0, 2] + rgt(t[0])[1] * q)) - P[0, 1], 2)) for q in (-12, -9, -6.5, -4, 0, 4, 6.5, 9)])
    w.light(); w.color[H < 0] = mix((.05, .60, .62), (.01, .17, .30), 1 - np.exp(np.minimum(H, 0) * .25))[H < 0]; w.preview(os.path.join(sys.argv[1], "island_map.png"), 0)
    for e in w.net.edges: print("%-22s %-8s %5.0f m  %.1f..%.1f m  max %.1f%%" % (e.name, e.cls, e.L, e.y.min(), e.y.max(), np.abs(e.slope).max() * 100), e.bridge)
    for n in ("Summit Road", "Lava Track", "Crater Rim", "Smugglers Cove"): e = [e for e in w.net.edges if e.name == n][0]; print(n, " ".join("%.0f:%.0f(%.0f)" % (a, b, c * 100) for a, b, c in zip(e.s[::12], e.y[::12], e.slope[::12])), "base", np.round(e.h[::12]).astype(int))
    q = w.net.route(["H2", "H3", "J7", "J6", "J5", "J4", "J3", "J2", "K1", "J1", "H0", "H1"]); print("route %.0f m" % q["L"]); sys.exit()
# ------------------------------------------------------------------ 5. plants: meshes from the leaf atlas of the nature kit
LEAVES = KIT + "tex/leaves.png"; CELLS = dict(frond=(0, 0, 512, 128), broad=(256, 128, 256, 256), orchard=(512, 128, 256, 256), beach=(256, 640, 256, 256), fern=(512, 896, 256, 128))
def uv(n, s, t): x, y, a, b = CELLS[n]; return np.stack([(x + 2 + np.asarray(s, float) * (a - 4)) / 1024, (y + 2 + (1 - np.asarray(t, float)) * (b - 4)) / 1024], -1)
def frond(m, cell, az, el, L, W, droop, seg=3, y0=0., r0=.05, shade=1.):
    """arching leaf from the centre outwards"""
    t = np.linspace(0, 1, seg + 1); d = np.array([np.cos(az), np.sin(az)]); side = np.array([-d[1], 0, d[0]]); h = r0 + L * np.cos(el) * t; y = y0 + L * np.sin(el) * t - droop * L * t * t; P = np.stack([d[0] * h, y, d[1] * h], -1); V = np.stack([P - side * W / 2, P + side * W / 2], 1)
    n = np.array([d[0] * .45, .85, d[1] * .45]); m.grid(V, n / np.linalg.norm(n), np.stack([uv(cell, t, t * 0), uv(cell, t, t * 0 + 1)], 1), (1, 1, 1, 1), np.stack([np.stack([shade * (.45 + .55 * t), t * .8], -1)] * 2, 1))
def clump(cell, n, el, L, W, droop, seg, seed, y0=0.):
    q = np.random.RandomState(seed); m = MB()
    for i in range(n): frond(m, cell, 2 * np.pi * (i + .35 * q.rand()) / n, q.uniform(*el), L * q.uniform(.75, 1.15), W, droop * q.uniform(.8, 1.2), seg, y0)
    return m
def cards(cell, n, W, Hh, seed, r=.35):
    q = np.random.RandomState(seed); m = MB()
    for i in range(n):
        a = np.pi * (i + .5 * q.rand()) / n; d = np.array([np.cos(a), 0, np.sin(a)]); o = np.array([-d[2], 0, d[0]]) * (q.rand() - .5) * 2 * r; k = q.uniform(.8, 1.15); s_ = np.linspace(0, 1, 2); V = np.array([[o + d * (u - .5) * W * k + [0, v * Hh * k - .12, 0] for u in s_] for v in s_]); Nn = np.stack([V[..., 0] * .7, np.full((2, 2), .8), V[..., 2] * .7], -1); Nn /= np.linalg.norm(Nn, axis=-1)[..., None]
        m.grid(V, Nn, np.array([[uv(cell, u, v) for u in s_] for v in s_]), (1, 1, 1, 1), np.array([[(.62, .1), (.62, .1)], [(1., .8), (1., .8)]]))
    return m
K = json.load(open(os.path.join(WORLDS, "kit_nature", "kit.json")))["pieces"]
def col_of(p):
    o = []
    for c in p["colliders"]: o.append(("box", tuple(c["pos"]), tuple(q / 2 for q in c["size"])) if c["type"] == "box" else ("cyl", tuple(c["pos"]), c["radius"], c["height"]))
    return o
def kit(name, ranges, lods=None, piece=None, **k):
    p = K[piece or name]; w.kind(name, p["lods"] if lods is None else [p["lods"][i] for i in lods], mat="keep", ranges=ranges, collider=k.pop("collider", col_of(p)), **k)
P_ = dict(tex=LEAVES, mat="leaf")
for n in ("palm_a", "palm_b"): kit(n, ((0, 45, 420), (20, 74, 800), (34, 90, 1100))); kit(n + "_far", ((28, 400), (34, 740), (50, 1050)), lods=(1, 2), piece=n, density=(.75, 1, 1))
def palms(n, prob, step, sizes):
    """scatter, then split: palms beside a road get the detailed mesh"""
    k = [q for q in w.kinds if q["name"] == n][0]; m = len(k["rows"]); T = w.scatter(n, prob, step=step, road=3.2, slope_max=.7, sizes=sizes, tilt=.25, sink=.25); r_ = k["rows"].pop(); c = samp(np.minimum(E, w.Dall), r_[:, 0], r_[:, 2]) < 15; k["rows"].append(r_[c]); [q for q in w.kinds if q["name"] == n + "_far"][0]["rows"].append(r_[~c]); print("  %s: %d beside roads" % (n, c.sum())); return T
kit("tree_broad", ((22, 480), (32, 900), (42, 1150)), lods=(1, 2), density=(.7, 1, 1)); kit("palm_short", ((0, 26, 110), (0, 60, 220), (24, 90, 320)), shadow=False)
w.kind("areca", [clump("frond", 9, (.75, 1.25), 2.9, .95, .42, 3, 5), clump("frond", 5, (.8, 1.2), 2.9, 1.1, .42, 2, 6)], ranges=((0, 52), (26, 95), (40, 150)), shadow=False, density=(.6, 1, 1), params=dict(tint=[.95, 1.0, .85]), **P_)
w.kind("leafy", [cards("broad", 4, 2.3, 1.75, 3)], ranges=((50,), (95,), (150,)), shadow=False, density=(.6, 1, 1), params=dict(tint=[.92, 1.02, .85]), **P_)
kit("bush_tropical", ((40,), (75,), (110,)), lods=(0,), shadow=False)
w.kind("duneg", [cards("beach", 3, 1.25, 1.0, 8, .2)], ranges=((40,), (75,), (120,)), shadow=False, density=(.6, 1, 1), params=dict(tint=[1.02, 1.1, .86]), **P_)
V_ = "res://world/gen/veg.res:"; RK = dict(tex="rocks", tex_n="rocks_n", params=dict(tint=[.62, .60, .60], sat=.25, gain=1.0))
for i, (hx, hy, hz) in ((0, (1.1, .40, .52)), (1, (1.12, .92, 1.1))): w.kind("lava%d" % i, [V_ + "rock%d_0" % i, V_ + "rock%d_1" % i], mat="rock", ranges=((0, 120), (20, 220), (26, 360)), collider=[("box", (0, hy * .8, 0), (hx * .8, hy * .8, hz * .8))], **RK)
# ------------------------------------------------------------------ 6. village and harbour (before the light: houses cast baked shadows)
HR = ((40, 170, 520), (42, 170, 900), (66, 230, 1300)); taken = []
for n in ("tropic_a", "tropic_b", "tropic_c", "harbour_shed"): kit(n, HR)
kit("lighthouse", ((60, 260, 1800), (93, 280, 3000), (130, 380, 4000)))
def house(kind, x, z, face, scale=1.):
    """face = direction the front (-Z) looks"""
    f = np.array(face, float); f /= np.linalg.norm(f); y = np.arctan2(-f[0], -f[1]); q = K[kind]["footprint"]; w.put(kind, x, z, y, scale, float(w.ground(x, z)) + .02, custom=(len(taken) * 97 % 255 + 1) / 256.); taken.append((x, z, max(q) * .62)); w.occluder(x, z, q[0] * .42, q[1] * .42, y, K[kind]["height"] * .7)
def row(a, b, side, kinds, step, off, lo=.0, hi=1.):
    e = w.edge(a, b); S_ = np.arange(e.cut0 + 11, e.L - e.cut1 - 9, step); S_ = S_[(S_ >= lo * e.L) & (S_ <= hi * e.L)]
    for i, s_ in enumerate(S_):
        P, t, _ = w.net.at(e, np.array([s_ + w.rs.uniform(-1.5, 1.5)])); R_ = rgt(t[0]) * side; q = P[0, [0, 2]] + R_ * (e.c["hw"] + e.c["walk"] + off + w.rs.uniform(0, 1.5))
        if all(np.hypot(q[0] - x, q[1] - z) > d_ + 6 for x, z, d_ in taken) and samp(np.minimum(E, w.Dall), *q) > 6.5: house(kinds[i % len(kinds)], q[0], q[1], -R_)
row("H1", "H2", -1, ("tropic_a", "tropic_b", "tropic_a"), 17.5, 7.5); row("H1", "H2", 1, ("tropic_b", "harbour_shed", "tropic_a", "tropic_b"), 21, 7.5); row("H2", "H3", -1, ("tropic_b", "tropic_a"), 18, 7.5); row("H2", "H3", 1, ("harbour_shed", "tropic_a", "tropic_b"), 25, 8, .1, .85)
row("B1", "B2", -1, ("tropic_a", "tropic_c", "tropic_b"), 21, 8); row("B1", "B2", 1, ("tropic_c", "tropic_a"), 22, 8); row("H1", "B1", 1, ("tropic_a", "tropic_c"), 22, 8); row("H1", "B1", -1, ("tropic_c", "tropic_b"), 24, 8); row("B2", "H2", 1, ("tropic_b", "tropic_a"), 20, 8); row("B2", "H2", -1, ("tropic_a", "tropic_c"), 22, 8)
row("J2", "K1", 1, ("tropic_c",), 40, 26, .2, .9); row("J3", "J2", 1, ("tropic_c",), 46, 24, .70, .93); row("J1", "P1", 1, ("tropic_c",), 60, 12, .35, .9); row("I1", "I2", 1, ("tropic_c",), 60, 14)
lx, lz = 1200., -128.; house("lighthouse", lx, lz, (-1, .1))
w.occ[(w.occ > -500) & (S < -5)] = -1e3
kit("pier", ((25, 90, 300), (42, 138, 500), (60, 180, 800)), collider=[("box", (0, 1.175, 0), (1.55, .125, 3.0))]); kit("boat_fishing", ((30, 110, 300), (46, 150, 600), (70, 220, 900))); kit("boat_row", ((0, 60, 160), (30, 90, 300), (45, 130, 420)))
qd = np.array([1., .10]); qd /= np.linalg.norm(qd); s0 = next(s_ for s_ in np.arange(0, 120, .5) if float(w.ground(1000 + qd[0] * s_, 166 + qd[1] * s_)) < 1.18); p0 = np.array([1000, 166]) + qd * (s0 + 2.4); py = np.arctan2(qd[0], qd[1])
for i in range(13): q = p0 + qd * 6 * i; w.put("pier", q[0], q[1], py, 1., 0.)
n_ = np.array([-qd[1], qd[0]])
for sg in (-1, 1):
    for i in range(2): q = p0 + qd * 72 + n_ * sg * (4.55 + 6 * i); w.put("pier", q[0], q[1], py + np.pi / 2, 1., 0.)
for i, (al, la, j) in enumerate(((30, 3.4, 1), (42, -3.4, 1), (54, 3.5, 0), (63, -3.2, 0), (22, -2.8, 0), (86, 4, 2), (100, -46, 3), (74, 62, 3), (110, 40, 3), (60, -60, 3))):
    q = p0 + qd * al + n_ * la; w.put("boat_fishing" if j else "boat_row", q[0], q[1], py + (np.pi if i % 2 else 0) + (w.rs.uniform(-1, 1) if j == 3 else 0), 1., 0. if j else .02, custom=(i * 37 % 255 + 1) / 256.)
for x, z in ((1012, 214), (1018, 222), (1006, 103), (1013, 96), (1018, 88)): w.put("boat_row", x, z, w.rs.uniform(-.5, .5) + 1.4, 1., None, 1., 0.0, custom=w.rs.rand())
kit("lantern", ((22, 120), (30, 176), (45, 260)), shadow=False); lr = w.along("lantern", edges=("Harbour Street", "Harbour Street North", "Quay", "H1-B1", "Back Lane", "B2-H2"), step=27, off=.55, side=0, yaw=np.pi / 2, clear=7, sink=0.)
w.lamp_pools(np.vstack([q[3][:, [0, 2]] for q in lr] + [np.array([p0 + qd * 72, p0 + qd * 36, p0 + qd * 6])]), radius=17., color=(1., .76, .34), power=.85)
kit("signpost_beach", ((60,), (100,), (150,)), lods=(0,), shadow=False)
for a_, b_, f_ in (("J5", "C1", .16), ("J7", "C2", .16), ("H3", "L", .1), ("J3", "N3", .1), ("J1", "P1", .06)):
    e = w.edge(a_, b_); s_ = f_ * e.L if e.a == a_ else (1 - f_) * e.L; P, t, _ = w.net.at(e, np.array([np.clip(s_, e.cut0 + 4, e.L - e.cut1 - 4)])); d_ = t[0] * (1 if e.a == a_ else -1); q = P[0, [0, 2]] + rgt(d_) * 5.4; w.put("signpost_beach", q[0], q[1], np.arctan2(-d_[0], -d_[1]))
kit("umbrella", ((0, 90), (25, 140), (40, 200))); beachmid = (H > 1.3) & (H < 2.3) & (sandy > .8)
for x0, z0, n in ((60, 880, 9), (-300, 900, 7), (1095, 470, 7), (170, 1375, 4), (250, 885, 5)):
    for i in range(n): x = x0 + (i - n / 2) * 9 + w.rs.uniform(-2, 2); j = np.argmin(np.hypot(X - x, (Z - z0) * .5) + 1e3 * ~beachmid); w.put("umbrella", X.flat[j] + w.rs.uniform(-1, 1), Z.flat[j], w.rs.rand() * 6, 1., custom=w.rs.rand())
_j = int((-250 - ORG) / CELL); _k = np.where((S[:, _j] > 30) & (Z[:, _j] > 600) & (Z[:, _j] < 1100))[0][-1]; BP = (float(X[_k, _j]), float(Z[_k, _j])); print("beach place", BP, H[_k, _j])
w.light()
# ------------------------------------------------------------------ 7. planting
yard = np.zeros((N, N), np.float32)
for x, z, d_ in taken: yard = np.maximum(yard, smoothstep(d_ + 5, d_ + 2, np.hypot(X - x, Z - z)))
view = np.maximum(near(X, Z, TER, 20, 60), near(X, Z, (1175, -120), 45, 80))      # keep the viewpoints open
vill = near(X, Z, (860, 200), 150, 250); land_ = (1 - sandy) * (1 - smoothstep(.35, .6, w.rock)) * (1 - yard) * (H > 2.2) * (1 - w.cliff_zone) * (r > 128)
glade = smoothstep(.30, .42, fbm(X / 110, Z / 110, 3, 81) * .5 + .5); jung = land_ * glade * smoothstep(52, 105, S) * (1 - high) * (1 - vill) * (1 - view); isl = islet(X, Z) > 0
belt = smoothstep(38, 52, S) * smoothstep(125, 80, S) * (1 - clm) * (1 - yard) * (H > 1.6) * (1 - np.clip(rocky * 2, 0, 1)) * (.35 + .65 * smoothstep(.42, .58, fbm(X / 45, Z / 45, 2, 82) * .5 + .5)); belt[isl] = (smoothstep(34, 46, S) * (1 - yard) * .75)[isl]
win = near(X, Z, (-235, 905), 75, 125) * (S < SR - 3); belt *= 1 - .72 * win; seaward = np.maximum(seaward, win); jung = jung * (1 - win)      # the lagoon seen from the start
T1 = palms("palm_a", .50 * belt * (1 - near(X, Z, BP, 14, 24)) + .20 * vill * land_ + .10 * seaward * land_ * (1 - clm), 9.5, (.72, 1.22)); T2 = palms("palm_b", .45 * belt * (1 - near(X, Z, BP, 14, 24)) + .16 * vill * land_ + .04 * high * land_ * (1 - view) + .10 * seaward * land_ * (1 - clm), 9.5, (.75, 1.3)); T4 = palms("palm_a", .085 * jung * (1 - seaward), 10., (1.15, 1.75))
T3 = w.scatter("tree_broad", .80 * jung * (1 - .8 * isl) * (1 - .97 * seaward) + .06 * high * land_ * (1 - view), step=8.8, road=4.6, slope_max=1.15, sizes=(.62, 1.38), tilt=.2, sink=.35)
rs_ = smoothstep(16, 5, E); wild = land_ * (1 - vill * .75) * (1 - view * .8); low = (1 - .72 * seaward) * (1 - .85 * win)
w.scatter("palm_short", (.05 * jung + .20 * jung * rs_ + .08 * belt) * (1 - high) * low, step=7, road=2.6, slope_max=.9, sizes=(.7, 1.5), tilt=.5, sink=.1)
w.scatter("areca", ((.05 + .55 * rs_) * jung + .10 * vill * land_) * low + .12 * belt * land_, step=3.6, road=2.4, slope_max=1., sizes=(.6, 1.3), tilt=.4, sink=.08)
w.scatter("leafy", np.clip((.10 + .62 * rs_) * np.maximum(jung, .30 * wild * rs_) + .42 * high * wild * smoothstep(.35, .65, f2), 0, 1) * low, step=3.1, road=2.0, slope_max=1.2, sizes=(.45, 1.25), tilt=.6, sink=.08)
w.scatter("bush_tropical", (.012 * jung + .10 * jung * rs_ * smoothstep(.45, .6, f1) + .10 * vill * land_), step=3.4, road=2.0, slope_max=.9, sizes=(.6, 1.15), tilt=.5, sink=.04)
dune = smoothstep(34, 50, S) * smoothstep(100, 70, S) * (1 - clm) * (H > 1.5) * smoothstep(.45, .62, f2) * (1 - yard); w.scatter("duneg", .75 * dune, step=2.7, road=1.4, slope_max=.6, sizes=(.4, 1.1), tilt=.5, sink=.05)
foot = np.clip(blur2(w.cliff_zone.astype(np.float32), 4.) * 2.5, 0, 1) * (S < 14) * (H > -9) + .8 * smoothstep(8, 5, bw) * (H > -2) + .35 * smoothstep(.3, .6, rocky) * (S < 40) * (H > -4)
w.scatter("lava1", .42 * foot + .05 * smoothstep(.55, .8, w.rock) * (S > 40), step=6.5, road=5, slope_max=2.5, sizes=(.7, 3.4), power=1.8, tilt=.5, sink=.3); w.scatter("lava0", .4 * foot + .10 * smoothstep(.5, .8, w.rock) * (S > 40) + .05 * clm * land_ * seaward + .15 * high * smoothstep(.5, .65, f2), step=6, road=3.4, slope_max=2.5, sizes=(.5, 2.3), power=1.6, tilt=.8, sink=.12)
w.cover[:] = np.clip(land_ * (.55 + .5 * f2) * smoothstep(1.2, 2.6, E), 0, 1)
w.ground_cover("ferns", clump("fern", 5, (.45, .95), .85, .42, .35, 2, 9), range=(0, 25, 36), per_m2=.42, cells=(0,), ucell=1., tex=LEAVES, tint=(.95, 1.02, .85), scale=(.5, 1.35), wind=.5)
w.ground_cover("grass", cards("beach", 2, .95, .62, 4, .3), range=(0, 28, 42), per_m2=1.0, tex=LEAVES, cells=(0,), ucell=1., tint=(.66, .90, .42), scale=(.45, 1.15), wind=1.)
# soft baked shade under the trees
cnp = np.zeros((N, N), np.float32); sph = [np.zeros((N, N), np.float32) for _ in range(3)]
def stamp(A, x, z, v): i = np.clip(np.round((x - ORG) / CELL).astype(int), 0, N - 1); j = np.clip(np.round((z - ORG) / CELL).astype(int), 0, N - 1); np.add.at(A, (j, i), v)
for T, hh, rad in ((T1, 9.5, .7), (T2, 7.5, .7), (T4, 9.5, .7), (T3, 6.5, 1.5)):
    stamp(cnp, T[:, 0], T[:, 1], (rad * T[:, 2]) ** 2 * 1.3)
    for i in range(3): u = w.sun(i); q = min(hh / max(u[1] / np.hypot(u[0], u[2]), .2), 34); stamp(sph[i], T[:, 0] - u[0] / np.hypot(u[0], u[2]) * q * T[:, 2], T[:, 1] - u[2] / np.hypot(u[0], u[2]) * q * T[:, 2], (rad * T[:, 2]) ** 2 * 1.9)
for i in range(3): w.lightmap[..., i] *= 1 - .55 * np.clip(blur2(sph[i], 1.0) * 1.0, 0, 1)
w.lightmap[..., 3] *= 1 - .26 * np.clip(blur2(cnp, 1.6), 0, 1)
# ------------------------------------------------------------------ 8. road furniture, places
w.structures(pier=24.); w.rails(drop=3.4)
w.kind("post", delineator(), ranges=((80,), (130,), (200,)), shadow=False, params=dict(gloss=.2)); w.along("post", edges=("Cliff Road", "Windward Road", "Summit Road", "Volcano Road"), step=44, off=1.45, side=0, sink=0.)
w.kind("sign_bend", warning_sign("bend"), ranges=((100,), (170,), (240,)), shadow=False, collider=[("cyl", (0, 1.2, 0), .06, 2.4)]); w.along("sign_bend", classes=("country",), step=60, off=2.4, bend=70., clear=30)
w.place("Lagoon Beach", *BP, (BP[0] - 100, BP[1] - 4)); w.place_on("Lagoon Bridge", "J2", "I1", .38); w.place_on("Harbour Village", "H1", "H2", .25); w.place_on("Palm Beach", "J1", "P1", .72, back=True)
w.place_on("Jungle Road", "N2", "N3", .5); w.place_on("Volcano Road", "N2", "V2", .62, back=True); w.place_on("Crater Rim", "R1", "R2", .12, back=True); w.place_on("Cliff Road", "J7", "J6", .55, back=True)
_m = w.mips      # the coarse far terrain must not sink below the sea behind the beaches
def mips():
    o = _m(); q = lambda h: np.clip(np.round((h - w.h0) / .01), 0, 65535)
    for k in range(1, 6):
        h = H[::2 ** k, ::2 ** k]; a_ = np.where(h > .25, np.maximum(o[k], q(np.minimum(h, .45))), o[k]); o[k] = (np.maximum(a_, q(h - 1.5)) if k > 2 else a_).astype(np.uint16)
    return o
w.mips = mips
w.write(["H2", "H3", "J7", "J6", "J5", "J4", "J3", "J2", "K1", "J1", "H0", "H1"], spawn=SPAWN)
