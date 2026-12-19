"""Metric close-range infrastructure compiler.

All crossing pieces are slices of one road profile. Road, paint, parapet,
girders and the lane generator share the same deck datum. The hybrid lens
is nonlinear in Z, so the actual surfaces have a common station grid there.
No scaled cross sections, coplanar slab caps, or decorative poles in lanes.
"""
from pathlib import Path
import json,math
import numpy as np
from build_world3d_geometry import Mesh,ROOT,OUT
P=Path(__file__).parent
G=ROOT/"scripts/adventure/midnight_city"
GROUND=-18.15
DECK=9.9
HALF=4.45
DRIVE=3.65
SPLIT=-80.
FAR=-385.
END=22.
LANE=1.82
STONE=26; STEEL=9; TRIM=40; METAL=91; DARK=93; GLASS=92; VENT=10; ROAD=94; PAINT=21; LAMP=7
C=(.55,.57,.59,1); S=(.40,.45,.49,1); D=(.24,.29,.34,1); W=(.72,.78,.84,1)
AMBER=(1.,.68,.32,1); BLUE=(.62,.84,1.,1); BLACK=(.16,.19,.22,1)
STATION_STEP=0.55
def box(m,x,y,z,w,h,d,k=STONE,c=C):
    m.box(float(x),float(y),float(z),float(w),float(h),float(d),k,.31,c)
def deck_y(z):
    if z>=SPLIT:return DECK
    # Flat tangent at each end; the longest slope is below 11% on the
    # 305 m approach, while the deck under the near lens stays level.
    t=np.clip((z-FAR)/(SPLIT-FAR),0.,1.)
    # Integrated cosine ease over the outer 12% of the grade.
    e=.12
    if t<e:u=(t/2-e*math.sin(math.pi*t/e)/(2*math.pi))/(1-e)
    elif t>1-e:
        q=1-t;u=1-(q/2-e*math.sin(math.pi*q/e)/(2*math.pi))/(1-e)
    else:u=(t-e/2)/(1-e)
    return float(GROUND+(DECK-GROUND)*u)
def sections(a,b):
    # At the near/far seam all faces use exactly the same vertices.
    knots=sorted(set([a,b]+[z for z in (-100.,-80.,-63.2,-30.) if a<z<b]))
    zs=[]
    for lo,hi in zip(knots,knots[1:]):
        step=STATION_STEP if lo>=-100. and hi<=-63.2 else 2.25
        n=math.ceil((hi-lo)/step)
        zs.extend(np.linspace(lo,hi,n+1)[:-1].tolist())
    return np.array(zs+[b])
def face(m,pts,normal,k,c,axis="xz"):
    uv=[(v[0],v[2]) if axis=="xz" else (v[2],v[1]) for v in pts]
    m.face(pts,normal,uv,k,.31,c)
def strip(m,z0,z1,x0,x1,dy,k,c):
    y0,y1=deck_y(z0)+dy,deck_y(z1)+dy
    n=np.array([0.,z1-z0,y0-y1]);n/=np.linalg.norm(n)
    face(m,[(x0,y0,z0),(x0,y1,z1),(x1,y1,z1),(x1,y0,z0)],n,k,c)
def swept(m,z0,z1,x0,x1,lo,hi,k,c,top_kind=None,top_color=None,top=True):
    a,b=deck_y(z0),deck_y(z1)
    if top:strip(m,z0,z1,x0,x1,hi,top_kind if top_kind is not None else k,top_color if top_color is not None else c)
    n=np.array([0.,-(z1-z0),b-a]);n/=np.linalg.norm(n)
    face(m,[(x0,a+lo,z0),(x1,a+lo,z0),(x1,b+lo,z1),(x0,b+lo,z1)],n,k,c)
    face(m,[(x0,a+lo,z0),(x0,b+lo,z1),(x0,b+hi,z1),(x0,a+hi,z0)],(-1,0,0),k,c,"zy")
    face(m,[(x1,b+lo,z1),(x1,a+lo,z0),(x1,a+hi,z0),(x1,b+hi,z1)],(1,0,0),k,c,"zy")
def endcap(m,z,x0,x1,lo,hi,sign,k,c):
    y=deck_y(z);pts=[(x0,y+lo,z),(x1,y+lo,z),(x1,y+hi,z),(x0,y+hi,z)]
    if sign<0:pts.reverse()
    m.face(pts,(0,0,sign),[(v[0],v[1]) for v in pts],k,.31,c)
def lamp(m,x,y,z,w,h,d,c=AMBER):
    box(m,x,y,z,w,h,d,LAMP,c)
