"""Blender offline directional irradiance + participating-medium bake.

Run: blender --background --python bake_cinematic_transport.py
Reads the deterministic layout and GLB geometry. Uses Blender's BVHTree
on triangulated building geometry for direct visibility and one reflected
bounce. Periodic neighbours use conservative mesh envelopes. Output is a
spatial directional irradiance atlas and a height-sliced scattering volume;
not a pre-painted background, and not a claim of full Cycles path tracing.
"""
from pathlib import Path
import json,struct,math,zlib,re
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import sys
sys.path.insert(0,str(Path(__file__).parent))
import neon_district as Neon

ROOT=Path(__file__).resolve().parents[4]
ART=ROOT/"assets/adventure/midnight_city/world3d"
LAYOUT=ROOT/"scripts/adventure/midnight_city/cinematic_layout.gd"
PERIOD=float(re.search(r'const PERIOD: float = ([-\d.]+)',LAYOUT.read_text(encoding='utf-8')).group(1))
CITY_Y=-18.15
NX,NY,G=16,32,2
TW,TH=NX+2*G,NY+2*G
COLS=20
VNX,VNZ=round(PERIOD/7.5),96
HEIGHTS=[-18.15,0.,12.,28.,48.,75.,110.,155.,225.,330.,480.,650.]
VZ0,VZ1=-1500.,-65.
COLORS=np.asarray([(1.,.57,.22),(.36,.80,.30),(1.,.39,.16),(.35,.59,1.)])
AXES=np.array([(1,0,0),(-1,0,0),(0,0,1),(0,0,-1),(0,1,0)],np.float32)
text=LAYOUT.read_text(encoding='utf-8')
buildings=json.loads(text.split("const BUILDINGS: Array = ",1)[1].split("\nconst FOG_SOURCES:",1)[0])
sources=json.loads(text.split("const STATIC_SOURCES: Array = ",1)[1])
# Commercial layout is an independent authored layer; its exact geometry,
# calibrated area emitters and campaign means drive the same transport bake.
commercial=json.loads((Path(__file__).parent/"commercial_manifest.json").read_text(encoding="utf-8"))
commercial_panels=commercial["panels"]
assert commercial["period"]==PERIOD
sources=[s for s in sources if not s.get("media",False)]+commercial["sources"]
fabric=json.loads((Path(__file__).parent/"urban_fabric_manifest.json").read_text(encoding="utf8"))
assert fabric["period"]==PERIOD
sources+=fabric["sources"]
vertical=json.loads((Path(__file__).parent/"vertical_city_manifest.json").read_text(encoding="utf8"))
assert vertical["period"]==PERIOD
# Legacy avenue lamp locations were retired with their original ground mesh.
sources=[s for s in sources if not (s["owner"]==-1 and abs(s["p"][1]-(CITY_Y+6.2))<.015
    and any(abs(abs(s["p"][0]-x)-8.14)<.015 for x in vertical["sites"]))]
sources+=vertical["sources"]
neon=json.loads((Path(__file__).parent/"neon_district_manifest.json").read_text(encoding="utf8"))
assert neon["period"]==PERIOD
sources+=neon["sources"]
fabric_min=np.array([q["min"] for q in fabric["structures"]],np.float32)
fabric_max=np.array([q["max"] for q in fabric["structures"]],np.float32)
commercial_legacy={(p["owner"],p["legacy"]):p for p in commercial_panels if p["legacy"]}
infra=json.loads(text.split("const INFRA: Array = ",1)[1].split("\nconst BUILDINGS:",1)[0]) if "const INFRA: Array = " in text else []
rail_spans=json.loads(re.search(r'const RAIL_SPANS: Array = (\[[^\n]+\])',text).group(1))
rail_supports=json.loads(re.search(r'const RAIL_SUPPORTS: Array = (\[[^\n]+\])',text).group(1))
positions=np.array([s['p'] for s in sources],np.float32)
colors=np.array([s.get('rgb',COLORS[s['theme']]) for s in sources],np.float32)
radius=np.array([s['radius'] for s in sources],np.float32)
energy=np.array([s['energy'] for s in sources],np.float32)
haze=np.array([s['haze'] for s in sources],np.float32)
owner=np.array([s['owner'] for s in sources],int)
beam=np.array([s.get('beam',0) for s in sources],np.float32)
source_normals=np.array([s.get('normal',[0,0,1]) for s in sources],np.float32)
mins=np.array([np.array(b['p'])+np.array(b['mesh_min'])*np.array(b['s']) for b in buildings])
maxs=np.array([np.array(b['p'])+np.array(b['mesh_max'])*np.array(b['s']) for b in buildings])
centers=(mins+maxs)*.5

