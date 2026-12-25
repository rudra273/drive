"""Tiling texture arrays, asphalt, noise, wave normals, props atlas -> world/tex"""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from util import *
import bpy, math
TEX=os.path.join(WORLD,"tex"); os.makedirs(TEX,exist_ok=True)
def img_np(path):
    i=bpy.data.images.load(path); i.colorspace_settings.name='Non-Color'; w,h=i.size; a=np.empty(w*h*4,np.float32); i.pixels.foreach_get(a); bpy.data.images.remove(i); return a.reshape(h,w,4)[::-1].copy()
def half(a): return (a[::2,::2]+a[1::2,::2]+a[::2,1::2]+a[1::2,1::2])/4
def ph(n,m): return img_np(os.path.join(SRC,n,"%s_%s.jpg"%(n,m)))[...,:3]
def blurw(a,s):
    """wrapping gaussian blur via FFT"""
    n=a.shape[0]; f=np.fft.fftfreq(n); g=np.exp(-2*(np.pi*s)**2*(f[:,None]**2+f[None]**2)); return np.real(np.fft.ifft2(np.fft.fft2(a,axes=(0,1))*(g if a.ndim==2 else g[...,None]),axes=(0,1))).astype(np.float32)
def norm_from_h(h,k):
    dx=(np.roll(h,-1,1)-np.roll(h,1,1))*k; dy=(np.roll(h,-1,0)-np.roll(h,1,0))*k; n=np.stack([-dx,dy,np.ones_like(h)],-1); return n/np.linalg.norm(n,axis=-1)[...,None]
def tnoise(n,beta,seed,lo=1):
    rs=np.random.RandomState(seed); f=np.fft.fftfreq(n)*n; r=np.hypot(f[:,None],f[None]); r[0,0]=1; a=np.where(r<lo,0,r**-beta); a[0,0]=0; h=np.real(np.fft.ifft2(np.fft.fft2(rs.randn(n,n))*a)); r_=np.argsort(np.argsort(h.ravel())).reshape(n,n)/(n*n); return r_.astype(np.float32)
def layer(a,sat,flat,contrast=1.):
    """linear, detail divided by local mean (kills blotchy tiling) and normalised to .5 sRGB-ish"""
    l=np.clip(a,0,1)**2.2; m=blurw(l,n_/7.)*flat+l.mean((0,1))*(1-flat); d=l/np.maximum(m,1e-3); g=d.mean(-1,keepdims=True); d=g+(d-g)*sat; d=np.maximum(d,0)**contrast; d/=d.mean((0,1)); return np.clip(d*.25,0,1)
n_=1024
def stones():
    n=1024; rs=np.random.RandomState(3); rows=9; y=(np.arange(n)+.5)/n*rows; X=(np.arange(n)+.5)/n; h=np.zeros((n,n)); tone=np.zeros((n,n)); wob=(tnoise(n,1.6,4)-.5)*.35; wob2=(tnoise(n,1.6,8)-.5)*.045
    jj,ii=np.meshgrid(np.arange(n),np.arange(n),indexing='ij'); yy=y[jj]+wob; row=np.floor(yy).astype(int); fy=yy-row; row%=rows; xx=(X[ii]+wob2)%1
    for r in range(rows):
        k=rs.randint(5,8); e=np.sort((np.arange(k)+rs.uniform(-.28,.28,k))/k+rs.rand()/k)%1; e=np.sort(e); m=row==r; x=xx[m]; i=np.searchsorted(e,x)%k; a=e[i-1]; b=e[i]; w=(b-a)%1; u=((x-a)%1)/w; dx=np.minimum(u,1-u)*w*rows; dy=np.minimum(fy[m],1-fy[m]); d=np.minimum(dx,dy); t=rs.uniform(.72,1.25,k); h[m]=np.clip(smoothstep(.02,.16,d),0,1)*(.8+.2*t[i]); tone[m]=np.where(d<.055,.45,t[i])
    f=tnoise(n,.9,12); h=h*.9+f*.16; c=tone*(.75+.5*f); g=tnoise(n,1.7,13); col=c[...,None]*(np.array([.36,.335,.30])*(1-g[...,None])+np.array([.31,.315,.30])*g[...,None]); return np.clip(col,0,1)**(1/2.2),norm_from_h(blurw(h.astype(np.float32),1.0),7.)
