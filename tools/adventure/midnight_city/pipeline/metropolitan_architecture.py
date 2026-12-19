"""Midnight City: metropolitan architecture catalogue.

Metric meshes, genuine recesses and setbacks. Ground datum is local Y=0.
Facade materials are selected by semantic channel, not by whole-building tint.
"""
import math
import numpy as np
from build_world3d_geometry import Mesh, STONE, GLASS, RIBBON, INDUSTRIAL, RESIDENTIAL, LANDMARK, TRIM, STRIP, BEACON, STEEL, VENT
from build_cinematic_city import ROOT, CITY_Y
from build_metropolis import curved_screen, screen_rect

# Stable material semantics shared with the architecture shader.
LIMESTONE=29; LOBBY=34; SMOKED=35; SILVER=36; BRONZE=37; OFFICE=38; HOTEL=39; SPANDREL=40; WHITE_LED=41; RED_LED=42
PANE_OFFICE=44;PANE_HOTEL=45;PANE_ATRIUM=46;STONE_CUT=47;PANE_BACK=48;INTERIOR_LAMP=49
_DETAIL=False
SIL=(.64,.69,.74,1); DARK=(.24,.29,.36,1); ST=(.71,.67,.59,1); GOLD=(.68,.57,.40,1); BLUE=(.46,.59,.68,1); WHITE=(.81,.83,.81,1)
def box(m,x,y,z,w,h,d,k,c=SIL,seed=.17):
    m.box(x,y,z,w,h,d,k,seed,c)
def pane_face(m,center,n,u,w,h,kind,seed,c):
    p=np.asarray(center,float);u=np.asarray(u,float);v=np.array([0.,1.,0.])
    # winding is explicitly oriented toward the outside of the structure
    corners=[p-u*w*.5-v*h*.5,p+u*w*.5-v*h*.5,p+u*w*.5+v*h*.5,p-u*w*.5+v*h*.5]
    if np.dot(np.cross(u,v),n)<0:
        corners=corners[::-1]
        uv=[(0,1),(1,1),(1,0),(0,0)]
    else:uv=[(0,0),(1,0),(1,1),(0,1)]
    m.face([tuple(q) for q in corners],n,uv,kind,seed,c)

def facade_volume(m,x,z,y,w,d,h,k,c):
    # Modular real panel geometry: glass and framing share one authored
    # layout. Detailed podium floors contain actual slabs, pillars and
    # luminous interiors; upper towers use the existing metric far facade.
    lobby=k==LOBBY
    hotel=k==HOTEL
    stone=k==RIBBON
    floor=5.8 if lobby else 4.1 if hotel else 3.65
    span=min(h,max(floor,53.-y))
    if h<2.0 or span<2.0:
        m.tower(x,y,z,w,h,d,.65,k,.19,c)
        return
    floors=max(1,round(span/floor))
    floor=span/floors
    pane=PANE_ATRIUM if lobby else PANE_HOTEL if hotel else PANE_OFFICE
    # A real core and visible floor slabs. Interior volume is not a
    # sealed glass-colored cuboid. Lobby has open deep arcade bays.
    box(m,x,y+span*.5,z,w*.42,span,d*.43,SPANDREL,DARK)
    beam_kind=BRONZE if hotel or stone else SILVER
    beam_color=GOLD if hotel or stone else SIL
    frame_width=.45 if stone else .17
    for j in range(floors+1):
        fy=y+j*floor
        box(m,x,fy,z,w-.40,.32,d-.40,SPANDREL,DARK)
        if j<floors and (lobby or j<2):
            for side in (-1,1):
                box(m,x,fy+floor-.32,z+side*d*.25,w*.76,.09,.18,INTERIOR_LAMP,(.92,.80,.60,1))
                box(m,x+side*w*.29,fy+floor*.5,z,.45,floor-.32,.45,LIMESTONE,ST)
                if lobby:
                    box(m,x+side*w*.26,fy+.57,z+d*.20,2.5,1.05,.65,SPANDREL,(.28,.24,.19,1))
    for axis in (0,1):
        total=w if axis==0 else d
        bays=max(2,round(total/(4.5 if stone else 3.45 if lobby else 3.15)))
        step=total/bays
        for side in (-1,1):
            n=np.array([0.,0.,float(side)]) if axis==0 else np.array([float(side),0.,0.])
            u=np.array([1.,0.,0.]) if axis==0 else np.array([0.,0.,1.])
            origin=np.array([x,0,z])+n*((d if axis==0 else w)*.5-.20)
            for i in range(bays+1):
                center=origin+u*(-total*.5+i*step)
                cw=.72 if stone else .36 if i in (0,bays) else frame_width
                box(m,center[0],y+span*.5,center[2],cw if axis==0 else .54,span,.54 if axis==0 else cw,LIMESTONE if stone else beam_kind,ST if stone else beam_color)
            for j in range(floors):
                fy=y+(j+.5)*floor
                for i in range(bays):
                    xx=-total*.5+(i+.5)*step
                    seed=((i*73+j*53+axis*29+(side+1)*13)%997)/997.
                    c0=origin+u*xx
                    open_bay=lobby and axis==0 and side==1 and j==0 and i%3==1
                    # Deep reveals, continuous recess, module-locked pane UV.
                    if not open_bay:
                        center=c0-n*(.23 if stone else .04);center[1]=fy+.04
                        pane_face(m,center,n,u,step-(.86 if stone else .22),floor-.54,pane if k!=SMOKED else PANE_OFFICE,seed,c)
                    if lobby and open_bay:
                        back=c0-n*min(5.5,d*.18);back[1]=fy
                        box(m,back[0],back[1],back[2],step-.2 if axis==0 else .3,floor-.35,.3 if axis==0 else step-.2,LIMESTONE,ST)
                yy=fy-floor*.5+.24
                if axis==0:
                    box(m,x,yy,origin[2]+side*.045,w+.02,.46,.18,LIMESTONE if stone else SPANDREL,ST if stone else DARK)
                    if hotel and j%3==1:box(m,x,yy,origin[2]+side*.48,w,.15,.95,BRONZE,GOLD)
                else:
                    box(m,origin[0]+side*.045,yy,z,.18,.46,d+.02,LIMESTONE if stone else SPANDREL,ST if stone else DARK)
                    if hotel and j%3==1:box(m,origin[0]+side*.48,yy,z,.95,.15,d,BRONZE,GOLD)
                if j%4==0 and not stone:
                    yy=y+j*floor+.37
                    if axis==0:box(m,x,yy,origin[2]+side*.28,w,.16,.76,beam_kind,beam_color)
                    else:box(m,origin[0]+side*.28,yy,z,.76,.16,d,beam_kind,beam_color)
    if h>span+.01:
        m.tower(x,y+span,z,w,h-span,d,1.2,k,.19,c)
    else:
        box(m,x,y+h-.12,z,w,.24,d,SPANDREL,DARK)

