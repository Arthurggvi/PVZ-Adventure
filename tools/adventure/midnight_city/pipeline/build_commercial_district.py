"""Commercial media compiler. Physical, facade-attached housings and LED
surfaces, indexed atlas playback and shared baked/runtime emitter manifest.
Does not change the existing city geometry or the building index contract.
"""
from pathlib import Path
import json,math,struct,re,collections
import numpy as np
from PIL import Image,ImageDraw,ImageFont
import cv2
from build_world3d_geometry import Mesh,OUT,ROOT
from commercial_campaigns import CAMPAIGNS,RATIOS,build_atlas,FONT
import neon_district as Neon
precinct=json.loads((Path(__file__).parent/"foreground_precinct_manifest.json").read_text(encoding="utf8"))
Neon.hologram_art()
GDS=ROOT/"scripts/adventure/midnight_city"
text=(GDS/"cinematic_layout.gd").read_text(encoding="utf-8")
buildings=json.loads(text.split("const BUILDINGS: Array = ",1)[1].split("\nconst FOG_SOURCES:",1)[0])
infra=json.loads(text.split("const INFRA: Array = ",1)[1].split("\nconst BUILDINGS:",1)[0])
period=float(re.search(r"const PERIOD: float = ([-\d.]+)",text).group(1))
cache={}
def triangles(id):
    if id in cache:return cache[id]
    raw=(OUT/(id+".glb")).read_bytes();n=struct.unpack_from("<I",raw,12)[0];doc=json.loads(raw[20:20+n]);buf=raw[28+n:]
    p=doc["meshes"][0]["primitives"][0]
    def read(index,n,dtype):
        a=doc["accessors"][index];v=doc["bufferViews"][a["bufferView"]]
        return np.frombuffer(buf,dtype=dtype,count=a["count"]*n,offset=v.get("byteOffset",0)+a.get("byteOffset",0)).reshape(-1,n)
    v=read(p["attributes"]["POSITION"],3,"<f4")
    f=read(p["indices"],1,"<u4").reshape(-1,3)
    cache[id]=(v,f);return v,f
def bounds(id):
    v,f=triangles(id);return v.min(0),v.max(0)
def facade(owner):
    b=buildings[owner];v,f=triangles(b["id"]);t=(v*np.asarray(b["s"])+np.asarray(b["p"]))[f]
    a=t[:,0];u=t[:,1]-a;v=t[:,2]-a
    det=u[:,0]*v[:,1]-u[:,1]*v[:,0];ok=abs(det)>1e-6
    a=a[ok];u=u[ok];v=v[ok];det=det[ok]
    def at(x,y):
        t=((x-a[:,0])*v[:,1]-(y-a[:,1])*v[:,0])/det
        q=(u[:,0]*(y-a[:,1])-u[:,1]*(x-a[:,0]))/det
        mask=(t>=-1e-5)&(q>=-1e-5)&(t+q<=1.00001)
        z=a[mask,2]+t[mask]*u[mask,2]+q[mask]*v[mask,2]
        return float(z.max()) if len(z) else None
    return at
def p_bounds(b):
    p=np.asarray(b["p"]);sc=np.asarray(b["s"]);return p+np.asarray(b["mesh_min"])*sc,p+np.asarray(b["mesh_max"])*sc
def overlap(a,b,c,d,pad=.0):
    return np.all(np.minimum(b,d)-np.maximum(a,c)>pad)
def projected_y_to_world(z,screen_y):
    p=math.radians(35);t=math.radians(6.5);f=755.;d=43*math.sin(p)+63.2*math.cos(p)
    cd=d*f/3100.;up=(220.-358.3677454)*cd/f
    cy=-cd*math.sin(t)-up*math.cos(t);cz=-63.2+cd*math.cos(t)-up*math.sin(t)
    v=(220.-screen_y)/f;qz=z-cz
    return cy+qz*(-math.sin(t)-v*math.cos(t))/(math.cos(t)-v*math.sin(t))
panels=[];batches=collections.defaultdict(Mesh);near_batches=collections.defaultdict(Mesh);occupied=collections.defaultdict(list);used=set()
holograms=[]
def v3(a):return np.asarray(a,dtype=float)
def unit(a):return a/max(np.linalg.norm(a),1e-8)
def entry_face(p,c,n,a):
    p["faces"].append(dict(p=[round(float(v),5) for v in c],normal=[round(float(v),6) for v in unit(v3(n))],area=round(float(a),4)))
