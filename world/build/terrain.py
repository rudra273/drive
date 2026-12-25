"""Heightfield carved to the road. -> raw/terrain.npz. Grid 4 m, 3072 m square centred on the origin."""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from util import *
SIZE = 3072.0; CELL = 4.0; NG = int(SIZE/CELL)+1; ORG = -SIZE/2
COAST = np.array([(-9000,1900),(-2600,1150),(-1600,850),(-1150,772),(-900,778),(-640,768),(-420,752),(-150,744),(80,742),(220,728),(330,672),(410,634),(480,650),
 (580,702),(700,708),(820,682),(925,640),(1005,560),(1070,470),(1096,400),(1080,352),(1000,338),(915,322),(868,300),(905,268),(1000,250),(1085,232),(1100,170),(1098,60),(1062,-20),
 (1050,-110),(1090,-230),(1210,-380),(1420,-560),(1800,-820),(3000,-1500),(9000,-2900),(9000,-9500),(-9500,-9500),(-9500,1900)], float)
T = dict(np.load(os.path.join(RAW, "track.npz")))
P = T['p']; TN = T['t']; HW = T['hw']; BK = T['bank']; DS = float(T['ds']); N = int(T['N'])
RT = np.c_[-TN[:, 2], TN[:, 0]]; RT /= np.linalg.norm(RT, axis=1)[:, None]   # right vector (x,z)

def sdf_coast(x, z):
    """+ inland, - at sea"""
    sh = x.shape; x = x.ravel(); z = z.ravel(); d = np.full(x.shape, 1e9); ins = np.zeros(x.shape, bool)
    n = len(COAST)
    for i in range(n):
        a, b = COAST[i], COAST[(i+1) % n]; e = b-a
        t = np.clip(((x-a[0])*e[0]+(z-a[1])*e[1])/(e@e), 0, 1)
        d = np.minimum(d, np.hypot(x-a[0]-t*e[0], z-a[1]-t*e[1]))
        c = ((a[1] <= z) != (b[1] <= z)); 
        if e[1] != 0: ins ^= c & (x < a[0]+(z-a[1])*e[0]/e[1])
    return np.where(ins, d, -d).reshape(sh)

# bridge = where the road centre is over the inlet; tunnel = fixed straight through the ridge
_sd = sdf_coast(P[:, 0], P[:, 2])
_b = np.where((_sd < 17) & (P[:, 0] > 1000) & (P[:, 2] > 180) & (P[:, 2] < 420))[0]
BR0, BR1 = int(_b.min()), int(_b.max())
_t = np.where((P[:, 0] < -165) & (P[:, 0] > -300) & (P[:, 2] < -400))[0]
TU0, TU1 = int(_t.min()), int(_t.max())
IS_BR = np.zeros(N, bool); IS_BR[BR0:BR1+1] = True
IS_TU = np.zeros(N, bool); IS_TU[TU0:TU1+1] = True
ROOF = 10.5

SUB = 2; Ps = P[::SUB]; RTs = RT[::SUB]; HWs = HW[::SUB]; BKs = BK[::SUB]; BRs = IS_BR[::SUB]; TUs = IS_TU[::SUB]
def near(x, z):
    """distance to centreline, index, signed lateral"""
    x = np.asarray(x, np.float32).ravel(); z = np.asarray(z, np.float32).ravel()
    d = np.empty(x.size, np.float32); ix = np.empty(x.size, np.int32)
    px = P[:, 0].astype(np.float32); pz = P[:, 2].astype(np.float32)
    for a in range(0, x.size, 20000):
        q = (x[a:a+20000, None]-px)**2+(z[a:a+20000, None]-pz)**2
        k = q.argmin(1); ix[a:a+20000] = k; d[a:a+20000] = np.sqrt(q[np.arange(len(k)), k])
    lat = (x-P[ix, 0])*RT[ix, 0]+(z-P[ix, 2])*RT[ix, 1]
    return d, ix, lat

