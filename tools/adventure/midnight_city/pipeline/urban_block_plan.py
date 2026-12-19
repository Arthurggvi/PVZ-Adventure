"""Authored block plan for Midnight City. All dimensions are in world metres.
Road reservation -> block -> parcel -> fixed frontages. No relocation on collision.
The layout, traffic, verification and light bake share one generated contract.
"""
import json, math, struct
from pathlib import Path
import numpy as np
from PIL import Image
from build_world3d_geometry import Mesh, STONE, GLASS, RIBBON, INDUSTRIAL, RESIDENTIAL, LANDMARK, TRIM, STRIP, BEACON, STEEL, VENT
from build_cinematic_city import ROOT, actual_bounds, CITY_Y
import neon_district as Neon
import foreground_assets as Foreground
import foreground_precincts as Precinct

PERIOD=1800.
CORRIDORS=(-820,-530,-260,60,350,640)
CROSSINGS=CORRIDORS[::2]
RAMPS=CORRIDORS[1::2]
# In travel order (world x moves right), each band has its own land use.
DISTRICTS=("finance","hotel","media","technology","civic","hotel")
THEME={"finance":0,"hotel":3,"media":1,"technology":2,"civic":3}
# Positive z is street-facing. Horizontal streets are deliberately reserved.
ROWS=(("front",-202,-88),("inner",-302,-224),("rail",-450,-336),
      ("core",-586,-474),("deep",-733,-610))
STREETS=(-213,-462,-598)
BRICK=25; CONCRETE=26; CURTAIN=27; ZINC=28; LIMESTONE=29; SHOP=30; OPAQUE_GLASS=31
STONE_C=(.72,.66,.56,1); BRICK_C=(.64,.46,.38,1)
METAL_C=(.49,.57,.63,1); GLASS_C=(.42,.57,.63,1)
DARK=(.25,.29,.32,1)
def box(m,x,y,z,w,h,d,k,c,seed=.23):
    m.box(x,y,z,w,h,d,k,seed,c)
def slab(m,x,y,z,w,d,c=STONE_C,k=CONCRETE):
    box(m,x,y,z,w,.36,d,k,c)
def strip(m,x,y,z,w,h=.10,c=(1,.66,.32,1)):
    box(m,x,y,z,w,h,.11,STRIP,c)
def facade(m,x,y,z,w,h,d,k,c):
    m.tower(x,y,z,w,h,d,.6,k,.33,c)
def rooftop(m,x,z,y,w,d,k=ZINC):
    box(m,x-w*.19,y+2,z-d*.10,w*.29,4,d*.35,k,METAL_C)
    for i in (-1,1):
        box(m,x+i*w*.25,y+.8,z+d*.16,3,1.6,2,VENT,METAL_C)
        m.cylinder(x+i*w*.24,y+4,z-d*.22,.12,8,STEEL,.2,METAL_C,8)
def street_base(m,w,d,kind,c,shop=True):
    box(m,0,1.0,0,w,2,d,CONCRETE,STONE_C)
    box(m,0,4.1,0,w-.6,4.2,d-.4,kind,c)
    if shop:
        for x in np.arange(-w/2+3,w/2-1,5.5):
            box(m,float(x),3.85,d/2+.12,4.5,3.3,.22,SHOP,(.65,.57,.46,1),.1+float(x)%1)
            box(m,float(x)-2.48,4.0,d/2+.38,.4,4.7,.76,kind,c)
        slab(m,0,6.1,d/2+.8,w,2.0,c,kind)
        strip(m,0,5.82,d/2+1.75,w-.8,.10)
    slab(m,0,6.4,0,w+.2,d+.2,c,kind)
def housing():
    m=Mesh(); w=68; d=40
    street_base(m,w,d,BRICK,BRICK_C)
    for j,(x,h) in enumerate([(-25,26),(-8,37),(9,31),(25,43)]):
        ww=16.1;dd=d-5-(j%2)*3
        facade(m,x,6.6,-1,ww,h-6.6,dd,RESIDENTIAL,(.66,.64,.57,1))
        for y in np.arange(9,h-1,3.1):
            for dx in (-4.1,4.1):
                box(m,x+dx,float(y),dd/2-.05,5.7,.24,1.7,CONCRETE,STONE_C)
                box(m,x+dx,float(y)+.65,dd/2+.73,5.7,.75,.10,ZINC,DARK)
                box(m,x+dx+1.6,float(y)+1,dd/2+.21,.9,.7,.65,VENT,METAL_C)
        for dx in (-7.5,7.5):
            box(m,x+dx,(6.6+h)/2,dd/2-.28,.48,h-6.6,.54,BRICK,BRICK_C)
        slab(m,x,h,0,ww+.5,dd+.6,BRICK_C,BRICK); rooftop(m,x,-1,h,ww,dd)
    m.write("metro_block_housing")
def shophouse():
    m=Mesh(); w=72;d=38;street_base(m,w,d,LIMESTONE,STONE_C)
    for j in range(6):
        x=-30+j*12; h=(15,22,19,26,17,21)[j]
        box(m,x,(6.6+h)/2,0,11.8,h-6.6,d-1,BRICK,BRICK_C)
        facade(m,x,7,0,10.2,h-8,d+.08,RESIDENTIAL,(.67,.51,.40,1))
        for y in np.arange(9,h-1,3.3):
            slab(m,x,float(y),d/2+.42,10.4,1.9,STONE_C,LIMESTONE)
            box(m,x+3.4,float(y)+.6,d/2+1.16,2.3,.7,.1,ZINC,DARK)
            box(m,x-4.6,float(y)+.9,d/2+.2,.85,.65,.6,VENT,METAL_C)
        slab(m,x,h,0,12,d+.4,STONE_C,LIMESTONE)
        box(m,x+2,h+1.2,-5,4,2.4,8,ZINC,METAL_C)
    m.write("metro_block_shops")