def mesh_data(id):
    raw=(ART/(id+'.glb')).read_bytes()
    l=struct.unpack_from('<I',raw,12)[0]
    doc=json.loads(raw[20:20+l]); buf=memoryview(raw)[28+l:]
    prim=doc['meshes'][0]['primitives'][0]
    def read(n,width,dtype):
        a=doc['accessors'][n];v=doc['bufferViews'][a['bufferView']]
        return np.frombuffer(buf,dtype=dtype,count=a['count']*width,
            offset=v.get('byteOffset',0)+a.get('byteOffset',0)).reshape((-1,width)).copy()
    v=read(prim['attributes']['POSITION'],3,'<f4')
    f=read(prim['indices'],1,'<u4').reshape((-1,3))
    uv2=read(prim['attributes']['TEXCOORD_1'],2,'<f4')
    col=read(prim['attributes']['COLOR_0'],4,'<f4')
    return v,f,np.rint(uv2[f[:,0],0]).astype(np.int16),col[f[:,0],:3]

def png_write(path,a):
    a=np.ascontiguousarray(a,dtype=np.uint8); h,w,c=a.shape
    def chunk(kind,body):return struct.pack('>I',len(body))+kind+body+struct.pack('>I',zlib.crc32(kind+body)&0xffffffff)
    raw=b''.join(b'\0'+row.tobytes() for row in a)
    path.write_bytes(b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',w,h,8,2 if c==3 else 6,0,0,0))
                     +chunk(b'IDAT',zlib.compress(raw,8))+chunk(b'IEND',b''))

def build_bvh():
    vparts=[];iparts=[];kparts=[];cparts=[];oparts=[];total=0;cache={}
    cube=np.array([(0,0,0),(1,0,0),(1,1,0),(0,1,0),(0,0,1),(1,0,1),(1,1,1),(0,1,1)],np.float32)
    faces=np.array([(0,2,1),(0,3,2),(4,5,6),(4,6,7),(0,4,7),(0,7,3),(1,5,6),(1,6,2),(3,7,6),(3,6,2),(0,5,1),(0,4,5)],np.uint32)
    def append(v,f,k,c,owner):
        nonlocal total
        vparts.append(v);iparts.append(f+total);total+=len(v)
        kparts.append(k);cparts.append(c)
        oparts.append(np.full(len(f),owner,np.int32))
    def geo(id,p,sc,owner):
        if id not in cache:cache[id]=mesh_data(id)
        v,f,k,c=cache[id]
        append(v*np.asarray(sc,np.float32)+np.asarray(p,np.float32),f,k,c,owner)
    for i,b in enumerate(buildings):
        geo(b['id'],b['p'],b['s'],i)
        for shift in (-PERIOD,PERIOD):
            lo=mins[i]+[shift,0,0];hi=maxs[i]+[shift,0,0]
            append(cube*(hi-lo)+lo,faces,np.full(len(faces),38,np.int16),np.tile([.4,.48,.55],(len(faces),1)),i)
    panels={"metro_premium_media":["metro_premium_media_curve","metro_premium_media_strip","metro_premium_media_top"],
        "metro_premium_arcade":["metro_premium_arcade_panel"]}
    media_tones={"aurum":[.90,.65,.30],"aurel":[.90,.73,.48],"prism":[.36,.69,1.],"nocturne":[1.,.28,.42],"orbital":[.29,.80,.87],"gallery":[.81,.66,.94],"transit":[.42,.88,.74]}
    for i,b in enumerate(buildings):
        for panel in panels.get(b["id"],[]):
            v,f,k,c=mesh_data(panel)
            panel_record=commercial_legacy.get((i,panel))
            tone=(np.asarray(panel_record["mean"])**(1/2.2)).tolist() if panel_record else media_tones.get(b.get("ad"),[.72,.72,.8])
            append(v*np.asarray(b['s'],np.float32)+np.asarray(b['p'],np.float32),f,np.full(len(f),43,np.int16),
                np.tile(tone,(len(f),1)),i)
    # Every attached display and real support is part of the BVH. Preserve
    # the exact host owner per triangle instead of approximating with a
    # detached screen plane; use the mean campaign color in static probes.
    for id in commercial["batches"]+commercial["near_batches"]:
        raw=(ART/(id+".glb")).read_bytes();n=struct.unpack_from("<I",raw,12)[0]
        doc=json.loads(raw[20:20+n]);buf=raw[28+n:];prim=doc["meshes"][0]["primitives"][0]
        def read(idx,width,dtype):
            a=doc["accessors"][idx];v=doc["bufferViews"][a["bufferView"]]
            return np.frombuffer(buf,dtype=dtype,count=a["count"]*width,offset=v.get("byteOffset",0)+a.get("byteOffset",0)).reshape(-1,width)
        v=read(prim["attributes"]["POSITION"],3,"<f4")
        f=read(prim["indices"],1,"<u4").reshape(-1,3)
        uv=read(prim["attributes"]["TEXCOORD_1"],2,"<f4")[f[:,0]]
        for panel_id in np.unique(np.rint(uv[:,0]).astype(int)):
            rec=commercial_panels[panel_id];mask=np.rint(uv[:,0]).astype(int)==panel_id
            selected=f[mask];indices,reindex=np.unique(selected,return_inverse=True)
            kind=np.where((uv[mask,1]<.5)|(uv[mask,1]>1.5),43,9).astype(np.int16)
            mean=np.asarray(rec["mean"],np.float32)**(1/2.2)
            colors=np.where((kind==43)[:,None],mean[None,:],np.asarray([.21,.23,.26])[None,:])
            append(v[indices],reindex.reshape(-1,3),kind,colors,rec["owner"])
    for e in infra:
        if e.get("glass",False):continue
        if e["id"]=="metro_landmark_avenue" and e["p"][0] in vertical["sites"]:continue
        geo(e["id"],e["p"],e["s"],-1)
    for id in [vertical["ground"]]+vertical["batches"]:
        geo(id,(0,0,0),(1,1,1),-1)
        # The physical excavation is also repeated in visibility rays.
        for shift in (-PERIOD,PERIOD):geo(id,(shift,0,0),(1,1,1),-1)
    for id in neon["batches"]:
        for shift in (-PERIOD,0,PERIOD):geo(id,(shift,0,0),(1,1,1),-1)
    # All new street geometry and physical fixture housings contribute to
    # visibility, reflection, ground irradiance and participating media.
    for id in fabric["batches"]:
        geo(id,(0,0,0),(1,1,1),-1)
        ix=int(id.split("_")[-2])
        if ix==0:geo(id,(PERIOD,0,0),(1,1,1),-1)
        elif ix==9:geo(id,(-PERIOD,0,0),(1,1,1),-1)
    for id,coords in (("cine_rail_span",rail_spans),("cine_rail_support",rail_supports)):
        for x in coords:geo(id,(x,28,-315),(1,1,1),-1)
    # Ground visibility comes from the same perforated mesh as the runtime.
    v=np.concatenate(vparts);f=np.concatenate(iparts)
    print("BLENDER_BVH",len(v),"vertices",len(f),"triangles",flush=True)
    tree=BVHTree.FromPolygons(v.tolist(),f.tolist(),all_triangles=True,epsilon=0.0001)
    return tree,np.concatenate(kparts),np.concatenate(cparts),np.concatenate(oparts)

