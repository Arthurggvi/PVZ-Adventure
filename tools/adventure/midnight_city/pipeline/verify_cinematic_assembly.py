from pathlib import Path
import struct,json,math,re
import numpy as np
from urban_block_plan import wall_section
ROOT=Path(__file__).resolve().parents[4]
A=ROOT/"assets/adventure/midnight_city/world3d"
s=(ROOT/"scripts/adventure/midnight_city/cinematic_layout.gd").read_text(encoding="utf-8")
bs=json.loads(s.split("const BUILDINGS: Array = ",1)[1].split("\nconst FOG_SOURCES:",1)[0])
period=float(re.search(r"const PERIOD: float = ([-\d.]+)",s).group(1))
plan=json.loads((Path(__file__).parent/"urban_plan.json").read_text(encoding="utf-8"))
rail_y=float(re.search(r"const RAIL_Y: float = ([-\d.]+)",s).group(1))
infra=json.loads(s.split("const INFRA: Array = ",1)[1].split("\nconst BUILDINGS:",1)[0])
def bounds(n):
 d=(A/(n+".glb")).read_bytes();l=struct.unpack_from("<I",d,12)[0];g=json.loads(d[20:20+l]);a=g["accessors"][g["meshes"][0]["primitives"][0]["attributes"]["POSITION"]]
 return np.array(a["min"]),np.array(a["max"])
boxes=[]
for b in bs:
 lo,hi=bounds(b["id"]);p=np.array(b["p"]);sc=np.array(b["s"])
 assert np.max(np.abs(lo-np.array(b["mesh_min"])))<1e-4
 assert np.max(np.abs(hi-np.array(b["mesh_max"])))<1e-4
 boxes.append((p+lo*sc,p+hi*sc))
for i,(a,b) in enumerate(boxes):
 assert abs(a[1]+18.15)<1e-4,(i,a)
 assert b[2]<=-77.,(i,b)
 assert not (a[2]<-309.5 and b[2]>-320.5),(i,a,b)
 for j,(c,d) in enumerate(boxes[i+1:],i+1):
  shift=round(((a[0]+b[0])-(c[0]+d[0]))/(2*period))*period
  off=np.array([shift,0,0])
  ov=np.minimum(b,d+off)-np.maximum(a,c+off)
  assert not np.all(ov>-.749),(i,j,ov)
rail_lo,rail_hi=bounds("cine_rail_span")
support_lo,support_hi=bounds("cine_rail_support")
train_lo,train_hi=bounds("train")
road_lo,road_hi=bounds("cine_highway_deck")
service_lo,service_hi=bounds("cine_roadside_service")
assert rail_y+support_lo[1]<=-18.15 and rail_y+support_lo[1]>=-18.8
assert support_hi[1]>=-2.225
assert abs(rail_y+.11+train_lo[1]-(rail_y+rail_hi[1]))<1e-4
assert road_lo[1]<=-18.15 and road_hi[1]<0
assert -41.95+service_lo[2]>-43.8
assert service_lo[1]<=-18.15
# Audit building/infrastructure envelopes from real imported model bounds.
for e in infra:
 lo,hi=bounds(e["id"]);pos=np.array(e["p"]);scale=np.array(e["s"])
 c=pos+np.minimum(lo*scale,hi*scale);d=pos+np.maximum(lo*scale,hi*scale)
 if e["id"].startswith("metro_near_") or e["id"]=="metro_sensor":
  assert c[2]>=-43.8,(e,c)
 for i,(a,b) in enumerate(boxes):
  shift=round(((a[0]+b[0])-(c[0]+d[0]))/(2*period))*period
  off=np.array([shift,0,0])
  if i in e.get("attachments",[]):
   assert e["id"].startswith("metro_skywalk_") and len(e["attachments"])==2
   side=1 if i==e["attachments"][0] else -1
   y,z=e["p"][1:]
   vals=[wall_section(bs[i],y+dy,z+dz,side) for dy in (-2.208,2.208) for dz in (-2.024,2.024)]
   expected=min(vals)-.09 if side>0 else max(vals)+.09
   assert abs(expected-(c[0] if side>0 else d[0]))<.002
   continue
  assert not np.all(np.minimum(b,d+off)-np.maximum(a,c+off)>.05),(i,e["id"],e["p"])
