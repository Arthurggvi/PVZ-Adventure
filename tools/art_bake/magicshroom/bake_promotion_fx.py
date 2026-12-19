"""Bake the translucent engraved magic props and luminous impact motifs.
All geometry is drawn offline at 2x resolution, never per projectile in Godot.
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageColor
import numpy as np
import math, re

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / "assets/adventure/plants/magicshroom/promotion_fx.png"
S=2
def rgb(c): return ImageColor.getrgb(c)
def canvas(w,h): return Image.new("RGBA",(w*S,h*S))
def blank(im): return Image.new("L",im.size)
def path_points(path):
    tokens=re.findall(r"[MLCQZ]|-?(?:\d+(?:\.\d*)?|\.\d+)",path)
    i=0; pts=[]; x=y=0.; first=None
    while i<len(tokens):
        cmd=tokens[i]; i+=1
        if cmd in ("M","L"):
            x,y=map(float,tokens[i:i+2]);i+=2;pts.append((x,y))
            if cmd=="M": first=(x,y)
        elif cmd=="C":
            ax,ay,bx,by,cx,cy=map(float,tokens[i:i+6]);i+=6
            for k in range(1,25):
                t=k/24;u=1-t
                pts.append((u**3*x+3*u*u*t*ax+3*u*t*t*bx+t**3*cx,u**3*y+3*u*u*t*ay+3*u*t*t*by+t**3*cy))
            x,y=cx,cy
        elif cmd=="Q":
            ax,ay,cx,cy=map(float,tokens[i:i+4]);i+=4
            for k in range(1,25):
                t=k/24;u=1-t
                pts.append((u*u*x+2*u*t*ax+t*t*cx,u*u*y+2*u*t*ay+t*t*cy))
            x,y=cx,cy
        elif cmd=="Z":
            if first: pts.append(first)
        else: raise ValueError(cmd)
    return pts
def coords(pts, center=(0,0), scale=1):
    return [((x*scale+center[0])*S,(y*scale+center[1])*S) for x,y in pts]
def pathmask(im,path,center=(0,0),scale=1,stroke=None):
    m=blank(im); d=ImageDraw.Draw(m)
    pts=coords(path_points(path),center,scale)
    if stroke is None: d.polygon(pts,fill=255)
    else: d.line(pts,fill=255,width=max(1,round(stroke*S)),joint="curve")
    return m
def ellipse(im,box):
    m=blank(im); ImageDraw.Draw(m).ellipse(tuple(round(x*S) for x in box),fill=255); return m
def rr(im,box,rad):
    m=blank(im); ImageDraw.Draw(m).rounded_rectangle(tuple(round(x*S) for x in box),round(rad*S),fill=255);return m
def union(*ms):
    a=np.maximum.reduce([np.array(m) for m in ms])
    return Image.fromarray(a.astype("uint8"))
def diff(a,b): return Image.fromarray(np.maximum(np.array(a,dtype=np.int16)-np.array(b,dtype=np.int16),0).astype("uint8"))
def intersect(a,b): return Image.fromarray((np.asarray(a,dtype=np.float32)*np.asarray(b,dtype=np.float32)/255).astype("uint8"))
def paint(im,m,c,a=1.):
    p=Image.new("RGBA",im.size,(*rgb(c),255));p.putalpha(m.point(lambda z:round(z*a)));im.alpha_composite(p)
def glow(im,m,c,rad,a):
    paint(im,m.filter(ImageFilter.GaussianBlur(rad*S)),c,a)
def gradient(im,m,stops,axis="y",alpha=1.,lighting=None):
    w,h=im.size; ys,xs=np.mgrid[0:h,0:w]; t=ys/max(1,h-1) if axis=="y" else xs/max(1,w-1)
    if lighting is not None: t=np.clip(lighting(xs/w,ys/h),0,1)
    arr=np.empty((h,w,4),dtype=np.uint8); p=[k for k,_ in stops]; cs=np.array([rgb(c) for _,c in stops])
    for j in range(3):arr[:,:,j]=np.interp(t,p,cs[:,j]).astype("uint8")
    arr[:,:,3]=(np.asarray(m,dtype=float)*alpha).astype("uint8")
    im.alpha_composite(Image.fromarray(arr))
def outline(im,m,c,w=2,alpha=1.):
    # Thin, antialiased rim derived from the true rounded silhouette.
    expanded=m.filter(ImageFilter.MaxFilter(2*round(w*S)+1))
    eroded=m.filter(ImageFilter.MinFilter(2*round(w*S)+1))
    paint(im,diff(expanded,eroded),c,alpha)
def stamp(im, path,c,center,scale=1,alpha=1,stroke=None):
    paint(im,pathmask(im,path,center,scale,stroke),c,alpha)
# Normalized ornamental symbols; curved inward points echo the reference sketch.
HEART="M 0 39 C -12 27 -49 1 -48 -22 C -47 -46 -15 -52 0 -28 C 15 -52 47 -46 48 -22 C 49 1 12 27 0 39 Z"
SPADE="M 0 -49 C -12 -31 -49 -11 -49 9 C -49 30 -22 35 -8 19 C -9 35 -17 45 -24 49 L 24 49 C 17 45 9 35 8 19 C 22 35 49 30 49 9 C 49 -11 12 -31 0 -49 Z"
CLUB="M 0 -48 C 29 -48 35 -18 15 -4 C 47 -20 62 22 37 35 C 21 44 8 31 5 22 C 6 35 12 44 23 49 L -23 49 C -12 44 -6 35 -5 22 C -8 31 -21 44 -37 35 C -62 22 -47 -20 -15 -4 C -35 -18 -29 -48 0 -48 Z"
DIAMOND="M 0 -54 C 8 -30 26 -12 43 0 C 26 12 8 30 0 54 C -8 30 -26 12 -43 0 C -26 -12 -8 -30 0 -54 Z"
STAR="M 0 -57 C 4 -18 17 -6 52 0 C 17 6 4 18 0 57 C -4 18 -17 6 -52 0 C -17 -6 -4 -18 0 -57 Z"
SLASH="M -56 39 C -16 -15 22 -40 59 -49 C 27 -35 -1 -9 -20 16 C -36 34 -46 40 -56 39 Z"
COLORS={
    0:("#261a3c","#b78b5e","#ffe5b4"),
    1:("#49112e","#e44d78","#ffd4df"),
    2:("#103b40","#38c3b1","#d7fff1"),
    3:("#5c3519","#f0a34e","#fff0cc"),
    4:("#211742","#8777ec","#e4ddff"),
    5:("#1d233a","#acb9f0","#ffffff")
}
SYMS=[STAR,HEART,CLUB,DIAMOND,SPADE]
def baked_card(k,back=False):
    im=canvas(256,160);dark,mid,light=COLORS[k]
    if back: dark,mid,light="#211333","#9f6cbb","#f3d9ac"
    body=rr(im,(20,15,236,145),13)
    rim=diff(body,rr(im,(24,19,232,141),11))
    glow(im,rim,mid,6,.75);glow(im,rim,light,2,.6)
    paint(im,rr(im,(19,17,237,147),13),"#10121f",.72)
    if k==0 and not back:
        gradient(im,body,[(0,"#fff8e6"),(.48,"#e6d8bf"),(1,"#c89d85")],lighting=lambda x,y:.65*y+.35*x)
    else:
        gradient(im,body,[(0,light),(.23,mid),(.52,dark),(.80,dark),(1,mid)],alpha=.92,
                 lighting=lambda x,y:np.clip(.74*y+.26*x+.14*np.sin(x*np.pi),0,1))
    paint(im,rim,light,.92)
    inside=rr(im,(29,24,227,136),9)
    border=diff(inside,rr(im,(31,26,225,134),8))
    paint(im,border,mid if k==0 and not back else light,.66)
    # Frosted reflected streak, not an opaque white slab.
    flare=pathmask(im,"M 26 32 C 60 8 125 10 197 20 L 176 38 C 111 28 57 40 26 63 Z")
    paint(im,intersect(flare,inside),"#ffffff",.17)
    if back:
        symbol=DIAMOND
        for size in (1.00,.74):
            m=pathmask(im,symbol,(128,80),size,stroke=2)
            paint(im,m,light,.7)
        stamp(im,STAR,light,(128,80),.44,.95)
        for px in (48,208):
            stamp(im,STAR,light,(px,80),.24,.75)
        for xx,yy in ((42,39),(214,39),(42,121),(214,121)):
            stamp(im,DIAMOND,light,(xx,yy),.18,.9)
    else:
        symbol=SYMS[k]
        m=pathmask(im,symbol,(128,81),.86)
        if k==0:
            gradient(im,m,[(0,"#9a526b"),(.47,"#552344"),(1,"#32213d")])
            paint(im,pathmask(im,symbol,(128,81),.86,stroke=1.5),"#f8e4ad",.86)
        else:
            glow(im,m,mid,6,.85)
            paint(im,m,light,.98)
            stamp(im,symbol,mid,(128,81),.64,.88)
            stamp(im,symbol,light,(128,81),.55,.88,stroke=1.5)
        # Engraved corner ornaments, large enough to survive game-scale filtering.
        for px,py in ((44,40),(212,120)):
            stamp(im,symbol, dark if k==0 else light,(px,py),.21,.98)
        for px,py in ((212,40),(44,120)):
            stamp(im,STAR,mid if k==0 else light,(px,py),.16,.85)
    return im.resize((256,160),Image.Resampling.LANCZOS)
def knife():
    im=canvas(256,160)
    blade=pathmask(im,"M 77 67 C 118 51 185 55 238 80 C 182 96 124 104 78 91 C 95 85 96 73 77 67 Z")
    glow(im,blade,"#9dbeff",6,.6)
    outline(im,blade,"#151b30",2,.92)
    gradient(im,blade,[(0,"#303b62"),(.31,"#a9c3ed"),(.46,"#ffffff"),(.56,"#d1dff5"),(.62,"#6379a7"),(1,"#192740")])
    stamp(im,"M 94 79 C 151 71 198 77 235 80","#ffffff",(0,0),1,.96,2)
    handle=rr(im,(24,69,83,92),9);outline(im,handle,"#141322",2)
    gradient(im,handle,[(0,"#9a5b82"),(.4,"#4f294c"),(.62,"#241931"),(1,"#84526d")])
    for xx in range(32,78,10):stamp(im,f"M {xx} 71 L {xx+5} 90","#d5b78e",(0,0),1,.64,2)
    guard=pathmask(im,"M 74 55 C 86 59 88 68 87 79 C 88 92 86 101 74 105 L 67 97 L 72 80 L 67 63 Z")
    outline(im,guard,"#43293d",2)
    gradient(im,guard,[(0,"#865037"),(.48,"#fff0b6"),(.62,"#b68b4e"),(1,"#5a3145")])
    stamp(im,STAR,"#fff6d5",(80,80),.21)
    return im.resize((256,160),Image.Resampling.LANCZOS)
def hat():
    im=canvas(384,384)
    # Satin brim is a curved, elliptical physical volume with a lower lip.
    brim=ellipse(im,(20,229,364,334));base=ellipse(im,(23,248,361,345))
    paint(im,base,"#141020",1);outline(im,base,"#0b0b19",2)
    gradient(im,brim,[(0,"#332344"),(.60,"#20142f"),(.78,"#392c52"),(.9,"#756b98"),(1,"#170e27")],lighting=lambda x,y:np.clip(.43*x+.57*y+.16*np.sin(x*np.pi),0,1))
    outline(im,brim,"#bd9fbc",2,.60)
    lip=pathmask(im,"M 29 292 C 99 353 285 351 356 292 C 317 331 71 335 29 292 Z")
    gradient(im,lip,[(0,"#2c2443"),(.8,"#9c769d"),(1,"#2d1b37")],axis="x")
    crown=pathmask(im,"M 93 77 C 126 32 258 32 291 77 C 276 118 268 184 287 260 C 253 307 131 307 97 260 C 116 185 108 120 93 77 Z")
    outline(im,crown,"#100d1e",4)
    gradient(im,crown,[(0,"#1a142b"),(.18,"#372747"),(.31,"#62517d"),(.42,"#342642"),(.72,"#20172e"),(.90,"#483552"),(1,"#161322")],axis="x",
        lighting=lambda x,y:np.clip((x-.22)/.56+.06*np.cos(y*7),0,1))
    top=ellipse(im,(93,47,291,106))
    gradient(im,top,[(0,"#8c77a4"),(.24,"#463751"),(.45,"#292039"),(.64,"#20192e"),(1,"#6b587e")],lighting=lambda x,y:np.clip((y-.10)/.20+x*.18,0,1))
    outline(im,top,"#ae8fb6",1.5,.69)
    sheen=pathmask(im,"M 114 95 C 138 116 156 118 166 117 C 157 153 155 205 161 231 C 138 227 122 220 114 208 C 127 165 123 124 114 95 Z")
    glow(im,sheen,"#bfa9e5",11,.27)
    paint(im,sheen,"#ad9dcc",.13)
    band=pathmask(im,"M 103 219 C 148 246 237 246 279 219 L 287 258 C 250 297 134 297 97 258 Z")
    outline(im,band,"#140f27",3,.92)
    gradient(im,band,[(0,"#39264c"),(.17,"#7b456c"),(.35,"#c47c9b"),(.52,"#64405e"),(.74,"#402b51"),(1,"#b27085")],axis="x")
    for line in ["M 104 220 C 147 250 239 250 278 220","M 99 258 C 140 295 245 295 285 258"]:
        stroke=pathmask(im,line,stroke=3.5);glow(im,stroke,"#efb668",4,.35)
        gradient(im,stroke,[(0,"#9d6948"),(.31,"#ffe5a6"),(.64,"#b98b65"),(1,"#fff4c7")],axis="x")
    jewel=pathmask(im,DIAMOND,(198,257),.52)
    outline(im,jewel,"#1c162c",3)
    gradient(im,jewel,[(0,"#fff0b9"),(.45,"#c291da"),(.70,"#794d9d"),(1,"#ffffff")],axis="x")
    stamp(im,STAR,"#fff3ca",(198,254),.24)
    edge=pathmask(im,"M 111 83 C 136 67 158 63 182 62",stroke=2.1)
    paint(im,edge,"#e7d7f7",.65)
    return im.resize((384,384),Image.Resampling.LANCZOS)
def etched(im,path,center,scale,mid,light,width=2.8,fill=False):
    m=pathmask(im,path,center,scale,stroke=width)
    glow(im,m,mid,9,.78);glow(im,m,mid,3.0,.97);paint(im,m,light,.96)
    if fill:
        inside=pathmask(im,path,center,scale)
        glow(im,inside,mid,11,.55);paint(im,inside,mid,.68)
        paint(im,pathmask(im,path,center,scale*.70),light,.90)
def impact(k):
    im=canvas(256,256);dark,mid,light=COLORS[k]
    if k==1:
        etched(im,HEART,(128,129),1.57,mid,light,4.2)
        etched(im,HEART,(128,129),1.22,mid,light,3.0)
        etched(im,HEART,(128,129),.70,mid,light,2.1,True)
        etched(im,STAR,(194,62),.37,mid,light,2.8,True)
    elif k==2:
        etched(im,STAR,(128,130),1.15,mid,light,3.4,True)
        for center,sz in [((80,79),.58),((183,78),.42),((172,181),.65)]:
            etched(im,STAR,center,sz,mid,light,3)
        etched(im,CLUB,(128,125),1.42,mid,light,2)
    elif k==3:
        etched(im,DIAMOND,(128,128),1.60,mid,light,3.4)
        etched(im,STAR,(128,128),1.12,mid,light,3,True)
        etched(im,STAR,(187,53),.35,mid,light,2.5)
        etched(im,STAR,(70,183),.36,mid,light,2.5)
    elif k==4:
        etched(im,SPADE,(128,126),1.38,mid,light,3.6)
        etched(im,STAR,(128,114),.74,mid,light,3.2,True)
        etched(im,STAR,(194,63),.48,mid,light,2.6)
        etched(im,STAR,(67,179),.30,mid,light,2.4)
    elif k==5:
        for point,scale in [((128,128),1.45),((141,145),.86)]:
            m=pathmask(im,SLASH,point,scale)
            glow(im,m,"#8d9adf",8,.9);paint(im,m,"#dfe9ff",.98)
        etched(im,STAR,(172,74),.51,"#ca576f","#ffe1e6",2.6,True)
        etched(im,STAR,(82,165),.27,"#ca576f","#ffe1e6",2.2)
    else:
        etched(im,STAR,(128,128),1.25,mid,light,4,True)
        etched(im,STAR,(193,68),.39,mid,light,2.9)
        etched(im,STAR,(69,164),.45,mid,light,2.9)
    return im.resize((256,256),Image.Resampling.LANCZOS)
def spark():
    im=canvas(128,128);etched(im,STAR,(64,64),.92,"#c5b8e1","#ffffff",2.5,True)
    return im.resize((128,128),Image.Resampling.LANCZOS)
def ring():
    im=canvas(256,256)
    a=ellipse(im,(22,22,234,234));b=ellipse(im,(25,25,231,231));m=diff(a,b)
    glow(im,m,"#e3ceff",5,.8);paint(im,m,"#ffffff",.94)
    a=ellipse(im,(34,34,222,222));b=ellipse(im,(35.5,35.5,220.5,220.5));paint(im,diff(a,b),"#fff4d8",.62)
    for i in range(8):
        ang=i*math.pi/4;point=(128+105*math.cos(ang),128+105*math.sin(ang))
        stamp(im,DIAMOND,"#fff8e6",point,.12,.90)
    return im.resize((256,256),Image.Resampling.LANCZOS)
def trail():
    im=canvas(256,128)
    m=pathmask(im,"M 9 64 C 91 49 154 47 240 63 C 152 82 89 79 9 64 Z")
    glow(im,m,"#e2dcff",11,.7)
    gradient(im,m,[(0,"#7760b4"),(.45,"#c4b6ff"),(.93,"#ffffff"),(1,"#ffffff")],axis="x",alpha=.75)
    stamp(im,"M 35 64 C 115 59 188 59 242 64","#ffffff",(0,0),1,.86,2.5)
    return im.resize((256,128),Image.Resampling.LANCZOS)
def smoke():
    im=canvas(128,128); y,x=np.mgrid[0:128*S,0:128*S]; x=x/(128*S);y=y/(128*S)
    a=np.exp(-((x-.5)**2+(y-.5)**2)*17)
    a*=np.clip((.5-np.sqrt((x-.5)**2+(y-.5)**2))*8,0,1)
    m=Image.fromarray((a*200).astype("uint8"))
    paint(im,m,"#ffffff",.86)
    return im.resize((128,128),Image.Resampling.LANCZOS)
atlas=Image.new("RGBA",(2048,768))
for k in range(5):atlas.paste(baked_card(k),(k*256,0))
atlas.paste(baked_card(4,True),(1280,0));atlas.paste(knife(),(1536,0));atlas.paste(hat(),(0,192))
for k in range(6):atlas.paste(impact(k),(384+k*256,192))
atlas.paste(spark(),(384,448));atlas.paste(smoke(),(512,448));atlas.paste(ring(),(640,448));atlas.paste(trail(),(896,448))
OUT.parent.mkdir(parents=True,exist_ok=True);atlas.save(OUT,optimize=True)
print("BAKED",OUT,atlas.size)
