"""Buildings: fn(b, lod). lod 0 near, 1 mid, 2 far. Front -Z, origin at ground centre, walls go 0.6 m into the ground."""
from nlib import *
G=-.6
def body(b,l,x0,x1,z0,z1,h,rise,m,ax="x",c=W1,gm=None,gc=None):
    w=walls(b,x0,x1,z0,z1); [q.wall(0,G,q.w,h,m,c,l) for q in w]; 
    for q in ((w[1],w[3]) if ax=="x" else (w[0],w[2])): gable(q,h,rise,gm if gm is not None else m,gc or c)
    return w
def quoins(w,h,l,c=(1.12,1.1,1.05,1)):
    if l: return
    for i in range(int(h/.42)): a=.42 if i%2 else .26; [w.bx(x0,i*.42,x1,i*.42+.38,0,.03,RUBBLE,c) for x0,x1 in ((0,a),(w.w-a,w.w))]
STONE=(1.02,1.,.96,1)
def cottage_a(b,l):
    w=body(b,l,-4.6,4.6,-3.2,3.2,4.7,2.7,RUBBLE,c=STONE); roof(b,l,-4.6,4.6,-3.2,3.2,4.7,2.7,SLATE,ridge=(PAINT,(.42,.42,.44,1))); 
    for x in (1.6,7.6): w[0].win(x,.95,1.25,1.25,W_COT,l); w[2].win(x,.95,1.25,1.25,W_COT,l)
    for x in (1.6,4.6,7.6): w[0].win(x,3.25,1.05,1.05,W_COT,l)
    if l<2: w[1].win(3.2,3.3,.95,1.,W_COT,l); w[3].win(3.2,1.,1.1,1.2,W_COT,l); [w[2].win(x,3.25,1.05,1.05,W_COT,l) for x in (1.6,7.6)]
    w[0].door(4.6,1.05,2.15,DOOR,l,k=1)
    if not l:      # slate porch
        for s in (-1,1): b.beam((s*.85,0,-4.15),(s*.85,2.35,-4.15),.13,.13,c=(.9,.86,.78,1)); b.beam((s*.85,2.3,-4.2),(s*.85,2.3,-3.2),.12,.12)
        roof(b,1,-.95,.95,-4.25,-3.2,2.36,.75,SLATE,"z",.18,.10,.08); quoins(w[0],4.6,l)
    [chimney(b,l,x,0,6.4,8.6,RUBBLE,.95,.65,pots=2) for x in (-4.2,4.2)]
def cottage_b(b,l):
    w=body(b,l,-5.2,4.,-3.4,3.4,3.0,3.5,BRICK); roof(b,l,-5.2,4.,-3.4,3.4,3.0,3.5,TILE,ov=.45,ridge=(PAINT,(.66,.36,.25,1)))
    for x in (1.7,7.4): w[0].win(x,.9,1.7,1.4,W_BAY,l); w[2].win(x,1.,1.2,1.25,W_COT,l)
    w[0].door(4.6,1.05,2.15,DOOR,l,k=1); [w[i].win(3.4,3.6,1.05,1.15,W_COT,l) for i in ((1,3) if l<2 else ())]
    for x in (-3.2,1.9):     # dormers
        z=-2.75; c=(.96,.95,.9,1); d=Wall(b,(x+.75,z),(x-.75,z)); d.q(0,3.3,1.5,4.75,BOARD,c); d.win(.75,3.5,1.1,1.15,W_COT,l,None); b.f([d.P(0,4.75),d.P(.75,5.4),d.P(1.5,4.75)],BOARD,c,out=d.n)
        if l<2: 
            for s in (-1,1): b.f([V(x+s*.75,3.3,z),V(x+s*.75,4.75,z),V(x+s*.75,4.75,-1.3)],BOARD,mul(c,.8),out=(s,0,0)); b.f([V(x,5.5,z-.2),V(x,5.5,-.75),V(x+s*.98,4.62,-1.7),V(x+s*.98,4.62,z-.2)],TILE,W1,out=(s,1,0))
    lw=body(b,l,4.,6.6,-2.2,2.6,2.3,0.01,BRICK,c=(.95,.95,.95,1)); b.f([V(4.,3.5,-2.5),V(4.,3.5,2.9),V(6.95,2.2,2.9),V(6.95,2.2,-2.5)],TILE,out=(1,1,0)); [b.f([V(4,2.3,z),V(4,3.4,z),V(6.6,2.3,z)],BRICK,out=(0,0,z)) for z in (-2.2,2.6)]
    if l<2: lw[0].door(1.3,.95,2.05,PLANK,l)
    if not l: w[0].bx(3.7,2.45,5.5,2.55,0,.75,TILE,bot=True); lantern(b,.35,2.,-3.55)
    chimney(b,l,-4.7,.3,5.2,7.9,pots=2)
def cottage_c(b,l):
    c=(1.,.985,.95,1); w=body(b,l,-5.6,5.6,-3.,3.,2.75,3.4,WHITE,c=c); roof(b,l,-5.6,5.6,-3.,3.,2.75,3.4,THATCH,ov=.55,vg=.35,soft=.34,seed=2)
    for x in (1.7,4.0,9.1): w[0].win(x,.95,1.15,1.15,W_COT,l)
    if l<2: [w[2].win(x,.95,1.15,1.15,W_COT,l) for x in (2.2,8.6)]; [w[i].win(3.,3.3,.95,1.,W_COT,l) for i in (1,3)]
    w[0].door(6.5,1.05,2.1,DOOR,l,k=1)
    if not l:
        [q.bx(0,G,q.w,.45,0,.06,RUBBLE,(.7,.68,.66,1)) for q in w]; b.beam((-5.7,6.62,0),(5.7,6.62,0),.62,.26,THATCH,(.80,.78,.74,1)); w[0].bx(5.7,2.2,7.3,2.3,0,.6,BEAM,(.8,.7,.6,1),bot=True)
    chimney(b,l,3.4,0,5.4,7.7,WHITE,.9,.65,c,2)
