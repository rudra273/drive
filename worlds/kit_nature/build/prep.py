"""System python3 with PIL: photo sources as raw RGB for atlas.py, and the lettered sign sheet. Names are invented. Font: Inter from Blender (SIL OFL)."""
import os
from PIL import Image, ImageDraw, ImageFont, ImageFilter
HERE=os.path.dirname(os.path.abspath(__file__)); RAW=os.path.join(HERE,"raw"); ROOT=os.path.abspath(os.path.join(HERE,"..","..","..")); SRC=os.path.join(ROOT,"assets_src","ph")
os.makedirs(RAW,exist_ok=True)
for n,f in dict(rock="rock_face_03/rock_face_03_diffuse.jpg",bark="pine_bark/pine_bark_diffuse.jpg",trunk="island_tree_02/textures/island_tree_02_diff_1k.jpg").items():
    open(os.path.join(RAW,n+".rgb"),"wb").write(Image.open(os.path.join(SRC,f)).convert("RGB").resize((512,512),Image.LANCZOS).tobytes())
FONT=os.path.join(ROOT,".tools/blender/Blender.app/Contents/Resources/5.3/datafiles/fonts/Inter.woff2")
S=1024; im=Image.new("RGB",(S,S),(90,70,50)); d=ImageDraw.Draw(im)
def font(z,w="Bold"): f=ImageFont.truetype(FONT,z); f.set_variation_by_name(w); return f
def T(t,x,y,z,c,w="Bold",sp=0):
    f=font(z,w); W=sum(f.getlength(q)+sp for q in t)-sp; X=x-W/2
    for q in t: d.text((X,y),q,font=f,fill=c,anchor="lm"); X+=f.getlength(q)+sp
# 512 px = half a sheet. cells: pub 0,0,512,640 | arms: 4 strips 512x128 right | harbour board 512,512 | plate rows bottom
d.rectangle((0,0,511,639),fill=(24,46,38)); d.rectangle((18,18,493,621),outline=(206,172,96),width=8)
d.ellipse((150,120,362,332),fill=(206,172,96)); d.ellipse((172,142,340,310),fill=(24,46,38)); d.polygon([(256,150),(300,250),(256,300),(212,250)],fill=(206,172,96)); d.ellipse((236,206,276,246),fill=(24,46,38))
T("THE",256,382,44,(236,214,160),"SemiBold",6); T("COPPER",256,446,84,(236,214,160),"Black",2); T("HERON",256,532,84,(236,214,160),"Black",2)
ARMS=[("Wrenbury","3"),("Aldermoor","5½"),("Tarnhöh","1200 m"),("Coral Bay","2 km")]
for i,(a,b) in enumerate(ARMS):
    y=i*128; c=((238,236,226),(238,236,226),(214,172,54),(40,108,126))[i]; k=(30,32,30) if i<3 else (240,240,232)
    d.rectangle((512,y,1023,y+127),fill=c); d.rectangle((520,y+8,1015,y+119),outline=k,width=5); T(a,740,y+64,58,k,"Bold"); T(b,958,y+66,34,k,"SemiBold")
d.rectangle((512,512,1023,639),fill=(232,230,220)); d.rectangle((520,520,1015,631),outline=(34,62,96),width=6); T("PELICAN HARBOUR",768,576,46,(34,62,96),"Black",1)
d.rectangle((0,640,1023,767),fill=(150,44,34)); T("LIFEBUOY  ·  FOR RESCUE ONLY",512,704,54,(250,248,240),"Black",2)
d.rectangle((0,768,1023,895),fill=(66,44,28)); T("THE COPPER HERON",512,832,84,(232,200,128),"ExtraBold",10)
d.rectangle((0,896,511,1023),fill=(236,232,220)); T("FERRY",256,960,72,(34,62,96),"Black",6)
for i in range(4):   # chevrons and stripes: pole bands, hazard
    d.rectangle((512+i*128,896,512+i*128+63,1023),fill=(200,40,34)); d.rectangle((576+i*128,896,512+i*128+127,1023),fill=(240,240,236))
open(os.path.join(RAW,"signs.rgb"),"wb").write(im.resize((512,512),Image.LANCZOS).tobytes())