def mass(m,x,z,y,w,d,h,k=OFFICE,c=BLUE,cut=1.5):
    if _DETAIL and k in (LOBBY,SMOKED,OFFICE,HOTEL,RIBBON) and y<51 and h>=2:
        facade_volume(m,x,z,y,w,d,h,k,c)
    else:m.tower(x,y,z,w,h,d,cut,k,.19,c)
def band(m,x,z,y,w,d,k=SPANDREL,c=DARK,h=.45):
    box(m,x,y,z,w,h,d,k,c)
def led(m,x,y,z,w,h=.12,c=(.72,.86,1.,1),kind=WHITE_LED):
    box(m,x,y,z,w,h,.14,kind,c)
def frame(m,x,y,z,w,h,depth=.35,k=SILVER,c=SIL):
    for dx in (-w/2,w/2):
        box(m,x+dx,y,z,.28,h+.30,depth,k,c)
    for dy in (-h/2,h/2):
        box(m,x,y+dy,z,w+.3,.27,depth,k,c)
def roof(m,x,z,y,w,d,c=SIL):
    band(m,x,z,y,w+.4,d+.4,SILVER,c,.45)
    mass(m,x-w*.12,z-d*.08,y+.28,w*.48,d*.54,4,SPANDREL,DARK,1)
    band(m,x-w*.12,z-d*.08,y+4.4,w*.49,d*.55,SILVER,c,.33)
    for dx in (-w*.32,w*.30):
        box(m,x+dx,y+.95,z+d*.16,2.4,1.9,1.8,VENT,DARK)
def mullions(m,x,z,y0,y1,w,d,spacing=3.4,k=SILVER,c=SIL,width=.17):
    if _DETAIL:
        y0=max(y0,53.)
        if y1<=y0:return
    for u in np.arange(-w/2+1.1,w/2,spacing):
        for side in (-1,1):
            box(m,x+float(u),(y0+y1)/2,z+side*(d/2+.12),width,y1-y0,.31,k,c)
    for u in np.arange(-d/2+1.1,d/2,spacing):
        for side in (-1,1):
            box(m,x+side*(w/2+.12),(y0+y1)/2,z+float(u),.31,y1-y0,width,k,c)
def crown(m,x,z,y,w,d,c=SIL):
    mass(m,x,z,y,w,d,8,SMOKED,BLUE,2)
    mullions(m,x,z,y,y+8,w,d,3.4,SILVER,c,.22)
    band(m,x,z,y+8,w+.45,d+.45,SILVER,c,.6)
    for side in (-1,1):
        led(m,x,y+7.6,z+side*(d/2+.29),w-.65,.16,(.77,.83,1,1))
def entrance(m,w,d,y0=0,kind=LIMESTONE,accent=SILVER,c=ST):
    # A multi-storey colonnade and glazed lobby, not a ground-level shop row.
    box(m,0,y0+1,0,w,2,d,kind,c)
    mass(m,0,-1,y0+2,w-2.4,d-3.4,13,LOBBY,BLUE,1.1)
    for x in np.arange(-w/2+3,w/2-1,7.6):
        box(m,float(x),y0+8.7,d/2-.25,1.0,13.5,1.05,accent,c)
        if not _DETAIL:box(m,float(x)+3.0,y0+8.2,d/2-1.8,4.8,10.5,.28,LOBBY,BLUE)
        frame(m,float(x)+3.,y0+8.2,d/2-1.55,4.8,10.5,.32,accent,c)
    band(m,0,0,y0+15.0,w+.4,d+.4,kind,c,.75)
    # projecting elegant thin canopy, lit lower edge.
    box(m,0,y0+7.0,d/2+1.15,w*.82,.42,2.65,accent,c)
    led(m,0,y0+6.72,d/2+2.38,w*.80,.14,(1.,.81,.55,1))
    for x in (-w*.27,w*.27):
        box(m,x,y0+3.7,d/2-.8,3.9,4.0,.25,SMOKED,BLUE)
        frame(m,x,y0+3.7,d/2-.59,3.9,4.0,.31,accent,c)
def facade_lantern(m,w,z,y,kind,style):
    if style=="office":
        for side in (-1,1):
            box(m,side*w*.39,y,z,.8,12,.6,SILVER,SIL)
            led(m,side*w*.39,y,z+.39,.20,10.8,(.76,.90,1,1))
    elif style=="deco":
        for side in (-1,1):
            box(m,side*w*.31,y,z,1.5,13,.70,BRONZE,GOLD)
            led(m,side*w*.31,y,z+.42,.56,11.5,(1.,.77,.32,1),33)
        led(m,0,y-7,z+.45,w*.72,.25,(1.,.72,.27,1),33)
    elif style=="hotel":
        for yy in (y-6,y,y+6):
            box(m,0,yy,z,w*.83,.48,.92,BRONZE,GOLD)
            led(m,0,yy-.10,z+.51,w*.79,.14,(1.,.85,.56,1))
    elif style=="civic":
        for side in (-1,1):
            m.beam((side*w*.44,y-9,z),(side*w*.20,y+9,z),.46,STEEL,.2,SIL)
            m.beam((side*w*.44,y-9,z+.36),(side*w*.20,y+9,z+.36),.11,41,.2,(.62,.82,1,1))
        led(m,0,y-9,z+.42,w*.68,.21,(.76,.89,1,1))
    elif style=="arcade":
        for yy in (y-7,y+7):
            box(m,0,yy,z,w*.83,.50,1.1,SILVER,SIL)
            led(m,0,yy,z+.62,w*.80,.24,(.66,.93,1,1))
    elif style=="media":
        for side in (-1,1):
            box(m,side*w*.45,y,z,.6,25,.75,SILVER,SIL)
            led(m,side*w*.45,y,z+.44,.18,24,(.90,.80,1,1))
