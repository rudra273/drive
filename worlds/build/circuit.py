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
w.road_class("pit", hw=4.2, walk=0., sh=1.6, r=9., grade=.06, l=36., vd=16., bmax=.0, surface=0, centre='white', edge=0, lanes=1, look=0, rank=2)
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
apron = smoothstep(250., 230., np.abs(X - 5.)) * smoothstep(-158., -144., Z) * smoothstep(-15., -35., Z) * (E > 1.2)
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
w.gravel[:] = np.clip(np.maximum(w.gravel * 0.35, traps * 0.95), 0, 1)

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
# Note on build_grandstand orientation: -R faces the track!
# At yaw=pi: T=(-1,0,0), R=(0,0,-1), so -R = (0,0,+1) (+Z, looking south onto Grandstand Straight at z=-160!)
STANDS = [
    (-155., -202., 74., 11., np.pi, 13.5, (.78, .14, .12, 1.)),     # Main Straight West Grandstand (Crimson canopy, faces +Z)
    (155., -202., 78., 11., np.pi, 13.5, (.12, .32, .68, 1.)),      # Main Straight East Grandstand (Cobalt canopy, faces +Z)
    (748., -20., 48., 11., -np.pi * 0.48, 12.5, (.84, .56, .10, 1.)), # Turn 1 Stadium Grandstand (Papaya Gold, faces -X onto hairpin)
    (-632., -275., 46., 10., np.pi * 0.50, 12.0, (.10, .48, .38, 1.)), # Final Hairpin Grandstand (Emerald Teal, faces +X onto hairpin)
]
for sx, sz, hx, hz, syaw, sh, _ in STANDS:
    w.occluder(sx, sz, hx, hz, syaw, sh)
# Pit Garages building (x=-155..165, z=-116) + Race Control Tower (x=0, z=-116)
w.occluder(5., -116., 160., 10.5, 0., 8.8)
w.occluder(-5., -116., 15., 11.5, 0., 22.0)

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
    strata=[[.42, .40, .38], [.32, .30, .29], [.48, .45, .41], [.35, .33, .31], [.52, .46, .40], [.38, .36, .34]],
    tint_rock=[.95, .93, .90],
    strata_h=4.0,
    verge_col=[.30, .38, .22],
    dirt_col=[.62, .54, .42],
    wet=0.45,
    dust=True,
    dust_floor=0.,
    shaders=dict(terrain="desert_terrain", road="circuit_road", cliff="desert_cliff", backdrop="desert_backdrop"),
)
w.info["tod"].update({
    "0": dict(e=.90, dust=[.00042, 42., .00007, 3.2], dust_col=[.66, .80, .91], dust_sun=[.91, .95, .97], fog=.00012, fogc=[.66, .80, .91], fill=[.73, .84, .88, .38]),
    "1": dict(sun=[1., .82, .55], e=1.12, gain=.80, scatter=.22, fog=.00020, fogc=[.85, .77, .68], fill=[.86, .81, .74, .50], dust=[.0011, 40., .00013, 7.], dust_col=[.73, .76, .81], dust_sun=[1., .84, .58], halo=.72, rays=.28),
    "2": dict(lamps=.65, sun=[1., .56, .32], e=.95, scatter=.25, fog=.00022, fogc=[.68, .52, .50], fill=[.70, .58, .64, .54], dust=[.0013, 40., .00016, 7.], dust_col=[.56, .48, .58], dust_sun=[1., .60, .36], halo=.72, rays=.20),
    "3": dict(dust=[.0012, 60., .00038, 7.], dust_col=[.70, .75, .79], dust_sun=[.75, .80, .82], fog=.00046, fogc=[.70, .75, .79]),
    "4": dict(amb=.52, e=.20, fog=.00055, fogc=[.08, .095, .14], dust=[.0014, 52., .00020, 8.], dust_col=[.12, .14, .20], dust_sun=[.16, .18, .24]),
})

