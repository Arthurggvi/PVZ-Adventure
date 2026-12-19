"""Cinematic Midnight City: geometry, aperture-relief/radiance-transfer bake,
and deterministic city layout with occlusion-aware six-direction irradiance.

Meters, Y up, +Z toward the camera. No full-image city painting or runtime
random layout. Static probes are an offline area-light transport approximation;
dynamic sources (traffic, searchlight, news) remain independent at runtime.
"""
from pathlib import Path
import math, random, json, struct
import numpy as np
from PIL import Image, ImageFilter
from build_world3d_geometry import Mesh, OUT, STONE, GLASS, RIBBON, INDUSTRIAL, RESIDENTIAL, LANDMARK, TRIM, STRIP, BEACON, STEEL, VENT, WHITE

ROOT=Path(__file__).resolve().parents[4]
CITY_Y=-18.15
PERIOD=1200.0
RAIL_Y=28.0
RAIL_Z=-315.0
ROAD_FAR=-63.2
ROAD_NEAR=-43.8
ROAD_Y=0.0
COLORS=[(1.0,.48,.15),(.18,.95,.58),(1.0,.31,.19),(.24,.49,1.0)]
NAMES=["cine_monolith","cine_arcology","cine_hotel","cine_crown","cine_mid_a","cine_mid_b","cine_galleria","cine_distant","cine_overpass_pier"]
# Size used by offline transport; the source models themselves define the geometry.
BOUNDS={
 "cine_monolith":(44,220,31),"cine_arcology":(47,252,34),"cine_hotel":(39,188,29),
 "cine_crown":(64,468,50),"cine_mid_a":(35,275,33),"cine_mid_b":(49,330,32),
 "cine_galleria":(42,123,32),"cine_distant":(30,250,25),
}

def rgba(c,a=1):return (*c[:3],a)
def scale(c,k):return tuple(v*k for v in c[:3])
def ring(m,w,d,y,h,c,kind=TRIM,seed=.0):
    # Real protruding structural belt, with independently shaded surfaces.
    m.box(0,y+h*.5,0,w,h,d,kind,seed,rgba(c))
def vertical_detail(m,x,z,height,base=0,seed=.1):
    m.box(x,base+height*.5,z,.38,height,.74,STEEL,seed,(.56,.62,.67,1))
    m.box(x+.36,base+height*.5,z+.48,.11,height,.11,TRIM,seed,(.69,.72,.74,1))
    for y in np.arange(base+4,base+height-1,9):
        m.box(x,float(y),z+.46,.82,.17,.42,TRIM,seed,(.45,.48,.52,1))

def crown_plant(m,w,d,y,seed):
    ring(m,w+1,d+1,y,.55,(.52,.53,.56),TRIM,seed)
    m.box(-w*.18,y+3.0,-d*.14,w*.35,5.0,d*.42,VENT,seed,(.55,.58,.60,1))
    for x in (-w*.29,w*.28):
        m.cylinder(x,y+6.7,-d*.12,.16,8.2,STEEL,seed,segments=10)
        m.box(x,y+10.9,-d*.12,.36,.30,.36,BEACON,seed)
    for x in (-w*.31,w*.31):
        m.box(x,y+1.1,d*.32,2.1,.65,2.2,VENT,seed,(.62,.63,.64,1))

def face_local(m,origin,U,N,x0,y0,x1,y1,depth,kind,seed,c,uv=None):
    # U is the facade's horizontal tangent, N the outward normal.
    def p(x,y):return (origin[0]+U[0]*x+N[0]*depth, y, origin[2]+U[2]*x+N[2]*depth)
    m.face([p(x0,y0),p(x1,y0),p(x1,y1),p(x0,y1)],N,uv or [(x0,y0),(x1,y0),(x1,y1),(x0,y1)],kind,seed,c)

