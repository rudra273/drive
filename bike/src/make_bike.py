"""Drive Odyssey motorcycle and rider, modelled from scratch: an original road sport bike, no real maker's shapes, names or logos.
Run:  HEAVY_MAX=900 tools/heavy.sh blender -P bike/src/make_bike.py -- <high|medium|low|aux|all> ...
Writes bike/bike_<tier>.glb (nodes Body, Glass, Fork, Swing, WheelF, WheelR, Screen, Rider + joints), and with aux: bike_shadow.glb,
tex_livery.png, tex_rider.png, tex_rider_n.png, tex_contact.png, bike_dims.json. Frame = Godot's: +X right, +Y up, -Z forward, ground at 0.
Vertex data: UV = (palette index + 0.5, free value); COLOR = (occlusion, 0, 1 where the part slides with the front suspension)."""
import sys, os, math, json
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *
import kit
import rider as R
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["all"]

# ---- hard points, the same as vehicle/bike_spec.gd
WB, RF, RR, WF, WR = 1.42, .300, .315, .060, .090
HF, HR = A([0, RF, -WB / 2]), A([0, RR, WB / 2])
RAKE = math.radians(24.); AX = A([0, math.cos(RAKE), math.sin(RAKE)]); FW = A([0, math.sin(RAKE), -math.cos(RAKE)]); OFFS = .035
STEER = HF - FW * OFFS                       # a point of the steering axis, level with the front axle
PIVOT = A([0, .405, .215])                   # swingarm
PEG, GRIP, GDIR = R.PEG, R.GRIP, R.GDIR
MUZZLE = A([.183, .470, .735])
P = dict(paint=0, accent=1, gloss=2, plastic=3, alu=4, engine=5, cover=6, chrome=7, fork=8, rubber=9, seat=10, steel=11, caliper=12, bolt=13, void=14, head=15, drl=16, tail=17, amber=18, plate=19, mirror=20, chain=21, core=22, carbon=23)
Q = {}
def n(high, low=None):
    """segments for this tier"""
    lo = max(1, round(high * .25)) if low is None else low
    return {"high": high, "medium": max(lo, round(high * .62)), "low": lo}[Q["t"]]
def hi(): return Q["t"] == "high"
def mid(): return Q["t"] != "low"
def box(c, size, bev=.004, pal=0, M=None, slide=0.): return kit.box(c, size, bev if mid() else 0, pal, M, slide)        # no chamfers on Low
def plate(o, x0, x1, bev=.003, pal=0, slide=0.): return kit.plate(o, x0, x1, bev if mid() else 0, pal, slide)
def turned(s, sign):
    """the same surface, facing +x or -x"""
    V = s["V"][0]; return s if np.cross(V[1] - V[0], V[2] - V[0])[0] * sign > 0 else dict(s, V=s["V"][:, ::-1], uy=s["uy"][:, ::-1])
def axp(s, d=0., x=0.): return STEER + AX * s + FW * d + A([x, 0, 0])       # along the steering axis, d in front of it

def cowl():
    """nose and side fairing: character lines from the prow backwards"""
    TOP = [(0, .930, -.705), (.055, .937, -.688), (.110, .952, -.610), (.158, .968, -.500), (.182, .945, -.385), (.178, .905, -.300)]
    BROW = [(0, .852, -.795), (.050, .862, -.765), (.112, .888, -.672), (.174, .910, -.535), (.212, .880, -.385), (.200, .838, -.270)]
    JAW = [(0, .785, -.815), (.046, .790, -.782), (.106, .822, -.688), (.172, .832, -.548), (.222, .770, -.375), (.206, .742, -.235)]
    CHIN = [(0, .715, -.755), (.042, .715, -.728), (.098, .722, -.655), (.158, .705, -.545), (.196, .655, -.430), (.196, .635, -.255)]
    return [TOP, BROW, JAW, CHIN]
def flank():
    return [[(.196, .655, -.430), (.206, .650, -.350), (.198, .637, -.250), (.176, .628, -.175)],
            [(.186, .585, -.415), (.216, .572, -.310), (.214, .553, -.190), (.186, .535, -.070)],
            [(.158, .490, -.385), (.192, .462, -.270), (.198, .438, -.130), (.176, .418, .040)],
            [(.118, .375, -.345), (.148, .345, -.220), (.156, .330, -.060), (.140, .335, .130)],
            [(.060, .295, -.300), (.088, .262, -.190), (.094, .250, -.030), (.080, .272, .150)],
            [(0, .275, -.285), (0, .240, -.180), (0, .228, -.030), (0, .252, .150)]]
def tank():
    return [[(0, .915, -.395), (0, .962, -.300), (0, .978, -.180), (0, .945, -.040), (0, .862, .065)],
            [(.066, .910, -.390), (.110, .950, -.295), (.116, .963, -.175), (.090, .930, -.040), (.052, .858, .062)],
            [(.128, .872, -.372), (.176, .896, -.285), (.182, .893, -.170), (.124, .868, -.040), (.076, .838, .060)],
            [(.132, .828, -.350), (.166, .830, -.270), (.150, .822, -.160), (.112, .808, -.040), (.084, .812, .060)]]
def tail():
    return [[(0, .868, .355), (0, .925, .440), (0, .962, .570), (0, .978, .700), (0, .982, .805)],
            [(.088, .862, .335), (.082, .905, .440), (.070, .938, .570), (.054, .957, .700), (.036, .965, .795)],
            [(.128, .815, .225), (.130, .853, .420), (.108, .892, .570), (.076, .925, .700), (.048, .943, .790)],
            [(.104, .762, .180), (.106, .800, .400), (.086, .850, .560), (.060, .895, .690), (.040, .922, .775)]]

