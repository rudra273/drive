"""Blender helpers for card textures and impostors, taken from world/build/veg.py (that file runs on import)."""
from kitn import *
import bpy
TMP=os.path.join(RAW,"_tmp.png")
sc=bpy.context.scene
for o in list(bpy.data.objects): bpy.data.objects.remove(o)
sc.render.engine='BLENDER_EEVEE'; sc.render.film_transparent=True; sc.view_settings.view_transform='Raw'; sc.render.image_settings.file_format='PNG'; sc.render.image_settings.color_mode='RGBA'; sc.eevee.taa_render_samples=16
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
SRC=os.path.join(ROOT,'assets_src','ph')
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
def backface(m,mul):
    """darkens what the shader darkens from below: snow seen on the underside of a branch card"""
    nt=m.node_tree; N=nt.nodes.new; L=nt.links.new; em=[n for n in nt.nodes if n.type=='EMISSION'][0]; src=em.inputs[0].links[0].from_socket; g=N('ShaderNodeNewGeometry'); mx=N('ShaderNodeVectorMath'); mx.operation='MULTIPLY'; mx.inputs[1].default_value=mul; mi=N('ShaderNodeMix'); mi.data_type='RGBA'
    L(src,mx.inputs[0]); L(g.outputs['Backfacing'],mi.inputs[0]); L(mx.outputs[0],mi.inputs[6]); L(src,mi.inputs[7]); L(mi.outputs[2],em.inputs[0]); return m
