"""Props: fn(b, lod), two versions at most. Sections run along X and tile end to end."""
from nlib import *
GR=(.95,.90,.84,1)
def wall_stone(b,l):   # 4 m
    if l: b.f([V(2,-.3,-.34),V(2,1.12,-.2),V(-2,1.12,-.2),V(-2,-.3,-.34)],DRY); b.f([V(-2,-.3,.34),V(-2,1.12,.2),V(2,1.12,.2),V(2,-.3,.34)],DRY); b.f([V(-2,1.12,-.2),V(-2,1.12,.2),V(2,1.12,.2),V(2,1.12,-.2)],DRY,(1.1,1.1,1.05,1),out=UP); return
    r=np.random.RandomState(3); n=5; xs=np.linspace(-2,2,n+1); dz=np.r_[0,r.uniform(-.05,.05,n-1),0]; H=np.r_[1.,r.uniform(.95,1.05,n-1),1.]
    for s in (-1,1):
        for i in range(n): b.f([V(xs[i],-.3,s*.36+dz[i]),V(xs[i],H[i],s*.21+dz[i]),V(xs[i+1],H[i+1],s*.21+dz[i+1]),V(xs[i+1],-.3,s*.36+dz[i+1])],DRY,[(.68,.68,.66,1),(1,1,1,1),(1,1,1,1),(.68,.68,.66,1)],out=(0,0,s))
    x=-2.
    while x<1.98:          # upright coping stones
        w=min(r.uniform(.22,.40),2.-x); w=2.-x if 2.-x-w<.15 else w; h=r.uniform(.20,.32); t=r.uniform(-.05,.05); k=r.uniform(.85,1.15); z=float(np.interp(x,xs,dz)); a,c=x+.015,x+w-.015; e=r.uniform(.15,.22)
        P=[V(a,.95,z-e),V(a+t,.95+h,z-e*.5),V(a+t,.95+h,z+e*.5),V(a,.95,z+e)]; Q=[p+V(c-a,0,0) for p in P]; C=(k,k,k*.97,1)
        b.f([Q[0],Q[1],P[1],P[0]],DRY,C,out=(0,0,-1)); b.f([P[3],P[2],Q[2],Q[3]],DRY,C,out=(0,0,1)); b.f([P[1],P[2],Q[2],Q[1]],DRY,mul(C,1.1),out=UP); b.f(P,DRY,mul(C,.34),out=(-1,0,0)); b.f(Q,DRY,mul(C,.34),out=(1,0,0)); x+=w
    for s in (-1,1): b.f([V(s*1.99,-.3,-.36),V(s*1.99,1.,-.21),V(s*1.99,1.,.21),V(s*1.99,-.3,.36)],DRY,(.42,.42,.40,1),out=(s,0,0))      # dark: where two pieces meet at an angle this shows as a joint
def fence(b,l):        # 3 m, posts at -1.5 and 0
    r=np.random.RandomState(1)
    for x in (-1.5,0.): b.box(x-.07,x+.07,-.4,1.22,-.07,.07,BEAM,GR,rot=True) if not l else b.box(x-.07,x+.07,-.4,1.22,-.07,.07,BEAM,GR,rot=True,skip="btlr")
    for y in (.35,.72,1.08):
        for x0,x1 in ((-1.5,0.),(0.,1.5)) if not l else ((-1.5,1.5),):
            a=0 if l else r.uniform(-.02,.02); b.beam((x0,y+(a if x0 else 0),-.09),(x1,y+(a if x1<1 else 0),-.09),.045,.13,c=mul(GR,1.08 if l else r.uniform(.95,1.2)),caps=False)
