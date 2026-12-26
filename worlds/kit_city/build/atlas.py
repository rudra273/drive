"""Facade atlas: tex/facade.png (2048 RGB) + tex/facade_m.png (1024: R window area, G always-on light, B see-through into the room).
Run with Blender's Python (numpy): see build.sh. Cells are 256 px, 8 x 8; the cell table is in README.md."""
import os, sys, zlib, struct
import numpy as np
HERE=os.path.dirname(os.path.abspath(__file__)); RAW=os.path.join(HERE,"raw"); TEX=os.path.join(os.path.dirname(HERE),"tex")
P=512; rs=np.random.RandomState(11); A=np.zeros((2048,2048,3),np.float32); M=np.zeros((2048,2048,3),np.float32)
def write_png(path,a):
    a=(np.clip(a,0,1)*255+.5).astype(np.uint8); h,w,c=a.shape; raw=np.zeros((h,w*c+1),np.uint8); raw[:,0]=1; f=a.reshape(h,-1).astype(np.int16); d=f.copy(); d[:,c:]-=f[:,:-c]; raw[:,1:]=(d&255).astype(np.uint8)
    ch=lambda t,b: struct.pack(">I",len(b))+t+b+struct.pack(">I",zlib.crc32(t+b))
    open(path,"wb").write(b"\x89PNG\r\n\x1a\n"+ch(b"IHDR",struct.pack(">IIBBBBB",w,h,8,2,0,0,0))+ch(b"IDAT",zlib.compress(raw.tobytes(),6))+ch(b"IEND",b""))
def tn(n,beta,seed,lo=1,ax=1.):
    r=np.random.RandomState(seed); f=np.fft.fftfreq(n)*n; q=np.hypot(f[:,None],f[None]*ax); q[0,0]=1; a=np.where(q<lo,0,q**-beta); a[0,0]=0
    h=np.real(np.fft.ifft2(np.fft.fft2(r.randn(n,n))*a)); return (np.argsort(np.argsort(h.ravel())).reshape(n,n)/(n*n)).astype(np.float32)
N1=tn(P,1.6,1); N2=tn(P,.8,2); N3=tn(P,1.1,3,6); ST=tn(P,1.75,4,2,.10)   # clouds, grain, blotches, vertical streaks
def half(a): return (a[::2,::2]+a[1::2,::2]+a[::2,1::2]+a[1::2,1::2])/4
def put(ci,c,m):
    r,k=divmod(ci,8); c=half(c); m=half(m); h,w=c.shape[:2]; A[r*256:r*256+h,k*256:k*256+w]=c; M[r*256:r*256+h,k*256:k*256+w]=m
