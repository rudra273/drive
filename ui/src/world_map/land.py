"""The land of the world picker: every world is a region of one flat map. Run build.sh.
numpy only -> $OUT/land.raw (2400 x 1080 RGB), $OUT/border.raw (1200 x 1350 L8): for each region of R, in 2 columns and 5 rows of 600 x 270,
the distance to its border, 0.5 = on it, brighter = inside, 255 steps = 28 map pixels at 1200 x 540. Seen by ui/world_select.gd, which has the same order."""
import numpy as np, os, json
W,H=2400,1080; D=os.environ['OUT']; X,Y=np.meshgrid(np.arange(W)/H,np.arange(H)/H)
def noise(f,seed,x=X,y=Y):
    q=np.random.RandomState(seed); an=q.rand(256,256)*2*np.pi; ga,gb=np.cos(an),np.sin(an); th=seed*1.37; a=(x*np.cos(th)-y*np.sin(th))*f+seed*7.3+40; b=(x*np.sin(th)+y*np.cos(th))*f+seed*3.1+40; i=np.floor(a).astype(int); j=np.floor(b).astype(int); u=a-i; v=b-j; s=lambda q:q*q*q*(q*(q*6-15)+10)
    g=lambda p,q_:ga[q_&255,p&255]*(a-p)+gb[q_&255,p&255]*(b-q_); U,V=s(u),s(v); return ((g(i,j)*(1-U)+g(i+1,j)*U)*(1-V)+(g(i,j+1)*(1-U)+g(i+1,j+1)*U)*V)*1.55
def fbm(f,o,s,x=X,y=Y,g=.5): return sum(noise(f*2**k,s+k,x,y)*g**k for k in range(o))/sum(g**k for k in range(o))
def ridge(f,o,s,x=X,y=Y):
    t=0;w=1;a=1
    for k in range(o): n=np.clip(1-np.abs(noise(f*2**k,s+k,x,y))*1.25,0,1)**2.0; t=t+n*w*a; w=np.clip(n*1.6,0,1); a*=.5
    return t/1.7
