"""Writes .import presets for world/tex (run with any python3 before a Godot import)."""
import os
D=os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),"tex")
def w(n,hq=False,mip=True,normal=0,arr=0,limit=0):
    p=os.path.join(D,n+".png.import"); imp="2d_array_texture" if arr else "texture"; ty="CompressedTexture2DArray" if arr else "CompressedTexture2D"
    s='[remap]\n\nimporter="%s"\ntype="%s"\n\n[deps]\n\nsource_file="res://world/tex/%s.png"\n\n[params]\n\ncompress/mode=2\ncompress/high_quality=%s\nmipmaps/generate=%s\n'%(imp,ty,n,str(hq).lower(),str(mip).lower())
    if arr: s+="slices/horizontal=1\nslices/vertical=%d\n"%arr
    else: s+="compress/normal_map=%d\nprocess/size_limit=%d\ndetect_3d/compress_to=0\nprocess/fix_alpha_border=false\nroughness/mode=1\n"%(normal,limit)
    old=open(p).read() if os.path.exists(p) else ""
    key=[l for l in s.split("[params]")[1].splitlines() if l]
    if not all(k in old for k in key): open(p,"w").write(s); print("preset",n)
w("ground",arr=7); w("ground_n",arr=7,hq=True)
w("asphalt"); w("asphalt_n",normal=1); w("noise",hq=True); w("waves",normal=1); w("macro"); w("control",hq=True)
for i in range(4): w("shadow_%d"%i,hq=True,mip=False)
w("sea",hq=True,mip=False); w("veg"); w("imp"); w("imp_n"); w("ground_veg"); w("rocks"); w("rocks_n",normal=1); w("mountainside"); w("mountainside_n",normal=1); w("props")
