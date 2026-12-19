"""Audit actual exported bridge meshes and shared vehicle alignment."""
from pathlib import Path
import struct,json
import numpy as np
from foreground_assets import ROOT,OUT,ROAD,DRIVE,LANE,SPLIT,FAR,END,deck_y

def attrs(name):
    data=(OUT/(name+".glb")).read_bytes()
    length=struct.unpack_from("<I",data,12)[0]
    doc=json.loads(data[20:20+length])
    binary=data[28+length:]
    primitive=doc["meshes"][0]["primitives"][0]
    result={}
    for label,n in [("POSITION",3),("NORMAL",3),("TEXCOORD_1",2)]:
        a=doc["accessors"][primitive["attributes"][label]]
        v=doc["bufferViews"][a["bufferView"]]
        result[label]=np.frombuffer(binary,dtype="<f4",count=a["count"]*n,offset=v.get("byteOffset",0)+a.get("byteOffset",0)).reshape(-1,n).astype(float)
    return result

layout=(ROOT/"scripts/adventure/midnight_city/cinematic_layout.gd").read_text(encoding="utf-8")
infra=json.loads(layout.split("const INFRA: Array = ",1)[1].split("\nconst BUILDINGS:",1)[0])
spans={"metro_cross_span","metro_cross_truss","metro_cross_rib"}
pieces=spans|{"metro_cross_approach","metro_cross_near"}
seams={}
road_vertices=0
for e in infra:
    name=e["id"]
    if name not in pieces:continue
    assert e["s"]==[1,1,1],e
    a=attrs(name)
    v=a["POSITION"]+np.array([0,e["p"][1],e["p"][2]])
    h=np.array([deck_y(z) for z in v[:,2]])
    road=v[np.abs(a["TEXCOORD_1"][:,0]-ROAD)<.01]
    assert len(road)>0
    assert np.max(np.abs(np.abs(road[:,0])-DRIVE))<1e-4,name
    assert max(abs(y-deck_y(z)) for _,y,z in road)<1e-4,name
    road_vertices+=len(road)
    # The entire low vehicle envelope must be free of tall fixtures.
    inside=(np.abs(v[:,0])<DRIVE-.06)&(v[:,1]>h+.09)&(v[:,1]<h+2.4)
    assert not np.any(inside),(name,v[inside][:8])
    for z in (SPLIT,-30.):
        edge=road[np.abs(road[:,2]-z)<1e-4]
        if len(edge):
            s={(round(x,4),round(y,4)) for x,y,_ in edge}
            key=(e["p"][0],z)
            seams.setdefault(key,[]).append(s)

assert len(seams)==6,seams.keys()
for key,ends in seams.items():
    assert len(ends)==2 and ends[0]==ends[1],(key,ends)
vehicle=attrs("sedan")["POSITION"]
half=float(np.max(np.abs(vehicle[:,2])))*.82
assert LANE+half<DRIVE
assert 2*LANE>2*half
samples=np.linspace(FAR,END,12000)
grade=max(abs(np.diff([deck_y(z) for z in samples])/np.diff(samples)))
assert grade<.11,grade
print(json.dumps({"bridge_instances":3,"mesh_pieces":15,"road_vertices":road_vertices,"exact_seams":len(seams),"max_grade_percent":round(grade*100,3),"car_side_clearance_m":round(DRIVE-LANE-half,3),"lane_obstructions":0},indent=2))
