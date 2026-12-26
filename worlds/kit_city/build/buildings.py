"""The 15 buildings. Every function(b, lod): lod 0 full detail, 1 plain walls + main bands, 2 far box. All LODs use the same cells, so
the same windows are lit at every distance."""
from kitlib import *
G=(.72,.72,.74); DARK=(.55,.55,.57,0); W4=(1,1,1,1); AO=(.66,.66,.68,1)
AW=[(.72,.16,.14),(.14,.36,.27),(.16,.24,.46),(.78,.52,.18),(.36,.13,.20)]
STONE=(1.06,1.04,1.0,.35)
def grid(f,y0,n,fh,cell,nv,kind,nb,x0=0,x1=None,d=0,cv0=1,cu0=0,c0=W4,c1=None):
    x1=f.w if x1 is None else x1; f.tile(x0,y0,x1,y0+n*fh,cell,nv,kind,cu0,cv0,nb,n,d,c0,c1)
def shops(f,x0,x1,n,lod,gh=4.4,rec=.35,aw=(),pier=.45,m="granite",mc=(1.5,1.5,1.5,0),k0=0,pc=None,sign=True):
    """n shop units between piers; the shop cell and its sign share a number"""
    w=(x1-x0)/n
    if lod==2: f.tile(x0,0,x1,gh,32,1,2,k0,0,n,1); return
    for i in range(n):
        a=x0+i*w+pier/2; b=x0+(i+1)*w-pier/2; y=gh-1.05
        if lod: f.tile(x0+i*w,0,x0+(i+1)*w,y,32,1,2,k0+i+.001,0,.998,1); f.tile(x0+i*w,y,x0+(i+1)*w,gh,56,1,3,k0+i+.002,-.12,.996,1.24); continue
        f.tile(a,0,b,y,32,1,2,k0+i+.001,0,.998,1,-rec,(.8,.8,.8,0),(1,1,1,0)); f.box(a,y,b,gh,-rec,-.06,m,mc,top=False,side=False)
        if sign: f.sign(a+.15,b-.15,y+.14,y+.14+min(.80,(b-a-.3)/7),k0+i,-.06,.14)
        if aw and aw[i%len(aw)] is not None: f.awning(a+.05,b-.05,y+.10,1.35,.62,AW[aw[i%len(aw)]],-.06)
    if not lod:
        for i in range(n+1): x=x0+i*w; f.box(max(x-pier/2,x0),0,min(x+pier/2,x1),gh,-rec,.10,m,pc or mc,top=False,bot=False)
def door(f,x,w,h,cell,kind=7,k=0,rec=0,lod=0,step=True):
    f.tile(x-w/2,0,x+w/2,h,cell,1,kind,40+k,0,1,1,.02-rec)
    if not lod and step: f.box(x-w*.32,0,x+w*.32,.16,0,.7,"stone",(.8,.8,.8,.2),bot=False)
def roof_stuff(b,w,d,y,k,tank=False):
    r=np.random.RandomState(k)
    a=r.uniform(-.2,.2)*w; block(b,a-1.8,a+1.8,y,y+2.7,d*.1,d*.1+3.4,"conc",(.8,.8,.8,.5))
    for i in range(2): x=r.uniform(-.32,.32)*w; z=r.uniform(-.3,-.05)*d; block(b,x-1.1,x+1.1,y+.2,y+1.5,z-.8,z+.8,"louvre",(1.,1.,1.,0))
    if tank:
        x,z=-w*.24,d*.18; uv=lambda u,v:(u*2.5,v*.8)
        for sx in (-1,1):
            for sz in (-1,1): block(b,x+sx*.95-.08,x+sx*.95+.08,y,y+2.4,z+sz*.95-.08,z+sz*.95+.08,"louvre",(.5,.5,.5,0))
        cyl(b,x,z,1.5,1.45,y+2.4,y+5.2,8,(47,0),uv,(1.5,.95,.62,0),False); cyl(b,x,z,1.7,0,y+5.2,y+6.5,8,(47,0),uv,(.7,.6,.55,0),False)
def cornice(b,p,y,h,o,m,c,lod,dent=None):
    """two-step moulding; the top one is the parapet and the roof"""
    if lod: band(b,p,o*.8,y,y+h,m,c); return
    band(b,p,o*.45,y,y+h*.34,m,(c[0]*.9,c[1]*.9,c[2]*.9,c[3]),top=False); band(b,p,o,y+h*.34,y+h*.62,m,c); band(b,p,.06,y+h*.62,y+h*1.5,m,c,bot=False)
    if dent is not None:
        f=dent; n=int(f.w/1.3); 
        for i in range(n): x=(i+.5)*f.w/n; f.box(x-.16,y+h*.02,x+.16,y+h*.36,.0,o*.86,m,c,top=False,side=False)
