"""track + scatter tables -> flat binaries for bake.gd (also places scanned cliff pieces)"""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from maps import *
class W:
    def __init__(s,n): s.f=open(os.path.join(RAW,n+".bin"),"wb"); s.n=n; s.j={}
    def a(s,x,t): x=np.ascontiguousarray(x,t); o=s.f.tell(); s.f.write(x.tobytes()); return [o,x.nbytes]
    def close(s): s.f.close(); json.dump(s.j,open(os.path.join(RAW,s.n+".json"),"w"))
w=W("track"); w.j.update(p=w.a(P,np.float32),t=w.a(TN,np.float32),hw=w.a(HW,np.float32),bank=w.a(BK,np.float32),ds=DS,L=float(T['L']),br0=BR0,br1=BR1,tu0=TU0,tu1=TU1,suns=[[float(q) for q in sundir(i)] for i in range(4)]); w.close()
SECT=32; NS_=int(np.ceil(N/SECT)); w=W("scatter"); rs=np.random.RandomState(4)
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
# sea stacks / shore cliffs: big scan pieces at the foot of the coast (visible from the bends and viaduct)
for (x,z,yaw,s) in ((330,684,.45,1.1),(1012,232,-.1,1.),(1010,356,3.0,1.)):
    pass
C=np.array(C,np.float32).reshape(-1,8)
D_=dict(trees=S["trees"],shrubs=S["shrubs"],rocks=S["rocks"],grass=S["grass"],cliffs=C); LIM=dict(trees=78,shrubs=95,rocks=150,grass=99,cliffs=99)
for nm,a in D_.items():
    a=a[rs.permutation(len(a))]; _,ix,_=near(a[:,0],a[:,2])
    if nm=="grass": ix=(a[:,7].astype(int))%N; a=a.copy(); a[:,7]=0
    cell=ix//SECT; cell=np.where((a[:,7]<LIM[nm]),cell,-1); w.j[nm]=dict(a=w.a(a,np.float32),cell=w.a(cell,np.int32))
w.close(); print("cells",NS_,"cliff pieces",n1)