def fence_post(b,l): b.box(-.07,.07,-.4,1.22,-.07,.07,BEAM,GR,rot=True)
def gate(b,l):         # 3.6 m opening
    for x in (-1.95,1.95): b.box(x-.12,x+.12,-.4,1.45,-.12,.12,BEAM,GR,rot=True)
    c=(1.25,1.2,1.1,1)
    for y in (.25,.48,.71,.94,1.18): b.beam((-1.78,y,0),(1.78,y,0),.04,.09,c=c,caps=False)
    for x in (-1.75,1.75): b.beam((x,.18,0),(x,1.25,0),.06,.10,c=c)
    if not l: b.beam((-1.7,.25,-.04),(.1,1.18,-.04),.03,.08,c=c,caps=False); b.beam((1.7,.25,-.04),(.1,1.18,-.04),.03,.08,c=c,caps=False); b.box(1.6,1.85,.95,1.02,-.08,-.04,PAINT,(.2,.2,.2,1),skip="")
def bale(b,l):         # round bale lying on its side, axis along X
    n=14 if not l else 7; R=.72; W=.62; a=np.arange(n+1)/n*2*np.pi
    P=lambda x,r,j:V(x,R-.05+r*np.cos(a[j]),r*np.sin(a[j]))
    for i in range(n):
        nn=[nz((0,np.cos(a[j]),np.sin(a[j]))) for j in (i,i,i+1,i+1)]; b.f([P(-W,R,i),P(W,R,i),P(W,R,i+1),P(-W,R,i+1)],STRAW,(1.,.97,.9,1),uv=[(-.4,i/n*3),(.4,i/n*3),(.4,(i+1)/n*3),(-.4,(i+1)/n*3)],nrm=np.array(nn),out=nn[0]+nn[2])
        for s in (-1,1): b.f([V(s*W*1.02,R-.05,0),P(s*W,R,i),P(s*W,R,i+1)],STRAW,[(.70,.64,.55,1),(1.05,1.,.9,1),(1.05,1.,.9,1)],uv=[(i/n*4,.0),(i/n*4,.45),((i+1)/n*4,.45)],out=(s,0,0))
def haystack(b,l):
    n=10 if not l else 6; pr=[(1.5,-.2),(1.72,.7),(1.6,1.6),(1.05,2.5),(.35,3.05),(0,3.2)] if not l else [(1.55,-.2),(1.7,1.2),(.9,2.6),(0,3.15)]
    for i in range(len(pr)-1): k=.72+.36*i/(len(pr)-2); b.cyl(0,0,pr[i][0],pr[i+1][0],pr[i][1],pr[i+1][1],n,STRAW,(k,k*.97,k*.92,1),top=False,c1=(k+.08,k+.05,k,1))
    if not l: b.beam((0,3.,0),(.05,3.75,0),.07,.07,c=GR)
def signpost(b,l,arms=((0,1,.25),(1,-1,-.15))):
    b.box(-.07,.07,-.4,3.0,-.07,.07,PAINT,(.94,.94,.92,1),rot=True); b.cyl(0,0,.11,0,3.0,3.16,4,PAINT,(.2,.2,.2,1),top=False,ph=.785) if not l else 0
    for i,(k,s,a) in enumerate(arms):
        y=2.62-i*.38; d=V(s*np.cos(a),0,np.sin(a)); n=V(-np.sin(a)*s,0,np.cos(a))*s; U=SG["arm"][k]
        for q in (-1,1):
            o=n*q*.03; A=d*.06+o; E=d*1.35+o; p=[A+UP*(y-.15),A+UP*(y+.15),E+UP*(y+.15),E+UP*(y-.15)]; r=nz(np.cross(UP,o)); lr=(E-A)@r>0   # text reads left to right from both sides
            u=U if lr else [U[3],U[2],U[1],U[0]]; b.f(p,SIGN,uv=u,out=o)
        if not l: b.f([d*.06+UP*(y+.15)-n*.03,d*.06+UP*(y+.15)+n*.03,d*1.35+UP*(y+.15)+n*.03,d*1.35+UP*(y+.15)-n*.03],PAINT,(.3,.3,.3,1),out=UP)
