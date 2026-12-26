"""Trees and plants: leaf atlas, meshes, impostor atlas -> tex/{leaves,imp,imp_n}.png, raw/veg.bin, raw/veg_meta.json. Run in Blender (build.sh)."""
import sys, os; sys.dont_write_bytecode=True; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from cards import *
A3=lambda *a:np.array(a,float)
def nz(v): v=np.asarray(v,float); return v/(np.linalg.norm(v)+1e-9)
# ---------------------------------------------------------------- drawing leaves
class D:
    def __init__(s,seed=0): s.v=[];s.i=[];s.c=[];s.k=0;s.r=np.random.RandomState(seed)
    def add(s,v,i,c): v=np.asarray(v,float); c=np.asarray(c,float); s.v.append(v); s.c.append(np.tile(c,(len(v),1)) if c.ndim==1 else c); s.i.append(np.asarray(i).reshape(-1,3)+s.k); s.k+=len(v)
    def leaf(s,b,d,ln,wd,c,face=None,fold=.35,base=.75):
        """folded leaf from b along d; the halves catch the light differently"""
        d=nz(d); f=nz(face if face is not None else (s.r.uniform(-.6,.6),s.r.uniform(.0,.9),1)); w=nz(np.cross(d,f)); n=nz(np.cross(w,d)); m=b+d*ln*.42-n*wd*fold*.5; t=b+d*ln-n*ln*.06; l=m-w*wd*.5+n*wd*fold; r=m+w*wd*.5+n*wd*fold; k=[]
        for e in (l,r): q=nz(np.cross(m-b,e-b)); q=q if q[2]>0 else -q; k.append(.62+.50*np.clip(q@nz((-.35,.75,.55)),0,1))
        c=np.asarray(c,float); s.add([b,l,m],[0,1,2],[c*k[0]*base,c*k[0],c*k[0]*.92]); s.add([m,l,t],[0,1,2],[c*k[0]*.92,c*k[0],c*k[0]*1.1]); s.add([b,m,r],[0,1,2],[c*k[1]*base,c*k[1]*.92,c*k[1]]); s.add([m,t,r],[0,1,2],[c*k[1]*.92,c*k[1]*1.1,c*k[1]])
    def stick(s,p,w0,w1,c,z=0.):
        """flat ribbon in the picture plane"""
        p=np.asarray(p,float); n=len(p)
        for k in range(n-1):
            d=nz(p[k+1]-p[k]); q=A3(-d[1],d[0],0); a=w0+(w1-w0)*k/(n-1); b=w0+(w1-w0)*(k+1)/(n-1); c_=np.asarray(c,float); s.add([p[k]-q*a,p[k]+q*a,p[k+1]+q*b,p[k+1]-q*b],[0,1,2,0,2,3],[c_*.7,c_*1.15,c_*1.15,c_*.7])
    def blob(s,p,rx,ry,rot=0.,top=(.93,.95,.98),low=(.58,.67,.80),n=11):
        """snow cushion with a bright top and a blue lower edge"""
        a=np.arange(n)/n*2*np.pi; k=s.r.uniform(.80,1.15,n); x=np.cos(a)*rx*k; y=np.sin(a)*ry*k; ca,sa=np.cos(rot),np.sin(rot); X=x*ca-y*sa; Y=x*sa+y*ca; v=np.c_[p[0]+X,p[1]+Y,np.full(n,p[2])]; v=np.r_[[[p[0]-rx*.05,p[1]+ry*.25,p[2]+min(rx,ry)*.5]],v]; t=np.clip(.55+Y/(2*max(ry,1e-6))*.9,0,1)[:,None]; c=np.r_[[top],np.array(low)*(1-t)+np.array(top)*t]
        s.add(v,[(0,1+j,1+(j+1)%n) for j in range(n)],c)
    def shot(s,w,h,cx,cy,pw,ph,wrap=0.,dep=.35):
        """render w x h metres around (cx, cy); wrap = repeat distance in x; dep = darkening of what lies deep"""
        v=np.concatenate(s.v);i=np.concatenate(s.i);c=np.concatenate(s.c); z=v[:,2]; q=(z-z.min())/max(np.ptp(z),1e-6); c=np.clip(c*(1-dep+dep*q)[:,None],0,1); m=mat('col'); clear()
        for o in ((0,) if not wrap else (-wrap,0,wrap)): obj(v+[o,0,0],i,None,c).data.materials.append(m)
        k=2; S=max(pw,ph)*k; a=shoot((cx,cy,0),w,h,pw*k,ph*k); clear(); a[...,:3]*=a[...,3:]; a=(a[::2,::2]+a[1::2,::2]+a[::2,1::2]+a[1::2,1::2])/4; a[...,:3]/=np.maximum(a[...,3:],1e-3); return a
def rnd(r,a,b): a=np.asarray(a,float); return a+(np.asarray(b)-a)*r.rand()
CELL=dict(frond=(0,0,512,128),dry=(512,0,512,128),fan=(0,128,256,256),broad=(256,128,256,256),oak=(512,128,256,256),poplar=(768,128,256,256),orchard=(0,384,256,256),spruce=(256,384,256,256),twig=(512,384,256,256),hedge=(768,384,256,256),
 bush=(0,640,256,256),beach=(256,640,256,256),snowshrub=(512,640,256,256),wheat=(768,640,256,256),b_palm=(0,896,128,128),b_oak=(128,896,128,128),b_birch=(256,896,128,128),b_dark=(384,896,128,128),fern=(512,896,256,128),flowers=(768,896,256,128))
LEAF=np.zeros((1024,1024,4),np.float32)
def put(n,a,gain=1.25,dil=16):
    x,y,w,h=CELL[n]; a=a.copy(); a[...,3]=np.clip(a[...,3]*gain,0,1)
    if dil: a[:2,:,3]=0
    if dil and n not in ('hedge','wheat'): a[-2:,:,3]=0; a[:,:2,3]=0; a[:,-2:,3]=0
    LEAF[y:y+h,x:x+w]=dilate(a,dil) if dil else a
def uv(n,s,t,pad=1.5):
    x,y,w,h=CELL[n]; s=np.asarray(s,float);t=np.asarray(t,float); return np.stack([(x+pad+s*(w-2*pad))/1024,(y+pad+(1-t)*(h-2*pad))/1024],-1)
def frond_card(c0,c1,seed,gap=0.,spine=(.52,.50,.24)):
    d=D(seed); r=d.r; sp=lambda t:A3(t*4.8,np.sin(t*3)*.04,0); n=84
    for side in (-1,1):
        for k in range(n):
            t=.10+.90*(k+r.uniform(-.3,.3))/n
            if r.rand()<gap: continue
            l=.60*np.clip(np.sin(np.pi*min(1,.16+t*.86)),0,1)**.6*r.uniform(.86,1.08)+.05; an=np.radians(64-38*t+r.uniform(-7,7)); e=A3(np.cos(an),side*np.sin(an),r.uniform(-.25,.12)); b=sp(t); w=.030*(1.1-.35*t); c=rnd(r,c0,c1)*(.92 if side<0 else 1.08); m=b+e*l*.6; tip=b+e*l+A3(.05,-.02*side,0)*(1+t); q=nz(A3(-e[1],e[0],0))
            d.add([b-q*w*.5,b+q*w*.5,m+q*w*.62,m-q*w*.62,tip],[0,1,2,0,2,3,3,2,4],[c*.62,c*.7,c*1.0,c*.86,c*1.12])
    for t in np.linspace(0,.96,30): d.stick([sp(t)+[0,0,.1],sp(t+.034)+[0,0,.1]],.034*(1-t)+.007,.034*(1-t)+.006,spine)
    return d.shot(4.92,1.23,2.44,0,512,128,dep=.12)
