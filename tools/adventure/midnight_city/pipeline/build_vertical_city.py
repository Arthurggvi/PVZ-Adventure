"""Compile the excavated city, its physically joined bridge decks and traffic.
Usage: python tools/adventure/midnight_city/pipeline/build_vertical_city.py
"""
from pathlib import Path
import json, math
import numpy as np
from build_world3d_geometry import Mesh, OUT, ROOT
from vertical_city_plan import *

P=Path(__file__).parent
G=ROOT/"scripts/adventure/midnight_city"
PLAN=json.loads((P/"urban_plan.json").read_text(encoding="utf8"))
CONCRETE,ROAD,PAINT,METAL,LAMP,WINDOW,DARK,GLASS,BODY=range(80,89)
C=(.43,.46,.50,1); D=(.24,.28,.33,1); M=(.34,.41,.46,1)
COOL=(.66,.84,1.,1); WARM=(1.,.67,.32,1)
BATCHES=[]; SOURCES=[]; ALL_ROADS=[]

def box(m,x,y,z,w,h,d,k=CONCRETE,c=C):
    m.box(x,y,z,w,h,d,k,.24,c)

def face(m,pts,k,c,uv=None,seed=.2):
    p=np.asarray(pts,dtype=float)
    n=np.cross(p[1]-p[0],p[2]-p[0]); norm=np.linalg.norm(n)
    if norm<1e-7:return
    m.face(p,n/norm,uv if uv is not None else [(v[0]+v[2]*.23,v[1]+v[2]*.17) for v in p],k,seed,c)

def floor(m,l,b,r,f,y,k,c,maxstep=24):
    xs=np.linspace(l,r,max(2,math.ceil((r-l)/maxstep)+1))
    zs=np.linspace(b,f,max(2,math.ceil((f-b)/maxstep)+1))
    for a,d in zip(xs,xs[1:]):
        for e,g in zip(zs,zs[1:]):
            face(m,[(a,y,g),(d,y,g),(d,y,e),(a,y,e)],k,c,[(a,g),(d,g),(d,e),(a,e)])

def length_data(p):
    return np.r_[0,np.cumsum(np.linalg.norm(np.diff(p,axis=0),axis=1))]

def sample(p,ds,t):
    i=int(np.clip(np.searchsorted(ds,t,side="right")-1,0,len(ds)-2))
    a=(t-ds[i])/(ds[i+1]-ds[i])
    v=p[i+1]-p[i]; v[1]=0; v/=np.linalg.norm(v)
    return p[i]+a*(p[i+1]-p[i]),np.array([-v[2],0,v[0]])

def side_vectors(p):
    tangent=np.roll(p,-1,axis=0)-np.roll(p,1,axis=0)
    tangent[0]=p[1]-p[0]; tangent[-1]=p[-1]-p[-2]
    tangent[:,1]=0
    tangent/=np.linalg.norm(tangent,axis=1)[:,None]
    return np.stack([-tangent[:,2],np.zeros(len(p)),tangent[:,0]],axis=1)

def ribbon(m,p,s,ds,left,right,height,k,c,seed=.2,skip=None):
    for i in range(len(p)-1):
        if skip is not None and skip((p[i]+p[i+1])*.5):continue
        a,b=p[i],p[i+1]; u,v=s[i],s[i+1]
        h=np.array([0,height,0])
        face(m,[a+u*right+h,b+v*right+h,b+v*left+h,a+u*left+h],k,c,
            [(ds[i],right),(ds[i+1],right),(ds[i+1],left),(ds[i],left)],seed)

def road_distance(p,x,z):
    v=p[:,[0,2]]; a=v[:-1]; d=v[1:]-a; q=np.array([x,z])-a
    t=np.clip(np.sum(q*d,axis=1)/np.maximum(np.sum(d*d,axis=1),1e-8),0,1)
    return float(np.min(np.linalg.norm(q-d*t[:,None],axis=1)))

def pier(m,x,z,top,base=FLOOR,wide=1.8):
    if top-base<1:return
    box(m,x,(top+base)/2,z,wide,top-base,wide*1.3,CONCRETE,C)
    box(m,x,base+.36,z,wide+1.2,.72,wide*1.3+1.2,CONCRETE,D)
    box(m,x,top-.3,z,wide+1.4,.6,wide*1.3+1.2,METAL,M)