def office_tower():
    m=Mesh();w=52;d=51
    entrance(m,w,d,kind=LIMESTONE,c=ST)
    mass(m,0,-1,15.4,49,44,14,SMOKED,BLUE,2.4)
    mullions(m,0,-1,15.4,29.4,49,44,4.2,SILVER,SIL,.24)
    band(m,0,-1,29.7,50,45,SILVER,SIL,.75)
    # Asymmetric stepped glass volume, mechanical belts and a sculpted crown.
    for y,h,tw,td,x,z in [(30,71,36,34,-3,-5),(101,41,30,31,-6,-6)]:
        mass(m,x,z,y,tw,td,h,OFFICE,BLUE,2.5)
        mullions(m,x,z,y,y+h,tw,td,3.15,SILVER,SIL,.13)
        for yy in np.arange(y+15,y+h,18):
            band(m,x,z,float(yy),tw+.38,td+.38,SPANDREL,DARK,.65)
        band(m,x,z,y+h,tw+.6,td+.6,SILVER,SIL,.5)
    crown(m,-6,-6,142,30,31)
    roof(m,-6,-6,150,29,30)
    facade_lantern(m,49,22,23,41,"office")
    m.write("metro_premium_office")
def deco_tower():
    m=Mesh();w=52;d=51
    entrance(m,w,d,kind=LIMESTONE,accent=BRONZE,c=ST)
    mass(m,0,-1,15.5,47,44,17,LIMESTONE,ST,2.3)
    for x in np.arange(-20,21,6.5):
        box(m,float(x),23,21.4,1.05,16,1.0,LIMESTONE,ST)
        box(m,float(x)+2.5,23,20.8,3.6,13,.25,SMOKED,BLUE)
    # Art-deco verticals: load-bearing limestone piers frame recessed windows.
    for x,z,y,h,tw,td in [(0,-4,33,84,38,35),(-2,-4,117,31,28,28)]:
        mass(m,x,z,y,tw,td,h,RIBBON,(.63,.59,.51,1),2.2)
        for dx in np.arange(-tw/2+2,tw/2,5.0):
            for side in (-1,1):
                box(m,x+float(dx),y+h/2,z+side*(td/2+.30),.80,h,.9,LIMESTONE,ST)
        for yy in (y+1,y+h-1):
            band(m,x,z,yy,tw+.8,td+.8,BRONZE,GOLD,.65)
        for side in (-1,1):
            led(m,x,y+h-2,z+side*(td/2+.65),tw-1,.17,(1,.76,.42,1))
    mass(m,-2,-4,148,19,21,17,LIMESTONE,ST,1.6)
    band(m,-2,-4,165,20,22,BRONZE,GOLD,.8)
    m.cylinder(-2,171,-4,.18,12,STEEL,.2,SIL,12)
    box(m,-2,177,-4,.4,.35,.4,BEACON,(1,.1,.02,1))
    facade_lantern(m,47,21.9,24,41,"deco")
    m.write("metro_premium_deco")
def hotel():
    m=Mesh();w=51;d=48
    entrance(m,w,d,kind=LIMESTONE,accent=BRONZE,c=ST)
    mass(m,0,-2,15.5,46,40,11,LOBBY,BLUE,2.2)
    # Sculpted hotel slab; floor terraces alternate, upper volume steps back.
    for x,z,y,h,tw,td in [(0,-5,27,75,39,32),(4,-5,102,42,28,29)]:
        mass(m,x,z,y,tw,td,h,HOTEL,(.59,.61,.62,1),2.7)
        for yy in np.arange(y+4,y+h,4.1):
            band(m,x,z,float(yy),tw+.7,td+.7,BRONZE,GOLD,.20)
        for dx in (-tw*.37,tw*.37):
            box(m,x+dx,y+h/2,z+td/2+.38,.40,h,.6,SILVER,SIL)
        for yy in np.arange(y+12,y+h,16.4):
            band(m,x,z,float(yy),tw+2.0,td+1.6,LIMESTONE,ST,.42)
    crown(m,4,-5,144,28,29,GOLD)
    roof(m,4,-5,152,27,28)
    facade_lantern(m,46,18.6,22,41,"hotel")
    m.write("metro_premium_hotel")
def civic():
    m=Mesh();w=52;d=50
    entrance(m,w,d,kind=LIMESTONE,accent=SILVER,c=WHITE)
    # Glazed multi-storey atrium with visible diagrid and two adjoining wings.
    mass(m,0,-2,15.5,49,43,25,LOBBY,BLUE,2.2)
    for x in np.arange(-21,22,8):
        m.beam((float(x),16,19.7),(float(x)+4,39,19.7),.32,STEEL,.2,SIL)
        m.beam((float(x),39,19.7),(float(x)+4,16,19.7),.32,STEEL,.2,SIL)
    band(m,0,-2,40.9,50,44,SILVER,SIL,.65)
    for x,z,y,h,tw,td in [(-13,-5,41,96,22,33),(13,-6,41,122,21,31)]:
        mass(m,x,z,y,tw,td,h,OFFICE,BLUE,2)
        mullions(m,x,z,y,y+h,tw,td,3.3,SILVER,SIL,.18)
        for yy in np.arange(y+17,y+h,21):
            band(m,x,z,float(yy),tw+.8,td+.8,SILVER,SIL,.36)
        crown(m,x,z,y+h,tw,td)
    for yy in (70,118):
        box(m,0,yy,-5,28,5.6,12,LOBBY,BLUE)
        band(m,0,-5,yy-3,28.3,12.3,SILVER,SIL,.65)
    facade_lantern(m,49,20,28,41,"civic")
    m.write("metro_premium_civic")