def financial():
    m=Mesh(); w=76; d=56
    street_base(m,w,d,LIMESTONE,STONE_C)
    facade(m,0,6.6,0,w-1,16,d-.4,LIMESTONE,STONE_C)
    for x in np.arange(-34,35,7.5):
        box(m,float(x),14,d/2+.6,1.15,15.4,1.2,LIMESTONE,STONE_C)
        box(m,float(x)+3.3,14,d/2+.22,4.8,10.6,.20,OPAQUE_GLASS,GLASS_C)
    slab(m,0,22.7,0,w+.5,d+.8,STONE_C,LIMESTONE)
    for x,h,ww,dd in [(-19,96,32,38),(21,65,27,34)]:
        facade(m,x,22.9,-5,ww,h-22.9,dd,RIBBON,(.61,.56,.49,1))
        for dx in np.arange(-ww/2+2,ww/2,5.0):
            box(m,x+float(dx),(22.9+h)/2,dd/2-4.4,.65,h-22.9,1.15,LIMESTONE,STONE_C)
        for y in (31,h-3):
            slab(m,x,y,-5,ww+.8,dd+.8,STONE_C,LIMESTONE)
        facade(m,x,h,-5,ww*.65,7,dd*.72,LIMESTONE,STONE_C)
        rooftop(m,x,-5,h+7,ww*.65,dd*.72)
    m.write("metro_block_finance")
def offices():
    m=Mesh(); w=73;d=48
    street_base(m,w,d,CURTAIN,GLASS_C)
    facade(m,0,6.6,-2,w-1,10,d-3,CURTAIN,GLASS_C)
    for x,h,ww,dd in [(-19,103,29,35),(20,136,31,37)]:
        facade(m,x,16.8,-5,ww,h-16.8,dd,GLASS,GLASS_C)
        for xx in np.arange(-ww/2+1.2,ww/2,3.1):
            box(m,x+float(xx),(16.8+h)/2,dd/2-4.7,.15,h-16.8,.28,ZINC,METAL_C)
        for y in np.arange(21,h,13.2):
            slab(m,x,float(y),-5,ww+.24,dd+.25,METAL_C,ZINC)
        slab(m,x,h,-5,ww+.6,dd+.6,METAL_C,ZINC)
        rooftop(m,x,-5,h,ww,dd)
    m.write("metro_block_offices")
def industry():
    m=Mesh(); w=76;d=49
    street_base(m,w,d,CONCRETE,(.61,.58,.53,1),False)
    facade(m,0,6.6,-1,w-1,17,d-1,ZINC,METAL_C)
    for x in (-25,-8,11,29):
        box(m,x,14,d/2+.12,11,9,.24,VENT,DARK)
        for y in (10,14,18):
            box(m,x,y,d/2+.48,11.6,.18,.60,ZINC,METAL_C)
    slab(m,0,24.0,0,w,d+.4,METAL_C,ZINC)
    for x,h,r in [(-24,39,6),(0,53,8),(24,44,5)]:
        m.cylinder(x,(24+h)/2,-4,r,h-24,ZINC,.13,METAL_C,24)
        m.cylinder(x,h,-4,r+.3,.6,ZINC,.2,METAL_C,24)
        m.cylinder(x,h+4,-4,r*.37,8,VENT,.2,DARK,16)
        m.beam((x,26,-4),(x,26,d/2+1.1),.9,STEEL,.2,METAL_C)
        m.beam((x,26,d/2+1.1),(x,6,d/2+1.1),.9,STEEL,.2,METAL_C)
        strip(m,x,19,d/2+.63,4,.13,(1,.3,.10,1))
    m.write("metro_block_industry")
def skyline():
    # Joined podium / massing, with real crown and gaps. No random tower rows.
    for i in range(4):
        m=Mesh(); w=102; d=66
        box(m,0,5,0,w,10,d,CONCRETE,(.53,.57,.60,1))
        for j,(x,ww,h) in enumerate([(-33,29,112+18*i),(0,27,150+20*((i+1)%4)),(33,29,92+14*((i+2)%4))]):
            k=(GLASS,RIBBON,RESIDENTIAL,INDUSTRIAL)[(i+j)%4]
            facade(m,x,10,-4+j*4,ww,h-10,42,k,(.55,.59,.63,1))
            facade(m,x,h,-4+j*4,ww*.67,9+(j%2)*6,29,CONCRETE,(.52,.55,.59,1))
            slab(m,x,h-2,-4+j*4,ww+.5,42.5,METAL_C,ZINC)
        m.write(f"metro_far_block_{i}")
def street(id,length):
    m=Mesh();d=15
    box(m,0,.025,0,length,.05,d,20,(.22,.24,.27,1))
    for z in (-7.0,7.0):
        box(m,0,.11,z,length,.22,1.8,LIMESTONE,STONE_C)
        box(m,0,.15,z*.84,length,.04,.12,21,(.70,.66,.55,1))
    for x in np.arange(-length/2+4,length/2-2,8):
        box(m,float(x),.06,0,3.1,.02,.12,21,(.73,.69,.61,1))
    m.write(id)
