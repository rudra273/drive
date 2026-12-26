"""Import presets: ETC2/S3TC RGB (4 bit per pixel), mipmaps, no detection."""
import os
D=os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),"tex")
for n in ("facade","facade_m","street","cutout"):
    p=os.path.join(D,n+".png.import"); s='[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\nsource_file="res://worlds/kit_city/tex/%s.png"\n\n[params]\n\ncompress/mode=2\ncompress/high_quality=false\nmipmaps/generate=true\ncompress/normal_map=0\nprocess/size_limit=0\ndetect_3d/compress_to=0\nprocess/fix_alpha_border=true\nroughness/mode=1\n'%n
    old=open(p).read() if os.path.exists(p) else ""
    if "detect_3d/compress_to=0" not in old: open(p,"w").write(s); print("preset",n)
