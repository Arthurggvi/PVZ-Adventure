"""Authoritative close-range city precincts: working transport, civic signs,
walkways and inhabited edges. Coordinates in metres, +X travel-relative motion.
No near structures are placed by screen position. Audio is not authored here.
"""
from pathlib import Path
import json, math
import numpy as np
from build_world3d_geometry import Mesh, ROOT, OUT
import industrial_train as Train
import industrial_geometry as Geo

P=Path(__file__).parent
G=ROOT/"scripts/adventure/midnight_city"
GROUND=-18.15
SPLIT=-80.0
# Existing broad columns are retained only as deliberate landmarks / media hosts.
SENSORS=(-870.,-775.,-390.,-220.,-20.,290.,535.,620.)
SHAFTS=(
 ("metro_near_glass",-694.,-26.8,1.37),
 ("metro_near_transit",-140.,-26.8,1.28),
 ("metro_near_brass",455.,-26.8,1.52),
 ("metro_near_brass",-401.,-38.7,1.0),
 ("metro_near_glass",218.,-38.7,1.0),
)
CAMPAIGNS={
 "way_n2":("sign","N2","WESTLINK / PLATFORM 01","",((8,27,43),(21,126,159),(229,253,255)),1),
 "way_n7":("sign","N7","BLUE HOUR / PLATFORM 01","",((13,24,58),(59,85,197),(208,249,255)),1),
 "way_exit":("sign","EXIT 4","CENTRAL / SKY WALK","",((8,46,46),(17,127,116),(215,255,242)),1),
 "way_east":("sign","EAST LOOP","CIVIC / EXPRESSWAY","",((9,34,49),(20,100,133),(236,248,255)),1),
 "way_transfer":("sign","EXIT B","LIFT / STREET / LEVEL 14","",((22,20,58),(110,53,181),(239,228,255)),1),
}
C=(.29,.32,.36,1); MET=(.32,.37,.43,1); DARK=(.105,.14,.19,1)
GL=(.24,.43,.60,1); CYAN=(.30,.82,1.,1); PINK=(1.,.25,.68,1)
WARM=(1.,.77,.46,1); WHITE=(.76,.87,.96,1); BLACK=(.065,.085,.12,1)
STONE=Train.CONCRETE; CLAD=Train.COAT; STEEL=Train.BRUSH; GLAZE=92; INSET=Train.POLY; ROAD=94; MARK=95; EM=7
entries=[];signs=[];sources=[];routes=[];parts=[]
def vec(p):return np.asarray(p,dtype=float)
def box(m,x,y,z,w,h,d,k=CLAD,c=C):
    if k==GLAZE and min(w,h,d)<.10:
        if h<d and h<w:
            m.face([(x-w/2,y,z+d/2),(x+w/2,y,z+d/2),(x+w/2,y,z-d/2),(x-w/2,y,z-d/2)],(0,1,0),[(0,0),(1,0),(1,1),(0,1)],k,.31,c)
        elif d<w and d<h:
            m.face([(x-w/2,y-h/2,z),(x+w/2,y-h/2,z),(x+w/2,y+h/2,z),(x-w/2,y+h/2,z)],(0,0,1),[(0,0),(1,0),(1,1),(0,1)],k,.31,c)
        else:
            m.face([(x,y-h/2,z+d/2),(x,y-h/2,z-d/2),(x,y+h/2,z-d/2),(x,y+h/2,z+d/2)],(1,0,0),[(0,0),(1,0),(1,1),(0,1)],k,.31,c)
        return
    # Fillet only visible housings and structural panel edges. Do not
    # inflate the track fastener and tiny hardware triangle budget.
    if k in (Train.PAINT,Train.COAT,Train.POLY) and min(w,h,d)>.25 and max(w,h,d)<5.:
        Geo.rounded_box(m,x,y,z,w,h,d,k,c,r=min(.07,min(w,h,d)*.18),steps=2)
    else:m.box(float(x),float(y),float(z),float(w),float(h),float(d),k,.31,c)
def beam(m,a,b,w,k=STEEL,c=MET,d=None):m.beam(a,b,w,k,.31,c,d)
def local(m,center,tangent):
    # Rotate about the physical vertical axis; preserves UV material semantics.
    t=vec(tangent);t[1]=0;t/=np.linalg.norm(t)
    n=np.array([-t[2],0,t[0]])
    matrix=np.column_stack((t,[0,1,0],n))
    out=Mesh();center=vec(center)
    ids=[out.vertex(matrix@vec(v[:3])+center,matrix@vec(v[3:6]),v[6:8],v[8:10],v[10:14]) for v in m.vertices]
    out.indices.extend(ids[i] for i in m.indices);return out
def append(m,n):
    ids=[m.vertex(v[:3],v[3:6],v[6:8],v[8:10],v[10:14]) for v in n.vertices]
    m.indices.extend(ids[i] for i in n.indices)
