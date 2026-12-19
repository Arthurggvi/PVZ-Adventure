"""Nocturne / Midnight City authored districts, building families and route network.
Meters; route +X; Y up. All attached media surfaces use model-local geometry.
Run from project root: python tools/adventure/midnight_city/pipeline/build_metropolis.py
Then run bake_cinematic_transport.py in Blender.
"""
from pathlib import Path
import json, math
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from build_world3d_geometry import Mesh, OUT, STONE,GLASS,RIBBON,INDUSTRIAL,RESIDENTIAL,LANDMARK,TRIM,STRIP,BEACON,STEEL,VENT
from build_cinematic_city import ROOT, actual_bounds, CITY_Y, PERIOD, crown_plant, infrastructure

C=(.66,.61,.55,1); DARK=(.30,.34,.40,1); STEEL_C=(.45,.49,.54,1)
ROAD=20; MARK=21; RED=22; GOLD=23; GREEN=24
MODELS=[]
def finish(m,id):
    m.write(id);MODELS.append(id)
def tier(m,w,d,y,h,kind=GLASS,c=C,x=0,z=0,cut=1):
    m.tower(x,y,z,w,h,d,cut,kind,.43,c)
def band(m,w,d,y,h=.4,c=STEEL_C,x=0,z=0):
    m.box(x,y+h/2,z,w,h,d,TRIM,.3,c)
def col(m,x,z,y0,y1,w=1.4,d=1.6,c=C):
    m.box(x,(y0+y1)/2,z,w,y1-y0,d,STONE,.2,c)
def lamp(m,x,y,z,w,h=.1,d=.12,c=(1,.72,.34,1),kind=STRIP):
    m.box(x,y,z,w,h,d,kind,.3,c)
def ring(m,cx,cz,r,y,h,kind=GLASS,c=C,n=32,ry=None):
    ry=ry or r
    for i in range(n):
        a=2*math.pi*i/n;b=2*math.pi*(i+1)/n
        A=(cx+r*math.sin(a),cz+ry*math.cos(a));B=(cx+r*math.sin(b),cz+ry*math.cos(b))
        dx,dz=B[0]-A[0],B[1]-A[1];L=math.hypot(dx,dz);normal=(-dz/L,0,dx/L)
        m.face([(A[0],y,A[1]),(B[0],y,B[1]),(B[0],y+h,B[1]),(A[0],y+h,A[1])],normal,[(r*a,y),(r*b,y),(r*b,y+h),(r*a,y+h)],kind,.17,c)
        m.face([(cx,y+h,cz),(A[0],y+h,A[1]),(B[0],y+h,B[1])],(0,1,0),[(0,0),(1,0),(0,1)],TRIM,.2,c)
def deco():
    m=Mesh();tier(m,49,36,0,24,STONE,C,cut=2)
    tier(m,37,29,24,103,RIBBON,(.80,.68,.54,1),cut=3)
    tier(m,28,23,127,36,GLASS,(.68,.61,.50,1),cut=2)
    tier(m,17,15,163,23,STONE,C,cut=1.5);tier(m,9,8,186,13,TRIM,C,cut=1)
    m.cylinder(0,206,0,.35,14,STEEL,.2,STEEL_C,12);lamp(m,0,213,0,.4,.3,.4,kind=BEACON)
    for x in [-21,-14,-7,0,7,14,21]:
        col(m,x,18.4,0,24,1.8,2.0)
    for x in [-16,-10,-4,4,10,16]:
        col(m,x,15.1,24,127,.86,1.6)
        lamp(m,x,25,15.95,.22,.18,.18,(1,.72,.38,1),GOLD)
    for y,w,d in [(9,50,37),(23,50,37),(124,39,31),(160,30,24),(184,19,16)]:
        band(m,w,d,y,1.0,C)
    # monumental entrance arch, stepped pediment and deep canopy
    for x in [-9,9]:col(m,x,19.4,0,13,2.7,2.4)
    for i in range(12):
        a=math.pi*i/12;b=math.pi*(i+1)/12
        m.beam((9*math.cos(a),13+5*math.sin(a),19.4),(9*math.cos(b),13+5*math.sin(b),19.4),1.1,STONE,.2,C)
    m.box(0,5.0,19.2,14,8.8,.2,GLASS,.2,DARK)
    # Bronze-framed civic news frieze above the public entrance.
    m.box(0,24.4,19.95,30.8,10.5,1.08,TRIM,.4,(.55,.46,.34,1))
    for x in [-14.8,14.8]:
        m.box(x,24.4,20.50,.58,10.4,.65,STEEL,.3,(.59,.46,.32,1))
    lamp(m,0,18.9,20.58,30.0,.12,.10,(1,.66,.25,1),GOLD)
    finish(m,"metro_deco")
    screen_rect("metro_screen_civic",0,24.4,20.58,29.4,9.7)