def fan_card():
    d=D(3); r=d.r; n=34
    for k in range(n):
        a=np.radians(-128+256*(k+.5)/n)+r.uniform(-.02,.02); l=.98*(1-.16*abs(k/n-.5)*2)*r.uniform(.92,1.03); e=A3(np.sin(a),np.cos(a),0); q=A3(e[1],-e[0],0); w=.070; c=rnd(r,(.32,.46,.17),(.50,.62,.25)); m=e*l*.62; t=e*l+A3(0,-.05,0)*r.rand()
        for s,kk in ((-1,.78),(1,1.12)): d.add([A3(0,0,0),m+q*w*s,m+[0,0,.02],t],[0,1,2,2,1,3],[c*kk*.8,c*kk,c*kk*.9,c*kk*1.1])
    d.stick([(0,-.7,-.02),(0,.05,-.02)],.022,.018,(.52,.52,.27)); return d.shot(2.06,2.06,0,.28,256,256,dep=.05)
def cluster(seed,rad,nt,nl,ln,wd,c0,c1,bark=(.24,.18,.12),sq=1.,up=.15,fruit=None,flower=None,fold=.35):
    """leafy ball of twigs with a ragged outline"""
    d=D(seed); r=d.r
    for k in range(nt):
        a=r.rand()*2*np.pi; rr=rad*np.sqrt(r.rand())*.86; z=np.sqrt(max(0,rad**2-rr**2))*r.uniform(-.2,.7); b=A3(np.cos(a)*rr,np.sin(a)*rr*sq,z); o=nz(A3(np.cos(a)*rr,np.sin(a)*rr+up*rad,z*.5+.2*rad)); L=rad*r.uniform(.16,.34); d.stick([b-o*L,b+o*L*.7],.008*rad,.004*rad,bark)
        for j in range(nl):
            t=r.uniform(-.8,1.); p=b+o*L*t+r.normal(0,.03*rad,3); e=nz(o*.6+r.normal(0,.75,3)); hi=np.clip(.72+.30*(p[1]/rad/sq)+.10*(z/rad),.45,1.1); d.leaf(p,e,ln*r.uniform(.7,1.2),wd*r.uniform(.8,1.15),rnd(r,c0,c1)*hi,fold=fold)
    for f,nn,sz in ([fruit] if fruit else [])+([flower] if flower else []):
        for k in range(nn): a=r.rand()*2*np.pi; rr=rad*np.sqrt(r.rand())*.8; q=np.array(f)*r.uniform(.85,1.1); d.blob(A3(np.cos(a)*rr,np.sin(a)*rr*sq,rad*r.uniform(.5,.9)),sz,sz,0,tuple(np.clip(q*1.25,0,1)),tuple(q*.55),9)
    return d
def spruce_card():
    d=D(8); r=d.r; tw=[]
    for t in np.linspace(.04,.93,15):
        for s in (-1,1):
            l=.47*(1-t)**.62*r.uniform(.84,1.08)+.05; a=r.uniform(.80,1.05); tw.append((A3(0,t,0),A3(s*np.sin(a)*l,t+np.cos(a)*l*.8,0)))
    tw.append((A3(0,0,0),A3(0,1.0,0)))
    for b,e in tw:
        L=np.linalg.norm(e-b); dr=(e-b)/L; d.stick([b,e],.007,.003,(.22,.15,.10))
        for k in range(int(L*330)):
            t=r.rand(); a=r.choice((-1,1))*r.uniform(.4,1.0); ca,sa=np.cos(a),np.sin(a); q=A3(dr[0]*ca-dr[1]*sa,dr[0]*sa+dr[1]*ca,r.uniform(-.3,.3)); l=.058*r.uniform(.7,1.15); p=b+dr*L*t; w=A3(-q[1],q[0],0)*.0042; c=rnd(r,(.13,.21,.13),(.27,.36,.20)); d.add([p-w,p+w,p+q*l+w*.4,p+q*l-w*.4],[0,1,2,0,2,3],[c*.7,c*.7,c*1.1,c*1.1])
    for b,e in tw:       # snow lies on the twigs, thick near the stem, needles stay visible at the tips
        L=np.linalg.norm(e-b); dr=(e-b)/L; rot=np.arctan2(dr[1],dr[0]); n=max(2,int(L/.05)); th=.030 if L<.9 else .036
        for k in range(n):
            t=(k+r.uniform(.1,.9))/n
            if t>.88 or r.rand()<.12: continue
            p=b+dr*L*t; d.blob(A3(p[0]+r.normal(0,.006),p[1]+r.normal(0,.006),.06+.03*r.rand()),r.uniform(.034,.056),th*r.uniform(.7,1.25)*(1.15-.5*t),rot)
    return d.shot(1.10,1.10,0,.53,256,256,dep=.18)
def twigs(d,b,dr,l,w,lev,c,droop=.12,z=0.,snow=0.,dens=.8):
    r=d.r; p=[b]; q=nz(dr); n=5
    for k in range(n): q=nz(q+A3(r.normal(0,.12),r.normal(0,.12)-droop*(k/n),0)); p.append(p[-1]+q*l/n)
    d.stick(p,w,w*.45,rnd(r,c,np.array(c)*1.25))
    if snow and lev>0:
        for k in range(1,n+1):
            if r.rand()<snow: d.blob(p[k]+A3(0,w*1.2,.05),l*.10,w*1.3+.006,np.arctan2(*(p[k]-p[k-1])[1::-1]))
    if lev:
        for k in range(1,n+1):
            for s in (-1,1):
                if r.rand()<dens: a=s*r.uniform(.4,.85); ca,sa=np.cos(a),np.sin(a); e=nz(p[k]-p[k-1]); twigs(d,p[k],A3(e[0]*ca-e[1]*sa,e[0]*sa+e[1]*ca,0),l*r.uniform(.40,.62)*(1.1-.10*k),w*.58,lev-1,c,droop,z,snow,dens)