def safe_pier(m,q,top,others,width=1.8):
    x,_,z=q
    if not all(road_distance(r["points"],x,z)>r["width"]*.5+width*.85
               for r in others if np.min(r["points"][:,1])<top+1):
        return False
    pier(m,x,z,top,wide=width);return True

def light(m,q,s,half,layer,warm,ds,src=True):
    tint=WARM if warm else COOL
    # Actual pole, arm and directional emitting head at the edge.
    for side in (-1,1):
        p=q+s*side*(half+.35)
        m.cylinder(p[0],p[1]+2.25,p[2],.095,4.5,METAL,.2,M,7)
        tip=q+s*side*(half-1.65)+[0,4.1,0]
        m.beam(p+[0,4.2,0],tip,.16,METAL,.2,M)
        box(m,tip[0],tip[1]-.06,tip[2],.58,.13,.40,LAMP,tint)
        if src:
            SOURCES.append(dict(p=tip.round(3).tolist(),rgb=list(tint[:3]),theme=0,
                radius=17.,energy=1.7 if layer==0 else 1.2,haze=.002,owner=-1,
                beam=1,normal=[0,-1,0],media=False,vertical=True))

def compile_road(m,r,x):
    p=r["points"]; w=r["width"]; half=w*.5; layer=r["layer"]; ds=length_data(p)
    s=side_vectors(p); thick=1.2 if layer==0 else .95
    # Elevated asphalt is a swept deck, with side fascias and a real underside.
    # The bridge under the existing collector spans supports both directions.
    is_junction=lambda q:layer==0 and any(abs(q[2]-z)<11 for z in COLLECTORS)
    portal=lambda q:layer>0 and (abs(q[0]-x)>HALF-1 or q[2]<BACK+1 or q[2]>FRONT-1)
    no_rail=lambda q:is_junction(q) or portal(q)
    seed=6.0 if r["name"]=="ramp" else float(layer)+1.
    ribbon(m,p,s,ds,-half,half,0,ROAD,(.30,.33,.37,1),seed)
    for i in range(len(p)-1):
        a,b=p[i],p[i+1]; u,v=s[i],s[i+1]
        down=np.array([0,-thick,0])
        l0,l1=a-u*half,b-v*half;r0,r1=a+u*half,b+v*half
        face(m,[l0,l1,l1+down,l0+down],CONCRETE,C)
        face(m,[r1,r0,r0+down,r1+down],CONCRETE,C)
        face(m,[l0+down,l1+down,r1+down,r0+down],CONCRETE,D)
        if not no_rail((a+b)*.5):
            for sg in (-1,1):
                e=a+u*sg*(half-.20);f=b+v*sg*(half-.20)
                m.beam(e+[0,.48,0],f+[0,.48,0],.34,CONCRETE,.2,C,depth=.35)
                m.beam(e+[0,.91,0],f+[0,.91,0],.12,METAL,.2,M)
    # Lane dashes and edge lines are actual narrow road markings, not screen bars.
    ribbon(m,p,s,ds,-half+.53,-half+.64,.025,PAINT,(.71,.74,.72,1),seed,is_junction)
    ribbon(m,p,s,ds,half-.64,half-.53,.025,PAINT,(.71,.74,.72,1),seed,is_junction)
    for t in np.arange(5,ds[-1]-2,8.8):
        a,u=sample(p,ds,t); b,v=sample(p,ds,min(t+3.9,ds[-1]))
        if is_junction((a+b)*.5):continue
        h=np.array([0,.03,0])
        face(m,[a+u*.065+h,b+v*.065+h,b-v*.065+h,a-u*.065+h],PAINT,(.80,.78,.66,1))
    for t in np.arange(11,ds[-1]-5,22):
        q,u=sample(p,ds,t)
        if not no_rail(q):
            light(m,q,u,half,layer,(layer in (2,4)),t)
    # Discrete mounted delineators reveal the real road edge through darkness.
    # They sit on its parapet, not on an overlay or in the traffic lane.
    for t in np.arange(7.,ds[-1]-3,9.6):
        q,u=sample(p,ds,t)
        if no_rail(q):continue
        b,v=sample(p,ds,t+1.0)
        for side in (-1,1):
            start=q+u*side*(half-.09)+[0,.59,0]
            end=b+v*side*(half-.09)+[0,.59,0]
            m.beam(start,end,.13,LAMP,.2,(.68,.84,1.,1) if layer<2 else (.90,.55,.23,1),depth=.12)
        if layer>0 and int(t/9.6)%2==0:
            m.beam(q-u*half+[0,-1.08,0],q+u*half+[0,-1.08,0],.27,METAL,.2,M,depth=.42)
    ALL_ROADS.append(dict(site=x,name=r["name"],points=p.round(4).tolist(),width=w,layer=layer,
        lane=r["lane"],cars=r["cars"],speed=r["speed"]))