def corporate():
    m=Mesh();tier(m,70,40,0,17,STONE,DARK,cut=2)
    for x in (-19,19):
        tier(m,26,34,17,170,GLASS,(.43,.50,.60,1),x=x,cut=2)
        for z in [-16.8,16.8]:
            for xx in [-11,0,11]:col(m,x+xx,z,17,187,.50,.72,STEEL_C)
    # void through the middle: only two structural sky lobbies connect the towers
    for y in [53,130,180]:
        m.box(0,y,0,43,7.0,28,GLASS,.4,(.50,.57,.64,1))
        for side in (-1,1):
            m.beam((-17,y-4,side*14),(17,y+4,side*14),.48,STEEL,.3,STEEL_C)
            lamp(m,0,y-3.5,side*14.2,38,.11,.13,(.65,.82,1,1))
    tier(m,19,22,187,22,RIBBON,DARK,x=-19,cut=2);tier(m,18,19,187,35,GLASS,DARK,x=19,cut=2)
    crown_plant(m,18,19,222,.34);finish(m,"metro_exchange")
def hotel():
    m=Mesh();ring(m,0,0,23,0,11,STONE,(.70,.58,.48,1),36,17)
    ring(m,0,-2,18,11,84,GLASS,(.68,.58,.48,1),40,14)
    for y in np.arange(14,95,4.2):
        ring(m,0,-2,19.25,float(y),.22,TRIM,C,40,15.2)
        ring(m,0,-2,19.35,float(y)+.22,.52,STEEL,(.45,.39,.34,1),40,15.3)
    ring(m,0,-2,13,95,12,GLASS,DARK,32,10)
    lamp(m,0,10.8,17.1,19,.14,.16,(1,.60,.26,1),GOLD)
    finish(m,"metro_hotel")
def oldtown():
    m=Mesh()
    for i,(x,h,d) in enumerate([(-15,14,19),(-4,19,22),(8,12,18),(18,16,20)]):
        w=9.6 if i!=3 else 8
        m.box(x,h/2,0,w,h,d,RESIDENTIAL,.13+i*.19,(.63,.42,.31,1))
        band(m,w+.6,d+.5,h-.5,.5,(.54,.46,.38,1),x)
        for y in range(4,h,4):
            m.box(x,y,d/2+.75,w*.7,.18,1.2,STEEL,.2,DARK)
            m.box(x,y+.7,d/2+1.3,w*.7,.65,.1,STEEL,.3,DARK)
            m.beam((x-w*.3,y,d/2+1.3),(x+w*.3,y+3.5,d/2+1.3),.13,STEEL,.3,STEEL_C)
        m.box(x,2.2,d/2+.18,w*.82,3.8,.30,GLASS,.5,(.62,.54,.44,1))
        m.box(x,4.05,d/2+.74,w*.9,.25,1.3,TRIM,.2,(.36,.29,.24,1))
        lamp(m,x,3.8,d/2+1.4,w*.7,.08,.08,(1,.59,.24,1),GOLD)
    finish(m,"metro_oldquarter")
def residential():
    m=Mesh();tier(m,48,25,0,8,STONE,(.63,.58,.52,1))
    for x,z,h in [(-13,-2,64),(13,1,88)]:
        tier(m,20,22,8,h,RESIDENTIAL,(.58,.61,.64,1),x=x,z=z,cut=.7)
        for y in np.arange(11,8+h,3.5):
            for dx in [-6,0,6]:
                m.box(x+dx,float(y),z+11.9,4.9,.20,2,STONE,.3,C)
                m.box(x+dx,float(y)+.6,z+12.8,4.8,.7,.08,STEEL,.4,DARK)
        for dx in [-7,7]:col(m,x+dx,z+11.2,8,8+h,.65,1)
    finish(m,"metro_housing")