def field(x, z, power, eps):
    """IDW of road elevation"""
    x = np.asarray(x, np.float32).ravel(); z = np.asarray(z, np.float32).ravel(); o = np.empty(x.size)
    q = P[::6]; 
    for a in range(0, x.size, 20000):
        w = ((x[a:a+20000, None]-q[:, 0])**2+(z[a:a+20000, None]-q[:, 2])**2+eps)**(-power/2)
        o[a:a+20000] = (w*q[:, 1]).sum(1)/w.sum(1)
    return o

def corridor(x, z):
    """road-plane height at points near the road (high-power IDW of the banked planes), no bridge samples"""
    x = np.asarray(x, float).ravel(); z = np.asarray(z, float).ravel(); o = np.empty(x.size)
    ok = ~BRs; p = Ps[ok]; r = RTs[ok]; b = BKs[ok]; lim = HWs[ok]+10
    for a in range(0, x.size, 10000):
        dx = x[a:a+10000, None]-p[:, 0]; dz = z[a:a+10000, None]-p[:, 2]
        w = (dx*dx+dz*dz+4.0)**-3.5
        lat = np.clip(dx*r[:, 0]+dz*r[:, 1], -lim, lim)
        o[a:a+10000] = (w*(p[:, 1]-lat*b)).sum(1)/w.sum(1)
    return o