def body():
    S = []; add = S.extend; m2 = lambda L, w=False: [y for x in L for y in both(x, w)]
    fwdout = lambda c: c - A([0, .78, -.30])
    # ---------------- nose and flanks
    C = cowl(); add(m2(skin(C, n(20, 6), [n(4, 1), n(3, 1), n(3, 1)], (1, 2), fwdout, P["paint"], bulge=(.004, .006, 0)), True))
    F = flank(); add(m2(skin(F, n(14, 4), [n(4, 1), n(5, 1), n(4, 1), n(3, 1), n(2, 1)], (1, 3), lambda c: c - A([0, .45, -.1]), P["paint"]), True))
    # inner skins: seen from the saddle and past the fork
    inn = lambda L, d: [[tuple(A(p) * A([1, 1, 1]) - nrm(A([p[0], 0, -.25])) * d) for p in l] for l in L]
    add(m2(skin(inn(C, .008), n(12, 4), n(2, 1), (1, 2), lambda c: A([0, .80, -.40]) - c, P["plastic"]), True))
    add(m2(skin(inn(F[:5], .008), n(8, 3), n(2, 1), (1, 3), lambda c: A([0, .5, -.1]) - c, P["void"]), True))
    def edge(l, d, pal=P["gloss"], out=(1, 0, 0), k=n(16, 4)):      # rolled rim that gives the panel its thickness
        a = curve(l, k); b = a + A(d); return grid(np.stack([a, b], 1), out, pal)
    for l, d, o in (([c[-1] for c in C], (-.012, 0, -.004), (0, 0, 1)), ([f[-1] for f in F[:5]], (-.012, 0, -.004), (0, 0, 1)), ([f[0] for f in F[:5]], (-.012, 0, .004), (0, 0, -1))): add(both(edge(l, d, P["paint"], o, n(8, 3))))
    # chin intake and lamps: regions of the nose itself, raised a hair
    def patch(L, sub, pal, lift=.0025, nu=8, nv=3, cr=(1, 2), out=fwdout, b=(.004, .006, 0)): add(m2(skin(L, n(nu, 2), n(nv, 1), cr, out, pal, sub, lift, bulge=b if len(L) == 4 else None)))
    patch(C, (.060, .420, 1.08, 1.92), P["gloss"], .0012, 14, 4)                 # dark lamp field
    patch(C, (.085, .400, 1.14, 1.32), P["drl"], .0040, 14, 1)                    # LED blade
    patch(C, (.110, .210, 1.44, 1.84), P["head"], .0034, 6, 3)                    # dipped and main beam lenses
    patch(C, (.225, .325, 1.44, 1.84), P["head"], .0034, 6, 3)
    patch(C, (.0, .165, 2.16, 2.80), P["void"], .0012, 6, 2); patch(C, (.0, .165, 2.42, 2.52), P["gloss"], .0040, 6, 1)      # ram-air intake with one blade
    # gill vents behind the front wheel, and the big heat outlet
    for k in range(3 if mid() else 0):
        u = .52 + k * .13; patch(F, (u, u + .075, 1.12, 1.72), P["void"], .0012, 2, 5, (1, 3), lambda c: (1, 0, 0)); patch(F, (u + .058, u + .082, 1.10, 1.74), P["accent"], .0038, 1, 5, (1, 3), lambda c: (1, 0, 0))
    if not mid(): patch(F, (.55, .86, 1.15, 1.70), P["void"], .002, 2, 1, (1, 3), lambda c: (1, 0, 0))
    # bridge between nose and flank on the front edge, radiator behind the wheel
    add([box((0, .515, -.300), (.27, .23, .030), .004, P["core"], rot((1, 0, 0), -.22))]); 
    for sx in (-1, 1): add([box((sx * .142, .515, -.300), (.020, .24, .040), .004, P["plastic"], rot((1, 0, 0), -.22))])
    add([hull([(sx * .17, y, z) for sx in (-1, 1) for y, z in ((.655, -.40), (.715, -.44), (.70, -.24), (.64, -.24))], P["void"])])
    # ---------------- screen surround, dash, mirrors
    dc = A([0, .985, -.520]); Mx = rot((1, 0, 0), -.62)                         # instrument, leaned back towards the rider
    add([box(dc, (.186, .108, .024), .007, P["plastic"], Mx), box(dc + Mx @ A([0, 0, .0125]), (.170, .092, .002), .0, P["void"], Mx)])
    add([hull([(sx * x, y, z) for sx in (-1, 1) for x, y, z in ((.13, .925, -.60), (.15, .925, -.42), (.10, .90, -.42), (.10, .955, -.545), (.11, .945, -.46))], P["plastic"])])
    for s in (-1, 1):
        add(tube([(s * .150, .965, -.545), (s * .215, 1.005, -.565), (s * .275, 1.030, -.545)], [(.009, .012), (.008, .011), (.007, .008)], n(8, 4), n(6, 2), P["gloss"], False))
        c = A([s * .335, 1.040, -.530]); M = rot((0, 1, 0), s * .20) @ rot((1, 0, 0), -.10)
        o = [(-.075, -.018), (-.062, .022), (-.01, .034), (.055, .026), (.074, .002), (.058, -.026), (0, -.036), (-.05, -.032)]
        if mid(): o = [tuple(p) for p in curve([(a, b, 0) for a, b in o] + [(*o[0], 0)], n(24, 8))[:-1, :2]]
        pts = lambda k, z: [c + M @ A([s * a * k, b * k, z]) for a, b in o]
        add([hull(pts(1., .012) + pts(1., .004) + pts(.62, -.026), P["paint"], smooth=.80), hull(pts(.90, .0135) + pts(.90, .010), P["mirror"])])
        if mid(): add([box(c + M @ A([-s * .02, .004, -.030]), (.055, .008, .010), .003, P["amber"], M)])
    # ---------------- tank and seat
    t = tank(); add(m2(skin(t, n(20, 5), [n(4, 1), n(5, 2), n(4, 1)], (2,), lambda c: c - A([0, .84, -.15]), P["paint"], bulge=(.003, .003, 0)), True))
    add(m2(skin([t[3], [(.09, .80, -.33), (.115, .795, -.26), (.105, .785, -.16), (.085, .775, -.04), (.07, .78, .06)]], n(10, 3), 1, (), (0, -1, 0), P["plastic"])))
    add(lathe([(0, .036), (.007, .036), (.010, .032), (.010, .012), (.012, .010), (.012, .0001)], n(24, 8), nrm(A([0, .985, -.12])), (0, .969, -.235), P["alu"], (2,)))
    if hi():
        for k in range(6): a = k * math.pi / 3; add(lathe([(0, .003), (.002, .003), (.002, .0001)], 6, nrm(A([0, .985, -.12])), A([.022 * math.sin(a), .9790 + .022 * math.cos(a) * .12, -.236 + .022 * math.cos(a)]), P["bolt"], (1,)))
    add(m2(skin([[(0, .845, .040), (0, .828, .120), (0, .828, .230), (0, .850, .320), (0, .885, .372)], [(.055, .843, .040), (.082, .828, .120), (.100, .828, .230), (.096, .848, .320), (.072, .880, .368)],
        [(.080, .822, .045), (.108, .808, .120), (.138, .806, .230), (.130, .826, .320), (.094, .862, .355)], [(.086, .792, .050), (.108, .780, .120), (.132, .782, .230), (.126, .806, .320), (.090, .845, .350)]], n(14, 5), n(3, 1), (), lambda c: c - A([0, .74, .2]), P["seat"]), True))
    # ---------------- tail
    T = tail(); add(m2(skin(T, n(16, 4), [n(4, 1), n(3, 1), n(3, 1)], (1, 2), lambda c: c - A([0, .87, .55]), P["paint"], bulge=(.004, 0, 0)), True))
    U = [(0, .775, .20), (0, .805, .40), (0, .855, .56), (0, .895, .69), (0, .918, .77)]; add(m2(skin([T[3], U], n(10, 3), 1, (), (0, -1, 0), P["plastic"]), True))
    e = [A(l[-1]) for l in T] + [A(U[-1])]                                     # rear face with the lamp
    face = np.stack([np.stack([e[0], e[1], e[2], e[3]]), np.stack([e[4] + (e[0] - e[4]) * f for f in (1, .72, .36, 0)])], 0); add(both(grid(face, (0, .2, 1), P["gloss"])))
    add(m2(skin([[tuple(A(p) + A([0, 0, .0035])) for p in (e[0] * .85 + e[4] * .15, e[1] * .85 + e[3] * .15, e[2] * .86 + e[3] * .14)], [tuple(A(p) + A([0, 0, .0035])) for p in (e[0] * .45 + e[4] * .55, e[1] * .45 + e[3] * .55, e[2] * .30 + e[3] * .70)]], n(8, 2), n(2, 1), (), (0, .2, 1), P["tail"])))
    # plate hanger, plate, indicators
    add([hull([(sx * w, y, z) for sx in (-1, 1) for w, y, z in ((.035, .905, .72), (.035, .885, .66), (.020, .700, .850), (.020, .690, .835))], P["plastic"])])
    M = rot((1, 0, 0), -.42); pc = A([0, .665, .866]); add([box(pc, (.185, .135, .004), .001, P["plate"], M), box(pc + M @ A([0, .082, .012]), (.075, .016, .026), .004, P["plastic"], M)])
    if mid(): add([box(pc + M @ A([0, -.079, .002]), (.060, .016, .006), .002, P["tail"], M)])
    for s in (-1, 1): add(tube([(s * .02, .775, .800), (s * .085, .778, .812)], .006, n(6, 3), 1, P["plastic"], False) + [box((s * .108, .779, .816), (.056, .016, .024), .005, P["amber"], rot((0, 1, 0), s * .25))])
    # ---------------- frame, engine
    spar = [(.092, .845, -.430), (.128, .800, -.330), (.146, .715, -.190), (.138, .600, -.020), (.118, .490, .130), (.112, .400, .215)]
    for s in (-1, 1):
        add(tube([(s * a, b, c) for a, b, c in spar], [(.018, .036), (.020, .046), (.020, .048), (.019, .046), (.019, .050), (.020, .045)], n(12, 6), n(14, 4), P["alu"], True, 5., (0, .5, 1)))
        add([plate([(.115, .515), (.185, .560), (.250, .470), (.268, .395), (.235, .315), (.180, .300), (.150, .380), (.110, .430)], s * .108, s * .130, .003, P["alu"]) if s > 0 else mirror(plate([(.115, .515), (.185, .560), (.250, .470), (.268, .395), (.235, .315), (.180, .300), (.150, .380), (.110, .430)], .108, .130, .003, P["alu"]))])
        add(lathe([(0, .021), (.006, .021), (.008, .017), (.008, .0001)], n(16, 6), (s, 0, 0), (s * .130, PIVOT[1], PIVOT[2]), P["bolt"], (1, 2)))
        # subframe under the seat
        add(tube([(s * .100, .640, .080), (s * .098, .720, .260), (s * .075, .820, .520)], .011, n(8, 4), n(3, 1), P["plastic"], False)); add(tube([(s * .112, .520, .200), (s * .100, .640, .330), (s * .080, .790, .470)], .010, n(8, 4), n(3, 1), P["plastic"], False))
    add([hull([(sx * x, y, z) for sx in (-1, 1) for x, y, z in ((.095, .73, .00), (.09, .79, .06), (.095, .79, .32), (.08, .68, .36), (.09, .60, .16), (.10, .62, .02))], P["plastic"])])  # airbox and battery box
    add([box((0, .400, -.030), (.250, .190, .300), .025, P["engine"]), box((0, .330, .060), (.190, .120, .210), .02, P["engine"]), box((0, .575, -.115), (.215, .205, .165), .015, P["engine"], rot((1, 0, 0), -.32)),
         box((0, .690, -.150), (.225, .060, .175), .012, P["cover"], rot((1, 0, 0), -.32)), box((0, .275, -.02), (.12, .07, .20), .02, P["engine"])])
    if hi():
        for k in range(5): add([box((0, .505 + .024 * k, -.094 - .008 * k), (.232, .006, .180), .001, P["engine"], rot((1, 0, 0), -.32))])
    for s, z, y, r in ((1, .055, .415, .082), (-1, -.055, .400, .072)):       # clutch and generator covers
        add(lathe([(0, r + .012), (.022, r + .010), (.030, r), (.036, r - .012), (.036, r * .62), (.031, r * .56), (.031, .0001)], n(30, 10), (s, 0, 0), (s * .122, y, z), P["cover"], (4, 5)))
        for k in range(8 if hi() else 0): a = k * math.pi / 4 + .2; add(lathe([(0, .006), (.007, .006), (.007, .0001)], 6, (s, 0, 0), (s * .144, y + math.cos(a) * (r + .001), z + math.sin(a) * (r + .001)), P["bolt"], (1,)))
    add(lathe([(0, .040), (.014, .038), (.018, .030), (.018, .0001)], n(18, 7), (1, 0, 0), (.122, .345, -.105), P["cover"], (2,)))
    # exhaust: headers down the front, under the engine, short canister on the right
    for s in (-1, 1): add(tube([(s * .055, .610, -.215), (s * .058, .560, -.262), (s * .055, .420, -.262), (s * .045, .315, -.205), (s * .030, .280, -.08), (.02, .285, .10)], .021, n(10, 5), n(14, 4), P["steel"], False))
    add(tube([(.02, .287, .06), (.050, .290, .170), (.110, .315, .260), (.158, .368, .370), (.170, .405, .440)], [(.030, .030), (.030, .030), (.027, .027), (.026, .026), (.030, .030)], n(14, 6), n(12, 4), P["steel"], False))
    d = nrm(MUZZLE - A([.166, .395, .420])); up = A([0, 1, 0]); c0 = A([.168, .400, .430])
    add(tube([c0, c0 + d * .025, c0 + d * .060, c0 + d * .235, c0 + d * .275], [(.028, .030), (.036, .046), (.042, .056), (.045, .062), (.044, .060)], n(20, 8), n(8, 4), P["carbon"], True, 2.6, up, straight=True) )
    add(tube([c0 + d * .270, c0 + d * .285, MUZZLE - d * .004, MUZZLE], [(.046, .063), (.046, .063), (.034, .046), (.031, .043)], n(20, 8), 3, P["bolt"], False, 2.6, up, straight=True))
    add(tube([MUZZLE, MUZZLE - d * .012, MUZZLE - d * .05], [(.031, .043), (.027, .038), (.026, .037)], n(20, 8), 2, P["void"], False, 2.6, up, straight=True))
    for q in S[-1:]: q["V"] = q["V"][:, ::-1]                                   # the bore is seen from inside
    add([hull([tuple(MUZZLE - d * .045 + A([a * .030, b * .042, 0]) + d * e_) for a in (-1, 1) for b in (-1, 1) for e_ in (0, .002)], P["void"])])
    if mid(): add(tube([c0 + d * .15 + A([-.03, .055, 0]), A([.110, .575, .470]), A([.094, .705, .392])], [(.010, .006)] * 2, 6, 3, P["bolt"], False))
    # ---------------- foot controls
    for s in (-1, 1):
        o = [(.115, .375), (.150, .372), (.215, .350), (.262, .420), (.250, .505), (.205, .520), (.175, .440)]
        hp = plate(o, .134, .142, .002, P["alu"]); add([hp if s > 0 else mirror(hp)])
        add(tube([(s * .140, PEG[1], PEG[2]), (s * .245, PEG[1] + .004, PEG[2] + .004)], .0095, n(8, 5), 1, P["bolt"]))
        q = plate([(.205, .425), (.300, .430), (.325, .470), (.310, .520), (.255, .520)], .1435, .146, .0008, P["carbon"]); add([q if s > 0 else mirror(q)])
        add(tube([(s * .150, .350, .150), (s * .152, .352, .060), (s * .156, .356, .000)], [(.004, .008), (.004, .007), (.004, .006)], n(6, 4), n(4, 2), P["bolt"])); add(tube([(s * .150, .357, .000), (s * .196, .358, -.002)], .0065, n(6, 4), 1, P["rubber"]))
    # rear shock, just visible through the swingarm
    if mid(): add(tube([(0, .60, .23), (0, .40, .33)], .014, 8, 1, P["chrome"], False) + tube([(.030 * math.cos(a), .585 - .165 * i / 40, .237 + .083 * i / 40 + .030 * math.sin(a)) for i, a in ((i, i * .98) for i in range(41))], .0055, n(5, 4), 40 if not hi() else 56, P["caliper"], False))
    return S

