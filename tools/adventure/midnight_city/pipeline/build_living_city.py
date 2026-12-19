"""Low-cost authored urban life and an animated holographic portrait.
All actors are visual-only, metres in the existing city coordinate space.
The same deterministic source can regenerate the art and geometry.
"""
from pathlib import Path
import json,math,struct
import numpy as np
from PIL import Image,ImageDraw,ImageFilter
from build_world3d_geometry import Mesh,OUT,ROOT
GDS=ROOT/"scripts/adventure/midnight_city"
layout=(GDS/"cinematic_layout.gd").read_text(encoding="utf8")
bs=json.loads(layout.split("const BUILDINGS: Array = ",1)[1].split("\nconst FOG_SOURCES:",1)[0])
infra=json.loads(layout.split("const INFRA: Array = ",1)[1].split("\nconst BUILDINGS:",1)[0])
def bounds(name):
    raw=(OUT/(name+".glb")).read_bytes();n=struct.unpack_from("<I",raw,12)[0];doc=json.loads(raw[20:20+n])
    a=doc["accessors"][doc["meshes"][0]["primitives"][0]["attributes"]["POSITION"]]
    return np.array(a["min"]),np.array(a["max"])
def bounds_world(b):
    p=np.asarray(b["p"]);s=np.asarray(b["s"]);return p+np.asarray(b["mesh_min"])*s,p+np.asarray(b["mesh_max"])*s
def holo_art():
    src=Image.open(ROOT/"assets/adventure/ui/player/portraits/tiramisu_flower_crown.png").convert("RGBA")
    # Head and shoulders dominate the physical hologram rather than a full
    # distant, static character card. Preserve original artwork/alpha.
    crop=(300,20,620,350)
    open_img=src.crop(crop)
    # Closed lids authored on the original source coordinates. Use a soft
    # patch made from neighboring actual skin, then draw the lash contour.
    closed=src.copy()
    mask=Image.new("L",src.size,0); d=ImageDraw.Draw(mask)
    d.polygon([(402,171),(415,166),(430,168),(445,174),(446,182),(435,187),(418,185),(405,180)],fill=255)
    d.polygon([(471,151),(486,146),(502,148),(516,155),(515,163),(501,167),(487,167),(473,161)],fill=255)
    mask=mask.filter(ImageFilter.GaussianBlur(1.6))
    # Sample same portrait skin rather than repainting face wholesale.
    skin=Image.new("RGBA",src.size,(242,194,178,255))
    sd=ImageDraw.Draw(skin)
    sd.polygon([(390,165),(454,160),(455,188),(391,191)],fill=(244,197,181,255))
    sd.polygon([(463,145),(525,141),(527,169),(463,172)],fill=(241,190,175,255))
    closed=Image.composite(skin,closed,mask)
    draw=ImageDraw.Draw(closed)
    draw.line([(406,174),(417,178),(431,179),(442,175)],fill=(89,53,52,255),width=3,joint="curve")
    draw.line([(474,154),(486,158),(500,159),(513,153)],fill=(89,49,53,255),width=3,joint="curve")
    closed=closed.crop(crop)
    # Fit real 23:40-ish projection. A lower-body fade remains in shader.
    for name,im in (("open",open_img),("closed",closed)):
        canvas=Image.new("RGBA",(512,768),(0,0,0,0))
        # Compose the monumental head/bust within the *visible* lower
        # part of the 40m projection, below the existing card-slot mask.
        scale=512/im.width
        a=im.resize((512,round(im.height*scale)),Image.Resampling.LANCZOS)
        arr=np.asarray(a).copy()
        yy,xx=np.mgrid[:a.height,:a.width].astype(np.float32)
        side=np.minimum(xx,a.width-1-xx)
        fade=np.clip(side/23.,0,1)*np.clip((a.height-1-yy)/62.,0,1)
        arr[:,:,3]=np.uint8(arr[:,:,3].astype(np.float32)*fade)
        a=Image.fromarray(arr,"RGBA")
        canvas.paste(a,(0,302))
        canvas.save(OUT/f"hologram_velvet_{name}.png",optimize=True)
def pedestrian():
    m=Mesh()
    # Local x is the walking axis, feet are y=0. UV2.x is the articulation
    # ID; original vertex color is preserved for separate outfit tints.
    coat=(.20,.23,.29,1);skin=(.56,.44,.37,1);pants=(.14,.17,.21,1);shoe=(.065,.08,.10,1)
    m.box(0,1.15,0,.31,.54,.43,0,0,coat)
    m.box(0,.83,0,.26,.17,.34,0,0,coat)
    m.cylinder(0,1.53,0,.118,.27,0,0,skin,segments=10)
    m.cylinder(0,1.68,0,.13,.15,0,0,(.10,.085,.08,1),segments=10)
    m.box(0,1.39,0,.15,.12,.17,0,0,skin)
    for z,part in [(-.115,1),(.115,2)]:
        m.box(0,.45,z,.16,.69,.17,part,0,pants)
        m.box(.057,.09,z,.28,.15,.18,part,0,shoe)
    for z,part in [(-.30,3),(.30,4)]:
        m.box(0,1.10,z,.13,.45,.14,part,0,coat)
        m.box(0,.84,z,.12,.15,.13,part,0,skin)
    m.write("living_pedestrian")
