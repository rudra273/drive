"""The rider: leather suit, gloves, boots and full-face helmet as signed distance surfaces, meshed per tier, with bone weights and an
atlas whose layout does not depend on the tier. Used by make_bike.py. The bind pose is the normal riding pose."""
from kit import *

GRIP = A([.283, .850, -.365]); GDIR = nrm(A([.13, -.018, .042])); PEG = A([.205, .345, .165])
# ---- joints in the bind pose, right side
PEL, WAI, CHE, NEC, HEA = A([0, .925, .245]), A([0, 1.028, .165]), A([0, 1.143, .030]), A([0, 1.262, -.120]), A([0, 1.382, -.206])
SHO, WRI, HIP, KNE, ANK = A([.182, 1.206, -.085]), GRIP + A([-.004, .034, .088]), A([.098, .895, .235]), A([.232, .630, -.125]), A([.178, .455, .275])
def elbow(s=SHO, w=WRI, l0=.292, l1=.262, pole=A([.80, -.52, .28])):
    d = w - s; L = np.linalg.norm(d); a = (l0 * l0 - l1 * l1 + L * L) / (2 * L); p = nrm(pole - d * (pole @ d) / L ** 2); return s + d / L * a + p * math.sqrt(l0 * l0 - a * a)
ELB = elbow()
SIDE = ["Uarm", "Farm", "Hand", "Thigh", "Shin", "Foot"]; SP = [SHO, ELB, WRI, HIP, KNE, ANK]; FL = A([-1, 1, 1])
JOINTS = [("Pelvis", PEL), ("Spine", WAI), ("Chest", CHE), ("Head", NEC)] + [(s + "R", p) for s, p in zip(SIDE, SP)] + [(s + "L", p * FL) for s, p in zip(SIDE, SP)]
RECT = dict(torso=(0, 0, 1, .36), arm=(0, .36, .5, .66), leg=(.5, .36, 1, .66), helmet=(0, .66, .5, 1), boot=(.5, .66, .75, 1), glove=(.75, .66, 1, 1)); PAD = .06

def limb(P, a, b, prof, ref, fold=None, e=2.):
    """tapered bone: prof = [(t, half width along ref, half width across)]"""
    d = b - a; L = np.linalg.norm(d); ax = d / L; u = nrm(ref - ax * (ref @ ax)); w = np.cross(ax, u); R = P - a; s = R @ ax; t = s / L; tc = np.clip(t, 0, 1); k = A(prof); x, y = R @ u, R @ w; tt = tc
    ra, rb = np.interp(tt, k[:, 0], k[:, 1]), np.interp(tt, k[:, 0], k[:, 2])
    if fold is not None:
        an = np.arctan2(y, x)
        for c, wd, fr, amp, tw in fold: m = 1 + amp * np.exp(-((tc - c) / wd) ** 2) * np.sin(fr * tc + tw * np.cos(an) + 1.3 * np.sin(2 * an)); ra = ra * m; rb = rb * m
    r = np.minimum(ra, rb); q = np.sqrt((x / ra) ** 2 + (y / rb) ** 2 + ((s - tc * L) / r) ** 2) if e == 2 else ((np.abs(x / ra) ** e + np.abs(y / rb) ** e) ** (2 / e) + ((s - tc * L) / r) ** 2) ** .5
    return (q - 1) * r
def ell(P, c, r, M=None, e=2.):
    D = P - c; D = D if M is None else D @ M; r = A(r); q = (np.abs(D / r) ** e).sum(1) ** (1 / e); return (q - 1) * r.min()
Xa = A([1., 0, 0])
def absx(P): return np.stack([np.sqrt(P[:, 0] ** 2 + 1e-8), P[:, 1], P[:, 2]], 1)

def torso_parts(P):
    """distances per bone: pelvis, spine, chest"""
    Q_ = absx(P); f = [(.5, .5, 26, .018, 2.)]
    pel = smin(limb(P, PEL, WAI, [(0, .158, .108), (.5, .152, .104), (1, .146, .100)], Xa), ell(P, A([0, .912, .292]), (.158, .086, .088), None, 2.3), .06)
    spi = limb(P, WAI, CHE, [(0, .146, .100), (.5, .154, .108), (1, .172, .118)], Xa, f)
    che = smin(limb(P, CHE, NEC - (NEC - CHE) * .25, [(0, .172, .118), (.55, .176, .112), (1, .120, .085)], Xa), limb(Q_, A([.02, 1.209, -.068]), SHO + A([-.015, .012, 0]), [(0, .066, .080), (1, .060, .066)], A([0, 1, .6])), .06)
    b = nrm(A([0, .72, .70])); che = smin(che, ell(P, A([0, 1.243, .022]), (.070, .040, .105), np.stack([Xa, nrm(np.cross(nrm(NEC - CHE), Xa)) * -1, nrm(NEC - CHE)], 1)), .05)          # back hump of a sport suit
    neck = limb(P, NEC - A([0, .02, -.02]), HEA, [(0, .088, .090), (.45, .076, .080), (1, .070, .074)], Xa); return pel, spi, che, neck