def media_tower():
    # A media building with actual continuous corner display and two
    # distinct screen faces, placed at expressway-eye height.
    m=Mesh();w=53;d=47
    entrance(m,w,d,kind=LIMESTONE,accent=SILVER,c=ST)
    mass(m,0,-2,15.5,49,34,37,SMOKED,BLUE,2)
    # Sculpted bowed screen structure. Main screen sits on physical support.
    r=26.;a0=-.77;a1=.77;center_z=-2.
    for i in range(48):
        a=a0+(a1-a0)*i/48;b=a0+(a1-a0)*(i+1)/48
        p=(r*math.sin(a),center_z+r*math.cos(a));q=(r*math.sin(b),center_z+r*math.cos(b))
        n=(math.sin((a+b)/2),0,math.cos((a+b)/2))
        m.face([(p[0],23,p[1]),(q[0],23,q[1]),(q[0],40,q[1]),(p[0],40,p[1])],n,[(0,0),(1,0),(1,1),(0,1)],SPANDREL,.2,DARK)
        for yy in (22.7,40.3):
            m.beam((p[0],yy,p[1]),(q[0],yy,q[1]),.48,STEEL,.2,SIL)
    for yy,wid,h,zz in [(46,37,9.5,20.0),(59,29,10.0,18.0)]:
        box(m,0,yy,zz,wid+.7,h+.7,.8,SILVER,SIL)
        led(m,0,yy-h/2-.5,zz+.5,wid,.15,(.8,.92,1,1))
    mass(m,0,-3,52.9,35,37,91,OFFICE,BLUE,2.7)
    mullions(m,0,-3,62,143.9,35,37,3.1,SILVER,SIL,.17)
    for yy in (73,101,131):
        band(m,0,-3,yy,35.6,37.6,SPANDREL,DARK,.65)
    crown(m,0,-3,144,35,37)
    roof(m,0,-3,152,34,36)
    facade_lantern(m,49,22.0,29,41,"media")
    for side in (-1,1):
        m.beam((side*22.2,9,22.5),(side*18.8,16.4,24.7),.55,STEEL,.2,SIL)
        box(m,side*22.6,30,22.0,1.8,31,1.5,SPANDREL,DARK)
    box(m,0,15.5,23.1,46.8,.64,3.8,SILVER,SIL)
    led(m,0,15.18,25.06,45.8,.15,(.75,.84,1.,1))
    for side in (-1,1):
        # Narrow vertical accent signs flank the curved LED, independent
        # from the live signal. Mounting arms join real tower columns.
        box(m,side*22.4,34,24.2,2.0,17.5,1.15,SPANDREL,DARK)
        box(m,side*22.4,34,24.86,.16,16.4,.18,41,(.52,.76,1.,1))
        for yy in (27.,33.,39.):
            box(m,side*22.4,yy,24.87,1.46,.28,.20,41,(1.,.52,.29,1))
        m.beam((side*22.4,24,24.1),(side*18.6,24,19.4),.35,STEEL,.2,SIL)
    m.write("metro_premium_media")
    # The curved panel helper uses an origin of z=0; author this one directly
    # so the panel geometry matches its backing surface exactly.
    p=Mesh();rr=r+.12
    for i in range(48):
        u=i/48;v=(i+1)/48;a=a0+(a1-a0)*u;b=a0+(a1-a0)*v
        A=(rr*math.sin(a),center_z+rr*math.cos(a));B=(rr*math.sin(b),center_z+rr*math.cos(b))
        n=(math.sin((a+b)/2),0,math.cos((a+b)/2))
        p.face([(A[0],23.2,A[1]),(B[0],23.2,B[1]),(B[0],39.8,B[1]),(A[0],39.8,A[1])],n,[(u,1),(v,1),(v,0),(u,0)],0,0)
    p.write("metro_premium_media_curve")
    screen_rect("metro_premium_media_strip",0,46,20.46,37,9.5)
    screen_rect("metro_premium_media_top",0,59,18.46,29,10.0)
def metro_arcade():
    # Broad high-grade transit/commercial complex, not a low station shed.
    m=Mesh();w=62;d=52
    entrance(m,w,d,kind=LIMESTONE,accent=SILVER,c=WHITE)
    mass(m,0,-3,15.5,60,44,26,LOBBY,BLUE,3)
    for x in np.arange(-26,27,6.6):
        box(m,float(x),28,19.4,.40,25,.72,SILVER,SIL)
    band(m,0,-3,42,61,45,SILVER,SIL,.6)
    for x,z,y,h,tw,td in [(-15,-7,43,88,25,33),(15,-8,43,119,25,34)]:
        mass(m,x,z,y,tw,td,h,OFFICE,BLUE,1.8)
        mullions(m,x,z,y,y+h,tw,td,3.4,SILVER,SIL,.17)
        crown(m,x,z,y+h,tw,td)
    # Transit signage integrated as a long fascia.
    # Live transit screen on the upper glazed concourse, above road eye.
    # The 43m tower bases support the crossbeam and two side buttresses.
    box(m,0,50.8,18.8,43.2,17.1,2.3,SPANDREL,DARK)
    for x in (-20.0,20.0):
        box(m,x,46.8,15.6,2.1,24.4,6.4,SILVER,SIL)
        m.beam((x,38.5,21.0),(x,54.5,15.8),.65,STEEL,.2,SIL)
    led(m,0,42.1,20.1,42.0,.24,(.75,.89,1.,1))
    led(m,0,59.3,20.1,42.0,.24,(.75,.89,1.,1))
    screen_rect("metro_premium_arcade_panel",0,50.8,20.03,42,16.0)
    facade_lantern(m,60,20.9,29,41,"arcade")
    m.write("metro_premium_arcade")
def slender():
    m=Mesh();w=29.;d=42.
    entrance(m,w,d,kind=LIMESTONE,accent=SILVER,c=ST)
    # The narrow shaft opens the rear skyline through the front-row gaps.
    # A split diagonal crown and a dark base frame the signal district.
    mass(m,0,-2,15.5,26,38,30,LOBBY,BLUE,1.2)
    for xx in (-11.4,11.4):
        box(m,xx,29,16.4,.85,27,1.6,SPANDREL,DARK)
    mass(m,-3,-5,46,21,32,103,OFFICE,BLUE,2.1)
    mass(m,6,-6,46,14,28,79,SMOKED,BLUE,1.4)
    for yy in (46,74,105,126,150):
        band(m,-3,-5,yy,22,32.5,SILVER,SIL,.40)
    for xx in (-10.6,5.2):
        box(m,xx,97,11.4,.75,101,.85,SPANDREL,DARK)
    crown(m,-3,-5,149,21,32)
    roof(m,-3,-5,157,20,30)
    m.write("metro_premium_slender")