def facade(m,w,d,y0,h,cols,rows,style,seed,body):
    """Real front/side wall panels with a recessed glazing plane and 3D jambs.
    A shared seed drives the window and its adjacent, precomputed light-transfer
    coefficient. Near surfaces actually occlude their interior glass."""
    faces=[
      ((0,0,d/2),(1,0,0),(0,0,1),w,cols),
      ((w/2,0,0),(0,0,-1),(1,0,0),d,max(4,round(cols*d/w))),
      ((-w/2,0,0),(0,0,1),(-1,0,0),d,max(4,round(cols*d/w)))]
    floor=h/rows
    for side,(origin,U,N,width,count) in enumerate(faces):
        bay=width/count
        for row in range(rows):
            y=y0+row*floor
            for col in range(count):
                x=-width/2+col*bay
                rseed=seed+side*11.53+row*.179+col*.673
                if style==1: l,r,b,t=.08,.92,.36,.75
                elif style==2:l,r,b,t=.22,.78,.15,.82
                elif style==3:l,r,b,t=.12,.88,.20,.78
                else:l,r,b,t=.08,.92,.14,.86
                # Dark maintenance bands interrupt the repetitive architecture.
                if row>0 and row%13==0:
                    face_local(m,origin,U,N,x,y,x+bay,y+floor,.035,VENT,rseed,rgba(scale(body,.76)))
                    continue
                lx=x+l*bay;rx=x+r*bay;by=y+b*floor;ty=y+t*floor
                wall=rgba(body,.95)
                for xa,ya,xb,yb in [(x,y,x+bay,by),(x,ty,x+bay,y+floor),(x,by,lx,ty),(rx,by,x+bay,ty)]:
                    face_local(m,origin,U,N,xa,ya,xb,yb,.03,STONE,rseed,wall)
                recess=.22 if style!=3 else .42
                # Four reveal surfaces; light bounce is evaluated from the same
                # room occupancy and the offline aperture transfer map.
                def p(a,b,z):return (origin[0]+U[0]*a+N[0]*z,b,origin[2]+U[2]*a+N[2]*z)
                c=rgba(scale(body,.80),.90);normL=U;normR=tuple(-k for k in U)
                m.face([p(lx,by,-recess),p(lx,ty,-recess),p(lx,ty,.03),p(lx,by,.03)],normL,[(0,0),(0,1),(1,1),(1,0)],17,rseed,c)
                m.face([p(rx,by,.03),p(rx,ty,.03),p(rx,ty,-recess),p(rx,by,-recess)],normR,[(0,0),(0,1),(1,1),(1,0)],17,rseed,c)
                m.face([p(lx,by,.03),p(rx,by,.03),p(rx,by,-recess),p(lx,by,-recess)],(0,1,0),[(0,0),(1,0),(1,1),(0,1)],18,rseed,c)
                m.face([p(lx,ty,-recess),p(rx,ty,-recess),p(rx,ty,.03),p(lx,ty,.03)],(0,-1,0),[(0,0),(1,0),(1,1),(0,1)],17,rseed,c)
                face_local(m,origin,U,N,lx,by,rx,ty,-recess-.008,12+style,rseed,WHITE,[(0,0),(1,0),(1,1),(0,1)])
                # A narrow physical divider on wider curtain-wall modules.
                if style in (0,3) and bay>2.6:
                    mid=(lx+rx)*.5
                    face_local(m,origin,U,N,mid-.045,by,mid+.045,ty,-.09,STEEL,rseed,rgba(scale(body,.65)))
    # Rear face is still a textured building surface, not a missing wall.
    face_local(m,(0,0,-d/2),(-1,0,0),(0,0,-1),-w/2,y0,w/2,y0+h,.01,style+1,seed,rgba(body))

def base_core(m,w,d,h,body,style,seed):
    # Core sits behind all actual recesses, so it never z-fights with cladding.
    m.box(0,h*.5,0,w-1.30,h,d-1.30,TRIM,seed,rgba(scale(body,.74)))
    m.box(0,3.2,0,w+.8,6.4,d+1.3,TRIM,seed,rgba(scale(body,.82)))
    # Ground-level storefronts are a separate volumetric entrance.
    m.box(0,2.8,d/2+.78,w*.82,4.7,.06,GLASS,seed,(.68,.67,.64,1))
    for x in np.linspace(-w*.44,w*.44,8):
        m.box(float(x),3.1,d/2+1.15,.86,6.2,1.25,STONE,seed,rgba(body))
    m.box(0,6.0,d/2+2.10,w*.86,.46,2.35,STEEL,seed,(.56,.57,.61,1))
    m.box(0,5.70,d/2+3.16,w*.80,.045,.075,STRIP,seed,(1,.76,.43,1))
    m.box(0,.18,d/2+1.45,w+.5,.36,2.6,STONE,seed,rgba(scale(body,.83)))

def monolith():
    m=Mesh();w,d,h=44,31,207;body=(.73,.67,.61)
    base_core(m,w,d,h,body,1,.12)
    facade(m,w,d,6.8,h-6.8,14,61,1,.12,body)
    for x in (-20.6,-10.3,0,10.3,20.6):
        m.box(x,h*.5,d/2+.72,1.48,h,1.78,STONE,.33,rgba(scale(body,.92)))
        m.box(x+.80,h*.5,d/2+1.61,.14,h,.16,TRIM,.33,(.44,.43,.43,1))
    for y in [29,62,96,130,164,198]:
        ring(m,w+2.3,d+1.9,y,.63,(.56,.52,.49),TRIM,.23)
        m.box(0,y+1.75,d/2+.08,w*.90,2.6,.50,VENT,.31,(.63,.58,.54,1))
        for x in [-14,0,14]:
            m.box(x,y+1.7,d/2+.65,.45,2.45,1.3,STEEL,.21,(.44,.46,.49,1))
    for x in (-19.8,19.8):
        m.box(x,38,d/2+1.8,.075,47,.09,STRIP,.31,(1,.57,.25,1))
    # Stepped crown, recessed mechanical openings, and giant vertical ribs.
    m.tower(-7,h,-3,23,13,19,1.2,INDUSTRIAL,.62,(.66,.62,.58,1))
    for x in [-18.0,18.0]:
        m.box(x,42,d/2+2.2,2.4,78,1.8,TRIM,.35,(.51,.47,.43,1))
        for y in [19,47,75]:
            m.box(x,y,d/2+3.18,2.7,.29,.16,STEEL,.44,(.51,.53,.55,1))
    crown_plant(m,23,19,h+13,.2);m.write("cine_monolith")

