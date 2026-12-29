"""Grand Prix Circuit: a coastal motorsport autodrome on a headland between mountain cliffs and the southern sea.
Main ~6.2 km Grand Prix circuit (pit straight, Turn 1 hairpin, high-speed esses, ocean straight, cliffside climb,
north ridge, ravine viaduct, stadium chicane & final hairpin), parallel pit lane, infield club circuit, coastal
marshal gravel track, grandstands, pit garages, race control tower, brake markers, tire barriers and night floodlights."""
from ow import *
from owprops import _extrude

w = World("circuit", seed=19, suns=[(-.40, .54, 50.0), (.82, -.45, 16.5), (-.88, -.32, 7.5), (-.4, .9, 40.7), (-.40, .54, 48.0)])
rs = np.random.RandomState(19)

# ------------------------------------------------------------------ 1. road classes & strictly planar circuit graph
w.road_class("gp_main", hw=7.6, walk=0., sh=2.2, r=16., grade=.055, l=65., vd=40., bmax=.03, surface=0, centre='none', edge=1, lanes=2, look=0, rank=5)
w.road_class("gp", hw=6.6, walk=0., sh=2.2, r=15., grade=.085, l=55., vd=38., bmax=.065, surface=0, centre='none', edge=1, lanes=2, look=0, rank=5)
w.road_class("club", hw=4.8, walk=0., sh=1.9, r=11., grade=.09, l=40., vd=26., bmax=.05, surface=0, centre='none', edge=1, lanes=1, look=0, rank=3)
w.road_class("pit", hw=4.2, walk=0., sh=1.6, r=9., grade=.06, l=36., vd=16., bmax=.0, surface=0, centre='none', edge=.5, lanes=1, look=0, rank=2)     # edge under .9: white lines, but no kerbs and no racing line
w.road_class("service", hw=3.4, walk=0., sh=1.6, r=8., grade=.11, l=28., vd=16., bmax=.02, surface=2, centre='none', edge=0, lanes=1, look=1, rank=1)
for k in ("highway", "avenue", "street", "country", "dirt"):
    del w.net.cls[k]
w.net.even = True

# Clockwise Grand Prix loop + strictly planar infield/pit/marshal branches (P0, P1, PIT sit on the 14.5 m paddock terrace; all other nodes follow the smooth coastal terrain!)
NODES = dict(
    P0=(-320, -160, 27.5),   # Main Straight start (eastbound, flush with amphitheatre terrace)
    P1=(340, -160, 27.5),    # Main Straight end -> Turn 1
    T2=(610, 130, None),     # Exit of Turn 1 Hairpin (southbound)
    T3=(490, 580, None),     # Exit of High-Speed Esses -> Ocean Straight (westbound)
    T4=(-420, 580, None),    # End of Ocean Straight (westbound)
    T5=(-780, 20, None),     # West Cliffside sweep
    T6=(-460, -650, None),   # North-West Ridge crest
    N0=(20, -740, None),     # North Gate junction
    T7=(490, -620, None),    # East of Ravine Viaduct
    T8=(-450, -370, None),   # Entry to Final Stadium Hairpin
    # Pit lane, Infield 4-way hub, North Overlook spur, and South Marshal gravel loop
    PIT=(10, -76, 27.5),
    INF1=(10, 190, None),
    OVL=(20, -595, None),
    MAR=(35, 725, None),
)
for nm, (x, z, y) in NODES.items():
    w.node(nm, x, z, y=y)

# Main Grand Prix Loop (~6.1 km, clockwise, zero self-intersections)
w.road("P0", "P1", "gp_main", [(-110, -160), (110, -160)], name="Grandstand Straight")
w.road("P1", "T2", "gp", [(500, -160), (665, -110), (695, -15), (625, 55)], name="Turn 1 Hairpin")
w.road("T2", "T3", "gp", [(605, 225), (705, 320), (585, 425), (615, 520)], name="High-Speed Esses")
w.road("T3", "T4", "gp", [(220, 610), (-100, 610)], name="Ocean Straight")
w.road("T4", "T5", "gp", [(-640, 540), (-775, 340), (-785, 160)], name="Cliffside Curve")
w.road("T5", "T6", "gp", [(-780, -180), (-720, -430), (-600, -585)], name="Hillside Climb")
w.road("T6", "N0", "gp", [(-240, -725), (-110, -740)], name="North Ridge")
w.road("N0", "T7", "gp", [(160, -740), (335, -705)], name="Ravine Viaduct")
w.road("T7", "T8", "gp", [(540, -505), (410, -420), (170, -435), (-80, -385), (-280, -410)], name="Stadium Chicane")
w.road("T8", "P0", "gp", [(-565, -325), (-580, -225), (-475, -162)], name="Final Hairpin")

# Parallel Pit Lane (south of Grandstand Straight, ~80 deg clean entry/exit)
w.road("P0", "PIT", "pit", [(-305, -88), (-170, -76)], name="Pit Entry")
w.road("PIT", "P1", "pit", [(180, -76), (325, -88)], name="Pit Exit")

# Infield Club & Technical Circuit (4-way orthogonal hub at INF1)
w.road("PIT", "INF1", "pit", [(10, 45)], name="Paddock Lane")
w.road("T2", "INF1", "club", [(480, 132), (320, 215), (160, 190)], name="Club Hairpin")
w.road("INF1", "T4", "club", [(10, 330), (-190, 420), (-420, 455)], name="South Infield")
w.road("INF1", "T5", "club", [(-160, 190), (-340, 265), (-520, 110), (-645, 20)], name="Infield Esses")

# North Overlook spur at N0 (makes N0 a full 90-deg junction before exit is added)
w.road("N0", "OVL", "pit", [(20, -665)], name="Ridge Overlook")

# Coastal Marshal gravel track along the beach south of Ocean Straight (90-deg junctions at T3 & T4)
w.road("T3", "MAR", "service", [(490, 690), (280, 735)], name="Marshal East")
w.road("MAR", "T4", "service", [(-210, 735), (-420, 690)], name="Marshal West")

# Dead-straight north exit road from N0 (20, -740) -> portal (20, -1040) into the foot of the northern mountain wall!
w.exit("north", "N0", (20, -1040), 0., y=44.5, to="city", to_exit="west", col=(.70, .68, .64, 1.), verge=(.44, .42, .36))

# ------------------------------------------------------------------ 2. ground before roads: organic coastal amphitheatre
# Southern sea shoreline (z > ~820..1020), while north, east and west stay solid mountain land well outside the 1536 m border
ANG = np.linspace(0, 2 * np.pi, 56, endpoint=False)
COAST_PTS = []
for a in ANG:
    ca, sa = np.cos(a), np.sin(a)
    if sa > 0.18:
        rad = 1020.0 + 70.0 * np.cos(3 * a + 0.6) + 40.0 * np.sin(5 * a)
        COAST_PTS.append((ca * (rad + 220.0), min(sa * rad, 1080.0)))
    else:
        COAST_PTS.append((ca * 2400.0, sa * 2400.0))
