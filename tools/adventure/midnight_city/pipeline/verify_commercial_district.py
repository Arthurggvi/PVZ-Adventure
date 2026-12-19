"""Verify generated media manifest, native atlas, real mesh slots and sources."""
from pathlib import Path
import json,struct,math,collections
import numpy as np
from PIL import Image
ROOT=Path(__file__).resolve().parents[4]
ART=ROOT/"assets/adventure/midnight_city/world3d"
doc=json.loads((Path(__file__).parent/"commercial_manifest.json").read_text(encoding="utf8"))
panels=doc["panels"];sources=doc["sources"];campaigns=doc["campaigns"]
assert doc["schema"]==2
assert len(sources)==sum(len(p["faces"]) for p in panels)
assert [p["id"] for p in panels]==list(range(len(panels)))
owners=set(p["owner"] for p in panels if p["owner"]>=0)
kinds=collections.Counter(p["category"] for p in panels)
assert len(owners)>=20 and kinds["large"]+kinds["hero"]>=30 and kinds["small"]>=60 and kinds["hero"]>=3
assert sum(p["live"] for p in panels)==2
assert len({p["campaign"].split("|")[0] for p in panels})>=25
assert sum(len(seq)>1 for seq in campaigns.values())>=12
W,H=Image.open(ART/"commercial_atlas.webp").size
assert W<=4096 and H<=4096
rects=[]
for key,seq in campaigns.items():
    assert len(seq)>0
    for f in seq:
        u,v,w,h=f["uv"];assert 0<=u<u+w<=1 and 0<=v<v+h<=1
        assert all(0<=x<=1 for x in f["rgb"])
        a=np.array([u*W,v*H]);b=a+np.array([w*W,h*H])
        for c,d in rects:assert not np.all(np.minimum(b,d)-np.maximum(a,c)>.05)
        rects.append((a,b))
display_counts=collections.Counter();frame_counts=collections.Counter()
for name in doc["batches"]+doc["near_batches"]:
    data=(ART/(name+".glb")).read_bytes();n=struct.unpack_from("<I",data,12)[0]
    glb=json.loads(data[20:20+n]);buf=data[28+n:];p=glb["meshes"][0]["primitives"][0]
    def read(i,width,dtype):
        a=glb["accessors"][i];v=glb["bufferViews"][a["bufferView"]]
        return np.frombuffer(buf,dtype=dtype,count=a["count"]*width,offset=v.get("byteOffset",0)+a.get("byteOffset",0)).reshape(-1,width)
    vs=read(p["attributes"]["POSITION"],3,"<f4")
    uv=read(p["attributes"]["TEXCOORD_1"],2,"<f4")
    faces=read(p["indices"],1,"<u4").reshape(-1,3)
    for face in faces:
        key=uv[face]
        assert np.max(abs(key-key[0]))<1e-4
        slot=int(round(float(key[0,0])));assert 0<=slot<len(panels)
        assert not panels[slot]["legacy"]
        if key[0,1]<.5 or key[0,1]>1.5:display_counts[slot]+=1
        else:frame_counts[slot]+=1
        assert np.all(np.isfinite(vs[face]))
by_id=collections.defaultdict(list)
for source in sources:by_id[source["panel"]].append(source)
forms=collections.Counter(p["form"] for p in panels)
for p in panels:
    i=p["id"];ss=by_id[i]
    assert len(ss)==len(p["faces"])
    for f,s in zip(p["faces"],ss):
        n=np.asarray(f["normal"],float)
        assert abs(np.linalg.norm(n)-1.0)<.00001
        assert np.max(np.abs(np.asarray(s["normal"])-n))<.00001
        assert np.max(abs(np.asarray(s["p"])-(np.asarray(f["p"])+n*.48)))<.001
        assert s["owner"]==p["owner"] and s["commercial"] and s["beam"]==1
        assert s["energy"]>0 and s["haze"]>=0
    assert all(math.isfinite(float(v)) for v in p["p"]+p["size"])
    if p["legacy"]:assert display_counts[i]==0
    elif p["form"]=="hologram":assert display_counts[i]>=0 and frame_counts[i]>0
    else:assert display_counts[i]>=2 and frame_counts[i]>=10
    if p["form"]=="blade":
        assert len(p["faces"])==2
        assert np.dot(p["faces"][0]["normal"],p["faces"][1]["normal"])<-.99
    if p["form"]=="folded":assert len(p["faces"])==3
assert forms["blade"]>=20 and forms["folded"]>=4 and forms["neon"]>=4
precinct=json.loads((Path(__file__).parent/"foreground_precinct_manifest.json").read_text(encoding="utf8"))
near_expected=sum(1 for s in precinct["shafts"] if s[2]==-26.8)+len(precinct["signs"])
assert forms["hologram"]==2 and forms["bridge"]==3 and forms["near"]==near_expected
assert len(doc["holograms"])==2 and len(doc["near_batches"])==near_expected
xs=sorted(p["p"][0] for p in panels if p["category"]!="small")
gap=max(np.diff(xs+[xs[0]+doc["period"]]))
print(json.dumps(dict(buildings=len(owners),panels=len(panels),counts=kinds,live=2,designs=len({p["campaign"].split("|")[0] for p in panels}),frames=len(rects),animated_variants=sum(len(v)>1 for v in campaigns.values()),atlas=[W,H],batches=len(doc["batches"]),max_large_center_gap_m=round(float(gap),2),geometry_errors=0,forms=forms,emitter_facets=len(sources)),ensure_ascii=False))
