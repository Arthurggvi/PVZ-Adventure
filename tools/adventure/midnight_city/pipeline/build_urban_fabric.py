"""Compile physical street fabric from the authoritative parcels. Preserve
tower IDs, all media anchors, traffic corridors and the population paths.
No runtime prop nodes: one shared material and spatially chunked GLB meshes.
"""
from pathlib import Path
import math,json,struct,collections
import numpy as np
from build_world3d_geometry import Mesh,OUT,ROOT
from vertical_city_plan import site_centers
import neon_district as Neon

P=Path(__file__).parent
G=ROOT/"scripts/adventure/midnight_city"
layout=(G/"cinematic_layout.gd").read_text(encoding="utf8")
buildings=json.loads(layout.split("const BUILDINGS: Array = ",1)[1].split("\nconst FOG_SOURCES:",1)[0])
infra=json.loads(layout.split("const INFRA: Array = ",1)[1].split("\nconst BUILDINGS:",1)[0])
plan=json.loads((P/"urban_plan.json").read_text())
media=json.loads((P/"commercial_manifest.json").read_text())
life=json.loads((P/"living_city_manifest.json").read_text())
Y=-18.15
# Material IDs deliberately separate from skyscraper facade semantics.
PAVE,ASPHALT,CURB,CONCRETE,BRICK,METAL,SHOP,DOOR,LEAF,LAMP,PAINT,SIGNAL,ROOF,VENT,PLASTER,GLASS,PLASTIC,SOIL,GRAVEL=range(60,79)
rng=np.random.default_rng(26213)
batches=collections.defaultdict(Mesh)
solids=[];reserved=[];sources=[];structures=[];counts=collections.Counter();lots=[]
cache={}
def vec(a):return np.asarray(a,dtype=float)
def bb(name):
    if name not in cache:
        raw=(OUT/(name+".glb")).read_bytes();n=struct.unpack_from("<I",raw,12)[0]
        d=json.loads(raw[20:20+n]);a=d["accessors"][d["meshes"][0]["primitives"][0]["attributes"]["POSITION"]]
        cache[name]=(vec(a["min"]),vec(a["max"]))
    return cache[name]
def bounds(q):
    lo,hi=bb(q["id"]);return vec(q["p"])+lo*vec(q["s"]),vec(q["p"])+hi*vec(q["s"])
def clash(a,b,c,d,margin=.0):
    return bool(np.all(np.minimum(b,d)-np.maximum(a,c)>-margin))
for i,b in enumerate(buildings):
    a,c=bounds(b);solids.append((a,c,"tower",i))
for e in infra:
    a,c=bounds(e);solids.append((a,c,e["id"],-1))
# Keep the previously approved advertising geometry and its brackets clear.
for p in media["panels"]:
    x,y,z=p["p"];w,h=p["size"];d=5.0 if p["form"] in ("blade","folded","curved") else 1.6
    reserved.append((vec([x-w*.5-.35,y-h*.5-.35,z-d]),vec([x+w*.5+.35,y+h*.5+.35,z+d]),"media",p["id"]))
for e in life["escalators"]:
    p=vec(e["p"]);s=vec(e["s"])
    reserved.append((p+vec([-10,0,-6])*s,p+vec([10,14,10])*s,"escalator",e["owner"]))
for g in life["groups"]:
    for p in g["people"]:
        x,y,z=p["p"];a=min(p["start"],p["end"]);b=max(p["start"],p["end"])
        reserved.append((vec([a-.6,y-.05,z-.75]),vec([b+.6,y+2.1,z+.75]),"pedestrian",-1))
def chunk(x,z):
    return batches[(int(np.clip(math.floor((x+900)/180),0,9)),int(np.clip(math.floor((-z-77)/235),0,6)))]
def box(m,x,y,z,w,h,d,k,c,seed=.23):
    if Neon.contains(x) and k in (LAMP,SHOP,GLASS):
        hue=np.asarray(Neon.fixture_rgb(x,y))
        old=np.asarray(c[:3])
        strength=.92 if k==LAMP else .67 if k==SHOP else .43
        hue=hue*max(.35,float(old.max()))
        c=tuple(np.clip(old*(1-strength)+hue*strength,0,1))+(1.,)
    m.box(float(x),float(y),float(z),float(w),float(h),float(d),k,seed,c)