def glass():
    base = cowl()[0]; w = [[(0, .930, -.704), (0, 1.000, -.640), (0, 1.066, -.555), (0, 1.108, -.462)], [(.075, .943, -.672), (.078, 1.010, -.603), (.079, 1.063, -.525), (.074, 1.096, -.440)],
        [(.122, .958, -.592), (.124, 1.003, -.532), (.122, 1.036, -.470), (.112, 1.058, -.412)], [(.158, .969, -.500), (.158, .985, -.465), (.154, .993, -.430), (.146, .996, -.390)]]
    o = lambda c: c - A([0, .85, -.40]); S = [y for x in skin(w, n(10, 4), n(3, 1), (), o, 0) for y in both(x, True)]
    if mid(): S += [dict(s, V=s["V"][:, ::-1] - normals([s])[0][:, ::-1] * .0025) for s in S]
    return S

def fork():
    """steers; parts marked slide=1 follow the wheel along the fork"""
    S = []; add = S.extend; X = .103
    for s in (-1, 1):
        a = lambda t, d=OFFS: axp(t, d, s * X)
        add(tube([a(.300), a(.655)], .0285, n(18, 6), 1, P["fork"], True)); add(tube([a(.270), a(.302)], .0315, n(18, 6), 1, P["fork"], True)); add(tube([a(.010), a(.300)], .0215, n(16, 6), 1, P["chrome"], False, slide=1.))
        add(tube([a(.640), a(.668)], .024, n(16, 6), 1, P["bolt"]))
        if hi(): add(lathe([(0, .012), (.005, .012), (.005, .0001)], 6, AX, a(.668), P["caliper"], (1,)))
        c = a(.018); add([box(c, (.044, .085, .056), .010, P["engine"], rot((1, 0, 0), RAKE), 1.)])
        # radial caliper behind the leg
        add([hull([c + A([-s * .032 + sx * .024, 0, 0]) + AX * y + FW * -z for sx in (-1, 1) for y, z in ((.045, .040), (.070, .052), (.160, .062), (.180, .080), (.165, .110), (.070, .102), (.040, .075))], P["caliper"], 1.)])
        add([hull([c + A([-s * .018 + sx * .012, 0, 0]) + AX * y + FW * -z for sx in (-1, 1) for y, z in ((.02, .0), (.05, .045), (.15, .065), (.17, .055), (.12, .0))], P["engine"], 1.)])
        # clip-on, grip, bar end, levers, switches
        r = GRIP * A([s, 1, 1]); g = GDIR * A([s, 1, 1]); root = a(.600)
        add(lathe([(-.017, .0285), (-.017, .037), (.017, .037), (.017, .0285)], n(18, 6), AX, root, P["engine"], (1, 2)))
        add(tube([r - g * .175 + A([0, 0, -.004]), r + g * .066], .0112, n(10, 5), 1, P["engine"], False)); add(tube([r - g * .060, r + g * .062], .0165, n(14, 6), n(6, 1), P["rubber"], True))
        add(tube([r - g * .066, r - g * .060], .022, n(14, 6), 1, P["rubber"])); add(tube([r + g * .062, r + g * .070, r + g * .094], [.012, .0165, .0155], n(12, 6), 2, P["bolt"], True, straight=True))
        add([box(r - g * .092, (.044, .038, .040), .008, P["plastic"], rot((0, 1, 0), -s * .3))])
        lv = [r - g * .098 + A([0, .004, -.040]), r - g * .060 + A([0, .000, -.058]), r + g * .010 + A([0, -.006, -.066]), r + g * .070 + A([0, -.010, -.050])]
        add(tube(lv, [(.007, .005), (.0055, .0045), (.005, .004), (.0065, .005)], n(8, 4), n(8, 3), P["bolt"], True))
        add([box(r - g * .110 + A([0, .002, -.038]), (.040, .026, .034), .006, P["engine"], rot((0, 1, 0), -s * .3))])
        if mid():
            add(tube([r - g * .110 + A([0, .020, -.050]), r - g * .110 + A([0, .052, -.050])], .017 if s > 0 else .013, n(12, 6), 1, P["plastic"])); add(tube([r - g * .110 + A([0, .050, -.050]), r - g * .110 + A([0, .057, -.050])], .019 if s > 0 else .015, n(12, 6), 1, P["bolt"]))
            add([box(r - g * .082 + A([0, .008, .021]), (.018, .010, .006), .002, P["caliper"] if s > 0 else P["alu"], rot((0, 1, 0), -s * .3)), box(r - g * .096 + A([0, -.008, .019]), (.010, .008, .008), .002, P["amber"] if s < 0 else P["alu"], rot((0, 1, 0), -s * .3))])
            add(tube([r - g * .105 + A([0, .0, -.060]), A([s * .13, .880, -.500]), a(.40, .085), a(.21, .055)], .0042, 5, n(12, 4), P["rubber"], False))
    for t, h, w, pal in ((.652, .018, .034, "alu"), (.505, .030, .040, "engine")):   # triple clamps
        pts = [axp(t + y, d, x) for y in (-h / 2, h / 2) for x, d in ((-X - .036, OFFS - w * .7), (-X - .036, OFFS + w * .7), (X + .036, OFFS - w * .7), (X + .036, OFFS + w * .7), (-.045, -.040), (.045, -.040), (-.05, OFFS + .02), (.05, OFFS + .02))]; add([hull(pts, P[pal])])
    add(lathe([(0, .024), (.010, .022), (.012, .015), (.012, .0001)], n(16, 6), AX, axp(.662), P["bolt"], (1, 2)))
    add([box(axp(.664, .046), (.034, .012, .040), .004, P["void"], rot((1, 0, 0), RAKE))])
    # fender hugging the tyre: arc lines around the axle
    arc = lambda r, x, a0, a1: [tuple(HF + A([x, r * math.sin(t), -r * math.cos(t)])) for t in np.linspace(a0, a1, 7)]
    L = [arc(.330, 0, .72, 2.40), arc(.326, .034, .75, 2.38), arc(.309, .067, .84, 2.28), arc(.278, .077, 1.02, 2.05)]
    for x in skin(L, n(18, 5), [n(2, 1), n(3, 1), n(2, 1)], (2,), lambda c: c - HF, P["paint"], slide=1.): S += both(x, True)
    for x in skin([[tuple(A(p) * A([1, 1, 1]) - nrm(A(p) - HF) * .004 - A([.003 if p[0] > 0 else 0, 0, 0])) for p in l] for l in L], n(12, 5), 1, (), lambda c: HF - c, P["void"], slide=1.): S += both(x, True)
    for s in (-1, 1): add([hull([HF + A([s * x, y, z]) for x in (.080, .086) for y, z in ((.150, .055), (.255, -.045), (.262, .080), (.235, .135), (.12, .085))], P["paint"], 1.)])
    # axle
    add(tube([HF - A([.128, 0, 0]), HF + A([.128, 0, 0])], .013, n(12, 6), 1, P["bolt"], slide=1.))
    return S

