from pathlib import Path
import math
from build_world3d_geometry import Mesh
# Metric lightweight motorbike, independent of the planting platform.
# The wheel metadata is exactly the existing vehicle shader's contract.
m=Mesh()
def append(shape,col,rough,metal,em=0.):
    ids=[m.vertex(v[:3],v[3:6],(em,0.),(rough,metal),(*col,1.)) for v in shape.vertices]
    m.indices.extend(ids[i] for i in shape.indices)
def box(x,y,z,w,h,d,col,rough=.4,metal=.5,em=0.):
    q=Mesh();q.box(x,y,z,w,h,d);append(q,col,rough,metal,em)
def beam(a,b,w,col,rough=.35,metal=.7,dep=None):
    q=Mesh();q.beam(a,b,w,depth=dep);append(q,col,rough,metal)
def ellipsoid(cx,cy,cz,rx,ry,rz,col,rough,metal,em=0.):
    # Smooth shell normals; modest polygon count at actual on-screen scale.
    def sample(phi,theta):
        unit=(math.cos(phi)*math.cos(theta),math.sin(phi),math.cos(phi)*math.sin(theta))
        p=(cx+rx*unit[0],cy+ry*unit[1],cz+rz*unit[2])
        v=(unit[0]/rx,unit[1]/ry,unit[2]/rz);l=math.sqrt(sum(x*x for x in v))
        return p,tuple(x/l for x in v)
    for j in range(8):
        a=-math.pi/2+j*math.pi/8;b=a+math.pi/8
        for i in range(16):
            t=i*math.tau/16;u=t+math.tau/16
            ps=[sample(a,t),sample(a,u),sample(b,u),sample(b,t)]
            ids=[m.vertex(p,n,(em,0),(rough,metal),(*col,1.)) for p,n in ps]
            m.indices.extend((ids[0],ids[2],ids[1],ids[0],ids[3],ids[2]))
def wheel(x,r=.30):
    y=r; R=r-.055
    # Tire torus: axle is Z, tire contact is at y=0.
    def t(a,b):
        p=(x+(R+.055*math.cos(b))*math.cos(a),y+(R+.055*math.cos(b))*math.sin(a),.079*math.sin(b))
        n=(math.cos(b)*math.cos(a),math.cos(b)*math.sin(a),math.sin(b))
        return m.vertex(p,n,(-1000+x,y),(.87,.02),(.045,.048,.055,r))
    for i in range(24):
        a=i*math.tau/24;aa=a+math.tau/24
        for j in range(8):
            b=j*math.tau/8;bb=b+math.tau/8
            p=[t(a,b),t(aa,b),t(aa,bb),t(a,bb)]
            m.indices.extend((p[0],p[1],p[2],p[0],p[2],p[3]))
    for side in (-1,1):
        z=side*.06
        for k in range(6):
            a=k*math.tau/6
            q=Mesh();q.beam((x,y,z),(x+.19*math.cos(a),y+.19*math.sin(a),z),.023,depth=.025)
            ids=[m.vertex(v[:3],v[3:6],(-1000+x,y),(.27,.8),(.48,.51,.55,r)) for v in q.vertices]
            m.indices.extend(ids[i] for i in q.indices)
    ellipsoid(x,y,0,.075,.075,.09,(.34,.38,.40),.28,.80)
wheel(-.74);wheel(.72)
# Nose points -X, like sedan. Sculpted electric body/fairing, fork, fenders.
for side in (-1,1):
    beam((-.76,.31,side*.13),(-.43,.83,side*.13),.05,(.58,.64,.68))
    beam((.72,.31,side*.12),(.29,.62,side*.15),.065,(.23,.27,.31))
    beam((-.42,.80,side*.17),(.38,.53,side*.15),.085,(.15,.19,.22))
ellipsoid(-.17,.66,0,.51,.21,.20,(.13,.26,.37),.26,.6)
ellipsoid(-.50,.79,0,.27,.28,.22,(.18,.35,.46),.24,.6)
ellipsoid(.46,.74,0,.31,.10,.17,(.07,.09,.12),.64,.05)
ellipsoid(-.72,.48,0,.32,.045,.12,(.16,.31,.42),.27,.65)
ellipsoid(.72,.48,0,.30,.045,.12,(.11,.19,.25),.35,.55)
box(-.75,.87,0,.09,.11,.22,(.79,.91,1),.16,.03,3.2)
box(.77,.69,0,.065,.065,.19,(1.,.13,.035),.2,.08,3.0)
beam((-.44,.87,0),(-.46,1.02,0),.05,(.47,.52,.55))
beam((-.46,1.02,-.30),(-.46,1.02,.30),.035,(.27,.29,.33))
# Rider silhouette, actual geometry with dark clothing and helmet visor.
ellipsoid(.12,.90,0,.19,.18,.16,(.09,.11,.13),.65,.02)
ellipsoid(-.05,1.17,0,.21,.28,.18,(.12,.18,.23),.64,.04)
ellipsoid(-.24,1.47,0,.14,.15,.135,(.28,.34,.38),.26,.36)
ellipsoid(-.32,1.48,0,.085,.082,.119,(.045,.07,.095),.12,.06)
for side in (-1,1):
    beam((-.08,1.28,side*.16),(-.29,1.13,side*.24),.08,(.12,.16,.20),.6,.02)
    beam((-.29,1.13,side*.24),(-.46,1.02,side*.27),.062,(.09,.12,.15),.62,.04)
    beam((.20,.89,side*.11),(.40,.65,side*.21),.12,(.11,.13,.16),.7,.02)
    beam((.40,.65,side*.21),(.06,.49,side*.20),.085,(.10,.12,.16),.65,.04)
    box(.00,.46,side*.20,.23,.09,.09,(.05,.07,.08),.77,.06)
m.write("metro_motorbike")
