"""Everything that drives or stands about: cars, van, truck, bus, motorbike with rider, and a person. One mesh each, front -Z, wheels on the ground at y 0.
usage: worlds/build/traffic.sh. Result: game/traffic/traffic.res
Vehicles (traffic.gdshader): UV2.x kind 0 plain, 7 glass, 8 paint, 9 wheel (UV = height and z of its hub, UV2.y 1 = it steers), 10 tail lamp, 11 head lamp, 12 indicator (UV2.y side).
In the far meshes UV.x is the number of the model: all of them are one mesh there, and each instance shows only its own.
People (person.gdshader): UV2.x 1 skin 2 shirt 3 trousers 4 hair 5 shoes, UV = height of the joint and how far it swings."""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from owutil import MB, Mesh, Pack
from carkit import *
W1 = (1., 1., 1.); DK = (.045, .047, .052); GL = (.055, .065, .075); RUB = (.035, .035, .038); RIM = (.46, .47, .49)
A = lambda *q: np.array(q, float)

def wheel(m, s, x, z, front, r=.33, wide=.20, spokes=5, uv=None):
    """disc with spokes, outside at x on side s; it turns about its hub in the shader"""
    uv = uv or (r, z); f = 1. if front else 0.; n = 14; a = np.linspace(0, 2 * np.pi, n + 1); c = lambda q, rr, g: (s * (x + g), r + rr * np.sin(q), z + rr * np.cos(q))
    for i in range(n):
        orient(m, [c(a[i], r, .012), c(a[i], r * .66, .020), c(a[i + 1], r * .66, .020), c(a[i + 1], r, .012)], (s, 0, 0), RUB, WHEEL, uv, f)
        orient(m, [c(a[i], r, .012), c(a[i], r, -wide), c(a[i + 1], r, -wide), c(a[i + 1], r, .012)], (0, np.sin(a[i] + .2), np.cos(a[i] + .2)), RUB, WHEEL, uv, f)
    orient(m, [c(q, r * .66, .014) for q in (.785, 2.356, 3.927, 5.498)], (s, 0, 0), (.10, .10, .105), WHEEL, uv, f)
    for i in range(spokes):
        q = 2 * np.pi * i / spokes; w = .22; orient(m, [c(q - w * 1.6, r * .16, .026), c(q - w * .7, r * .64, .024), c(q + w * .7, r * .64, .024), c(q + w * 1.6, r * .16, .026)], (s, 0, 0), RIM, WHEEL, uv, f)

def loft(m, rings, col, k=0., uv=UW, ky=0., n=8, caps=(True, True)):
    """smooth skin over rings of (centre, half axis u, half axis v)"""
    a = np.linspace(0, 2 * np.pi, n + 1); V = []; N = []
    for c, u, v in rings:
        c, u, v = A(*c), A(*u), A(*v); V.append(c + np.cos(a)[:, None] * u + np.sin(a)[:, None] * v)
        q = np.cos(a)[:, None] * u / (u @ u) + np.sin(a)[:, None] * v / (v @ v); N.append(q / np.linalg.norm(q, axis=1)[:, None])
    V, N = np.array(V), np.array(N); d = np.cross(V[1, 1] - V[0, 0], V[1, 0] - V[0, 0])
    m.grid(V, N, uv, tuple(col) + (1.,), (k, ky), flip=bool(d @ N[0, 0] < 0))
    for e, o in ((0, 1), (-1, -2)):
        if caps[e]:
            c = A(*rings[e][0]); out = c - A(*rings[o][0])
            for i in range(n): orient(m, [c, V[e, i], V[e, i + 1]], out, col, k, uv, ky)
flat = lambda x, y, z, rx, rz: ((x, y, z), (rx, 0, 0), (0, 0, rz))        # ring lying flat
stand = lambda x, y, z, rx, ry: ((x, y, z), (rx, 0, 0), (0, ry, 0))      # ring standing across the way
def block(m, x, y, z, col, k=0., uv=UW, ky=0.):
    """box between pairs of coordinates"""
    x, y, z = sorted(x), sorted(y), sorted(z); m.box((sum(x) / 2, sum(y) / 2, sum(z) / 2), (np.ptp(x) / 2, 0, 0), (0, np.ptp(y) / 2, 0), (0, 0, np.ptp(z) / 2), tuple(col) + (1.,), bottom=True, uvc=uv, uv2=(k, ky))
