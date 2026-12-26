"""Building helpers: every face gets metre-true texture coordinates from its position, so parts line up by themselves."""
from kitn import *
M={RUBBLE:2.6,BRICK:2.1,WHITE:3.,TIMBER:1.9,BOARD:1.8,SLATE:2.3,TILE:1.9,THATCH:2.6,SNOW:3.6,CORR:2.6,LOG:1.8,DRY:1.9,STRAW:1.5,BEAM:1.3,PAINT:3.,PLANK:1.4,DOOR:1.}
V=lambda *a:np.array(a,float); UP=V(0,1,0)
def nz(v): v=np.asarray(v,float); return v/(np.linalg.norm(v)+1e-9)
def mul(c,k): return tuple(np.asarray(c,float)[:3]*k)+(1.,)
W1=(1,1,1,1)
class N(B):
    seed=0
    def f(s,p,m,c=W1,k=0,uv=None,rot=False,nrm=None,out=None):
        """polygon, any winding if `out` (a direction it must face) is given, else clockwise from the front"""
        p=[np.asarray(q,float) for q in p]; n=np.cross(p[2]-p[0],p[1]-p[0]); 
        if np.linalg.norm(n)<1e-9: return
        if out is not None and np.dot(n,out)<0:
            p=p[::-1]; n=-n; uv=uv[::-1] if uv is not None else None; nrm=nrm[::-1] if nrm is not None and np.ndim(nrm)>1 else nrm
            if np.ndim(c)>1: c=c[::-1]
        n=nz(n)
        if uv is None:
            u=nz(UP-n*n[1]) if abs(n[1])<.98 else V(0,0,-1); r=nz(np.cross(u,n)) if abs(n[1])<.98 else V(1,0,0); uv=[(q@r/M[m],-(q@u)/M[m]) for q in p]
            if rot: uv=[(b,a) for a,b in uv]
        s.poly(p,uv,(m,k),c,nrm=nrm)
    def box(s,x0,x1,y0,y1,z0,z1,m,c=W1,k=0,skip="b",rot=False,ao=1.):
        """skip: letters of faces to leave out: f(-z) k(+z) l(-x) r(+x) t b"""
        P=lambda x,y,z:V(x,y,z); lo=mul(c,ao); C=[lo,c,c,lo]
        F=dict(f=([P(x1,y0,z0),P(x1,y1,z0),P(x0,y1,z0),P(x0,y0,z0)],(0,0,-1)),k=([P(x0,y0,z1),P(x0,y1,z1),P(x1,y1,z1),P(x1,y0,z1)],(0,0,1)),l=([P(x0,y0,z0),P(x0,y1,z0),P(x0,y1,z1),P(x0,y0,z1)],(-1,0,0)),r=([P(x1,y0,z1),P(x1,y1,z1),P(x1,y1,z0),P(x1,y0,z0)],(1,0,0)),t=([P(x0,y1,z0),P(x0,y1,z1),P(x1,y1,z1),P(x1,y1,z0)],(0,1,0)),b=([P(x0,y0,z0),P(x1,y0,z0),P(x1,y0,z1),P(x0,y0,z1)],(0,-1,0)))
        for q,(p,o) in F.items():
            if q not in skip: s.f(p,m,C if q not in "tb" else (mul(c,.6) if q=="b" else c),k,out=o,rot=rot)
    def beam(s,a,b,w,h,m=BEAM,c=W1,k=0,caps=True,up=UP):
        """square timber from a to b, grain along it"""
        a=V(*a);b=V(*b); d=nz(b-a); r=nz(np.cross(d,up if abs(d@UP)<.95 else V(1,0,0))); u=np.cross(r,d); L=np.linalg.norm(b-a); E=[-r*w/2-u*h/2,-r*w/2+u*h/2,r*w/2+u*h/2,r*w/2-u*h/2]; per=0
        for i in range(4): e,g=E[i],E[(i+1)%4]; q=np.linalg.norm(e-g)/M[m]; s.f([a+e,b+e,b+g,a+g],m,c,k,uv=[(0,per),(L/M[m],per),(L/M[m],per+q),(0,per+q)],out=e+g); per+=q
        if caps: s.f([a+e for e in E],m,mul(c,.9),k,out=-d); s.f([b+e for e in E],m,mul(c,.9),k,out=d)
    def cyl(s,x,z,r0,r1,y0,y1,n,m,c=W1,k=0,top=True,c1=None,ph=0.):
        a=-np.arange(n+1)/n*2*np.pi+ph; c1=c if c1 is None else c1; ur=max(1,round(2*np.pi*max(r0,r1)/M[m])); sl=(r0-r1)/max(y1-y0,.01)
        for i in range(n):
            q=lambda r,y,j:V(x+r*np.cos(a[j]),y,z+r*np.sin(a[j])); nn=lambda j:nz(V(np.cos(a[j]),sl,np.sin(a[j]))); p=[q(r0,y0,i),q(r1,y1,i),q(r1,y1,i+1),q(r0,y0,i+1)]; N_=[nn(i),nn(i),nn(i+1),nn(i+1)]; U=[(i/n*ur,-y0/M[m]),(i/n*ur,-y1/M[m]),((i+1)/n*ur,-y1/M[m]),((i+1)/n*ur,-y0/M[m])]; C=[c,c1,c1,c]
            if r1<1e-3: p.pop(2);N_.pop(2);U.pop(2);C.pop(2)
            if r0<1e-3: p.pop();N_.pop();U.pop();C.pop()
            s.f(p,m,np.array(C,float),k,uv=U,nrm=np.array(N_),out=nn(i)+nn(i+1))
        if top and r1>1e-3: s.f([V(x+r1*np.cos(q),y1,z+r1*np.sin(q)) for q in a[:-1]],m,c1,k,out=UP)