def church(b,l):
    c=(1.04,1.03,1.,1); w=body(b,l,-4.4,4.4,-5.,11.,5.6,4.6,RUBBLE,"z",c); roof(b,l,-4.4,4.4,-5.,11.,5.6,4.6,SLATE,"z",.35,.25)
    for x in (2.6,5.8,9.,12.8): w[3].lancet(16-x,1.5,1.15,3.2,l); w[1].lancet(x,1.5,1.15,3.2,l)
    if l<2: w[2].lancet(4.4,1.8,2.2,4.6,l)
    t=walls(b,-2.7,2.7,-9.8,-4.6); [q.wall(0,G,q.w,14.,RUBBLE,c,l) for q in t]
    for q in t:
        if q is not t[2]: q.lancet(q.w/2,10.2,1.5,2.6,l)
        else: q.lancet(q.w/2,10.8,1.3,2.2,l)
    b.f([V(-2.7,14.,-9.8),V(-2.7,14.,-4.6),V(2.7,14.,-4.6),V(2.7,14.,-9.8)],SLATE,(.8,.8,.8,1),out=UP)
    if not l:
        for q in t: q.bx(-.1,9.3,q.w+.1,9.55,0,.12,RUBBLE,(1.1,1.08,1.02,1)); q.bx(-.14,13.5,q.w+.14,14.,0,.14,RUBBLE,(1.1,1.08,1.02,1),bot=True); [q.bx(a,14.,a+.85,14.8,-.28,.14,RUBBLE,c) for a in np.linspace(0,q.w-.85,4)]
        for x in (-4.4,4.4): [b.box(x-.45 if x<0 else x,x if x<0 else x+.45,G,3.9,z-.35,z+.35,RUBBLE,c) for z in (-1.0,2.4,6.2,10.4)]   # buttresses
        t[0].bx(1.35,2.9,4.05,3.15,0,.16,RUBBLE,(1.1,1.08,1.02,1)); t[0].lancet(2.7,5.4,1.1,2.4,l)
    t[0].door(2.7,2.,2.85,PLANK,l)
    b.cyl(0,-7.2,2.5,0,14.,22.5,8 if not l else 4,SLATE,(.92,.94,.98,1),top=False,ph=.785 if l else .3927)
    if not l: b.beam((0,22.3,-7.2),(0,24.1,-7.2),.10,.10,PAINT,(.75,.62,.28,1)); b.beam((-.45,23.5,-7.2),(.45,23.5,-7.2),.10,.10,PAINT,(.75,.62,.28,1))
def pub(b,l):
    w=walls(b,-7.,7.,-4.4,4.4); wc=(.99,.96,.88,1); tm=(.42,.35,.30,1)
    for q in w: q.wall(0,G,q.w,3.1,BRICK,W1,l)
    u=walls(b,-7.,7.,-4.7,4.4); [q.wall(0,3.1,q.w,5.9,WHITE,wc,l) for q in u]; gable(u[1],5.9,3.6,WHITE,wc); gable(u[3],5.9,3.6,WHITE,wc); roof(b,l,-7.,7.,-4.7,4.4,5.9,3.6,TILE,ov=.45,c=(.86,.84,.84,1),ridge=(PAINT,(.58,.33,.24,1)))
    for x in (1.9,4.6,9.4,12.1): w[0].win(x,.85,1.9,1.6,W_BAY,l)
    w[0].door(7.,1.25,2.3,DOOR,l,k=1)
    for x in (2.,5.2,8.8,12.): u[0].win(x,3.95,1.2,1.35,W_COT,l,None)
    if l<2: [u[i].win(4.5,4.,1.2,1.35,W_COT,l,None) for i in (1,3)]; [w[2].win(x,1.,1.4,1.3,W_BAY,l) for x in (2.5,11.)]; [w[i].win(4.4,1.,1.5,1.4,W_BAY,l) for i in (1,3)]
    b.f([u[0].P(4.2,2.72,.02),u[0].P(4.2,3.30,.02),u[0].P(9.8,3.30,.02),u[0].P(9.8,2.72,.02)],SIGN,W1,2 if 0 else 0,uv=SG["fascia"],out=(0,0,-1))
    if not l:
        for q in u:
            if q is u[2]: continue
            q.bx(0,3.34,q.w,3.54,0,.05,BEAM,tm); q.bx(0,5.68,q.w,5.9,0,.05,BEAM,tm)
            for x in np.linspace(.1,q.w-.1,8 if q is u[0] else 5): q.bx(x-.09,3.54,x+.09,5.68,0,.045,BEAM,tm,rot=True)
        for q in (u[1],u[3]): x=q.w/2; q.bx(x-.1,5.9,x+.1,9.2,0,.05,BEAM,tm,rot=True)
        for x in (-6.,-2.,2.,6.): b.beam((x,2.6,-4.4),(x,3.1,-4.68),.16,.16,c=tm)
        b.beam((-5.9,4.9,-4.7),(-5.9,4.9,-6.3),.10,.10,PAINT,(.12,.12,.13,1)); 
        for s in (-1,1): b.f([V(-5.9+s*.03,3.4,-6.2),V(-5.9+s*.03,4.8,-6.2),V(-5.9+s*.03,4.8,-5.05),V(-5.9+s*.03,3.4,-5.05)][::1 if s<0 else -1],SIGN,W1,uv=(SG["pub"] if s<0 else SG["pub"]))
        [lantern(b,x,2.25,-4.62,1.2) for x in (-1.05,1.05)]; [b.box(x-1.1,x+1.1,.0,.45,-5.35,-4.95,BEAM,(.8,.75,.7,1)) for x in (-3.8,3.8)]
        w[0].bx(0,G,w[0].w,.5,0,.06,RUBBLE,(.8,.78,.74,1))
    [chimney(b,l,x,0,8.2,11.2,BRICK,1.1,.7,pots=3) for x in (-6.4,6.4)]
