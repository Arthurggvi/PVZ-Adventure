"""Geometry-envelope cinematic visibility regression, not pixel acceptance."""
import json,math,struct,argparse,re
from pathlib import Path
import numpy as np
root=Path(__file__).resolve().parents[4]
s=(root/"scripts/adventure/midnight_city/cinematic_layout.gd").read_text(encoding="utf-8")
bs=json.loads(s.split("const BUILDINGS: Array = ",1)[1].split("\nconst FOG_SOURCES:",1)[0])
plan=json.loads((Path(__file__).parent/"urban_plan.json").read_text(encoding="utf-8"))
rowmap={b["id"]:b["row"] for b in plan["blocks"]}
rows=np.array([rowmap[b["block"]] for b in bs])
hero=np.array([b["hero"] for b in bs])
ps=np.array([b["p"] for b in bs]);sc=np.array([b["s"] for b in bs]);lo=ps+np.array([b["mesh_min"] for b in bs])*sc;hi=ps+np.array([b["mesh_max"] for b in bs])*sc
beats=json.loads(s.split("const CINEMATIC_BEATS: Array = ",1)[1].split("\n",1)[0])
period=plan["period"]; main_depth=43*math.sin(math.radians(35))+63.2*math.cos(math.radians(35)); seam=358.3677454
def lens(route):
    f=plan["base_focal"];tilt=plan["base_tilt"]
    for b in beats:
        dist=abs((b["x"]+route+period/2)%period-period/2)
        t=np.clip((dist-12)/(b["width"]-12),0,1);w=1-t*t*(3-2*t)
        f+=(b["focal"]-f)*w;tilt+=(b["tilt"]-tilt)*w
    theta=math.radians(tilt);d=main_depth*f/3100;up=(220-seam)*d/f
    return f,theta,np.array([0.,-d*math.sin(theta)-up*math.cos(theta),-63.2+d*math.cos(theta)-up*math.sin(theta)])
def projection(points,f,t,cam):
    q=points-cam;d=q[:,1]*math.sin(t)-q[:,2]*math.cos(t);u=q[:,1]*math.cos(t)+q[:,2]*math.sin(t)
    return np.column_stack((711+f*q[:,0]/d,220-f*u/d))
print("CAMERAS", "near",[0,43,0], "city",lens(0)[2].tolist(),"separation",np.linalg.norm(lens(0)[2]-[0,43,0]))
for i in np.where(hero)[0]:
    route=(-ps[i,0])%period;f,t,c=lens(route);off=round((ps[i,0]+route)/period)*period;delta=np.array([route-off,0,0])
    corners=np.array([[x,y,z] for x in (lo[i,0],hi[i,0]) for y in (lo[i,1],hi[i,1]) for z in (lo[i,2],hi[i,2])])+delta
    xy=projection(corners,f,t,c)
    # Front and top edges before clipping to HUD or other geometry.
    print("HERO",bs[i]["id"],"at",round(route,1),"focal",round(f,1),"AABB y min max",np.round([xy[:,1].min(),xy[:,1].max()],1),"width",round(np.ptp(xy[:,0]),1))
# Envelope visibility estimate in central unobstructed band (not a rasterized
# mesh visibility measurement). Include periodic copies. 72 route samples.
coords=np.array([[x,y] for y in np.linspace(170,335,22) for x in np.linspace(12,1410,76)])
tot={k:0 for k in ("front","inner","rail","core","deep","skyline","none","hero")}
fractions=[]
for route in np.arange(0,period,25):
    f,t,c=lens(route)
    sy=(220-coords[:,1])/f
    rays=np.column_stack(((coords[:,0]-711)/f,np.sin(t)+sy*np.cos(t),-np.cos(t)+sy*np.sin(t)))
    off=(ps[:,0]+route+period/2)%period-period/2-ps[:,0]
    l=lo+np.column_stack((off,np.zeros(len(bs)),np.zeros(len(bs))))
    h=hi+np.column_stack((off,np.zeros(len(bs)),np.zeros(len(bs))))
    inv=1/np.where(abs(rays)<1e-9,1e-9,rays)
    a=(l[None,:,:]-c)*inv[:,None,:];b=(h[None,:,:]-c)*inv[:,None,:]
    near=np.min(np.array([a,b]),axis=0).max(axis=2)
    far=np.max(np.array([a,b]),axis=0).min(axis=2)
    near=np.where((far>np.maximum(near,0))&(near>0),near,np.inf)
    inds=near.argmin(axis=1);ok=np.isfinite(near.min(axis=1))
    for k in ("front","inner","rail","core","deep","skyline"):
        tot[k]+=int(np.sum(ok&(rows[inds]==k)))
    tot["none"]+=int(np.sum(~ok));tot["hero"]+=int(np.sum(ok&hero[inds]))
    fractions.append(np.sum(ok&hero[inds])/len(coords))