def financial_promenade():
    # A specifically designed sculptural finance frontage: strong solid
    # fins, an illuminated sunken colonnade and large dark glass volumes.
    m=Mesh();w=40;d=42
    box(m,0,1,0,w,2,d,LIMESTONE,ST)
    mass(m,0,-3,2,w-6,d-7,22,LOBBY,(.55,.47,.34,1),2)
    for side in (-1,1):
        for j in range(3):
            xx=side*(6+j*5)
            box(m,xx,14,19.2,1.8,26,3.2,LIMESTONE,ST)
            box(m,xx,26.7,19.2,2.5,1.6,3.8,BRONZE,GOLD)
        box(m,side*17.4,65,14.5,2.8,104,5.4,LIMESTONE,ST)
        led(m,side*17.4,66,17.3,.22,97,(1.,.73,.30,1),33)
    band(m,0,-2,24,w,d,BRONZE,GOLD,1.3)
    # Thin horizontal steps and deeply recessed bronze window reveals.
    mass(m,0,-4,25,33,32,95,RIBBON,(.60,.49,.36,1),2.4)
    for y in (42,76,112):
        band(m,0,-4,y,35,34,LIMESTONE,ST,.95)
    mass(m,0,-5,121,24,26,35,SMOKED,BLUE,2)
    band(m,0,-5,156,26,28,BRONZE,GOLD,.65)
    roof(m,0,-5,156,25,27,GOLD)
    m.write("metro_premium_promenade")

def landmark_gold():
    m=Mesh();w=138;d=96
    mass(m,0,-1,0,w,d,29,LIMESTONE,ST,5)
    mass(m,0,-4,29,126,87,35,LOBBY,BLUE,4)
    for x in np.arange(-53,54,10.5):
        box(m,float(x),32,40.2,2.0,58,2.2,BRONZE,GOLD)
    # Deeply recessed center, stepped shoulders and a single luminous shaft.
    for x,z,y,h,tw,td in [(-43,-5,64,222,34,64),(43,-5,64,222,34,64),(0,-8,64,350,70,71),(0,-8,414,63,50,55)]:
        mass(m,x,z,y,tw,td,h,SMOKED,(.35,.39,.43,1),3.8)
        for dx in (-tw*.43,tw*.43):
            box(m,x+dx,y+h/2,z+td/2+.3,1.35,h,1.4,BRONZE,GOLD)
        band(m,x,z,y+h,tw+1.0,td+1.0,BRONZE,GOLD,1.0)
        for yy in np.arange(y+24,y+h-5,27):
            for side in (-1,1):
                led(m,x,float(yy),z+side*(td/2+.28),tw-2,.55,(1,.72,.28,1),33)
    for y,h,zz in [(239,350,28),(445.5,63,20)]:
        box(m,0,y,zz,3.2,h,.42,33,(1,.78,.29,1))
    mass(m,0,-8,477,32,37,24,BRONZE,GOLD,2)
    box(m,0,503,-8,2.0,4.0,2,BEACON,(1,.08,.025,1))
    for x in (-36,-18,0,18,36):
        box(m,x,53,39.9,1.6,22,.40,33,(1.,.77,.28,1))
    led(m,0,40,40.0,95,.70,(1.,.79,.35,1),33)
    led(m,0,64,31.6,67,.50,(1.,.78,.32,1),33)
    # Deep civic arch in front of a recessed luminous chamber. The tall
    # dark pilasters provide a scale reference even with the crown cropped.
    for xx in (-52,-27,27,52):
        box(m,xx,50,45.0,5.0,74,6.0,LIMESTONE,(.53,.44,.30,1))
        box(m,xx,87.8,45.0,6.6,2.1,7.5,BRONZE,GOLD)
    box(m,0,89,45.5,117,6.2,9.5,SPANDREL,DARK)
    led(m,0,86.0,50.0,109,.35,(1.,.79,.36,1),33)
    # Luminous vertical aperture at the visible middle elevation, recessed
    # between the bronze structural piers. It reads as a huge building void
    # rather than a featureless gold rectangle.
    for side in (-1,1):
        box(m,side*30.5,176,30.4,3.5,143,7.1,LIMESTONE,(.42,.36,.29,1))
        led(m,side*27.6,176,34.1,.32,141,(1.,.76,.25,1),33)
    for yy in (131,164,196,229):
        box(m,0,yy,29.8,57,.9,4.0,BRONZE,GOLD)
        led(m,0,yy+.46,31.9,54,.24,(1.,.78,.28,1),33)
    m.write("metro_mega_gold")
def landmark_signal():
    m=Mesh();w=138;d=96
    mass(m,0,0,0,w,d,28,SPANDREL,DARK,6)
    mass(m,0,-5,28,120,78,32,LOBBY,BLUE,4)
    # Distinct angular central tower and secondary volumes, warm green light
    # only on the actual facade. Non-luminous fins cut the light into strips.
    for x,z,y,h,tw,td in [(-43,-7,60,245,37,61),(38,-8,60,287,49,62),(-8,-13,60,430,72,70)]:
        mass(m,x,z,y,tw,td,h,32,(.35,.54,.39,1),3.6)
        for dx in (-tw*.38,tw*.38):
            box(m,x+dx,y+h/2,z+td/2+.32,1.4,h,1.2,SPANDREL,DARK)
        for yy in np.arange(y+35,y+h-10,58):
            band(m,x,z,float(yy),tw+1.2,td+1.2,SPANDREL,DARK,2.3)
        crown(m,x,z,y+h,tw,td)
    for x in (-46,-24,24,46):
        led(m,x,48,34.4,.52,30,(.56,.96,.45,1))
    led(m,0,60,34.4,105,.35,(.55,.90,.38,1))
    for xx in (-57,-34,34,57):
        box(m,xx,88,43,3.9,142,5.8,SPANDREL,(.18,.23,.24,1))
        led(m,xx,89,46.0,.26,125,(.44,.87,.42,1))
    band(m,0,-2,52,132,95,SPANDREL,DARK,2.4)
    for y in (118,203,296):
        band(m,-8,-13,y,73,72,SPANDREL,DARK,3.0)
        for side in (-1,1):
            box(m,-8+side*33,y+19,24,1.7,36,1.2,SILVER,(.43,.52,.51,1))
    m.write("metro_mega_signal")