def masonry(b,lod,W,D,n,fh,gh,cell,m,nb,ns,sh,aw,cor,corh=1.1,street=(0,),entry=None,belts=(),pil=(),mc=W4,k=1,tank=False,kind=1,poly=None,ew=3.0,party=()):
    """brick or stone block: shops below, bays above, piers, belts, cornice"""
    p=poly or rect(W,D); H=gh+n*fh; Fs=walls(b,p)
    for f in Fs:
        if lod==2 and f.i not in street: grid(f,0,n+1,H/(n+1),cell,4,kind,ns if f.i%2 else nb,cv0=0); continue
        wide=f.i%2==0 or poly is not None; cols=max(1,round(f.w/(W/nb)))
        if f.i in party and lod<2:       # mostly blank side wall with one group of windows
            c=2; a=f.w*.5-c*1.6; grid(f,gh,n,fh,cell,4,kind,c,a,a+c*3.2,cu0=2); f.mat(0,gh,a,H,m,0,mc); f.mat(a+c*3.2,gh,f.w,H,m,0,mc)
        else: grid(f,gh,n,fh,cell,4,kind,cols)
        if f.i in street:
            e=ew if (entry is not None and f.i==0) else 0
            if e:
                f.tile(0 if entry==0 else f.w-e,0,e if entry==0 else f.w,gh,41 if m!="plaster" else 42,1,7,40,0,1,1,0 if lod else .0,(.8,.8,.8,1),W4)
                if not lod: x=e/2 if entry==0 else f.w-e/2; f.box(x-e*.32,0,x+e*.32,.15,0,.6,"stone",(.8,.8,.8,.2),bot=False); f.box(x-e*.45,gh-.55,x+e*.45,gh-.3,0,.75,m if m!="brick" else "stone",STONE)
            a,z=(e,f.w) if entry==0 else (0,f.w-e); q=max(1,round((z-a)/6.2)); shops(f,a,z,min(q,sh) if f.i==0 else q,lod,gh,aw=aw)
        elif lod<2:
            f.mat(0,0,f.w,gh,m,0,(mc[0]*.62,mc[1]*.62,mc[2]*.64,mc[3]),mc)
            if f.i==2 and not lod: door(f,f.w*.3,3.2,3.6,44); f.tile(f.w*.55,0,f.w*.55+4,4,43,1,1,30,0,1,1,.02)
        if lod==0:
            for q in pil:
                if f.i in street or f.i==2: x=q*f.w/cols; f.box(max(0,x-.26),gh,min(f.w,x+.26),H,0,.22,m,mc,top=False,bot=False)
    if lod<2:
        band(b,p,.24 if lod==0 else .12,gh-.02,gh+.38,"stone",STONE)
        if lod==0:
            for q in belts: band(b,p,.16,gh+q*fh-.12,gh+q*fh+.14,"stone",STONE)
    if lod==2: cap(b,p,H,"conc")
    else: cornice(b,p,H,corh,cor,"stone" if m=="brick" else m,STONE if m=="brick" else mc,lod,Fs[0] if (lod==0 and corh>1.) else None)
    if lod==0: roof_stuff(b,W,D,H+corh*.7,k,tank)
    return H+corh*1.5
# ------------------------------------------------------------------------------------------------------------------
def curtain(b,p,y0,n,fh,lod,cv0,cell=16,kind=4,bay=3.2,fins=0,fc=(1.3,1.35,1.4,0),fd=.28):
    for f in walls(b,p):
        nb=max(1,round(f.w/bay)); grid(f,y0,n,fh,cell,4,kind,nb,cv0=cv0)
        if fins and lod==0:
            for i in range(0,nb+1,fins): x=np.clip(i*f.w/nb,.09,f.w-.09); f.box(x-.09,y0,x+.09,y0+n*fh,0,fd,"louvre" if fc[0]>1 else "granite",fc,top=False,bot=False)
def lobby(b,p,gh,lod,entr=(0,),rec=1.6,col=3,nb=None):
    """recessed glass lobby behind columns, lit soffit"""
    q=off(p,-rec) if lod<1 else p
    for f in walls(b,q): n=max(1,round(f.w/3.4)); f.tile(0,0,f.w,gh,40,1,7,0,0,n,1,0,(.85,.85,.85,0),(1,1,1,0))
    if lod: return
    cap(b,p,gh,"plaster",(.62,.60,.56,0),False)
    for f in walls(b,p):
        n=max(2,round(f.w/8)) if f.i in entr else 1
        for i in range(n+1): x=np.clip(i*f.w/n,.4,f.w-.4); f.box(x-.4,0,x+.4,gh,-.8,0,"granite",(2.2,2.2,2.2,0),top=False,bot=False)
        if f.i in entr:
            for i in range(n): x=(i+.5)*f.w/n; f.emis(x-.9,gh-.02,x+.9,0,-.55,(1.,.86,.62),True,-.95)