def wall_openings(roads,x,side):
    # Return portal intervals in (wall-horizontal coordinate, floor elevation).
    res=[]
    for r in roads[1:]:
        p=r["points"]
        axis=0 if side in ("left","right") else 2
        value=x-HALF if side=="left" else x+HALF if side=="right" else FRONT if side=="front" else BACK
        for a,b in zip(p,p[1:]):
            if (a[axis]-value)*(b[axis]-value)>0 or abs(b[axis]-a[axis])<1e-7:continue
            t=(value-a[axis])/(b[axis]-a[axis])
            if not 0<=t<1:continue
            q=a+(b-a)*t; h=q[2] if axis==0 else q[0]
            # Conservative opening width follows actual crossing angle.
            v=b-a; span=(r["width"]*.5+1.0)*np.linalg.norm(v[[0,2]])/max(abs(v[axis]),.01)
            res.append((h-span,h+span,q[1]-.12,q[1]+5.4))
    return res

def wall(m,x,side,roads):
    along_z=side in ("left","right")
    fixed=x-HALF if side=="left" else x+HALF if side=="right" else FRONT if side=="front" else BACK
    lo,hi=(BACK,FRONT) if along_z else (x-HALF,x+HALF)
    into=1 if side in ("left","back") else -1
    opens=wall_openings(roads,x,side)
    xs=sorted(set([lo,hi]+[max(lo,min(hi,a)) for o in opens for a in o[:2]]))
    ys=sorted(set([FLOOR,CITY_Y]+[max(FLOOR,min(CITY_Y,a)) for o in opens for a in o[2:]]))
    def panel(u,y,w,h,d,k,c,offset=0,sheet=False):
        if not sheet:
            if along_z:box(m,fixed+into*offset,y,u,d,h,w,k,c)
            else:box(m,u,y,fixed+into*offset,w,h,d,k,c)
            return
        # Distant recessed surfaces are actual depth-separated face layers;
        # tiny concealed backs are not emitted into the runtime mesh.
        v=fixed+into*(offset+d*.5)
        if along_z:
            pts=[(v,y-h/2,u+w/2),(v,y-h/2,u-w/2),(v,y+h/2,u-w/2),(v,y+h/2,u+w/2)]
        else:
            pts=[(u-w/2,y-h/2,v),(u+w/2,y-h/2,v),(u+w/2,y+h/2,v),(u-w/2,y+h/2,v)]
        if into<0:pts.reverse()
        face(m,pts,k,c)
    def open_at(u,y,pad=.1):
        return any(a-pad<u<b+pad and c-pad<y<d+pad for a,b,c,d in opens)
    for a,b in zip(xs,xs[1:]):
        for c,d in zip(ys,ys[1:]):
            if not open_at((a+b)/2,(c+d)/2,0):
                panel((a+b)/2,(c+d)/2,b-a,d-c,1.15,CONCRETE,(.33,.37,.42,1),-.60)
    # Lower-city facade modules and access tiers; windows are physically
    # inset into their frames, and bays leave the tunnel portals unblocked.
    for y in np.arange(-24.,FLOOR+3,-6.1):
        for u in np.arange(lo+3,hi-2,6.8):
            if open_at(u,y,2.9):continue
            i=int((u-lo)/6.8); j=int(-y/6.1)
            panel(u,y,5.45,3.65,.34,METAL,(.29,.34,.40,1),.19,True)
            panel(u,y,4.95,2.9,.16,DARK,(.14,.18,.22,1),.43,True)
            if (i*13+j*11+int(abs(x)))%9 not in (0,1,2):
                tone=WARM if (i+j)%4 else COOL
                panel(u,y+.16,3.1+(i%3)*.48,1.45+(j%2)*.45,.12,WINDOW,tone,.54,True)
                panel(u,y+.16,.13,2.1,.19,METAL,M,.64,True)
            if i%2==0:panel(u+3.3,y-2.35,13.2,.40,.88,CONCRETE,C,.22)
    # Irregular foundation cores, service balconies and recessed shafts
    # break the continuous retaining wall into inhabited building volumes.
    if along_z:
        for k,u in enumerate((-124.,-200.,-285.,-371.,-426.)):
            if not lo+9<u<hi-9 or any(a-12<u<b+12 for a,b,_,_ in opens):continue
            width=11.+(k%3)*3.; depth=3.6+(k%2)*1.3
            wx=fixed+into*depth*.55
            if any(road_distance(rd["points"],wx,zz)<rd["width"]*.5+depth*.6+1.8
                   for rd in roads for zz in (u-width*.5,u,u+width*.5)):continue
            top=CITY_Y-.12; base=FLOOR
            panel(u,(top+base)*.5,width,top-base,depth,CONCRETE,(.27,.32,.37,1),depth*.42)
            for yy in np.arange(FLOOR+4.,CITY_Y-2.,5.2):
                for off in (-width*.29,width*.29):
                    panel(u+off,yy,2.2,1.65,.14,WINDOW,WARM if k%2 else COOL,depth*.94,True)
                panel(u,yy-1.7,width+.55,.35,depth+.75,METAL,M,depth*.42)
            for yy in (-40.,-63.):
                panel(u,yy,width+2.,.45,depth+2.,CONCRETE,C,depth*.58)
                panel(u,yy+.73,width+2.,.75,.14,METAL,M,depth*1.12+1.)
    for a,b,c,d in opens:
        mid=(a+b)/2; height=d-c
        for u in (a-.38,b+.38):
            panel(u,(c+d)/2,.66,height+.75,1.1,CONCRETE,C,.32)
        panel(mid,d+.34,b-a+.76,.68,1.2,CONCRETE,C,.30)
        panel(mid,d+.08,b-a-.4,.11,.18,LAMP,COOL,.96)
        # Deep black interior behind the wall, physically shields the turn.
        panel(mid,(c+d)/2,b-a,height,.7,DARK,(.045,.06,.075,1),-12.0)
    # The original ground datum now terminates in a guarded structural edge.
    if along_z:
        for u in np.arange(lo+2,hi-1,3.5):
            if any(abs(u-z)<9.5 for z in COLLECTORS):continue
            panel(u,CITY_Y+.46,.20,.92,.28,METAL,M,.16)
            panel(u,CITY_Y+.9,3.5,.13,.16,METAL,M,.16)

