"""Lettered art: shop fascias (into the facade atlas), street atlas, cut-out leaves. System python3 with PIL, no numpy.
All names are invented. Font: Inter from the Blender package (SIL OFL)."""
import os, random, math
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageChops
HERE=os.path.dirname(os.path.abspath(__file__)); RAW=os.path.join(HERE,"raw"); TEX=os.path.join(os.path.dirname(HERE),"tex")
ROOT=os.path.abspath(os.path.join(HERE,"..","..","..")); FONT=os.path.join(ROOT,".tools/blender/Blender.app/Contents/Resources/5.3/datafiles/fonts/Inter.woff2")
S=2
def font(sz,w="Bold"):
    f=ImageFont.truetype(FONT,int(sz*S)); f.set_variation_by_name(w); return f
def new(w,h,c): return Image.new("RGB",(w*S,h*S),c)
def text(im,t,x,y,sz,c,w="Bold",sp=0,anchor="mm"):
    d=ImageDraw.Draw(im); f=font(sz,w)
    if sp==0: d.text((x*S,y*S),t,font=f,fill=c,anchor=anchor); return
    W=sum(f.getlength(q)+sp*S for q in t)-sp*S; X=x*S-(W/2 if anchor[0]=="m" else 0)
    for q in t: d.text((X,y*S),q,font=f,fill=c,anchor="l"+anchor[1]); X+=f.getlength(q)+sp*S
def rect(im,x0,y0,x1,y1,c): ImageDraw.Draw(im).rectangle((x0*S,y0*S,x1*S-1,y1*S-1),fill=c)
def rrect(im,x0,y0,x1,y1,r,c=None,o=None,w=1): ImageDraw.Draw(im).rounded_rectangle((x0*S,y0*S,x1*S-1,y1*S-1),r*S,fill=c,outline=o,width=int(w*S))
def ell(im,x,y,r,c=None,o=None,w=1): ImageDraw.Draw(im).ellipse(((x-r)*S,(y-r)*S,(x+r)*S,(y+r)*S),fill=c,outline=o,width=int(w*S))
def poly(im,p,c): ImageDraw.Draw(im).polygon([(a*S,b*S) for a,b in p],fill=c)
def vgrad(im,a,b,box=None):
    x0,y0,x1,y1=[int(q*S) for q in (box or (0,0,im.width/S,im.height/S))]; d=ImageDraw.Draw(im)
    for y in range(y0,y1):
        t=(y-y0)/max(1,y1-y0-1); d.line((x0,y,x1-1,y),fill=tuple(int(a[k]+(b[k]-a[k])*t) for k in range(3)))
def glow(im,layer,r,k=1.):
    """adds a blurred copy of layer (black background) around it, then the layer itself"""
    g=layer.filter(ImageFilter.GaussianBlur(r*S)); g=Image.eval(g,lambda v:min(255,int(v*k))); im.paste(ImageChops.add(im,g)); im.paste(ImageChops.lighter(im,layer))
def neon(im,fn,c,r=5,k=1.6):
    l=Image.new("RGB",im.size,0); fn(l,c); glow(im,l,r,k)