def arm_parts(Q_):
    u = limb(Q_, SHO, ELB, [(0, .070, .072), (.25, .066, .068), (.6, .057, .058), (1, .052, .053)], ELB - (SHO + WRI) / 2, [(.95, .22, 34, .05, 1.6), (.1, .2, 30, .035, 2.)])
    u = smin(u, ell(Q_, SHO + A([.022, .024, .0]), (.058, .052, .062)), .03); o = nrm(ELB - (SHO + WRI) / 2)
    f = limb(Q_, ELB, WRI, [(0, .052, .053), (.25, .056, .055), (.65, .046, .046), (1, .038, .036)], o, [(.08, .22, 36, .05, 1.6)]); f = smin(f, ell(Q_, ELB + o * .012, (.048, .050, .050)), .025); return u, f
def leg_parts(Q_):
    kd = nrm(KNE - (HIP + ANK) / 2); t = limb(Q_, HIP, KNE, [(0, .092, .094), (.35, .086, .086), (.75, .070, .070), (1, .062, .062)], kd, [(.08, .18, 26, .04, 2.), (.98, .16, 40, .035, 1.5)])
    s = limb(Q_, KNE, ANK, [(0, .060, .061), (.28, .060, .063), (.6, .052, .054), (1, .044, .046)], kd, [(.06, .14, 40, .04, 1.5)]); s = smin(s, ell(Q_, KNE + kd * .016 + A([.004, 0, 0]), (.052, .062, .050)), .025)
    s = smin(s, limb(Q_, KNE + (ANK - KNE) * .1 + kd * .030, KNE + (ANK - KNE) * .5 + kd * .022, [(0, .034, .040), (1, .028, .032)], kd), .03); return t, s
def body_f(P):
    Q_ = absx(P); p, s, c, k = torso_parts(P); u, f = arm_parts(Q_); t, h = leg_parts(Q_); d = smin(smin(smin(p, s, .05), c, .05), k, .035); d = smin(d, smin(u, f, .022), .045); return smin(d, smin(t, h, .022), .05)

def hframe(): g = GDIR; u = nrm(A([0, 1, 0]) - g * g[1]); return g, u, nrm(np.cross(u, g)) * (1 if np.cross(u, g)[2] < 0 else -1)
def hand_f(P):
    """glove closed round the right grip. local axes: g outwards along the bar, u up, f forwards"""
    g, u, f = hframe(); p = lambda a, b, c: GRIP + g * a + u * b + f * c
    kn, rr = [], .0118; d = None
    for i, (off, ln, bk) in enumerate(((-.034, 1.0, 0.), (-.012, 1.06, .003), (.0105, 1.0, 0.), (.032, .86, -.005))):          # index .. little finger
        a, b, c, e_ = p(off * .96, .0365, .006 + bk), p(off, .021 + .004 * (ln - 1), .0385 * ln + bk), p(off * 1.02, -.016, .036 * ln), p(off * 1.02, -.0315, .006 + .006 * ln)
        q = np.minimum(np.minimum(limb(P, a, b, [(0, .0135, .0135), (1, .0122, .0122)], g), limb(P, b, c, [(0, .0122, .0122), (1, .0112, .0112)], g)), limb(P, c, e_, [(0, .0112, .0112), (1, .0100, .0100)], g))
        q = smin(q, ell(P, (a * .5 + b * .5) + u * .009 + f * .004, (.0085, .006, .011)), .006); d = q if d is None else smin(d, q, .0035)      # finger armour
    w = WRI; palm = limb(P, w + (p(0, .034, 0) - w) * .22, p(-.002, .0330, -.004), [(0, .034, .023), (.5, .043, .019), (1, .046, .0165)], g, None, 2.6); d = smin(d, palm, .012)
    d = smin(d, ell(P, p(-.034, .010, -.026), (.019, .021, .030)), .014)                                                             # heel of the thumb
    th = np.minimum(limb(P, p(-.044, .010, -.026), p(-.053, -.012, -.004), [(0, .0160, .0160), (1, .0135, .0135)], g), limb(P, p(-.053, -.012, -.004), p(-.043, -.0275, .022), [(0, .0135, .0135), (1, .0108, .0108)], g)); d = smin(d, th, .010)
    d = smin(d, limb(P, p(-.030, .0455, -.004), p(.029, .0445, -.006), [(0, .0135, .0085), (.5, .0150, .0095), (1, .0125, .0080)], f), .007)          # knuckle guard
    back = nrm(ELB - w); cuff = limb(P, w + (p(0, .034, 0) - w) * .15, w + back * .085, [(0, .034, .026), (.25, .036, .030), (.6, .049, .046), (1, .055, .052)], g); cut = (P - (w + back * .085)) @ back; return np.maximum(smin(d, cuff, .015), cut)
