"""Desert Canyon: the worked example of worlds/README.md."""
from ow import *
# Low suns that stand ahead of the car: golden over the Long Straight and the Tunnel Road going east (72 degrees), dusk over the northern road going west (278).
w = World("desert", seed=5, suns=[(-.37, .559, 47.9), (.951, -.309, 12.), (-.990, -.139, 6.), (-.4, .9, 40.7), (-.37, .559, 47.9)])
# ------------------------------------------------------------------ 1. road graph
for n, x, z in (("H2", -380, 700), ("H3", 470, 650), ("H4", 1150, 520), ("H5", 1190, -330), ("H7", 170, -1130), ("H9", -1190, -330), ("C1", 390, 60), ("C2", 330, -500), ("M1", -400, 130), ("L1", -690, -430), ("D1", 800, 1010), ("L2", -860, -640)): w.node(n, x, z)
w.road("H2", "H3", "highway", [(-100, 690), (200, 668)], name="Long Straight")
w.road("H3", "H4", "highway", [(720, 640), (980, 610)])
w.road("H4", "H5", "highway", [(1230, 300), (1190, 40), (1240, -160)])
w.road("H5", "H7", "highway", [(1200, -620), (1080, -960), (860, -1150), (560, -1130)], name="Rim Highway")
w.road("H7", "H9", "highway", [(-150, -1180), (-520, -1130), (-860, -1140), (-1130, -960), (-1210, -660)])
w.road("H9", "H2", "highway", [(-1190, 0), (-1230, 330), (-1090, 640), (-800, 735)])
w.road("H3", "C1", "country", [(500, 480), (400, 330), (440, 190)], name="Canyon Road")
w.road("C1", "C2", "country", [(420, -90), (330, -210), (400, -340)])
w.road("C2", "H7", "country", [(270, -660), (330, -800), (220, -950)])
w.road("C1", "M1", "country", [(200, 100), (-60, 110), (-240, 90)], name="Gorge Road")
w.road("C1", "H5", "country", [(560, 30), (680, -37.7), (735, -60.5), (790, -83.2), (845, -106), (900, -128.8), (955, -151.5), (1010, -174.3), (1110, -262)], name="Tunnel Road", tunnel=[(416, 564)])
w.road("M1", "H9", "country", [(-620, 60), (-860, -90), (-1040, -280)])
w.road("M1", "H2", "country", [(-420, 330), (-350, 520)])
w.road("H9", "L1", "dirt", [(-1040, -390), (-860, -400)])
w.road("L1", "M1", "dirt", [(-640, -260), (-480, -120), (-460, 20)])
w.road("L1", "C2", "dirt", [(-480, -470), (-250, -560), (0, -500), (180, -540)])
w.road("L1", "L2", "dirt", [(-760, -520)])
w.road("H2", "D1", "dirt", [(-330, 900), (-80, 1090), (250, 1170), (560, 1110)])
w.road("D1", "H4", "dirt", [(960, 900), (1080, 720)])
w.road("H3", "D1", "dirt", [(520, 800), (680, 900)])
w.exit("east", "H4", (1400.4, 585), 104.55, to="country", to_exit="west", col=(.80, .62, .47, 1.), verge=(.60, .49, .38))
# ------------------------------------------------------------------ 2. ground before roads
LAKE = (-900., -760.)
def lake(x, z): return np.hypot((x - LAKE[0]) / 250., (z - LAKE[1]) / 220.) + .14 * fbm(x / 130, z / 130, 3, 5)
def base(x, z):
    u = x * .45 - z * .9; h = 24 + 58 * smoothstep(50, 1050, u) + 7 * fbm(x / 420, z / 420, 3, 2) + 2.2 * noise(x / 130, z / 130, 3); k = smoothstep(1.55, .95, lake(x, z)); return h * (1 - k) + 13. * k
w.solve_roads(base)
X, Z, D = w.X, w.Z, w.Dall
# ------------------------------------------------------------------ 3. shape the land
lk = lake(X, Z); offl = smoothstep(.95, 1.3, lk)
w.H = w.H + offl * (.9 * fbm(X / 34, Z / 34, 3, 12) + .28 * noise(X / 9, Z / 9, 13)) * smoothstep(3, 14, w.E)
gorge, gs = polyline_dist(X, Z, spline([(-30, -190), (10, 0), (-40, 160), (60, 420), (70, 700), (150, 960)]))
gw = 17 + 9 * noise(gs / 90, gs * 0, 21) + 5 * noise(X / 20, Z / 20, 22); gd = 15 * smoothstep(0, 150, gs) * smoothstep(1190, 1000, gs)
w.H = w.H - gd * smoothstep(gw + 13, gw - 6, gorge)
w.bridges(area=gorge < 45)
def blob(cx, cz, rx, rz, rot=0.):
    c, s = np.cos(rot), np.sin(rot); dx, dz = X - cx, Z - cz; a = (dx * c + dz * s) / rx; b = (-dx * s + dz * c) / rz; r = np.sqrt(a * a + b * b); return (1 - r) * min(rx, rz) * (1 + .25 * smoothstep(.6, 1.2, r))
