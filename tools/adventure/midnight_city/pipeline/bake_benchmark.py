"""Local benchmark transport bake using Blender's actual triangle BVH.
The existing city mesh and moving-camera layout stay authoritative.
Only the selected bridge (x=-260) and CENTRAL (x=-484) opaque assemblies
are replaced by variants with an indexed local irradiance/AO stream.
Run with Blender --background --python-exit-code 1 --python this_file.
"""
from pathlib import Path
import sys,json,math,struct
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import bpy
P=Path(__file__).resolve().parent
sys.path.insert(0,str(P))
from build_world3d_geometry import Mesh,ROOT,OUT
from foreground_assets import deck_y,FAR,SPLIT,END
G=ROOT/"scripts/adventure/midnight_city"
text=(G/"cinematic_layout.gd").read_text(encoding="utf8")
infra=json.loads(text.split("const INFRA: Array = ",1)[1].split("\nconst BUILDINGS:",1)[0])
meta=json.loads((P/"commercial_manifest.json").read_text(encoding="utf8"))
def read_mesh(id):
    raw=(OUT/(id+".glb")).read_bytes();n=struct.unpack_from("<I",raw,12)[0]
    d=json.loads(raw[20:20+n]);buf=raw[28+n:];p=d["meshes"][0]["primitives"][0]
    def get(i,w,typ):
        a=d["accessors"][i];v=d["bufferViews"][a["bufferView"]]
        return np.frombuffer(buf,dtype=typ,count=a["count"]*w,offset=v.get("byteOffset",0)+a.get("byteOffset",0)).reshape(-1,w).copy()
    a=p["attributes"]
    v=np.column_stack([get(a[key],w,"<f4") for key,w in (("POSITION",3),("NORMAL",3),("TEXCOORD_0",2),("TEXCOORD_1",2),("COLOR_0",4))])
    return v,get(p["indices"],1,"<u4").reshape(-1,3)
def lamp(p,normal,rgb,energy,radius,cone=.08):
    return dict(p=list(map(float,p)),normal=list(normal),rgb=list(rgb),energy=energy,radius=radius,cone=cone)
def bridge_lamps():
    arr=[]
    # Real underside of the crossbeam light housing, at the exact compiler phase.
    for z in np.arange(-78.,-31.,5.5):
        arr.append(lamp((-260.,deck_y(z)+4.35,z),(0,-1,0),(.74,.87,1.),21.,8.6,.70))
    for z in np.arange(-90.,END,4.5):
        y=deck_y(z)
        for sign in (-1,1):
            arr.append(lamp((-260.+sign*4.02,y+.63,z),(-sign,-.22,0),(1.,.58,.18),.65,2.3,.08))
    return arr
def sign_lamps():
    arr=[lamp((-484.+x,16.44,-37.37),(0,-1,0),(.69,.83,1.),3.3,5.8,.18) for x in np.linspace(-3.7,3.7,7)]
    # Static double-faced wayfinding panel. Color from the actual atlas mean.
    panel=next(p for p in meta["panels"] if p.get("host")=="precinct:media_exit")
    for face in panel["faces"]:
        n=np.array(face["normal"]);q=np.array(face["p"])
        for dx in (-2.5,-1.25,0,1.25,2.5):
            # Emitter is moved just outside the glass; never cast through housing.
            arr.append(lamp(q+n*.055+np.array([dx,0,0]),n,(.17,.76,.65),1.9,6.0,.08))
    # Actual low-profile edge luminaire added to the benchmark platform.
    # It lights the front fascia at close range, not the battle screen.
    for x in np.linspace(-4.10,4.10,11):
        arr.append(lamp((-484.+x,14.045,-34.07),(0,-.91,-.41),(.52,.82,.87),.34,2.5,.15))
    return arr
def selected(e):
    return (e["p"][0]==-260 and e["id"].startswith("metro_cross_")) or e["id"]=="metro_precinct_media_exit_near"
def local_group(e):
    return "bridge" if e["p"][0]==-260 else "sign"