def blades(d,n,x,h,w,c0,c1,bend=.35,z=.3,spread=0.,clump=False):
    r=d.r
    for k in range(n):
        g=np.clip(r.normal(0,.42),-1,1) if clump else r.uniform(-1,1); b=A3(g*x,0,r.uniform(-z,z)); H=h*r.uniform(.55,1.05)*(1-.45*abs(g) if clump else 1); s=r.normal(0,bend)+spread*b[0]/x; c=rnd(r,c0,c1)*r.uniform(.8,1.1); P=[b+A3(s*H*t**2,H*(t-.18*abs(s)*t**3),0) for t in (0,.35,.7,1.)]; ww=w*r.uniform(.7,1.2)
        for j in range(3):
            a0,a1=(1,.95,.62,.08)[j],(1,.95,.62,.08)[j+1]; f0,f1=(.42,.72,.95,1.12)[j],(.42,.72,.95,1.12)[j+1]; d.add([P[j]-[ww*a0,0,0],P[j]+[ww*a0,0,0],P[j+1]+[ww*a1,0,0],P[j+1]-[ww*a1,0,0]],[0,1,2,0,2,3],[c*f0*.85,c*f0*1.1,c*f1*1.1,c*f1*.85])
        yield P
def cards_():
    put('frond',frond_card((.24,.36,.11),(.40,.50,.18),1)); put('dry',frond_card((.42,.33,.17),(.58,.47,.26),2,.28,(.50,.38,.22))); put('fan',fan_card())
    ISL=gltf("island_tree_02"); lv=[p for p in ISL if p["mat"].endswith("leaves")][0]; v,i,uv_=lv["v"],lv["i"],lv["uv"]; c=v[i[:,0]]; H,ed=np.histogramdd(c,bins=(10,8,10)); k=np.unravel_index(H.argmax(),H.shape); ctr=np.array([(ed[q][k[q]]+ed[q][k[q]+1])/2 for q in range(3)]); an=np.arctan2(c[:,1]-ctr[1],c[:,0]-ctr[0])
    t=i[np.linalg.norm(c-ctr,axis=1)<.36*(1+.16*np.sin(an*5+1)+.09*np.sin(an*11))]; u,inv=np.unique(t,return_inverse=True); vv=v[u]; dep=(vv-ctr)@[0,.35,1]; sh=np.clip(.74+dep*1.1,.40,1.15)[:,None]*np.array([1.0,1.16,.78]); clear(); obj(vv,inv.reshape(-1,3),uv_[u],sh).data.materials.append(mat('tex',tex_in("island_tree_02","island_tree_02_leaves_diff_1k.jpg"),key=.12))
    a=shoot(tuple(ctr),.90,.90,512,512); clear(); a[...,:3]*=a[...,3:]; a=resize(a,256,256); a[...,:3]/=np.maximum(a[...,3:],1e-3); a[...,:3]=np.clip(a[...,:3]*1.12+.012,0,1); put('broad',a)
    put('oak',cluster(11,1.,110,18,.118,.078,(.34,.46,.15),(.58,.68,.27)).shot(2.24,2.24,0,0,256,256)); put('poplar',cluster(12,1.,125,17,.092,.074,(.40,.52,.21),(.66,.76,.36),up=.7).shot(2.24,2.24,0,0,256,256))
    put('orchard',cluster(13,1.,95,16,.135,.072,(.40,.54,.20),(.66,.76,.34),fruit=((.70,.13,.08),17,.052)).shot(2.24,2.24,0,0,256,256)); put('spruce',spruce_card(),1.15)
    d=D(21); [twigs(d,A3(0,0,0),A3(x,1,0),1.02*(1-.18*abs(x)),.011,3,(.285,.275,.262),.30,0,0,.37) for x in (-.80,-.35,.05,.42,.75)]; a=d.shot(2.0,2.0,0,.93,256,256,dep=0.); put('twig',a,1.12)
    d=D(31); r=d.r    # hedge: closed wall of leaves below, ragged top; repeats every 2 m
    for k in range(5200):
        y=r.uniform(-.05,1.66) if r.rand()<.93 else r.uniform(1.6,1.86); x=r.uniform(-1,1); top=1.60+.10*np.sin(x*np.pi*3+1)+.06*np.sin(x*np.pi*7)
        if y>top+.16*r.rand()**2: continue
        z=r.uniform(0,.4)*(1. if y<1.55 else .5); hi=.42+.62*np.clip(y/1.6,0,1)**.8; d.leaf(A3(x,y,z),r.normal(0,1,3)+[0,.35,0],r.uniform(.055,.095),.045,rnd(r,(.32,.44,.15),(.56,.68,.26))*hi)
    b=d.shot(2.,2.,0,1.,256,256,wrap=2.,dep=.5); lo=b[int(256*.24):]; lo[...,3]=np.where(lo[...,3]<.9,.9,lo[...,3]); fill=np.array([.07,.10,.04]); b[...,:3]=np.where(b[...,3:]<.05,fill,b[...,:3]); b[int(256*.24):,:,3]=1; put('hedge',b,1.2,10)
    d=D(41); r=d.r    # tropical bush: big glossy leaves, some red ones, a few flowers
    for k in range(150):
        a=np.radians(r.uniform(-80,80)); t=r.rand()**.6; b=A3(np.sin(a)*t*.62,.10+np.cos(a)*t*1.12,r.uniform(-.2,.35)); e=nz(A3(np.sin(a)*1.1+r.normal(0,.45),np.cos(a)+r.normal(0,.35)+.1,r.uniform(-.2,.5))); c=rnd(r,(.24,.48,.17),(.54,.74,.28)); c=rnd(r,(.66,.24,.20),(.80,.50,.24)) if r.rand()<.07 else c; d.leaf(b,e,r.uniform(.20,.36),r.uniform(.09,.15),c*(.50+.60*np.clip(b[1]/1.0,0,1)),fold=.25)
    for k in range(9):
        a=np.radians(r.uniform(-65,65)); p=A3(np.sin(a)*.62*r.uniform(.4,1.),.35+np.cos(a)*.8*r.uniform(.5,1.),.7)
        for q in range(5): g=q*1.2566+r.rand(); d.leaf(p,A3(np.cos(g),np.sin(g),.4),.085,.075,(.86,.20,.26),fold=.1)
        d.blob(p+[0,0,.1],.016,.016,0,(1.,.9,.3),(.9,.6,.1),6)
    put('bush',d.shot(1.80,1.80,0,.88,256,256))
    d=D(51); list(blades(d,330,.42,1.25,.0075,(.46,.50,.26),(.74,.70,.44),.32,.3,.35)); 
    for P in list(blades(d,16,.35,1.5,.004,(.70,.62,.42),(.82,.74,.52),.16)): d.leaf(P[3]-[0,.2,-.4],P[3]-P[2],.26,.040,(.86,.78,.56))
    put('beach',d.shot(1.66,1.66,0,.81,256,256),1.5)
    d=D(61); r=d.r; [twigs(d,A3(r.uniform(-.14,.14),0,0),A3(x,1,0),r.uniform(.62,.84),.013,2,(.36,.23,.16),.04,0,.42) for x in np.linspace(-1.5,1.5,13)]
    for k in range(12): d.blob(A3(r.uniform(-.38,.38),r.uniform(0,.06),.1),r.uniform(.05,.10),r.uniform(.03,.05))
    put('snowshrub',d.shot(1.56,1.56,0,.75,256,256,dep=0.),1.6)
    d=D(71); r=d.r    # wheat, repeats every metre
    for P in list(blades(d,430,.5,.90,.0065,(.56,.46,.24),(.76,.66,.38),.07,.3)):
        if r.rand()<.62:
            e=nz(P[3]-P[2]+A3(r.normal(0,.12),0,0)); c=rnd(r,(.72,.60,.34),(.86,.75,.48)); p=P[3]-e*.06+[0,0,.2]
            for q in range(6): b=p+e*q*.018; [d.leaf(b,e*1.+A3(s*.55,0,.2),.036,.014,c*(.85+.05*q)) for s in (-1,1)]; d.stick([b,b+e*.09+A3(r.normal(0,.03),0,0)],.0015,.0008,c)
    a=d.shot(1.,1.,0,.5,256,256,wrap=1.,dep=.35); put('wheat',a,1.5)
    d=D(81); r=d.r
    for k in range(48):
        t=k/47; [d.leaf(A3(.04+t*.93,0,0),A3(np.cos(np.radians(72-30*t)),s*np.sin(np.radians(72-30*t)),r.uniform(-.1,.2)),(.225*np.sin(np.pi*(.18+.80*t))**.8+.012)*r.uniform(.92,1.05),.034*(1.1-.6*t),rnd(r,(.20,.36,.10),(.36,.52,.17)),face=(0,.3,1),fold=.2) for s in (-1,1)]
    d.stick([(0,0,.05),(.5,.0,.05),(.98,0,.05)],.007,.002,(.42,.40,.18)); put('fern',d.shot(1.,.5,.5,0,256,128,dep=.05),1.4)
    d=D(91); r=d.r; list(blades(d,260,.90,.46,.0065,(.34,.46,.16),(.56,.66,.26),.30,.3,0.,True))
    for k in range(46):
        x=float(np.clip(r.normal(0,.40),-.85,.85)); h=r.uniform(.36,.80)*(1-.25*abs(x)); p=A3(x+r.normal(0,.04),h,r.uniform(.1,.6)); d.stick([(x,0,p[2]-.05),tuple(p-[0,0,.05])],.004,.003,(.32,.42,.16)); kd=r.randint(0,4); n,s,c,cc=((5,.060,(.82,.15,.08),(.12,.08,.08)),(9,.046,(.95,.94,.90),(.95,.76,.16)),(8,.040,(.30,.36,.80),(.20,.18,.45)),(6,.042,(.96,.80,.18),(.80,.55,.10)))[kd]
        for q in range(n): g=q/n*6.283+r.rand()*.3; d.leaf(p,A3(np.cos(g),np.sin(g)*.62,.4),s,s*(.95 if kd==0 else .5),c,fold=.1)
        d.blob(p+[0,0,.05],s*.30,s*.22,0,cc,np.array(cc)*.6,7)
    put('flowers',d.shot(1.9,.95,0,.45,256,128,dep=.25),1.5)
    # barks. V runs along the trunk and is folded back and forth
    rd=lambda n:np.frombuffer(open(os.path.join(RAW,n+".rgb"),"rb").read(),np.uint8).reshape(512,512,3).astype(np.float32)/255
    al=lambda a:np.concatenate([np.clip(a,0,1),np.ones(a.shape[:2]+(1,))],-1).astype(np.float32); rs=np.random.RandomState(5); tr=resize(rd("trunk"),128,128); pb=resize(rd("bark"),128,128); g=tr.mean(-1,keepdims=True); g=g/g.mean(); pg=pb.mean(-1,keepdims=True); pg=pg/pg.mean(); y=(np.arange(128)+.5)/128; x=y
    ring=np.abs(((y[:,None]+.012*np.sin(x*12.56)[None])*9%1)-.5)*2; ring=np.clip((ring-.0)/.35,0,1); put('b_palm',al(np.array([.56,.50,.42])*(.80+.20*g)*(.62+.38*ring)[...,None]*(.82+.36*(pg-.5))),1,0)
    put('b_oak',al(np.array([.42,.36,.29])*(.35+.65*pg)*(1+.25*(g-1))),1,0); put('b_dark',al(pb*[.72,.72,.74]*1.05),1,0)
    w=np.ones((128,128,3))*[.86,.85,.82]*(.90+.10*g)*(.93+.07*pg)
    for k in range(34): cy,cx=rs.rand(2); l=rs.uniform(.05,.22); h=rs.uniform(.006,.020)*(2.2 if rs.rand()<.15 else 1); dx=np.abs(x-cx);dx=np.minimum(dx,1-dx); m=np.clip(1.5-((dx/l)**2+((y[:,None]-cy)/h)**2),0,1)[...,None]; w=w*(1-m*.78)
    put('b_birch',al(w),1,0)
    write_png(os.path.join(TEX,"leaves.png"),LEAF); print("leaves")