def pane(m, x, y, z, out, col, k): orient(m, [(x[0], y[0], z[0]), (x[1], y[0], z[0]), (x[1], y[1], z[1]), (x[0], y[1], z[1])] if out[0] == 0 else [(x[0], y[0], z[0]), (x[0], y[0], z[1]), (x[1], y[1], z[1]), (x[1], y[1], z[0])], out, col, k)
def lamps(m, w, y, zf, zr, h=.14, b=.26):
    for s in (-1, 1):
        for z, o, k, c in ((zf, -1, HEAD, (.80, .82, .84)), (zr, 1, TAIL, (.50, .035, .03))):
            pane(m, (s * (w - b), s * w), (y, y + h), (z, z), (0, 0, o), c, k); pane(m, (s * (w - b), s * w), (y - .07, y - .01), (z, z), (0, 0, o), (.55, .27, .03), BLINK)
    for i in range(len(m.uv2)):        # which side an indicator is on
        if m.uv2[i][0, 0] == BLINK: q = m.uv2[i].copy(); q[:, 1] = np.sign(m.v[i][:, 0].mean()); m.uv2[i] = q

def light_car(shape):
    m = car(shape, 0, lambda m, s, x, z, front: wheel(m, s, x, z, front)); q = SHAPES[shape]
    for s in (-1, 1):
        for z, o in ((q['z'][0] - .016, -1), (q['z'][-1] + .016, 1)): x = q['w'][0 if o < 0 else -1]; pane(m, (s * x * .62, s * x * .92), (.45, .51), (z, z), (0, 0, o), (.55, .27, .03), BLINK)
    block(m, (-.7, .7), (.16, .40), (q['wheels'][0] - .3, q['wheels'][1] + .3), (.02, .02, .022)); lamps_side(m); return m
def lamps_side(m):
    for i in range(len(m.uv2)):
        if m.uv2[i][0, 0] == BLINK: q = m.uv2[i].copy(); q[:, 1] = np.sign(m.v[i][:, 0].mean()); m.uv2[i] = q

def truck():
    m = MB(); white = (.70, .71, .70); R = .46
    block(m, (-.42, .42), (.55, .78), (-3.2, 3.7), DK); block(m, (-1.14, 1.14), (.92, 3.18), (-1.62, 3.72), white); block(m, (-1.16, 1.16), (.86, .96), (-1.64, 3.74), (.30, .31, .32))
    for x in (-1.15, 1.15): block(m, (x, x * .995), (3.10, 3.20), (-1.63, 3.73), (.42, .43, .44)); block(m, (x, x * .99), (1.55, 1.95), (-1.0, 3.1), W1, PAINT)      # stripe along the box
    for x in (-.03, .03): pass
    block(m, (-.012, .012), (.98, 3.12), (3.72, 3.735), (.36, .37, .38)); block(m, (-1.0, 1.0), (.50, .66), (3.62, 3.74), DK)
    # cab
    Z = [-3.62, -3.66, -3.60, -3.34, -3.10]; Y = [.50, 1.10, 1.62, 2.52, 2.62]
    V = [[(-1.06, y, z), (-.92, y, z - .07), (.92, y, z - .07), (1.06, y, z)] for y, z in zip(Y, Z)]; sheet(m, V, W1, PAINT, (0, .2, -1))
    for s in (-1, 1): orient(m, [(s * 1.06, .50, -3.62), (s * 1.06, 1.62, -3.60), (s * 1.06, 1.62, -1.78), (s * 1.06, .50, -1.78)], (s, 0, 0), W1, PAINT); orient(m, [(s * 1.06, 1.62, -3.60), (s * 1.06, 2.52, -3.34), (s * 1.06, 2.62, -1.78), (s * 1.06, 1.62, -1.78)], (s, 0, 0), W1, PAINT); orient(m, [(s * 1.07, 1.66, -3.50), (s * 1.07, 2.38, -3.28), (s * 1.07, 2.38, -2.45), (s * 1.07, 1.60, -2.45)], (s, 0, 0), GL, GLASS); block(m, (s * 1.16, s * 1.30), (1.75, 2.25), (-3.52, -3.44), DK)
    block(m, (-1.06, 1.06), (2.56, 2.66), (-3.16, -1.78), W1, PAINT); block(m, (-1.05, 1.05), (.52, 2.6), (-1.80, -1.76), W1, PAINT); orient(m, [(-.94, 1.64, -3.69), (.94, 1.64, -3.69), (.94, 2.46, -3.45), (-.94, 2.46, -3.45)], (0, .2, -1), GL, GLASS)
    block(m, (-.70, .70), (1.12, 1.40), (-3.76, -3.68), DK); block(m, (-1.05, 1.05), (.42, .78), (-3.76, -3.60), (.13, .135, .14)); lamps(m, 1.0, .82, -3.755, 3.745)
    for s in (-1, 1): wheel(m, s, 1.05, -2.62, True, R, .28, 6); wheel(m, s, 1.08, 2.15, False, R, .50, 6); block(m, (s * 1.0, s * 1.10), (.50, .84), (-1.4, 1.4), (.20, .205, .21))
    return m