def energy():
    m=Mesh();tier(m,51,37,0,19,VENT,(.62,.60,.56,1))
    for x,h,r in [(-15,56,6),(1,69,7),(17,43,5)]:
        ring(m,x,-3,r,19,h-19,VENT,(.46,.49,.50,1),20)
        for y in range(24,h,9):ring(m,x,-3,r+.34,y,.45,STEEL,STEEL_C,20)
        m.cylinder(x,h+6,-3,r*.55,12,STEEL,.3,STEEL_C,12)
        lamp(m,x,h+12,-3,.35,.3,.35,kind=BEACON)
        for y in [22,35]:m.beam((x,y,-3),(x, y,16),.68,STEEL,.3,STEEL_C)
    for x in [-21,-7,7,21]:
        col(m,x,19.5,0,19,1.8,1.8);lamp(m,x,9,20.4,.20,1.2,.12,(1,.34,.10,1),GOLD)
    finish(m,"metro_energy")
def station():
    m=Mesh();tier(m,61,29,0,10,STONE,C,cut=1)
    for x in [-27,-18,-9,0,9,18,27]:
        col(m,x,13.2,10,20,.62,.85,STEEL_C)
        col(m,x,-13.2,10,20,.62,.85,STEEL_C)
        # vaulted terminal roof, exposed truss with clear central opening
        for i in range(10):
            a=math.pi*i/10;b=math.pi*(i+1)/10
            m.beam((x,20+7*math.sin(a),14*math.cos(a)),(x,20+7*math.sin(b),14*math.cos(b)),.35,STEEL,.2,STEEL_C)
    for i in range(16):
        a=math.pi*i/16;b=math.pi*(i+1)/16
        ya,za=20+7*math.sin(a),14*math.cos(a);yb,zb=20+7*math.sin(b),14*math.cos(b)
        normal=(0,math.sin((a+b)/2),math.cos((a+b)/2))
        m.face([(-30,ya,za),(30,ya,za),(30,yb,zb),(-30,yb,zb)],normal,[(0,0),(60,0),(60,1),(0,1)],6,.2,(.54,.61,.65,1))
    for x in [-24,-12,0,12,24]:lamp(m,x,19.1,13.5,7,.10,.12,(1,.80,.54,1),GOLD)
    m.box(0,7,15.0,49,5,.20,GLASS,.31,(.62,.72,.79,1))
    # Recessed departure/news wall integrated into the terminal's front truss.
    m.box(0,17.4,14.75,28.5,12.2,1.10,TRIM,.4,STEEL_C)
    for x in [-14.5,14.5]:col(m,x,14.9,10,24,.66,1.5,STEEL_C)
    m.box(0,10.8,15.2,29.4,.40,1.50,STEEL,.2,STEEL_C)
    lamp(m,0,11.2,15.94,28.0,.08,.10,(.65,.88,1,1))
    m.box(-21.5,10.0,14.96,12.7,4.9,.90,TRIM,.4,STEEL_C)
    finish(m,"metro_station")
    screen_rect("metro_screen_station",0,17.4,15.36,27.5,11.5)
    screen_rect("metro_screen_station_sign",-21.5,10.0,15.5,12.0,4.3)
def media_curve():
    m=Mesh()
    # The LED cylinder is the building facade itself; a service ring and
    # recessed atrium support the 270-degree main entertainment surface.
    ring(m,0,0,21.4,0,12,STONE,(.50,.47,.43,1),36)
    ring(m,0,0,20,12,25,TRIM,(.36,.39,.43,1),48)
    ring(m,0,0,20.7,15.7,.6,STEEL,STEEL_C,48)
    ring(m,0,0,20.7,31.4,.5,STEEL,STEEL_C,48)
    ring(m,0,0,16.5,37,49,GLASS,(.60,.62,.66,1),36)
    for y in [44,62,79]:ring(m,0,0,17.2,y,.5,TRIM,C,36)
    tier(m,19,16,12,50,INDUSTRIAL,DARK,x=26,z=-6,cut=1)
    m.box(26,25,2.4,11.4,24.0,.75,STEEL,.2,STEEL_C)
    lamp(m,26,12.9,3.0,11,.12,.12,(.70,.42,1,1))
    finish(m,"metro_media_orbit")
    curved_screen("metro_screen_orbit",20.12,16.4,30.8,-.68,.68)
    screen_rect("metro_screen_orbit_side",26,25,2.86,10.8,23.1)
