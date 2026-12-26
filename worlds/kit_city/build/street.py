"""Street furniture. Each function(lod) returns [(material, builder)]. Front (reading side / kerb side) = -Z."""
from kitlib import *
A=1024.
def uvr(x,y,w,h): return lambda u,v:((x+u*w)/A,(y+(1-v)*h)/A)
def mt(i,k=1.): return uvr(i*128+8,904,112*k,112*k)
PAINT,GALV,WOOD,CONC,BARK,SOIL,HAZ,PLAST=[mt(i) for i in range(8)]
WHITE=uvr(912,656,96,96); LENS=uvr(896,512,128,128)
BB=[uvr(3,3,506,250),uvr(515,3,506,250),uvr(3,259,506,250),uvr(515,259,506,250)]; BLADE=[uvr(i*96+1,513,94,382) for i in range(4)]
SG=dict(speed=uvr(384,512,128,128),stop=uvr(512,512,128,128),noentry=uvr(640,512,128,128),crossing=uvr(770,514,124,124),parking=uvr(386,642,124,124),ahead=uvr(514,642,124,124),priority=uvr(640,640,128,128),chevron=uvr(769,641,126,126))
PL=[uvr(385,769,318,62),uvr(385,833,318,62)]; DIR=uvr(705,769,318,126)
BLK=(.16,.17,.18,1); DGREEN=(.16,.24,.21,1); GREY=(.62,.64,.66,1); W=(1,1,1,1)
class S(B):
    def q(s,p,uv,c=W,k=0): s.poly(p,[uv(0,0),uv(0,1),uv(1,1),uv(1,0)][:len(p)],(k,0),c)
    def bx(s,x0,x1,y0,y1,z0,z1,uv=PAINT,c=W,bot=False,back=True,top=True):
        f=walls(s,rect(x1-x0,z1-z0,(x0+x1)/2,(z0+z1)/2))
        for g in f:
            if g.i==2 and not back: continue
            s.q([g.P(0,y0),g.P(0,y1),g.P(g.w,y1),g.P(g.w,y0)],uv,(*[q*(1 if g.i%2==0 else .85) for q in c[:3]],c[3]))
        if top: s.q([(x1,y1,z0),(x1,y1,z1),(x0,y1,z1),(x0,y1,z0)],uv,c)
        if bot: s.q([(x1,y0,z0),(x1,y0,z1),(x0,y0,z1),(x0,y0,z0)][::-1],uv,(*[q*.6 for q in c[:3]],c[3]))
    def panel(s,x0,x1,y0,y1,z,uv,c=W,k=0,back=None,dim=0):
        """faces -Z; optional plain back"""
        s.q([(x1,y0,z),(x1,y1,z),(x0,y1,z),(x0,y0,z)],uv,c,k)
        if back: s.q([(x0,y0,z+.02),(x0,y1,z+.02),(x1,y1,z+.02),(x1,y0,z+.02)],PAINT,back)
    def pole(s,x,z,r0,r1,y0,y1,n=6,c=BLK,uv=PAINT,top=False): cyl(s,x,z,r0,r1,y0,y1,n,(0,0),uv,c,top)
    def tube(s,p,r,n,c,uv=PAINT):
        p=[np.array(q,float) for q in p]; R=[]
        for i in range(len(p)):
            t=p[min(i+1,len(p)-1)]-p[max(i-1,0)]; t/=np.linalg.norm(t); a=np.cross(t,(1,0,0) if abs(t[0])<.8 else (0,0,1)); a/=np.linalg.norm(a); e=np.cross(t,a); R.append([(p[i]+r*(np.cos(q)*a+np.sin(q)*e),np.cos(q)*a+np.sin(q)*e) for q in np.arange(n+1)/n*2*np.pi])
        for i in range(len(p)-1):
            for j in range(n):
                P=np.array([R[i][j][0],R[i+1][j][0],R[i+1][j+1][0],R[i][j+1][0]]); N=np.array([R[i][j][1],R[i+1][j][1],R[i+1][j+1][1],R[i][j+1][1]]); u=[uv(0,0),uv(0,1),uv(1,1),uv(1,0)]
                if np.dot(np.cross(P[2]-P[0],P[1]-P[0]),N.mean(0))<0: P=P[::-1]; N=N[::-1]
                s.poly(P,u,(0,0),c,nrm=N)
