"""Original graphic-design media assets for the metropolitan corridor."""
from pathlib import Path
import numpy as np
from PIL import Image,ImageDraw,ImageFont,ImageFilter
from build_world3d_geometry import OUT
W,H=1152,648
FONT=Path("C:/Windows/Fonts")
def font(size,face="bold"):
    names={"bold":["bahnschrift.ttf","arialbd.ttf"],"serif":["georgia.ttf","times.ttf"],"light":["segoeuil.ttf","segoeui.ttf"],"regular":["segoeui.ttf","arial.ttf"]}
    for n in names[face]:
        if (FONT/n).exists():return ImageFont.truetype(str(FONT/n),size)
    return ImageFont.load_default()
def background(a,b,spot=(.76,.48),strength=.9):
    y,x=np.mgrid[0:H,0:W].astype(np.float32); x/=W;y/=H
    f=np.clip(1-np.sqrt(((x-spot[0])*1.2)**2+((y-spot[1])*.8)**2)*1.65,0,1)**2*strength
    rgb=np.array(a)[None,None,:]*(1-f[...,None])+np.array(b)[None,None,:]*f[...,None]
    noise=np.random.default_rng(912).normal(0,.65,(H,W,1))
    return Image.fromarray(np.uint8(np.clip(rgb+noise,0,255)))
def txt(d,xy,value,size,fill,face="bold",anchor=None):
    d.text(xy,value,font=font(size,face),fill=fill,anchor=anchor)
def save(im,key):im.save(OUT/f"metro_ad_{key}.webp",quality=94,method=5)
def aurum():
    im=background((6,6,10),(61,41,16),(.73,.56));d=ImageDraw.Draw(im)
    # A designed watch-like object, layered metallic bezel and radial dial.
    cx,cy=835,318
    for r in range(220,156,-1):
        shade=int(118+85*np.sin(r*.24)+24*np.sin(r*.73))
        d.ellipse((cx-r,cy-r,cx+r,cy+r),outline=(max(65,shade),max(43,int(shade*.76)),max(20,int(shade*.42))),width=2)
    d.ellipse((cx-153,cy-153,cx+153,cy+153),fill=(10,15,17),outline=(174,137,74),width=4)
    for k in range(60):
        t=k*np.pi/30;ra=137 if k%5==0 else 145;rb=150
        d.line((cx+ra*np.sin(t),cy-ra*np.cos(t),cx+rb*np.sin(t),cy-rb*np.cos(t)),fill=(215,183,119),width=4 if k%5==0 else 1)
    for t,r,w in [(-.94,89,7),(1.14,125,5)]:
        d.line((cx,cy,cx+r*np.sin(t),cy-r*np.cos(t)),fill=(240,218,169),width=w)
    d.ellipse((cx-6,cy-6,cx+6,cy+6),fill=(244,218,160))
    txt(d,(62,61),"A U R U M",49,(233,209,153),"serif")
    txt(d,(60,230),"THE",64,(241,235,220),"serif")
    txt(d,(60,300),"NIGHT",86,(241,235,220),"serif")
    txt(d,(60,396),"IS YOURS.",60,(241,235,220),"serif")
    d.line((63,505,412,505),fill=(165,126,65),width=2)
    txt(d,(63,525),"NOCTURNAL COLLECTION  /  2097",24,(213,180,113),"light")
    save(im,"aurum")