def plate(m,left,right,y,h,idx,u0=0.,u1=1.,depth=.38,back_emit=False):
    # The same actual surface tangent drives mesh geometry and light.
    l=v3([left[0],y,left[1]]);r=v3([right[0],y,right[1]])
    tangent=unit(r-l);normal=np.cross(tangent,[0.,1.,0.]);up=v3([0.,h*.5,0.])
    front=(l-up,r-up,r+up,l+up);back=tuple(q-normal*depth for q in front)
    m.face(front,normal,[(u0,1),(u1,1),(u1,0),(u0,0)],idx,0)
    for j in range(4):
        k=(j+1)%4
        nn=unit(np.cross(front[k]-front[j],back[j]-front[j]))
        m.face([front[j],front[k],back[k],back[j]],nn,[(0,0),(1,0),(1,1),(0,1)],idx,1,(.15,.17,.20,1))
    if back_emit:
        m.face([back[1],back[0],back[3],back[2]],-normal,[(0,1),(1,1),(1,0),(0,0)],idx,0)
    else:m.face([back[1],back[0],back[3],back[2]],-normal,[(0,0),(1,0),(1,1),(0,1)],idx,1,(.14,.16,.20,1))
    return (l+r)*.5,normal,np.linalg.norm(r-l)*h
def word_geometry(m,idx,key,x,y,z,w,h,neon=False):
    # The glyph front is geometry, not a rectangle with a glowing text image.
    # Merge identical horizontal runs between rows, retaining counters.
    title=CAMPAIGNS[key][1]
    W,H=160,48;im=Image.new("L",(W,H));d=ImageDraw.Draw(im)
    f=ImageFont.truetype(str(FONT/("msjhbd.ttc" if not title.isascii() else "arialbd.ttf")),40)
    while d.textlength(title,font=f)>W-7 and f.size>8:
        f=ImageFont.truetype(str(FONT/("msjhbd.ttc" if not title.isascii() else "arialbd.ttf")),f.size-1)
    d.text((W//2,H//2),title,font=f,fill=255,anchor="mm")
    mask=(np.asarray(im)>120).astype(np.uint8)
    ink=np.asarray(CAMPAIGNS[key][4][2],float)/255.
    if neon:
        # Genuine tube outline in three-dimensional space, suspended over
        # dark mounting rails. No luminous colored rectangular background.
        contours,_=cv2.findContours(mask,cv2.RETR_LIST,cv2.CHAIN_APPROX_SIMPLE)
        for contour in contours:
            pts=cv2.approxPolyDP(contour,.80,True)[:,0,:]
            if len(pts)<3:continue
            for a,b in zip(pts,np.roll(pts,-1,axis=0)):
                qa=(x+(a[0]/W-.5)*w,y+(.5-a[1]/H)*h,z+.10)
                qb=(x+(b[0]/W-.5)*w,y+(.5-b[1]/H)*h,z+.10)
                if np.linalg.norm(v3(qa)-v3(qb))<.045:continue
                m.beam(qa,qb,min(.12,h*.050),idx,3,(*ink,1),min(.13,h*.055))
    else:
        spans={};rects=[]
        for yy,row in enumerate(mask):
            edges=np.flatnonzero(np.diff(np.r_[0,row,0]))
            runs=set(zip(edges[::2],edges[1::2]))
            for run,(start,end) in list(spans.items()):
                if run not in runs:
                    rects.append((*run,start,end));del spans[run]
            for run in runs:
                spans[run]=(spans[run][0],yy+1) if run in spans else (yy,yy+1)
        rects.extend((*run,start,end) for run,(start,end) in spans.items())
        for a,b,c,d in rects:
            l=x+(a/W-.5)*w;r=x+(b/W-.5)*w;bot=y+(.5-d/H)*h;top=y+(.5-c/H)*h
            m.box((l+r)/2,(bot+top)/2,z-.12,r-l,top-bot,.25,idx,1,c=(.19,.22,.26,1))
            m.face([(l,bot,z+.018),(r,bot,z+.018),(r,top,z+.018),(l,top,z+.018)],(0,0,1),[(0,1),(1,1),(1,0),(0,0)],idx,2,(*ink,1))
    m.beam((x-w*.46,y-h*.39,z-.22),(x+w*.46,y-h*.39,z-.22),.17,idx,1,(.15,.17,.20,1),.22)
    return float(mask.mean()),ink

# All previous live displays keep their physically curved surfaces.
legacy_specs={
 25:[("metro_premium_media_curve","velvet","wide",True,1.65),("metro_premium_media_strip","sale","strip",False,1.05),("metro_premium_media_top","nova","wide",False,1.12)],
 26:[("metro_premium_media_curve","fizz","wide",False,1.45),("metro_premium_media_strip","foodcourt","strip",False,.96),("metro_premium_media_top","play","wide",False,1.18)],
 28:[("metro_premium_media_curve","cattail","wide",False,1.52),("metro_premium_media_strip","mart","strip",False,.95),("metro_premium_media_top","sonic","wide",False,1.15)],
 52:[("metro_premium_arcade_panel","eve","wide",True,1.38)]
}
def record(owner,key,shape,c,w,h,level,brightness,legacy="",live=False,normal=(0,0,1)):
    assert key in CAMPAIGNS
    idx=len(panels);used.add((key,shape))
    area=w*h
    radius=float(np.clip(36+3.25*math.sqrt(area),45,148))
    panels.append(dict(id=idx,owner=owner,campaign=key+"|"+shape,p=[round(float(v),5) for v in c],
       size=[round(w,5),round(h,5)],normal=list(normal),gain=brightness,
       radius=radius,area=round(area,3),form="legacy" if legacy else "flat",
       material=0,motion=0,faces=[],phase=round(((idx*3.713+owner*1.77)%11.0),3),
       duration=round(3.6+((idx*7)%5)*.51,3),category=level,legacy=legacy,live=live))
    panel=panels[-1]
    # Independent motion language: ticker, product reveal, editorial portrait.
    family=CAMPAIGNS[key][0]
    panel["motion"]=1 if shape=="strip" and family!="sign" else 2 if family in ("pack","luxury","food") and level!="small" else 3 if family in ("portrait","idol") and level!="small" else 0
    panel["material"]=1 if level=="small" else 0
    return idx
for owner,ls in legacy_specs.items():
    b=buildings[owner];p=np.asarray(b["p"]);sc=np.asarray(b["s"])
    assert b["id"] in ("metro_premium_media","metro_premium_arcade")
    for id,key,shape,live,gain in ls:
        lo,hi=bounds(id);a=p+lo*sc;z=p+hi*sc;c=(a+z)*.5;c[2]=z[2]+.3
        occupied[owner].append((a[:2]-.6,z[:2]+.6))
        idx=record(owner,key,shape,c,float(z[0]-a[0]),float(z[1]-a[1]),"large",gain,id,live)
        rec=panels[idx]
        if "curve" in id:
            rec["form"]="curved"
            for k,ang in enumerate((-.48,0.,.48)):
                q=c+np.array([rec["size"][0]*(k-1)/3.,0.,-abs(k-1)*1.7])
                entry_face(rec,q,(math.sin(ang),0.,math.cos(ang)),rec["area"]/3.)
        else:entry_face(rec,c,(0,0,1),rec["area"])

def mount(owner,key,shape,x,y,w,h,gain,level,roof=False,facade_at=None):
    """Choose an actual wall-supported screen plane; every bracket terminates
    in triangles on the host, never in an arbitrary floating bounding box."""
    b=buildings[owner];lo,hi=p_bounds(b)
    neon_holo=level=="hero" and owner==62
    a=np.array([x-w/2,y-h/2]);c=np.array([x+w/2,y+h/2])
    if a[0]<lo[0]+.3 or c[0]>hi[0]-.3:return False
    if any(overlap(a-.27,c+.27,q,z) for q,z in occupied[owner]):return False
    zvals=[]
    if roof:
        # The podium's roof plane actually exists. Use the front roof edge
        # and two long support posts, not the facade above its roof.
        if a[1]<hi[1]+.3:return False
        z=hi[2]-1.6
        supports=[(x-w*.36,hi[1]-.6,z),(x+w*.36,hi[1]-.6,z)]
    else:
        if a[1]<lo[1]+.55 or c[1]>hi[1]-.55:return False
        at=facade_at
        for xx in np.linspace(a[0]+.22,c[0]-.22,5):
            for yy in np.linspace(a[1]+.18,c[1]-.18,4):
                hit=at(float(xx),float(yy))
                if hit is None:
                    if neon_holo:continue
                    return False
                zvals.append(hit)
        if not zvals:return False
        # Reject empty or wildly stepped facade panels. Stepped media racks
        # can bridge real architectural recesses using supporting brackets.
        if max(zvals)-min(zvals)>9.0 and not neon_holo:return False
        z=max(zvals)+.56
        supports=[]
        for xx in (x-w*.36,x+w*.36):
            for yy in (y-h*.30,y+h*.30):
                hit=at(xx,yy)
                if hit is None:
                    if neon_holo and yy>y:continue
                    return False
                supports.append((xx,yy,hit-.09))
    # Choose structural form before validating the full protrusion.
    blade=shape=="blade" and not roof
    glyph=shape=="strip" and key in (set(("hotel","bank","district","mart","cinema","club","karaoke","arcade"))|Neon.NEON_GLYPHS) and not roof
    neon=glyph and key in (set(("club","karaoke","arcade","cinema"))|Neon.NEON_GLYPHS)
    holo=level=="hero" and owner in (39,62)
    wrap=not (blade or glyph or roof or holo) and level!="small" and owner in (0,8,19,29,30,38,62,63,64,65,67)
    outdepth=(w*.9+.4 if blade else (min(3.4,w*.12)+.3 if wrap else (3.35 if holo else .16)))
    # Physical envelope, including period-neighbor buildings/transport.
    mn=np.array([a[0]-.13,a[1]-.12,z-.65]);mx=np.array([c[0]+.13,c[1]+.12,z+outdepth])
    if mn[2]>-77.0 or mx[2]>-75.0:return False
    for i,other in enumerate(buildings):
        if i==owner:continue
        l,r=p_bounds(other)
        shift=round(((mn[0]+mx[0])-(l[0]+r[0]))/(2*period))*period
        if overlap(mn,mx,l+[shift,0,0],r+[shift,0,0],.05):return False
    # One per-chunk mesh. UV2.x=stable panel id, UV2.y=surface type.
    idx=record(owner,key,shape,(x,y,z+.16),w,h,level,gain)
    chunk=int(np.clip((x+period*.5)//180,0,9));m=batches[chunk]
    rec=panels[idx]
    if blade:
        # Double-sided sign is rotated out into the street. A real end cap
        # and rail join its projecting edge to the host facade.
        theta=(1.12 if idx%2 else -1.12)
        tangent=np.array([math.cos(theta),math.sin(theta)])
        center=np.array([x,z+w*.45])
        left=center-tangent*w*.5;right=center+tangent*w*.5
        q,n,area=plate(m,left,right,y,h,idx,depth=.32,back_emit=True)
        rec["form"]="blade";rec["material"]=1
        rec["p"]=q.round(5).tolist()
        rec["normal"]=n.round(6).tolist()
        entry_face(rec,q+n*.20,n,area)
        entry_face(rec,q-n*.45,-n,area)
        for yy in (y-h*.32,y+h*.32):
            anchor=facade_at(x,yy)
            if anchor is None:anchor=z-.65
            m.beam((x,yy,anchor-.09),(q[0],yy,q[2]),.26,idx,1,(.18,.20,.23,1),.30)
    elif holo:
        # A sculpted, curved projection volume. No solid rectangular plate
        # in front of the animated figure. A projector bar is mounted below.
        rec["form"]="hologram";rec["material"]=3;rec["motion"]=4
        rec["p"]=[float(x),float(y),float(z+.24)]
        # The mesh is built in local coordinates and instanced at the emitter.
        mesh=Mesh();nx,ny=24,36
        # Slight relief surface, with a rounded silhouette and yaw deformation
        # in the runtime shader. Alpha comes from separate figure art.
        def pos(u,v):
            xx=(u-.5)*w;yy=(.5-v)*h
            zz=2.2*(1-(u*2-1)**2)*math.exp(-((v-.36)/.47)**2)
            return (xx,yy,zz)
        for iy in range(ny):
            for ix in range(nx):
                u0=ix/nx;u1=(ix+1)/nx;v0=iy/ny;v1=(iy+1)/ny
                mesh.face([pos(u0,v1),pos(u1,v1),pos(u1,v0),pos(u0,v0)],(0,0,1),
                    [(u0,v1),(u1,v1),(u1,v0),(u0,v0)],idx,0)
        name="commercial_hologram_%02d"%owner;mesh.write(name)
        portrait_key="neon" if owner==62 else "velvet"
        holograms.append(dict(id=idx,mesh=name,p=rec["p"],size=rec["size"],portrait=portrait_key))
        m.box(x,y-h*.49,z-.25,w*.84,.75,1.15,idx,1,c=(.12,.17,.21,1))
        for xx in (x-w*.27,x+w*.27):
            m.box(xx,y-h*.48,z+.24,1.10,.22,.52,idx,3,c=(.42,.83,1.,1))
        # Calibrate the emitter from actual alpha coverage and centroid
        # of the cropped, luminous portrait, not its empty mesh rectangle.
        art=np.asarray(Image.open(OUT/f"hologram_{portrait_key}_open.png").convert("RGBA"),np.float32)/255.
        ah,aw=art.shape[:2]
        yy,xx=np.mgrid[:ah,:aw].astype(np.float32);v=(yy+.5)/ah;u=(xx+.5)/aw
        fade=1.-np.clip((v-.84)/.16,0,1)*.78
        weights=art[:,:,3]*fade
        center_u=float(np.sum(weights*u)/max(weights.sum(),1.))
        center_v=float(np.sum(weights*v)/max(weights.sum(),1.))
        coverage=float(weights.mean())
        rec["holo_coverage"]=coverage
        rgb=art[:,:,:3]**2.2
        tint=np.array([.77,.78,1.35] if owner==62 else [.91,.72,1.055],np.float32)
        mean=np.sum((rgb*1.25+.045)*tint*weights[:,:,None],axis=(0,1))/max(weights.sum(),1.)
        rec["mean_override"]=np.clip(mean*.72,0,1).round(6).tolist()
        entry_face(rec,(x+(center_u-.5)*w,y+(.5-center_v)*h,z+1.35),(0,0,1),rec["area"]*coverage)
        for xx,yy,zz in supports:
            if yy<y:m.beam((xx,yy,zz),(xx,y-h*.49,z-.25),.32,idx,1,(.18,.21,.23,1),.34)
    elif glyph:
        rec["form"]="neon" if neon else "letters"
        rec["material"]=2 if neon else 5
        fraction,ink=word_geometry(m,idx,key,x,y,z,w,h,neon)
        rec["mean_override"]=(ink**2.2*max(.12,fraction)).round(6).tolist()
        rec["p"]=[float(x),float(y),float(z+.1)]
        entry_face(rec,rec["p"],(0,0,1),rec["area"]*max(.16,fraction))
        for xx,yy,zz in supports:
            m.beam((xx,yy,zz),(xx,y-h*.39,z-.20),.20,idx,1,(.18,.21,.23,1),.23)
    elif wrap:
        rec["form"]="folded";bend=min(3.4,w*.12)
        # Three actual continuous facets, with a common UV across the fold.
        pts=[(x-w*.5,z+.08),(x-w*.27,z+bend),(x+w*.27,z+bend),(x+w*.5,z+.08)]
        lengths=[np.linalg.norm(v3(q)-v3(p)) for p,q in zip(pts,pts[1:])]
        t=0.
        for j,(aa,bb) in enumerate(zip(pts,pts[1:])):
            nt=t+lengths[j]/sum(lengths)
            q,n,area=plate(m,aa,bb,y,h,idx,t,nt)
            entry_face(rec,q+n*.18,n,area)
            t=nt
        rec["p"]=[float(x),float(y),float(z+bend)]
        for xx,yy,zz in supports:
            m.beam((xx,yy,zz),(xx,yy,z+bend-.35),.34,idx,1,(.18,.20,.24,1),.34)
    else:
        rec["form"]="roof" if roof else "flat"
        q,n,area=plate(m,(x-w*.5,z+.065),(x+w*.5,z+.065),y,h,idx)
        entry_face(rec,q+n*.18,n,area)
        for xx,yy,zz in supports:
            if roof:m.beam((xx,yy,zz),(xx,y+h*.28,z-.15),.29,idx,1,(.19,.22,.26,1),.36)
            else:m.beam((xx,yy,zz),(xx,yy,z-.27),.22 if level=="small" else .40,idx,1,(.20,.23,.26,1),.30)
    occupied[owner].append((a-.08,c+.08))
    return True

# Authored frontage clusters. A few long near-black gaps are intentional;
# commerce invades actual architectural surfaces rather than every building.
# (main campaign, secondary campaign, sign vocabulary, density)
PLANS={
 0:("hotel","velvet",["hotel","taxi","club","mart"],4),
 5:("credits","bank",["bank","taxi","district"],3),
 6:("aurum2",None,["bank","hotel"],2),
 7:("koro",None,["bank","district"],2),
 8:("aurum2","credits",["bank","district","taxi"],3),
 16:("noodles","mart",["foodcourt","mart","taxi"],4),
 17:("eternal",None,["hotel","club"],2),
 18:("burger",None,["foodcourt","mart"],2),
 19:("hotel","perfume",["hotel","club","karaoke"],3),
 25:(None,None,["arcade","karaoke","cinema","club","sale","mart","foodcourt","taxi"],7),
 26:(None,None,["noodles","burger","mart","sale","foodcourt","arcade","taxi"],7),
 27:("play","sale",["arcade","mart","foodcourt","karaoke"],5),
 28:(None,None,["karaoke","club","cinema","cattail","sunny","arcade","mart"],7),
 29:("eternal","moi",["cinema","club","karaoke","hotel"],5),
 30:("sunny","whale",["arcade","foodcourt","sale"],4),
 38:("nova","sonic",["pharmacy","credits","mart","district"],5),
 39:("velvet","nova",["cinema","hotel","pharmacy","credits"],5),
 40:("ice","mart",["mart","taxi","pharmacy"],4),
 41:("sonic","metro",["district","credits","taxi"],3),
 42:("miro",None,["mart","district"],2),
 43:("metro",None,["district","taxi"],2),
 51:("metro","eve",["district","taxi","mart","foodcourt"],4),
 52:(None,None,["district","taxi","eve","foodcourt","mart"],4),
 53:("miro",None,["district","mart"],2),
 54:("eve","whale",["district","taxi","cinema"],3),
 62:("miro","perfume",["hotel","club","karaoke","taxi","cinema"],6),
 63:("moi","fizz",["arcade","cinema","karaoke","sale","mart"],6),
 64:("cattail","noodles",["foodcourt","club","hotel","mart"],5),
 65:("sunny","koro",["hotel","cinema","mart","taxi","club"],5),
 66:("whale",None,["hotel","taxi"],2),
 67:("miro",None,["mart","pharmacy"],2),
 68:("ice",None,["foodcourt","mart"],2)
}
# 30 additional large assets max; retain dark tower sides and view apertures.
# Guard the stable parcel/owner contract before mounting any district media.
for owner in Neon.PLANS:
    assert Neon.contains(buildings[owner]["p"][0]) and buildings[owner]["block"].startswith("hotel_6_"),(owner,buildings[owner]["block"])
PLANS.update(Neon.PLANS)
hero={29,39,62}
for owner,(main,secondary,signs,density) in PLANS.items():
    b=buildings[owner];lo,hi=p_bounds(b);x=(lo[0]+hi[0])*.5;width=hi[0]-lo[0];height=hi[1]-lo[1]
    at=facade(owner);front=hi[2];front_row="_front_" in b["block"];podium=b["id"]=="metro_reveal_podium"
    cy=projected_y_to_world(front,208 if front_row else 180)
    # Interior rows still place screens on actual occupied facades.
    cy=float(np.clip(cy,lo[1]+height*.15,hi[1]-height*.12))
    def try_mount(key,shape,w,candidates,level,gain):
        ar=RATIOS[shape][0]/RATIOS[shape][1];h=w/ar
        for xx,yy,roof in candidates:
            if mount(owner,key,shape,xx,yy,w,h,gain,level,roof,at):return True
        return False
    # Primary billboard either a tall editorial face or a full-width
    # landscape product image. Low podium media has visible rooftop supports.
    if main:
        if podium:
            w=width*.68;h=w/2.5
            try_mount(main,"wide",w,[(x,hi[1]+h*.5+1.0,True)],"large",1.22)
        elif owner in hero:
            w=min(width*.59,25 if front_row else 29)
            h=w/(300/520)
            if owner==62:
                # A giant portrait must be seen below the seed bank, not
                # have its face clipped in the upper UI. A physical emitter
                # still attaches to the original wall at its lower edge.
                ok=False
                for w in (min(width*.50,24.),width*.44,width*.40):
                    h=w/(198/344)
                    y0=lo[1]+h*.5+1.0
                    if try_mount(main,"portrait",w,[(x,max(y0,7.5),False),
                        (x,max(y0,11.),False),(x-width*.08,max(y0,9.),False),
                        (x,max(y0,15.),False)],"hero",1.72):
                        ok=True;break
                if not ok:raise ValueError("NEON_HERO_MOUNT")
            else:
                ok=try_mount(main,"portrait",w,[(x-width*.08,cy+h*.06,False),(x,cy+h*.15,False),(x,cy+6,False)],"hero",1.64)
                if not ok:
                    w=width*.44
                    try_mount(main,"portrait",w,[(x,cy+9,False),(x-width*.10,cy+16,False),(x+width*.08,cy+23,False),(x,cy+30,False)],"hero",1.64)
        else:
            shape="wide" if width>34 else "landscape"
            w=width*(.72 if front_row else .76);h=w/(RATIOS[shape][0]/RATIOS[shape][1])
            try_mount(main,shape,w,[(x-width*.04,cy,False),(x,cy+5,False),(x,cy-5,False),(x,cy+12,False)],"large",1.24 if front_row else 1.15)
    if owner in Neon.PLANS and front_row:
        # A second, continuous media belt across the facade, at a lower level
        # than the tall hero. Screen size adapts to actual wall geometry.
        feature={62:"memoria",63:"rebody",64:"velvet_ai",65:"synapse"}[owner]
        for frac in (.84,.70,.57):
            ww=width*frac;hh=ww/2.5
            if try_mount(feature,"wide",ww,[(x,cy-13,False),(x,cy+14,False),
                (x,cy+26,False),(x,lo[1]+hh*.5+2.,False)],"large",1.48):break
    if secondary and not podium:
        w=width*.38;h=w/(300/520)
        # A different height and composition, not a repeated grid of TVs.
        cand=[(x+width*.28,cy+8,False),(x-width*.26,cy+11,False),
              (x+width*.23,cy-10,False),(x,cy+23,False),(x,cy-18,False)]
        try_mount(secondary,"portrait",w,cand,"large",1.12 if front_row else 1.0)
    # Street-level sign stack / vertical blades. Vary dimensions, copy,
    # and relative levels; reserve dark gaps and don't intersect billboards.
    made=0
    for j in range(density):
        key=signs[j%len(signs)];blade=j%3!=1
        shape="blade" if blade else "strip"
        w=min(width*(.105 if blade else .43),5.8 if blade else 25.)
        if owner in Neon.PLANS:
            # Close storefront and projecting high-rise signs are different scales.
            w=min(w,3.8 if blade else 13.8)*(1.0 if j%4<2 else .76)
        if not front_row:w*=1.10
        h=w/(RATIOS[shape][0]/RATIOS[shape][1])
        y0=max(lo[1]+h*.5+.8,cy-(h*.5+7))
        # Try near the visible lower part first; preserve main screen.
        # Staggered floor-stack and two blade columns, not random placement.
        cand=[]
        for yoff in ((0,6,-5,12,-10,18,-15,24,32,40,49,60) if owner in Neon.PLANS else (0,9,-8,18,-15,27,36)):
            for frac in ((-.39,.39,-.25,.25,0) if j%2==0 else (.39,-.39,.25,-.25,0)):
                cand.append((x+width*frac,y0+yoff+(j//3)*3.0,False))
        if try_mount(key,shape,w,cand,"small",(1.20 if owner in Neon.PLANS else .86)+(j%3)*.12):made+=1
    print("COMMERCIAL_OWNER",owner,b["block"],"new",sum(p["owner"]==owner and not p["legacy"] for p in panels),"signs",made,flush=True)

# Bridge-spanning ticker media is supported by the three real pedestrian
# connectors. It has a front face and visible corner returns, not a floating UI.
for e in infra:
    if not e["id"].startswith("metro_skywalk_"):continue
    x,y,z=e["p"];width=e["span"][1]-e["span"][0]-.8;h=1.35
    key=("district","metro","karaoke")[int(e["id"][-1])]
    idx=record(e["attachments"][0],key,"strip",(x,y+1.68,z+2.72),width,h,"small",1.06)
    rec=panels[idx];rec["form"]="bridge";rec["material"]=4;rec["motion"]=1
    m=batches[int(np.clip((x+period*.5)//180,0,9))]
    q,n,area=plate(m,(x-width*.5,z+2.72),(x+width*.5,z+2.72),y+1.68,h,idx,depth=.33)
    entry_face(rec,q+n*.18,n,area)
    for dx in (-width*.36,width*.36):m.beam((x+dx,y+1.65,z+2.05),(x+dx,y+1.65,z+2.53),.20,idx,1,(.16,.20,.23,1))
# Near-camera advertisements fixed to the existing tall expressway support
# shafts. Narrow panels retain the intended fleeting foreground occlusion.
shafts=[e for e in infra if e["id"].startswith("metro_near_") and abs(e["p"][2]+26.8)<.01]
for j,e in enumerate(shafts):
    lo,hi=bounds(e["id"]);a=v3(e["p"])+lo*v3(e["s"]);b=v3(e["p"])+hi*v3(e["s"])
    x=(a[0]+b[0])*.5;y=float(np.clip(24.5,a[1]+4,b[1]-4));z=b[2]+.30
    key=("taxi","club","district")[j%3]
    w=1.35;h=3.75
    idx=record(-1,key,"blade",(x,y,z),w,h,"small",.78)
    rec=panels[idx];rec["form"]="near";rec["material"]=1;rec["host"]=e["id"]
    m=near_batches[j]
    q,n,area=plate(m,(x-w*.5,z),(x+w*.5,z),y,h,idx,depth=.25)
    entry_face(rec,q+n*.18,n,area)
    for dy in (-h*.32,h*.32):m.beam((x,y+dy,z-.45),(x,y+dy,z-.11),.16,idx,1,(.12,.16,.21,1))
# Precinct signs share the authoritative fixture positions and two physical
# luminous faces, so they also cast their real colour toward the motorway.
for j,e in enumerate(precinct["signs"]):
    x,y,z=e["p"];w,h=e["size"]
    idx=record(-1,e["campaign"],e["shape"],(x,y,z),w,h,"small",e["gain"])
    rec=panels[idx];rec["form"]="near";rec["material"]=1;rec["host"]="precinct:"+e["site"]
    rec["radius"]=float(np.clip(17.+2.5*math.sqrt(w*h),20.,37.))
    m=near_batches[len(shafts)+j]
    q,n,area=plate(m,(x-w*.5,z),(x+w*.5,z),y,h,idx,depth=.22,back_emit=True)
    entry_face(rec,q,n,area);entry_face(rec,q-n*.22,-n,area)
    # The double-sided display has a real perimeter extrusion. Frame strips
    # sit outside the emitting aperture, and carry neither a duplicate face
    # nor a coplanar surface through the display.
    for dy in (-h*.5-.035,h*.5+.035):
        m.box(x,y+dy,z-.11,w+.14,.07,.25,idx,1,(.22,.27,.32,1))
    for dx in (-w*.5-.035,w*.5+.035):
        m.box(x+dx,y,z-.11,.07,h,.25,idx,1,(.22,.27,.32,1))
# Render and pack native variants only after physical layout is known.
frames=build_atlas(used)
# Include actual linear image mean and geometric power; no artificial full-screen tint.
sources=[]
for p in panels:
    seq=frames[p["campaign"]]
    mean=np.asarray(p.get("mean_override",np.mean([f["rgb"] for f in seq],axis=0)),dtype=float)
    peak=float(max(mean))
    # Screen shader uses the same linear radiance curve and authored gain.
    # Runtime nearest lights provide the varying component; low static base
    # persists on every facade, in the volume and in the road field.
    effective_area=sum(f["area"] for f in p["faces"]) if p["form"]=="hologram" else p["area"]
    base=float(np.clip(math.sqrt(effective_area)*.72,1.3,28))*p["gain"]*.57
    p["power"]=round(base,5)
    p["mean"]=mean.round(6).tolist()
    p["dynamic"]=len(seq)>1 or p["live"]
    tint=(mean/max(peak,.001)).tolist()
    e=base*peak*(.48 if p["dynamic"] else .78)
    haze=e*.00185
    # Physical area-weighted emitting facets. Sources stand in front of
    # their individual housing faces and are visible from that side only.
    assert p["faces"],p["id"]
    total=sum(f["area"] for f in p["faces"])
    p["dynamic"]=p["dynamic"] or p["motion"]>0
    for f in p["faces"]:
        weight=f["area"]/max(total,.001)
        n=v3(f["normal"]);q=v3(f["p"])+n*.48
        sources.append(dict(p=q.round(5).tolist(),normal=f["normal"],theme=3,rgb=tint,radius=p["radius"],
            energy=e*weight,haze=haze*weight,owner=p["owner"],panel=p["id"],beam=1,media=True,commercial=True))
names=[]
for chunk,m in sorted(batches.items()):
    if not m.indices:continue
    name=f"commercial_chunk_{chunk:02}"
    m.write(name);names.append(name)
near_names=[]
for chunk,m in sorted(near_batches.items()):
    name=f"commercial_near_{chunk:02}";m.write(name);near_names.append(name)
# Plain JSON shared by offline baker and tests; Godot uses generated constants.
doc=dict(schema=2,period=period,panels=panels,campaigns=frames,batches=names,near_batches=near_names,holograms=holograms,sources=sources)
(Path(__file__).parent/"commercial_manifest.json").write_text(json.dumps(doc,indent=1,ensure_ascii=True)+"\n",encoding="utf-8")
def gd(v):
    return json.dumps(v,ensure_ascii=True,separators=(",",":"))
out="## Generated by build_commercial_district.py. Do not hand edit.\nextends RefCounted\n"
out+="const PANELS: Array = "+gd(panels)+"\nconst CAMPAIGNS: Dictionary = "+gd(frames)+"\nconst BATCHES: Array = "+gd(names)+"\n"
out+="const NEAR_BATCHES: Array = "+gd(near_names)+"\nconst HOLOGRAMS: Array = "+gd(holograms)+"\n"
(GDS/"commercial_layout.gd").write_text(out,encoding="utf-8",newline="\n")
count=collections.Counter(p["category"] for p in panels)
owners=len(set(p["owner"] for p in panels if p["owner"]>=0))
print("COMMERCIAL_COMPLETE",owners,"buildings",len(panels),"panels",dict(count),"unique designs",len(set(p["campaign"].split("|")[0] for p in panels)),"animated variants",sum(len(s)>1 for s in frames.values()),flush=True)
forms=collections.Counter(p["form"] for p in panels)
print("SPATIAL_MEDIA",dict(forms),"emitter facets",len(sources),flush=True)
district_panels=[v for v in panels if Neon.contains(v["p"][0])]
print("NEON_MEDIA",len(district_panels),"area_m2",sum(v["area"] for v in district_panels),
    "campaigns",len({v["campaign"].split("|")[0] for v in district_panels}),flush=True)
assert len(district_panels)>=55,("NEON_DENSITY",len(district_panels))
assert owners>=20 and count["large"]+count["hero"]>=30 and count["small"]>=60,(owners,count)
assert forms["blade"]>=20 and forms["folded"]>=4 and forms["hologram"]==2 and forms["near"]==len(shafts)+len(precinct["signs"]) and forms["bridge"]==3,forms