def tower_a(b,l):
    """glass tower, cut corners, two setbacks"""
    W,D=30,30; c=4.; P=lambda w,k:[(w/2-k,-w/2),(-w/2+k,-w/2),(-w/2,-w/2+k),(-w/2,w/2-k),(-w/2+k,w/2),(w/2-k,w/2),(w/2,w/2-k),(w/2,-w/2+k)]
    p=P(30,c) if l<2 else rect(30,30); gh=6.
    lobby(b,p,gh,l,(0,1,7)); 
    if l==2: curtain(b,p,gh,24,3.8,2,1); cap(b,p,gh+24*3.8); return 101
    if l==1: p=rect(30,30)
    band(b,p,.35,gh,gh+.5,"louvre",(1.4,1.45,1.5,0)); curtain(b,p,gh,17,3.8,l,1,fins=2); y=gh+17*3.8; band(b,p,.2,y,y+1.,"louvre",(1.2,1.25,1.3,0))
    q=P(25,3.4) if not l else rect(25,25); curtain(b,q,y+1,6,3.8,l,18,fins=0); y+=1+6*3.8; band(b,q,.2,y,y+1.3,"louvre",(1.2,1.25,1.3,0))
    if not l:
        block(b,-6,6,y+1.3,y+4.6,-5,6,"louvre",(1,1,1,0)); f=walls(b,off(q,.24))[0]; f.emis(0,y+.9,f.w,y+1.12,0,(.55,.85,1.)); f=walls(b,off(q,.24))[2]; f.emis(0,y+.9,f.w,y+1.12,0,(.55,.85,1.)); cyl(b,3,2,.16,.05,y+4.6,y+13,4,(55,0),lambda u,v:(u,v),DARK)
    return y+4.6
def tower_b(b,l):
    """broad slab with deep vertical fins and a stone core"""
    W,D=36,22; gh=5.6; n=19; fh=3.7; p=rect(W,D); 
    if l==2: lobby(b,p,gh,2); curtain(b,p,gh,n,fh,2,1); cap(b,p,gh+n*fh); return gh+n*fh+3
    lobby(b,p,gh,l,(0,)); H=gh+n*fh
    for f in walls(b,p):
        nb=round(f.w/3.2)
        if f.i%2: f.mat(0,gh,f.w*.3,H,"stone",0,W4); f.mat(f.w*.7,gh,f.w,H,"stone",0,W4); grid(f,gh,n,fh,16,4,4,3,f.w*.3,f.w*.7)
        else:
            grid(f,gh,n,fh,16,4,4,nb)
            if l==0:
                for i in range(nb+1): x=np.clip(i*f.w/nb,.14,f.w-.14); f.box(x-.14,gh,x+.14,H+1.6,0,.62,"stone",W4,top=False,bot=False)
    band(b,p,.7 if l==0 else .3,gh,gh+.7,"stone",W4); band(b,p,.0,H,H+1.6,"stone",W4,bot=False)
    if not l: roof_stuff(b,W,D,H+1.6,3); block(b,-9,5,H+1.6,H+4.4,-3,5,"louvre",(1,1,1,0))
    return H+4.4
def office_mid(b,l):
    """ribbon-window office, shops at the foot, upper floors step back"""
    W,D=30,20; gh=4.8; n=8; fh=3.6; p=rect(W,D); H=gh+n*fh
    if l==2:
        for f in walls(b,p): grid(f,gh,n,fh,20,4,8,round(f.w/3.2)); f.tile(0,0,f.w,gh,40,1,7,0,0,6,1) if f.i else shops(f,0,f.w,4,2,gh)
        cap(b,p,H); return H
    for f in walls(b,p):
        nb=round(f.w/3.2); grid(f,gh,n,fh,20,4,8,nb)
        if f.i==0: f.tile(12,0,18,gh,40,1,7,50,0,2,1,-.5 if not l else 0,(1,1,1,0)); shops(f,0,12,2,l,gh,m="granite"); shops(f,18,30,2,l,gh,k0=3)
        elif f.i==2: f.mat(0,0,f.w,gh,"granite",0,(1.6,1.6,1.6,.3))
        else: f.tile(0,0,f.w,gh,40,1,7,0,0,round(f.w/3.4),1,0,(.85,.85,.85,0),(1,1,1,0))
        if f.i==2 and not l: f.tile(4,0,8,4,43,1,1,30,0,1,1,.02)
        if l==0:
            for i in range(n): y=gh+i*fh; f.box(0,y+.86,f.w,y+1.04,0,.22,"plaster",W4,side=False) if f.i in (0,1,3) else None
    if l==0:
        f=walls(b,p)[0]; f.box(11.4,gh-.7,18.6,gh-.35,-.5,2.4,"granite",(1.8,1.8,1.8,0)); [f.emis(12.2+2.2*i,gh-.71,13.4+2.2*i,0,1.6,(1,.88,.66),True,1.2) for i in range(3)]
        for x in (11.6,18.0): f.box(x,0,x+.4,gh,-.5,.1,"granite",(1.8,1.8,1.8,0),top=False,bot=False)
    band(b,p,.3 if l==0 else .15,gh,gh+.4,"plaster",W4); band(b,p,.12,H,H+1.1,"plaster",W4); q=rect(W-6,D-6,0,1); curtain(b,q,H+1.1,1,3.8,l,30); band(b,q,.5,H+4.9,H+5.3,"plaster",W4)
    if not l: block(b,-5,3,H+5.3,H+7.3,-1,4,"louvre",(1,1,1,0))
    return H+7.3