def clipped(m,near):
    # Triangle clipping at a common physical plane (no duplicate caps).
    out=Mesh()
    def distance(v):return (v[2]-SPLIT)*(1 if near else -1)
    for a,b,c in np.array(m.indices).reshape(-1,3):
        poly=[vec(m.vertices[i]) for i in (a,b,c)];result=[]
        for p,q in zip(poly,poly[1:]+poly[:1]):
            dp,dq=distance(p),distance(q)
            if dp>=0:result.append(p)
            if (dp>=0)!=(dq>=0):result.append(p+(q-p)*dp/(dp-dq))
        if len(result)<3:continue
        ids=[]
        for v in result:
            v[3:6]/=max(np.linalg.norm(v[3:6]),1e-8)
            ids.append(out.vertex(v[:3],v[3:6],v[6:8],v[8:10],v[10:14]))
        for j in range(1,len(ids)-1):
            if len({ids[0],ids[j],ids[j+1]})==3:out.indices.extend((ids[0],ids[j],ids[j+1]))
    return out
def write_site(name,m,glass=False):
    # Each chunk is tight enough for existing physical shutter culling.
    for near,mask in ((True,8),(False,2)):
        q=clipped(m,near)
        if not q.indices:continue
        v=np.array(q.vertices);origin=np.array([round((v[:,0].min()+v[:,0].max())*.5,3),0.,0.])
        q.vertices=[(v[0]-origin[0],v[1],v[2],*v[3:]) for v in q.vertices]
        id="metro_precinct_"+name+("_glass" if glass else "")+("_near" if near else "_far")
        q.write(id)
        entries.append(dict(id=id,p=origin.tolist(),s=[1,1,1],mask=mask,glass=glass))
def light(p,c,r=16,e=1.2,normal=(0,-1,0)):
    sources.append(dict(p=list(map(float,p)),rgb=list(c[:3]),theme=3,radius=r,energy=e,haze=.0015,owner=-1,beam=1,normal=list(normal),media=False,precinct=True))
def sign(site,key,shape,x,y,z,w,h,gain=1.0):
    signs.append(dict(site=site,campaign=key,shape=shape,p=[x,y,z],size=[w,h],gain=gain))
def footing(m,x,z,top,w=1.65,d=1.7):
    # Explicitly never plant a support in the player or parallel carriageway.
    assert z-d*.5>-43.8 or z+d*.5<-75.7,(x,z,d)
    box(m,x,GROUND+.24,z,w+.8,.48,d+.7,STONE,C)
    m.tower(x,GROUND+.45,z,w,top-GROUND-.8,d,.20,STONE,.3,C)
    box(m,x,top-.16,z,w+.5,.32,d+.5,STEEL,MET)
    # Paired conduits and realistic seams, rather than an entire blind tower.
    for dx in (-w*.32,w*.32):box(m,x+dx,(GROUND+top)*.5,z+d*.5+.05,.10,top-GROUND-1.,.11,STEEL,MET)
def direction(path,i):
    t=path[min(i+1,len(path)-1)]-path[max(i-1,0)];t[1]=0;t/=np.linalg.norm(t);return t
def side(t):return np.array([-t[2],0,t[0]])
def ribbon(m,path,width,y0,y1,k,c):
    for i in range(len(path)-1):
        a,b=path[i:i+2];s,t=side(direction(path,i)),side(direction(path,i+1))
        al=a-s*width/2;ar=a+s*width/2;bl=b-t*width/2;br=b+t*width/2
        low=np.array([0,y0,0]);hi=np.array([0,y1,0])
        def f(ps,n):
            m.face(ps,n,[(float(v[0]),float(v[2])) for v in ps],k,.3,c)
        f([al+hi,ar+hi,br+hi,bl+hi],(0,1,0))
        f([bl+low,br+low,ar+low,al+low],(0,-1,0))
        f([al+low,al+hi,bl+hi,bl+low],-s)
        f([ar+hi,ar+low,br+low,br+hi],s)
    # Close the structural cross section at both physical terminal ends.
    for i,sg in ((0,-1),(len(path)-1,1)):
        a=path[i];t=direction(path,i);s=side(t)*width/2
        ps=[a-s+[0,y0,0],a+s+[0,y0,0],a+s+[0,y1,0],a-s+[0,y1,0]]
        if sg<0:ps.reverse()
        m.face(ps,t*sg,[(0,0),(1,0),(1,1),(0,1)],k,.3,c)
def path_dist(path):return np.r_[0.,np.cumsum(np.linalg.norm(np.diff(path,axis=0),axis=1))]
def at(path,dist,s):
    i=int(np.clip(np.searchsorted(dist,s)-1,0,len(path)-2))
    return path[i]+(path[i+1]-path[i])*np.clip((s-dist[i])/(dist[i+1]-dist[i]),0,1),direction(path,i)
def shifted(path,offset):
    return np.array([p+side(direction(path,i))*offset for i,p in enumerate(path)])