def curved_screen(id,r,y0,y1,a0,a1):
    m=Mesh();n=28
    for i in range(n):
        u=i/n;v=(i+1)/n;a=a0+(a1-a0)*u;b=a0+(a1-a0)*v
        p=(r*math.sin(a),r*math.cos(a));q=(r*math.sin(b),r*math.cos(b))
        normal=(math.sin((a+b)/2),0,math.cos((a+b)/2))
        m.face([(p[0],y0,p[1]),(q[0],y0,q[1]),(q[0],y1,q[1]),(p[0],y1,p[1])],normal,[(u,1),(v,1),(v,0),(u,0)],0,0)
    finish(m,id)
def screen_rect(id,x,y,z,w,h):
    m=Mesh();m.face([(x-w/2,y-h/2,z),(x+w/2,y-h/2,z),(x+w/2,y+h/2,z),(x-w/2,y+h/2,z)],(0,0,1),[(0,1),(1,1),(1,0),(0,0)],0,0);finish(m,id)
def media_stack():
    m=Mesh();tier(m,48,27,0,15,STONE,C,cut=1)
    tier(m,34,23,15,55,TRIM,DARK,cut=1.2)
    tier(m,22,21,70,68,GLASS,DARK,x=3,cut=2)
    for y,w,h,z in [(23,37,15.4,13.5),(40,26,16.5,12.2),(59,25,16,12.2)]:
        m.box(0,y,z,w+.8,h+.65,.75,STEEL,.2,STEEL_C)
        lamp(m,0,y-h/2-.38,z+.4,w,.08,.12,(1,.62,.25,1))
    for x in [-20,20]:col(m,x,14.4,0,15,1.6,1.7,C)
    finish(m,"metro_media_stack")
    screen_rect("metro_screen_stack",0,23,13.94,37,15.4)
    screen_rect("metro_screen_stack_upper",0,40,12.65,26,16.5)
    screen_rect("metro_screen_stack_crown",0,59,12.65,25,16.0)
def beacon():
    m=Mesh()
    tier(m,62,45,0,24,STONE,DARK,cut=5)
    # Sloped massing, asymmetric spire and concentrated illuminated slot.
    for w,d,y,h,x in [(54,39,24,112,0),(43,31,136,102,-5),(30,25,238,70,-8),(16,15,308,50,-10)]:
        tier(m,w,d,y,h,RIBBON,(.48,.48,.47,1),x=x,cut=3)
        lamp(m,x,y+h*.45,d/2+.08,.44,h*.85,.16,(1,.82,.40,1),19)
        band(m,w+.8,d+.8,y+h-.5,.6,DARK,x)
    m.cylinder(-10,374,0,.40,32,STEEL,.3,STEEL_C,12)
    lamp(m,-10,390,0,.5,.4,.5,kind=BEACON)
    finish(m,"metro_beacon")
def citadel():
    m=Mesh()
    tier(m,80,56,0,40,STONE,(.48,.45,.39,1),cut=3)
    # Monumental tripartite silhouette with a recessed central shaft.
    for x,h in [(-27,190),(0,320),(27,220)]:
        w=26 if x else 29
        tier(m,w,39,40,h,RIBBON,(.54,.51,.48,1),x=x,cut=2)
        for xx in [-w*.35,w*.35]:
            col(m,x+xx,20,40,40+h,1.1,2.0,(.62,.56,.49,1))
        tier(m,w*.68,26,40+h,27,GLASS,DARK,x=x,cut=2)
        lamp(m,x,40+h+27,0,.36,.4,.36,kind=BEACON)
    for y in [45,106,175]:
        band(m,79,45,y,1.6,(.52,.46,.39,1))
    lamp(m,0,61,20.6,1.3,70,.18,(1,.73,.25,1),19)
    finish(m,"metro_citadel")
def observatory():
    m=Mesh();ring(m,0,0,24,0,52,STONE,DARK,36)
    ring(m,0,0,15,52,188,GLASS,(.54,.57,.61,1),40)
    for y in [63,100,147,194,230]:ring(m,0,0,16.1,y,.65,TRIM,STEEL_C,40)
    ring(m,0,0,31,239,6,STEEL,STEEL_C,48,25)
    ring(m,0,0,28,245,12,GLASS,(.68,.70,.72,1),48,22)
    ring(m,0,0,20,257,6,STONE,C,40,17)
    m.cylinder(0,285,0,1.2,45,STEEL,.3,STEEL_C,16)
    lamp(m,0,308,0,.6,.6,.6,kind=BEACON)
    for x in [-19,19]:m.beam((x,245,0),(0,278,0),.55,STEEL,.3,STEEL_C)
    finish(m,"metro_observatory")