def brick_a(b,l): return masonry(b,l,18.6,15,5,3.35,4.5,8,"brick",6,4,2,(0,None),.55,1.3,entry=1,belts=(4,),pil=(0,2,4,6),k=5,tank=True,party=(1,3))
def brick_b(b,l): return masonry(b,l,25,17,7,3.3,4.6,8,"brick",8,5,4,(1,None,2),.7,1.5,belts=(1,6),pil=(0,8),k=8,tank=True,party=(1,))
def town(b,l):
    """narrow house with a bay window and gable-like pediment"""
    W,D=12.4,14; h=masonry(b,l,W,D,4,3.4,4.4,12,"stone",4,4,1,(4,),.5,1.1,entry=0,belts=(3,),pil=(0,4),k=2,party=(1,3))
    if l==0:
        f=walls(b,rect(W,D))[0]; a,z=6.9,11.4; y0,y1=5.0,4.4+3*3.4; f.tile(a,y0-.6,z,y1,12,4,1,20,1,1,3,1.0); 
        for x,s in ((a,1),(z,0)):
            q=[f.P(x,y0-.6,0),f.P(x,y1,0),f.P(x,y1,1.),f.P(x,y0-.6,1.)]; q=q if s else q[::-1]; b.poly(q,[(0,0),(0,3),(.4,3),(.4,0)] if s else [(.4,0),(.4,3),(0,3),(0,0)],(49,0),(.85,.85,.85,1))
        f.box(a-.15,y1,z+.15,y1+.35,0,1.2,"stone",STONE); f.box(a-.1,y0-.9,z+.1,y0-.6,0,1.1,"stone",STONE)
        t=4.4+4*3.4+1.1*1.5; b.poly([f.P(2.4,t,.1),f.P(6.2,t+1.9,.1),f.P(10,t,.1)],[(0,0),(1.2,.6),(2.4,0)],(49,0),STONE); f.box(2.2,t-.02,10.2,t+.22,-.1,.35,"stone",STONE)
    return h+1.9
def stone_a(b,l):
    h=masonry(b,l,22.4,19,8,3.4,5.0,12,"stone",7,6,3,(None,),.85,1.7,entry=1,belts=(1,7),pil=(0,1,2,3,4,5,6,7) if l==0 else (),k=11); return h
def stone_b(b,l): return masonry(b,l,28.8,18,6,3.5,5.0,12,"stone",9,5,4,(3,None),.8,1.6,entry=0,belts=(1,5),pil=(0,3,6,9),k=14,party=(3,))
def corner(b,l):
    W,D,c=22.,22.,4.6; p=[(W/2,-D/2),(-W/2+c,-D/2),(-W/2,-D/2+c),(-W/2,D/2),(W/2,D/2)]; n=6; fh=3.45; gh=4.9; H=gh+n*fh; C=[(5,3),(2,1),(5,3),(7,0),(7,0)]
    for f in walls(b,p):
        nb,ns=C[f.i]; grid(f,gh,n,fh,8 if l<3 else 8,4,1,nb) 
        if f.i in (0,2): shops(f,0,f.w,ns,l,gh,aw=(2,None) if f.i==0 else (None,2))
        elif f.i==1: f.tile(0,0,f.w,gh,41,1,7,40,0,1,1,0,(.8,.8,.8,1),W4)
        elif l<2: f.mat(0,0,f.w,gh,"brick",0,AO,W4)
        else: f.tile(0,0,f.w,gh,8,4,1,0,0,nb,1)
        if l==0 and f.i<3:
            for x in ((0,f.w) if f.i!=1 else (0,f.w)): f.box(max(0,x-.3),gh,min(f.w,x+.3),H,0,.2,"stone",STONE,top=False,bot=False)
        if l==0 and f.i==1:
            f.box(.6,gh-.6,f.w-.6,gh-.25,0,1.5,"stone",STONE); f.box(.7,0,f.w-.7,.16,0,.8,"stone",(.8,.8,.8,.2),bot=False)
            for k in range(1,n): y=gh+k*fh; f.box(.9,y-.05,f.w-.9,y+.1,0,1.05,"stone",STONE); f.box(.9,y+.1,f.w-.9,y+1.0,.95,1.05,"rail",(.8,.8,.8,0),top=False,bot=False)
    if l==2: cap(b,p,H); return H+7
    band(b,p,.24,gh-.02,gh+.4,"stone",STONE); 
    if l==0: band(b,p,.16,gh+5*fh-.12,gh+5*fh+.14,"stone",STONE)
    cornice(b,p,H,1.6,.8,"stone",STONE,l,None)
    x,z=-W/2+3.6,-D/2+3.6; T=H+1.6                                                   # corner turret
    if l==0: cyl(b,x,z,3.0,3.0,T,T+3.4,8,(12+64*3,1+16*6),lambda u,v:(u*4,v),W4,False); cyl(b,x,z,3.35,3.35,T+3.4,T+3.8,8,(49,0),lambda u,v:(u*6,v*.1),STONE); cyl(b,x,z,3.2,0,T+3.8,T+8.2,8,(55,0),lambda u,v:(u*6,v*2),(.42,.62,.56,0),False); roof_stuff(b,W*.7,D*.7,H+1.2,21)
    else: cyl(b,x,z,3.,3.,T,T+3.6,5,(12+64*3,1+16*6),lambda u,v:(u*4,v),W4,False); cyl(b,x,z,3.2,0,T+3.6,T+8.2,5,(55,0),lambda u,v:(u*6,v*2),(.42,.62,.56,0),False)
    return T+8.2