def rail(path,m):
    dist=path_dist(path)
    # Steel box girder, real running rails, sleepers and cantilever details.
    Geo.rail_profile(m,path,[(-1.79,-.90),(-1.68,-1.02),(1.68,-1.02),(1.79,-.90),
        (1.79,-.46),(1.67,-.35),(-1.67,-.35),(-1.79,-.46)],CLAD,(.27,.30,.33,1))
    for x in (-1.48,1.48):
        ribbon(m,shifted(path,x),.18,-1.18,-.18,STEEL,MET)
    for x in (-.77,.77):
        line=shifted(path,x)
        ribbon(m,line,.155,-.32,-.245,Train.COAT,(.23,.27,.31,1))
        ribbon(m,line,.065,-.245,-.07,Train.COAT,(.30,.33,.36,1))
        Geo.rail_profile(m,line,[(-.056,-.07),(.056,-.07),(.056,-.018),(.040,0.),(-.040,0.),(-.056,-.018)],
            Train.BRUSH,(.46,.49,.52,1))
    for s in np.arange(.4,dist[-1]-.25,1.05):
        p,t=at(path,dist,s);n=side(t)
        beam(m,p-n*1.28+[0,-.31,0],p+n*1.28+[0,-.31,0],.20,INSET,(.24,.24,.23,1),.18)
        for off in (-.77,.77):
            q=p+n*off
            box(m,*q+[0,-.285,0],.23,.065,.26,Train.BRUSH,MET)
            for d in (-.105,.105):
                qq=q+n*d
                box(m,*qq+[0,-.237,0],.065,.06,.095,Train.COAT,(.34,.36,.37,1))
        if int(s/1.05)%4==0:
            for off in (-1.66,1.66):
                q=p+n*off
                box(m,*q+[0,-.62,0],.13,.43,.17,STEEL,MET)
    # Real longitudinal structural ribs and low service lighting.
    for s in np.arange(3.,dist[-1]-2,8.5):
        p,t=at(path,dist,s);n=side(t)
        for off in (-1.70,1.70):
            q=p+n*off+[0,-.54,0]
            box(m,*q,.22,.15,.14,EM,CYAN)
    return dist
def platform_shell(length,accent,central=False):
    m=Mesh();g=Mesh()
    # Platform is adjacent to track. Track centre in local z=0.
    z=3.35
    # A low thin deck and accurately registered vehicle floor clearance.
    # Door sill at 0.832m, finished platform at 0.785m.
    box(m,0,.61,3.10,length,.28,3.00,STONE,(.31,.33,.36,1))
    box(m,0,.764,3.10,length-.12,.036,2.98,STONE,(.37,.39,.40,1))
    # Small tactile tiles with individual raised ridges, not a bright stripe.
    for x in np.arange(-length/2+.28,length/2-.15,.49):
        box(m,x,.797,1.81,.46,.022,.28,MARK,(.72,.59,.23,1))
        for dz in (-.09,0,.09):
            box(m,x,.814,1.81+dz,.38,.012,.032,MARK,(.90,.73,.28,1))
    # Floor seams and drainage channel provide metric scale.
    for x in np.arange(-length/2+.6,length/2,1.2):
        box(m,x,.784,3.21,.017,.006,2.18,Train.RUBBER,(.15,.17,.19,1))
    box(m,0,.785,4.31,length-.20,.008,.14,STEEL,MET)
    for x in np.arange(-length/2+.5,length/2,.58):
        box(m,x,.794,4.31,.36,.006,.09,Train.RUBBER,DARK)
    # Physical glass safety panels leave the two double-door openings clear.
    for x in np.arange(-length/2+.85,length/2-.35,1.7):
        if abs(x-4.4)<1.5 or abs(x+4.4)<1.5:continue
        box(m,x,1.45,1.61,.08,1.30,.10,STEEL,MET)
        box(g,x+.77,1.43,1.61,1.43,1.20,.022,GLAZE,GL)
        box(m,x+.77,2.04,1.61,1.49,.055,.08,STEEL,MET)
    for x in np.arange(-length/2+.7,length/2,2.4):
        box(m,x,1.11,4.63,.11,.74,.12,STEEL,MET)
    box(m,0,1.48,4.63,length,.12,.13,STEEL,MET)
    # Open station canopy, windows only on the back, no solid board-sized wall.
    for x in (-length*.42,0,length*.42):
        box(m,x,2.23,4.45,.23,2.98,.23,STEEL,MET)
        beam(m,(x,3.69,4.45),(x,3.69,2.10),.18,STEEL,MET,.24)
    # A curved, lightly tinted laminated canopy with continuous
    # curved mullions. Central N7 has a restrained violet accent and a
    # brushed dark titanium fascia rather than a generic blue metal frame.
    metal=(.25,.29,.34,1) if central else (.34,.36,.38,1)
    roof_tint=(.18,.24,.30,1) if central else (.26,.26,.25,1)
    def roof(x,z):return np.array([x,3.68+.22*max(0.,1.-((z-3.34)/1.32)**2),z])
    Geo.surface(g,roof,np.linspace(-length*.5-.10,length*.5+.10,max(3,int(length/1.5)+1)),
        np.linspace(2.06,4.62,15),GLAZE,roof_tint,aim=lambda p,a,b:np.array([0,1,0]))
    for z in (2.06,4.62):
        box(m,0,3.68,z,length+.45,.13,.18,Train.BRUSH,metal)
        box(m,0,3.58,z,length+.43,.065,.13,Train.COAT,(.12,.15,.20,1))
    for x in np.arange(-length*.5+.65,length*.5,2.25):
        zz=np.linspace(2.07,4.61,13)
        for z0,z1 in zip(zz,zz[1:]):
            beam(m,roof(x,z0),roof(x,z1),.070,Train.BRUSH,metal,.095)
        for z in (2.12,4.57):
            box(m,x,3.65,z,.16,.11,.20,Train.BRUSH,metal)
    box(m,0,3.58,2.20,length-.3,.039,.068,EM,accent)
    if central:
        box(m,0,3.58,4.48,length-.36,.035,.065,EM,(.65,.22,.85,1))
    # Rounded flush advertising/lighting fascia at roof height.
    for x in (-length*.30,length*.30):
        Geo.rounded_box(m,x,3.62,4.63,length*.28,.14,.19,Train.COAT,(.17,.20,.25,1),r=.035,steps=3)
    for x in (-length*.25,length*.25):
        box(m,x,1.02,4.10,2.0,.20,.48,STEEL,MET)
        for dx in (-.70,.70):box(m,x+dx,.80,4.10,.10,.46,.16,STEEL,MET)
        box(m,x,1.28,4.27,1.95,.43,.13,INSET,DARK)
    # Back windbreak glass: thin pane, with actual frame on every bay.
    for x in np.arange(-length/2+1.,length/2-1.,2.):
        box(m,x,2.60,4.50,.085,1.76,.12,STEEL,MET)
        box(g,x+.91,2.58,4.50,1.70,1.68,.032,GLAZE,GL)
    # Seats and small passenger silhouettes inside the illuminated shelter.
    for j,x in enumerate((-length*.30,length*.12,length*.33)):
        Train.person(m,x,1.47,3.95-.35*(j%2),j+1)
    # Compact ticket machines and station help point. Coherent purpose.
    for x in (-length*.36,length*.35):
        box(m,x,1.47,4.11,.50,1.40,.54,Train.PAINT,(.28,.33,.39,1))
        box(m,x,1.72,3.824,.37,.44,.035,Train.POLY,BLACK)
        box(m,x,1.77,3.802,.28,.28,.015,Train.INTERIOR,(.30,.72,.94,1))
        box(m,x,1.32,3.810,.25,.085,.035,STEEL,MET)
    # Real access enclosure at one end, with lift door and control panel.
    xx=length*.43
    box(m,xx,1.96,3.93,1.12,2.36,1.07,CLAD,DARK)
    box(m,xx,1.86,3.37,.90,1.95,.055,STEEL,MET)
    box(m,xx,1.86,3.332,.028,1.95,.022,Train.RUBBER,BLACK)
    box(m,xx-.54,1.80,3.35,.075,.19,.022,Train.INTERIOR,(.22,.69,.91,1))
    return m,g