def passenger():
    m=Mesh()
    # Seated silhouettes; upright and seated positions share vehicle floor
    # geometry and are not rendered as oversized exterior characters.
    m.box(0,.83,0,.24,.46,.34,0,0,(.14,.18,.24,1))
    m.cylinder(0,1.20,0,.12,.25,0,0,(.45,.35,.30,1),segments=8)
    m.box(.20,.52,0,.39,.17,.32,0,0,(.15,.18,.24,1))
    m.box(.37,.28,0,.14,.42,.24,0,0,(.11,.13,.18,1))
    m.write("living_passenger")
def car(name,style):
    # Actual local x longitudinal orientation, -X front. These meshes use
    # the same vehicle shader's roughness/metal/UV semantic contract.
    m=Mesh()
    if style=="bus":length,width,height=10.2,2.48,3.25;paint=(.13,.35,.42,1);base=.52
    elif style=="van":length,width,height=5.65,2.05,2.65;paint=(.72,.72,.66,1);base=.45
    else:length,width,height=4.85,1.84,1.62;paint=(.82,.54,.09,1);base=.33
    def box(x,y,z,w,h,d,c,rough=.53,metal=.25):
        # Mesh.box UV2 uses kind/seed, here roughness/metalness values.
        m.box(x,y,z,w,h,d,rough,metal,c)
    box(0,height*.50+base,0,length,height*.79,width,paint,.37,.46)
    roof=height+base*.46
    box(0,roof-.12,0,length*.97,.24,width*.94,paint,.39,.52)
    # Dark framed glazing; lit interior inserts and passenger silhouettes.
    glass=(.055,.079,.101,1)
    for side in (-1,1):
        z=side*(width*.5+.014)
        if style=="bus":
            for i in range(7):
                xx=-length*.37+i*length*.122
                box(xx,height*.69+base,z,length*.102,height*.33,.055,glass,.14,.08)
                box(xx,height*.69+base,z+side*.018,length*.096,.047,.016,(.64,.78,.80,1),.38,.05)
                # Lit passenger backs/head cutouts baked as actual tiny
                # window geometry within the glazing recess.
                if i%3!=2:
                    box(xx-.08,height*.65+base,z+side*.027,.29,.44,.020,(.19,.23,.28,1),.74,.0)
                    box(xx-.08,height*.76+base,z+side*.028,.19,.19,.019,(.24,.29,.35,1),.75,.0)
            box(-length*.38,height*.40+base,z,.72,height*.66,.07,glass,.18,.06)
        else:
            box(-length*.26,height*.72+base,z,length*.22,height*.26,.052,glass,.16,.09)
            if style=="taxi":box(length*.13,height*.72+base,z,length*.23,height*.26,.052,glass,.16,.09)
            else:
                box(length*.15,height*.57+base,z,length*.40,.49,.025,(.15,.29,.38,1),.60,.12)
                # Logistics stripe is geometry, not a decal.
                box(length*.15,height*.57+base,z+side*.016,length*.32,.12,.018,(.71,.79,.81,1),.50,.10)
    box(-length*.5-.025,height*.72+base,0,.055,height*.33,width*.81,glass,.12,.09)
    for x,col in [(-length*.51,(.92,.93,.81,1)),(length*.51,(.88,.11,.06,1))]:
        for z in (-width*.35,width*.35):box(x,base+.29,z,.09,.19,.34,col,.24,.0)
    for x in (-length*.30,length*.30):
        for side in (-1,1):
            # Existing static tyre form: along z, cylinder created along Y
            # then transform. Road-visible silhouettes need correct axles.
            wheel=Mesh();wheel.cylinder(0,0,0,.42 if style!="bus" else .49,.29,.86,.03,(.045,.049,.055,1),segments=16)
            ids=[]
            for v in wheel.vertices:
                q=(v[0]+x,-v[2]+.43,v[1]+side*(width*.48))
                n=(v[3],-v[5],v[4])
                ids.append(m.vertex(q,n,v[6:8],v[8:10],v[10:14]))
            m.indices.extend(ids[k] for k in wheel.indices)
    if style=="taxi":box(-.26,roof+.13,0,.69,.25,.44,(.95,.80,.32,1),.30,.05)
    # Vehicle shader uses UV0.x for explicit emission, NOT model metres.
    # Preserve roughness/metal semantics and assign only real lamp surfaces.
    fixed=[]
    for v in m.vertices:
        q=v[:3];col=v[10:13];em=0.
        if abs(q[0])>length*.49 and (col[0]>.85 and col[1]>.8 or col[0]>.8 and col[1]<.18):em=1.6
        if style=="taxi" and q[1]>roof+.03:em=.85
        if style=="bus" and col[0]>.6 and col[2]>.7 and q[1]>height*.58:em=.44
        fixed.append((*v[:6],em,0.,*v[8:]))
    m.vertices=fixed
    m.write(name)

