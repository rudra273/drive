"""track + scatter tables -> flat binaries for bake.gd (also places scanned cliff pieces)"""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from maps import *
class W:
    def __init__(s,n): s.f=open(os.path.join(RAW,n+".bin"),"wb"); s.n=n; s.j={}
    def a(s,x,t): x=np.ascontiguousarray(x,t); o=s.f.tell(); s.f.write(x.tobytes()); return [o,x.nbytes]
    def close(s): s.f.close(); json.dump(s.j,open(os.path.join(RAW,s.n+".json"),"w"))
w=W("track"); w.j.update(p=w.a(P,np.float32),t=w.a(TN,np.float32),hw=w.a(HW,np.float32),bank=w.a(BK,np.float32),ds=DS,L=float(T['L']),br0=BR0,br1=BR1,tu0=TU0,tu1=TU1,suns=[[float(q) for q in sundir(i)] for i in range(4)]); w.close()
SECT=32; NS_=int(np.ceil(N/SECT)); w=W("scatter"); SHORE=22; rs=np.random.RandomState(4)
# scanned rock faces against the cuttings: rows x,y,z,scale,yaw,sp,rnd,d
C=[]
def faces(k0,k1,sg,step,off,s0,s1,sp=0,dy=-2.8):
    for k in np.arange(k0,k1,step):
        k=int(k)%N; o=HW[k]+off+rs.uniform(-.4,.6); q=at(k,sg*o); fx,fz=-sg*RT[k]; yaw=np.arctan2(fx,fz)+rs.uniform(-.25,.25); C.append([q[0],P[k,1]+dy+rs.uniform(-.5,.3),q[2],rs.uniform(s0,s1),yaw,sp,rs.rand(),o])
for sg in (-1,1): faces(TU0-34,TU0-6,sg,4,8.2,.85,1.15); faces(TU1+7,TU1+34,sg,4,8.2,.85,1.15)
for sg in (-1,1):
    for k in range(0,N,5):   # any other steep cutting
        if IS_BR[k] or IS_TU[k] or min(abs(k-TU0),abs(k-TU1))<38: continue
        a=at(k,sg*(HW[k]+17)); b=at(k,sg*(HW[k]+9)); rise=float(ground(a[0],a[2])-ground(b[0],b[2]))
        if rise>6.2: faces(k,k+1,sg,1,10.5,.8,1.15)
n1=len(C)
# shore cliffs: scan pieces set into the gorge walls and the brink, seen from the viaduct and the bends before and after it
rc=np.random.RandomState(9); xs,zs=np.meshgrid(np.arange(890,1100,2.),np.arange(150,440,2.)); xs,zs=[(q+rc.uniform(-1,1,q.shape)).ravel() for q in (xs,zs)]
dx,dz=samp(gx,xs,zs),samp(gz,xs,zs); st=np.hypot(dx,dz)+1e-6; h=samp(M,xs,zs); dr=near(xs,zs)[0]
brink=samp(M,xs+dx/st*10,zs+dz/st*10)   # ground 10 m further into the land
ok=(st>1.1)&(dr>17)&(dr<95)&(h>3)&(brink>14)
done=[]
for i in rc.permutation(np.where(ok)[0]):
    if len(done)>=SHORE: break
    if any((xs[i]-p)**2+(zs[i]-q)**2<13**2 for p,q in done): continue
    s=rc.uniform(1.0,1.5); ux,uz=dx[i]/st[i],dz[i]/st[i]   # uphill; the open back of the scan stays inside the slope
    y=min(h[i]-1.5*s,brink[i]-10.2*s+rc.uniform(.5,2.2)); done.append((xs[i],zs[i]))
    C.append([xs[i]+ux*.7*s,y,zs[i]+uz*.7*s,s,np.arctan2(-ux,-uz)+rc.uniform(-.3,.3),0,rc.rand(),dr[i]])
C=np.array(C,np.float32).reshape(-1,8)
D_=dict(trees=S["trees"],shrubs=S["shrubs"],rocks=S["rocks"],grass=S["grass"],cliffs=C); LIM=dict(trees=78,shrubs=95,rocks=150,grass=99,cliffs=99)
for nm,a in D_.items():
    a=a[rs.permutation(len(a))]; _,ix,_=near(a[:,0],a[:,2])
    if nm=="grass": ix=(a[:,7].astype(int))%N; a=a.copy(); a[:,7]=0
    cell=ix//SECT; cell=np.where((a[:,7]<LIM[nm]),cell,-1); w.j[nm]=dict(a=w.a(a,np.float32),cell=w.a(cell,np.int32))
w.close(); print("cells",NS_,"cliff pieces",n1,"shore",len(done))
