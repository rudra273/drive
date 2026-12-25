"""Track layout: polygon with corner radii -> smooth closed centreline, elevation, bank, width. -> raw/track.npz"""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from util import *
# x (east), z (south), corner radius, elevation
P = [(-780,700,110,13),(180,700,300,22),(430,585,150,27),(650,672,115,31),(880,622,170,33),(1045,440,130,34),
     (1035,118,38,40),(600,62,21,64),(588,14,21,68),(945,-62,21,94),(955,-110,21,98),(560,-190,24,124),(545,-240,24,128),
     (790,-420,75,146),(500,-570,150,154),(210,-490,190,157),(-60,-615,210,153),(-390,-560,170,141),(-640,-650,120,126),
     (-905,-490,105,106),(-835,-200,100,82),(-1040,10,85,60),(-890,235,75,43),(-1075,450,85,27)]
STEP = 2.0
def build():
    n = len(P); pts = np.array([p[:2] for p in P], float); R = [p[2] for p in P]; el = [p[3] for p in P]
    path = []; marks = []; L = 0.0
    for i in range(n):
        a, b, c = pts[i-1], pts[i], pts[(i+1) % n]
        u = (a-b)/np.linalg.norm(a-b); v = (c-b)/np.linalg.norm(c-b)
        ang = np.arccos(np.clip(u@v, -1, 1)); t = R[i]/np.tan(ang/2)
        t0 = b+u*t; t1 = b+v*t
        bis = (u+v)/np.linalg.norm(u+v); ctr = b+bis*R[i]/np.sin(ang/2)
        a0 = np.arctan2(*(t0-ctr)[::-1]); a1 = np.arctan2(*(t1-ctr)[::-1]); da = (a1-a0+np.pi) % (2*np.pi)-np.pi
        m = max(8, int(abs(da)*R[i]/1.0)); th = a0+da*np.linspace(0, 1, m)
        arc = ctr+R[i]*np.c_[np.cos(th), np.sin(th)]
        if path:
            gap = np.linalg.norm(arc[0]-path[-1][-1]); chk = (arc[0]-path[-1][-1])@(-u)
            if chk < 0: print("WARN overlap at vertex", i, round(chk, 1))
        path.append(arc); marks.append(m//2)
    poly = []; vi = []
    for i in range(n):
        vi.append(len(poly)+marks[i]); poly += list(path[i])
        e, s = path[i][-1], path[(i+1) % n][0]; k = int(np.linalg.norm(s-e)/1.0)
        for q in range(1, k): poly.append(e+(s-e)*q/k)
    poly = np.array(poly)
    def resample(p, ds):
        q = np.vstack([p, p[:1]]); d = np.r_[0, np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))]
        N = int(round(d[-1]/ds)); s = np.arange(N)*d[-1]/N
        return np.c_[[np.interp(s, d, q[:, j]) for j in range(q.shape[1])]].T, d, N
    p, d, N = resample(poly, 1.0); sv = d[vi]; Lt = d[-1]
    p = gauss_closed(p, 7.0)
    # elevation: periodic linear between vertices, smoothed
    s = np.arange(N)*Lt/N
    sx = np.r_[sv[-1]-Lt, sv, sv[0]+Lt]; ex = np.r_[el[-1], el, el[0]]
    y = np.interp(s, sx, ex); y = gauss_closed(y, 38.0)
    y = y+.55*np.sin(2*np.pi*s*round(Lt/230)/Lt)*(.5+.5*np.sin(2*np.pi*s*3/Lt+.6))  # gentle crests
    p3 = np.c_[p[:, 0], y, p[:, 1]]
    p3, d, N = resample(p3, STEP); p3 = gauss_closed(p3, 1.0); L = d[-1]; ds = L/N
    # tangent / curvature (signed, + = right turn)
    t = (np.roll(p3, -1, 0)-np.roll(p3, 1, 0)); t /= np.linalg.norm(t, axis=1)[:, None]
    th = np.arctan2(t[:, 2], t[:, 0]); dth = (np.roll(th, -1)-np.roll(th, 1)+np.pi) % (2*np.pi)-np.pi
    curv = dth/(2*ds)
    # width: 10 m, 13.5 m on the start straight, a little wider in hairpins
    s = np.arange(N)*ds
    i0 = np.argmin(np.hypot(p3[:, 0]+560, p3[:, 2]-700)); roll = -i0  # s=0 at start line region
    p3 = np.roll(p3, roll, 0); t = np.roll(t, roll, 0); curv = np.roll(curv, roll)
    hw = np.full(N, 5.0); hw += .6*smoothstep(1/60, 1/28, np.abs(curv))
    x = p3[:, 0]; st = (np.abs(p3[:, 2]-700) < 25) & (x > -680) & (x < 60); hw[st] = 6.75
    hw = gauss_closed(hw, 14/ds)
    bank = gauss_closed(np.clip(curv*2.6, -.065, .065), 9/ds)  # + = right turn -> left side high
    return dict(p=p3, t=t, curv=curv, hw=hw, bank=bank, ds=ds, L=L, N=N)
if __name__ == "__main__":
    T = build(); p = T['p']; N = T['N']; ds = T['ds']
    np.savez(os.path.join(RAW, "track.npz"), **T)
    g = (np.roll(p[:, 1], -1)-np.roll(p[:, 1], 1))/(2*ds)
    vc = (np.roll(p[:, 1], -1)+np.roll(p[:, 1], 1)-2*p[:, 1])/ds**2
    print("L %.0f N %d ds %.3f minR %.1f maxgrad %.3f min vertical R %.0f  y %.1f..%.1f bank %.3f" % (T['L'], N, ds, 1/np.abs(T['curv']).max(), np.abs(g).max(), 1/np.abs(vc).max(), p[:,1].min(), p[:,1].max(), np.abs(T['bank']).max()))
    # clearance between non adjacent parts
    a = p[::4]; D = np.linalg.norm(a[:, None, [0, 2]]-a[None, :, [0, 2]], axis=2); I = np.arange(len(a)); sep = np.abs(I[:, None]-I[None]); sep = np.minimum(sep, len(a)-sep)
    D[sep*4*ds < 90] = 1e9; k = np.unravel_index(D.argmin(), D.shape); print("min clearance %.1f at" % D.min(), a[k[0]], a[k[1]])
    for i in range(0, N, 100): print(i, "s%.0f" % (i*ds), p[i].round(0), "g%.3f" % g[i], "R%.0f" % (1/(abs(T['curv'][i])+1e-6)), end=" | ")
