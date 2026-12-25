"""Deterministic placement of trees, shrubs, rocks, grass -> raw/scatter.npz"""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from roadmesh import *
BAR=np.load(os.path.join(RAW,'road_meta.npz'))['BAR']
gz,gx=np.gradient(M,CELL); NY=1/np.sqrt(1+gx**2+gz**2)
def samp(A,x,z):
    fx=np.clip((x-ORG)/CELL,0,NG-1.01); fz=np.clip((z-ORG)/CELL,0,NG-1.01); i=fx.astype(int); j=fz.astype(int); u=fx-i;v=fz-j
    return (A[j,i]*(1-u)+A[j,i+1]*u)*(1-v)+(A[j+1,i]*(1-u)+A[j+1,i+1]*u)*v
Dg=TD["d"]; SDg=TD["sd"]
def forest(x,z,h):
    """0..1 forest density"""
    f=fbm(x/210,z/210,4,55)+.35*fbm(x/60,z/60,3,56)
    valley=smoothstep(-420,-620,x)*smoothstep(620,420,z); summit=smoothstep(-300,-420,z)
    coast=smoothstep(60,240,samp(SDg,x,z))
    v=.10+.62*valley+.42*summit+f*.9
    return np.clip(v*1.35,0,1)*(.12+.88*coast)*smoothstep(470,300,h)
def jit(rs,step,x0,x1,z0,z1):
    gx_,gz_=np.meshgrid(np.arange(x0,x1,step),np.arange(z0,z1,step)); 
    return (gx_+rs.rand(*gx_.shape)*step).ravel(),(gz_+rs.rand(*gz_.shape)*step).ravel()