def plane(m,l,b,r,f,y,k,c,seed=.2):
    # Near hybrid projection is nonlinear in Z; use small real floor quads
    # across its transition instead of one distorted long polygon.
    xs=np.linspace(l,r,max(2,math.ceil((r-l)/24)+1))
    zs=np.linspace(b,f,max(2,math.ceil((f-b)/(5 if f>-106 else 24))+1))
    for x0,x1 in zip(xs,xs[1:]):
        for z0,z1 in zip(zs,zs[1:]):
            pts=[(x0,y,z1),(x1,y,z1),(x1,y,z0),(x0,y,z0)]
            m.face(pts,(0,1,0),[(a[0],a[2]) for a in pts],k,seed,c)
def source(x,y,z,c,r=20,e=2.1,normal=(0,-1,0),haze=.0045):
    if Neon.contains(x):
        c=Neon.fixture_rgb(x,y)
        e*=1.12
    sources.append(dict(p=[float(x),float(y),float(z)],rgb=list(c),theme=0,radius=r,energy=e,haze=haze,owner=-1,beam=1,normal=list(normal),media=False,urban=True))
def clearance(a,b,obstacles,margin=.3):
    return not any(clash(a,b,c,d,margin) for c,d,_,_ in obstacles)
def site(l,b,r,f,h,obstacles):
    return clearance(vec([l,Y+.02,b]),vec([r,Y+h,f]),obstacles,.35)
def reserve_rect(l,b,r,f,h,name,owner):
    a=vec([l,Y+.01,b]);c=vec([r,Y+h,f]);solids.append((a,c,name,owner))
    structures.append(dict(owner=owner,kind=name,min=a.round(4).tolist(),max=c.round(4).tolist()))
    counts[name]+=1

