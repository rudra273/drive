"""Structures that follow a road (bridge, tunnel, guard rail, wires) and small ready-made prop meshes. Mixed into World."""
from owutil import *
from owroads import rgt
CONC = (.80, .78, .74, 1.); STEEL = (.60, .61, .62, 1.); WOOD = (.40, .31, .24, 1.)
def _extrude(mb, P, t, b, prof, col, layer=6., uvs=1., closed=False, a=None):
    """sweep a cross-section [(lat, height), ...] along the road, flat shaded. Visible side is on the left when walking along the profile. a: per station colour alpha"""
    r = rgt(t); s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]; n = len(P); q = list(prof) + ([prof[0]] if closed else []); u = 0.
    for (l0, h0), (l1, h1) in zip(q[:-1], q[1:]):
        w = np.hypot(l1 - l0, h1 - h0)
        if w < 1e-6: continue
        nl, nh = -(h1 - h0) / w, (l1 - l0) / w; V = np.stack([np.stack([P[:, 0] + r[:, 0] * l, P[:, 1] + h - b * l, P[:, 2] + r[:, 1] * l], -1) for l, h in ((l0, h0), (l1, h1))], 1); N_ = np.stack([r[:, 0] * nl, np.full(n, nh), r[:, 1] * nl], -1)[:, None].repeat(2, 1)
        U = np.stack([s[:, None].repeat(2, 1), np.broadcast_to([u, u + w], (n, 2))], -1) * uvs; u += w; C = np.empty((n, 2, 4)); C[:] = col
        if a is not None: C[..., 3] = np.asarray(a)[:, None]
        f = np.dot(np.cross(V[1, 1] - V[0, 0], V[1, 0] - V[0, 0]), N_[0, 0]) < 0; mb.grid(V, N_, U, C, (layer, 0.), flip=f)
def _posts(e, a0, a1, step): m = max(int(round((a1 - a0) / step)), 1); return np.linspace(a0, a1, m + 1)