def terminal(m,g,p,t,length,accent,central=False):
    a,b=platform_shell(length,accent,central)
    append(m,local(a,p,t));append(g,local(b,p,t))
def make_rail_line(name,path,central,accent,phase):
    # Near and distant terminal portions share the actual track alignment.
    dist=path_dist(path);m=Mesh();g=Mesh();rail(path,m)
    for s in (7.6,dist[-1]-7.6):
        p,t=at(path,dist,s)
        terminal(m,g,p,t,14.0,accent)
        # Cantilevered platform girders are rooted in the track crosshead.
        for ds in (-5.,0.,5.):
            q,u=at(path,dist,s+ds);n=side(u)
            beam(m,q+[0,-.70,0],q+n*4.62+[0,.18,0],.30,STEEL,MET,.48)
            beam(m,q+[0,-.70,0],q+n*1.15+[0,-1.08,0],.35,STEEL,MET,.42)
        light(p+side(t)*2.8+[0,3.52,0],accent,22,2.4)
        # A ground-connected lift/landing under the platform when clear.
        q=p+side(t)*3.85
        if q[2]>-40.8 or q[2]<-78.6:
            footing(m,q[0],q[2],p[1]+.47,1.45,1.45)
    if central:
        s=dist[-1]*.5;p,t=at(path,dist,s)
        terminal(m,g,p,t,23.0,accent,True)
        for ds in (-9.,-4.5,0.,4.5,9.):
            q,u=at(path,dist,s+ds);n=side(u)
            beam(m,q+[0,-.70,0],q+n*4.62+[0,.18,0],.31,STEEL,MET,.48)
        # A station concourse with a readable dual-facing sign attached
        # directly to the platform canopy, and one illuminated portrait.
        assert abs(t[2])<.08
        sign(name,"way_n7","strip",float(p[0])-4.7,float(p[1])+3.43,float(p[2])+4.82,5.6,1.4,1.20)
        sign(name,"way_transfer","blade",float(p[0])+7.2,float(p[1])+2.47,float(p[2])+4.80,1.18,3.27,1.02)
        sign(name,"elysium","wide",float(p[0])+1.2,float(p[1])+4.89,float(p[2])+4.56,4.65,1.86,1.06)
        # Each sign is anchored by a separate back bracket and stanchion,
        # above platform not in rail/train swept volume.
        for dx,w,h,y,z in ((-4.7,5.6,1.4,3.43,4.82),(7.2,1.18,3.27,2.47,4.80),(1.2,4.65,1.86,4.89,4.56)):
            for dd in (-w*.36,w*.36):
                box(m,float(p[0])+dx+dd,float(p[1])+(y+3.85)*.5,float(p[2])+z-.26,.17,abs(y-3.85)+.24,.20,STEEL,MET)
        # Distributed canopy fixtures match their actual emitting locations.
        for dx in (-8.,-3.,3.,8.):
            light(p+[dx,3.56,2.20],accent,24,2.0)
        q=p+np.array([9.8,0,3.90])
        footing(m,q[0],q[2],p[1]+.48,1.5,1.5)
    # Supports chosen on real terrain outside both carriageways.
    if central:
        positions=np.arange(7.,dist[-1]-2,25.)
    else:
        positions=[5.,dist[-1]*.21,dist[-1]*.94,dist[-1]-1.8]
    for s in positions:
        p,t=at(path,dist,s)
        if -77.1<p[2]<-42.4:continue
        footing(m,p[0],p[2],p[1]-1.02,1.65,1.7)
        beam(m,p-side(t)*1.8+[0,-1.10,0],p+side(t)*1.8+[0,-1.10,0],.32,STEEL,MET,.55)
    if not central:
        # Deep truss under the long road span. Its lower edge stays over 10m.
        start=dist[-1]*.22;end=dist[-1]*.95
        for s in np.arange(start,end-4.,5.):
            a,t=at(path,dist,s);b,u=at(path,dist,min(s+5.,end))
            for sg in (-1,1):
                aa=a+side(t)*sg*1.45;bb=b+side(u)*sg*1.45
                beam(m,aa+[0,-1.02,0],bb+[0,-3.35,0],.22,STEEL,MET,.24)
                beam(m,aa+[0,-3.35,0],bb+[0,-3.35,0],.27,STEEL,MET,.28)
                beam(m,aa+[0,-1.0,0],aa+[0,-3.35,0],.20,STEEL,MET)
        for sg in (-1,1):
            a,t=at(path,dist,start);b,u=at(path,dist,end)
            beam(m,a+side(t)*sg*1.45+[0,-3.35,0],b+side(u)*sg*1.45+[0,-3.35,0],.35,Train.COAT,MET,.36)
        # Lower terminal station sign is visible through its side canopy.
        p,t=at(path,dist,dist[-1]*.25)
        x,z=float(p[0]),float(p[2])
        # On near end service platform, independent real gantry and light.
        # (Use a dedicated platform sign elsewhere; this link is only rail.)
    write_site(name,m);write_site(name,g,True)
    # Stations are connected by one real track. Reversible double-cab train,
    # no off-rail teleport or path wrap in front of the camera.
    routes.append(dict(id=name,points=path.round(5).tolist(),dist=dist.round(5).tolist(),length=float(dist[-1]),phase=phase,central=central))