def storefront(m,x,z,w,d,h,style,seed,detail):
    """All visible features are real geometry within the certified envelope."""
    floor=Y+.12;roof=Y+h-.72
    w0=w-1.12;d0=d-1.5;xf=x-w0*.5;xr=x+w0*.5;zb=z-d0*.5;zf=z+d0*.5-.35
    palettes={
        "retail":((.52,.43,.37,1),(.41,.22,.21,1),BRICK),
        "hotel":((.59,.51,.40,1),(.32,.24,.16,1),PLASTER),
        "office":((.54,.56,.57,1),(.23,.30,.35,1),CONCRETE),
        "transit":((.47,.51,.53,1),(.13,.29,.34,1),CONCRETE),
        "service":((.43,.42,.39,1),(.25,.28,.29,1),PLASTER),
        "residential":((.58,.49,.43,1),(.29,.26,.24,1),BRICK)}
    wall,accent,mat=palettes[style]
    box(m,x,Y+.09,z,w-.16,.18,d-.16,CURB,(.46,.43,.38,1))
    # Structural wall on 3 sides and backing behind the recessed glazing.
    box(m,x,(floor+roof)*.5,(zb+zf-.75)*.5,w0,roof-floor,zf-.75-zb,mat,wall,seed)
    box(m,x,roof+.15,(zb+zf)*.5,w0+.38,.30,d0+.12,ROOF,(.24,.26,.27,1))
    for sx in (-1,1):
        box(m,x+sx*w0*.5,roof+.45,(zb+zf)*.5,.19,.54,d0,mat,wall,seed)
    for sz in (-1,1):
        box(m,x,roof+.45,(zb+zf)*.5+sz*d0*.49,w0,.54,.19,mat,wall,seed)
    n=max(2,round(w0/(4.3 if style in ("retail","residential") else 6.1)))
    bay=w0/n;store_h=min(4.1,h-1.4)
    for i in range(n):
        cx=xf+bay*(i+.5)
        dark=style=="service" or (style=="retail" and (i+int(seed*100))%5==0)
        lit=not dark and ((i+int(seed*31))%5!=4 or style=="transit")
        shade=((.72,.65,.50,1) if i%3 else (.48,.66,.74,1)) if lit else (.19,.22,.24,1)
        box(m,cx,floor+store_h*.5,zf-.26,bay-.56,store_h-.48,.18,DOOR if dark else SHOP,shade,seed+i*.021)
        box(m,cx-bay*.5+.18,floor+store_h*.5,zf,.35,store_h,.52,mat,wall,seed)
        box(m,cx,floor+.20,zf,bay,.33,.56,CURB,(.41,.39,.35,1))
        box(m,cx,floor+store_h-.13,zf,bay,.32,.52,mat,wall,seed)
        if not dark:
            # physical door mullions, threshold and recessed window mullions.
            for dx in (-bay*.31,0,bay*.31):
                box(m,cx+dx,floor+store_h*.48,zf-.095,.065,store_h-.64,.14,METAL,(.27,.31,.32,1))
            box(m,cx,floor+2.18,zf-.04,bay-.62,.07,.13,METAL,(.30,.33,.35,1))
            if detail:
                box(m,cx+.17,floor+1.06,zf+.01,.07,.30,.09,METAL,(.67,.69,.66,1))
                box(m,cx-bay*.23,floor+.52,zf-.035,bay*.40,.12,.12,PLASTIC,accent)
        # Individual awnings, shut shop, hotel canopy and signage have
        # independent silhouettes rather than a single uniform lobby.
        if style in ("retail","hotel","transit") and not dark:
            box(m,cx,floor+store_h+.12,zf+.28,bay-.18,.22,.94,PLASTIC,accent)
            box(m,cx,floor+store_h-.06,zf+.57,bay*.62,.065,.075,LAMP,(1,.72,.39,1) if i%3 else (.61,.83,1,1))
            if i%2==0:
                source(cx,floor+store_h-.18,zf+.62,(1,.62,.28) if i%3 else (.40,.70,1),r=18,e=1.25,haze=.003)
        elif lit:
            box(m,cx,floor+store_h-.26,zf+.08,bay*.58,.08,.13,LAMP,(.88,.76,.52,1))
            if i%2==0:source(cx,floor+store_h-.38,zf+.30,(.88,.68,.37),r=14,e=.95,haze=.0025)
    box(m,x,floor+store_h+.42,zf,w0,.60,.48,METAL,accent,seed)
    # Real upper-level modules, balconies and mechanical recesses.
    floors=int(max(0,(roof-floor-store_h-.72)//2.9))
    for level in range(floors):
        yy=floor+store_h+1.9+level*2.9
        box(m,x,yy+1.39,zf,w0,.19,.31,mat,wall,seed)
        for i in range(n):
            cx=xf+bay*(i+.5);ww=bay*.65
            tone=(.64,.58,.44,1) if (i+level+int(seed*113))%4==0 else (.15,.20,.25,1)
            box(m,cx,yy,zf-.15,ww,1.86,.16,GLASS,tone,seed+i*.013+level*.11)
            box(m,cx,yy-.97,zf+.04,ww+.12,.12,.52,CURB,(.49,.46,.42,1))
            if detail:
                box(m,cx,yy,zf-.025,.065,1.85,.09,METAL,(.26,.29,.31,1))
                if style in ("residential","service","retail") and i%3==0:
                    box(m,cx+ww*.57,yy-.62,zf+.05,.58,.52,.30,VENT,(.56,.58,.55,1))
    # Side wall recesses, exhaust and actual rooftop services.
    for side in (-1,1):
        xx=x+side*(w0*.5+.012)
        for j in range(max(1,int((d0-3)/5.4))):
            zz=zb+2.4+j*5.4
            if zz>zf-1:continue
            box(m,xx,floor+min(2.4,store_h*.55),zz,.06,min(2.4,store_h-.65),2.4,DOOR if style=="service" else GLASS,(.17,.21,.23,1),seed+j*.051)
            if detail and j%2==0:
                box(m,xx+side*.12,floor+store_h+.45,zz,.23,.66,.90,VENT,(.45,.47,.48,1))
    if detail:
        for dx,dz,ww,dd in [(-w0*.23,-d0*.20,1.9,2.1),(w0*.23,d0*.15,2.6,1.4)]:
            hh=min(.40,h*.07)
            box(m,x+dx,roof+.30+hh*.5,z+dz,ww,hh,dd,VENT,(.42,.45,.47,1))
        # Water tank/hatch, cable tray and weathered flashing.
        box(m,x+w0*.22,roof+.37,z-d0*.26,1.2,.26,2.0,METAL,(.44,.43,.39,1))
        box(m,x,roof+.35,z+d0*.30,w0*.67,.10,.18,METAL,(.31,.33,.34,1))
        if style in ("hotel","residential"):
            # The low roof is a real terrace with masonry planters and
            # continuous parapet, rather than an undifferentiated top box.
            for dx in (-w0*.28,w0*.28):
                box(m,x+dx,roof+.34,z+d0*.28,2.2,.36,.85,BRICK,(.40,.34,.28,1))
                box(m,x+dx,roof+.55,z+d0*.28,1.94,.09,.62,LEAF,(.18,.27,.17,1))
        elif style in ("office","transit"):
            # Roof glazing strips, ribs and weatherproof flashing.
            for j in range(3):
                xx=x+(j-1)*w0*.24
                box(m,xx,roof+.29,z+d0*.07,w0*.18,.22,d0*.37,GLASS,(.18,.26,.31,1))
                for side in (-1,1):
                    box(m,xx+side*w0*.09,roof+.43,z+d0*.07,.12,.18,d0*.41,METAL,(.37,.41,.43,1))
        else:
            for dx in (-w0*.25,w0*.25):
                box(m,x+dx,roof+.42,z-d0*.23,1.85,.36,.87,VENT,(.47,.47,.44,1))
    counts["storefront_bays"]+=n

def furniture(m,x,z,kind,seed):
    if kind=="planter":
        box(m,x,Y+.24,z,2.45,.48,2.45,CURB,(.48,.45,.39,1))
        box(m,x,Y+.50,z,2.12,.065,2.12,SOIL,(.26,.22,.17,1))
        m.cylinder(x,Y+1.43,z,.11,1.90,BRICK,seed,(.28,.21,.13,1),segments=6)
        # Dark, irregular broadleaf crown, not luminous spheres.
        for dx,dz,cy,rr in [(-.37,.2,2.55,.91),(.44,-.27,2.72,.83),(0,.0,3.19,.72),(-.2,-.43,2.43,.63)]:
            pts=[(x+dx+rr*math.cos(a*math.pi/3),Y+cy,z+dz+rr*math.sin(a*math.pi/3)) for a in range(6)]
            for j in range(6):
                q=pts[j];r=pts[(j+1)%6]
                top=(x+dx,Y+cy+rr*.67,z+dz);bot=(x+dx,Y+cy-rr*.62,z+dz)
                for tri in ([q,r,top],[r,q,bot]):
                    n=np.cross(vec(tri[1])-vec(tri[0]),vec(tri[2])-vec(tri[0]));n/=max(np.linalg.norm(n),1e-8)
                    m.face(tri,n,[(0,0),(1,0),(.5,1)],LEAF,seed,(.19,.29,.19,1))
    elif kind=="bench":
        for dx in (-.84,.84):box(m,x+dx,Y+.25,z,.13,.50,.58,METAL,(.28,.31,.32,1))
        box(m,x,Y+.51,z,2.04,.12,.59,BRICK,(.45,.32,.23,1))
        box(m,x,Y+.93,z-.26,2.04,.40,.08,BRICK,(.45,.32,.23,1))
    elif kind=="vending":
        box(m,x,Y+1.03,z,1.08,2.06,.85,PLASTIC,(.65,.23,.16,1) if seed>.5 else (.18,.41,.54,1))
        box(m,x,Y+1.23,z+.441,.87,1.12,.035,SHOP,(.53,.75,.82,1))
        box(m,x,Y+.41,z+.448,.67,.23,.042,DOOR,(.16,.18,.20,1))
        source(x,Y+1.2,z+.65,(.51,.75,1),r=10,e=.38,normal=(0,0,1),haze=.001)
    else:
        box(m,x,Y+.63,z,.95,1.26,.64,METAL,(.38,.41,.38,1))
        box(m,x,Y+.74,z+.33,.73,.56,.04,VENT,(.22,.27,.28,1))
    counts[kind]+=1

def public_access(m,x,z,w,d,style):
    # Distinct street-level silhouettes, all of them usable space with
    # floor, roof structure and visible openings. No fake underground void.
    if style=="station":
        box(m,x,Y+.14,z,w-.1,.28,d-.1,CURB,(.52,.53,.49,1))
        for j in range(4):
            zz=z+d*.38-j*.62
            box(m,x,Y+.15+j*.16,zz,w*.72,.30+j*.32,.66,PAVE,(.47,.49,.46,1))
        for side in (-1,1):
            xx=x+side*w*.43
            box(m,xx,Y+1.96,z,.26,3.72,d*.83,GLASS,(.21,.34,.39,1))
            for zz in (z-d*.35,z+d*.35):
                box(m,xx,Y+1.99,zz,.20,3.9,.20,METAL,(.35,.40,.42,1))
        box(m,x,Y+3.94,z,w,.32,d,PLASTIC,(.17,.28,.35,1))
        box(m,x,Y+3.63,z+d*.44,w*.78,.24,.12,LAMP,(.54,.79,1,1))
        box(m,x,Y+2.04,z-d*.39,w*.72,2.68,.18,DOOR,(.12,.15,.17,1))
        source(x,Y+3.40,z+d*.42,(.42,.69,1),r=19,e=1.8,normal=(0,-.8,.6))
    elif style=="garage":
        box(m,x,Y+.055,z,w,.11,d,ASPHALT,(.22,.23,.25,1))
        box(m,x,Y+1.6,z-d*.42,w-.25,3.2,.28,DOOR,(.14,.16,.17,1))
        for side in (-1,1):
            xx=x+side*w*.44
            box(m,xx,Y+1.69,z-d*.10,.38,3.38,d*.75,CONCRETE,(.40,.43,.43,1))
            box(m,xx,Y+.51,z+d*.35,.20,1.02,.20,METAL,(.49,.43,.28,1))
            box(m,xx,Y+.84,z+d*.35,.21,.12,.21,PAINT,(.80,.73,.32,1))
        box(m,x,Y+3.45,z-d*.12,w,.32,d*.68,CONCRETE,(.45,.45,.42,1))
        box(m,x,Y+3.23,z-d*.12,w*.64,.10,.12,LAMP,(.75,.83,.88,1))
        for dx in (-w*.25,w*.25):box(m,x+dx,Y+.073,z+d*.26,.11,.025,d*.36,PAINT,(.75,.72,.56,1))
        source(x,Y+3.12,z-d*.12,(.68,.78,.93),r=14,e=1.4)
    else:
        # Hotel/drop-off and bus shelters: glazed back, separate waiting
        # bench, slim canopy, timetable and real posts.
        box(m,x,Y+.08,z,w,.16,d,CURB,(.48,.48,.43,1))
        for dx in (-w*.43,w*.43):
            for zz in (z-d*.36,z+d*.36):
                box(m,x+dx,Y+1.55,zz,.15,3.10,.17,METAL,(.39,.41,.42,1))
        box(m,x,Y+3.11,z,w,.19,d,PLASTIC,(.29,.34,.36,1))
        box(m,x,Y+1.55,z-d*.38,w*.87,2.62,.08,GLASS,(.26,.37,.40,1))
        box(m,x,Y+.56,z-d*.21,w*.68,.14,.53,BRICK,(.46,.35,.24,1))
        for dx in (-w*.26,w*.26):box(m,x+dx,Y+.31,z-d*.21,.13,.49,.43,METAL,(.31,.33,.34,1))
        box(m,x+w*.36,Y+1.73,z+d*.37,.48,.86,.11,SHOP,(.55,.68,.74,1))
        box(m,x,Y+2.99,z+d*.23,w*.73,.07,.13,LAMP,(1,.78,.46,1))
        source(x,Y+2.88,z+d*.23,(1,.70,.34),r=15,e=1.45)
    counts["public_"+style]+=1

def pole(m,x,z,h=6.4,warm=True,arm=2.2,axis=(0,1)):
    color=(1,.76,.43,1) if warm else (.70,.84,1,1)
    m.cylinder(x,Y+h*.5,z,.105,h,METAL,.4,(.37,.39,.40,1),segments=7)
    box(m,x,Y+.16,z,.47,.32,.47,CONCRETE,(.36,.38,.39,1))
    ax,az=axis;xx=x+ax*arm;zz=z+az*arm
    m.beam((x,Y+h-.24,z),(xx,Y+h,zz),.14,METAL,.2,(.33,.36,.38,1))
    box(m,xx,Y+h-.085,zz,.73,.13,.49,LAMP,color)
    source(xx,Y+h-.20,zz,(1,.64,.31) if warm else (.48,.70,1),r=26,e=3.1,haze=.0055)
    counts["street_lamps"]+=1

# Preserve independent existing lots and a genuine continuous access strip.
styles={"media":["retail","retail","service","residential"],
 "technology":["office","retail","transit","service"],
 "hotel":["hotel","retail","residential","service"],
 "finance":["office","service","hotel","retail"],
 "civic":["transit","retail","office","service"]}
for q in plan["parcels"]:
    i=q["building"];host=buildings[i];lo,hi=bounds(host);l,b,r,f=map(float,q["rect"])
    if f<-775:continue  # skyline ground stays below the visible detail range
    row=q["block"].split("_")[2];district=q["block"].split("_")[0]
    m=chunk((l+r)*.5,(b+f)*.5)
    tone={"finance":(.47,.47,.44,1),"hotel":(.44,.40,.35,1),"media":(.43,.43,.44,1),"technology":(.38,.43,.46,1),"civic":(.48,.48,.44,1)}.get(district,(.36,.38,.40,1))
    plane(m,l+.12,b+.12,r-.12,f-.12,Y+.027,PAVE,tone,i*.037%1)
    # Deliberate frontage boundary and raised access edge. Existing people
    # remain on the unraised pavement and never clip into curbs.
    if row=="front":
        plane(m,l+.12,f,r-.12,-83.06,Y+.028,PAVE,tone,i*.037%1)
        box(m,(l+r)*.5,Y+.095,-83.15,r-l-.24,.17,.20,CURB,(.48,.48,.44,1))
        plane(m,l+.12,-83.04,r-.12,-77.06,Y+.031,ASPHALT,(.25,.27,.29,1),.2)
        # A marked loading/drop-off bay along the actual access strip.
        for cx in np.arange(l+5,r-5,8):
            box(m,float(cx),Y+.046,-80.3,3.3,.018,.10,PAINT,(.62,.61,.53,1))
    elif row in ("inner","rail","core","deep"):
        for z in (b+.70,f-.70):
            plane(m,l+.35,z-.55,r-.35,z+.55,Y+.032,PAVE,(.48,.48,.45,1),.73)
    # Retain the original tower entrance and all living/advertising spaces.
    center=(lo[0]+hi[0])*.5
    ew=min(11.,max(5.,(hi[0]-lo[0])*.23))
    access=(vec([center-ew,Y,hi[2]-.02]),vec([center+ew,Y+10,f+.1]),"entry",i)
    if f>hi[2]+1:
        plane(m,max(l,center-ew),hi[2]+.06,min(r,center+ew),f-.08,Y+.038,PAVE,(.53,.49,.40,1),.51)
    local=[]
    testlo=vec([l-1,Y-.5,b-1]);testhi=vec([r+1,Y+20,f+1])
    for ob in solids+reserved+[access]:
        if clash(testlo,testhi,ob[0],ob[1]):local.append(ob)
    n=3 if row=="front" else (2 if row=="inner" else 1)
    target_h={"front":12.8,"inner":14.2,"rail":16.2,"core":17.0,"deep":19.0}.get(row,12)
    if host["id"]=="metro_reveal_podium":n=2;target_h=8.5
    # Deterministic rectangle search in each real parcel, using occupancy
    # envelopes in 3D, not blanket random scatter or billboard placements.
    for j in range(n):
        style=styles.get(district,styles["civic"])[(i+j)%4]
        w0=min(r-l-7,(22.,17.,13.)[j%3]+float(i%3)*2)
        d0=(19.,16.,13.)[j%3]
        height=min(target_h,6.0+3.0*((i+j)%3)+(.75 if style=="office" else 0.0))
        if row not in ("front","inner"):height=min(target_h,height+3.5)
        found=None;best=-1e12
        for scale in (1.0,.82,.66):
            w=max(8.,w0*scale);d=max(7.,d0*scale)
            if w>r-l-4 or d>f-b-4:continue
            for x in np.arange(l+2+w*.5,r-2-w*.5+.1,3.6):
                for z in np.arange(f-4-d*.5,b+2+d*.5-.1,-3.6):
                    if not site(x-w*.5,z-d*.5,x+w*.5,z+d*.5,height,local):continue
                    frontage=-abs(f-6-(z+d*.5))
                    edge=-min(x-w*.5-l,r-x-w*.5)
                    # Fill the actual street wall first, then a secondary
                    # alley. Keep a useful central approach to the main tower.
                    score=frontage*.38+edge*.14+float(rng.uniform(0,.12))
                    if score>best:best=score;found=(x,z,w,d,height)
            if found is not None:break
        if found is None:continue
        x,z,w,d,h=found
        storefront(chunk(x,z),x,z,w,d,h,style,(i*.193+j*.371)%1,row in ("front","inner"))
        reserve_rect(x-w*.5,z-d*.5,x+w*.5,z+d*.5,h,"low_"+style,i)
        local.append(solids[-1])
    # Each front parcel can contribute a specific public access structure.
    # Reserve it before furnishing the remaining walkable forecourt.
    if row=="front":
        access_style="station" if district in ("civic","technology") else ("garage" if district=="finance" else "shelter")
        w=5.7 if access_style=="station" else 5.0;d=4.6 if access_style!="shelter" else 2.65
        h=4.2 if access_style=="station" else 3.75
        added=False
        for z in (f-3.3,f-9.1,hi[2]+5.2,b+4.1):
            for x in (l+w*.5+2.0,r-w*.5-2.0,l+(r-l)*.24,l+(r-l)*.76):
                if x-w*.5<l+.4 or x+w*.5>r-.4 or z-d*.5<b+.4 or z+d*.5>f-.4:continue
                if site(x-w*.5,z-d*.5,x+w*.5,z+d*.5,h,local):
                    public_access(chunk(x,z),x,z,w,d,access_style)
                    reserve_rect(x-w*.5,z-d*.5,x+w*.5,z+d*.5,h,"access_"+access_style,i)
                    local.append(solids[-1]);added=True;break
            if added:break
    # Streetscape furniture: locate free forecourt/sidewalk positions, not
    # random decorations intersecting an entry or a real pedestrian path.
    if row in ("front","inner"):
        for j in range(4 if row=="front" else 2):
            kind=["planter","bench","vending","utility"][(i+j)%4]
            hw,hd,hh={"planter":(1.4,1.4,4.0),"bench":(1.12,.40,1.2),"vending":(.65,.58,2.2),"utility":(.60,.48,1.5)}[kind]
            found=None
            for z in (f-2.35,f-7.5,hi[2]+4.2,b+3.):
                for x in (l+4.2,r-4.2,l+(r-l)*.24,l+(r-l)*.76):
                    if x-hw<l+.5 or x+hw>r-.5 or z-hd<b+.5 or z+hd>f-.5:continue
                    if site(x-hw,z-hd,x+hw,z+hd,hh,local):
                        found=(x,z);break
                if found:break
            if found:
                x,z=found;furniture(chunk(x,z),x,z,kind,(i*.137+j*.21)%1)
                local.append((vec([x-hw,Y,z-hd]),vec([x+hw,Y+hh,z+hd]),kind,i))
    lots.append(dict(owner=i,rect=q["rect"],district=district,row=row))

# Frontage footway light pools at the real curb. The high expressway
# remains darker above, so its speed foreground is not washed out.
for q in plan["parcels"]:
    if "_front_" not in q["block"]:continue
    l,b,r,f=q["rect"]
    for x in np.arange(l+9,r-6,23):
        z=-85.1
        if site(x-.24,z-.24,x+.24,z+.24,5.5,solids+reserved):
            pole(chunk(x,z),float(x),z,5.3,warm="technology" not in q["block"],arm=1.45,axis=(0,-1))

# Real traffic junctions: paint is geometric and located on the existing
# travel surfaces. Signals stand on corners, never inside a traffic lane.
for av in plan["avenues"]:
    x=float(av["x"]);half=float(av["junction_half_width"]);walk=float(av["half_width"])
    # All legacy centreline furniture in a vertical site is replaced by
    # the corresponding road compiler; never leave floating traffic signals.
    if x in site_centers():continue
    length=526 if x in plan["vistas"] else 660
    for z in plan["streets"]:
        if z-8 < -77-length or z+8 > -77:continue
        m=chunk(x,z)
        for sign in (-1,1):
            zc=z+sign*5.6
            for dx in np.arange(-half+.75,half-.4,1.18):
                box(m,x+float(dx),Y+.080,zc,.58,.025,2.05,PAINT,(.77,.76,.69,1))
            box(m,x,Y+.080,z+sign*7.1,half*2-.6,.025,.18,PAINT,(.72,.72,.67,1))
            for side in (-1,1):
                xc=x+side*(walk+.65);zz=z+sign*9.6
                # Their own sidewalk is a legitimate support surface.
                # Other structures and all solid buildings remain exclusions.
                obs=[q for q in solids if not q[2].startswith(("metro_collector_","metro_lower_avenue","metro_landmark_avenue"))]
                if not site(xc-.23,zz-.23,xc+.23,zz+.23,4.5,obs+reserved):continue
                m.cylinder(xc,Y+2.0,zz,.087,4.0,METAL,.12,(.34,.36,.37,1),segments=7)
                box(m,xc,Y+3.5,zz,.29,.94,.27,DOOR,(.12,.14,.16,1))
                for k,c in enumerate(((.13,.02,.01,1),(.37,.22,.04,1),(.20,.88,.38,1))):
                    box(m,xc,Y+3.78-k*.28,zz+.145,.18,.16,.025,SIGNAL,c)
                counts["traffic_signals"]+=1
        counts["junctions"]+=1
    # Additional path lights along existing avenues and near the very open
    # sides of landmark plazas. Existing lamps are retained.
    for z in np.arange(-100.,-77-length+20,-64.):
        if any(abs(z-s)<14 for s in plan["streets"]):continue
        for side in (-1,1):
            xx=x+side*(walk+.65)
            obs=[q for q in solids if not q[2].startswith(("metro_collector_","metro_lower_avenue","metro_landmark_avenue"))]
            if site(xx-.27,z-.27,xx+.27,z+.27,6.5,obs+reserved):
                pole(chunk(xx,z),xx,z,6.1,warm=(x not in plan["vistas"]),arm=1.8,axis=(-side,0))

# Parallel collector streets: their existing sidewalks receive repeated
# physically mounted lamp pairs. The lane itself is never occupied.
for e in infra:
    if not e["id"].startswith("metro_collector_"):continue
    a,c=bounds(e);z=float(e["p"][2])
    for x in np.arange(a[0]+12,c[0]-10,36):
        for side in (-1,1):
            zz=z+side*7.50
            # Exclude the collector's own surface envelope; retain all other
            # buildings, ramps and elevated-concourse support structures.
            obs=[q for q in solids if not (q[2]==e["id"] and q[0][1]>=Y-.02 and q[1][1]<Y+.30)]
            if site(x-.26,zz-.26,x+.26,zz+.26,6.6,obs+reserved):
                pole(chunk(x,z),float(x),zz,6.3,warm=side<0,arm=2.6,axis=(0,-side))

# Structural finishing of the existing parallel bridge, columns and
# cross-road portals. Dimensions are registered to the original meshes.
for e in infra:
    name=e["id"];x,y,z=e["p"]
    if name=="metro_parallel_span":
        m=chunk(x,z)
        for side in (-1,1):
            zz=z+side*3.48
            box(m,x,y-.80,zz,23.88,.32,.25,METAL,(.34,.37,.39,1))
            for dx in (-8,-4,0,4,8):
                box(m,x+dx,y-.58,zz,.19,.93,.28,CONCRETE,(.37,.40,.41,1))
            # dark expansion seam, inspection conduit and fastened rail
            box(m,x-11.95,y+.038,z, .12,.025,6.48,METAL,(.13,.15,.17,1))
            box(m,x,y-1.18,zz,23.96,.14,.14,METAL,(.32,.34,.34,1))
        # Footing and bearing details are attached to actual pier.
        box(m,x,Y+.23,z,3.0,.46,4.2,CONCRETE,(.46,.46,.42,1))
        counts["bridge_spans"]+=1


names=[]
for (ix,iz),m in sorted(batches.items()):
    if m.indices:
        name=f"urban_fabric_{ix:02}_{iz:02}";m.write(name);names.append(name)
manifest=dict(schema=1,batches=names,sources=sources,structures=structures,lots=lots,counts=dict(counts),period=plan["period"])
(P/"urban_fabric_manifest.json").write_text(json.dumps(manifest,indent=1)+"\n",encoding="utf8")
(G/"urban_fabric_layout.gd").write_text("## Generated by build_urban_fabric.py. Do not edit by hand.\nextends RefCounted\nconst BATCHES: Array = "+json.dumps(names)+"\nconst COUNTS: Dictionary = "+json.dumps(dict(counts))+"\n",encoding="utf8",newline="\n")
# Independent assertion: all additional *solid buildings* fit their exact
# parcel and never cross another certified building or legacy obstacle.
for i,s in enumerate(structures):
    a=vec(s["min"]);b=vec(s["max"]);q=plan["parcels"][s["owner"]]["rect"]
    assert a[0]>=q[0]-.01 and a[2]>=q[1]-.01 and b[0]<=q[2]+.01 and b[2]<=q[3]+.01,(s,q)
    for c,d,k,j in solids:
        if j==s["owner"] and k==s["kind"] and np.max(abs(c-a))<.001:continue
        assert not clash(a,b,c,d,-.03),(s,k,j,c,d)
print("URBAN_FABRIC",len(names),"batches",len(structures),"low buildings",len(sources),"lamps",dict(counts),flush=True)