def down(im): return im.resize((im.width//S,im.height//S),Image.LANCZOS)

# ---- 16 shop fascias, 512x64 each, 4x4
W=(245,243,235)
def sign(k):
    im=new(512,64,(20,20,22))
    def T(t,sz,c,w="Bold",sp=0,x=256,y=32): text(im,t,x,y,sz,c,w,sp)
    if k==0: vgrad(im,(20,58,48),(12,40,34)); T("FENWICK & MOSS",32,(240,222,170),"SemiBold",3,220); T("COFFEE",12,(240,222,170),"Medium",2,470)
    if k==1: vgrad(im,(205,38,36),(168,24,26)); T("MARKET 88",42,W,"Black",3); [ell(im,x,32,13,(250,200,60)) for x in (60,452)]
    if k==2: vgrad(im,(26,26,30),(14,14,18)); neon(im,lambda l,c:text(l,"VANTRELLE",256,32,38,c,"Light",12),(255,236,214),4,.9)
    if k==3: vgrad(im,(30,74,150),(18,50,112)); T("BLUEWICK",36,W,"ExtraBold",2,200); T("PHARMACY",22,(170,214,255),"Medium",2,385); rect(im,40,24,72,40,(90,230,130)); rect(im,48,16,64,48,(90,230,130))
    if k==4: vgrad(im,(16,12,20),(10,8,14)); neon(im,lambda l,c:text(l,"noodle lantern",270,30,40,c,"SemiBold"),(255,84,58),6); neon(im,lambda l,c:ell(l,70,32,17,None,c,4),(255,190,70),5)
    if k==5: vgrad(im,(238,232,218),(214,206,190)); T("HOLLIS BOOKS",36,(62,34,24),"SemiBold",6)
    if k==6: vgrad(im,(250,176,24),(232,146,10)); T("PIXELYARD",40,(26,24,30),"Black",1,160); T("phones + repair",18,(26,24,30),"SemiBold",0,405)
    if k==7: vgrad(im,(18,20,30),(8,10,18)); neon(im,lambda l,c:text(l,"BAR TIDEWELL",256,32,36,c,"Medium",8),(70,200,255),6)
    if k==8: vgrad(im,(92,24,38),(66,14,26)); T("Osteria Quillo",40,(250,226,180),"Medium")
    if k==9: vgrad(im,(240,240,240),(220,222,224)); T("NORRDAL",42,(20,22,26),"Black",8,200); T("home",30,(200,60,40),"Medium",0,390)
    if k==10: vgrad(im,(30,110,64),(18,84,46)); T("GREENLOFT GROCER",32,W,"Bold",2)
    if k==11: vgrad(im,(20,14,26),(12,8,18)); neon(im,lambda l,c:text(l,"LUNA NAILS",256,32,36,c,"Medium",6),(255,90,200),6)
    if k==12: vgrad(im,(44,46,52),(30,32,36)); T("ASHBY & ROOK TAILORS",28,(222,214,196),"Medium",3)
    if k==13: vgrad(im,(232,84,30),(204,62,16)); T("BUNZO",44,W,"Black",4,170); T("BURGERS",26,(255,226,140),"ExtraBold",3,350)
    if k==14: vgrad(im,(12,18,30),(8,12,22)); neon(im,lambda l,c:text(l,"24H LAUNDRY",256,32,38,c,"SemiBold",5),(150,235,255),5)
    if k==15: vgrad(im,(64,30,96),(44,18,72)); T("STUDIO MIRO",36,(250,210,250),"Light",9)
    d=ImageDraw.Draw(im); d.rectangle((0,0,im.width-1,im.height-1),outline=(16,16,18),width=2*S); return down(im)
A=Image.new("RGB",(2048,256))
for k in range(16): A.paste(sign(k),((k%4)*512,(k//4)*64))
open(os.path.join(RAW,"signs.rgb"),"wb").write(A.tobytes()); A.save(os.path.join(RAW,"_signs.png"))

# ---- street atlas 1024
ST=Image.new("RGB",(1024,1024),(110,110,112))
def put(im,x,y): ST.paste(down(im),(x,y))
# billboards 512x256
im=new(512,256,0); vgrad(im,(255,126,60),(120,30,90)); ell(im,390,150,70,(255,214,120)); poly(im,[(0,256),(0,200),(120,150),(230,196),(330,160),(512,214),(512,256)],(50,16,54)); text(im,"SOLENNE",30,70,64,W,"Black",2,"lm"); text(im,"the last warm coast",32,118,26,(255,232,200),"Medium",0,"lm"); text(im,"Fly tonight",32,226,24,W,"Bold",0,"lm"); put(im,0,0)
im=new(512,256,0); vgrad(im,(14,22,40),(8,60,90)); 
for i in range(9): poly(im,[(230+i*34,256),(300+i*34,0),(306+i*34,0),(238+i*34,256)],(20+i*8,90+i*14,130+i*12))
text(im,"CORVANE",26,96,72,W,"Black",0,"lm"); text(im,"GRIP FOR THE LONG WAY HOME",28,150,20,(140,230,255),"SemiBold",1,"lm"); rrect(im,28,186,190,226,8,(255,196,40)); text(im,"TYRES",109,206,26,(20,20,24),"Black",3); put(im,512,0)
im=new(512,256,(244,238,226)); rrect(im,300,24,488,232,24,(214,58,52)); ell(im,394,128,62,(250,238,214)); ell(im,394,128,48,(120,66,34)); ell(im,382,116,22,(168,104,60)); text(im,"Bramble",28,80,58,(60,30,22),"ExtraBold",0,"lm"); text(im,"slow roasted, wide awake",30,132,20,(120,70,46),"Medium",0,"lm"); text(im,"OPEN ALL NIGHT",30,206,24,(214,58,52),"Black",2,"lm"); put(im,0,256)
im=new(512,256,0); vgrad(im,(60,10,90),(230,40,130)); random.seed(4)
for i in range(26):
    h=random.randint(14,80); rect(im,i*20,256-h,i*20+14,256,(255,90+i*5,200))
neon(im,lambda l,c:text(l,"ECHO HALL",256,90,72,c,"Black",2),(255,240,255),6,.8); text(im,"LIVE  /  FRI 21:00  /  DOCK 9",256,150,24,(255,220,250),"Bold",1); put(im,512,256)
# neon blades 96x384
def blade(t,c,bg,sub=None,step=None):
    im=new(96,384,bg); rrect(im,5,5,91,379,10,None,(60,60,66),3); neon(im,lambda l,q:rrect(l,11,11,85,373,8,None,q,2.5),sub or c,5,1.2); n=len(t); st=step or 330/n
    def f(l,q):
        for i,ch in enumerate(t): text(l,ch,48,192+(i-(n-1)/2)*st,min(st*1.02,66),q,"Bold")
    neon(im,f,c,6,1.4); return im
put(blade("HOTEL",(255,70,60),(26,8,10),(255,190,90)),0,512); put(blade("BAR",(80,220,255),(8,16,26),(255,80,190),84),96,512); put(blade("CINEMA",(255,206,90),(30,12,8),(255,70,60)),192,512); put(blade("KARAOKE",(255,90,210),(20,8,28),(110,120,255)),288,512)
# road signs 128
def rs(bg=(112,114,118)): return new(128,128,bg)
im=rs(); ell(im,64,64,62,(200,24,28)); ell(im,64,64,48,(246,246,244)); text(im,"50",64,65,58,(18,18,20),"Bold"); put(im,384,512)
im=rs(); p=[(64+61*math.cos(math.radians(22.5+45*i)),64+61*math.sin(math.radians(22.5+45*i))) for i in range(8)]; poly(im,p,W); poly(im,[(64+(a-64)*.93,64+(b-64)*.93) for a,b in p],(196,22,28)); text(im,"STOP",64,65,35,W,"Bold",1); put(im,512,512)
im=rs(); ell(im,64,64,62,(200,24,28)); rect(im,22,52,106,76,W); put(im,640,512)
im=rs((28,84,176)); rrect(im,4,4,124,124,8,(28,84,176),W,3); poly(im,[(64,20),(112,106),(16,106)],W)
K=(20,20,24); ell(im,66,44,6,K); poly(im,[(60,52),(72,52),(74,72),(58,72)],K); poly(im,[(58,70),(66,70),(52,94),(45,92)],K); poly(im,[(66,70),(74,70),(86,92),(79,95)],K); [rect(im,28+i*15,98,36+i*15,103,K) for i in range(5)]; put(im,768,512)
im=rs((28,84,176)); rrect(im,4,4,124,124,8,(28,84,176),W,3); text(im,"P",64,66,92,W,"Bold"); put(im,384,640)
im=rs((28,84,176)); rrect(im,4,4,124,124,8,(28,84,176),W,3); poly(im,[(64,16),(98,54),(76,54),(76,112),(52,112),(52,54),(30,54)],W); put(im,512,640)
im=rs((236,196,30)); poly(im,[(64,2),(126,64),(64,126),(2,64)],W); poly(im,[(64,14),(114,64),(64,114),(14,64)],(244,190,24)); put(im,640,640)
im=rs((236,190,20)); [poly(im,[(x,128),(x+38,64),(x,0),(x+30,0),(x+68,64),(x+30,128)],(20,20,22)) for x in (-30,34,98)]; put(im,768,640)
# lens and light-box white
im=new(128,128,(10,10,11)); ell(im,64,64,58,(150,150,150)); ell(im,64,64,52,(235,235,235)); ell(im,56,54,26,(255,255,255)); im=im.filter(ImageFilter.GaussianBlur(3*S)); d=ImageDraw.Draw(im)
for a in range(-64,128,12): d.line((0,(64+a)*S,128*S,(64+a)*S),fill=(200,200,200),width=1)
c=Image.new("L",im.size,0); ImageDraw.Draw(c).ellipse((6*S,6*S,122*S,122*S),fill=255); im=Image.composite(im,new(128,128,(10,10,11)),c); put(im,896,512)
im=new(128,128,(255,255,255)); put(im,896,640)
# plates
def plate(t,n):
    im=new(320,64,(18,74,58)); rrect(im,3,3,317,61,7,(18,74,58),W,2.5); text(im,t,22,32,30,W,"SemiBold",0,"lm"); text(im,n,300,32,18,(200,230,215),"Medium",0,"rm"); return im
put(plate("Larkspur Ave","200"),384,768); put(plate("Mercer Quay","14"),384,832)
im=new(320,128,(20,70,150)); rrect(im,4,4,316,124,8,(20,70,150),W,3); text(im,"Harbour Bridge",24,38,28,W,"SemiBold",0,"lm"); text(im,"Old Town",24,86,28,W,"SemiBold",0,"lm")
for y,a in ((38,0),(86,1)):
    pts=[(296,y),(278,y-13),(278,y-5),(258,y-5),(258,y+5),(278,y+5),(278,y+13)] if a else [(278,y-15),(292,y+2),(283,y+2),(283,y+15),(273,y+15),(273,y+2),(264,y+2)]; poly(im,pts,W)
put(im,704,768)
# materials 128: painted dark, galvanised, wood, concrete, bark, soil, hazard, plastic
def noise(im,k,b=0,seed=1):
    n=Image.effect_noise(im.size,k).filter(ImageFilter.GaussianBlur(b*S)) if b else Image.effect_noise(im.size,k); return ImageChops.add(im,Image.merge("RGB",(n,n,n)),1,-128)
def mat(i,im): put(im,i*128,896)
mat(0,noise(new(128,128,(150,152,156)),10,1)); mat(1,noise(noise(new(128,128,(150,154,158)),60,5),14))
im=new(128,128,(24,18,14)); [vgrad(im,(166,112,70),(120,76,44),(0,y+1.5,128,y+14.5)) for y in range(0,128,16)]; n=Image.effect_noise((128,im.height),70).resize(im.size).filter(ImageFilter.GaussianBlur(1)); im=ImageChops.add(im,Image.merge("RGB",(n,)*3),1.3,-60); mat(2,im)
mat(3,noise(noise(new(128,128,(158,156,150)),80,6),26)); 
im=new(128,128,(92,78,64)); n=Image.effect_noise((im.width,24),120).resize(im.size).filter(ImageFilter.GaussianBlur(1.5)); im=ImageChops.add(im,Image.merge("RGB",(n,)*3),1.4,-90); mat(4,im)
mat(5,noise(new(128,128,(62,48,38)),90,1.2))
im=new(128,128,(236,236,232)); [poly(im,[(x,128),(x+64,0),(x+96,0),(x+32,128)],(204,34,30)) for x in (-64,0,64,128)]; mat(6,noise(im,14))
mat(7,noise(new(128,128,(226,226,224)),8))
ST.save(os.path.join(TEX,"street.png"))

# ---- cutout 512 RGBA: two leaf clusters, chain link, leafy hedge
random.seed(9); C=Image.new("RGBA",(512,512),(48,66,34,0))
def leaves(sz,n,r0,sq=1.):
    im=Image.new("RGBA",(sz*S,sz*S),(48,66,34,0)); d=ImageDraw.Draw(im); m=sz*S/2
    L=[]
    for i in range(n):
        a=random.uniform(0,6.283); r=math.sqrt(random.random())*(r0+random.uniform(-.06,.10)*(1+math.sin(a*5)))*sz*S; L.append((m+r*math.cos(a),m+r*math.sin(a)*sq,random.random()))
    for i,(x,y,q) in enumerate(L):
        t=i/n; hi=.45+.55*t; g=random.uniform(.85,1.15)*hi*(1.12-.35*y/(sz*S)); c=tuple(min(255,int(v*g)) for v in ((112,146,62) if q<.8 else (142,160,72)))+(255,)
        a=random.uniform(0,6.283); l=random.uniform(9,15)*S*sz/256; w=l*.46; ca,sa=math.cos(a),math.sin(a)
        d.polygon([(x+ca*u*l-sa*v*w,y+sa*u*l+ca*v*w) for u,v in ((-1,0),(-.45,.75),(.3,.7),(1,0),(.3,-.7),(-.45,-.75))],fill=c)
    return im.resize((sz,sz),Image.LANCZOS)
C.paste(leaves(256,620,.40),(0,0)); C.paste(leaves(256,520,.38,.85),(256,0))
im=Image.new("RGBA",(256*S,256*S),(120,124,128,0)); d=ImageDraw.Draw(im)
for k in range(-8,9): d.line((k*64,0,k*64+512,512),fill=(168,172,176,255),width=7); d.line((k*64+512,0,k*64,512),fill=(128,132,136,255),width=7)
C.paste(im.resize((256,256),Image.LANCZOS),(0,256)); C.paste(leaves(256,900,.62),(256,256))
C.save(os.path.join(TEX,"cutout.png")); print("signs ok")
