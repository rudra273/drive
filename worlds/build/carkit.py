"""Low-poly cars: the parked ones of the city (city.py) and the ones that drive (traffic.py)."""
import numpy as np
from owutil import MB
UW = (960 / 1024., 704 / 1024.)      # a white spot of the street atlas
def orient(m, p, out, col, k=0., uv=UW, ky=0.):
    p = [np.asarray(q, float) for q in p]; n = np.cross(p[3] - p[0], p[1] - p[0]) if len(p) > 3 else np.cross(p[2] - p[0], p[1] - p[0])
    if np.dot(n, out) < 0: p = p[::-1]; n = -n
    m.add(p, n / max(np.linalg.norm(n), 1e-9), uv, [0, 1, 2, 0, 2, 3] if len(p) > 3 else [0, 1, 2], tuple(col) + (1.,), (k, ky))
HEAD, TAIL, BLINK, WHEEL = 11., 10., 12., 9.      # traffic.gdshader only
PAINT, GLASS = 8., 7.      # street.gdshader: car paint and car glass, both mirror the sky. Paint is white here, city_blocks.gd makes the colours
def sheet(m, V, col, k, out=None):
    """smooth grid of points V[rows, cols], front side away from the middle of the car (or towards out)"""
    V = np.asarray(V, float); gu = np.gradient(V, axis=0); gv = np.gradient(V, axis=1); n = np.cross(gu, gv); n /= np.maximum(np.linalg.norm(n, axis=-1), 1e-9)[..., None]
    o = V - np.array([0, .55, 0]) if out is None else np.broadcast_to(np.asarray(out, float), V.shape)
    if (n * o).sum() < 0: n = -n
    f = sum(np.cross(V[i + 1, j + 1] - V[i, j], V[i + 1, j] - V[i, j]) @ n[i, j] for i in range(len(V) - 1) for j in range(V.shape[1] - 1)) < 0
    m.grid(V, n, UW, tuple(col) + (1.,), (k, 0), flip=bool(f))
SHAPES = dict(      # generic bodies. z, half width, shoulder height, front is -Z. cab: z and y of screen foot, roof front, roof rear, rear screen foot
    hatch=dict(z=[-2.02, -1.88, -1.50, -.95, 0., 1.0, 1.78, 1.98], w=[.62, .78, .85, .87, .88, .88, .84, .72], y=[.62, .74, .83, .92, .95, .97, .99, .90], cab=[(-1.08, .90), (-.22, 1.43), (1.28, 1.42), (1.84, .98)], wb=.80, wr=.60, wheels=(-1.28, 1.24), pil=(.10, .95)),
    saloon=dict(z=[-2.26, -2.10, -1.65, -1.02, 0., 1.05, 2.02, 2.24], w=[.62, .79, .87, .89, .90, .90, .85, .70], y=[.60, .72, .82, .90, .93, .95, .95, .84], cab=[(-1.14, .88), (-.24, 1.40), (.72, 1.40), (1.50, .94)], wb=.81, wr=.59, wheels=(-1.40, 1.36), pil=(.06, .42)),
    van=dict(z=[-2.42, -2.28, -2.0, -1.62, -.6, 1.0, 2.30, 2.44], w=[.70, .84, .90, .92, .93, .93, .92, .88], y=[.72, .90, 1.04, 1.10, 1.12, 1.12, 1.12, 1.10], cab=[(-1.76, 1.06), (-.98, 1.84), (2.26, 1.90), (2.43, 1.10)], wb=.87, wr=.76, wheels=(-1.58, 1.50), pil=(-.50, 9.)))
