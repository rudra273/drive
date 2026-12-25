"""Road strip, kerbs, barriers, bridge, tunnel, props + their colliders -> raw/road.{bin,json}"""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from terrain import *
from meshlib import *
TD=np.load(os.path.join(RAW,"terrain.npz")); M=TD["M"]
def ground(x,z):
    """height of the triangulated terrain mesh"""
    fx=(np.asarray(x,float)-ORG)/CELL; fz=(np.asarray(z,float)-ORG)/CELL
    i=np.clip(np.floor(fx).astype(int),0,NG-2); j=np.clip(np.floor(fz).astype(int),0,NG-2); u=fx-i; v=fz-j
    a=M[j,i];b=M[j,i+1];c=M[j+1,i+1];d=M[j+1,i]
    return np.where(u>v, a+(b-a)*u+(c-b)*v, a+(d-a)*v+(c-d)*u)
SEG=64; NSEG=int(np.ceil(N/SEG))
UP=np.stack([np.zeros(N),np.ones(N),np.zeros(N)],1)
R3=np.c_[RT[:,0],-BK,RT[:,1]]; R3/=np.linalg.norm(R3,axis=1)[:,None]
NR=np.cross(R3,TN); NR*=np.sign(NR[:,1:2])
def at(k,lat,dy=0.0):
    """point at station k (array) and lateral lat on the banked road plane"""
    k=np.asarray(k)%N; lat=np.asarray(lat,float)
    return np.stack([P[k,0]+RT[k,0]*lat, P[k,1]-BK[k]*lat+dy, P[k,2]+RT[k,1]*lat],-1)
S=np.arange(N)*DS; CUR=T['curv']
# approximate racing line: heavily smoothed centreline cuts to the inside
sm=gauss_closed(P[:,[0,2]],34/DS); line=((sm-P[:,[0,2]])*RT).sum(1); line=np.clip(line*1.0,-(HW-1.5),HW-1.5); line=gauss_closed(line,6/DS)
spd=1/np.sqrt(np.abs(gauss_closed(CUR,8/DS))+1/900); brake=np.clip(-(np.roll(spd,-25)-spd)/9,0,1); brake=gauss_closed(brake,10/DS)
indoor=np.zeros(N); indoor[TU0:TU1+1]=1
_a=np.arange(N); indoor=np.where(IS_TU, smoothstep(0,16,np.minimum(_a-TU0,TU1-_a)*DS+5),0)
# which kind of edge on each side:  0 none 1 rail 2 stone 3 bridge
def runs(m, close=20, mn=20, grow=8):
    m=m.copy(); idx=np.arange(N)
    for _ in range(grow): m=m|np.roll(m,1)|np.roll(m,-1)
    def fl(m,val,mn):
        if m.all() or not m.any(): return m
        st=np.where(m!=np.roll(m,1))[0]
        for a,b in zip(st,np.r_[st[1:],st[0]+N]):
            if m[a]==val and b-a<mn: m[np.arange(a,b)%N]=not val
        return m
    return fl(fl(m,False,close),True,mn)
OFF=np.array([9,12,16,20,26,32.])
edge={}
for sd_,sg in (("R",1),("L",-1)):
    dr=np.full(N,1e9)
    for o in OFF:
        q=at(np.arange(N),sg*(HW+o)); dr=np.minimum(dr, ground(q[:,0],q[:,2])-P[:,1])
    sea=sdf_coast(at(np.arange(N),sg*(HW+45))[:,0],at(np.arange(N),sg*(HW+45))[:,2])<0
    outer=gauss_closed(np.clip(-sg*CUR,0,1),4)>1/115
    m=runs((dr<-4.6)|outer|sea)
    e=np.where(m,1,0); 
    st=runs(sea,60,20,14); e[st]=2
    far=(np.minimum(np.abs(np.arange(N)-BR0),np.abs(np.arange(N)-BR1))>0)
    w=np.zeros(N,bool); w[BR0-4:BR1+5]=True; e[w]=3
    e[TU0-6:TU1+7]=0
    edge[sd_]=e
def segs(e,val):
    m=e==val
    if not m.any(): return []
    if m.all(): return [(0,N)]
    st=np.where(m&~np.roll(m,1))[0]; en=np.where(m&~np.roll(m,-1))[0]; o=[]
    for a in st:
        b=en[en>=a]; b=b[0] if len(b) else en[0]+N; o.append((a,b))
    return o
