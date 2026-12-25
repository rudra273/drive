from util import *
import json
class MB:
    """mesh builder: positions, normals, uv, uv2, colour, indices (Godot clockwise winding)"""
    def __init__(s): s.v=[]; s.n=[]; s.uv=[]; s.uv2=[]; s.c=[]; s.i=[]; s.k=0
    def add(s, v, n, uv, i, c=(1,1,1,1), uv2=None):
        v=np.asarray(v,np.float32).reshape(-1,3); m=len(v)
        s.v.append(v); s.n.append(np.broadcast_to(np.asarray(n,np.float32),(m,3)))
        s.uv.append(np.broadcast_to(np.asarray(uv,np.float32),(m,2)))
        s.c.append(np.broadcast_to(np.asarray(c,np.float32),(m,4)))
        s.uv2.append(np.broadcast_to(np.asarray((0,0) if uv2 is None else uv2,np.float32),(m,2)))
        s.i.append(np.asarray(i,np.int64).reshape(-1)+s.k); s.k+=m
    def grid(s, V, N, UV, C=(1,1,1,1), UV2=None, flip=False):
        """V[rows(along), cols(left->right)]"""
        r,c=V.shape[:2]; I=np.arange(r*c).reshape(r,c); a=I[:-1,:-1];b=I[1:,:-1];d=I[1:,1:];e=I[:-1,1:]
        t=np.stack([a,b,d,a,d,e],-1) if not flip else np.stack([a,d,b,a,e,d],-1)
        f=lambda q,w: np.broadcast_to(np.asarray(q,np.float32),(r,c,w)).reshape(-1,w)
        s.add(V.reshape(-1,3), f(N,3), f(UV,2), t, f(C,4), f(UV2 if UV2 is not None else (0,0),2))
    def quad(s, a,b,c,d, uv=((0,0),(0,0),(0,0),(0,0)), col=(1,1,1,1)):
        """a,b,c,d clockwise seen from the front"""
        a,b,c,d=[np.asarray(q,float) for q in (a,b,c,d)]
        n=np.cross(d-a,b-a); l=np.linalg.norm(n); n=n/l if l>0 else n
        s.add([a,b,c,d], n, uv, [0,1,2,0,2,3], col)
    def box(s, o, ax, ay, az, col=(1,1,1,1), uvs=None, bottom=False, uvc=(0,0)):
        """box centred at o with half vectors"""
        o,ax,ay,az=[np.asarray(q,float) for q in (o,ax,ay,az)]
        F=[(ax,ay,az),(-ax,ay,-az),(az,ay,-ax),(-az,ay,ax),(ay,-az,ax)]+([(-ay,az,ax)] if bottom else [])
        for n,u,r in F:   # n outward, u up, r = right as seen from outside (sign fixed below)
            if np.dot(np.cross(u,r),n)<0: r=-r
            c=o+n; p=[c-r-u, c-r+u, c+r+u, c+r-u]
            if np.dot(np.cross(p[3]-p[0],p[1]-p[0]),n)<0: p=p[::-1]
            if uvs:
                L=lambda q:2*np.linalg.norm(q)*uvs; w,h=L(r),L(u); t=((0,h),(0,0),(w,0),(w,h))
            else: t=(uvc,)*4
            s.quad(*p, t, col)
    def tube(s, pts, rad, sides=6, col=(1,1,1,1), uvc=(0,0)):
        pts=np.asarray(pts,float); rad=np.broadcast_to(rad,len(pts)); R=[]; Nn=[]
        for k in range(len(pts)):
            t=pts[min(k+1,len(pts)-1)]-pts[max(k-1,0)]; t/=np.linalg.norm(t)
            r=np.array([1.,0,0]) if abs(t[0])<.8 else np.array([0,0,1.]); u=np.cross(t,r); u/=np.linalg.norm(u); w=np.cross(t,u)
            a=np.linspace(0,2*np.pi,sides+1); q=np.cos(a)[:,None]*u+np.sin(a)[:,None]*w; R.append(pts[k]+rad[k]*q); Nn.append(q)
        R=np.array(R);Nn=np.array(Nn)
        a,b,d=R[0,0],R[1,0],R[1,1]; fl=np.dot(np.cross(d-a,b-a),Nn[0,0]+Nn[0,1])<0
        s.grid(R,Nn,uvc,col,flip=fl)
    def out(s):
        if not s.k: return None
        return [np.concatenate(q) for q in (s.v,s.n,s.uv,s.uv2,s.c,s.i)]
class Pack:
    """flat binary + json manifest, read by bake.gd"""
    def __init__(s,name): s.name=name; s.f=open(os.path.join(RAW,name+".bin"),"wb"); s.m=[]
    def arr(s,a,t):
        a=np.ascontiguousarray(a,t); o=s.f.tell(); b=a.tobytes(); s.f.write(b); s.f.write(b"\0"*(-len(b)%4)); return [o,len(b)]
    def mesh(s, name, mb, center=(0,0,0), fields="nutc", **meta):
        a=mb.out() if isinstance(mb,MB) else mb
        if a is None: return
        v,n,uv,uv2,c,i=a; e=dict(name=name,center=[float(q) for q in center],nv=len(v),nt=len(i)//3,**meta)
        e["v"]=s.arr(v-np.asarray(center,np.float32),np.float32); e["i"]=s.arr(i,np.int32)
        if "n" in fields: e["n"]=s.arr(n,np.float32)
        if "u" in fields: e["uv"]=s.arr(uv,np.float32)
        if "t" in fields: e["uv2"]=s.arr(uv2,np.float32)
        if "c" in fields: e["c"]=s.arr(c,np.float32)
        s.m.append(e)
    def soup(s, name, v, i, **meta):
        """collision triangle soup"""
        s.m.append(dict(name=name,soup=s.arr(np.asarray(v)[np.asarray(i).ravel()],np.float32),nt=len(np.ravel(i))//3,**meta))
    def data(s,name,a,t,**meta): s.m.append(dict(name=name,data=s.arr(a,t),shape=list(np.shape(a)),**meta))
    def close(s): s.f.close(); json.dump(s.m,open(os.path.join(RAW,s.name+".json"),"w"))