def arcology():
    m=Mesh();w,d,h=47,34,236;body=(.59,.67,.74)
    base_core(m,w,d,h,body,2,.71)
    facade(m,w,d,6.8,h-6.8,17,70,2,.71,body)
    # External services, massive risers, piping, cantilevered equipment decks.
    for x in [-19,-11,5,15,21]:
        m.box(x,h/2,d/2+1.15,1.1,h,1.9,TRIM,.32,(.61,.65,.68,1))
        m.cylinder(x+.73,h*.5,d/2+2.2,.23,h,STEEL,.31,segments=12)
        vertical_detail(m,x-.44,d/2+2.1,h,seed=.72)
    for y in range(20,235,26):
        ring(m,w+2.2,d+2.0,y,.52,(.51,.59,.66),STEEL,.4)
        m.box(-w*.12,y+.24,d/2+2.5,w*.65,.39,3.3,STEEL,.24,(.62,.65,.68,1))
        for x in [-20,-10,0,10]:
            m.beam((x,y-2.4,d/2+.6),(x+1.9,y+.24,d/2+3.9),.21,STEEL,.4,(.52,.56,.61,1))
        m.box(-w*.12,y+.52,d/2+4.08,w*.62,.07,.09,STRIP,.43,(.28,.75,.92,1))
        for x in [-16,-11,8,13]:
            m.box(x,y+1.8,d/2+1.6,2.5,2.1,1.6,VENT,.2,(.62,.64,.68,1))
    m.tower(5,h,-2,27,16,21,2.0,INDUSTRIAL,.31,(.57,.64,.71,1))
    crown_plant(m,27,21,h+16,.41);m.write("cine_arcology")

def hotel():
    m=Mesh();w,d,h=39,29,176;body=(.79,.73,.65)
    base_core(m,w,d,h,body,3,.45)
    facade(m,w,d,6.7,h-6.7,14,51,3,.45,body)
    for x in [-17,-11.4,-5.7,0,5.7,11.4,17]:
        m.box(x,h*.5,d/2+.42,.50,h,.86,STONE,.42,rgba(scale(body,.86)))
    for row in range(4,50):
        y=6.7+row*(h-6.7)/51
        if row%2==0:
            for x in [-13.5,-4.5,4.5,13.5]:
                m.box(x,y,d/2+.78,7.3,.19,1.48,STONE,.26,rgba(scale(body,.81)))
                m.box(x,y+.50,d/2+1.48,7.1,.76,.08,STEEL,.2,(.54,.55,.57,1))
                for j in [-3,-1.5,0,1.5,3]:
                    m.box(x+j,y+.49,d/2+1.53,.055,.91,.07,STEEL,.2,(.50,.51,.53,1))
        if row%12==0:ring(m,w+1.1,d+.9,y-.28,.37,(.66,.61,.54),TRIM,.3)
    m.tower(-5,h,-1,23,12,20,2,RESIDENTIAL,.21,rgba(body))
    crown_plant(m,23,20,h+12,.6);m.write("cine_hotel")

def crown():
    m=Mesh();w,d,h=64,50,418
    m.tower(0,0,0,w,h,d,4.8,LANDMARK,.31,(.72,.76,.82,1))
    # Unusually tall structure, strong vertical spine and long mechanical bands.
    for x in [-26,-17,-8.5,8.5,17,26]:
        m.box(x,h/2,d/2+.45,.55,h,.86,STEEL,.31,(.59,.63,.68,1))
    m.box(0,h*.5,d/2+.65,1.8,h*.96,.48,TRIM,.6,(.65,.68,.70,1))
    # A narrow, physically mounted luminous core. Large facade stays mostly dark.
    m.box(0,h*.5,d/2+.96,.48,h*.95,.12,19,.72,(1,.82,.43,1))
    for x in [-6.2,6.2]:
        m.box(x,38,d/2+.74,.42,48,.12,19,.72,(1,.82,.43,1))
    for y in range(23,418,27):
        ring(m,w+.9,d+1.1,y,.37,(.54,.59,.65),TRIM,.4)
        m.box(0,y-.40,d/2+.64,w*.91,.09,.10,19,.55,(1,.73,.40,1))
    m.tower(0,h,-4,42,43,36,4.8,LANDMARK,.81,(.70,.75,.81,1))
    crown_plant(m,42,36,h+43,.24);m.write("cine_crown")