WARM=(1.,.80,.52,1)
def lamp(l,arms):
    b=S(); n=6 if not l else 3; H=8.6
    b.pole(0,0,.13,.075,0 if l else .9,H,n); 
    if not l: b.pole(0,0,.21,.17,0,.9,8,top=True)
    for s in arms:
        P=[(0,H-.5,0),(0,H+.05,s*.35),(0,H+.35,s*1.1),(0,H+.42,s*1.9)] if not l else [(0,H-.2,0),(0,H+.42,s*1.9)]; b.tube(P,.05,4 if not l else 3,BLK)
        z0,z1=sorted((s*1.75,s*2.65)); b.bx(-.17,.17,H+.36,H+.50,z0,z1,PAINT,BLK,bot=False); b.q([(.14,H+.35,z0+.08),(.14,H+.35,z1-.08),(-.14,H+.35,z1-.08),(-.14,H+.35,z0+.08)][::-1],WHITE,WARM,4)
        if not l: b.q([(.17,H+.36,z0),(.17,H+.36,z1),(-.17,H+.36,z1),(-.17,H+.36,z0)][::-1],PAINT,BLK)
    if not l: b.bx(-.09,.09,.35,.75,-.215,-.1,PAINT,GREY)
    return [("street",b)]
def head(b,x,y,z,l,d=-1):
    """three lamp heads with hoods, facing -Z"""
    b.bx(x-.18,x+.18,y,y+1.06,z,z+.2,PAINT,BLK,bot=True); b.panel(x-.29,x+.29,y-.1,y+1.16,z+.02,PAINT,(.09,.09,.10,1),0,(.09,.09,.10,1))
    for i,(k,c) in enumerate(((3,(.12,1.,.50,1)),(2,(1.,.66,.10,1)),(1,(1.,.13,.09,1)))):
        cy=y+.19+i*.34; b.panel(x-.145,x+.145,cy-.145,cy+.145,z-.012,LENS,c,k)
        if not l:
            t=cy+.155; b.q([(x+.15,t-.06,z-.22),(x+.10,t,z-.22),(x-.10,t,z-.22),(x-.15,t-.06,z-.22)][::1],PAINT,BLK); b.q([(x+.15,t-.02,z-.24),(x+.15,t,z),(x-.15,t,z),(x-.15,t-.02,z-.24)],PAINT,BLK); b.q([(x-.15,t-.03,z-.24),(x-.15,t-.01,z),(x+.15,t-.01,z),(x+.15,t-.03,z-.24)],PAINT,BLK)
def ped(b,z=-.12):
    b.bx(.14,.42,2.3,2.95,z,z+.18,PAINT,BLK)
    for i,(k,c) in enumerate(((3,(.12,1.,.50,1)),(1,(1.,.13,.09,1)))): b.q([(.425,2.36+.3*i,z+.02),(.425,2.62+.3*i,z+.02),(.425,2.62+.3*i,z+.17),(.425,2.36+.3*i,z+.17)][::-1],LENS,c,k)
def tl_pole(l): b=S(); b.pole(0,.12,.075,.06,0,3.7,6 if not l else 3); head(b,0,2.5,-.08,l); (b.pole(0,.12,.13,.13,0,.35,6,top=True),ped(b)) if not l else 0; return [("street",b)]
def tl_mast(l):
    b=S(); b.pole(0,0,.15,.10,0,6.4,6 if not l else 3); b.tube([(0,5.7,0),(1.6,6.05,0),(6.2,6.2,0)] if not l else [(0,5.7,0),(6.2,6.2,0)],.06,4 if not l else 3,BLK); head(b,5.6,5.15,-.12,l); 
    if not l: head(b,3.0,5.05,-.12,1); head(b,0,2.6,-.33,l); b.pole(0,0,.24,.2,0,.5,6,top=True); b.panel(.5,2.3,5.98,6.34,-.10,PL[0],W,0,GREY)
    return [("street",b)]
