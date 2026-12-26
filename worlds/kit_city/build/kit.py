"""Writes build/raw/kit.bin (for bake.gd) and kit.json."""
from buildings import *; import street, math
ROOT=os.path.dirname(HERE); o=Out(); P={}; R="res://worlds/kit_city/mesh/"
BC={"corner":[dict(type="box",pos=[2.3,14.8,0],size=[17.4,29.6,22]),dict(type="box",pos=[-8.7,14.8,2.3],size=[4.6,29.6,17.4]),dict(type="cylinder",pos=[-6.4,14.8,-6.4],radius=3.25,height=29.6)],
 "landmark":[dict(type="box",pos=[0,14.4,0],size=[40,28.8,36]),dict(type="box",pos=[0,86,0],size=[31,115,28])]}
for n,(f,fp,cat,sides) in BUILDINGS.items():
    L=[];T=[]
    for l in range(3): b=B(); h=f(b,l); T.append(o.mesh("%s_%d"%(n,l),[("facade",b)])); L.append(R+"%s_%d.res"%(n,l)); 
    b=B(); f(b,0); v=b.out()[0]; lo,hi=v.min(0),v.max(0); H=float(hi[1])
    P[n]=dict(category=cat,lods=L,tris=T,lod_end=[round(45+H*.9),round(150+H*3.2),0],footprint=list(fp),height=round(H,2),bounds=[[round(float(q),2) for q in lo],[round(float(q),2) for q in hi]],street_sides=sides,surfaces=["facade"],colliders=BC.get(n,[dict(type="box",pos=[0,round(min(H,h)/2,2),0],size=[fp[0],round(min(H,h),2),fp[1]])]))
for n,(f,cat,col,ex) in street.STREET.items():
    L=[];T=[]
    for l in range(2):
        s=f(l); t=sum(b.tris() for _,b in s)
        if l and t>=T[0]*.8: break
        T.append(o.mesh("%s_%d"%(n,l),s)); L.append(R+"%s_%d.res"%(n,l))
        if not l: v=np.concatenate([b.out()[0] for _,b in s]); surf=[m for m,_ in s]
    lo,hi=v.min(0),v.max(0); big=float((hi-lo).max()); P[n]=dict(category=cat,lods=L,tris=T,lod_end=([round(14+big*3.5)] if len(L)>1 else [])+[round(min(420,60+big*24))],footprint=[round(float(hi[0]-lo[0]),2),round(float(hi[2]-lo[2]),2)],height=round(float(hi[1]),2),bounds=[[round(float(q),2) for q in lo],[round(float(q),2) for q in hi]],surfaces=surf,colliders=col,**ex)
o.close(); M="res://worlds/kit_city/"
json.dump(dict(version=1,front="-Z",materials=dict(facade=M+"facade.tres",facade_low=M+"facade_low.tres",street=M+"street.tres",cutout=M+"cutout.tres",halo=M+"halo.tres"),pieces=P),open(os.path.join(ROOT,"kit.json"),"w"),indent=1)
bad=0
for n,p in P.items():
    b="street_sides" in p; w=(p["tris"][0]>900 or p["tris"][1]>=120 or p["tris"][2]>=30) if b else p["tris"][0]>=250; bad+=w; print("%-20s %-22s h %6.1f %s"%(n,p["tris"],p["height"],"OVER" if w else ""))
print("pieces",len(P),"over budget",bad)