def power_spire():
    m=Mesh();tier(m,65,53,0,26,VENT,(.50,.48,.44,1),cut=3)
    for x,h,r in [(-18,214,9),(17,159,11)]:
        ring(m,x,-3,r,26,h-26,VENT,(.47,.46,.45,1),28)
        for y in range(35,h,24):
            ring(m,x,-3,r+.5,y,1.0,STEEL,STEEL_C,28)
        m.cylinder(x,h+15,-3,r*.46,30,STEEL,.3,STEEL_C,16)
        lamp(m,x,h+30,-3,.55,.6,.55,kind=BEACON)
    for y in [75,127]:
        m.box(0,y,-3,37,7,12,VENT,.2,DARK)
        lamp(m,0,y-3,3.1,35,.16,.14,(1,.28,.12,1),RED)
    tier(m,17,18,26,265,INDUSTRIAL,DARK,x=0,z=-13,cut=1.5)
    lamp(m,0,286,-13,.4,.5,.4,kind=BEACON)
    finish(m,"metro_power_spire")

def far_models():
    # Separate silhouettes with restrained metre-scale aperture densities.
    for i in range(6):
        m=Mesh(); w=[25,34,18,44,26,36][i];d=w*.76;h=[105,172,212,82,145,118][i]
        tier(m,w,d,0,h*.73,[GLASS,RIBBON,INDUSTRIAL,RESIDENTIAL,RIBBON,GLASS][i],(.53,.57,.63,1),cut=1.5)
        if i==1:
            tier(m,w*.7,d*.78,h*.73,h*.27,RIBBON,C,x=-4,cut=1);m.cylinder(-4,h+9,0,.2,18,STEEL,.3,STEEL_C,8)
        elif i==2:
            tier(m,w*.8,d*.74,h*.73,h*.27,GLASS,DARK,cut=2);lamp(m,0,h,0,.3,.35,.3,kind=BEACON)
        elif i==3:
            for x in (-11,11):tier(m,17,19,h*.73,h*.27,RESIDENTIAL,C,x=x,cut=.6)
        elif i==4:
            ring(m,0,0,w*.4,h*.73,h*.27,GLASS,DARK,18,d*.42)
        else:tier(m,w*.78,d*.8,h*.73,h*.27,GLASS,C,x=(i-2)*1.4,cut=2)
        finish(m,f"metro_far_{i}")
def roads():
    # Close crossings, sensors and shafts are owned by foreground_assets.py.
    # Raised parallel service expressway. Connected to the ground avenues
    # by continuous curved ramps, 24m repeating structural modules.
    m=Mesh();m.box(0,-.39,0,24,.76,7.3,STONE,.3,C)
    m.box(0,.015,0,24,.03,6.5,ROAD,.3,(.23,.24,.27,1))
    for z in [-3.52,3.52]:
        m.box(0,.44,z,24,.85,.30,STONE,.3,C)
        lamp(m,0,.83,z,23.8,.075,.10,(1,.68,.34,1))
    for x in [-8,0,8]:m.box(x,.043,0,3.6,.018,.10,MARK,.3,(.8,.78,.65,1))
    col(m,0,0,CITY_Y+5,-.77,1.6,2.0,C);m.box(0,CITY_Y+5+.18,0,3.2,.4,3.6,STONE,.3,C)
    finish(m,"metro_parallel_span")
    m=Mesh();pts=[]
    for i in range(31):
        t=i/30;a=t*math.pi/2
        pts.append(np.array([37*(1-math.cos(a)),CITY_Y+(-5-CITY_Y)*t,-80+80*math.sin(a)]))
    # Actual ribbon top and bottom surfaces, with independent rail meshes.
    def point(p,side,off,y):return tuple(p+side*off+np.array([0,y,0]))
    for i,(a,b) in enumerate(zip(pts,pts[1:])):
        def side_at(k):
            delta=pts[min(k+1,len(pts)-1)]-pts[max(0,k-1)]
            h=np.array([delta[0],0,delta[2]]);h/=np.linalg.norm(h)
            return np.array([-h[2],0,h[0]])
        sa=side_at(i);sb=side_at(i+1)
        A=point(a,sa,-3.25,0);B=point(a,sa,3.25,0);C0=point(b,sb,3.25,0);D=point(b,sb,-3.25,0)
        normal=np.cross(np.asarray(B)-np.asarray(A),np.asarray(D)-np.asarray(A));normal/=np.linalg.norm(normal)
        m.face([A,B,C0,D],tuple(normal),[(0,i),(6.5,i),(6.5,i+1),(0,i+1)],ROAD,.2,(.23,.24,.27,1))
        if i%2==0:
            m.face([point(a,sa,-.05,.021),point(a,sa,.05,.021),point(b,sb,.05,.021),point(b,sb,-.05,.021)],tuple(normal),[(0,i),(1,i),(1,i+1),(0,i+1)],MARK,.3,(.79,.76,.67,1))
        for off,sign in [(-3.25,-1),(3.25,1)]:
            A=point(a,sa,off,0);B=point(b,sb,off,0);C0=point(b,sb,off,-.55);D=point(a,sa,off,-.55)
            n=tuple((sa+sb)*.5*sign)
            m.face([A,B,C0,D],n,[(0,0),(1,0),(1,1),(0,1)],STONE,.3,C)
            m.beam(point(a,sa,off,.35),point(b,sb,off,.35),.36,STEEL,.3,STEEL_C,.36)
        if i%5==0 and a[1]>CITY_Y+.8:
            m.box(a[0],(a[1]+CITY_Y-.45)/2,a[2],1.35,a[1]-CITY_Y-.45,1.5,STONE,.3,C)
            m.box(a[0],CITY_Y+.18,a[2],2.4,.48,2.6,TRIM,.2,C)
    finish(m,"metro_ramp")