def sign(key,shape,h=2.3,s=.42):
    def f(l):
        b=S(); b.pole(0,.05,.035,.035,0,h+s*1.9,5 if not l else 3,GREY,GALV); uv=SG[key]; y=h+s; 
        if shape: p=[(np.cos(a)*s,y+np.sin(a)*s) for a in (np.arange(shape)+.5)/shape*2*np.pi]
        else: p=[(s,y-s),(s,y+s),(-s,y+s),(-s,y-s)]
        p=np.array(p); 
        if shape: p=p if np.cross(np.append(p[1]-p[0],0),np.append(p[2]-p[1],0))[2]>0 else p[::-1]
        F=[(x,yy,0) for x,yy in p]; nn=np.cross(np.array(F[2])-F[0],np.array(F[1])-F[0]); F=F if nn[2]<0 else F[::-1]; b.poly(F,[uv(.5-x/s*.5*.985,.5+(yy-y)/s*.5*.985) for x,yy,_ in F],(0,0),W); b.poly([(x,yy,.015) for x,yy,_ in F][::-1],[GALV(.5,.5)]*len(F),(0,0),GREY); return [("street",b)]
    return f
def sign_street(l):
    b=S(); b.pole(0,0,.045,.045,0,3.1,6 if not l else 3,DGREEN); b.panel(-.75,.75,2.72,3.02,-.05,PL[0],W,0,(.07,.29,.23,1))
    r=.05; b.q([(r,2.38,-.75),(r,2.68,-.75),(r,2.68,.75),(r,2.38,.75)][::-1],PL[1]); b.q([(-r,2.38,-.75),(-r,2.68,-.75),(-r,2.68,.75),(-r,2.38,.75)],PL[1]); return [("street",b)]
def sign_direction(l):
    b=S(); [b.pole(x,.1,.07,.07,0,4.6,6 if not l else 3,GREY,GALV) for x in (-1.4,1.4)]; b.panel(-2.1,2.1,2.75,4.42,0,DIR,W,5,GREY); return [("street",b)]
def bench(l):
    b=S(); w=(1.05,.95,.85,1)
    if l: b.bx(-.9,.9,.40,.47,-.25,.22,WOOD,w,True); b.q([(.9,.5,.24),(.9,.9,.33),(-.9,.9,.33),(-.9,.5,.24)],WOOD,w); b.q([(-.9,.5,.25),(-.9,.9,.34),(.9,.9,.34),(.9,.5,.25)],WOOD,w); return [("street",b)]
    for i in range(3): b.bx(-.9,.9,.41,.46,-.26+i*.165,-.12+i*.165,WOOD,w,True)
    for i in range(2): b.bx(-.9,.9,.58+i*.19,.72+i*.19,.24+i*.05,.28+i*.05,WOOD,w,True)
    for x in (-.7,.7): b.bx(x-.03,x+.03,0,.41,-.24,-.18,PAINT,BLK); b.bx(x-.03,x+.03,0,.88,.28,.33,PAINT,BLK); b.bx(x-.03,x+.03,.36,.41,-.24,.28,PAINT,BLK); b.bx(x-.03,x+.03,.62,.66,-.26,.28,PAINT,BLK,True)
    return [("street",b)]