def barn(b,l):
    c=(.96,.72,.62,1); w=walls(b,-9.,9.,-5.5,5.5); [q.wall(0,G,q.w,1.,RUBBLE,W1,1) for q in w]; [q.wall(0,1.,q.w,4.9,TIMBER,(1.28,.66,.54,1),l) for q in w]; [gable(q,4.9,3.7,TIMBER,(1.28,.66,.54,1)) for q in (w[1],w[3])]
    roof(b,l,-9.,9.,-5.5,5.5,4.9,3.7,CORR,ov=.45,vg=.35,t=.1,c=(.95,.93,.92,1)); w[0].q(6.6,-.1,11.4,4.3,PLANK,(1.1,1.,.92,1),0,.06); w[2].q(6.6,-.1,11.4,4.3,PLANK,(1.1,1.,.92,1),0,.06)
    if l<2: w[1].q(4.6,4.6,6.4,6.6,PLANK,(.6,.55,.5,1),0,.05); w[3].q(4.6,4.6,6.4,6.6,PLANK,(.6,.55,.5,1),0,.05); [w[0].win(x,2.,1.2,1.,W_COT,l,None) for x in (3.2,14.8)]
    if not l:
        W_=(1.02,1.,.95,1)
        for q in (w[0],w[2]): q.bx(6.4,4.3,11.6,4.52,0,.12,BOARD,W_); [q.bx(x-.1,0,x+.1,4.3,0,.12,BOARD,W_,rot=True) for x in (6.5,9.,11.5)]
        for q in w: [q.bx(x-.1,1.,x+.1,4.9,0,.06,BOARD,W_,rot=True) for x in (.1,q.w-.1)]
        for s in (-1,1): b.beam((s*9.12,4.4,-1.05),(s*9.12,6.8,-1.05),.1,.16,BOARD,W_); b.beam((s*9.12,4.4,1.05),(s*9.12,6.8,1.05),.1,.16,BOARD,W_); b.beam((s*9.,7.6,0),(s*10.,7.6,0),.16,.16)
        lantern(b,0,4.6,-5.75,1.2)
def silo(b,l):
    n=(14,8,4)[l]; g=(1.05,1.06,1.08,1); b.cyl(0,0,2.45,2.45,G,.35,n,WHITE,(.72,.71,.69,1)); b.cyl(0,0,2.2,2.2,.35,10.2,n,CORR,g,top=False); b.cyl(0,0,2.3,1.2,10.2,11.5,n,CORR,(1.1,1.1,1.1,1),top=False); b.cyl(0,0,1.2,.0,11.5,12.,n,CORR,(1.15,1.15,1.15,1),top=False)
    if not l:
        for y in (2.8,5.3,7.8,10.1): b.cyl(0,0,2.25,2.25,y,y+.12,n,PAINT,(.50,.52,.54,1),top=False)
        for s in (-.22,.22): b.beam((s,.4,-2.36),(s,11.,-2.36),.05,.05,PAINT,(.45,.46,.48,1))
        for i in range(18): b.beam((-.22,.8+i*.56,-2.36),(.22,.8+i*.56,-2.36),.04,.04,PAINT,(.45,.46,.48,1),caps=False)
        b.cyl(1.4,-2.5,.22,.22,0,10.6,6,PAINT,(.62,.64,.66,1))
def farmhouse(b,l):
    c=(.98,.95,.93,1); w=body(b,l,-6.5,6.5,-3.8,3.8,5.6,3.1,BRICK,c=c); roof(b,l,-6.5,6.5,-3.8,3.8,5.6,3.1,SLATE,ov=.4,ridge=(PAINT,(.42,.42,.44,1)))
    for x in (1.8,4.4,8.6,11.2): w[0].win(x,.95,1.2,1.7,W_COT,l); w[0].win(x,3.75,1.1,1.4,W_COT,l)
    w[0].win(6.5,3.75,1.1,1.4,W_COT,l); w[0].door(6.5,1.2,2.3,DOOR,l,k=1)
    v=body(b,l,-3.6,3.0,3.8,9.2,3.3,2.5,BRICK,"z",(.93,.91,.9,1)); roof(b,l,-3.6,3.0,3.2,9.2,3.3,2.5,SLATE,"z",.35,.25)
    if l<2: [w[2].win(x,3.75,1.1,1.4,W_COT,l) for x in (1.8,11.2)]; [w[i].win(3.8,a,1.1,1.4,W_COT,l) for i in (1,3) for a in (1.,3.8)]; v[3].win(1.8,1.,1.3,1.2,W_COT,l); v[1].win(3.6,1.,1.3,1.2,W_COT,l); v[2].win(3.3,1.,1.5,1.2,W_COT,l); v[3].door(3.8,1.,2.1,PLANK,l)
    if not l:
        quoins(w[0],5.4,l); w[0].bx(0,2.95,w[0].w,3.1,0,.05,RUBBLE,(1.08,1.05,1.,1))
        for s in (-1,1): b.cyl(s*.95,-4.8,.13,.11,0,2.6,8,PAINT,(.95,.94,.9,1),top=False)
        b.box(-1.3,1.3,2.6,2.85,-5.05,-3.8,PAINT,(.97,.96,.92,1),skip=""); b.box(-1.4,1.4,-.3,.10,-5.2,-3.8,RUBBLE); lantern(b,.85,1.75,-3.95)
    [chimney(b,l,x,0,7.6,10.4,BRICK,1.1,.7,pots=3) for x in (-5.9,5.9)]