def rail_y(z):
    # Ground merger opens the guardrail gradually, but only far outside the
    # near combat lens. No open discontinuity on the crossing itself.
    return 1. if z>=FAR+18. else max(0.,(z-FAR)/18.)
def road_piece(name,a,b,style,origin_y=0.,origin_z=0.):
    m=Mesh();zs=sections(a,b)
    # Entire roadway is one topological surface. Distinct road and shoulder
    # surfaces meet edge to edge without overlapping coplanar faces.
    for z0,z1 in zip(zs[:-1],zs[1:]):
        swept(m,z0,z1,-HALF,HALF,-1.08,0.,STONE,C,top=False)
        strip(m,z0,z1,-DRIVE,DRIVE,0.,ROAD,(.22,.25,.29,1))
        for side in (-1,1):
            x0,x1=sorted((side*DRIVE,side*HALF))
            strip(m,z0,z1,x0,x1,0.,STONE,(.47,.49,.50,1))
            # Chamfered concrete curb, separate galvanized guard rail.
            xa,xb=sorted((side*3.94,side*4.42))
            swept(m,z0,z1,xa,xb,-.05,.58*min(rail_y(z0),rail_y(z1)),STONE,C)
            xa,xb=sorted((side*4.04,side*4.32))
            swept(m,z0,z1,xa,xb,.78*min(rail_y(z0),rail_y(z1)),.93*min(rail_y(z0),rail_y(z1)),METAL,W)
            # Real fascia and transverse beam below the deck.
            xa,xb=sorted((side*4.02,side*4.40))
            swept(m,z0,z1,xa,xb,-1.13,-.88,STEEL,S)
            x=side*3.48
            strip(m,z0,z1,x-.05,x+.05,.012,PAINT,(.83,.84,.79,1))
        # Markings are laid on precisely the same station grid; center dash
        # phase is continuous through the three bridge model boundaries.
        if ((z0+z1)*.5+240.)%8.<3.6:
            strip(m,z0,z1,-.065,.065,.014,PAINT,(.82,.80,.72,1))
    # Avoid end caps at internal asset boundaries. Close only the far/near
    # physical ends (the far end merges flush with the original avenue).
    if a==FAR:endcap(m,a,-HALF,HALF,-1.08,0.,-1,STONE,C)
    if b==END:endcap(m,b,-HALF,HALF,-1.08,0.,1,STONE,C)
    # Discrete hardware belongs to the shoulder and is never placed inside
    # the traffic clearance. Same phase across the whole road.
    for z in np.arange(math.ceil(a/4.5)*4.5,b,4.5):
        if z<FAR+7:continue
        y=deck_y(z)
        for side in (-1,1):
            x=side*4.16
            box(m,x,y+.68,z,.21,.82,.24,STEEL,S)
            box(m,x,y+.13,z,.34,.16,.37,METAL,W)
            lamp(m,side*4.02,y+.63,z,.12,.115,.25,AMBER)
            # Flush road stud on the shoulder, not a tall duplicate post.
            box(m,side*3.75,y+.018,z,.17,.032,.21,TRIM,D)
            lamp(m,side*3.75,y+.039,z,.12,.012,.15,AMBER)
    for z in np.arange(math.ceil(a/8)*8,b,8):
        if z<FAR+12:continue
        y=deck_y(z)
        box(m,0,y-1.15,z,8.6,.27,.48,STEEL,S)
        # Flush joint seal and outboard drain grate. The roadway surface is
        # unchanged and the slots never rise into a wheel path.
        if z>=SPLIT:
            box(m,0,y+.010,z,7.10,.014,.095,93,(.19,.21,.24,1))
            for side in (-1,1):
                box(m,side*3.71,y+.018,z,.20,.035,.46,91,S)
                for dz in (-.16,-.08,0.,.08,.16):
                    box(m,side*3.71,y+.040,z+dz,.17,.010,.025,93,BLACK)
        # Tie rods, fasteners and lower drip edge on each visible side.
        for side in (-1,1):
            x=side*4.43
            box(m,x,y-.59,z,.09,.64,.19,METAL,W)
            for dy in (-.38,-.79):
                box(m,x+side*.06,y+dy,z,.045,.12,.12,STEEL,D)
    if style in ("truss","rib"):
        for z in np.arange(a+2.,b-1.,5.5):
            y=deck_y(z)
            for side in (-1,1):
                x=side*4.19
                h=3.7 if style=="truss" else 1.48
                box(m,x,y+h*.5+.85,z,.36,h,.39,STEEL,S)
                box(m,x,y+.92,z,.53,.20,.52,METAL,W)
                box(m,x,y+h+.82,z,.49,.22,.49,METAL,W)
                if style=="rib":
                    lamp(m,x,y+h+.69,z,.30,.11,.18,BLUE)
                else:
                    # Full-height frame with no roof hiding the traffic.
                    # Diagonal brace is entirely outboard of drive lane.
                    if z+5.5<b-.15:m.beam((x,y+1.,z),(x,deck_y(z+5.5)+4.4,z+5.5),.20,STEEL,.3,S,.26)
            if style=="truss":
                box(m,0,y+4.66,z,8.88,.35,.42,STEEL,S)
                box(m,0,y+4.42,z,.55,.08,.32,LAMP,BLUE)
        for z0,z1 in zip(zs[:-1],zs[1:]):
            for side in (-1,1):
                x=side*4.19; h=4.4 if style=="truss" else 2.26
                swept(m,z0,z1,x-.13,x+.13,h-.1,h+.1,METAL,W)
    # Export at the established layout origin. Physical road profile and
    # vehicle positions remain in absolute world Y/Z in the generated file.
    if origin_y or origin_z:
        m.vertices=[(v[0],v[1]-origin_y,v[2]-origin_z,*v[3:]) for v in m.vertices]
    m.write(name)