def lift_pod(m,g,p,top,accent,w=2.5):
    x,z=p
    footing(m,x,z,top-.5,w,2.45)
    box(m,x,top-.12,z,w+.4,.36,2.85,STEEL,MET)
    # Clearly a transport access node, not a featureless concrete pole.
    for y in np.arange(GROUND+4,top-1,3.7):
        box(m,x,y,z+1.25,w*.65,2.1,.12,GLAZE,GL)
        box(m,x,y-1.02,z+1.34,w*.70,.12,.14,STEEL,MET)
    box(m,x,top+1.30,z,w*.88,2.60,2.35,CLAD,C)
    box(m,x,top+1.33,z+1.20,w*.68,2.16,.05,GLAZE,GL)
    box(m,x,top+2.73,z,w+.35,.24,2.65,STEEL,MET)
    box(m,x,top+2.56,z+1.39,w*.92,.10,.12,EM,accent)
def bridge(name,a,b,accent):
    a,b=vec(a),vec(b)
    path=np.linspace(a,b,max(3,math.ceil(np.linalg.norm(b-a)/1.25)+1))
    m=Mesh();g=Mesh();dist=path_dist(path);L=dist[-1]
    warm=name=="glass_lounge"
    frame=(.37,.32,.27,1) if warm else (.27,.31,.35,1)
    trim=(.55,.46,.32,1) if warm else (.44,.48,.51,1)
    # Shallow structural deck with real chamfered underside and top finish.
    Geo.rail_profile(m,path,[(-1.65,-.05),(-1.52,-.23),(1.52,-.23),(1.65,-.05),(1.65,0.),(-1.65,0.)],
        Train.COAT,frame)
    # Polished interior floor and narrow lateral support extrusions.
    ribbon(m,path,2.94,0.,.017,Train.CONCRETE,(.40,.39,.37,1) if warm else (.31,.35,.38,1))
    for sg in (-1,1):
        line=shifted(path,sg*1.56)
        Geo.rail_profile(m,line,[(-.065,.0),(.065,.0),(.065,.15),(.038,.185),(-.038,.185),(-.065,.15)],Train.BRUSH,trim)
        Geo.rail_profile(m,line,[(-.063,2.54),(.063,2.54),(.075,2.65),(-.075,2.65)],Train.BRUSH,trim)
        ribbon(m,shifted(path,sg*1.57),.06,-.12,-.06,Train.BRUSH,trim)
    # Glass envelope follows a curved roof; no doubled transparent slabs.
    def roof(s,u):
        p,t=at(path,dist,s);n=side(t)
        return p+n*(1.56*u)+np.array([0,2.64+.38*(1-u*u),0])
    Geo.surface(g,roof,np.linspace(0,L,max(3,math.ceil(L/1.3)+1)),np.linspace(-1.,1.,19),
        GLAZE,(.24,.27,.30,1),aim=lambda p,a,b:np.array([0,1,0]))
    for sg in (-1,1):
        for i,(p,q) in enumerate(zip(path,path[1:])):
            n=side(direction(path,i))*sg;nn=side(direction(path,i+1))*sg
            u=p+n*1.56;v=q+nn*1.56
            g.face([u+[0,.14,0],v+[0,.14,0],v+[0,2.62,0],u+[0,2.62,0]],n,[(0,0),(1,0),(1,1),(0,1)],GLAZE,.31,GL)
    for s in np.arange(.6,L-.3,2.65):
        p,t=at(path,dist,s);n=side(t)
        for sg in (-1,1):
            q=p+n*sg*1.57
            beam(m,q+[0,.13,0],q+[0,2.64,0],.078,Train.BRUSH,frame,.125)
            # Actual point fasteners and thin black gaskets at panel ends.
            for y in (.28,2.48):
                box(m,*(q+[0,y,0]),.105,.08,.12,Train.BRUSH,trim)
            beam(m,q+[0,1.05,0],q+t*min(2.55,L-s)+[0,1.05,0],.047,Train.BRUSH,trim,.065)
        for u,v in zip(np.linspace(-1,1,15)[:-1],np.linspace(-1,1,15)[1:]):
            beam(m,roof(s,u),roof(s,v),.071,Train.BRUSH,frame,.10)
        # Interior floor joint and subtle threshold illumination.
        beam(m,p-n*1.41+[0,.022,0],p+n*1.41+[0,.022,0],.013,Train.RUBBER,(.15,.17,.18,1),.016)
        if int(s/2.65)%3==1:
            Train.person(m,p[0],p[1]+.73,p[2],int(s/2.65)+2)
        # Paired floor-level service lights, physically attached to mullions.
        if int(s/2.65)%2==0:
            for sg in (-1,1):
                q=p+n*sg*1.45
                box(m,*(q+[0,.22,0]),.12,.08,.14,Train.COAT,frame)
                box(m,*(q+[0,.265,0]),.095,.025,.10,EM,accent)
    for sg in (-1,1):
        ribbon(m,shifted(path,sg*1.37),.047,2.57,2.605,EM,accent)
    # Actual end frame and lift enclosure; no exposed bridge end.
    for s,p in ((0.,a),(L,b)):
        p,t=at(path,dist,s);n=side(t)
        for off in (-1.47,1.47):
            q=p+n*off
            beam(m,q+[0,0,0],q+[0,2.70,0],.21,Train.BRUSH,trim,.22)
        beam(m,p-n*1.5+[0,2.70,0],p+n*1.5+[0,2.70,0],.18,Train.COAT,frame,.24)
        lift_pod(m,g,(float(p[0]),float(p[2])),float(p[1]),accent)
    for s in np.arange(4.,L-3.,7.):
        p,t=at(path,dist,s)
        light(p+side(t)*1.37+[0,2.57,0],accent,16,1.35)
    write_site(name,m);write_site(name,g,True)