def landmarks():
    # Three skyline monuments are purpose-built at their visible height,
    # rather than squash an unrelated skyscraper into a parcel.
    m=Mesh();w=72;d=53
    street_base(m,w,d,LIMESTONE,STONE_C)
    facade(m,0,6.6,0,66,19,48,LIMESTONE,STONE_C)
    facade(m,0,25.6,-3,47,157,36,CONCRETE,(.57,.51,.42,1))
    for x in (-21.0,21.0):
        box(m,x,104,15.6,2.0,156,1.4,LIMESTONE,STONE_C)
    facade(m,0,182.6,-3,38,22,30,CONCRETE,(.55,.49,.39,1))
    facade(m,0,204.6,-3,21,12,19,LIMESTONE,STONE_C)
    # Monumental integrated vertical shaft, visible from the actual route.
    box(m,0,106,15.45,1.4,156,.30,19,(1,.78,.31,1))
    box(m,0,193.5,12.3,1.4,20,.25,19,(1,.78,.31,1))
    for y in (34,47,60,78,105,118,153,169,179,197):
        box(m,0,y,15.6,44,.44,.22,33,(1,.76,.32,1))
        for x in (-22.3,22.3):
            box(m,x,y,-3,.25,.44,35,33,(1,.76,.32,1))
    for x in (-14,14):
        box(m,x,15,24.3,1.5,16,.28,19,(1,.65,.20,1))
    m.cylinder(0,224,-3,.30,15,STEEL,.2,METAL_C,12)
    box(m,0,231.7,-3,.55,.42,.55,BEACON,(1,.15,.04,1))
    m.write("metro_hero_gold")
    m=Mesh()
    street_base(m,70,53,CONCRETE,STONE_C)
    facade(m,0,6.6,0,64,15,49,CONCRETE,(.48,.54,.54,1))
    for x,h,ww in [(-12,198,33),(19,145,24)]:
        facade(m,x,21.6,-3,ww,h-21.6,38,32,(.24,.55,.42,1))
        for xx in (-ww/2+.5,ww/2-.5):
            box(m,x+xx,(21.6+h)/2,16.3,.7,h-21.6,1.4,ZINC,METAL_C)
        for y in (39,83,122,159):
            if y<h-3:
                slab(m,x,y,-3,ww+.7,39,METAL_C,ZINC)
        facade(m,x,h,-3,ww*.75,11,28,CONCRETE,(.42,.49,.50,1))
        box(m,x,h+5,11.25,ww*.64,.48,.30,19,(.25,1,.55,1))
        box(m,x,h+12,-3,.5,.4,.5,BEACON,(1,.2,.08,1))
    box(m,1,68,-3,26,6,30,OPAQUE_GLASS,GLASS_C)
    m.write("metro_hero_signal")
    m=Mesh()
    street_base(m,78,58,LIMESTONE,STONE_C)
    facade(m,0,6.6,0,69,25,52,CONCRETE,STONE_C)
    for x,w,h in [(-21,22,117),(21,22,141),(0,28,183)]:
        facade(m,x,31.6,-3,w,h-31.6,40,RIBBON,(.52,.56,.61,1))
        for xx in (-w*.39,w*.39):
            box(m,x+xx,(31.6+h)/2,17.5,.88,h-31.6,1.1,LIMESTONE,STONE_C)
        facade(m,x,h,-3,w*.65,15,30,CURTAIN,GLASS_C)
        slab(m,x,h+15,-3,w*.72,31,METAL_C,ZINC)
        box(m,x,h+15.4,-3,.45,.44,.45,BEACON,(1,.2,.08,1))
    for y in (39,78,113,152):
        box(m,0,y,17.6,1.2,2.0,.22,19,(.80,.89,1,1))
    m.write("metro_hero_civic")

def avenue(id,length,road_width,walk):
    m=Mesh();half=road_width*.5
    box(m,0,.025,-length/2,road_width,.05,length,20,(.19,.21,.23,1))
    # Sidewalks and fixtures stop at collector junctions.
    holes=sorted((z+77-8.0,z+77+8.0) for z in STREETS if -length<z+77<0)
    segments=[];last=-length
    for lo,hi in holes:
        if lo>last:segments.append((last,lo))
        last=hi
    if last<0:segments.append((last,0))
    for side in (-1,1):
        x=side*(half+walk*.5)
        for lo,hi in segments:
            box(m,x,.12,(lo+hi)/2,walk,.24,hi-lo,LIMESTONE,STONE_C)
        for z in range(-18,-int(length),-32):
            if any(lo-2<z<hi+2 for lo,hi in holes):continue
            m.cylinder(x,3.1,z,.095,6.2,STEEL,.2,METAL_C,8)
            m.beam((x,5.9,z),(x*.74,6.3,z),.12,STEEL,.2,METAL_C)
            box(m,x*.74,6.2,z,.72,.11,.43,STRIP,(1,.76,.42,1))
    for z in range(-4,-int(length),-8):
        if any(lo<z<hi for lo,hi in holes):continue
        for x in (-road_width*.18,road_width*.18):
            box(m,x,.06,z,.1,.018,3.2,21,(.75,.73,.64,1))
    m.write(id)
def landmark_avenue():
    avenue("metro_landmark_avenue",526,20,2)
    avenue("metro_lower_avenue",660,13.4,1.5)
    m=Mesh()
    box(m,0,.05,0,52,.10,7.5,LIMESTONE,STONE_C)
    for x in (-23,-16,16,23):
        box(m,x,.5,0,.55,1.0,.55,ZINC,METAL_C)
        box(m,x,.96,0,.46,.13,.46,STRIP,(1,.75,.45,1))
    m.write("metro_landmark_plaza")

def build_models():
    from metropolitan_architecture import build_premium
    from metropolitan_media import build_media
    build_premium()
    build_media()
    for f in (shophouse,landmark_avenue):f()
    Foreground.build()
    Precinct.build()

def wall_section(entry,y,z,side):
    """Return the extreme intersection of actual facade triangles along X."""
    path=ROOT/"assets/adventure/midnight_city/world3d"/(entry["id"]+".glb")
    raw=path.read_bytes();n=struct.unpack_from("<I",raw,12)[0]
    doc=json.loads(raw[20:20+n]);buf=memoryview(raw)[28+n:]
    prim=doc["meshes"][0]["primitives"][0]
    def read(idx,n,dtype):
        a=doc["accessors"][idx];v=doc["bufferViews"][a["bufferView"]]
        return np.frombuffer(buf,dtype=dtype,count=a["count"]*n,offset=v.get("byteOffset",0)+a.get("byteOffset",0)).reshape(-1,n)
    vertices=read(prim["attributes"]["POSITION"],3,"<f4")*np.asarray(entry["s"])+np.asarray(entry["p"])
    triangles=vertices[read(prim["indices"],1,"<u4").reshape(-1,3)]
    a=triangles[:,0];u=triangles[:,1]-a;v=triangles[:,2]-a
    det=u[:,1]*v[:,2]-u[:,2]*v[:,1]
    good=abs(det)>1e-6
    a=a[good];u=u[good];v=v[good];det=det[good]
    t=((y-a[:,1])*v[:,2]-(z-a[:,2])*v[:,1])/det
    q=(u[:,1]*(z-a[:,2])-u[:,2]*(y-a[:,1]))/det
    ok=(t>=-1e-5)&(q>=-1e-5)&(t+q<=1.00001)
    xx=a[ok,0]+u[ok,0]*t[ok]+v[ok,0]*q[ok]
    if len(xx)==0:raise ValueError(("No actual facade section",entry["id"],y,z))
    return float(np.max(xx) if side>0 else np.min(xx))