def build_site(x,sign):
    r=roads(x,sign); m=Mesh()
    # The lowered street is a real floor, only visible between the upper decks.
    floor(m,x-HALF,BACK,x+HALF,FRONT,FLOOR,CONCRETE,(.19,.23,.28,1),12)
    for side in ("left","right","back","front"):wall(m,x,side,r)
    for rd in r:compile_road(m,rd,x)
    # Existing collector crosses the new excavation on a real continuous span.
    z=-213.
    box(m,x,CITY_Y-.62,z,HALF*2,1.18,16.5,CONCRETE,C)
    floor(m,x-10.02,z-6.7,x+10.02,z+6.7,CITY_Y+.075,ROAD,(.30,.33,.37,1),8)
    for off in (-7.95,7.95):
        for u in np.arange(x-HALF+2,x+HALF-1,3.6):
            if abs(u-(x+sign*28))<10:continue
            box(m,u,CITY_Y+.50,z+off,3.6,.80,.26,CONCRETE,C)
            box(m,u,CITY_Y+.97,z+off,3.6,.12,.12,METAL,M)
    # Load-bearing piers avoid every lower traffic lane. Existing rail
    # supports get an independent crosshead and continuous load path.
    for j,rd in enumerate(r[:-1]):
        p=rd["points"]; ds=length_data(p)
        for t in np.arange(24,ds[-1]-12,32):
            q,u=sample(p,ds,t)
            if not (abs(q[0]-x)<HALF-4 and BACK+5<q[2]<FRONT-5):continue
            for offset in (0,rd["width"]*.31,-rd["width"]*.31):
                if safe_pier(m,q+u*offset,q[1]-1.25,r[j+1:],1.8 if j else 2.4):break
    for xx in (x-31,x,x+31):
        safe_pier(m,np.array([xx,CITY_Y,z]),CITY_Y-1.18,r[1:],2.3)
    for xx in PLAN["rail_supports"]:
        if abs(xx-x)<HALF-1:
            for d in (0,-5,5,-8,8):
                q=np.array([xx+d,CITY_Y,-315.])
                if safe_pier(m,q,CITY_Y-.4,r[1:],2.7):
                    box(m,(xx+q[0])/2,CITY_Y-.28,-315.,abs(d)+3.2,.65,3.8,CONCRETE,C);break
    # Industrial floor-scale buildings make the lowest level inhabited.
    for j,zz in enumerate((-120,-188,-258,-390)):
        xx=x+sign*(34 if j%2==0 else 28)
        if any(road_distance(rd["points"],xx,zz)<rd["width"]*.5+6.5
               for rd in r[1:] if np.min(rd["points"][:,1])<FLOOR+11):continue
        h=9.+(j%3)*3.
        box(m,xx,FLOOR+h*.5,zz,9,h,11,CONCRETE,(.29,.33,.37,1))
        for yy in np.arange(FLOOR+2,FLOOR+h-1,3.0):
            for dx in (-2.5,2.5):
                box(m,xx+dx,yy,zz+5.56,2.2,1.3,.12,WINDOW,WARM)
        box(m,xx,FLOOR+h+.3,zz,10,.6,12,METAL,M)
    name="vertical_city_"+str(int(x)).replace("-","n")
    m.write(name); BATCHES.append(name)