def swing():
    S = []; add = S.extend
    for s in (-1, 1):
        add(tube([(s * .098, .405, .235), (s * .112, .425, .330), (s * .124, .395, .500), (s * .125, .338, .650), (s * .125, .318, .760)], [(.017, .034), (.018, .040), (.016, .034), (.014, .028), (.012, .022)], n(12, 6), n(12, 4), P["alu"], True, 4.5))
        if mid(): add(tube([(s * .114, .440, .300), (s * .122, .470, .430), (s * .124, .440, .560), (s * .125, .360, .660)], [(.010, .012)] * 2, n(8, 4), n(10, 4), P["alu"], False, 4.))
        add(lathe([(0, .020), (.010, .020), (.012, .016), (.012, .0001)], 6 if hi() else 5, (s, 0, 0), (s * .134, HR[1], HR[2]), P["bolt"], (1, 2)))
    add([box((0, .415, .300), (.200, .060, .060), .012, P["alu"])]); add(tube([HR - A([.13, 0, 0]), HR + A([.13, 0, 0])], .013, n(10, 5), 1, P["bolt"]))
    # hugger over the tyre
    arc = lambda r, x, a0, a1: [tuple(HR + A([x, r * math.sin(t), -r * math.cos(t)])) for t in np.linspace(a0, a1, 7)]
    L = [arc(.342, 0, .25, 1.55), arc(.336, .055, .25, 1.52), arc(.312, .098, .25, 1.40)]
    for x in skin(L, n(12, 4), n(3, 1), (), lambda c: c - HR, P["carbon"]): S += both(x, True)
    for x in skin([[tuple(A(p) - nrm(A(p) - HR) * .004) for p in l] for l in L], n(7, 3), 1, (), lambda c: HR - c, P["void"]): S += both(x, True)
    # rear caliper, chain, chain guard
    add([hull([HR + A([.072 + sx * .020, y, z]) for sx in (-1, 1) for y, z in ((.055, -.075), (.105, -.090), (.118, -.055), (.095, -.030), (.055, -.045))], P["caliper"])])
    cx, r0, r1 = -.098, .034, .096; c0, c1 = A([cx, .405, .150]), HR * A([0, 1, 1]) + A([cx, 0, 0]); k = n(10, 5); sl = math.atan2(c0[1] - c1[1], c1[2] - c0[2]); al = math.asin((r1 - r0) / np.linalg.norm(c1 - c0)); L = []
    for j in range(k + 1): t = math.pi / 2 + al + (math.pi - 2 * al) * j / k; L.append(c0 + A([0, math.sin(t) * r0, math.cos(t) * r0]))
    for j in range(2 * k + 1): t = -math.pi / 2 - al + (math.pi + 2 * al) * j / (2 * k); L.append(c1 + A([0, math.sin(t) * r1, math.cos(t) * r1]))
    L.append(L[0]); L = A(L); T = nrm(np.gradient(L, axis=0)); w = A([.0075, 0, 0]); N_ = np.stack([L * 0 + A([0, 0, 0])]); nr = np.stack([0 * T[:, 0], -T[:, 2], T[:, 1]], 1) * .0075; ln = np.r_[0, np.cumsum(np.linalg.norm(np.diff(L, axis=0), axis=1))]
    ring = [L - w - nr, L + w - nr, L + w + nr, L - w + nr, L - w - nr]; mid_ = L
    for a, b in zip(ring[:-1], ring[1:]): add([grid(np.stack([a, b], 1), lambda c: c - mid_[np.argmin(((mid_ - c) ** 2).sum(1))], P["chain"], uy=np.stack([ln, ln], 1) * 10.)])
    if mid(): add([plate([(.24, .478), (.50, .455), (.66, .440), (.67, .425), (.50, .432), (.24, .455)], -.112, -.088, .002, P["plastic"])])
    return S