def aurel():
    im=background((10,13,23),(91,66,44),(.79,.50),1);d=ImageDraw.Draw(im)
    # Graphic art-deco architectural elevation / brass arch.
    for r in (247,229,209,184):
        d.arc((740-r,70,740+r,70+2*r),180,360,fill=(217,179,114),width=4)
        d.line((740-r,70+r,740-r,620),fill=(217,179,114),width=4)
        d.line((740+r,70+r,740+r,620),fill=(217,179,114),width=4)
    d.rectangle((740-166,280,740+166,615),fill=(20,24,35))
    for i,x in enumerate(range(602,900,34)):
        d.rectangle((x,310,x+17,565),fill=(42+i*3,39+i*2,33),outline=(141,108,66),width=1)
    for y in range(330,565,50):
        d.line((575,y,905,y),fill=(124,98,63),width=2)
    txt(d,(64,85),"AUREL",112,(246,218,165),"serif")
    txt(d,(70,225),"ABOVE THE CITY",43,(245,228,202),"light")
    txt(d,(70,296),"HOTEL  /  SKY LOUNGE",26,(179,161,135),"regular")
    d.line((70,350,458,350),fill=(196,152,86),width=2)
    txt(d,(70,545),"MIDNIGHT  ·  RESERVATIONS",22,(216,185,132),"regular")
    save(im,"aurel")
def prism():
    im=background((7,13,26),(37,33,95),(.75,.53));d=ImageDraw.Draw(im)
    # Layered geometric optical forms, polished spectral edges.
    for i in range(16):
        q=i/15
        x=777+int(q*50);y=295-int(q*36);r=253-int(q*60)
        pts=[(x,y-r),(x+r*.89,y+r*.43),(x-r*.86,y+r*.64),(x,y-r)]
        color=(int(65+q*115),int(145+q*86),int(210+q*40))
        d.line(pts,fill=color,width=5 if i%4==0 else 2)
    d.polygon([(782,69),(994,405),(582,443)],outline=(169,235,252),width=4)
    txt(d,(62,76),"PRISM.",104,(236,247,255))
    txt(d,(66,246),"THINK",63,(174,225,251))
    txt(d,(66,315),"BEYOND.",82,(174,225,251))
    txt(d,(66,548),"OPTICAL COMPUTING    /    SERIES IX",24,(157,195,220),"light")
    save(im,"prism")
def nocturne():
    im=background((15,4,18),(130,14,51),(.81,.52));d=ImageDraw.Draw(im)
    for i in range(17):
        x=610+i*32
        pts=[(x,-10),(x+29,-10),(x-244,H+10),(x-273,H+10)]
        d.polygon(pts,fill=(39+i*5,6+i,26+i*2))
    d.ellipse((734,112,1080,458),fill=(23,7,29),outline=(253,111,126),width=5)
    for r in (146,113,77):
        d.ellipse((907-r,285-r,907+r,285+r),outline=(120,36,72),width=2)
    d.ellipse((880,258,934,312),fill=(251,125,125))
    txt(d,(58,77),"NOCTURNE",100,(255,232,225))
    txt(d,(62,256),"SOUND",82,(251,158,152))
    txt(d,(62,342),"AFTER DARK",61,(251,158,152))
    txt(d,(64,551),"LIVE AT THE FORUM   /   23:00",25,(240,205,199),"light")
    save(im,"nocturne")
def orbital():
    im=background((4,15,24),(29,79,93),(.78,.53));d=ImageDraw.Draw(im)
    cx,cy=839,321
    for i in range(10):
        r=80+i*19
        d.ellipse((cx-r,cy-r,cx+r,cy+r),outline=(int(66+i*10),int(115+i*8),int(134+i*9)),width=2)
    for t in np.arange(0,2*np.pi,np.pi/8):
        x=cx+np.cos(t)*236;y=cy+np.sin(t)*236
        d.ellipse((x-5,y-5,x+5,y+5),fill=(161,229,232))
    d.polygon([(840,127),(920,326),(840,510),(761,326)],outline=(196,251,247),width=5)
    d.line((840,127,840,510),fill=(170,233,231),width=2)
    txt(d,(63,78),"ORBITAL",92,(226,251,250))
    txt(d,(67,239),"THE NEXT",59,(178,236,233),"light")
    txt(d,(64,311),"HORIZON.",79,(226,251,250))
    txt(d,(68,548),"INTEGRATED TRANSIT NETWORK",25,(149,211,211),"regular")
    save(im,"orbital")
def build_media():
    for f in (aurum,aurel,prism,nocturne,orbital):f()
if __name__=="__main__":build_media()