tree,triangle_kind,triangle_color,triangle_owner=build_bvh()

def visible(p,q):
    d=q-p;length=float(np.linalg.norm(d))
    if length<.35:return 1.
    ray=Vector((d/length).tolist())
    hit,normal,index,dist=tree.ray_cast(Vector(p.tolist()),ray,max(.0,length-.30))
    return 1. if hit is None else 0.003

def candidates(p,normal=None,volume=False):
    delta=positions-p
    delta[:,0]=(delta[:,0]+PERIOD/2)%PERIOD-PERIOD/2
    dist=np.linalg.norm(delta,axis=1)
    d=dist/radius
    fall=np.maximum(0,1-d/2.05)**2/(.35+d*d)
    fall*=1-beam+beam*np.clip(-np.sum(delta*source_normals,axis=1)/np.maximum(dist,.001),0,1)**.65
    if volume:
        weight=haze*fall
    else:
        cosine=np.maximum(delta@normal/np.maximum(dist,.001),0)
        weight=energy*fall*cosine
    order=np.argsort(weight)[-6:][::-1]
    return delta,dist,weight,order

def direct(p,n,limit=3):
    delta,dist,weight,order=candidates(p,n)
    out=np.zeros(3,np.float32)
    for j in order[:max(4,limit)]:
        if weight[j]<.003:continue
        out+=colors[j]*weight[j]*visible(p,p+delta[j])
    return out*.42

def indirect(p,n):
    # Two deterministic cosine-oriented secondary rays. Hit surface's incident
    # radiance is evaluated with the same real visibility; one diffuse bounce.
    up=np.array([0,1,0],np.float32)
    if abs(n[1])>.9:up=np.array([0,0,1],np.float32)
    tangent=np.cross(up,n);tangent/=max(np.linalg.norm(tangent),.001)
    bitangent=np.cross(n,tangent)
    result=np.zeros(3,np.float32)
    for dx,dy in [(.52,.33),(-.36,-.57)]:
        ray=n*math.sqrt(1-dx*dx-dy*dy)+tangent*dx+bitangent*dy
        hit,normal,idx,dist=tree.ray_cast(Vector(p.tolist()),Vector(ray.tolist()),270.)
        if hit is None:
            result+=np.array([.070,.090,.14],np.float32)*.5
        else:
            q=np.asarray(hit[:],np.float32);nn=np.asarray(normal[:],np.float32)
            if np.dot(nn,-ray)<0:nn=-nn
            result+=(direct(q+nn*.14,nn,1)+np.array([.018,.024,.039]))*.13
    return result