WO=(1.05,1.,.94,1)
def alpine_a(b,l):
    w=walls(b,-5.,5.,-4.6,4.6); [q.wall(0,G,q.w,2.7,WHITE,(1.,.98,.95,1),1) for q in w]; u=walls(b,-5.15,5.15,-4.9,4.75); [q.wall(0,2.7,q.w,5.0,LOG,WO,l) for q in u]; [gable(q,5.0,2.5,LOG,WO) for q in (u[0],u[2])]
    roof(b,l,-5.15,5.15,-4.9,4.75,5.0,2.5,TIMBER,"z",1.15,1.35,.16,snow=.42,trim=(BEAM,(.70,.52,.40,1)),seed=5)
    for x in (2.0,8.0): w[0].win(x,.85,1.5,1.25,W_ALP,l,None)
    w[0].door(5.,1.15,2.15,PLANK,l)
    for x in (2.1,5.15,8.2): u[0].win(x,3.25,1.55,1.35,W_ALP,l,None)
    u[0].win(5.15,5.55,1.15,1.,W_ALP,l,None)
    if l<2:
        for i in (1,3): [u[i].win(x,3.2,1.5,1.3,W_ALP,l,None) for x in (2.6,7.)]
        [u[2].win(x,3.2,1.5,1.3,W_ALP,l,None) for x in (2.6,7.6)]; b.box(-5.15,5.15,2.62,2.80,-6.1,-4.9,TIMBER,(1.2,1.1,1.,1),skip=""); b.box(-5.15,5.15,3.62,3.76,-6.14,-6.02,BEAM,(.80,.60,.46,1),skip="")
        b.box(-5.15,5.15,2.95,3.52,-6.10,-6.06,TIMBER,(1.35,1.15,1.,1),skip="lrtb"); 
    if not l:
        for x in (-5.1,-2.6,0,2.6,5.1): b.beam((x,2.8,-6.08),(x,3.75,-6.08),.12,.12,c=(.8,.6,.46,1))
        for x in (-5.1,5.1): b.beam((x,3.7,-6.08),(x,5.0,-6.08),.14,.14,c=(.8,.6,.46,1)); b.beam((x,1.7,-4.7),(x,2.65,-5.9),.14,.14,c=(.8,.6,.46,1))
        w[0].bx(0,G,w[0].w,.55,0,.10,RUBBLE); w[3].bx(0,G,w[3].w,.55,0,.1,RUBBLE); w[1].bx(0,G,w[1].w,.55,0,.1,RUBBLE); b.box(-5.2,5.2,3.76,3.90,-6.17,-6.0,SNOW); lantern(b,.95,1.8,-4.75); snow_foot(b,-5.,5.,-4.6,4.6)
        for i in range(5): [b.cyl(5.35,-2.6+j*.30+(i%2)*.15,.15,.15,.15+i*.26-.13,.15+i*.26+.13,5,BEAM,(.9,.75,.6,1)) for j in range(0)]
        b.box(5.,5.6,0,1.5,-1.,3.4,LOG,(1.1,1.05,1.,1)); b.box(4.95,5.75,1.5,1.72,-1.1,3.5,SNOW)   # firewood under snow
    chimney(b,l,2.2,.8,6.2,8.7,WHITE,.9,.7,snow=1)
def snow_foot(b,x0,x1,z0,z1,h=.32,o=.75):
    """drift along the walls hides the hard edge to the ground"""
    p=rect(x0,x1,z0,z1); q=rect(x0-o,x1+o,z0-o,z1+o)
    for i in range(1,4): j=(i+1)%4; a,b_,c,d=p[i],p[j],q[j],q[i]; n=nz(V(c[0]+d[0]-a[0]-b_[0],2.2,c[1]+d[1]-a[1]-b_[1])); b.f([V(a[0],h,a[1]),V(b_[0],h,b_[1]),V(c[0],-.12,c[1]),V(d[0],-.12,d[1])],SNOW,out=UP,nrm=nz(n*.5+UP))
def alpine_b(b,l):
    w=body(b,l,-3.6,3.6,-3.,3.,2.5,2.3,LOG,c=WO); roof(b,l,-3.6,3.6,-3.,3.,2.5,2.3,TIMBER,ov=.85,vg=.65,t=.14,snow=.46,trim=(BEAM,(.70,.52,.40,1)),seed=8)
    w[0].win(1.7,.95,1.45,1.2,W_ALP,l,None); w[0].win(5.7,.95,1.45,1.2,W_ALP,l,None); w[0].door(3.7,1.05,2.05,PLANK,l)
    if l<2: [w[i].win(3.,.95,1.3,1.1,W_ALP,l,None) for i in (1,2,3)]
    if not l:
        for q in w: [[q.bx(x,.15+i*.60,x+.24,.40+i*.60,0,.22,BEAM,(.86,.66,.5,1)) for i in range(4)] for x in (-.12,q.w-.12)]
        [q.bx(0,G,q.w,.25,0,.1,RUBBLE) for q in w]; snow_foot(b,-3.6,3.6,-3.,3.); lantern(b,.72,1.7,-3.15); b.box(-.9,.9,-.2,.08,-4.,-3.,TIMBER); [b.beam((2.6+i*.16,0,-3.12),(2.5+i*.16,1.75,-3.05),.09,.03,PAINT,cc) for i,cc in enumerate(((.8,.2,.16,1),(.82,.22,.18,1)))]
    chimney(b,l,-2.2,.4,3.9,6.,RUBBLE,.8,.65,snow=1,pots=0)