def mid_a():
    m=Mesh();w,d,h=35,33,242
    m.tower(0,0,0,w,h,d,2.4,GLASS,.21,(.68,.72,.82,1))
    for x in [-14,-7,0,7,14]:
        m.box(x,h*.5,d/2+.24,.32,h,.51,STEEL,.2,(.53,.60,.70,1))
    for y in range(18,242,24):
        ring(m,w+.85,d+1.1,y,.42,(.53,.56,.63),TRIM,.3)
    m.tower(-5,h,-2,22,25,22,2,GLASS,.52,(.68,.74,.82,1));crown_plant(m,22,22,h+25,.3);m.write("cine_mid_a")

def mid_b():
    m=Mesh();w,d,h=49,32,287
    m.tower(0,0,0,w,h,d,1.4,RIBBON,.57,(.72,.67,.63,1))
    for x in [-21,-14,-7,0,7,14,21]:
        m.box(x,h*.5,d/2+.29,.55,h,.67,STONE,.33,(.68,.63,.58,1))
    for y in range(22,287,33):
        ring(m,w+1.3,d+1.0,y,.85,(.58,.54,.51),TRIM,.4)
        m.box(0,y+1.7,d/2+.2,w*.90,2.3,.6,VENT,.5,(.60,.57,.55,1))
    m.tower(11,h,-2,25,29,21,1.5,INDUSTRIAL,.27,(.61,.64,.68,1));crown_plant(m,25,21,h+29,.2);m.write("cine_mid_b")

def distant():
    m=Mesh();w,d,h=30,25,220
    m.tower(0,0,0,w,h,d,1.1,GLASS,.33,(.66,.71,.80,1))
    for y in range(18,220,31):ring(m,w+.36,d+.36,y,.28,(.51,.55,.61),TRIM,.2)
    m.tower(-3,h,-2,17,22,17,1.6,RIBBON,.28,(.61,.66,.73,1));crown_plant(m,17,17,h+22,.2);m.write("cine_distant")

def galleria():
    m=Mesh();w,d,h=42,32,112
    m.tower(0,0,0,w,h,d,1.1,INDUSTRIAL,.23,(.67,.62,.59,1))
    # Actual built-in wide media screen at elevated roadway eye height.
    # The screen's front and side coordinates are an explicit asset contract.
    for x in [-18,-11,11,18]:
        m.box(x,h*.5,d/2+.58,1.0,h,1.30,STONE,.5,(.68,.62,.58,1))
    for y in [9,65,92,111]:ring(m,w+1.8,d+1.4,y,.52,(.59,.53,.49),TRIM,.3)
    m.box(0,37,d/2+.70,32.9,19.8,1.4,TRIM,.8,(.44,.40,.38,1))
    m.box(0,37,d/2+1.47,31.0,17.6,.13,TRIM,.8,(.22,.22,.24,1))
    m.box(0,26.8,d/2+1.6,33.2,.43,2.2,STEEL,.3,(.52,.52,.53,1))
    for x in [-16.7,16.7]:
        m.box(x,37,d/2+1.63,.45,20.8,.75,STEEL,.3,(.58,.54,.50,1))
    m.box(w/2+.41,37,2.0,.75,19.2,17.3,TRIM,.8,(.48,.44,.41,1))
    m.box(w/2+.85,37,2.0,.14,16.0,15.8,TRIM,.8,(.22,.22,.24,1))
    m.box(0,49.0,d/2+1.05,w*.88,.28,1.45,STEEL,.5,(.58,.55,.51,1))
    m.box(0,48.80,d/2+1.84,w*.80,.055,.09,STRIP,.7,(1,.65,.35,1))
    crown_plant(m,w,d,h,.3);m.write("cine_galleria")

def pier():
    m=Mesh()
    m.box(0,-2.8,0,1.9,5.6,2.2,STONE,.2,(.65,.66,.68,1))
    m.box(0,-.18,0,3.1,.7,2.8,STEEL,.3,(.60,.62,.65,1))
    m.box(0,-.75,.98,1.8,.14,.10,STRIP,.2,(1,.66,.38,1))
    for z in [-.7,.7]:m.beam((-1.2,-1.8,z),(1.2,-.25,z),.24,STEEL,.2,(.57,.59,.62,1))
    m.write("cine_overpass_pier")