def sample_surface(i,face,u,v):
    lo,hi=mins[i],maxs[i];p=(lo+hi)*.5;n=AXES[face]
    # Probe points on the real outer geometry envelope, just clear of fins.
    if face<2:
        p[0]=(hi[0]+.18 if face==0 else lo[0]-.18);p[2]=lo[2]+(hi[2]-lo[2])*u;p[1]=lo[1]+(hi[1]-lo[1])*v
    elif face<4:
        p[2]=(hi[2]+.18 if face==2 else lo[2]-.18);p[0]=lo[0]+(hi[0]-lo[0])*u;p[1]=lo[1]+(hi[1]-lo[1])*v
    else:
        p[1]=hi[1]+.18;p[0]=lo[0]+(hi[0]-lo[0])*u;p[2]=lo[2]+(hi[2]-lo[2])*v
    p=np.asarray(p,np.float32)
    extent=float(np.dot(hi-lo,abs(n)))+.4
    hit,normal,index,dist=tree.ray_cast(Vector(p.tolist()),Vector((-n).tolist()),extent)
    if hit is not None and int(triangle_owner[index])==i:
        actual=np.asarray(normal[:],np.float32)
        if np.dot(actual,n)>.20:
            p=np.asarray(hit[:],np.float32)+actual*.12
            n=actual
    # Lower dark material, local reflected sources, actual directional contrast.
    base=np.array([.048,.061,.095],np.float32)*(0.55+.45*max(float(n[1]),0))
    return np.clip(base+direct(p,n)+indirect(p,n),0.,3.0)

