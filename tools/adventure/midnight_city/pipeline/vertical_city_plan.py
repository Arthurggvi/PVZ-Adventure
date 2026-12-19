"""Authoritative vertical-city sites and road topology, in metres.
Existing parcels, collector junctions, media and battle deck stay registered.
The compiler and transport bake share these coordinates.
"""
import math
import numpy as np

CITY_Y=-18.15
FLOOR=-81.0
FRONT=-88.
BACK=-455.
HALF=43.5
PERIOD=1800.
SITES=((-675.,-1.),(-380.,1.),(495.,-1.))
COLLECTORS=(-213.,-462.,-598.)

def site_centers():
    return [x for x,_ in SITES]

def holes():
    return [(x-HALF,BACK,x+HALF,FRONT) for x,_ in SITES]

def ground_rects():
    # Physical floor partition, not fragment discard. One repeatable period.
    xs=sorted([-PERIOD/2,PERIOD/2]+[v for a,b,c,d in holes() for v in (a,c)])
    zs=[-2400.,BACK,FRONT,100.]
    return [(a,b,c,d) for a,c in zip(xs,xs[1:]) for b,d in zip(zs,zs[1:])
            if not any(l<(a+c)/2<r and f<(b+d)/2<t for l,f,r,t in holes())]

def smooth_path(points, step=5.):
    # Catmull-Rom centerline. Every downstream consumer uses this exact sample.
    p=np.asarray(points,dtype=float)
    result=[]
    for i in range(len(p)-1):
        a,b,c,d=p[max(0,i-1)],p[i],p[i+1],p[min(len(p)-1,i+2)]
        n=max(2,math.ceil(np.linalg.norm(c-b)/step))
        for j in range(n):
            t=j/n
            result.append(.5*((2*b)+(-a+c)*t+(2*a-5*b+4*c-d)*t*t+(-a+3*b-3*c+d)*t*t*t))
    result.append(p[-1])
    return np.asarray(result)

def roads(x,sign):
    def make(name,pts,width,layer,cars,speed,lane,portals=True):
        p=smooth_path([(x+dx,y,z) for dx,y,z in pts])
        return dict(name=name,points=p,width=width,layer=layer,cars=cars,speed=speed,lane=lane,portals=portals)
    # The original ground avenue becomes an elevated arterial along one side,
    # opening a broad uninterrupted view through the center of the canyon.
    upper=make("upper",[(0,CITY_Y+.06,-77),(sign*13,CITY_Y+.06,-108),
        (sign*28,CITY_Y+.06,-150),(sign*28,CITY_Y+.06,-205),
        (sign*28,CITY_Y+.06,-310),(sign*27,CITY_Y+.06,-360),
        (sign*10,CITY_Y+.06,-425),(0,CITY_Y+.06,-462),(0,CITY_Y+.06,-603)],
        15.,0,5,.56,3.25,False)
    # Distinct alignments, not vertical copies of one strip. Each ends inside
    # an actual covered tunnel beyond the visible cut, and traffic loops there.
    middle=make("middle",[(-62,-31,-144),(-44,-31,-144),(-24,-31,-149),
        (4,-32,-165),(28,-33,-185),(44,-33,-188),(62,-33,-188)],11.6,1,4,.68,2.55)
    ramp=make("ramp",[(sign*62,-27,-205),(sign*44,-27,-205),
        (sign*33,-28,-218),(sign*25,-31,-248),(sign*25,-34,-275),
        (sign*30,-38,-308),(sign*44,-42,-344),(sign*62,-42,-344)],8.8,2,4,.44,1.95)
    connector=make("connector",[(-62,-43,-270),(-44,-43,-270),(-22,-43,-268),
        (3,-43,-248),(25,-43,-235),(44,-43,-235),(62,-43,-235)],11.0,2,3,.53,2.45)
    lower=make("lower",[(-sign*23,-56,-72),(-sign*23,-56,-105),
        (-sign*25,-56,-165),(-sign*19,-56,-228),(-sign*21,-56,-305),
        (-sign*25,-56,-390),(-sign*25,-56,-475)],12.,3,6,.64,2.75)
    deep=make("deep",[(-62,FLOOR+.12,-335),(-44,FLOOR+.12,-335),
        (-13,FLOOR+.12,-335),(16,FLOOR+.12,-354),(44,FLOOR+.12,-354),
        (62,FLOOR+.12,-354)],10.5,4,3,.42,2.4)
    return [upper,middle,ramp,connector,lower,deep]