class Wall:
    """frame of one wall: x to the right seen from outside, y up, d outwards"""
    def __init__(s,b,p0,p1): s.b=b; s.o=V(p0[0],0,p0[1]); r=V(p1[0]-p0[0],0,p1[1]-p0[1]); s.w=np.linalg.norm(r); s.r=r/s.w; s.n=np.cross(s.r,UP)
    def P(s,x,y,d=0.): return s.o+s.r*x+UP*y+s.n*d
    def q(s,x0,y0,x1,y1,m,c=W1,k=0,d=0.,full=False,c1=None):
        p=[s.P(x0,y0,d),s.P(x0,y1,d),s.P(x1,y1,d),s.P(x1,y0,d)]; c1=c if c1 is None else c1; s.b.f(p,m,[c,c1,c1,c],k,uv=[(.004,.996),(.004,.004),(.996,.004),(.996,.996)] if full else None,out=s.n)
    def wall(s,x0,y0,x1,y1,m,c=W1,l=0):
        """darker at the ground and below the eaves"""
        if l or y1-y0<1.6: s.q(x0,y0,x1,y1,m,mul(c,.80),c1=mul(c,.96)); return
        a,b=y0+.9,y1-.6; s.q(x0,y0,x1,a,m,mul(c,.70),c1=c); s.q(x0,a,x1,b,m,c); s.q(x0,b,x1,y1,m,c,c1=mul(c,.70))
    def bx(s,x0,y0,x1,y1,d0,d1,m,c=W1,k=0,rot=False,bot=False):
        P=s.P; f=s.b.f; f([P(x0,y0,d1),P(x0,y1,d1),P(x1,y1,d1),P(x1,y0,d1)],m,c,k,rot=rot,out=s.n); f([P(x0,y1,d0),P(x0,y1,d1),P(x1,y1,d1),P(x1,y1,d0)],m,mul(c,1.05),k,out=UP)
        for x,o in ((x0,-s.r),(x1,s.r)): f([P(x,y0,d0),P(x,y1,d0),P(x,y1,d1),P(x,y0,d1)],m,mul(c,.86),k,rot=rot,out=o)
        if bot: f([P(x0,y0,d0),P(x0,y0,d1),P(x1,y0,d1),P(x1,y0,d0)],m,mul(c,.55),k,out=-UP)
    def win(s,x,y,w,h,m,l=0,sill=(RUBBLE,(1.05,1.03,.98,1)),c=W1):
        """window centred on x, sill height y"""
        s.b.seed+=1
        if l>1 and s.n[2]>-.9: return      # far version: windows on the front only
        s.q(x-w/2,y,x+w/2,y+h,m,c,3+s.b.seed,.03,True)
        if not l and sill: s.bx(x-w/2-.08,y-.12,x+w/2+.08,y,0,.12,*sill)
        if not l and sill: s.bx(x-w/2-.12,y+h,x+w/2+.12,y+h+.18,0,.07,*sill)
    def lancet(s,x,y,w,h,l=0):
        s.b.seed+=1
        if l>1 and abs(s.n[0])<.9 and s.n[2]>-.9: return
        t=np.linspace(0,1,4 if not l else 2); a=[(-w/2+w/2*(1-np.cos(q*np.pi/2)),h-w*.9+w*.9*np.sin(q*np.pi/2)) for q in t]; p=[(-w/2,0)]+a+[(-q,r) for q,r in a[::-1][1:]]+[(w/2,0)]; s.b.f([s.P(x+q,y+r,.03) for q,r in p],W_LAN,W1,3+s.b.seed,uv=[(q/w*.98+.5,1-r/h*.98-.01) for q,r in p],out=s.n)
        if not l: s.bx(x-w/2-.1,y-.14,x+w/2+.1,y,0,.14,RUBBLE,(1.08,1.06,1.,1))
    def door(s,x,w,h,m=DOOR,l=0,c=W1,k=0,y=0.,step=True):
        s.q(x-w/2,y,x+w/2,y+h,m,c,k,.04,True)
        if not l and step: s.bx(x-w/2-.2,y-.3,x+w/2+.2,y+.06,0,.45,RUBBLE,(.95,.94,.9,1))
