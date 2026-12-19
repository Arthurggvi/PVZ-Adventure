"""Metric industrial modelling primitives for hero-grade close geometry.

Rounded surfaces are analytic surfaces with continuous vertex normals. Flat
panels keep their own normals. No global subdivision, no bevel on tiny bolts.
UVs are metric so texture scale remains identical to the vehicle assets.
"""
import math
import numpy as np

def _emit(m,points,normals,uv,kind,seed,color):
    p=np.asarray(points,float);n=np.asarray(normals,float)
    if np.dot(np.cross(p[1]-p[0],p[2]-p[0]),n.mean(0))<0:
        p=p[::-1];n=n[::-1];uv=uv[::-1]
    ids=[m.vertex(a,b,c,(kind,seed),color) for a,b,c in zip(p,n,uv)]
    for j in range(1,len(ids)-1):
        if len({ids[0],ids[j],ids[j+1]})==3:
            if np.linalg.norm(np.cross(np.asarray(m.vertices[ids[j]][:3])-np.asarray(m.vertices[ids[0]][:3]),
                   np.asarray(m.vertices[ids[j+1]][:3])-np.asarray(m.vertices[ids[0]][:3])))>1e-8:
                m.indices.extend((ids[0],ids[j],ids[j+1]))

def surface(m,fn,u,v,kind,color,seed=.27,aim=None,uv_fn=None):
    """Sample a parametric patch. Derivatives give continuous, analytic-like
    normals across every row and column, including the trimmed patch edges.
    aim is the outside direction, supplied by the owning solid."""
    u=np.asarray(u,float);v=np.asarray(v,float)
    def point(a,b):return np.asarray(fn(float(a),float(b)),float)
    # Use centered differences except at physical patch boundaries.
    pp=[];nn=[];uv=[]
    for i,a in enumerate(u):
        p_row=[];n_row=[];uv_row=[]
        for j,b in enumerate(v):
            p=point(a,b)
            du=point(min(u[-1],a+1e-4),b)-point(max(u[0],a-1e-4),b)
            dv=point(a,min(v[-1],b+1e-4))-point(a,max(v[0],b-1e-4))
            n=np.cross(du,dv);L=np.linalg.norm(n)
            d=np.asarray(aim(p,a,b) if aim else n,float)
            if L<1e-9:n=d;L=np.linalg.norm(n)
            n=n/max(L,1e-9)
            if np.dot(n,d)<0:n=-n
            p_row.append(p);n_row.append(n)
            uv_row.append(uv_fn(a,b,p) if uv_fn else (float(p[0]+p[2]*.35),float(p[1]+p[2]*.4)))
        pp.append(p_row);nn.append(n_row);uv.append(uv_row)
    for i in range(len(u)-1):
        for j in range(len(v)-1):
            q=[(i,j),(i+1,j),(i+1,j+1),(i,j+1)]
            _emit(m,[pp[a][b] for a,b in q],[nn[a][b] for a,b in q],[uv[a][b] for a,b in q],kind,seed,color)

def rounded_box(m,x,y,z,w,h,d,kind,color,r=.06,steps=3,seed=.27):
    """Closed filleted cuboid within its exact specified extents."""
    half=np.array([w,h,d],float)*.5
    if min(half)<1e-4:return
    r=min(float(r),min(half)*.85)
    if r<.008:
        m.box(x,y,z,w,h,d,kind,seed,color);return
    inner=half-r;center=np.array([x,y,z])
    # The six surfaces share their edge sampling. The projection onto the
    # inner box makes the flat panels and fillet normals meet exactly.
    def ticks(i):
        return sorted(set(np.r_[np.linspace(-half[i],-inner[i],steps+1),np.linspace(inner[i],half[i],steps+1)].tolist()))
    for axis in range(3):
        u,v=[i for i in range(3) if i!=axis]
        aa=ticks(u);bb=ticks(v)
        for sign in (-1,1):
            def at(a,b):
                q=np.zeros(3);q[axis]=sign*half[axis];q[u]=a;q[v]=b
                k=np.clip(q,-inner,inner);n=q-k;n/=np.linalg.norm(n)
                return center+k+r*n,n
            for a,b in zip(aa,aa[1:]):
                for c,e in zip(bb,bb[1:]):
                    ps=[];ns=[]
                    for s,t in ((a,c),(b,c),(b,e),(a,e)):
                        p,n=at(s,t);ps.append(p);ns.append(n)
                    _emit(m,ps,ns,[(p[u],p[v]) for p in ps],kind,seed,color)

