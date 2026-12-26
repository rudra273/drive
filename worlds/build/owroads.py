"""Road network: smooth centrelines, elevation profile, planar junctions with rounded corners, road meshes and collision strips.

Conventions: right = (-tz, tx). lat > 0 is right of the direction a -> b. y(lat) = y - lat * bank.
A junction is an exact plane out to every arm's `lead`, so no crossing, at any angle or slope, can have a step."""
from owutil import *
DS = 2.0; INSET = 1.2
CENTRE = dict(none=0, white=1, yellow=2, double=3)
# hw half width | walk pavement width (0 = shoulder) | sh shoulder width | r corner radius | grade max slope | l profile smoothing length (m)
# vd design speed (m/s, bank) | bmax max bank | surface collider meta | centre/edge/lanes markings | look 0 asphalt 1 dirt 2 cobble | stop: this road gives way when it meets a wider class
CLASSES = dict(
    highway=dict(hw=5.6, walk=0., sh=2.4, r=13., grade=.075, l=60., vd=34., bmax=.055, surface=0, centre='yellow', edge=1, lanes=1, look=0, rank=5),
    avenue=dict(hw=7.0, walk=3.6, sh=0., r=9., grade=.07, l=45., vd=0., bmax=0., surface=0, centre='double', edge=0, lanes=2, look=0, rank=4),
    street=dict(hw=4.5, walk=3.0, sh=0., r=7., grade=.10, l=35., vd=0., bmax=0., surface=0, centre='white', edge=0, lanes=1, look=0, rank=3),
    country=dict(hw=3.6, walk=0., sh=1.8, r=8., grade=.12, l=32., vd=20., bmax=.045, surface=0, centre='white', edge=1, lanes=1, look=0, rank=2),
    dirt=dict(hw=3.2, walk=0., sh=1.8, r=7., grade=.13, l=22., vd=12., bmax=.03, surface=2, centre='none', edge=0, lanes=1, look=1, rank=1),
)
# roads to other worlds (World.exit). The half width is that of the shared link tunnel, worlds/link_tunnel.gd: do not change one without the other
LINK = dict(hw=4.0, walk=0., sh=1.8, r=8., grade=.085, l=120., vd=24., bmax=.04, surface=0, centre='white', edge=1, lanes=1, look=0, rank=2, curve=1)
def rgt(t): return np.stack([-t[..., 1], t[..., 0]], -1)
class Edge: pass
class Net:
    even = False      # True: at uneven forks the wide corners get a larger radius, so a turn that starts at the mouth of a narrow road stays on it
    def __init__(s): s.nodes = {}; s.edges = []; s.exits = []; s.cls = {k: dict(v) for k, v in CLASSES.items()}
    def node(s, name, x, z, y=None, r=None): s.nodes[name] = dict(name=name, p=np.array([x, z], float), y=y, fixed=y is not None, r=r, arms=[])
    def road(s, a, b, cls, mids=(), **kw):
        e = Edge(); e.id = len(s.edges); e.a = a; e.b = b; e.cls = cls; c = dict(s.cls[cls]); c.update({k: v for k, v in kw.items() if k in c}); e.c = c
        e.mids = [tuple(q) for q in mids]; e.name = kw.get("name", "%s-%s" % (a, b)); e.tunnel = kw.get("tunnel", []); e.bridge = kw.get("bridge", []); e.smooth = kw.get("smooth", 14.); e.ys = kw.get("ys"); e.shape = kw.get("shape", []); e.ford = []; s.edges.append(e); return e
    # ---------------------------------------------------------------- plan view
    def layout(s):
        for e in s.edges:
            e.q = spline([s.nodes[e.a]['p']] + e.mids + [s.nodes[e.b]['p']], DS, e.smooth if e.mids else 0.)
            for nm, end in ((e.a, 0), (e.b, 1)): s.nodes[nm]['arms'].append(dict(e=e, end=end, hw=e.c['hw'], c=e.c))
        for n in s.nodes.values():
            A = n['arms']
            for a in A:
                q = a['e'].q if a['end'] == 0 else a['e'].q[::-1]; k = min(len(q) - 1, int((18 + a['c']['r'] + a['hw']) / DS)); d = q[k] - n['p']; a['u'] = d / np.linalg.norm(d)
            pr = sorted((np.degrees(np.arccos(np.clip(-A[i]['u'] @ A[j]['u'], -1, 1))) + 6 * abs(A[i]['c']['rank'] - A[j]['c']['rank']), i, j) for i in range(len(A)) for j in range(i)); used = set()
            for d, i, j in pr:      # arms that nearly continue each other become exactly collinear
                if d > 38 or i in used or j in used: continue
                used |= {i, j}; u = A[i]['u'] - A[j]['u']; u /= np.linalg.norm(u); A[i]['u'] = u; A[j]['u'] = -u
            for a in A: a['ang'] = np.arctan2(a['u'][1], a['u'][0])
            A.sort(key=lambda a: a['ang']); s._corners(n)
        for e in s.edges: s._lay(e)
    def add_exit(s, node, name, portal, d, mids, y, r=None):
        """a road from a finished junction to a tunnel mouth. The other roads keep every centimetre of their line and height: only the corners of the junction are filled anew"""
        s.cls.setdefault('link', dict(LINK)); n = s.nodes[node]; nm = 'exit ' + name; p = np.asarray(portal, float); d = np.asarray(d, float); s.node(nm, *p, y=y); x = s.nodes[nm]; x['g'] = np.zeros(2); x['link'] = True; keep = s.edges; s.edges = []
        e = s.road(node, nm, 'link', list(mids) + [tuple(p - d * q) for q in (60, 40, 20)], name=name, **({'r': r} if r else {})); s.edges = keep; e.id = len(s.edges) + len(s.exits); s.exits.append(e); e.q = spline([n['p']] + e.mids + [p], DS, e.smooth); n.setdefault('corners0', n.get('corners', [])); n.setdefault('arms0', [dict(q) for q in n['arms']])
        a = dict(e=e, end=0, hw=e.c['hw'], c=e.c); k = int((18 + e.c['r'] + a['hw']) / DS); u = e.q[k] - n['p']; a['u'] = u / np.linalg.norm(u); a['ang'] = np.arctan2(a['u'][1], a['u'][0]); n['arms'].append(a); x['arms'].append(dict(e=e, end=1, hw=e.c['hw'], c=e.c, u=-d, ang=np.arctan2(-d[1], -d[0])))
        n['arms'].sort(key=lambda a: a['ang']); s._corners(n); s._corners(x)
        for a in n['arms']:
            o = a['e']
            if o is e or o in s.exits: continue
            i = str(a['end']); lead = getattr(o, 'lead' + i); setattr(o, 'rcut' + i, getattr(o, 'rcut' + i, getattr(o, 'cut' + i))); setattr(o, 'cut' + i, a['cut'])
            if a['cut'] > lead + .1: print("WARNING exit %s: the junction grows past the flat part of %s (%.1f > %.1f m), choose another angle" % (name, o.name, a['cut'], lead))
        s._lay(e); return e
    def _lay(s, e):
        L = np.linalg.norm(np.diff(e.q, axis=0), axis=1).sum(); S = np.linspace(0, L, len(e.q)); p = e.q.copy()
        for end, nm in ((0, e.a), (1, e.b)):
            a = [a for a in s.nodes[nm]['arms'] if a['e'] is e and a['end'] == end][0]; d = S if end == 0 else L - S
            B = min(max(30., 1.1 * e.c['vd'] + 14), max(L * .5 - a['lead'], 8.)); w = smoothstep(a['lead'], a['lead'] + B, d)[:, None]
            p = (s.nodes[nm]['p'] + a['u'] * d[:, None]) * (1 - w) + p * w
        e.p = resample(p, DS); e.n = len(e.p); e.L = float(np.linalg.norm(np.diff(e.p, axis=0), axis=1).sum()); e.s = np.linspace(0, e.L, e.n)
        t = np.gradient(e.p, axis=0); e.t = t / np.linalg.norm(t, axis=1)[:, None]
        k = np.gradient(np.unwrap(np.arctan2(e.t[:, 1], e.t[:, 0])), e.s); e.k = smooth_open(k, 4.) if e.n > 12 else k
        for end, nm in ((0, e.a), (1, e.b)):
            a = [a for a in s.nodes[nm]['arms'] if a['e'] is e and a['end'] == end][0]
            if end == 0: e.cut0 = a['cut']; e.lead0 = a['lead']; e.t[e.s <= a['lead']] = a['u']
            else: e.cut1 = a['cut']; e.lead1 = a['lead']; e.t[e.L - e.s <= a['lead']] = -a['u']
        if e.L < e.cut0 + e.cut1 + 4: print("WARNING road %s is shorter than its two junctions" % e.name)
    def _corners(s, n):
        """corner curves between neighbouring arms (increasing angle = clockwise from above). Everything is in plan, relative to the node."""
        A = n['arms']; m = len(A); n['corners'] = []
        if m == 1: A[0]['cut'] = 0.; A[0]['lead'] = 8.; return
        for i in range(m):
            a, b = A[i], A[(i + 1) % m]; th = (b['ang'] - a['ang']) % (2 * np.pi)
            if m == 2 and th < 1e-6: th = 2 * np.pi
            if th < np.radians(33): print("WARNING junction %s: %.0f degrees between two arms, keep it over 35" % (n['name'], np.degrees(th)))
            ua, ub = a['u'], b['u']; ra, rb = rgt(ua), rgt(ub); ha, hb = a['hw'], b['hw']; r = n['r'] or min(a['c']['r'], b['c']['r'])
            Ea = ra * ha; Eb = -rb * hb
            if abs(th - np.pi) < .22:      # straight through: join, taper when the widths differ
                d = 3. + 3.5 * abs(ha - hb); da = db = d; h = d * .7; tt = None
            else:
                M = np.stack([ua, -ub], 1); ta, tb = np.linalg.solve(M, Eb - Ea); tt = (ta, tb)
                if th > np.pi: r = max(r, max(ha, hb) + 4.)
                T = r / abs(np.tan(th / 2)); da, db = ta + T, tb + T; h = 4 / 3 * np.tan(abs(np.pi - th) / 4) * r
            a['dr'] = da; b['dl'] = db; n['corners'].append(dict(a=a, b=b, da=da, db=db, h=h, th=th, Ea=Ea, Eb=Eb, tt=tt))
        for a in A: a['cut'] = max(a['dr'], a['dl'], a['hw'] * .5 + 1.5); a['lead'] = a['cut'] + 5.
        for c in n['corners']:
            if s.even and c['tt'] and c['th'] < np.pi:
                T = min(c['a']['cut'] - c['tt'][0], c['b']['cut'] - c['tt'][1]); r = min(T * abs(np.tan(c['th'] / 2)), 30.); T = r / abs(np.tan(c['th'] / 2))
                if c['tt'][0] + T > c['da']: c['da'] = c['tt'][0] + T; c['db'] = c['tt'][1] + T; c['h'] = 4 / 3 * np.tan(abs(np.pi - c['th']) / 4) * r
            a, b = c['a'], c['b']; p0 = c['Ea'] + a['u'] * c['da']; p3 = c['Eb'] + b['u'] * c['db']; p1 = p0 - a['u'] * c['h']; p2 = p3 - b['u'] * c['h']
            k = max(3, int(np.ceil(abs(np.pi - c['th']) / .16))) + 1; t = np.linspace(0, 1, k)[:, None]
            z = (1 - t) ** 3 * p0 + 3 * (1 - t) ** 2 * t * p1 + 3 * (1 - t) * t * t * p2 + t ** 3 * p3
            d = 3 * (1 - t) ** 2 * (p1 - p0) + 6 * (1 - t) * t * (p2 - p1) + 3 * t * t * (p3 - p2); d /= np.maximum(np.linalg.norm(d, axis=1), 1e-6)[:, None]
            ia = c['Ea'] + a['u'] * a['cut']; ib = c['Eb'] + b['u'] * b['cut']
            if a['cut'] - c['da'] > .05: z = np.vstack([ia, z]); d = np.vstack([-a['u'], d])
            else: z[0] = ia
            if b['cut'] - c['db'] > .05: z = np.vstack([z, ib]); d = np.vstack([d, b['u']])
            else: z[-1] = ib
            d[0] = -a['u']; d[-1] = b['u']      # exact mouth, exact match with the road mesh
            c['P'] = z; c['nout'] = np.stack([d[:, 1], -d[:, 0]], -1); f = np.r_[0, np.cumsum(np.linalg.norm(np.diff(z, axis=0), axis=1))]; c['f'] = f / f[-1]
            if np.dot(c['nout'][0], rgt(a['u'])) < 0: c['nout'] = -c['nout']
    # ---------------------------------------------------------------- elevation
    def profile(s, base):
        """base(x, z) = ground before roads. Smooth profiles under each class's max slope; planes at the junctions."""
        for n in s.nodes.values():
            if not n['fixed']:
                a = np.linspace(0, 2 * np.pi, 13)[:-1]; x = np.r_[n['p'][0], n['p'][0] + 25 * np.cos(a), n['p'][0] + 50 * np.cos(a)]; z = np.r_[n['p'][1], n['p'][1] + 25 * np.sin(a), n['p'][1] + 50 * np.sin(a)]; n['y'] = float(np.mean(base(x, z)))
        for _ in range(400):
            mx = 0
            for e in s.edges:
                a, b = s.nodes[e.a], s.nodes[e.b]; lim = .72 * e.c['grade'] * e.L; d = b['y'] - a['y']; o = abs(d) - lim
                if o > 0:
                    mx = max(mx, o); wa = 0 if a['fixed'] else 1; wb = 0 if b['fixed'] else 1
                    if wa + wb: a['y'] += np.sign(d) * o * wa / (wa + wb); b['y'] -= np.sign(d) * o * wb / (wa + wb)
            if mx < .01: break
        for e in s.edges:
            e.h = np.asarray(base(e.p[:, 0], e.p[:, 1]), float)
            if e.ys: e.h = np.interp(e.s / e.L, *zip(*e.ys))
            for a0, a1 in e.bridge + e.tunnel: k = (e.s > a0) & (e.s < a1); e.h[k] = np.interp(e.s[k], [a0, a1], [np.interp(a0, e.s, e.h), np.interp(a1, e.s, e.h)])
            e.y = s._solve(e, None)
        for n in s.nodes.values():
            A = n['arms']; n['g'] = np.zeros(2)
            if len(A) < 2: continue
            U = np.array([a['u'] for a in A]); m = []
            for a in A: y = a['e'].y if a['end'] == 0 else a['e'].y[::-1]; k = min(a['e'].n - 1, int((a['lead'] + 22) / DS)); m.append((y[k] - y[0]) / (k * DS))
            w = np.array([a['c']['rank'] for a in A], float); g = np.linalg.solve((U * w[:, None]).T @ U + np.eye(2) * .25, (U * w[:, None]).T @ np.array(m)); l = np.linalg.norm(g); n['g'] = g * min(1, .065 / max(l, 1e-9))
        worst = max(s._finish(e) for e in s.edges)
        s.total = sum(e.L for e in s.edges); print("roads: %.2f km in %d edges, %d junctions, steepest %.1f %%" % (s.total / 1000, len(s.edges), sum(len(n['arms']) > 2 for n in s.nodes.values()), worst * 100))
    def finish_exit(s, e, base):
        a, b = s.nodes[e.a], s.nodes[e.b]; e.h = np.asarray(base(e.p[:, 0], e.p[:, 1]), float); lim = .8 * e.c['grade'] * (e.L - e.lead0 - e.lead1)
        if b['y'] is None: q = e.L - e.s; b['y'] = float(np.clip(e.h[(q > 15) & (q < 50)].mean(), a['y'] - lim, a['y'] + lim))
        w = s._finish(e); print("exit %s: %.0f m of road, steepest %.1f %%, junction at %.2f m, tunnel floor at %.2f m" % (e.name, e.L, w * 100, a['y'], b['y']))
    def _finish(s, e):
        worst = 0
        e.y = s._solve(e, (s.nodes[e.a]['g'], s.nodes[e.b]['g'])); r = rgt(e.t)
        for q in getattr(e, 'shape', []):      # exact heights after smoothing: ("ford", metres along, height, flat half length, ramp) or ("bump", metres along, height, half length)
            d = np.abs(e.s - q[1]); e.y = e.y * smoothstep(q[3], q[3] + q[4], d) + q[2] * (1 - smoothstep(q[3], q[3] + q[4], d)) if q[0] == "ford" else e.y + q[2] * .5 * (1 + np.cos(np.pi * np.minimum(d / q[3], 1)))
            if q[0] == "ford": e.ford.append((q[1] - q[3], q[1] + q[3]))
        b = np.clip(smooth_open(e.k, 6.) * e.c['vd'] ** 2 / 9.81 * .45, -e.c['bmax'], e.c['bmax']) if e.c['bmax'] > 0 and e.n > 20 else np.zeros(e.n)
        if e.n > 20: b = smooth_open(b, 7.)      # S-bends roll over gently: the clipped value alone flips within 2 m
        for d, ld, nm in ((e.s, e.lead0, e.a), (e.L - e.s, e.lead1, e.b)): w = smoothstep(ld, ld + 32, d); b = b * w - (r @ s.nodes[nm]['g']) * (1 - w)
        e.bank = b; e.slope = np.gradient(e.y, e.s); worst = max(worst, np.abs(e.slope).max()); e.br = np.zeros(e.n, bool); e.tu = np.zeros(e.n, bool)
        for a0, a1 in e.bridge: e.br |= (e.s >= a0) & (e.s <= a1)
        for a0, a1 in e.tunnel: e.tu |= (e.s >= a0) & (e.s <= a1)
        if np.abs(e.slope).max() > .14: print("WARNING road %s is %.1f %% steep" % (e.name, np.abs(e.slope).max() * 100))
        R = 1 / max(np.abs(e.k).max(), 1e-6); lim = {5: 60, 4: 25, 3: 14, 2: 16, 1: 11}[e.c['rank']]
        if R < lim: print("NOTE road %s: tightest bend %.0f m radius" % (e.name, R))
        return worst
    def _solve(s, e, planes):
        if e.c.get('curve') and planes:      # exits: one cubic from the junction's plane to the level tunnel, whatever the ground does. They are driven fast, and a cutting or bank is cheap
            pa, pb = (s.nodes[q]['y'] + (e.p - s.nodes[q]['p']) @ g for q, g in zip((e.a, e.b), planes)); i, j = np.searchsorted(e.s, e.lead0 + 1), np.searchsorted(e.s, e.L - e.lead1 - 1); H = e.s[j] - e.s[i]; u = np.clip((e.s - e.s[i]) / H, 0, 1); m0 = (pa[i] - pa[i - 1]) / DS * H; m1 = (pb[j + 1] - pb[j]) / DS * H
            c = (2 * u ** 3 - 3 * u * u + 1) * pa[i] + (u ** 3 - 2 * u * u + u) * m0 + (3 * u * u - 2 * u ** 3) * pb[j] + (u ** 3 - u * u) * m1; k = np.arange(e.n); return np.where(k <= i, pa, np.where(k >= j, pb, c))
        st = 4; n = e.n; ix = np.unique(np.r_[np.arange(0, n, st), n - 1]); S = e.s[ix]; h = e.h[ix].copy(); g = e.c['grade'] * .88; ya, yb = s.nodes[e.a]['y'], s.nodes[e.b]['y']
        D = np.abs(S[:, None] - S[None]) * g; mid = ((h[None] + D).min(1) + (h[None] - D).max(1)) / 2
        mid = np.clip(mid, ya - g * S, ya + g * S); mid = np.clip(mid, yb - g * (S[-1] - S), yb + g * (S[-1] - S)); w = np.ones(len(S))
        ga, gb = planes if planes else (np.zeros(2),) * 2; fa = S <= (e.lead0 + 1 if planes else 0); fb = (S[-1] - S) <= (e.lead1 + 1 if planes else 0)
        pa = ya + (e.p[ix] - s.nodes[e.a]['p']) @ ga; pb = yb + (e.p[ix] - s.nodes[e.b]['p']) @ gb; mid[fa] = pa[fa]; w[fa] = 1e6; mid[fb] = pb[fb]; w[fb] = 1e6
        m = len(S); A = np.diag(w)
        if m > 4: Q = np.zeros((m - 2, m)); i = np.arange(m - 2); Q[i, i] = 1; Q[i, i + 1] = -2; Q[i, i + 2] = 1; A += Q.T @ Q * (e.c['l'] / 8. * .8) ** 4
        y = np.linalg.solve(A, w * mid)
        # cubic interpolation back to 2 m, then the leads exactly on their planes
        d = np.gradient(y, S); k = np.clip(np.searchsorted(S, e.s, 'right') - 1, 0, m - 2); H = S[k + 1] - S[k]; t = (e.s - S[k]) / H
        o = (2 * t ** 3 - 3 * t * t + 1) * y[k] + (t ** 3 - 2 * t * t + t) * H * d[k] + (-2 * t ** 3 + 3 * t * t) * y[k + 1] + (t ** 3 - t * t) * H * d[k + 1]
        if planes:
            o = smooth_open(o, 2.5) if n > 20 else o
            for nd, gg, dd, ld in ((s.nodes[e.a], ga, e.s, e.lead0), (s.nodes[e.b], gb, e.L - e.s, e.lead1)): pl = nd['y'] + (e.p - nd['p']) @ gg; q = smoothstep(ld, ld + 14, dd); o = pl * (1 - q) + o * q
        return o
    def at(s, e, S):
        """centre xyz, tangent, bank at distances S"""
        f = lambda a: np.interp(S, e.s, a); t = np.stack([f(e.t[:, 0]), f(e.t[:, 1])], -1); t /= np.linalg.norm(t, axis=1)[:, None]
        return np.stack([f(e.p[:, 0]), f(e.y), f(e.p[:, 1])], -1), t, f(e.bank)
    def plane(s, n, q): return n['y'] + (np.asarray(q) - n['p']) @ n['g']
    # ---------------------------------------------------------------- meshes
    def prof(s, c, special=False):
        """cross-section outside the road edge: three (offset, height) columns"""
        if special: return np.array([[.3, 0.], [.42, -.02], [.5, -.3]])
        if c['walk'] > 0: return np.array([[.16, .12], [c['walk'], .12], [c['walk'] + .12, -.35]])
        return np.array([[c['sh'] * .55, -.065], [c['sh'], -.17], [c['sh'] + .7, -.42]])
    def stations(s, e, tol, mx):
        """distances where a cross-section is needed: greedy, edge deviation under tol"""
        P, t, b = s.at(e, e.s); r = rgt(t); hw = e.c['hw']; W = np.concatenate([P + np.c_[r[:, 0] * q, -b * q, r[:, 1] * q] for q in (-hw, hw)], 1); a0, a1 = e.cut0, e.L - e.cut1
        fine = np.unique(np.round(np.r_[a0, e.s[(e.s > a0 + .3) & (e.s < a1 - .3)], a1], 4)); W = np.stack([np.interp(fine, e.s, W[:, k]) for k in range(6)], -1); must = np.zeros(len(fine), bool); must[[0, -1]] = True
        for q in [x for z in e.bridge + e.tunnel for x in z] + [a0 + 24, a1 - 24]: must[np.abs(fine - q).argmin()] = True
        fb = np.interp(fine, e.s, b); tw = max(tol * 4., .02) / hw * (1. if tol < .1 else 4.)   # a twisting quad must stay flat within ~5 mm
        o = [0]; i = 0; n = len(fine)
        while i < n - 1:
            j = i + 1
            while j + 1 < n and fine[j + 1] - fine[i] <= mx and not must[j]:
                u = ((fine[i:j + 2] - fine[i]) / (fine[j + 1] - fine[i]))[:, None]
                if np.abs(W[i:j + 2] - (W[i] * (1 - u) + W[j + 1] * u)).max() > tol or np.ptp(fb[i:j + 2]) > tw: break
                j += 1
            o.append(j); i = j
        return fine[o]
    def section(s, e, S, lats=None):
        """V[len(S), cols, 3], signed lat per column, normals"""
        P, t, b = s.at(e, S); r = rgt(t); hw = e.c['hw']; n = np.stack([b * r[:, 0], np.ones(len(S)), b * r[:, 1]], -1); sl = np.interp(S, e.s, e.slope); n[:, 0] -= sl * t[:, 0]; n[:, 2] -= sl * t[:, 1]; n /= np.linalg.norm(n, axis=1)[:, None]
        sp = np.interp(S, e.s, (e.br | e.tu).astype(float)) > .5; pf = np.where(sp[:, None, None], s.prof(e.c, True)[None], s.prof(e.c)[None])
        lift = np.zeros(len(S))       # dead ends sink into the ground
        for nm, d in ((e.a, S), (e.b, e.L - S)):
            if len(s.nodes[nm]['arms']) == 1 and not s.nodes[nm].get('link'): lift = np.minimum(lift, -.16 * smoothstep(5, 0, d))
        inn = lats if lats is not None else [-hw, -(hw - INSET), 0., hw - INSET, hw]; C = []; LT = []
        for k in (2, 1, 0): C.append(P + np.stack([-r[:, 0] * (hw + pf[:, k, 0]), b * hw + pf[:, k, 1], -r[:, 1] * (hw + pf[:, k, 0])], -1)); LT.append(-hw - pf[:, k, 0])
        for q in inn: C.append(P + np.stack([r[:, 0] * q, -b * q, r[:, 1] * q], -1)); LT.append(np.full(len(S), q))
        for k in (0, 1, 2): C.append(P + np.stack([r[:, 0] * (hw + pf[:, k, 0]), -b * hw + pf[:, k, 1], r[:, 1] * (hw + pf[:, k, 0])], -1)); LT.append(hw + pf[:, k, 0])
        V = np.stack(C, 1); V[..., 1] += lift[:, None]; return V, np.stack(LT, 1), n
    def attrs(s, e, S, LT):
        """uv (lat, s), uv2 (hw, class + stop flags), colour (mouth distance, 0, solid centre line, indoor)"""
        m = LT.shape; da = S - e.cut0; db = e.L - e.cut1 - S; ja = len(s.nodes[e.a]['arms']) > 2; jb = len(s.nodes[e.b]['arms']) > 2
        mouth = np.where(da < db, np.clip(da / 24., 0, 1) * .5 if ja else .5, 1 - np.clip(db / 24., 0, 1) * .5 if jb else .5)
        k = np.interp(S, e.s, np.abs(e.k)); solid = smoothstep(.004, .009, k); fl = 0.
        for nm, j, q in ((e.a, ja, .25), (e.b, jb, .5)):
            if j and max(a['c']['rank'] for a in s.nodes[nm]['arms'] if a['e'] is not e) > e.c['rank'] or (j and e.c['walk'] > 0): fl += q
        idx = list(s.cls).index(e.cls) + fl; ind = np.interp(S, e.s, e.tu.astype(float)) > .5
        dead = np.zeros(len(S))
        for nm, d in ((e.a, S), (e.b, e.L - S)):
            if len(s.nodes[nm]['arms']) == 1 and not s.nodes[nm].get('link'): dead = np.maximum(dead, .5 * smoothstep(14, 0, d))
        B = lambda q: np.broadcast_to(np.asarray(q)[:, None], m)
        return np.stack([LT, B(S)], -1), np.stack([np.full(m, e.c['hw']), np.full(m, idx)], -1), np.stack([B(mouth), np.zeros(m), B(solid), np.where(B(ind), 1., B(dead))], -1)
    def meshes(s, tiles, soups, strips, far=.22, tol=.015):
        for e in s.edges + s.exits:
            for lod, tl, mx in ((0, tol, 12.), (1, far, 60.)):
                S = s.stations(e, tl, mx); V, LT, n = s.section(e, S)
                if lod == 1: V = V[:, [1, 5, 9]]; LT = LT[:, [1, 5, 9]]
                uv, uv2, c = s.attrs(e, S, LT); tiles.strip('road', lod, V, np.repeat(n[:, None], V.shape[1], 1), uv, c, uv2)
            S = s.stations(e, .004, 10.); S[0] -= .04; S[-1] += .04; V, LT, n = s.section(e, S); V = V[:, [0, 1, 2, 3, 5, 7, 8, 9, 10]]; k = 1 if e.c['walk'] > 0 else 2; f = e.c['surface']
            sk = [k, k, k, f, f, k, k, k]
            if not getattr(e, 'ford', None): strips.append(dict(v=V.reshape(-1, 3), c=9, s=sk)); continue
            for a0, a1, wet in s._wet(e, S[0], S[-1]):      # under water the same strip carries surface 6: gravel for the tyres, meta `water` for effects
                i = np.unique(np.r_[a0, S[(S > a0 + .3) & (S < a1 - .3)], a1]); V, _, _ = s.section(e, i); strips.append(dict(v=V[:, [0, 1, 2, 3, 5, 7, 8, 9, 10]].reshape(-1, 3), c=9, s=[6] * 8 if wet else sk))
        for n in s.nodes.values(): s._junction(n, tiles, soups)
    def _wet(s, e, a, b):
        o = []; q = a
        for x0, x1 in sorted(e.ford): o += [(q, x0, False), (x0, x1, True)]; q = x1
        return o + [(q, b, False)]
    def _junction(s, n, tiles, soups):
        A = n['arms']
        if len(A) < 2: return
        major = max(A, key=lambda a: a['c']['rank']); idx = list(s.cls).index(major['e'].cls); hw = major['c']['hw']; g = n['g']; nrm = np.array([-g[0], 1, -g[1]]); nrm /= np.linalg.norm(nrm); surf = major['c']['surface']
        Y = lambda q: np.c_[q[:, 0] + n['p'][0], n['y'] + q @ g, q[:, 1] + n['p'][1]]
        near = MB(); fr = MB(); loop = []; dl = []; floop = []; col = {}
        def soup(sf, a, b): col.setdefault(sf, []).append((a, b))
        for c in n['corners']:
            P = c['P']; o = c['nout']; Q = P - o * INSET; m = len(P); ca, cb = c['a']['c'], c['b']['c']; f = smoothstep(.15, .85, c['f'])[:, None]; pa, pb = s.prof(ca), s.prof(cb)
            Q[0] = c['a']['u'] * c['a']['cut'] + rgt(c['a']['u']) * (ca['hw'] - INSET); Q[-1] = c['b']['u'] * c['b']['cut'] - rgt(c['b']['u']) * (cb['hw'] - INSET)
            edge = 1. if ca['edge'] and cb['edge'] else 0.; dust = np.where(c['f'] < .5, 1. if int(ca['look']) == 1 else 0., 1. if int(cb['look']) == 1 else 0.) if surf != 2 else np.zeros(m)
            rows = [(Q, 0., hw - INSET), (P, 0., hw)] + [(P + o * (pa[k, 0] * (1 - f) + pb[k, 0] * f), pa[k, 1] * (1 - f) + pb[k, 1] * f, hw + pa[k, 0] * (1 - f[:, 0]) + pb[k, 0] * f[:, 0]) for k in range(3)]
            V = []; U = []
            for q, dy, lt in rows: y = Y(q); y[:, 1] = Y(P)[:, 1] if q is not Q and q is not P else y[:, 1]; y[:, 1] += np.asarray(dy).ravel() if np.ndim(dy) else dy; V.append(y); U.append(np.broadcast_to(lt, m))
            V = np.stack(V); U = np.stack(U); r = len(rows); wk = idx if major['c']['walk'] > 0 or max(ca['walk'], cb['walk']) == 0 else list(s.cls).index((c['a'] if ca['walk'] > 0 else c['b'])['e'].cls)
            C = np.zeros((r, m, 4)); C[..., 1] = 1; C[..., 2] = edge; C[:2, :, 3] = dust * .45
            near.grid(V, nrm, np.stack([U, np.zeros_like(U)], -1), C, np.stack([np.full_like(U, hw), np.full_like(U, float(wk))], -1))
            ks = 1 if max(ca['walk'], cb['walk']) > 0 else 2
            soup(surf, V[0], V[1])
            for k in range(1, 4): soup(ks, V[k], V[k + 1])
            loop.append(Y(Q)); dl.append(dust * .45); q = P + o * .6; floop.append(Y(q[[0, m // 2, -1]]))
        for lp, mb, d in ((loop, near, dl), (floop, fr, None)):
            R = np.vstack(lp); m = len(R); ctr = np.array([[n['p'][0], n['y'], n['p'][1]]]); V = np.vstack([ctr, R]); i = np.arange(m); T = np.stack([np.zeros(m, int), 1 + i, 1 + (i + 1) % m], -1); C = np.zeros((m + 1, 4)); C[:, 1] = 1
            if d is not None: C[1:, 3] = np.concatenate(d)
            mb.add(V, nrm, np.array([[0, 0.]]), T, C, np.array([[hw, float(idx)]]))
            if mb is near: soups.append(dict(surface=surf, f=V[T.ravel()]))
        for sf, L in col.items():
            f = []
            for a, b in L: f.append(np.stack([a[:-1], b[:-1], b[1:], a[:-1], b[1:], a[1:]], 1).reshape(-1, 3))
            soups.append(dict(surface=sf, f=np.vstack(f)))
        tiles.mesh('road', 0, near, n['p']); tiles.mesh('road', 1, fr, n['p'])
        n['R'] = max(np.linalg.norm(c['P'], axis=1).max() for c in n['corners'])
    # ---------------------------------------------------------------- lookups
    def samples(s, bridges=False, exits=False):
        """2 m samples of the open road (x, y, z, slope vector, bank, right, hw, edge id), plus junction corners. exits: with the roads to other worlds"""
        o = []
        for e in s.edges + (s.exits if exits else []):
            k = np.ones(e.n, bool) if bridges else ~(e.br | e.tu); r = rgt(e.t); pf = e.c['walk'] if e.c['walk'] > 0 else 0.
            o.append(np.c_[e.p[:, 0], e.y, e.p[:, 1], e.t, e.slope, e.bank, np.full(e.n, e.c['hw']), np.full(e.n, e.id), np.full(e.n, pf), np.full(e.n, int(e.c['look']) == 1), e.s][k])
        for n in s.nodes.values():
            for c in n.get('corners', []) if exits else n.get('corners0', n.get('corners', [])):
                q = np.vstack([c['P'] * f for f in (1., .8, .6)]); m = len(q); A0 = (n['arms'] if exits else n.get('arms0', n['arms']))[0]; u = np.tile(A0['u'], (m, 1)); e = A0['e']; pf = max(c['a']['c']['walk'], c['b']['c']['walk'])
                o.append(np.c_[q[:, 0] + n['p'][0], n['y'] + q @ n['g'], q[:, 1] + n['p'][1], u, np.full(m, u[0] @ n['g']), np.full(m, -(rgt(u[0]) @ n['g'])), np.full(m, .01), np.full(m, e.id), np.full(m, pf), np.zeros(m), np.zeros(m)])
        return np.vstack(o)
    def route(s, names):
        """closed loop through node names -> dict of 2 m samples; turns inside junctions are bezier curves"""
        rc = lambda e, i: getattr(e, 'rcut%d' % i, getattr(e, 'cut%d' % i))      # an added exit must not move the racing line
        pts = []; hw = []; m = len(names); legs = []
        for i in range(m):
            a, b = names[i], names[(i + 1) % m]; c = [e for e in s.edges if {e.a, e.b} == {a, b}]
            if not c: raise SystemExit("route: no road %s-%s" % (a, b))
            legs.append((c[0], c[0].a == a))
        for i, (e, fw) in enumerate(legs):
            c0, c1 = (rc(e, 0), rc(e, 1)) if fw else (rc(e, 1), rc(e, 0)); S = np.arange(c0, e.L - c1, 1.) if fw else np.arange(e.L - c0, c1, -1.); S = np.r_[S, (e.L - c1) if fw else c1]; P, t, b = s.at(e, S); pts.append(P); hw.append(np.full(len(P), e.c['hw']))
            e2, fw2 = legs[(i + 1) % m]; q, t2, _ = s.at(e2, np.array([rc(e2, 0) if fw2 else e2.L - rc(e2, 1)])); t1 = t[-1] * (1 if fw else -1); t2 = t2[0] * (1 if fw2 else -1); p0 = P[-1]; p3 = q[0]
            n = s.nodes[e.b if fw else e.a]; d = np.linalg.norm(p3 - p0) * (.40 if abs(t1 @ t2) < .95 else .33); T = np.linspace(0, 1, max(4, int(np.linalg.norm(p3 - p0))))[1:-1, None]; a0 = p0[[0, 2]]; a3 = p3[[0, 2]]
            x = (1 - T) ** 3 * a0 + 3 * (1 - T) ** 2 * T * (a0 + t1 * d) + 3 * (1 - T) * T * T * (a3 - t2 * d) + T ** 3 * a3; pts.append(np.c_[x[:, 0], s.plane(n, x), x[:, 1]]); hw.append(np.full(len(x), min(e.c['hw'], e2.c['hw'])))
        P = np.vstack(pts); H = np.concatenate(hw); d = np.linalg.norm(np.roll(P, -1, 0) - P, axis=1); S = np.r_[0, np.cumsum(d)]; L = S[-1]; k = int(round(L / 2)); q = np.arange(k) * L / k; PP = np.vstack([P, P[:1]])
        p = np.stack([np.interp(q, S, PP[:, c]) for c in range(3)], -1); hw = np.interp(q, S, np.r_[H, H[0]]); t = np.roll(p, -1, 0) - np.roll(p, 1, 0); t /= np.linalg.norm(t, axis=1)[:, None]
        # bank from the closest road sample
        R = s.samples(True); bank = np.empty(k)
        for a in range(0, k, 500): dd = (p[a:a + 500, None, 0] - R[:, 0]) ** 2 + (p[a:a + 500, None, 2] - R[:, 2]) ** 2; j = dd.argmin(1); r0 = rgt(R[j, 3:5]); gv = R[j, 3:5] * R[j, 5:6] - r0 * R[j, 6:7]; bank[a:a + 500] = -(gv * rgt(t[a:a + 500][:, [0, 2]])).sum(1)
        print("route: %.2f km" % (L / 1000)); return dict(p=p, t=t, hw=hw, bank=bank, ds=float(L / k), L=float(L))