def rect(x0,x1,z0,z1): return [(x1,z0),(x0,z0),(x0,z1),(x1,z1)]   # walls: 0 front (-Z), 1 left (-X), 2 back, 3 right (+X)
def walls(b,x0,x1,z0,z1): p=rect(x0,x1,z0,z1); return [Wall(b,p[i],p[(i+1)%4]) for i in range(4)]
def gable(w,h,rise,m,c=W1): x=w.w; w.b.f([w.P(0,h),w.P(x/2,h+rise),w.P(x,h)],m,[mul(c,.95),mul(c,.75),mul(c,.95)],out=w.n)
def roof(b,l,x0,x1,z0,z1,h,rise,m,ax="x",ov=.40,vg=.30,t=.14,c=W1,snow=0.,trim=None,soft=0.,seed=0,ridge=None):
    """gable roof; ridge along ax. ov/vg: overhang at eaves/verges, snow: depth of the snow on it, soft: rounded thick edge (thatch)"""
    r=np.random.RandomState(seed+3); Q=(lambda a,y,s:V(a,y,s)) if ax=="x" else (lambda a,y,s:V(s,y,a)); a0,a1,s0,s1=(x0,x1,z0,z1) if ax=="x" else (z0,z1,x0,x1); a0-=vg; a1+=vg; sm=(s0+s1)/2; hw=(s1-s0)/2; k=rise/hw; top=h+rise; E=hw+ov; ye=top-k*E; cs=1/np.hypot(1,k)
    trim=trim or (BEAM,(.55,.45,.36,1)); T=t/cs
    for sd in (-1,1):
        o=nz(Q(0,1,sd*k)-Q(0,0,0)); e=Q(0,0,sd)-Q(0,0,0); 
        if snow or soft:
            n=1 if l else max(3,int((a1-a0)/2.2)); A=np.linspace(a0,a1,n+1); d=(snow or soft); w=[0]*(n+1) if l else r.uniform(-.10,.10,n+1); dd=[d]*(n+1) if l else d*r.uniform(.80,1.2,n+1); mm=SNOW if snow else m
            pr=lambda i:([(0,top+T+dd[i]*.9),(E*.5,top-k*E*.5+T+dd[i]*1.05),(E-.12+w[i],ye+k*.12+T+dd[i]*.85),(E+.10+w[i],ye+T*.4+dd[i]*.30),(E+.02+w[i]*.5,ye-(.05 if snow else .22))] if not l else [(0,top+T+d*.9),(E-.05,ye+T+d*.9),(E+.08,ye-(.05 if snow else .2))])
            S=[pr(i) for i in range(n+1)]; L=len(S[0]); NN=[]
            for i in range(n+1):
                q=[]
                for j in range(L): u=S[i][min(j+1,L-1)]; v=S[i][max(j-1,0)]; g=nz((u[1]-v[1],u[0]-v[0])); q.append(nz(Q(0,g[1],sd*-g[0])-Q(0,0,0)))
                q[0]=nz(o*.6+UP*.6); NN.append(q)
            ln=np.r_[0,np.cumsum([np.hypot(S[0][j+1][0]-S[0][j][0],S[0][j+1][1]-S[0][j][1]) for j in range(L-1)])]/M[mm]; sh=([1,1,1,.92,.70] if not l else [1,1,.75])
            for i in range(n):
                for j in range(L-1):
                    p=[Q(A[i],S[i][j][1],sm+sd*S[i][j][0]),Q(A[i+1],S[i+1][j][1],sm+sd*S[i+1][j][0]),Q(A[i+1],S[i+1][j+1][1],sm+sd*S[i+1][j+1][0]),Q(A[i],S[i][j+1][1],sm+sd*S[i][j+1][0])]; cc=W1 if snow else c; b.f(p,mm,[mul(cc,sh[j])]*2+[mul(cc,sh[j+1])]*2,uv=[(A[i]/M[mm],ln[j]),(A[i+1]/M[mm],ln[j]),(A[i+1]/M[mm],ln[j+1]),(A[i]/M[mm],ln[j+1])],nrm=np.array([NN[i][j],NN[i+1][j],NN[i+1][j+1],NN[i][j+1]]),out=o)
            for i,g in ((0,-1),(n,1)): b.f([Q(A[i],y,sm+sd*q) for q,y in S[i]]+[Q(A[i],top,sm)],mm,mul(W1 if snow else c,.86),out=Q(g,0,0)-Q(0,0,0))
        else:
            p=[Q(a0,top+T,sm),Q(a1,top+T,sm),Q(a1,ye+T,sm+sd*E),Q(a0,ye+T,sm+sd*E)]; u=E/cs/M[m]; b.f(p,m,[mul(c,1.),mul(c,1.),mul(c,.90),mul(c,.90)],uv=[(a0/M[m],0),(a1/M[m],0),(a1/M[m],u),(a0/M[m],u)],out=o)
        if not l or (l<2 and not (snow or soft)):
            for g,a in ((-1,a0),(1,a1)): b.f([Q(a,top,sm),Q(a,top+T,sm),Q(a,ye+T,sm+sd*E),Q(a,ye,sm+sd*E)],trim[0],trim[1],out=Q(g,0,0)-Q(0,0,0))
            b.f([Q(a0,ye,sm+sd*E),Q(a0,ye+T,sm+sd*E),Q(a1,ye+T,sm+sd*E),Q(a1,ye,sm+sd*E)],trim[0],trim[1],out=e)
        if l<2: b.f([Q(a0,top,sm),Q(a1,top,sm),Q(a1,ye,sm+sd*E),Q(a0,ye,sm+sd*E)],TIMBER,(.62,.60,.56,1),out=-o)
    if not l and not snow and not soft and ridge: b.beam(Q(a0,top+T+.02,sm),Q(a1,top+T+.02,sm),.30,.16,ridge[0],ridge[1])
