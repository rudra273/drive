"""Terrain chunks+LODs, PVS, macro/control/shadow/sea maps, backdrop, procedural tiles -> raw/terrain.{bin,json}, world/tex/*.png"""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from scatter import *
import json, time
TEX=os.path.join(WORLD,"tex"); os.makedirs(TEX,exist_ok=True)
S=dict(np.load(os.path.join(RAW,"scatter.npz")))
SUNS=[(-.55,.83,47.9),(-.80,.60,19.1),(.80,.60,6.1),(-.4,.9,40.7)]   # direction towards the sun (x,z), elevation
def sundir(i):
    x,z,e=SUNS[i]; l=np.hypot(x,z); e=np.radians(e); return np.array([x/l*np.cos(e),np.sin(e),z/l*np.cos(e)])
def tomap(A,n):
    """resample 4 m grid to n x n texel centres over the core square"""
    c=(np.arange(n)+.5)/n*SIZE+ORG; x,z=np.meshgrid(c,c); return samp(A,x.ravel(),z.ravel()).reshape(n,n)
def main():
    t0=time.time(); PK=Pack("terrain"); IDX=TD["ix"]; LAT=TD["lat"]; D=TD["d"]; SD=TD["sd"]
    X,Z=grid(); nrm=np.stack([-gx,np.ones_like(M),-gz],-1); nrm/=np.linalg.norm(nrm,axis=-1)[...,None]
    tu=IS_TU[IDX]; roof=tu&(np.abs(LAT)<45); mouth=np.zeros_like(roof)
    # lod height grids: minimum filtered near the road so coarse triangles never poke through it
    def minf(A,r):
        o=A.copy()
        for dz in range(-r,r+1):
            for dx in range(-r,r+1): o=np.minimum(o,np.roll(np.roll(A,dz,0),dx,1))
        return o
    w1=smoothstep(34,20,D); w2=smoothstep(52,30,D); w4=smoothstep(80,50,D)
    M1=M*(1-w1)+(minf(M,2)-.5)*w1; M2=M*(1-w2)+(minf(M,4)-1.5)*w2; M4=M*(1-w4)+(minf(M,8)-3)*w4
    ro=roof&(D<40); M1[ro]=M[ro]; M2[ro]=M[ro]; M4[ro]=M[ro]
    CH=32; NC=(NG-1)//CH; tri=0; info=[]; soup_n=0
    def patch(j0,i0,cells,step,HH,skirt):
        jj=np.arange(j0,j0+cells+1,step); ii=np.arange(i0,i0+cells+1,step); V=np.stack([X[np.ix_(jj,ii)],HH[np.ix_(jj,ii)],Z[np.ix_(jj,ii)]],-1); Nn=nrm[np.ix_(jj,ii)]
        r,c=len(jj),len(ii); I=np.arange(r*c).reshape(r,c); a=I[:-1,:-1];b=I[:-1,1:];e=I[1:,1:];f=I[1:,:-1]
        t=np.stack([a,b,e,a,e,f],-1).reshape(-1,3)
        rf=roof[np.ix_(jj,ii)].ravel(); la=np.abs(LAT[np.ix_(jj,ii)]).ravel(); dd=D[np.ix_(jj,ii)].ravel()
        if rf.any():
            cnt=rf[t].sum(1); k=(cnt>0)&(cnt<3)&(np.where(dd[t]<40,la[t],99).min(1)<=10.5); t=t[~k]
        # under water: drop triangles fully below -7 m
        k=V.reshape(-1,3)[:,1][t].max(1)<-7; t=t[~k]
        m=MB(); m.add(V.reshape(-1,3),Nn.reshape(-1,3),(0,0),t,(0,0,0,0)); ns=len(t)
        for e_,rev in ((I[0],1),(I[-1],0),(I[:,0],0),(I[:,-1],1)):
            p=V.reshape(-1,3)[e_]; n=Nn.reshape(-1,3)[e_]; q=np.stack([p,p-[0,skirt,0]],1)
            m.grid(q,np.stack([n,n],1),(0,0),(0,0,0,0),flip=bool(rev))
            m.grid(q,np.stack([n,n],1),(0,0),(0,0,0,0),flip=not rev) if False else None
        return m,t,V.reshape(-1,3)
    vis=np.zeros((NC,NC),bool)
    farr=smoothstep(150,500,D); rockw=smoothstep(.80-.22*farr,.66-.24*farr,nrm[...,1]); sandw=((smoothstep(-560,-740,X)*smoothstep(600,700,Z)*smoothstep(64,30,SD))+smoothstep(4,1.0,M)*(1-rockw))*(M<16)
    sandw=np.clip(sandw,0,1)
    for j in range(NC):
        for i in range(NC):
            s=(slice(j*CH,j*CH+CH+1),slice(i*CH,i*CH+CH+1))
            if M[s].max()<-5: continue
            vis[j,i]=True; dm=float(D[s].min()); ctr=(X[s].mean(),0,Z[s].mean()); near_mouth=bool((roof[s]).any())
            for lod,st,HH,sk in ((0,1,M,3.),(1,2,M1,6.),(2,4,M2,12.)):
                if lod==0 and dm>230: continue
                m,t,V=patch(j*CH,i*CH,CH,st,HH,sk); PK.mesh("t_%d_%d_%d"%(j,i,lod),m,ctr,"n",kind="terrain",cj=j,ci=i,lod=lod,mouth=near_mouth)
                if lod==0:
                    tri+=len(t); k=(np.where(True,D[s].ravel(),0)[t].min(1)<62)
                    if k.any():
                        t=t[k]; sw=sandw[s].ravel()[t].mean(1); rw=rockw[s].ravel()[t].mean(1); cls=np.where(sw>.5,4,np.where(rw>.6,2,3))
                        for c in (2,3,4):
                            if (cls==c).any(): PK.soup("tcol_%d_%d_%d"%(j,i,c),V,t[cls==c],surface=c,cj=j,ci=i); soup_n+=(cls==c).sum()
    NS=NC//4
    for j in range(NS):
        for i in range(NS):
            if vis[j*4:j*4+4,i*4:i*4+4].any():
                m,_,_=patch(j*128,i*128,128,4,M2,45.); PK.mesh("s_%d_%d"%(j,i),m,(X[0,i*128+64],0,Z[j*128+64,0]),"n",kind="super",cj=j,ci=i)
    print("chunks",vis.sum(),"L0 tris",tri,"collision tris",soup_n,"t%.0f"%(time.time()-t0))
    # ---- PVS: sections of 32 stations
    LOW=np.minimum(M,H_ if False else M).astype(np.float32); SECT=32; nsec=int(np.ceil(N/SECT)); T5=5
    trees=S["trees"]; tall=np.zeros((NC,NC)); q=((trees[:,[2,0]]-ORG)/(CELL*CH)).astype(int); np.maximum.at(tall,(q[:,0],q[:,1]),18)
    tj,ti=np.where(vis); o=(np.arange(T5)+.0)/(T5-1)*.98+.01; ox,oz=np.meshgrid(o,o)
    tx=(ti[:,None]+ox.ravel()[None])*CH*CELL+ORG; tz=(tj[:,None]+oz.ravel()[None])*CH*CELL+ORG; ty=samp(M,tx.ravel(),tz.ravel()).reshape(tx.shape)+np.maximum(tall[tj,ti],3)[:,None]
    f=np.linspace(.015,.985,72)**1.0; bits=np.zeros((nsec,NC*NC),np.uint8); cx=tx.mean(1);cz=tz.mean(1)
    for s in range(nsec):
        v=np.zeros(len(tj),bool)
        for k in range(s*SECT,min(s*SECT+SECT+1,N+1),11):
            e=P[k%N]+[0,5.,0]; dd=np.hypot(cx-e[0],cz-e[2]); v|=dd<230; rem=np.where(~v)[0]
            if not len(rem): continue
            gx_=e[0]+(tx[rem][...,None]-e[0])*f; gz_=e[2]+(tz[rem][...,None]-e[2])*f; gy_=e[1]+(ty[rem][...,None]-e[1])*f
            ii=np.clip(((gx_-ORG)/CELL+.5).astype(np.int32),0,NG-1); jj=np.clip(((gz_-ORG)/CELL+.5).astype(np.int32),0,NG-1)
            v[rem]|=(LOW[jj,ii]<gy_+1.0).all(-1).any(-1)
        bits[s,tj*NC+ti]=v
    b2=bits|np.roll(bits,1,0)|np.roll(bits,-1,0)
    PK.data("pvs",b2,np.uint8,section=SECT,nc=NC,chunk=CH*CELL); print("PVS avg visible chunks %.0f max %d of %d t%.0f"%(b2.sum(1).mean(),b2.sum(1).max(),vis.sum(),time.time()-t0))
    # ---- backdrop
    na,nr=192,30; r=1250*(9800/1250)**(np.linspace(0,1,nr)); a=np.linspace(0,2*np.pi,na+1); A,R_=np.meshgrid(a,r); x=np.cos(A)*R_; z=np.sin(A)*R_
    d,_,_=near(x.ravel(),z.ravel()); d=d.reshape(x.shape); base=field(x.ravel(),z.ravel(),3.0,1600.).reshape(x.shape); nat,sd=natural(x,z,d,base)
    alp=smoothstep(1700,5200,R_)*smoothstep(0,1400,sd); y=nat+alp*(620*ridged(x/2300,z/2300,6,61)**1.25+120)*(.55+.45*smoothstep(500,-2500,z))
    for (ix_,iz_,rx,rz,hh) in ((-2300,3300,520,300,150),(-1650,3700,300,200,70),(3100,2500,600,330,190),(2350,2900,190,130,60),(5200,900,900,500,260)):
        q=np.exp(-(((x-ix_)/rx)**2+((z-iz_)/rz)**2)); y=np.maximum(y,(-22+(hh+22)*q*(.55+.75*ridged(x/420,z/420,5,33))))
    ins=np.maximum(np.abs(x),np.abs(z))<1536+20; y=np.where(ins,y-60,y); y=np.where(ins,np.minimum(y,-30+0*y),y) if False else y
    V=np.stack([x,y,z],-1); du=np.gradient(V,axis=0);dv=np.gradient(V,axis=1); nn=np.cross(dv,du); nn/=np.linalg.norm(nn,axis=-1)[...,None]; nn*=np.sign(nn[...,1:2])
    rk=smoothstep(.72,.50,nn[...,1])*.9+smoothstep(500,760,y)*.3; gn=fbm(x/400,z/400,3,15)*.5+.5
    c=np.array([.038,.058,.020])*(1-gn[...,None])+np.array([.075,.088,.030])*gn[...,None]; c=c*(1-np.clip(rk,0,1)[...,None])+np.array([.13,.118,.10])*np.clip(rk,0,1)[...,None]
    m=MB(); m.grid(V,nn,(0,0),np.concatenate([c*1.35,np.ones(c.shape[:2]+(1,))],-1)); vv=m.out(); t=vv[5].reshape(-1,3); t=t[vv[0][t][:,:,1].max(1)>-3]; vv[5]=t.ravel()
    a_,b_,c_=vv[0][t[0]]; up=np.cross(c_-a_,b_-a_)[1]>0
    if not up: vv[5]=t[:,::-1].ravel()
    PK.mesh("backdrop",vv,(0,0,0),"nc",kind="backdrop")
    # collision safety net 16 m
    sn=minf(M,2)-2.0; q=IS_TU[IDX]|(np.minimum(np.abs(IDX-TU0),np.abs(IDX-TU1))<20); q=q&(D<46); sn[q]=np.minimum(sn[q],P[IDX,1][q]-6.0)
    PK.data("safety",sn[::4,::4],np.float32,cell=16.0); PK.data("height",M[::2,::2],np.float32,cell=8.0); PK.close()
    # ---- maps
    n=2048; hm=tomap(M,n); c=(np.arange(n)+.5)/n*SIZE+ORG; x,z=np.meshgrid(c,c); px=SIZE/n
    trees_h=np.where(trees[:,5]==0,19,np.where(trees[:,5]==1,12,8))*trees[:,3]; trees_r=np.where(trees[:,5]==0,2.7,np.where(trees[:,5]==1,3.3,4.2))*trees[:,3]
    # canopy cover (also used as AO and forest floor)
    cov=np.zeros((n,n),np.float32); qx=((trees[:,0]-ORG)/px).astype(int);qz=((trees[:,2]-ORG)/px).astype(int); np.add.at(cov,(qz,qx),trees_r**2*3.14/px**2); cov=np.clip(blur2(cov,2.6),0,1)
    ao=np.clip(1-np.clip(blur2(hm,6)-hm,0,8)*.075-np.clip(blur2(hm,22)-hm,0,25)*.016,.35,1)*(1-.45*np.clip(cov*1.3,0,1))
    n1=1024; h1=tomap(np.maximum(M,0),n1); p1=SIZE/n1
    for i in range(4):
        L=sundir(i); hx,hz=L[0]/np.hypot(L[0],L[2]),L[2]/np.hypot(L[0],L[2]); tan=L[1]/np.hypot(L[0],L[2]); pad=1; lit=np.full((n1,n1),1.,np.float32); st=1.0; kk=2.0
        soft=.012 if i!=3 else .2
        while kk*p1*tan<520 and kk<900:
            sx=int(round(hx*kk)); sz=int(round(hz*kk)); 
            src=h1[max(0,sz):n1+min(0,sz),max(0,sx):n1+min(0,sx)]; dst=(slice(max(0,-sz),n1-max(0,sz)),slice(max(0,-sx),n1-max(0,sx)))
            dist=np.hypot(sx,sz)*p1; over=(src-h1[dst])-dist*tan; lit[dst]=np.minimum(lit[dst],np.clip(.5-over/(dist*soft*2+1.2),0,1)); kk*=1.0+.006; kk+=.35
        lit=blur2(lit,.8); lit=np.clip(np.repeat(np.repeat(lit,2,0),2,1),0,1); lit=blur2(lit,1.2)
        ts=np.zeros((n,n),np.float32); cot=1/tan; k=trees[:,7]<420
        for tr,th_,rr in zip(trees[k],trees_h[k],trees_r[k]):
            top=th_; Lsh=min(top*cot,70); steps=max(2,int(Lsh/(rr*.7))+1)
            for q in range(steps):
                f_=(q+.6)/steps; hh=f_*top; rad=rr*((1-f_)*1.05+.15 if tr[5]==0 else (1.0 if f_>.35 else .3)); rad=max(rad,.7)
                cx_=(tr[0]-hx*hh*cot-ORG)/px; cz_=(tr[2]-hz*hh*cot-ORG)/px; rp=rad/px+.6; a0=int(cx_-rp);a1=int(cx_+rp)+1;b0=int(cz_-rp);b1=int(cz_+rp)+1
                if a0<0 or b0<0 or a1>=n or b1>=n: continue
                gx_=np.arange(a0,a1+1)+.5-cx_; gz_=np.arange(b0,b1+1)+.5-cz_; w=np.clip(rp-np.sqrt(gx_[None]**2+gz_[:,None]**2),0,1)*.82
                ts[b0:b1+1,a0:a1+1]=np.maximum(ts[b0:b1+1,a0:a1+1],w)
        ts=blur2(ts,.6)
        if i==3: lit[:]=lit*.3+.7; ts*=.35
        write_png(os.path.join(TEX,"shadow_%d.png"%i),np.stack([lit,1-ts,ao],-1)); print("shadow",i,"lit frac %.2f"%lit.mean(),"t%.0f"%(time.time()-t0))
    ny=tomap(nrm[...,1].astype(np.float32),n); d2=tomap(D,n); sd2=tomap(SD,n); rock=tomap(rockw,n); rock=smoothstep(.25,.75,rock+.35*fbm(x/14,z/14,3,44)*(rock>.02)); sand=np.clip(tomap(sandw,n)+.25*fbm(x/22,z/22,3,45)*(tomap(sandw,n)>.05),0,1)
    fo=np.clip(cov*1.15+.25*forest(x.ravel(),z.ravel(),hm.ravel()).reshape(n,n),0,1); g1=fbm(x/260,z/260,4,12)*.5+.5; g2=fbm(x/36,z/36,4,13)*.5+.5; g3=fbm(x/7,z/7,2,14)
    lush=np.array([.052,.078,.018]); olive=np.array([.092,.105,.032]); gold=np.array([.170,.140,.062]); floor=np.array([.060,.052,.030]); rk1=np.array([.150,.132,.110]); rk2=np.array([.088,.082,.074]); sn=np.array([.36,.295,.20]); wet=np.array([.10,.095,.08]); grav=np.array([.17,.15,.12])
    mix=lambda a,b,t:a*(1-t[...,None])+b*t[...,None]
    dry=np.clip(smoothstep(.38,.75,g1*.6+g2*.4+.22*smoothstep(120,20,sd2)-.10*smoothstep(-400,-700,x)),0,1)
    col=mix(np.broadcast_to(lush,(n,n,3)),olive,g2); col=mix(col,gold,dry*.55); soil=smoothstep(.60,.80,fbm(x/95,z/95,4,23)*.5+.5)*(1-fo); col=mix(col,np.array([.135,.105,.068]),soil*.6); col=mix(col,floor,fo*.8); grv=np.clip(smoothstep(.62,.85,fbm(x/18,z/18,3,16)*.5+.5)*.5,0,1)*(1-fo)
    col=mix(col,grav,grv); rkc=mix(np.broadcast_to(rk1,(n,n,3)),rk2,np.clip(fbm(x/30,hm/6,4,17)*.7+.5,0,1)); col=mix(col,rkc,rock); col=mix(col,sn,sand*(1-rock)); wetm=smoothstep(3.2,.6,hm); col=mix(col,wet if False else col*.42,wetm)
    col=col*(1+.16*g3[...,None]); write_png(os.path.join(TEX,"macro.png"),np.clip(col*1.0,0,1)**(1/2.2)); print("macro mean",col.mean((0,1)))
    q=lambda A:A[::2,::2]*.25+A[1::2,::2]*.25+A[::2,1::2]*.25+A[1::2,1::2]*.25
    write_png(os.path.join(TEX,"control.png"),np.stack([q(rock),q(np.clip(grv*1.6+wetm*.0,0,1)),q(sand),q(np.clip(fo*1.1+dry*.35,0,1))],-1))
    h0=tomap(M,1024); write_png(os.path.join(TEX,"sea.png"),np.stack([np.clip(-h0/16,0,1),np.clip(blur2(h0,2.0)/16+.5,0,1),np.zeros_like(h0)],-1))
    print("maps t%.0f"%(time.time()-t0))
if __name__=="__main__": main()