# ---------------------------------------------------------------- meshes. uv2 = (shade, wind); wind < 0: no colour variation (snow)
def trunk(mb,pts,rad,sides,cell,shade=1.,rep=1.,dark=.55,wind=0.,neutral=False):
    """tapered tube; bark is folded every 1/rep metres"""
    pts=np.asarray(pts,float); a=np.linspace(0,2*np.pi,sides+1); R=[];N=[];U=[];W=[]; L=np.r_[0,np.cumsum(np.linalg.norm(np.diff(pts,axis=0),axis=1))]*rep; u=None
    for k in range(len(pts)):
        t=nz(pts[min(k+1,len(pts)-1)]-pts[max(k-1,0)]); r=A3(1,0,0) if abs(t[0])<.8 else A3(0,0,1); u=nz(np.cross(t,r)); w=np.cross(t,u); q=np.cos(a)[:,None]*u+np.sin(a)[:,None]*w; R.append(pts[k]+q*rad[k]); N.append(q); f=L[k]%2; f=f if f<=1 else 2-f; U.append(uv(cell,np.arange(sides+1)/sides,np.full(sides+1,f))); W.append(np.c_[np.full(sides+1,shade*np.clip(dark+max(pts[k][1],0)*.12,.0,1.)),np.full(sides+1,(-1 if neutral else 1)*max(wind*k/(len(pts)-1),1e-3))])
    R=np.array(R);N=np.array(N); fl=np.dot(np.cross(R[1,1]-R[0,0],R[1,0]-R[0,0]),N[0,0]+N[0,1])<0; mb.grid(R,N,np.array(U),(1,1,1,1),np.array(W),flip=fl)
def quad(mb,p,n,u,sh,wd): mb.add(p,n,u,[0,1,2,0,2,3],uv2=np.c_[np.broadcast_to(sh,4),np.broadcast_to(wd,4)])
def strip(mb,L,R,N,u,sh,wd):
    """two edges along the length -> quads"""
    n=len(L)
    for k in range(n-1): quad(mb,[L[k],L[k+1],R[k+1],R[k]],[N[k],N[k+1],N[k+1],N[k]],[u[0][k],u[0][k+1],u[1][k+1],u[1][k]],[sh[k],sh[k+1],sh[k+1],sh[k]],[wd[k],wd[k+1],wd[k+1],wd[k]])