HEEL, BALL, TOE = A([.166, .402, .322]), A([.196, .396, .165]), A([.206, .392, .088])
def boot_f(P):
    ax = nrm(TOE - HEEL); s_ = nrm(np.cross(ax, A([0, 1, 0]))); up = nrm(np.cross(s_, ax)); sd = nrm(KNE - ANK); kd = nrm(KNE - (HIP + ANK) / 2)
    ft = limb(P, HEEL + A([0, .008, -.018]), BALL, [(0, .035, .044), (.5, .039, .047), (1, .046, .036)], s_, None, 2.3); toe = limb(P, BALL, TOE, [(0, .046, .036), (.6, .042, .031), (1, .032, .025)], s_, None, 2.3); d = smin(ft, toe, .02)
    d = smin(d, limb(P, ANK - sd * .012, ANK + sd * .185, [(0, .046, .050), (.35, .052, .057), (1, .064, .070)], s_), .035); d = smin(d, limb(P, ANK + sd * .05 + kd * .046, ANK + sd * .17 + kd * .058, [(0, .024, .016), (1, .034, .018)], s_), .015)     # shin plate
    d = smin(d, ell(P, HEEL + up * .035 + ax * -.012, (.030, .036, .026)), .015); sole = -((P - (BALL - up * .034)) @ up); top = (P - (ANK + sd * .185)) @ sd; heel_ = -((P - (BALL - up * .034 + up * .0)) @ up); d = np.maximum(d, sole)
    slab = np.maximum(np.maximum(limb(P, HEEL - up * .036, TOE - up * .034, [(0, .036, .010), (.5, .037, .008), (.62, .046, .008), (1, .032, .006)], s_), 0 * d - 1), -((P - (BALL - up * .040)) @ up)); return np.maximum(np.minimum(d, slab), top)
def helmet_f(P):
    D = P - HEA; e = lambda c, r, k=2.: ell(D, A(c), r, None, k); d = e((0, .014, .008), (.124, .136, .155), 2.25); d = smin(d, e((0, -.072, -.062), (.094, .056, .100), 2.4), .045); d = smin(d, e((0, -.055, .050), (.104, .072, .092)), .04)
    d = smin(d, e((0, .058, .148), (.072, .016, .048)), .022); d = smin(d, e((0, -.085, -.150), (.040, .022, .022)), .025)          # tail fin, chin
    br = np.maximum(np.abs(np.arctan2(D[:, 0], -D[:, 2])) - 1.62, np.abs(D[:, 1] - .006 + .10 * D[:, 2] + .02) - .047); d = d + .0045 * np.clip(.5 - br / .012, 0, 1)      # eyeport sits lower than the shell
    bot = -(D[:, 1] + .118 - .10 * D[:, 2]); return np.maximum(d, bot)

# ---------------------------------------------------------------- atlas coordinates. Everything is computed on the right side; the left is its mirror
def chain_t(P, a, b, c):
    """0..1 along two bones"""
    t0 = np.clip(((P - a) @ (b - a)) / ((b - a) @ (b - a)), -.15, 1); t1 = np.clip(((P - b) @ (c - b)) / ((c - b) @ (c - b)), 0, 1.15); d0 = np.linalg.norm(P - a - t0[:, None] * (b - a), axis=1); d1 = np.linalg.norm(P - b - t1[:, None] * (c - b), axis=1); first = d0 <= d1
    ax = np.where(first[:, None], nrm(b - a), nrm(c - b)); o = np.where(first[:, None], a + t0[:, None] * (b - a), b + t1[:, None] * (c - b)); r = nrm(b - (a + c) / 2); u = nrm(r - ax * (ax @ r)[:, None]); w = np.cross(ax, u); R_ = P - o
    return np.where(first, t0 * .5, .5 + t1 * .5), np.arctan2((R_ * w).sum(1), (R_ * u).sum(1)) / (2 * math.pi) + .5
