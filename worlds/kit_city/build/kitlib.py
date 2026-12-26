"""Mesh helpers for the city kit. Metres, Y up, front = -Z, Godot (clockwise) winding."""
import os, json, numpy as np
HERE=os.path.dirname(os.path.abspath(__file__)); RAW=os.path.join(HERE,"raw")
V=lambda *a:np.array(a,float); UP=V(0,1,0)
class B:
    def __init__(s): s.Q=[]
    def poly(s,p,uv,t,col,k=0,nrm=None):
        """convex polygon, clockwise seen from the front; uv per corner; t = (uv2.x, uv2.y)"""
        p=np.asarray(p,float); n=np.cross(p[2]-p[0],p[1]-p[0]); l=np.linalg.norm(n)
        if l<1e-9: return
        n=n/l if nrm is None else np.asarray(nrm,float); c=np.asarray(col,float)
        if c.ndim==1: c=np.tile(c,(len(p),1))
        s.Q.append((p,np.tile(n,(len(p),1)) if n.ndim==1 else n,np.asarray(uv,float),np.tile(np.asarray(t,float),(len(p),1)),c))
    def tris(s): return sum(len(q[0])-2 for q in s.Q)
    def out(s):
        v,n,u,w,c,i=[],[],[],[],[],[]; k=0
        for p,nn,uv,t,cc in s.Q:
            v.append(p);n.append(nn);u.append(uv);w.append(t);c.append(cc); i+=[(k,k+j,k+j+1) for j in range(1,len(p)-1)]; k+=len(p)
        return [np.concatenate(q).astype(np.float32) for q in (v,n,u,w,c)]+[np.array(i,np.int32).ravel()]
# ---- facade tiles
MATS=dict(brick=48,stone=49,conc=50,corr=51,stripe=52,plaster=53,granite=54,louvre=55,rail=47)
def tl(cell,nv=1): return cell+64*(nv-1)
class F:
    """a wall from p0 to p1 (left to right seen from outside); x along, y up, d outwards"""
    def __init__(s,b,p0,p1,idx): s.b=b; s.p0=V(p0[0],0,p0[1]); r=V(p1[0]-p0[0],0,p1[1]-p0[1]); s.w=np.linalg.norm(r); s.r=r/s.w; s.n=np.cross(s.r,UP); s.i=idx
    def P(s,x,y,d=0): return s.p0+s.r*x+UP*y+s.n*d
    def tile(s,x0,y0,x1,y1,cell,nv,kind,cu0,cv0,cu,cv,d=0,c0=(1,1,1,1),c1=None):
        c1=c0 if c1 is None else c1
        s.b.poly([s.P(x0,y0,d),s.P(x0,y1,d),s.P(x1,y1,d),s.P(x1,y0,d)],[(cu0,cv0),(cu0,cv0+cv),(cu0+cu,cv0+cv),(cu0+cu,cv0)],(tl(cell,nv),kind+16*s.i),[c0,c1,c1,c0])
    def mat(s,x0,y0,x1,y1,m,d=0,c0=(1,1,1,1),c1=None,kind=0,sc=3.2):
        s.tile(x0,y0,x1,y1,MATS[m],1,kind,x0/sc,y0/sc,(x1-x0)/sc,(y1-y0)/sc,d,c0,c1)
    def box(s,x0,y0,x1,y1,d0,d1,m,c=(1,1,1,1),top=True,bot=True,side=True,front=True,sc=3.2):
        cc=np.asarray(c,float); dk=lambda k:np.concatenate([cc[:3]*k,cc[3:]]); t=(tl(MATS[m]),0)
        if front: s.mat(x0,y0,x1,y1,m,d1,c)
        def q(p,u,cl): s.b.poly(p,u,t,cl)
        D=(d1-d0)/sc; W=(x1-x0)/sc; H=(y1-y0)/sc
        if side:
            q([s.P(x0,y0,d0),s.P(x0,y1,d0),s.P(x0,y1,d1),s.P(x0,y0,d1)],[(0,0),(0,H),(D,H),(D,0)],dk(.86)); q([s.P(x1,y0,d1),s.P(x1,y1,d1),s.P(x1,y1,d0),s.P(x1,y0,d0)],[(0,0),(0,H),(D,H),(D,0)],dk(.80))
        if top: q([s.P(x0,y1,d1),s.P(x0,y1,d0),s.P(x1,y1,d0),s.P(x1,y1,d1)],[(0,0),(0,D),(W,D),(W,0)],dk(1.05))
        if bot: q([s.P(x0,y0,d0),s.P(x0,y0,d1),s.P(x1,y0,d1),s.P(x1,y0,d0)],[(0,0),(0,D),(W,D),(W,0)],dk(.55))
    def emis(s,x0,y0,x1,y1,d,c,down=False,d1=0):
        if down:
            d,d1=min(d,d1),max(d,d1); p=[s.P(x0,y0,d),s.P(x0,y0,d1),s.P(x1,y0,d1),s.P(x1,y0,d)]
        else: p=[s.P(x0,y0,d),s.P(x0,y1,d),s.P(x1,y1,d),s.P(x1,y0,d)]
        s.b.poly(p,[(0,0)]*4,(54,6),(*c,1))
    def sign(s,x0,x1,y0,y1,k,d0,d1):
        """lit fascia box; k = number of the shop on this face, same as the shop's cell"""
        s.tile(x0,y0,x1,y1,56,1,3,k+.002,0.002,.996,.996,d1); s.box(x0,y0,x1,y1,d0,d1,"granite",(1.1,1.1,1.1,0),front=False,bot=True)
    def awning(s,x0,x1,y,dep,drop,c,d=0,val=.28,sides=True):
        n=(x1-x0)/3.2; t=(52,0); a=(*c,0); u=(.55*c[0],.55*c[1],.55*c[2],0)
        A,Bb,C,D=s.P(x0,y-drop,d+dep),s.P(x0,y,d),s.P(x1,y,d),s.P(x1,y-drop,d+dep); s.b.poly([A,Bb,C,D],[(0,0),(0,.9),(n,.9),(n,0)],t,a); s.b.poly([D,C,Bb,A],[(n,0),(n,.9),(0,.9),(0,0)],t,u)
        s.tile(x0,y-drop-val,x1,y-drop,52,1,0,0,0,n,.08,d+dep,(c[0]*.9,c[1]*.9,c[2]*.9,0))
        if sides:
            for x,f in ((x0,1),(x1,0)):
                p=[s.P(x,y-drop,d),s.P(x,y,d),s.P(x,y-drop,d+dep)]; p=p if f else p[::-1]; s.b.poly(p,[(.02,0),(.02,.1),(.1,0)],t,a)