def make_ads():
    fonts=Path("C:/Windows/Fonts")
    def ft(size,bold=False):
        for f in (["bahnschrift.ttf","arialbd.ttf"] if bold else ["segoeui.ttf","arial.ttf"]):
            if (fonts/f).exists():return ImageFont.truetype(str(fonts/f),size)
        return ImageFont.load_default()
    specs=[("orbit","ORBIT","NIGHT SERVICE / 24H",(14,26,46),(71,202,227)),
           ("signal","NOCTURNE","CITY NETWORK   /   07",(44,18,25),(255,177,91)),
           ("transit","N LINE","CENTRAL / EAST TERMINAL",(12,33,34),(128,235,188)),
           ("lux","AUREL","HOTEL & OBSERVATORY",(38,20,40),(229,169,255))]
    for name,title,sub,bg,fg in specs:
        w,h=(512,1024) if name in ("orbit","lux") else (1024,512)
        im=Image.new("RGB",(w,h),bg);d=ImageDraw.Draw(im)
        for i in range(7):
            r=round(w*(.12+i*.084));cx=int(w*.79);cy=int(h*.33)
            d.ellipse((cx-r,cy-r,cx+r,cy+r),outline=tuple(int(bg[k]+(fg[k]-bg[k])*.26) for k in range(3)),width=3)
        d.rectangle((22,22,w-22,h-22),outline=fg,width=3)
        d.line((45,h*.72,w-45,h*.72),fill=fg,width=3)
        d.text((44,h*.12),title,font=ft(min(95,int(w*.155)),True),fill=fg)
        d.text((46,h*.76),sub,font=ft(max(19,int(w*.035))),fill=(235,229,212))
        d.text((46,h*.86),"MIDNIGHT CITY  /  2097",font=ft(max(17,int(w*.030))),fill=fg)
        im.save(OUT/f"metro_ad_{name}.webp",quality=94,method=4)
    banner=Image.new("RGB",(1024,144),(25,22,28));d=ImageDraw.Draw(banner)
    d.rectangle((0,0,315,144),fill=(118,24,26));d.text((28,29),"NNC  LIVE",font=ft(58,True),fill=(255,242,224))
    d.text((345,24),"METROPOLITAN NEWS",font=ft(40,True),fill=(237,226,208))
    d.text((347,78),"MIDNIGHT CITY  /  EXPRESSWAY WATCH",font=ft(25),fill=(218,171,117))
    banner.save(OUT/"metro_news_banner.webp",quality=96,method=4)
def layout():
    from urban_block_plan import build_models, create_plan
    build_models()
    create_plan()
if __name__=="__main__":
    for fn in (deco,corporate,hotel,oldtown,residential,energy,station,media_curve,media_stack,beacon,citadel,observatory,power_spire,far_models,roads,infrastructure,make_ads,layout):fn()