def split_skywalks():
    for i in range(3):
        name=f"metro_skywalk_{i}";raw=(OUT/(name+".glb")).read_bytes();n=struct.unpack_from("<I",raw,12)[0]
        doc=json.loads(raw[20:20+n]);buf=raw[28+n:];prim=doc["meshes"][0]["primitives"][0]
        def read(index,w,dtype):
            a=doc["accessors"][index];v=doc["bufferViews"][a["bufferView"]]
            return np.frombuffer(buf,dtype=dtype,count=a["count"]*w,offset=v.get("byteOffset",0)+a.get("byteOffset",0)).reshape(-1,w)
        attrs=prim["attributes"]
        data=np.concatenate([read(attrs[k],w,"<f4") for k,w in (("POSITION",3),("NORMAL",3),("TEXCOORD_0",2),("TEXCOORD_1",2),("COLOR_0",4))],axis=1)
        faces=read(prim["indices"],1,"<u4").reshape(-1,3)
        frame=Mesh();glass=Mesh()
        for ids in faces:
            vs=data[ids];kind=int(round(float(vs[0,8])))
            if kind==35:
                # Only each exterior pane, not both solid glass-box faces.
                if abs(float(vs[0,5]))<.9 or np.mean(vs[:,2])*vs[0,5]<0:continue
                if abs(float(np.mean(vs[:,2])))<2.18:continue
                target=glass
            else:target=frame
            inds=[target.vertex(v[:3],v[3:6],v[6:8],v[8:10],v[10:14]) for v in vs]
            target.indices.extend(inds)
        # A softly lit rear wall behind actual moving residents makes
        # their silhouettes readable through the front glass. The bars
        # remain part of the real corridor, not HUD-sized overlays.
        width=float(data[:,0].max()-data[:,0].min())
        tone=(.36,.27,.17,1) if i==0 else (.21,.31,.40,1)
        for x in np.arange(-width*.5+1.55,width*.5-1.30,3.2):
            frame.box(float(x),-.02,-1.91,2.76,2.77,.095,41,0,tone)
            frame.box(float(x),1.42,-1.74,2.52,.09,.13,41,0,(.70,.78,.80,1))
        frame.write(f"living_skywalk_{i}");glass.write(f"living_skyglass_{i}")

def escalator():
    # Real inclined structure with side rails, supported upper landing
    # attached to the two actual podium roofs. A separate tread mesh moves.
    m=Mesh()
    for side in (-1,1):
        x=side*2.0
        a=(x,1.02,8.65);b=(x,11.38,-4.0)
        m.beam((x,.84,8.65),(x,11.20,-4.0),1.68,9,0,(.21,.25,.30,1),.46)
        for xx in (x-.91,x+.91):
            m.beam((xx,1.15,8.65),(xx,11.51,-4.0),.13,9,0,(.36,.40,.43,1))
            m.beam((xx,2.12,8.65),(xx,12.48,-4.0),.13,36,0,(.55,.67,.73,1))
            for t in (0,.25,.5,.75,1.):
                y=a[1]+(b[1]-a[1])*t;z=a[2]+(b[2]-a[2])*t
                m.beam((xx,y,z),(xx,y+1.0,z),.065,9,0,(.26,.34,.41,1))
        for t in (.24,.58,.88):
            y=a[1]+(b[1]-a[1])*t;z=a[2]+(b[2]-a[2])*t
            m.box(x,y*.5,z,.29,y,.33,9,0,(.22,.25,.30,1))
    m.box(0,11.22,-4.72,17.7,.34,1.58,9,0,(.30,.35,.39,1))
    for xx in (-8.5,8.5):
        m.beam((xx,11.40,-5.5),(xx,12.3,-5.5),.08,9,0,(.30,.39,.44,1))
    for z in (-5.45,-4.05):
        m.beam((-8.8,12.3,z),(8.8,12.3,z),.08,9,0,(.30,.39,.44,1))
    m.write("living_escalator")
    tread=Mesh()
    tread.box(0,0,0,1.60,.15,.51,0,0,(.26,.31,.35,1))
    tread.box(0,.081,.207,1.59,.012,.047,1,0,(.94,.71,.27,1))
    for xx in np.linspace(-.73,.73,18):
        tread.box(float(xx),.077,0,.014,.014,.43,0,0,(.075,.10,.13,1))
    tread.write("living_escalator_tread")