def frond(mb,o,az,el,L,wd,droop,seg,cell,sh,fold=.55,roll=0.):
    """arching feather leaf, both halves hang from the rib"""
    e=el; p=np.array(o,float); P=[p]; T=[]; h=A3(np.cos(az),0,np.sin(az)); s=nz(A3(-np.sin(az),0,np.cos(az))+A3(0,roll,0))
    for k in range(seg): d=h*np.cos(e)+A3(0,np.sin(e),0); T.append(d); p=p+d*L/seg; P.append(p); e-=droop/seg*(.6+.8*k/seg)
    T.append(T[-1]); t=np.linspace(0,1,seg+1); P=np.array(P); up=np.array([nz(np.cross(s,d)) for d in T]); up=np.where(up[:,1:2]<-.2,-up,up); prof=np.interp(t,(0,.12,.35,.75,1),(.35,.8,1,.92,.55))
    N=np.array([nz(q*.75+[0,.55,0]+h*.25) for q in up]); wi=.05+.75*t**1.5
    for sd in (-1,1):
        f=fold*(.75+.7*t); E=P+(s*sd*np.cos(f)[:,None]-up*np.sin(f)[:,None])*(wd*prof)[:,None]; u0=uv(cell,t,np.full(seg+1,.5)); u1=uv(cell,t,.5+sd*.5*prof); Nn=np.array([nz(a+s*sd*.35) for a in N]); shd=sh*(.72+.34*t)
        if sd>0: strip(mb,P,E,Nn,(u0,u1),shd,wi)
        else: strip(mb,E,P,Nn,(u1,u0),shd,wi)
def coconut(mb,c,r):
    v=A3((1,0,0),(-1,0,0),(0,1,0),(0,-1,0),(0,0,1),(0,0,-1)) if 0 else np.array([(1,0,0),(-1,0,0),(0,1.15,0),(0,-1.15,0),(0,0,1),(0,0,-1)],float); I=[(2,0,4),(2,4,1),(2,1,5),(2,5,0),(3,4,0),(3,1,4),(3,5,1),(3,0,5)]; f=[]
    for a,b,d in I: q=np.cross(v[d]-v[a],v[b]-v[a]); f.append((a,b,d) if q@v[a]>0 else (a,d,b))
    mb.add(v*r+c,v/np.linalg.norm(v,axis=1)[:,None],uv('b_palm',(.3,.32,.34,.3,.32,.34),(.42,.44,.46,.42,.44,.46)),f,uv2=(.45,.02))
def curve(p0,p1,p2,n): t=np.linspace(0,1,n)[:,None]; return p0*(1-t)**2+2*p1*t*(1-t)+p2*t*t
def palm(lod,H,lean,az,nf,seed,L=4.6):
    mb=MB(); r=np.random.RandomState(seed); d=A3(np.cos(az),0,np.sin(az)); c=curve(A3(0,-.5,0),A3(0,H*.40,0)+d*lean*.85,A3(0,H,0)+d*lean,8 if not lod else 4); t=np.linspace(0,1,len(c)); rad=np.interp(t,(0,.07,.16,1),(.36,.27,.20,.125)); trunk(mb,c,rad,6 if not lod else 3,'b_palm',1.,.9,.70,.10); top=c[-1]
    n=nf if not lod else 13
    for k in range(n):
        f=(k+.5)/n; a=k*2.39996+r.uniform(-.25,.25); el=np.radians(80-104*f**.85+r.uniform(-8,8)); l=L*(1.0-.22*(1-f))*r.uniform(.88,1.08); dr=np.radians(80+38*(1-abs(f-.5))+r.uniform(-14,18))
        frond(mb,top+A3(np.cos(a),.0,np.sin(a))*.10+[0,.10*(1-f),0],a,el,l,(.62 if not lod else .80)*L/4.6,dr,5 if not lod else 3,'frond',(1.08-.34*f)*r.uniform(.9,1.08),.50 if not lod else .42,r.uniform(-.25,.25))
    for k in range(3 if not lod else 0): a=r.rand()*6.28; frond(mb,top-[0,.1,0],a,np.radians(-48),L*.62,.42,.62,3,'dry',.85,1.0)
    if not lod: [coconut(mb,top+A3(np.cos(a)*.24,-.24-.07*(q%2),np.sin(a)*.24),.135) for q,a in enumerate(np.arange(5)*1.2566+.4)]
    return mb
def fanpalm(lod):
    mb=MB(); r=np.random.RandomState(5); trunk(mb,[[0,-.4,0],[.02,.55,.02],[.05,1.55,.03]],[.24,.19,.17],6 if not lod else 3,'b_palm',.85,1.,.6); n=20 if not lod else 11; o=A3(.05,1.5,.03)
    for k in range(n):
        f=(k+.5)/n; a=k*2.39996; el=np.radians(82-88*f+r.uniform(-7,7)); h=A3(np.cos(a),0,np.sin(a)); s=A3(-np.sin(a),0,np.cos(a)); d=h*np.cos(el)+A3(0,np.sin(el),0); l=r.uniform(.85,1.15); p=o+d*l; e2=el-np.radians(42); d2=h*np.cos(e2)+A3(0,np.sin(e2),0); up=nz(np.cross(s,d2)); up=up if up[1]>-.1 else -up; R=.98*r.uniform(.9,1.1)*(1 if not lod else 1.12); sh=(1.06-.36*f)*r.uniform(.9,1.08)
        q=[o,p,p+s*.02,o+s*.02]; 
        if not lod: quad(mb,q,[up]*4,uv('fan',(.488,.488,.512,.512),(.0,.30,.30,.0)),(.6,.8,.8,.6),(.02,.12,.12,.02))
        c0=p-d2*R*.52; c1=p+d2*R*.30-up*.02; c2=p+d2*R*1.02-up*R*.28; cv=up*R*.24     # cell: hub at t=.364, 2.06 m wide
        T=((c0,.0+.11),(c1,.364+.146),(c2,.93)) if not lod else ((c0,.11),(c2,.93))
        for sd in (-1,1):
            for (A,ta),(Bb,tb) in zip(T[:-1],T[1:]):
                ea=A+s*sd*R*.98-cv; eb=Bb+s*sd*R*.98-cv; pts=[A,Bb,eb,ea] if sd>0 else [ea,eb,Bb,A]; ss_=(.5,.5,.5+sd*.476,.5+sd*.476) if sd>0 else (.5+sd*.476,.5+sd*.476,.5,.5); tt=(ta,tb,tb,ta); wn=[.10+.25*x for x in tt]; quad(mb,pts,[nz(up*.8+[0,.5,0]+h*.3+s*sd*(.25 if (x_!=.5) else 0)) for x_ in ss_],uv('fan',ss_,tt),[sh*(.7+.4*x) for x in tt],wn)
    return mb