def planter(big):
    def f(l):
        b=S(); c=S(); r=np.random.RandomState(3 if big else 5)
        if big: b.bx(-.75,.75,0,.09,-.75,.75,CONC,(.9,.9,.9,1)); b.q([(.6,.10,-.6),(.6,.10,.6),(-.6,.10,.6),(-.6,.10,-.6)],SOIL); H,R,y0=5.0,1.75,.09
        else: b.bx(-.6,.6,0,.62,-.6,.6,CONC,(1.0,.98,.94,1),top=False); b.q([(.6,.6,-.6),(.6,.6,.6),(-.6,.6,.6),(-.6,.6,-.6)],SOIL); H,R,y0=1.75,.95,.6
        tr=(1,.95,.9,1); n=5 if not l else 3
        if big:
            b.pole(0,0,.12,.09,y0,H-1.6,n,tr,BARK)
            if not l: [b.tube([(0,H-1.9,0),(np.cos(a)*.95,H-.4,np.sin(a)*.95)],.045,3,tr,BARK) for a in (.4,2.5,4.6)]
        m=(9 if big else 5) if not l else 3
        for i in range(m):
            a=i*2.4+r.rand(); y=(r.uniform(-.55,.6) if i else 0)*R; q=R*(.42 if not l else .12)*(1 if i else 0); C=np.array((np.cos(a)*q,H+y,np.sin(a)*q)); sz=R*(r.uniform(.72,.9) if not l else 1.15); th=a+r.uniform(-.6,.6) if not l else i*1.05
            u=np.array((np.cos(th),0,np.sin(th)))*sz; v=np.array((-np.sin(th)*r.uniform(-.35,.35),1.,np.cos(th)*r.uniform(-.35,.35)))*sz*.92; p=[C-u-v,C-u+v,C+u+v,C+u-v]; k=i%2; uv=[(k*.5+.01,.49),(k*.5+.01,.01),(k*.5+.49,.01),(k*.5+.49,.49)]
            N=[]; 
            for w in p: d=w-np.array((0,H-.5*R,0)); N.append(d/np.linalg.norm(d))
            s=.8+.25*(i/m); c.poly(p,uv,(0,0),np.array([(s*.62,s*.62,s*.66,1),(s,s,s,1),(s,s,s,1),(s*.62,s*.62,s*.66,1)]),nrm=np.array(N))
        return [("street",b),("cutout",c)]
    return f
def bollard(l): b=S(); b.pole(0,0,.09,.08,0,.92,8 if not l else 4,BLK,top=True); (b.pole(0,0,.10,.10,.70,.80,8,(.9,.9,.88,1),PLAST),b.pole(0,0,.115,.115,0,.10,8,BLK,top=True)) if not l else 0; return [("street",b)]
def bin_(l):
    b=S()
    if l: b.pole(0,0,.29,.29,0,1.05,5,DGREEN,top=True); return [("street",b)]
    b.pole(0,0,.27,.29,.05,.80,10,DGREEN); b.pole(0,0,.30,.30,.78,.84,10,(.55,.56,.57,1),top=True); [b.pole(x,0,.02,.02,.84,1.02,3,BLK) for x in (-.25,.25)]; b.pole(0,0,.32,.20,1.02,1.12,10,DGREEN,top=True); b.panel(-.10,.10,.4,.6,-.292,WHITE,(.75,.8,.78,1)); return [("street",b)]
def bus_stop(l):
    b=S(); W2=2.1; g=(.40,.48,.50,1)
    b.bx(-W2-.1,W2+.1,2.42,2.56,-.95,.6,PAINT,BLK,True)
    for x in (-W2,-.7,.7,W2): b.bx(x-.035,x+.035,0,2.42,.42,.49,PAINT,BLK,top=False,back=not l)
    for i in range(3): x0=-W2+.04+i*1.4; b.panel(x0,x0+1.32,.35,2.2,.46,GALV,g,0,g)
    b.bx(W2-.06,W2+.12,.25,2.25,-.75,.42,PAINT,BLK,True)
    for x,s in ((W2-.07,1),(W2+.13,0)): p=[(x,.35,-.68),(x,2.15,-.68),(x,2.15,.36),(x,.35,.36)]; uv=uvr(278,262,234,250); b.q(p if s else p[::-1],uv,W,5)
    b.bx(-1.6,1.2,.44,.50,.05,.36,WOOD,W,True); b.q([(1.6,2.41,-.5),(1.6,2.41,-.38),(-1.6,2.41,-.38),(-1.6,2.41,-.5)][::-1],WHITE,(1,.97,.90,1),4)
    if not l:
        [b.bx(x-.03,x+.03,0,.44,.18,.24,PAINT,BLK,top=False) for x in (-1.3,.9)]; b.panel(-W2-.1,W2+.1,2.44,2.54,-.955,WHITE,(.12,.45,.80,1),5); b.pole(-2.6,-.7,.04,.04,0,2.9,6,GREY,GALV); b.panel(-2.85,-2.35,2.35,2.88,-.75,SG["ahead"],W,0,GREY); b.panel(-2.8,-2.4,1.2,1.8,-.75,WHITE,(.86,.88,.86,1),0,GREY)
    return [("street",b)]