def bake_facade():
    """Offline aperture transfer from an extended rectangular emissive room.
    RGB bounce stores local irradiance per unit emitted luminance, not a
    precolored highlight. It is modulated by the room's actual occupancy.
    A 3-variant atlas covers all five facade styles."""
    N=256;G=8;P=N+2*G;K=5;V=3
    yy,xx=np.mgrid[0:N,0:N].astype(np.float32);u=(xx+.5)/N;v=(yy+.5)/N
    rng=np.random.default_rng(711218)
    def smooth_noise(n):
        a=(rng.random((n,n))*255).astype(np.uint8)
        return np.asarray(Image.fromarray(a).resize((N,N),Image.Resampling.BICUBIC),dtype=np.float32)/255
    images={k:np.zeros((V*P,K*P,n),np.uint8) for k,n in [('albedo',3),('normal',3),('mask',4),('bounce',3),('room',3)]}
    for style in range(K):
      for variant in range(V):
        l,b,r,t=[(.08,.12,.92,.87),(.07,.34,.93,.73),(.20,.10,.80,.84),(.13,.19,.87,.79),(.085,.15,.915,.82)][style]
        edge=np.minimum.reduce([u-l,r-u,v-b,t-v])
        aperture=np.clip(edge*128+.5,0,1)
        # Inset window surfaces and raised sill/mullion.
        frame=np.exp(-abs(edge)*35)
        bevel=np.clip(edge*24+.7,0,1)
        n0=smooth_noise(20);n1=smooth_noise(6);fine=rng.random((N,N),dtype=np.float32)
        seam=(np.exp(-abs(v-.04)*160)+np.exp(-abs(u-.025)*165))*.015
        height=.055*n0*(1-aperture)+.13*frame-.25*bevel+.012*fine+seam
        gy,gx=np.gradient(height)
        nn=np.stack([-gx*8,-gy*8,np.ones_like(gx)],axis=-1)
        nn/=np.maximum(np.linalg.norm(nn,axis=-1,keepdims=True),1e-6)
        wall=np.array([.39,.40,.42] if style in (0,4) else [.43,.39,.35] if style==1 else [.33,.36,.40] if style==2 else [.47,.44,.39])
        # Low frequency staining plus very fine material structure, not TV noise.
        streak=np.exp(-((u-(.22+.19*variant))/(.038+.012*variant))**2)*(.35+.65*v)
        base=wall[None,None,:]*(.78+.20*n0[:,:,None]+.06*fine[:,:,None]-.09*streak[:,:,None])
        glass=np.array([.060,.079,.105])[None,None,:]*(.78+.24*n1[:,:,None])
        mid=(np.abs(u-.5)<.009).astype(np.float32)*aperture if style in (0,3,4) else np.zeros_like(aperture)
        ap=aperture*(1-mid)
        albedo=base*(1-ap[:,:,None])+glass*ap[:,:,None]+frame[:,:,None]*.045
        ao=np.clip(.83+.15*n0-.40*frame-.16*ap,.20,1)
        rough=(.78-.19*n1)*(1-ap)+(.12+.20*n1)*ap
        metal=np.where(ap>.5,.13,.21 if style in (0,2,4) else .045)
        # Offline transport integral from 24 area samples in the aperture to
        # the chamfered frame. A softer secondary term approximates one bounce.
        radiance=np.zeros((N,N),dtype=np.float32)
        for sx in np.linspace(l+.04,r-.04,6):
          for sy in np.linspace(b+.035,t-.035,4):
            d2=(u-sx)**2+(v-sy)**2+.032**2
            radiance+=(.032**2)/(math.pi*d2*d2)
        radiance*=((r-l)*(t-b)/24)
        radiance=np.clip(radiance*.025,0,1)*(1-aperture)
        bounce=np.clip(radiance*.82+np.exp(-abs(edge)*12)*(1-aperture)*.042,0,1)
        # A single window is a room, with ceiling, blinds, dim interior and a
        # slightly overexposed source core. Three layouts prevent grid sameness.
        local_u=np.clip((u-l)/(r-l),0,1);local_v=np.clip((v-b)/(t-b),0,1)
        ceiling=np.exp(-((local_v-.88)/.085)**2)
        lamp=np.exp(-((local_v-.94)/.026)**2)*np.clip(1-abs(local_u-.5)*1.8,0,1)
        blind=.64+.14*np.sin(local_u*(34+variant*12)+variant*2)
        sill=np.clip(local_v*4,0,1)
        if variant==1:
            curtain=.26+.74*np.clip((local_u-.28)*6,0,1)
        elif variant==2:
            curtain=.45+.55*np.clip((.82-local_u)*5,0,1)
        else:curtain=np.ones_like(u)
        core=np.clip((.15+.40*ceiling+.55*lamp+(.17+.11*n0)*blind)*sill*curtain,0,1)
        frame_light=np.clip(core*.34+ceiling*.25,0,1)
        room=np.stack([core,frame_light,np.clip(lamp*.82+.06*n1,0,1)],axis=-1)
        maps={'albedo':albedo,'normal':nn*.5+.5,'mask':np.stack([rough,metal,ao,ap],-1),
              'bounce':np.stack([bounce,np.clip(bounce*.44+frame*.035,0,1),np.clip(bounce*.22,0,1)],-1),
              'room':room}
        for name,data in maps.items():
            out=np.clip(data*255,0,255).astype(np.uint8)
            images[name][variant*P:(variant+1)*P,style*P:(style+1)*P]=np.pad(out,((G,G),(G,G),(0,0)),mode='edge')
    for name,im in images.items():
        path=OUT/("cine_facade_"+name+(".png" if name=="mask" else ".webp"))
        if name=="mask":Image.fromarray(im).save(path)
        else:Image.fromarray(im).save(path,lossless=True,method=4)
    # Material-specific detail instead of the same white-noise field for all.
    N2=512
    y,x=np.mgrid[0:N2,0:N2].astype(np.float32);u2=x/N2;v2=y/N2
    def periodic_noise(n):
        a=(rng.random((n,n))*255).astype(np.uint8)
        pad=np.pad(a,2,mode='wrap')
        im=Image.fromarray(pad).resize((round(N2*(n+4)/n),)*2,Image.Resampling.BICUBIC)
        p=(im.width-N2)//2
        return np.asarray(im.crop((p,p,p+N2,p+N2)),dtype=np.float32)/255
    n0=periodic_noise(8);n1=periodic_noise(48);n2=periodic_noise(160)
    metal=np.clip(.52+.16*n0+.12*n1+.04*n2,0,1)
    scratch=np.zeros_like(metal)
    for i in range(45):
        cx=rng.random();cy=rng.random();rx=rng.uniform(.015,.12);ry=rng.uniform(.0006,.0025)
        dx=np.minimum(abs(u2-cx),1-abs(u2-cx));dy=np.minimum(abs(v2-cy),1-abs(v2-cy))
        scratch+=np.exp(-(dx/rx)**2-(dy/ry)**2)*rng.uniform(.05,.30)
    tex=np.stack([metal,np.clip(.24+.52*n0+.16*n1,0,1),np.clip(scratch+.12*n2,0,1)],-1)
    Image.fromarray(np.uint8(tex*255)).save(OUT/"cine_metal.webp",lossless=True,method=4)
    wet=np.stack([n0,n1,n2],-1)
    Image.fromarray(np.uint8(wet*255)).save(OUT/"cine_asphalt.webp",lossless=True,method=4)