def wheel(front):
    """hub at the origin. pal = part id for bike_wheel.gdshader: 0 tyre, 1 rim, 2 rim pinstripe, 3 disc, 4 hub metal, 5 blur disc, 6 sprocket"""
    S = []; add = S.extend; r, w = (RF, WF) if front else (RR, WR); rc = r - w; seg = n(46, 20); rim = .2185; hw = .046 if front else .074
    am = math.radians(80 if front else 74); k = n(10, 4); th = np.linspace(-am, am, k + 1); prof = [(math.sin(t) * w, rc + math.cos(t) * w) for t in th]
    side = [(hw - .004, rim - .002), (hw + .004 if front else hw + .008, rim + .010)]; full = [(-a, b) for a, b in side] + prof + side[::-1]
    P_ = A(full); P_[:, 1] *= .5 + .5 / math.cos(math.pi / seg); a = np.linspace(0, 2 * math.pi, seg + 1); G = np.stack([np.repeat(P_[:, :1], seg + 1, 1), P_[:, 1:] * np.cos(a), P_[:, 1:] * np.sin(a)], -1); G[:, -1] = G[:, 0]
    add([grid(G, lambda c: c - nrm(c * A([0, 1, 1])) * rc, 0)])
    # rim: two flanges and the barrel
    fl = [(hw - .002, rim + .003), (hw + .001, rim), (hw - .001, rim - .008), (hw - .010, rim - .016), (hw * .35, rim - .026)]; fl = fl if mid() else [fl[0], fl[2], fl[4]]
    for s in (-1, 1): add([dict(x, G=x["G"]) for x in lathe([(s * p, q) for p, q in fl], seg if mid() else 14, pal=1)])
    for s in (-1, 1):
        q = lathe([(s * (hw - .0002), rim - .0075), (s * (hw - .0062), rim - .0125)], seg if mid() else 14, pal=2); add([move(x, None, (s * .0012, 0, 0)) for x in q])
    c = hw * .35; q = lathe([(-c, rim - .026), (c, rim - .026)], seg if mid() else 14, pal=1); add([dict(x, V=x["V"][:, ::-1]) for x in q])
    # five forked spokes
    for i in range(5):
        a = i * 2 * math.pi / 5; D = lambda ang, rr, x=0.: A([x, rr * math.cos(ang), rr * math.sin(ang)])
        for sg in (-1, 1): add(tube([D(a + sg * .13, .036), D(a + sg * .10, .085), D(a + sg * .15, .150), D(a + sg * .235, rim - .022)], [(.017, .010), (.014, .0085), (.012, .0075), (.016, .009)], n(8, 4), n(7, 2), 1, False, 3., D(a + math.pi / 2, 1.)))
        if mid(): add(tube([D(a, .040), D(a, .072)], [(.018, .013), (.012, .006)], n(8, 4), 1, 1, True, 3., D(a + math.pi / 2, 1.)))
    hb = .070 if front else .085; add(lathe([(-hb, .015), (-hb, .026), (-.040, .030), (-.034, .043), (.034, .043), (.040, .030), (hb, .026), (hb, .015)], n(24, 8), pal=4, split=(1, 6)))
    # discs
    def disc(x, r0, r1, t):
        for q in (-1, 1): add([turned(k, q) for k in lathe([(x + q * t, r0), (x + q * t, r1)], n(44, 12), pal=3, uy=[r0, r1])])
        if mid(): add(lathe([(x - t, r1), (x + t, r1)], n(44, 12), pal=3, uy=[r1, r1]))
    if front:
        for s in (-1, 1): disc(s * .071, .060, .160, .0025)
    else: disc(.072, .055, .110, .0025)
    if not front:                                                                # sprocket
        k = 44 if hi() else 22 if mid() else 12; o = []
        for j in range(k * 2 if mid() else k): a = j * math.pi / k if mid() else j * 2 * math.pi / k; rr = .099 if (j % 2 or not mid()) else .091; o.append((rr * math.sin(a), rr * math.cos(a)))
        add([plate(o, -.101, -.095, .0, 6)])
    # blurred spokes, drawn only at speed
    for s in (-1, 1):
        q = lathe([(s * .010, .036), (s * .012, rim - .02)], n(28, 12), pal=5, uy=[0., 1.]); add([turned(x, s) for x in q])
    return S

