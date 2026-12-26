"""Import presets: ETC2/S3TC, mipmaps, no detection; village.png as a texture array of 7 x 4 layers."""
import os
D=os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),"tex")
for n,arr in (("village",1),("leaves",0),("imp",0),("imp_n",0)):
    p=os.path.join(D,n+".png.import")
    imp,ty=("2d_array_texture","CompressedTexture2DArray") if arr else ("texture","CompressedTexture2D")
    s='[remap]\n\nimporter="%s"\ntype="%s"\n\n[deps]\n\nsource_file="res://worlds/kit_nature/tex/%s.png"\n\n[params]\n\ncompress/mode=2\ncompress/high_quality=false\nmipmaps/generate=true\n'%(imp,ty,n)
    s+="slices/horizontal=7\nslices/vertical=4\n" if arr else "compress/normal_map=2\nprocess/size_limit=0\ndetect_3d/compress_to=0\nprocess/fix_alpha_border=false\nroughness/mode=1\n"
    old=open(p).read() if os.path.exists(p) else ""; key="slices/horizontal=7" if arr else "detect_3d/compress_to=0"
    if key not in old: open(p,"w").write(s); print("preset",n)