def chapel(b,l):
    c=(1.,.99,.97,1); w=body(b,l,-3.,3.,-3.6,5.,3.9,3.1,WHITE,"z",c); roof(b,l,-3.,3.,-3.6,5.,3.9,3.1,SLATE,"z",.45,.4,.12,snow=.34,seed=11)
    for x in ((1.8,4.4,7.) if l<2 else (4.4,)): w[1].lancet(x,1.3,.85,1.9,l); w[3].lancet(8.6-x,1.3,.85,1.9,l)
    w[0].door(3.,1.3,2.4,PLANK,l); b.box(-.95,.95,5.6,9.,-3.0,-1.1,WHITE,c); t=walls(b,-.95,.95,-3.,-1.1); [q.lancet(.95,7.2,.7,1.2,l) for q in (t if l<2 else t[:1])]
    if l<2: b.cyl(0,-2.05,1.55,.95,9.,9.7,8 if not l else 4,SNOW if 0 else SLATE,(1.,1.,1.05,1),top=False,ph=.3927 if not l else .785); b.cyl(0,-2.05,1.0 if l<2 else 1.3,.0,9.7 if l<2 else 9.,12.4,8 if not l else 4,SNOW,(.98,.98,1.,1),top=False,ph=.3927 if not l else .785)
    w[0].lancet(3.,4.6,.8,1.5,l) if l<2 else 0
    if not l: b.beam((0,12.3,-2.05),(0,13.5,-2.05),.08,.08,PAINT,(.75,.62,.28,1)); b.beam((-.32,13.1,-2.05),(.32,13.1,-2.05),.08,.08,PAINT,(.75,.62,.28,1)); w[0].bx(2.1,2.45,3.9,2.65,0,.14,RUBBLE); [q.bx(0,G,q.w,.4,0,.08,RUBBLE,(.85,.84,.82,1)) for q in w]; snow_foot(b,-3.,3.,-3.6,5.); lantern(b,1.05,1.9,-3.75)
def deck(b,l,x0,x1,z0,z1,y,posts,c=(1.35,1.28,1.2,1)):
    b.box(x0,x1,y-.16,y,z0,z1,BEAM,c,skip="b" if l else ""); 
    if l<2: [b.box(x-.1,x+.1,-.9,y-.1,z-.1,z+.1,BEAM,(.85,.8,.75,1),skip="tb",rot=True) for x,z in posts]
def tropic_a(b,l):   # beach bungalow on posts, thatched, veranda
    y=.9; deck(b,l,-4.2,4.2,-5.2,3.6,y,[(x,z) for x in (-3.9,0,3.9) for z in (-4.9,-.8,3.3)]); w=walls(b,-3.8,3.8,-2.6,3.3); c=(1.,1.,1.,1)
    for q in w: q.q(0,y,q.w,y+2.7,BOARD,mul(c,.84),1,c1=c)
    roof(b,l,-3.8,3.8,-4.8,3.3,y+2.7,2.6,THATCH,ov=.55,vg=.55,soft=.30,c=(1.12,1.08,1.,1),seed=4); [b.f([V(s*3.8,y+2.7,-4.8),V(s*3.8,y+5.3,-.75),V(s*3.8,y+2.7,3.3)],BOARD,mul(c,.8),1,out=(s,0,0)) for s in (-1,1)]
    for x in (1.5,6.1): w[0].win(x,y+.85,1.4,1.4,W_LOU,l,None)
    w[0].door(3.8,1.05,2.1,DOOR,l,k=0,y=y,step=False,c=(.95,.94,.9,1))
    if l<2: [w[i].win(3.,y+.85,1.4,1.4,W_LOU,l,None) for i in (1,3)]; [w[2].win(x,y+.85,1.3,1.3,W_LOU,l,None) for x in (2.,5.6)]; [b.beam((x,y,-4.8),(x,y+2.75,-4.8),.14,.14,c=(1.25,1.15,1.05,1),caps=False) for x in (-3.8,-1.1,1.1,3.8)]
    if not l:
        for x0,x1 in ((-3.8,-1.1),(1.1,3.8)): [b.beam((x0,y+h,-4.8),(x1,y+h,-4.8),.07,.09,c=(1.4,1.35,1.25,1),caps=False) for h in (.45,.92)]
        for s in (-1,1): [b.beam((s*3.8,y+h,-4.8),(s*3.8,y+h,-2.6),.07,.09,c=(1.4,1.35,1.25,1),caps=False) for h in (.45,.92)]
        for i in range(4): b.box(-.85,.85,y-.22*(i+1)-.06,y-.22*(i+1),-5.2-.3*(i+1),-5.2-.3*i,BEAM,(1.3,1.2,1.1,1),skip="")
        lantern(b,.8,y+1.8,-2.75); b.beam((-4.0,y+5.72,-.75),(4.0,y+5.72,-.75),.5,.22,THATCH,(.85,.8,.75,1))