def puff(mb,c,r,crown,cell,n,rs,shade,sq=.86,wind=.35,tl0=.55):
    """n crossing leaf cards; normals point away from the crown so that the whole crown is lit as one round body"""
    for k in range(n):
        a=rs.rand()*.8+k*np.pi/n; tl=rs.uniform(-tl0,tl0); u=A3(np.cos(a),0,np.sin(a)); v=A3(-np.sin(a)*np.sin(tl),np.cos(tl),np.cos(a)*np.sin(tl))
        if k==n-1 and n>2: v=nz(A3(-np.sin(a),.30,np.cos(a)))
        fx=rs.rand()<.5; u=-u if fx else u; q=[c-u*r-v*r*sq,c-u*r+v*r*sq,c+u*r+v*r*sq,c+u*r-v*r*sq]; nn=[nz(nz(x-crown)*.85+(x-c)/r*.40+[0,.18,0]) for x in q]; quad(mb,q,nn,uv(cell,(0,0,1,1),(0,1,1,0)),[shade*(.76 if j in (0,3) else 1.04) for j in range(4)],wind)
def crown_pts(lobes,n,rs,inner=.78):
    """points on the surface of overlapping ellipsoids, hidden ones dropped, spread evenly"""
    P=[]
    for c,r in lobes:
        g=np.arange(260)+.5; ph=np.arccos(1-2*g/260); th=np.pi*(1+5**.5)*g; q=np.c_[np.cos(th)*np.sin(ph),np.cos(ph),np.sin(th)*np.sin(ph)]*r+c; k=np.ones(len(q),bool)
        for c2,r2 in lobes:
            if c2 is not c: k&=(((q-c2)/r2)**2).sum(1)>inner
        P.append(q[k])
    P=np.concatenate(P); sel=[rs.randint(len(P))]; d=((P-P[sel[0]])**2).sum(1)
    while len(sel)<min(n,len(P)): j=int(d.argmax()); sel.append(j); d=np.minimum(d,((P-P[j])**2).sum(1))
    return P[sel]
def leafy(lod,seed,cell,lobes,trk,trad,nn,rr,sides=6,bark='b_oak',cards=2,sq=.86,lo=.60,branch=.10,ctr=None,flat=1.,wind=.35,mid=(26,1.45,2),bot=0.):
    rs=np.random.RandomState(seed); mb=MB(); lobes=[(np.array(c,float),np.array(r,float)*np.ones(3)) for c,r in lobes]; trunk(mb,trk if not lod else trk[::2]+([trk[-1]] if len(trk)%2==0 else []),trad if not lod else trad[::2]+([trad[-1]] if len(trk)%2==0 else []),sides if not lod else 3,bark,1.,.7,.60); top=np.array(trk[-1],float); cc=np.mean([c for c,_ in lobes],0) if ctr is None else np.array(ctr,float)
    n,k,cd=(nn,1.,cards) if not lod else mid
    if branch:
        for j,(c,r) in enumerate(lobes):
            b=np.array(trk[-2],float)*(.25+.1*(j%3))+top*(.75-.1*(j%3)); e=c+(c-b)*.15; m=(b+e)/2+[0,-.06*np.linalg.norm(e-b),0]; trunk(mb,[b,m,e] if not lod else [b,e],[branch*1.25,branch*.8,branch*.25] if not lod else [branch*1.2,branch*.5],4 if not lod else 3,bark,.75,.7,.55)
            if lod and j>1: break
    P=crown_pts(lobes,n,rs); y0,y1=P[:,1].min(),P[:,1].max()
    for q in P: up=(q[1]-y0)/(y1-y0+1e-6); q=q-nz(q-cc)*rr*.30; puff(mb,q,rr*k*rs.uniform(.86,1.16),cc-[0,(y1-y0)*.12,0],cell,cd,rs,(lo+(1.06-lo)*up)*rs.uniform(.88,1.12),sq,wind)
    return mb
def broad(lod): 
    L=[((0,7.0,0),(3.4,1.5,3.2)),((3.6,6.2,.8),(2.9,1.25,2.8)),((-3.5,6.0,1.2),(2.9,1.25,2.7)),((.6,6.3,3.7),(2.8,1.2,2.5)),((-.8,6.1,-3.6),(3.0,1.25,2.5))]
    return leafy(lod,3,'broad',L,[[0,-.6,0],[.05,.35,0],[.18,1.5,.05],[.05,2.9,.10]],[.80,.47,.37,.34],66,1.42,8,'b_oak',2,.62,.62,.17,(0,4.6,0),mid=(29,2.0,2))
def oak(lod):
    L=[((.3,8.6,.2),(2.4,2.2,2.4)),((3.7,6.5,1.0),(2.3,1.6,2.2)),((-3.6,6.9,1.2),(2.2,1.7,2.2)),((1.5,5.6,-3.6),(2.3,1.5,2.1)),((-1.4,4.9,3.7),(2.2,1.4,2.0)),((-1.6,10.0,-1.0),(1.8,1.5,1.8)),((-3.3,5.0,-2.4),(1.9,1.3,1.8)),((2.6,8.7,-1.6),(1.8,1.4,1.8)),((3.4,4.5,-1.0),(1.5,1.0,1.5))]
    return leafy(lod,4,'oak',L,[[0,-.6,0],[.0,.3,0],[.08,1.7,.05],[-.05,3.7,0]],[.85,.52,.42,.36],86,1.28,7,'b_oak',2,.86,.55,.17,(0,6.3,0),mid=(38,1.75,2))
def poplar(lod):
    L=[((0,4.6,0),(1.35,3.0,1.35)),((.1,9.0,.1),(1.55,4.2,1.55)),((0,14.,0),(1.05,3.8,1.05))]
    rs=np.random.RandomState(6); mb=MB(); trunk(mb,[[0,-.6,0],[0,.4,0],[.05,6,0],[0,13,0]] if not lod else [[0,-.6,0],[.05,6,0]],[.42,.28,.20,.06] if not lod else [.34,.18],6 if not lod else 3,'b_oak',.9,.7,.6); L=[(np.array(c),np.array(r)) for c,r in L]; P=crown_pts(L,64 if not lod else 27,rs)
    for q in P: up=(q[1]-1.5)/16.5; ax=A3(0,q[1]-1.2,0); q=q-nz((q-ax)*[1,0,1])*.45; puff(mb,q,(.92 if not lod else 1.18)*rs.uniform(.88,1.12)*(1-.30*max(0,up-.65)/.35),ax,'poplar',2,rs,(.60+.46*up)*rs.uniform(.86,1.12),1.45 if not lod else 1.7,.45,.22)
    return mb
def orchard(lod):
    L=[((.1,3.3,0),(.9,.85,.9)),((1.15,2.6,.35),(.8,.7,.8)),((-1.05,2.9,.5),(.8,.65,.8)),((.2,2.35,-1.1),(.85,.6,.8)),((-.5,2.1,1.2),(.7,.5,.7))]
    return leafy(lod,7,'orchard',L,[[0,-.4,0],[.03,.5,0],[.10,1.05,.04],[.02,1.6,0]],[.17,.125,.11,.10],38,.70,5,'b_oak',2,.86,.62,.055,(0,2.2,0),mid=(15,.96,2),wind=.25)