def support(m,x,z,y,width=2.2,d=2.6,accent=False):
    h=y-GROUND
    if h<.45:return
    box(m,x,GROUND+.27,z,width+.84,.54,d+.80,STONE,C)
    m.tower(x,GROUND+.48,z,width,h-.72,d,.22,STONE,.31,C)
    box(m,x,y-.18,z,width+.42,.36,d+.38,STEEL,S)
    box(m,x,y-.36,z,width+.65,.15,d+.52,TRIM,D)
    for side in (-1,1):
        xx=x+side*(width*.5-.09)
        box(m,xx,GROUND+h*.48,z+d*.5+.025,.13,max(.30,h-1.3),.10,METAL,W)
        if accent:lamp(m,xx,y-.46,z+d*.5+.09,.13,.22,.12,BLUE)
def portal(m,z,y):
    # Two supports outside the original ground avenue; crosshead clears cars.
    for x in (-9.5,9.5):support(m,x,z,y,1.65,2.0)
    box(m,0,y-.18,z,21.2,.40,2.75,STONE,C)
    box(m,0,y+.03,z,9.,.18,2.1,STEEL,S)
def bridge_assets():
    for name,style in (("metro_cross_span","span"),("metro_cross_truss","truss"),("metro_cross_rib","rib")):
        road_piece(name,-80.,-30.,style,DECK,-55.)
    # Approaches are generated from same profile, then use same deck station
    # grid in the renderer. The farther piers are added to that mesh.
    road_piece("metro_cross_approach",FAR,SPLIT,"span")
    # Append support geometry to the approach without recreating asphalt.
    # Use a fresh road mesh function callback below to keep one GLB.
    road_piece("metro_cross_near",-30.,END,"span")
    m=Mesh();support(m,0,0,DECK-1.08,2.55,3.0,True);m.write("metro_cross_pier")
    m=Mesh();portal(m,0,DECK-1.08);m.write("metro_cross_portal")
    # Far and near load paths have separate opaque support slices so they
    # can participate in the right depth pass without any duplicate deck.
    m=Mesh()
    for z in (-353.,-300.,-257.,-205.,-153.,-105.):
        # Under the low ramp the original avenue is no longer a traffic lane.
        # Keep crossheads above vehicles at transverse collector junctions.
        if abs(z+213.)<10:z=-198.
        y=deck_y(z)-1.08
        if y-GROUND>4.2:portal(m,z,y)
        elif y-GROUND>.65:support(m,0,z,y,1.7,2.1)
    m.write("metro_cross_support_far")
    m=Mesh()
    for z in (-18.,4.,20.):support(m,0,z,DECK-1.08,2.25,2.8)
    m.write("metro_cross_support_near")

