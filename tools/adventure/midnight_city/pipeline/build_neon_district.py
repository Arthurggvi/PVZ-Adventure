"""District-local physical media architecture, machinery and aerial traffic.
Built after the commercial compiler; the actual facade triangles and installed
media reservations are used for every structure. Existing building IDs stay.
"""
from pathlib import Path
import math,json,struct,collections
import numpy as np
from PIL import Image,ImageDraw,ImageFont
from build_world3d_geometry import Mesh,ROOT,OUT
import neon_district as Neon
P=Path(__file__).parent
G=ROOT/"scripts/adventure/midnight_city"
layout=(G/"cinematic_layout.gd").read_text(encoding="utf8")
buildings=json.loads(layout.split("const BUILDINGS: Array = ",1)[1].split("\nconst FOG_SOURCES:",1)[0])
media=json.loads((P/"commercial_manifest.json").read_text(encoding="utf8"))
BATCHES=collections.defaultdict(Mesh)
SOURCES=[]; COUNTS=collections.Counter()
METAL,GLASS,EMITTER,DARK,VENT=83,87,84,86,88
STEEL=(.27,.34,.45,1); BLACK=(.12,.17,.24,1); PANEL=(.24,.29,.39,1)
CYAN=(*Neon.CYAN,1); BLUE=(*Neon.BLUE,1); VIOLET=(*Neon.VIOLET,1); PINK=(*Neon.PINK,1)

def box(m,x,y,z,w,h,d,k,c,seed=.2):
    m.box(float(x),float(y),float(z),float(w),float(h),float(d),k,seed,c)

def read_mesh(id):
    raw=(OUT/(id+".glb")).read_bytes();n=struct.unpack_from("<I",raw,12)[0]
    doc=json.loads(raw[20:20+n]);buf=raw[28+n:];p=doc["meshes"][0]["primitives"][0]
    def read(i,w,dtype):
        a=doc["accessors"][i];v=doc["bufferViews"][a["bufferView"]]
        return np.frombuffer(buf,dtype=dtype,count=a["count"]*w,offset=v.get("byteOffset",0)+a.get("byteOffset",0)).reshape(-1,w)
    return read(p["attributes"]["POSITION"],3,"<f4"),read(p["indices"],1,"<u4").reshape(-1,3)

def facade(b,side=0):
    v,f=read_mesh(b["id"]);t=(v*np.asarray(b["s"])+np.asarray(b["p"]))[f]
    if side:t=t[:,:,[2,1,0]]
    a=t[:,0];u=t[:,1]-a;v=t[:,2]-a;det=u[:,0]*v[:,1]-u[:,1]*v[:,0]
    ok=abs(det)>1e-6;a=a[ok];u=u[ok];v=v[ok];det=det[ok]
    def at(x,y):
        t=((x-a[:,0])*v[:,1]-(y-a[:,1])*v[:,0])/det
        q=(u[:,0]*(y-a[:,1])-u[:,1]*(x-a[:,0]))/det
        good=(t>=-1e-5)&(q>=-1e-5)&(t+q<=1.00001)
        z=a[good,2]+t[good]*u[good,2]+q[good]*v[good,2]
        return float(z.min() if side<0 else z.max()) if len(z) else None
    return at

def light(p,c,r,e,normal=(0,0,1),haze=.006):
    SOURCES.append(dict(p=[float(v) for v in p],rgb=list(c[:3]),theme=3,radius=r,energy=e,
        haze=haze,owner=-1,beam=1,normal=list(normal),media=False,neon=True))

def clear(owner,x,y,w,h,ignore=-1):
    for p in media["panels"]:
        if p["owner"]!=owner or p["id"]==ignore:continue
        px,py,_=p["p"];pw,ph=p["size"]
        if abs(x-px)<(w+pw)*.5+.55 and abs(y-py)<(h+ph)*.5+.55:return False
    return True

def anchor(at,x,y,w,h):
    a=[at(float(xx),float(yy)) for xx in (x-w*.45,x,x+w*.45) for yy in (y-h*.45,y,y+h*.45)]
    if any(q is None for q in a) or max(a)-min(a)>6.:return None
    return max(a)

