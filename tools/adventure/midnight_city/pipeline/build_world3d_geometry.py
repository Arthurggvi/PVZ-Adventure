"""Midnight City real 3D modular geometry and surface-relief material bake.
Geometry is authored in metres, Y up, front +Z. The GLBs contain actual
three-dimensional meshes, not projected images. All structural dimensions,
surface semantics and detail materials are reproducible from this source.
"""
from pathlib import Path
import json, struct, math, random
from array import array
import numpy as np


ROOT=Path(__file__).resolve().parents[4]
OUT=ROOT/"assets/adventure/midnight_city/world3d"
OUT.mkdir(parents=True,exist_ok=True)
# UV2.x selects a material family; UV2.y is a deterministic occupancy seed.
STONE,GLASS,RIBBON,INDUSTRIAL,RESIDENTIAL,LANDMARK,TRIM,STRIP,BEACON,STEEL,VENT,SKY=range(12)
WHITE=(1.,1.,1.,1.)
def color(rgb): return (*rgb,1.) if len(rgb)==3 else tuple(rgb)

class Mesh:
    def __init__(self):
        self.vertices=[];self.indices=[];self.cache={}
    def vertex(self,p,n,uv,uv2,c=WHITE):
        v=tuple(round(float(x),6) for x in (*p,*n,*uv,*uv2,*c))
        idx=self.cache.get(v)
        if idx is None:
            idx=len(self.vertices);self.cache[v]=idx;self.vertices.append(v)
        return idx
    def face(self,ps,n,uv,kind,seed,c=WHITE):
        ids=[self.vertex(p,n,t,(kind,seed),color(c)) for p,t in zip(ps,uv)]
        for k in range(1,len(ids)-1):self.indices.extend((ids[0],ids[k],ids[k+1]))
    def box(self,x,y,z,w,h,d,kind=STONE,seed=0,c=WHITE,wall=False):
        if min(w,h,d)<.0001:return
        x0,x1=x-w/2,x+w/2;y0,y1=y-h/2,y+h/2;z0,z1=z-d/2,z+d/2
        # UVs are actual surface metres, not stretched over an entire tower.
        def f(ps,n,side,axis=0):
            k=kind if side or not wall else TRIM
            u=[(p[axis],p[1] if side else p[2]) for p in ps]
            self.face(ps,n,u,k,seed,c)
        f([(x0,y0,z1),(x1,y0,z1),(x1,y1,z1),(x0,y1,z1)],(0,0,1),True)
        f([(x1,y0,z0),(x0,y0,z0),(x0,y1,z0),(x1,y1,z0)],(0,0,-1),True)
        f([(x1,y0,z1),(x1,y0,z0),(x1,y1,z0),(x1,y1,z1)],(1,0,0),True,2)
        f([(x0,y0,z0),(x0,y0,z1),(x0,y1,z1),(x0,y1,z0)],(-1,0,0),True,2)
        f([(x0,y1,z1),(x1,y1,z1),(x1,y1,z0),(x0,y1,z0)],(0,1,0),False)
        f([(x0,y0,z0),(x1,y0,z0),(x1,y0,z1),(x0,y0,z1)],(0,-1,0),False)
    def tower(self,x,y,z,w,h,d,cut,kind,seed,c=WHITE):
        # Chamfered volume, genuine side faces and roof; no impostor silhouettes.
        pts=[(-w/2+cut,d/2),(w/2-cut,d/2),(w/2,d/2-cut),(w/2,-d/2+cut),
             (w/2-cut,-d/2),(-w/2+cut,-d/2),(-w/2,-d/2+cut),(-w/2,d/2-cut)]
        for i,(a,b) in enumerate(zip(pts,pts[1:]+pts[:1])):
            dx,dz=b[0]-a[0],b[1]-a[1];L=math.hypot(dx,dz);n=(-dz/L,0,dx/L)
            p=[(x+a[0],y,z+a[1]),(x+b[0],y,z+b[1]),(x+b[0],y+h,z+b[1]),(x+a[0],y+h,z+a[1])]
            self.face(p,n,[(0,y),(L,y),(L,y+h),(0,y+h)],kind,seed+i*.071,c)
        p=[(x+a[0],y+h,z+a[1]) for a in pts]
        self.face(p,(0,1,0),[(a[0],a[1]) for a in pts],TRIM,seed,c)
        p=[(x+a[0],y,z+a[1]) for a in reversed(pts)]
        self.face(p,(0,-1,0),[(a[0],a[1]) for a in reversed(pts)],TRIM,seed,c)
    def beam(self,a,b,width,kind=STEEL,seed=0,c=WHITE,depth=None):
        # Oriented structural box, with proper normals and 3D joints.
        A=np.asarray(a,dtype=float);B=np.asarray(b,dtype=float);v=B-A;L=np.linalg.norm(v)
        if L<1e-6:return
        Y=v/L;R=np.array([0.,0.,1.]) if abs(Y[2])<.93 else np.array([1.,0.,0.])
        X=np.cross(Y,R);X/=np.linalg.norm(X);Z=np.cross(X,Y)
        tmp=Mesh();tmp.box(0,0,0,width,L,depth or width,kind,seed,c)
        m=np.column_stack((X,Y,Z));center=(A+B)*.5
        ids=[]
        for q in tmp.vertices:
            p=m@np.asarray(q[:3])+center;n=m@np.asarray(q[3:6])
            ids.append(self.vertex(p,n,q[6:8],q[8:10],q[10:14]))
        self.indices.extend(ids[i] for i in tmp.indices)
    def cylinder(self,x,y,z,r,h,kind=STEEL,seed=0,c=WHITE,segments=12):
        for i in range(segments):
            a=2*math.pi*i/segments;b=2*math.pi*(i+1)/segments
            p0=(x+r*math.cos(a),y-h/2,z+r*math.sin(a));p1=(x+r*math.cos(b),y-h/2,z+r*math.sin(b))
            p2=(p1[0],y+h/2,p1[2]);p3=(p0[0],y+h/2,p0[2])
            # Radial outward winding.
            n=(math.cos((a+b)/2),0,math.sin((a+b)/2))
            self.face([p1,p0,p3,p2],n,[(0,0),(r,0),(r,h),(0,h)],kind,seed,c)
            self.face([(x,y+h/2,z),p2,p3],(0,1,0),[(0,0),(1,0),(0,1)],kind,seed,c)
            self.face([(x,y-h/2,z),p0,p1],(0,-1,0),[(0,0),(1,0),(0,1)],kind,seed,c)
    def write(self,name):
        if not self.vertices or not self.indices:raise ValueError(name)
        b=bytearray();views=[];accessors=[]
        def put(vals,fmt,typ,count,component=5126,minmax=None):
            while len(b)%4:b.append(0)
            off=len(b);v=array(fmt,vals);b.extend(v.tobytes())
            vi=len(views);views.append({"buffer":0,"byteOffset":off,"byteLength":len(b)-off})
            ac={"bufferView":vi,"componentType":component,"count":count,"type":typ}
            if minmax:ac.update({"min":minmax[0],"max":minmax[1]})
            accessors.append(ac);return len(accessors)-1
        n=len(self.vertices);mins=[min(v[i] for v in self.vertices) for i in range(3)];maxs=[max(v[i] for v in self.vertices) for i in range(3)]
        attrs={}
        for label,a,z,typ in [("POSITION",0,3,"VEC3"),("NORMAL",3,6,"VEC3"),("TEXCOORD_0",6,8,"VEC2"),("TEXCOORD_1",8,10,"VEC2"),("COLOR_0",10,14,"VEC4")]:
            attrs[label]=put((v[i] for v in self.vertices for i in range(a,z)),"f",typ,n,minmax=(mins,maxs) if a==0 else None)
        idx=put(self.indices,"I","SCALAR",len(self.indices),5125)
        doc={"asset":{"version":"2.0","generator":"PVZ Midnight City 3D mesh compiler"},"scene":0,"scenes":[{"nodes":[0]}],
             "nodes":[{"mesh":0,"name":name}],"meshes":[{"name":name,"primitives":[{"attributes":attrs,"indices":idx}]}],
             "buffers":[{"byteLength":len(b)}],"bufferViews":views,"accessors":accessors}
        j=json.dumps(doc,separators=(",",":")).encode();j+=b" "*((-len(j))%4);b.extend(b"\0"*((-len(b))%4))
        path=OUT/(name+".glb")
        path.write_bytes(struct.pack("<4sII",b"glTF",2,12+8+len(j)+8+len(b))+struct.pack("<I4s",len(j),b"JSON")+j+struct.pack("<I4s",len(b),b"BIN\0")+b)
        print(name,n,len(self.indices)//3,path.stat().st_size,flush=True)

def dark(x=1): return (.55*x,.57*x,.62*x,1)
def slab(m,w,d,y,th=.30,c=WHITE):m.box(0,y,0,w,th,d,TRIM,c=c)
def service(m,w,d,y,seed):
    m.box(0,y+.8,0,w*.90,1.65,d*.92,VENT,seed,(.70,.74,.80))
    slab(m,w+1.2,d+1.0,y, .38,dark(.95))
    slab(m,w+1.2,d+1.0,y+1.7,.32,dark(.85))
    for x in (-w*.32,0,w*.32):m.box(x,y+.9,d*.46+.18,.34,1.4,.7,STEEL,seed)
def roof(m,w,d,y,seed):
    slab(m,w+.7,d+.7,y,.35,dark(.85))
    m.box(-w*.15,y+2.1,-d*.14,w*.40,3.7,d*.36,VENT,seed)
    m.box(-w*.15,y+4.05,-d*.14,w*.44,.30,d*.40,TRIM,seed)
    for x in (-w*.28,w*.30):
        m.cylinder(x,y+5.1,-d*.12,.14,7.0,STEEL,seed,segments=8)
        m.box(x,y+8.7,-d*.12,.24,.32,.24,BEACON,seed)
def plinth(m,w,d,y=0,seed=0):
    # The lower floors have real glass recesses, canopies, doors and columns.
    m.box(0,y+2.9,0,w+.55,5.8,d+.9,TRIM,seed,dark(.84))
    m.box(0,y+2.65,d/2+.46,w*.82,4.6,.10,GLASS,seed,(.82,.81,.77))
    for x in np.linspace(-w*.43,w*.43,7):
        m.box(float(x),y+2.9,d/2+.86,.70,5.9,.92,STONE,seed,(.80,.77,.74))
    m.box(0,y+5.6,d/2+1.50,w*.86,.40,2.0,STEEL,seed)
    m.box(0,y+5.38,d/2+2.38,w*.78,.07,.09,STRIP,seed,(1,.70,.36))
    m.box(0,y+.19,d/2+.8,w+1.0,.38,2.1,STONE,seed,dark(.82))
    for x in [-w*.31,w*.31]:
        m.box(x,y+2.45,d/2+1.03,.10,3.0,.12,STRIP,seed,(1,.73,.45))

def brutalist():
    m=Mesh();w,d,h=25,18,185
    m.tower(0,0,0,w,h,d,.65,RIBBON,.127,(.77,.74,.71))
    # deep structural bays and layered double-height service levels
    for x in [-11.4,-5.7,0,5.7,11.4]:
        m.box(x,h/2,d/2+.42,.85,h,1.6,STONE,.13,(.75,.71,.68))
        m.box(x+.48,h/2,d/2+1.22,.10,h,.10,TRIM,.13)
    for z in [-7.0,-1.8,3.6,7.0]:
        m.box(w/2+.36,h/2,z,1.1,h,.65,STONE,.17,dark(.97))
    for y in range(10,186,16):
        slab(m,w+1.5,d+1.3,y,.85,dark(.86))
        if y<180: service(m,w,d,y+.50,.31+y*.01)
    plinth(m,w,d,seed=.23)
    for x in (-11.4,11.4):
        m.box(x,18.2,d/2+1.26,.11,14.0,.08,STRIP,.3,(1,.64,.29))
    m.tower(-4,h,-2,14,19,12,1.2,INDUSTRIAL,.42,(.75,.73,.69))
    roof(m,14,12,h+19,.32);m.write("brutalist")

def glass():
    m=Mesh();w,d,h=23,19,238
    m.tower(0,0,0,w,h,d,2.2,GLASS,.55,(.76,.85,.96))
    for x in [-9,-6,-3,0,3,6,9]:
        m.box(x,h/2,d/2+.11,.11,h,.55,STEEL,.27,(.66,.74,.85))
    for z in [-7,-3.5,0,3.5,7]:
        m.box(w/2+.1,h/2,z,.50,h,.12,STEEL,.37)
    for y in range(14,238,16):slab(m,w+.9,d+.8,y,.52,dark(.87))
    for y in [40,80,112,152,192,224]:service(m,w,d,y,.38)
    plinth(m,w,d,seed=.62)
    m.tower(2,h,-1,15,20,12,1.8,GLASS,.69,(.65,.76,.9));roof(m,15,12,h+20,.5);m.write("glass")

def industrial():
    m=Mesh();w,d,h=24,21,207
    m.tower(0,0,0,w,h,d,.4,INDUSTRIAL,.78,(.65,.70,.76))
    for x in [-9,-3,3,9]:
        m.box(x,h*.5,d/2+1.35,1.85,h,2.3,TRIM,.19,(.74,.70,.68))
        m.cylinder(x+.62,h*.5,d/2+2.8,.20,h,STEEL,.8,segments=10)
        for y in range(6,h,12):m.box(x+.62,y,d/2+2.80,.56,.22,.56,STEEL,.3)
    for y in [13,38,63,88,113,138,163,188,205]:
        service(m,w,d,y,.13+y*.01)
        m.box(0,y+.2,d/2+1.65,w+1.6,.35,2.2,STEEL,.3)
        for x in [-10,-5,0,5,10]:m.beam((x,y-.95,d/2+.65),(x+1.8,y+.22,d/2+2.3),.16)
    plinth(m,w,d,seed=.21)
    for x in (-9.0,9.0):
        m.box(x,24.0,d/2+2.54,.09,20.0,.09,STRIP,.3,(.58,.78,.92))
    m.tower(3,h,1,15,17,14,1,VENT,.48,dark(1.2));roof(m,15,14,h+17,.63);m.write("industrial")

def residence():
    m=Mesh();w,d,h=27,19,89
    m.tower(0,0,0,w,h,d,1.0,RESIDENTIAL,.94,(.90,.85,.77))
    for x in [-10.8,0,10.8]:
        m.box(x,h/2,d/2+.40,.75,h,1.0,STONE,.6,(.78,.72,.65))
    for row in range(2,27):
        y=row*3.2
        for x in [-8,-2.6,2.7,8.1]:
            m.box(x,y,d/2+.64,4.8,.17,1.65,STONE,.32,dark(1.1))
            m.box(x,y+.47,d/2+1.45,4.7,.73,.10,STEEL,.29,dark(1.2))
            for j in [-1.9,-.9,.1,1.1,1.9]:
                m.box(x+j,y+.47,d/2+1.47,.07,.9,.075,TRIM,.3)
        if row%6==0: slab(m,w+.8,d+.7,y-.35,.38,dark(.92))
    plinth(m,w,d,seed=.48);roof(m,w,d,h,.49);m.write("residence")

def landmark():
    m=Mesh();w,d,h=38,30,535
    m.tower(0,0,0,w,h,d,3.1,LANDMARK,.31,(.80,.82,.84))
    for x in [-14,-7,0,7,14]:
        m.box(x,h/2,d/2+.40,.53,h,.85,STEEL,.3,(.76,.8,.86))
    # A single coherent corporate light spine, surrounded by dark frames.
    m.box(0,h/2,d/2+.65,1.25,h*.95,.35,TRIM,.7)
    m.box(0,h/2,d/2+.90,.39,h*.94,.08,STRIP,.75,(1,.83,.52))
    for y in range(24,535,31):
        slab(m,w+1,d+.9,y,.55,dark(.90))
        m.box(0,y-.25,d/2+.5,w*.85,.12,.08,STRIP,.77,(1,.78,.42))
    m.tower(0,h,-2,25,70,21,3.5,LANDMARK,.72,(.80,.84,.92))
    roof(m,25,21,h+70,.7);m.write("landmark")

def far_tower():
    m=Mesh();w,d,h=25,20,145
    m.tower(0,0,0,w,h,d,1.3,GLASS,.2,(.80,.83,.89))
    for y in range(16,145,24):slab(m,w+.45,d+.40,y,.32,dark(.90))
    m.tower(-3,h,-1,15,33,14,1.3,RIBBON,.51,(.73,.78,.85))
    roof(m,15,14,h+33,.2);m.write("far_tower")

def podium():
    m=Mesh();w,d,h=25,13,21
    m.tower(0,0,0,w,h,d,.60,INDUSTRIAL,.32,(.72,.75,.80))
    plinth(m,w,d,seed=.42)
    # Explicit screen recess and a frame on both front and right face.
    m.box(0,13.0,d/2+.28,17.0,10.0,.70,TRIM,.8,(.62,.61,.64))
    m.box(0,13.0,d/2+.70,15.9,8.95,.20,STONE,.7,dark(.55))
    m.box(0,8.30,d/2+1.15,17.4,.25,1.35,STEEL,.8)
    m.box(w/2+.25,13.0,1.3,.55,9.9,9.1,TRIM,.8)
    m.box(w/2+.59,13.0,1.3,.16,8.95,8.2,STONE,.7,dark(.55))
    for x in [-9.9,9.9]:m.box(x,13.0,d/2+.72,.56,12.4,1.0,STONE,.34)
    roof(m,w,d,h,.3);m.write("podium")

def viaduct():
    m=Mesh()
    # Local X span [-18,18], rail plane at Y=0; truss extends below it.
    for side in [-1,1]:
        z=side*2.3
        m.box(0,-.35,z,36,.66,.44,STEEL,.25)
        m.box(0,-1.95,z,36,.32,.37,STEEL,.31)
        for i in range(12):
            x=-18+i*3
            m.beam((x,-1.95,z),(x+3,-.35,z),.16,STEEL,.3)
            m.beam((x,-.35,z),(x+3,-1.95,z),.13,STEEL,.4)
            m.box(x,-1.15,z,.13,1.70,.18,STEEL,.3)
        for x in [-15,0,15]:
            m.box(x,-17.1,z,.80,30.2,.85,STONE,.2,(.62,.66,.70))
            m.box(x,-2.3,z,1.3,.5,1.45,STEEL,.5)
            m.beam((x,-3.8,z),(x+1.7,-1.9,z),.29,STEEL,.5)
        for x in [-13,-5,5,13]:
            m.box(x,-1.72,z+.16,.75,.08,.16,STRIP,.24,(1,.76,.43))
    m.box(0,-.05,0,36,.26,5.0,STONE,.3,dark(.95))
    for z in [-1.0,1.0]:m.box(0,.17,z,36,.18,.075,STEEL,.7,(.85,.90,.94))
    for i in range(48):m.box(-17.6+i*.75,.045,0,.15,.14,3.2,TRIM,.3)
    m.write("viaduct")

def train():
    m=Mesh()
    for i in range(3):
        x=(i-1)*10.9
        m.tower(x,.46,0,10.6,2.75,2.8,.42,STEEL,.3,(.60,.65,.70))
        m.box(x,1.95,1.43,9.6,1.12,.05,RIBBON,.72,(.9,.88,.79))
        m.box(x,2.87,0,10.0,.16,2.55,TRIM,.3,(.67,.72,.79))
        for z in [-1.48,1.48]:
            m.box(x,1.12,z,10.1,.11,.05,STRIP,.41,(.45,.72,.82))
            for j in [-3.8,-1.3,1.3,3.8]:
                m.box(x+j,1.60,z,.09,2.07,.08,STEEL,.3)
        for j in [-3.6,3.6]:
            m.box(x+j,.40,0,1.4,.50,2.2,TRIM,.3)
    m.write("train")

def near_structure():
    m=Mesh()
    # Roofline of a service structure on the near edge, not a flat railing.
    m.tower(0,-2,0,9.0,3.8,6.4,.50,VENT,.71,(.71,.75,.81))
    m.box(0,1.9,0,9.6,.35,7.1,STONE,.2,dark(1.1))
    m.box(0,2.11,-3.1,9.1,.20,.18,STEEL,.4)
    for x in [-3.6,-1.2,1.2,3.6]:
        m.box(x,2.17,-3.04,.70,.07,.09,STRIP,.1,(1,.76,.43))
    m.box(2.1,2.70,0,2.0,1.1,2.6,VENT,.3)
    m.write("near_structure")

def street_fixture():
    m=Mesh()
    m.box(0,.12,0,.65,.24,.65,STONE,.23)
    m.cylinder(0,2.15,0,.11,4.2,STEEL,.3,segments=12)
    m.cylinder(0,.43,0,.18,.66,TRIM,.3,segments=12)
    m.beam((0,4.12,0),(0.55,4.45,1.10),.12,STEEL,.4)
    m.box(.55,4.43,1.08,.66,.20,.49,STEEL,.3)
    m.box(.55,4.31,1.08,.55,.045,.38,STRIP,.5,(1,.86,.61))
    m.box(0,1.48,.13,.27,.57,.17,TRIM,.3)
    m.write("street_fixture")

def street_edge():
    m=Mesh()
    # Real raised curb and a low expressway barrier, continuous per 24m.
    m.box(0,-.23,0,24,.46,2.3,STONE,.2,(.65,.65,.67))
    m.box(0,.16,-.73,24,.32,.34,STONE,.3,(.76,.73,.70))
    # Segmented galvanized rail with a separate lower steel rib,
    # concrete joins, post foot plates and visible bolted joints.
    m.box(0,.425,-.73,24,.125,.20,STEEL,.2,(.38,.42,.45))
    m.box(0,.255,-.57,24,.072,.065,STEEL,.31,(.27,.31,.33))
    for x in np.arange(-11.7,12,1.8):
        x=float(x)
        m.box(x,.34,-.73,.16,.52,.19,STEEL,.2,(.37,.39,.41))
        m.box(x,.09,-.65,.29,.09,.42,STEEL,.3,(.33,.36,.38))
        m.box(x,.39,-.60,.24,.11,.04,STEEL,.4,(.50,.52,.53))
        for dx in (-.085,.085):
            m.box(x+dx,.39,-.573,.042,.042,.022,STEEL,.3,(.56,.57,.58))
        m.box(x,.04,.90,.37,.12,.08,TRIM,.3)
    for x in (-8.,0.,8.):
        m.box(x,.16,-.55,.035,.29,.032,TRIM,.25,(.27,.28,.29))
        m.box(x+.40,.32,-.53,.23,.075,.045,STRIP,.4,(.88,.61,.22))
    for x in (-11.6,11.6):
        m.box(x,.42,-.59,.26,.105,.035,STEEL,.4,(.45,.47,.48))
    m.write("street_edge")

def bake_materials():
    from PIL import Image
    # Surface-relief bake: physical recessed glazing, raised mullions, weathered
    # concrete, glass aperture/roughness/metal/occlusion separated.
    # 5 tiles, gutters around each tile for stable mip sampling.
    N=256;G=8;P=N+2*G;K=5
    Y,X=np.mgrid[0:N,0:N].astype(np.float32);u=(X+.5)/N;v=(Y+.5)/N
    rng=np.random.default_rng(721038)
    def noise():
        base=rng.random((32,32),dtype=np.float32)
        return np.asarray(Image.fromarray((base*255).astype(np.uint8)).resize((N,N),Image.Resampling.BICUBIC),dtype=np.float32)/255
    albedo=np.zeros((P,K*P,3),np.uint8);normal=np.zeros((P,K*P,3),np.uint8);mask=np.zeros((P,K*P,4),np.uint8)
    for k in range(K):
        # Varied structural styles and aperture proportions in one actual metre-based bay.
        bounds=[(.06,.12,.94,.83),(.05,.37,.95,.69),(.18,.12,.82,.79),(.13,.21,.87,.76),(.045,.11,.955,.87)][k]
        l,t,r,b=bounds
        edge=np.minimum.reduce([u-l,r-u,v-t,b-v])
        ap=np.clip(edge*N*.4+.5,0,1)
        bevel=np.clip(edge*32+1,0,1)
        frame=(1-np.clip(abs(edge)*25,0,1))
        # The glazing is recessed behind the frame; material normals derive
        # from the height field rather than a painted highlight.
        n0=noise();n1=noise();fine=rng.random((N,N),dtype=np.float32)
        hgt=(.07*n0+.018*fine)*(1-ap)+.20*frame-.36*bevel
        hgt+=.06*(1-ap)*np.sin(u*math.pi*2)*np.sin(v*math.pi*2)
        gy,gx=np.gradient(hgt)
        nn=np.stack([-gx*13,-gy*13,np.ones_like(gx)],axis=-1)
        nn/=np.maximum(np.linalg.norm(nn,axis=-1,keepdims=True),1e-6)
        wall=np.array([.35,.36,.38] if k in [0,4] else [.40,.39,.38] if k==1 else [.31,.33,.35] if k==2 else [.45,.43,.39])
        wall=wall[None,None,:]*(.62+.42*n0[:,:,None]+.14*fine[:,:,None])
        glass=np.array([.068,.086,.109])[None,None,:]*(.72+.34*n1[:,:,None])
        mull=(np.abs(u-.5)<.010).astype(np.float32)*ap if k in [0,4] else np.zeros_like(ap)
        ap=ap*(1-mull)
        aa=wall*(1-ap[:,:,None])+glass*ap[:,:,None]+frame[:,:,None]*.052
        # Aperture visibility / AO / roughness / metal are independent.
        ao=np.clip(.77+.22*n0-.35*frame-.14*ap,.18,1)
        rough=(.82-.22*n1)*(1-ap)+(.16+.17*n1)*ap
        metal=np.where(ap>.5,.12,.22 if k in [0,2,4] else .05)
        def tile(dst,img):
            dst[:,k*P:(k+1)*P]=np.pad(img,((G,G),(G,G),(0,0)),mode="wrap")
        tile(albedo,np.clip(aa*255,0,255).astype(np.uint8))
        tile(normal,np.clip((nn*.5+.5)*255,0,255).astype(np.uint8))
        tile(mask,np.clip(np.stack([rough,metal,ao,ap],axis=-1)*255,0,255).astype(np.uint8))
    Image.fromarray(albedo).save(OUT/"facade_albedo.webp",lossless=True)
    Image.fromarray(normal).save(OUT/"facade_normal.webp",lossless=True)
    Image.fromarray(mask).save(OUT/"facade_mask.png")
    # Seamless physically interpreted microstructure field for metal, asphalt,
    # dust, glazing variations and soil. No illumination is baked into it.
    n0=noise();n1=noise();fine=rng.random((N,N),dtype=np.float32)
    micro=np.stack([n0*.65+fine*.35,n1*.75+fine*.25,fine],axis=-1)
    Image.fromarray((micro*255).astype(np.uint8)).save(OUT/"micro_surface.webp",lossless=True)
    print("material atlas",albedo.shape,flush=True)

if __name__=="__main__":
    for fn in (brutalist,glass,industrial,residence,landmark,far_tower,podium,viaduct,train,near_structure,street_fixture,street_edge,bake_materials):fn()