def screen():
    M = rot((1, 0, 0), -.62); c = A([0, .985, -.520]) + M @ A([0, 0, .0142]); q = lambda x, y: c + M @ A([x * .081, y * .043, 0]); V = A([[q(-1, -1), q(1, -1), q(1, 1)], [q(-1, -1), q(1, 1), q(-1, 1)]]); U = A([[(0, 0), (1, 0), (1, 1)], [(0, 0), (1, 1), (0, 1)]]); N = np.broadcast_to(M @ A([0, 0, 1]), V.shape).copy()
    return V, N, U

def build(tier):
    Q["t"] = tier; parts = dict(Body=body(), Glass=glass(), Fork=fork(), Swing=swing()); wh = dict(WheelF=wheel(True), WheelR=wheel(False)); pos = dict(Body=(0, 0, 0), Glass=(0, 0, 0), Fork=tuple(STEER), Swing=tuple(PIVOT), WheelF=tuple(HF), WheelR=tuple(HR))
    for k in wh: parts[k] = [move(s, None, pos[k]) for s in wh[k]]
    rd = R.build(tier); occ = [s["V"] for k, L in parts.items() if k != "Glass" for s in L if not (k.startswith("Wheel") and s["pal"] == 5)]
    bv = bvh(occ + [rd["V"]]); nodes = []
    for k, L in parts.items():
        Nn = normals(L); V = np.concatenate([s["V"] for s in L]); N = np.concatenate(Nn); U = np.concatenate([np.stack([np.full(s["uy"].shape, s["pal"] + .5), s["uy"]], -1) for s in L]); sl = np.concatenate([np.full(s["uy"].shape, float(s["slide"])) for s in L])
        a = np.ones(sl.shape) if k == "Glass" else ao(V, N, bv, .22 if k != "Body" else .20, 30 if tier != "low" else 20); nodes.append((k, pos[k], k.lower(), V, N, U, np.stack([a, a * 0, sl], -1), None, None))
        f = nrm(np.cross(V[:, 1] - V[:, 0], V[:, 2] - V[:, 0])); log(k, len(V), "normals against face", int(((N * f[:, None]).sum(2) < 0).any(1).sum()))
    V, N, U = screen(); nodes.append(("Screen", (0, 0, 0), "screen", V, N, U, np.ones(V.shape), None, None))
    a = ao(rd["V"], rd["N"], bv, .20, 30 if tier != "low" else 20); C = rd["C"].copy(); C[..., 0] = a
    nodes.append(("Rider", (0, 0, 0), "rider", rd["V"], rd["N"], rd["U"], C, None if tier == "low" else rd["T"], (rd["B"], rd["W"])))
    write_glb(f"{ROOT}/bike_{tier}.glb", nodes, R.JOINTS)