_cp = np.array(COAST_PTS, float)
_cp = spline(np.vstack([_cp, _cp[:1]]), 24.)[:-1]

def mountain_rim(x, z):
    """Curved mountain amphitheatre rising sharply behind the northern tunnel portal (z < -1025) and framing north/east/west borders."""
    rn_arc = np.hypot(x * 0.80, z - 250.0) - 1275.0 + 48.0 * fbm(x / 240., z / 240., 3, 10) * smoothstep(60., 180., np.abs(x - 20.))
    mn = smoothstep(0., 210., rn_arc) * (z < -220) * (82.0 + 34.0 * fbm(x / 310., z / 310., 3, 11))
    me = smoothstep(1060., 1450., x + 70.0 * fbm(x / 260., z / 260., 3, 12)) * smoothstep(780., 240., z) * 76.0
    mw = smoothstep(1060., 1450., -x + 70.0 * fbm(x / 260., z / 260., 3, 13)) * smoothstep(780., 240., z) * 76.0
    return mn + me + mw

def base(x, z):
    x, z = np.asarray(x, float), np.asarray(z, float)
    bowl = 11.0 + 32.5 * smoothstep(620., -820., z) + 3.2 * fbm(x / 360., z / 360., 3, 4) + 1.1 * noise(x / 120., z / 120., 5)
    # Level stadium terrace for the Pit Straight, Pit Lane & Paddock matching bowl(0, -115) = 27.5 m
    pad = smoothstep(480., 280., np.abs(x)) * smoothstep(220., 90., np.abs(z + 115.))
    h = bowl * (1.0 - pad) + 27.5 * pad
    return h + mountain_rim(x, z)

w.solve_roads(base)
X, Z, D, E = w.X, w.Z, w.Dall, w.E

# ------------------------------------------------------------------ 3. ravine viaduct gorge, southern sea, beaches & organic cliffs
# Carve rocky gorge under "Ravine Viaduct" (between N0 (20,-740) and T7 (490,-620), crossing around x=260, z=-715)
gorge, gs = polyline_dist(X, Z, spline([(330, -980), (285, -820), (255, -715), (225, -585), (195, -495)]))
gw = 22.0 + 5.0 * noise(gs / 65., gs * 0, 21)
gd = 20.0 * smoothstep(0., 95., gs) * smoothstep(500., 390., gs)
w.H = w.H - gd * smoothstep(gw + 16., gw - 5., gorge)
w.bridges(area=gorge < 50., gap=4.0)

# Southern sea & sandy/rocky shoreline
S_land = poly_sdf(X, Z, _cp) + 16.0 * fbm(X / 120., Z / 120., 3, 14)
d_sea = np.maximum(-S_land, 0.0)
sea_bed = -np.minimum(0.055 * d_sea, 16.0 + 2.0 * fbm(X / 130., Z / 130., 2, 17))
shore_blend = smoothstep(0.0, 80.0, S_land)
w.H = np.where(S_land > 0, w.H * shore_blend + (0.042 * S_land) * (1.0 - shore_blend), sea_bed).astype(np.float64)

# Organic scalloped rock cliffs on the mountain amphitheatre (kept clear of roads and behind the tunnel mouth)
warp = 55.0 * fbm(X / 190., Z / 190., 3, 31) + 18.0 * fbm(X / 65., Z / 65., 2, 32)
arc_dist = np.hypot(X * 0.84, Z - 250.0) - 1315.0 + warp * smoothstep(45., 140., np.abs(X - 20.))
S_cliff = np.minimum(arc_dist, D - 32.0)
S_cliff = np.where(S_land < 90., -80.0, S_cliff)
lvl = base(X, Z)
w.cliffs(S_cliff, lvl + 34.0 + 16.0 * fbm(X / 260., Z / 260., 2, 51), lean=8., talus=.22, talus_w=24., rows=9, rough=2.2, ledge=1.2, seed=1)

# Sea stacks & headland crags in the southern coves
stacks = np.full((N, N), -1e3)
for sx, sz, sr in ((-860, 740, 22), (-790, 810, 14), (820, 720, 24), (890, 650, 15)):
    stacks = np.maximum(stacks, sr - np.hypot(X - sx, Z - sz) + 4.0 * noise(X / 14., Z / 14., 25))
w.cliffs(stacks, 18.0 + 8.0 * noise(X / 55., Z / 55., 26), lean=4., rows=8, col=4., talus=.06, talus_w=10., min_len=24., rough=1.6, seed=2)

w.carve(flat=7.5)

# ------------------------------------------------------------------ 4. colours, FIA gravel traps, paddock apron & sea
H = w.H
mix = lambda a, b, t: np.asarray(a, np.float32) * (1 - t[..., None]) + np.asarray(b, np.float32) * t[..., None]
f1 = fbm(X / 180., Z / 180., 4, 71) * .5 + .5
f2 = fbm(X / 36., Z / 36., 3, 72) * .5 + .5

# Striped motorsport parkland lawn near the circuit, Mediterranean coastal scrub farther out
near_trk = smoothstep(135., 26., D)
lawn_stripe = 0.5 + 0.5 * np.sin((X * 0.75 + Z * 0.66) * (2.0 * np.pi / 18.0))
park_grass = mix((.20, .35, .13), (.25, .41, .16), lawn_stripe * 0.55 + 0.2)
wild_grass = mix((.25, .34, .14), (.36, .40, .18), smoothstep(.35, .68, f1))
wild_grass = mix(wild_grass, (.21, .28, .12), smoothstep(.5, .75, f2) * .55)
ground_col = mix(wild_grass, park_grass, near_trk * 0.85)

w.paint_ground(ground_col, (.38, .36, .33), rock_at=(.72, 1.02), verge=(.30, .38, .22))

# Paved Paddock Apron between Grandstand Straight (z=-160) and Pit Lane (z=-76), x in [-235..245]
apron = smoothstep(250., 230., np.abs(X - 5.)) * smoothstep(-158., -144., Z) * smoothstep(-15., -35., Z)
paddock_col = mix((.27, .275, .285), (.31, .315, .325), smoothstep(.35, .65, f2))
w.color[:] = mix(w.color, paddock_col, apron)

# FIA Gravel Traps outside heavy braking zones
TRAP_CENTRES = [
    (715, -65, 62),    # Turn 1 Hairpin outer runoff
    (725, 325, 52),    # High-Speed Esses outer runoff
    (595, 575, 54),    # Ocean Straight entry runoff
    (-700, 560, 58),   # Cliffside Curve braking runoff
    (-625, -615, 54),  # North-West Ridge runoff
    (555, -515, 54),   # Post-Viaduct braking runoff
    (-600, -275, 56),  # Final Hairpin outer runoff
]
traps = np.zeros((N, N), np.float32)
for tx, tz, tr in TRAP_CENTRES:
    traps = np.maximum(traps, smoothstep(tr, tr - 16., np.hypot(X - tx, Z - tz)))