def bake_irradiance():
    count=len(buildings)*5
    atlas=np.zeros((math.ceil(count/COLS)*TH,COLS*TW,3),np.uint8)
    for i,b in enumerate(buildings):
        for face in range(5):
            tile=np.zeros((NY,NX,3),np.float32)
            for y in range(NY):
                for x in range(NX):
                    tile[y,x]=sample_surface(i,face,(x+.5)/NX,(y+.5)/NY)
            encoded=np.uint8(np.sqrt(np.clip(tile/3.0,0,1))*255+.5)
            idx=i*5+face; xx=(idx%COLS)*TW; yy=(idx//COLS)*TH
            atlas[yy:yy+TH,xx:xx+TW]=np.pad(encoded,((G,G),(G,G),(0,0)),mode='edge')
        if (i+1)%12==0:print("IRRADIANCE",i+1,len(buildings),flush=True)
    png_write(ART/"cine_irradiance.png",atlas)
    return atlas

def bake_volume():
    atlas=np.zeros((len(HEIGHTS)*VNZ,VNX,4),np.uint8)
    directional=np.zeros_like(atlas)
    directional[:,:,:3]=128
    for k,y in enumerate(HEIGHTS):
        for zi in range(VNZ):
            z=VZ0+(VZ1-VZ0)*(zi+.5)/VNZ
            for xi in range(VNX):
                x=-PERIOD*.5+PERIOD*(xi+.5)/VNX
                p=np.array([x,y,z],np.float32)
                # Solid interiors don't carry the city medium. Ground-level
                # atmosphere is denser; height slices are linearly interpolated.
                inside=np.flatnonzero(np.all((p>mins)&(p<maxs),axis=1))
                if len(inside):
                    hit,n,idx,dist=tree.ray_cast(Vector(p.tolist()),Vector((1.,0.,0.)),float(maxs[inside[0],0]-p[0]+.1))
                    if hit is not None and int(triangle_owner[idx]) in inside and n.x>.05:
                        continue
                if y<CITY_Y+20 and len(fabric_min):
                    if np.any(np.all((p>fabric_min)&(p<fabric_max),axis=1)):
                        continue
                height=max(y-CITY_Y,0)
                density=.10+.90*math.exp(-height/94.)
                density*=.90+.10*math.cos(x*2*math.pi/PERIOD*5+z*.014)
                rgb=np.array([.000020,.000047,.000124],np.float32)*density
                vector=np.zeros(3,np.float32);direct_luma=0.
                delta,dist,weight,order=candidates(p,volume=True)
                for j in order:
                    if weight[j]<.0007:continue
                    # Static source light and visibility in air space, traced
                    # against the same actual architecture as surface probes.
                    vis=visible(p,p+delta[j])
                    d=dist[j]/max(radius[j],.1)
                    contribution=haze[j]*math.exp(-d*d*2.0)*density*vis*.031
                    c=colors[j]*contribution
                    rgb+=c
                    luma=float(c@np.array([.2126,.7152,.0722]))
                    direct_luma+=luma
                    vector+=delta[j]/max(dist[j],.001)*luma
                alpha=min(1.,(.00014+.0017*density)/.004)
                atlas[k*VNZ+zi,xi,:3]=np.uint8(np.sqrt(np.clip(rgb/.012,0,1))*255+.5)
                atlas[k*VNZ+zi,xi,3]=round(alpha*255)
                if direct_luma>1e-9:
                    direction=vector/direct_luma
                    fraction=direct_luma/max(float(rgb@np.array([.2126,.7152,.0722])),1e-9)
                    directional[k*VNZ+zi,xi,:3]=np.uint8(np.clip(direction*.5+.5,0,1)*255+.5)
                    directional[k*VNZ+zi,xi,3]=round(min(1.,fraction)*255)
        print("VOLUME_SLICE",k+1,len(HEIGHTS),flush=True)
    png_write(ART/"cine_volume.png",atlas)
    # Periodic padding permits a single bilinear read per height without
    # filtering across unrelated height tiles or a wrap discontinuity.
    direction_pad=np.concatenate([directional[:,-1:],directional,directional[:,:1]],axis=1)
    png_write(ART/"metro_volume_direction.png",direction_pad)
    return atlas.shape

# Low-frequency angular radiance at actual facade points. Bake once, use
# interpolated height and face probes in the runtime material. This is an
# approximate static reflection, not a runtime ray tracer.
PROBE_N=32;PROBE_T=34;PROBE_COLS=24
def oct_direction(u,v):
    x,z=u*2-1,v*2-1;y=1-abs(x)-abs(z)
    if y<0:
        x,z=(1-abs(z))*(1 if x>=0 else -1),(1-abs(x))*(1 if z>=0 else -1)
    d=np.array([x,y,z],np.float32)
    return d/max(np.linalg.norm(d),.0001)
def probe_irradiance(i,p,n,atlas):
    # Select a directional baked face and its local atlas position.
    lo,hi=mins[i],maxs[i]
    q=np.asarray(p,dtype=float).copy()
    q[0]-=round((q[0]-centers[i,0])/PERIOD)*PERIOD
    u=np.clip((q-lo)/np.maximum(hi-lo,.001),0,1)
    axis=int(np.argmax(np.abs(n)))
    if axis==0:face=0 if n[0]>0 else 1;uv=u[[2,1]]
    elif axis==2:face=2 if n[2]>0 else 3;uv=u[[0,1]]
    else:face=4;uv=u[[0,2]]
    tile=i*5+face
    xx=tile%COLS*TW+G+round(float(uv[0])*(NX-1))
    yy=tile//COLS*TH+G+round(float(uv[1])*(NY-1))
    return (atlas[yy,xx,:].astype(np.float32)/255.)**2*3.
def hit_radiance(hit,n,idx,atlas):
    k=int(triangle_kind[idx]); c=np.asarray(triangle_color[idx],np.float32)
    i=int(triangle_owner[idx])
    p=np.asarray(hit[:],np.float32);normal=np.asarray(n[:],np.float32)
    irr=probe_irradiance(i,p,normal,atlas) if i>=0 else np.array([.07,.085,.12],np.float32)
    base=np.maximum(c,.02)**2.2
    result=base*irr*.30
    if k==84:
        result+=np.maximum(c,.02)**2.2*3.4
    elif k==69:
        result+=np.maximum(c,.02)**2.2*2.4
    elif k in (66,75):
        result+=np.maximum(c,.02)**2.2*(.62 if k==66 else .22)
    elif k==71:
        result+=np.maximum(c,.02)**2.2*.80
    elif k in (7,19,33,41,42,43,49,50):
        result+=np.maximum(c,.02)**2.2*(3.0 if k not in (33,43,50) else 7.0)
    elif k==8:result+=np.array([1.8,.025,.008],np.float32)
    elif k==32:result+=np.array([.12,.73,.14],np.float32)
    elif k in (1,2,4,5,12,13,15,16,27,30,34,35,38,39,44,45,46):
        # Approximate room radiance in the reflected geometry. The visible
        # facade still uses the actual detailed runtime occupancy/material.
        x=p[0] if abs(normal[2])>=abs(normal[0]) else p[2]
        floor=math.floor(float(p[1])/3.8);bay=math.floor(float(x)/3.2)
        pattern=math.sin(bay*17.213+floor*41.719+i*2.53)*43758.5453
        pattern-=math.floor(pattern)
        chance=.58 if k in (34,46) else .04 if k==35 else .24
        if pattern<chance:
            local_x=(float(p[0])+PERIOD*.5)%PERIOD-PERIOD*.5
            if Neon.contains(local_x):
                room=[.10,.32,.78] if pattern<chance*.45 else [.50,.16,.70] if pattern<chance*.78 else [.69,.42,.18]
            else:room=[.69,.42,.18] if pattern<chance*.60 else [.30,.48,.67]
            result+=np.array(room,np.float32)*(.8 if k==34 else .56)
        else:result+=np.array([.012,.024,.042],np.float32)
    return result
def bake_reflections(atlas):
    count=len(buildings)*6
    out=np.zeros((math.ceil(count/PROBE_COLS)*PROBE_T,PROBE_COLS*PROBE_T,3),np.uint8)
    depth_out=np.zeros_like(out)
    dirs=[oct_direction(x/(PROBE_N-1),y/(PROBE_N-1)) for y in range(PROBE_N) for x in range(PROBE_N)]
    for i,b in enumerate(buildings):
        lo,hi=mins[i],maxs[i]
        for face in range(3):
            for level,h in enumerate((.12,.56)):
                p=(lo+hi)*.5;p[1]=lo[1]+(hi[1]-lo[1])*h
                if face==0:p[0]=hi[0]+.32
                elif face==1:p[0]=lo[0]-.32
                else:p[2]=hi[2]+.32
                tile=np.zeros((PROBE_N,PROBE_N,3),np.float32)
                depth_tile=np.ones((PROBE_N,PROBE_N,3),np.float32)
                for j,d in enumerate(dirs):
                    hit,n,idx,dist=tree.ray_cast(Vector(p.tolist()),Vector(d.tolist()),950.)
                    if hit is None:
                        sky=max(0.,float(d[1]))
                        val=np.array([.012,.022,.046],np.float32)*(.45+.55*sky)
                    else:
                        val=hit_radiance(hit,n,idx,atlas)
                        trans=math.exp(-dist*.0007)
                        val=val*trans+np.array([.008,.014,.027],np.float32)*(1-trans)
                    tile[j//PROBE_N,j%PROBE_N]=val
                    depth_tile[j//PROBE_N,j%PROBE_N]=math.log2(1+(950 if hit is None else dist))/math.log2(951)
                enc=np.uint8(np.sqrt(np.clip(tile/4.,0,1))*255+.5)
                idx=i*6+face*2+level
                xx=idx%PROBE_COLS*PROBE_T;yy=idx//PROBE_COLS*PROBE_T
                out[yy:yy+PROBE_T,xx:xx+PROBE_T]=np.pad(enc,((1,1),(1,1),(0,0)),mode='edge')
                depth_out[yy:yy+PROBE_T,xx:xx+PROBE_T]=np.pad(np.uint8(np.clip(depth_tile,0,1)*255+.5),((1,1),(1,1),(0,0)),mode='edge')
        if (i+1)%24==0:print("REFLECTION",i+1,len(buildings),flush=True)
    png_write(ART/"metro_facade_reflection.png",out)
    png_write(ART/"metro_reflection_distance.png",depth_out)
    return out.shape

def surface_mesh(id):
    path=ART/(id+".glb")
    raw=bytearray(path.read_bytes())
    length=struct.unpack_from("<I",raw,12)[0]
    doc=json.loads(raw[20:20+length]);data_start=28+length
    attrs=doc["meshes"][0]["primitives"][0]["attributes"]
    def arr(key,w):
        a=doc["accessors"][attrs[key]]
        v=doc["bufferViews"][a["bufferView"]]
        return np.frombuffer(raw,dtype="<f4",count=a["count"]*w,
            offset=data_start+v.get("byteOffset",0)+a.get("byteOffset",0)).reshape(-1,w)
    v=arr("POSITION",3).copy();n=arr("NORMAL",3).copy()
    uv=arr("TEXCOORD_1",2)
    # Idempotent: if already indexed, the stored fractional seed stays intact.
    indices=np.arange(len(v),dtype=np.float32)
    seed=np.mod(uv[:,1],1.0)
    uv[:,1]=indices+np.minimum(np.rint(seed*128)/128,127./128.)
    del uv
    path.write_bytes(raw)
    imp=path.with_suffix(".glb.import")
    if imp.exists():
        config=imp.read_text(encoding="utf-8")
        config=config.replace("meshes/force_disable_compression=false","meshes/force_disable_compression=true").replace("meshes/generate_lods=true","meshes/generate_lods=false")
        imp.write_text(config,encoding="utf-8",newline="\n")
    return v,n

def surface_ao(p,n):
    up=np.array([0.,1.,0.],np.float32)
    if abs(n[1])>.90:up=np.array([0.,0.,1.],np.float32)
    t=np.cross(up,n);t/=max(float(np.linalg.norm(t)),.0001)
    b=np.cross(n,t)
    result=0.
    for a,c in ((.56,.43),(-.56,.43),(.56,-.43),(-.56,-.43),(0.,0.)):
        d=n*math.sqrt(1-a*a-c*c)+t*a+b*c
        hit,normal,index,dist=tree.ray_cast(Vector(p.tolist()),Vector(d.tolist()),3.4)
        if hit is None:result+=1.
        else:result+=min(1.,.18+dist/3.4)
    return result/5.

def bake_surface_lighting():
    # Dedicated visible front buildings and all landmark surfaces.
    offsets=[-1]*len(buildings);chunks=[];models={};count=0
    for i,b in enumerate(buildings):
        if not ("_front_" in b["block"] or b["hero"]):continue
        id=b["id"]
        if id not in models:models[id]=surface_mesh(id)
        v,n=models[id]
        p=v*np.asarray(b["s"],np.float32)+np.asarray(b["p"],np.float32)
        n=n/np.maximum(np.linalg.norm(n,axis=1,keepdims=True),.0001)
        points=p+n*.055
        # Map direct-light samples to actual vertices of each normal/spatial
        # group. Unlike an AABB chart, recessed window and beam normals are
        # independent and can see different emitters.
        keys=np.concatenate([np.floor(points/1.6).astype(np.int32),np.rint(n*12).astype(np.int32)],axis=1)
        _,representatives,inv=np.unique(keys,axis=0,return_index=True,return_inverse=True)
        values=np.zeros((len(representatives),3),np.float32)
        for j,k in enumerate(representatives):
            q=points[k];nn=n[k]
            base=np.array([.025,.035,.060],np.float32)*(.6+.4*max(nn[1],0.))
            values[j]=base+direct(q,nn)+indirect(q,nn)
        # Local AO sampled on finer actual surface points, retaining
        # column/glass interfaces and slab contact.
        keys=np.concatenate([np.rint(points/.24).astype(np.int32),np.rint(n*12).astype(np.int32)],axis=1)
        _,representatives,ao_inv=np.unique(keys,axis=0,return_index=True,return_inverse=True)
        ao=np.array([surface_ao(points[k],n[k]) for k in representatives],np.float32)
        rgb=values[inv]
        q=np.clip(rgb,0,16)
        encoded=np.uint8(np.sqrt(q/(q+1.25)*17.25/16)*255+.5)
        rgba=np.concatenate([encoded,np.uint8(np.clip(ao[ao_inv],0,1)*255+.5)[:,None]],axis=1)
        offsets[i]=count;count+=len(v);chunks.append(rgba)
        print("SURFACE_CHART",i,id,len(v),len(values),flush=True)
    width=2048
    out=np.zeros((math.ceil(count/width)*width,4),np.uint8)
    out[:count]=np.concatenate(chunks,axis=0)
    png_write(ART/"metro_surface_light.png",out.reshape(-1,width,4))
    gd=ROOT/"scripts/adventure/midnight_city/surface_lighting_layout.gd"
    gd.write_text("## Generated actual-surface irradiance / AO indices.\nextends RefCounted\nconst OFFSETS: Array = "+json.dumps(offsets)+"\n",encoding="utf-8",newline="\n")
    print("SURFACE_LIGHT_COMPLETE",count,"vertices",len(chunks),"buildings",flush=True)
    return count


FIELD_NX=round(PERIOD/3.0)
FIELD_NZ=8
FIELD_Z0=-67.0;FIELD_Z1=-40.0
FIELD_Y=(1.0,6.0)
FIELD_MAX=16.0
FIELD_K=1.25
def bake_road_field():
    atlas=np.zeros((len(FIELD_Y)*len(AXES)*FIELD_NZ,FIELD_NX,3),np.uint8)
    maximum=0.;clipped=0;channels=0
    # Road and actors sample same five directional irradiances. Source weights
    # and occlusion are the same geometry contract used for facade/air bakes.
    for yi,y in enumerate(FIELD_Y):
        for zi in range(FIELD_NZ):
            z=FIELD_Z0+(FIELD_Z1-FIELD_Z0)*zi/(FIELD_NZ-1)
            for xi in range(FIELD_NX):
                x=-PERIOD*.5+PERIOD*(xi+.5)/FIELD_NX
                p=np.array([x,y,z],np.float32)
                delta=positions-p
                delta[:,0]=(delta[:,0]+PERIOD/2)%PERIOD-PERIOD/2
                dist=np.linalg.norm(delta,axis=1);d=dist/radius
                fall=np.maximum(0,1-d/2.05)**2/(.35+d*d)
                fall*=1-beam+beam*np.clip(-np.sum(delta*source_normals,axis=1)/np.maximum(dist,.001),0,1)**.65
                weight=energy*fall
                result=np.zeros((len(AXES),3),np.float32)
                for j in np.argsort(weight)[-12:][::-1]:
                    if weight[j]<.008:continue
                    vis=visible(p,p+delta[j])
                    unit=delta[j]/max(dist[j],.001)
                    cos=np.maximum(AXES@unit,0.)
                    # Moderate ambient bounce included for the shaded side.
                    result+=((cos*.90+.10)[:,None])*colors[j][None,:]*weight[j]*vis*.42
                for a in range(len(AXES)):
                    q=np.clip(result[a],0,FIELD_MAX)
                    maximum=max(maximum,float(np.max(result[a])));clipped+=int(np.sum(result[a]>FIELD_MAX));channels+=len(q)
                    atlas[(yi*len(AXES)+a)*FIELD_NZ+zi,xi]=np.uint8(np.sqrt(q/(q+FIELD_K)*(FIELD_MAX+FIELD_K)/FIELD_MAX)*255+.5)
        print("ROAD_FIELD_LAYER",yi+1,flush=True)
    png_write(ART/"metro_road_irradiance.png",atlas)
    print("ROAD_FIELD_PEAK",maximum,"clipped_channels",clipped,"total",channels,flush=True)
    return atlas.shape

# Lower streets use their own metric irradiance field. Two height slices
# contain the same five directional lobes as the expressway, plus a mean
# incident-light direction for rough wet-surface specular response.
GROUND_NX,GROUND_NZ=360,136
GROUND_Z0,GROUND_Z1=-756.,-76.
GROUND_Y=[CITY_Y+.32,CITY_Y+5.55]
def bake_urban_field():
    atlas=np.zeros((len(GROUND_Y)*6*GROUND_NZ,GROUND_NX,3),np.uint8)
    maximum=0.;clip=0
    luma_axis=np.array([.2126,.7152,.0722],np.float32)
    for yi,y in enumerate(GROUND_Y):
        for zi in range(GROUND_NZ):
            z=GROUND_Z0+(GROUND_Z1-GROUND_Z0)*(zi+.5)/GROUND_NZ
            # Source-radius bound avoids scanning the entire city for each
            # texel. The same energy law and real BVH govern every sample.
            rows=np.flatnonzero(abs(positions[:,2]-z)<radius*2.05)
            for xi in range(GROUND_NX):
                x=-PERIOD*.5+PERIOD*(xi+.5)/GROUND_NX
                p=np.array([x,y,z],np.float32)
                delta=positions[rows]-p
                delta[:,0]=(delta[:,0]+PERIOD*.5)%PERIOD-PERIOD*.5
                dist=np.linalg.norm(delta,axis=1)
                rr=radius[rows]
                t=dist/rr
                unit=delta/np.maximum(dist[:,None],.001)
                fall=np.maximum(0,1-t/2.05)**2/(.35+t*t)
                fall*=1-beam[rows]+beam[rows]*np.clip(-np.sum(unit*source_normals[rows],axis=1),0,1)**.65
                weight=energy[rows]*fall
                out=np.zeros((5,3),np.float32)
                direction=np.zeros(3,np.float32);total=0.
                for k in np.argsort(weight)[-7:][::-1]:
                    if weight[k]<.007:continue
                    j=rows[k]
                    vis=visible(p,p+delta[k])
                    contribution=colors[j]*weight[k]*vis*.42
                    cosine=np.maximum(AXES@unit[k],0.)
                    out+=((cosine*.94+.06)[:,None])*contribution[None,:]
                    strength=float(contribution@luma_axis)
                    direction+=unit[k]*strength;total+=strength
                maximum=max(maximum,float(out.max()))
                clip+=int(np.sum(out>64.))
                q=np.clip(out,0,64.)
                rgb=np.uint8(np.sqrt(q/(q+3.)*67./64.)*255+.5)
                for k in range(5):atlas[(yi*6+k)*GROUND_NZ+zi,xi]=rgb[k]
                atlas[(yi*6+5)*GROUND_NZ+zi,xi]=np.uint8(np.clip(direction/max(total,1e-6)*.5+.5,0,1)*255+.5)
            if (zi+1)%34==0:print("URBAN_FIELD",yi+1,zi+1,GROUND_NZ,flush=True)
    png_write(ART/"metro_urban_light.png",atlas)
    print("URBAN_FIELD_COMPLETE",atlas.shape,"peak",maximum,"clipped",clip,flush=True)
    return atlas.shape

# Elevated infrastructure has its own metric transport field. 5 heights,
# 17 depth samples, six directional lobes, 6m periodic horizontal cells.
def bake_precinct_field():
    nx,nz=300,17; heights=(8.,12.,16.,20.,24.)
    axes=np.vstack((AXES,[0.,-1.,0.])).astype(np.float32)
    atlas=np.zeros((len(heights)*6*nz,nx,3),np.uint8)
    peak=0.;clips=0
    for yi,y in enumerate(heights):
        for zi,z in enumerate(np.linspace(-96.,-8.,nz)):
            for xi in range(nx):
                q=np.array([-PERIOD*.5+PERIOD*(xi+.5)/nx,y,z],np.float32)
                delta=positions-q
                delta[:,0]=(delta[:,0]+PERIOD*.5)%PERIOD-PERIOD*.5
                dist=np.linalg.norm(delta,axis=1);d=dist/radius
                unit=delta/np.maximum(dist[:,None],.001)
                fall=np.maximum(0,1-d/2.05)**2/(.35+d*d)
                fall*=1-beam+beam*np.clip(-np.sum(unit*source_normals,axis=1),0,1)**.65
                weight=energy*fall
                out=np.zeros((6,3),np.float32)
                for j in np.argsort(weight)[-14:][::-1]:
                    if weight[j]<.006:continue
                    inc=colors[j]*weight[j]*visible(q,q+delta[j])*.42
                    out+=(np.maximum(axes@unit[j],0)*.94+.06)[:,None]*inc
                peak=max(peak,float(out.max()));clips+=int(np.sum(out>16.))
                v=np.clip(out,0,16.)
                for k in range(6):
                    atlas[(yi*6+k)*nz+zi,xi]=np.uint8(np.sqrt(v[k]/(v[k]+1.25)*17.25/16.)*255+.5)
        print("PRECINCT_FIELD_LAYER",yi+1,flush=True)
    png_write(ART/"metro_precinct_irradiance.png",atlas)
    print("PRECINCT_FIELD_COMPLETE",atlas.shape,"peak",peak,"clipped",clips,flush=True)
    return atlas.shape

# The street fields can be refreshed independently after low-level road edits.
# Keep the full bake as the default for changes to the wider urban geometry.
if __name__ == "__main__":
    import sys
    if "--street-fields-only" in sys.argv:
        d=bake_road_field()
        f=bake_urban_field()
        h=bake_precinct_field()
        print("STREET_FIELDS_COMPLETE",d,f,h,flush=True)
    else:
        a=bake_irradiance()
        b=bake_volume()
        c=bake_reflections(a)
        d=bake_road_field()
        e=bake_surface_lighting()
        f=bake_urban_field()
        h=bake_precinct_field()
        print("BAKE_COMPLETE",a.shape,b,c,d,e,f,h,flush=True)