# ------------------------------------------------------------------ 6. Motorsport Architecture (Grandstands, Pit Building, Start Gantry)
def build_grandstand(cx, cz, hx, hz, yaw, canopy_col):
    """Tiered stadium grandstand (-R faces the track)."""
    c, s = np.cos(yaw), np.sin(yaw)
    T = np.array([c, 0., s])
    R = np.array([-s, 0., c])
    y0 = float(w.ground(cx, cz))
    ctr = np.array([cx, y0, cz])
    near, far = MB(), MB()
    conc_dk = (.52, .51, .49, 1.)
    conc_lt = (.74, .73, .70, 1.)
    steel = (.24, .25, .27, 1.)
    for mb in (near, far):
        mb.box(ctr + [0, 1.4, 0], T * hx, (0, 2.2, 0), R * hz, conc_dk, uvs=1., uv2=(6, 0))
        mb.box(ctr + R * (hz - 1.4) + [0, 6.2, 0], T * hx, (0, 5.8, 0), R * 1.4, conc_lt, uvs=1., uv2=(6, 0))
    for tier in range(5):
        ty = 2.6 + tier * 1.35
        tz = -hz + 2.2 + tier * 1.9
        scol = canopy_col if tier % 2 == 0 else (.86, .86, .84, 1.)
        near.box(ctr + R * tz + [0, ty, 0], T * (hx - .8), (0, .72, 0), R * 1.05, scol, uvs=1., uv2=(6, 0))
    far.box(ctr + [0, 5.5, 0], T * (hx - .8), (0, 2.6, 0), R * (hz - 1.8), canopy_col, uvs=1., uv2=(6, 0))
    for mb in (near, far):
        mb.box(ctr - R * 0.8 + [0, 12.2, 0], T * (hx + 1.5), (0, .38, 0), R * (hz + 1.8), canopy_col, uvs=1., uv2=(6, 0))
        mb.box(ctr - R * (hz + 2.2) + [0, 12.45, 0], T * (hx + 1.5), (0, .22, 0), R * .55, (.92, .92, .90, 1.), uvs=1., uv2=(6, 0))
    n_cols = max(3, int(hx / 18.))
    for px in np.linspace(-hx + 4., hx - 4., n_cols):
        for mb in (near, far):
            mb.box(ctr + T * px + R * (hz - 1.6) + [0, 7.2, 0], T * .42, (0, 5.0, 0), R * .42, steel, uvs=1., uv2=(6, 0))
            mb.box(ctr + T * px - R * (hz - 1.2) + [0, 7.4, 0], T * .24, (0, 4.8, 0), R * .24, steel, uvs=1., uv2=(6, 0))
    tile_at = np.floor(np.array([cx, cz]) / 512.) * 512. + 256.
    w.static('struct', near, tile_at, far)
    sol = MB()
    sol.box(ctr + [0, 5.5, 0], T * hx, (0, 6.5, 0), R * hz, conc_dk)
    w.solid(sol)

for sx, sz, hx, hz, syaw, _, ccol in STANDS:
    build_grandstand(sx, sz, hx, hz, syaw, ccol)