def apart(b,l,W,D,n,cols,balc,k,shop):
    fh=3.1; gh=4.4; p=rect(W,D); H=gh+n*fh; nb=len(cols)
    for f in walls(b,p):
        w=f.w/nb if f.i%2==0 else f.w/round(f.w/3.4)
        if l==2: grid(f,gh,n,fh,24,4,1,nb if f.i%2==0 else round(f.w/3.4))
        elif f.i%2==0:
            i=0                                                                       # runs of equal bays share one quad
            while i<nb:
                j=i
                while j<nb and cols[j]==cols[i]: j+=1
                bal=cols[i]=="b"; f.tile(i*w,gh,j*w,H,28 if bal else 24,4,1,i,1,j-i,n,0,W4)
                if bal and l==0 and f.i==0:
                    for q in range(n):
                        y=gh+q*fh; x0,x1=i*w+.12,j*w-.12; f.box(x0,y-.10,x1,y+.08,0,1.45,"plaster",W4,top=True); f.tile(x0,y+.08,x1,y+1.05,47,1,0,0,0,(x1-x0)/3.2,1,1.42,(.9,.9,.9,0))
                        for x,s in ((x0,1),(x1,0)):
                            z=[f.P(x,y+.08,0),f.P(x,y+1.05,0),f.P(x,y+1.05,1.42),f.P(x,y+.08,1.42)]; uv=[(0,0),(0,1),(.44,1),(.44,0)]; b.poly(z if s else z[::-1],uv if s else uv[::-1],(47,0),(.7,.7,.7,0))
                elif bal and l==1 and f.i==0:       # one sheet of slabs and railings per stack
                    for q in range(0,n): y=gh+q*fh; f.tile(i*w+.1,y-.1,j*w-.1,y+1.0,47,1,0,0,0,j-i,1,1.3,(.9,.9,.9,0))
                i=j
        else: c=round(f.w/3.4); f.mat(0,gh,w,H,"plaster"); f.mat(f.w-w,gh,f.w,H,"plaster"); grid(f,gh,n,fh,24,4,1,c-2,w,f.w-w,cu0=1)
        if f.i==0 and shop: f.tile(0,0,3.6,gh,42,1,7,40,0,1,1,0,(.85,.85,.85,1)); shops(f,3.6,f.w,round((f.w-3.6)/6),l,gh,aw=(None,3))
        elif f.i==0:
            c=f.w/2; f.mat(0,0,c-1.8,gh,"stone",0,AO,W4); f.mat(c+1.8,0,f.w,gh,"stone",0,AO,W4); f.tile(c-1.8,0,c+1.8,gh,42,1,7,40,0,1,1,0,(.9,.9,.9,1))
            if l<2: f.tile(1.,.3,c-2.4,gh-.3,12,4,1,0,0,2,1,.02); f.tile(c+2.4,.3,f.w-1,gh-.3,12,4,1,4,0,2,1,.02)
            if l==0: f.box(c-2.3,gh-.75,c+2.3,gh-.5,0,2.3,"granite",(2,2,2,0)); f.emis(c-1.,gh-.76,c+1.,0,1.4,(1,.86,.62),True,.9); f.box(c-1.8,0,c+1.8,.16,0,1.2,"stone",(.8,.8,.8,.2),bot=False)
        else: f.mat(0,0,f.w,gh,"plaster",0,AO,W4)
    if l==2: cap(b,p,H); return H+3
    band(b,p,.18,gh-.12,gh+.16,"plaster",W4,top=l==0,bot=l==0); band(b,p,.05,H+(.35 if l==0 else 0),H+1.1,"plaster",W4,bot=False)
    if l==0: band(b,p,.2,H,H+.35,"plaster",W4,top=False)
    if l==0: roof_stuff(b,W,D,H+1.1,k)
    return H+3.8