def car(shape, lod=0, live=None):
    """live: for one that drives. A function (m, side, x, z, front) makes its wheels, and the lamps get kinds of their own"""
    q = SHAPES[shape]; m = MB(); van = shape == "van"; W1 = (1., 1., 1.); dk = (.045, .047, .052); gl = (.055, .065, .075); zs, wd, ty = [np.array(q[k]) for k in "zwy"]
    if lod: k = [0, 2, 5, 7]; zs, wd, ty = zs[k], np.maximum(wd[k], .74), ty[k]
    pr = lambda w, y: [(w * .93, .24), (w, .44), (w * .995, y * .52 + .22), (w * .955, y - .045), (w * .80, y + .005), (0, y + .035)] if not lod else [(w * .95, .24), (w, y * .6), (w * .86, y)]
    V = []
    for z, w, y in zip(zs, wd, ty): h = pr(w, y); V.append([(-x, v, z) for x, v in h] + [(x, v, z) for x, v in h[::-1] if x > 0 or lod])
    V = np.array(V); sheet(m, V, W1, PAINT)
    for r, o in ((0, -1.), (-1, 1.)):      # nose and tail: a band of paint over a dark lower bumper
        c = V[r]; h = len(c) // 2; L, R = c[:h + (len(c) % 2)], c[::-1][:h + (len(c) % 2)]; sheet(m, np.stack([L, R], 1), W1, PAINT, (0, 0, o))
        w = wd[r]; y0 = ty[r]; e = V[r][0, 2] + o * .012; orient(m, [(-w * .90, .25, e), (w * .90, .25, e), (w * .93, .43, e), (-w * .93, .43, e)], (0, 0, o), dk)
        for s_ in (-1, 1):
            if lod: orient(m, [(s_ * w * .55, y0 - .18, e), (s_ * w * .92, y0 - .18, e), (s_ * w * .92, y0 - .06, e), (s_ * w * .55, y0 - .06, e)], (0, 0, o), (.60, .62, .64) if o < 0 else (.42, .03, .03), 0. if not live else HEAD if o < 0 else TAIL); continue
            i = 1 if o < 0 else -2; h0, h1 = (y0 - .17, y0 - .04) if not (van and o > 0) else (.62, .98); z1 = zs[i]; w1 = wd[i] * 1.012; c1 = (.66, .69, .72) if o < 0 else (.50, .035, .03); kl = GLASS if not live else HEAD if o < 0 else TAIL
            orient(m, [(s_ * w * .56, h0, e), (s_ * w * 1.0, h0, e), (s_ * w * .97, h1, e), (s_ * w * .56, h1, e)] if not (van and o > 0) else [(s_ * w * .80, h0, e), (s_ * w * 1., h0, e), (s_ * w * .98, h1, e), (s_ * w * .80, h1, e)], (0, 0, o), c1, kl)
            orient(m, [(s_ * w * 1.005, h0, e), (s_ * w1, h0 + .02, z1), (s_ * w1, h1, z1), (s_ * w * .98, h1, e)], (s_, 0, o), c1, kl)
        if not lod:
            orient(m, [(-.25, .33 if o < 0 else .50, e + o * .006), (.25, .33 if o < 0 else .50, e + o * .006), (.25, .44 if o < 0 else .61, e + o * .006), (-.25, .44 if o < 0 else .61, e + o * .006)], (0, 0, o), (.60, .60, .57))
            if o < 0: orient(m, [(-w * .52, y0 - .16, e), (w * .52, y0 - .16, e), (w * .52, y0 - .07, e), (-w * .52, y0 - .07, e)], (0, 0, o), dk)
    # greenhouse: roof and pillars in body colour, glass as separate panes just outside of them
    (z0, y0), (z1, y1), (z2, y2), (z3, y3) = q['cab']; wb, wr = q['wb'], q['wr']
    if lod:
        sheet(m, [[(-wr, y1, z1), (wr, y1, z1)], [(-wr, y2, z2), (wr, y2, z2)]], W1, PAINT, (0, 1, 0)); orient(m, [(-wb, y0, z0), (wb, y0, z0), (wr, y1, z1), (-wr, y1, z1)], (0, .5, -1), gl, GLASS); orient(m, [(-wb, y3, z3), (wb, y3, z3), (wr, y2, z2), (-wr, y2, z2)], (0, .3, 1), W1 if van else gl, PAINT if van else GLASS)
        for s_ in (-1, 1): orient(m, [(s_ * wb, y0, z0), (s_ * wr, y1, z1), (s_ * wr, y2, z2), (s_ * wb, y3, z3)], (s_, .3, 0), W1 if van else gl, PAINT if van else GLASS)
        if van: [orient(m, [(s_ * (wb + .01), 1.12, -1.55), (s_ * (wr + .02), 1.76, -.98), (s_ * (wr + .02), 1.76, -.5), (s_ * (wb + .01), 1.12, -.5)], (s_, .2, 0), gl, GLASS) for s_ in (-1, 1)]
    else:
        zr = np.array([z1, z1 * .85 + z2 * .15, z1 * .4 + z2 * .6, z2]); yr = np.array([y1, y1 + .035, (y1 + y2) / 2 + .045, y2]); xr = np.array([-1., -.86, 0., .86, 1.]); dy = np.array([-.035, .0, .022, .0, -.035]); sheet(m, [[(x * wr * 1.03, y + d if abs(x) < 1 else np.interp(z, [z1, z2], [y1, y2]) - .035, z) for x, d in zip(xr, dy)] for z, y in zip(zr, yr)], W1, PAINT, (0, 1, 0))
        xs = np.array([-1., -.55, .55, 1.]); bow = np.array([.10, 0., 0., .10])
        for za, ya, zb_, yb, o in ((z0, y0, z1, y1 - .01, -1.), (z3, y3, z2, y2 - .01, 1.)):
            sheet(m, [[(x * wb, ya - .02, za - o * b_) for x, b_ in zip(xs, bow)], [(x * wr * 1.01, yb + (.024 if abs(x) < 1 else -.02), zb_ - o * (b_ * .5 + .012)) for x, b_ in zip(xs, bow)]], W1 if van and o > 0 else gl, PAINT if van and o > 0 else GLASS, (0, .4, o))
        if van:
            for s_ in (-1, 1): orient(m, [(s_ * .08, 1.24, 2.452), (s_ * .62, 1.24, 2.452), (s_ * .58, 1.70, 2.36), (s_ * .08, 1.70, 2.36)], (0, .1, 1), gl, GLASS)
        for s_ in (-1, 1):
            at = lambda z, t, g=0.: (s_ * ((wb * (1 - t) + wr * t) + g), 0, z)
            def P_(z, t, g=0.):      # point on the side of the cab: t 0 belt line, 1 roof
                yb = np.interp(z, [z0, z3], [y0, y3]); yt = np.interp(z, [z1, z2], [y1, y2]) - .02; return (s_ * (wb * (1 - t) + wr * 1.02 * t + g), yb * (1 - t) + yt * t, z)
            orient(m, [P_(z0 + .10, 0), P_(z1, 1), P_(z2, 1), P_(z3 - .10, 0)], (s_, .3, 0), W1, PAINT)
            lo, hi = .07, .90; fz = lambda t: z0 + .16 + (z1 - z0) * t; rz = lambda t: z3 - .20 + (z2 - z3) * t; cut = [c for c in q['pil'] if c < z3]; ed = [None] + list(cut[:1]) + [None]
            for j in range(2 if not van else 1):
                a0 = (fz(lo), fz(hi)) if j == 0 else (cut[0] + .04,) * 2; b0 = (cut[0] - .04,) * 2 if j == 0 else (rz(lo), rz(hi))
                orient(m, [P_(a0[0], lo, .008), P_(a0[1], hi, .008), P_(b0[1], hi, .008), P_(b0[0], lo, .008)], (s_, .3, 0), gl, GLASS)
            mz = z0 + .34; m.box((s_ * (wb + .13), y0 + .13, mz), (.085, 0, 0), (0, .065, 0), (0, 0, .05), W1 + (1.,), uvc=UW, uv2=(PAINT, 0))
            hy = np.interp(.3, zs, ty) - .17; orient(m, [(s_ * (np.interp(.3, zs, wd) + .004), hy, .16), (s_ * (np.interp(.3, zs, wd) + .004), hy + .03, .16), (s_ * (np.interp(.3, zs, wd) + .004), hy + .03, .34), (s_ * (np.interp(.3, zs, wd) + .004), hy, .34)], (s_, 0, 0), dk)
    for zc_ in q['wheels']:
        for s_ in (-1, 1):
            if lod: x = np.interp(zc_, zs, wd) + .02; orient(m, [(s_ * x, 0, zc_ - .24), (s_ * x, .60, zc_ - .27), (s_ * x, .60, zc_ + .27), (s_ * x, 0, zc_ + .24)], (s_, 0, 0), dk); continue
            if live: live(m, s_, min(np.interp(zc_ - .3, zs, wd), np.interp(zc_ + .3, zs, wd)), zc_, zc_ < 0)
            def disc(r, g, col, a, k=0., cy=.33, follow=False):
                p = [(s_ * ((np.interp(zc_ + r * np.cos(t), zs, wd) if follow else x0) + g), cy + r * np.sin(t), zc_ + r * np.cos(t)) for t in a]
                for j in range(1, len(p) - 1): orient(m, [p[0], p[j], p[j + 1]], (s_, 0, 0), col, k)
            x0 = min(np.interp(zc_ - .3, zs, wd), np.interp(zc_ + .3, zs, wd)); full = np.arange(10) * np.pi / 5 + np.pi / 10
            disc(.425, .010, (.012, .012, .014), np.linspace(-.22, np.pi + .22, 9), follow=True)
            if live: continue
            disc(.33, .026, (.05, .05, .054), full); disc(.225, .034, (.46, .47, .49), full); disc(.075, .040, (.20, .20, .21), full[::2])
            t = np.linspace(np.pi, 2 * np.pi, 6); sheet(m, [[(s_ * (x0 + .026 - d), .33 + .33 * np.sin(u), zc_ + .33 * np.cos(u)) for d in (0., .20)] for u in t], (.03, .03, .033), 0., (0, -1, 0))
    return m