traps *= smoothstep(1.5, 3.2, E) * smoothstep(44., 30., E) * (1.0 - w.rock)
trap_col = mix((.72, .66, .54), (.65, .59, .48), 0.5 + 0.5 * np.sin((X * 0.6 - Z * 0.8) * 1.4))
w.color[:] = mix(w.color, trap_col, traps)
w.gravel[:] = np.clip(np.maximum(np.maximum(w.gravel * 0.35, traps * 0.95), apron), 0, 1)      # the paddock is dark hard ground, no grass

# Sandy beach along the southern shoreline
sandy = smoothstep(3.4, 2.2, H + 0.6 * (f2 - .5)) * (S_land < 110) * (E > 5.0) * (1.0 - w.rock)
sandy = np.maximum(sandy, (S_land <= 1.5).astype(np.float32))
sand_col = mix((.78, .69, .52), (.64, .55, .40), smoothstep(1.8, -0.5, H))
w.color[:] = mix(w.color, sand_col, sandy)
w.sand[:] = np.clip(sandy * (1.0 - traps), 0, 1)

w.surface[:] = np.where(apron > .5, SURF['asphalt'],
               np.where((traps > .45) | (w.rock > .6), SURF['gravel'],
               np.where(sandy > .5, SURF['sand'], SURF['grass'])))
w.surface[(E < 3.5) & (apron <= .5)] = SURF['gravel']

w.sea(0., deep=(.014, .15, .28), shallow=(.03, .40, .44), shader="island_water")

# ------------------------------------------------------------------ 5. Grandstands, Pit Complex & Occluders
RED, BLUE, GOLD, TEAL, WHITE, DARK, STEEL_ = (.70, .10, .09, 1.), (.10, .27, .62, 1.), (.86, .55, .09, 1.), (.07, .42, .36, 1.), (.84, .84, .82, 1.), (.09, .10, .12, 1.), (.30, .32, .35, 1.)
STANDS = []      # x, z, half length, half depth, yaw, colour, rows of seats. The front (-R) faces the track
def stand_at(a, b, frac, side, hx, col, rows=10, off=17., hz=8.5):
    """a stand beside the road a-b. side: 1 right, -1 left, seen from a to b"""
    e = w.edge(a, b); f = frac if e.a == a else 1 - frac; P, t, _ = w.net.at(e, np.array([f * e.L])); r = rgt(t[0]) * side * (1 if e.a == a else -1); q = P[0, [0, 2]] + r * (e.c['hw'] + off + hz)
    STANDS.append((q[0], q[1], hx, hz, np.arctan2(-r[0], r[1]), col, rows)); c, n = np.array([r[1], -r[0]]), r
    clear = min(float(samp(w.Dall.astype(np.float32), *(q + c * u * hx + n * v * hz)[:, None])[0]) for u in (-1, -.5, 0, .5, 1) for v in (-1, 0, 1)); print("stand %s-%s at %.0f %.0f, clear %.0f m" % (a, b, q[0], q[1], clear)); assert clear > 15, "a stand on a road"
for x_, hx_, c_ in ((-155., 72., RED), (0., 74., WHITE), (155., 72., BLUE)): STANDS.append((x_, -201., hx_, 11., np.pi, c_, 13))      # start and finish straight
stand_at("P1", "T2", .47, -1, 46., GOLD); stand_at("T8", "P0", .42, 1, 44., TEAL)
stand_at("T2", "T3", .52, -1, 34., RED); stand_at("T3", "T4", .52, -1, 48., BLUE); stand_at("T7", "T8", .50, -1, 44., GOLD)
stand_mask = np.zeros((N, N), np.float32)
for sx, sz, hx, hz, syaw, _, rows in STANDS:
    w.occluder(sx, sz, hx, hz, syaw, rows * .75 + 4.5)
    c_, s_ = np.cos(syaw), np.sin(syaw); lx = (X - sx) * c_ + (Z - sz) * s_; lz = -(X - sx) * s_ + (Z - sz) * c_
    stand_mask = np.maximum(stand_mask, (np.abs(lx) < hx + 10) & (lz > -hz - 26) & (lz < hz + 8))      # no trees in it, none in the view
w.occluder(5., -116., 156., 10.5, 0., 9.4)      # pit building and race control tower
w.occluder(-5., -116., 13., 11., 0., 24.)

w.light()

# Floodlight pools along the GP & Club circuits + Paddock for Night Grand Prix racing
lamp_pts = []
for e in w.net.edges:
    if e.cls in ("gp_main", "gp", "club", "pit"):
        S_l = np.arange(e.cut0 + 22., e.L - e.cut1 - 22., 46. if e.cls != "club" else 58.)
        if len(S_l):
            P_l, t_l, _ = w.net.at(e, S_l)
            r_l = rgt(t_l)
            lamp_pts.append(P_l[:, [0, 2]] + r_l * (e.c['hw'] * 0.15))
LP = np.vstack(lamp_pts)
w.lamp_pools(LP, radius=25., color=(.96, .92, .84), power=.68)
w.lamp_pools(LP, radius=13., color=(1.0, .96, .90), power=.85)
pad_lamps = np.array([(x, -138.) for x in range(-180, 200, 36)] + [(x, -56.) for x in range(-160, 180, 40)])
w.lamp_pools(pad_lamps, radius=24., color=(1.0, .90, .74), power=.75)
w.pool = np.minimum(w.pool, 1.15)

w.info.update(
    base_layers=[0, 1],
    boards="res://worlds/circuit/boards.png",
    strata=[[.42, .40, .38], [.32, .30, .29], [.48, .45, .41], [.35, .33, .31], [.52, .46, .40], [.38, .36, .34]],
    tint_rock=[.95, .93, .90],
    strata_h=4.0,
    verge_col=[.30, .38, .22],
    dirt_col=[.62, .54, .42],
    wet=0.45,
    dust=True,
    dust_floor=0.,
    shaders=dict(terrain="desert_terrain", road="circuit_road", struct="circuit_struct", cliff="desert_cliff", backdrop="desert_backdrop"),
)
w.info["tod"].update({
    "0": dict(e=.90, dust=[.00042, 42., .00007, 3.2], dust_col=[.66, .80, .91], dust_sun=[.91, .95, .97], fog=.00012, fogc=[.66, .80, .91], fill=[.73, .84, .88, .38]),
    "1": dict(sun=[1., .82, .55], e=1.12, gain=.80, scatter=.22, fog=.00020, fogc=[.85, .77, .68], fill=[.86, .81, .74, .50], dust=[.0011, 40., .00013, 7.], dust_col=[.73, .76, .81], dust_sun=[1., .84, .58], halo=.72, rays=.28),
    "2": dict(lamps=.65, sun=[1., .56, .32], e=.95, scatter=.25, fog=.00022, fogc=[.68, .52, .50], fill=[.70, .58, .64, .54], dust=[.0013, 40., .00016, 7.], dust_col=[.56, .48, .58], dust_sun=[1., .60, .36], halo=.72, rays=.20),
    "3": dict(dust=[.0012, 60., .00038, 7.], dust_col=[.70, .75, .79], dust_sun=[.75, .80, .82], fog=.00046, fogc=[.70, .75, .79]),
    "4": dict(amb=.52, e=.20, fog=.00055, fogc=[.08, .095, .14], dust=[.0014, 52., .00020, 8.], dust_col=[.12, .14, .20], dust_sun=[.16, .18, .24]),
})