def billboard(k,roof=False):
    def f(l):
        b=S(); y=4.6 if not roof else 1.6; w=5.; h=5.
        if roof: [b.bx(x-.09,x+.09,0,y+h*.8,.2,.38,PAINT,BLK) for x in (-3.6,0,3.6)]; [b.tube([(x,0,2.4),(x,y+h*.6,.35)],.06,3,BLK) for x in (-3.6,0,3.6)] if not l else 0
        else: b.pole(0,.35,.32,.28,0,y+.6,8 if not l else 4,GREY,GALV)
        b.bx(-w-.15,w+.15,y-.15,y+h+.15,.02,.4,PAINT,BLK,True); b.panel(-w,w,y,y+h,0,BB[k],W,5)
        if not l:
            b.bx(-w,w,y-.45,y-.38,-1.1,.0,GALV,GREY,True)
            for x in (-3.4,0,3.4): b.tube([(x,y-.4,-.1),(x,y-.35,-1.15)],.03,3,BLK); b.bx(x-.3,x+.3,y-.38,y-.26,-1.3,-1.08,PAINT,BLK)
        return [("street",b)]
    return f
def blade(k):
    def f(l):
        b=S(); w,h=1.15,4.6; z0=-.25-w; t=.13                                             # hangs out from the wall at z = 0 towards -Z; read from both sides
        for g in walls(b,rect(2*t,w,0,(z0-.25)/2)):
            if g.i%2: b.q([g.P(0,0),g.P(0,h),g.P(g.w,h),g.P(g.w,0)],BLADE[k],W,6)
            else: b.q([g.P(0,0),g.P(0,h),g.P(g.w,h),g.P(g.w,0)],PAINT,BLK)
        b.q([(t,0,z0),(t,0,-.25),(-t,0,-.25),(-t,0,z0)][::-1],PAINT,BLK); b.q([(t,h,z0),(t,h,-.25),(-t,h,-.25),(-t,h,z0)],PAINT,BLK)
        if not l: [b.bx(-.04,.04,y,y+.08,-.26,.02,PAINT,BLK,True) for y in (.6,h-.7)]
        return [("street",b)]
    return f
def neon_board(k):
    """flat neon panel above a door, cropped from the vertical blades' colours"""
    def f(l): b=S(); b.bx(-1.6,1.6,0,1.6,-.16,0,PAINT,BLK,True); b.panel(-1.55,1.55,.05,1.55,-.165,BB[k],W,6); return [("street",b)]
    return f
def barrier_steel(l):
    b=S(); L=2.
    prof=[(.42,-.02),(.50,-.10),(.58,-.03),(.66,-.10),(.74,-.02)] if not l else [(.42,-.05),(.74,-.05)]
    for (y0,z0),(y1,z1) in zip(prof,prof[1:]): b.q([(L,y0,z0),(L,y1,z1),(-L,y1,z1),(-L,y0,z0)],GALV,(1.1,1.12,1.15,1)); b.q([(-L,y0,z0+.01),(-L,y1,z1+.01),(L,y1,z1+.01),(L,y0,z0+.01)],GALV,GREY)
    for x in (-1.,1.): b.bx(x-.05,x+.05,0,.72,.0,.12,GALV,GREY); b.panel(x-.05,x+.05,.55,.63,-.115,WHITE,(1.,.45,.1,1),0) if not l else 0
    return [("street",b)]
def barrier_conc(l):
    b=S(); L=1.5; P=[(-.30,0),(-.30,.09),(-.13,.33),(-.08,.86),(.08,.86),(.13,.33),(.30,.09),(.30,0)]
    if l: P=[(-.30,0),(-.10,.86),(.10,.86),(.30,0)]
    for i in range(len(P)-1): (z0,y0),(z1,y1)=P[i],P[i+1]; b.q([(L,y0,z0),(L,y1,z1),(-L,y1,z1),(-L,y0,z0)],CONC,(1.05,1.04,1.0,1))
    for x in (-L,L): b.poly([(x,y,z) for z,y in (P if x<0 else P[::-1])][::-1],[CONC(z+.5,y) for z,y in (P if x<0 else P[::-1])][::-1],(0,0),(.85,.84,.8,1))
    a,z=(.128,.103) if not l else (.212,.152); b.q([(L-.1,.40,-a),(L-.1,.66,-z),(-L+.1,.66,-z),(-L+.1,.40,-a)],HAZ)
    return [("street",b)]