def apart_a(b,l): return apart(b,l,25.6,15,8,"wbbwwbbw",1,31,True)
def apart_b(b,l): return apart(b,l,19.2,19,14,"bwwwwb",1,33,False)
def garage(b,l):
    """parking garage: open decks, stair tower, ramp mouth, light strip"""
    W,D=34,24; fh=3.1; n=5; gh=3.6; p=rect(W,D); H=gh+n*fh; dk=(.92,.92,.92,.5)
    for f in walls(b,p):
        c=round(f.w/6); 
        if f.i==0 and l<2:
            f.tile(0,gh,f.w-7,H,45,1,5,0,1,(f.w-7)/6,n,-.4 if not l else 0); f.tile(0,0,f.w-14,gh,45,1,5,0,0,(f.w-14)/6,1,-.4 if not l else 0,AO); f.mat(f.w-14,gh-.5,f.w-7,gh,"conc",0,dk); f.tile(f.w-13.6,0,f.w-7.2,gh-.5,45,1,5,30.05,.40,.9,.42,-.5,(1,1,1,0))
            f.tile(f.w-7,0,f.w,H+3,40,1,7,20,0,2,6,0,(1,1,1,0))
            if not l:
                f.box(f.w-7.4,0,f.w-6.9,H+3.,-.4,.3,"conc",dk,top=False,bot=False); f.box(f.w-14.2,0,f.w-13.7,gh,-.5,.1,"conc",dk,top=False,bot=False)
                for i in range(n): y=gh+i*fh; f.box(0,y-.15,f.w-7.4,y+1.06,-.4,.12,"conc",dk,side=False)
                for i in range(1,5): x=i*(f.w-7)/4.0; f.box(x-.25,0,x+.25,H,-.4,0,"conc",dk,top=False,bot=False) if abs(x-(f.w-10.5))>3 else f.box(x-.25,gh,x+.25,H,-.4,0,"conc",dk,top=False,bot=False)
                for i in range(1,5): y=i*3.6; f.box(f.w-6.9,y-.1,f.w,y+.15,0,.12,"granite",(2,2,2,0),side=False)
                for i in range(6): f.box(f.w-13.6+i*1.1,gh-.5,f.w-13.05+i*1.1,gh-.2,0,.06,"stripe",(1.1,.85,.1,0),top=False,bot=False,side=False)
        else: f.tile(0,0,f.w,H,45,1,5,0,0,c,n+1)
        if not l and f.i: [f.box(0,gh+i*fh-.15,f.w,gh+i*fh+1.06,0,.14,"conc",dk,side=False) for i in range(n)]
    band(b,p,.14,H,H+1.1,"conc",dk,bot=l==0)
    if l<2:
        x0=-W/2; block(b,x0,x0+7,H+1.1,H+3.4,-D/2,-D/2+6,"conc",dk)
        if not l:
            block(b,x0-.0,x0+1.5,H+3.4,H+7.4,-D/2-.05,-D/2+.35,"granite",(1,1,1,0)); f=walls(b,rect(W,D+.12))[0]; f.emis(f.w-1.35,H+3.6,f.w-.15,H+7.2,0,(.10,.34,.95)); f.emis(f.w-1.02,H+4.2,f.w-.80,H+6.7,.01,(1,1,1)); f.emis(f.w-.80,H+6.45,f.w-.42,H+6.7,.01,(1,1,1)); f.emis(f.w-.80,H+5.45,f.w-.42,H+5.7,.01,(1,1,1)); f.emis(f.w-.52,H+5.7,f.w-.36,H+6.45,.01,(1,1,1))
    return H+7.4
def ware_a(b,l):
    """corrugated warehouse, gable roof, roller doors and dock"""
    W,D=32,22; h=6.6; r=3.; p=rect(W,D); c=(1,1,1,1)
    for f in walls(b,p):
        f.mat(0,0,f.w,h if l<2 or f.i%2==0 else h,"corr",0,(.68,.68,.68,1),c)
        if f.i%2: b.poly([f.P(0,h),f.P(f.w/2,h+r),f.P(f.w,h)],[(0,2.06),(f.w/6.4,3.),(f.w/3.2,2.06)],(51,0),c)
    for s,fi in ((1,0),(-1,2)):
        f=walls(b,p)[fi]; b.poly([f.P(-.4,h-.12,.5),f.P(-.4,h+r+.06,-D/2),f.P(f.w+.4,h+r+.06,-D/2),f.P(f.w+.4,h-.12,.5)],[(0,0),(0,3.6),(f.w/3.2,3.6),(f.w/3.2,0)],(51,0),(.62,.64,.68,1)); 
        if not l: b.poly([f.P(f.w+.4,h-.14,.5),f.P(f.w+.4,h-.4,.5),f.P(-.4,h-.4,.5),f.P(-.4,h-.14,.5)][::-1],[(0,0),(0,.1),(9,.1),(9,0)],(54,0),(2,2,2,0))
    if l==2: return h+r
    f=walls(b,p)[0]
    for i in range(3): f.tile(3+i*7.4,0 if i else 1.,7.6+i*7.4,4.6 if i else 5.2,43,1,1,i,0,1,1,.05,(1,1,1,.5))
    f.tile(25.6,0,28.8,3.5,44,1,7,41,0,1,1,.05); f.tile(24.8,4.2,30.4,6.0,46,1,1,42,0,2,1,.05)
    if not l:
        f.mat(0,0,f.w,.7,"conc",.08,(.8,.8,.8,.2)); f.box(2.4,0,8.2,1.,0,1.6,"conc",(1,1,1,.2),bot=False)
        for i in range(3): x=3+i*7.4; f.box(x-.3,(1. if not i else 0),x,5.4 if not i else 4.8,0,.35,"conc",(1.2,1.0,.25,0),bot=False); f.box(x+4.6,(1. if not i else 0),x+4.9,5.4 if not i else 4.8,0,.35,"conc",(1.2,1.0,.25,0),bot=False); f.box(x-.3,5.3 if not i else 4.75,x+4.9,5.55 if not i else 5.,0,1.1,"louvre",(1,1,1,0)); f.emis(x+1.8,5.29 if not i else 4.74,x+2.8,0,.8,(1,.84,.56),True,.5)
        for i in range(4): x=-11+i*7.3; block(b,x-.6,x+.6,h+r-.2,h+r+.9,-.6,.6,"louvre",(1,1,1,0))
        for q in (1,3): g=walls(b,p)[q]; g.tile(6,2.6,16,5.4,46,1,1,50,0,3,1,.04); g.box(5.8,2.4,16.2,2.6,0,.2,"conc",(1,1,1,.2))
        for x in (.3,15.,31.7): f.box(x-.08,0,x+.08,h-.4,0,.16,"louvre",(.8,.8,.8,0),top=False,bot=False)
    return h+r