def chimney(b,l,x,z,y0,y1,m=BRICK,w=.75,d=.55,c=W1,pots=1,snow=0):
    if l>1: return
    b.box(x-w/2,x+w/2,y0,y1,z-d/2,z+d/2,m,c)
    if l: return
    b.box(x-w/2-.08,x+w/2+.08,y1-.30,y1-.12,z-d/2-.08,z+d/2+.08,m,mul(c,.9),skip="")
    for i in range(pots): b.cyl(x+(i-(pots-1)/2)*.32,z,.12,.10,y1,y1+.38,6,PAINT,(.62,.34,.22,1))
    if snow: b.box(x-w/2-.1,x+w/2+.1,y1,y1+.16,z-d/2-.1,z+d/2+.1,SNOW)
def lantern(b,x,y,z,s=1.):
    """small wall or post lantern, bottom at y"""
    b.box(x-.10*s,x+.10*s,y,y+.30*s,z-.10*s,z+.10*s,PAINT,(1.,.80,.50,1),2); b.cyl(x,z,.19*s,.02,y+.30*s,y+.46*s,4,PAINT,(.12,.12,.13,1),top=False,ph=.785); b.box(x-.13*s,x+.13*s,y-.05*s,y,z-.13*s,z+.13*s,PAINT,(.12,.12,.13,1),skip="")
def sheet(x,y,w,h): return [(x/1024+.002,(y+h)/1024-.002),(x/1024+.002,y/1024+.002),((x+w)/1024-.002,y/1024+.002),((x+w)/1024-.002,(y+h)/1024-.002)]
SG=dict(pub=sheet(0,0,512,640),arm=[sheet(512,i*128,512,128) for i in range(4)],harbour=sheet(512,512,512,128),buoy=sheet(0,640,1024,128),fascia=sheet(0,768,1024,128),ferry=sheet(0,896,512,128),bands=sheet(512,896,512,128))
