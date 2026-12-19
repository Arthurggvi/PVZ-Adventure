"""Validate the indexed surface-light contract without importing Blender."""
from pathlib import Path
import json,struct,re
import numpy as np

ROOT=Path(__file__).resolve().parents[4]
ART=ROOT/"assets/adventure/midnight_city/world3d"
LAYOUT=ROOT/"scripts/adventure/midnight_city"
src=(LAYOUT/"cinematic_layout.gd").read_text(encoding="utf-8")
buildings=json.loads(src.split("const BUILDINGS: Array = ",1)[1].split("\nconst FOG_SOURCES:",1)[0])
offsets=json.loads(re.search(r"const OFFSETS: Array = (\[[^\n]+\])",(LAYOUT/"surface_lighting_layout.gd").read_text(encoding="utf-8")).group(1))
assert len(buildings)==len(offsets)

def dimensions(name):
    data=(ART/name).read_bytes()
    assert data[:8]==b"\x89PNG\r\n\x1a\n"
    return struct.unpack_from(">II",data,16)

def model_contract(name):
    raw=(ART/(name+".glb")).read_bytes()
    n=struct.unpack_from("<I",raw,12)[0]
    g=json.loads(raw[20:20+n])
    prim=g["meshes"][0]["primitives"][0]
    assert len(g["meshes"])==1 and len(g["meshes"][0]["primitives"])==1
    a=g["accessors"][prim["attributes"]["TEXCOORD_1"]]
    v=g["bufferViews"][a["bufferView"]]
    assert a["componentType"]==5126 and a["type"]=="VEC2"
    uv=np.ndarray((a["count"],2),dtype="<f4",buffer=raw,
        offset=28+n+v.get("byteOffset",0)+a.get("byteOffset",0),
        strides=(v.get("byteStride",8),4))
    assert np.array_equal(np.floor(uv[:,1]),np.arange(len(uv))),name
    cfg=(ART/(name+".glb.import")).read_text(encoding="utf-8")
    assert "meshes/force_disable_compression=true" in cfg,name
    assert "meshes/generate_lods=false" in cfg,name
    return len(uv)

models={}
total=0
instances=0
for b,offset in zip(buildings,offsets):
    eligible="_front_" in b["block"] or b["hero"]
    assert (offset>=0)==eligible,b["id"]
    if not eligible:continue
    name=b["id"]
    if name not in models:models[name]=model_contract(name)
    assert offset==total,(name,offset,total)
    total+=models[name]
    instances+=1
w,h=dimensions("metro_surface_light.png")
assert w==2048 and 0<=w*h-total<w
assert dimensions("metro_room_vignettes.png")== (1536,512)
assert dimensions("metro_reflection_distance.png")==dimensions("metro_facade_reflection.png")
print(json.dumps({"indexed_models":len(models),"surface_instances":instances,
 "surface_vertex_count":total,"atlas":[w,h],"rooms_atlas":dimensions("metro_room_vignettes.png"),
 "reflection_distance_atlas":dimensions("metro_reflection_distance.png")},indent=2))