def livery():
    """side graphics: left half of the picture's height = left flank, lower half = right. R second colour, G light colour, B 1 minus shut lines.
    u = (z + .90) / 1.8, v = (1.05 - y) / .9 within its half"""
    W, H = 1024, 512; z, y = np.meshgrid((np.arange(W) + .5) / W * 1.8 - .90, 1.05 - (np.arange(H) + .5) / H * .9); px = 1.8 / W; ss = lambda d: np.clip(.5 - d / px, 0, 1); out = []
    def seg(a, b, w): a, b = A(a), A(b); d = b - a; t = np.clip(((z - a[0]) * d[0] + (y - a[1]) * d[1]) / (d @ d), 0, 1); return np.hypot(z - a[0] - t * d[0], y - a[1] - t * d[1]) - w
    band = lambda y0, k, h0, h1, z0, z1: np.maximum(np.maximum(np.abs(y - (y0 + k * (z - z0))) - (h0 + (h1 - h0) * np.clip((z - z0) / (z1 - z0), 0, 1)), z0 - z), z - z1)
    for side in (-1, 1):
        acc, lig, cut = np.zeros((H, W)), np.zeros((H, W)), np.ones((H, W))
        # swept blade from the lamp down the flank, with a thin light line under it
        low = .455 + .55 * (z + .40); acc = np.maximum(acc, ss(np.maximum(y - low, z - .16)) * (y < .66)); lig = np.maximum(lig, ss(np.maximum(np.abs(y - low - .013) - .0045, z - .16)) * (y < .66) * (z > -.45))
        acc = np.maximum(acc, ss(np.maximum(np.maximum(band(.828, -.20, .030, .001, -.60, -.24), -(y - .70)), y - 2))); lig = np.maximum(lig, ss(band(.866, -.215, .0035, .0015, -.60, -.25)))
        acc = np.maximum(acc, ss(band(.905, .22, .012, .030, .36, .82))); lig = np.maximum(lig, ss(band(.884, .22, .003, .004, .36, .82)))
        tk = np.maximum(np.abs(y - (.905 - .16 * (z + .30))) - .010, np.maximum(-.33 - z, z - .02)); acc = np.maximum(acc, ss(tk)); 
        kx = lambda zz: (zz + .9) / 1.8 * W; ky = lambda yy: (1.05 - yy) / .9 * H; t = text_mask((H, W), "ODYSSEY", kx(-.115), ky(.395), .052 / .9 * H, 1 if side < 0 else -1, .22); lig = np.maximum(lig, t * .999); acc = acc * (1 - t)
        t = text_mask((H, W), "OD-1", kx(.545), ky(.900), .030 / .9 * H, 1 if side < 0 else -1, .22); lig = np.maximum(lig, t); acc *= 1 - t
        for a, b in (((-.405, .72), (-.22, .70)), ((-.36, .335), (.10, .300))): cut = np.minimum(cut, 1 - .85 * ss(seg(a, b, .0008)))
        for a, b in ((-.33, .69), (-.21, .665), (-.33, .42), (.09, .33), (.40, .845), (.60, .88)): cut = np.minimum(cut, 1 - .8 * ss(np.abs(np.hypot(z - a, y - b) - .0055) - .0012))      # fasteners
        out.append(np.stack([acc, lig, cut], -1))
    save_png(f"{ROOT}/tex_livery.png", np.concatenate(out))