def fence_rail(l):
    b=S(); L=1.5
    if l:
        for y in (.12,.52,.95): b.bx(-L,L,y,y+.06,-.02,.02,PAINT,DGREEN,True)
        return [("street",b)]
    for y in (.14,.93): b.bx(-L,L,y,y+.045,-.02,.02,PAINT,DGREEN,True)
    for i in range(13): x=-L+.125+i*.23; b.pole(x,0,.013,.013,.18,.93,3,DGREEN)
    for x in (-L,L-.06): b.bx(x,x+.06,0,1.06,-.03,.03,PAINT,DGREEN)
    return [("street",b)]
def fence_mesh(l):
    b=S(); c=B(); L=1.5; H=2.1; c.poly([(L,.05,0),(L,H,0),(-L,H,0),(-L,.05,0)],[(.25,.70),(.25,.62),(.25,.62),(.25,.70)],(0,0),W) if 0 else None
    n=3
    for i in range(n): x1=L-i*2*L/n; x0=x1-2*L/n; c.poly([(x1,.05,0),(x1,1.05,0),(x0,1.05,0),(x0,.05,0)],[(0,1),(0,.5),(.5,.5),(.5,1)],(0,0),W); c.poly([(x1,1.05,0),(x1,H,0),(x0,H,0),(x0,1.05,0)],[(0,1),(0,.5),(.5,.5),(.5,1)],(0,0),W)
    b.pole(-L,0,.035,.035,0,H+.05,5 if not l else 3,GREY,GALV,True); b.tube([(-L,H,0),(L,H,0)],.022,4 if not l else 3,GREY,GALV); return [("street",b),("cutout",c)]
def cabinet(l): b=S(); b.bx(-.55,.55,0,.12,-.2,.2,CONC); b.bx(-.5,.5,.12,1.3,-.18,.18,PAINT,(.42,.50,.46,1)); b.bx(-.53,.53,1.3,1.36,-.21,.21,PAINT,(.36,.43,.40,1),True) if not l else 0; return [("street",b)]
def hydrant(l):
    b=S(); c=(.95,.24,.12,1); n=8 if not l else 4; b.pole(0,0,.12,.11,0,.52,n,c,top=l==1)
    if not l: b.pole(0,0,.17,.17,0,.05,8,c,top=True); b.pole(0,0,.14,.14,.52,.56,8,c,top=True); b.pole(0,0,.11,.03,.56,.68,8,c,top=True); b.tube([(-.2,.38,0),(.2,.38,0)],.05,6,c); b.tube([(0,.36,0),(0,.36,-.19)],.065,6,c)
    return [("street",b)]
def subway(l):
    """entrance to an underpass: railings, lit globe posts and a sign"""
    b=S(); [b.bx(x-.12,x+.12,0,1.05,-1.6,1.6,CONC,(.75,.74,.72,1)) for x in (-1.3,1.3)]; b.bx(-1.42,1.42,0,1.05,1.48,1.72,CONC,(.75,.74,.72,1)); b.q([(1.18,.02,-1.6),(1.18,.02,1.5),(-1.18,.02,1.5),(-1.18,.02,-1.6)],WHITE,(.03,.03,.03,1))
    for x in (-1.3,1.3): b.pole(x,-1.5,.05,.05,1.05,2.7,6 if not l else 3,DGREEN); b.pole(x,-1.5,.16,.16,2.7,3.0,8 if not l else 4,(.7,.95,.8,1),WHITE,True); 
    b.bx(-1.3,1.3,2.25,2.6,-1.53,-1.47,PAINT,BLK,True); b.panel(-1.2,1.2,2.28,2.57,-1.54,WHITE,(.10,.38,.24,1),5); return [("street",b)]