SPINE = [PEL - A([0, .10, -.09]), PEL, WAI, CHE, NEC, NEC + A([0, .08, -.055])]
def spine_t(P):
    S = A(SPINE); c = np.r_[0, np.cumsum(np.linalg.norm(np.diff(S, axis=0), axis=1))]; best = np.full(len(P), 9.); t = np.zeros(len(P)); o = np.zeros_like(P); ax = np.zeros_like(P)
    for i in range(len(S) - 1):
        d = S[i + 1] - S[i]; k = np.clip(((P - S[i]) @ d) / (d @ d), 0, 1); q = S[i] + k[:, None] * d; e = np.linalg.norm(P - q, axis=1); m = e < best; best = np.where(m, e, best); t = np.where(m, (c[i] + k * (c[i + 1] - c[i])) / c[-1], t); o[m] = q[m]; ax[m] = nrm(d)
    back = np.cross(np.broadcast_to(Xa, ax.shape), ax); back = back * np.sign(back[:, 1:2] + back[:, 2:3]); R_ = P - o; return 1 - t, np.arctan2(R_[:, 0], (R_ * back).sum(1)) / (2 * math.pi) + .5         # v down the back, u: back centre at .5
def uv_of(part, P):
    if part == "torso": v, u = spine_t(P); return np.stack([u, v], 1), 0
    if part in ("arm", "leg"): t, a = chain_t(P, *((SHO, ELB, WRI) if part == "arm" else (HIP, KNE, ANK))); return np.stack([np.clip(t, 0, 1), a], 1), 1
    if part == "helmet": D = P - HEA; return np.stack([np.arctan2(D[:, 0], -D[:, 2]) / (2 * math.pi) + .5, .5 - np.arctan2(D[:, 1], np.hypot(D[:, 0], D[:, 2])) / math.pi], 1), 0
    if part == "boot": return np.stack([(P[:, 2] - .04) / .36, 1 - (P[:, 1] - .34) / .36], 1), None
    g, u, f = hframe(); D = P - GRIP; return np.stack([(D @ g) / .20 + .5, .30 - (D @ f) / .30], 1), None
def to_atlas(part, uv, wrap):
    r = RECT[part]; q = uv.copy()
    for k in (0, 1): q[..., k] = PAD + q[..., k] * (1 - 2 * PAD) if k == wrap else .02 + q[..., k] * .96
    q = np.clip(q, .004, .996); return np.stack([r[0] + q[..., 0] * (r[2] - r[0]), r[1] + q[..., 1] * (r[3] - r[1])], -1)

def weights(P, part, left):
    """[n,4] bones and weights; P in mirrored (right-hand) space for limbs"""
    o = 10 if left else 4; Z = np.zeros((len(P), 16)); K = .016
    if part == "helmet": Z[:, 3] = 1
    elif part == "glove": f = limb(P, ELB, WRI, [(0, .05, .05), (1, .04, .04)], Xa); t = np.clip(((P - WRI) @ nrm(ELB - WRI)) / .05, 0, 1); Z[:, o + 2] = 1 - t; Z[:, o + 1] = t
    elif part == "boot": sd = nrm(KNE - ANK); sg = lambda a, b: np.linalg.norm(P - a - np.clip(((P - a) @ (b - a)) / ((b - a) @ (b - a)), 0, 1)[:, None] * (b - a), axis=1); t = np.clip((sg(HEEL + A([0, .02, 0]), TOE) - sg(ANK + sd * .035, ANK + sd * .2) + .025) / .05, 0, 1); t = t * t * (3 - 2 * t); Z[:, o + 5] = 1 - t; Z[:, o + 4] = t
    else:
        p, s, c, k = torso_parts(P); u, f = arm_parts(P); t, h = leg_parts(P); D = np.full((len(P), 16), 9.); D[:, 0], D[:, 1], D[:, 2], D[:, 3] = p, s, c, k + .004
        D[:, o], D[:, o + 1], D[:, o + 3], D[:, o + 4] = u, f, t, h
        if part == "torso":  D[:, [o + 1, o + 4]] = 9
        if part == "arm": D[:, [0, o + 3, o + 4]] = 9
        if part == "leg": D[:, [1, 2, 3, o, o + 1]] = 9
        D = D - D.min(1, keepdims=True); Z = np.exp(-D / K); Z[Z < .05] = 0
    b = np.argsort(-Z, axis=1)[:, :4]; w = np.take_along_axis(Z, b, 1); return b, w / w.sum(1, keepdims=True)