def shaft(name,w,d,h,style):
    """Three distinct load-bearing structures within existing reservations.
    Material IDs are close-range coated alloy/glazing, not tiled windows."""
    m=Mesh();b=GROUND;top=b+h
    m.tower(0,b,0,w,2.7,d,.22,STONE,.23,C)
    cw=w-.32;cd=d-.34
    accent=BLUE if style!=1 else (1.,.74,.44,1)
    plate=(.43,.55,.64,1) if style==0 else (.61,.44,.29,1) if style==1 else (.40,.46,.54,1)
    metal=(.52,.61,.69,1) if style!=1 else (.67,.58,.43,1)
    inner=(.21,.28,.34,1) if style!=1 else (.33,.25,.20,1)
    if style==2:
        # Real exposed maintenance lift: two independent load-bearing
        # side towers, a narrow cable core, open cross-braced gaps.
        m.tower(0,b+2.7,0,cw*.46,h-3.1,cd,.16,90,.23,inner)
        for sign in (-1,1):
            x=sign*(w*.5-.28)
            box(m,x,b+h*.51,0,.39,h-2.9,d-.12,91,metal)
            for z in (-cd*.42,cd*.42):
                box(m,x,b+h*.51,z,.21,h-3.0,.14,STEEL,S)
                lamp(m,x,8.0,z+(.08 if z>0 else -.08),.095,14.,.07,accent)
        for y in np.arange(b+4.,top-1.,4.2):
            box(m,0,y,0,w-.12,.28,d-.03,91,metal)
            for sign in (-1,1):
                z=sign*(cd*.5+.045)
                m.beam((-cw*.42,y,z),(-cw*.20,y+3.5,z),.15,STEEL,.3,S,.16)
                m.beam((cw*.42,y,z),(cw*.20,y+3.5,z),.15,STEEL,.3,S,.16)
                box(m,0,y+1.7,z,cw*.43,2.7,.10,90,plate)
                box(m,0,y+1.7,z+sign*.085,cw*.28,1.4,.08,VENT,D)
        box(m,0,top-.8,0,w-.05,1.6,d,91,metal)
        m.write(name);return
    # Full cores have physically distinct cladding, access doors and
    # brushed metal edge ribs. A narrow seam separates individual plates.
    m.tower(0,b+2.7,0,cw,h-3.1,cd,.24,90,.23,inner)
    for sign in (-1,1):
        z=sign*(cd*.5+.035)
        for y in np.arange(b+4.2,top-1.6,2.85):
            i=int((y-b)/2.85)
            box(m,0,y,z,cw-.44,2.64,.09,90,plate)
            box(m,0,y+1.36,z+sign*.055,cw-.34,.12,.09,91,metal)
            for x in (-cw*.34,cw*.34):
                box(m,x,y,z+sign*.065,.09,2.56,.10,91,metal)
                for dy in (-1.14,1.14):
                    box(m,x,y+dy,z+sign*.128,.09,.085,.055,STEEL,S)
            if style==0:
                # Large solid laminated maintenance glazing. No generic
                # skyscraper-window occupancy mask or accidental holes.
                box(m,0,y,z+sign*.106,cw*.65,1.64,.13,93,BLACK)
                box(m,0,y,z+sign*.190,cw*.60,1.48,.04,92,(.29,.49,.66,1))
                box(m,0,y,z+sign*.218,.07,1.53,.04,91,metal)
                box(m,0,y-0.82,z+sign*.215,cw*.63,.10,.07,91,metal)
            elif i%3==1:
                box(m,0,y,z+sign*.105,cw*.49,1.43,.13,VENT,(.48,.49,.48,1))
                for x in (-cw*.22,cw*.22):
                    box(m,x,y+.55,z+sign*.185,.11,.11,.06,91,metal)
            elif i%3==2:
                box(m,0,y,z+sign*.10,cw*.52,1.75,.12,90,(.43,.34,.25,1))
                box(m,0,y-.65,z+sign*.18,cw*.44,.10,.055,91,metal)
        for x in (-cw*.43,cw*.43):
            box(m,x,b+h*.53,z+sign*.06,.18,h-3.8,.15,91,metal)
            lamp(m,x,8.5,z+sign*.16,.085,14.,.08,accent)
        # Utility hatch, metal handle and service identifier panels.
        yy=1.5;box(m,0,yy,z+sign*.11,min(1.38,cw*.58),2.35,.14,93,BLACK)
        box(m,.36,yy,z+sign*.20,.10,.68,.075,91,metal)
        for y in (yy-.80,yy+.80):
            box(m,-.46,y,z+sign*.20,.14,.23,.065,91,metal)
        box(m,0,yy-.83,z+sign*.205,.79,.14,.028,95,(.95,.67,.16,1))
        lamp(m,0,yy+1.25,z+sign*.19,.48,.12,.06,accent)
    for sign in (-1,1):
        x=sign*(cw*.5+.035)
        for y in np.arange(b+4.,top-1.4,3.4):
            box(m,x,y,0,.11,3.19,cd-.38,90,plate)
            box(m,x+sign*.06,y+1.57,0,.12,.12,cd-.2,91,metal)
        for zz in (-cd*.37,cd*.37):
            box(m,x+sign*.07,b+h*.53,zz,.15,h-4.,.15,91,metal)
    for y in (b+2.8,top-.55):box(m,0,y,0,w,.26,d,91,metal)
    m.write(name)

