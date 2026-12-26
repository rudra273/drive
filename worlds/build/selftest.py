"""Not a real world: every engine feature the desert does not use. Kerbed streets on a slope, avenues, odd junction angles, sea, lake, lamp pools, trees with impostors, box buildings.
worlds/build/build.sh selftest, then the two open_world tests with id=selftest. Delete worlds/selftest afterwards, it is not shipped."""
from ow import *
w = World("selftest", seed=3)
for i in range(4):
    for j in range(3): w.node("S%d%d" % (i, j), -420 + 130 * i + (18 if j == 1 else 0), -200 + 120 * j)
w.node("A", 260, -80); w.node("B", 300, 420); w.node("C", -420, 480); w.node("K", -120, 330)
for i in range(4):
    for j in range(3):
        if i < 3: w.road("S%d%d" % (i, j), "S%d%d" % (i + 1, j), "avenue" if j == 1 else "street")
        if j < 2: w.road("S%d%d" % (i, j), "S%d%d" % (i, j + 1), "street")
w.road("S31", "A", "avenue"); w.road("A", "B", "highway", [(420, 60), (430, 300)]); w.road("B", "K", "country", [(80, 400)]); w.road("K", "C", "country", [(-260, 420)]); w.road("C", "S02", "country", [(-470, 300)]); w.road("K", "S22", "street"); w.road("K", "S32", "dirt", [(-30, 270), (-20, 170)])
SEA = 0.
def base(x, z): return 14 + .035 * (x + 300) + 6 * fbm(x / 500, z / 500, 3, 4) - 30 * smoothstep(520, 760, z)
w.solve_roads(base); X, Z = w.X, w.Z
w.H = np.where(np.maximum(np.abs(X), np.abs(Z)) > 1200, w.H + 60 * smoothstep(1200, 1450, np.maximum(np.abs(X), -Z)), w.H)
lk = np.hypot(X - 150, Z - 180); L = float(base(150., 180.)) - 1.5; w.H = w.H - 6 * smoothstep(75, 40, lk)
w.carve(); a = np.linspace(0, 2 * np.pi, 25)[:-1]; w.sea(SEA); w.lake(L, [(150 + 78 * np.cos(t), 180 + 78 * np.sin(t)) for t in a])
g = np.array([.30, .38, .18]); w.paint_ground(g, (.45, .43, .40)); w.info.update(base_layers=[0, 1], tint_rock=[1., 1., 1.]); w.surface[:] = np.where(w.E < 6, SURF['gravel'], SURF['grass']); beach = smoothstep(4., 1.5, w.H - SEA) * (Z > 400); w.sand[:] = beach; w.color = w.color * (1 - beach[..., None]) + np.array([.80, .72, .55]) * beach[..., None]
box = MB(); box.box((0, 6, 0), (6, 0, 0), (0, 7, 0), (0, 0, 6), (.72, .66, .58, 1)); w.kind("house", [box, box], ranges=((90, 900), (150, 1200), (250, 1500)), colors=True, collider=[("box", (0, 6, 0), (6, 7, 6))])
bx, bz = np.meshgrid(-355 + 130 * np.arange(3), -140 + 120 * np.arange(2)); bx = bx.ravel(); bz = bz.ravel()
for x, z in zip(bx, bz): w.occluder(x, z, 6, 6, 0, 13)
w.put("house", bx, bz, col=np.linspace(.6, 1.2, 6)[:, None] * np.ones((6, 3)))
w.light()
lamp = MB(); lamp.tube([(0, -.3, 0), (0, 6, 0)], [.09, .06], 6, (.25, .25, .27, 1)); lamp.box((0, 6, .7), (.12, 0, 0), (0, .06, 0), (0, 0, .8), (.25, .25, .27, 1)); lamp.box((0, 5.92, 1.2), (.1, 0, 0), (0, .03, 0), (0, 0, .3), (1., .85, .6, 0.), bottom=True)
w.kind("lamp", [lamp], ranges=((120,), (200,), (300,)), collider=[("cyl", (0, 1.5, 0), .1, 3)]); rows = w.along("lamp", classes=("street", "avenue"), step=28, off=.6, side=0, yaw=np.pi / 2, clear=8)
w.lamp_pools(np.vstack([r[3][:, [0, 2]] for r in rows]))
V = "res://world/gen/veg.res:"; w.kind("tree", [V + "broad_0", V + "broad_1", "impostor"], mat="leaf", tex="veg", ranges=((0, 30, 400), (30, 80, 700), (50, 140, 900))); w.scatter("tree", .25 * (w.H > SEA + 3) * (w.E > 12) * ((Z > 300) | (X > 100) | (Z < -300)), step=16, road=8)
w.ground_cover("grass", V + "grass_1", tex="ground_veg", cells=(0, 1), per_m2=.9); w.cover[:] = (w.E > 1.5) * (1 - beach) * .9
w.structures(); w.rails(drop=3)
w.place_on("Avenue", "S11", "S21", .1); w.place_on("Hill Street", "S00", "S01", .2); w.place_on("Coast", "C", "S02", .1, back=True); w.place_on("Lake", "A", "B", .5); w.place("Beach", 0, 560, (0, 900))
w.backdrop(lambda x, z: np.where(z > 1000, -30., 60.) + 0 * x, lambda x, z, y, ny: np.broadcast_to(np.array([.4, .45, .35]), y.shape + (3,)))
w.write(["S01", "S11", "S21", "S31", "A", "B", "K", "C", "S02"])