warp = 30 * fbm(X / 150, Z / 150, 3, 31) + 9 * fbm(X / 42, Z / 42, 2, 32)
clear = 17 + 15 * (noise(X / 120, Z / 120, 33) * .5 + .5) ** 1.5
for n in w.net.nodes.values(): clear = clear + 26 * np.exp(-((X - n['p'][0]) ** 2 + (Z - n['p'][1]) ** 2) / 70. ** 2)
road = D - 5 - clear
massif = np.maximum(blob(420, -230, 250, 620, .05), blob(300, 380, 210, 200))
mesas = np.full((N, N), -1e3)
for m in ((-120, -250, 170, 105, .3), (-760, 330, 190, 120, -.4), (820, 330, 150, 120, .2), (930, -560, 190, 170, 0), (-230, -820, 230, 110, .15), (60, 910, 120, 70, .2), (-700, 1010, 260, 110, .1), (-160, 400, 75, 60, .5), (690, -830, 90, 70, 0)): mesas = np.maximum(mesas, blob(*m))
fin = blob(845, -106, 62, 200, -.39)
edge = np.maximum(np.abs(X), np.abs(Z)) - 1385 + 26 * fbm(X / 260, Z / 260, 2, 41)
inner = np.maximum(massif, mesas) + warp
S1 = np.minimum(np.maximum(inner, edge + warp * .8), np.minimum(road, gorge - gw - 24)); S1 = np.minimum(S1, (lk - 1.12) * 220)
lvl = base(X, Z)
# bays, gullies and buttresses: only ever away from the road
S1 = S1 - 15 * smoothstep(.10, .75, noise(X / 47, Z / 47, 34)) - 7 * smoothstep(.15, .8, noise(X / 28, Z / 28, 35)) * smoothstep(30, 60, D)
step = 4.5 * np.round(1.6 * noise(X / 75, Z / 75, 53)) + 3. * np.round(1.4 * noise(X / 31, Z / 31, 54))      # a plateau in steps, not one flat lid
S1n = w.cliffs(S1, lvl + 25 + 9 * fbm(X / 300, Z / 300, 2, 51) + step, lean=7., talus=.26, talus_w=26, seed=1, blocks=dict(w=10., beds=4, out=2.3, crown=(-6., 5.)))
S2 = np.minimum(np.maximum(inner - 34, edge + warp * .8 - 40), S1n - 24) - 12 * smoothstep(.10, .75, noise(X / 60, Z / 60, 36))
S2n = w.cliffs(S2, lvl + 62 + 24 * fbm(X / 340, Z / 340, 2, 52) + 1.7 * step, lean=10., talus=.24, seed=2, blocks=dict(w=13., beds=5, out=2.9, crown=(-10., 7.), root=14., sink=24.))
spire = np.full((N, N), -1e3)
for (x, z, r) in ((-560, -20, 17), (-590, 25, 11), (-250, 900, 15), (640, 860, 16), (-1010, 140, 18), (980, 200, 15)): spire = np.maximum(spire, blob(x, z, r, r * .8, x))
S3 = np.minimum(spire + 4 * noise(X / 14, Z / 14, 61), road + 8); S3n = w.cliffs(S3, lvl + 38, lean=4., talus=.3, talus_w=26, min_len=30, seed=3, blocks=dict(w=6., beds=5, out=1.7, crown=(-8., 5.)))
te = w.edge("C1", "H5"); S4 = np.minimum(fin + 7 * noise(X / 45, Z / 45, 62), -S1n - 22); S4n = w.cliffs(S4, lvl + 34 + 6 * noise(X / 70, Z / 70, 63) + step, lean=7., talus=.2, seed=4, blocks=dict(w=10., beds=4, out=2.1, crown=(-6., 5.)))
_i = np.where(samp(S4, te.p[:, 0], te.p[:, 1]) > -3)[0]; print("fin crosses the road from %.0f to %.0f m, tunnel" % (te.s[_i[0]], te.s[_i[-1]]), te.tunnel)
w.carve()
# ------------------------------------------------------------------ 4. colours, layers, surfaces
f1 = fbm(X / 210, Z / 210, 4, 71) * .5 + .5; f2 = fbm(X / 38, Z / 38, 3, 72) * .5 + .5; mix = lambda a, b, t: np.asarray(a) * (1 - t[..., None]) + np.asarray(b) * t[..., None]
ground = mix((.70, .46, .30), (.77, .58, .40), smoothstep(.35, .65, f1)); ground = mix(ground, (.62, .39, .26), smoothstep(.55, .8, f2) * .6)
playa = smoothstep(1.12, .96, lk + .03 * noise(X / 12, Z / 12, 73)); wash = smoothstep(gw + 2, gw - 8, gorge) * smoothstep(0, 60, gs); ground = mix(ground, (.80, .64, .48), playa); ground = mix(ground, (.80, .68, .54), wash * .8)
w.paint_ground(ground, (.64, .43, .31), verge=(.60, .49, .38))
w.sand[:] = np.clip(.85 - w.rock - w.gravel, 0, 1) * (1 - playa * .3); w.gravel[:] = np.clip(w.gravel + .8 * smoothstep(.6, .75, f2) * (1 - playa) * (1 - w.rock), 0, 1)
w.surface[:] = np.where(playa > .5, SURF['gravel'], np.where((blur2((w.gravel > .5).astype(np.float32), 1.5) > .5) | (w.rock > .6), SURF['gravel'], SURF['sand'])); w.surface[w.E < 9] = SURF['gravel']
w.light()
w.info.update(strata=[[.74, .46, .32], [.61, .35, .25], [.80, .58, .43], [.53, .30, .23], [.69, .41, .29], [.84, .66, .51]], base_layers=[4, 3], tint_rock=[1.0, .80, .67],
    dust=True, shaders={k: "desert_" + k for k in ("terrain", "road", "cliff", "backdrop")}, tod={
    "0": dict(e=.86, dust=[.00055, 34., .00012, 4.], dust_col=[.80, .76, .70], dust_sun=[.95, .90, .80], fog=.00035, fogc=[.80, .76, .70]),
    "1": dict(sun=[1., .74, .46], e=1.15, gain=.72, scatter=.3, fog=.0011, fogc=[.84, .60, .42], fill=[.80, .56, .44, .52], dust=[.0019, 30., .00060, 13.], dust_col=[.84, .49, .28], dust_sun=[1., .74, .43], halo=.8, rays=.30),
    "2": dict(sun=[1., .54, .28], e=1.0, scatter=.3, fog=.0012, fogc=[.62, .40, .32], fill=[.52, .36, .36, .45], dust=[.0022, 28., .00060, 8.], dust_col=[.56, .36, .31], dust_sun=[1., .60, .32], halo=.7, rays=.24),
    "3": dict(dust=[.0011, 40., .0004, 7.], dust_col=[.74, .67, .60], dust_sun=[.78, .71, .63], fog=.0007, fogc=[.74, .67, .60])})