if __name__=="__main__":
    PK=Pack("road")
    vis={'asphalt':0,'verge':0}
    COLS=[0,1.5,2.8,5.5,8,10.6]
    # verge heights for every station, both sides
    VH={}
    for sg in (-1,1):
        h=np.zeros((N,6)); 
        for c,o in enumerate(COLS):
            q=at(np.arange(N),sg*(HW+o),0)
            if c==0: h[:,c]=q[:,1]; continue
            C=corridor(q[:,0],q[:,2])-.10-.035*np.clip(o-1.6,0,9)
            t=shape(q[:,0],q[:,2])[0]; pl=q[:,1]-.03-.05*o/1.5
            w=smoothstep(2.0,5.5,o); y=pl*(1-w)+t*w
            if c==5: y=ground(q[:,0],q[:,2])-.35
            h[:,c]=np.where(IS_BR|IS_TU, pl, y)
        VH[sg]=h
    # hide verge on bridge / tunnel
    noverge=np.zeros(N,bool); noverge[BR0+2:BR1-1]=True; noverge[TU0-1:TU1+2]=True
    def verge_col(o):
        g=1-smoothstep(1.2,3.2,o); return g
    soups={0:[],1:[],2:[],3:[],5:[]}
    for sgm in range(NSEG):
        a=sgm*SEG; b=min(a+SEG,N); ctr=P[(a+b)//2 % N]
        for lod,st in ((0,1),(1,4)):
            ks=np.unique(np.r_[np.arange(a,b,st),b]); km=ks%N; s=ks*DS
            m=MB(); f=np.array([-1,-.5,0,.5,1.]); lat=HW[km][:,None]*f
            V=at(km[:,None],lat); nn=np.repeat(NR[km][:,None],5,1)
            UV=np.stack([lat,np.repeat(s[:,None],5,1)],-1)
            C=np.stack([indoor[km], line[km]/HW[km]*.5+.5, brake[km], ((km>=BR0-2)&(km<=BR1+2)).astype(float)],-1)[:,None].repeat(5,1)
            U2=np.stack([HW[km],np.abs(CUR[km])],-1)[:,None].repeat(5,1)
            m.grid(V,nn,UV,C,U2); PK.mesh("asphalt_%d"%sgm,m,ctr,"nutc",kind="asphalt",seg=sgm,lod=lod)
            if lod==0:
                o=m.out(); PK.soup("col0_%d"%sgm,o[0],o[5],surface=0,seg=sgm)
                # backing layer 4 mm lower with edges elsewhere: a ray that slips through a shared edge still lands
                k2=np.arange(a,b+1); f2=np.array([-1.,-.37,.41,1.]); q0=at(k2[:,None],HW[k2%N][:,None]*f2,-.004); q1=at(k2[:,None]+1,HW[(k2+1)%N][:,None]*f2,-.004); mb2=MB(); mb2.grid((q0+q1)/2,(0,1,0),(0,0)); o=mb2.out(); PK.soup("col0u_%d"%sgm,o[0],o[5],surface=0,seg=sgm)
            m=MB(); mg=MB(); mv=MB()
            for sg in (-1,1):
                # split where verge is hidden
                vis_=~noverge[km]; i0=0
                while i0<len(km):
                    if not vis_[i0]: i0+=1; continue
                    i1=i0
                    while i1+1<len(km) and vis_[i1+1]: i1+=1
                    if i1>i0:
                        k2=km[i0:i1+1]; o=np.array(COLS); lt=sg*(HW[k2][:,None]+o)
                        V=at(k2[:,None],lt); V[...,1]=VH[sg][k2]
                        du=np.gradient(V,axis=0) if len(k2)>1 else V; dr_=np.gradient(V,axis=1)*sg
                        nn=np.cross(dr_,du); nn/=np.linalg.norm(nn,axis=-1)[...,None]+1e-9; nn*=np.sign(nn[...,1:2])
                        C=np.zeros(V.shape[:2]+(4,)); C[...,0]=verge_col(o)
                        UV=np.stack([lt,np.repeat((ks[i0:i1+1]*DS)[:,None],6,1)],-1)
                        if sg<0: V=V[:,::-1];nn=nn[:,::-1];C=C[:,::-1];UV=UV[:,::-1]
                        m.grid(V,nn,UV,C)
                        if lod==0:
                            g=slice(0,3) if sg>0 else slice(3,6); r=slice(2,6) if sg>0 else slice(0,4)
                            mg.grid(V[:,g],nn[:,g],UV[:,g]); mv.grid(V[:,r],nn[:,r],UV[:,r])
                    i0=i1+1
            PK.mesh("verge_%d"%sgm,m,ctr,"nc",kind="verge",seg=sgm,lod=lod)
            if lod==0:
                for q,sf in ((mg,2),(mv,3)):
                    o=q.out()
                    if o: PK.soup("col%d_%d"%(sf,sgm),o[0],o[5],surface=sf,seg=sgm)
    # ---- structures (tiled concrete / stone, uv in metres) and props (atlas) per segment
    ST=[MB() for _ in range(NSEG)]; PR=[MB() for _ in range(NSEG)]; KB=[MB() for _ in range(NSEG)]; BC=[MB() for _ in range(NSEG)]; KC=[MB() for _ in range(NSEG)]
    W0=(.97,.97)  # white texel in props atlas
    def ribbon(getmb, a, b, prof, col, step=1, uvscale=1., uvoff=0., closed_ends=True, flare=0, latf=None, uvc=None, side=1, dyf=None, inv=False):
        """extrude profile [(lateral outward, height)] along stations a..b on side; split into segments"""
        k=np.arange(a,b+1,step); k=np.r_[k,b] if k[-1]!=b else k
        prof=np.asarray(prof,float); d=np.r_[0,np.cumsum(np.linalg.norm(np.diff(prof,axis=0),axis=1))]
        km=k%N; base=HW[km]+(latf if latf is not None else 0)
        if flare:
            e=np.minimum(k-a,b-k)*DS; base=base+flare*(1-smoothstep(0,14,e))**2
        drop=np.zeros(len(k)) if dyf is None else dyf(k)
        lat=side*(base[:,None]+prof[:,0]); V=at(km[:,None],lat); V[...,1]=V[...,1]+prof[:,1]+drop[:,None]
        dv=np.gradient(V,axis=0); 
        for q in range(len(prof)-1):   # flat shaded along profile
            pr=V[:,q+1]-V[:,q]; n=np.cross(pr,dv[:,q]); n/=np.linalg.norm(n,axis=1)[:,None]+1e-9
            # outward side from the winding of the closed profile
            ar=float(np.sum(prof[:,0]*np.roll(prof[:,1],-1)-np.roll(prof[:,0],-1)*prof[:,1])); e=prof[q+1]-prof[q]; n2=np.array([e[1],-e[0]])*(1 if ar>0 else -1)*(-1 if inv else 1)
            if len(prof)==2: n2=np.array([-e[1],e[0]])*np.sign(e[0] if e[0]!=0 else 1)
            ref=np.c_[RT[km,0]*side*n2[0],np.full(len(km),n2[1]),RT[km,1]*side*n2[0]]; n*=np.sign((n*ref).sum(1))[:,None]
            VV=np.stack([V[:,q],V[:,q+1]],1); NN=np.stack([n,n],1)
            UV=np.stack([np.stack([k*DS*uvscale,np.full(len(k),d[q]*uvscale)],-1),np.stack([k*DS*uvscale,np.full(len(k),d[q+1]*uvscale)],-1)],1)+np.array([0,uvoff])
            if uvc is not None: UV[...]=uvc
            fl=np.dot(np.cross(VV[0,1]-VV[0,0],VV[1,0]-VV[0,0]),n[0])<0
            sg_=(k[:-1]//SEG)%NSEG
            for z in np.unique(sg_):
                w=np.where(sg_==z)[0]; sl=slice(w[0],w[-1]+2)
                getmb(z).grid(VV[sl],NN[sl],UV[sl],col if np.ndim(col)==1 else col[sl][:,None].repeat(2,1),flip=fl)
        return V
    # kerbs on the inside of corners (and a short exit kerb outside)
    kh=np.array([[0,.0],[.12,.025],[.45,.05],[.9,.06],[.98,-.12]]); nk=0
    for sg in (-1,1):
        m=gauss_closed(np.clip(sg*CUR,0,1),3)>1/185
        ex=np.roll(gauss_closed(np.clip(-sg*CUR,0,1),3)>1/60, 0); ex=ex&~np.roll(ex,14)
        m=runs(m|np.roll(ex,6),12,12,5); m[BR0-6:BR1+6]=False; m[TU0-8:TU1+8]=False
        for a,b in segs(np.where(m,1,0),1):
            nk+=1; k=np.arange(a,b+1); km=k%N; e=np.minimum(k-a,b-k)*DS; tp=smoothstep(0,5,e)
            pr=kh[:4]; lat=sg*(HW[km][:,None]+pr[:,0]); V=at(km[:,None],lat); V[...,1]+=pr[:,1]*tp[:,None]-.004
            V5=at(km,sg*(HW[km]+.98)); V5[:,1]-=.14; V=np.concatenate([V,V5[:,None]],1)
            nn=np.repeat(NR[km][:,None],5,1); UV=np.stack([np.repeat(kh[None,:,0],len(k),0),np.repeat((k*DS)[:,None],5,1)],-1)
            if sg<0: V=V[:,::-1];nn=nn[:,::-1];UV=UV[:,::-1]
            sg_=(k[:-1]//SEG)%NSEG
            for z in np.unique(sg_):
                w=np.where(sg_==z)[0]; sl=slice(w[0],w[-1]+2); KB[z].grid(V[sl],nn[sl],UV[sl])
    # barriers
    metal=(.62,.64,.66,1); 
    rail=np.array([[-.02,.42],[-.085,.48],[-.02,.56],[-.02,.60],[-.085,.68],[-.02,.76]])
    nb=0; BAR=np.zeros((N,2))
    for si,(nm,sg) in enumerate((("L",-1),("R",1))):
        for val in (1,2,3):
            for a,b in segs(edge[nm],val):
                nb+=1; BAR[np.arange(a,b+1)%N,si]=val
                cut=lambda z:BC[z]
                if val==1:
                    dy=lambda k,a=a,b=b:-.55*(1-smoothstep(0,10,np.minimum(k-a,b-k)*DS))-.06
                    ribbon(lambda z:PR[z],a,b,rail,metal,2,latf=2.35,uvc=W0,flare=1.6,side=sg,dyf=dy)
                    ribbon(lambda z:PR[z],a,b,rail[::-1]*[1,1]+[.03,0],(.4,.41,.42,1),4,latf=2.35,uvc=W0,flare=1.6,side=sg,dyf=dy,inv=True)
                    for k in range(a+2,b-1,2):
                        fl=1.6*(1-float(smoothstep(0,14,min(k-a,b-k)*DS)))**2; q=at(k,sg*(HW[k%N]+2.46+fl)); t=TN[k%N]
                        PR[(k//SEG)%NSEG].box(q+[0,.12,0],RT[k%N][[0,0,1]]*[.05,0,.05],[0,.55,0],t*[.035,0,.035],(.45,.46,.47,1),uvc=W0)
                    ribbon(cut,a,b,[[-.09,-.6],[-.09,1.25],[.4,1.25],[.4,-.6]],metal,1,latf=2.35,flare=1.6,side=sg)
                elif val==2:
                    p=[[0,-.5],[.03,.62],[-.03,.63],[-.03,.74],[.50,.74],[.50,.63],[.45,.62],[.48,-1.4]]
                    ribbon(lambda z:ST[z],a,b,p,(1,1,1,1),2,uvscale=.5,latf=2.3,flare=1.2,side=sg)
                    ribbon(cut,a,b,[[-.03,-.6],[-.03,1.25],[.5,1.25],[.5,-.6]],metal,1,latf=2.3,flare=1.2,side=sg)
                    for k,s_ in ((a,-1),(b,1)):   # end caps
                        q=at(k,sg*(HW[k%N]+2.3+1.2+.24)); t=TN[k%N]
                        ST[(k//SEG)%NSEG].box(q+[0,.1,0],RT[k%N][[0,0,1]]*[.34,0,.34],[0,.80,0],t*[.34,0,.34],(1,1,1,1),uvs=.5)
                else:
                    cc=(.93,.92,.90,0)
                    ribbon(lambda z:ST[z],a,b,[[-.02,.0],[1.0,.12-.0]],cc,2,uvscale=.25,latf=0.02,side=sg)
                    ribbon(lambda z:ST[z],a,b,[[.98,.0],[1.02,.92],[.96,.93],[.96,1.05],[1.42,1.05],[1.42,.93],[1.36,.92],[1.36,-1.5],[-1.2,-1.75]],cc,2,uvscale=.25,latf=0.,side=sg)
                    ribbon(cut,a,b,[[.96,-.6],[.96,1.35],[1.42,1.35],[1.42,-.6]],metal,1,side=sg)
                    o=np.arange(a,b+1)
                    V=at((o%N)[:,None],sg*(HW[o%N][:,None]+np.array([-.05,1.1]))); V[...,1]-=0.01
                    for z in np.unique((o[:-1]//SEG)%NSEG):
                        w=np.where((o[:-1]//SEG)%NSEG==z)[0]; sl=slice(w[0],w[-1]+2); VV=V[sl] if sg>0 else V[sl][:,::-1]; KC[z].grid(VV,(0,1,0),(0,0))
    # ---- viaduct: open-spandrel arch
    cc=(.93,.92,.90,0); k0,k1=BR0+7,BR1-7; km_=(k0+k1)//2; half=(k1-k0)/2*DS; mb=ST[(km_//SEG)%NSEG]
    A=at(k0,0);B=at(k1,0); ydeck=(A[1]+B[1])/2-1.9; rise=ydeck-4.5
    u=np.linspace(-1,1,33); arch=lambda u:ydeck-.5-rise*np.abs(u)**2.1
    def cent(u,lat): 
        k=(k0+k1)/2+u*(k1-k0)/2; i=int(np.floor(k)); f=k-i; return at(i,lat)*(1-f)+at(i+1,lat)*f
    for lt in (-3.6,3.6):
        for q in range(32):
            p0=cent(u[q],lt);p1=cent(u[q+1],lt); th=.8+.5*abs(u[q]); th1=.8+.5*abs(u[q+1])
            p0[1]=arch(u[q]);p1[1]=arch(u[q+1]); r=RT[km_][[0,0,1]]*[1.1,0,1.1]; h0=np.array([0,th,0]);h1=np.array([0,th1,0])
            for (e,g,n) in ((r,None,1),(-r,None,1)):
                c=[p0+e-h0,p0+e+h0,p1+e+h1,p1+e-h1]
                if np.dot(np.cross(c[3]-c[0],c[1]-c[0]),e)<0:c=c[::-1]
                mb.quad(*c,[(x_[2]*.25,-x_[1]*.25) for x_ in c],cc)
            for sgn in (1,-1):
                c=[p0-r+sgn*h0,p0+r+sgn*h0,p1+r+sgn*h1,p1-r+sgn*h1]
                if np.dot(np.cross(c[3]-c[0],c[1]-c[0]),[0,sgn,0])<0:c=c[::-1]
                mb.quad(*c,[(x_[2]*.25,x_[0]*.25) for x_ in c],cc if sgn>0 else (.6,.6,.6,0))
        for uu in np.linspace(-.92,.92,14):
            t_=cent(uu,lt); y1=t_[1]-1.7; y0=arch(uu)+.6
            if y1-y0>.7: mb.box([t_[0],(y0+y1)/2,t_[2]],RT[km_][[0,0,1]]*[.55,0,.55],[0,(y1-y0)/2,0],TN[km_]*[.4,0,.4],cc,uvs=.25)
    for kk in (BR0+4,BR1-4):   # abutment piers
        c=at(kk,0); g=min(float(ground(c[0],c[2])),c[1]-8)-6
        mb.box([c[0],(c[1]-1.6+g)/2,c[2]],RT[kk][[0,0,1]]*[6.6,0,6.6],[0,(c[1]-1.6-g)/2,0],TN[kk]*[1.6,0,1.6],cc,uvs=.25)
    # deck underside
    ks=np.arange(BR0-4,BR1+5,4); V=at(ks[:,None],np.array([-5.,5.])); V[...,1]-=1.7; mb.grid(V,(0,-1,0),np.stack([V[...,0],V[...,2]],-1)*.25,(.55,.55,.55,0),flip=True)
    # ---- tunnel lining and portals
    hwT=float(HW[TU0:TU1].max()); wall=hwT+1.25
    ang=np.linspace(0,np.pi,11); arcp=np.c_[np.cos(ang)*wall, 3.9+np.sin(ang)*3.1]; prof=np.r_[[[wall,-.1]],arcp,[[-wall,-.1]]]
    kt=np.r_[np.arange(TU0-3,TU1+3,2),TU1+3]
    for z in np.unique(kt[:-1]//SEG):
        w=np.where(kt[:-1]//SEG==z)[0]; kk=kt[w[0]:w[-1]+2]
        V=at(kk[:,None],prof[None,:,0]); V[...,1]=P[kk,1][:,None]+prof[None,:,1]
        ctrp=P[kk][:,None]+[0,3.,0]; n=ctrp-V; n-= (n*TN[kk][:,None]).sum(-1)[...,None]*TN[kk][:,None]; n/=np.linalg.norm(n,axis=-1)[...,None]
        d_=np.r_[0,np.cumsum(np.linalg.norm(np.diff(prof,axis=0),axis=1))]
        UV=np.stack(np.broadcast_arrays((kk*DS)[:,None]*.25,d_[None]*.25),-1); C=np.zeros(V.shape[:2]+(4,)); lum=np.where(prof[:,1]<2.2,.95,.62); C[...,:3]=lum[None,:,None]
        C[...,3]=-np.clip(smoothstep(0,18,np.minimum(kk-TU0+3,TU1+3-kk)*DS+2),0,1)[:,None]
        a_=np.cross(V[0,1]-V[0,0],V[1,0]-V[0,0])@n[0,0]; ST[z].grid(V,n,UV,C,flip=a_<0)
        for sg in (-1,1):  # walkway + collision walls
            q=at(kk[:,None],sg*(HW[kk][:,None]*np.array([1,0])+np.array([0,wall]))); q[:,0,1]+=.0; q[:,1,1]+=.02
            if sg<0:q=q[:,::-1]
            cw=np.zeros(q.shape[:2]+(4,)); cw[...,:3]=.6; cw[...,3]=C[:,0,3][:,None]
            ST[z].grid(q,(0,1,0),np.stack([q[...,0],q[...,2]],-1)*.25,cw); KC[z].grid(q,(0,1,0),(0,0))
            q=at(kk[:,None],np.full((1,2),sg*(wall-.05))); q[:,0,1]-=.6;q[:,1,1]+=4; BC[z].grid(q,(0,1,0),(0,0))
        lamp=np.arange(kk[0]+1,kk[-1],8)   # light panels, emissive flag through props atlas
        for k in lamp:
            c=P[k]+[0,6.75,0]; r=RT[k][[0,0,1]]*[.35,0,.35]; t=TN[k]*[1.6,0,1.6]; q=[c-r-t,c-r+t,c+r+t,c+r-t]
            if np.dot(np.cross(q[3]-q[0],q[1]-q[0]),[0,-1,0])<0:q=q[::-1]
            PR[z].quad(*q,((.905,.97),)*4,(1,.93,.78,1))
    for kp,sgn in ((TU0-3,-1),(TU1+3,1)):   # portal: 12 m deep mass with arched opening
        z=kp//SEG; o=P[kp]; r=np.array([RT[kp][0],0,RT[kp][1]]); f=np.array([TN[kp][0],0,TN[kp][2]])*sgn; f/=np.linalg.norm(f)
        top=12.6; hwf=19.0; mbp=ST[z]
        pp=[(wall,-1.0)]+[tuple(q) for q in arcp]+[(-wall,-1.0)]
        outp=[]
        for (lx,ly) in pp:
            if lx>=wall-1e-6: outp.append((hwf,ly if ly>0 else -1.))
            elif lx<=-wall+1e-6: outp.append((-hwf,ly if ly>0 else -1.))
            else: outp.append((lx/wall*hwf if abs(lx)>wall*.75 else lx*1.6,top))
        w3=lambda q,e=0.:o+r*q[0]+np.array([0,q[1],0])+f*e
        for q in range(len(pp)-1):
            c=[w3(pp[q]),w3(pp[q+1]),w3(outp[q+1]),w3(outp[q])]
            if np.dot(np.cross(c[2]-c[0],c[1]-c[0]),f)<0:c=[c[0],c[3],c[2],c[1]]
            loc=lambda x_:((x_-o)@r*.24,-(x_[1]-o[1])*.24)
            n=f; mbp.add(c,n,[loc(x_) for x_ in c],[0,1,2,0,2,3],(1,1,1,1))
        for (l0,l1) in ((-hwf,hwf),):
            c=[w3((l0,top)),w3((l1,top)),w3((l1,top),-12),w3((l0,top),-12)]
            if np.cross(c[3]-c[0],c[1]-c[0])[1]<0:c=c[::-1]
            mbp.quad(*c,[(x_@r*.5,x_@f*.5) for x_ in c])
        for sx in (-1,1):
            c=[w3((sx*hwf,-1)),w3((sx*hwf,top)),w3((sx*hwf,top),-12),w3((sx*hwf,-1),-12)]
            if np.dot(np.cross(c[3]-c[0],c[1]-c[0]),r*sx)<0:c=c[::-1]
            mbp.quad(*c,[(x_@f*.5,-x_[1]*.5) for x_ in c])
        mbp.box(w3((0,top+.05),.1),r*(hwf+.2),[0,.65,0],f*.6,(1,1,1,0),uvs=.25)
        # arch ring (voussoirs)
        for q in range(len(pp)-1):
            a_=np.array(pp[q]);b_=np.array(pp[q+1]); gr=lambda v_:np.array([v_[0]*1.1,(v_[1]-3.9)*1.18+3.9 if v_[1]>3.9 else v_[1]])
            c=[w3(a_,.18),w3(b_,.18),w3(gr(b_),.18),w3(gr(a_),.18)]
            if np.dot(np.cross(c[2]-c[0],c[1]-c[0]),f)<0:c=[c[0],c[3],c[2],c[1]]
            mbp.add(c,f,[((x_-o)@r*.3,-(x_[1])*.3) for x_ in c],[0,1,2,0,2,3],(.82,.8,.77,0))
        BC[z].box(w3(((wall+hwf)/2,3),-1.0),r*(hwf-wall)/2,[0,4,0],f*1.0); BC[z].box(w3((-(wall+hwf)/2,3),-1.0),r*(hwf-wall)/2,[0,4,0],f*1.0)
    # ---- props
    def seg(k): return PR[(k//SEG)%NSEG]
    def gy(q): return float(ground(q[0],q[2]))
    RZ=lambda k:np.array([RT[k][0],0,RT[k][1]]); TZ=lambda k:np.array([TN[k][0],0,TN[k][2]])/np.hypot(TN[k][0],TN[k][2])
    nprop=dict(marker=0,chevron=0,lamp=0,sign=0)
    for k in range(6,N-3,12):     # delineator posts both sides, 24 m apart
        if IS_TU[k] or IS_BR[k]: continue
        for si,sg in ((0,-1),(1,1)):
            if BAR[k,si]>=2: continue
            off=1.75; q=at(k,sg*(HW[k]+off),-.12); r=RZ(k);t=TZ(k)
            mb=seg(k); mb.box(q+[0,.5,0],r*.055,[0,.52,0],t*.025,(.93,.93,.91,1),uvc=W0)
            for d_ in (-1,1): 
                c=q+[0,.82,0]+t*d_*.028; p=[c-r*.05-[0,.09,0],c-r*.05+[0,.09,0],c+r*.05+[0,.09,0],c+r*.05-[0,.09,0]]
                if np.dot(np.cross(p[3]-p[0],p[1]-p[0]),t*d_)<0:p=p[::-1]
                mb.quad(*p,(W0,)*4,(.75,.12,.05,1) if (sg>0)==(d_<0) else (.9,.9,.9,1))
            nprop['marker']+=1
    def board(k,lat,w,h,y,uv,face=-1,legs=True,yaw=0.,back=(.35,.36,.37,1),flipu=False):
        q=at(k%N,lat); k=k%N; q[1]=max(q[1]-.4,gy(q)) ; r=RZ(k);t=TZ(k)*face; c_,s_=np.cos(yaw),np.sin(yaw); r2=r*c_+t*s_; t2=t*c_-r*s_; mb=seg(k)
        c=q+[0,y+h/2,0]; e=r2*w/2; v=np.array([0,h/2,0]); 
        right=np.cross([0,1.,0],t2); right=right/np.linalg.norm(right)*w/2   # viewer looks along -t2; his right
        u0,v0,u1,v1=uv
        if flipu:u0,u1=u1,u0
        p=[c-right-v,c-right+v,c+right+v,c+right-v]; tt=((u0,v1),(u0,v0),(u1,v0),(u1,v1))
        if np.dot(np.cross(p[3]-p[0],p[1]-p[0]),t2)<0:p=p[::-1];tt=tt[::-1]
        mb.quad(*[x_+t2*.03 for x_ in p],tt)
        mb.quad(*[x_ for x_ in p[::-1]],(W0,)*4,back)
        if legs:
            for s2 in ((-.38,.38) if w>1.2 else (0,)):
                b_=q+e*2*s2; mb.box(b_+[0,(y+h*.9)/2-.3,0]-t2*.05,r2*.045,[0,(y+h*.9)/2+.3,0],t2*.045,(.5,.51,.52,1),uvc=W0)
    CH=(.004,.160,.246,.402)
    kc=0
    for sg,nm in ((1,"R"),(-1,"L")):
        o=gauss_closed(np.clip(-sg*CUR,0,1),4)>1/95
        for a,b in segs(np.where(o,1,0),1):
            stp=5 if np.abs(CUR[np.arange(a,b)%N]).max()>1/35 else 9
            for k in range(a+1,b+1,stp):
                if IS_BR[k%N] or IS_TU[k%N]: continue
                board(k,sg*(HW[k%N]+3.6),.95,.95,1.05,CH,-1,flipu=(sg>0),yaw=0); nprop['chevron']+=1
            for dist,uv in ((50,(.63,.41,.75,.59)),(100,(.505,.41,.625,.59))):
                kk=int(a-dist/DS)
                if stp==5 and not IS_TU[kk%N] and not IS_BR[kk%N]: board(kk,HW[kk%N]+3.4,1.0,1.5,.9,uv); nprop['sign']+=1
    # lamps on the start straight and approach to the viaduct
    for k in list(range(-40,310,16))+list(range(BR0-60,BR0-8,16))+list(range(BR1+10,BR1+40,16)):
        k%=N; q=at(k,-(HW[k]+3.0)); q[1]-=.3; r=RZ(k); mb=seg(k)
        mb.tube([q,q+[0,4,0],q+[0,7.6,0],q+[0,8.4,0]+r*.5,q+[0,8.7,0]+r*2.1],[.10,.08,.06,.05,.045],5,(.40,.43,.42,1),W0)
        c=q+[0,8.66,0]+r*2.5; mb.box(c,r*.5,[0,.07,0],TZ(k)*.17,(.40,.43,.42,1),uvc=W0)
        t=TZ(k); p=[c-r*.42-t*.13,c-r*.42+t*.13,c+r*.42+t*.13,c+r*.42-t*.13]; p=[x_-[0,.08,0] for x_ in p]
        if np.cross(p[3]-p[0],p[1]-p[0])[1]>0:p=p[::-1]
        mb.quad(*p,((.905,.97),)*4,(1,.9,.7,.5)); nprop['lamp']+=1
    # start gantry
    k=0; r=RZ(k);t=TZ(k); o=P[k]; mb=seg(k); dk=(.16,.17,.19,1); w=HW[0]+3.0
    for sg in (-1,1):
        for dz in (-.45,.45):
            for dx in (-.45,.45): mb.tube([o+r*(sg*w+dx)+t*dz+[0,-.8,0],o+r*(sg*w+dx)+t*dz+[0,7.3,0]],.07,5,dk,W0)
        for y in np.arange(.3,7,1.1):
            for s1,s2 in (((-.45,-.45),(.45,-.45)),((.45,.45),(-.45,.45)),((-.45,.45),(-.45,-.45)),((.45,-.45),(.45,.45))):
                mb.tube([o+r*(sg*w+s1[0])+t*s1[1]+[0,y,0],o+r*(sg*w+s2[0])+t*s2[1]+[0,y+1.1,0]],.035,3,dk,W0)
        mb.box(o+r*sg*w+[0,-.1,0],r*.8,[0,.5,0],t*.8,(.6,.6,.6,1),uvc=W0)
        BC[(k//SEG)%NSEG].box(o+r*sg*w+[0,1.5,0],r*.6,[0,2,0],t*.6)
    mb.box(o+[0,6.6,0],r*(w+.5),[0,.95,0],t*.45,dk,uvc=W0,bottom=True)
    for d_ in (-1,1):
        c=o+[0,6.6,0]+t*d_*.48; rr=np.cross([0,1.,0],t*d_); wv=7.6; v=np.array([0,.8,0]); p=[c-rr*wv-v,c-rr*wv+v,c+rr*wv+v,c+rr*wv-v]; tt=((.0,.15),(.0,.003),(1,.003),(1,.15))
        if np.dot(np.cross(p[3]-p[0],p[1]-p[0]),t*d_)<0:p=p[::-1];tt=tt[::-1]
        mb.quad(*p,tt)
    # signs
    BB1=(.254,.160,.622,.402);BB2=(.630,.160,.996,.402);DS1=(.004,.41,.495,.65);DS2=(.004,.66,.495,.90)
    for (s,lt,w_,h_,y,uv) in ((90,-12,7,3.4,1.6,BB1),(260,-12.5,7,3.4,1.6,BB2),(470,-12,7,3.4,1.6,BB1),(1690,-7.5,3.6,1.8,1.5,DS1),(2030,8,3.6,1.8,1.5,DS2),(3890,8,3.6,1.8,1.5,DS1),(4380,8.5,3.4,1.7,1.5,DS2),(5060,8.5,6,2.9,1.5,BB2),(5900,8,3.6,1.8,1.5,DS1),(6650,9,6,2.9,1.5,BB1)):
        k=int(s/DS); board(k,np.sign(lt)*(HW[k]+abs(lt)-6.0),w_,h_,y,uv,yaw=-.12*np.sign(lt)); nprop['sign']+=1
    tri=[0,0,0]
    for z in range(NSEG):
        ctr=P[min(z*SEG+SEG//2,N-1)]
        for q,(mb,nm) in enumerate(((ST[z],"struct"),(PR[z],"props"),(KB[z],"kerb"))):
            o=mb.out()
            if o is None: continue
            if nm=='struct': cc_=o[4].copy(); o[4]=np.c_[cc_[:,:3].mean(1),np.clip(-cc_[:,3],0,1),cc_[:,3]>.5,1-((o[0][:,0]>1000)&(o[0][:,2]>226)&(o[0][:,2]<378)).astype(float)].astype(np.float32)
            tri[q]+=len(o[5])//3; PK.mesh("%s_%d"%(nm,z),o,ctr,"nuc",kind=nm,seg=z,lod=0)
        for mb,sf in ((KB[z],1),(BC[z],5),(KC[z],0)):
            o=mb.out()
            if o: PK.soup("col%d_%d%s"%(sf,z,"b" if mb is KC[z] else ""),o[0],o[5],surface=sf,seg=z)
    lim=np.where(BAR>0,1,0)
    PK.close(); np.savez(os.path.join(RAW,"road_meta.npz"),BAR=BAR,line=line)
    print("segments",NSEG,"kerbs",nk,"barriers",nb,"cover L/R %.0f %.0f m"%((BAR[:,0]>0).sum()*DS,(BAR[:,1]>0).sum()*DS),"tris struct/props/kerb",tri,nprop, "MB %.1f"%(os.path.getsize(os.path.join(RAW,"road.bin"))/1e6))