class T:
    """one tile in metres, origin bottom left, drawn at 2x"""
    def __init__(s,w,h,base,nx=1): s.w=w; s.h=h; s.W=P*nx; s.c=np.broadcast_to(np.asarray(base,np.float32),(P,s.W,3)).copy(); s.m=np.zeros((P,s.W,3),np.float32)
    def sl(s,x0,y0,x1,y1): f=lambda v,l,n:int(np.clip(round(v/l*n),0,n)); return slice(P-f(y1,s.h,P),P-f(y0,s.h,P)),slice(f(x0,s.w,s.W),f(x1,s.w,s.W))
    def r(s,x0,y0,x1,y1,c,m=(0,0,0),g=.0):
        q=s.sl(x0,y0,x1,y1); H,W=s.c[q].shape[:2]
        if not H or not W: return
        n=(np.tile(N2,(1,2))[q]-.5)[...,None]*g; s.c[q]=np.asarray(c,np.float32)*(1+n); s.m[q]=m
    def g(s,x0,y0,x1,y1,a,b,ax=1):
        """multiply by a gradient a -> b (bottom->top or left->right)"""
        q=s.sl(x0,y0,x1,y1); H,W=s.c[q].shape[:2]
        if not H or not W: return
        t=np.linspace(b,a,H)[:,None,None] if ax else np.linspace(a,b,W)[None,:,None]; s.c[q]*=t
    def win(s,x0,y0,x1,y1,fr,fw=.06,nx=1,ys=(),blind=None,k=0,gl=(.085,.105,.125),rev=.10):
        """window with reveal shadow, frame, bars and something behind the glass"""
        s.r(x0-rev*.35,y0-rev*.2,x1+rev*.35,y1+rev*.35,np.array(fr)*.32); s.r(x0,y0,x1,y1,gl,(1,0,1)); r=np.random.RandomState(k+50); H=y1-y0; W=x1-x0
        L=(.78,.74,.66)
        if blind=="roller": y=y1-H*r.uniform(.28,.6); s.r(x0,y,x1,y1,L,(1,0,0),.05); s.r(x0,y,x1,y+.04,(.5,.47,.42),(1,0,0))
        if blind=="full": s.r(x0,y0+H*.04,x1,y1,(.72,.69,.63),(1,0,0),.05)
        if blind=="venetian":
            y=y1-H*r.uniform(.5,.95); v=y
            while v<y1: s.r(x0,v,x1,v+.035,(.70,.70,.68),(1,0,.15)); v+=.062
        if blind=="curtain":
            for a,b in ((x0,x0+W*r.uniform(.2,.34)),(x1-W*r.uniform(.2,.34),x1)):
                q=s.sl(a,y0,b,y1); n=s.c[q].shape[1]; f=.75+.25*np.sin(np.linspace(0,(b-a)*48,n))[None,:,None]; s.c[q]=np.array([.74,.62,.50])*f; s.m[q]=(1,0,.0)
        if blind=="net": q=s.sl(x0,y0,x1,y1); n=s.c[q].shape[1]; s.c[q]=np.array([.60,.60,.58])*(.82+.18*np.sin(np.linspace(0,W*60,n))[None,:,None]); s.m[q]=(1,0,.45)
        if blind=="plants":
            for i in range(5): a=x0+W*(.12+.18*i)+r.uniform(-.04,.04); s.r(a-.07,y0,a+.07,y0+.12,(.42,.22,.14),(1,0,0)); s.r(a-.12,y0+.12,a+.12,y0+.12+r.uniform(.12,.4),(.10,.20,.08),(1,0,.1),.5)
        s.g(x0,y1-.32,x1,y1,1.,.45); s.g(x0,y0,x0+.12,y1,.6,1.,0)
        s.r(x0,y0,x0+fw,y1,fr); s.r(x1-fw,y0,x1,y1,np.array(fr)*.85); s.r(x0,y1-fw,x1,y1,np.array(fr)*.6); s.r(x0,y0,x1,y0+fw*1.2,np.array(fr)*1.08)
        for i in range(1,nx): a=x0+W*i/nx; s.r(a-fw*.4,y0,a+fw*.4,y1,fr)
        for y in ys: a=y0+H*y; s.r(x0,a-fw*.45,x1,a+fw*.45,fr); s.g(x0,a-fw*.45-.05,x1,a-fw*.45,1.,.55)
    def sill(s,x0,x1,y,c,h=.13,k=0):
        s.r(x0,y-h,x1,y,c,g=.12); s.r(x0,y-.03,x1,y,np.array(c)*1.12); s.g(x0,y-h-.16,x1,y-h,1.,.55); r=np.random.RandomState(k+9)
        for i in range(5): a=r.uniform(x0,x1-.05); b=r.uniform(.04,.12); s.g(a,y-h-r.uniform(.4,.9),a+b,y-h,1.,r.uniform(.72,.9))
    def dirt(s,k=.18,seed=0):
        k*=.6
        n=np.roll(ST,(seed*97)%P,1); n2=np.roll(N1,(seed*61)%P,1); f=1-k*np.clip(n*.8-.2,0,1)-k*.6*(n2-.5); s.c*=1+(np.tile(f,(1,s.W//P))[...,None]-1)*(1-s.m[...,:1])
def brick(w,h,a=(.52,.30,.235),b=(.40,.215,.175),mo=(.52,.48,.43),nb=14,nc=44,seed=5):
    r=np.random.RandomState(seed); y,x=np.meshgrid((np.arange(P)+.5)/P*nc,(np.arange(P)+.5)/P*nb,indexing='ij'); row=np.floor(y).astype(int); x=x+(row%2)*.5; k=np.floor(x).astype(int)%nb; t=r.rand(nc,nb)[row,k]; t2=r.rand(nc,nb)[row,k]
    fx=x%1; fy=y%1; e=np.clip(np.minimum(np.minimum(fx,1-fx)*(w/nb),np.minimum(fy,1-fy)*(h/nc))/.009,0,1)
    c=np.array(a)*t[...,None]+np.array(b)*(1-t[...,None]); c=c*(.86+.28*t2[...,None]); c=np.where((t2>.94)[...,None],c*.62,c); c=c*(.88+.24*N2[...,None]); m=np.array(mo)*(.85+.25*N3[...,None]); return (m*(1-e[...,None])+c*e[...,None]).astype(np.float32)
def ashlar(nx=2,ny=5,c=(.66,.62,.54),seed=6,j=.012):
    r=np.random.RandomState(seed); y,x=np.meshgrid((np.arange(P)+.5)/P*ny,(np.arange(P)+.5)/P*nx,indexing='ij'); row=np.floor(y).astype(int); x=x+(row%2)*.5; k=np.floor(x).astype(int)%nx; t=r.rand(ny,nx)[row,k]; fx=x%1; fy=y%1
    d=np.minimum(np.minimum(fx,1-fx)*3.2/nx,np.minimum(fy,1-fy)*3.4/ny); e=np.clip(d/j,0,1); hl=np.where((fy*3.4/ny<.035)&(d>j),1.07,1.)
    q=np.array(c)*(.90+.18*t[...,None])*(.90+.2*N3[...,None])*(.95+.1*N2[...,None])*hl[...,None]; return (q*(.55+.45*e[...,None])).astype(np.float32)
def conc(c=(.56,.55,.53),k=.2): return (np.array(c)*(1-k/2+k*N1[...,None])*(1-k*.3+k*.6*N2[...,None])).astype(np.float32)
WH=(.80,.79,.75); DK=(.13,.14,.15); BL=["roller","curtain",None,"venetian","net","full","plants"]
# ---------------------------------------------------------------- row 1: brick and stone window bays (3.2 x 3.4 m)
BR=brick(3.2,3.4)
for i,bl in enumerate(("roller","curtain",None,"plants")):
    t=T(3.2,3.4,(0,0,0)); t.c[:]=BR; t.dirt(.22,i); x0,x1=.88,2.32; stn=(.66,.62,.55)
    t.r(x0-.18,2.72,x1+.18,3.0,stn,g=.16); t.g(x0-.18,2.72,x1+.18,2.80,.75,1.)
    if i%2: t.r(1.5,2.70,1.7,3.06,np.array(stn)*1.08,g=.12)
    t.win(x0,.82,x1,2.72,WH if i!=2 else (.16,.20,.18),.065,1 if i%2 else 2,(.5,),bl,i); t.sill(x0-.14,x1+.14,.82,stn,k=i)
    if i==2: t.r(1.05,.84,1.75,1.28,(.62,.62,.60)); [t.r(1.1,.9+.055*q,1.55,.92+.055*q,(.30,.30,.30)) for q in range(6)]; t.g(1.0,.55,1.8,.84,1.,.5)   # window air conditioner
    put(8+i,t.c,t.m)
SB=ashlar()
for i,bl in enumerate(("curtain","venetian","net",None)):
    t=T(3.2,3.4,(0,0,0)); t.c[:]=SB; t.dirt(.2,i+4); x0,x1=.80,2.40; c=(.74,.70,.62)
    t.r(x0-.2,.55,x1+.2,3.0,c,g=.1); t.g(x0-.2,.55,x0-.14,3.0,1.15,.8,0); t.g(x1+.14,.55,x1+.2,3.0,.95,.6,0); t.r(x0-.28,2.92,x1+.28,3.06,np.array(c)*1.08,g=.1); t.g(x0-.28,2.74,x1+.28,2.92,1.,.62)
    t.win(x0,.62,x1,2.74,DK if i%2 else (.20,.25,.22),.06,2,(.72,),bl,i+9); t.sill(x0-.26,x1+.26,.62,c,.15,i+4); put(12+i,t.c,t.m)
# ---------------------------------------------------------------- row 2: curtain wall (3.2 x 3.8 m), ribbon windows
for i in range(4):
    t=T(3.2,3.8,(.10,.12,.14)); t.r(0,.0,3.2,.95,(.15,.19,.225),(0,0,0),.05); t.g(0,.0,3.2,.95,.8,1.1); t.r(0,.95,3.2,3.8,(.07,.095,.12),(1,0,1))
    r=np.random.RandomState(i+70)
    for p in range(2):
        x=1.6*p
        if (i,p) in ((0,1),(1,0),(3,0),(3,1)):
            y=3.8-r.uniform(.5,2.2)
            v=y
            while v<3.75: t.r(x,v,x+1.6,v+.045,(.46,.47,.47),(1,0,.35)); v+=.085
        if i==2 and p==1: t.r(x+.1,.95,x+1.5,1.75,(.13,.10,.08),(1,0,.0),.3)   # desks against the glass
    t.g(0,3.45,3.2,3.8,1.,.55); al=(.52,.54,.56)
    for x in (0,1.6,3.2): t.r(x-.045,0,x+.045,3.8,al); t.g(x+.045,0,x+.13,3.8,.55,1.,0)
    t.r(0,.91,3.2,.97,np.array(al)*.95); t.r(0,0,3.2,.04,np.array(al)*.55); t.r(0,3.76,3.2,3.8,np.array(al)*.55)
    put(16+i,t.c,t.m)
CP=conc((.66,.65,.62),.16)
for i,bl in enumerate(("venetian",None,"roller","net")):
    t=T(3.2,3.6,(0,0,0)); t.c[:]=CP; t.dirt(.28,i+8); t.r(0,1.0,3.2,2.9,DK); t.win(.05,1.05,1.6,2.86,DK,.05,1,(),bl,i+20,rev=0); t.win(1.6,1.05,3.15,2.86,DK,.05,1,(.7,) if i==1 else (),(bl if i in(0,3) else None),i+30,rev=0)
    t.r(0,.93,3.2,1.02,(.50,.51,.52)); t.g(0,.72,3.2,.93,1.,.62); t.g(0,2.9,3.2,3.02,.72,1.); [t.r(x,0,x+.02,.93,(.33,.32,.31)) for x in (0,3.18)]; t.r(0,3.3,3.2,3.32,(.40,.39,.37)); put(20+i,t.c,t.m)
# ---------------------------------------------------------------- row 3: rendered apartment walls: windows, balcony doors
PL=conc((.72,.70,.65),.12)
for i,bl in enumerate(("curtain","roller","full","net")):
    t=T(3.2,3.1,(0,0,0)); t.c[:]=PL; t.dirt(.24,i+12); x0,x1=(.7,2.5) if i%2 else (.95,2.25); t.r(x0-.1,.72,x1+.1,2.62,(.80,.78,.73),g=.06); t.win(x0,.82,x1,2.52,(.72,.72,.70) if i!=1 else DK,.07,2,(),bl,i+40); t.sill(x0-.1,x1+.1,.82,(.6,.6,.58),.07,i+12)
    if i==3: t.r(2.62,1.9,3.05,2.35,(.66,.66,.64)); t.r(2.67,1.95,2.9,2.3,(.32,.32,.33)); t.g(2.6,1.6,3.05,1.9,1.,.7)
    put(24+i,t.c,t.m)
for i,bl in enumerate(("curtain","net",None,"venetian")):
    t=T(3.2,3.1,(0,0,0)); t.c[:]=PL*np.array([.86,.86,.86]); t.g(0,2.3,3.2,3.1,1.,.55); t.win(.45,.08,2.75,2.45,DK if i%2 else (.70,.70,.68),.075,2,(),bl,i+60)
    if i!=1: t.r(2.86,1.95,3.0,2.2,(.95,.86,.62),(0,.8,0)); t.g(2.8,1.5,3.1,1.95,.95,1.25)
    if i==2: t.r(.5,.08,.95,.75,(.40,.23,.15),g=.3); t.r(.42,.6,1.05,1.35,(.12,.24,.09),g=.7)
    put(28+i,t.c,t.m)
# ---------------------------------------------------------------- row 4: shopfronts (6.0 x 3.6 m)
def poster(t,x,y,w,h,k): r=np.random.RandomState(k); a=r.uniform(.2,.9,3); t.r(x,y,x+w,y+h,a,(.6,0,0)); t.r(x+.04,y+h*.55,x+w-.04,y+h*.72,1-a*.6,(.6,0,0)); t.r(x+.04,y+h*.2,x+w*.6,y+h*.3,1-a*.7,(.6,0,0))
def door(t,x0,x1,h,fr,kick=.25,g=(.09,.11,.13)):
    t.r(x0-.05,0,x1+.05,h+.06,np.array(fr)*.35); t.r(x0,0,x1,h,fr); t.r(x0+.11,kick,x1-.11,h-.12,g,(1,0,1)); t.g(x0+.11,h-.4,x1-.11,h-.12,1.,.55); t.r(x1-.17,.85,x1-.12,1.45,(.75,.68,.50)); t.r(x0,0,x1,.06,(.30,.29,.28))
fr=np.array((.17,.27,.23)); t=T(6,3.6,fr,2)                                   # classic painted timber front
for x in (0,5.72): t.r(x,0,x+.28,3.6,fr*1.15); t.g(x,0,x+.05,3.6,1.3,1.,0); t.g(x+.22,0,x+.28,3.6,1.,.6,0); t.r(x+.07,.35,x+.21,3.1,fr*.8)
for a,b in ((.36,2.42),(3.58,5.64)):
    t.r(a,.62,b,2.62,(.085,.10,.115),(1,0,1)); t.r(a,2.74,b,3.36,(.085,.10,.115),(1,0,1)); t.g(a,3.0,b,3.36,1.,.5); t.r(a+.1,.12,b-.1,.5,fr*.72); t.r(a+.1,.47,b-.1,.5,fr*1.4); t.r(a,.55,b,.64,fr*1.35); [t.r(a+(b-a)*q/3-.03,.62,a+(b-a)*q/3+.03,3.36,fr*1.1) for q in (1,2)] if a<1 else t.r((a+b)/2-.03,2.62,(a+b)/2+.03,3.36,fr*1.1)
door(t,2.56,3.44,2.55,fr*1.2,.55); t.r(2.5,2.74,3.5,3.36,(.085,.10,.115),(1,0,1)); t.r(2.62,2.86,3.38,3.2,(.88,.80,.56),(.7,0,0)); poster(t,.6,.72,.42,.6,3); t.r(0,3.38,6,3.6,fr*.7); t.g(0,3.2,6,3.6,1.,.6); t.dirt(.1,1); put(32,t.c,t.m)
al=np.array((.20,.21,.225)); t=T(6,3.6,al,2)                                  # modern full-height glass
t.r(.1,.18,5.9,3.4,(.075,.095,.115),(1,0,1)); t.g(.1,3.0,5.9,3.4,1.,.5)
for x in (1.95,3.05,4.1): t.r(x-.03,.0,x+.03,3.5,al*1.7)
t.r(.1,2.55,5.9,2.62,al*1.7); t.r(0,0,6,.2,(.42,.41,.40),g=.12); t.r(1.98,.02,3.02,.2,(.14,.14,.14)); t.r(2.50,.2,2.53,2.55,al*1.5); [t.r(x,.9,x+.04,1.7,(.72,.72,.70)) for x in (2.42,2.58)]; t.r(.1,1.28,1.92,1.36,(.80,.80,.80),(.8,0,.3)); t.r(4.13,1.28,5.9,1.36,(.80,.80,.80),(.8,0,.3)); poster(t,4.3,1.5,.7,.95,8); poster(t,5.1,1.5,.6,.95,12); t.r(0,3.42,6,3.6,al*.7); put(34,t.c,t.m)
fr=np.array((.36,.22,.13)); t=T(6,3.6,fr,2)                                  # cafe / restaurant: folding timber doors, tiles below
x=.14
while x<5.8:
    b=x+.94
    if abs(x-2.96)<.1: door(t,x+.04,b-.04,2.7,fr*1.2,.35)
    else: t.r(x+.05,.95,b-.05,2.72,(.09,.095,.10),(1,0,1)); t.r(x+.05,.1,b-.05,.86,(.10,.24,.27),g=.1); [t.r(x+.05,.1+.127*q,b-.05,.112+.127*q,(.45,.47,.44)) for q in range(6)]; [t.r(x+.05+.14*q,.1,x+.06+.14*q,.86,(.45,.47,.44)) for q in range(6)]
    t.r(x+.05,2.84,b-.05,3.36,(.09,.095,.10),(1,0,1)); t.g(x-.02,0,x+.02,3.5,.5,.8,0); x+=.94
t.r(0,2.72,6,2.82,fr*1.3); t.g(0,3.1,6,3.6,1.,.55); t.r(4.0,1.1,4.7,1.9,(.06,.07,.06),(1,0,0)); [t.r(4.08,1.2+.11*q,4.08+.3+.25*(q%3)/2,1.24+.11*q,(.75,.74,.68),(1,0,0)) for q in range(6)]; put(36,t.c,t.m)
t=T(6,3.6,(.42,.42,.42),2)                                                   # closed: roller shutter
y=.1
while y<3.3: t.r(.2,y,4.5,y+.09,(.55,.555,.56),g=.12); t.g(.2,y,4.5,y+.09,.62,1.12); y+=.09
t.r(0,0,.2,3.6,(.30,.31,.33)); t.r(4.5,0,4.7,3.6,(.30,.31,.33)); t.r(.2,3.2,4.5,3.6,(.36,.37,.39)); t.g(.2,3.0,4.5,3.2,1.,.6); t.r(.2,.02,4.5,.12,(.20,.20,.21)); t.r(2.1,.35,2.6,.42,(.15,.15,.15)); t.r(4.7,0,6,3.6,(.24,.25,.27)); door(t,4.85,5.85,2.6,(.28,.30,.34),.3); t.r(4.8,2.75,5.9,3.4,(.08,.10,.12),(1,0,1)); t.dirt(.34,3)
for x,y,w,c in ((.8,1.2,.5,(.75,.72,.6)),(1.35,1.1,.4,(.55,.3,.3)),(3.4,1.3,.45,(.5,.6,.7))): t.r(x,y,x+w,y+w*1.35,c,g=.2); t.r(x+.05,y+w*.8,x+w*.8,y+w,np.array(c)*.4)
put(38,t.c,t.m)
# ---------------------------------------------------------------- row 5: doors and ground-floor bays
GR=conc((.20,.20,.21),.35)
t=T(3.2,4.0,(0,0,0)); t.c[:]=GR*1.2; t.r(.15,.0,3.05,3.7,(.075,.095,.115),(1,0,1)); t.g(.15,3.3,3.05,3.7,1.,.5); br=(.58,.48,.32)
for x in (.15,.85,1.6,2.35,3.05): t.r(x-.03,0,x+.03,3.7,br)
t.r(.15,2.45,3.05,2.55,br); t.r(.15,3.64,3.05,3.72,br); t.r(.15,0,3.05,.10,br); [t.r(x,.8,x+.05,1.8,(.86,.80,.62)) for x in (1.48,1.67)]; put(40,t.c,t.m)
t=T(3.2,4.0,(0,0,0)); t.c[:]=SB*np.array([1.02,1.02,1.02]); t.dirt(.2,2); c=np.array((.76,.72,.64)); t.r(.62,0,2.58,3.55,c,g=.1); t.g(.62,0,.75,3.55,1.12,.9,0); t.r(.5,3.4,2.7,3.62,c*1.08,g=.1); t.g(.5,3.15,2.7,3.4,1.,.6); w=np.array((.12,.20,.17)); t.r(.85,.12,2.35,3.2,w*.4); t.r(.92,2.45,2.28,3.1,(.09,.10,.11),(1,0,.4)); t.r(1.58,2.45,1.62,3.1,w); t.r(.92,.14,1.585,2.36,w); t.r(1.615,.14,2.28,2.36,w)
for a in (.92,1.615):
    for y0,y1 in ((.3,.95),(1.1,2.2)): t.r(a+.1,y0,a+.565,y1,w*.6); t.r(a+.13,y0+.03,a+.535,y1-.03,w*1.25); t.g(a+.13,y0+.03,a+.535,y1-.03,1.1,.8)
t.r(1.5,1.02,1.55,1.12,(.85,.72,.40)); t.r(1.65,1.02,1.70,1.12,(.85,.72,.40)); t.r(.55,0,2.65,.13,(.52,.50,.46)); [t.r(x,2.2,x+.16,2.6,(1,.88,.62),(0,1,0)) for x in (.36,2.68)]; t.g(.2,1.5,.7,2.2,1.,1.3); t.g(2.5,1.5,3.0,2.2,1.,1.3); put(41,t.c,t.m)
t=T(3.2,3.6,(0,0,0)); t.c[:]=PL*np.array([.62,.60,.58]); t.dirt(.2,5); t.r(.4,0,2.8,2.95,(.16,.17,.18)); t.r(.5,.08,1.2,2.85,(.09,.10,.11),(1,0,1)); door(t,1.3,2.3,2.5,(.20,.22,.24),.2); t.r(1.3,2.6,2.3,2.85,(.09,.10,.11),(1,0,1)); t.r(2.4,.08,2.7,2.85,(.30,.31,.32)); [t.r(2.44,1.1+.1*q,2.66,1.17+.1*q,(.70,.70,.68)) for q in range(8)]; t.r(.3,2.95,2.9,3.12,(.30,.31,.32)); t.r(1.2,2.90,2.4,2.96,(1,.93,.78),(0,1,0)); t.g(.3,2.6,2.9,2.9,1.,1.4); put(42,t.c,t.m)
t=T(4,4,(.36,.37,.38)); t.r(.2,0,3.8,3.7,(.45,.47,.48)); y=0
while y<3.6: t.r(.25,y,3.75,y+.3,(.56,.58,.59),g=.08); t.g(.25,y,3.75,y+.3,.80,1.08); t.r(.25,y,3.75,y+.02,(.24,.25,.26)); y+=.3
[t.r(.6+.75*q,1.85,1.05+.75*q,2.05,(.09,.10,.11),(1,0,.2)) for q in range(4)]; [t.r(x,0,x+.18,1.2,(.80,.65,.10)) for x in (.02,3.8)]; [t.r(x,.3*q+.1,x+.18,.3*q+.22,(.1,.1,.1)) for q in range(4) for x in (.02,3.8)]; t.g(.2,3.4,3.8,3.7,1.,.5); t.dirt(.3,6); put(43,t.c,t.m)
t=T(3.2,3.6,(0,0,0)); t.c[:]=BR*np.array([.85,.85,.85]); t.dirt(.3,7); t.r(.85,0,1.95,2.35,(.18,.19,.20)); t.r(.92,.05,1.88,2.28,(.30,.33,.36),g=.1); t.r(1.7,1.0,1.8,1.2,(.7,.7,.7)); t.r(1.05,1.9,1.75,2.1,(.62,.56,.2)); t.r(1.15,2.55,1.65,2.72,(1,.82,.5),(0,1,0)); t.g(.7,2.35,2.1,2.55,1.,1.4); t.r(2.3,.9,2.8,1.7,(.5,.5,.49)); t.r(2.35,.95,2.75,1.65,(.42,.42,.41)); t.r(2.52,0,2.58,.9,(.4,.4,.4)); t.r(2.45,1.7,2.52,3.6,(.42,.42,.42)); put(44,t.c,t.m)
t=T(6,3.1,(0,0,0)); t.c[:]=conc((.50,.49,.47),.25); t.dirt(.35,8); t.r(0,1.05,6,2.62,(.10,.10,.10),(1,0,1)); t.g(0,2.3,6,2.62,1.,.4); t.r(0,1.0,6,1.07,(.60,.59,.56)); t.r(0,1.32,6,1.37,(.42,.42,.42)); t.r(0,1.6,6,1.65,(.42,.42,.42)); t.r(-.0,0,.25,3.1,(.46,.45,.43)); t.r(5.75,0,6,3.1,(.46,.45,.43)); t.g(.25,0,.5,3.1,.6,1.,0); put(45,t.c,t.m)
t=T(4,3.4,(0,0,0)); t.c[:]=BR; t.dirt(.35,9); t.r(.4,.55,3.6,3.05,(.10,.11,.11)); t.r(.3,2.95,3.7,3.2,(.50,.46,.41),g=.15); r=np.random.RandomState(3)
for i in range(7):
    for j in range(5): q=r.rand(); x=.45+.445*i; y=.6+.47*j; t.r(x,y,x+.41,y+.43,(.10,.12,.13) if q<.6 else ((.26,.30,.31) if q<.9 else (.34,.30,.24)),(1,0,1 if q<.45 else .15))
t.g(.4,2.7,3.6,3.05,1.,.5); t.sill(.3,3.7,.55,(.55,.51,.46),.12,3); put(46,t.c,t.m)
t=T(3.2,1.1,(.07,.075,.08)); [t.r(.0+.1*q+.03,.06,.1*q+.065,1.02,(.36,.37,.39)) for q in range(32)]; t.r(0,1.0,3.2,1.1,(.52,.53,.55)); t.r(0,0,3.2,.08,(.34,.35,.37)); [t.r(x-.03,0,x+.03,1.1,(.46,.47,.49)) for x in (0,1.6,3.2)]; put(47,t.c,t.m)
# ---------------------------------------------------------------- row 6: tiling materials (3.2 m)
Z=np.zeros((P,P,3),np.float32)
def matl(i,c): put(i,np.asarray(c,np.float32),Z)
t=T(3.2,3.4,(0,0,0)); t.c[:]=BR; matl(48,t.c*(1-.18*np.clip(ST*.8-.2,0,1)-.12*(N1-.5))[...,None]); matl(49,SB*(1-.18*np.clip(ST*.8-.2,0,1))[...,None]); c=conc((.57,.56,.54),.22); q=np.minimum(np.arange(P),P-np.arange(P)); c*=np.where(q<3,.62,1.)[:,None,None]*np.where(q<3,.62,1.)[None,:,None]; matl(50,c*(1-.22*np.clip(ST*.8-.2,0,1))[...,None])
x=np.arange(P)/P*16; c=(.72+.28*np.sin(x*2*np.pi))[None,:,None]*np.array([.58,.60,.61])*(.88+.2*N3[...,None]); ru=np.clip(ST*N1*2.2-1.05,0,1)[...,None]; matl(51,c*(1-ru)+np.array([.42,.26,.16])*ru*(.7+.3*np.sin(x*2*np.pi))[None,:,None])
s=((np.arange(P)*8//P)%2)[None,:,None]; matl(52,np.where(s>0,.90,.42)*np.ones((P,P,3))*(.93+.12*N3[...,None])); matl(53,PL); matl(54,GR*(1+.9*np.clip(N2-.86,0,1)[...,None]*3)); y=(np.arange(P)/P*24)%1; matl(55,(.22+.5*y)[:,None,None]*np.array([.80,.82,.84])*np.ones((P,P,1))*(.95+.1*N2[...,None]))
# ---------------------------------------------------------------- row 7: fascias
S=np.frombuffer(open(os.path.join(RAW,"signs.rgb"),"rb").read(),np.uint8).reshape(256,2048,3)/255.; A[1792:]=S; M[1792:,:,1]=np.clip(S.max(-1),0,1)
# ---------------------------------------------------------------- row 0: rooms, seen in perspective through the window plane (shader: K)
K=.6
def room(ci,back,side,ceil,floor,cards=(),fall=.35,seed=0):
    y,x=np.meshgrid(1-(np.arange(P)+.5)/P,(np.arange(P)+.5)/P,indexing='ij'); dx=(x-.5)*K; dy=(y-.5)*K   # camera 1/K in front of the window
    with np.errstate(divide='ignore',invalid='ignore'):
        tx=np.where(dx>0,(1-x)/dx,np.where(dx<0,-x/dx,9e9)); ty=np.where(dy>0,(1-y)/dy,np.where(dy<0,-y/dy,9e9)); z=np.minimum(np.minimum(tx,ty),1.)
    X=np.clip(x+dx*z,0,1); Y=np.clip(y+dy*z,0,1); im=np.zeros((P,P,3)); f=np.where(z>=1,0,np.where(tx<ty,1,np.where(dy>0,2,3)))
    for k,fn in enumerate((lambda:back(X,Y),lambda:side(z,Y,X>.5),lambda:ceil(X,z),lambda:floor(X,z))): im=np.where((f==k)[...,None],fn(),im)
    im=im*(1-fall*z[...,None]*np.where(f==0,1,.8)[...,None]); im*=np.where(f==1,.86,1.)[...,None]
    for zc,fn in sorted(cards,key=lambda q:-q[0]):
        Xc=x+dx*zc; Yc=y+dy*zc; c,a=fn(Xc,Yc); a=np.asarray(a,float)*((Xc>0)&(Xc<1)&(Yc>0)&(Yc<1)); im=im*(1-a[...,None])+np.asarray(c)*a[...,None]
    im=half(im*(.96+.08*N2[...,None])); r,k=divmod(ci,8); A[r*256:r*256+256,k*256:k*256+256]=np.clip(im,0,1)
C=lambda c:np.array(c,float)
def col(c,X): return C(c)*np.ones(X.shape+(1,))
def pick(c,X,Y,x0,y0,x1,y1,v): return np.where(((X>x0)&(X<x1)&(Y>y0)&(Y<y1))[...,None],v,c)
def shelf(c,X,Y,x0,y0,x1,y1,nx,ny,seed,sat=.7,fr=(.25,.18,.12),hmin=.45):
    r=np.random.RandomState(seed); u=(X-x0)/(x1-x0)*nx; v=(Y-y0)/(y1-y0)*ny; i=np.clip(u.astype(int),0,nx-1); j=np.clip(v.astype(int),0,ny-1); q=r.rand(ny,nx,3); g=q.mean(-1,keepdims=True); q=(g+(q-g)*sat)*C((1.0,.86,.72))*.85+.08; h=r.uniform(hmin,.88,(ny,nx))[j,i]
    ok=((X>x0)&(X<x1)&(Y>y0)&(Y<y1)); it=ok&(v%1>.08)&(v%1<h)&(u%1>.08); return np.where(ok[...,None],np.where(it[...,None],q[j,i],C(fr)*(.6+.4*(v%1<.08))[...,None]),c)
def person(cx,h,top,leg,sk=(.72,.52,.42)):
    def f(X,Y):
        w=h*.13; hd=((X-cx)**2+(Y-h*.93)**2)<(h*.062)**2; t=(abs(X-cx)<w*(1-.25*(Y<h*.55)))&(Y>h*.47)&(Y<h*.86); l=(abs(abs(X-cx)-w*.42)<w*.36)&(Y<h*.48); c=np.where(hd[...,None],C(sk),np.where(t[...,None],C(top),C(leg))); return c,(hd|t|l)
    return f
def table(cx,w,h,c=(.36,.22,.13)):
    return lambda X,Y:(col(c,X)*np.where(Y>h-.03,1.4,.6)[...,None],((abs(X-cx)<w)&(Y<h)&(Y>h-.03))|((abs(X-cx)<.012)&(Y<h)))
def lamp(cx,y,r,c=(1.,.86,.58)): return lambda X,Y:(col(c,X),((X-cx)**2+(Y-y)**2<r*r)|((abs(X-cx)<.004)&(Y>y)))
def dots(X,z,nx,nz,r,base,on): u=(X*nx)%1-.5; v=(z*nz)%1-.5; d=np.hypot(u/nx*2.2,v/nz*2.); return np.where((d<r)[...,None],C(on),C(base)*(1+.5*np.exp(-d*9))[...,None])
def rects(X,z,nx,nz,base,on): u=(X*nx)%1; v=(z*nz)%1; return np.where(((abs(u-.5)<.30)&(abs(v-.5)<.36))[...,None],C(on),C(base)*np.where((np.minimum((u*2)%1,(v*2)%1)<.04)[...,None],.8,1.))
wood=lambda X,z,c:C(c)*(.8+.25*((X*14).astype(int)*37%11/11.))[...,None]*(1-.1*((X*14)%1<.06))[...,None]
def cafe_b(X,Y): c=C((.44,.25,.16))*(1.25-.5*Y)[...,None]; c=shelf(c,X,Y,.12,.46,.62,.80,18,3,1,.9,(.62,.42,.20)); c=pick(c,X,Y,.68,.50,.95,.82,C((.06,.07,.06))); c=shelf(c,X,Y,.70,.53,.93,.79,3,7,2,.1,(.06,.07,.06),.25); c=pick(c,X,Y,.05,.0,.72,.34,C((.30,.17,.10))); return pick(c,X,Y,.05,.32,.72,.36,C((.80,.66,.46)))
room(0,cafe_b,lambda z,Y,R:pick(C((.60,.34,.22))*(1.1-.35*Y)[...,None],z,Y,.3,.45,.65,.75,C((.80,.72,.52))),lambda X,z:dots(X,z,3,3,.10,(.20,.13,.10),(1,.88,.6)),lambda X,z:wood(X,z,(.42,.26,.15)),[(.85,person(.45,.52,(.85,.84,.8),(.1,.1,.1))),(.55,person(.27,.46,(.20,.28,.42),(.12,.12,.16))),(.6,table(.30,.10,.24)),(.3,table(.74,.13,.25)),(.33,person(.88,.42,(.55,.16,.14),(.14,.14,.18))),(.4,lamp(.3,.74,.04)),(.4,lamp(.72,.74,.04)),(.7,lamp(.5,.72,.03))])
def cl_b(X,Y): c=C((.88,.85,.80))*np.ones(X.shape+(1,)); c=shelf(c,X,Y,.06,.10,.44,.62,16,2,5,.35,(.78,.74,.68),.7); c=pick(c,X,Y,.54,.0,.92,.42,C((.55,.42,.30))); return pick(c,X,Y,.56,.52,.90,.80,C((.96,.92,.85)))
def rack(cx,w,h,s):
    q=np.random.RandomState(s).uniform(.1,.85,(12,3)); return lambda X,Y:(q[np.clip(((X-cx+w)/(2*w)*12).astype(int),0,11)]*np.where(Y>h-.02,.3,1.)[...,None],(abs(X-cx)<w)&(Y<h)&(Y>h*.35))
room(1,cl_b,lambda z,Y,R:shelf(C((.86,.83,.78))*np.ones(Y.shape+(1,)),z,Y,.1,.12,.9,.62,18,2,6,.4,(.74,.70,.64),.7),lambda X,z:dots(X,z,5,4,.085,(.72,.70,.66),(1,.98,.92)),lambda X,z:wood(X,z,(.62,.52,.42)),[(.55,person(.14,.60,(.72,.16,.20),(.12,.12,.15),(.85,.83,.8))),(.6,person(.40,.60,(.16,.20,.34),(.65,.60,.52),(.85,.83,.8))),(.62,rack(.64,.15,.36,3)),(.68,rack(.30,.14,.34,4)),(.5,person(.86,.60,(.86,.80,.70),(.30,.34,.44),(.85,.83,.8)))],.25)
def gr_b(X,Y): return pick(shelf(C((.86,.90,.90))*np.ones(X.shape+(1,)),X,Y,.02,.05,.98,.66,26,5,7,1.1,(.82,.84,.84),.55),X,Y,.02,.68,.98,.82,C((.16,.52,.28)))
room(2,gr_b,lambda z,Y,R:shelf(C((.86,.90,.90))*np.ones(Y.shape+(1,)),z,Y,.05,.05,.98,.66,20,5,8,1.1,(.80,.83,.83),.55),lambda X,z:np.where(((abs((X*3)%1-.5)<.10)&((z*3)%1<.86))[...,None],C((1,1,.97)),C((.76,.80,.80))),lambda X,z:C((.70,.72,.70))*np.where((np.minimum((X*8)%1,(z*8)%1)<.04)[...,None],.8,1.),[(.45,lambda X,Y:(shelf(col((.6,.6,.6),X),X,Y,.36,.0,.64,.42,9,4,12,1.1,(.75,.77,.77)),(X>.36)&(X<.64)&(Y<.42))),(.3,person(.78,.50,(.30,.42,.30),(.16,.18,.26)))],.2)
def bk_b(X,Y): return shelf(C((.40,.28,.18))*np.ones(X.shape+(1,)),X,Y,.03,.04,.97,.80,44,6,9,.8,(.36,.22,.13),.62)
room(3,bk_b,lambda z,Y,R:shelf(C((.40,.28,.18))*np.ones(Y.shape+(1,)),z,Y,.04,.04,.96,.80,36,6,10,.8,(.36,.22,.13),.62),lambda X,z:dots(X,z,4,3,.10,(.52,.46,.38),(1,.92,.74)),lambda X,z:wood(X,z,(.48,.33,.20)),[(.3,lambda X,Y:(shelf(col((.4,.28,.18),X),X,Y,.18,.0,.56,.26,14,2,14,.9,(.40,.26,.15),.6),(X>.18)&(X<.56)&(Y<.26))),(.55,person(.72,.50,(.62,.56,.44),(.18,.20,.30)))])
def of_b(X,Y): c=C((.70,.72,.72))*np.ones(X.shape+(1,)); c=pick(c,X,Y,.08,.0,.36,.66,C((.40,.32,.25))); c=pick(c,X,Y,.46,.36,.90,.68,C((.86,.90,.92))); return pick(c,X,Y,.50,.42,.72,.62,C((.30,.48,.66)))
def desks(h,s):
    r=np.random.RandomState(s).rand(5)
    def f(X,Y): i=(X*5).astype(int).clip(0,4); u=(X*5)%1; m=(abs(u-.5)<.27)&(Y>h+.03)&(Y<h+.16); d=(Y<h)&(Y>h-.035)|((Y<h)&(u<.05)); hd=((u-.5)/5)**2+(Y-h-.17)**2<.0016; hd&=r[i]>.45; return np.where(m[...,None],np.where((r[i]>.5)[...,None],C((.45,.62,.80)),C((.07,.08,.09))),np.where(hd[...,None],C((.20,.15,.12)),C((.60,.56,.50)))),m|d|hd
    return f
room(4,of_b,lambda z,Y,R:pick(C((.68,.70,.70))*np.ones(Y.shape+(1,)),z,Y,.2,.35,.8,.7,C((.50,.60,.66))),lambda X,z:rects(X,z,4,4,(.62,.64,.64),(1,1,.98)),lambda X,z:C((.30,.33,.37))*np.ones(X.shape+(1,)),[(.35,desks(.24,1)),(.75,desks(.24,2))],.2)
def lo_b(X,Y): c=C((.60,.44,.28))*(.85+.2*((X*16)%1<.5))[...,None]; c=pick(c,X,Y,.30,.0,.70,.26,C((.82,.78,.70))); c=pick(c,X,Y,.36,.5,.64,.62,C((1.,.93,.76))); [c:=pick(c,X,Y,a,.0,a+.10,.52,C((.70,.70,.68))) for a in (.06,.84)]; return c
room(5,lo_b,lambda z,Y,R:C((.78,.72,.62))*(1-.25*((z*4)%1<.04))[...,None],lambda X,z:np.where((abs(X-.5)<.035)|(abs(abs(X-.5)-.36)<.02),1,0)[...,None]*C((1,.95,.82))+np.where((abs(X-.5)<.035)|(abs(abs(X-.5)-.36)<.02),0,1)[...,None]*C((.66,.58,.46)),lambda X,z:C((.52,.48,.42))*np.where((np.minimum((X*5)%1,(z*5)%1)<.03)[...,None],.75,1.),[(.8,person(.5,.44,(.15,.16,.20),(.1,.1,.1))),(.25,lambda X,Y:(col((.14,.28,.10),X)*(.6+.8*N2)[...,None],((X-.12)**2/.006+(Y-.30)**2/.03<1)|((abs(X-.12)<.05)&(Y<.14))))],.3)
def lv_b(X,Y): c=C((.72,.60,.46))*(1.1-.2*abs(X-.5))[...,None]; c=pick(c,X,Y,.10,.48,.32,.74,C((.32,.40,.46))); c=pick(c,X,Y,.12,.50,.30,.72,C((.72,.58,.40))); c=shelf(c,X,Y,.68,.08,.94,.78,9,5,20,.6,(.34,.22,.14)); return pick(c,X,Y,.40,.30,.62,.52,C((.12,.14,.18)))
room(6,lv_b,lambda z,Y,R:C((.68,.56,.43))*(1.1-.25*Y)[...,None],lambda X,z:C((.80,.74,.64))*(1+.35*np.exp(-((X-.5)**2+(z-.5)**2)*14))[...,None],lambda X,z:wood(X,z,(.40,.26,.16)),[(.5,lamp(.5,.84,.075,(1,.92,.72))),(.55,lambda X,Y:(col((.42,.20,.18),X)*np.where(Y>.22,1.15,.8)[...,None],(X>.16)&(X<.56)&(Y<.34-.12*((X>.22)&(X<.50))))),(.4,lamp(.80,.52,.06,(1,.86,.55)))])
def ga_b(X,Y): c=C((.44,.43,.40))*np.ones(X.shape+(1,)); return np.where((abs((X*3)%1-.5)<.05)[...,None],C((.60,.56,.46)),c)
def cars(X,Y):
    i=(X*4).astype(int).clip(0,3); u=(X*4)%1; r=np.random.RandomState(5).uniform(.12,.75,(4,3)); r=r.mean(-1,keepdims=True)*.6+r*.4; b=(abs(u-.5)<.42)&(Y<.27)&(Y>.06); g=(abs(u-.5)<.42-(Y-.27)*1.6)&(Y>=.27)&(Y<.40); w=g&(abs(u-.5)<.36-(Y-.27)*1.6)&(Y<.38); l=b&(abs(abs(u-.5)-.34)<.06)&(abs(Y-.21)<.025); return np.where(l[...,None],C((.7,.1,.08)),np.where(w[...,None],C((.10,.12,.14)),r[i])),(b|g)&(np.array([1,1,0,1])[i]>0)
room(7,ga_b,lambda z,Y,R:C((.46,.45,.42))*np.where((abs(Y-.2)<.06)[...,None],C((1.2,1.05,.4)),1.),lambda X,z:np.where(((abs((X*2)%1-.5)<.05)&((z*2)%1<.6))[...,None],C((1,1,.92)),C((.40,.39,.37))),lambda X,z:C((.34,.34,.33))*np.where((abs((X*4)%1)<.03)[...,None],2.,1.),[(.7,cars)],.4)
write_png(os.path.join(TEX,"facade.png"),A); write_png(os.path.join(TEX,"facade_m.png"),half(M)); print("atlas ok")