def life_plan():
    # People walk across measured connectors, gather on actual roof terraces
    # and along the front building setback. Paths stay on walkable surfaces.
    rng=np.random.default_rng(9104);groups=[];escalators=[]
    for e in infra:
        if not e["id"].startswith("metro_skywalk_"):continue
        x,y,z=e["p"];a,b=e["span"];n=12 if e["id"]!="metro_skywalk_1" else 9
        people=[]
        for j in range(n):
            people.append(dict(p=[0,y-1.83,z+(.58 if j%2 else -.54)],start=a+1.1,end=b-1.1,
                phase=float(rng.random()),speed=float(rng.uniform(.82,1.35))*(1 if j%2 else -1),style=j%5,scale=float(rng.uniform(.87,1.08))))
        groups.append(dict(kind="skywalk",center=[x,y,z],people=people))
    for i,b in enumerate(bs):
        if "_front_" not in b["block"]:continue
        lo,hi=bounds_world(b);district=b["block"].split("_")[0]
        # Short ground-side queue on the facade-side sidewalk, no roads.
        if district not in ("media","technology","hotel","civic"):continue
        width=hi[0]-lo[0];x=(lo[0]+hi[0])*.5
        z=min(hi[2]+1.45,-79.4);y=-18.10
        count=(9 if district=="media" else 5)
        people=[]
        for j in range(count):
            if b["id"]=="metro_reveal_podium":
                # Open central stair landing, actually on base plinth.
                xx=x+float(rng.uniform(-width*.12,width*.12));yy=lo[1]+.92*b["s"][1]
                zz=hi[2]-1.8
                people.append(dict(p=[xx,yy,zz],start=xx,end=xx,phase=float(rng.random()),speed=0.,style=j%5,scale=float(rng.uniform(.91,1.08))))
            elif j%3==0:
                xx=x+float(rng.uniform(-width*.33,width*.33))
                people.append(dict(p=[xx,y,z],start=xx,end=xx,phase=float(rng.random()),speed=0.,style=j%5,scale=float(rng.uniform(.89,1.10))))
            else:
                people.append(dict(p=[0,y,z+(j%2)*.48],start=lo[0]+1.4,end=hi[0]-1.4,phase=float(rng.random()),speed=float(rng.uniform(.80,1.28))*(1 if j%2 else -1),style=j%5,scale=float(rng.uniform(.89,1.10))))
        groups.append(dict(kind="retail",center=[x,y,z],people=people))
        if b["id"]=="metro_reveal_podium":
            if district in ("media","technology","civic"):
                escalators.append(dict(owner=i,p=b["p"],s=b["s"]))
            # Small visible rooftop terrace silhouettes on the two real
            # low side roofs, away from the tall ornamental pylons.
            sc=float(b["s"][1]);bp=np.asarray(b["p"])
            roof_y=float(bp[1]+11.39*sc)
            for side in (-1,1):
                xx=float(bp[0]+side*15.5*sc)
                span=5.*sc
                people=[]
                for j in range(4):
                    people.append(dict(p=[0,roof_y,float(bp[2]+5.4*sc)+(j%2)*.55],start=xx-span,end=xx+span,phase=float(rng.random()),
                        speed=0. if j==0 else float(rng.uniform(.65,1.0))*(1 if j%2 else -1),style=(j+i)%5,scale=float(rng.uniform(.90,1.07))))
                    if j==0:people[-1]["p"][0]=xx-span*.4
                groups.append(dict(kind="terrace",center=[xx,roof_y,float(bp[2]+5.4*sc)],people=people))
    # Round generated data to stable spatial values.
    for g in groups:
        for q in g["people"]:
            for k in ("start","end","phase","speed","scale"):q[k]=round(float(q[k]),5)
            q["p"]=[round(float(v),5) for v in q["p"]]
    doc=dict(groups=groups,escalators=escalators,people=sum(len(g["people"]) for g in groups))
    (Path(__file__).parent/"living_city_manifest.json").write_text(json.dumps(doc,indent=1)+"\n",encoding="utf8")
    (GDS/"living_city_layout.gd").write_text("## Generated by build_living_city.py.\nextends RefCounted\nconst GROUPS: Array = "+json.dumps(groups,separators=(",",":"))+"\nconst ESCALATORS: Array = "+json.dumps(escalators,separators=(",",":"))+"\n",encoding="utf8",newline="\n")
    print("LIVING_CITY",len(groups),"groups",doc["people"],"people",flush=True)
if __name__=="__main__":
    holo_art();pedestrian();split_skywalks();escalator()
    for name,style in (("living_city_bus","bus"),("living_city_taxi","taxi"),("living_city_delivery","van")):car(name,style)
    life_plan()