def build_ground():
    m=Mesh()
    # Subdivision is only dense where the hybrid lens is nonlinear. The
    # far ground is planar, and uses coarse strips rather than tessellated acres.
    for l,b,r,f in ground_rects():
        zs=sorted(set([b,f]+[z for z in (-100.,-95.,-90.,-85.,-80.,-75.,-70.,-65.,-63.2) if b<z<f]))
        for a,c in zip(zs,zs[1:]):
            floor(m,l,a,r,c,CITY_Y,CONCRETE,(.23,.25,.27,1),90)
    m.write("vertical_city_ground")

def build_car():
    # Front is -X, exactly like the existing MetroTraffic mesh convention.
    m=Mesh()
    box(m,0,.44,0,4.3,.60,1.76,BODY,(.31,.39,.47,1))
    box(m,.18,.90,0,2.35,.65,1.58,GLASS,(.19,.29,.37,1))
    box(m,.24,1.26,0,1.85,.12,1.45,BODY,(.38,.43,.48,1))
    for xx in (-1.36,1.36):
        for zz in (-.87,.87):
            box(m,xx,.28,zz,.66,.50,.20,DARK,(.055,.07,.08,1))
    for zz in (-.56,.56):
        box(m,-2.17,.48,zz,.10,.18,.38,LAMP,(.88,.94,1,1))
        box(m,2.17,.48,zz,.10,.16,.35,LAMP,(1,.10,.035,1))
    m.write("vertical_city_car")

def main():
    assert abs(PLAN["period"]-PERIOD)<.01
    # The cut is permitted only where existing block reservation leaves air.
    for l,b,r,f in holes():
        for p in PLAN["parcels"]:
            a,c,d,e=p["rect"]
            assert not (min(r,d)-max(l,a)>.03 and min(f,e)-max(b,c)>.03),p
    build_ground()
    for x,sign in SITES:build_site(x,sign)
    build_car()
    m=dict(schema=1,period=PERIOD,ground="vertical_city_ground",batches=BATCHES,
        car="vertical_city_car",sites=site_centers(),holes=holes(),ground_rects=ground_rects(),
        floor=FLOOR,roads=ALL_ROADS,sources=SOURCES)
    (P/"vertical_city_manifest.json").write_text(json.dumps(m,indent=1)+"\n",encoding="utf8")
    upper={str(int(rd["site"])):rd["points"] for rd in ALL_ROADS if rd["layer"]==0}
    lower=[rd for rd in ALL_ROADS if rd["layer"]!=0]
    gd="## Generated by build_vertical_city.py. Physical metro geometry in metres.\nextends RefCounted\n"
    for k,v in (("SITES",site_centers()),("BATCHES",BATCHES),("UPPER",upper),("LOWER",lower)):
        gd+="const "+k+": "+("Dictionary" if isinstance(v,dict) else "Array")+" = "+json.dumps(v,separators=(",",":"))+"\n"
    gd+='const GROUND: String = "vertical_city_ground"\nconst CAR: String = "vertical_city_car"\n'
    (G/"vertical_city_layout.gd").write_text(gd,encoding="utf8",newline="\n")
    print("VERTICAL_CITY",len(BATCHES),"sites",len(ALL_ROADS),"roads",len(SOURCES),"lamps",flush=True)

if __name__=="__main__":main()