def geometry(e):
    v,f=read_mesh(e["id"])
    if e["id"]!="metro_precinct_media_exit_near":return v,f
    m=Mesh()
    # Weather-sealed housing and narrow actual luminous underside.
    # The platform front is z=-34.3; keep within the original sign envelope.
    m.box(0,14.025,-34.20,8.75,.095,.16,98,.31,(.24,.28,.30,1))
    m.box(0,13.978,-34.12,8.48,.024,.085,7,.31,(.52,.82,.87,1))
    m.box(0,13.745,-34.29,8.90,.048,.038,97,.31,(.44,.47,.48,1))
    # Real discrete fascia trim joints/fasteners; no floating adornment.
    for x in np.linspace(-4.16,4.16,13):
        m.box(float(x),13.852,-34.29,.045,.205,.042,97,.31,(.37,.42,.45,1))
        m.box(float(x),13.90,-34.258,.052,.048,.019,97,.31,(.49,.51,.52,1))
    # Walking surface is a slip-resistant plate, not wall material.
    top=(v[:,1]>13.95)&(v[:,1]<14.02)&(v[:,4]>.85)
    v[top,8]=95
    return np.vstack([v,np.array(m.vertices,np.float32)]),np.vstack([f,np.asarray(m.indices,np.uint32).reshape(-1,3)+len(v)])
def build_tree(entries):
    vertices=[];faces=[]
    for e in entries:
        v,f=geometry(e)
        # Emissive surfaces are source planes, not opaque blockers. Physical
        # housings still cast shadows. Exclude zero-area triangles.
        valid=np.abs(v[f[:,0],8]-7)>0.01
        p=v[:,:3]+np.asarray(e["p"],np.float32)
        off=len(vertices)
        vertices.extend(p.tolist());faces.extend((f[valid]+off).tolist())
    return BVHTree.FromPolygons(vertices,faces,all_triangles=True,epsilon=.0001)
def visible(tree,p,q):
    delta=q-p;d=np.linalg.norm(delta)
    if d<.04:return True
    hit,_,_,dist=tree.ray_cast(Vector(p.tolist()),Vector((delta/d).tolist()),float(max(.001,d-.07)))
    return hit is None
def sample_light(tree,p,n,ls):
    origin=p+n*.025
    out=np.zeros(3,float);moment=np.zeros(3,float);total=0.
    # Keep local illumination separate from the coarse high-altitude field.
    for src in ls:
        q=np.array(src["p"]);v=q-p;d=np.linalg.norm(v)
        if d<.03 or d>src["radius"]:continue
        u=v/d;nd=max(0.,float(n@u))
        if nd<.01:continue
        cosine=max(0.,float(-u@np.asarray(src["normal"])))
        low=src["cone"];high=min(.97,low+.20)
        a=np.clip((cosine-low)/max(high-low,.001),0.,1.)
        cone=a*a*(3-2*a)*cosine
        if cone<.001:continue
        if not visible(tree,origin,q):continue
        # finite fixture footprint, inverse-square softened at source.
        # Local radius is a cutoff, not the attenuation scale.
        fall=(1-(d/src["radius"])**2)**2/(.42+d*d*.28)
        incident=np.asarray(src["rgb"])*src["energy"]*fall*nd*cone
        out+=incident
        weight=float(incident@np.array([.2126,.7152,.0722]))
        moment+=u*weight;total+=weight
    # Deterministic cosine hemisphere, short contact ray length.
    # Contact occlusion stays separate from color/albedo.
    ref=np.array([1.,0.,0.]) if abs(n[0])<.8 else np.array([0.,0.,1.])
    t=np.cross(n,ref);t/=max(np.linalg.norm(t),1e-9);b=np.cross(n,t)
    occ=0.
    for i in range(9):
        y=math.sqrt((i+.5)/9);r=math.sqrt(1-y*y);phi=i*2.39996323
        u=n*y+t*(r*math.cos(phi))+b*(r*math.sin(phi))
        hit,_,_,dist=tree.ray_cast(Vector(origin.tolist()),Vector(u.tolist()),1.35)
        if hit is not None:occ+=(1-float(dist)/1.35)
    strength=float(np.linalg.norm(moment))
    direction=moment/max(strength,1e-7) if strength>.00001 else n
    return np.r_[np.clip(out,0,8),max(.30,1-occ/9*.78),direction,min(1.,strength/max(total,.00001))]
