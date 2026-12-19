"""Deterministic, orthographic/weak-perspective facade baker for Midnight City.
No painted light in base: base geometry, luminous surfaces and light diffusion
are exported separately. Coordinates are in strip-local world pixels.
Run from any directory: python tools/adventure/midnight_city/pipeline/bake_urban_canyon.py
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter
import math, random
import numpy as np

ROOT=Path(__file__).resolve().parents[4]
OUT=ROOT/"assets/adventure/midnight_city/urban"
OUT.mkdir(parents=True,exist_ok=True)
S=2
DISTRICTS=[(255,157,66),(116,237,166),(245,112,83),(133,173,255)]
def mul(c,k): return tuple(max(0,min(255,round(v*k))) for v in c)
def mix(a,b,t): return tuple(round(x*(1-t)+y*t) for x,y in zip(a,b))
def periodic_blur(im,rad):
    w,h=im.size
    # Wrap only horizontal space: no luminous seam at the road or sky.
    pad=int(rad*4)+4
    ext=Image.new("RGB",(w+2*pad,h))
    ext.paste(im.crop((w-pad,0,w,h)),(0,0))
    ext.paste(im,(pad,0))
    ext.paste(im.crop((0,0,pad,h)),(pad+w,0))
    return ext.filter(ImageFilter.GaussianBlur(rad)).crop((pad,0,pad+w,h))

class Strip:
    def __init__(self,w,h,seed):
        self.w,self.h=w,h
        self.r=random.Random(seed)
        self.base=Image.new("RGBA",(w*S,h*S))
        self.em=Image.new("RGB",(w*S,h*S))
        self.d=ImageDraw.Draw(self.base)
        self.e=ImageDraw.Draw(self.em)
        self.air=[]
    def poly(self,p,c,em=None):
        # Duplicate only wrap-crossing primitives. The seed and geometry are stable.
        mn,mx=min(x for x,y in p),max(x for x,y in p)
        for sh in (-self.w,0,self.w):
            if mx+sh<0 or mn+sh>=self.w: continue
            q=[(round((x+sh)*S),round(y*S)) for x,y in p]
            self.d.polygon(q,fill=(*c,255))
            self.e.polygon(q,fill=em or (0,0,0))
    def line(self,p,c,width=1,em=None):
        mn,mx=min(x for x,y in p),max(x for x,y in p)
        for sh in (-self.w,0,self.w):
            if mx+sh<0 or mn+sh>=self.w: continue
            q=[(round((x+sh)*S),round(y*S)) for x,y in p]
            self.d.line(q,fill=(*c,255),width=max(1,round(width*S)))
            self.e.line(q,fill=em or (0,0,0),width=max(1,round(width*S)))
    def box(self,x,y,w,h,c,em=None):
        self.poly([(x,y),(x+w,y),(x+w,y+h),(x,y+h)],c,em)
    def tower(self,x,foot,w,h,depth,theme,level,kind):
        r=self.r
        # Parallel street axis and shared depth direction. Front face is vertical;
        # return recedes to the right/up. All floors follow the same projected plane.
        side=depth*.58
        rise=depth*.24
        top=foot-h
        # Tapered towers have a recessed upper shaft, not a stretched photograph.
        shade=(39,32,37) if level==0 else ((25,26,33) if level==1 else (15,18,24))
        shade=mix(shade,theme,.018 if level else .035)
        face=mul(shade,r.uniform(.68,1.27))
        flank=mul(face,r.uniform(.43,.68))
        self.poly([(x+w,top),(x+w+side,top-rise),(x+w+side,foot-rise),(x+w,foot)],flank)
        self.poly([(x,top),(x+side,top-rise),(x+w+side,top-rise),(x+w,top)],mul(face,1.15))
        self.box(x,top,w,h,face)
        if level==2:
            for k in range(16):
                yy=top+h*k/16
                tone=mix(mul(face,.78+.28*k/15),theme,.012+.018*(k/15)**3)
                self.box(x+1,yy,w-2,h/16+1,tone)
        # Fine-grained cladding variation is geometry/reflectance only.
        bay=r.choice([9,11,13,16,21])*(1.0 if level>=1 else .62)
        if level==2 and kind==0: bay*=1.65
        if level==2 and kind==2: bay*=.72
        floor=r.choice([8,10,11,13])*(1.0 if level>=1 else .63)
        if level==2 and kind==0: floor*=1.75
        if level==2 and kind==3: floor*=1.35
        if kind==2: bay*=1.42
        if kind==3: floor*=1.27
        n=max(3,int((w-10)/bay)); bay=(w-10)/n
        m=max(3,int((h-12)/floor)); floor=(h-12)/m
        lit=r.uniform(.32,.58) if level<2 else r.uniform(.11,.32)
        if kind==1: lit=.64 if level==1 else .28
        if kind==3: lit=.22
        phase=r.random()
        for row in range(m):
            y=top+6+row*floor
            # Groups of occupied floors keep the city's lights from becoming noise.
            busy=lit*(.32+.68*math.sin(row*.37+phase*6.28)**2)
            if level==2 and kind==0 and row%5 in (1,2,3): busy*=.24
            if row%r.choice([13,17,19])==0: busy*=.22
            if kind in (0,2):
                self.box(x+1,y+floor*.77,w-2,max(.6,floor*.15),mul(face,.56))
            elif row%4==0:
                self.box(x+1,y+floor*.78,w-2,max(.6,floor*.19),mul(face,1.34))
            for col in range(n):
                xx=x+5+col*bay
                ww=bay*(.78 if kind==0 else (.35 if kind==2 else .55)); hh=floor*(.30 if kind==0 else (.65 if kind==2 else .45))
                occupied=r.random()<busy
                glass=mul(face,r.uniform(.28,.76))
                self.box(xx,y,ww,hh,glass)
                if occupied:
                    color=mix(theme,(255,221,175),r.uniform(.70,.97) if kind!=1 else r.uniform(.12,.58))
                    if r.random()<.10: color=mix((120,164,216),theme,.2)
                    strength=r.uniform(.35,.92) * (.86 if level==2 else 1.0)
                    self.box(xx+.35,y+.35,max(.4,ww-.7),max(.4,hh-.65),glass,mul(color,strength))
                    # Warm core and a dark jamb give the light a physical aperture.
                    if level>=1 and ww>5 and r.random()<.44:
                        self.box(xx+.5,y+.5,ww*.18,hh*.63,glass,mul(color,min(1,strength*1.30)))
                if level>=1 and kind==3 and row%2==0:
                    self.line([(xx-1,y+hh+1),(xx+ww+1,y+hh+1)],mul(face,1.45),.65)
            # Return wall windows obey its receding floor planes.
            ns=max(2,int(side/max(5,bay*.70)))
            for k in range(ns):
                a=(k+.15)/ns; b=(k+.76)/ns
                x1=x+w+side*a; x2=x+w+side*b
                y1=y-rise*a; y2=y-rise*b
                occupied=r.random()<busy*.78
                glass=mul(flank,.43)
                color=mul(mix(theme,(251,217,166),.72+r.random()*.23),r.uniform(.24,.68))
                self.poly([(x1,y1),(x2,y2),(x2,y2+floor*.46),(x1,y1+floor*.46)],glass,color if occupied else None)
        # Major frame ribs, shadow slots and maintenance floors read at game scale.
        for k in range(1,n):
            if (k%3==0 and kind!=1) or (k%5==0 and kind==1):
                xx=x+5+k*bay-1.5
                self.box(xx,top+2,max(1,bay*.10),h-2,mul(face,.62))
                if level>=1:self.line([(xx+1,top+2),(xx+1,foot)],mul(face,1.4),.55)
        self.box(x,top,2.0,h,mul(face,1.45))
        self.box(x+w-2.0,top,2.0,h,mul(face,.55))
        if level==2:
            # Distinct deep external structure: large dark panels and columns
            # break the micro-window rhythm and establish massive scale.
            if kind==0:
                for k in range(4):
                    xx=x+w*k/4
                    self.box(xx,top,w*.04,h,mul(face,1.30))
                    self.box(xx+w*.04,top,w*.022,h,mul(face,.42))
                for k in range(1,5):
                    yy=top+h*k/5
                    self.box(x,yy,w,5,mul(face,.50))
                    self.line([(x,yy),(x+w,yy)],mul(face,1.26),1.1)
            if kind==2:
                for k in range(3):
                    xx=x+w*(k+.45)/3
                    self.box(xx,top,w*.033,h,mul(face,1.38))
                    self.box(xx+w*.033,top,w*.026,h,mul(face,.30))
            if kind==3:
                for k in range(1,5):
                    yy=top+h*k/5
                    self.box(x-2,yy,w+4,5,mul(face,1.25))
                    self.box(x-2,yy+5,w+4,3,mul(face,.43))
        if kind==1:
            # Luminous service spine: a landmark, not a blanket neon overlay.
            xx=x+w*.52
            self.box(xx,top+3,max(2,w*.025),h-6,face,mul(theme,.98 if level==1 else .55))
            for yy in (top+22,top+h*.32,top+h*.64):
                self.box(x+2,yy,w-4,1.5,face,mul(theme,.88 if level==1 else .48))
            if level==1:
                self.air.append((xx,foot-h*.22,theme,110.0,210.0))
        if level>=1:
            # Mechanical plinth and shadowed access bays on street-facing assets.
            pl=48 if level==2 else 12
            self.box(x,foot-pl,w,pl,mul(face,.65))
            self.box(x,foot-pl,w,2,mul(face,1.38))
            for j in range(max(1,int(w/32))):
                xx=x+6+j*32
                if xx+16<x+w:
                    self.box(xx,foot-pl+5,16,pl-8,mul(face,.25))
                    if r.random()<.55:
                        self.box(xx+1,foot-pl+5,14,1.5,face,mul(theme,.76))
                        if level==2:
                            self.box(xx+1,foot-pl+8,3,pl-17,mul(face,.78),mul(mix(theme,(255,215,165),.75),.45))
                            self.box(xx+7,foot-12,8,3,mul(face,1.6))
            if level==2:
                self.box(x-4,foot-pl-4,w+8,4,mul(face,1.24))
                self.line([(x-4,foot-pl),(x+w+4,foot-pl)],mul(face,.46),1.3)
        if top>=2:
            for xx in (x+4,x+w-4):
                self.box(xx,top-4,2,3,(63,28,25),(255,35,19))
    def finish(self,name):
        size=(self.w,self.h)
        base=self.base.resize(size,Image.Resampling.LANCZOS)
        em=self.em.resize(size,Image.Resampling.LANCZOS)
        # Tiny texture grain only on opaque, non-luminous material, not on sky.
        a=np.array(base)
        rng=np.random.default_rng(1049)
        noise=rng.normal(0,1.35,a.shape[:2])[...,None]
        a[:,:,:3]=np.clip(a[:,:,:3].astype(np.float32)+noise,0,255).astype(np.uint8)
        base=Image.fromarray(a)
        # Explicit independent multiscale light diffusion, with wrapping seams.
        small=em.resize((self.w//4,self.h//4),Image.Resampling.BOX)
        narrow=periodic_blur(small,1.1)
        broad=periodic_blur(small,6.4)
        wide=periodic_blur(small,17)
        g=np.asarray(narrow,dtype=np.float32)*.70+np.asarray(broad,dtype=np.float32)*.68+np.asarray(wide,dtype=np.float32)*.45
        # A low-frequency scattering field exists behind the street layer.
        # Light sources are the exact service spines generated above.
        gx=np.arange(small.width,dtype=np.float32)*4
        gy=np.arange(small.height,dtype=np.float32)*4
        for x,y,c,rx,ry in self.air:
            dx=(gx-x+self.w/2)%self.w-self.w/2
            v=np.exp(-.5*(dx[None,:]/rx)**2-.5*((gy[:,None]-y)/ry)**2)
            g+=v[:,:,None]*np.asarray(c,dtype=np.float32)[None,None,:]*.88
        glow=Image.fromarray(np.clip(g,0,255).astype(np.uint8))
        base.save(OUT/f"{name}_base.webp",lossless=True,method=4)
        em.save(OUT/f"{name}_emission.webp",lossless=True,method=4)
        glow.save(OUT/f"{name}_glow.webp",lossless=True,method=4)
        print(name, size, flush=True)

def bake(name,w,h,level,seed):
    s=Strip(w,h,seed); r=s.r
    # 4 street districts; each has stable density, silhouette, palette and landmark.
    step=w/4
    for d,theme in enumerate(DISTRICTS):
        left=d*step
        x=left-18
        while x<left+step-12:
            if level==0:
                bw=r.uniform(42,104); ht=r.uniform(h*.34,h*.99); dep=r.uniform(11,30)
            elif level==1:
                bw=r.uniform(110,235); ht=r.uniform(h*.40,h*1.21); dep=r.uniform(32,88)
            else:
                bw=r.uniform(225,385); ht=r.uniform(h*.75,h*1.65); dep=r.uniform(55,130)
                if r.random()<.36: ht=r.uniform(h*.12,h*.30)
            foot=h-r.uniform(0,12) if level<2 else h-10
            kind=r.randrange(4)
            s.tower(x,foot,bw,ht,dep,theme,level,kind)
            x+=bw+dep*.58+r.uniform(7,25) if level!=2 else bw+dep*.58+r.uniform(105,220)
        # Tall, high-energy rear landmark is an actual layer object.
        if level==1:
            s.tower(left+step*.60,h-8,step*.19,h*1.10,45,theme,level,1)
    if level==2:
        # Street level is continuous; tower gaps expose the middle and distant layers.
        # Galleries are integrated into the street geometry; live surfaces
        # are mounted on the exact same route anchors at runtime.
        for x in (816,2864):
            s.box(x-20,h-285,360,275,(19,20,28))
            s.box(x-20,h-285,360,5,(45,42,47))
            s.box(x-20,h-12,360,2,(55,43,43))
            for j in range(5):
                s.box(x-12+j*65,h-43,47,27,(14,16,23))
                s.box(x-10+j*65,h-42,43,2,(33,28,30),(190,124,70))
        # Street lamps/entry bollards are placed at the exact route light anchors.
        # Their luminous surface and the light field share one source.
        for i,c in enumerate(DISTRICTS):
            x=i*w/4+w/8
            s.box(x-17,h-51,34,41,(21,22,28))
            s.box(x-18,h-53,36,4,(45,43,46),mul(c,.88))
            s.box(x-12,h-47,3,33,(38,38,43),mul(c,.76))
            s.box(x+9,h-47,3,33,(38,38,43),mul(c,.76))
        s.box(0,h-10,w,10,(34,32,39))
        s.line([(0,h-9),(w,h-9)],(73,58,56),1)
        s.line([(0,h-2),(w,h-2)],(13,15,22),2)
    s.finish(name)
    if level==2:
        # A shared, route-space light field. CPU actor shading and GPU asphalt/
        # vehicle shading sample identical values. Broad light sources are tied
        # to the corresponding district/visible facade, never a global tint.
        em=Image.open(OUT/f"{name}_emission.webp").convert("RGB")
        profile=em.crop((0,h-180,w,h)).resize((1024,1),Image.Resampling.BOX)
        a=np.asarray(profile,dtype=np.float32)[0]*1.9
        u=np.arange(1024,dtype=np.float32)*w/1024
        for i,c in enumerate(DISTRICTS):
            center=i*w/4+w/8
            delta=(u-center+w/2)%w-w/2
            a+=np.exp(-.5*(delta/155)**2)[:,None]*np.array(c)[None,:]*.77
        Image.fromarray(np.clip(a,0,255).astype(np.uint8)[None,:,:]).save(OUT/"street_light.webp",lossless=True)

def bake_near():
    s=Strip(4096,160,3974)
    for x,w,h in [(100,310,105),(1390,210,138),(2580,390,95),(3520,160,128)]:
        top=160-h
        # Roof/maintenance ledge, a recessed metal facade, ribs and fixtures.
        s.poly([(x,top+20),(x+40,top),(x+w+40,top),(x+w,top+20)],(48,43,44))
        s.poly([(x+w,top+20),(x+w+40,top),(x+w+40,160),(x+w,160)],(15,20,28))
        s.box(x,top+20,w,h,(25,27,34))
        s.box(x,top+20,w,5,(64,53,52))
        for j in range(0,w,20):
            s.box(x+j,top+31,12,h-31,(17,21,27))
            s.box(x+j,top+31,2,h-31,(55,51,53))
        for j in range(12,w-12,71):
            s.box(x+j,top+11,22,3,(63,48,41),(255,161,76))
        s.line([(x,top+25),(x+w,top+25)],(68,62,61),1)
    s.finish("near")

bake("far",2048,600,0,71109)
bake("middle",3072,680,1,29111)
bake("street",4096,760,2,81731)
bake_near()
