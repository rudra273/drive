"""tex/village.png: 28 layers of 256 px (7 x 4 sheet, imported as a texture array). Run with Blender's Python (numpy). Layer list: kitn.py"""
import sys, os; sys.dont_write_bytecode=True; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from kitn import *
P=512; rs=np.random.RandomState(3)
def tn(beta,seed,lo=1,ax=1.,n=P):
    r=np.random.RandomState(seed); f=np.fft.fftfreq(n)*n; q=np.hypot(f[:,None],f[None]*ax); q[0,0]=1; a=np.where(q<lo,0,q**-beta); a[0,0]=0
    h=np.real(np.fft.ifft2(np.fft.fft2(r.randn(n,n))*a)); return (np.argsort(np.argsort(h.ravel())).reshape(n,n)/(n*n)).astype(np.float32)
N1=tn(1.6,1); N2=tn(.8,2); N3=tn(1.1,3,6); ST=tn(1.75,4,2,.10); GR=tn(1.2,5,3,14.)   # clouds, grain, blotches, vertical streaks (ax<1), horizontal grain
def raw(n):
    a=np.frombuffer(open(os.path.join(RAW,n+".rgb"),"rb").read(),np.uint8).reshape(P,P,3).astype(np.float32)/255; return a
def flat(a,k=1.):
    """photo as a detail multiplier, mean 1, seamless by cross-blending"""
    l=a.mean(-1); w=np.clip(np.abs(np.linspace(-1,1,P))*4-3,0,1); f=lambda q,ax:q*(1-(w[:,None] if ax==0 else w[None]))+np.roll(q,P//2,ax)*(w[:,None] if ax==0 else w[None]); l=f(f(l,0),1); return 1+(l/l.mean()-1)*k
ROCK=flat(raw("rock"),1.1); BARK=flat(raw("bark"),1.)
Y,X=np.meshgrid((np.arange(P)+.5)/P,(np.arange(P)+.5)/P,indexing='ij')   # Y down
def grad(h): return (np.roll(h,-1,0)-np.roll(h,1,0))*.5, (np.roll(h,-1,1)-np.roll(h,1,1))*.5
def lit(h,k):
    """shade of a height field, light from the upper left"""
    gy,gx=grad(h); return np.clip(1+k*(gy*.85+gx*.45),.35,1.6)[...,None]
def C(*c): return np.array(c,np.float32)
def ss(a,b,x): t=np.clip((x-a)/(b-a),0,1); return t*t*(3-2*t)
def stones(nx,ny,jit,gap,ax,cols,seed,mortar,rough=.35,flatk=1.):
    """periodic rubble: voronoi on a jittered running bond, ax = how flat the stones lie"""
    r=np.random.RandomState(seed); pts=[]
    for j in range(ny):
        for i in range(nx): pts.append(((i+.5*(j%2)+.25+r.uniform(-jit,jit))/nx%1,(j+.5+r.uniform(-jit,jit)*.6)/ny))
    pts=np.array(pts); wx=X+(N3-.5)*.012; wy=Y+(np.roll(N3,99,0)-.5)*.012; d1=np.full((P,P),9.);d2=d1.copy();idx=np.zeros((P,P),int); sx=1.; 
    for k,(a,b) in enumerate(pts):
        dx=np.abs(wx-a);dx=np.minimum(dx,1-dx); dy=np.abs(wy-b);dy=np.minimum(dy,1-dy); m=((dx*nx)**3+(dy*ny*ax)**3)**(1/3); u=m<d1; d2=np.where(u,d1,np.minimum(d2,m)); idx=np.where(u,k,idx); d1=np.where(u,m,d1)
    e=(d2-d1); mk=ss(gap*.4,gap*1.5,e); cc=np.array(cols)[r.randint(0,len(cols),len(pts))]*r.uniform(.78,1.2,(len(pts),1)); h=ss(0,.55,e)*8+(ROCK-1)*7*rough
    c=cc[idx]*(1+(ROCK[...,None]-1)*rough*2.2)*(.9+.2*N2[...,None])*lit(h,.26*flatk); m=np.array(mortar)*(.8+.4*N2[...,None]); return np.clip(m*(1-mk[...,None])+c*mk[...,None],0,1)
def planks(n,c,seed,gap=.05,vert=False,nail=True,var=.22,grain=.35):
    r=np.random.RandomState(seed); y=Y*n; k=y.astype(int)%n; f=y%1; s=r.rand(n)[k]; G=np.zeros((P,P)); 
    for i in range(n): m=k==i; G[m]=np.roll(GR,(i*37,i*131),(0,1))[m]
    jx=(r.rand(n)[k]); xx=np.abs(((X-jx+.5)%1)-.5); joint=ss(.0,.004,xx) if n>2 else 1
    a=np.array(c)*(1-var/2+var*s[...,None])*(1-grain/2+grain*G[...,None])*(.94+.12*N2[...,None]); e=ss(0,gap,f)*ss(0,gap*.5,1-f); a=a*(.30+.70*(e*joint))[...,None]*(1.10-.24*f)[...,None]
    if nail:
        for i in range(n):
            for q in (.01,.985):
                nx_=(r.rand(n)[i]*0+jx[k==i][0]+q)%1; d=np.hypot((np.abs(X-nx_)),(Y-(i+.5)/n)); a[d<.0035]*=.45
    return np.clip(np.swapaxes(a,0,1) if vert else a,0,1)
def shingles(n,m,c,seed,round_=0.,var=.35,hue=None,gapw=.03):
    """courses of slates/tiles; n across, m rows (even)"""
    r=np.random.RandomState(seed); y=Y*m; row=y.astype(int)%m; f=y%1; x=(X*n+.5*(row%2))%n; k=x.astype(int); fx=x%1; t=r.rand(m,n)[row,k]; t2=r.rand(m,n)[row,k]
    bot=1-round_*(2*fx-1)**2*.35-.06*t2; sh=ss(0,.02,bot-f); a=np.array(c)*(1-var/2+var*t[...,None]); 
    if hue is not None: a=a*(1-t2[...,None]*.6)+np.array(hue)*(1-var/2+var*t[...,None])*t2[...,None]*.6
    a=a*(.86+.28*N2[...,None])*(1+(ROCK[...,None]-1)*.5)*(.80+.30*f)[...,None]; e=ss(0,gapw,np.minimum(fx,1-fx)); a*=(.45+.55*e)[...,None]; a*=(.42+.58*sh)[...,None]; return np.clip(a,0,1)
L=[None]*28
L[0]=stones(5,8,.24,.10,1.,[(.60,.55,.46),(.66,.61,.51),(.52,.49,.43),(.58,.50,.40),(.63,.60,.54)],1,(.62,.58,.50),.35)
def brick(nb,nc,a,b,mo,seed):
    r=np.random.RandomState(seed); row=(Y*nc).astype(int); x=X*nb+(row%2)*.5; k=x.astype(int)%nb; t=r.rand(nc,nb)[row,k]; t2=r.rand(nc,nb)[row,k]; fx=x%1; fy=(Y*nc)%1; e=ss(0,1,np.minimum(np.minimum(fx,1-fx)/nb,np.minimum(fy,1-fy)/nc)/.0045-.35)
    c=C(*a)*t[...,None]+C(*b)*(1-t[...,None]); c=c*(.84+.32*t2[...,None]); c=np.where((t2>.93)[...,None],c*.6,c)*(.86+.28*N2[...,None])*lit(e*3.,.16); return C(*mo)*(.82+.3*N3[...,None])*(1-e[...,None])+c*e[...,None]
L[1]=brick(9,28,(.56,.30,.22),(.44,.22,.16),(.60,.55,.48),5)
L[2]=np.clip(C(.90,.88,.82)*lit(N1*30+N3*7,.10)*(.93+.10*N2[...,None])*(1-.16*np.clip(ST-.55,0,1)[...,None]),0,1)
L[3]=planks(8,(.36,.27,.19),11,.045)
L[4]=planks(9,(.90,.90,.87),12,.05,var=.10,grain=.16)
L[5]=shingles(8,10,(.36,.38,.41),13,0,.38,(.40,.37,.36))
L[6]=shingles(9,8,(.66,.34,.22),14,1.,.34,(.52,.27,.19),.05)
def straw(n,seed,c0,c1,ang,ln,wd,base,cover=1.):
    """strands painted over each other, periodic"""
    r=np.random.RandomState(seed); a=np.ones((P,P,3),np.float32)*np.array(base); 
    for i in range(n):
        t=ang+r.normal(0,.16); l=r.uniform(.5,1.)*ln; x,y=r.rand(2)*P; m=int(l); s=np.arange(m); xs=x+np.cos(t)*s; ys=y+np.sin(t)*s; col=np.array(c0)+(np.array(c1)-np.array(c0))*r.rand(); col=col*r.uniform(.62,1.12)*(.5+.5*i/n)
        for w in range(wd): a[(ys+w*np.cos(t)).astype(int)%P,(xs-w*np.sin(t)).astype(int)%P]=col*(1-.22*w)
    return a
th=straw(9000,15,(.56,.46,.30),(.72,.62,.43),np.pi/2,120,3,(.22,.17,.11)); f=(Y*3)%1; L[7]=np.clip(th*(.62+.46*(f))[...,None]*(.5+.5*ss(0,.06,1-f-.10*N2))[...,None]*1.05,0,1)
sn=C(.775,.805,.85)*(1+.07*(N1[...,None]-.5))*lit(N1*46+N3*2,.075); spark=(N2>.985)[...,None]*.06; L[8]=np.clip(sn+spark,0,1)
co=.5+.5*np.cos(X*2*np.pi*12); rust=ss(.72,.95,ST*.6+N1*.5)[...,None]; ca=C(.66,.68,.69)*(.58+.46*co)[...,None]*(.88+.2*ST[...,None]); ca*=np.where((np.abs(((Y*2)%1)-.02)<.012)[...,None],.62,1); L[9]=np.clip(ca*(1-rust*.7)+C(.42,.23,.13)*(.6+.5*co)[...,None]*rust*.7,0,1)
f=(Y*6)%1; k=(Y*6).astype(int); s=np.random.RandomState(16).rand(6)[k]; rnd=np.sqrt(np.clip(1-(2*f-1)**2,0,1)); G=np.zeros((P,P)); 
for i in range(6): m=k==i; G[m]=np.roll(GR,(i*41,i*171),(0,1))[m]
L[10]=np.clip(C(.47,.32,.20)*(.84+.28*s[...,None])*(.72+.52*G[...,None])*(.30+.80*rnd*(1.12-.45*f))[...,None],0,1)
L[11]=stones(4,9,.30,.05,.85,[(.52,.52,.49),(.60,.59,.55),(.45,.46,.45),(.56,.53,.46),(.64,.63,.60)],17,(.10,.10,.09),.5,1.3); mo=ss(.62,.82,N1*.7+N3*.35)[...,None]; L[11]=L[11]*(1-mo*.45)+C(.34,.37,.20)*mo*.45*(.6+.8*N2[...,None])
L[12]=np.clip(straw(9000,18,(.66,.53,.28),(.86,.74,.44),.05,70,2,(.36,.27,.13))*1.02,0,1)
L[13]=np.clip(C(.52,.46,.38)*(.62+.62*GR[...,None])*(.9+.2*N2[...,None])*(1-.7*(ss(.96,1.,np.roll(GR,200,0)))[...,None]),0,1)
L[14]=np.clip(C(.95,.95,.94)*(.95+.07*N1[...,None])*(.97+.05*N2[...,None])*(1-.10*np.clip(ST-.6,0,1)[...,None]),0,1)
sg=np.frombuffer(open(os.path.join(RAW,"signs.rgb"),"rb").read(),np.uint8).reshape(P,P,3)/255.; L[15]=np.clip(sg*(.90+.14*N2[...,None])*(1-.18*np.clip(ST-.55,0,1)[...,None]),0,1)
class T:
    """a drawing, x right 0..1, y up 0..1"""
    def __init__(s,base): s.c=np.broadcast_to(np.asarray(base,np.float32),(P,P,3)).copy()
    def sl(s,x0,y0,x1,y1): f=lambda v:int(np.clip(round(v*P),0,P)); return slice(P-f(y1),P-f(y0)),slice(f(x0),f(x1))
    def r(s,x0,y0,x1,y1,c,g=.08):
        q=s.sl(x0,y0,x1,y1); s.c[q]=np.asarray(c,np.float32)*(1+(N2[q][...,None]-.5)*g)
    def g(s,x0,y0,x1,y1,a,b,ax=1):
        q=s.sl(x0,y0,x1,y1); H,W=s.c[q].shape[:2]
        if H and W: s.c[q]*=np.linspace(b,a,H)[:,None,None] if ax else np.linspace(a,b,W)[None,:,None]
    def glass(s,x0,y0,x1,y1,on,curtain=.22,cc=(.80,.72,.60),warm=(1.,.72,.38),seed=0):
        q=s.sl(x0,y0,x1,y1); H,W=s.c[q].shape[:2]; u=np.linspace(0,1,W)[None]; v=np.linspace(1,0,H)[:,None]
        if on: a=np.array(warm)*(.58+.55*np.exp(-((u-.5)**2*5+(v-.72)**2*4)))[...,None]; a=np.where((v<.24+.05*np.sin(u*9+seed))[...,None],a*.55,a)
        else: a=np.array([.085,.105,.125])*(1.05+.9*np.clip(u*.7+v-.75,0,1))[...,None]; 
        if curtain>0:
            e=curtain*(1+.35*(1-v)); m=(u<e)|(u>1-e); f=(.78+.22*np.sin(u*95))[...,None]; a=np.where(m[...,None],np.array(cc)*f*(np.array([1.0,.74,.46])*.92 if on else .62),a)
        s.c[q]=a
def bars(t,x0,y0,x1,y1,xs,ys,w,c):
    for a in xs: a=x0+(x1-x0)*a; t.r(a-w/2,y0,a+w/2,y1,c)
    for a in ys: a=y0+(y1-y0)*a; t.r(x0,a-w/2,x1,a+w/2,c); t.g(x0,a-w/2-.012,x1,a-w/2,1.,.6)
def frame(t,x0,y0,x1,y1,w,c): c=np.array(c); t.r(x0,y0,x0+w,y1,c); t.r(x1-w,y0,x1,y1,c*.88); t.r(x0,y1-w,x1,y1,c*.78); t.r(x0,y0,x1,y0+w*1.3,c*1.05); t.g(x0+w,y1-w-.05,x1-w,y1-w,1.,.5)
def both(i,fn):
    for on in (0,1): L[i+on]=fn(on)
def dim(c,on): return np.array(c)*(.55 if on else 1.)   # lit version: the shader undoes the .55 and lets only warm colours glow
def cottage(on):   # white casement, stone lintel and sill
    st=(.70,.66,.57); w=dim((.88,.87,.82),on); t=T(dim(st,on)); t.c*=1+(ROCK[...,None]-1)*.4; t.r(.0,.0,1,.10,dim((.74,.70,.61),on),.2); t.g(0,.0,1,.02,.6,1.); t.r(.08,.10,.92,.90,dim((.2,.19,.17),on)); t.glass(.12,.12,.88,.88,on,.20,(.86,.80,.72)); frame(t,.10,.10,.90,.90,.045,w); bars(t,.12,.12,.88,.88,(.5,),(.36,.68),.035,w); t.r(.485,.12,.515,.88,w*.9); return t.c
def lancet(on):    # leaded church window; the mesh cuts the pointed arch out
    t=T(dim((.66,.62,.54),on)); t.r(.06,.03,.94,1.,dim((.52,.49,.43),on)); q=t.sl(.12,.05,.88,1.); u=(X[q]-.12)/.76; v=1-Y[q]; d1=(u*4+v*7)%1; d2=(u*4-v*7)%1; lead=np.minimum(np.minimum(d1,1-d1),np.minimum(d2,1-d2)); k=((u*4+v*7).astype(int)*7+((u*4-v*7+20).astype(int))*13)%5
    pal=np.array([(.16,.24,.52),(.60,.16,.12),(.74,.56,.18),(.16,.42,.28),(.34,.24,.46)]); a=pal[k]; a=(a*.55+np.array([1.,.70,.36])*.50)*(.8+.3*N1[q][...,None]) if on else a*.22+np.array([.07,.085,.10]); t.c[q]=np.where((lead<.055)[...,None],.045,a); t.r(.47,.05,.53,1.,dim((.60,.57,.50),on)); return t.c
def alpine(on):    # carved wood frame, shutters each side, window box
    wd=dim((.42,.27,.16),on); t=T(wd); t.c*=(.7+.5*GR[...,None]); gs=dim((.20,.36,.24),on)
    for a,b in ((.01,.215),(.785,.99)):
        t.r(a,.16,b,.94,gs); [t.g(a+.02,y,b-.02,y+.035,.55,1.05) for y in np.arange(.20,.90,.05)]; t.c[t.sl((a+b)/2-.03,.52,(a+b)/2+.03,.58)]=dim((.86,.80,.66),on)
    w=dim((.90,.87,.80),on); t.r(.225,.14,.775,.95,dim((.16,.10,.06),on)); t.glass(.25,.17,.75,.92,on,.24,(.92,.90,.86)); frame(t,.24,.16,.76,.93,.035,w); bars(t,.25,.17,.75,.92,(.5,),(.5,),.03,w)
    t.r(.16,.02,.84,.13,wd*1.25); r=np.random.RandomState(4)
    for i in range(130): x=r.uniform(.17,.83); y=r.uniform(.11,.20); s=.012; t.r(x-s,y-s,x+s,y+s,dim(((.16,.30,.12),(.12,.24,.10),(.74,.12,.12),(.80,.22,.20))[r.randint(0,4)],on))
    return t.c
def louvre(on):    # tropical window, louvred shutters half open
    fr=dim((.93,.92,.88),on); t=T(fr); sh=dim((.40,.66,.66),on); t.r(.05,.05,.95,.95,dim((.24,.26,.26),on)); t.glass(.27,.07,.73,.93,on,.0)
    for a,b in ((.05,.29),(.71,.95)):
        t.r(a,.05,b,.95,sh); [t.g(a+.03,y,b-.03,y+.034,.50,1.08) for y in np.arange(.09,.90,.04)]; t.r(a,.49,b,.52,sh*1.05)
    bars(t,.27,.07,.73,.93,(.5,),(.33,.66),.022,fr); return t.c
both(16,cottage); both(18,lancet); both(20,alpine); both(22,louvre)
t=T((.90,.90,.87)); t.r(.05,0,.95,.97,(.30,.30,.30)); t.r(.09,0,.91,.93,(.80,.80,.80))   # panelled door, tinted by the mesh
for a in (.17,.54):
    for y0,y1 in ((.07,.36),(.42,.60)): t.r(a,y0,a+.29,y1,(.62,.62,.62)); t.r(a+.03,y0+.02,a+.27,y1-.025,(.84,.84,.84))
t.glass(.17,.66,.83,.87,0,0); t.r(.49,.66,.51,.87,(.8,.8,.8)); t.r(.80,.40,.86,.43,(.95,.80,.42)); t.g(0,0,1,.12,.6,1.); L[24]=t.c
pd=planks(7,(.44,.33,.23),21,.07,vert=True,nail=False); t=T((0,0,0)); t.c[:]=pd; 
for y in (.18,.76): t.r(.0,y,1.,y+.07,(.13,.13,.14)); t.g(0,y-.03,1,y,1.,.5)
t.g(0,0,1,.15,.6,1.); L[25]=t.c
def bay(on):       # wide small-paned window of pub and farmhouse
    w=dim((.14,.20,.17),on); t=T(w*1.2); t.r(.03,.05,.97,.97,w*.6); t.glass(.05,.07,.95,.95,on,.10,(.62,.24,.18),(1.,.68,.32)); frame(t,.03,.05,.97,.97,.035,w*1.3); bars(t,.05,.07,.95,.95,(.2,.4,.6,.8),(.25,.5,.75),.018,w*1.4); t.r(0,0,1,.05,dim((.66,.62,.54),on)); return t.c
both(26,bay)
half=lambda a:(a[::2,::2]+a[1::2,::2]+a[::2,1::2]+a[1::2,1::2])/4
A=np.zeros((1024,1792,3))
for i,a in enumerate(L): r,k=divmod(i,7); A[r*256:r*256+256,k*256:k*256+256]=half(np.asarray(a,np.float32))
write_png(os.path.join(TEX,"village.png"),A); print("village.png")