w.preview(os.path.join(sys.argv[1] if len(sys.argv) > 1 else RAW, "desert_map.png"))
# ------------------------------------------------------------------ 5. things
def rubble(seed, n, spread):
    """a heap of broken slabs: flat faces, sharp edges, 10 triangles each. Texture: the clean patch at the lower right of the rock atlas"""
    r = np.random.RandomState(seed); m = MB(); box = []
    for k in range(n):
        h = np.array([.95, .55, .75]) * (1.15 * .80 ** k) * (.75 + .5 * r.rand(3)); a = r.rand() * 6.3; d = spread * (k / max(n - 1, 1)) ** .7; o = np.array([np.cos(a) * d, h[1] * .55, np.sin(a) * d]); y, t, u = r.rand() * 6.3, (r.rand() - .5) * .8, (r.rand() - .5) * .7
        R = np.array([[np.cos(y), 0, np.sin(y)], [0, 1, 0], [-np.sin(y), 0, np.cos(y)]]) @ np.array([[1, 0, 0], [0, np.cos(t), -np.sin(t)], [0, np.sin(t), np.cos(t)]]) @ np.array([[np.cos(u), -np.sin(u), 0], [np.sin(u), np.cos(u), 0], [0, 0, 1]])
        P = {(i, j, l): o + R @ (np.array([i, j, l]) * h * (1 - (.12 + .30 * r.rand(3)) * (j > 0) - .10 * r.rand(3))) for i in (-1, 1) for j in (-1, 1) for l in (-1, 1)}; box.append(("box", tuple(o), tuple(h * .72)))
        for q in ([(-1, 1, -1), (1, 1, -1), (1, 1, 1), (-1, 1, 1)], [(-1, 1, 1), (1, 1, 1), (1, -1, 1), (-1, -1, 1)], [(1, 1, -1), (-1, 1, -1), (-1, -1, -1), (1, -1, -1)], [(1, 1, 1), (1, 1, -1), (1, -1, -1), (1, -1, 1)], [(-1, 1, -1), (-1, 1, 1), (-1, -1, 1), (-1, -1, -1)]):
            c = [P[e] for e in q]
            if np.dot(np.cross(c[3] - c[0], c[1] - c[0]), sum(c) / 4 - o) < 0: c = c[::-1]
            u0, v0 = .775 + .07 * r.rand(), .67 + .10 * r.rand(); sx, sy = .10 + .03 * r.rand(), .15 + .03 * r.rand(); m.quad(*c, ((u0, v0), (u0 + sx, v0), (u0 + sx, v0 + sy), (u0, v0 + sy)), uv2=(1. - .25 * (q[0][1] != q[2][1]), 0))
    return m, box