def rect(w,d,cx=0,cz=0): return [(cx+w/2,cz-d/2),(cx-w/2,cz-d/2),(cx-w/2,cz+d/2),(cx+w/2,cz+d/2)]   # faces: 0 front, 1 -X, 2 back, 3 +X
def walls(b,p): return [F(b,p[i],p[(i+1)%len(p)],i) for i in range(len(p))]
def off(p,o):
    """mitred outward offset"""
    n=len(p); P=[np.array(q,float) for q in p]; r=[]
    for i in range(n):
        a=P[i]-P[i-1]; c=P[(i+1)%n]-P[i]; a/=np.linalg.norm(a); c/=np.linalg.norm(c); na=np.array((-a[1],a[0]))*-1; nc=np.array((-c[1],c[0]))*-1
        # outward normal of p0->p1 is r x up = (-rz, rx) in xz
        na=np.array((-a[1],a[0])); nc=np.array((-c[1],c[0])); m=na+nc; m/=np.dot(m,na); r.append(tuple(P[i]+m*o))
    return r
def cap(b,p,y,m="conc",c=(.5,.5,.5,.4),up=True,sc=3.2):
    q=[(x,y,z) for x,z in p]; q=q if up else q[::-1]; q=[np.array(a,float) for a in q]
    n=np.cross(q[2]-q[0],q[1]-q[0]); q=q if (n[1]>0)==up else q[::-1]; b.poly(q,[(a[0]/sc+20,a[2]/sc+20) for a in q],(MATS[m],0),c)
def band(b,p,o,y0,y1,m,c=(1,1,1,1),top=True,bot=True,c1=None):
    """solid ring course around the whole outline"""
    P=off(p,o) if o else p
    for f in walls(b,P): f.mat(0,y0,f.w,y1,m,0,c,c1)
    cc=np.array(c,float); cc[:3]*=.55
    if top: cap(b,P,y1,m)
    if bot: cap(b,P,y0,m,cc,False)
def block(b,x0,x1,y0,y1,z0,z1,m,c=(1,1,1,1),bot=False):
    p=rect(x1-x0,z1-z0,(x0+x1)/2,(z0+z1)/2)
    for f in walls(b,p): f.mat(0,y0,f.w,y1,m,0,c)
    cap(b,p,y1,m,(*[q*.8 for q in c[:3]],c[3])); 
    if bot: cap(b,p,y0,m,c,False)
def cyl(b,cx,cz,r0,r1,y0,y1,n,t,uv,c,top=True,smooth=True):
    a=-np.arange(n+1)/n*2*np.pi
    for i in range(n):
        p=[]; N=[]
        for (r,y,j) in ((r0,y0,i),(r1,y1,i),(r1,y1,i+1),(r0,y0,i+1)): p.append((cx+r*np.cos(a[j]),y,cz+r*np.sin(a[j]))); N.append((np.cos(a[j]),(r0-r1)/max(y1-y0,.01),np.sin(a[j])))
        P=np.array(p); 
        if r1<1e-4: P=np.delete(P,2,0); N=N[:2]+N[3:]; u=[uv(i/n,0),uv(i/n,1),uv((i+1)/n,0)]
        else: u=[uv(i/n,0),uv(i/n,1),uv((i+1)/n,1),uv((i+1)/n,0)]
        nn=np.cross(P[2]-P[0],P[1]-P[0]); m=np.mean(N,0)
        if np.dot(nn,m)<0: P=P[::-1]; N=N[::-1]; u=u[::-1]
        N=np.array(N); N/=np.linalg.norm(N,axis=1)[:,None]; b.poly(P,u,t,c,nrm=N if smooth else None)
    if top and r1>1e-4: q=[np.array((cx+r1*np.cos(q),y1,cz+r1*np.sin(q))) for q in a[:-1]]; nn=np.cross(q[2]-q[0],q[1]-q[0]); q=q if nn[1]>0 else q[::-1]; b.poly(q,[uv(.5,.5)]*n,t,c)
class Out:
    def __init__(s): s.f=open(os.path.join(RAW,"kit.bin"),"wb"); s.m=[]
    def mesh(s,name,surfs):
        e=dict(name=name,s=[])
        for mat,b in surfs:
            a=b.out(); r=dict(mat=mat,nt=len(a[5])//3)
            for k,x in zip("vnuwci",a): r[k]=[s.f.tell(),x.nbytes]; s.f.write(x.tobytes())
            e["s"].append(r)
        s.m.append(e); return sum(q["nt"] for q in e["s"])
    def close(s): s.f.close(); json.dump(s.m,open(os.path.join(RAW,"kit_raw.json"),"w"))