def aux():
    Q["t"] = "low"; livery(); R.textures(ROOT)
    rd = R.build("low"); parts = [move(s, None, HF) for s in wheel(True) if s["pal"] in (0, 1)] + [move(s, None, HR) for s in wheel(False) if s["pal"] in (0, 1)]
    src = body() + fork() + swing(); allV = np.concatenate([s["V"] for s in src] + [rd["V"]]); occ = bvh([allV] + [s["V"] for s in parts])
    # shadow caster: a slightly thinner copy of everything, reduced hard
    import bpy
    me = bpy.data.meshes.new("r"); me.from_pydata(allV.reshape(-1, 3).tolist(), [], np.arange(len(allV) * 3).reshape(-1, 3).tolist()); ob = bpy.data.objects.new("r", me); bpy.context.scene.collection.objects.link(ob); so = ob.modifiers.new("s", "SOLIDIFY"); so.thickness = .03; so.offset = -1; m = ob.modifiers.new("v", "REMESH"); m.mode = "VOXEL"; m.voxel_size = .02
    ev = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()); k = sum(len(p.vertices) - 2 for p in ev.data.polygons); d = ob.modifiers.new("d", "DECIMATE"); d.ratio = 1100 / k; ev = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()); em = ev.to_mesh(); em.calc_loop_triangles()
    co = A([v.co[:] for v in em.vertices]); no = A([v.normal[:] for v in em.vertices]); t = np.array([q.vertices[:] for q in em.loop_triangles]); V, N = (co - no * .016)[t], no[t]
    for r, w, h in ((RF, WF, HF), (RR, WR, HR)):
        for s in lathe([(-w * .7, r * .55), (-w * .7, r - .03), (0, r - .012), (w * .7, r - .03), (w * .7, r * .55), (-w * .7, r * .55)], 16): V = np.concatenate([V, s["V"] + h]); N = np.concatenate([N, normals([s])[0]])
    write_glb(f"{ROOT}/bike_shadow.glb", [("ShadowProxy", (0, 0, 0), "shadow", V, N, np.zeros(V.shape[:2] + (2,)), np.ones(V.shape), None, None)])
    W, H = 64, 128; sx, sz = 1.8, 3.2; img = np.zeros((H, W)); D = hemi(96)[:, [0, 2, 1]]
    for j in range(H):
        for i in range(W // 2, W):
            o = ((i + .5) / W * sx - sx / 2, .002, (j + .5) / H * sz - sz / 2); img[j, i] = img[j, W - 1 - i] = sum(occ.ray_cast(o, q.tolist(), 3.)[0] is not None for q in D) / len(D)
    f = lambda k: np.clip(np.minimum(np.arange(k), np.arange(k)[::-1]) / k * 8, 0, 1); img = np.clip(img - .02, 0, 1) * np.minimum.outer(f(H), f(W)); save_png(f"{ROOT}/tex_contact.png", np.repeat(img[..., None], 3, 2)); log("contact max", img.max())
    v = lambda a: [round(float(x), 4) for x in a]
    json.dump(dict(wheelbase=WB, radius_front=RF, radius_rear=RR, tyre_round_front=WF, tyre_round_rear=WR, steer_point=v(STEER), steer_axis=v(AX), swing_pivot=v(PIVOT), grip=v(GRIP), grip_dir=v(GDIR), peg=v(PEG), muzzle=v(MUZZLE), joints={n_: v(p) for n_, p in R.JOINTS}, length=round(float(np.ptp(allV[..., 2])), 3), width=round(float(np.ptp(allV[..., 0])), 3), height=round(float(allV[..., 1].max()), 3)), open(f"{ROOT}/bike_dims.json", "w"), indent=1)

if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True); want = ["high", "medium", "low", "aux"] if "all" in ARGS else ARGS
    for w in want: aux() if w == "aux" else build(w)