def landmark_civic():
    m=Mesh();w=136;d=94
    mass(m,0,0,0,w,d,38,LIMESTONE,ST,5)
    mass(m,0,-3,38,124,80,28,LOBBY,BLUE,4)
    for x,z,y,h,tw,td in [(-38,-4,66,292,40,64),(39,-6,66,330,39,66),(0,-8,66,404,58,65)]:
        mass(m,x,z,y,tw,td,h,OFFICE,(.41,.52,.62,1),3.2)
        for dx in (-tw*.4,tw*.4):
            box(m,x+dx,y+h/2,z+td/2+.25,1.7,h,1.3,LIMESTONE,ST)
        for yy in np.arange(y+25,y+h,43):
            band(m,x,z,float(yy),tw+1,td+1,SILVER,SIL,1.1)
        crown(m,x,z,y+h,tw,td)
    for yy in (144,264,330):
        box(m,0,yy,-4,94,9,24,SMOKED,BLUE)
        band(m,0,-4,yy-5,94.5,24.5,SILVER,SIL,1.0)
    m.write("metro_mega_civic")
def landmark_energy():
    m=Mesh();w=135;d=93
    mass(m,0,0,0,w,d,40,SPANDREL,DARK,5)
    mass(m,0,-3,40,118,81,35,SMOKED,BLUE,4)
    for x,z,y,h,tw,td in [(-36,-8,75,300,40,61),(36,-8,75,335,40,61),(0,-16,75,407,35,50)]:
        mass(m,x,z,y,tw,td,h,SPANDREL,DARK,3)
        for dx in (-tw*.38,tw*.38):
            box(m,x+dx,y+h/2,z+td/2+.4,1.1,h,1.2,SILVER,SIL)
        for yy in np.arange(y+30,y+h-15,46):
            band(m,x,z,float(yy),tw+.7,td+.7,BRONZE,GOLD,1.6)
            led(m,x,float(yy)+.9,z+td/2+.8,tw-2,.40,(1,.35,.12,1),RED_LED)
        crown(m,x,z,y+h,tw,td)
    m.write("metro_mega_energy")
def skyline():
    # Different architectural silhouettes, varying number/shape of buildings,
    # not three copies of the same tower. The footprint is fixed per family.
    families=[
      [(-30,-4,31,39,184,OFFICE),(21,-6,50,48,261,RIBBON)],
      [(0,-4,75,49,308,SMOKED)],
      [(-38,0,25,38,180,HOTEL),(0,-8,32,50,265,OFFICE),(36,4,24,40,154,RIBBON)],
      [(-19,-3,56,52,284,RIBBON),(31,5,30,39,165,OFFICE)],
      [(-33,0,26,42,226,OFFICE),(12,-5,59,50,174,HOTEL)],
      [(0,-4,82,54,244,OFFICE)],
      [(-29,-8,35,43,300,SMOKED),(23,1,44,45,219,RIBBON)],
      [(-32,1,29,42,159,HOTEL),(7,-8,37,49,283,OFFICE),(39,5,20,36,210,SMOKED)],
      [(-25,-3,48,49,227,RIBBON),(29,-5,37,44,303,OFFICE)],
      [(0,-6,67,49,326,OFFICE)],
      [(-32,-7,30,42,265,RIBBON),(16,3,55,43,201,SMOKED)],
      [(-34,1,26,41,165,HOTEL),(4,-8,41,48,239,RIBBON),(39,2,20,42,197,OFFICE)]]
    for i,parts in enumerate(families):
        m=Mesh()
        mass(m,0,0,0,104,68,12,SPANDREL,DARK,1.5)
        for j,(x,z,w,d,h,k) in enumerate(parts):
            # A real silhouette and stepped crown at far distances. Use
            # simple facade shader detail; no expensive near mullion geometry.
            mass(m,x,z,12,w,d,h-12,k,BLUE,1.7+(i%3))
            if i%3==0:
                mass(m,x-1,z,h,w*.70,d*.75,15,SMOKED,BLUE,1.5)
                mass(m,x-2,z,h+15,w*.48,d*.55,11,SPANDREL,DARK,1)
                top=h+26
            elif i%3==1:
                mass(m,x,z,h,w*.86,d*.83,9,SPANDREL,DARK,1)
                top=h+9
            else:
                band(m,x,z,h,w+.5,d+.5,SILVER,SIL,.6)
                top=h
            for y in (h*.47,h*.76):
                band(m,x,z,y,w+.4,d+.4,SPANDREL,DARK,1.0)
            box(m,x,top+.25,z,.45,.5,.45,BEACON,(1,.1,.03,1))
        m.write(f"metro_skyline_{i:02}")
def near_structures():
    # Real roadside architectural fragments. Ground footings, different
    # silhouettes and short physical occlusion at expressway speed.
    for name,kind,c,w,h in [
        ("metro_near_glass",SMOKED,BLUE,4.6,46.0),
        ("metro_near_brass",BRONZE,GOLD,3.5,41.0),
        ("metro_near_portal",SPANDREL,DARK,5.1,38.0)]:
        m=Mesh()
        mass(m,0,0,CITY_Y,w,3.8,6,LIMESTONE,ST,.4)
        if kind==SPANDREL:
            for x in (-1.7,1.7):
                box(m,x,CITY_Y+(h+6)/2,0,.75,h-6,2.9,SILVER,SIL)
                led(m,x,12,1.57,.26,21,(.8,.92,1,1))
            box(m,0,17,0,w,1.2,3.6,SILVER,SIL)
            box(m,0,23.5,0,w,1.2,3.6,SILVER,SIL)
        else:
            mass(m,0,0,CITY_Y+6,w,3.3,h-6,kind,c,.35)
            for x in (-w*.40,0,w*.40):
                box(m,x,CITY_Y+(h+6)/2,1.72,.18,h-6,.22,SILVER,SIL)
            for y in np.arange(-6,CITY_Y+h-2,4.0):
                band(m,0,0,float(y),w+.25,3.55,SILVER,SIL,.20)
            led(m,w*.36,11,1.87,.12,22,(.81,.93,1,1) if kind==SMOKED else (1,.76,.4,1))
            led(m,0,6.7,1.90,w*.84,.16,(.78,.89,1,1))
        band(m,0,0,CITY_Y+h,w+.4,3.9,SILVER,SIL,.4)
        m.write(name)