def create_plan():
    buildings=[]; infra=[]; sources=[]; parcels=[]; blocks=[]; boxes=[]; cache={}
    def bounds(id):
        if id not in cache:cache[id]=actual_bounds(id)
        return cache[id]
    def infrastructure(id,x,y,z,sc=(1,1,1),mask=2):
        infra.append(dict(id=id,p=[x,y,z],s=list(sc),mask=mask))
    cuts=[-PERIOD/2]+list(CORRIDORS)+[PERIOD/2]
    intervals=[]
    for j,(a,b) in enumerate(zip(cuts,cuts[1:])):
        left=a+(44 if a in RAMPS else 14 if a in CORRIDORS else 2)
        right=b-(14 if b in CORRIDORS else 2)
        if right-left>40:intervals.append((j,left,right))
    vistas={j:round((l+r)/2,2) for j,l,r in intervals if j in (1,2,3,4,5) and r-l>170}
    # Reserve real urban avenues leading to landmarks and a widened plaza.
    for x in vistas.values():
        infrastructure("metro_landmark_avenue",x,CITY_Y,-77)
        infrastructure("metro_landmark_plaza",x,CITY_Y,-606.9)
    for x in range(-888,900,24): infrastructure("metro_parallel_span",x,-5,-72)
    for x in CORRIDORS: infrastructure("metro_lower_avenue",x,CITY_Y,-77)
    for i,x in enumerate(CROSSINGS):
        infrastructure(("metro_cross_span","metro_cross_truss","metro_cross_rib")[i],x,Foreground.DECK,-55,mask=8)
        # An elevated road and all of its supports/approaches are rendered
        # by one camera. No object is split at an arbitrary z threshold.
        infrastructure("metro_cross_portal",x,0,-79,mask=2)
        infrastructure("metro_cross_pier",x,0,-31,mask=8)
        infrastructure("metro_cross_approach",x,0,0,mask=2)
        infrastructure("metro_cross_near",x,0,0,mask=8)
        infrastructure("metro_cross_support_far",x,0,0,mask=2)
        infrastructure("metro_cross_support_near",x,0,0,mask=8)
    for x in RAMPS: infrastructure("metro_ramp",x,0,-72)
    # Precincts own the selected legacy poles, tower anchors and new close assets.
    Precinct.install_into(infra)
    # The opposite frontage exists in world coordinates behind the cameras.
    # It participates in actual baked reflection rays; it is not a painted
    # highlight on the visible facade. Leave the expressway and ramps clear.
    for i,x in enumerate(range(-840,900,120)):
        scale=.64+(i%3)*.07
        infrastructure(f"metro_skyline_{(i*5+1)%12:02}",x,CITY_Y,75+(i%2)*25,(scale,scale,scale),mask=2)
    # The physical rail line is part of the same city period. Pillars are
    # relocated along the beam at build time to keep all avenues traversable.
    avenue_width={x:8.0 for x in CORRIDORS}
    avenue_width.update({x:12.0 for x in vistas.values()})
    junction_width={x:6.7 for x in CORRIDORS}
    junction_width.update({x:10.0 for x in vistas.values()})
    street_centers=sorted(avenue_width)
    rail_spans=list(range(-882,900,36))
    rail_supports=[]
    for x in rail_spans:
        allowed=[x+d for d in (0,-9,9,-18,18,-24,24)
            if all(abs((x+d-c+PERIOD/2)%PERIOD-PERIOD/2)>w+4 for c,w in avenue_width.items())
            and all(abs(x+d-q)>17 for q in rail_supports)]
        if allowed:rail_supports.append(allowed[0])
    assert max(np.diff(sorted(rail_supports)+[rail_supports[0]+PERIOD]))<=72
    # Cross avenues and collectors meet on the ground without overlapping
    # paved surfaces or street furniture.
    cuts2=[-PERIOD/2]+street_centers+[PERIOD/2]
    for z in STREETS:
        for j,(a,b) in enumerate(zip(cuts2,cuts2[1:])):
            a+=junction_width.get(a,0);b-=junction_width.get(b,0)
            if b-a<2:continue
            id=f"metro_collector_{j}"
            if z==STREETS[0]:street(id,b-a)
            infrastructure(id,(a+b)/2,CITY_Y,z)
    infra_bounds=[]
    for e in infra:
        lo,hi=bounds(e["id"]);p=np.array(e["p"]);s=np.array(e["s"])
        infra_bounds.append((p+lo*s,p+hi*s,e["id"]))
    def overlap(a,b,c,d,tol=.05):
        shift=round(((a[0]+b[0])-(c[0]+d[0]))/(2*PERIOD))*PERIOD
        off=np.array([shift,0,0])
        return np.all(np.minimum(b,d+off)-np.maximum(a,c+off)>tol)
    def lt_for(id,theme):
        return 0 if id=="metro_mega_gold" else 1 if id=="metro_mega_signal" else 3 if id in ("metro_mega_civic","metro_mega_gateway") else 2
    ad_colors={}
    def ad_color(name):
        if name not in ad_colors:
            art=ROOT/"assets/adventure/midnight_city"
            path=art/"cinema/gallery_after_hours.webp" if name=="gallery" else art/"world3d"/f"metro_ad_{name}.webp"
            rgb=np.asarray(Image.open(path).convert("RGB").resize((64,36)),np.float32)/255.
            avg=np.mean(rgb**2.2,axis=(0,1))
            ad_colors[name]=(avg/max(float(np.max(avg)),.001)).tolist()
        return ad_colors[name]
    def lot(id,l,r,back,front,h,theme,block,hero=False,setback=1.0):
        lo,hi=bounds(id); size=hi-lo
        target=h/size[1]
        sx=(r-l-2.0)/size[0];sz=(front-back-setback-1.0)/size[2]
        scale=np.ones(3)*min(sx,sz,target)
        p=np.array([(l+r)/2-(lo[0]+hi[0])*scale[0]/2,CITY_Y-lo[1]*scale[1],front-setback-hi[2]*scale[2]])
        a=p+lo*scale;b=p+hi*scale
        assert a[0]>=l and b[0]<=r and a[2]>=back and b[2]<=front
        for c,d,k in infra_bounds:
            if overlap(a,b,c,d):raise ValueError(("road reservation",block,id,k,a,b,c,d))
        for c,d in boxes:
            if overlap(a,b,c,d,-.65):raise ValueError(("parcel overlap",block,id,a,b,c,d))
        i=len(buildings)
        parcels.append(dict(block=block,rect=[l,back,r,front],building=i,setback=setback))
        ad=""
        if id=="metro_premium_media":
            ads={"finance":("aurum","gallery"),"hotel":("aurel","gallery","nocturne"),"media":("gallery","prism","nocturne","aurum"),"technology":("prism","orbital"),"civic":("nocturne","aurum")}
            district=block.split("_",1)[0]
            choices=ads.get(district,("gallery","orbital"))
            ad=("prism" if block=="media_3_front_0" and not any(q.get("ad")=="prism" for q in buildings) else "aurum" if block=="media_3_front_0" else "orbital" if block=="media_3_front_1" else choices[(sum(ord(c) for c in block)+i)%len(choices)])
        elif id=="metro_premium_arcade":ad="transit"
        buildings.append(dict(id=id,p=p.round(5).tolist(),s=scale.tolist(),theme=theme,ad=ad,
            live=((id=="metro_premium_media" and block=="media_3_front_0" and not any(q.get("live",False) and q["block"]==block for q in buildings)) or (id=="metro_premium_arcade" and block.startswith("civic_5_front_"))),
            bounds=(b-a).tolist(),mesh_min=lo.tolist(),mesh_max=hi.tolist(),hero=hero,block=block,visual_district="neon" if Neon.contains(p[0]) else block.split("_",1)[0]))
        boxes.append((a,b))
        def source(x,y,z,r,e,haze,th=theme,beam=0,media=False):
            value=dict(p=[float(x),float(y),float(z)],theme=th,radius=r,energy=e,haze=haze,owner=i,beam=beam,media=media)
            if media and ad:value["rgb"]=ad_color(ad)
            elif Neon.contains(x):value["rgb"]=Neon.fixture_rgb(x,y,th)
            sources.append(value)
        # Fixture radiance is attached to each real lobby/canopy and tower.
        # Use neutral/cool architectural fill plus limited warm interiors,
        # not a district-sized colour volume.
        x=(a[0]+b[0])/2;z=b[2];height=b[1]-a[1]
        for dx in (-.27,0,.27):
            source(x+(b[0]-a[0])*dx,CITY_Y+8*scale[1],z+3,26,3.6,.004,0)
        if id.startswith("metro_premium_"):
            source(x,CITY_Y+31*scale[1],z+4,36,2.4,.006,3)
        if id=="metro_premium_media":
            source(x,CITY_Y+29*scale[1],z+4,49,5.0,.014,3)
        # Road-facing architectural luminaires use the real high-level
        # lantern / LED coordinates. Area-emitter quadrature, +Z forward.
        if id.startswith("metro_premium_") and "_front_" in block:
            family=id.removeprefix("metro_premium_")
            fixture={"office":(23,22.4,.39,3,1.0),"deco":(24,22.4,.31,0,1.50),
                "hotel":(22,19.2,.28,0,1.22),"civic":(28,20.5,.31,3,1.12),
                "media":(29,24.3,.27,3,1.65),"arcade":(29,21.6,.28,3,1.4),"slender":(29,17.0,.27,3,.70),"promenade":(45,17.7,.31,0,1.50),"oblique":(29,14.0,.26,0,.75)}[family]
            yy,zz,dx,tone,intensity=fixture
            if block.startswith("hotel_2_"):intensity*=.44
            elif block.startswith("finance_"):intensity*=.53
            elif block.startswith("media_3_"):intensity*=1.25
            # Offset in front of the actual emitting geometry, not the
            # entire model envelope. Radius is a falloff scale, not a cutoff.
            for side in (-1,1):
                source(x+side*(b[0]-a[0])*dx,float(p[1]+yy*scale[1]),float(p[2]+zz*scale[2]+.6),
                       65,8.0*intensity,.019*intensity,tone,1,family=="media")
            if family=="media":
                source(x,float(p[1]+31.5*scale[1]),float(p[2]+24.5*scale[2]+.7),100,13.0,.026,3,1,True)
        if id=="metro_premium_arcade" and buildings[i].get("live"):
            source(x,float(p[1]+50.8*scale[1]),float(p[2]+20.8*scale[2]),90,12.,.024,3,1,True)
        if hero:
            tone=lt_for(id,theme)
            source(x,CITY_Y+45,z+9,82,7.2,.025,tone)
            source(x,CITY_Y+85,z+4,72,5.0,.015,tone)
            source(x,CITY_Y+height*.62,z+4,58,3.0,.006,tone)
            if id=="metro_mega_signal":
                source(x,float(p[1]+185*scale[1]),z+6,112,10,.065,1)
        return i
    # An expressway THROUGH the core: high-grade tower bases dominate the
    # front row, while intentional gaps align a view with each monument.
    for j,L,R in intervals:
        district=DISTRICTS[(j-1)%len(DISTRICTS)];th=THEME[district]
        vista=vistas.get(j)
        for ri,(row,back,front) in enumerate(ROWS):
            if vista is None:
                segments=[(L,R,False)]
            elif ri<4:
                half=((46,65,82,92) if j in (1,2,5) else (24,48,65,76))[ri]
                segments=[(L,vista-half,False),(vista+half,R,False)]
            else:
                half=min(80.,(R-L)*.40)
                segments=[(L,vista-half,False),(vista-half,vista+half,True),(vista+half,R,False)]
            for si,(left,right,hero_site) in enumerate(segments):
                if right-left<18:continue
                block=f"{district}_{j}_{row}_{si}"
                blocks.append(dict(id=block,district=district,rect=[left,back,right,front],row=row,landmark=hero_site))
                n=1 if hero_site else max(1,round((right-left)/(58 if ri==0 else 68 if ri==1 else 88)))
                for k in range(n):
                    l=left+(right-left)*k/n; r=left+(right-left)*(k+1)/n
                    idx=(j*3+si*5+k+ri*2)
                    if hero_site:
                        id={"finance":"metro_mega_gold","hotel":"metro_mega_signal","media":"metro_mega_civic","technology":"metro_mega_energy","civic":"metro_mega_gateway"}[district]
                        h={"finance":455,"hotel":480,"media":449,"technology":470,"civic":410}[district]
                        lt=lt_for(id,th);setback=2.5
                    elif ri==0:
                        catalogs={
                            "finance":("metro_premium_deco","metro_premium_office","metro_premium_deco","metro_premium_hotel"),
                            "hotel":("metro_premium_hotel","metro_premium_deco","metro_premium_office","metro_premium_civic"),
                            "media":("metro_premium_media","metro_premium_media","metro_premium_hotel","metro_premium_media"),
                            "technology":("metro_premium_office","metro_premium_civic","metro_premium_office","metro_premium_media"),
                            "civic":("metro_premium_arcade","metro_premium_deco","metro_premium_civic","metro_premium_office")}
                        id=catalogs[district][idx%4]
                        if district=="media" and si==0 and k==n-1:id="metro_premium_media"
                        if district=="civic" and si==0 and k==n-1:id="metro_premium_arcade"
                        # Foreground facade remains a major visual element,
                        # but is recessed from the curb to expose side streets.
                        h=108+(idx%4)*15;lt=th
                        linked=block in ("media_3_front_0","technology_4_front_0","hotel_6_front_0")
                        if district=="finance":
                            id="metro_premium_promenade" if (k+si)%2==0 else "metro_premium_slender"
                            setback=37+(idx%3)*6
                        elif district=="hotel" and not linked:
                            id="metro_premium_slender" if (k+si)%2==0 else id
                            setback=38+(idx%3)*5
                        elif district=="media":
                            setback=24+(idx%3)*6 if linked else 34+(idx%3)*5
                        elif linked:
                            setback=25+(idx%3)*5
                        else:
                            if (k+si)%2==0:id="metro_premium_slender"
                            setback=34+(idx%3)*7
                        # A limited number of intentional viewing terraces:
                        # open gaps are occupied by low civic retail structures
                        # with authentic podium scale, not residential sprawl.
                        if not linked and j in (1,2,5) and (k+si)%2==0:
                            id="metro_reveal_podium";h=25;setback=16
                        elif not linked and id=="metro_premium_slender":
                            setback=max(setback,48)
                    elif ri==1:
                        catalogs={
                            "finance":("metro_premium_deco","metro_premium_office","metro_premium_civic"),
                            "hotel":("metro_premium_hotel","metro_premium_office","metro_premium_civic"),
                            "media":("metro_premium_media","metro_premium_civic","metro_premium_hotel"),
                            "technology":("metro_premium_office","metro_premium_civic","metro_premium_office"),
                            "civic":("metro_premium_arcade","metro_premium_office","metro_premium_deco")}
                        id=catalogs[district][idx%3]
                        if district=="hotel" and j==2 and si==1 and k==0:id="metro_block_shops"
                        h=32 if id=="metro_block_shops" else 150+(idx%4)*19
                        lt=th;setback=12.0+(idx%3)*5.0
                        if j in (1,2,5) and (si+k)%2==1:
                            id="metro_premium_slender";h=132+(idx%3)*12;setback=21.
                        elif j in (1,2,5) and (si+k)%2==0:
                            id="metro_reveal_podium";h=25;setback=9.
                    else:
                        # Mid-city structures have deliberately varied widths,
                        # silhouettes and height envelopes, not identical rows.
                        id=f"metro_skyline_{(idx*5+ri*3)%12:02}"
                        h=175+ri*20+(idx%5)*18;lt=th;setback=5+(idx%3)*4
                        if (j==1 and si==1 and ri in (2,3)) or (j==2 and si==0 and ri==2):
                            id="metro_district_divider";h=245;setback=3.
                    # Narrower high-rise shafts create alternating apertures
                    # through the normal office blocks while retaining city
                    # height and the commercial/skywalk anchor parcels.
                    if ri==0 and not hero_site:
                        if (j==2 and si==1) or (j==4 and si==1 and k==0):
                            id="metro_premium_oblique";setback=46.;h=max(110,h)
                        elif j==6 and k>=2:
                            id="metro_premium_oblique" if k%2==0 else "metro_premium_slender"
                            setback=51.;h=max(108,h)
                        elif j==3 and si==1 and k==0:
                            id="metro_premium_oblique";setback=44.;h=128.
                    elif ri==1 and j in (0,3,4,6):
                        id="metro_premium_slender" if (j+k+si)%2 else "metro_premium_oblique"
                        h=135+(idx%3)*10;setback=23.
                    # Three distinct spatial rhythms, expressed as physical
                    # parcels rather than a camera-time colour treatment:
                    # towering canyon walls, recessed city apertures, and
                    # open viewing terraces. Protect the two live-media sites
                    # and the three real skywalk anchor pairs.
                    if ri==0 and not hero_site:
                        if j in (1,2) and si==1:
                            id="metro_district_divider";h=245 if j==1 else 260;setback=9.
                        elif j==0:
                            id="metro_premium_slender";h=195;setback=8.
                        elif j==3 and si==1 and k==0:
                            id="metro_reveal_podium";h=20;setback=13.
                        elif j==3 and si==1 and k==1:
                            id="metro_premium_media";h=165;setback=13.
                        elif j==4 and si==1 and k==0:
                            id="metro_reveal_podium";h=19;setback=16.
                        elif j==4 and si==1 and k==1:
                            id="metro_premium_slender";h=91;setback=59.
                        elif j==6 and k>=2:
                            id="metro_premium_oblique" if k%2==0 else "metro_premium_slender"
                            h=198 if k%2==0 else 225;setback=11.+(k%2)*8.
                    elif ri==1 and j==4:
                        # The lower terrace opens a real view into the
                        # second/third ranks of towers and ground avenues.
                        id="metro_reveal_podium";h=28;setback=18.
                    lot(id,l,r,back,front,h,lt,block,hero_site,setback)
    # Dense, varied distant clusters with occasional taller silhouettes.
    # Height remains below the local monuments; never repeat a 3-tower comb.
    for row,(back,front) in enumerate(((-975,-784),(-1225,-1000),(-1475,-1250))):
        n=15
        for k in range(n):
            l=-900+k*PERIOD/n+2;r=-900+(k+1)*PERIOD/n-2
            district=DISTRICTS[(k//3)%len(DISTRICTS)];th=THEME[district]
            block=f"skyline_{row}_{k}"
            blocks.append(dict(id=block,district=district,rect=[l,back,r,front],row="skyline"))
            lot(f"metro_skyline_{(k*5+row*7)%12:02}",l,r,back,front,
                200+row*23+((k*7+row*3)%5)*25,th,block,False,8+(k%3)*8)
    # Actual backlit urban core: two flanking luminous industrial/finance
    # structures behind each golden monument. They sit in a reserved
    # 51m strip behind the deep parcels, not on a sky plane.
    for i,entry in enumerate(buildings):
        if not entry["hero"]:continue
        a,b=boxes[i];cx=(a[0]+b[0])*.5
        if entry["id"]=="metro_mega_gold":
            for side in (-1,1):
                x=cx+side*83.0;z=-757.5
                infrastructure("metro_halo_works",x,CITY_Y,z,(1.,1.,1.))
                lo,hi=bounds("metro_halo_works")
                q=np.array([x,CITY_Y,z]);aa=q+lo;bb=q+hi
                assert all(not overlap(aa,bb,c,d) for c,d in boxes)
                assert all(not overlap(aa,bb,c,d) for c,d,_ in infra_bounds)
                infra_bounds.append((aa,bb,"metro_halo_works"))
                # Area-emitter quadrature. Front of the physical luminous
                # panel, behind the monument, 50m+ from its rear face.
                for dx in (-17.,0.,17.):
                    for yy in (63.,111.,151.):
                        sources.append(dict(p=[x+dx,CITY_Y+yy,z+8.5],theme=0,
                            rgb=[1.,.35,.055],radius=110.,energy=15.,haze=.155,owner=-1,beam=0,media=False))
        elif entry["id"]=="metro_mega_signal":
            # Cool street-canyon source at real street lantern elevation;
            # green remains concentrated on the physical signal tower.
            for side in (-1,1):
                for zz in (-355.,-440.,-515.):
                    sources.append(dict(p=[cx+side*12,CITY_Y+35,zz],theme=3,
                          rgb=[.22,.48,1.],radius=85.,energy=7.,haze=.072,owner=-1,beam=0,media=False))
    from metropolitan_architecture import skywalk
    for style,block_name in enumerate(("media_3_front_0","technology_4_front_0","hotel_6_front_0")):
        group=[i for i,b in enumerate(buildings) if b["block"]==block_name]
        if len(group)<2:raise ValueError(("Missing skywalk anchors",block_name))
        ia,ib=group[:2]
        left,right=buildings[ia],buildings[ib]
        a,b=boxes[ia];c,d=boxes[ib]
        zlo,zhi=max(a[2],c[2]),min(b[2],d[2])
        height=4.8;depth=4.4
        found=False
        for z in np.linspace(zlo+depth*.7,zhi-depth*.7,7):
            for y in (6.0,9.0,12.0,3.0,15.0,18.0,21.0,24.0):
                try:
                    ls=[wall_section(left,y+dy,z+dz,1) for dy in (-height*.46,height*.46) for dz in (-depth*.46,depth*.46)]
                    rs=[wall_section(right,y+dy,z+dz,-1) for dy in (-height*.46,height*.46) for dz in (-depth*.46,depth*.46)]
                except ValueError:
                    continue
                if max(ls)-min(ls)<.65 and max(rs)-min(rs)<.65 and 5<min(rs)-max(ls)<48:
                    found=True;break
            if found:break
        if not found:raise ValueError(("No planar skywalk anchors",block_name))
        start=min(ls)-.09;end=max(rs)+.09
        name=f"metro_skywalk_{style}"
        skywalk(name,end-start,height,depth,style)
        infrastructure(name,(start+end)*.5,y,z)
        infra[-1]["attachments"]=[ia,ib]
        infra[-1]["span"]=[start,end]
        lo,hi=bounds(name);p=np.array(infra[-1]["p"]);lo=lo+p;hi=hi+p
        for j,(aa,bb) in enumerate(boxes):
            if j not in (ia,ib) and overlap(lo,hi,aa,bb):
                raise ValueError(("Skywalk hits nonanchor building",name,j))
        for aa,bb,other in infra_bounds:
            if overlap(lo,hi,aa,bb):raise ValueError(("Skywalk hits infrastructure",name,other))
        for x in (start+(end-start)*.25,end-(end-start)*.25):
            sources.append(dict(p=[x,y-height*.5+.7,z+depth*.5+.3],theme=0 if style==0 else 3,radius=43.,energy=5.5,haze=.015,owner=-1,beam=1,media=False))
    for i,b in enumerate(buildings):
        if b.get("live",False):
            lo,hi=boxes[i]
            x=(lo[0]+hi[0])*.5;z=hi[2]+4.2
            name="metro_media_marquee";scale=.82
            a,c=bounds(name);q=np.array([x,CITY_Y,z])
            aa=q+a*scale;bb=q+c*scale
            if not any(overlap(aa,bb,c,d) for c,d in boxes) and not any(overlap(aa,bb,c,d) for c,d,_ in infra_bounds):
                infrastructure(name,x,CITY_Y,z,(scale,scale,scale))
                sources.append(dict(p=[x,CITY_Y+11*scale,z+2.1],theme=3,rgb=[1.,.36,.55],radius=52.,energy=8.0,haze=.035,owner=-1,beam=1,media=False))
    for x in (-754.,-730.,-706.,-454.,-430.,-406.,-190.,-166.,-142.,-48.,-24.,0.,132.,156.,180.,240.,264.,288.,540.,564.,588.):
        # Columns reach the ground on the sidewalk outside the collector;
        # reserve clearance from every perpendicular avenue.
        if any(abs(x-q)<13 for q in street_centers):continue
        name="metro_elevated_concourse";q=np.array([x,12.,-213.])
        a,b=bounds(name);aa=q+a;bb=q+b
        if any(overlap(aa,bb,c,d) for c,d in boxes):continue
        # Existing ground-road infrastructure is intentionally below the
        # concourse. Exclude other elevated bridges or ramps.
        if any(overlap(aa,bb,c,d) for c,d,k in infra_bounds if not k.startswith(("metro_collector_","metro_lower_avenue","metro_landmark_avenue"))):continue
        infrastructure(name,*q)
        sources.append(dict(p=[x,13.,-208.8],theme=3,radius=38.,energy=4.6,haze=.013,owner=-1,beam=1,media=False))
    # Real lamps down the six ground boulevards. Light positions derived
    # from the authored infrastructure, not arbitrary screen-space patches.
    for x in street_centers:
        length=526 if x in vistas.values() else 660
        walk_x=11.0 if x in vistas.values() else 7.45
        for local_z in range(-18,-length,-64):
            z=local_z-77
            if any(abs(z-q)<10 for q in STREETS):continue
            for side in (-1,1):
                sources.append(dict(p=[x+side*walk_x*.74,CITY_Y+6.2,z],theme=0,radius=31.,energy=3.8,haze=.012,owner=-1))
    for x in range(-850,900,100):
        sources.append(dict(p=[x,-4.1,-72],theme=0,radius=23.,energy=2.4,haze=.006,owner=-1))
    sources.extend(json.loads((Path(__file__).parent/"foreground_precinct_manifest.json").read_text(encoding="utf8"))["sources"])
    # Every directly authored architectural fixture follows the same regional profile.
    for source_record in sources:
        x,y,_=source_record["p"]
        if Neon.contains(x) and not source_record.get("media",False) and not source_record.get("precinct",False):
            source_record["rgb"]=Neon.fixture_rgb(x,y,source_record.get("theme",0))
    fog=[{k:v for k,v in s.items() if k!="owner"} for s in sources if s["haze"]>.025]
    data="## Generated by urban_block_plan.py. Metres; fixed parcel frontage.\nextends RefCounted\n\n"
    data+=f"const PERIOD: float = {PERIOD}\nconst CITY_Y: float = -18.15\nconst RAIL_Y: float = 28.0\nconst RAIL_Z: float = -315.0\n"
    data+="const ROAD_CORRIDORS: Array = "+json.dumps(CORRIDORS)+"\n"
    # Road fixtures remain plausible sodium/LED luminaires, not RGB floodlights.
    # Strong saturated colour belongs to the actual building emitters and media.
    road_lights=[{'color':'#b2c9e7','energy':2.5},{'color':'#ffb56d','energy':3.8},
                 {'color':'#b3d5ee','energy':2.4},{'color':'#d2eee0','energy':2.9},
                 {'color':'#ffc6a0','energy':2.6},{'color':'#e0efff','energy':3.1},
                 {'color':'#b2c9e7','energy':2.5}]
    data+="const ROAD_LIGHTS: Array = "+json.dumps(road_lights,separators=(",",":"))+"\n"
    data+="const CROSSINGS: Array = "+json.dumps(CROSSINGS)+"\nconst RAMPS: Array = "+json.dumps(RAMPS)+"\n"
    data+="const VISTAS: Array = "+json.dumps(list(vistas.values()))+"\n"
    data+="const BASE_FOCAL: float = 755.0\nconst BASE_TILT: float = 6.5\n"
    data+="const FOCAL_BOUNDS: Array = [530.0, 820.0]\nconst TILT_BOUNDS: Array = [-24.0, 9.0]\n"
    # Finance/hotel compress the canyon; media/technology/civic open it up.
    # Both optical bounds must enclose every beat for conservative frustum culling.
    lens={1:(820.,9.,130),2:(555.,-22.,125),3:(660.,6.8,110),4:(530.,-17.,130),5:(555.,-22.5,125)}
    beats=[dict(x=x,width=lens[j][2],focal=lens[j][0],tilt=lens[j][1]) for j,x in vistas.items()]
    data+="const CINEMATIC_BEATS: Array = "+json.dumps(beats)+"\n"
    data+="const COLLECTORS: Array = "+json.dumps(STREETS)+"\n"
    data+="const RAIL_SPANS: Array = "+json.dumps(rail_spans)+"\n"
    data+="const RAIL_SUPPORTS: Array = "+json.dumps(rail_supports)+"\n"
    data+="const INFRA: Array = "+json.dumps(infra,indent=1)+"\n"
    data+="const BUILDINGS: Array = "+json.dumps(buildings,indent=1)+"\n"
    data+="const FOG_SOURCES: Array = "+json.dumps(fog,indent=1)+"\nconst STATIC_SOURCES: Array = "+json.dumps(sources,indent=1)+"\n"
    (ROOT/"scripts/adventure/midnight_city/cinematic_layout.gd").write_text(data,encoding="utf-8",newline="\n")
    plan=dict(period=PERIOD,base_focal=755.,base_tilt=6.5,corridors=CORRIDORS,crossings=CROSSINGS,ramps=RAMPS,streets=STREETS,avenues=[dict(x=x,half_width=avenue_width[x],junction_half_width=junction_width[x]) for x in street_centers],vistas=list(vistas.values()),rail_spans=rail_spans,rail_supports=rail_supports,blocks=blocks,parcels=parcels,visual_regions=[dict(name="neon",interval=[Neon.START,Neon.END])])
    (Path(__file__).parent/"urban_plan.json").write_text(json.dumps(plan,indent=2)+"\n",encoding="utf-8")
    print("URBAN PLAN",len(blocks),"blocks",len(parcels),"parcels",len(infra),"infrastructure",len(sources),"lights",flush=True)
