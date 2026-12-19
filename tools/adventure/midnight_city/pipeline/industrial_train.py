"""Close-range metro vehicle assets. Real cab, articulated cars and independent bogies.
Units metres, +X cab end, Y=0 rail crown. Material semantics shared by industrial surfaces.
"""
import math
import numpy as np
from build_world3d_geometry import Mesh
import industrial_geometry as Geo
PAINT,BRUSH,COAT,CONCRETE,RUBBER,POLY,HEAD,TAIL,INTERIOR=range(96,105)
GLASS=92; EM=7
SHELL=(.52,.57,.61,1); DARK=(.105,.135,.165,1); STEEL=(.44,.49,.53,1)
BLACK=(.066,.078,.095,1); CYAN=(.12,.69,.90,1); WARM=(.78,.84,.91,1)
NAVY=(.105,.16,.225,1); GLAZING=(.17,.26,.31,1)

def box(m,x,y,z,w,h,d,k,c):
    if k in (PAINT,COAT,POLY) and min(w,h,d)>.18 and max(w,h,d)>.42:
        Geo.rounded_box(m,x,y,z,w,h,d,k,c,r=min(.065,min(w,h,d)*.20),steps=2)
    else:m.box(x,y,z,w,h,d,k,.27,c)
def face(m,ps,k,c,uv=None):
    p=np.asarray(ps,float);n=np.cross(p[1]-p[0],p[2]-p[0]);v=np.linalg.norm(n)
    # Cab, sill and roof surfaces have an unambiguous exterior direction.
    # Ellipsoids already supply outward normals, so this correction is only
    # used on the train shell or glazing, not people or wheel geometry.
    ctr=p.mean(0)
    if k in (PAINT,COAT,GLASS) and (abs(ctr[2])>1.00 or ctr[1]>2.8 or ctr[0]>2.48):
        aim=np.array([1.,0.,0.]) if ctr[0]>2.89 and abs(n[0])>abs(n[2]) else np.array([0.,1.,0.]) if ctr[1]>2.80 and abs(n[1])>abs(n[2]) else np.array([0.,0.,np.sign(ctr[2])])
        if np.dot(n,aim)<0:p=p[::-1];n=-n
    if v<1e-8:return
    m.face(p,n/v,uv or [(float(q[0]),float(q[1]+q[2]*.3)) for q in p],k,.27,c)
def cyl(m,x,y,z,r,w,k,c,segments=32):
    Geo.tube(m,(x,y,z-w*.5),(x,y,z+w*.5),r,k,c,segments=segments)

def _profile(keys,values,t):
    # Piecewise cubic monotone Hermite interpolation. The cab contour has
    # continuous first derivatives, but cannot overshoot its swept envelope.
    i=int(np.clip(np.searchsorted(keys,t,side="right")-1,0,len(keys)-2))
    h=keys[i+1]-keys[i];q=np.clip((t-keys[i])/h,0,1)
    slopes=np.diff(values)/np.diff(keys)
    tangent=np.r_[slopes[0],np.zeros(len(keys)-2),slopes[-1]]
    for j in range(1,len(keys)-1):
        a,b=slopes[j-1:j+1]
        tangent[j]=2*a*b/(a+b) if a*b>0 else 0.
    return float((2*q**3-3*q*q+1)*values[i]+(q**3-2*q*q+q)*h*tangent[i]+
        (-2*q**3+3*q*q)*values[i+1]+(q**3-q*q)*h*tangent[i+1])