def signpost_snow(b,l): signpost(b,l,((2,1,.1),)); b.f([V(-.14,3.0,-.14),V(-.14,3.0,.14),V(.14,3.0,.14),V(.14,3.0,-.14)],SNOW,out=UP); (b.cyl(0,0,.17,.05,2.98,3.2,6,SNOW),b.box(.1,1.36,2.77,2.86,-.02,.16,SNOW)) if not l else 0
def signpost_beach(b,l): signpost(b,l,((3,1,.15),(3,-1,-.2)))
def snow_pole(b,l):
    c=((.86,.16,.10,1),(.95,.95,.93,1))
    for i in range(6 if not l else 3): h=2.4/(6 if not l else 3); b.cyl(0,0,.04,.04,(-.3 if not i else i*h),(i+1)*h,5 if not l else 3,PAINT,c[i%2] if not l else ((.90,.45,.40,1) if i<2 else c[0]),top=i==(5 if not l else 2))
    if not l: b.box(-.045,.045,1.85,2.0,-.05,-.035,PAINT,(1.3,1.25,1.1,1))
def snowbank(b,l):     # 4 m along x; the road side is -Z and steeper
    nx,pr=(7,[(-.95,-.15),(-.72,.42),(-.35,.78),(.1,.86),(.65,.52),(1.5,-.15)]) if not l else (2,[(-.95,-.15),(-.5,.70),(.1,.85),(1.5,-.15)]); r=np.random.RandomState(6); xs=np.linspace(-2,2,nx+1); pr=np.array(pr); G=np.zeros((nx+1,len(pr),3))
    for i,x in enumerate(xs):
        e=0 if i in (0,nx) else 1; G[i,:,0]=x+e*r.uniform(-.1,.1); G[i,:,2]=pr[:,0]+e*r.uniform(-.14,.14,len(pr)); G[i,:,1]=pr[:,1]*(1+e*r.uniform(-.24,.28))
        if e: G[i,1:-1,1]+=r.uniform(-.08,.10,len(pr)-2)
    N_=np.zeros_like(G); ext=lambda i,j:G[min(max(i,0),nx),min(max(j,0),len(pr)-1)]
    for i in range(nx+1):
        for j in range(len(pr)): u=ext(i+1,j)-ext(i-1,j); v=ext(i,j+1)-ext(i,j-1); u=V(1,0,0) if i in (0,nx) else u; n=nz(np.cross(v,u)); N_[i,j]=n if n[1]>0 else -n
    for i in range(nx):
        for j in range(len(pr)-1): I=((i,j),(i,j+1),(i+1,j+1),(i+1,j)); L=np.r_[0,np.cumsum(np.hypot(*np.diff(pr,axis=0).T))]/3.6; b.f([G[q] for q in I],SNOW,[mul(W1,.80 if q[1]==0 else (.93 if q[1]==1 else 1.)) for q in I],uv=[(G[q][0]/4.,L[q[1]]) for q in I],nrm=np.array([N_[q] for q in I]),out=N_[i,j]+N_[i+1,j+1])
def snowbank_end(b,l,sd=1):   # 2 m, joins a section at x = 0 and runs out towards x = 2 * sd
    pr=np.array([(-.95,-.15),(-.72,.42),(-.35,.78),(.1,.86),(.65,.52),(1.5,-.15)] if not l else [(-.95,-.15),(-.5,.70),(.1,.85),(1.5,-.15)]); T=((0,1.),(.7,.86),(1.4,.45),(2.,0.)) if not l else ((0,1.),(2.,0.)); G=np.array([[(sd*x,-.15+(y+.15)*k,.1+(z-.1)*(.35+.65*k)) for z,y in pr] for x,k in T])
    for i in range(len(T)-1):
        for j in range(len(pr)-1):
            I=((i,j),(i,j+1),(i+1,j+1),(i+1,j)); n=lambda q:nz(V(sd*(.35 if q[0] else 0),.8,(pr[q[1]][0]-.1)*.9)); b.f([G[q] for q in I],SNOW,[mul(W1,.80 if q[1]==0 else (.93 if q[1]==1 else 1.)) for q in I],uv=[(G[q][0]/4.,j*.12+(q[1]-j)*.12) for q in I],nrm=np.array([n(q) for q in I]),out=n(I[0])+n(I[2]))