def halo(l): b=S(); b.panel(-.5,.5,-.5,.5,0,lambda u,v:(u,v)); return [("halo",b)]
C=lambda r,h,y=0,x=0,z=0:dict(type="cylinder",pos=[x,y+h/2,z],radius=r,height=h)
X=lambda w,h,d,x=0,y=0,z=0:dict(type="box",pos=[x,y+h/2,z],size=[w,h,d])
LP=lambda *z:[dict(pos=[0,8.9,q],color=[1.0,.80,.52],range=16.0) for q in z]
# name: (fn, category, colliders, extra)
STREET={"lamp_single":(lambda l:lamp(l,(-1,)),"lamp",[C(.18,8.6)],dict(lights=LP(-2.2),spacing=28)),"lamp_double":(lambda l:lamp(l,(-1,1)),"lamp",[C(.18,8.6)],dict(lights=LP(-2.2,2.2),spacing=28)),
 "traffic_light_pole":(tl_pole,"traffic_light",[C(.12,3.7,z=.12)],{}),"traffic_light_mast":(tl_mast,"traffic_light",[C(.2,6.4)],dict(note="arm reaches 6.2 m towards +X, 5.0 m clear below")),
 "sign_speed_50":(sign("speed",16),"road_sign",[C(.06,3.)],{}),"sign_stop":(sign("stop",8),"road_sign",[C(.06,3.)],{}),"sign_no_entry":(sign("noentry",16),"road_sign",[C(.06,3.)],{}),"sign_priority":(sign("priority",4,s=.5),"road_sign",[C(.06,3.)],{}),
 "sign_crossing":(sign("crossing",0,s=.36),"road_sign",[C(.06,3.)],{}),"sign_parking":(sign("parking",0,s=.32),"road_sign",[C(.06,3.)],{}),"sign_ahead":(sign("ahead",0,s=.34),"road_sign",[C(.06,3.)],{}),"sign_chevron":(sign("chevron",0,h=.9,s=.5),"road_sign",[C(.06,2.)],{}),
 "sign_street_name":(sign_street,"road_sign",[C(.06,3.1)],{}),"sign_direction":(sign_direction,"road_sign",[C(.09,4.6,x=-1.4,z=.1),C(.09,4.6,x=1.4,z=.1)],{}),
 "bench":(bench,"furniture",[X(1.8,.9,.6)],{}),"tree_planter":(planter(True),"tree",[C(.16,3.4)],{}),"shrub_planter":(planter(False),"tree",[X(1.2,.65,1.2)],{}),"bollard":(bollard,"furniture",[C(.1,.92)],{}),"bin":(bin_,"furniture",[C(.3,1.1)],{}),
 "bus_stop":(bus_stop,"bus_stop",[X(4.3,2.5,.12,z=.46),X(.2,2.3,1.2,x=2.13,z=-.16),X(2.8,.5,.35,x=-.2,z=.2)],{}),"billboard_a":(billboard(0),"billboard",[C(.34,4.6,z=.35)],{}),"billboard_b":(billboard(1),"billboard",[C(.34,4.6,z=.35)],{}),
 "roof_billboard_a":(billboard(2,True),"roof",[],{}),"roof_billboard_b":(billboard(3,True),"roof",[],{}),
 "neon_hotel":(blade(0),"wall_sign",[],dict(mount="wall at z = 0, bottom at y = 0; hang 4 to 8 m up")),"neon_bar":(blade(1),"wall_sign",[],dict(mount="wall")),"neon_cinema":(blade(2),"wall_sign",[],dict(mount="wall")),"neon_karaoke":(blade(3),"wall_sign",[],dict(mount="wall")),"neon_board":(neon_board(3),"wall_sign",[],dict(mount="wall")),
 "barrier_steel":(barrier_steel,"barrier",[X(4,.8,.24)],dict(length=4.)),"barrier_concrete":(barrier_conc,"barrier",[X(3,.86,.5)],dict(length=3.)),"fence_rail":(fence_rail,"fence",[X(3,1.05,.08)],dict(length=3.)),"fence_mesh":(fence_mesh,"fence",[X(3,2.1,.08)],dict(length=3.)),
 "lamp_halo":(halo,"effect",[],dict(note="one at each entry of lights[]; instance colour = light colour")),"cabinet":(cabinet,"furniture",[X(1.1,1.36,.42)],{}),"hydrant":(hydrant,"furniture",[C(.17,.68)],{}),"underpass":(subway,"furniture",[X(.24,1.05,3.2,x=-1.3),X(.24,1.05,3.2,x=1.3),X(2.8,1.05,.24,z=1.6)],{})}