def concrete():
    n=1024; f=tnoise(n,1.5,21); g=tnoise(n,.7,22); st=blurw(np.random.RandomState(9).rand(1,n).repeat(n,0).astype(np.float32),5); st=(st-st.mean())/st.std(); c=.40*(1+.35*(f-.5)+.16*(g-.5)+.05*st); j=np.minimum(np.arange(n)%512,512-np.arange(n)%512); jl=smoothstep(1,5,j)[:,None]; c=c*(.65+.35*jl); h=g*.22+f*.5+jl*.7; pits=tnoise(n,.35,24)>.992; h=h-blurw(pits.astype(np.float32),1.2)*1.2
    return np.clip(c[...,None]*np.array([1,.985,.95]),0,1)**(1/2.2),norm_from_h(blurw(h.astype(np.float32),.8),3.)
def main():
    # 0 grass 1 forest floor 2 rock 3 gravel 4 sand 5 stone wall 6 concrete
    A=[];Nn=[]
    for nm,sat,fl,ct in (("aerial_grass_rock",.35,.75,1.),("sparse_grass",.55,.7,1.05),("rock_face_03",.55,.55,1.0),("gravelly_sand",.5,.8,1.1),("coast_sand_01",.6,.8,1.)):
        d=layer(half(ph(nm,"diffuse")),sat,fl,ct); A.append(d); Nn.append(ph(nm,"nor_gl"))
    for c,n in (stones(),concrete()): l=c**2.2; A.append(np.clip(l/l.mean((0,1))*.25,0,1)); Nn.append((n*.5+.5).repeat(1,0))
    def sq(a,n):
        while a.shape[0]>n: a=half(a)
        return a
    A=[np.concatenate([a**(1/2.2),sq(a.mean(-1,keepdims=True),1024)**(1/2.2)],-1) for a in A]
    write_png(os.path.join(TEX,"ground.png"),np.concatenate(A,0)); write_png(os.path.join(TEX,"ground_n.png"),np.concatenate([sq(a,512) for a in Nn],0)); print("ground",[a.shape for a in A][0])
    a=ph("asphalt_02","diffuse"); l=a**2.2; g=l.mean(-1); g/=blurw(g,300)/g.mean(); print("asphalt mean lin",g.mean()); r=ph("asphalt_02","arm")
    if r.shape[0]!=2048: r=np.repeat(np.repeat(r,2048//r.shape[0],0),2048//r.shape[0],1)
    # rgb: detail (neutral), a: roughness
    write_png(os.path.join(TEX,"asphalt.png"),np.concatenate([np.clip(l/l.mean((0,1))*g.mean()/l.mean(-1).mean()*.16,0,1)**(1/2.2),r[...,1:2]],-1)); write_png(os.path.join(TEX,"asphalt_n.png"),half(ph("asphalt_02","nor_gl")) if ph("asphalt_02","nor_gl").shape[0]>1024 else ph("asphalt_02","nor_gl"))
    write_png(os.path.join(TEX,"noise.png"),np.stack([tnoise(512,1.6,1),tnoise(512,1.15,2,2),tnoise(512,.6,3,6),tnoise(512,1.35,5,3)],-1))
    # waves: directional spectrum, tileable
    n=512; rs=np.random.RandomState(2); k=np.fft.fftfreq(n)*n; kx,ky=np.meshgrid(k,k); kk=np.hypot(kx,ky); kk[0,0]=1; th=np.arctan2(ky,kx); sp=kk**-2.05*np.exp(-(3.2/kk)**2)*(.25+np.abs(np.cos(th-.6))**1.5); h=np.real(np.fft.ifft2(np.fft.fft2(rs.randn(n,n))*sp)); h/=h.std(); write_png(os.path.join(TEX,"waves.png"),norm_from_h(h.astype(np.float32),1.05)*.5+.5)
    props(); print("ok")
def props():
    sc=bpy.context.scene
    for o in list(bpy.data.objects): bpy.data.objects.remove(o)
    sc.render.engine='BLENDER_EEVEE'; sc.view_settings.view_transform='Raw'; sc.render.resolution_x=sc.render.resolution_y=1024; sc.render.image_settings.file_format='PNG'; sc.render.image_settings.color_mode='RGB'
    cam=bpy.data.objects.new("c",bpy.data.cameras.new("c")); cam.data.type='ORTHO'; cam.data.ortho_scale=1024; sc.collection.objects.link(cam); sc.camera=cam; cam.location=(512,-512,100)
    fd=None; base=bpy.utils.resource_path('LOCAL')
    for r,_,fs in os.walk(os.path.join(base,"datafiles","fonts")):
        for f in fs:
            if f.lower().startswith("inter"): fd=bpy.data.fonts.load(os.path.join(r,f))
    def em(c):
        m=bpy.data.materials.new("e"); m.use_nodes=True; nt=m.node_tree; nt.nodes.clear(); o=nt.nodes.new('ShaderNodeOutputMaterial'); e=nt.nodes.new('ShaderNodeEmission'); e.inputs[0].default_value=(*c,1); nt.links.new(e.outputs[0],o.inputs[0]); return m
    z=[0]
    def poly(p,c):
        z[0]+=.05; me=bpy.data.meshes.new("p"); me.from_pydata([(x,-y,z[0]) for x,y in p],[],[list(range(len(p)))]); o=bpy.data.objects.new("p",me); me.materials.append(em(c)); sc.collection.objects.link(o)
    def rect(x0,y0,x1,y1,c): poly([(x0,y0),(x0,y1),(x1,y1),(x1,y0)],c)
    def text(t,x,y,s,c,al='CENTER',bold=.02,shear=0,sp=1.):
        z[0]+=.05; cu=bpy.data.curves.new("t",'FONT'); cu.body=t; cu.size=s; cu.align_x=al; cu.align_y='CENTER'; cu.offset=bold*s; cu.shear=shear; cu.space_character=sp
        if fd: cu.font=fd
        cu.materials.append(em(c)); o=bpy.data.objects.new("t",cu); o.location=(x,-y,z[0]); sc.collection.objects.link(o)
    rect(0,0,1024,1024,(.5,.5,.5)); W=(.93,.93,.91); K=(.09,.10,.12); R=(.78,.10,.08)
    rect(0,0,1024,157,K); rect(0,140,1024,157,R); text("DRIVE ODYSSEY",512,66,84,W,shear=.18,sp=1.15,bold=.028)
    for i in range(14):
        for (a,b) in ((0,0),(1,1)): rect(10+i*0+a*14+(i%7)*28,8+b*14+(0 if i<7 else 28)+0,10+a*14+(i%7)*28+14,8+b*14+(0 if i<7 else 28)+14,W); rect(1024-206+a*14+(i%7)*28,8+b*14+(0 if i<7 else 28),1024-206+a*14+(i%7)*28+14,8+b*14+(0 if i<7 else 28)+14,W)
    rect(0,158,256,412,(.95,.95,.93)); 
    for dx in (-52,42): poly([(100+dx,180),(100+dx+60,285),(100+dx,390),(100+dx+52,390),(100+dx+112,285),(100+dx+52,180)],R)
    rect(256,158,640,412,(.93,.93,.90)); rect(256,330,640,412,(.05,.23,.42)); text("CORVANE",448,245,72,(.05,.23,.42),shear=.2,sp=1.05,bold=.03); text("TYRES",448,371,46,W,sp=1.6)
    rect(642,158,1024,412,(.90,.42,.06)); poly([(642,412),(642,330),(1024,250),(1024,412)],(.13,.13,.15)); text("TIDEWELL",833,222,70,W,bold=.03); text("LUBRICANTS",833,360,40,W,sp=1.3)
    G=(.04,.28,.18)
    for y0,a,b in ((416,("Ostra Bay","4"),("Mirador Pass","9")),(668,("Cala Verane","7"),("Alto Pinar","12"))):
        rect(0,y0,512,y0+250,W); rect(8,y0+8,504,y0+242,G)
        for k,(t,n) in enumerate((a,b)): text(t,36,y0+78+k*98,54,W,al='LEFT',bold=.012); text(n,474,y0+78+k*98,54,W,al='RIGHT',bold=.012)
    for x,t in ((516,"100"),(644,"50")): rect(x,416,x+126,606,W); rect(x+5,421,x+121,601,W); text(t,x+63,470,56,K,bold=.03); poly([(x+63-26,520),(x+63+26,520),(x+63,580)],K)
    rect(896,960,960,1024,(1,1,1)); rect(960,960,1024,1024,(1,1,1))
    sc.render.filepath=os.path.join(TEX,"props.png"); bpy.ops.render.render(write_still=True)
main()