def tropic_b(b,l):   # painted town house with metal roof and balcony
    w=walls(b,-4.5,4.5,-3.6,3.6); c=(1.,1.,1.,1)
    for q in w: q.q(0,G,q.w,3.1,WHITE,mul(c,.80),1,c1=c); q.q(0,3.1,q.w,6.,BOARD,mul(c,.95),1,c1=mul(c,.80))
    [b.f([V(s*4.5,6.,-3.6),V(s*4.5,8.,0),V(s*4.5,6.,3.6)],BOARD,mul(c,.8),1,out=(s,0,0)) for s in (-1,1)]
    roof(b,l,-4.5,4.5,-3.6,3.6,6.,2.0,CORR,ov=.6,vg=.45,t=.09,c=(1.08,.78,.70,1),trim=(PAINT,(.96,.95,.92,1)))
    for x in (1.6,7.4): w[0].win(x,.9,1.45,1.5,W_LOU,l,None)
    w[0].door(4.5,1.15,2.3,DOOR,l,c=(.96,.95,.92,1)); 
    for x in (1.6,7.4): w[0].win(x,3.85,1.45,1.5,W_LOU,l,None)
    if l<2:
        w[0].door(4.5,1.15,2.15,DOOR,1,y=3.2,c=(.96,.95,.92,1)); [w[i].win(x,a,1.35,1.4,W_LOU,l,None) for i in (1,3) for x in (2.,5.2) for a in (.95,3.85)]; [w[2].win(x,3.85,1.35,1.4,W_LOU,l,None) for x in (2.2,6.8)]
        b.box(-4.5,4.5,3.0,3.16,-5.1,-3.6,BOARD,(.95,.94,.9,1),skip=""); [b.box(x-.08,x+.08,0,6.0 if abs(x)>4 else 3.,-5.0,-4.84,PAINT,(.96,.95,.92,1),skip="tb") for x in (-4.4,-1.5,1.5,4.4)]
        b.f([V(-4.9,5.75,-5.4),V(-4.9,6.15,-3.5),V(4.9,6.15,-3.5),V(4.9,5.75,-5.4)],CORR,(1.0,.72,.65,1),out=UP); b.f([V(-4.9,5.73,-5.4),V(-4.9,6.13,-3.5),V(4.9,6.13,-3.5),V(4.9,5.73,-5.4)],TIMBER,(1.2,1.1,1.,1),out=-UP); b.box(-4.45,4.45,4.02,4.12,-5.0,-4.9,PAINT,(.96,.95,.92,1),skip="")
    if not l:
        for x in np.arange(-4.2,4.3,.42): b.box(x-.025,x+.025,3.16,4.02,-4.97,-4.93,PAINT,(.96,.95,.92,1),skip="tbk")
        w[0].bx(0,3.0,w[0].w,3.2,0,.04,PAINT,(.96,.95,.92,1)); lantern(b,.85,2.3,-3.75)
def tropic_c(b,l):   # open beach bar
    P=[(x,z) for x in (-2.7,2.7) for z in (-2.2,2.2)]; deck(b,l,-3.2,3.2,-2.7,2.7,.35,P if not l else []); 
    [b.cyl(x,z,.11,.09,.3,2.9,6 if not l else 3,BEAM,(.95,.85,.75,1),top=False) for x,z in (P if l<2 else ())]
    n=8 if l<2 else 4; ph=.3927 if l<2 else .785; b.cyl(0,0,4.3 if l<2 else 4.6,2.3,2.45,3.9,n,THATCH,(.95,.92,.86,1),top=False,c1=(1.1,1.06,1.,1),ph=ph); b.cyl(0,0,2.4,.12,3.85,5.4,n,THATCH,(1.05,1.,.95,1),top=False,ph=ph,c1=(1.15,1.1,1.02,1)); b.cyl(0,0,.1,4.25,3.6,2.42,n,TIMBER,(1.,.92,.85,1),top=False,ph=ph) if l<2 else 0
    b.box(-2.6,2.6,.35,1.35,-1.9,-1.45,BOARD,(1.,1.,1.,1),1); b.box(-2.75,2.75,1.35,1.44,-2.05,-1.3,BEAM,(1.3,1.15,1.,1),skip="")
    b.box(-2.4,2.4,.35,2.1,1.6,2.0,BOARD,(.9,.9,.9,1),1); 
    if l<2: b.f([V(1.3,2.52,-2.75),V(1.3,3.02,-2.75),V(-1.3,3.02,-2.75),V(-1.3,2.52,-2.75)],SIGN,uv=[(x*.5+.5 if 0 else x,y) for x,y in SG["arm"][3]],out=(0,0,-1))
    if not l:
        [b.box(-2.2,2.2,y,y+.05,1.35,1.6,BEAM,(1.2,1.1,1.,1),skip="") for y in (1.1,1.6)]; r=np.random.RandomState(3)
        for i in range(11): b.cyl(-2.+i*.4,1.47,.045,.03,1.15+.5*(i%2),1.42+.5*(i%2),4,PAINT,((.2,.45,.3,1),(.75,.5,.2,1),(.3,.4,.6,1),(.8,.3,.25,1))[r.randint(0,4)],top=False)
        for x in (-1.8,-.6,.6,1.8): b.cyl(x,-2.4,.18,.18,1.05,1.12,6,BEAM,(1.1,.95,.8,1)); b.cyl(x,-2.4,.04,.04,.35,1.05,3,PAINT,(.3,.3,.3,1),top=False)
        [lantern(b,x,2.05,-2.0,.9) for x in (-1.5,1.5)]
def shed(b,l):       # harbour shed
    w=walls(b,-5.5,5.5,-4.,4.); c=(.60,.78,.84,1); [q.wall(0,G,q.w,.5,WHITE,(.7,.7,.68,1),1) for q in w]; [q.wall(0,.5,q.w,3.9,BOARD,c,l) for q in w]; [gable(q,3.9,2.2,BOARD,c) for q in (w[1],w[3])]; roof(b,l,-5.5,5.5,-4.,4.,3.9,2.2,CORR,ov=.4,t=.1,c=(.95,.95,.96,1))
    w[0].q(1.,0,5.,3.3,PLANK,(1.2,1.1,1.,1),0,.05); w[0].win(8.6,1.2,1.7,1.3,W_BAY,l); b.f([w[0].P(5.7,2.85,.08),w[0].P(5.7,3.7,.08),w[0].P(10.6,3.7,.08),w[0].P(10.6,2.85,.08)],SIGN,uv=SG["harbour"],out=(0,0,-1))
    if l<2: [w[i].win(4.,1.3,1.5,1.2,W_BAY,l) for i in (1,3)]; [w[2].win(x,1.3,1.5,1.2,W_BAY,l) for x in (3.,8.)]
    if not l:
        w[0].bx(.8,3.3,5.2,3.5,0,.14,BEAM,(.6,.55,.5,1)); [w[0].bx(x-.08,0,x+.08,3.3,0,.12,BOARD,(1,1,.97,1),rot=True) for x in (.9,3.,5.1)]; [[q.bx(x-.09,.5,x+.09,3.9,0,.05,BOARD,(1,1,.97,1),rot=True) for x in (.09,q.w-.09)] for q in w]; lantern(b,2.5,3.4,-4.2,1.2)
        r=np.random.RandomState(2); [b.box(x,x+.8,y,y+.5,-5.0,-4.4,TIMBER,(1.4,1.2,1.,1)) for x,y in ((3.6,0),(4.5,0),(4.0,.5))]; b.cyl(-.1+5.6,-4.9,.28,.28,0,.85,8,PAINT,(.22,.40,.62,1))