def cab_shell(m,g,x0,x1):
    # Native 3-D curvature, smooth roof/shoulders, panoramic curved glass.
    # All patches use matching boundary samples; +X is the outward cab.
    keys=np.array([.70,.83,1.08,1.37,2.49])
    depths=np.array([.65,.80,.87,.82,.60]); widths=np.array([1.22,1.33,1.36,1.36,1.33])
    angles=np.linspace(-math.pi*.5,math.pi*.5,41)
    def outer(y,a,offset=0.):
        dx=_profile(keys,depths,y);w=_profile(keys,widths,y)
        return np.array([x1+(dx+offset)*math.cos(a),y,(w+offset)*math.sin(a)])
    def normal(p,y,a):return np.array([math.cos(a),0,math.sin(a)])
    def patch(target,ys,aa,k,c,offset=0.):
        Geo.surface(target,lambda y,a:outer(y,a,offset),ys,aa,k,c,aim=normal,
            uv_fn=lambda y,a,p:(1.2*a,y))
    # Curved lower crash shell and continuous window-belt trim.
    patch(m,np.linspace(.70,1.23,10),angles,PAINT,SHELL)
    patch(m,np.linspace(1.23,1.43,6),angles,COAT,NAVY)
    patch(m,np.linspace(2.42,2.49,4),angles,COAT,NAVY)
    side_angle=math.radians(75.0)
    patch(m,np.linspace(1.43,2.42,12),np.linspace(-math.pi*.5,-side_angle,5),COAT,NAVY)
    patch(m,np.linspace(1.43,2.42,12),np.linspace(side_angle,math.pi*.5,5),COAT,NAVY)
    patch(g,np.linspace(1.43,2.42,12),np.linspace(-side_angle,side_angle,35),GLASS,GLAZING,.006)
    # Black weather seals at the two glass borders. Thin and curved, not
    # an oversized opaque slab blocking the view into the cab.
    for a in (-side_angle,side_angle):
        patch(m,np.linspace(1.43,2.42,12),np.linspace(a-.014,a+.014,3),RUBBER,BLACK,.010)
    for y in (1.43,2.42):
        patch(m,np.linspace(y-.012,y+.012,3),np.linspace(-side_angle,side_angle,35),RUBBER,BLACK,.009)
    # Longitudinal roof and nose transition share precisely one curved edge.
    def body_roof(x,a):
        return np.array([x,2.69+.41*math.cos(a),1.33*math.sin(a)])
    def roof_normal(p,t,a):return np.array([.24,math.cos(a),math.sin(a)*.45])
    Geo.surface(m,body_roof,np.linspace(x0,x1,8),angles,PAINT,SHELL,
        aim=lambda p,t,a:np.array([0,math.cos(a),math.sin(a)]))
    def bonnet(t,a):
        A=body_roof(x1,a);B=outer(2.49,a)
        p=A*(1-t)+B*t
        p[1]+=.075*math.sin(math.pi*t)*math.cos(a)
        return p
    Geo.surface(m,bonnet,np.linspace(0,1,15),angles,PAINT,SHELL,aim=roof_normal)
    # Closed lower nose cap, matching the lower car body floor.
    ring=[outer(.70,a) for a in angles]
    face(m,ring[::-1],COAT,DARK)
    # Recessed wraparound headlights, each surface matches actual cab arc.
    for sg in (-1,1):
        aa=np.linspace(.37,.88,16)*sg;aa=np.sort(aa)
        patch(m,np.linspace(1.015,1.19,6),aa,COAT,BLACK,.014)
        patch(m,np.linspace(1.065,1.145,4),np.sort(np.linspace(.41,.81,14)*sg),HEAD,(.90,.91,.86,1),.018)
        patch(m,np.linspace(.913,.978,4),np.sort(np.linspace(.51,.79,11)*sg),TAIL,(1.,.105,.075,1),.014)
    # Flush logo line and a lower, darker impact skirt.
    patch(m,np.linspace(.787,.822,3),np.linspace(-1.37,1.37,35),BRUSH,(.32,.38,.42,1),.006)
    Geo.rounded_box(m,2.93,.68,0,.43,.24,1.65,RUBBER,BLACK,r=.10,steps=4)
    Geo.rounded_box(m,3.13,.72,0,.12,.15,.58,BRUSH,STEEL,r=.035,steps=3)