def ware_b(b,l):
    """old brick workshop with a saw-tooth roof"""
    W,D=24,18; h=6.8; p=rect(W,D); H=h
    for f in walls(b,p):
        c=round(f.w/4)
        if f.i in (0,2) and l<2: f.mat(0,0,f.w,.55,"brick",0,AO); f.mat(0,.0,f.w,3.3,"brick",0,AO,W4); f.tile(0,3.3,f.w,h,46,1,1,0,1,c,1); 
        else: f.tile(0,0,f.w,h,46,1,1,0,0,c,2,0,AO,W4)
    if l==2: cap(b,p,h,"conc"); return h+2
    f=walls(b,p)[0]; f.tile(2,0,7,3.6,43,1,1,20,0,1,1,.05); f.tile(8.6,0,11.8,3.3,44,1,7,41,0,1,1,.05); f.tile(13,.7,17,3.2,46,1,1,30,0,1,1,.04); f.tile(18.5,.7,22.5,3.2,46,1,1,31,0,1,1,.04); band(b,p,.18,h,h+.5,"conc",STONE); 
    for i in range(3):
        x0=-W/2+.3+i*7.8; x1=x0+7.8; y=h+.5; z=D/2-.3; T=y+2.3
        b.poly([(x0,y,z),(x0,T,z),(x0,T,-z),(x0,y,-z)][::-1],[(0,0),(0,1),(4,1),(4,0)],(46,1+16*5),W4); b.poly([(x0,T,-z),(x0,T,z),(x1,y,z),(x1,y,-z)][::-1],[(0,0),(5,0),(5,2.4),(0,2.4)],(51,0),(.6,.6,.62,.5)); b.poly([(x0,y,-z),(x0,T,-z),(x1,y,-z)][::-1],[(0,0),(0,.7),(2.4,0)],(48,0),W4); b.poly([(x0,y,z),(x0,T,z),(x1,y,z)],[(0,0),(0,.7),(2.4,0)],(48,0),W4)
    if not l:
        for i in range(7): x=i*4.; f.box(max(0,x-.28),0,min(f.w,x+.28),h,0,.24,"brick",(.95,.95,.95,1),top=False,bot=False)
        f.box(1.7,3.55,7.3,3.85,0,1.2,"louvre",(1,1,1,0)); f.emis(4,3.54,5,0,.9,(1,.84,.56),True,.6); f.tile(12.4,3.35,22.6,4.4,56,1,3,7.002,.002,.996,.996,.27); f.box(12.4,3.35,22.6,4.4,0,.26,"granite",(1,1,1,0),front=False); cyl(b,8.5,5,.7,.55,h,h+9,8,(48,0),lambda u,v:(u*1.4,v*2.8),W4)
        for q in (1,3): g=walls(b,p)[q]; [g.box(max(0,x-.28),0,min(g.w,x+.28),h,0,.22,"brick",(.95,.95,.95,1),top=False,bot=False) for x in (0,4.5,9,13.5,18)]
    return h+2.8
def landmark(b,l):
    """stepped stone tower with floodlit crown and spire"""
    W=40; T=[(40,36,6,6,3.8,12,0),(31,28,28.8,15,3.7,9,7),(23,21,84.3,10,3.7,7,22),(15,14,121.3,4,3.7,5,32)]
    for j,(w,d,y,n,fh,nb,cv) in enumerate(T):
        p=rect(w,d); H=y+n*fh
        for f in walls(b,p):
            c=nb if f.i%2==0 else max(3,nb-1); grid(f,y,n,fh,12,4,1,c,cv0=cv+1)
            if l==0 and (f.i!=2 or j<1):
                for i in range(0,c+1,1 if j==0 and f.i==0 else 2): x=np.clip(i*f.w/c,.35,f.w-.35); f.box(x-.35 if i%2==0 else x-.2,y,x+.35 if i%2==0 else x+.2,H+(1.8 if i%2==0 else .9),0,.42,"stone",STONE,top=False,bot=False)
        if l<2:
            q=off(p,.05)
            for f in walls(b,q): f.mat(0,H,f.w,H+1.5,"stone",0,(1,1,1,.9),(1,1,1,.4),kind=9)
            cap(b,q,H+1.5,"conc")
        elif j<3: cap(b,p,H)
    y=136.1; p=rect(9,9)
    for f in walls(b,p): f.mat(0,y,f.w,y+9,"stone",0,(1,1,1,1),(1,1,1,.35),kind=9)
    (cap(b,p,y+9) if l<2 else None); cyl(b,0,0,3.4 if l<2 else 4.4,0 if l==2 else .5,y+9,y+22 if l<2 else y+34,8 if l==0 else 4,(55,9),lambda u,v:(u*5,v*4),(.75,.95,.88,.55),False)
    if l<2: cyl(b,0,0,.45,.06,y+22,y+36,4,(55,0),lambda u,v:(u,v),DARK,False)
    if l==0:
        for f in walls(b,rect(.5,.5)): f.emis(0,y+35.4,.5,y+35.9,.2,(1.,.10,.06))
        for f in walls(b,rect(9,9)): [f.box(x-.3,y,x+.3,y+10.2,0,.4,"stone",STONE,bot=False) for x in (.35,4.5,8.65)]
    P=rect(40,36)
    for f in walls(b,P):
        if l==2: f.tile(0,0,f.w,6,32,1,2,0,0,5,1); continue
        if f.i in (0,1,3):
            m=f.w/2; f.tile(m-5,0,m+5,6,40,1,7,20,0,3,1,-.8 if not l else 0,(1,1,1,0)); k=2; s=(m-5)/k/1.
            shops(f,0,m-5,k,l,6,m="stone",mc=(1.1,1.1,1.1,.4),pier=1.1); shops(f,m+5,f.w,k,l,6,m="stone",mc=(1.1,1.1,1.1,.4),pier=1.1,k0=4)
            if not l and f.i==0: f.box(m-5.4,4.9,m+5.4,5.5,-.8,2.6,"granite",(1.8,1.7,1.3,0)); [f.emis(m-4+i*3,4.89,m-2.6+i*3,0,2.0,(1,.82,.5),True,1.4) for i in range(3)]; f.emis(m-5.2,5.1,m+5.2,5.3,2.62,(1,.80,.45))
        else: f.mat(0,0,f.w,6,"stone",0,AO,W4)
    if l<2: band(b,P,.4,5.98,6.6,"stone",STONE)
    return y+36