class Structures:
    # ------------------------------------------------ along a road
    def structures(s, pier=22., parapet=.78, col=CONC, rails=True, skip=()):
        """builds every bridge and tunnel of the network. Call once, after carve(). skip: classes whose bridges the world builds itself"""
        for e in s.net.edges:
            for a0, a1 in e.bridge:
                if e.cls in skip: continue
                s._bridge(e, a0, a1, pier, parapet, col)
                if rails:
                    for sd in (-1, 1): s.guard_rail(e, a0 - 26, a0 + .3, sd, near=e.c['hw'] + .46, end=1); s.guard_rail(e, a1 - .3, a1 + 26, sd, near=e.c['hw'] + .46, end=-1)
            for a0, a1 in e.tunnel: s._tunnel(e, a0, a1, col)
    def _bridge(s, e, a0, a1, pier, ph, col):
        S = _posts(e, a0, a1, 4.); P, t, b = s.net.at(e, S); hw = e.c['hw']; i, o = hw + .30, hw + .64; r = rgt(t)
        for lod, st in ((0, 1), (1, 3)):
            k = np.unique(np.r_[np.arange(0, len(S), st), len(S) - 1]); mb = MB()
            for sd in (1, -1):      # inner face, top, outer face
                q = [(i * sd, -.1), (i * sd, ph), (o * sd, ph), (o * sd, -1.15)]; _extrude(mb, P[k], t[k], b[k], q if sd > 0 else q[::-1], col)
            _extrude(mb, P[k], t[k], b[k], [(o, -1.15), (-o, -1.15)], tuple(np.array(col) * (.7, .7, .7, 1)))
            for j, d in ((0, -1), (-1, 1)):      # parapet ends and abutments
                T = np.array([t[j, 0], 0, t[j, 1]]) * d; R = np.array([r[j, 0], 0, r[j, 1]])
                for sd in (1, -1): mb.box(P[j] + R * sd * (i + o) / 2 + [0, ph / 2 - .5 - b[j] * sd * o, 0] - T * .1, R * .19, (0, ph / 2 + .55, 0), T * .3, col, uvs=1., uv2=(6, 0))
                mb.box(P[j] + [0, -3.6, 0] - T * .8, R * (o - .1), (0, 2.6, 0), T * .7, tuple(np.array(col) * (.86, .86, .86, 1)), uvs=1., uv2=(6, 0))
            for q in _posts(e, a0, a1, pier)[1:-1]:
                p, tt, _ = s.net.at(e, np.array([q])); g = float(s.ground(p[0, 0], p[0, 2])); h = p[0, 1] - 1.1 - g + 1.5
                if h < 3.5: continue
                R = np.array([rgt(tt[0])[0], 0, rgt(tt[0])[1]]); T = np.array([tt[0, 0], 0, tt[0, 1]])
                for sd in (-.55, .55): mb.box(p[0] + R * sd * hw + [0, -1.1 - h / 2, 0], R * .55, (0, h / 2, 0), T * .55, col, uvs=1., uv2=(6, 0))
                mb.box(p[0] + [0, -1.55, 0], R * (hw * .85), (0, .45, 0), T * .75, col, uvs=1., bottom=True, uv2=(6, 0))
            s.tiles.mesh('struct', lod, mb, P[len(P) // 2, [0, 2]])
            if lod == 0: s.solid(mb)
    def _tunnel(s, e, a0, a1, col):
        S = _posts(e, a0, a1, 6.); P, t, b = s.net.at(e, S); hw = e.c['hw'] + .42; n = 9; an = np.linspace(0, np.pi, n); arch = [(hw * np.cos(q), 3.9 + 2.75 * np.sin(q)) for q in an]; prof = [(hw, -.35)] + arch + [(-hw, -.35)]
        dev = np.abs((P[:, [0, 2]] - P[0, [0, 2]]) @ rgt(np.array(P[-1, [0, 2]] - P[0, [0, 2]]) / np.linalg.norm(P[-1, [0, 2]] - P[0, [0, 2]]))).max()
        if dev > .5: print("WARNING tunnel on %s bends %.1f m, keep it straight" % (e.name, dev))
        d = np.minimum(S - a0, a1 - S); al = np.clip(.75 - d / 16., 0, .75); mb = MB(); _extrude(mb, P, t, b * 0, prof, tuple(np.array(col) * (.8, .78, .74, 1)), a=al); sol = MB(); _extrude(sol, P, t, b * 0, prof, col)
        for sd in (1, -1): _extrude(mb, P, t, b * 0, [(sd * (hw - .03), 3.05), (sd * (hw - .03), 3.3)][::sd], (.95, .80, .55, 0.), uvs=.2)      # light strip
        a = mb.out(); a[3] = a[3].copy(); k = np.abs(a[4][:, 1] - .80) < 1e-4; k &= a[4][:, 3] < .01; a[3][k, 1] = .9
        pm = MB()
        for j, dd in ((0, -1), (-1, 1)): s._portal(pm, P[j], t[j] * dd, hw, prof, an, col)
        s.tiles.mesh('struct', 0, a, P[len(P) // 2, [0, 2]]); s.tiles.mesh('struct', 1, a, P[len(P) // 2, [0, 2]])
        for l in (0, 1): s.tiles.mesh('struct', l, pm, P[len(P) // 2, [0, 2]])
        s.solid(sol); s.solid(pm)
    def _portal(s, pm, p, t, hw, prof, an, col, deep=0.):
        """a block 1.6 m thick with the arch cut out. p: floor centre, t: horizontal direction out of the tunnel"""
        o, H = hw + 2.6, 9.2
        T = np.array([t[0], 0, t[1]]); R = np.array([-t[1], 0, t[0]]); f = p + T * 1.2; q0 = np.array(prof); lx = np.r_[hw, [hw * np.cos(q) for q in an], -hw]
        out = np.array([(o, -1.2), (o, 3.9)] + [(np.clip(np.cos(q) * 2.2, -1, 1) * o, min(3.9 + 8. * np.sin(q), H)) for q in an[1:-1]] + [(-o, 3.9), (-o, -1.2)]); W = lambda q, base: base + R * q[:, :1] + np.array([0, 1, 0]) * q[:, 1:]
        V = np.stack([W(q0, f), W(out, f)], 1); fl = np.dot(np.cross(V[3, 1] - V[2, 0], V[3, 0] - V[2, 0]), T) < 0; pm.grid(V, T, np.stack([q0, out], 1), col, (6, 0), flip=fl)
        back = p - T * .4; mid = np.stack([np.r_[f + R * 0, 0][:3]] * 1)
        for A, B, sg in ((q0, q0, -1), (out, out, 1)):      # inside of the arch, outside of the block
            V = np.stack([W(A, f), W(B, back if not deep else p if sg < 0 else p - T * deep)], 1); c = np.array([0, 3.]); nn = np.diff(A, axis=0)
            for m in range(len(A) - 1):
                nv = np.array([nn[m, 1], -nn[m, 0]]); l = np.linalg.norm(nv)
                if l < 1e-6: continue
                nv /= l; nv = nv if np.dot(nv, (A[m] + A[m + 1]) / 2 - c) * sg > 0 else -nv; N3 = R * nv[0] + np.array([0, nv[1], 0]); c4 = [V[m, 0], V[m, 1], V[m + 1, 1], V[m + 1, 0]]
                if np.dot(np.cross(c4[3] - c4[0], c4[1] - c4[0]), N3) < 0: c4 = c4[::-1]
                pm.quad(*c4, ((0, 0), (1.6, 0), (1.6, l), (0, l)), col, (6, 0))
    def _portal_at(s, x):
        """mouth of an exit tunnel, with wing walls that hold the cutting. The tube itself is worlds/link_tunnel.gd"""
        hw = LINK_IN; an = np.linspace(0, np.pi, 9); prof = [(hw, -.35)] + [(hw * np.cos(q), 3.9 + 2.75 * np.sin(q)) for q in an] + [(-hw, -.35)]; col = tuple(x['col'] or CONC); p = np.array([x['p'][0], x['y'], x['p'][1]]); pm = MB(); s._portal(pm, p, -x['d'], hw, prof, an, col, 6.)
        s.tiles.mesh('struct', None, pm, x['p']); s.solid(pm)
    def guard_rail(s, e, a0, a1, side, near=None, end=0, col=STEEL):
        """steel rail beside a road from a0 to a1 (metres along it), side +1 right. near: offset at the bridge; end: which end (1 last, -1 first) meets the bridge"""
        a0 = max(a0, e.cut0 + 14); a1 = min(a1, e.L - e.cut1 - 14)
        if a1 - a0 < 5: return
        S = _posts(e, a0, a1, 4.); P, t, b = s.net.at(e, S); off = np.full(len(S), e.c['hw'] + e.c['sh'] * .8)
        if near is not None: w = np.abs(S - (S[-1] if end > 0 else S[0])); off = near + (off - near) * smoothstep(0, 18, w)
        r = rgt(t); Q = P + np.stack([r[:, 0] * off * side, -b * off * side, r[:, 1] * off * side], -1); g = s.ground(Q[:, 0], Q[:, 2]); onb = np.interp(S, e.s, e.br.astype(float)) > .5; y = np.where(onb, Q[:, 1], np.maximum(g, Q[:, 1] - .35)); Q[:, 1] = y; z = b * 0; mb = MB()
        k = np.minimum(np.minimum(S - S[0], S[-1] - S) / 4., 1.); 
        if near is not None: k = np.minimum((S - S[0] if end > 0 else S[-1] - S) / 4., 1.)
        Q[:, 1] -= .62 * (1 - k)      # free ends go down into the ground
        w_ = [(0, .42), (-.06, .50), (0, .58), (-.06, .66), (0, .74)]; w_ = [(x * side, h) for x, h in w_]; _extrude(mb, Q, t, z, w_ if side < 0 else w_[::-1], col, uvs=0.); _extrude(mb, Q, t, z, (w_ if side > 0 else w_[::-1]), tuple(np.array(col) * (.7, .7, .7, 1)), uvs=0.)
        for q, tt in zip(Q, t): R = np.array([rgt(tt)[0], 0, rgt(tt)[1]]) * side; mb.box(q + R * .10 + [0, .05, 0], R * .05, (0, .68, 0), np.array([tt[0], 0, tt[1]]) * .05, tuple(np.array(col) * (.8, .8, .8, 1)))
        s.tiles.mesh('prop', 0, mb, Q[len(Q) // 2, [0, 2]]); far = MB(); _extrude(far, Q[::2] if len(Q) % 2 else Q[[0, -1]], t[::2] if len(Q) % 2 else t[[0, -1]], z[::2] if len(Q) % 2 else z[[0, -1]], [(0, .42), (0, .74)], col, uvs=0.); s.tiles.mesh('prop', 1, far, Q[len(Q) // 2, [0, 2]])
        c = MB(); _extrude(c, Q, t, z, [(0, -.3), (0, .95)], col); s.solid(c)
    def rails(s, drop=3., reach=9., classes=('highway', 'country'), min_len=24.):
        """guard rails wherever the ground falls more than `drop` within `reach` metres of the road edge"""
        tot = 0
        for e in s.net.edges:
            if e.cls not in classes: continue
            r = rgt(e.t)
            for sd in (-1, 1):
                q = e.p + r * sd * (e.c['hw'] + e.c['sh'] + reach); bad = (e.y - s.ground(q[:, 0], q[:, 1]) > drop) & ~e.br & ~e.tu & (e.s > e.cut0 + 14) & (e.s < e.L - e.cut1 - 14); bad = smooth_open(bad.astype(float), 3.) > .2 if e.n > 20 else bad; i = 0
                while i < e.n:
                    if not bad[i]: i += 1; continue
                    j = i
                    while j < e.n - 1 and bad[j + 1]: j += 1
                    if e.s[j] - e.s[i] > min_len: s.guard_rail(e, e.s[i], e.s[j], sd); tot += e.s[j] - e.s[i]
                    i = j + 1
        s.log("guard rails %.0f m" % tot)
    def along(s, name, edges=None, classes=None, step=45., off=3.5, side=1, yaw=0., clear=16., bend=0., offset=0., scale=1., tilt=0., sink=.1, bridges=False, col=(1, 1, 1)):
        """instances in a row beside roads, `off` metres outside the road edge. side +1 right, -1 left, 0 both. yaw 0 = the mesh's +Z looks along the road (each side towards oncoming traffic when side=0).
        bend > 0: only where the bend radius is under `bend` metres, on the outside. Returns [(edge, side, s, xyz)] rows for wires()"""
        out = []
        for e in s.net.edges:
            if (edges is not None and e.name not in edges) or (classes is not None and e.cls not in classes): continue
            for sd in ((1, -1) if side == 0 or bend > 0 else (side,)):
                S = np.arange(e.cut0 + clear + offset, e.L - e.cut1 - clear, step)
                if not len(S): continue
                bad = np.interp(S, e.s, (e.br | e.tu).astype(float)) > (.1 if not bridges else 2)
                if bend > 0: k = np.interp(S, e.s, e.k); bad |= (np.abs(k) < 1 / bend) | (np.sign(k) == sd)
                S = S[~bad]
                if not len(S): continue
                P, t, b = s.net.at(e, S); r = rgt(t); q = P[:, [0, 2]] + r * sd * (e.c['hw'] + off); d = np.stack([s.net_dist(q, e)], -1)[:, 0]; k = d > min(off, 2.) - .3; q, S, t, P = q[k], S[k], t[k], P[k]
                if not len(S): continue
                f = t * (-sd if side == 0 or bend > 0 else 1.); s.put(name, q[:, 0], q[:, 1], np.arctan2(f[:, 0], f[:, 1]) + yaw, scale, None, tilt, sink, col=col); out.append((e, sd, S, np.c_[q[:, 0], s.ground(q[:, 0], q[:, 1]) - sink, q[:, 1]]))
        return out
    def net_dist(s, q, but):
        """distance of points to the edge of every other road"""
        R = s.net.samples(True); R = R[R[:, 8] != but.id]
        return np.array([(np.hypot(R[:, 0] - x, R[:, 2] - z) - R[:, 7]).min() for x, z in q]) if len(R) else np.full(len(q), 1e3)
    def wires(s, rows, heights=((-.9, 7.55), (0., 7.75), (.9, 7.55)), sag=.9, gap=70., w=.022, col=(.13, .12, .12, 1.)):
        """hanging wires between neighbouring poles of along(). heights: (across, up) attachment points; near tiles only"""
        for e, sd, S, Q in rows:
            for i in range(len(Q) - 1):
                if S[i + 1] - S[i] > gap: continue
                d = Q[i + 1] - Q[i]; h = np.array([d[0], 0, d[2]]); L = np.linalg.norm(h); h /= L; R = np.array([-h[2], 0, h[0]]); u = np.linspace(0, 1, 7)[:, None]; mb = MB()
                for a, y in heights:
                    p = Q[i] + d * u + R * a + np.array([0, 1., 0]) * (y - 4 * sag * u * (1 - u))
                    for ax in (R, np.array([0, 1., 0])):
                        V = np.stack([p - ax * w, p + ax * w], 1); n = np.cross(h, ax)
                        for g in (1, -1): mb.grid(V, n * g, (0, 0), col, (0, 0), flip=(np.dot(np.cross(V[1, 1] - V[0, 0], V[1, 0] - V[0, 0]), n * g) < 0))
                s.tiles.mesh('prop', 0, mb, Q[i, [0, 2]])
    def arch(s, e, at, span=17., height=15., thick=5., yaw=0., seed=0):
        """natural rock arch over a road, `at` metres along it. Uses the cliff material and its strata; solid"""
        P, t, b = s.net.at(e, np.array([at])); P = P[0]; T = np.array([t[0, 0], 0, t[0, 1]]); c, q = np.cos(yaw), np.sin(yaw); T = np.array([T[0] * c - T[2] * q, 0, T[0] * q + T[2] * c]); R = np.array([-T[2], 0, T[0]]); m = 25; k = 14; a = np.linspace(0, np.pi, m); V = np.empty((m, k + 1, 3)); an = np.linspace(0, 2 * np.pi, k + 1); g = [float(s.ground(*(P + R * sd * span)[[0, 2]])) for sd in (1, -1)]
        for i, x in enumerate(a):
            cx = np.cos(x); sy = np.sin(x) ** .8; ctr = P + R * cx * span; ctr[1] = (g[0] if cx > 0 else g[1]) * abs(cx) + P[1] * (1 - abs(cx)) - 2.5 + (height + 2.5) * sy; nrm = R * cx / span + np.array([0, 1., 0]) * np.sin(x) / height; nrm /= np.linalg.norm(nrm); th = thick * (1.55 - .75 * np.sin(x))
            for j, z in enumerate(an[:-1]): rr = th * (.5 + .16 * noise(np.array(np.cos(z) * 1.3 + i * .33 + seed), np.array(np.sin(z) * 1.3 + 9.), 77) + .05 * np.cos(3 * z + i)); V[i, j] = ctr + nrm * np.cos(z) * rr * .85 + T * np.sin(z) * rr * 1.25
            V[i, -1] = V[i, 0]
        n = grid_normals(V); ctr = V[:, :-1].mean(1, keepdims=True)
        if ((V - ctr) * n).sum() < 0: n = -n
        n[:, 0] = n[:, -1] = (n[:, 0] + n[:, -1]) / 2; f = np.dot(np.cross(V[13, 4] - V[12, 3], V[13, 3] - V[12, 3]), n[12, 3]) < 0; C = np.ones((m, k + 1, 4)); C[..., 3] = np.clip(.8 + .3 * n[..., 1], .5, 1)
        for i in range(3): C[..., i] = np.clip((n @ s.sun(i)) * 4 + .6, 0, 1)
        mb = MB(); mb.grid(V, n, (0, 0), C, flip=bool(f)); s.tiles.mesh('cliff', None, mb, P[[0, 2]]); s.solid(mb)

# ------------------------------------------------ ready-made meshes (origin on the ground, metres)
def telephone_pole(h=8.2):
    m = MB(); m.tube([(0, -.6, 0), (0, h, 0)], [.15, .10], 6, WOOD); m.box((0, h - .75, 0), (1.15, 0, 0), (0, .07, 0), (0, 0, .06), tuple(np.array(WOOD) * (.8, .8, .8, 1)), bottom=True)
    for x in (-.9, 0, .9): m.box((x, h - .56 + (.2 if x == 0 else 0), 0), (.035, 0, 0), (0, .09, 0), (0, 0, .035), (.75, .78, .76, 1))
    f = MB(); f.box((0, h / 2, 0), (.12, 0, 0), (0, h / 2, 0), (0, 0, .12), WOOD); f.box((0, h - .75, 0), (1.15, 0, 0), (0, .07, 0), (0, 0, .06), WOOD); return [m, f]
def delineator():
    m = MB(); m.box((0, .45, 0), (.05, 0, 0), (0, .55, 0), (0, 0, .03), (.86, .86, .83, 1)); m.box((0, .84, .032), (.032, 0, 0), (0, .075, 0), (0, 0, .004), (.95, .32, .06, .55)); m.box((0, .84, -.032), (.032, 0, 0), (0, .075, 0), (0, 0, .004), (.9, .9, .85, .55)); return [m]
def _plate(m, pts, z, col):
    p = np.array([(x, y, z) for x, y in pts], float); n = np.array([0, 0, 1.]); i = np.arange(1, len(p) - 1); T = np.stack([0 * i, i, i + 1], -1)
    if np.cross(p[2] - p[0], p[1] - p[0])[2] < 0: T = T[:, ::-1]
    m.add(p, n, (0, 0), T, col)
def warning_sign(kind="bend"):
    """yellow diamond facing +Z. kind: bend, cross, none"""
    m = MB(); m.box((0, 1.1, -.04), (.035, 0, 0), (0, 1.4, 0), (0, 0, .03), STEEL); d = .56; y = 2.25; B = (.06, .06, .06, 1); _plate(m, [(0, y + d), (d, y), (0, y - d), (-d, y)], .0, B); q = d - .045; _plate(m, [(0, y + q), (q, y), (0, y - q), (-q, y)], .006, (.93, .70, .10, .8)); m.add([(0, y + d, -.01), (d, y, -.01), (0, y - d, -.01), (-d, y, -.01)], (0, 0, -1), (0, 0), [0, 2, 1, 0, 3, 2], (.45, .46, .47, 1))
    R = lambda x0, y0, x1, y1: _plate(m, [(x0, y0), (x1, y0), (x1, y1), (x0, y1)], .012, B)
    if kind == "cross": R(-.045, y - .3, .045, y + .3); R(-.26, y - .045, .26, y + .045)
    if kind == "bend": _plate(m, [(-.13, y - .3), (-.04, y - .3), (-.04, y - .05), (-.13, y - .01)], .012, B); _plate(m, [(-.13, y - .01), (-.04, y - .05), (.10, y + .10), (.04, y + .17)], .012, B); _plate(m, [(.0, y + .21), (.14, y + .06), (.22, y + .28)], .012, B)
    return [m]
def chevron():
    """bend marker facing +Z, arrow pointing to +X"""
    m = MB(); m.box((0, .6, -.04), (.03, 0, 0), (0, .8, 0), (0, 0, .025), STEEL); _plate(m, [(-.32, .85), (.32, .85), (.32, 1.65), (-.32, 1.65)], .0, (.93, .70, .10, .75)); m.add([(-.32, .85, -.01), (.32, .85, -.01), (.32, 1.65, -.01), (-.32, 1.65, -.01)], (0, 0, -1), (0, 0), [0, 1, 2, 0, 2, 3], (.45, .46, .47, 1)); B = (.06, .06, .06, 1)
    _plate(m, [(-.2, .92), (.0, .92), (.22, 1.25), (.02, 1.25)], .008, B); _plate(m, [(.02, 1.25), (.22, 1.25), (.0, 1.58), (-.2, 1.58)], .008, B); return [m]
def saguaro(seed=0, h=5.):
    """ribbed cactus with arms, three levels"""
    q = np.random.RandomState(seed); arms = [(q.rand() * 6.28, h * (.34 + .22 * q.rand()), .55 + .35 * q.rand(), h * (.22 + .22 * q.rand())) for _ in range(q.randint(1, 4))]; out = []
    for sides, ring, hi in ((12, 6, 1), (6, 3, 1), (4, 2, 0)):
        m = MB()
        def limb(pts, rad):
            m0 = MB(); m0.tube(pts, rad, sides, (1, 1, 1, 1)); a = m0.out(); k = len(pts); j = np.tile(np.arange(sides + 1), k); shade = .82 + .24 * (j % 2 if sides > 8 else j * 0 + .6); hh = np.clip(a[0][:, 1] / h, 0, 1); a[4] = np.c_[np.array([.37, .45, .27]) * shade[:, None] * (.80 + .30 * hh)[:, None], np.ones(len(a[0]))].astype(np.float32); m.add(a[0], a[1], a[2], a[5], a[4], a[3])
        y = np.linspace(0, 1, ring); limb(np.c_[y * 0, -.3 + y * (h + .3 - .25), y * 0], .24 * (1 - .12 * y)); limb([(0, h - .25, 0), (0, h - .08, 0), (0, h, 0)], [.21, .15, .02])
        for an, y0, r, up in arms:
            d = np.array([np.cos(an), 0, np.sin(an)]); b = np.array([0, y0, 0.]); U = np.array([0, 1., 0]); limb([b + d * .1, b + d * r * .75 + U * .05, b + d * r + U * .3, b + d * r + U * (.3 + up * .6), b + d * r + U * (.3 + up)], [.14, .16, .17, .165, .13]); limb([b + d * r + U * (.3 + up), b + d * r + U * (.42 + up)], [.13, .02])
        out.append(m)
    return out
def pebbles(n=5, size=.13, seed=3):
    """a few stones for ground_cover(rock=1)"""
    q = np.random.RandomState(seed); m = MB()
    for _ in range(n):
        x, z = (q.rand(2) - .5) * 1.1; r = size * (.35 + q.rand()); n_ = 6; a = np.arange(n_) * 2 * np.pi / n_ + q.rand() * 6; rr = r * (.75 + .4 * q.rand(n_)); h = r * (.35 + .25 * q.rand()); B = np.stack([np.cos(a) * rr + x, a * 0 - .03, np.sin(a) * rr + z], -1); T = np.stack([np.cos(a) * rr * .62 + x, h * (.8 + .3 * q.rand(n_)), np.sin(a) * rr * .62 + z], -1); c = np.array([x, 0, z])
        N0 = B - c; N0[:, 1] = .5 * r; N0 /= np.linalg.norm(N0, axis=1)[:, None]; N1 = N0 * .45 + [0, .8, 0]; N1 /= np.linalg.norm(N1, axis=1)[:, None]; i = np.arange(n_); j = (i + 1) % n_; I = np.concatenate([np.stack([i, i + n_, j + n_], -1), np.stack([i, j + n_, j], -1), np.stack([0 * i[1:-1] + n_, i[1:-1] + n_, j[1:-1] + n_], -1)]); V = np.vstack([B, T]); f = np.cross(V[I[:, 2]] - V[I[:, 0]], V[I[:, 1]] - V[I[:, 0]]); m_ = V[I].mean(1) - c; flip = (f * m_).sum(1) < 0; I[flip] = I[flip][:, ::-1]
        m.add(V, np.vstack([N0, N1]), (0, 0), I, (1, 1, 1, 1), (1, 0))
    return m