def sign_hub(name,x,z,y,key,shape,w,h,accent,ad=None):
    """Cantilevered sign above a small raised pedestrian service terrace."""
    m=Mesh();g=Mesh()
    length=max(w+2,7.8)
    # Deck, rail, stair/elevator head, and a genuine sign support bracket.
    box(m,x,y-.15,z,length,.28,3.40,CLAD,C)
    for dx in (-length*.36,length*.36):
        footing(m,x+dx,z,y-.60,1.12,1.22)
        box(m,x+dx,y+1.28,z+.90,.19,2.56,.20,STEEL,MET)
        beam(m,(x+dx,y+2.48,z+.90),(x+dx,y+2.48,z-1.05),.18,STEEL,MET,.22)
    for dz in (-1.67,1.67):box(m,x,y+2.66,z+dz,length+.45,.16,.17,STEEL,MET)
    for dx in np.arange(-length*.5+.55,length*.5,1.85):
        box(m,x+dx,y+2.66,z,.13,.13,3.48,STEEL,MET)
    box(g,x,y+2.72,z,length+.30,.04,3.18,GLAZE,GL)
    box(m,x,y+2.52,z-1.37,length-.32,.075,.10,EM,accent)
    for dx in np.arange(-length/2+.35,length/2,1.45):
        box(m,x+dx,y+.54,z+1.57,.11,1.02,.14,STEEL,MET)
    box(m,x,y+1.05,z+1.57,length,.11,.12,STEEL,MET)
    # Suspended horizontal lightbox, or illuminated map totem on terrace.
    yy=y+2.20 if shape=="strip" else y+1.77
    zz=z+1.78
    sign(name,key,shape,x,yy,zz,w,h,1.20)
    for dx in (-w*.34,w*.34):
        beam(m,(x+dx,yy,z+.92),(x+dx,yy,zz-.17),.13,STEEL,MET,.15)
    if ad:
        aw,ah=ad[2:4];ay=y+max(2.86,yy-y+h/2+.32)+ah/2;az=z+1.28
        sign(name,ad[0],ad[1],x,ay,az,aw,ah,1.0)
        for dx in (-aw*.32,aw*.32):
            box(m,x+dx,(ay+y+2.64)*.5,az-.27,.24,ay-y-2.64+.14,.22,STEEL,MET)
    light((x,y+2.4,z-.8),accent,18,1.9)
    write_site(name,m);write_site(name,g,True)