st=lambda a,b,x:(lambda t:t*t*(3-2*t))(np.clip((x-a)/(b-a),0,1)); mix=lambda a,b,t:a*(1-t)+b*t; C=lambda *c:np.array(c,float)/255
R=[("snow",.40,.25,.02),("desert",.34,.72,.02),("hills",.88,.50,0),("country",.84,.84,-.01),("forest",1.13,.23,.01),("coast",1.30,.70,-.01),("city",1.86,.40,.03),("new_north",1.56,.17,-.02),("circuit",1.66,.73,-.02),("island",2.04,.86,0)]
wx=fbm(3.2,5,11)*.12; wy=fbm(3.2,5,31)*.12; Q=np.stack([np.hypot(X+wx-a,(Y+wy-b)*1.06)-c for _,a,b,c in R])
# land: a wide, ragged continent, bays, and an island apart
n=fbm(2.3,8,51)*1.15
B=[(.42,.26,.215,1.35),(.22,.16,.09,1.2),(.30,.70,.205,1.25),(.46,.86,.11,1.3),(.86,.52,.19,1.35),(.82,.80,.145,1.45),(1.12,.25,.165,1.25),(1.20,.12,.09,1.),(1.30,.66,.185,1.1),(1.24,.88,.075,.8),(1.55,.20,.125,1.3),(1.84,.40,.215,1.15),(2.02,.22,.09,1.),(1.62,.70,.15,1.05),(1.56,.45,.12,1.3)]      # overlapping lands instead of one box
land=np.log(sum(np.exp(26*(r-np.hypot((X-a)/s,Y-b)/1.)) for a,b,r,s in B))/26+n*.115
for a,b,r,s in ((.735,.10,.085,.62),(1.075,.60,.050,1.5),(1.44,.90,.10,.75),(1.37,.03,.07,.8),(.60,.98,.05,.9)): land=np.minimum(land,np.hypot((X-a)/s,Y-b)-r+n*.05)      # bays and an inland sea
strait=np.hypot((X-2.05)/1.15,(Y-.88))-.225; land=np.minimum(land,strait+n*.05); land=np.minimum(land,np.minimum(np.minimum(X-.03,2.19-X),np.minimum(Y-.02,.985-Y))+n*.02); isl=.100-np.hypot((X-2.04)/1.25,Y-.86)+fbm(6,6,57)*.085; small=np.max([r-np.hypot(X-a,Y-b)+fbm(16,4,58)*.03 for a,b,r in ((.07,.47,.020),(.13,.96,.016),(1.46,.94,.030),(1.80,.965,.016),(2.15,.60,.020),(.735,.07,.018),(1.80,.07,.022))],0)
main=land; land=np.maximum(np.maximum(main,isl),small); Q[9]=np.where(isl>=main,-1,9); 
for k in range(9): Q[k]=np.where(isl>main,9,Q[k])
rid=Q.argmin(0); srt=np.sort(Q,0); edge=srt[1]-srt[0]; eg=np.hypot(np.gradient(edge,axis=0),np.gradient(edge,axis=1))*H; edge=edge/np.clip(eg,.8,6)*2; w=np.exp(-(Q-srt[0])/.012); w/=w.sum(0)
# heights of each kind of land, then one relief
fine=fbm(30,4,71); mid=fbm(9,5,81); rs=ridge(7,6,91,X+wx*.12,Y+wy*.12); rh=ridge(9,5,101,X+wx*.12,Y+wy*.12); mesa=fbm(7,5,111); ms=st(.02,.06,mesa)*.5+st(.17,.21,mesa)*.5
dune=np.sin((X*.8+Y*1.5+fbm(5,4,121)*.16)*300)*.5+.5
hh=dict(snow=.06+rs*.17,desert=.05+ms*.075+dune*.0016*(1-ms)+fine*.002,hills=.05+rh*.105,country=.035+mid*.012,forest=.05+rh*.045+mid*.015,coast=.05+rh*.085,city=.02+mid*.01,new_north=.06+rh*.085,circuit=.042+mid*.012+rh*.035,island=.02+  .13*np.exp(-(np.hypot(X-2.05,Y-.845)/.040)**1.3)-.05*np.exp(-(np.hypot(X-2.05,Y-.845)/.011)**2)+rh*.03)
h=sum(w[k]*hh[R[k][0]] for k in range(10)); shore=st(0,.035,land); h=h*shore
tree=noise(150,131)*.6+noise(290,132)*.4; tm=st(-.25,.15,tree)                                   # tree crowns
wood=w[4]*st(-.45,-.1,mid+.25)+w[5]*st(.0,.25,mid)*.8+w[2]*st(.1,.35,mid)*.7+w[9]*.85+w[3]*st(.30,.42,mid)*.8+w[8]*st(.18,.42,mid)*.45
h=h+tm*wood*.0030
gx=np.gradient(h,axis=1)*H; gy=np.gradient(h,axis=0)*H; nz=1/np.sqrt(1+(gx*1.0)**2+(gy*1.0)**2); L=C(-120,-140,190)*1.; L/=np.linalg.norm(L); sn_=w[0]; sh=np.clip((-gx*L[0]-gy*L[1]+L[2])*nz,0,1)/L[2]; blur=lambda a,n:__import__('functools').reduce(lambda q,_:(np.roll(q,n,0)+np.roll(q,-n,0)+np.roll(q,n,1)+np.roll(q,-n,1)+q*2)/6,range(6),a); occ=np.clip(1-(blur(h,6)-h)*9,.66,1.14)
S1=lambda a:a[...,None]; slope=1-nz
col={}
col['snow']=mix(mix(C(214,226,238),C(250,252,255),S1(st(.08,.2,h))),C(112,116,124),S1(st(.30,.50,slope)*.40))
lk=st(.004,-.004,np.hypot((X-.50)/1.7,Y-.33)-.030+n*.012); col['snow']=mix(col['snow'],C(150,198,220),S1(lk))
bands=np.sin(h*420+fine*1.2)*.5+.5; col['desert']=mix(mix(C(226,160,98),C(238,184,124),S1(dune*.6)),mix(C(176,84,48),C(208,112,66),S1(bands)),S1(np.clip(ms*.75+st(.10,.3,slope),0,1)))
ter=np.sin(h*430)*.5+.5; col['hills']=mix(mix(C(108,142,60),C(150,170,82),S1(ter*st(.01,.1,slope))),C(128,120,92),S1(st(.15,.32,slope)*.55))
# fields: warped cells with their own colour, hedges between
fu=X*25+fbm(4,3,141)*1.0; fv=Y*31+fbm(4,3,151)*1.0+np.floor(fu)*.37; a_,b_=np.floor(fu).astype(int),np.floor(fv).astype(int); rr=np.random.RandomState(5).rand(512,3)[(a_*57+b_*131)&511]; hed=np.minimum(np.minimum(fu-a_,1-fu+a_)/25,np.minimum(fv-b_,1-fv+b_)/31)
pal=np.array([C(136,168,74),C(168,184,88),C(206,190,104),C(112,150,64),C(186,170,96)]); f=pal[(rr[...,0]*5).astype(int)]*(.94+.12*rr[...,1:2]); f=f*(1+.05*np.sin((X*np.cos(rr[...,2]*6)+Y*np.sin(rr[...,2]*6))*900)[...,None]); col['country']=mix(f,C(70,100,44),S1(st(.0024,.0010,hed)))
col['forest']=mix(C(96,112,58),C(120,124,74),S1(st(0,.4,mid))); rv=np.abs(Y-.25-.05*np.sin(X*9)-fbm(7,3,161)*.03); river=st(.0042,.002,rv)*st(.93,.97,X)*st(1.30,1.22,X); lk2=st(.004,-.004,np.hypot((X-1.03)/1.5,Y-.27)-.020+n*.01); col['forest']=mix(col['forest'],C(58,108,128),S1(np.maximum(river,lk2)))
col['coast']=mix(C(126,154,76),C(136,130,112),S1(st(.12,.3,slope)*.8))
col['new_north']=mix(C(158,158,138),C(128,126,116),S1(st(.1,.3,slope)))
# Grand Prix coastal autodrome: manicured parkland green + miniature GP circuit asphalt ribbon & red/white kerbs
ca_=np.arctan2(Y-.705,(X-1.645)/.95); cr_=np.hypot((X-1.645)/.95,Y-.705); trk_r=.062+.014*np.cos(2*ca_-.4)+.008*np.sin(3*ca_+.7)-.012*np.exp(-((ca_+1.5)/.45)**2)
trk=st(.0042,.0018,np.abs(cr_-trk_r))*(land>.018); pad_=st(.018,.006,np.hypot((X-1.645)/1.6,Y-.685))*(land>.018)
c_gr=mix(C(104,148,68),C(134,162,84),S1(st(-.15,.3,mid))); c_gr=mix(c_gr,C(132,126,108),S1(st(.14,.32,slope)*.75))
col['circuit']=mix(mix(c_gr,C(74,78,84),S1(pad_*.65)),C(54,56,62),S1(trk*.92))
col['city']=mix(C(120,122,118),C(136,138,124),S1(st(-.2,.3,mid))); col['island']=mix(C(92,146,62),C(92,76,66),S1(st(.10,.15,h)))
A=sum(S1(w[k])*col[R[k][0]] for k in range(10)); lo=S1(np.maximum(river,lk2)*w[4]); tc=mix(C(38,70,34),C(74,108,48),S1(tm))*(.9+.25*S1(noise(300,133))); tc=mix(tc,mix(C(30,92,40),C(92,152,58),S1(tm)),S1(w[9])); A=mix(A,tc,S1(wood*st(-.5,-.1,tree+wood*.3))*(1-lo)*S1(st(.17,.12,h)))
A=mix(C(238,220,170),A,S1(np.clip(st(.004,.013,land+n*.006)+w[0]*.8,0,1)))                      # beaches
lt=np.clip(.36+.66*sh,.34,1.42)*occ; A=A*(1+(S1(lt)-1)*S1(1-.28*w[0]))*mix(C(255,255,255),C(226,238,255),S1(w[0]*st(1.,.6,lt)))*S1(1+.42*w[0])
# sea
dp=st(0,-.16,land+n*.02); sea=mix(mix(C(92,196,196),C(34,128,162),S1(st(0,.35,dp))),C(14,62,104),S1(st(.3,1,dp))); sea=sea*(1+.035*S1(fbm(60,3,171))); sea=mix(sea,C(214,236,240),S1(st(.0055,.0015,np.abs(land+.004+noise(70,181)*.003))*.55)); A=np.where(S1(land>0),A,sea)
# borders like countries
bd=(land>.004)&(main>=isl)&(main>=small); ln=st(.0034,.0016,edge)*bd; dash=(np.sin((X+Y*.6)*330)>-.35); A=mix(A,C(255,255,255),S1(ln*.72*np.where(rid==7,dash,1)))
# evening comes from the right: warm light, then night with the lamps of the city
t=X+(Y-.5)*.16+fbm(1.5,3,191)*.03; night=st(1.54,1.86,t)*(1-.45*np.exp(-(np.hypot(X-2.02,Y-.86)/.17)**4)); dusk=np.exp(-((t-1.55)/.13)**2); A=A*mix(C(255,255,255),C(255,176,120),S1(dusk*.62)); lum=A@[.3,.6,.1]; A=mix(A,(A*.4+S1(lum)*.6)*C(66,92,160)*1.15+C(3,6,16),S1(night))
u=(X-1.86)*np.cos(.12)+(Y-.40)*np.sin(.12); v=-(X-1.86)*np.sin(.12)+(Y-.40)*np.cos(.12); dens=np.clip(np.exp(-(np.hypot(u/1.25,v)/.125)**2.4)+fbm(9,4,241)*.35*np.exp(-(np.hypot(u/1.3,v)/.17)**2),0,1)*(land>.008); 
def road(c,p,wd): q=np.abs((c/p)%1-.5)*p; return st(p/2-wd,p/2-wd*.3,q)
gl=np.maximum(road(u+fbm(6,2,261)*.012,.0125,.0014),road(v+fbm(6,2,271)*.012,.0105,.0014)); av=np.maximum(road(u+fbm(6,2,261)*.012,.0625,.0024),road(v+fbm(6,2,271)*.012,.0630,.0024)); ring=st(.0026,.0010,np.abs(np.hypot(u/1.30,v)-.135+fbm(5,3,251)*.035)); win=st(.45,.8,noise(330,201))*(1-gl)
blk=st(-.35,.35,noise(26,281)); lamp=(gl*(.18+.42*blk)+av*.85+win*(.25+.75*blk)*st(.10,.6,dens))*st(.10,.55,dens)+ring*.45*(land>.01)+st(.72,.86,noise(120,211))*st(.02,.12,dens)*.6; gp_lit=(trk*.55+pad_*.5)*w[8]; vil=st(.80,.93,noise(85,221))*st(.2,.5,fbm(5,3,231)+.15)*(land>.01)*(rid!=7)*(rid!=8)*.8; lamp=(lamp+vil)*night+gp_lit*st(1.42,1.68,t)*.75
glow=blur(blur(lamp,3),10); A=A+S1(lamp)*C(255,190,92)*1.15+S1(glow)*C(255,138,52)*1.25
A=A*S1(1-.22*st(.75,1.25,np.hypot((X-1.11)/1.11,(Y-.5)/.62))); (np.clip(A,0,1)*255+.5).astype(np.uint8).tofile(D+'/land.raw')
out=np.where(land>0,rid,255).astype(np.uint8); out[(small>main)&(small>isl)]=255; cells=np.zeros((1350,1200),np.uint8); half=out[::2,::2]
def dist(m,r=14):
    """distance in pixels to the nearest True, at most r"""
    a=np.where(m,0.,99.)
    for _ in range(r): b=np.pad(a,((0,0),(1,1)),constant_values=99.); a=np.minimum(a,np.minimum(b[:,:-2],b[:,2:])+1)
    p=np.pad(a,((r,r),(0,0)),constant_values=99.); return np.minimum(np.min([np.hypot(p[r+k:r+k+m.shape[0]],k) for k in range(-r,r+1)],0),r)
for k in range(10):
    m=half==k; s=dist(~m)-dist(m); s=np.where(m,s-.5,s+.5); q=(s[::2,::2]+s[1::2,::2]+s[::2,1::2]+s[1::2,1::2])/4; y,x=k//2*270,k%2*600; cells[y:y+270,x:x+600]=np.clip(q/28*255+127.5,0,255)
cells.tofile(D+'/border.raw')