def birch(lod):
    rs=np.random.RandomState(9); mb=MB(); H=11.5; pts=[[0,-.5,0],[.05,.5,0],[.18,3.5,.08],[.05,7.0,.16],[.22,H-1.2,.05]]; trunk(mb,pts if not lod else pts[::2],[.20,.145,.12,.08,.02] if not lod else [.18,.12,.02],6 if not lod else 3,'b_birch',1.05,.55,.80,neutral=True); n=26 if not lod else 13; T=np.array(pts)
    for k in range(n):
        f=(k+.5)/n; h=2.6+f*(H-3.6); b=A3(np.interp(h,T[:,1],T[:,0]),h,np.interp(h,T[:,1],T[:,2])); a=k*2.39996+rs.uniform(-.3,.3); el=np.radians(38+34*f+rs.uniform(-10,10)); l=(3.1*(1-f)**.7+.9)*rs.uniform(.85,1.12); d=A3(np.cos(a)*np.cos(el),np.sin(el),np.sin(a)*np.cos(el)); e=b+d*l*.42
        if not lod: trunk(mb,[b,e],[.038*(1.25-f),.016],3,'b_dark',.8,.7,.8,neutral=True)
        for j in range(2):   # two fans of twigs crossing on the branch
            s=nz(np.cross(d,A3(0,1,0))); w=s if j==0 else nz(np.cross(d,s)); R=l*(.60 if not lod else .72); c=e if not lod else b+d*l*.36; tip=c+d*R*1.75-[0,.16*l,0]; bb=c-d*R*.10; q=[bb-w*R,tip-w*R,tip+w*R,bb+w*R]; nn=nz(d+[0,.6,0]); quad(mb,q,[nn]*4,uv('twig',(0,0,1,1),(0,1,1,0),10),(.85,1.02,1.02,.85),(-.02,-.35,-.35,-.02))
    for a in (0,1.57): s=A3(np.cos(a),0,np.sin(a))*.62; b=A3(.18,H-2.2,.05); t=A3(.22,H-.2,.05); quad(mb,[b-s,t-s,t+s,b+s],[A3(0,.7,.7)]*4,uv('twig',(0,0,1,1),(0,1,1,0),10),1.,(-.05,-.4,-.4,-.05))
    return mb
def spruce(lod,H,R,nbr,seed,sag):
    """snow-laden spruce: every branch is a small tent of two half cards"""
    mb=MB(); rs=np.random.RandomState(seed); trunk(mb,[[0,-.6,0],[0,.4,0],[.04,H*.5,.03],[0,H*.985,0]] if not lod else [[0,-.6,0],[0,H*.9,0]],[.019*H+.04,.015*H+.03,.008*H+.03,.012] if not lod else [.3,.05],6 if not lod else 3,'b_dark',.7,.6,.6,neutral=True); base=.055*H+.15
    for w in range(nbr):
        f=float(np.clip(((w+.5)/nbr)**.90*.985+rs.uniform(-.02,.02),0,.985)); h=base+(H-base-.1)*f; l=(R*(1-f)**.82+.34)*rs.uniform(.80,1.13)*(1. if not lod else 1.12); a=w*2.39996+rs.uniform(-.3,.3); up=.42*f-sag+rs.uniform(-.12,.10); d=nz(A3(np.cos(a),up,np.sin(a))); s=A3(-np.sin(a),0,np.cos(a)); wd=l*(.56 if not lod else .66)+.10; dr=rs.uniform(.50,.80)
        o=A3(0,h,0)+d*.05; mid=o+d*l*.55+[0,.02*l,0]; tip=o+d*l-[0,(.24*(1-f)+.04)*l,0]; nn=lambda p:nz(A3(p[0],0,p[2])*.8+A3(0,.85+.4*f,0)*max(1.,np.hypot(p[0],p[2])*.75)); v0=rs.uniform(.90,1.08); s0=(.42+.16*f)*v0; s1=.86*v0; s2=1.04*v0
        for sd in (-1,1):
            dn=A3(0,-dr*wd,0); e=s*sd*wd*.86; ux=lambda t,z:uv('spruce',.5+sd*z*.49,.03+t*.95); qs=[(o,mid,0,.55,s0,s1),(mid,tip,.55,1.,s1,s2)] if not lod else [(o,tip,0,1.,s0*1.1,s2)]
            for p0,p1,t0,t1,c0,c1 in qs:
                q=[p0,p1,p1+e+dn,p0+e+dn]; U=[ux(t0,0),ux(t1,0),ux(t1,1),ux(t0,1)]; S=[c0,c1,c1*.95,c0]; W=[-.02-.10*t0*l,-.02-.10*t1*l,-.06-.10*t1*l,-.04-.10*t0*l]
                # clockwise from above on both sides, so that the front face is the snowy top
                if np.cross(q[2]-q[0],q[1]-q[0])[1]<0: q,U,S,W=q[::-1],U[::-1],S[::-1],W[::-1]
                quad(mb,q,[nn(x) for x in q],U,S,W)
    for a in (0,np.pi/2): s=A3(np.cos(a),0,np.sin(a))*.30; b=A3(0,H-1.15,0);t=A3(0,H+.30,0); quad(mb,[b-s,t-s,t+s,b+s],[A3(0,.7,.7)]*4,uv('spruce',(0,0,1,1),(.1,1,1,.1)),1.,(-.02,-.10,-.10,-.02))
    return mb
def cross(cell,n,w,h,lean,sh=(.62,1.05),wind=.2,s0=0.,s1=1.,t1=1.,cy=0.,neutral=False,seed=0,off=0.):
    mb=MB(); r=np.random.RandomState(seed); sg=-1 if neutral else 1
    for k in range(n):
        a=k*np.pi/n+.2; s=A3(np.cos(a),0,np.sin(a))*w/2; l=A3(-np.sin(a),0,np.cos(a)); o=l*off*(1 if k%2 else -1); q=[o-s,o-s+[0,h,0]+l*lean,o+s+[0,h,0]+l*lean,o+s]; q=[x+[0,cy,0] for x in q]; f=k%2; ss_=(s0,s0,s1,s1) if f else (s1,s1,s0,s0); quad(mb,q,[nz(x*[1,.3,1]*(1/w)+[0,.9,0]) for x in q],uv(cell,ss_,(0,t1,t1,0)),(sh[0],sh[1],sh[1],sh[0]),(sg*1e-3,sg*wind,sg*wind,sg*1e-3))
    return mb
def fern(lod):
    mb=MB(); r=np.random.RandomState(4); n=11 if not lod else 7
    for k in range(n): f=(k%3)/2; frond(mb,(0,.02,0),k*2.39996+r.uniform(-.2,.2),np.radians(72-30*f+r.uniform(-6,6)),r.uniform(.85,1.1),.23,np.radians(95),3 if not lod else 2,'fern',1.05-.15*f,.25)
    return mb