def skywalk(name,length,height,depth,style):
    """Self-supporting bridge beam connects exact wall-section endpoints."""
    m=Mesh()
    floor=height*.5
    box(m,0,-floor+.28,0,length,.56,depth,SPANDREL,DARK)
    box(m,0,floor-.25,0,length,.50,depth,SILVER,SIL)
    for side in (-1,1):
        z=side*(depth*.5-.13)
        box(m,0,0,z,length,height-1.0,.26,SMOKED,BLUE)
        box(m,0,-floor+.55,z,length,.33,.35,BRONZE if style==0 else SILVER,GOLD if style==0 else SIL)
        box(m,0,floor-.50,z,length,.33,.35,SILVER,SIL)
        for x in np.arange(-length*.5+1.1,length*.5-.5,3.6):
            box(m,float(x),0,z,.18,height-1.0,.38,SILVER,SIL)
        led(m,0,-floor+.72,z+side*.19,length-.3,.12,(1,.76,.46,1) if style==0 else (.70,.87,1.,1))
        if style==1:
            for x in np.arange(-length*.5+1.4,length*.5-4,6.0):
                m.beam((float(x),-floor+.7,z),(float(x)+4.5,floor-.65,z),.21,STEEL,.2,SIL)
    for x in (-length*.5+.23,length*.5-.23):
        box(m,x,0,0,.46,height,depth,SPANDREL,DARK)
    m.write(name)

def reveal_podium():
    """Low horizontal civic/retail plinth; its roof is an actual view terrace.
    Only deployed in designated vistas, not the whole urban frontage."""
    m=Mesh();w=49.;d=31.
    box(m,0,.45,0,w,.90,d,LIMESTONE,ST)
    for side in (-1,1):
        box(m,side*15.5,5.9,-2,13.0,10.0,23,LOBBY,BLUE)
        for xx in (-5.0,0.,5.):
            box(m,side*15.5+xx,5.9,10.0,.28,10.0,.66,SILVER,SIL)
        box(m,side*15.5,11.1,-2,14.2,.55,24.6,SPANDREL,DARK)
        led(m,side*15.5,10.7,10.4,12.8,.17,(1.,.79,.53,1))
    # Open central plaza and stairs face the roadway. No solid wall at eye level.
    for j in range(5):
        box(m,0,.9+j*.23,14.6-j*.91,15.5,.46,1.12,LIMESTONE,ST)
    for x in (-22.,22.):
        box(m,x,12.,-2,1.3,24.,1.4,BRONZE,GOLD)
        led(m,x,15, -1.2,.18,14.,(.75,.87,1.,1))
    for x in (-8.,8.):
        box(m,x,1.05,8,3.6,.75,5.0,LIMESTONE,ST)
        box(m,x,1.52,8,3.1,.24,4.5,SPANDREL,(.18,.24,.19,1))
    for side in (-1,1):
        box(m,side*14,12.2,-12,18.,.28,.28,SILVER,SIL)
    m.write("metro_reveal_podium")

def civic_gate():
    m=Mesh()
    mass(m,0,0,0,137,92,28,LIMESTONE,ST,4)
    mass(m,0,-2,28,126,82,24,LOBBY,BLUE,3)
    for side in (-1,1):
        x=side*34
        mass(m,x,-5,52,49,68,253 if side<0 else 302,OFFICE,(.44,.52,.60,1),4.5)
        for dx in (-18,18):
            box(m,x+dx,179 if side<0 else 203,30.6,1.4,248 if side<0 else 296,1.4,LIMESTONE,ST)
        for yy in (80,142,205,268):
            band(m,x,-5,yy,50,69,SPANDREL,DARK,1.1)
        crown(m,x,-5,305 if side<0 else 354,49,68)
        box(m,x,310 if side<0 else 359,-5,.9,1.1,.9,BEACON,(1,.08,.03,1))
    # A broad suspended observation concourse forms a negative-space gateway.
    for y in (128,228):
        box(m,0,y,-5,80,10.4,31,SMOKED,BLUE)
        box(m,0,y-5.5,-5,81,1.0,32,SILVER,SIL)
        led(m,0,y-4.5,10.8,76,.26,(.72,.86,1,1))
        for side in (-1,1):
            m.beam((side*28,y-14,10),(side*8,y-5,10),.9,STEEL,.2,SIL)
    mass(m,34,-5,362,32,46,45,SMOKED,BLUE,3)
    box(m,34,409,-5,.65,4,.65,BEACON,(1.,.10,.03,1))
    m.write("metro_mega_gateway")

def horizon_court():
    # Deep layered light court: alternating opaque piers and small recessed
    # rows of luminous openings. No full-height emissive panel.
    m=Mesh();w=56.;d=25.
    box(m,0,4,0,w,8,d,LIMESTONE,ST)
    for x,h in [(-17.,164.),(0.,224.),(17.,191.)]:
        mass(m,x,-3,8,16,18,h-8,SPANDREL,(.36,.29,.24,1),1.3)
        for y in np.arange(23,h-8,8):
            # Deeply recessed horizontal light on structural facade.
            box(m,x,float(y),6.4,13.4,2.8,.25,50,(1.,.55,.14,1))
            box(m,x,float(y)+2.15,7.0,15.8,.65,1.15,BRONZE,GOLD)
        band(m,x,-3,h,17,19,SPANDREL,DARK,1.0)
        for side in (-1,1):
            box(m,x+side*7.2,(8+h)/2,7.5,1.1,h-8,1.5,LIMESTONE,(.42,.34,.25,1))
        box(m,x,h+.65,-3,.45,.5,.45,BEACON,(1,.09,.025,1))
    m.write("metro_halo_works")

