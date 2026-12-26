"""Hedge and standing wheat (countryside world only). Imported by veg.py; run alone it replaces only these meshes in raw/veg.bin:
$PY crops.py && $PY kit.py && tools/heavy.sh godot --headless -s res://worlds/kit_nature/build/bake.gd -- only=hedge,wheat"""
import os, json, numpy as np
HERE=os.path.dirname(os.path.abspath(__file__)); CELL=dict(hedge=(768,384,256,256),wheat=(768,640,256,256)); A3=lambda *a:np.array(a,float)
def nz(v): v=np.asarray(v,float); return v/(np.linalg.norm(v)+1e-9)
def uv(n,s,t,pad=1.5): x,y,w,h=CELL[n]; s=np.asarray(s,float); t=np.asarray(t,float); return np.stack([(x+pad+s*(w-2*pad))/1024,(y+pad+(1-t)*(h-2*pad))/1024],-1)
class M:
    def __init__(s): s.q=[[] for _ in range(6)]; s.k=0
    def quad(s,p,n,u,sh,wd,out=None):
        """out: which way the visible side looks (only matters for shading order, plants are drawn from both sides)"""
        p=np.asarray(p,float); i=np.array([0,1,2,0,2,3])
        if out is not None and np.dot(np.cross(p[2]-p[0],p[1]-p[0]),out)<0: i=i[::-1]
        m=len(p); f=lambda a,w:np.broadcast_to(np.asarray(a,np.float32),(m,w)); s.q[0].append(p); s.q[1].append(f(n,3)); s.q[2].append(f(u,2)); s.q[3].append(np.c_[np.broadcast_to(sh,m),np.broadcast_to(wd,m)]); s.q[4].append(f((1,1,1,1),4)); s.q[5].append(i+s.k); s.k+=m
    def out(s): return [np.concatenate(a).astype(np.float32) for a in s.q[:5]]+[np.concatenate(s.q[5]).astype(np.int32)]