from crops import CROPS   # hedge and wheat
TREES=[   # name, fn(lod), impostor tile (px), snowy
 ("palm_a",lambda l:palm(l,9.6,2.5,.4,28,1),(128,144),0),("palm_b",lambda l:palm(l,7.0,4.0,3.6,27,2,4.3),(128,144),0),("palm_short",fanpalm,(64,64),0),("tree_broad",broad,(160,128),0),
 ("spruce_snow_a",lambda l:spruce(l,16.5,3.0,66 if not l else 38,31,.12),(96,192),1),("spruce_snow_b",lambda l:spruce(l,9.0,2.5,60 if not l else 34,32,.20),(96,128),1),("birch_bare",birch,(96,192),1),("oak",oak,(128,128),0),("poplar",poplar,(64,192),0),("orchard",orchard,(64,64),0)]
POS=dict(spruce_snow_a=(0,0),poplar=(384,0),birch_bare=(640,0),palm_a=(0,192),palm_b=(512,192),tree_broad=(0,336),spruce_snow_b=(640,336),oak=(0,464),palm_short=(512,464),orchard=(768,464)); IW,IH=1024,592
def impostors(o_out,meta):
    IMP=np.zeros((IH,IW,4),np.float32); IMN=np.zeros((IH,IW,4),np.float32); IMN[:]=(.5,.5,1,1); T0=bpy.data.images.load(os.path.join(TEX,"leaves.png")); T0.colorspace_settings.name='Non-Color'
    for nm,fn,(tw,th),snow in TREES:
        arr=[]
        for l in (0,1): mb=fn(l); a=mb.out(); arr.append(a); o_out.mesh("%s_%d"%(nm,l),[("veg",Raw(a))]); print(nm,l,len(a[5])//3,a[0].min(0).round(1),a[0].max(0).round(1))
        a=arr[0]; v=a[0]; lo,hi=v.min(0),v.max(0); c=(lo+hi)/2; cx,cz=float(c[0]),float(c[2]); rr=float(np.hypot(v[:,0]-cx,v[:,2]-cz).max()); W=2*rr*1.02; y0=-.12; HH=float(hi[1])-y0+.12
        sh=np.maximum(a[3][:,0],0); up=np.clip(v[:,1]/12,0,1); ao=(.62+.38*up)*np.clip(sh+.15,.4,1); col=np.repeat(sh[:,None]**.6,3,1)
        clear(); ob=obj(v,a[5].reshape(-1,3),a[2],col,np.c_[a[1]*.5+.5]); ob2=obj(v,a[5].reshape(-1,3),a[2],np.repeat(ao[:,None],3,1),np.repeat(ao[:,None],3,1)); X,Y=POS[nm]; ob2.hide_render=True; mt=mat('tex',T0); mt=backface(mt,(.50,.56,.52)) if snow else mt; mn=mat('nrm',T0)
        for k in range(4):
            az=k*np.pi/4; px=max(tw,th)*4; res=[]
            for ob_,m in ((ob,mt),(ob,mn),(ob2,mn)):
                ob.hide_render=ob_ is not ob; ob2.hide_render=ob_ is not ob2; ob_.data.materials.clear(); ob_.data.materials.append(m); S=max(W,HH); r=shoot((cx,y0+HH/2,cz),S,S,1024,1024,az); cw=int(round(1024*W/S/2))*2; ch=int(round(1024*HH/S/2))*2; r=r[(1024-ch)//2:(1024-ch)//2+ch,(1024-cw)//2:(1024-cw)//2+cw]; al=r[...,3:]; res.append(area(np.concatenate([r[...,:3]*al,al],-1),th,tw))
            al=res[0][...,3:]; f=lambda q:q[...,:3]/np.maximum(q[...,3:],1e-4); n=f(res[1])*2-1; fwd=A3(np.sin(az),0,np.cos(az)); rt=A3(np.cos(az),0,-np.sin(az)); nx=n@rt; ny=n[...,1]; ln=np.sqrt(nx**2+ny**2+(n@fwd)**2)+1e-6; pk=np.stack([nx/ln*.5+.5,ny/ln*.5+.5,f(res[2])[...,0]],-1)
            sl=(slice(Y,Y+th),slice(X+k*tw,X+k*tw+tw)); q=np.concatenate([f(res[0]),np.clip(al*(1.30 if nm!='birch_bare' else 1.35),0,1)],-1); q[[0,-1],:,3]=0; q[:,[0,-1],3]=0; IMP[sl]=dilate(q,14); d2=dilate(np.concatenate([pk,al],-1),14); d2[...,3]=1; IMN[sl]=d2
        clear(); meta[nm]=dict(size=[W,HH],y0=y0,center=[cx,cz],rect=[X/IW,Y/IH,tw/IW,th/IH],px=[1/IW,1/IH])
    write_png(os.path.join(TEX,"imp.png"),IMP); write_png(os.path.join(TEX,"imp_n.png"),((IMN[::2,::2]+IMN[1::2,::2]+IMN[::2,1::2]+IMN[1::2,1::2])/4)[...,:3])
def area(a,h,w):
    """exact area resize"""
    def ax(a,n):
        N=a.shape[0]; c=np.concatenate([np.zeros((1,)+a.shape[1:]),np.cumsum(a,0)]); e=np.linspace(0,N,n+1); i=np.minimum(e.astype(int),N-1); f=(e-i).reshape((-1,)+(1,)*(a.ndim-1)); v=c[i]*(1-f)+c[i+1]*f; return np.diff(v,axis=0)*n/N
    return ax(ax(a,h).swapaxes(0,1),w).swapaxes(0,1)
class Raw:
    """lets Out.mesh take plain arrays"""
    def __init__(s,a): s.a=[x.astype(np.float32) for x in a[:5]]+[a[5].astype(np.int32)]
    def out(s): return s.a
    def tris(s): return len(s.a[5])//3
PLANTS=dict(bush_tropical=[lambda:cross('bush',4,1.75,1.6,.30,wind=.22,off=.12),lambda:cross('bush',2,1.75,1.6,0.)],fern=[lambda:fern(0),lambda:fern(1)],grass_beach=[lambda:cross('beach',3,1.15,1.10,.14,(.70,1.08),.30,off=.08,cy=-.04)],shrub_snow=[lambda:cross('snowshrub',5,1.4,1.30,.28,(.80,1.04),.10,neutral=True,off=.10),lambda:cross('snowshrub',2,1.5,1.35,0.,(.86,1.06),.08,neutral=True)],**CROPS,flowers=[lambda:cross('flowers',3,1.45,.70,.12,(.85,1.08),.18,off=.12,cy=-.05)])
if __name__=="__main__":
    if "--keep" in sys.argv: LEAF=None
    else: cards_()
    out=Out(); out.f.close(); out.f=open(os.path.join(RAW,"veg.bin"),"wb"); meta={}; impostors(out,meta)
    for n,L in PLANTS.items():
        for l,f in enumerate(L): out.mesh("%s_%d"%(n,l),[("veg",Raw(f().out()))])
    out.f.close(); json.dump(out.m,open(os.path.join(RAW,"veg_raw.json"),"w")); json.dump(meta,open(os.path.join(RAW,"veg_meta.json"),"w")); print("done",{e["name"]:sum(q["nt"] for q in e["s"]) for e in out.m})