# ------------------------------------------------------------------ 6. Stands, pit building, walls, boards, gantries
# Surfaces of worlds/shaders/circuit_struct_dust.gdshader (UV2.x)
CONCR, PANEL, SEATS, BOARD, GLASS = 6, 10, 11, 12, 13
ODYSSEY, APEX, HILL, PALM, GRANDPRIX, LONGWAY, TYRES, CONTROL = range(8)      # rows of circuit/boards.png
TEAMS = [(.62, .07, .07), (.05, .20, .50), (.88, .45, .06), (.05, .36, .30), (.78, .78, .77), (.10, .11, .14), (.12, .46, .66), (.50, .60, .10)]
UP = np.array([0., 1., 0.]); v3 = lambda q, y=0.: np.array([q[0], y, q[1]], float)
def face(m, c, right, up, col, kind=PANEL, uv=None, glow=0.):
    """one-sided rectangle, centre c, half vectors as seen by somebody in front of it. uv: (u0, v0, u1, v1) from the top left, else metres"""
    c, right, up = [np.asarray(q, float) for q in (c, right, up)]
    if uv is None: uv = (0, 2 * np.linalg.norm(up), 2 * np.linalg.norm(right), 0)
    m.quad(c - right + up, c + right + up, c + right - up, c - right - up, ((uv[0], uv[1]), (uv[2], uv[1]), (uv[2], uv[3]), (uv[0], uv[3])), tuple(col)[:3] + (1.,), (kind, glow))
def board(m, c, right, up, word, col, glow=0.): face(m, c, right, up, col, BOARD, (0., word + .02, 1., word + .98), glow)
def block(ms, c, ax, ay, az, col, kind=PANEL, bottom=False):
    for m in ms: m.box(c, ax, ay, az, tuple(col)[:3] + (1.,), uvs=1., bottom=bottom, uv2=(kind, 0))

def build_grandstand(cx, cz, hx, hz, yaw, col, rows):
    """rows of seats with people, side walls, a light roof on columns at the back, boards along the front"""
    c, s = np.cos(yaw), np.sin(yaw); T = np.array([c, 0., s]); R = np.array([-s, 0., c]); rt = -T      # rt: to the right for somebody looking at the stand
    g = [float(w.ground(cx + T[0] * u * hx + R[0] * v * hz, cz + T[2] * u * hx + R[2] * v * hz)) for u in (-1, 0, 1) for v in (-1, 0, 1)]
    o = np.array([cx, max(g), cz]); low = max(g) - min(g) + 1.; near, far = MB(), MB(); RISE = .75; dep = (2 * hz - 4.) / rows; f0 = -hz + 1.2; y0 = 1.7; top = y0 + rows * RISE; roof = top + 3.2
    nb = max(int(round(2 * hx / 18.)), 2); bw = 2 * hx / nb; alt = tuple(np.array(col[:3]) * .45 + np.array([.80, .80, .78]) * .55)
    for b in range(nb):
        m_ = -hx + (b + .5) * bw; hb = bw / 2 - .7; tint = col if b % 2 == 0 else alt; q = o + rt * m_
        for i in range(rows):
            z = f0 + i * dep; face(near, q + R * z + UP * (y0 + (i + .5) * RISE), rt * hb, UP * RISE / 2, tint, SEATS, (b * 40., i + 1., b * 40. + 2 * hb, i))
            face(near, q + R * (z + dep / 2) + UP * (y0 + (i + 1) * RISE), rt * hb, R * dep / 2, (.40, .40, .40), CONCR)
        slope = R * dep * rows / 2 + UP * RISE * rows / 2; face(far, q + R * (f0 + dep * rows / 2) + UP * (y0 + RISE * rows / 2), rt * hb, slope, tint, SEATS, (b * 40., rows, b * 40. + 2 * hb, 0.))
        for m in (near, far): board(m, o + rt * m_ - R * (hz + .02) + UP * .95, rt * (hb - .2), UP * .62, (ODYSSEY, APEX, GRANDPRIX, PALM, HILL)[b % 5], col if b % 2 else (.93, .93, .91))
    for m in (near, far):
        for b in range(nb + 1):      # stairs between the blocks, a little under the seats
            x = np.clip(-hx + b * bw, -hx + .35, hx - .35); face(m, o + rt * x + R * (f0 + dep * rows / 2 + .12) + UP * (y0 + RISE * rows / 2 + .02), rt * .7, R * dep * rows / 2 + UP * RISE * rows / 2, (.62, .61, .59), CONCR)
        face(m, o - R * hz + UP * (y0 - low) / 2, rt * hx, UP * (y0 + low) / 2, (.55, .55, .54), CONCR); face(m, o - R * (hz - .6) + UP * y0, rt * hx, R * .62, (.60, .60, .58), CONCR)
        zb = f0 + dep * rows + .9
        for sd in (-1, 1):      # side walls follow the rake
            P = [o + rt * sd * hx + R * z + UP * y for z, y in ((-hz, -low), (-hz, y0 + .3), (zb, top + .6), (zb, -low))]; UVs = [(z, -y) for z, y in ((0, -low), (0, y0), (2 * hz, top), (2 * hz, -low))]
            n_ = np.cross(P[3] - P[0], P[1] - P[0]); k = [0, 1, 2, 3] if n_ @ (rt * sd) > 0 else [3, 2, 1, 0]; m.quad(*[P[j] for j in k], tuple(UVs[j] for j in k), tuple(np.array(col[:3]) * .85) + (1.,), (PANEL, 0))
            m.quad(*[P[j] - rt * sd * .02 for j in k[::-1]], tuple(UVs[j] for j in k[::-1]), (.5, .5, .5, 1.), (PANEL, 0))
        face(m, o + R * zb + UP * (roof - low) / 2, -rt * hx, UP * (roof + low) / 2, (.80, .80, .78), PANEL); face(m, o + R * (zb - .05) + UP * (top + roof) / 2, rt * hx, UP * (roof - top) / 2, (.30, .31, .33), PANEL)
        zc = (zb - hz * .75) / 2; rl = (zb + hz * .75) / 2 + .8; m.box(o + R * zc + UP * (roof + .55), rt * (hx + .8), UP * .16 + R * .012, R * rl - UP * .75, (.88, .88, .87, 1.), uvs=1., bottom=True, uv2=(PANEL, 0))
        face(m, o + R * (zc - rl - .02) + UP * (roof + 1.3), rt * (hx + .8), UP * .5, col, PANEL)
        for k in range(max(int(hx / 22), 1)): u = (k + .5) / max(int(hx / 22), 1) * 2 - 1; board(m, o + rt * u * hx + R * (zc - rl - .06) + UP * (roof + 1.3), rt * 4., UP * .46, GRANDPRIX if k % 2 else ODYSSEY, col)
    for x in np.linspace(-hx + .6, hx - .6, nb + 1):
        z0 = f0 + dep * rows * .62; block((near,), o + rt * x + R * z0 + UP * (roof + y0 + RISE * rows * .62) / 2, rt * .12, UP * (roof - y0 - RISE * rows * .62 + .6) / 2, R * .12, STEEL_)
        block((near,), o + rt * x + R * zc + UP * (roof + .25), rt * .10, UP * .22, R * (rl - .5) - UP * .70, STEEL_)
    w.static('struct', near, (cx, cz), far); sol = MB(); sol.box(o + UP * (top - low) / 2, T * hx, UP * (top + low) / 2, R * hz, WHITE); w.solid(sol)