def main():
    rs=np.random.RandomState(11); E=1500
    X=[];Z=[]
    for step,d0,d1 in ((6.2,0,70),(8.6,70,190),(13,190,480),(21,480,1e9)):
        x,z=jit(rs,step,-E,E,-E,900); d=samp(Dg,x,z); k=(d>=d0)&(d<d1); X.append(x[k]);Z.append(z[k])
    x=np.concatenate(X);z=np.concatenate(Z); h=ground(x,z); ny=samp(NY,x,z); fo=forest(x,z,h)
    d,ix,lat=near(x,z); hw=HW[ix]; side=(lat>0).astype(int); bar=BAR[ix,side]
    ok=(rs.rand(len(x))<fo**1.15)&(ny>np.where(d>250,.56,.72))&(h>5)&(samp(SDg,x,z)>16)
    ok&=d>hw+7.2+3*rs.rand(len(x)); ok&=~(IS_TU[ix]&(d<13)); ok&=~(IS_BR[ix]&(d<14))
    # keep the sea view open on the start straight and coast
    ok&=~((samp(SDg,x,z)<48)&(d<60)&(rs.rand(len(x))>.12))
    # hairpin infield stays partly open
    x,z,h,d,ny,fo=[q[ok] for q in (x,z,h,d,ny,fo)]; n=len(x)
    sd=samp(SDg,x,z); u=rs.rand(n); mix=fbm(x/160,z/160,3,99)
    con=smoothstep(35,95,h+22*mix)*.75+.12; con=np.where(sd<150,con*.35,con)
    sp=np.where(u<con,0,np.where(u<con+(1-con)*.55,1,2)).astype(int)
    sc=np.where(sp==0,rs.uniform(.72,1.25,n),np.where(sp==1,rs.uniform(.75,1.2,n),rs.uniform(.75,1.25,n)))
    sc*=np.where(sd<120,.78,1)*(1+.12*(fo-.5))
    sc=np.where(d<18,np.minimum(sc,1.0),sc)
    trees=np.c_[x,h-.15-.5*(1-ny),z,sc,rs.rand(n)*2*np.pi,sp,rs.rand(n),d]
    # shrubs
    x,z=jit(rs,4.6,-1200,1200,-900,800); d,ix,lat=near(x,z); hw=HW[ix]; k=(d>hw+4.2)&(d<95); x,z,d,ix,hw=x[k],z[k],d[k],ix[k],hw[k]
    h=ground(x,z);ny=samp(NY,x,z);p=np.clip(.22+.5*fbm(x/38,z/38,3,71)+.12*forest(x,z,h),0,1)*smoothstep(95,30,d)
    off=np.minimum(np.abs(d-hw-8),20)
    k=(rs.rand(len(x))<p)&(ny>.62)&(h>4)&(samp(SDg,x,z)>7)&~IS_BR[ix]&~(IS_TU[ix]&(d<14)); x,z,h,d=x[k],z[k],h[k],d[k]; n=len(x)
    shrubs=np.c_[x,h-.12,z,rs.uniform(.6,1.5,n)*np.where(d<14,.7,1),rs.rand(n)*2*np.pi,rs.randint(0,4,n),rs.rand(n),d]
    # rocks: scree below cuttings, coast, scattered
    x,z=jit(rs,6.0,-1200,1200,-900,900); d,ix,lat=near(x,z); hw=HW[ix]; k=(d>hw+5)&(d<150); x,z,d,ix,hw=x[k],z[k],d[k],ix[k],hw[k]
    h=ground(x,z); ny=samp(NY,x,z); sd=samp(SDg,x,z)
    p=.012+.16*smoothstep(.93,.72,ny)+.30*np.exp(-(sd/9)**2)*(h<7)+.05*smoothstep(.1,.5,fbm(x/50,z/50,3,81))
    k=(rs.rand(len(x))<p)&(h>-2.5)&~(IS_BR[ix]&(d<10))&~(IS_TU[ix]&(d<14)); x,z,h,d,sd,ny=[q[k] for q in (x,z,h,d,sd,ny)]; n=len(x)
    s=rs.uniform(.5,1.4,n)**1.6*np.where(sd<14,2.6,1.0)*np.where(ny<.8,1.6,1); s=np.where(d<16,np.minimum(s,.7),np.where((d<70)&(h>6),np.minimum(s,1.3),s))
    rocks=np.c_[x,h-.22*s,z,s,rs.rand(n)*2*np.pi,rs.randint(0,2,n),rs.rand(n),d]
    # grass along the verge
    G=[]
    for sg in (-1,1):
        m=int(N*DS/.10); s_=rs.rand(m)*N; o=1.7+8.6*rs.rand(m)**1.35; k0=s_.astype(int); f=s_-k0; hh=HW[k0]
        a=at(k0,sg*(hh+o)); b=at(k0+1,sg*(HW[(k0+1)%N]+o)); q=a*(1-f[:,None])+b*f[:,None]
        # height from the verge surface itself
        t=shape(q[:,0],q[:,2])[0]; pl=q[:,1]-.03-.05*o/1.5; w=smoothstep(2.0,5.5,o); y=pl*(1-w)+t*w
        bar=BAR[k0,int(sg>0)]; clump=fbm(q[:,0]/9,q[:,2]/9,3,31)+.5*fbm(q[:,0]/45,q[:,2]/45,2,32)
        dens=np.clip(.62+.9*clump,0.05,1)*smoothstep(1.5,3.4,o); sd=samp(SDg,q[:,0],q[:,2]); beach=smoothstep(-600,-760,q[:,0])*smoothstep(500,690,q[:,2])*(sg>0)
        ok=(rs.rand(m)<dens*(1-.7*beach))&~IS_BR[k0]&~IS_TU[k0]&(sd>5)&~((bar>0)&(np.abs(o-2.5)<.45))
        ok&=~((np.abs(k0-TU0)<9)|(np.abs(k0-TU1)<9))
        G.append(np.c_[q[:,0],y-.03,q[:,2],rs.uniform(.65,1.25,m)*(.7+.5*smoothstep(2,5,o)),rs.rand(m)*2*np.pi,(rs.rand(m)<.22),rs.rand(m),s_][ok])
    G=np.concatenate(G)
    np.savez(os.path.join(RAW,"scatter.npz"),trees=trees.astype(np.float32),shrubs=shrubs.astype(np.float32),rocks=rocks.astype(np.float32),grass=G.astype(np.float32))
    print("trees",len(trees),np.bincount(trees[:,5].astype(int)),"d<60:",(trees[:,7]<60).sum(),"shrubs",len(shrubs),"rocks",len(rocks),"grass",len(G))
if __name__=="__main__": main()