def hedge(lod):
    """4 m along x. Both ends are rounded and reach .6 m past the joint: inside a row they are hidden in the neighbour, at the end of a row,
    in a bend or at a corner they close the hedge without extra pieces."""
    m=M(); n=(4,2,1)[lod]; w=lambda x:.05*np.sin(x*np.pi/2+.6)+.035*np.sin(x*np.pi+2.)
    rows=[[(-.15,.50),(.70,.68),(1.42,.54)],[(-.15,.58),(1.42,.58)],[(-.15,.62),(1.62,.50)]][lod]; shade=lambda y:.80+.62*np.clip(y/1.42,0,1); wind=lambda y:.05*max(y,0)
    path=[]      # plan outline: (x, side factor, normal x, normal z, metres along)
    xs=np.linspace(-2,2,n+1); cap=(3,2,0)[lod]
    for sd in (-1,1):
        run=[(x,1.,0.,1.) for x in xs]
        if cap: a=np.linspace(0,np.pi/2,cap//2+2 if cap>2 else 2)[1:]; run=[(-2-.62*np.sin(q),np.cos(q),-np.sin(q),np.cos(q)) for q in a[::-1]]+run+[(2+.62*np.sin(q),np.cos(q),np.sin(q),np.cos(q)) for q in a]
        P=[np.array([[x,y,sd*(z+w(min(max(x,-2),2)+(1.3*sd if y>0 else 0)))*f] for x,f,_,_ in run]) for y,z in rows]; L=np.r_[0,np.cumsum(np.linalg.norm(np.diff(P[1][:,[0,2]],axis=0),axis=1))]
        k0=next(i for i,q in enumerate(run) if q[0]==-2.); L=(L-L[k0]); top=P[-1]
        for j in range(len(run)-1):
            sa=L[j]/2%1; sb=sa+(L[j+1]-L[j])/2; sh_=max(sb-1,0); sa-=sh_; sb-=sh_; sa,sb=(0,1) if lod==2 else (sa,sb); o=A3(run[j][2]+run[j+1][2],.3,sd*(run[j][3]+run[j+1][3]))
            N=lambda i,y:nz(A3(run[i][2],.35+.65*max(y,0)/1.42,sd*run[i][3]))
            for r in range(len(rows)-1):
                y0,y1=rows[r][0],rows[r+1][0]; m.quad([P[r][j],P[r+1][j],P[r+1][j+1],P[r][j+1]],[N(j,y0),N(j,y1),N(j+1,y1),N(j+1,y0)],uv('hedge',(sa,sa,sb,sb),[np.clip(y/2,0,.745) for y in (y0,y1,y1,y0)]),[shade(y) for y in (y0,y1,y1,y0)],[wind(y) for y in (y0,y1,y1,y0)],o)
            if lod<2:      # ragged fringe standing on the shoulder, leaning in
                a,b=top[j]-[0,.07,0],top[j+1]-[0,.07,0]; h=.44; ia,ib=A3(0,h,-.12*sd*run[j][3]),A3(0,h,-.12*sd*run[j+1][3]); m.quad([a,a+ia,b+ib,b],[nz(A3(run[j][2]*.5,1,sd*.5*run[j][3]))]*4,uv('hedge',(sa,sa,sb,sb),(.68,.95,.95,.68)),(1.36,1.62,1.62,1.36),(.06,.10,.10,.06),o)
        if sd>0: tops=(prev,top)
        prev=top
    a,b=tops; y=A3(0,.01,0)
    for j in range(len(a)-1):
        sa=(a[j][0]+3)/2%1; sb=sa+(a[j+1][0]-a[j][0])/2; q=max(sb-1,0); sa,sb,q=(0,1,0) if lod==2 else (sa,sb,q); m.quad([a[j]+y,b[j]+y,b[j+1]+y,a[j+1]+y],[A3(0,1,0)]*4,uv('hedge',(sa-q,sa-q,sb-q,sb-q),(.30,.68,.68,.30)),1.42,.05,A3(0,1,0))
        if lod==0: c,d=(a[j]+b[j])/2,(a[j+1]+b[j+1])/2; m.quad([c-[0,.03,0],c+[0,.40,.05],d+[0,.40,.05],d-[0,.03,0]],[A3(0,1,0)]*4,uv('hedge',(sa-q,sa-q,sb-q,sb-q),(.68,.96,.96,.68)),1.55,.10)
    return m
def wheat(lod):
    """3 x 3 m of standing corn: short cards at every angle, so an open edge shows ears and gaps instead of flat boards"""
    m=M(); r=np.random.RandomState(8); g=(5,4) if not lod else (3,2)
    for i in range(g[0]):
        for j in range(g[1]):
            c=A3(-1.5+3*(i+.5+r.uniform(-.3,.3))/g[0],0,-1.5+3*(j+.5+r.uniform(-.3,.3))/g[1]); a=(i*g[1]+j)*2.39996+r.uniform(-.3,.3); w=r.uniform(.72,1.0) if not lod else 1.45; h=r.uniform(.78,1.0); d=A3(np.cos(a),0,np.sin(a))*w/2; l=A3(-np.sin(a),0,np.cos(a))*r.uniform(-.16,.16); u=r.uniform(0,1-min(w,1.)); u=(u,u+min(w,1.)); u=u if r.rand()<.5 else u[::-1]; t=r.uniform(-.05,.05)
            m.quad([c-d-[0,.05,0],c-d*1.04+l+[0,h-t,0],c+d*1.04+l+[0,h+t,0],c+d-[0,.05,0]],[A3(0,1,0)]*4,uv('wheat',(u[0],u[0],u[1],u[1]),(0,.99,.99,0)),(.55,1.22,1.22,.55),(1e-3,.45,.45,1e-3))
    return m
CROPS=dict(hedge=[lambda l=l:hedge(l) for l in range(3)],wheat=[lambda l=l:wheat(l) for l in range(2)])
if __name__=="__main__":
    R=os.path.join(HERE,"raw","veg_raw.json"); E=[e for e in json.load(open(R)) if e["name"].rsplit("_",1)[0] not in CROPS]; B=os.path.join(HERE,"raw","veg.bin"); b=open(B,"rb").read(); b=b[:max(q[k][0]+q[k][1] for e in E for q in e["s"] for k in "vnuwci")]
    for n,L in CROPS.items():
        for l,f in enumerate(L):
            a=f().out(); r=dict(mat="veg",nt=len(a[5])//3)
            for k,x in zip("vnuwci",a): r[k]=[len(b),x.nbytes]; b+=x.tobytes()
            E.append(dict(name="%s_%d"%(n,l),s=[r])); print(n,l,r["nt"],a[0].min(0).round(2),a[0].max(0).round(2))
    open(B,"wb").write(b); json.dump(E,open(R,"w"))