def elevated_concourse():
    # A second urban altitude above the lower collector. The support columns
    # land on the edge strips, leaving the road beneath open.
    m=Mesh()
    box(m,0,-.48,0,24,1.0,8.0,SPANDREL,DARK)
    box(m,0,.12,0,24,.24,8.0,LIMESTONE,ST)
    for side in (-1,1):
        z=side*3.78
        box(m,0,.83,z,24,.13,.18,SILVER,SIL)
        box(m,0,.42,z,24,.76,.10,SMOKED,BLUE)
        led(m,0,.94,z+side*.08,23.8,.11,(.67,.84,1,1))
        for x in (-9,-3,3,9):
            box(m,x,.54,z,.14,1.03,.22,SILVER,SIL)
    # Covered middle portion with a lightweight suspended frame.
    for x in (-10,0,10):
        for side in (-1,1):
            box(m,x,2.05,side*3.45,.28,4.1,.30,SILVER,SIL)
        box(m,x,4.15,0,.42,.33,7.5,SILVER,SIL)
        m.beam((x-2.3,3.95,-3.4),(x+2.3,3.95,3.4),.15,STEEL,.2,SIL)
    box(m,0,4.36,0,24,.19,7.65,SMOKED,BLUE)
    # Columns at +/-8.8m clear 15m road envelope.
    for side in (-1,1):
        z=side*8.8
        box(m,0,-15,z,1.10,29.0,1.10,26,(.46,.50,.53,1))
        box(m,0,-29.45,z,2.25,.78,2.25,LIMESTONE,ST)
        m.beam((0,-2,z),(0,-.5,side*3.4),.9,STEEL,.2,SIL)
    # Lift core connects the platform to the lower street without putting
    # stairs or a support in the traffic lanes. Doors at both elevations.
    box(m,7.0,-14.4,8.6,2.5,30.2,1.8,SMOKED,BLUE)
    for dx in (-1.15,1.15):
        box(m,7.0+dx,-14.4,9.52,.12,30.2,.12,SILVER,SIL)
    for yy in (-27.4,1.2):
        box(m,7.0,yy,7.67,1.25,2.3,.14,SPANDREL,DARK)
        led(m,7.0,yy+1.22,7.55,1.3,.11,(.75,.89,1.,1))
    box(m,7.0,.25,6.17,2.5,.50,4.9,SPANDREL,DARK)
    m.write("metro_elevated_concourse")

def district_divider():
    # Tower pair terminating a district view. Their visible side walls
    # hide the neighbouring landmark without disabling either landmark.
    m=Mesh()
    mass(m,0,-2,0,36,39,22,LIMESTONE,ST,1.4)
    for side,h in [(-1,227),(1,268)]:
        x=side*8.6
        mass(m,x,-3,22,15,32,h-22,SMOKED,(.30,.36,.43,1),1.2)
        for yy in (51,92,133,174,215):
            if yy<h-4:band(m,x,-3,yy,15.5,32.5,SPANDREL,DARK,.7)
        mass(m,x,-3,h,11,24,10,SPANDREL,DARK,1)
        box(m,x,h+10.2,-3,.35,.4,.35,BEACON,(1,.12,.04,1))
    m.write("metro_district_divider")

def halo_works():
    horizon_court()

def transit_marker():
    """Asymmetric expressway portal with glass maintenance passage and real
    diagonal members; narrow silhouette at the player's shutter speed."""
    m=Mesh()
    for x in (-1.85,1.85):
        box(m,x,CITY_Y+3,0,.75,6,2.6,LIMESTONE,ST)
        box(m,x,4,0,.42,32,2.1,SILVER,SIL)
        led(m,x,8,1.15,.13,20,(.77,.89,1.,1))
    for y in (-4,8,20):
        box(m,0,y,0,4.2,.38,2.4,SPANDREL,DARK)
    for x in (-1.85,1.85):
        m.beam((x,-4,1.1),(-x,8,1.1),.16,STEEL,.2,SIL)
        m.beam((x,8,-1.1),(-x,20,-1.1),.16,STEEL,.2,SIL)
    box(m,0,18.5,0,3.9,3,1.75,SMOKED,BLUE)
    led(m,0,17,1.0,3.7,.16,(.76,.90,1.,1))
    m.write("metro_near_transit")

def media_crown():
    """Large commercial corner marquee, structural sign and canopy rather
    than another video surface. Fitted into the existing media podium."""
    m=Mesh()
    box(m,0,1.0,0,26,2.,5.,SPANDREL,DARK)
    for x in (-11.,11.):
        box(m,x,7,0,.72,12,3.,SILVER,SIL)
        led(m,x,7,1.7,.24,11,(.93,.37,.53,1))
    box(m,0,12.5,0,25,4.2,3.8,SPANDREL,DARK)
    led(m,0,10.6,2.0,24,.28,(.94,.43,.62,1))
    led(m,0,14.4,2.0,24,.28,(.72,.88,1,1))
    # Readable architectural mark as actual luminous geometry: three fins.
    for k in range(3):
        box(m,-4.0+k*4.0,12.4,2.05,1.4,2.2,.22,41,(.95,.83,.72,1))
    m.write("metro_media_marquee")

def oblique():
    m=Mesh();w=26.;d=32.
    entrance(m,w,d,kind=LIMESTONE,accent=BRONZE,c=ST)
    mass(m,0,-1,15.5,23,28,25,LOBBY,BLUE,2)
    for side in (-1,1):
        box(m,side*11.2,29,12.9,1.0,27,2.0,LIMESTONE,ST)
    # Thin asymmetrical slab with deep horizontal terraces, contrasting
    # with the dominant vertically ribbed downtown architecture.
    for x,z,y,ww,dd,h in [(-2,-2,41,21,25,59),(1,-2,100,18,23,38)]:
        mass(m,x,z,y,ww,dd,h,HOTEL,(.48,.43,.37,1),1.6)
        for yy in np.arange(y+5,y+h,12):
            band(m,x,z,float(yy),ww+1.8,dd+1.8,BRONZE,GOLD,.55)
            led(m,x,float(yy)-.28,z+dd*.5+.94,ww+.8,.10,(1.,.78,.44,1))
    crown(m,1,-2,138,18,23,GOLD)
    roof(m,1,-2,146,17,22,GOLD)
    m.write("metro_premium_oblique")

def build_premium():
    global _DETAIL
    _DETAIL=True
    for f in (office_tower,deco_tower,hotel,civic,media_tower,metro_arcade,slender,financial_promenade,oblique):f()
    _DETAIL=False
    for f in (landmark_gold,landmark_signal,landmark_civic,landmark_energy,skyline,reveal_podium,halo_works,media_crown,civic_gate,elevated_concourse,district_divider):f()