# Every footprint belongs to exactly one deliberately planned parcel.
assert plan["period"]==period
assert len(plan["parcels"])==len(bs)
blocks={x["id"]:x for x in plan["blocks"]}
assert sorted(p["building"] for p in plan["parcels"])==list(range(len(bs)))
for p in plan["parcels"]:
 i=p["building"];a,b=boxes[i];l,back,r,front=p["rect"]
 assert p["block"]==bs[i]["block"] and p["block"] in blocks
 assert a[0]>=l-.001 and b[0]<=r+.001 and a[2]>=back-.001 and b[2]<=front+.001
 assert abs(b[2]-(front-p.get("setback",1.0)))<.001
 L,B,R,F=blocks[p["block"]]["rect"]
 assert L<=l and B<=back and R>=r and F>=front
for block in blocks.values():
 lots=[p for p in plan["parcels"] if p["block"]==block["id"]]
 assert lots,block
 l,back,r,front=block["rect"]
 covered=sum(p["rect"][2]-p["rect"][0] for p in lots)
 assert covered/(r-l)>.97,block
# Road collector segments connect the reserved cross avenues; width is measured
# from actual bounds, and intersections retain the avenue's traversable deck.
for z in plan["streets"]:
 spans=sorted((e["p"][0]+bounds(e["id"])[0][0],e["p"][0]+bounds(e["id"])[1][0]) for e in infra if e["id"].startswith("metro_collector_") and e["p"][2]==z)
 assert len(spans)==len(plan["avenues"])+1
 assert abs(spans[0][0]+period/2)<.001 and abs(spans[-1][1]-period/2)<.001
 for (a,b), (c,d),avenue in zip(spans,spans[1:],plan["avenues"]):
  x=avenue["x"];w=avenue["junction_half_width"]
  assert abs(b-(x-w))<.001 and abs(c-(x+w))<.001

assert sum(e["id"].startswith("metro_skywalk_") for e in infra)==3
assert sum(e["id"]=="metro_lower_avenue" for e in infra)==6
assert sum(e["id"]=="metro_ramp" for e in infra)==3
assert sum(e["id"] in ("metro_cross_span","metro_cross_truss","metro_cross_rib") for e in infra)==3
assert all(e["mask"]==(2 if e["id"] in ("metro_cross_portal","metro_cross_approach","metro_cross_support_far") else 8) for e in infra if e["id"].startswith("metro_cross_"))
for x in plan["rail_supports"]:
 for a in plan["avenues"]:
  assert abs((x-a["x"]+period/2)%period-period/2)>a["half_width"]+4
assert max(np.diff(sorted(plan["rail_supports"])+[plan["rail_supports"][0]+period]))<=72
assert sum(e["id"]=="metro_landmark_plaza" for e in infra)==len(plan["vistas"])
for b in bs:
 if b["hero"] or b["id"].startswith(("metro_premium_","metro_skyline_")):
  assert max(b["s"])-min(b["s"])<1e-6
front=[b for b in bs if blocks[b["block"]]["row"]=="front"]
hero=[b for b in bs if b["hero"]]
assert all(b["id"].startswith("metro_premium_") or b["id"] in ("metro_reveal_podium","metro_district_divider") for b in front)
front_towers=[b for b in front if b["id"]!="metro_reveal_podium"]
front_plazas=[b for b in front if b["id"]=="metro_reveal_podium"]
assert len(front_plazas)==5 and min(b["bounds"][1] for b in front_towers)>=80
canyon=[b for b in front if b["id"]=="metro_district_divider"]
assert len(canyon)==2 and min(b["bounds"][1] for b in canyon)>=225
assert all(abs(b["p"][2]+b["mesh_max"][2]*b["s"][2]+97.)<.001 for b in canyon)
shafts=[e for e in infra if e["id"].startswith("metro_near_") and e["p"][2]==-26.8]
precinct=json.loads((Path(__file__).parent/"foreground_precinct_manifest.json").read_text(encoding="utf8"))
assert len(shafts)==sum(1 for s in precinct["shafts"] if s[2]==-26.8)
assert sum(e["id"]=="metro_sensor" for e in infra)==len(precinct["sensors"])
assert sum(e["id"].startswith("metro_near_") for e in infra)==len(precinct["shafts"])
for e in shafts:
 lo,hi=bounds(e["id"]);a=np.array(e["p"])+lo*np.array(e["s"]);b=np.array(e["p"])+hi*np.array(e["s"])
 assert abs(a[1]+18.15)<.001 and a[2]>-43.8
 for other in infra:
  if other is e:continue
  ll,hh=bounds(other["id"]);c=np.array(other["p"])+ll*np.array(other["s"]);d=np.array(other["p"])+hh*np.array(other["s"])
  assert not np.all(np.minimum(b,d)-np.maximum(a,c)>.05),(e,other)