def sensor():
    m=Mesh();b=GROUND
    # Sensor mast is narrow, with a machined collar and actual access hatch.
    box(m,0,b+.23,0,1.05,.46,1.10,STONE,C)
    m.tower(0,b+.46,0,.56,15.8-b-.46,.66,.09,STEEL,.3,S)
    for y in np.arange(b+2.0,15.5,4.1):
        box(m,0,y,0,.66,.18,.76,METAL,W)
        for x in (-.20,.20):box(m,x,y,.40,.08,.14,.07,STEEL,D)
    box(m,0,.8,.40,.48,1.30,.15,TRIM,D)
    box(m,.15,.8,.50,.08,.38,.05,METAL,W)
    lamp(m,0,5.2,.40,.23,.16,.08,AMBER)
    # Arm extends away from traffic (positive Z), never into deck or lamps.
    m.beam((0,15.35,0),(0,16.0,1.42),.25,STEEL,.3,S,.28)
    box(m,0,16.0,1.43,.58,.30,.82,STEEL,S)
    box(m,0,15.84,1.43,.43,.06,.63,GLASS,(.22,.35,.46,1))
    lamp(m,0,15.81,1.68,.23,.045,.13,BLUE)
    m.write("metro_sensor")

def service():
    m=Mesh()
    # Continuous ledge with an actual load path. Narrow, low machinery
    # blocks only the service strip and never occupies the carriageway.
    box(m,0,-.21,0,24,.42,2.1,STONE,C)
    box(m,0,-.73,0,24,.46,1.68,STEEL,S)
    for x in (-8.,8.):support(m,x,0,-.93,1.4,1.5)
    for x,w,h in ((-5.8,4.1,2.25),(4.4,3.1,2.95)):
        box(m,x,.26,0,w,.52,1.56,STONE,C)
        m.tower(x,.52,0,w-.14,h,1.44,.14,TRIM,.33,D)
        for side in (-1,1):
            z=side*.75
            for xx in np.arange(x-w*.40,x+w*.40,.46):
                box(m,xx,.52+h*.62,z,.27,h*.50,.09,VENT,(.43,.49,.52,1))
            box(m,x,.52+h*.33,z,w-.3,.13,.10,METAL,W)
            lamp(m,x,.67+h,z,w-.2,.07,.09,BLUE)
        box(m,x,.62+h,0,w,.20,1.58,STEEL,S)
        for xx in (x-w*.31,x+w*.31):
            box(m,xx,.83+h,0,.55,.23,.66,VENT,D)
    for z in (-.99,.99):
        box(m,0,.20,z,24,.38,.12,STEEL,S)
        for x in np.arange(-11.,12.,2.2):
            box(m,x,.36,z,.14,.66,.16,STEEL,S)
    m.write("cine_roadside_service")

def sensor_position(nominal,crossings,near_sites):
    # Every sensor is outside the 8.9m bridge and actual near-tower volume.
    for offset in (0,6,-6,12,-12,18,-18):
        x=nominal+offset
        if all(abs(x-v)>7.5 for v in crossings) and all(abs(x-v)>5.4 for v in near_sites):
            return x
    raise ValueError(("sensor reservation",nominal))

def build():
    bridge_assets()
    shaft("metro_near_glass",4.92,3.52,46.2,0)
    shaft("metro_near_brass",3.82,3.52,41.2,1)
    # Functional open steel lift tower with a narrow enclosed machine core.
    shaft("metro_near_transit",4.34,2.22,38.34,2)
    sensor()
    service()
    stations=sections(FAR,END)
    points=[[0.,round(deck_y(z)+.045,5),float(z)] for z in stations]
    gd="## Generated close-road profile; shared by geometry and vehicle paths.\nextends RefCounted\n"
    gd+=f"const HALF_WIDTH: float = {HALF}\nconst LANE: float = {LANE}\nconst SPLIT_Z: float = {SPLIT}\nconst FAR_Z: float = {FAR}\nconst END_Z: float = {END}\n"
    gd+="const CENTERLINE: Array = "+json.dumps(points,separators=(",",":"))+"\n"
    gd+="const CAR_RATE: float = 0.47\nconst CAR_SCALE: float = 0.82\n"
    (G/"foreground_road_layout.gd").write_text(gd,encoding="utf8",newline="\n")
    print("FOREGROUND_PROFILE",len(points),"stations",flush=True)
if __name__=="__main__":build()