def shoprow(b,l):
    """two-storey row of shops, the liveliest street front"""
    W,D=25.2,13; gh=4.4; p=rect(W,D); H=gh+3.4
    for f in walls(b,p):
        nb=round(f.w/3.15); 
        if f.i==0: shops(f,0,f.w,4,l,gh,aw=(0,None,3,1),m="plaster",mc=(1,1,1,1),pier=.5)
        else: f.mat(0,0,f.w,gh,"brick",0,AO,W4)
        if f.i==0 and l<2: [f.tile(i*6.3,gh,(i+1)*6.3,H,(24,8,24,12)[i],4,1,i*2,1,2,1,0,((1,1,1,1),(1,1,1,.2),(.86,.80,.70,0),(1.,1,1,.5))[i]) for i in range(4)]
        elif f.i%2 and l<2: f.mat(0,gh,f.w,H,"brick")
        else: grid(f,gh,1,3.4,8,4,1,nb)
        if l==0 and f.i==2: door(f,6,3.2,3.6,44); door(f,18,3.2,3.6,44,k=1)
    if l==2: cap(b,p,H); return H+1
    f=walls(b,p)[0]; band(b,p,.1,H,H+.9,"plaster",(.9,.9,.9,1),bot=l==0)
    if l==0:
        for i in range(4): x=i*6.3; f.box(x,H-.25+.12*(i%2),x+6.3,H+.15+.3*(i%2),0,.38,"stone",STONE,side=i%2==1); f.box(x+.02,gh-.02,x+6.28,gh+.22,0,.2,"stone",STONE,side=False)
        for i in range(1,4): x=i*6.3; f.box(x-.14,gh,x+.14,H+1.1,0,.16,"brick",W4,bot=False)
        roof_stuff(b,W,D,H+.9,40); block(b,5,7,H+.9,H+2.1,-3,-1.5,"louvre",(1,1,1,0))
    return H+3.6
# name: (function, footprint, category, street sides, tags)
BUILDINGS={"tower_a":(tower_a,(30,30),"tower",["-Z","-X","+X"]),"tower_b":(tower_b,(36,22),"tower",["-Z"]),"office_mid":(office_mid,(30,20),"office",["-Z"]),
 "brick_a":(brick_a,(18.6,15),"oldtown",["-Z"]),"brick_b":(brick_b,(25,17),"oldtown",["-Z"]),"town_house":(town,(12.4,14),"oldtown",["-Z"]),"stone_a":(stone_a,(22.4,19),"oldtown",["-Z"]),"stone_b":(stone_b,(28.8,18),"oldtown",["-Z"]),
 "corner":(corner,(22,22),"corner",["-Z","-X"]),"apartment_a":(apart_a,(25.6,15),"residential",["-Z"]),"apartment_b":(apart_b,(19.2,19),"residential",["-Z"]),"garage":(garage,(34,24),"garage",["-Z"]),
 "warehouse_a":(ware_a,(32,22),"industrial",["-Z"]),"warehouse_b":(ware_b,(24,18),"industrial",["-Z"]),"landmark":(landmark,(40,36),"landmark",["-Z","-X","+X"]),"shop_row":(shoprow,(25.2,13),"retail",["-Z"])}
if __name__=="__main__":
    for n,q in BUILDINGS.items():
        r=[]
        for l in range(3): b=B(); h=q[0](b,l); a=b.out(); r.append(b.tris()); 
        b=B(); h=q[0](b,0); v=b.out()[0]; print("%-12s"%n,r,"h %.1f"%h,"bbox",v.min(0).round(1),v.max(0).round(1))