def ducts():
    m=Mesh()
    # Industrial pipes are closed, three-dimensional cylinders with collars.
    # Above vehicle clearance; supports stop outside the actual road.
    a=np.array([305.,10.6,-33.8]);b=np.array([321.,10.6,-83.3]);v=b-a
    length=np.linalg.norm(v);t=v/length;n=side(t)
    def tube(start,end,r,k,c,caps=(True,True)):
        Geo.tube(m,start,end,r,k,c,segments=40,caps=caps,seed=.31)
    for off,r,y in ((-1.05,.54,0),(1.05,.38,.65)):
        for j,(t0,t1) in enumerate(zip(np.linspace(0.,1.,35)[:-1],np.linspace(0.,1.,35)[1:])):
            tube(a+v*t0+n*off+[0,y,0],a+v*t1+n*off+[0,y,0],r,Train.BRUSH if off<0 else Train.COAT,(.41,.44,.46,1) if off<0 else (.24,.30,.33,1),caps=(j==0,j==33))
        for s in np.arange(2,length-1,5.3):
            p=a+t*s+n*off+[0,y,0]
            tube(p-t*.11,p+t*.11,r+.085,Train.COAT,DARK)
            for sg in (-1,1):
                q=p+t*sg*.12
                tube(q-t*.021,q+t*.021,r+.096,Train.BRUSH,(.39,.42,.43,1))
            for angle in np.linspace(0,math.tau,8,endpoint=False):
                q=p+n*(r+.058)*math.cos(angle)+np.array([0,(r+.058)*math.sin(angle),0])
                box(m,*q,.078,.078,.078,STEEL,MET)
        # Functional direction/line identification bands, not glowing paint.
        for s in (5.,length*.47,length-5.):
            p=a+t*s+n*off+[0,y,0]
            tube(p-t*.09,p+t*.09,r+.002,Train.PAINT,(.53,.39,.19,1) if off<0 else (.18,.44,.47,1))
        for point,sg in ((a,-1),(b,1)):
            q=point+n*off+[0,y,0]
            # Pipe passes through a closed manifold enclosure, not an open end.
            box(m,*q,1.75,1.72,1.60,Train.COAT,(.20,.25,.30,1))
            box(m,*(q+[0,.91,0]),1.40,.12,1.39,STEEL,MET)
            box(m,*(q+[0,.25,.83]),.55,.40,.07,Train.POLY,DARK)
            box(m,*(q+[0,.36,.875]),.18,.08,.035,EM,CYAN)
            light(q+[0,.36,.95],CYAN,13,.8,normal=(0,0,1))
    for p in (a,b):
        footing(m,p[0],p[2],p[1]-.75,1.60,1.55)
        beam(m,p-n*1.75+[0,-.65,0],p+n*1.75+[0,-.65,0],.33,STEEL,MET)
        box(m,p[0],p[1]-.32,p[2],1.2,.30,1.1,CLAD,DARK)
    write_site("energy_duct",m)
def windbreak():
    m=Mesh();g=Mesh();x=-47.;z=-38.4;y=8.7;L=26.
    box(m,x,y-.31,z,L,.60,2.55,CLAD,C)
    for dx in (-10.,10.):footing(m,x+dx,z,y-.60,1.08,1.20)
    for dx in np.arange(-L/2,L/2+.1,2.6):
        box(m,x+dx,y+1.40,z-.92,.12,2.80,.18,STEEL,MET)
    for dx in np.arange(-L/2+1.3,L/2,2.6):
        box(g,x+dx,y+1.38,z-.92,2.42,2.66,.035,GLAZE,GL)
    box(m,x,y+2.81,z-.92,L,.13,.17,STEEL,MET)
    box(m,x,y+.12,z-.92,L,.12,.20,STEEL,MET)
    write_site("windbreak",m);write_site("windbreak",g,True)
def rooftop(name,x,z,c):
    m=Mesh();y=7.1;w=12.;d=5.4
    # Grounded building fragment with usable rooftop edge, not a wipe plane.
    m.tower(x,GROUND,z,w,y-GROUND,d,.38,CLAD,.3,(.35,.40,.46,1))
    box(m,x,y+.10,z,w+.35,.24,d+.30,STEEL,MET)
    for dx in (-3.2,2.4):
        box(m,x+dx,y+.82,z,2.5,1.18,1.65,INSET,DARK)
        for j in range(6):box(m,x+dx-.97+j*.37,y+.87,z+.87,.19,.69,.06,STEEL,MET)
        box(m,x+dx,y+1.46,z,2.55,.13,1.72,CLAD,C)
    for dx in (-4.9,4.7):
        box(m,x+dx,y+.38,z+1.25,.72,.63,1.33,Train.PAINT,(.30,.36,.40,1))
        box(m,x+dx,y+.70,z+1.25,.77,.08,1.39,STEEL,MET)
        for i in range(5):box(m,x+dx-.28+i*.14,y+.76,z+1.25,.045,.04,1.12,Train.COAT,DARK)
    box(m,x,y+.27,z-2.7,w,.20,.16,STEEL,MET)
    box(m,x,y+.40,z-2.78,w-.40,.065,.08,EM,c)
    light((x,y+.75,z-2.7),c,14,1.2)
    write_site(name,m)