def infrastructure():
    m=Mesh()
    # 36 m modular viaduct: exact rail running plane .26; no embedded short columns.
    for side in [-1,1]:
        z=side*2.35
        m.box(0,-.38,z,36.0,.66,.48,STEEL,.25,(.54,.54,.56,1))
        m.box(0,-2.05,z,36.0,.35,.45,STEEL,.31,(.56,.56,.58,1))
        for i in range(12):
            x=-18+i*3
            m.beam((x,-2.05,z),(x+3,-.38,z),.23,STEEL,.3,(.49,.51,.54,1))
            m.beam((x,-.38,z),(x+3,-2.05,z),.17,STEEL,.4,(.51,.53,.55,1))
            m.box(x,-1.20,z,.16,1.7,.20,STEEL,.3)
        for x in [-13,-5,5,13]:
            m.box(x,-1.76,z+.18,.7,.07,.12,STRIP,.24,(1,.73,.40,1))
    m.box(0,-.06,0,36,.28,5.1,STONE,.3,(.56,.56,.56,1))
    for z in [-1.0,1.0]:m.box(0,.17,z,36,.18,.075,STEEL,.7,(.65,.67,.70,1))
    for i in range(48):m.box(-17.6+i*.75,.045,0,.15,.14,3.2,TRIM,.3)
    m.write("cine_rail_span")
    m=Mesh()
    top=-1.98;ground=CITY_Y-RAIL_Y;h=top-ground
    # The foundation penetrates ground by .12 m, top intersects load-bearing beam.
    m.box(0,(top+ground)/2,0,2.2,h,2.7,STONE,.2,(.62,.61,.59,1))
    for z in [-1.05,1.05]:
        m.box(0,(top+ground)/2,z,.50,h,1.05,TRIM,.4,(.55,.54,.53,1))
    m.box(0,top-.30,0,4.1,.60,4.9,STONE,.2,(.65,.63,.61,1))
    m.box(0,ground+.55,0,4.6,1.25,4.8,STONE,.2,(.57,.56,.55,1))
    m.box(0,ground+.07,0,6.0,.38,5.8,TRIM,.3,(.48,.47,.46,1))
    for z in [-1.55,1.55]:
        m.beam((0,top-4.7,z*.6),(0,top-.15,z),.48,STONE,.2,(.60,.59,.56,1))
    m.write("cine_rail_support")
    # Expressway deck, with an actual slab and grounded supports. Top road
    # surface is a separate shader plane at Y=0, never double-rendered.
    m=Mesh()
    m.box(0,-.58,0,24,1.15,ROAD_NEAR-ROAD_FAR,STONE,.2,(.47,.49,.51,1))
    for z in [-7.8,0,7.8]:
        m.box(0,-1.31,z,24,.46,.82,STEEL,.3,(.42,.45,.48,1))
    for z in [-7.6,7.6]:
        m.box(0,(CITY_Y-1.50)/2,z,2.35,-1.50-CITY_Y,2.2,STONE,.4,(.52,.51,.49,1))
        m.box(0,CITY_Y+.20,z,4.0,.55,4.2,TRIM,.3)
        m.box(0,-1.75,z,3.7,.52,3.5,STONE,.3)
    m.write("cine_highway_deck")
    # The dedicated close maintenance ledge shares the foreground contract.
    from foreground_assets import service
    service()

def actual_bounds(id):
    raw=(OUT/(id+".glb")).read_bytes()
    length=struct.unpack_from("<I",raw,12)[0]
    doc=json.loads(raw[20:20+length])
    a=doc["accessors"][doc["meshes"][0]["primitives"][0]["attributes"]["POSITION"]]
    return np.asarray(a["min"],float),np.asarray(a["max"],float)