def build_owner(i,b):
    lo=np.asarray(b["p"])+np.asarray(b["mesh_min"])*np.asarray(b["s"])
    hi=np.asarray(b["p"])+np.asarray(b["mesh_max"])*np.asarray(b["s"])
    at=facade(b);x=(lo[0]+hi[0])*.5;w=hi[0]-lo[0];m=BATCHES[int((x+900)//180)]
    accent=(CYAN,PINK,VIOLET,BLUE)[(i-62)%4]
    # Structural blade pylons trace actual front shell seams rather than
    # cover the existing ads. Sections attach at both ends to real triangles.
    for frac in (-.42,.42,-.32,.32):
        xx=x+w*frac
        for y in np.arange(-9.,min(hi[1]-5,76),10.):
            if not clear(i,xx,y,1.6,9.0):continue
            z=anchor(at,xx,y,.9,8.5)
            if z is None:continue
            box(m,xx,y,z+.40,1.40,9.0,.80,METAL,STEEL)
            box(m,xx,y,z+.88,.26,8.6,.22,EMITTER,accent)
            for yy in (y-3.3,y+3.3):
                h=at(xx,yy)
                if h is not None:m.beam((xx,yy,h-.1),(xx,yy,z+.46),.45,METAL,.2,PANEL)
            light((xx,y,z+1.15),accent,19.,1.4,haze=.0035)
            COUNTS["blade_spines"]+=1
    # Massive metal billboard surrounds and secondary louver racks.
    for p in media["panels"]:
        if p["owner"]!=i or p["category"]=="small" or p["form"]=="hologram":continue
        px,py,pz=p["p"];pw,ph=p["size"]
        for side in (-1,1):
            yy=py+side*(ph*.5+.36)
            if not clear(i,px,yy,pw*.93,.46,p["id"]):continue
            z=anchor(at,px,yy,pw*.82,.36)
            if z is None:continue
            # Exposed ventilation slats and brackets supporting the media unit.
            depth=max(.65,pz-z+.20);zz=z+depth*.5
            box(m,px,yy,zz,pw*.95,.46,depth,METAL,STEEL)
            box(m,px,yy+.10,zz+depth*.52,pw*.88,.14,.10,EMITTER,accent)
            for dx in np.linspace(-pw*.43,pw*.43,8):
                box(m,px+dx,yy,zz+depth*.15,.28,.66,depth*.65,METAL,PANEL)
            light((px,yy,zz+depth*.53+.25),accent,23.,2.2)
            COUNTS["media_racks"]+=1
    # Industrial exterior ventilation and maintenance levels in actual dark
    # gaps. Wide banks create the heavy machinery silhouette of the district.
    for y in (-7.,13.,31.,51.,71.):
        for frac in (-.23,.23,0.):
            xx=x+w*frac;ww=min(8.6,w*.24)
            if not clear(i,xx,y,ww,4.2):continue
            z=anchor(at,xx,y,ww,4.)
            if z is None:continue
            box(m,xx,y,z+.65,ww,3.6,1.3,METAL,PANEL)
            box(m,xx,y,z+1.37,ww-.45,2.96,.18,DARK,BLACK)
            for j in range(8):
                box(m,xx-ww*.43+j*ww*.12,y,z+1.53,.14,2.8,.18,METAL,STEEL)
            box(m,xx,y-1.83,z+.85,ww+.7,.34,1.65,METAL,STEEL)
            box(m,xx,y+1.79,z+1.49,ww-.2,.10,.12,EMITTER,accent)
            for side in (-1,1):
                dx=side*(ww*.5-.3)
                m.beam((xx+dx,y-1.7,z+.2),(xx+dx,y-2.7,z+1.1),.20,METAL,.2,STEEL)
            light((xx,y+1.7,z+1.85),accent,15.,1.3,haze=.003)
            COUNTS["ventilation_banks"]+=1
            break
    # Continuous actual cable/elevator channels: keep them at unused edge bays.
    # Lift-car, rails and lit landing doors are mechanically readable.
    for frac in (-.46,.46,-.36,.36):
        xx=x+w*frac;ww=2.8;ys=np.arange(-10.,min(65,hi[1]-8),5.)
        points=[at(xx,float(y)) for y in ys]
        if len(points)<4 or any(z is None for z in points):continue
        if not all(clear(i,xx,float(y),ww,4.2) for y in ys):continue
        if max(points)-min(points)>10.:continue
        z=max(points)+.65
        if z>-82.:continue
        for side in (-1,1):
            m.beam((xx+side*1.18,ys[0]-1,z),(xx+side*1.18,ys[-1]+2,z),.19,METAL,.2,STEEL)
            m.beam((xx+side*.89,ys[0]-1,z+.22),(xx+side*.89,ys[-1]+2,z+.22),.09,EMITTER,.2,CYAN)
        for y,hit in zip(ys,points):
            for side in (-1,1):m.beam((xx+side*1.12,y,hit-.12),(xx+side*1.12,y,z),.18,METAL,.2,STEEL)
        yy=float(ys[2+i%max(1,len(ys)-3)])
        box(m,xx,yy,z+.45,2.45,3.8,1.1,METAL,STEEL)
        box(m,xx,yy+.15,z+1.05,2.05,2.9,.11,GLASS,(.35,.50,.68,1))
        box(m,xx,yy+1.90,z+1.12,2.15,.16,.11,EMITTER,accent)
        light((xx,yy+1.9,z+1.45),accent,19.,1.6)
        COUNTS["elevator_shafts"]+=1
        break
    else:
        # Side-wall lift tower with four landings. Use the actual lateral wall
        # normal and conservative bounds of every neighboring building.
        for side in (-1,1):
            aa=facade(b,side)
            for zz in (hi[2]-6.,hi[2]-12.,hi[2]-18.):
                yy=np.arange(1.,44.,6.)
                vals=[aa(float(zz),float(y)) for y in yy]
                if any(q is None for q in vals) or max(vals)-min(vals)>7.:continue
                xx=(max(vals) if side>0 else min(vals))+side*.78
                # Never bridge the reserved 4-6 m passage between towers.
                a=np.array([xx-1.2,yy[0]-2,zz-1.4]); c=np.array([xx+1.2,yy[-1]+3,zz+1.4])
                collision=False
                for j,other in enumerate(buildings):
                    if j==i:continue
                    low=np.asarray(other["p"])+np.asarray(other["mesh_min"])*np.asarray(other["s"])
                    high=np.asarray(other["p"])+np.asarray(other["mesh_max"])*np.asarray(other["s"])
                    if np.all(np.minimum(c,high)-np.maximum(a,low)>.02):collision=True;break
                if collision:continue
                for dz in (-.94,.94):
                    m.beam((xx,yy[0]-2,zz+dz),(xx,yy[-1]+2,zz+dz),.20,METAL,.2,STEEL)
                    m.beam((xx+side*.28,yy[0]-2,zz+dz),(xx+side*.28,yy[-1]+2,zz+dz),.10,EMITTER,.2,CYAN)
                for y,v in zip(yy,vals):
                    box(m,(xx+v)*.5,y,zz,abs(xx-v)+.12,.22,2.1,METAL,STEEL)
                    box(m,xx,y,zz,1.2,.22,2.2,METAL,STEEL)
                y=float(yy[2+i%3]);box(m,xx+side*.28,y,zz,1.4,3.4,2.05,METAL,STEEL)
                box(m,xx+side*1.02,y,zz,.10,2.75,1.74,GLASS,(.29,.47,.75,1))
                box(m,xx+side*1.08,y+1.52,zz,.10,.14,1.8,EMITTER,accent)
                light((xx+side*1.4,y+1.52,zz),accent,16.,1.4,normal=(side,0,0))
                COUNTS["elevator_shafts"]+=1
                break
            else:continue
            break

def hull(m,length,height,depth,color):
    # Elliptical industrial airframe, real normals and longitudinal hull seams.
    nx,nr=16,12
    def q(u,t):
        a=math.sin(math.pi*u)**.70
        return np.array([(u-.5)*length,math.cos(t)*height*.5*a,math.sin(t)*depth*.5*a])
    for i in range(nx):
        for j in range(nr):
            u0,u1=i/nx,(i+1)/nx;t0,t1=j*math.tau/nr,(j+1)*math.tau/nr
            pts=[q(u0,t0),q(u1,t0),q(u1,t1),q(u0,t1)]
            n=np.cross(pts[1]-pts[0],pts[2]-pts[0]);nn=np.linalg.norm(n)
            if nn<1e-6:continue
            mid=sum(pts)/4
            if np.dot(n,mid*np.array([.02,1,1]))<0:pts.reverse();n=-n
            m.face(pts,n/nn,[(u0,t0),(u1,t0),(u1,t1),(u0,t1)],METAL,.4,color)

def sign_letters(m,title,z,y,w,h):
    im=Image.new("L",(160,36));d=ImageDraw.Draw(im);f=ImageFont.truetype("C:/Windows/Fonts/arialbd.ttf",32)
    while d.textlength(title,font=f)>155:f=ImageFont.truetype("C:/Windows/Fonts/arialbd.ttf",f.size-1)
    d.text((80,18),title,font=f,fill=255,anchor="mm")
    a=np.asarray(im)>120
    active={}; rects=[]
    for i,row in enumerate(a):
        edges=np.flatnonzero(np.diff(np.r_[False,row,False])); runs=set(zip(edges[::2],edges[1::2]))
        for pair,(start,end) in list(active.items()):
            if pair not in runs:
                rects.append((*pair,start,end));del active[pair]
        for pair in runs:active[pair]=(active[pair][0],i+1) if pair in active else (i,i+1)
    rects.extend((*pair,start,end) for pair,(start,end) in active.items())
    for l,r,start,end in rects:
        box(m,((l+r)/2/160-.5)*w*(1 if z>0 else -1),y+(.5-(start+end)*.5/36)*h,z,(r-l)*w/160,(end-start)*h/36,.035,EMITTER,CYAN)

def aircraft():
    m=Mesh();hull(m,12.8,3.2,3.4,(.32,.39,.52,1))
    box(m,0,-1.40,0,5.8,1.15,1.55,METAL,STEEL)
    box(m,-2.6,-1.31,.79,1.3,.64,.07,GLASS,(.38,.62,.83,1))
    for side in (-1,1):
        box(m,0,.15,side*1.66,7.9,1.12,.18,DARK,BLACK)
        box(m,0,-.49,side*1.80,8.1,.10,.12,EMITTER,PINK)
        box(m,0,.76,side*1.80,8.1,.10,.12,EMITTER,BLUE)
    sign_letters(m,"MEMORIA",1.79,.12,7.2,.84)
    sign_letters(m,"MEMORIA",-1.79,.12,7.2,.84)
    for xx in (-4.6,4.6):
        for s in (-1,1):
            box(m,xx,0,s*1.3,.23,.25,.22,EMITTER,CYAN if xx<0 else PINK)
    for xx in (-2.2,2.2):
        for s in (-1,1):
            box(m,xx,-.60,s*1.80,1.3,.55,.80,METAL,STEEL)
            box(m,xx+.65,-.60,s*1.80,.10,.27,.32,EMITTER,BLUE)
    m.write("neon_air_blimp")
    m=Mesh()
    hull(m,3.8,.85,1.25,(.37,.44,.52,1))
    box(m,-.65,.27,0,1.25,.48,1.0,GLASS,(.26,.48,.72,1))
    for xx in (-.98,.94):
        for side in (-1,1):
            z=side*1.18
            m.beam((xx,.02,side*.35),(xx,.02,z),.18,METAL,.3,STEEL)
            for j in range(12):
                t=j*math.tau/12;u=(j+1)*math.tau/12
                m.beam((xx+.47*math.cos(t),.04,z+.47*math.sin(t)),(xx+.47*math.cos(u),.04,z+.47*math.sin(u)),.11,METAL,.2,STEEL)
            box(m,xx,.09,z,.25,.08,.25,EMITTER,CYAN if xx<0 else PINK)
    m.write("neon_air_drone")

def main():
    for i,b in enumerate(buildings):
        if i in Neon.PLANS:build_owner(i,b)
    names=[]
    for k,m in sorted(BATCHES.items()):
        if m.indices:
            n=f"neon_district_chunk_{k:02}";m.write(n);names.append(n)
    aircraft()
    # Elliptical closed flight paths stay in the free frontage corridor.
    air=[
       dict(mesh="neon_air_blimp",center=[775.,3.3,-87.4],radius=[74.,.8,2.4],speed=.071,phase=.40),
       dict(mesh="neon_air_drone",center=[676.,1.8,-84.6],radius=[15.,.7,1.8],speed=.24,phase=2.0),
       dict(mesh="neon_air_drone",center=[875.,6.2,-93.0],radius=[13.,1.2,1.6],speed=.19,phase=4.3),
    ]
    result=dict(schema=1,period=1800.0,interval=[Neon.START,Neon.END],batches=names,sources=SOURCES,air=air,counts=dict(COUNTS))
    (P/"neon_district_manifest.json").write_text(json.dumps(result,indent=1)+"\n",encoding="utf8")
    gd="## Generated by build_neon_district.py; actual facade-attached geometry.\nextends RefCounted\n"
    for key,val in (("INTERVAL",result["interval"]),("BATCHES",names),("AIR",air),("COUNTS",dict(COUNTS))):
        gd+="const "+key+": "+("Dictionary" if isinstance(val,dict) else "Array")+" = "+json.dumps(val,separators=(",",":"))+"\n"
    gd+='static func contains_x(x: float) -> bool:\n\treturn x>=float(INTERVAL[0]) and x<float(INTERVAL[1])\n'
    gd+='static func weight_x(x: float) -> float:\n\treturn smoothstep(640.0,675.0,x)*(1.0-smoothstep(870.0,900.0,x))\n'
    gd+='static func fixture_hue(x: float) -> Color:\n\tvar colors: Array[Color]=[Color(0.22,0.55,1.0),Color(0.65,0.30,1.0),Color(0.25,0.87,1.0),Color(1.0,0.17,0.65),Color(0.22,0.55,1.0),Color(0.25,0.87,1.0)]\n\treturn colors[posmod(floori((x-640.0)/27.0),colors.size())]\n' 
    (G/"neon_district_layout.gd").write_text(gd,encoding="utf8",newline="\n")
    print("NEON_STRUCTURE",dict(COUNTS),len(SOURCES),"emitters",len(air),"flight paths",flush=True)
if __name__=="__main__":main()
