"""Author API for open worlds. `from ow import *`, make a World, call its steps in the order of the README, then w.write()."""
import sys, time
from owutil import *
from owroads import *
from owland import *
SUNS = [(-.37, .559, 47.9), (-.756, .567, 19.1), (.795, .597, 7.0), (-.4, .9, 40.7), (-.37, .559, 47.9)]     # direction towards the sun (x, z), elevation: day, golden, dusk, overcast, night (moon)
SURF = dict(asphalt=0, kerb=1, gravel=2, grass=3, sand=4, barrier=5, water=6)      # water: the bed of a stream that can be driven through. The engine reports gravel (2) with meta `water`
from owprops import *
def _count(pos): p = np.sort(pos, kind='stable'); k = np.r_[True, np.diff(p) > .25]; k[-1] = True; return int(k.sum())
class World(Structures):
    water_scale = 16.   # metres of depth at full white in water.png; shaders that read it need the same number
    streams = ()        # rows of dict(p=centre line with water height, w=half width), for OpenWorld.water_depth()
    fixed_places = False      # place_on() measures from the junctions as they were before exits were added
    coarse = None       # (metres from any road, steps of 1 cm): stores the ground out there in larger height steps. Saves data, moves it by half a step
    def __init__(s, id, seed=1, suns=None):
        s.id = id; s.rs = np.random.RandomState(seed); s.net = Net(); s.tiles = Tiles(); s.soups = []; s.strips = []; s.X, s.Z = grid_xz(); s.t0 = time.time(); s.suns = suns or SUNS; s.places = []; s.views = {}; s.kinds = []; s.water = []; s.cliff_zone = np.zeros((N, N), bool); s.tunnels = []; s.covers = []; s.lamps = []; s.occ = None; s.ext = []; s.exits = []
        s.dir = os.path.join(WORLDS, id); os.makedirs(s.dir, exist_ok=True); s.info = dict(id=id, tint_rock=[1, 1, 1], strata=[], base_layers=[0, 1], layers=[2, 3, 4], water=[], tod={}, backdrop_haze=1.0)
        s.rock = np.zeros((N, N), np.float32); s.gravel = np.zeros((N, N), np.float32); s.sand = np.zeros((N, N), np.float32); s.cover = np.zeros((N, N), np.float32); s.color = np.full((N, N, 3), .4, np.float32); s.surface = np.full((N, N), 3, np.uint8); s.pool = None; s.backdrop_mesh = None; s.cliff_cols = []
    def log(s, *a): print("[%5.1fs]" % (time.time() - s.t0), *a, flush=True)
    def sun(s, i): x, z, e = s.suns[i]; l = np.hypot(x, z); e = np.radians(e); return np.array([x / l * np.cos(e), np.sin(e), z / l * np.cos(e)])
    # ---- roads
    def node(s, *a, **k): s.net.node(*a, **k)
    def road(s, *a, **k): return s.net.road(*a, **k)
    def road_class(s, name, **k): c = dict(s.net.cls.get(name, s.net.cls['street'])); c.update(k); s.net.cls[name] = c
    def solve_roads(s, base):
        """base(x, z): ground height before roads. Afterwards s.D (metres to the nearest centre line), s.E (to its edge) and s.YR (road plane) exist.
        None of them knows the exits: a world is planned as if they were not there, and _dress_exits() clears their way at the end. So adding an exit changes nothing anywhere else."""
        s.net.layout(); s.net.profile(base)
        for x in s.exits: x['e'] = e = s.net.add_exit(x['node'], x['id'], x['p'], x['d'], x['mids'], x['y'], x['r']); s.net.finish_exit(e, base); x['y'] = s.net.nodes[e.b]['y']
        s._stamp(); s.H = np.asarray(base(s.X, s.Z), np.float64); s.log("roads solved")
    def _stamp(s):
        s.R = s.net.samples(); s.D, s.IX, s.YR = stamp_roads(s.R); s.HW = s.R[s.IX, 7]; s.E = s._edge_dist(s.D, s.HW); Rb = s.net.samples(True); s.Dall = s.D if len(Rb) == len(s.R) else np.minimum(s.D, stamp_roads(Rb)[0]); s.full = (s.R, s.D, s.IX, s.YR, s.E); s.Ex = None
        if s.exits:
            R = s.net.samples(exits=True); D, IX, YR = stamp_roads(R); s.full = (R, D, IX, YR, s._edge_dist(D, R[IX, 7], True)); d = np.full((N, N), 1e9, np.float32)
            for x in s.exits: d = np.minimum(d, polyline_dist(s.X, s.Z, x['e'].p[::4].tolist() + [x['e'].p[-1].tolist()])[0] - x['e'].c['hw'])
            s.Ex = d
    # ---- exits to other worlds
    def exit(s, id, node, portal, heading, to, to_exit, mids=(), y=None, sign_node=70., sign_exit=None, col=None, verge=None, r=None, **surface):
        """A road from an existing junction to a tunnel that leads to world `to`, where one comes out of its exit `to_exit`. Call before solve_roads().
        portal (x, z) and heading (degrees, 0 = north, 90 = east) of the tunnel mouth, y its floor height (default: the ground in front). The tunnel is worlds/link_tunnel.gd, the same in every world: 60 m straight, then a long bend to the
        right, about 870 m in all and level, so it may leave the map. It needs ground of 10 m and more above its floor. mids: points of the road. col: stone of the portal. verge: ground colour beside the road.
        r: corner radius at the junction (default 8 m); smaller where it warns that the junction grows past the flat part of a road.
        sign_node: metres before the junction where the direction signs stand; sign_exit: metres before the portal for the last one."""
        a = np.radians(heading); s.exits.append(dict(id=id, node=node, p=tuple(portal), d=np.array([np.sin(a), -np.cos(a)]), to=to, to_exit=to_exit, mids=[tuple(q) for q in mids], y=y, sn=sign_node, se=sign_exit, col=col, verge=verge, r=r, surface=surface.get('surface', 'gravel')))
    def _edge_dist(s, D, HW, exits=False):
        """metres outside the asphalt, negative on it, junction areas included"""
        E = D - HW
        for n in s.net.nodes.values():
            arms = n['arms'] if exits else n.get('arms0', n['arms']); corners = n.get('corners', []) if exits else n.get('corners0', n.get('corners', []))
            if len(arms) < 2: continue
            P = np.vstack([c['P'] for c in corners]) + n['p']; r = np.abs(P - n['p']).max() + 18; i0, i1, j0, j1 = [int(np.clip(np.round((q - ORG) / CELL), 0, N - 1)) for q in (n['p'][0] - r, n['p'][0] + r, n['p'][1] - r, n['p'][1] + r)]
            if i1 <= i0 or j1 <= j0: continue
            w = (slice(j0, j1 + 1), slice(i0, i1 + 1)); q = -poly_sdf(s.X[w], s.Z[w], P)
            for a in arms:      # the first metres of every arm: a corner sample can be nearer than the centre line
                dx, dz = s.X[w] - n['p'][0], s.Z[w] - n['p'][1]; al = dx * a['u'][0] + dz * a['u'][1]; la = np.abs(-dx * a['u'][1] + dz * a['u'][0]); q = np.where((al > 0) & (al < a['cut'] + a['hw'] + 4), np.minimum(q, la - a['hw']), q)
            E[w] = np.minimum(E[w], q)
        return E
    def edge(s, a, b): return [e for e in s.net.edges if {e.a, e.b} == {a, b}][0]
    # ---- ground
    def cliffs(s, S, top, lean=7., talus=.18, talus_w=22., col=5.5, rows=9, rough=1.6, ledge=1.0, min_len=70., collide=True, seed=0, blocks=None):
        """Rock walls along S = 0 (signed distance in metres, + inside the high ground). top: N x N height of the high ground.
        Raises s.H inside, adds talus outside, builds wall meshes (near, far) and colliders. Call before carve().
        blocks: dict(w=block width, beds=layers, out=how far blocks stand out, crown=(lowest, highest) uneven top in metres, root=extra depth of the foot, sink=extra depth of the distant copy) breaks the wall into
        columns and ledges with sharp edges for the same number of points. Use a shader that keeps edges (cliff with DUST)."""
        X, Z = s.X, s.Z; S = blur2(S.astype(np.float32), 1.); gz, gx = np.gradient(S, CELL); g = np.maximum(np.hypot(gx, gz), .35); Sn = blur2(S / g, .8); H = s.H; drop = np.maximum(top - H, 0)
        th = np.minimum(drop * talus, 14.) * np.clip(.7 + .9 * fbm(X / 55, Z / 55, 3, 60 + seed), .1, 1.6); base = H + th * smoothstep(-talus_w, 0, Sn) ** 1.7
        tp = np.maximum(top, base); s.H = base + (tp - base) * smoothstep(lean + .5, lean + 6.5, Sn); s.cliff_zone |= (Sn > -9) & (Sn < lean + 12); nout = np.stack([-gx, -gz], -1) / np.maximum(np.hypot(gx, gz), 1e-6)[..., None]; nout = blur2(nout, 1.2); cnt = 0; tun = s._tube_boxes()
        for p, closed in contours(Sn, 0., min_len):
            q = resample(p, col); m = len(q)
            if m < 5: continue
            if blocks: cnt += s._block_wall(p, closed, Sn, base, tp, nout, tun, lean, blocks, seed * 1000 + cnt, collide); continue
            if closed: q[-1] = q[0]
            if closed: q[:-1] = gauss_closed(q[:-1], .7); q[-1] = q[0]
            no = samp(nout, q[:, 0], q[:, 1]); no /= np.maximum(np.linalg.norm(no, axis=1), 1e-6)[:, None]
            yb = samp(base, q[:, 0] + no[:, 0], q[:, 1] + no[:, 1]) - 2.2; tq = q - no * (lean + 8.5); yt = samp(tp, tq[:, 0], tq[:, 1]); hgt = np.maximum(yt - yb, .5)
            t = np.linspace(0, 1, rows) ** .92; Y = yb[:, None] + hgt[:, None] * t; hs = np.clip(hgt / 22., .12, 1.)[:, None]
            # strata: harder layers stand out, soft ones recede; the same world height gives the same ledge everywhere
            lay = noise(Y / 7.3 + 91.7, Y * 0 + 3.3 + (q[:, :1] + q[:, 1:]) / 900., 70 + seed); flute = noise(q[:, :1] / 17. + Y / 90., q[:, 1:] / 17., 71 + seed) * 1.0 + .5 * noise(q[:, :1] / 7. + Y / 40., q[:, 1:] / 7., 72 + seed)
            off = lean * t ** 1.25 * (.55 + .45 * smoothstep(0, 1, t)) - hs * (rough * flute + ledge * 1.5 * lay) * np.sin(np.pi * np.clip(t * .9 + .08, 0, 1)) ** .5; off = np.minimum(off, lean + .3)
            V = np.stack([q[:, :1] - no[:, :1] * off, Y, q[:, 1:] - no[:, 1:] * off], -1)
            rim = np.stack([tq[:, 0], yt - .45, tq[:, 1]], -1); V = np.concatenate([V, rim[:, None]], 1)
            if closed: V[-1] = V[0]
            Nn = grid_normals(V, True)       # rows run with the high side on the right: front faces look outwards
            if (Nn[:, 1:-1, [0, 2]] * no[:, None]).sum() < 0: Nn = -Nn
            fl = np.dot(np.cross(V[m // 2, 2] - V[m // 2, 1], V[m // 2 + 1, 1] - V[m // 2, 1]), Nn[m // 2, 1]) > 0
            skip = np.zeros(m - 1, bool)
            for o, t2, r2, hl, hw, tg, th_, _ in tun:
                la = (q - o[[0, 2]]) @ r2; al = (q - o[[0, 2]]) @ t2; ins = np.where((np.abs(la) < hw + 2.2) & (np.abs(al) < hl + 8))[0]
                for c in ins: lo = o[1] + tg * np.clip(al[c], -hl, hl) + th_ + .6; V[c, :, 1] = np.where(V[c, :, 1] < lo + 3, lo + 3 * np.linspace(0, 1, V.shape[1]) * (V[c, :, 1] < lo + 3), V[c, :, 1])
            s.cliff_cols.append((V, Nn, skip, fl, collide)); cnt += m
        s.log("cliffs: %d columns, %.1f km" % (cnt, cnt * col / 1000)); return Sn
    def _block_wall(s, p, closed, Sn, base, tp, nout, tun, lean, bl, seed, collide):
        """one wall as blocks: a pair of columns at every joint, a pair of rows at every ledge"""
        rs = np.random.RandomState(seed % 2 ** 31); q = resample(p, 3.); g = .3; beds = bl.get('beds', 4)
        if closed: q[-1] = q[0]; q[:-1] = gauss_closed(q[:-1], .9); q[-1] = q[0]
        S = np.r_[0, np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))]; L = S[-1]; w = bl.get('w', 11.) * (.45 + 1.25 * rs.rand(int(L / bl.get('w', 11.) * 2) + 4) ** 1.3); J = np.cumsum(w); J = J[J < L - 3.]; pos = np.r_[0., np.stack([J - g, J + g], -1).ravel(), L]; blk = np.r_[0, np.repeat(np.arange(len(J)), 2) + np.tile([0, 1], len(J)), len(J)]
        links = s._link_boxes(); mb0 = 0
        for o, t2, r2, hl, hw, tg, th_, _ in tun:      # finer columns round a tunnel mouth, or a block would hang across it
            la = (q - o[[0, 2]]) @ r2; al = (q - o[[0, 2]]) @ t2; x = S[(np.abs(la) < hw + 16) & (np.abs(al) < hl + 14)]
            if not mb0 and any(np.array_equal(o, b[0]) for b in links): mb0 = _count(pos)      # exits must not change the seeds of the other walls
            if len(x): k = np.searchsorted(J, x); pos = np.r_[pos, x]; blk = np.r_[blk, k]
        o_ = np.argsort(pos, kind='stable'); pos = pos[o_]; blk = blk[o_]; keep = np.r_[True, np.diff(pos) > .25]; keep[-1] = True; pos = pos[keep]; blk = blk[keep]; nb = len(J) + 1
        if closed: blk = np.where(blk == nb - 1, 0, blk)
        q = np.stack([np.interp(pos, S, q[:, k]) for k in (0, 1)], -1); m = len(q); no = samp(nout, q[:, 0], q[:, 1]); no /= np.maximum(np.linalg.norm(no, axis=1), 1e-6)[:, None]
        yb = samp(base, q[:, 0] + no[:, 0], q[:, 1] + no[:, 1]) - 2.2; dep = np.full(m, 2.); ok = np.ones(m, bool)
        for d in np.arange(3., lean + 9., 1.): t_ = q - no * d; ok &= samp(Sn, t_[:, 0], t_[:, 1]) > .72 * d; dep = np.where(ok, d, dep)      # how far in the rock is solid: thin noses must not fold through themselves
        for _ in range(2): dep = np.minimum(dep, np.minimum(np.r_[dep[-2:-1] if closed else dep[:1], dep[:-1]], np.r_[dep[1:], dep[1:2] if closed else dep[-1:]]) + 2.)
        tq = q - no * np.minimum(dep, lean + 8.5)[:, None]; yt = samp(tp, tq[:, 0], tq[:, 1]); hgt = np.maximum(yt - yb, .5); hs = np.clip(hgt / 22., .12, 1.) * np.clip(dep / (lean + 4.), .3, 1.); ctr = np.r_[0, J, L]; ctr = (ctr[:-1] + ctr[1:]) / 2
        lo, hi = bl.get('crown', (-4., 4.)); n1 = noise(ctr / 46., ctr * 0 + seed % 97, 81); cr = np.where(rs.rand(nb) < .5 + .4 * n1, lo, hi) * rs.rand(nb) ** .8; top = np.maximum(hgt + cr[blk] * hs, .5)      # crown: some blocks lost, some left standing
        jit = (rs.rand(nb, beds + 1) - .5) * .30 / beds; jit += (noise(ctr[:, None] / 60., np.arange(beds + 1)[None] * 7.7 + seed % 31, 82) * .35 / beds); e = np.arange(beds + 1) / beds; e = (e ** .9)[None] + jit; e[:, 0] = 0; e[:, -1] = 1
        dl = np.clip(.3 / top, .004, .03)[:, None]; E = e[blk]; T = np.empty((m, 2 * beds)); T[:, 0::2] = E[:, :-1] + dl; T[:, 1::2] = E[:, 1:] - dl; T[:, 0] = 0; T[:, -1] = 1; bed = np.repeat(np.arange(beds), 2); f = np.tile([0., 1.], beds)
        r = .55 * (rs.rand(nb, 1) * 2 - 1) + .55 * (rs.rand(nb, beds) * 2 - 1) + .35 * (rs.rand(1, beds) * 2 - 1); r[:, 0] *= .5; r[:, -1] -= .9 * (rs.rand(nb) < .28); out = r[blk][:, bed] * bl.get('out', 2.) * hs[:, None]
        off = lean * (.80 * bed / max(beds - 1, 1) + .20 * f)[None] - out; off = np.clip(off, -1.2 * bl.get('out', 2.), np.minimum(lean + .3 + 1.5 * (bed == beds - 1)[None], dep[:, None] * .72)); Y = yb[:, None] + top[:, None] * T
        Y[:, 0] -= bl.get('root', 0.)      # the ledge below is drawn lower from far away: keep the foot in it, and the back of the top as well
        V = np.stack([q[:, :1] - no[:, :1] * off, Y, q[:, 1:] - no[:, 1:] * off], -1); rim = np.stack([tq[:, 0], yt - np.minimum(bl.get('rim', 9.), hgt * .4), tq[:, 1]], -1); V = np.concatenate([V, rim[:, None]], 1)
        if closed: V[-1] = V[0]
        Nn = grid_normals(V, True)
        if (Nn[:, 1:-1, [0, 2]] * no[:, None]).sum() < 0: Nn = -Nn
        c = np.argmax(np.diff(pos)); fl = np.dot(np.cross(V[c, 1] - V[c, 0], V[c + 1, 0] - V[c, 0]), Nn[c, 0] + Nn[c, 1]) > 0
        for o, t2, r2, hl, hw, tg, th_, _ in tun:
            la = (q - o[[0, 2]]) @ r2; al = (q - o[[0, 2]]) @ t2
            hit = (np.abs(la) < hw + 2.2) & (np.abs(al) < hl + 8)
            if _ is None: v2 = V[..., [0, 2]] - o[[0, 2]]; hit = ((np.abs(v2 @ r2) < hw + 1.5) & (np.abs(v2 @ t2) < hl + 8)).any(1); hit |= np.r_[hit[1:], False] | np.r_[False, hit[:-1]]      # an exit may meet the wall at a slant: go by the leaning rock itself, and lift the next column too
            for c in np.where(hit)[0]: lo = o[1] + tg * np.clip(al[c], -hl, hl) + th_ + .6; V[c, :, 1] = np.where(V[c, :, 1] < lo + 3, lo + 3 * np.linspace(0, 1, V.shape[1]) * (V[c, :, 1] < lo + 3), V[c, :, 1])
        s.cliff_cols.append((V, Nn, np.zeros(m - 1, bool), fl, collide, np.r_[True, blk[1:] != blk[:-1]], bl.get('sink', 9.))); return mb0 or m
    def _tube_boxes(s):
        o = []
        for e in s.net.edges:
            for a0, a1 in e.tunnel:
                P, t, b = s.net.at(e, np.array([a0, a1])); d = P[1] - P[0]; L = np.linalg.norm(d); u = np.array([d[0], d[2]]) / np.hypot(d[0], d[2]); g = (P[1, 1] - P[0, 1]) / np.hypot(d[0], d[2]); o.append((P.mean(0), u, rgt(u), np.hypot(d[0], d[2]) / 2, e.c['hw'], g, 7.2, (e, a0, a1)))      # floor height = o.y + g * along, roof = floor + 7.2
        return o + s._link_boxes()
    def _link_boxes(s):
        """the first, straight 40 m of every exit tunnel"""
        return [(np.array([x['p'][0] + x['d'][0] * 20., x['y'], x['p'][1] + x['d'][1] * 20.]), x['d'], rgt(x['d']), 20., LINK_IN - .1, 0., 7.2, None) for x in s.exits]
    def carve(s, flat=5.2, fill=1.05, cut=.75):
        """press the roads into the ground: flat beside the road, then side slopes back to the natural height"""
        nat = s.H; ex = s.exits; s.exits = []; H = s._carve(flat, fill, cut, (s.R, s.D, s.IX, s.YR, s.E)); hole = s.hole; s.exits = ex; s.plain = None      # without the exits first: scatter() must decide everything as if they were not there
        if ex: s.H = nat; H0 = H; H = s._carve(flat, fill, cut, s.full); k = np.abs(H - H0) > 1e-6; s.plain = (k, H0)
        s.H = H; s.quant(); s.plain = s.plain and (s.plain[0], np.round((s.plain[1] - s.h0) / .01) * .01 + s.h0); s.log("carved, height %.1f .. %.1f" % (H.min(), H.max()))
    def _carve(s, flat, fill, cut, full):
        R0, D, IX, YR, e = full; R = R0[IX]; walk = R[..., 9]; dirt = R[..., 10] > 0; de = np.maximum(e, 0)
        pf = np.where(walk > 0, -.10 + .20 * smoothstep(.5, np.maximum(walk - .4, .6), e), np.where(dirt, -.07 - .02 * np.clip(de - 1, 0, 6), -.10 - .03 * np.clip(de - 1.5, 0, 9)))
        C = YR + pf; f = np.where(walk > 0, walk + 2.5, np.where(dirt, 3.8, flat)); diff = s.H - C; W = np.where(diff > 0, np.clip(diff * cut, 7, 40), np.clip(-diff * fill, 9, 48)); b = smoothstep(0, 1, (e - f) / W); b[D > 54] = 1
        s.nat = s.H; H = C * (1 - b) + s.H * b
        q = np.maximum(e - f + 1.5, 0); foot = np.where(q < 8, .055 * q * q, 3.52 + .88 * (q - 8)); H = np.where((D < 54) & (walk <= 0), np.minimum(H, C + foot + .05), H)   # cut banks start as a dish a car can climb, never as a wall
        # tunnels: nothing inside the tube, solid ground over it
        for o, u, r, hl, hw, tg, th_, _ in s._tube_boxes(): al = (s.X - o[0]) * u[0] + (s.Z - o[2]) * u[1]; la = (s.X - o[0]) * r[0] + (s.Z - o[2]) * r[1]; H = np.where((np.abs(al) < hl - (4.5 if _ is None else 2)) & (np.abs(la) < 70), s.nat, H)
        for x in s.exits:      # solid ground over the whole tunnel, as far as the map goes
            q = link_path(x['p'], x['d']); d, l = polyline_dist(s.X, s.Z, q[::4]); top = x['y'] + 9.7 - .85 * np.maximum(d - 9, 0); k = (d < 22) & (l > 4) & (np.abs(s.X) < 1533) & (np.abs(s.Z) < 1533); up = np.where(k & (l > 25) & (d < 9), top - s.nat, 0).max(); g = samp(s.nat, *(np.asarray(x['p'])[:, None] + x['d'][:, None] * np.arange(-96, 97, 12.))) - x['y']; H = np.where(k, np.maximum(H, top), H); al = (s.X - x['p'][0]) * x['d'][0] + (s.Z - x['p'][1]) * x['d'][1]; s.nat = np.where(k & (al > 0), np.maximum(s.nat, top), s.nat)
            s.log("exit %s: ground raised by up to %.1f m over the tunnel" % (x['id'], max(up, 0)) + ("  WARNING: choose a portal under higher ground" if up > 6 else "") + ", natural ground above its floor from 96 m before to 96 m after the portal, every 12 m: " + " ".join("%.0f" % v for v in g))
        s.hole = np.zeros((N, N), bool)
        for o, u, r, hl, hw, tg, th_, _ in s._tube_boxes():
            la = (s.X - o[0]) * r[0] + (s.Z - o[2]) * r[1]; al = (s.X - o[0]) * u[0] + (s.Z - o[2]) * u[1]; y0 = o[1] + tg * np.clip(al, -hl, hl); y1 = y0 + th_; inn = (np.abs(la) < hw + 13) & (np.abs(al) < hl - 7) & (_ is not None); H = np.where(inn, np.maximum(H, y1 + 2.5), H); w = (np.abs(la) < hw + 4.5) & (np.abs(al) < hl + 3); hv = w & (H > y0 - .5) & (H < y1 + .4)
            lo = w & (H <= y0 + .5); hi = w & (H >= y1 - .5); nb = np.zeros_like(lo)
            for dj in (-1, 0, 1):
                for di in (-1, 0, 1): nb |= np.roll(np.roll(lo, dj, 0), di, 1)
            s.hole |= hv | (hi & nb)
        return H
    def quant(s): s.h0 = float(np.floor(s.H.min() - 1)); s.U = np.clip(np.round((s.H - s.h0) / .01), 0, 65535).astype(np.uint16); s.H = s.U * .01 + s.h0
    def ground(s, x, z):
        """exact height of the visible and solid ground (triangles, not bilinear)"""
        fx = np.clip((np.asarray(x, float) - ORG) / CELL, 0, N - 1.001); fz = np.clip((np.asarray(z, float) - ORG) / CELL, 0, N - 1.001); i = fx.astype(int); j = fz.astype(int); u = fx - i; v = fz - j; H = s.H; a, b, c, d = H[j, i], H[j, i + 1], H[j + 1, i], H[j + 1, i + 1]
        return np.where(u + v < 1, a + (b - a) * u + (c - a) * v, d + (c - d) * (1 - u) + (b - d) * (1 - v))
    def bridges(s, gap=3.5, min_len=18., margin=5., skip=('dirt',), area=None):
        """after shaping s.H, before carve(): spans where the ground is more than `gap` under the road become bridges. area: optional N x N mask"""
        ch = False
        for e in s.net.edges:
            if e.cls in skip: continue
            d = e.y - samp(s.H, e.p[:, 0], e.p[:, 1]); lo = (d > gap) & (True if area is None else samp(np.asarray(area, np.float32), e.p[:, 0], e.p[:, 1]) > .5); i = 0
            while i < e.n:
                if not lo[i]: i += 1; continue
                j = i
                while j < e.n and lo[j]: j += 1
                a0, a1 = e.s[i] - margin, e.s[min(j, e.n - 1)] + margin
                if a1 - a0 > min_len and a0 > e.lead0 + 2 and a1 < e.L - e.lead1 - 2: e.bridge.append((a0, a1)); e.br |= (e.s >= a0) & (e.s <= a1); ch = True; s.log("bridge on %s, %.0f m, %.0f m high" % (e.name, a1 - a0, d[i:j].max()))
                i = j
        if ch: s._stamp()
    def slope(s): gz, gx = np.gradient(s.H, CELL); return np.hypot(gx, gz)
    # ---- light
    def light(s, ao=1.0):
        """sun visibility for day / golden / dusk in rgb, ambient occlusion in alpha"""
        if s.occ is not None and s.exits: s.occ = np.where(s.Ex < 7, -1e3, s.occ)
        H = s.H if s.occ is None else np.maximum(s.H, s.occ); L = [shadow_grid(H, s.sun(i), .012 if i < 2 else .03) for i in range(3)]
        if s.occ is not None: k = s.occ > s.H + .5; L = [np.where(k, 1., q) for q in L]
        h = H.astype(np.float32); a = 1 - np.clip(blur2(h, 3) - h, 0, 8) * .055 - np.clip(blur2(h, 11) - h, 0, 25) * .013; s.lightmap = np.stack(L + [np.clip(1 - (1 - np.clip(a, .35, 1)) * ao, 0, 1)], -1); s.log("light, lit %.2f %.2f %.2f" % tuple(q.mean() for q in L))
    def occluder(s, x, z, hx, hz, yaw, h):
        """a building sized box that casts baked shadows (half sizes, height). Call before light()"""
        if s.occ is None: s.occ = np.full((N, N), -1e3)
        r = np.hypot(hx, hz) + 3; i0, i1 = [int(np.clip((x + q - ORG) / CELL, 0, N - 1)) for q in (-r, r + 3)]; j0, j1 = [int(np.clip((z + q - ORG) / CELL, 0, N - 1)) for q in (-r, r + 3)]; w = (slice(j0, j1), slice(i0, i1)); dx = s.X[w] - x; dz = s.Z[w] - z; c, q = np.cos(yaw), np.sin(yaw); lx = dx * c - dz * q; lz = dx * q + dz * c; k = (np.abs(lx) < hx + 1) & (np.abs(lz) < hz + 1); s.occ[w] = np.where(k, np.maximum(s.occ[w], s.ground(x, z) + h), s.occ[w])
    def lamp_pools(s, P, radius=13., color=(1., .78, .48), power=.9):
        """baked street-lamp light on the ground, shown at night and dusk. P = rows of x, z"""
        if s.pool is None: s.pool = np.zeros((N, N, 3), np.float32)
        r = int(radius / CELL) + 1; P = np.asarray(P, float).reshape(-1, 2); ci = np.round((P[:, 0] - ORG) / CELL).astype(int); cj = np.round((P[:, 1] - ORG) / CELL).astype(int)
        for dj in range(-r, r + 1):
            for di in range(-r, r + 1): i = ci + di; j = cj + dj; k = (i >= 0) & (j >= 0) & (i < N) & (j < N); d = np.hypot(ORG + i * CELL - P[:, 0], ORG + j * CELL - P[:, 1]); q = power * np.clip(1 - (d / radius) ** 2, 0, 1) ** 2; np.add.at(s.pool, (j[k], i[k]), q[k, None] * np.array(color))
    # ---- objects
    def kind(s, name, lods, mat='prop', ranges=((60, 130), (90, 200), (130, 300)), tex=None, tex_n=None, collider=None, shadow=True, colors=False, params=None, density=(1., 1., 1.)):
        """lods: list of MB / Mesh or "res://...res[:key]" strings, near to far. ranges: per tier, far limit of each lod in metres (0 = lod off).
        mat: prop, rock, leaf or keep (the mesh's own materials). collider: list of ("box", centre, half) / ("cyl", centre, radius, height) / ("sphere", centre, radius) in mesh space."""
        L = [q if isinstance(q, (str, Mesh)) else Mesh(q, compress=False) for q in lods]; k = dict(name=name, lods=L, mat=mat, ranges=[list(r) for r in ranges], tex=tex, tex_n=tex_n, collider=collider or [], shadow=shadow, colors=colors, params=params or {}, density=list(density), rows=[]); s.kinds.append(k); return k
    def put(s, name, x, z, yaw=0., scale=1., y=None, tilt=0., sink=0., custom=0., col=(1, 1, 1)):
        """place instances (arrays allowed). y None = on the ground. tilt = follow the ground normal, 0..1"""
        k = [q for q in s.kinds if q['name'] == name][0]; x = np.atleast_1d(np.asarray(x, float)); m = len(x); b = lambda q: np.broadcast_to(np.asarray(q, float), (m,)); z = b(z); y = s.ground(x, z) - b(sink) if y is None else b(y); e = 1.5; nx = (s.ground(x - e, z) - s.ground(x + e, z)) / (2 * e) * tilt; nz = (s.ground(x, z - e) - s.ground(x, z + e)) / (2 * e) * tilt
        k['rows'].append(np.c_[x, y, z, b(yaw), b(scale), nx, nz, b(custom), np.broadcast_to(np.asarray(col, float), (m, 3))])
    def scatter(s, name, prob, step=8., road=4., road_max=1e9, slope_max=.7, sizes=(.7, 1.4), power=1., tilt=.8, sink=.1, area=None, tint=.12, cap=1e9):
        """jittered grid, one candidate per step x step metres. prob: N x N grid (0..1). road = clear metres beside road edges"""
        n = int(SIZE / step); g = ORG + np.arange(n) * step; x, z = np.meshgrid(g, g); x = (x + s.rs.rand(n, n) * step).ravel(); z = (z + s.rs.rand(n, n) * step).ravel(); p = samp(np.asarray(prob, np.float32), x, z); e = samp(np.minimum(s.E, s.Dall - 3.), x, z); k = (s.rs.rand(len(x)) < p) & (e > road) & (e < road_max); x, z = x[k], z[k]
        q = 2.; H = s.H
        if s.plain: s.H = np.where(*s.plain, H)
        sl = np.hypot(s.ground(x + q, z) - s.ground(x - q, z), s.ground(x, z + q) - s.ground(x, z - q)) / (2 * q); s.H = H; k = sl < slope_max; x, z = x[k], z[k]
        if len(x) > cap: k = s.rs.permutation(len(x))[:int(cap)]; x, z = x[k], z[k]
        m = len(x); sc = sizes[0] + (sizes[1] - sizes[0]) * s.rs.rand(m) ** power; t = 1 + tint * (s.rs.rand(m) - .5)[:, None] * 2; s.put(name, x, z, s.rs.rand(m) * 2 * np.pi, sc, None, tilt, sink * sc, s.rs.rand(m), np.ones((m, 3)) * t); s.log("scatter %s: %d" % (name, m)); return np.c_[x, z, sc]
    def static(s, mat, near, at, far=None): s.tiles.mesh(mat, 0, near, at); s.tiles.mesh(mat, 1, near if far is None else far, at)
    def solid(s, mb, surface=5):
        """collision from a mesh builder's triangles (both sides)"""
        a = mb.out(); s.soups.append(dict(surface=surface, f=a[0][a[5]]))
    def ground_cover(s, name, mesh, range=(24, 36, 50), per_m2=.6, tex=None, wind=1., tint=(1, 1, 1), scale=(.6, 1.3), size=1., rock=0., cells=(0, 1), ucell=.25, density=(.35, .7, 1.)):
        """instances around the camera wherever s.cover is high; costs no data. cells: atlas columns to choose from"""
        s.covers.append(dict(name=name, mesh=mesh if isinstance(mesh, (str, Mesh)) else Mesh(mesh, compress=False), range=list(range), per_m2=per_m2, tex=tex, wind=wind, tint=list(tint), scale=list(scale), rock=rock, cells=list(cells), ucell=ucell, density=list(density)))
    def sea(s, level=0., deep=(.03, .21, .32), shallow=(.05, .45, .45), shader="water"): s.water.append(dict(kind="sea", shader=shader, level=level, deep=list(deep), shallow=list(shallow)))
    def lake(s, level, poly, deep=(.04, .16, .18), shallow=(.10, .30, .28), shader="water"):
        """poly = outline outside the shore line (the ground hides the rest)"""
        s.water.append(dict(kind="lake", shader=shader, level=level, poly=np.array([(x, level, z) for x, z in poly], float), deep=list(deep), shallow=list(shallow)))
    def place(s, name, x, z, look): d = np.array(look, float) - (x, z); d /= np.linalg.norm(d); s.places.append((name, x, z, d))
    def place_on(s, name, a, b, frac=.5, back=False, view=None):
        """a place on the road a-b, in the right-hand lane"""
        e = s.edge(a, b); f = frac if e.a == a else 1 - frac; c0, c1 = [getattr(e, 'rcut' + i, getattr(e, 'cut' + i)) if s.fixed_places else getattr(e, 'cut' + i) for i in '01']; P, t, bk = s.net.at(e, np.array([c0 + f * (e.L - c0 - c1)])); d = t[0] * (1 if (e.a == a) != back else -1); q = P[0, [0, 2]] + rgt(d) * (e.c['hw'] * .45 if e.c['lanes'] == 1 else e.c['hw'] * .25); s.places.append((name, q[0], q[1], d))
    def backdrop(s, height, color, r1=11000., rings=26, sink=26.):
        """ring from the map edge to the horizon. height(x, z), color(x, z, y, ny) -> rgb display colours"""
        na = 160; a = np.linspace(0, 2 * np.pi, na + 1); r = np.r_[.965, 1.0, 1.02, 1.05 * (r1 / 1536 / 1.05) ** np.linspace(0, 1, rings)]; dx, dz = np.cos(a), np.sin(a); sq = 1 / np.maximum(np.abs(dx), np.abs(dz)); f = 1536 * r[:, None] * (sq * smoothstep(3.2, 1., r)[:, None] + 1 * (1 - smoothstep(3.2, 1., r)[:, None])); x = f * dx; z = f * dz; y = np.asarray(height(x, z), float).copy(); y[0] -= sink; y[1] -= 5; V = np.stack([x, y, z], -1); n = grid_normals(V)
        if n[..., 1].mean() < 0: n = -n
        m = MB(); c = color(x, z, y, n[..., 1]); up = np.cross(V[1, 1] - V[1, 0], V[2, 0] - V[1, 0])[1]; m.grid(V, n, (0, 0), np.concatenate([np.clip(c, 0, 1), np.ones(c.shape[:2] + (1,))], -1), flip=bool(up < 0)); s.backdrop_mesh = Mesh(m, fields="nc", compress=False)
    # ---- output
    def _finish_cliffs(s):
        for V, Nn, skip, fl, collide, *first in s.cliff_cols:      # first: block walls, marks the first column of every block, and how far the distant copy reaches down
            m, r = V.shape[:2]; P = V + Nn * 1.5; C = np.stack([march(s.H, P[..., 0], P[..., 1] + 1., P[..., 2], s.sun(i), soft=.02) for i in range(3)], -1); t = np.linspace(0, 1, r - 1); d1 = np.zeros((m, r)); o = np.linalg.norm(V[:, 1:-1, [0, 2]] - (V[:, :-2][..., [0, 2]] + V[:, 2:][..., [0, 2]]) / 2, axis=-1); ao = np.ones((m, r)); ao[:, 0] = .55; ao[:, 1] = .78
            cv = ((V[2:] + V[:-2]) / 2 - V[1:-1]); cv = (cv * Nn[1:-1]).sum(-1); ao[1:-1] *= np.clip(1 - np.maximum(cv, 0) * .22, .5, 1); up = ((V[:, 2:] + V[:, :-2]) / 2 - V[:, 1:-1]); up = (up * Nn[:, 1:-1]).sum(-1); ao[:, 1:-1] *= np.clip(1 - np.maximum(up, 0) * .3, .5, 1); ao[:, -2:] = np.maximum(ao[:, -2:], .9); C = np.concatenate([C, ao[..., None]], -1)
            nr = samp(s.Dall if s.Ex is None else np.where(s.Ex < 40, 0, s.Dall), V[:, 0, 0], V[:, 0, 2]) < 130; q = np.arange(m); K = np.where(nr | (q % 3 == 0) | (q == m - 1))[0]      # walls nobody can get close to keep every third column
            if first: K = np.where(nr | first[0] | (q == m - 1))[0]
            s.tiles.strip('cliff', 0, V[K], Nn[K], (0, 0), C[K], flip=not fl); I = np.unique(np.r_[np.arange(0, m, 3), m - 1]); J = [0, r // 3, 2 * r // 3, r - 2, r - 1]
            if first: I = np.where(nr | first[0] | (q == m - 1))[0]; J = [0, r // 2, r - 2, r - 1]      # keep both columns of a joint near roads: the skyline must not change
            VF = V.copy(); VF[:, 0, 1] -= first[1] if first else 9.      # the coarse ground behind lies lower
            sk = np.array([skip[a:b].any() for a, b in zip(I[:-1], I[1:])]); s.tiles.strip('cliff', 1, VF[np.ix_(I, J)], Nn[np.ix_(I, J)], (0, 0), C[np.ix_(I, J)], flip=not fl, skip=sk)
            if collide:
                Jc = [0, 2, r - 2] if first else [0, r // 2, r - 2]; a = 0; ed = np.r_[np.where(skip)[0], m - 1]
                for b in ed:
                    if b - a >= 1: s.strips.append(dict(v=(V[K] if first else V[a:b + 1])[:, Jc].reshape(-1, 3), c=3, s=[5, 5]))
                    a = b + 1
    def mips(s):
        near = s.Dall; U = s.U
        if s.coarse: far, st = s.coarse; U = np.where(np.minimum(near, s.Ex if s.exits else near) > far, (U + st // 2) // st * st, U).astype(np.uint16)
        o = [U]
        for k in range(1, 6):
            f = 2 ** k; m = minf(s.H, f) - .15 * f; w = np.maximum(smoothstep(24 + 4.5 * f, 13 + 3 * f, near), s.cliff_zone if k < 2 else (blur2(s.cliff_zone.astype(np.float32), f / 2.) > .02)); h = s.H * (1 - w) + m * w; o.append(np.clip(np.round((h[::f, ::f] - s.h0) / .01), 0, 65535).astype(np.uint16))
        return o
    def write(s, route, spawn=0.):
        """route: node names of the closed main route. spawn: metres along it"""
        net = s.net; s._dress_exits(); s._finish_cliffs(); net.meshes(s.tiles, s.soups, s.strips); s.log("meshes")
        d = dict(info=s.info, h0=s.h0, height=s.mips()); d['info'].update(suns=[[float(v) for v in s.sun(i)] for i in range(5)])
        bits = np.zeros((N, N), np.uint8)      # per vertex: every surface within one cell, so neighbouring colliders overlap by one quad
        for q in np.unique(s.surface): bits |= (minf(-(s.surface == q).astype(np.float32), 1) < 0).astype(np.uint8) << np.uint8(q)
        d['surface'] = bits; d['surf_list'] = [sorted(set(int(q) for q in np.unique(s.surface[j * 64:j * 64 + 65, i * 64:i * 64 + 65]))) for j in range(16) for i in range(16)]; d['hole'] = np.argwhere(s.hole).astype(np.int32).ravel()
        E = net.edges + net.exits; d['links'] = s._links(); d['edges'] = [dict(name=e.name, a=e.a, b=e.b, cls=list(net.cls).index(e.cls), hw=e.c['hw'], walk=e.c['walk'], surface=e.c['surface'], lanes=e.c['lanes'], L=e.L, cut0=e.cut0, cut1=e.cut1, bridge=[list(q) for q in e.bridge], tunnel=[list(q) for q in e.tunnel], p=np.c_[e.p[:, 0], e.y, e.p[:, 1]], bank=np.asarray(e.bank, float)) for e in E]
        d['nodes'] = [dict(name=n['name'], p=[n['p'][0], n['y'], n['p'][1]], g=n['g'].tolist(), arms=[[a['e'].id, a['end']] for a in n['arms']]) for n in net.nodes.values()]
        d['classes'] = [dict(name=k, centre=CENTRE[c['centre']], edge=c['edge'], lanes=c['lanes'], look=c['look'], walk=c['walk'], hw=c['hw']) for k, c in net.cls.items()]
        d['route'] = net.route(route); d['route']['spawn'] = float(spawn)
        d['tubes'] = [dict(o=o.tolist(), u=[u[0], u[1]], hl=hl, hw=hw, g=tg, h=th_) for o, u, r, hl, hw, tg, th_, _ in s._tube_boxes()]
        d['soups'] = [dict(surface=q['surface'], f=np.asarray(q['f'], float).reshape(-1, 3)) for q in s.soups]; d['strips'] = s.strips; d['tiles'] = s.tiles.pack({'cliff': 'nc'}); d['water'] = s.water; d.update(dict(streams=list(s.streams)) if len(s.streams) else {}); d['covers'] = s.covers
        d['places'] = []
        for nm, x, z, t in s.places: d['places'].append(dict(name=nm, pos=[x, s.surface_height(x, z), z], dir=[float(t[0]), float(t[1])], **(dict(view=[float(v) for v in s.views[nm]]) if nm in s.views else {})))
        if s.backdrop_mesh: s._backdrop_over_exits(); d['backdrop'] = s.backdrop_mesh
        K = []; tot = 0
        for k in s.kinds:
            q = {a: b for a, b in k.items() if a != 'rows'}; r = np.vstack(k['rows']) if k['rows'] else np.zeros((0, 11)); r = r[(np.abs(r[:, 0]) < 1530) & (np.abs(r[:, 2]) < 1530)]; c = 64; key = ((r[:, 2] - ORG) // c).astype(int) * 48 + ((r[:, 0] - ORG) // c).astype(int); o = np.lexsort((s.rs.rand(len(r)), key)); r = r[o]; key = key[o]; q['n'] = len(r); q['cell'] = key.astype(np.int32)
            hr = float(s.h0); q['pos'] = np.stack([np.round((r[:, 0] - ORG) / SIZE * 65535), np.round((r[:, 2] - ORG) / SIZE * 65535), np.clip(np.round((r[:, 1] - hr) / .01), 0, 65535)], -1).astype(np.uint16).ravel(); mx = float(max(r[:, 4].max(), 1e-3)) if len(r) else 1.; q['smax'] = mx
            q['rot'] = np.round(np.stack([(r[:, 3] / (2 * np.pi) % 1) * 255.99 // 1, r[:, 4] / mx * 255, np.clip(r[:, 5] * 100 + 128, 0, 255), np.clip(r[:, 6] * 100 + 128, 0, 255), np.clip(r[:, 7], 0, 1) * 255], -1)).astype(np.uint8).ravel(); q['col'] = np.round(np.clip(r[:, 8:11] / 2, 0, 1) * 255).astype(np.uint8).ravel() if k['colors'] else np.zeros(0, np.uint8); K.append(q); tot += len(r)
        d['ext'] = s.ext; d['kinds'] = K; s.log("%d instances" % tot)
        Pack(s.id).write(d); P = lambda n: os.path.join(s.dir, n + ".png"); write_png(P("macro"), s.color); write_png(P("control"), np.stack([s.rock, s.gravel, s.sand, np.where(s.E > s.R[s.IX, 9] + 1.6, s.cover, 0) if s.R[:, 9].max() > 0 else s.cover], -1)); write_png(P("light"), s.lightmap)
        if s.pool is not None: write_png(P("pools"), s.pool)
        if s.water: write_png(P("water"), np.clip((s.water_level() - s.H) / s.water_scale, 0, 1))
        json.dump(dict(pools=s.pool is not None, water=bool(s.water)), open(os.path.join(RAW, s.id + ".tex.json"), "w")); s.log("written")
    def water_level(s):
        L = np.full((N, N), -1e3)
        for w in s.water: L = np.maximum(L, w['level'] if w['kind'] == 'sea' else np.where(poly_sdf(s.X, s.Z, w['poly'][:, [0, 2]]) > 0, w['level'], -1e3))
        return L
    def _dress_exits(s):
        """make way: ground colour, layers, surface, and everything that stands on the exit road or in front of the portal"""
        if not s.exits: return
        n = fbm(s.X / 14, s.Z / 14, 3, 44); Ex = Ex2 = s.Ex
        for x in s.exits:
            Ex = np.where((s.X - x['p'][0]) * x['d'][0] + (s.Z - x['p'][1]) * x['d'][1] > 1.5, 1e3, Ex)      # not on the hill above the tunnel
        near = Ex < 40; new = near & (s.full[4] < s.E - .01)      # only where the exit is the closest road
        v = smoothstep(5.5, 1.2, Ex + 2.2 * n) * new; clear = smoothstep(4.5, 2.2, Ex + n) * new; s.rock = s.rock * (1 - clear); s.sand = s.sand * (1 - v); s.gravel = np.maximum(s.gravel * (1 - clear), v * .9); s.cover = s.cover * np.where(new, smoothstep(.9, 3., Ex), 1)
        for x in s.exits:
            l = (s.X - x['p'][0]) * x['d'][0] + (s.Z - x['p'][1]) * x['d'][1]; s.cover = np.where((np.abs(l - 6) < 14) & (Ex2 < 12), 0, s.cover)      # no grass on the ground that is cut away inside the mouth
        vc = next((x['verge'] for x in s.exits if x['verge'] is not None), None)
        if vc is not None: s.color[..., :3] = s.color[..., :3] * (1 - .75 * v[..., None]) + np.asarray(vc, np.float32) * .75 * v[..., None]
        s.surface[new & (Ex < 9)] = SURF[s.exits[0]['surface']]
        cut = 0; sg = [g for k in s._links() for g in k['signs']]
        for k in s.kinds:
            solid = bool(k['collider']); tall = solid and any(c[0] == 'cyl' and c[3] > 2.6 for c in k['collider'])
            for i, r in enumerate(k['rows']):
                bad = samp(np.minimum(s.Ex, 60), r[:, 0], r[:, 2]) < (4.6 if tall else 3.6 if solid else 1.1)
                for x in s.exits: al = (r[:, 0] - x['p'][0]) * x['d'][0] + (r[:, 2] - x['p'][1]) * x['d'][1]; la = np.abs((r[:, 0] - x['p'][0]) * -x['d'][1] + (r[:, 2] - x['p'][1]) * x['d'][0]); bad |= (al > -3) & (al < 7) & (la < LINK_IN + (5 if solid else 3))
                for a in s.net.exits: P = np.vstack([c['P'] for c in s.net.nodes[a.a]['corners']]) + s.net.nodes[a.a]['p']; j = np.where(np.hypot(r[:, 0] - s.net.nodes[a.a]['p'][0], r[:, 2] - s.net.nodes[a.a]['p'][1]) < 45)[0]; bad[j] |= poly_sdf(r[j, 0], r[j, 2], P) > -1.2
                if tall:      # nothing hides a sign from somebody coming along the road
                    for g in sg: f = np.array(g['d']); q = r[:, [0, 2]] - g['p'][0::2]; al = q @ f; la = q @ np.array([-f[1], f[0]]); bad |= (al > -2) & (al < 45) & (np.abs(la + al * .05) < 5)
                cut += int(bad.sum()); k['rows'][i] = r[~bad]
        for x in s.exits: s._portal_at(x)
        s.log("exits: %d things cleared away" % cut)
    def _links(s):
        """what the engine needs: place and direction of every tunnel mouth, where it leads, and its road signs (arrow -1 left, 0 ahead, 1 right)"""
        o = []
        for x in s.exits:
            e = x['e']; sg = []; n = s.net.nodes[x['node']]
            def sign(ed, S, d, arrow):      # beside the right-hand lane of somebody driving in direction d along the edge
                P, t, _ = s.net.at(ed, np.array([S])); t = t[0] * d; q = P[0, [0, 2]] + rgt(t) * (ed.c['hw'] + max(ed.c['walk'], ed.c['sh']) + 2.6); sg.append(dict(p=[float(q[0]), float(s.ground(*q)), float(q[1])], d=[float(-t[0]), float(-t[1])], arrow=arrow, road=float(P[0, 1])))
            sign(e, max(e.L - (x['se'] or min(110., e.L * .45)), e.cut0 + 25), 1, 0)
            for a in n['arms']:
                f = a['e']
                if f is e or f in s.net.exits: continue
                S = min(a['cut'] + x['sn'], f.L * .5); u = a['u']; v = [b for b in n['arms'] if b['e'] is e][0]['u']; c = -u[0] * v[1] + u[1] * v[0]; turn = np.degrees(np.arctan2(c, -(u @ v)))      # from the approach direction -u to v, + = right
                sign(f, S if a['end'] == 0 else f.L - S, -1 if a['end'] == 0 else 1, 0 if abs(turn) < 30 else (1 if turn > 0 else -1))
            o.append(dict(id=x['id'], to=x['to'], to_exit=x['to_exit'], edge=e.id, pos=[x['p'][0], x['y'], x['p'][1]], dir=[float(x['d'][0]), float(x['d'][1])], last=[float(q) for q in link_path(x['p'], x['d'])[-1]], signs=sg))
        return o
    def _backdrop_over_exits(s):
        """the land outside the map must not dip into a tunnel under it"""
        V = s.backdrop_mesh.a[0]; I = s.backdrop_mesh.a[5].reshape(-1, 3)
        for x in s.exits:
            q = link_path(x['p'], x['d'])[::10]; q = q[np.abs(q).max(1) > 1530]; T = V[I]; a, b, c = T[:, 0], T[:, 1], T[:, 2]; low = 1e9
            for p in q:
                den = (b[:, 2] - c[:, 2]) * (a[:, 0] - c[:, 0]) + (c[:, 0] - b[:, 0]) * (a[:, 2] - c[:, 2]); den = np.where(np.abs(den) < 1e-9, 1e-9, den); l1 = ((b[:, 2] - c[:, 2]) * (p[0] - c[:, 0]) + (c[:, 0] - b[:, 0]) * (p[1] - c[:, 2])) / den; l2 = ((c[:, 2] - a[:, 2]) * (p[0] - c[:, 0]) + (a[:, 0] - c[:, 0]) * (p[1] - c[:, 2])) / den; m = np.minimum(np.minimum(l1, l2), 1 - l1 - l2); k = np.where(m > -.15)[0]
                low = min(low, V[I[k]][..., 1].min() - x['y'] if len(k) else 1e9); V[np.unique(I[k]), 1] = np.maximum(V[np.unique(I[k]), 1], x['y'] + 12.)
            s.log("exit %s: far land at least %.0f m above the tunnel floor%s" % (x['id'], low, "" if low > 12 else ", raised to 12"))
    def surface_height(s, x, z):
        """road surface if on a road (bridges too), else ground"""
        R = s.net.samples(True); d = np.hypot(R[:, 0] - x, R[:, 2] - z); i = d.argmin(); r = R[i]; al = (x - r[0]) * r[3] + (z - r[2]) * r[4]; la = -(x - r[0]) * r[4] + (z - r[2]) * r[3]
        return float(r[1] + r[5] * al - r[6] * la) if abs(la) < r[7] else float(s.ground(x, z))
    def paint_ground(s, base, talus, rock_at=(.75, 1.05), verge=(.52, .46, .38), dirt=(.55, .42, .30)):
        """default colours and layers: base colour field, rock on steep ground, gravel verge along the roads. Set your own masks after it"""
        X, Z = s.X, s.Z; sl = blur2(s.slope().astype(np.float32), .6); n = fbm(X / 14, Z / 14, 3, 44); s.rock = smoothstep(rock_at[0], rock_at[1], sl + .25 * n).astype(np.float32); s.color = np.broadcast_to(np.asarray(base, np.float32), (N, N, 3)).copy(); m = lambda c, t: s.color * (1 - t[..., None]) + np.asarray(c, np.float32) * t[..., None]; s.color = m(talus, s.rock)
        v = smoothstep(5.5, 1.2, s.E + 2.2 * n) * (1 - s.rock); s.gravel = np.maximum(s.gravel, v); s.color = m(verge, v * .75)
    def preview(s, path, tod=1):
        """hill-shaded map with roads, for a quick look without the engine"""
        gz, gx = np.gradient(s.H, CELL); n = np.stack([-gx, np.ones_like(gx), -gz], -1); n /= np.linalg.norm(n, axis=-1)[..., None]; c = s.color * (np.clip(n @ s.sun(tod), 0, 1) * .8 * s.lightmap[..., tod] + .35)[..., None]; k = s.Dall < 5; c[k] = c[k] * .3 + .6; c[s.hole] = (1, 0, 1); write_png(path, np.clip(c, 0, 1))