def bus():
    m = MB(); R = .48; x = 1.24; zf, zr = -5.2, 5.2
    for s in (-1, 1):
        orient(m, [(s * x, .32, zf), (s * x, 1.35, zf), (s * x, 1.35, zr), (s * x, .32, zr)], (s, 0, 0), W1, PAINT); orient(m, [(s * x, 1.35, zf), (s * x, 2.72, zf), (s * x, 2.72, zr), (s * x, 1.35, zr)], (s, 0, 0), GL, GLASS)
        orient(m, [(s * x, 2.62, zf), (s * (x - .10), 2.98, zf + .1), (s * (x - .10), 2.98, zr - .1), (s * x, 2.62, zr)], (s, .5, 0), (.72, .73, .72)); block(m, (s * x, s * (x + .012)), (.98, 1.10), (zf, zr), (.72, .73, .72))
        for z in np.arange(zf + 1.45, zr - .5, 1.42): block(m, (s * x, s * (x + .008)), (1.35, 2.66), (z - .05, z + .05), DK)
        wheel(m, s, 1.20, -2.75, True, R, .28, 7); wheel(m, s, 1.20, 2.85, False, R, .55, 7); block(m, (s * 1.32, s * 1.46), (1.9, 2.5), (zf - .22, zf - .12), DK)
    for z in (-3.45, 1.0): orient(m, [(x + .014, .40, z - .55), (x + .014, 2.5, z - .55), (x + .014, 2.5, z + .55), (x + .014, .40, z + .55)], (1, 0, 0), GL, GLASS)
    block(m, (-x + .1, x - .1), (2.94, 3.02), (zf + .1, zr - .1), (.72, .73, .72)); block(m, (-.6, .6), (3.0, 3.20), (-1.2, 1.2), (.60, .61, .60)); block(m, (-x, x), (.30, .36), (zf, zr), DK)
    for z, o in ((zf, -1), (zr, 1)):
        e = z + o * .07; sheet(m, [[(-x, y, z), (-x * .85, y, e), (x * .85, y, e), (x, y, z)] for y in (.32, 1.30)], W1, PAINT, (0, 0, o)); sheet(m, [[(-x, y, z), (-x * .85, y, e), (x * .85, y, e), (x, y, z)] for y in (1.30, 2.70)], GL if o < 0 else W1, GLASS if o < 0 else PAINT, (0, 0, o)); orient(m, [(-x, 2.66, z), (x, 2.66, z), (x - .1, 2.98, z - o * .1), (-x + .1, 2.98, z - o * .1)], (0, .5, o), (.72, .73, .72))
        if o > 0: orient(m, [(-.85, 1.75, e + .01), (.85, 1.75, e + .01), (.85, 2.5, e + .01), (-.85, 2.5, e + .01)], (0, 0, 1), GL, GLASS)
        else: block(m, (-.8, .8), (2.45, 2.68), (e - .012, e), (.62, .40, .06), HEAD)      # the board with the line
    lamps(m, 1.05, .70, zf - .075, zr + .075, .16, .30); return m

