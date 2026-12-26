"""raw/kit.bin (buildings, props) and kit.json (everything, with the trees from raw/veg_*.json)."""
from nlib import *; from buildings import BUILDINGS; from props import PROPS
o=Out(); P={}; R="res://worlds/kit_nature/mesh/"; r2=lambda q:[round(float(x),2) for x in q]
def info(v): lo,hi=v.min(0),v.max(0); return dict(footprint=r2((hi-lo)[[0,2]]),height=round(float(hi[1]),2),bounds=[r2(lo),r2(hi)])
def lods(n,f,k,worst):
    T=[];L=[];v=None
    for l in range(k):
        b=N(); f(b,l); t=b.tris()
        if l and t>=T[-1]*.75: continue
        T.append(o.mesh("%s_%d"%(n,len(T)),[("village",b)])); L.append(R+"%s_%d.res"%(n,len(L))); v=b.out()[0] if v is None else v
    return dict(lods=L,tris=T),v
for n,(f,cat,wo,col) in BUILDINGS.items():
    d,v=lods(n,f,3,0); i=info(v); big=max(i["height"],*i["footprint"]); k=len(d["lods"]); e=[round(30+big*2.6),round(110+big*7),0]
    if cat=="harbour" and big<8: e=[round(24+big*3),round(90+big*8),round(200+big*30)]
    P[n]=dict(category=cat,worlds=wo,**d,lod_end=e[:k-1]+[e[2]],**i,colliders=col,surfaces=["village"])
for n,(f,cat,wo,col,ex) in PROPS.items():
    d,v=lods(n,f,2,0); i=info(v); big=max(i["height"],*i["footprint"]); P[n]=dict(category=cat,worlds=wo,**d,lod_end=([round(14+big*4)] if len(d["lods"])>1 else [])+[round(50+big*32)],**i,colliders=col,surfaces=["village"],**ex)
o.close()
# ---- plants
raw=json.load(open(os.path.join(RAW,"veg_raw.json"))); meta=json.load(open(os.path.join(RAW,"veg_meta.json"))); vb=open(os.path.join(RAW,"veg.bin"),"rb").read(); E={e["name"]:e["s"][0] for e in raw}
vert=lambda n:np.frombuffer(vb,np.float32,E[n]["v"][1]//4,E[n]["v"][0]).reshape(-1,3)
VW=dict(palm_a=("tree",["island"],.28,(70,230)),palm_b=("tree",["island"],.28,(70,230)),palm_short=("tree",["island"],.25,(40,120)),tree_broad=("tree",["island"],.50,(75,220)),spruce_snow_a=("tree",["snow"],.35,(60,170)),spruce_snow_b=("tree",["snow"],.28,(50,140)),birch_bare=("tree",["snow"],.18,(60,170)),oak=("tree",["country"],.50,(75,220)),poplar=("tree",["country"],.32,(65,190)),orchard=("tree",["country"],.17,(45,130)),
 bush_tropical=("plant",["island"],0,(30,90)),fern=("plant",["island"],0,(18,55)),grass_beach=("plant",["island"],0,(55,)),shrub_snow=("plant",["snow"],0,(30,90)),hedge=("hedge",["country"],0,(45,220,900)),wheat=("crop",["country"],0,(35,130)),flowers=("plant",["country"],0,(50,)))
for n,(cat,wo,rad,le) in VW.items():
    k=1+sum(n+"_%d"%j in E for j in (1,2)); i=info(vert(n+"_0")); d=dict(category=cat,worlds=wo,lods=[R+"%s_%d.res"%(n,l) for l in range(k)],tris=[E["%s_%d"%(n,l)]["nt"] for l in range(k)],lod_end=list(le),**i,surfaces=["veg"]*k)
    if n in meta: d["lods"].append(R+n+"_imp.res"); d["tris"].append(2); d["lod_end"].append(0); d["surfaces"].append("impostor"); d["colliders"]=[dict(type="cylinder",pos=[0,2.,0],radius=rad,height=4.)]
    elif n=="hedge": d["colliders"]=[dict(type="box",pos=[0,.8,0],size=[4.4,1.6,1.1])]; d["section"]=4
    else: d["colliders"]=[]
    P[n]=d
K="res://worlds/kit_nature/"
json.dump(dict(version=1,front="-Z",materials={m:K+m+".tres" for m in ("village","veg","impostor")},pieces=P),open(os.path.join(KIT,"kit.json"),"w"),indent=1)
for n,p in P.items(): print("%-16s %-20s h %5.1f  foot %s  end %s"%(n,p["tris"],p["height"],p["footprint"],p["lod_end"]))
print(len(P),"pieces")