assert sum(b.get("live",False) for b in bs)==2
assert sum(e["id"]=="metro_halo_works" for e in infra)==2
assert sum(e["id"]=="metro_elevated_concourse" for e in infra)>=12
assert sum(b["id"]=="metro_mega_gateway" for b in hero)==1
assert sum(e["id"]=="metro_media_marquee" for e in infra)>=1
assert len(hero)==len(plan["vistas"])
assert min(b["bounds"][1] for b in hero)>=330
assert min(b["bounds"][0] for b in hero)>=95
assert len(set(b["id"] for b in bs if blocks[b["block"]]["row"]=="skyline"))>=10
# Confirm both camera projective models coincide on actual curb,
# across the visible road width rather than at a single point.
F=3100.;pitch=math.radians(35);h=43.;z=-63.2
depth=h*math.sin(pitch)-z*math.cos(pitch)
seam=400-F*(-h*math.cos(pitch)-z*math.sin(pitch))/depth
beats=json.loads(re.search(r'const CINEMATIC_BEATS: Array = (\[[^\n]+\])',s).group(1))
registration_error=0.
for route in np.linspace(0,period,361):
 Fc=plan["base_focal"];tilt_deg=plan["base_tilt"]
 for beat in beats:
  dist=abs((beat["x"]+route+period*.5)%period-period*.5)
  t=np.clip((dist-12)/(beat["width"]-12),0,1)
  w=1-t*t*(3-2*t)
  Fc=Fc+(beat["focal"]-Fc)*w;tilt_deg=tilt_deg+(beat["tilt"]-tilt_deg)*w
 d=depth*Fc/F;up=(220-seam)*d/Fc
 tilt=math.radians(tilt_deg)
 cy=-d*math.sin(tilt)-up*math.cos(tilt);cz=z+d*math.cos(tilt)-up*math.sin(tilt)
 for x in [-17.,-8.,0.,8.,17.]:
  near=np.array([711+F*x/depth,seam])
  delta=np.array([x,-cy,z-cz]);dc=delta[1]*math.sin(tilt)-delta[2]*math.cos(tilt);uc=delta[1]*math.cos(tilt)+delta[2]*math.sin(tilt)
  city=np.array([711+Fc*x/dc,220-Fc*uc/dc])
  error=float(np.linalg.norm(near-city))
  registration_error=max(registration_error,error)
  assert error<1e-6
print(json.dumps({"route_m":period,"front_premium":len(front_towers),"front_plazas":len(front_plazas),"min_front_tower_height_m":min(b["bounds"][1] for b in front_towers),"min_hero_height_m":min(b["bounds"][1] for b in hero),"max_hero_height_m":max(b["bounds"][1] for b in hero),"landmark_vistas":len(plan["vistas"]),"rail_supports":len(plan["rail_supports"]),"planned_blocks":len(blocks),"parcels":len(plan["parcels"]),"buildings":len(bs),"building_families":len(set(b["id"] for b in bs)),"infrastructure":len(infra),"building_infrastructure_conflicts":0,"periodic_envelope_conflicts":0,"rail_foot_y":rail_y+support_lo[1],"train_rail_gap":float(rail_y+.11+train_lo[1]-(rail_y+rail_hi[1])),"highway_ground_y":road_lo[1],"roadside_clearance":float(-41.95+service_lo[2]+43.8),"lens_phases_checked":361,"curb_registration_error_px":registration_error},indent=2))