TRIS = dict(high=dict(body=7600, hand=1500, boot=800, helmet=1700), medium=dict(body=3700, hand=480, boot=340, helmet=850), low=dict(body=1200, hand=120, boot=90, helmet=280))
_cache = {}
def build(tier):
    T_ = TRIS[tier]; out = []; vx = dict(high=1., medium=1.15, low=1.5)[tier]
    def emit(co, no, t, part, left):
        P, N = co[t], no[t]; c = P.mean(1)
        uv, wrap = uv_of(part, P.reshape(-1, 3)); uv = uv.reshape(-1, 3, 2)
        if wrap is not None:                                                     # triangles over the seam: keep them in one piece
            x = uv[..., wrap]; big = np.ptp(x, 1) > .5; up_ = x.mean(1) > .5; x[big & up_] += (x[big & up_] < .5); x[big & ~up_] -= (x[big & ~up_] > .5); uv[..., wrap] = np.clip(x, -PAD * .98, 1 + PAD * .98)
        b, w = weights(P.reshape(-1, 3), part, left); U = to_atlas(part, uv, wrap)
        e1, e2, d1, d2 = P[:, 1] - P[:, 0], P[:, 2] - P[:, 0], U[:, 1] - U[:, 0], U[:, 2] - U[:, 0]; det = d1[:, 0] * d2[:, 1] - d2[:, 0] * d1[:, 1]; sg = np.sign(det + 1e-20)
        tu = nrm((e1 * d2[:, 1:2] - e2 * d1[:, 1:2]) * sg[:, None]); tv = nrm((e2 * d1[:, 0:1] - e1 * d2[:, 0:1]) * sg[:, None]); key = np.round(P.reshape(-1, 3) * 1e5).astype(np.int64); _, inv = np.unique(key, axis=0, return_inverse=True); inv = inv.reshape(-1); acc = np.zeros((inv.max() + 1, 3)); np.add.at(acc, inv, np.repeat(tu, 3, 0)); tn = acc[inv].reshape(-1, 3, 3)
        tn = nrm(tn - N * (tn * N).sum(-1, keepdims=True)); bt = np.cross(N, tn); wv = np.where((bt * -tv[:, None]).sum(-1).mean(1) >= 0, 1., -1.); TG = np.concatenate([tn, np.repeat(wv[:, None], 3, 1)[..., None]], -1); b, w = b.reshape(-1, 3, 4), w.reshape(-1, 3, 4)
        if part == "torso": lf = P.mean(1)[:, 0] < 0; b[lf] = np.where((b[lf] >= 4) & (b[lf] < 10), b[lf] + 6, b[lf])       # torso_parts and friends look at |x|
        cl = np.full(P.shape[:2], dict(helmet=1., boot=.5, glove=.5).get(part, 0.)); C = np.stack([np.ones(cl.shape), cl, cl * 0], -1)
        if left:
            P, N, TG = P * FL, N * FL, TG * A([-1, 1, 1, -1]); P, N, TG, U, b, w = [x[:, ::-1] for x in (P, N, TG, U, b, w)]
        out.append((P, N, U, C, TG, b, w))
    co, no, t = sdf_mesh(body_f, (-.50, .38, -.36), (.50, 1.42, .44), .0095 * vx, T_["body"]); c = co[t].mean(1); left = c[:, 0] < 0; q = np.where(left[:, None], c * FL, c)
    dt = np.min(torso_parts(q), 0); da = np.min(arm_parts(q), 0); dl = np.min(leg_parts(q), 0); part = np.argmin(np.stack([dt, da + .004, dl + .010], 1), 1)
    hid = (np.linalg.norm(q - ANK, axis=1) < .095) | ((np.linalg.norm(q - WRI, axis=1) < .045)) | ((q - HEA)[:, 1] > -.06) & (np.linalg.norm(q - HEA, axis=1) < .12)     # inside boot, glove, helmet
    log("rider body tris", len(t), "hidden", hid.sum())
    for i, nm in enumerate(("torso", "arm", "leg")):
        for L in (False, True):
            m = (part == i) & (left == L) & ~hid
            if not m.any(): continue
            tt = t[m]
            if nm == "torso": emit(co, no, tt, nm, False)
            else: emit(co * FL if L else co, no * FL if L else no, tt[:, ::-1] if L else tt, nm, L)
    for f, nm, lo, hi_, v, cnt in ((hand_f, "glove", GRIP + A([-.12, -.07, -.09]), GRIP + A([.12, .13, .22]), .0034, T_["hand"]), (boot_f, "boot", A([.09, .34, .03]), A([.30, .68, .42]), .006, T_["boot"])):
        co, no, t = sdf_mesh(f, lo, hi_, v * vx, cnt); emit(co, no, t, nm, False); emit(co, no, t, nm, True)
    co, no, t = sdf_mesh(helmet_f, HEA - A([.16, .16, .24]), HEA + A([.16, .19, .24]), .0068 * vx, T_["helmet"]); emit(co, no, t, "helmet", False)
    r = [np.concatenate([o[i] for o in out]) for i in range(7)]; f = np.cross(r[0][:, 1] - r[0][:, 0], r[0][:, 2] - r[0][:, 0]); log("rider", tier, len(r[0]), "inside out", int(((r[1] * f[:, None]).sum(2).mean(1) < 0).sum()))
    return dict(zip("VNUCTBW", r))
