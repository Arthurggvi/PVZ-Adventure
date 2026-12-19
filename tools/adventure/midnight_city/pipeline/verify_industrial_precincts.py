"""Checks the actual exported industrial assets and articulated train contract."""
from pathlib import Path
import json,struct,math
import numpy as np
from build_world3d_geometry import ROOT,OUT
P=Path(__file__).parent
doc=json.loads((P/"foreground_precinct_manifest.json").read_text(encoding="utf8"))
def mesh(id):
    raw=(OUT/(id+".glb")).read_bytes();n=struct.unpack_from("<I",raw,12)[0]
    d=json.loads(raw[20:20+n]);b=raw[28+n:];prim=d["meshes"][0]["primitives"][0]
    def read(i,width,t):
        a=d["accessors"][i];v=d["bufferViews"][a["bufferView"]]
        return np.frombuffer(b,dtype=t,count=a["count"]*width,offset=v.get("byteOffset",0)+a.get("byteOffset",0)).reshape(-1,width)
    return read(prim["attributes"]["POSITION"],3,"<f4"),read(prim["attributes"]["TEXCOORD_1"],2,"<f4"),read(prim["indices"],1,"<u4").reshape(-1,3)
def sample(p,d,s):
    i=int(np.clip(np.searchsorted(d,s,side="right")-1,0,len(d)-2))
    u=np.clip((s-d[i])/(d[i+1]-d[i]),0,1)
    t=p[min(i+2,len(p)-1)]-p[max(i-1,0)];t/=np.linalg.norm(t)
    return p[i]*(1-u)+p[i+1]*u,t
def side(t):return np.array([-t[2],0,t[0]])
def distance(p,q):
    seg=p[1:]-p[:-1];a=p[:-1];u=np.clip(np.sum((q-a)*seg,axis=1)/np.sum(seg*seg,axis=1),0,1)
    return np.min(np.linalg.norm(q-a-seg*u[:,None],axis=1))
# Bound actual car/cab geometry, bogies, rubber and glazing.
names=["metro_precinct_train_body","metro_precinct_train_glass","metro_precinct_train_bogie","metro_precinct_train_joint"]
data={id:mesh(id) for id in names}
for id,(v,uv,f) in data.items():
    assert np.all(np.isfinite(v))
    assert f.max()<len(v)
    print(id,len(f),"triangles",v.min(0).round(4).tolist(),v.max(0).round(4).tolist(),sorted(set(np.round(uv[:,0]).astype(int))))
body,uv,_=data[names[0]]
assert {96,97,98,99,100,101,102,103,104}.issubset(set(uv[:,0].astype(int)))
bogie=data[names[2]][0]
assert abs(float(bogie[:,1].min()))<.006
# Geometry uses ±0.77m rails, independent wheel positions on curve.
car_offset=3.34;axle_offset=1.86
runtime=(ROOT/"scripts/adventure/midnight_city/city_foreground_transit.gd").read_text(encoding="utf8")
import re
car_offset=float(re.search(r"CAR_OFFSET: float = ([0-9.]+)",runtime).group(1))
axle_offset=float(re.search(r"AXLE_OFFSET: float = ([0-9.]+)",runtime).group(1))
for line in doc["routes"]:
    p=np.array(line["points"]);d=np.array(line["dist"])
    n=np.array([side(sample(p,d,float(s))[1]) for s in d])
    rails=[p+n*sg*.77 for sg in (-1,1)]
    max_error=0.;min_gap=100.;max_gap=0.
    for s in np.linspace(8.2,d[-1]-8.2,1001):
        ends=[]
        for sign in (-1,1):
            q=s+sign*car_offset
            a,ta=sample(p,d,q-axle_offset);b,tb=sample(p,d,q+axle_offset)
            for pt,t in ((a,ta),(b,tb)):
                for sg,rail in zip((-1,1),rails):
                    max_error=max(max_error,distance(rail,pt+side(t)*sg*.77))
            center=(a+b)*.5;axis=(b-a)/np.linalg.norm(b-a)*sign
            # Inner ends: true car transform and physical rear bulkhead.
            ends.append((center-axis*3.30,axis))
        x,ax=ends[0];y,bx=ends[1];gap=np.linalg.norm(y-x)
        # Project rear end corner separation onto central track tangent.
        _,t=sample(p,d,s)
        for sg in (-1,1):
            # Same world-side corner on oppositely facing cabs.
            a=x+side(-ax)*sg*1.28;b=y+side(bx)*sg*1.28
            min_gap=min(min_gap,float((b-a)@t))
        max_gap=max(max_gap,gap)
    print("TRACK",line["id"],"wheel_rail_lateral_m",round(max_error,5),"min_inner_corner_gap_m",round(min_gap,5),"max_joint_length_m",round(max_gap,5))
    assert max_error<.02
    assert min_gap>=.015,(line["id"],min_gap)
# Nominal station edge gap and wheel crown alignment.
width=float(np.max(np.abs(body[:,2])))
print("platform_edge_gap_m",round(1.60-width,4))
assert .10<1.60-width<.28
assert len(doc["overhead"])==3
assert len(doc["sources"])>=24
print("INDUSTRIAL_GEOMETRY_PASS")