def equipment(m):
    # Aerodynamic HVAC and transformer housings. Large cast surfaces
    # have rounded edges; circular fan grilles reveal their mechanical role.
    for x,w in ((-1.74,1.85),(.52,1.77)):
        Geo.rounded_box(m,x,3.175,0,w,.16,1.62,COAT,(.28,.32,.35,1),r=.075,steps=3)
        Geo.rounded_box(m,x,3.29,0,w-.07,.23,1.54,PAINT,(.46,.49,.51,1),r=.105,steps=4)
        for dx in (-.43,.43):
            xx=x+dx
            Geo.tube(m,(xx,3.405,0),(xx,3.424,0),.395,BRUSH,(.30,.34,.37,1),40)
            Geo.tube(m,(xx,3.425,0),(xx,3.438,0),.344,COAT,BLACK,40)
            # Two-layer actual grille: narrow bars and central fan hub.
            for j in range(-6,7):
                z=j*.046;span=math.sqrt(max(.0,.327**2-z*z))
                box(m,xx,3.450,z,span*2,.020,.018,BRUSH,(.29,.33,.36,1))
            Geo.tube(m,(xx,3.443,0),(xx,3.471,0),.080,COAT,(.19,.22,.24,1),24)
        # Edge louvers and capped equipment lid seam.
        for sg in (-1,1):
            for j in range(13):
                xx=x-w*.35+j*w*.70/12
                box(m,xx,3.27,sg*.762,.045,.070,.017,RUBBER,BLACK)
            box(m,x,3.36,sg*.69,w-.26,.024,.048,BRUSH,STEEL)
    Geo.rounded_box(m,-2.80,3.14,0,.46,.12,1.23,COAT,(.30,.34,.37,1),r=.04,steps=3)
    Geo.rounded_box(m,1.84,3.15,0,.52,.14,1.28,PAINT,(.40,.44,.46,1),r=.05,steps=3)
    for sg in (-1,1):
        Geo.tube(m,(-2.84,3.01,sg*.89),(1.90,3.01,sg*.89),.023,BRUSH,STEEL,16)
        for x in (-2.75,-1.0,.4,1.76):
            box(m,x,3.015,sg*.89,.07,.08,.06,COAT,DARK)

def ellipsoid(m,p,r,k,c,nu=16,nv=9):
    p=np.asarray(p);r=np.asarray(r)
    for j in range(1,nv-1):
        a=-math.pi/2+math.pi*j/nv;b=-math.pi/2+math.pi*(j+1)/nv
        for i in range(nu):
            u=i*math.tau/nu;v=(i+1)*math.tau/nu
            def pt(t,q):return p+r*np.array([math.cos(t)*math.cos(q),math.sin(t),math.cos(t)*math.sin(q)])
            pts=[pt(a,u),pt(b,u),pt(b,v),pt(a,v)]
            n=np.cross(pts[1]-pts[0],pts[2]-pts[0])
            if np.dot(n,np.mean(pts,axis=0)-p)<0:pts.reverse()
            face(m,pts,k,c)
    for j,sg in ((1,-1),(nv-1,1)):
        a=-math.pi/2+math.pi*j/nv
        tip=p+r*np.array([0,sg,0])
        for i in range(nu):
            def pt(q):return p+r*np.array([math.cos(a)*math.cos(q),math.sin(a),math.cos(a)*math.sin(q)])
            pts=[tip,pt(i*math.tau/nu),pt((i+1)*math.tau/nu)]
            n=np.cross(pts[1]-pts[0],pts[2]-pts[0])
            if np.dot(n,np.mean(pts,axis=0)-p)<0:pts.reverse()
            face(m,pts,k,c)
def person(m,x,y,z,seed,seated=False):
    c=[(.15,.21,.28,1),(.37,.28,.30,1),(.24,.32,.37,1),(.27,.25,.39,1)][seed%4]
    skin=[(.56,.43,.35,1),(.37,.28,.25,1),(.69,.54,.45,1)][seed%3]
    h=.52 if seated else .72
    ellipsoid(m,(x,y+h*.50,z),(.19,h*.53,.14),POLY,c)
    ellipsoid(m,(x,y+h+.15,z),(.108,.145,.11),POLY,skin)
    ellipsoid(m,(x-.015,y+h+.22,z),(.112,.085,.115),POLY,BLACK)
    for sx in (-1,1):
        m.beam((x+sx*.15,y+h*.77,z),(x+sx*.23,y+h*.23,z+.025),.095,POLY,.27,c,.11)
        if not seated:
            m.beam((x+sx*.085,y+.09,z),(x+sx*.095,y-.67,z),.13,POLY,.27,NAVY,.14)
            box(m,x+sx*.095,y-.66,z+.065,.15,.12,.26,RUBBER,BLACK)
