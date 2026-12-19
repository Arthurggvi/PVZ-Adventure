"""钟楼贵金属曲面。在工作室局部 XY 平面上铣削，Z 向镜头。"""
from math import cos, sin, pi, tau
from forms import Part, circle, polar, unit

SHALE, STEEL, GOLD, LIGHT, ENAMEL, COPPER, INK, BONE = range(8)
RED, WINE, FIRE, BLUE, STAR, IRIS, SILK, VIOLET = range(8,16)
NACRE, QUILL, VANE, DUSK, GLASS, HEAVEN, ETHER, BRUISE = range(16,24)


def shell(p,x,y,z,rx,ry,rz,mat,n=16,m=10,ao=1.):
    """椭球皮壳使用解析法线，保留青钢与玻璃高光的连续性。"""
    rows = []
    for j in range(m+1):
        b = pi*(j/m-.5)
        cb,sb = cos(b),sin(b)
        rows.append([((x+rx*cb*cos(a),y+ry*cb*sin(a),z+rz*sb),
                      unit(cb*cos(a)/rx,cb*sin(a)/ry,sb/rz)) for a in circle(n)])
    for j in range(m):
        for i in range(n):
            ring = [rows[j][i-1],rows[j][i],rows[j+1][i],rows[j+1][i-1]]
            if j==0:
                del ring[0]
            elif j==m-1:
                del ring[-1]
            p.face([v[0] for v in ring],mat,ao,[v[1] for v in ring])


def jewel(p,x,y,z,r,mat=RED,base=GOLD,n=12):
    """刻面宝石、爪口和防撞底圈。"""
    with p.at(x,y,z):
        p.turn([(1.23*r,-.36*r,base,.4),(1.23*r,-.11*r,base,.68),(1.04*r,.05*r,LIGHT,1.1),
                (.88*r,.07*r,INK,.6),(.86*r,.18*r,mat,.72),(.56*r,.67*r,mat,1.08),
                (0.,.81*r,mat,1.)],n)


def crown(p,r,z,n,depth,height,mat=GOLD,lip=LIGHT,s=.0):
    """齿背倒角的狭长棘齿。"""
    for a in circle(n,s):
        with p.at(a=a):
            w = pi*r*.514/n
            p.slab([(r-.04,-w),(r+depth*.77,-w*.89),(r+depth,-w*.52),
                    (r+depth,w*.52),(r+depth*.77,w*.89),(r-.04,w)],z,height,mat,
                   min(w*.21,height*.19),lip)


def pipe(p,pts,r,mat,n=6):
    """沿一段弯曲轨迹锻造圆管。"""
    for u,v in zip(pts,pts[1:]):
        p.bar(*u,*v,r,mat,n)


def prism(p,start,end,width,mat,trim=LIGHT):
    """从背高的棱脊收束为针尖。"""
    x,y,z = start
    a,b,c = end
    dx,dy,dz = unit(a-x,b-y,c-z)
    u = unit(dy,-dx,.0) if abs(dz)<.99 else (1.,0.,0.)
    v = (dy*u[2]-dz*u[1],dz*u[0]-dx*u[2],dx*u[1]-dy*u[0])
    rim = [tuple(r+width*(cos(t)*s+sin(t)*q) for r,s,q in zip(start,u,v)) for t in circle(5)]
    for i in range(5):
        p.face([rim[i-1],rim[i],end],mat if i%3 else trim)