def snowbank_end_l(b,l): snowbank_end(b,l,-1)
def lifebuoy(b,l):
    b.box(-.06,.06,-.4,1.95,-.06,.06,BEAM,GR,rot=True); b.box(-.45,.45,.75,1.72,-.10,-.06,BOARD,(.95,.95,.93,1),skip="" if not l else "tblr"); b.f([V(.44,1.72,-.09),V(.44,1.92,-.09),V(-.44,1.92,-.09),V(-.44,1.72,-.09)],SIGN,uv=SG["buoy"],out=(0,0,-1)); n=12 if not l else 6; c=V(0,1.22,-.16); K=((.92,.30,.10,1),(.96,.95,.92,1))
    for i in range(n):
        a0,a1=i/n*2*np.pi,(i+1)/n*2*np.pi; P=lambda a,r,z:c+V(np.cos(a)*r,np.sin(a)*r,z); k=K[int(i/n*8)%2 if not l else 0]
        for r0,z0,r1,z1 in ((.38,.05,.29,-.05),(.29,-.05,.20,.05)): b.f([P(a0,r0,z0),P(a1,r0,z0),P(a1,r1,z1),P(a0,r1,z1)],PAINT,k,out=(0,0,-1),nrm=np.array([nz(V(np.cos(a)*(q-.29)*8,np.sin(a)*(q-.29)*8,-.8)) for a,q in ((a0,r0),(a1,r0),(a1,r1),(a0,r1))]))
def umbrella(b,l):
    n=8 if not l else 6; H=2.35; b.cyl(0,0,.03,.025,-.3,H+.1,4 if not l else 3,PAINT,(.90,.88,.84,1),top=False); a=-np.arange(n+1)/n*2*np.pi
    for i in range(n):
        p=[(0,H+.12,0)]+[(1.35*np.cos(a[j]),H-.42,1.35*np.sin(a[j])) for j in (i,i+1)]; m=[(p[0][k]+p[1][k]+p[2][k])/3+(.10 if k==1 else 0) for k in range(3)]; c,k=((1,1,1,1),1) if i%2 else ((.96,.95,.92,1),0); b.f(p,PAINT,c,k,out=UP); b.f(p,PAINT,mul(c,.62),k,out=-UP)
        if not l: q=[V(*p[1]),V(*p[1])-V(0,.13,0),V(*p[2])-V(0,.13,0),V(*p[2])]; o=V(np.cos((a[i]+a[i+1])/2),0,np.sin((a[i]+a[i+1])/2)); b.f(q,PAINT,mul(c,.95),k,out=o); b.f(q,PAINT,mul(c,.6),k,out=-o)
    if not l:   # two loungers
        for s in (-1,1): x=s*.95; b.box(x-.3,x+.3,.26,.32,-.9,.45,BOARD,(1.,.98,.92,1),skip=""); b.f([V(x-.3,.32,.45),V(x-.3,.80,1.0),V(x+.3,.80,1.0),V(x+.3,.32,.45)],BOARD,(1.,.98,.92,1),out=(0,1,-1)); b.f([V(x-.3,.32,.45),V(x-.3,.80,1.0),V(x+.3,.80,1.0),V(x+.3,.32,.45)],BOARD,(.7,.68,.62,1),out=(0,-1,1)); [b.box(x+q-.03,x+q+.03,-.1,.27,z-.03,z+.03,BOARD,(.85,.83,.78,1),skip="tb") for q in (-.24,.24) for z in (-.8,.4)]