def lettering(m,title,x,y,z,w,h,side):
    # Small three-dimensional destination pixels, visible on near cab side.
    from PIL import Image, ImageDraw, ImageFont
    im=Image.new('L',(128,24));d=ImageDraw.Draw(im)
    f=ImageFont.truetype('C:/Windows/Fonts/bahnschrift.ttf',20)
    while d.textlength(title,font=f)>122:f=ImageFont.truetype('C:/Windows/Fonts/bahnschrift.ttf',f.size-1)
    d.text((64,12),title,fill=255,font=f,anchor='mm')
    a=np.asarray(im)>125; runs={}
    rects=[]
    for i,row in enumerate(a):
        e=np.flatnonzero(np.diff(np.r_[False,row,False]));pairs=set(zip(e[::2],e[1::2]))
        for k,(start,end) in list(runs.items()):
            if k not in pairs:rects.append((*k,start,end));del runs[k]
        for k in pairs:runs[k]=(runs[k][0],i+1) if k in runs else (i,i+1)
    rects.extend((*k,start,end) for k,(start,end) in runs.items())
    for l,r,a,b in rects:
        box(m,x+side*((l+r)/256-.5)*w,y+(.5-(a+b)/48)*h,z,(r-l)*w/128,(b-a)*h/24,.009,INTERIOR,WARM)