def bake_layout():
    """One real route period shared by all districts. The static probe bake
    samples directional transport from fixtures and landmark luminous surfaces,
    with intervening building AABB visibility. Static layout is immutable."""
    rng=random.Random(821101);buildings=[];sources=[];occupied=[]
    exact={id:actual_bounds(id) for id in BOUNDS}
    def add(id,x,z,s,theme,hero=False):
        # Conservative actual geometry envelope, including periodic seam.
        # Move only the least expensive axis; no shortening or deleting assets.
        lo,hi=exact[id];s=np.asarray([round(a,4) for a in s]);y=CITY_Y
        valid=None
        offsets=[(0,0)]
        for k in range(1,19):
            for dx,dz in [(0,-k*6),(0,k*6),(-k*5,0),(k*5,0),(-k*3,-k*6),(k*3,-k*6)]:
                offsets.append((dx,dz))
        for dx,dz in offsets:
            pos=np.array([round(x+dx,3),y,round(z+dz,3)])
            a=pos+lo*s;b=pos+hi*s
            # Reserve the rail corridor and expressway. Clearance includes
            # projections and overhanging mechanical decks.
            if a[2]<RAIL_Z+5.5 and b[2]>RAIL_Z-5.5:continue
            if b[2]>-77.0:continue
            hit=False
            for c,d in occupied:
                shift=round(((a[0]+b[0])-(c[0]+d[0]))/(2*PERIOD))*PERIOD
                off=np.array([shift,0,0])
                overlap=np.minimum(b,d+off)-np.maximum(a,c+off)
                if all(overlap>-.75):hit=True;break
            if not hit:
                valid=(pos,a,b);break
        if valid is None:raise RuntimeError((id,x,z,"No collision-free parcel"))
        pos,a,b=valid
        entry={"id":id,"p":pos.tolist(),"s":s.tolist(),"theme":theme,"bounds":(b-a).tolist(),
               "mesh_min":lo.tolist(),"mesh_max":hi.tolist(),"hero":hero}
        occupied.append((a,b));buildings.append(entry)
        return entry
    def source(x,y,z,theme,radius,energy,haze,owner=-1):
        sources.append({'p':[x,y,z],'theme':theme,'radius':radius,'energy':energy,'haze':haze,'owner':owner})
    # Composition: dense background, warm/emerald/amber/cool dominant accents
    # separated by broad blocks of dark architecture.
    for i in range(54):
        x=-590+i*22.3+rng.uniform(-4,4)
        z=-rng.uniform(850,1380)
        s=(rng.uniform(.68,1.22),rng.uniform(.45,1.25),rng.uniform(.76,1.14))
        add("cine_distant",x,z,s,int((x+600)//300)%4)
    for d in range(4):
        c=-450+d*300
        # Middle distance: very large scale, bright landmarks framed by darker mass.
        for xoff,z,id,s in [(-127,-470,"cine_mid_b",(1.08,1.10,1.1)),
                            (-78,-535,"cine_mid_a",(1.20,1.05,1.0)),
                            (-33,-395,"cine_crown",(1.12,1.02,1.12)),
                            (42,-515,"cine_mid_b",(1.18,.92,1.1)),
                            (102,-462,"cine_mid_a",(1.12,1.26,1.1))]:
            b=add(id,c+xoff,z,s,d,id=="cine_crown")
            if id=="cine_crown":
                front=b["p"][2]+b["mesh_max"][2]*b["s"][2]+1.0
                # Real spine locations: intense low shaft; upper sections much quieter.
                for y,e,haze in [(16,11.0,.38),(57,8.0,.24),(128,3.8,.065)]:
                    source(b["p"][0],y,front,d,150.,e,haze,len(buildings)-1)
        # Foreground canyon: deliberate gaps reveal dominant rear light sources.
        # Deliberate district silhouettes: broad gaps, one short podium, a
        # genuinely close dark mass, and a different width cadence per block.
        near=[(-139,-200-d*7,"cine_arcology",(1.06,.92,1.04)),
              (-91,-166-d*9,"cine_monolith",(1.0,1.05,1.0)),
              (22,-261,"cine_hotel",(.84,.52 if d in (0,2) else .86,1.0)),
              (75,-189,"cine_galleria",(1.0,.84 if d==2 else 1.0,1.0)),
              (135,-241,"cine_monolith",(1.02,1.0,1.0))]
        for xoff,z,id,s in near:
            # Every district has its own massing; the exact gallery remains
            # regularly encountered to support the live-news gameplay.
            if id!="cine_galleria":
                choices=["cine_monolith","cine_arcology","cine_hotel"]
                id=choices[(choices.index(id)+d)%3]
                s=(s[0]*rng.uniform(.93,1.08),s[1]*rng.uniform(.82,1.15),s[2])
            b=add(id,c+xoff,z,s,d,id=="cine_galleria")
            w,h,dep=b["bounds"]
            # Street-level fixtures contribute stable local light.
            source(b["p"][0],CITY_Y+8,b["p"][2]+b["mesh_max"][2]*b["s"][2]+2,d,27.0,1.6,.008,len(buildings)-1)
            if id=="cine_galleria":
                source(b["p"][0],CITY_Y+37*b["s"][1],b["p"][2]+17.56*b["s"][2]+1.4,d,42.0,2.8,.012,len(buildings)-1)
        # Sparse nearer silhouette for high angular velocity and real occlusion.
        if d in (0,2):
            add("cine_arcology",c+120,-108,(.81,.91,.81),d)
    # Static six-direction surface probes. Visibility is evaluated in world
    # space using bounding volumes and periodic neighbouring copies.
    centers=np.array([np.asarray(b["p"])+(np.asarray(b["mesh_min"])+np.asarray(b["mesh_max"]))*np.asarray(b["s"])*.5 for b in buildings])
    half=np.array([np.asarray(b["bounds"])*.5 for b in buildings])
    src_pos=np.array([s["p"] for s in sources]);src_r=np.array([s["radius"] for s in sources])
    src_power=np.array([s["energy"] for s in sources]);src_col=np.array([COLORS[s["theme"]] for s in sources])
    owner=np.array([s["owner"] for s in sources])
    axes=np.array([[1,0,0],[-1,0,0],[0,0,1],[0,0,-1],[0,1,0]],dtype=float)
    for i,b in enumerate(buildings):
        vals=[]
        # Multiple heights and outward-facing samples reduce the flat
        # whole-building tint that plagued the previous renderer.
        for axis in axes:
            irradiance=np.zeros(3)
            for frac in (.20,.44,.70):
                p=centers[i].copy();p[1]=b["p"][1]+b["bounds"][1]*frac
                p+=axis*(np.dot(abs(axis),half[i])+1.0)
                delta=src_pos-p
                delta[:,0]=(delta[:,0]+PERIOD/2)%PERIOD-PERIOD/2
                dist=np.linalg.norm(delta,axis=1)
                idx=np.where((dist<src_r*2.1)&(dist>1)&(owner!=i))[0]
                for j in idx:
                    L=delta[j]/dist[j];nl=max(0,float(axis@L))
                    if nl<.015:continue
                    # Test line against static architecture, including period
                    # seam. The source's own building and target are excluded.
                    cc=centers.copy();cc[:,0]=p[0]+(cc[:,0]-p[0]+PERIOD/2)%PERIOD-PERIOD/2
                    seg=delta[j];inv=np.where(abs(seg)>1e-6,1/np.where(abs(seg)>1e-6,seg,1e-6),1e6)
                    a=(cc-half-p)*inv;bb=(cc+half-p)*inv
                    lo=np.maximum.reduce(np.minimum(a,bb),axis=1)
                    hi=np.minimum.reduce(np.maximum(a,bb),axis=1)
                    hit=(hi>np.maximum(lo,.015))&(lo<.96)&(hi>.015)
                    hit[i]=False
                    if owner[j]>=0:hit[owner[j]]=False
                    vis=.10 if hit.any() else 1.
                    d=dist[j]/src_r[j]
                    weight=src_power[j]*nl*vis*max(0,1-d/2.1)**2/(.32+d*d)
                    irradiance+=src_col[j]*weight/3
            # One diffuse inter-reflection from the surrounding built
            # environment is retained rather than making occluded walls black.
            vals.append(np.clip(irradiance*.45+np.array([.14,.17,.24]),0,1.8).round(4).tolist())
        b["probe"]=vals
    # Keep only source positions required for atmospheric light transport.
    fog=[]
    for s in sources:
        if s["haze"]>.025:
            fog.append({k:s[k] for k in ["p","theme","radius","energy","haze"]})
    # Godot constants are plain arrays/dictionaries; no JSON FileAccess export
    # special cases. This generated source is version controlled.
    path=ROOT/"scripts/adventure/midnight_city/cinematic_layout.gd"
    text="## Generated by build_cinematic_city.py; actual world coordinates and offline static probes.\nextends RefCounted\n\n"
    text+="const PERIOD: float = 1200.0\nconst CITY_Y: float = -18.15\nconst RAIL_Y: float = 28.0\nconst RAIL_Z: float = -315.0\nconst BUILDINGS: Array = "+json.dumps(buildings,ensure_ascii=False,indent=1)+"\n"
    text+="const FOG_SOURCES: Array = "+json.dumps(fog,ensure_ascii=False,indent=1)+"\n"
    text+="const STATIC_SOURCES: Array = "+json.dumps(sources,ensure_ascii=False,indent=1)+"\n"
    path.write_text(text,encoding="utf-8",newline="\n")
    print("LAYOUT",len(buildings),"collision-free buildings",len(sources),"static fixtures",len(fog),"fog sources",flush=True)

if __name__=="__main__":
    for f in [monolith,arcology,hotel,crown,mid_a,mid_b,distant,galleria,pier,infrastructure,bake_facade,bake_layout]:f()