def subdiv(a,b,c,depth=0):
    # Tessellate planar broad receiving surfaces, not every bolt or base.
    # No displacement: shared coordinates and true surface normals preserved.
    ps=[a,b,c]
    world=np.array(ps)[:,:3]
    ds=[np.linalg.norm(world[(i+1)%3]-world[i]) for i in range(3)]
    i=int(np.argmax(ds))
    if ds[i]<.78 or depth>=8:
        yield (a,b,c);return
    j=(i+1)%3;k=(i+2)%3
    m=(ps[i]+ps[j])*.5
    m[3:6]/=max(np.linalg.norm(m[3:6]),1e-8)
    yield from subdiv(ps[i],m,ps[k],depth+1)
    yield from subdiv(m,ps[j],ps[k],depth+1)
def bake():
    entries=[e for e in infra if selected(e)]
    groups={k:[e for e in entries if local_group(e)==k] for k in ("bridge","sign")}
    trees={k:build_tree(v) for k,v in groups.items()}
    lamps={"bridge":bridge_lamps(),"sign":sign_lamps()}
    out=[];records=[];all_ids=[]
    for e in entries:
        group=local_group(e);origin=np.array(e["p"],float)
        v,faces=geometry(e);m=Mesh();cache={}
        id="benchmark_"+e["id"]
        for tri in faces:
            a,b,c=[v[i].astype(float) for i in tri]
            kind=int(round(a[8]))
            # Nearby light receiver triangles need dense sampling. Far supports
            # are deliberately left coarse, keeping atlas and draw cost bounded.
            close=(np.mean([a[2],b[2],c[2]])+origin[2]>-100 and max(a[1],b[1],c[1])+origin[1]>5.)
            tris=subdiv(a,b,c) if close and kind!=7 else [(a,b,c)]
            for t in tris:
                inds=[]
                for q in t:
                    key=tuple(np.round(q,6))
                    if key not in cache:
                        n=q[3:6].copy();n/=max(np.linalg.norm(n),1e-8)
                        pos=q[:3]+origin
                        rec=sample_light(trees[group],pos,n,lamps[group]) if close else np.r_[0.,0.,0.,1.,n,0.]
                        k=len(records);records.append(rec)
                        cache[key]=m.vertex(q[:3],n,q[6:8],(kind,k),q[10:14])
                    inds.append(cache[key])
                if len(set(inds))==3:m.indices.extend(inds)
        m.write(id)
        out.append(dict(source=e["id"],mesh=id,p=e["p"]))
        print("LOCAL_BAKE",id,len(m.vertices),len(records),flush=True)
    # Data texture uses straight RGB sqrt encoding, alpha = ambient visibility.
    width=1024;height=math.ceil(len(records)/width)
    a=np.zeros((height*width,4),np.float32)
    a[:len(records),:3]=np.sqrt(np.clip(np.array(records)[:,:3]/8.,0,1))
    a[:len(records),3]=np.array(records)[:,3]
    # Blender PNG writer requires linear values and standard color management.
    # Use a minimal PNG encoder with raw bytes to prevent any color transform.
    import zlib
    def chunk(k,v):return struct.pack(">I",len(v))+k+v+struct.pack(">I",zlib.crc32(k+v)&0xffffffff)
    def write_map(name,data):
        raw=np.uint8(np.clip(data.reshape(height,width,4)*255+.5,0,255))
        data=b"".join(b"\0"+r.tobytes() for r in raw)
        (OUT/name).write_bytes(b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",width,height,8,6,0,0,0))+chunk(b"IDAT",zlib.compress(data,6))+chunk(b"IEND",b""))
    write_map("benchmark_local_light.png",a)
    dirs=np.zeros_like(a)
    dirs[:len(records),:3]=np.asarray(records)[:,4:7]*.5+.5
    dirs[:len(records),3]=np.asarray(records)[:,7]
    write_map("benchmark_local_direction.png",dirs)
    doc=dict(schema=1,assets=out,lamps=lamps,records=len(records),dimensions=[width,height])
    (P/"benchmark_manifest.json").write_text(json.dumps(doc,indent=1)+"\n",encoding="utf8")
    gd="## Generated benchmark mappings, exact world anchors.\nextends RefCounted\n"
    gd+="const ASSETS: Array = "+json.dumps(out,separators=(",",":"))+"\n"
    gd+="const RECORDS: int = "+str(len(records))+"\n"
    (G/"benchmark_layout.gd").write_text(gd,encoding="utf8",newline="\n")
    print("BENCHMARK_LOCAL_BAKE_COMPLETE",len(records),width,height,flush=True)
if __name__=="__main__":bake()