for q_ in STANDS: build_grandstand(*q_)

def gantry(c, t, half, words, lights=False, col=DARK, solid=True):
    """steel frame across the road at c (ground), t: driving direction, half: middle of the road to a leg"""
    T = v3(t); r = rgt(np.asarray(t)); Rr = v3(r); near, glow = MB(), MB(); lo, hi = 6.2, 8.4; sol = MB()
    for sd in (-1, 1):
        p = c + Rr * sd * half; y = float(w.ground(p[0], p[2])) - c[1] - .6
        for u in (-.8, .8): block((near,), p + T * u + UP * (y + hi) / 2, T * .13, UP * (hi - y) / 2, Rr * .13, STEEL_)
        for k in range(4): block((near,), p + UP * (1.2 + k * 1.7), T * .8, UP * .07, Rr * .07, STEEL_)
        block((near,), p + UP * (y + .8) / 2, T * 1.2, UP * (.8 - y) / 2, Rr * .5, col); sol.box(p + UP * 3.5, T * 1., UP * 4.4, Rr * .45, WHITE)
    block((near,), c + UP * (lo + hi) / 2, T * .85, UP * (hi - lo) / 2, Rr * (half + .5), col, bottom=True)
    n = len(words); bw = 2 * (half - .2) / n
    for d in (-1, 1):
        for k, (wd, cl) in enumerate(words): x = -half + .2 + (k + .5) * bw; board(near, c + T * d * .88 + Rr * (-d) * x + UP * (lo + hi) / 2, Rr * (-d) * (bw / 2 - .06), UP * (hi - lo) / 2 * .90, wd, cl)
    if lights:      # five pairs of red lamps, for those who start
        for k in range(5):
            x = (k - 2) * 1.5; block((near,), c - T * .7 + Rr * x + UP * (lo - .62), T * .16, UP * .58, Rr * .42, DARK)
            for y in (-.34, -.90): glow.box(c - T * .88 + Rr * x + UP * (lo + y), T * .04, UP * .19, Rr * .19, (.95, .10, .07, .15))
        w.static('prop', glow, c[[0, 2]], glow)
    w.static('struct', near, c[[0, 2]], near); w.solid(sol)
def gantry_on(a, b, frac, words, col=DARK):
    e = w.edge(a, b); P, t, _ = w.net.at(e, np.array([(frac if e.a == a else 1 - frac) * e.L])); gantry(P[0], t[0] * (1 if e.a == a else -1), e.c['hw'] + 5.4, words, col=col)
START_X = 10.      # 330 m from P0: START_S in worlds/shaders/road.gdshaderinc and `line` in game/worlds.gd belong to it
gantry(np.array([START_X, 27.5, -160.]), (1., 0.), 13.6, [(APEX, RED), (GRANDPRIX, (.93, .93, .91)), (ODYSSEY, RED)], lights=True)
gantry_on("T3", "T4", .30, [(PALM, BLUE), (ODYSSEY, (.93, .93, .91))]); gantry_on("T7", "T8", .22, [(TYRES, GOLD), (HILL, DARK)])