def bike():
    m = MB(); R = .31; blk = (.05, .05, .055); steel = (.38, .39, .40)
    for z, f in ((-.70, 1.), (.66, 0.)):
        for s in (-1, 1): wheel(m, s, .045, z, f > 0, R, .05, 5)
        block(m, (-.07, .07), (R * 1.75, R * 2.06), (z - .22, z + .22), blk if f else W1, 0. if f else PAINT)
    for s in (-1, 1): loft(m, [((s * .085, .31, -.70), (.022, 0, 0), (0, 0, .022)), ((s * .085, .98, -.44), (.022, 0, 0), (0, 0, .022))], steel, n=5); loft(m, [stand(s * .10, .33, .66, .02, .02), stand(s * .10, .42, .05, .02, .025)], blk, n=5); loft(m, [stand(s * .13, .30, .10, .045, .045), stand(s * .14, .34, .80, .05, .05)], steel, n=6)
    loft(m, [((-.36, 1.04, -.36), (0, 0, .018), (0, .018, 0)), ((.36, 1.04, -.36), (0, 0, .018), (0, .018, 0))], blk, n=5); loft(m, [stand(0, .46, -.28, .14, .16), stand(0, .44, .02, .17, .19), stand(0, .46, .28, .12, .15)], steel, n=8)
    loft(m, [stand(0, .82, -.42, .07, .06), stand(0, .86, -.26, .15, .13), stand(0, .83, .02, .14, .11), stand(0, .76, .14, .09, .05)], W1, PAINT); loft(m, [stand(0, .76, .08, .10, .05), stand(0, .79, .35, .13, .05), stand(0, .86, .82, .08, .04)], blk, n=8); loft(m, [stand(0, .70, .30, .10, .07), stand(0, .80, .92, .05, .05)], W1, PAINT, n=6)
    loft(m, [stand(0, .88, -.56, .09, .09), stand(0, .88, -.44, .10, .10)], blk, n=8); pane(m, (-.075, .075), (.81, .95), (-.575, -.575), (0, 0, -1), (.80, .82, .84), HEAD); pane(m, (-.06, .06), (.80, .87), (.94, .94), (0, 0, 1), (.50, .035, .03), TAIL)
    for s in (-1, 1): block(m, (s * .16, s * .22), (.86, .91), (-.46, -.42), (.55, .27, .03), BLINK); block(m, (s * .10, s * .16), (.76, .81), (.88, .92), (.55, .27, .03), BLINK); block(m, (s * .30, s * .42), (1.16, 1.25), (-.40, -.38), blk)
    # rider
    jk, tr, sh = (.10, .11, .13), (.075, .085, .12), (.04, .04, .045)
    loft(m, [flat(0, .86, .34, .17, .13), flat(0, 1.02, .28, .16, .12), flat(0, 1.25, .16, .20, .12), flat(0, 1.40, .08, .19, .10), flat(0, 1.47, .06, .08, .07)], W1, PAINT)
    for s in (-1, 1):
        loft(m, [((s * .09, .90, .30), (.08, 0, 0), (0, .085, 0)), ((s * .19, .78, -.10), (.065, 0, 0), (0, .07, 0))], tr, n=6); loft(m, [flat(s * .19, .80, -.10, .06, .065), flat(s * .19, .38, .14, .045, .05)], tr, n=6); block(m, (s * .15, s * .24), (.29, .39), (-.02, .24), sh)
        loft(m, [((s * .21, 1.38, .07), (.05, 0, 0), (0, .055, 0)), ((s * .29, 1.16, -.12), (.042, 0, 0), (0, .045, 0)), ((s * .29, 1.06, -.34), (.035, 0, 0), (0, .035, 0))], W1, PAINT, n=6); block(m, (s * .25, s * .33), (1.01, 1.09), (-.41, -.31), sh)
    loft(m, [flat(0, 1.44, .04, .07, .08), flat(0, 1.52, .01, .115, .135), flat(0, 1.62, .01, .13, .155), flat(0, 1.71, .02, .10, .12), flat(0, 1.75, .02, .04, .05)], W1, PAINT, n=10); pane(m, (-.095, .095), (1.55, 1.65), (-.135, -.135), (0, .1, -1), GL, GLASS)
    lamps_side(m); return m

def far(shape):
    m = car(shape, 1, lambda *q: None); return m
def far_box(parts):
    m = MB()
    for p in parts: block(m, *p)
    return m
FAR = dict(hatch=far("hatch"), saloon=far("saloon"), van=far("van"),
    truck=far_box([((-1.14, 1.14), (.90, 3.18), (-1.62, 3.72), (.70, .71, .70)), ((-1.06, 1.06), (.45, 1.62), (-3.70, -1.76), W1, PAINT), ((-1.04, 1.04), (1.62, 2.36), (-3.52, -1.78), GL, GLASS), ((-1.05, 1.05), (2.36, 2.64), (-3.36, -1.78), W1, PAINT), ((-1.0, 1.0), (0., .9), (-3.05, -2.2), DK), ((-1.05, 1.05), (0., .9), (1.7, 2.6), DK), ((-.95, .95), (.80, .92), (-3.75, -3.70), (.80, .82, .84), HEAD), ((-1., 1.), (.80, .92), (3.72, 3.75), (.50, .035, .03), TAIL)]),
    bus=far_box([((-1.24, 1.24), (.32, 1.35), (-5.25, 5.25), W1, PAINT), ((-1.23, 1.23), (1.35, 2.66), (-5.24, 5.2), GL, GLASS), ((-1.2, 1.2), (2.66, 2.98), (-5.2, 5.2), (.72, .73, .72)), ((-1.22, 1.22), (0., .4), (-3.2, -2.3), DK), ((-1.22, 1.22), (0., .4), (2.4, 3.3), DK), ((-1., 1.), (.70, .84), (-5.29, -5.25), (.80, .82, .84), HEAD), ((-1., 1.), (.70, .84), (5.25, 5.29), (.50, .035, .03), TAIL)]),
    bike=far_box([((-.05, .05), (0., .62), (-1.0, -.42), RUB), ((-.05, .05), (0., .62), (.36, .96), RUB), ((-.16, .16), (.40, .95), (-.45, .75), W1, PAINT), ((-.22, .22), (.90, 1.46), (.02, .36), W1, PAINT), ((-.12, .12), (1.48, 1.75), (-.12, .15), W1, PAINT), ((-.10, .10), (.80, .94), (-.58, -.50), (.80, .82, .84), HEAD), ((-.08, .08), (.80, .87), (.90, .94), (.50, .035, .03), TAIL)]))