def lighthouse(b,l):
    n=(16,10,5)[l]; wh=(1.02,1.01,.98,1); rd=(.78,.16,.13,1); ys=[0.,5.2,9.6,14.,18.4]; R=lambda y:2.9-1.15*y/18.4
    b.cyl(0,0,3.5,3.4,G,.6,n,RUBBLE)
    for i in range(4): b.cyl(0,0,R(ys[i]),R(ys[i+1]),ys[i] if i else .6,ys[i+1],n,WHITE,rd if i%2 else wh,top=False)
    b.cyl(0,0,1.75,2.5,18.2,18.7,n,WHITE,wh,top=True); b.cyl(0,0,1.25,1.25,18.7,19.5,n,PAINT,rd,top=False); b.cyl(0,0,1.15,1.15,19.5,21.3,8 if l<2 else 5,PAINT,(1.,.86,.58,1),3,top=False); b.cyl(0,0,1.6,.35,21.3,22.5,n,PAINT,rd,top=False); b.cyl(0,0,.35,0,22.5,23.2,6,PAINT,rd,top=False)
    if l<2: d=Wall(b,(.6,-3.0),(-.6,-3.0)); d.q(0,.5,1.2,2.7,PLANK,W1,0,.02,True)
    for y,a in ((6.2,0),(11.,.0),(15.4,.0)):
        if l<2: q=Wall(b,(.4,-R(y)-.02),(-.4,-R(y)-.02)); q.win(.4,y,.8,1.2,W_COT,l,None)
    if not l:
        b.box(-.9,.9,G,.5,-4.1,-3.,RUBBLE); a=-np.arange(12)/12*2*np.pi
        for i in range(12):
            p=lambda j,y,r=2.4:(r*np.cos(a[j%12]),y,r*np.sin(a[j%12])); b.beam(p(i,18.7),p(i,19.7),.05,.05,PAINT,(.2,.2,.22,1),caps=False); [b.beam(p(i,y),p(i+1,y),.05,.05,PAINT,(.2,.2,.22,1),caps=False) for y in (19.2,19.7)]
        for i in range(8): q=-i/8*2*np.pi; b.beam((1.18*np.cos(q),19.5,1.18*np.sin(q)),(1.18*np.cos(q),21.3,1.18*np.sin(q)),.07,.07,PAINT,(.15,.15,.16,1),caps=False)
        b.beam((0,23.1,0),(0,24.3,0),.05,.05,PAINT,(.2,.2,.22,1))
def pier(b,l):       # 6 m along z, tiles end to end; y = 0 is the water
    c=(1.35,1.30,1.22,1); 
    if l>1: b.box(-1.5,1.5,1.05,1.3,-3,3,BEAM,c,skip="fkb"); return
    if l: b.box(-1.5,1.5,1.18,1.3,-3,3,BEAM,c,skip="fk")
    else:
        for i in range(20): z=-3+.3*i; k=.88+.2*((i*7)%5)/5; b.box(-1.55+.03*(i%3),1.55-.04*((i+1)%3),1.2,1.3,z+.015,z+.285,BEAM,mul(c,k),skip="b")
        [b.beam((x,1.08,-3),(x,1.08,3),.16,.2,c=(.8,.75,.7,1),caps=False) for x in (-1.2,1.2)]
    for z in (-1.5,1.5):
        for x in (-1.35,1.35): b.cyl(x,z,.15,.13,-3.5,2.05 if x>0 else 1.75,6 if not l else 3,BEAM,(.62,.60,.56,1),c1=(1.1,1.05,1.,1))
        if not l: b.beam((-1.5,.92,z),(1.5,.92,z),.14,.18,c=(.8,.75,.7,1)); b.beam((-1.3,-.6,z),(1.3,.85,z),.08,.12,c=(.6,.57,.53,1))
def hull(b,L,W,H,l,seat,col,inner,n=8,transom=.62,rub=True):
    """lofted boat, bow at -Z, y = 0 is the waterline"""
    n=(n,4,2)[l]; ts=np.linspace(0,1,n+1); bd=lambda t:W/2*(np.sin(np.pi*(.5*min(1,t/.62)))**.75 if t<.62 else 1-(1-transom)*((t-.62)/.38)**1.6)+.01; sh=lambda t:H*(.62+.38*(abs(t-.62)/.62)**1.8 if t<.62 else .62+.12*((t-.62)/.38)**2); kl=lambda t:-.28*H*(1-(1-t)**5) if t<1 else -.28*H
    S=[]
    for t in ts: z=-L/2+L*t; w=bd(t); S.append([V(0,kl(t)+.12*(1-t)**4,z+.22*(1-t)),V(w*.62,kl(t)+.10*H,z+.12*(1-t)),V(w*.92,sh(t)*.45,z),V(w,sh(t),z-.10*(1-t))])
    S=np.array(S); 
    for sd in (-1,1):
        Q=S*[sd,1,1]; I=Q*[.90,1,.96]; I[:,0,1]+=.10*H; I[:,1,1]+=.10*H
        for i in range(n):
            for j in range(3): c=((.30,.10,.09,1) if j==0 else col); b.f([Q[i,j],Q[i,j+1],Q[i+1,j+1],Q[i+1,j]],BOARD if j else PAINT,c,1 if j==2 or (j==1) else 0,out=(sd,-.3+.2*j,0),uv=[(Q[i,j][2]/2,-j*.33),(Q[i,j][2]/2,-j*.33-.33),(Q[i+1,j][2]/2,-j*.33-.33),(Q[i+1,j][2]/2,-j*.33)])
            if l<2:
                for j in range(3): b.f([I[i,j],I[i,j+1],I[i+1,j+1],I[i+1,j]],BEAM,mul(inner,.62+.16*j),out=(-sd,.6,0))
            b.f([Q[i,3],I[i,3],I[i+1,3],Q[i+1,3]],BEAM,(1.4,1.3,1.15,1),out=UP)
        b.f([Q[n,j] for j in range(4)]+[V(0,S[n,3,1],S[n,3,2])],BOARD,col,1,out=(0,0,1)); b.f([I[n,j] for j in range(4)]+[V(0,S[n,3,1],I[n,3,2])],BEAM,inner,out=(0,0,-1))
    if l<2:
        for t in seat: z=-L/2+L*t; w=bd(t)*.90; y=sh(t)*.66; b.box(-w,w,y-.05,y,z-.13,z+.13,BEAM,(1.35,1.2,1.05,1),skip="")