def build():
    entries.clear();signs.clear();sources.clear();routes.clear()
    # Cross-highway shuttle: no bridge pier inside highway or its parallel deck.
    p=np.linspace(np.array([-636.,15.2,-17.]),np.array([-574.,15.2,-85.]),90)
    make_rail_line("westlink",p,False,WHITE,7.3)
    # Neon spur curves into view and recedes; the station lies on its tangent.
    t=np.linspace(0,1,166)
    u=np.clip((.37-np.abs(t-.5))/.30,0,1)
    # Flat station zone and smooth curve-to-straight transition.
    v=u*u*u*(10-15*u+6*u*u)
    p=np.column_stack((667+221*t,np.full_like(t,13.8),-17-18*v))
    make_rail_line("bluehour",p,True,CYAN,17.0)
    Train.build()
    bridge("civic_cross",(-112.,11.1,-31.),(-96.,11.1,-84.),WHITE)
    bridge("glass_lounge",(174.,15.6,-31.),(207.,15.6,-35.),WARM)
    ducts();windbreak()
    sign_hub("west_info",-752.,-34.0,13.8,"way_n2","blade",1.31,3.63,CYAN,
             ("aurum2","wide",7.5,3.0))
    sign_hub("media_exit",-484.,-36.0,14.0,"way_exit","strip",7.2,1.8,WHITE)
    sign_hub("civic_info",580.,-34.2,14.6,"way_east","strip",6.8,1.7,CYAN,
             ("memoria","wide",6.0,2.4))
    rooftop("roof_finance",-790.,-36.2,WARM)
    rooftop("roof_civic",515.,-36.2,CYAN)
    def canopy(a,b,width,bottom,strength):
        a,b=vec(a),vec(b);d=b-a;length=np.linalg.norm(d[[0,2]])
        t=d[[0,2]]/length
        return [(a[0]+b[0])*.5,(a[2]+b[2])*.5,float(t[0]),float(t[1]),float(length*.5),width*.5,bottom,strength]
    overhead=[
       canopy((-636,15.2,-17),(-574,15.2,-85),3.58,11.85,.30),
       canopy((-112,11.1,-31),(-96,11.1,-84),3.3,10.85,.28),
       canopy((305,10.6,-33.8),(321,10.6,-83.3),3.0,9.98,.16),
    ]
    doc=dict(period=1800,infra=entries,signs=signs,sources=sources,routes=routes,sensors=SENSORS,shafts=SHAFTS,overhead=overhead)
    (P/"foreground_precinct_manifest.json").write_text(json.dumps(doc,indent=1)+"\n",encoding="utf8")
    gd="## Generated from foreground_precincts.py; real track centre lines.\nextends RefCounted\n"
    gd+="const ROUTES: Array = "+json.dumps(routes,separators=(",",":"))+"\n"
    gd+="const TRAIN_BODY: String = \"metro_precinct_train_body\"\nconst TRAIN_GLASS: String = \"metro_precinct_train_glass\"\n"
    gd+="const TRAIN_BOGIE: String = \"metro_precinct_train_bogie\"\nconst TRAIN_JOINT: String = \"metro_precinct_train_joint\"\n"
    gd+="const OVERHEAD: Array = "+json.dumps(overhead,separators=(",",":"))+"\n"
    gd+="const COUNTS: Dictionary = "+json.dumps(dict(rail_lines=len(routes),signs=len(signs),static_chunks=len(entries),sensors=len(SENSORS),shafts=len(SHAFTS)),separators=(",",":"))+"\n"
    (G/"foreground_precinct_layout.gd").write_text(gd,encoding="utf8",newline="\n")
    print("FOREGROUND_PRECINCTS",len(entries),"static chunks",len(signs),"signs",len(routes),"rail paths",len(sources),"local emitters",flush=True)
    return doc

def install_into(infra,doc=None):
    """Same selected legacy placements for full regeneration and current plan."""
    if doc is None:doc=json.loads((P/"foreground_precinct_manifest.json").read_text(encoding="utf8"))
    infra[:]=[e for e in infra if e["id"]!="metro_sensor" and not e["id"].startswith(("metro_near_","metro_precinct_"))]
    for x in SENSORS:infra.append(dict(id="metro_sensor",p=[x,0,-39.35],s=[1,1,1],mask=8))
    for id,x,z,sy in SHAFTS:
        tall=z==-26.8
        infra.append(dict(id=id,p=[x,GROUND-GROUND*sy,z],s=[1.14,sy,1.18] if tall else [1,1,1],mask=8))
    infra.extend(doc["infra"])
    return infra
if __name__=="__main__":build()