def build():
    m=Mesh();g=Mesh();bogie=Mesh();joint=Mesh()
    # Main shell with real rounded shoulders and sills. Side window apertures
    # are cut by construction: no opaque slab behind the entire glazing.
    x0=-3.18; x1=2.42
    low=[(.68,-1.22),(.78,-1.34),(1.15,-1.36),(1.18,1.36),(.78,1.34),(.68,1.22)]
    # Split lower belt from the floor so broad top surfaces are not duplicated.
    box(m,-.36,.68,0,5.64,.22,2.46,COAT,DARK)
    for sg in (-1,1):
        face(m,[(x0,.70,sg*1.22),(x1,.70,sg*1.22),(x1,.83,sg*1.35),(x0,.83,sg*1.35)],PAINT,SHELL)
        box(m,-.38,.965,sg*1.315,5.62,.30,.095,PAINT,SHELL)
        box(m,-.38,1.17,sg*1.348,5.62,.11,.06,PAINT,NAVY)
        box(m,-.38,.862,sg*1.362,5.55,.023,.018,BRUSH,STEEL)
        box(m,-.38,1.22,sg*1.382,5.58,.022,.018,EM,(.18,.58,.73,1))
        box(m,-.38,2.62,sg*1.319,5.62,.26,.10,PAINT,SHELL)
        # Glazing apertures and paired sliding doors.
        for l,r in ((-3.18,-2.94),(-1.99,-1.81),(-.30,-.12),(.98,1.15),(2.20,2.42)):
            box(m,(l+r)*.5,1.91,sg*1.31,r-l,1.34,.13,COAT,(.25,.28,.31,1))
        for l,r in ((-2.94,-1.99),(-.12,.98),(1.15,2.20)):
            z=sg*1.343
            ps=[(l+.035,1.315,z),(r-.035,1.315,z),(r-.035,2.48,z),(l+.035,2.48,z)]
            if sg<0:ps.reverse()
            face(g,ps,GLASS,GLAZING)
            for y in (1.30,2.49):box(m,(l+r)*.5,y,sg*1.355,r-l,.055,.07,RUBBER,BLACK)
            for x in (l+.018,r-.018):box(m,x,1.90,sg*1.355,.04,1.18,.07,RUBBER,BLACK)
        # Door occupies its own opening, recessed glass and rubber gaskets.
        for cx in (-1.43,-.67):
            box(m,cx,1.055,sg*1.36,.735,.42,.075,PAINT,NAVY)
            box(m,cx,2.38,sg*1.36,.735,.26,.075,PAINT,SHELL)
            for dx in (-.33,.33):box(m,cx+dx,1.77,sg*1.36,.075,.95,.035,POLY,DARK)
            z=sg*1.385;ps=[(cx-.29,1.32,z),(cx+.29,1.32,z),(cx+.29,2.19,z),(cx-.29,2.19,z)]
            if sg<0:ps.reverse()
            face(g,ps,GLASS,GLAZING)
            for dx in (-.36,.36):box(m,cx+dx,1.77,sg*1.395,.035,1.39,.05,RUBBER,BLACK)
            box(m,cx,1.205,sg*1.408,.53,.035,.045,BRUSH,STEEL)
        box(m,-1.045,2.58,sg*1.385,1.55,.075,.045,INTERIOR,WARM)
        # Side destination display and low fleet number on real housings.
        box(m,1.65,2.66,sg*1.383,1.04,.19,.045,COAT,BLACK)
        lettering(m,'MIDNIGHT / 07',1.65,2.66,sg*1.413,.92,.105,sg)
        box(m,1.58,.99,sg*1.385,.9,.11,.015,PAINT,(.20,.41,.58,1))
        # Interior floor and floor-height door thresholds.
        if sg<0:box(m,-.38,.795,0,5.64,.075,2.42,CONCRETE,(.25,.30,.34,1))
        for dx in (-2.44,.38,1.48):
            box(m,dx,1.03,sg*.91,.72,.16,.54,POLY,(.17,.29,.42,1))
            box(m,dx,1.25,sg*1.13,.72,.52,.13,POLY,(.20,.34,.48,1))
            if (int(dx*10)+int(sg>0))%3!=0:person(m,dx,1.12,sg*.78,int(abs(dx)*19),True)
        for dx in (-2.73,-.23,1.92):
            m.beam((dx,.86,sg*.48),(dx,2.64,sg*.48),.045,BRUSH,.27,STEEL)
        box(m,-.38,2.65,sg*.69,5.35,.055,.09,INTERIOR,WARM)
    cab_shell(m,g,x0,x1)
    box(m,-.38,2.72,0,5.56,.10,2.38,POLY,(.37,.40,.43,1))
    # Dashboard follows the curved windshield rather than a glowing slab.
    Geo.rounded_box(m,2.35,1.12,0,.68,.26,1.41,POLY,DARK,r=.09,steps=3)
    Geo.rounded_box(m,2.03,1.39,0,.36,.68,.52,POLY,NAVY,r=.12,steps=3)
    Geo.rounded_box(m,2.63,1.39,0,.50,.17,1.55,COAT,BLACK,r=.065,steps=3)
    for z in (-.37,.03,.34):
        box(m,2.57,1.485,z,.16,.016,.17,INTERIOR,(.11,.32,.42,1))
    Geo.tube(m,(2.53,1.25,0),(2.53,1.43,0),.045,BRUSH,STEEL,20)
    # Rear bulkhead and protected inter-car passage.
    box(m,-3.18,1.73,0,.12,2.05,2.34,COAT,DARK)
    box(m,-3.24,1.72,0,.12,1.96,1.58,RUBBER,BLACK)
    equipment(m)
    # Undercarriage batteries and traction inverter.
    for x in (-.94,.52):
        box(m,x,.43,0,1.17,.30,1.74,COAT,DARK)
        for sg in (-1,1):
            for i in range(6):box(m,x-.47+i*.19,.43,sg*.88,.08,.20,.06,BRUSH,STEEL)
    # Independent two-wheel bogie: axle plane follows the rail centre.
    box(bogie,0,.42,0,1.16,.22,1.54,COAT,DARK)
    for sg in (-1,1):
        cyl(bogie,0,.32,sg*.77,.32,.17,COAT,BLACK)
        cyl(bogie,0,.325,sg*.77,.325,.18,BRUSH,(.31,.35,.39,1))
        cyl(bogie,0,.32,sg*.86,.18,.055,COAT,DARK)
        cyl(bogie,0,.32,sg*.90,.085,.035,BRUSH,STEEL)
        box(bogie,0,.61,sg*.57,.62,.16,.44,RUBBER,BLACK)
        for dx in (-.40,.40):box(bogie,dx,.52,sg*.47,.16,.29,.18,BRUSH,STEEL)
    box(bogie,0,.32,0,.12,.12,1.43,BRUSH,STEEL)
    # Accordion coupling is length-scaled between two measured car ends.
    for x in np.linspace(-.50,.50,9):
        box(joint,x,1.77,0,.057,1.87,1.59,RUBBER,(.12,.14,.17,1))
        box(joint,x,1.77,0,.022,1.91,1.63,COAT,DARK)
    box(joint,0,.61,0,1.,.19,.65,BRUSH,STEEL)
    m.write('metro_precinct_train_body');g.write('metro_precinct_train_glass')
    bogie.write('metro_precinct_train_bogie');joint.write('metro_precinct_train_joint')

if __name__=='__main__':build()