n=72*len(coords)
print("ENVELOPE COVERAGE in band logical y=170..335", {k:round(v/n*100,2) for k,v in tot.items()})
print("HERO percentage by phase max",round(max(fractions)*100,2),"median",round(float(np.median(fractions))*100,2),"phases <1%:",sum(x<.01 for x in fractions))
print("front height and z",np.round(np.percentile((hi-lo)[rows=="front",1],[0,50,100]),1),np.round(np.percentile(hi[rows=="front",2],[0,50,100]),1))

assert (tot["front"]+tot["inner"])/n<.70
# Ground and lower-layer structures become visible in this version;
# report hero visibility but don't optimize for persistent glowing towers.
# Keep the horizontal horizon/vertical camera motion constrained.
hs=[];dy=[]
for route in np.linspace(0,period,1441):
    f,t,c=lens(route);ff,tt,cc=lens(route+40/30)
    hs.append(220+f*math.tan(t))
    points=np.array([[0,y,z] for y,z in [(20,-120),(40,-160),(100,-620),(220,-620),(220,-1200)]],float)
    a=projection(points,f,t,c);b=projection(points,ff,tt,cc)
    mask=(a[:,1]>=-20)&(a[:,1]<400)
    if np.any(mask):dy.extend(abs(a[mask,1]-b[mask,1]).tolist())
assert max(hs)-min(hs)<45
assert max(dy)<2.0
print("LENS_HORIZON_SWING",round(max(hs)-min(hs),3),"MAX_VERTICAL_PX_PER_30FPS",round(max(dy),3))
# Two selected, separated live parcels; actual backlight structures placed
# behind the gold monuments and not replacing a screen.
sources=json.JSONDecoder().raw_decode(s.split("const STATIC_SOURCES: Array = ",1)[1].lstrip())[0]
infra=json.loads(s.split("const INFRA: Array = ",1)[1].split("\nconst BUILDINGS:",1)[0])
gold=[b for b in bs if b["hero"] and b["id"]=="metro_mega_gold"]
emitters=[e for e in infra if e["id"]=="metro_halo_works"]
assert len(gold)==1 and len(emitters)==2 and sum(b.get("live",False) for b in bs)==2
for e in emitters:
    assert any(abs(e["p"][0]-g["p"][0])<90 and e["p"][2]<g["p"][2] for g in gold)
    actual=[v for v in sources if v.get("rgb")==[1.,.42,.09] and abs(v["p"][0]-e["p"][0])<=17.01 and abs(v["p"][2]-(e["p"][2]+8.5))<.001]
    assert len(actual)==9
print("BACKLIGHT_EMITTERS",len(emitters),"LIVE_PARCELS",sum(b.get("live",False) for b in bs))
# Actual atlas dimensions, no hidden resolution increase.
art=root/"assets/adventure/midnight_city/world3d"
def png_size(name):
    raw=(art/name).read_bytes()
    return struct.unpack_from(">II",raw,16)
w,h=png_size("cine_volume.png")
assert png_size("metro_volume_direction.png")== (w+2,h)
print("DIRECTIONAL_VOLUME",png_size("metro_volume_direction.png"))

# Clearances derived from the final truck and real vehicle envelopes.
def mesh_bounds(name):
    raw=(art/(name+".glb")).read_bytes();n=struct.unpack_from("<I",raw,12)[0]
    j=json.loads(raw[20:20+n]);a=j["accessors"][j["meshes"][0]["primitives"][0]["attributes"]["POSITION"]]
    return np.asarray(a["min"]),np.asarray(a["max"])