V = "res://world/gen/veg.res:"; RK = dict(tex="rocks", tex_n="rocks_n", params=dict(tint=[1.06, .72, .53], sat=.35, gain=1.7))
for i, (hx, hy, hz) in ((0, (1.1, .40, .52)), (1, (1.12, .92, 1.1))):
    w.kind("boulder%d" % i, [V + "rock%d_0" % i, V + "rock%d_1" % i], mat="rock", ranges=((0, 75), (45, 180), (70, 300)), collider=[("box", (0, hy * .8, 0), (hx * .8, hy * .8, hz * .8))], **RK)
for i in (0, 1): RM, RB = rubble(3 + i, 7, 2.6 - .5 * i); w.kind("rubble%d" % i, [RM, rubble(3 + i, 3, 2.6 - .5 * i)[0]], mat="rock", ranges=((0, 90), (70, 230), (120, 400)), collider=RB[:2], **RK)
w.kind("shrub", [V + "shrub_0"], mat="leaf", ranges=((70,), (130,), (190,)), tex="ground_veg", params=dict(tint=[1.25, 1.06, .74], sat=.35, cols=[0, 1, 3, 1], ucell=.25, cut=.4), shadow=False, density=(.5, .85, 1.))
w.kind("deadgrass", [V + "grass_1"], mat="leaf", ranges=((36,), (70,), (110,)), tex="ground_veg", params=dict(tint=[1.15, 1.05, .86], sat=.45, cols=[2, 3, 2, 3], ucell=.25, cut=.4), shadow=False, density=(.4, .8, 1.))
w.kind("stone", [V + "rock1_1"], mat="rock", ranges=((40,), (70,), (105,)), shadow=False, density=(.35, .75, 1.), **RK)
for i in range(2): w.kind("cactus%d" % i, saguaro(i + 2, 4.2 + .9 * i), ranges=((0, 60, 190), (40, 120, 330), (60, 190, 480)), colors=True, params=dict(gloss=.12, rough=.9), collider=[("cyl", (0, 1.5, 0), .28, 3.)])
w.kind("pole", telephone_pole(), ranges=((70, 260), (120, 420), (180, 600)), collider=[("cyl", (0, 2., 0), .18, 5.)]); w.kind("post", delineator(), ranges=((90,), (150,), (220,)), shadow=False, params=dict(gloss=.2))
for k in ("bend", "cross"): w.kind("sign_" + k, warning_sign(k), ranges=((120,), (200,), (280,)), collider=[("cyl", (0, 1.2, 0), .06, 2.4)])
near_cliff = np.clip(blur2(w.cliff_zone.astype(np.float32), 6.) * 3, 0, 1) * (1 - w.cliff_zone); clump = smoothstep(.45, .75, f2) * (1 - playa) * (1 - w.rock); free = (1 - playa) * (1 - w.rock) * (1 - w.cliff_zone); rside = smoothstep(60, 8, w.Dall)
foot = np.zeros((N, N), np.float32); far_ = smoothstep(420, 120, w.Dall)
for q in (S1n, S3n, S4n): foot = np.maximum(foot, smoothstep(-24, -7, q) * (q < -1.5))
heaps = smoothstep(-.35, .55, noise(X / 26, Z / 26, 77))      # falls lie in heaps with clean wall between them
for i in (0, 1): w.scatter("rubble%d" % i, .62 * foot * heaps * far_, step=7.5, road=6, slope_max=1.6, sizes=(.45, 2.3), power=1.7, sink=.22, tilt=.9)
w.scatter("boulder1", .16 * near_cliff + .012 * clump, step=9, road=5, slope_max=1.1, sizes=(.5, 3.4), power=2.4, sink=.25)
w.scatter("boulder0", .22 * near_cliff + .03 * clump, step=8, road=3.5, slope_max=1.2, sizes=(.4, 1.9), power=1.8, sink=.12)
w.scatter("stone", (.5 * near_cliff + .18 * clump) * rside, step=4, road=2.4, slope_max=1.2, sizes=(.10, .42), power=1.6, sink=.03)
w.scatter("shrub", (.16 + .6 * clump) * free * (.15 + .85 * far_), step=7.5, road=2.6, slope_max=.6, sizes=(.40, 1.1), sink=.06)
w.scatter("deadgrass", (.17 + .5 * clump) * free * rside, step=3.6, road=1.6, slope_max=.6, sizes=(.35, .85), sink=.04)
for i in range(2): w.scatter("cactus%d" % i, .08 * smoothstep(.35, .7, f1) * free, step=26, road=6, slope_max=.4, sizes=(.6, 1.15), tilt=0., sink=.05)
w.cover[:] = np.clip((.45 + .9 * clump) * (1 - playa) * (1 - .6 * w.rock) * smoothstep(.9, 3., w.E), 0, 1)
w.ground_cover("tufts", V + "grass_1", range=(0, 30, 44), per_m2=.35, cells=(2, 3), tex="ground_veg", tint=(1.12, 1.04, .86), scale=(.22, .55), wind=.7)
w.ground_cover("pebbles", pebbles(3), range=(0, 20, 30), per_m2=.42, rock=1., scale=(.4, 1.3), wind=0., tint=(.84, .76, .70))
w.structures(); w.rails(drop=3.2)
poles = w.along("pole", edges=("Long Straight", "H3-H4", "H9-H2", "Rim Highway", "Gorge Road"), step=48, off=7.5, side=-1, yaw=0.); w.wires(poles)
w.along("post", classes=("highway",), step=50, off=1.5, side=0, sink=.0); w.along("sign_bend", classes=("country", "highway"), step=70, off=2.6, bend=95., clear=30)
for e in w.net.edges:
    if e.cls != "dirt":
        for d, S0 in ((1, e.L - e.cut1 - 75), (-1, e.cut0 + 75)):
            if len(w.net.nodes[e.b if d > 0 else e.a]["arms"]) > 2 and e.L > 260: P, t, _ = w.net.at(e, np.array([S0])); q = P[0, [0, 2]] + rgt(t[0]) * d * (e.c["hw"] + 2.4); w.put("sign_cross", q[0], q[1], np.arctan2(-t[0, 0] * d, -t[0, 1] * d), sink=.05)