NAMES = ["hatch", "saloon", "van", "truck", "bus", "bike"]
MODEL = dict(hatch=light_car("hatch"), saloon=light_car("saloon"), van=light_car("van"), truck=truck(), bus=bus(), bike=bike())
one = MB()
for i, n in enumerate(NAMES): v, nn, uv, uv2, c, ix = FAR[n].out(); one.add(v, nn, np.full((len(v), 2), [i, 0.], np.float32), ix, c, uv2)

def person():
    m = MB(); SK, SH, TR, HA, BO = 1., 2., 3., 4., 5.; w = W1; still = (0., 0.)
    for s in (-1, 1):
        leg, arm = (.90, s * .55), (1.40, -s * .50)
        loft(m, [flat(s * .085, .93, .0, .088, .095), flat(s * .09, .70, -.005, .072, .078), flat(s * .09, .48, -.005, .055, .060), flat(s * .09, .30, .012, .052, .058), flat(s * .09, .07, .01, .046, .055)], w, TR, leg, n=7); loft(m, [stand(s * .092, .045, -.17, .035, .03), stand(s * .092, .05, -.06, .05, .05), stand(s * .092, .05, .07, .04, .05)], w, BO, leg, n=6)
        loft(m, [flat(s * .195, 1.43, .0, .055, .06), flat(s * .225, 1.27, .005, .048, .052), flat(s * .238, 1.10, .0, .042, .046)], w, SH, arm, n=6); loft(m, [flat(s * .238, 1.11, .0, .034, .036), flat(s * .24, .90, -.03, .028, .032), flat(s * .24, .82, -.04, .022, .035)], w, SK, arm, n=6)
    loft(m, [flat(0, .88, .0, .160, .110), flat(0, 1.0, .0, .155, .105), flat(0, 1.18, -.005, .170, .112), flat(0, 1.34, .0, .190, .112), flat(0, 1.44, .005, .165, .09), flat(0, 1.49, .005, .07, .06)], w, SH, still, n=9)
    loft(m, [flat(0, 1.47, .0, .05, .052), flat(0, 1.54, -.005, .05, .055), flat(0, 1.565, -.02, .062, .075), flat(0, 1.63, -.012, .076, .092), flat(0, 1.70, -.005, .074, .090), flat(0, 1.76, .0, .045, .055)], w, SK, still, n=8)
    loft(m, [flat(0, 1.60, .045, .080, .066), flat(0, 1.68, .022, .086, .090), flat(0, 1.75, .008, .072, .088), flat(0, 1.79, .008, .03, .04)], w, HA, still, n=8); return m
P = person(); DIMS = dict(hatch=(2.02, .88, 1.45), saloon=(2.26, .90, 1.42), van=(2.44, .93, 1.92), truck=(3.75, 1.16, 3.2), bus=(5.28, 1.25, 3.1), bike=(1.02, .36, 1.75))
AXLE = dict(hatch=(1.28, 1.24, .33), saloon=(1.40, 1.36, .33), van=(1.58, 1.50, .33), truck=(2.62, 2.15, .46), bus=(2.75, 2.85, .48), bike=(.70, .66, .31))
MASS = dict(hatch=1150., saloon=1400., van=1900., truck=6000., bus=11000., bike=230.)
tri = lambda q: sum(len(i) for i in q.i) // 3
print({n: (tri(MODEL[n]), tri(FAR[n])) for n in NAMES}, "all far", tri(one), "person", tri(P))
p = Pack("traffic"); p.write(dict(models=[dict(name=n, mesh=Mesh(MODEL[n], compress=False), half=DIMS[n][:2], height=DIMS[n][2], axles=AXLE[n][:2], radius=AXLE[n][2], mass=MASS[n]) for n in NAMES], far=Mesh(one, compress=False), person=Mesh(P, compress=False)))