tl,th=mesh_bounds("player_truck");sl,sh=mesh_bounds("sedan");bl,bh=mesh_bounds("metro_motorbike")
truckz=-54.77374;sz=.913294
far=truckz+tl[2]*sz;near=truckz+th[2]*sz
assert -62.50+bl[2]>-63.2+.20
assert -62.50+bh[2]<far-.20
assert -45.80+sl[2]>near+.20
assert -45.80+sh[2]<-43.8-.20
print("LOCAL_LANE_CLEARANCE",round(float(far-(-62.50+bh[2])),3),round(float((-45.80+sl[2])-near),3))

visible_band=(120,336)
expected_live=[]
for b in bs:
    if not b.get("live",False):continue
    panel={"metro_premium_media":"metro_premium_media_curve","metro_premium_arcade":"metro_premium_arcade_panel"}[b["id"]]
    a,c=mesh_bounds(panel)
    p=np.array(b["p"]);scale=np.array(b["s"]);route=(-p[0])%period
    dx=route-round((p[0]+route)/period)*period
    pts=np.array([[x,y,z] for x in (a[0],c[0]) for y in (a[1],c[1]) for z in (a[2],c[2])])*scale+p+np.array([dx,0,0])
    xy=projection(pts,*lens(route))
    l,h=xy.min(axis=0),xy.max(axis=0)
    visible=max(0.,min(h[1],visible_band[1])-max(l[1],visible_band[0]))/(h[1]-l[1])
    print("LIVE_PANEL_PROJECTED",panel,l.round(2).tolist(),h.round(2).tolist(),"vertical_visible_fraction",round(visible,3))
    assert visible>.80 and h[0]-l[0]>115 and h[1]-l[1]>65
    # These positions are independent pinhole calculations from the authored
    # meshes. Validate against the formal scene's actual Camera3D projection
    # (recorded by the native capture director), not another copy of the
    # same projection code. This catches aspect errors even when a theoretical
    # curb-only calculation happens to pass.
    top=max(l[1],visible_band[0]);bottom=min(h[1],visible_band[1])
    expected_live.append((route*10.5,np.array([l[0],top,h[0]-l[0],bottom-top])))
floor=[]
for r in np.arange(0,period,25):
    coords=projection(np.array([[0,-18.15,-620],[0,-18.15,-1000]]),*lens(r))
    floor.extend(coords[:,1].tolist())
assert max(floor)<358.3677454
print("DEEP_CITY_GROUND_Y",round(min(floor),2),round(max(floor),2))
# Diverse commercial ads in actual visible media parcels.
assert len(set(b["ad"] for b in bs if b.get("ad")))>=4

# Optional native capture evidence is intentionally separate from the pure
# geometry test. A failed/missing capture must never be called a pass.
parser=argparse.ArgumentParser()
parser.add_argument("--capture-report",type=Path)
args=parser.parse_args()
if args.capture_report:
    report=json.loads(args.capture_report.read_text(encoding="utf-8"))
    assert report["completed"] and report["board"]==[5,9]
    assert report["fxoff_checked"] and report["optional_rendering_restored"]
    assert report["cleanup"]["battle_released"]
    checks=report["live_checks"]
    assert len(checks)==len(expected_live)
    for distance,expected in expected_live:
        found=min(checks,key=lambda q:abs(q["distance"]-distance))
        assert abs(found["distance"]-distance)<.05 and found["feed_available"]
        # Rect2 text is produced by Godot, e.g. [[P: (...), S: (...)]]
        numbers=np.array([float(v) for v in re.findall(r"-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?",found["visible_rects"])])
        assert numbers.shape==(4,),found
        error=float(np.max(np.abs(numbers-expected)))
        assert error<.08,(found,expected,error)
        for suffix in ("","_ad","_source"):
            assert (args.capture_report.parent/("live_"+found["name"]+suffix+".png")).stat().st_size>0
        print("RUNTIME_LIVE_PROJECTION",found["name"],"max_px_error",round(error,5))
    print("RUNTIME_CAPTURE_EVIDENCE_OK")
