"""HDR skies -> sun direction/colour, sun-free RGBE9995 upper hemisphere (2048x576), 90 deg above to ~11 below the horizon"""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from util import *
import bpy, json
NAMES=["kloofendal_48d_partly_cloudy_puresky","qwantani_late_afternoon_puresky","qwantani_sunset_puresky","kloofendal_overcast_puresky"]
out=[]
for i,nm in enumerate(NAMES):
    im=bpy.data.images.load(os.path.join(SRC,nm,nm+".hdr")); im.colorspace_settings.name="Linear Rec.709" if "Linear Rec.709" in [e.name for e in bpy.types.ColorManagedInputColorspaceSettings.bl_rna.properties['name'].enum_items] else im.colorspace_settings.name
    w,h=im.size; a=np.empty(w*h*4,np.float32); im.pixels.foreach_get(a); a=a.reshape(h,w,4)[::-1,:,:3]
    lum=a@np.array([.2126,.7152,.0722],np.float32)
    el=np.pi/2-(np.arange(h)+.5)/h*np.pi; az=(np.arange(w)+.5)/w*2*np.pi
    up=lum.copy(); up[h//2+20:]=0; k=np.unravel_index(up.argmax(),up.shape)
    # centroid of the very bright disc
    m=up>up.max()*.25; yy,xx=np.where(m); cy,cx=yy.mean(),xx.mean(); 
    sel=np.pi/2-(cy+.5)/h*np.pi; sal=(cx+.5)/w*2*np.pi
    dom=(np.pi/h)*(2*np.pi/w)*np.cos(el)[:,None]
    # energy near the sun vs whole upper sky
    X,Y=np.meshgrid(np.arange(w),np.arange(h)); cosd=np.sin(sel)*np.sin(el)[:,None]+np.cos(sel)*np.cos(el)[:,None]*np.cos(az[None]-sal)
    disc=cosd>np.cos(np.radians(4)); ring=(cosd<np.cos(np.radians(5)))&(cosd>np.cos(np.radians(8)))
    med=np.median(a[ring],axis=0); E=((np.clip(a-med,0,None)*dom[...,None])[disc]).sum(0)
    upm=(el>0)[:,None]*np.maximum(np.sin(el),0)[:,None]; amb=(np.where(disc[...,None],np.minimum(a,med*1.5),a)*(dom*upm)[...,None]).sum((0,1))/np.pi
    hor=a[(int(h*.44)):(int(h*.495))].reshape(-1,3); hor=np.median(hor,axis=0)
    print(i,nm,a.shape,"max %.0f"%up.max(),"sun el %.1f az %.1f"%(np.degrees(sel),np.degrees(sal)),"npx",m.sum(),"E sun",E.round(3),"sky irradiance/pi",amb.round(3),"horizon",hor.round(3),"zenith",a[:60].mean((0,1)).round(3))
    # compress sun: clamp luminance to keep the halo but no fireflies
    cl=np.array([6.,7.,7.,4.])[i]*max(np.median(lum[:h//2]),.05)*2.2
    s=np.minimum(1,cl*(1+np.log1p(np.maximum(lum/cl-1,0))*.25)/np.maximum(lum,1e-6)); b=a*s[...,None]
    b=b[:576]
    # RGBE9995
    mx=np.clip(b.max(-1),1e-9,65000); e=np.maximum(-16,np.floor(np.log2(mx)))+1; den=2.0**(e-9)
    mm=np.floor(mx/den+.5); e=np.where(mm==512,e+1,e); den=2.0**(e-9); q=np.clip(np.floor(b/den[...,None]+.5),0,511).astype(np.uint32)
    v=q[...,0]|(q[...,1]<<9)|(q[...,2]<<18)|((e+15).astype(np.uint32)<<27); v.astype(np.uint32).tofile(os.path.join(RAW,"sky%d.bin"%i))
    p=b/np.median(lum[:h//2])*.3; write_png(os.path.join(RAW,"sky%d.png"%i),(p/(1+p*.6))[::2,::2].clip(0,1)**(1/2.2))
    out.append(dict(name=nm,el=float(np.degrees(sel)),az=float(np.degrees(sal)),E=[float(x) for x in E],amb=[float(x) for x in amb],hor=[float(x) for x in hor]))
json.dump(out,open(os.path.join(RAW,"sky.json"),"w"))