def boat_a(b,l):
    hull(b,4.2,1.55,.78,l,(.33,.55,.80),W1,(1.1,.98,.85,1))
    if not l: [b.beam((s*.55,.56,-.9),(s*.42,.60,1.5),.045,.045,c=(1.5,1.35,1.15,1)) for s in (-1,1)]
def boat_b(b,l):
    hull(b,7.4,2.7,1.55,l,(),W1,(1.1,1.05,.98,1),10,.80); b.f([V(-1.15,.72,-2.3),V(-1.1,.72,3.5),V(1.1,.72,3.5),V(1.15,.72,-2.3),V(0,.72,-3.2)],BEAM,(1.2,1.12,1.02,1),out=UP)
    w=walls(b,-.85,.85,-1.35,.75); wc=(.97,.97,.94,1); [q.q(0,.7,q.w,2.75,BOARD,mul(wc,.85),c1=wc) for q in w]; b.box(-1.02,1.02,2.75,2.87,-1.65,.95,PAINT,(.80,.24,.18,1),skip="")
    [q.win(q.w/2,1.75,q.w*.78,.75,W_BAY,l,None) for q in w]
    if l<2: b.beam((0,2.8,.2),(0,4.9,.2),.08,.08,c=(1.3,1.15,1.,1)); b.beam((0,3.1,.2),(0,4.3,2.6),.06,.06,c=(1.3,1.15,1.,1))
    if not l:
        lantern(b,0,2.92,-1.1,.7); [b.cyl(s*1.28,z,.14,.14,.72,1.12,6,PAINT,(.92,.45,.16,1)) for s in (-1,1) for z in (-.6,1.1,2.4)]; b.box(-.7,.1,.72,1.1,1.7,2.4,TIMBER,(1.5,1.3,1.1,1)); [b.beam((s*.02+x,1.45,-3.35+abs(x)*1.1),(s*.02+x,2.0,-3.35+abs(x)*1.1),.04,.04,PAINT,(.7,.7,.72,1)) for s in (0,) for x in (-.8,0,.8)]
B_=lambda *a:[dict(type="box",pos=[(a[0]+a[1])/2,(a[2]+a[3])/2,(a[4]+a[5])/2],size=[a[1]-a[0],a[3]-a[2],a[5]-a[4]])]
BUILDINGS=dict(   # fn, category, worlds, colliders, street sides
 cottage_a=(cottage_a,"house",["country"],B_(-4.6,4.6,0,7.4,-3.2,3.2)),cottage_b=(cottage_b,"house",["country"],B_(-5.2,6.6,0,6.5,-3.4,3.4)),cottage_c=(cottage_c,"house",["country"],B_(-5.6,5.6,0,6.,-3.,3.)),
 church=(church,"landmark",["country"],B_(-4.4,4.4,0,10.2,-5.,11.)+B_(-2.7,2.7,0,15.,-9.8,-4.6)),pub=(pub,"house",["country"],B_(-7,7,0,9.5,-4.7,4.4)),barn=(barn,"farm",["country"],B_(-9,9,0,8.6,-5.5,5.5)),silo=(silo,"farm",["country"],[dict(type="cylinder",pos=[0,5.9,0],radius=2.45,height=11.8)]),farmhouse=(farmhouse,"farm",["country"],B_(-6.5,6.5,0,8.7,-3.8,3.8)+B_(-3.6,3.,0,5.8,3.8,9.2)),
 alpine_a=(alpine_a,"house",["snow"],B_(-5.,5.,0,7.5,-4.6,4.6)),alpine_b=(alpine_b,"house",["snow"],B_(-3.6,3.6,0,4.8,-3.,3.)),chapel=(chapel,"landmark",["snow"],B_(-3.,3.,0,7.,-3.6,5.)),
 tropic_a=(tropic_a,"house",["island"],B_(-4.2,4.2,0,6.,-5.2,3.6)),tropic_b=(tropic_b,"house",["island"],B_(-4.5,4.5,0,8.,-3.6,3.6)),tropic_c=(tropic_c,"beach",["island"],B_(-3.2,3.2,0,3.,-2.7,2.7)),
 harbour_shed=(shed,"harbour",["island","country"],B_(-5.5,5.5,0,6.1,-4.,4.)),lighthouse=(lighthouse,"landmark",["island","country"],[dict(type="cylinder",pos=[0,9.5,0],radius=3.2,height=19)]),
 pier=(pier,"harbour",["island","country"],B_(-1.55,1.55,1.05,1.3,-3,3)),boat_row=(boat_a,"harbour",["island","country"],B_(-.7,.7,-.2,.6,-2,2)),boat_fishing=(boat_b,"harbour",["island","country"],B_(-1.3,1.3,-.4,2.8,-3.5,3.7)))