w.arch(w.edge("H3", "H4"), 330, span=17, height=15)
w.place_on("Long Straight", "H2", "H3", .12); w.place_on("Canyon Road", "C1", "C2", .35); w.place_on("Red Crossroads", "H3", "C1", .985); w.place("Dry Lake Bed", -960, -640, (-880, -800))
w.place_on("Gorge Bridge", "M1", "C1", .42); w.place_on("Red Arch", "H3", "H4", .33); w.place_on("Dirt Loop", "H2", "D1", .5); w.place_on("Mesa Tunnel", "C1", "H5", .40)
def back(x, z): r = np.maximum(np.abs(x), np.abs(z)); return base(np.clip(x, -1536, 1536), np.clip(z, -1536, 1536)) + 62 + 22 * fbm(x / 340, z / 340, 2, 52) + smoothstep(2200, 6000, r) * 260 * smoothstep(.45, .6, fbm(x / 1500, z / 1500, 3, 90) * .5 + .5) * (.7 + .5 * fbm(x / 600, z / 600, 3, 91))
w.backdrop(back, lambda x, z, y, ny: mix((.72, .50, .35), (.60, .34, .23), smoothstep(.93, .75, ny)), rings=13)
w.coarse = (250., 4)
w.write(["H2", "H3", "C1", "C2", "H7", "H9"], spawn=60.)