def textures(root, N=1024):
    """tex_rider: R second colour, G light colour, both = visor black; B = 1 minus seams. tex_rider_n: tangent-space normals from a height in mm"""
    img = np.zeros((N, N, 3)); img[..., 2] = 1; Hm = np.zeros((N, N)); nm = np.zeros((N, N, 3)); nm[...] = (.5, .5, 1); rng = np.random.default_rng(5)
    ss = lambda a, b, x: np.clip((x - a) / (b - a), 0, 1) ** 2 * (3 - 2 * np.clip((x - a) / (b - a), 0, 1))
    for part, r in RECT.items():
        x0, y0, x1, y1 = [round(v * N) for v in r]; w, h = x1 - x0, y1 - y0; X, Y = np.meshgrid((np.arange(w) + .5) / w, (np.arange(h) + .5) / h); wrap = dict(torso=0, helmet=0, arm=1, leg=1).get(part); un = lambda q, k: (q - PAD) / (1 - 2 * PAD) if k == wrap else (q - .02) / .96; u, v = un(X, 0), un(Y, 1)
        # millimetres per texel, roughly
        mu, mv = dict(torso=(900., 640.), arm=(555., 340.), leg=(900., 430.), helmet=(840., 420.), boot=(360., 360.), glove=(200., 300.))[part]; du, dv = mu / w, mv / h; px = max(du, dv)
        R_, G, B, Ht = np.zeros((h, w)), np.zeros((h, w)), np.ones((h, w)), np.zeros((h, w)); on = lambda d: np.clip(.5 - d / px, 0, 1)
        def seam(d, depth=1.4, stitch=None):
            nonlocal B, Ht
            B = np.minimum(B, 1 - .75 * on(np.abs(d) - 1.1)); Ht -= depth * np.exp(-(d / 2.2) ** 2)
            if stitch is not None: q = on(np.abs(np.abs(d) - 5.) - .6) * (np.sin(stitch * 2 * math.pi / 5.) > -.2); B = np.minimum(B, 1 - .35 * q); Ht -= .3 * q
        def paint(m, ch):
            nonlocal R_, G
            R_ = R_ * (1 - m); G = G * (1 - m)
            if ch in (0, 2): R_ = np.maximum(R_, m)
            if ch in (1, 2): G = np.maximum(G, m)
        def ribs(m, coord, per=9., dep=1.3): 
            nonlocal Ht, B
            Ht += m * dep * np.abs(np.sin(coord * math.pi / per)); B = np.minimum(B, 1 - .35 * m * (1 - np.abs(np.sin(coord * math.pi / per)) ** .5))
        def folds(m, a, b, amp, k=1.):
            nonlocal Ht
            ph = 1.7 * np.sin(b / 41. * k + 1.) + .9 * np.sin(b / 17. * k); Ht += m * amp * (1 - np.abs(np.sin(a / 24. * k + ph)) ** .7 + .5 * np.sin(a / 13. * k + 1.6 * ph))
        U_, V_ = u * mu, v * mv
        if part == "torso":
            a = np.abs(u - .5) * mu                                              # mm from the middle of the back
            yoke = v * 1.0 - (.30 - .10 * np.clip(a / 260, 0, 1)); lowr = .62 + .06 * np.cos(np.clip(a / 230, 0, 1) * math.pi)
            paint(on(np.maximum((v - .335 + a * .00042) * mv, -(a - 34))) * (a < 262), 0); paint(on(np.maximum(np.abs((v - .355 + a * .00042) * mv) - 5, 34 - a)) * (a < 262), 1)
            side = on(np.abs(a - 235 - 20 * np.sin(v * 5)) - 42) * (v > .30) * (v < .80); ribs(side, V_, 10.); seam(np.abs(a - 235 - 20 * np.sin(v * 5)) - 42, 1., V_)
            lum = on(np.maximum(np.abs((v - .66) * mv) - 34, a - 120)); ribs(lum, V_, 11., 1.6); seam(np.where(a < 125, np.abs((v - .66) * mv) - 34, 99), 1.)
            seam((v - .335 + a * .00042) * mv + 0 * a, 1.2, U_); seam((v - .755) * mv, 2.2, U_); belt = on(np.abs((v - .755) * mv) - 9); Ht += belt * 1.2
            seam(np.where(v > .755, a, 99), 1.2, V_); seam(np.where(v < .30, a - 34, 99), 1.); hp = on(np.maximum(a - 34, (v - .31) * mv)); ribs(hp * 0, V_)
            zip_ = (.5 - np.abs(u - .5)) * mu; seam(zip_, 1.6); B = np.minimum(B, 1 - .4 * on(np.abs(zip_ - 4) - 2) * (np.sin(V_ * 2.2) > 0))
            folds(ss(.42, .55, v) * (1 - ss(.70, .76, v)) * (1 - lum) * (1 - side), V_ + 18 * np.sin(a / 60.), U_, 1.5); folds(ss(.76, .82, v), V_, U_, 1.1); folds((1 - ss(.30, .42, v)) * (a > 60) * .6, U_, V_, 1.)
            pf = on(np.maximum(np.abs(a - 90) - 40, np.abs((v - .50) * mv) - 55)); dots = ((np.mod(U_, 7) - 3.5) ** 2 + (np.mod(V_, 7) - 3.5) ** 2 < 1.7) * pf; B = np.minimum(B, 1 - .6 * dots)
            t = text_mask((h, w), "ODYSSEY", w * .5, h * (.02 + .96 * .505), 30. / dv, .82 * dv / du); paint(t, 1)
        if part in ("arm", "leg"):
            c = np.abs(v - .5) * mv; tw = v * mv; L = part == "leg"             # c: mm from the outer line (elbow, knee side)
            if not L:
                paint(on(np.maximum(c - (78 - 60 * np.clip(u / .46, 0, 1)), (u - .44) * mu)), 0); paint(on(np.maximum(np.abs(c - (86 - 60 * np.clip(u / .46, 0, 1))) - 4, (u - .45) * mu)), 1)
                paint(on(np.maximum(np.abs(c - 6) - 20 + 14 * np.clip((u - .66) / .3, 0, 1), np.abs(u - .82) * mu - 90 + 0 * u)) * (u > .64), 0)
                seam(c - (78 - 60 * np.clip(u / .46, 0, 1)) - 14 + 0 * u, 1., U_)
                pad = np.hypot((u - .5) * mu / 52, c / 40) * 40 - 40; Ht += 2.2 * on(pad) * (1 - .3 * on(pad + 8)); seam(pad, 1.4, tw); paint(on(np.maximum(pad + 9, 0 * u)), 1)
                inner = ss(62, 78, c) * np.exp(-((u - .5) / .17) ** 2); ribs(ss(.45, .6, inner), U_, 9.); folds((1 - on(pad)) * (np.exp(-((u - .5) / .20) ** 2) + .5 * np.exp(-((u - .06) / .10) ** 2)) * (1 - ss(.45, .6, inner)), U_ + c * .35, tw, 2.0)
            else:
                out_ = (v - .5) * mv; paint(on(np.maximum(np.abs(out_ - 42 + 30 * u) - 24, np.maximum((.15 - u) * mu, (u - .40) * mu))), 0); paint(on(np.maximum(np.abs(out_ - 72 + 30 * u) - 4, np.maximum((.15 - u) * mu, (u - .40) * mu))), 1)
                pad = np.hypot((u - .53) * mu / 95, c / 58) * 58 - 58; Ht += 2.4 * on(pad); seam(pad, 1.6, tw); sl = np.hypot((u - .485) * mu / 40, (out_ - 26) / 30) * 30 - 30; paint(on(sl), 1); Ht += 2.5 * on(sl); seam(sl, 1.2)
                paint(on(np.maximum(np.abs(c) - 16, np.abs(u - .60) * mu - 34)) * (1 - on(sl)), 0)
                back = ss(105, 130, c) * np.exp(-((u - .5) / .14) ** 2); ribs(ss(.45, .6, back), U_, 11.); folds((1 - on(pad)) * (np.exp(-((u - .46) / .15) ** 2) + .7 * np.exp(-((u - .04) / .10) ** 2)), U_ + c * .3, tw, 2.2); seam(out_ + 62, 1.2, U_); seam(out_ - 100, 1.2, U_)
        if part == "helmet":
            az = (u - .5) * 2 * math.pi; el = (.5 - v) * math.pi; aa = np.abs(az); Dg = lambda q: q * 135
            vis = np.maximum(Dg(np.abs(el - .045 + .02 * aa ** 2) - (.330 - .10 * np.clip(aa - .9, 0, 9) ** 1.5)), Dg(aa - 1.46)); 
            sw = el - (.62 - .42 * np.clip((aa - .2) / 2.2, 0, 1)); paint(on(np.maximum(Dg(-sw), Dg(el - 1.32) * 0 - 1)) * (aa > .23), 0); paint(on(np.abs(Dg(sw) + 5) - 3.2) * (aa > .23), 1)
            paint(on(np.maximum(np.abs(Dg(el + .52 + .22 * (aa - 1))) - 11, Dg(.45 - aa))) * (aa < 2.6), 0); paint(on(np.abs(Dg(el + .52 + .22 * (aa - 1)) + 17) - 2.) * (aa > .45) * (aa < 2.6), 1)
            paint(on(vis), 2); seam(vis - 1.5, 1.6); pv = np.hypot(Dg(aa - 1.50) * .95, Dg(el - .02)) - 12; paint(on(pv), 2); seam(pv, 1.)
            for cx, cy, rw, rh in ((0, -.56, 26, 6), (.30, .98, 9, 14)): q = np.maximum(np.abs(Dg(aa - cx)) * np.cos(cy) - rw, np.abs(Dg(el - cy)) - rh); paint(on(q), 2); seam(q, 1.2)
            seam(Dg(el + .80), 1.); t = text_mask((h, w), "ODYSSEY", w * (PAD + (.5 + 2.05 / (2 * math.pi)) * (1 - 2 * PAD)), h * .60, 14. / dv, -dv / du); paint(t, 1); t = text_mask((h, w), "ODYSSEY", w * (PAD + (.5 - 2.05 / (2 * math.pi)) * (1 - 2 * PAD)), h * .60, 14. / dv, -dv / du); paint(t, 1)
        if part == "boot":
            z, y = u * .36 + .04, (1 - v) * .36 + .34; mm = 1000.
            sl = (y - .366) * mm; paint(on(np.maximum((.455 - y - (z - .20) * .35) * -mm, -(y - .40 + (z - .2) * .1) * mm)) * (z < .23) * 0, 0); seam(sl, 1.6); seam((y - .47 - (z - .27) * .30) * mm, 1.2, z * mm); seam((y - .53 - (z - .27) * .25) * mm, 1., z * mm)
            paint(on(np.maximum(np.abs((y - .435 + (z - .2) * .28) * mm) - 7, (z - .30) * mm)) * (z > .11), 0); paint(on(np.abs((y - .562 - (z - .27) * .25) * mm) - 9), 0); q = np.maximum(np.abs((z - .075) * mm) - 20, np.abs((y - .392) * mm) - 10); paint(on(q), 1); seam(q, 1.)
            ribs(on(np.maximum(np.abs((y - .50 - (z - .27) * .28) * mm) - 24, (z - .30) * mm)), y * mm, 9., 1.4)
        if part == "glove":
            g, f = (u - .5) * 200, (.30 - v) * 300; q = np.maximum(np.abs(g) - 41, np.abs(f + 4) - 9); paint(on(q), 1); seam(q, 1.4)
            for o in (-34, -12, 10.5, 32): q = np.maximum(np.abs(g - o) - 7, np.abs(f - 21) - 8); paint(on(q), 0); seam(q, .8)
            seam(np.where(f < -12, np.abs(g) - 24, 99), 1., f); seam(f + 66, 1.4, g); q = np.maximum(np.abs(f + 84) - 9, np.abs(g) - 60); paint(on(q), 0); seam(q, 1.2, g); ribs(on(np.maximum(np.abs(f + 48) - 13, np.abs(g) - 20)), f, 6., 1.)
        if part != "helmet": Ht += rng.normal(0, .10, (h, w))
        k = lambda q: (q + np.roll(q, 1, 1) + np.roll(q, -1, 1) + np.roll(q, 1, 0) + np.roll(q, -1, 0)) / 5
        Ht = k(Ht); gx, gy = np.gradient(Ht, axis=1) / du, np.gradient(Ht, axis=0) / dv; s = 1.; n_ = nrm(np.stack([-gx * s, gy * s, np.ones_like(gx)], -1)); nm[y0:y1, x0:x1] = n_ * .5 + .5; img[y0:y1, x0:x1] = np.stack([R_, G, B], -1)
    save_png(f"{root}/tex_rider.png", img); save_png(f"{root}/tex_rider_n.png", nm.reshape(N // 2, 2, N // 2, 2, 3).mean((1, 3))); log("rider textures")