def build_pit_complex():
    """F1 Pit Garages building between Pit Lane (z=-76) and Grandstand Straight (z=-160), plus Race Control Tower, Pit Wall & Start Gantry."""
    y0 = float(w.ground(5., -116.))
    near, far = MB(), MB()
    T = np.array([1., 0., 0.])
    R = np.array([0., 0., 1.])
    ctr = np.array([5., y0, -116.])
    white = (.86, .86, .84, 1.)
    dark = (.18, .20, .23, 1.)
    crimson = (.76, .12, .10, 1.)
    glass = (.14, .22, .30, 1.)
    for mb in (near, far):
        mb.box(ctr + [0, 4.2, 0], T * 156., (0, 4.6, 0), R * 10.0, white, uvs=1., uv2=(6, 0))
        mb.box(ctr + [0, 6.6, 0], T * 158., (0, 1.3, 0), R * 11.2, glass, uvs=1., uv2=(6, 0))
        mb.box(ctr + [0, 8.3, 0], T * 160., (0, .42, 0), R * 12.0, crimson, uvs=1., uv2=(6, 0))
    for gx in range(-140, 145, 14):
        near.box(ctr + [gx, 2.1, 10.05], T * 5.2, (0, 2.1, 0), R * .18, dark, uvs=1., uv2=(6, 0))
        near.box(ctr + [gx + 7, 2.3, 10.05], T * .45, (0, 2.3, 0), R * .32, white, uvs=1., uv2=(6, 0))
    tctr = np.array([-5., y0, -116.])
    for mb in (near, far):
        mb.box(tctr + [0, 11.0, 0], T * 11., (0, 11.2, 0), R * 9.0, white, uvs=1., uv2=(6, 0))
        mb.box(tctr + [0, 18.2, -1.2], T * 15.5, (0, 2.4, 0), R * 11.0, glass, uvs=1., uv2=(6, 0))
        mb.box(tctr + [0, 21.0, -1.2], T * 16.8, (0, .55, 0), R * 12.0, crimson, uvs=1., uv2=(6, 0))
    # Concrete Pit Wall between Main Straight (z=-160, hw=7.6) and Pit Apron (at z = -146.2, > 12.6 m shoulder check)
    pw_ctr = np.array([5., y0, -146.2])
    for mb in (near, far):
        mb.box(pw_ctr + [0, .55, 0], T * 185., (0, .75, 0), R * .32, (.72, .72, .70, 1.), uvs=1., uv2=(6, 0))
    near.box(pw_ctr + [0, 1.55, 0], T * 185., (0, .28, 0), R * .12, (.16, .36, .68, 1.), uvs=1., uv2=(6, 0))
    glow = MB()
    for gx in range(-140, 145, 28):
        glow.box(ctr + [gx, 4.35, 10.3], T * 3.8, (0, .14, 0), R * .18, (1.0, .92, .76, .18))
    glow.box(tctr + [0, 18.2, -12.3], T * 14.5, (0, .45, 0), R * .12, (1.0, .94, .82, .22))
    # Start / Finish Gantry spanning Grandstand Straight at x = 10, z = -160 (pillars at +-13.4 m, outside 12.6 m shoulder check)
    gctr = np.array([10., y0, -160.])
    for sd in (-1, 1):
        for mb in (near, far):
            mb.box(gctr + [0, 3.8, sd * 13.4], T * .55, (0, 4.2, 0), R * .55, dark, uvs=1., uv2=(6, 0))
    for mb in (near, far):
        mb.box(gctr + [0, 7.6, 0], T * 1.1, (0, .85, 0), R * 14.0, dark, uvs=1., uv2=(6, 0))
        mb.box(gctr + [0, 7.6, 0], T * 1.16, (0, .62, 0), R * 10.4, crimson, uvs=1., uv2=(6, 0))
    for lz in (-3.6, -1.8, 0., 1.8, 3.6):
        glow.box(gctr + [-1.22, 6.95, lz], T * .08, (0, .24, 0), R * .35, (.95, .12, .08, .15))

    tile_at = np.array([0., -128.])
    w.static('struct', near, tile_at, far)
    w.static('prop', glow, tile_at, glow)
    sol = MB()
    sol.box(ctr + [0, 4.5, 0], T * 156., (0, 5.0, 0), R * 10.0, white)
    sol.box(pw_ctr + [0, .55, 0], T * 185., (0, .85, 0), R * .35, white)
    for sd in (-1, 1):
        sol.box(gctr + [0, 3.8, sd * 13.4], T * .6, (0, 4.2, 0), R * .6, dark)
    w.solid(sol)

build_pit_complex()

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
w.along("tires", classes=("gp",), step=6.5, off=7.8, bend=105., clear=36.)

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

free = (1.0 - apron) * (1.0 - traps) * (1.0 - sandy) * (1.0 - w.rock) * (1.0 - w.cliff_zone) * (S_land > 35.)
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
