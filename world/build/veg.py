"""Vegetation, rocks: low-poly meshes, card atlases, impostor atlases -> raw/veg.{bin,json}, world/tex/{veg,ground_veg,imp,imp_n,rocks,rocks_n}.png"""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from meshlib import *
import bpy, math
TEX=os.path.join(WORLD,"tex"); os.makedirs(TEX,exist_ok=True); TMP=os.path.join(RAW,"_tmp.png")
sc=bpy.context.scene
for o in list(bpy.data.objects): bpy.data.objects.remove(o)
sc.render.engine='BLENDER_EEVEE'; sc.render.film_transparent=True; sc.view_settings.view_transform='Raw'; sc.render.image_settings.file_format='PNG'; sc.render.image_settings.color_mode='RGBA'; sc.eevee.taa_render_samples=24
sc.render.filter_size=.8
cam=bpy.data.objects.new("c",bpy.data.cameras.new("c")); cam.data.type='ORTHO'; cam.data.clip_end=500; sc.collection.objects.link(cam); sc.camera=cam
def gltf(name):
    g=json.load(open(os.path.join(SRC,name,name+".gltf"))); b=open(os.path.join(SRC,name,g["buffers"][0]["uri"]),"rb").read(); out=[]
    CT={5121:np.uint8,5123:np.uint16,5125:np.uint32,5126:np.float32}; NCO={"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4}
    def acc(i):
        a=g["accessors"][i]; v=g["bufferViews"][a["bufferView"]]; t=CT[a["componentType"]]; n=NCO[a["type"]]; o=v.get("byteOffset",0)+a.get("byteOffset",0); st=v.get("byteStride",0)
        if st and st!=n*np.dtype(t).itemsize: return np.ndarray((a["count"],n),t,b,o,(st,np.dtype(t).itemsize)).copy()
        return np.frombuffer(b,t,a["count"]*n,o).reshape(-1,n)
    for nd in g["nodes"]:
        if "mesh" not in nd: continue
        for p in g["meshes"][nd["mesh"]]["primitives"]:
            m=g["materials"][p["material"]]; out.append(dict(name=nd["name"],mat=m["name"],v=acc(p["attributes"]["POSITION"]).astype(np.float32),n=acc(p["attributes"]["NORMAL"]).astype(np.float32),uv=acc(p["attributes"]["TEXCOORD_0"]).astype(np.float32),i=acc(p["indices"]).astype(np.int64).reshape(-1,3)))
    return out
def tex_in(name,f): return os.path.join(SRC,name,"textures",f)
def img(path):
    i=bpy.data.images.load(path,check_existing=True); i.colorspace_settings.name='Non-Color'; return i
def img_np(path):
    i=img(path); w,h=i.size; a=np.empty(w*h*4,np.float32); i.pixels.foreach_get(a); return a.reshape(h,w,4)[::-1].copy()
def resize(a,h,w):
    """box / bilinear resize"""
    H,W=a.shape[:2]
    while H>=2*h and W>=2*w and H%2==0 and W%2==0: a=(a[::2,::2]+a[1::2,::2]+a[::2,1::2]+a[1::2,1::2])/4; H//=2; W//=2
    if (H,W)==(h,w): return a
    y=np.clip((np.arange(h)+.5)*H/h-.5,0,H-1.001); x=np.clip((np.arange(w)+.5)*W/w-.5,0,W-1.001); j=y.astype(int);i=x.astype(int);v=(y-j)[:,None,None];u=(x-i)[None,:,None]
    return (a[j][:,i]*(1-u)+a[j][:,i+1]*u)*(1-v)+(a[j+1][:,i]*(1-u)+a[j+1][:,i+1]*u)*v
def mat(kind,path=None,key=0.0,back=1.0):
    """kind: 'tex' (image x vertex colour), 'col' (vertex colour), 'nrm' (vertex attr 'nn'); alpha from image alpha or luminance key"""
    m=bpy.data.materials.new("m"); m.use_nodes=True; nt=m.node_tree; nt.nodes.clear(); N=nt.nodes.new; L=nt.links.new
    out=N('ShaderNodeOutputMaterial'); em=N('ShaderNodeEmission'); at=N('ShaderNodeAttribute'); at.attribute_name='nn' if kind=='nrm' else 'cc'
    src=at.outputs['Color']
    if path:
        t=N('ShaderNodeTexImage'); t.image=path if not isinstance(path,str) else img(path); uv=N('ShaderNodeUVMap'); uv.uv_map='uv'; L(uv.outputs[0],t.inputs[0])
        if kind=='tex':
            mx=N('ShaderNodeVectorMath'); mx.operation='MULTIPLY'; L(t.outputs[0],mx.inputs[0]); L(at.outputs['Color'],mx.inputs[1]); src=mx.outputs[0]
        a=t.outputs['Alpha']
        if key>0:
            b=N('ShaderNodeVectorMath'); b.operation='LENGTH'; L(t.outputs[0],b.inputs[0]); a=b.outputs['Value']
        c=N('ShaderNodeMath'); c.operation='GREATER_THAN'; c.inputs[1].default_value=key if key>0 else .42; L(a,c.inputs[0])
        tr=N('ShaderNodeBsdfTransparent'); ms=N('ShaderNodeMixShader'); L(c.outputs[0],ms.inputs[0]); L(tr.outputs[0],ms.inputs[1]); L(em.outputs[0],ms.inputs[2]); L(ms.outputs[0],out.inputs[0])
    else: L(em.outputs[0],out.inputs[0])
    L(src,em.inputs[0]); m.surface_render_method='DITHERED'; return m
def obj(v,i,uv=None,cc=None,nn=None):
    """arrays in Y-up space"""
    me=bpy.data.meshes.new("o"); v=np.asarray(v,np.float32); i=np.asarray(i).reshape(-1,3); vb=np.c_[v[:,0],-v[:,2],v[:,1]]
    me.vertices.add(len(v)); me.vertices.foreach_set("co",vb.ravel()); me.loops.add(i.size); me.loops.foreach_set("vertex_index",i.ravel().astype(np.int32)); me.polygons.add(len(i)); me.polygons.foreach_set("loop_start",np.arange(0,i.size,3,dtype=np.int32))
    if uv is not None: l=me.uv_layers.new(name="uv"); u=np.asarray(uv,np.float32)[i.ravel()].copy(); u[:,1]=1-u[:,1]; l.data.foreach_set("uv",u.ravel())
    for nm,a in (("cc",cc if cc is not None else np.ones((len(v),3))),("nn",nn if nn is not None else np.zeros((len(v),3)))):
        at=me.attributes.new(nm,'FLOAT_COLOR','POINT'); at.data.foreach_set("color",np.c_[a,np.ones(len(v))].astype(np.float32).ravel())
    me.update(); me.validate(); o=bpy.data.objects.new("o",me); sc.collection.objects.link(o); return o
def shoot(center,w,h,pw,ph,az=0.,top=False):
    """ortho render looking at Y-up `center`; az = direction angle of camera around Y"""
    cx,cy,cz=center; d=100
    if top: cam.location=(cx,-cz,cy+d); cam.rotation_euler=(0,0,0)
    else: cam.location=(cx+math.sin(az)*d,-cz-math.cos(az)*d,cy); cam.rotation_euler=(math.pi/2,0,az)
    cam.data.ortho_scale=max(w,h) ; sc.render.resolution_x=pw; sc.render.resolution_y=ph; sc.render.pixel_aspect_x=1
    cam.data.sensor_fit='HORIZONTAL' if w>=h else 'VERTICAL'
    sc.render.filepath=TMP; bpy.ops.render.render(write_still=True); bpy.data.images.remove(bpy.data.images["_tmp.png"]) if "_tmp.png" in bpy.data.images else None
    a=img_np(TMP); bpy.data.images.remove(bpy.data.images["_tmp.png"]); return a
def dilate(a,it=24):
    """bleed colour into transparent texels"""
    c=a[...,:3].copy(); m=(a[...,3]>.25).astype(np.float32); c*=m[...,None]
    for _ in range(it):
        s=np.zeros_like(c);w=np.zeros_like(m)
        for dy,dx in ((0,1),(0,-1),(1,0),(-1,0),(1,1),(-1,-1),(1,-1),(-1,1)): s+=np.roll(c,(dy,dx),(0,1));w+=np.roll(m,(dy,dx),(0,1))
        f=(m==0)&(w>0); c[f]=s[f]/w[f][:,None]; m[f]=1
    mean=a[...,:3][a[...,3]>.5].mean(0) if (a[...,3]>.5).any() else np.zeros(3); c[m==0]=mean; return np.concatenate([c,a[...,3:]],-1)
def clear():
    for o in list(bpy.data.objects):
        if o is not cam: me=o.data; bpy.data.objects.remove(o); bpy.data.meshes.remove(me)
rs=np.random.RandomState(5)
# ---------------------------------------------------------------- card textures
def needles(tw,nlen,ndens,spread,rs,c0,c1,flat=.35):
    """tw: list of (p0,p1) twigs in xy plane"""
    V=[];I=[];C=[];k=0
    for (p0,p1,bw) in tw:
        p0=np.array(p0,float);p1=np.array(p1,float);d=p1-p0;L=np.linalg.norm(d);d/=L; s=np.array([-d[1],d[0],0])
        q=[p0-s*bw,p0+s*bw,p1+s*bw*.4,p1-s*bw*.4]; V+=q;I+=[[k,k+1,k+2],[k,k+2,k+3]];C+=[[.20,.135,.085]]*4;k+=4
        n=max(4,int(L*ndens))
        for t in rs.rand(n):
            b=p0+d*L*t; a=(1 if rs.rand()<.5 else -1)*rs.uniform(*spread); ca,sa=np.cos(a),np.sin(a); e=np.array([d[0]*ca-d[1]*sa,d[0]*sa+d[1]*ca,rs.uniform(-flat,flat)]); l=nlen*rs.uniform(.65,1.15)*(1-.35*t); w=np.array([-e[1],e[0],0])*nlen*.055
            z=np.array([0,0,rs.uniform(-.01,.03)]); V+=[b-w+z,b+w+z,b+e*l+w*.3+z,b+e*l-w*.3+z]; I+=[[k,k+1,k+2],[k,k+2,k+3]]; c=np.array(c0)+(np.array(c1)-c0)*rs.rand()*(.5+.5*t); C+=[c*.8,c*.8,c*1.12,c*1.12]; k+=4
    return np.array(V),np.array(I),np.clip(np.array(C),0,1)
def spruce_tile():
    tw=[((0,0,0),(0,1,0),.011)]
    for t in np.linspace(.10,.93,15):
        for s in (-1,1):
            l=.50*(1-t)**.75*rs.uniform(.8,1.08)+.05; a=rs.uniform(.75,1.0); e=(s*np.sin(a)*l,t+np.cos(a)*l*.9,0); tw.append(((0,t,0),e,.006))
            for u in (.38,.66):
                for s2 in (-1,1):
                    b=np.array([e[0]*u,t+(e[1]-t)*u,0]); l2=l*.33*(1.1-u); a2=np.arctan2(e[1]-t,e[0])+s2*.7; tw.append((tuple(b),(b[0]+np.cos(a2)*l2,b[1]+np.sin(a2)*l2,0),.004))
    return needles(tw,.050,190,(.45,.95),rs,(.20,.28,.13),(.42,.52,.23))
def pine_tile():
    tw=[]
    for k in range(62):
        a=rs.uniform(0,2*np.pi); r=.42*np.sqrt(rs.rand()); p=np.array([np.cos(a)*r*1.0,.5+np.sin(a)*r*.80,0]); q=p+np.array([np.cos(a)*.07,np.sin(a)*.05+.045,0]); tw.append((tuple(p-(p-[0,.42,0])*.35),tuple(q),.005))
    return needles(tw,.105,260,(.15,1.25),rs,(.22,.30,.13),(.47,.55,.25))
def tile_from(vic,w,h,cy,px):
    v,i,c=vic; obj(v,i,None,c).data.materials.append(mat('col')); a=shoot((0,cy,0),w,h,px,px); clear(); return a
def leaf_cluster(g,px):
    lv=[p for p in g if p["mat"].endswith("leaves")][0]; v,i,uv=lv["v"],lv["i"],lv["uv"]; c=v[i[:,0]]
    # densest region on the crown surface
    H,ed=np.histogramdd(c,bins=(10,8,10)); k=np.unravel_index(H.argmax(),H.shape); ctr=np.array([(ed[q][k[q]]+ed[q][k[q]+1])/2 for q in range(3)]); r=np.linalg.norm((c-ctr)*[1,1,1],axis=1)
    t=i[(r<.36*(1+.25*np.sin(np.arctan2(c[:,1]-ctr[1],c[:,0]-ctr[0])*5+1)))]; u,inv=np.unique(t,return_inverse=True); vv=v[u]; dep=(vv-ctr)@[0,0,1]
    sh=np.clip(.70+dep*1.1,.40,1.12)[:,None]*np.array([.98,1.12,.80]); o=obj(vv,inv.reshape(-1,3),uv[u],np.repeat(sh,1,0)); o.data.materials.append(mat('tex',tex_in("island_tree_02","island_tree_02_leaves_diff_1k.jpg"),key=.12))
    a=shoot(tuple(ctr),.86,.86,px,px); clear(); return a
def main():
    print("start"); ISL=gltf("island_tree_02")
    A=np.zeros((1024,1024,4),np.float32)
    A[:512,:512]=dilate(tile_from(spruce_tile(),1.12,1.12,.53,512)); A[:512,512:]=dilate(tile_from(pine_tile(),1.12,1.12,.5,512)); A[512:,:512]=dilate(leaf_cluster(ISL,512))
    bark=resize(img_np(os.path.join(SRC,"pine_bark","pine_bark_diffuse.jpg")),512,512); A[512:,512:]=bark*[.80,.78,.76,0]+[0,0,0,1]
    # lift/harmonise greens
    write_png(os.path.join(TEX,"veg.png"),A); T0=bpy.data.images.load(os.path.join(TEX,"veg.png")); T0.colorspace_settings.name='Non-Color'; print('cards')
    PK=Pack("veg")
    BU=(.52,.98,.52,.98)
    # ---- mesh helpers for trees
    def trunk(mb,pts,rad,sides,shade=1.):
        pts=np.asarray(pts,float); a=np.linspace(0,2*np.pi,sides+1); R=[];Nn=[];U=[]; L=np.r_[0,np.cumsum(np.linalg.norm(np.diff(pts,axis=0),axis=1))]; L/=max(L[-1],1e-6)
        for k in range(len(pts)):
            t=pts[min(k+1,len(pts)-1)]-pts[max(k-1,0)]; t/=np.linalg.norm(t); r=np.array([1.,0,0]) if abs(t[0])<.8 else np.array([0,0,1.]); u=np.cross(t,r);u/=np.linalg.norm(u);w=np.cross(t,u)
            q=np.cos(a)[:,None]*u+np.sin(a)[:,None]*w; R.append(pts[k]+q*rad[k]);Nn.append(q);U.append(np.c_[.52+.46*np.arange(sides+1)/sides,np.full(sides+1,.98-.46*L[k])])
        R=np.array(R);Nn=np.array(Nn); fl=np.dot(np.cross(R[1,1]-R[0,0],R[1,0]-R[0,0]),Nn[0,0]+Nn[0,1])<0; h=R[...,1]
        C=np.stack([np.full(h.shape,shade)*np.clip(.55+h*.08,.55,.9),np.zeros(h.shape),np.zeros(h.shape),np.ones(h.shape)],-1); mb.grid(R,Nn,np.array(U),C,flip=fl)
    def card(mb,P4,nrm4,uv4,col4): mb.add(P4,nrm4,uv4,[0,1,2,0,2,3],col4)
    def spruce(lod,rs):
        mb=MB(); H=18.5; nwh,nb=(15,6) if lod==0 else (8,4); trunk(mb,[[0,-.6,0],[0,.4,0],[.05,H*.5,.04],[0,H*.985,0]],[.36,.27,.15,.015],6 if lod==0 else 3)
        nbr=66 if lod==0 else 38
        for w in range(nbr):
                f=((w+.5)/nbr)**.92*.985; f=float(np.clip(f+rs.uniform(-.018,.018),0,.985)); h=1.35+(H-1.5)*f; L=(3.35*(1-f)**.80+.40)*(1.06 if lod==0 else 1.10)+(.0 if lod==0 else .22)
                a=w*2.39996+rs.uniform(-.3,.3); l=L*rs.uniform(.72,1.15); up=.50*f-.20+rs.uniform(-.13,.13); d=np.array([np.cos(a),up,np.sin(a)]); d/=np.linalg.norm(d); s=np.array([-np.sin(a),0,np.cos(a)]); wd=l*(.56 if lod==0 else .62)+.10; dr=rs.uniform(.70,1.05)
                o=np.array([0,h,0])+d*.05; mid=o+d*l*.55+[0,-.02*l,0]; tip=o+d*l+[0,-.20*l*(1-f)-.02,0]
                nn_=lambda p:(lambda q:q/np.linalg.norm(q))(np.array([p[0],0,p[2]])*1.0+np.array([0,.55+.5*f,0])*max(1.,np.hypot(p[0],p[2])*.6))
                v0=rs.uniform(.82,1.12); sh0=(.34+.12*f)*v0; sh1=.74*v0; sh2=1.05*v0
                for sd in (-1,1):
                    dn=np.array([0,-dr*wd,0]); e=s*sd*wd*.86
                    ux=lambda t,z:(.25+sd*z*.465*.5,.488-t*.476)
                    if lod==0:
                        for (p0,p1,t0,t1,c0,c1) in ((o,mid,0,.55,sh0,sh1),(mid,tip,.55,1.,sh1,sh2)):
                            q=[p0,p1,p1+e+dn,p0+e+dn]; card(mb,q,[nn_(x) for x in q],[ux(t0,0),ux(t1,0),ux(t1,1),ux(t0,1)],[[c0,.3*t0*l,0,0],[c1,.3*t1*l,0,0],[c1*.92,.3*t1*l+.1,0,0],[c0*1.05,.3*t0*l+.1,0,0]])
                    else:
                        q=[o,tip,tip+e+dn,o+e+dn]; card(mb,q,[nn_(x) for x in q],[ux(0,0),ux(1,0),ux(1,1),ux(0,1)],[[sh0,0,0,0],[sh2,.3*l,0,0],[sh2,.3*l,0,0],[sh0*1.2,.1,0,0]])
        for a in (0,np.pi/2):   # leader
            s=np.array([np.cos(a),0,np.sin(a)])*.34; b=np.array([0,H-1.0,0]);t=np.array([0,H+.35,0]); q=[b-s,t-s,t+s,b+s]; card(mb,q,[[0,.6,.8]]*4,[(.02,.485),(.02,.02),(.48,.02),(.48,.485)],[[.85,.2,0,0]]*4)
        return mb
    def puff(mb,c,r,crown,uvt,n,rs,shade,lod):
        for k in range(n):
            a=rs.rand()*np.pi+k*np.pi/n; tl=rs.uniform(-.55,.55) if n>1 else 0; u=np.array([np.cos(a),0,np.sin(a)]); v=np.array([-np.sin(a)*np.sin(tl),np.cos(tl),np.cos(a)*np.sin(tl)]); 
            if k==n-1 and n>2: v=np.array([-np.sin(a),.25,np.cos(a)]);v/=np.linalg.norm(v)
            q=[c-u*r-v*r*.8,c-u*r+v*r*.8,c+u*r+v*r*.8,c+u*r-v*r*.8]; nn=[(x-crown)/np.linalg.norm(x-crown)*.8+(x-c)/r*.45+[0,.15,0] for x in q]; nn=[x/np.linalg.norm(x) for x in nn]
            (u0,v0,u1,v1)=uvt; card(mb,q,nn,[(u0,v1),(u0,v0),(u1,v0),(u1,v1)],[[shade*(.74 if j in (0,3) else 1.04),.35,0,0] for j in range(4)])
    def pine(lod,rs):
        mb=MB(); H=11.5; pts=[[0,-.6,0],[.1,1.5,.05],[.55,4.2,.1],[.35,6.8,-.25],[.7,9.3,-.1]]; trunk(mb,pts,[.40,.30,.24,.17,.06],6 if lod==0 else 3); crown=np.array([.5,6.8,0]); nl=12
        for k in range(nl):
            a=k*2.399+.4; h=3.7+k*.5; b=np.array([.45,h,0]); l=(3.7-abs(k-4)*.22)*rs.uniform(.8,1.1); e=b+np.array([np.cos(a)*l,1.0+rs.rand()*.7,np.sin(a)*l]); 
            if lod==0: trunk(mb,[b,(b+e)/2+[0,-.12,0],e],[.11,.07,.03],3)
            for t,r in (((1.02,1.6),(.6,1.4)) if lod==0 else ((.85,2.1),)):
                c=b+(e-b)*t+np.array([rs.uniform(-.3,.3),.35,rs.uniform(-.3,.3)]); puff(mb,c,r*rs.uniform(.9,1.15),crown,(.51,.02,.99,.49),3 if lod==0 else 2,rs,.66+.34*np.clip((c[1]-4)/6,0,1),lod)
        for c,r in (((.7,10.2,-.1),1.5),((.1,9.4,.7),1.3),((1.2,9.2,-.8),1.3)): puff(mb,np.array(c),r,crown,(.51,.02,.99,.49),3 if lod==0 else 2,rs,1.,lod)
        return mb
    # broadleaf from the scanned island tree
    SC=2.45; tr=[p for p in ISL if p["mat"]=="island_tree_02"][0]; lv=[p for p in ISL if p["mat"].endswith("leaves")][0]; cen=lv["v"][lv["i"][::9,0]]; org=(tr["v"][tr["v"][:,1]<.1].mean(0)*.45+cen.mean(0)*.55)*[1,0,1]
    def decim(v,i,uv,nt):
        """collapse-decimate; returns v,n,uv,i"""
        o=obj(v,i,uv); w=o.modifiers.new("w",'WELD'); w.merge_threshold=1e-4; m=o.modifiers.new("d",'DECIMATE'); m.ratio=min(1,nt/len(i)); dg=bpy.context.evaluated_depsgraph_get(); e=o.evaluated_get(dg); me=e.to_mesh(); me.calc_loop_triangles(); nL=len(me.loops); lt=np.empty(len(me.loop_triangles)*3,np.int32); me.loop_triangles.foreach_get("loops",lt); vi=np.empty(nL,np.int32); me.loops.foreach_get("vertex_index",vi); co=np.empty(len(me.vertices)*3,np.float32); me.vertices.foreach_get("co",co); co=co.reshape(-1,3); u=np.empty(nL*2,np.float32); me.uv_layers["uv"].data.foreach_get("uv",u); u=u.reshape(-1,2); u[:,1]=1-u[:,1]
        co=np.c_[co[:,0],co[:,2],-co[:,1]]; tri=vi[lt].reshape(-1,3); fn=np.cross(co[tri[:,2]]-co[tri[:,0]],co[tri[:,1]]-co[tri[:,0]]); vn=np.zeros_like(co)
        for k in range(3): np.add.at(vn,tri[:,k],fn)
        vn/=np.linalg.norm(vn,axis=1)[:,None]+1e-12; key=np.round(np.c_[vi[lt],u[lt]*4096]).astype(np.int64); q,ix,inv=np.unique(key,axis=0,return_index=True,return_inverse=True); e.to_mesh_clear(); clear(); inv=inv.ravel()
        return co[q[:,0]],vn[q[:,0]],u[lt][ix],inv.reshape(-1,3)
    # glTF is counter-clockwise; flip to Godot order after decimation
    def flipw(i): return i[:,[0,2,1]]
    def outward(v,n,i):
        fn=np.cross(v[i[:,2]]-v[i[:,0]],v[i[:,1]]-v[i[:,0]]); return i if (fn*n[i[:,0]]).sum()>0 else i[:,[0,2,1]]
    def kmeans(p,k,it,rs):
        c=p[rs.choice(len(p),k,False)]
        for _ in range(it):
            lab=np.concatenate([((q[:,None]-c)**2).sum(-1).argmin(1) for q in np.array_split(p,max(1,len(p)//8000))])
            for j in range(k):
                m=lab==j
                if m.any(): c[j]=p[m].mean(0)
        return c,np.bincount(lab,minlength=k)
    def broad(lod,rs):
        mb=MB(); v,n,uv,i=decim(tr["v"],tr["i"],tr["uv"],620 if lod==0 else 90); gn=np.array([.5,.5]); i=outward(v,-n if False else n,i)
        fn=np.cross(v[i[:,2]]-v[i[:,0]],v[i[:,1]]-v[i[:,0]]); 
        ctr=v.mean(0); mb.add((v-org)*SC,n,np.c_[.52+.46*(np.arctan2(v[:,2]-ctr[2],v[:,0]-ctr[0])/(2*np.pi)+.5),.98-.44*np.clip(v[:,1]/3,0,1)],i,np.c_[np.clip(.5+v[:,1]*.2,.5,.8),np.zeros((len(v),2)),np.ones(len(v))])
        c,cnt=kmeans(cen,62 if lod==0 else 26,8,rs); c=(c-org)*SC; crown=c.mean(0)-[0,1.0,0]; lo,hi=c[:,1].min(),c[:,1].max()
        for q,m in zip(c,cnt): puff(mb,q,(.98 if lod==0 else 1.5)*rs.uniform(.88,1.2),crown,(.015,.515,.485,.985),2 if lod==0 else 2,rs,(.58+.50*(q[1]-lo)/(hi-lo))*rs.uniform(.82,1.16),lod)
        return mb
    IMP=np.zeros((1024,1024,4),np.float32); IMN=np.zeros((1024,1024,4),np.float32); IMN[...,:]=(.5,.5,1,1); meta=[]
    for si,(nm,fn,wm,hm) in enumerate((("spruce",spruce,9.6,19.2),("pine",pine,12.,12.6),("broad",broad,12.6,9.6))):
        arrs=[]
        for lod in (0,1):
            mb=fn(lod,np.random.RandomState(31+si)); a=mb.out(); print(nm,"lod",lod,"tris",len(a[5])//3,"bounds",a[0].min(0).round(1),a[0].max(0).round(1)); PK.mesh("%s_%d"%(nm,lod),a,(0,0,0),"nuc",kind="tree",sp=si,lod=lod); arrs.append(a)
        a=arrs[0]; o=obj(a[0],a[5].reshape(-1,3),a[2],np.repeat(a[4][:,:1],3,1),a[1]*.5+.5); w_=wm;h_=hm; pw,ph=256,512
        for kind,dst in (("tex",IMP),("nrm",IMN)):
            o.data.materials.clear(); o.data.materials.append(mat(kind,T0)); 
            for v_ in range(8):
                az=v_*np.pi/4; side=max(w_,h_)
                r=shoot((0,h_/2-.2,0),side,side,512,512,az)
                # crop the w x h window, resize to 128x256
                cw=int(round(512*w_/side/2))*2; ch_=int(round(512*h_/side/2))*2; y0=(512-ch_)//2;x0=(512-cw)//2; r=r[y0:y0+ch_,x0:x0+cw]
                al=r[...,3:].copy(); pm=np.concatenate([r[...,:3]*al,al],-1); pm=resize(pm,256,128); al2=np.maximum(pm[...,3:],1e-4); rgb=pm[...,:3]/al2
                if kind=='nrm':
                    n_=rgb*2-1; fwd=np.array([np.sin(az),0,np.cos(az)]); rt=np.array([np.cos(az),0,-np.sin(az)]); n_=np.stack([n_@rt,n_[...,1],n_@fwd],-1); n_[...,2]=np.abs(n_[...,2])*.8+.2; n_/=np.linalg.norm(n_,axis=-1)[...,None]+1e-6; rgb=n_*.5+.5
                    q=dilate(np.concatenate([rgb,pm[...,3:]],-1),20); q[...,3]=1
                else:
                    q=dilate(np.concatenate([rgb,np.clip(pm[...,3:]*1.35,0,1)],-1),20)
                dst[si*256:si*256+256,v_*128:v_*128+128]=q
        clear(); meta.append([w_,h_])
    IMP[768:]=IMP[512:768]; write_png(os.path.join(TEX,"imp.png"),IMP); write_png(os.path.join(TEX,"imp_n.png"),IMN[...,:3]); PK.data("imp_size",np.array(meta),np.float32); print("impostors")
    # ---- shrubs + grass atlas 1024x512: row 0 shrubs a-d, row 1 grass x4
    G=np.zeros((512,1024,4),np.float32); sh=gltf("shrub_02")
    for k,p in enumerate(sh[:4]):
        v0=p["v"]; base=v0[v0[:,1]<v0[:,1].min()+.12].mean(0); V=[]
        for q in range(15):
            a_=rs.rand()*6.28; ca,sa=np.cos(a_),np.sin(a_); s_=rs.uniform(.55,1.05); w=(v0-base)*s_; r_=rs.uniform(0,.38); an=rs.rand()*6.28; v=np.c_[w[:,0]*ca-w[:,2]*sa+np.cos(an)*r_,w[:,1],w[:,0]*sa+w[:,2]*ca+np.sin(an)*r_]; V.append(v)
            s=np.clip(.50+.62*np.clip(v[:,1],0,1.2)/1.0+.12*v[:,2],.3,1.25)[:,None]*np.array([.95,1.10,.72])*rs.uniform(.85,1.1)
            o=obj(v,p["i"],p["uv"],np.repeat(s,1,0)); o.data.materials.append(mat('tex',tex_in("shrub_02","shrub_02_diff_1k.jpg")))
        v=np.concatenate(V); v=v[(np.abs(v[:,0])<.95)&(v[:,1]>-.05)]; c=(v.min(0)+v.max(0))/2
        size=max(np.ptp(v[:,0]),np.ptp(v[:,1]))*1.02; a=shoot((c[0],v[:,1].min()+size/2,c[2]),size,size,512,512); clear(); a[...,:3]*=a[...,3:]; a=resize(a,256,256); a[...,:3]/=np.maximum(a[...,3:],1e-3); a[...,3]=np.clip(a[...,3]*1.6,0,1); G[:256,k*256:k*256+256]=dilate(a)
    gr={p["name"].replace("grass_medium_01_","").replace("_LOD0",""):p for p in gltf("grass_medium_01")}
    kinds=[("mid_a","mid_b","tall_c"),("mid_c","large_a","mid_b"),("tall_a","tall_b","tall_c","mid_b"),("tall_a","tall_b","tall_a")]
    for k,ks in enumerate(kinds):
        for q in range(26 if k<2 else 20):
            p=gr[ks[q%len(ks)]]; v=p["v"]-p["v"].mean(0)*[1,0,1]; a_=rs.rand()*6.28; ca,sa=np.cos(a_),np.sin(a_); s=rs.uniform(.8,1.25); x=v[:,0]*ca-v[:,2]*sa;z=v[:,0]*sa+v[:,2]*ca; v=np.c_[x+rs.uniform(-.15,.15),v[:,1]-.012,z+rs.uniform(-.1,.1)]*s
            t=np.clip(v[:,1:2]/.2,0,1); col=np.repeat(.55+.6*t,3,1)*(np.array([1.1,1.18,.85]) if k<2 else np.array([1.5,1.32,.95])); obj(v,p["i"],p["uv"],col).data.materials.append(mat('tex',tex_in("grass_medium_01","grass_medium_01_diff_1k.jpg"),key=.10))
        a=shoot((0,.19,0),.40,.40,512,512); clear(); a[...,:3]*=a[...,3:]; a=resize(a,256,256); a[...,:3]/=np.maximum(a[...,3:],1e-3); a[...,3]=np.clip(a[...,3]*1.7,0,1); G[256:,k*256:k*256+256]=dilate(a)
    write_png(os.path.join(TEX,"ground_veg.png"),G); print("ground veg")
    for k in range(4):
        mb=MB(); u0=k*.25+.004;u1=u0+.242
        for a in (0,np.pi/3,2*np.pi/3):
            s=np.array([np.cos(a),0,np.sin(a)])*.95; ln=np.array([-np.sin(a),0,np.cos(a)])*.12; q=[-s,-s+[0,1.75,0]+ln,s+[0,1.75,0]+ln,s]; card(mb,q,[(lambda x:x/np.linalg.norm(x))(x*[1,.35,1]+[0,.7,0]) for x in q],[(u0,.496),(u0,.01),(u1,.01),(u1,.496)],[[.55,0,0,0],[1,.25,0,0],[1,.25,0,0],[.55,0,0,0]])
        PK.mesh("shrub_%d"%k,mb,(0,0,0),"nuc",kind="shrub",sp=k)
    for t in (0,1):
        mb=MB()
        for j,a in enumerate((.2,.2+np.pi/3,.2+2*np.pi/3)):
            k=(j%2)+2*t; u0=k*.25+.004;u1=u0+.242; s=np.array([np.cos(a),0,np.sin(a)])*(.46 if t==0 else .42); hh=.62 if t==0 else .85; ln=np.array([-np.sin(a),0,np.cos(a)])*.10*(1 if j%2 else -1); q=[-s,-s+[0,hh,0]+ln,s+[0,hh,0]+ln,s]; card(mb,q,[[0,1,0]]*4,[(u0,.975),(u0,.51),(u1,.51),(u1,.975)],[[.6,0,0,0],[1.05,.22,0,0],[1.05,.22,0,0],[.6,0,0,0]])
        PK.mesh("grass_%d"%t,mb,(0,0,0),"nuc",kind="grass",sp=t)
    # ---- rocks
    RK=np.zeros((512,1024,4),np.float32);RN=np.zeros((512,1024,4),np.float32)
    for k,nm in enumerate(("namaqualand_boulder_02","namaqualand_boulder_04")):
        p=gltf(nm)[0]
        for lod,nt in ((0,420),(1,90)):
            v,n,uv,i=decim(p["v"],p["i"],p["uv"],nt); i=outward(v,n,i); vol=(np.cross(v[i[:,1]],v[i[:,2]])*v[i[:,0]]).sum()
            c=v.mean(0); 
            if ((v-c)*n).sum()<0: n=-n; i=i[:,[0,2,1]]
            i=outward(v,n,i); u=np.c_[(uv[:,0]%1.0001)*.5+k*.5,uv[:,1]]; ao=np.clip(.55+.6*(v[:,1]-v[:,1].min())/np.ptp(v[:,1]),0,1); PK.mesh("rock%d_%d"%(k,lod),[v,n,u,u*0,np.c_[ao,ao,ao,ao*0+1],i.ravel()],(0,0,0),"nuc",kind="rock",sp=k,lod=lod); print(nm,lod,len(i),"uv",uv.min(0).round(2),uv.max(0).round(2))
        RK[:,k*512:k*512+512]=resize(img_np(tex_in(nm,nm+"_diff_1k.jpg")),512,512); RN[:,k*512:k*512+512]=resize(img_np(tex_in(nm,nm+"_nor_gl_1k.jpg")),512,512)
    write_png(os.path.join(TEX,"rocks.png"),RK[...,:3]); write_png(os.path.join(TEX,"rocks_n.png"),RN[...,:3])
    # ---- cliff scan pieces for cuttings and the shore
    for nm,nts in (("mountainside",(900,160)),):
        p=gltf(nm)[0]
        for lod,nt in enumerate(nts):
            v,n,uv,i=decim(p["v"],p["i"],p["uv"],nt); 
            if (n*[0,.3,1]).sum()<0: n=-n
            i=outward(v,n,i); PK.mesh("%s_%d"%(nm,lod),[v,n,uv,uv*0,np.ones((len(v),4)),i.ravel()],(0,0,0),"nuc",kind="cliff",lod=lod); print(nm,lod,len(i))
        write_png(os.path.join(TEX,nm+".png"),img_np(tex_in(nm,nm+"_diff_1k.jpg"))[...,:3]); write_png(os.path.join(TEX,nm+"_n.png"),img_np(tex_in(nm,nm+"_nor_gl_1k.jpg"))[...,:3])
    PK.close(); os.remove(TMP); print("done")
main()