def bridge_rail(b,l):  # 4 m
    c=(1.12,1.05,.96,1)
    for x in (-2.,0.) if not l else (-2.,): b.box(x-.10,x+.10,-.5,1.25,-.10,.10,BEAM,c,rot=True)
    b.beam((-2,1.18,-.0),(2,1.18,-.0),.20,.10,c=mul(c,1.15),caps=False); b.beam((-2,.32,0),(2,.32,0),.08,.14,c=c,caps=False)
    if not l:
        for s in (-1.,1.): b.beam((s-.9,.36,-.03),(s+.9,1.12,-.03),.06,.10,c=c,caps=False); b.beam((s-.9,1.12,.03),(s+.9,.36,.03),.06,.10,c=c,caps=False)
    else: b.beam((-2,.75,0),(2,.75,0),.06,.10,c=c,caps=False)
def bridge_post(b,l): b.box(-.10,.10,-.5,1.25,-.10,.10,BEAM,(1.12,1.05,.96,1),rot=True)
def lamp(b,l,snow=False):
    k=(.13,.15,.15,1); n=6 if not l else 3; b.cyl(0,0,.05,.045,-.3 if l else .5,3.2,n,PAINT,k,top=False)
    if not l: b.cyl(0,0,.13,.09,-.3,.5,8,PAINT,k); b.beam((-.28,2.9,0),(.28,2.9,0),.03,.03,PAINT,k); b.cyl(0,0,.12,.12,3.18,3.22,6,PAINT,k)
    lantern(b,0,3.25,0,1.5); (b.cyl(0,0,.27,.04,3.78,4.02,6 if not l else 4,SNOW) if snow else None)
def lamp_snow(b,l): lamp(b,l,True)
box=lambda w,h,d,y=0.:[dict(type="box",pos=[0,y+h/2,0],size=[w,h,d])]; cy=lambda r,h:[dict(type="cylinder",pos=[0,h/2,0],radius=r,height=h)]
L_=lambda y:dict(lights=[dict(pos=[0,y,0],range=11,color=[1.,.78,.50])])
PROPS=dict(   # fn, category, worlds, colliders, extra
 wall_stone=(wall_stone,"wall",["country"],box(4,1.25,.6),dict(section=4)),fence_wood=(fence,"fence",["country","snow"],box(3,1.2,.2),dict(section=3)),fence_post=(fence_post,"fence",["country","snow"],cy(.1,1.2),{}),gate=(gate,"fence",["country"],box(4.1,1.3,.2),dict(section=4)),
 bale=(bale,"farm",["country"],box(1.24,1.4,1.4),{}),haystack=(haystack,"farm",["country"],cy(1.6,3.),{}),signpost=(signpost,"sign",["country"],cy(.1,3.),{}),signpost_snow=(signpost_snow,"sign",["snow"],cy(.1,3.),{}),signpost_beach=(signpost_beach,"sign",["island"],cy(.1,3.),{}),
 snow_pole=(snow_pole,"road",["snow"],[],{}),snowbank=(snowbank,"road",["snow"],box(4,.7,1.3),dict(section=4)),snowbank_end_r=(snowbank_end,"road",["snow"],[],{}),snowbank_end_l=(snowbank_end_l,"road",["snow"],[],{}),lifebuoy=(lifebuoy,"beach",["island"],cy(.1,1.9),{}),umbrella=(umbrella,"beach",["island"],[],{}),
 bridge_rail=(bridge_rail,"road",["island","country","snow"],box(4,1.25,.2),dict(section=4)),bridge_post=(bridge_post,"road",["island","country","snow"],cy(.14,1.25),{}),lantern=(lamp,"light",["country","island"],cy(.1,3.8),L_(3.45)),lantern_snow=(lamp_snow,"light",["snow"],cy(.1,3.8),L_(3.45)))