def build_pit_complex():
    """garages with a glass storey and a guest terrace between the straight (z = -160) and the pit lane (z = -76), the tower, the pit wall, lorries"""
    y0 = float(w.ground(5., -116.)); X_ = np.array([1., 0., 0.]); Z_ = np.array([0., 0., 1.]); H0, H1, H2 = 4.7, 5.7, 8.6; D_ = 10.; white = (.88, .88, .86); BAY = 13.
    for part in range(3):
        near, far = MB(), MB(); two = (near, far); x0 = -151. + part * 104.; ctr = np.array([x0 + 52., y0, -116.])
        block(two, ctr + UP * H2 / 2, X_ * 52., UP * H2 / 2, Z_ * (D_ - .1), white); block(two, ctr + UP * (H2 + .25), X_ * 52.2, UP * .25, Z_ * (D_ + 1.6), white, bottom=True)
        for i in range(8):
            t = TEAMS[(part * 8 + i) // 2 % 8]; x = x0 + (i + .5) * BAY; p = np.array([x, y0, -116.]); wd = (part * 8 + i) // 2 % 7
            for d in (1, -1):      # +1: garage doors on the pit lane, -1: the side seen from the straight
                rt = X_ * d; f = p + Z_ * d * D_
                for m in two: board(m, f + Z_ * d * .06 + UP * (H0 + H1) / 2, rt * (BAY / 2 - .1), UP * .48, wd, t); face(m, f + Z_ * d * .02 + UP * (H1 + H2) / 2, rt * BAY / 2, UP * (H2 - H1) / 2, (.20, .30, .38), GLASS, (i * 13., 2.9, i * 13. + 13., 0.))
                if d > 0:
                    for m in two: face(m, f + Z_ * .02 + UP * 1.95, rt * 5.1, UP * 1.95, (.07, .075, .085))
                    face(near, f + Z_ * .04 + UP * 3.66, rt * 4.6, UP * .10, (1., .97, .90), PANEL, None, .8); face(near, f + Z_ * .04 + UP * 1.0, rt * 3.4, UP * .85, tuple(np.array(t) * .55)); face(near, f + Z_ * .05 + UP * 2.4, rt * 1.9, UP * .24, t, BOARD, (0., wd + .02, 1., wd + .98))
                    block((near,), f + rt * (BAY / 2 - .7) + UP * H0 / 2 + Z_ * .2, X_ * .65, UP * H0 / 2, Z_ * .22, white); block((near,), f - rt * (BAY / 2 - .7) + UP * H0 / 2 + Z_ * .2, X_ * .65, UP * H0 / 2, Z_ * .22, t)
                else:
                    for m in two: face(m, f - Z_ * .02 + UP * .9, rt * BAY / 2, UP * .9, t); face(m, f - Z_ * .02 + UP * 3.1, rt * (BAY / 2 - .8), UP * .8, (.18, .26, .33), GLASS, (0., 1.6, 11.4, 0.))
            if not (part == 1 and 2 < i < 6):      # guests on the roof terrace, looking at the track
                for m in two:
                    for k in range(2): face(m, p + Z_ * (-D_ + .3 + k * 1.1) + UP * (H2 + .5 + .4 + k * .5), -X_ * (BAY / 2 - .6), UP * .42, white, SEATS, (i * 20. + part, k * 3. + 1., i * 20. + part + 11.8, k * 3.))
                block((near,), p + Z_ * 1.5 + UP * (H2 + 3.3), X_ * (BAY / 2 - .2), UP * .10, Z_ * 7., white if i % 2 else t, bottom=True)
                for u in (-5.9, 5.9): block((near,), p + X_ * u + Z_ * -5.2 + UP * (H2 + 1.9), X_ * .06, UP * 1.4, Z_ * .06, STEEL_)
            face(near, p + Z_ * (-D_ - 1.55) + UP * (H2 + 1.0), -X_ * BAY / 2, UP * .04, STEEL_[:3])
        w.static('struct', near, (ctr[0], -116.), far)
    near = MB(); two = (near,); c = np.array([-5., y0, -116.])      # race control
    block(two, c + UP * 9.2, X_ * 9., UP * 9.2, Z_ * 8., white); block(two, c + UP * 18.6, X_ * 13.4, UP * .35, Z_ * 11.4, white, bottom=True); block(two, c + UP * 23.6, X_ * 13.8, UP * .4, Z_ * 11.8, RED, bottom=True); block(two, c + UP * 21., X_ * 12.4, UP * 2.3, Z_ * 10.4, DARK)
    for d in (1, -1):
        face(near, c + Z_ * d * 10.44 + UP * 21.05, X_ * d * 12.4, UP * 2.2, (.18, .28, .36), GLASS, (0., 4.4, 24.8, 0.)); face(near, c + X_ * d * 12.44 + UP * 21.05, -Z_ * d * 10.4, UP * 2.2, (.18, .28, .36), GLASS, (0., 4.4, 20.8, 0.))
        board(near, c + Z_ * d * 8.05 + UP * 16.6, X_ * d * 8.6, UP * 1.1, CONTROL, RED)
        for u in (-1, 0, 1): face(near, c + Z_ * d * 8.04 + X_ * u * 5.6 + UP * 12., X_ * d * 1.5, UP * 2.9, (.18, .28, .36), GLASS, (0., 5.8, 3., 0.))
    block(two, c + UP * 26.5, X_ * .1, UP * 3., Z_ * .1, STEEL_); w.static('struct', near, (-5., -116.), near)
    sol = MB(); sol.box((5., y0 + 4.4, -116.), X_ * 156., UP * 4.6, Z_ * 10., WHITE)
    # walls of the straight: pit side and in front of the stands, boards on them, wire fence above
    for z, d, xa, xb in ((-146.2, -1, -180., 190.), (-174.2, 1, -240., 240.)):
        n = int((xb - xa) / 40.)
        for k in range(n):
            a_, b_ = xa + (xb - xa) * k / n, xa + (xb - xa) * (k + 1) / n; m, fe = MB(), MB(); q = np.array([(a_ + b_) / 2, float(w.ground((a_ + b_) / 2, z)), z]); h = (b_ - a_) / 2; j = int(round(2 * h / 8.))
            block((m,), q + UP * .35, X_ * h, UP * .85, Z_ * .22, (.80, .80, .79), CONCR)
            for i in range(j): u = -h + (i + .5) * 2 * h / j; tone = [RED, (.93, .93, .91), BLUE, (.93, .93, .91)][(k * j + i) // 3 % 4]; board(m, q + X_ * u + Z_ * d * .24 + UP * .62, X_ * d * (h / j - .02), UP * .50, ((k * j + i) // 3 * 3 + z.__int__()) % 7, tone)
            for i in range(10): block((m,), q + X_ * (-h + i * h / 5.) + UP * 2.5, X_ * .04, UP * 1.4, Z_ * .04, STEEL_)
            fe.quad(*[q + X_ * u * h + UP * y for u, y in ((-1, 3.85), (1, 3.85), (1, 1.2), (-1, 1.2))], ((a_, 2.65), (b_, 2.65), (b_, 0), (a_, 0)), (.50, .52, .55, 1.)); w.static('struct', m, (q[0], z), m); w.static('fence', fe, (q[0], z), fe); sol.box(q + UP * 1.6, X_ * h, UP * 2.2, Z_ * .24, WHITE)
    # team lorries on the paddock behind the pit lane
    m = MB()
    for k, x in enumerate(np.r_[np.arange(-150., -20., 21.), np.arange(38., 160., 21.)]):
        t = TEAMS[k % 8]; q = np.array([x, float(w.ground(x, -46.)), -46.]); block((m,), q + UP * 2.35, X_ * 6.8, UP * 1.55, Z_ * 1.25, t); block((m,), q + UP * .55, X_ * 6.2, UP * .3, Z_ * 1.0, DARK); block((m,), q + X_ * 8.3 + UP * 1.75, X_ * 1.1, UP * 1.35, Z_ * 1.2, white)
        for d in (1, -1): board(m, q + Z_ * d * 1.27 + UP * 2.6, X_ * d * 5.6, UP * .75, k % 7, t); face(m, q + X_ * 8.4 + Z_ * d * 1.215 + UP * 2.3, X_ * d * .7, UP * .45, (.12, .15, .19))
        for u in (-4.8, -3.6, 4.4, 8.4): block((m,), q + X_ * u + UP * .48, X_ * .45, UP * .48, Z_ * 1.22, (.04, .04, .045))
        sol.box(q + UP * 1.9, X_ * 8.4, UP * 1.9, Z_ * 1.25, WHITE)
    w.static('struct', m, (5., -46.), m); w.solid(sol)
build_pit_complex()

def side_boards():
    """runs of lettered boards beside the track, wherever there is room"""
    n_run = 0; tri = 0
    for a, b in (("P1", "T2"), ("T2", "T3"), ("T3", "T4"), ("T4", "T5"), ("T5", "T6"), ("T6", "N0"), ("N0", "T7"), ("T7", "T8"), ("T8", "P0")):
        e = w.edge(a, b); at = np.arange(e.cut0 + 70., e.L - e.cut1 - 60., 95.)
        for j, s0 in enumerate(at):
            sd = 1 if j % 3 == 1 else -1; m, sol = MB(), MB(); word = (j + n_run) % 7; tone = [RED, (.93, .93, .91), BLUE, GOLD, (.93, .93, .91), TEAL][(j + n_run) % 6]
            P, t, _ = w.net.at(e, s0 + np.arange(5) * 6.1); r = rgt(t) * sd; q = P[:, [0, 2]] + r * (e.c['hw'] + 9.6); y = w.ground(q[:, 0], q[:, 1])
            if np.abs(y - P[:, 1]).max() > 2.2 or samp(w.Dall.astype(np.float32), q[:, 0], q[:, 1]).min() < e.c['hw'] + 8.6 or samp(stand_mask, q[:, 0], q[:, 1]).max() > .5: continue
            for i in range(5):
                T = v3(t[i]); R = v3(r[i]); c = v3(q[i], y[i] + .72)      # seen from the track: the viewer looks along R
                for d in (-1, 1): rr = np.cross(UP, R * d); board(m, c + R * d * .05, rr * 3.02, UP * .52, word, tone) if d < 0 else face(m, c + R * .05, rr * 3.02, UP * .52, (.35, .36, .38))
                for u in (-2., 2.): block((m,), c + T * u + R * .12 - UP * .45, T * .05, UP * .62, R * .05, STEEL_)
                sol.box(c - UP * .3, T * 3.02, UP * .85, R * .10, WHITE)
            w.static('struct', m, q[2], m); w.solid(sol); n_run += 1; tri += m.k // 2
    print("side boards: %d runs, %d triangles" % (n_run, tri))
side_boards()

# ------------------------------------------------------------------ 7. Instanced Trackside Props, Floodlights, Trees & Cover
def floodlight_mast():
    m, f = MB(), MB()
    pole_c = (.30, .32, .35, 1.)
    head_c = (.20, .22, .24, 1.)
    lamp_c = (1.0, .95, .86, .12)
    m.tube([(0, -.5, 0), (0, 12.5, 0), (0, 13.8, 1.4)], [.20, .13, .10], 6, pole_c)
    m.box((0, 13.85, 1.75), (.95, 0, 0), (0, .22, -.12), (0, .12, .45), head_c)
    m.box((0, 13.70, 1.78), (.86, 0, 0), (0, .06, -.04), (0, .04, .38), lamp_c)
    f.box((0, 6.8, 0), (.15, 0, 0), (0, 7.0, 0), (0, 0, .15), pole_c)
    f.box((0, 13.75, 1.7), (.95, 0, 0), (0, .22, 0), (0, 0, .45), lamp_c)
    return [m, f]

def brake_board(col_bg, stripe_n):
    m = MB()
    for sx in (-.42, .42):
        m.box((sx, .55, 0), (.03, 0, 0), (0, .65, 0), (0, 0, .03), (.55, .56, .58, 1.))
    m.box((0, 1.05, 0), (.62, 0, 0), (0, .36, 0), (0, 0, .035), col_bg)
    for k in range(stripe_n):
        ox = (k - (stripe_n - 1) * 0.5) * 0.32
        m.box((ox, 1.05, .04), (.08, 0, 0), (0, .24, 0), (0, 0, .008), (.94, .94, .92, .65))
        m.box((ox, 1.05, -.04), (.08, 0, 0), (0, .24, 0), (0, 0, .008), (.94, .94, .92, .65))
    return [m]

def tire_stack():
    m, f = MB(), MB()
    red = (.78, .11, .09, 1.)
    wht = (.90, .89, .86, 1.)
    blk = (.12, .12, .13, 1.)
    for k, ox in enumerate((-1.05, -.35, .35, 1.05)):
        c = red if k % 2 == 0 else wht
        m.tube([(ox, -.15, 0), (ox, .92, 0)], [.34, .34], 8, c)
        m.box((ox, .94, 0), (.28, 0, 0), (0, .04, 0), (0, 0, .28), blk)
    f.box((0, .45, 0), (1.40, 0, 0), (0, .50, 0), (0, 0, .32), red)
    return [m, f]

w.kind("flood", floodlight_mast(), ranges=((110, 320), (170, 480), (240, 680)), collider=[("cyl", (0, 3.0, 0), .22, 6.0)], params=dict(gloss=.25))
w.kind("tires", tire_stack(), ranges=((95, 220), (150, 340), (220, 480)), collider=[("box", (0, .5, 0), (1.4, .5, .35))], params=dict(gloss=.2, rough=.75))
w.kind("chevron", chevron(), ranges=((110,), (180,), (260,)), collider=[("cyl", (0, .9, 0), .06, 1.8)])
for nb in (1, 2, 3):
    w.kind("brake%d" % nb, brake_board((.10, .12, .15, 1.), nb), ranges=((110,), (180,), (260,)), shadow=False)

KN = "res://worlds/kit_nature/mesh/"
for nm, rg in (("oak", ((0, 36, 700), (22, 66, 1100), (34, 86, 1500))), ("tree_broad", ((0, 36, 700), (22, 64, 1100), (32, 84, 1500)))):
    w.kind(nm, [KN + nm + q for q in ("_0.res", "_1.res", "_imp.res")], mat="keep", colors=True, ranges=rg, collider=[("cyl", (0, 1.6, 0), .24, 3.2)], density=(.45, .85, 1.))

V = "res://world/gen/veg.res:"
RK = dict(tex="rocks", tex_n="rocks_n", params=dict(tint=[.90, .88, .84], sat=.25, gain=1.4))
for i, (hx, hy, hz) in ((0, (1.1, .40, .52)), (1, (1.12, .92, 1.1))):
    w.kind("boulder%d" % i, [V + "rock%d_0" % i, V + "rock%d_1" % i], mat="rock", ranges=((0, 75), (45, 180), (70, 300)), collider=[("box", (0, hy * .8, 0), (hx * .8, hy * .8, hz * .8))], **RK)
w.kind("shrub", [V + "shrub_0"], mat="leaf", ranges=((65,), (120,), (180,)), tex="ground_veg", params=dict(tint=[.95, 1.05, .82], sat=.4, cols=[0, 1, 3, 1], ucell=.25, cut=.4), shadow=False, density=(.45, .85, 1.))

# Outer floodlights (-1 = left/outer side of clockwise GP circuit, set well back behind FIA run-off!)
w.along("flood", classes=("gp_main", "gp"), step=54., off=11.5, side=-1, yaw=-np.pi * 0.5, clear=28.)
w.along("flood", classes=("club",), step=68., off=5.2, side=1, yaw=np.pi * 0.5, clear=24.)
w.along("chevron", classes=("gp",), step=26., off=5.8, bend=125., clear=32.)
w.along("tires", classes=("gp",), step=2.85, off=7.8, bend=105., clear=36.)

# 150 / 100 / 50 m brake marker boards on the outer (-1 = left for clockwise right-handers, +1 = right for left-handers)
for a_nd, b_nd, sd in (("P0", "P1", -1), ("T3", "T4", -1), ("N0", "T7", -1), ("T7", "T8", 1)):
    ed = w.edge(a_nd, b_nd)
    fw = ed.a == a_nd
    for nb, dist_m in ((1, 50.), (2, 100.), (3, 150.)):
        s_at = (ed.L - ed.cut1 - dist_m) if fw else (ed.cut0 + dist_m)
        if ed.cut0 + 20. < s_at < ed.L - ed.cut1 - 20.:
            P_b, t_b, _ = w.net.at(ed, np.array([s_at]))
            d_f = t_b[0] * (1. if fw else -1.)
            q_b = P_b[0, [0, 2]] + rgt(d_f) * sd * (ed.c['hw'] + 2.6)
            w.put("brake%d" % nb, q_b[0], q_b[1], np.arctan2(-d_f[0], -d_f[1]), sink=.04)

free = (1.0 - apron) * (1.0 - traps) * (1.0 - sandy) * (1.0 - w.rock) * (1.0 - w.cliff_zone) * (S_land > 35.) * (1.0 - stand_mask)
groves = smoothstep(.38, .66, f1) * smoothstep(38., 72., D)
w.scatter("oak", free * (.10 + .34 * groves), step=14., road=32., slope_max=.8, sizes=(.75, 1.25), tilt=.1, sink=.12)
w.scatter("tree_broad", free * (.06 + .24 * groves), step=16., road=34., slope_max=.8, sizes=(.8, 1.45), tilt=.1, sink=.12)
w.scatter("shrub", free * (.12 + .35 * smoothstep(.45, .75, f2)) * smoothstep(22., 48., D), step=9., road=20., slope_max=.7, sizes=(.45, 1.0), sink=.05)
near_cliff = np.clip(blur2(w.cliff_zone.astype(np.float32), 5.) * 2.5, 0, 1) * (1.0 - w.cliff_zone) + (S_land > -4) * (S_land < 18) * .35
w.scatter("boulder1", .18 * near_cliff, step=11., road=18., slope_max=1.2, sizes=(.5, 2.6), power=2.0, sink=.22)
w.scatter("boulder0", .22 * near_cliff, step=9., road=14., slope_max=1.2, sizes=(.4, 1.6), power=1.8, sink=.12)

w.cover[:] = np.clip((.35 + .55 * smoothstep(.35, .7, f2)) * free * smoothstep(8., 18., E), 0, 1)
w.ground_cover("tufts", V + "grass_1", range=(0, 28, 42), per_m2=.32, cells=(2, 3), tex="ground_veg", tint=(.88, 1.02, .76), scale=(.22, .48), wind=.6)

w.structures()
w.rails(drop=3.8, classes=("gp", "club"))

# ------------------------------------------------------------------ racing line and kerbs, painted by the road shader
def racing_line():
    """the flattest way round inside the edges. Goes into the vertex colours of the loop: b = its place across the road, a (up to .5) = how much the road bends"""
    names = ["P0", "P1", "T2", "T3", "T4", "T5", "T6", "N0", "T7", "T8"]; pts = []; own = []
    for i, a in enumerate(names):
        e = w.edge(a, names[(i + 1) % len(names)]); S_ = np.linspace(0, e.L, int(e.L / 5.) + 1)[:-1] + 2.; S_ = S_ if e.a == a else e.L - S_; P, t, _ = w.net.at(e, S_); sg = 1 if e.a == a else -1; pts.append(np.c_[P[:, [0, 2]], rgt(t) * sg, np.full(len(S_), e.c['hw'] - 1.5)]); own += [(e, q, sg) for q in S_]
    A = np.vstack(pts); d = np.zeros(len(A)); Q = lambda q: A[:, :2] + A[:, 2:4] * q[:, None]
    for st in (24, 12, 6, 3, 1):      # coarse steps first, or long bends never settle
        for _ in range(500): q = Q(d); mid = (np.roll(q, st, 0) + np.roll(q, -st, 0)) / 2; d = np.clip(d + .5 * ((mid - q) * A[:, 2:4]).sum(1), -A[:, 4], A[:, 4])
    d = gauss_closed(d, 3.); o = {}
    for (e, q, sg), v in zip(own, d): o.setdefault(e.id, []).append((q, v * sg))
    return {k: np.array(sorted(v)).T for k, v in o.items()}
LINE = racing_line(); _attrs = w.net.attrs
def attrs(e, S_, LT):
    uv, uv2, c = _attrs(e, S_, LT); c = np.array(c); on = e.c['edge'] and e.c['surface'] == 0; q = np.zeros(len(S_))
    if e.id in LINE and e in w.net.edges: q = np.interp(S_, *LINE[e.id])
    g = np.arange(0., e.L + 4., 4.); k = np.convolve(np.pad(np.interp(g, e.s, np.abs(e.k)), 4, mode='edge'), np.ones(9) / 9, 'valid')
    if on: c[..., 2] = (.5 + q / (2 * e.c['hw']))[:, None]; c[..., 3] = np.where(c[..., 3] > .9, 1., .5 * smoothstep(.0022, .0042, np.interp(S_, g, k))[:, None])
    return uv, uv2, c
w.net.attrs = attrs

# ------------------------------------------------------------------ 8. 8 Quick-Travel Landmarks, Backdrop & Bake Output
w.place_on("Starting Grid", "P0", "P1", .42)
w.place_on("Pit Lane", "P0", "PIT", .70)
w.place_on("Turn 1 Hairpin", "P1", "T2", .48)
w.place_on("High-Speed Esses", "T2", "T3", .48)
w.place_on("Ocean Straight", "T3", "T4", .50)
w.place_on("Ravine Viaduct", "N0", "T7", .52)
w.place_on("Stadium Chicane", "T7", "T8", .48)
w.place_on("Infield Club Loop", "INF1", "T5", .45)

def back(x, z):
    xc, zc = np.clip(x, -1536, 1536), np.clip(z, -1536, 1536)
    r = np.maximum(np.abs(x), np.abs(z))
    h = base(xc, zc) + 28.0 * smoothstep(-850, -1400, z)
    mtn = smoothstep(2000, 6500, r) * 220.0 * smoothstep(.42, .62, fbm(x / 1500., z / 1500., 3, 90) * .5 + .5)
    sea_mask = smoothstep(420, 920, z) * smoothstep(1450, 700, np.abs(x))
    return np.where(sea_mask > .55, -35.0, (h + mtn) * (1.0 - sea_mask) - 35.0 * sea_mask)

w.backdrop(back, lambda x, z, y, ny: mix((.24, .32, .16), (.38, .36, .33), smoothstep(.92, .74, ny)), rings=13)
w.coarse = (240., 4)
w.preview(os.path.join(sys.argv[1] if len(sys.argv) > 1 else RAW, "circuit_map.png"))
w.write(["P0", "P1", "T2", "T3", "T4", "T5", "T6", "N0", "T7", "T8"], spawn=310.)