def tube(m,start,end,radius,kind,color,segments=40,caps=(True,True),seed=.27):
    """True cylinder with continuous radial normals and metric wrap UV."""
    a=np.asarray(start,float);b=np.asarray(end,float);axis=b-a;length=np.linalg.norm(axis)
    if length<1e-6:return
    axis/=length
    ref=np.array([0.,1.,0.]) if abs(axis[1])<.90 else np.array([0.,0.,1.])
    u=np.cross(axis,ref);u/=np.linalg.norm(u);v=np.cross(axis,u)
    for j in range(segments):
        t=j*math.tau/segments;s=(j+1)*math.tau/segments
        n=u*math.cos(t)+v*math.sin(t);q=u*math.cos(s)+v*math.sin(s)
        _emit(m,[a+n*radius,a+q*radius,b+q*radius,b+n*radius],[n,q,q,n],
             [(t*radius,0),(s*radius,0),(s*radius,length),(t*radius,length)],kind,seed,color)
    for sg,p,cap in ((-1,a,caps[0]),(1,b,caps[1])):
        if not cap:continue
        n=axis*sg
        ring=[p+radius*(u*math.cos(j*math.tau/segments)+v*math.sin(j*math.tau/segments)) for j in range(segments)]
        _emit(m,ring,[n]*segments,[(float(q@u),float(q@v)) for q in ring],kind,seed,color)

def rail_profile(m,path,profile,kind,color,seed=.27):
    """Sweep a chamfered sectional profile along a planar route. Profile is
    [(lateral,y),...] in CCW order. Faces have longitudinal metric UV."""
    p=np.asarray(path,float);d=np.diff(p,axis=0);dist=np.r_[0,np.cumsum(np.linalg.norm(d,axis=1))]
    t=np.empty_like(p);t[0]=p[1]-p[0];t[-1]=p[-1]-p[-2];t[1:-1]=p[2:]-p[:-2]
    t[:,1]=0;t/=np.linalg.norm(t,axis=1)[:,None]
    s=np.column_stack((-t[:,2],np.zeros(len(t)),t[:,0]))
    q=np.array([p+s*x+np.array([0,y,0]) for x,y in profile]).transpose(1,0,2)
    for j,(a,b) in enumerate(zip(profile,profile[1:]+profile[:1])):
        dx=b[0]-a[0];dy=b[1]-a[1];l=math.hypot(dx,dy)
        normal=(-s*dy+np.array([0,dx,0]))/l
        # Winding can be either orientation; _emit keeps supplied outside
        # normals. For conventional clockwise x/y profiles this is outward.
        if np.dot(normal[0],q[0,j]-p[0]-np.array([0,np.mean(np.asarray(profile)[:,1]),0]))<0:
            normal=-normal
        for i in range(len(p)-1):
            k=(j+1)%len(profile)
            _emit(m,[q[i,j],q[i+1,j],q[i+1,k],q[i,k]],[normal[i],normal[i+1],normal[i+1],normal[i]],
                 [(dist[i],0),(dist[i+1],0),(dist[i+1],l),(dist[i],l)],kind,seed,color)
    for i,sg in ((0,-1),(-1,1)):
        _emit(m,list(q[i]),[t[i]*sg]*len(profile),profile,kind,seed,color)