def natural(x, z, d, base):
    """natural ground before carving. d = distance to road, base = smooth road elevation field"""
    sd = sdf_coast(x, z)
    sdn = sd+9*fbm(x/70, z/70, 4, 3)*smoothstep(0, 25, np.abs(sd)+8)+3*noise(x/17, z/17, 9)
    r = smoothstep(14, 150, d)
    inland = smoothstep(20, 260, sd)
    # broad mountain masses
    north = smoothstep(-560, -1500, z); west = smoothstep(-1000, -1700, x)*smoothstep(900, 300, z)
    R1 = ridged(x/620, z/620, 6, 21); R2 = ridged(x/230+4, z/230, 5, 40)
    far = smoothstep(60, 700, d)
    h = base+r*inland*(38*fbm(x/170, z/170, 5, 1)+26*(R2-.32))
    h = h+far*inland*(150*(R1-.12)+190*north*(.35+R1)+130*west*(.3+R1))
    # massif inside the loop hides the far side of the circuit
    def bump(cx, cz, rx, rz, a): return a*np.exp(-(((x-cx)/rx)**2+((z-cz)/rz)**2))
    h = h+smoothstep(25, 170, d)*(bump(60, 60, 330, 260, 105)+bump(-430, -230, 260, 230, 75)+bump(330, -290, 150, 120, 34))*(.65+.8*R1)
    # ridge over the tunnel
    m = (P[TU0]+P[TU1])/2; t = TN[(TU0+TU1)//2]
    al = (x-m[0])*t[0]+(z-m[2])*t[2]; la = (x-m[0])*-t[2]+(z-m[2])*t[0]
    h = h+(50*np.exp(-(al/95)**4)*np.exp(-(la/330)**2))*(.8+.35*fbm(x/60, z/60, 4, 5))
    # rock buttresses beside the summit road (cuttings)
    h = h+22*smoothstep(8, 26, d)*np.exp(-(((x-360)/170)**2+((z+580)/70)**2))*(.7+.6*R2)
    # coast profile: cliffs, softening to a beach at the west end
    beach = smoothstep(-560, -760, x)*smoothstep(400, 700, z)
    w = 15+75*beach+10*noise(x/60, z/60, 77)*(1-beach)
    c = smoothstep(-3, 1, sdn/np.maximum(w, 5)*4-2.6)
    c = np.where(sdn > w, 1, c)
    c = c*(1-beach)+beach*np.clip(sdn/w, 0, 1)**1.35
    strata = 1.6*np.sin(h*.0+18*c+3*fbm(x/40, z/40, 3, 8))*(c*(1-c)*4)*(1-beach)
    sea = np.where(sdn < 0, np.maximum(-24, -1.2+sdn*.16), -1.2+np.minimum(sdn, 6)*.15)
    sea = sea+2.6*np.clip(ridged(x/26, z/26, 4, 91)-.45, 0, 1)*4*np.exp(-(np.minimum(sdn, 0)/14)**2)*(1-beach)
    out = sea*(1-c)+np.maximum(h, 3+0*h)*c+strata
    return out, sd

def shape(x, z, full=False):
    """final ground height (unsunk). returns T, natural, d, lat, idx, sd"""
    sh = np.shape(x); x = np.asarray(x, float).ravel(); z = np.asarray(z, float).ravel()
    d, ix, lat = near(x, z)
    base = field(x, z, 3.0, 40.0**2)
    nat, sd = natural(x, z, d, base)
    H = nat.copy(); m = np.where(d < 75)[0]
    C = corridor(x[m], z[m]); i = ix[m]; hw = HW[i]
    dm = d[m]
    # verge falls gently away, then blends to natural ground
    C = C-.10-.035*np.clip(dm-hw-1.6, 0, 9)
    diff = np.abs(nat[m]-C); W = np.clip(diff*.95, 9, 40)
    cut = (nat[m] > C); W = np.where(cut, np.clip(diff*.55, 6, 34), W)
    # steeper cutting around the tunnel mouths
    s = np.minimum(np.abs(i-TU0), np.abs(i-TU1))*DS; W = np.where((s < 70) & cut, np.minimum(W, 7+s*.12), W)
    b = smoothstep(0, 1, (dm-hw-5.5)/W)
    # abutments: carve fades out over the bridge
    bf = np.zeros(len(m)); q = IS_BR[i]; bf[q] = smoothstep(2, 14, np.minimum(i[q]-BR0, BR1-i[q])*DS)
    b = np.maximum(b, bf)
    out = C*(1-b)+nat[m]*b
    tu = IS_TU[i] & (np.abs(lat[m]) < 45)
    roof = P[i, 1]+ROOF+.7*fbm(x[m]/18, z[m]/18, 3, 6)
    out = np.where(tu, np.maximum(roof*1.0, nat[m]*smoothstep(4, 30, dm)+roof*(1-smoothstep(4, 30, dm))), out)
    H[m] = out
    return [a.reshape(sh) for a in (H, nat, d, lat, ix, sd)]

def grid():
    g = ORG+np.arange(NG)*CELL; return np.meshgrid(g, g)   # X[iz,ix], Z[iz,ix]
if __name__ == "__main__":
    import time; t0 = time.time()
    X, Z = grid(); H, nat, d, lat, ix, sd = shape(X, Z)
    hw = HW[ix]; tu = IS_TU[ix]; br = IS_BR[ix]
    sink = 1.3*(1-smoothstep(0, 1, (d-hw-6.0)/3.2)); sink[tu] = 0; sink[br] = 0
    M = H-sink
    # under and beside the viaduct deck the ground must stay below the road plane
    lim = P[ix, 1]-BK[ix]*np.clip(lat, -14, 14)-1.3+3.0*smoothstep(0, 1, (d-hw-6.0)/3.2); q = br & (d < hw+9.2); M[q] = np.minimum(M[q], lim[q])
    np.savez(os.path.join(RAW, "terrain.npz"), M=M.astype(np.float32), H=H.astype(np.float32), d=d, lat=lat.astype(np.float32), ix=ix, sd=sd.astype(np.float32))
    print("time %.1f" % (time.time()-t0), "h", M.min(), M.max(), "bridge", BR0, BR1, (BR1-BR0)*DS, "tunnel", (TU1-TU0)*DS, "at", TU0, "track sd min", _sd.min(), "under bridge", H[br & (d < 6)].min())
    # preview hillshade
    gz, gx = np.gradient(M, CELL); n = np.stack([-gx, np.ones_like(M), -gz], -1); n /= np.linalg.norm(n, axis=-1)[..., None]
    L = np.array([-.5, .6, .62]); L /= np.linalg.norm(L); sh = np.clip(n@L, 0, 1)*.85+.15
    col = np.stack([.35+M/700, .5+M/900, .25+M/800], -1); col[n[..., 1] < .72] = (.55, .5, .45); col[M < 0] = (.1, .3, .45); col = col*sh[..., None]
    col[(d < hw)] = (.95, .95, .95); col[(d < hw) & br] = (1, .2, .2); col[(d < hw) & tu] = (.2, .2, 1)
    write_png(sys.argv[-1], np.clip(col, 0, 1))
