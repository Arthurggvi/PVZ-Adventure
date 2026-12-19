"""钟楼加工用的截面、倒角、回转面与齿圈。米制，Z 正向是表盘正面。"""
from contextlib import contextmanager
from math import atan, atan2, cos, hypot, pi, sin, sqrt, tan, tau
import struct
from array import array

# 材料号写在 UV.x，UV.y 是缝隙与埋深造成的遮蔽系数。
IRON, STEEL, INK, BRASS, GOLD, BRONZE, IVORY, BLACK, JADE = range(9)
ICE, AMBER, WHITE, GEM, HOT, ORE, DIAL, LENS, CYAN = range(9, 18)
TILE, TILE_B, RUNE, RED, SKY, SAND, GOLD_LINE, GLASS, ASH = range(18, 27)
ROSE, GLYPH, WATER, HOUR, SECONDS, CROWN, SLATE = range(27, 34)


def circle(count, start=0.0):
    """等距角坐标，末点与首点不重合。"""
    return [start + tau * i / count for i in range(count)]


def polar(r, a):
    return r * cos(a), r * sin(a)


def unit(x, y, z):
    length = sqrt(x * x + y * y + z * z)
    return (x / length, y / length, z / length) if length > 1e-9 else (0.0, 0.0, 1.0)


def normal(a, b, c):
    """按逆时针外轮廓取法线。写引擎时反转面序。"""
    x, y, z = (b[i] - a[i] for i in range(3))
    u, v, w = (c[i] - a[i] for i in range(3))
    return unit(y * w - z * v, z * u - x * w, x * v - y * u)


def bevel_path(points, inset):
    """相交两条等距偏移边，在角点保持金属倒角宽度。"""
    borders = []
    for p, q in zip(points, points[1:] + points[:1]):
        x, y = q[0] - p[0], q[1] - p[1]
        norm = max(hypot(x, y), 1e-8)
        borders.append((-y / norm, x / norm))
    result = []
    for i, (x, y) in enumerate(points):
        ax, ay = borders[i - 1]
        bx, by = borders[i]
        w = inset / max(1.0 + ax * bx + ay * by, .22)
        result.append((x + (ax + bx) * w, y + (ay + by) * w))
    return result


class Part:
    """一个构件共享一组表面。相同顶点只在烘焙时焊接一次。"""
    def __init__(self, name):
        self.name = name
        self.verts = []
        self.ids = []
        self.x = self.y = self.z = self.s = 0.
        self.c = self.ao = 1.

    @contextmanager
    def at(self, x=0., y=0., z=0., a=0., ao=1.):
        saved = self.x, self.y, self.z, self.c, self.s, self.ao
        self.x += self.c * x - self.s * y
        self.y += self.s * x + self.c * y
        self.z += z
        self.c, self.s = self.c * cos(a) - self.s * sin(a), self.s * cos(a) + self.c * sin(a)
        self.ao *= ao
        try:
            yield self
        finally:
            self.x, self.y, self.z, self.c, self.s, self.ao = saved

    def face(self, points, mat, ao=1., norms=None):
        """仅接受凸面。允许在同一片上做遮蔽渐变。"""
        at = len(self.verts)
        if norms is None:
            norms = [normal(*points[:3])] * len(points)
        shades = ao if isinstance(ao, (tuple, list)) else [ao] * len(points)
        c, s = self.c, self.s
        for (x, y, z), (u, v, w), shade in zip(points, norms, shades):
            self.verts.append((self.x + x*c - y*s, self.y + x*s + y*c, self.z + z,
                               u*c - v*s, u*s + v*c, w, mat, shade * self.ao))
        for i in range(1, len(points) - 1):
            self.ids.extend((at, at + i + 1, at + i))

    def slab(self, outline, z, h, mat, edge=0., trim=None, back=True):
        """任意凸截面的铣制件。轮廓从正面看按逆时针给出。"""
        edge = min(edge, h*.45)
        front = bevel_path(outline, edge) if edge else outline
        top, low = z + h * .5, z - h * .5
        self.face([(x,y,top) for x,y in front], mat)
        if back:
            self.face([(x,y,low) for x,y in reversed(outline)], mat, .6)
        for i, p in enumerate(outline):
            q = outline[i-1]
            self.face([(*q,low), (*p,low), (*p,top-edge), (*q,top-edge)], mat, (.45,.45,.88,.88))
            if edge:
                self.face([(*q,top-edge), (*p,top-edge), (*front[i],top), (*front[i-1],top)],
                          mat if trim is None else trim)

    def rect(self, x, y, z, w, h, d, mat, edge=0., cut=0., trim=None, back=True):
        """厚板。cut 是四角在正面截去的距离。"""
        l, r, b, t = x-w/2, x+w/2, y-h/2, y+h/2
        k = min(cut, w*.49, h*.49)
        points = [(l+k,b),(r-k,b),(r,b+k),(r,t-k),(r-k,t),(l+k,t),(l,t-k),(l,b+k)] if k else [(l,b),(r,b),(r,t),(l,t)]
        self.slab(points, z, d, mat, min(edge,w*.42,h*.42), trim, back)

    def bar(self, x, y, z, dx, dy, end, width, mat, sides=8, cap=False):
        """沿任意轴的实心管件，起点 (x,y,z) 到终点 (dx,dy,end)。"""
        a, b, c = unit(dx-x, dy-y, end-z)
        u = unit(b,-a,0.) if abs(c)<.999 else (1.,0.,0.)
        v = (b*u[2]-c*u[1], c*u[0]-a*u[2], a*u[1]-b*u[0])
        normals = [tuple(cos(t)*p + sin(t)*q for p,q in zip(u,v)) for t in circle(sides)]
        one = [(x+p*width, y+q*width, z+r*width) for p,q,r in normals]
        two = [(dx+p*width, dy+q*width, end+r*width) for p,q,r in normals]
        for i, n in enumerate(normals):
            prev = normals[i-1]
            self.face([one[i-1],one[i],two[i],two[i-1]], mat, 1., [prev,n,n,prev])
        if cap:
            self.face(list(reversed(one)), mat)
            self.face(two, mat)

    def turn(self, profile, count=48, start=0., sweep=tau):
        """绕 Z 车削。每个 (半径, 高度, 材料, 遮蔽) 以该点材料连接上一点。"""
        trig = [(cos(start+sweep*i/count), sin(start+sweep*i/count)) for i in range(count+1)]
        for (r0,z0,_,ao0),(r1,z1,m,ao1) in zip(profile, profile[1:]):
            nr,_,nz = unit(z1-z0,0.,r0-r1)
            for i, (a,b) in enumerate(trig[1:]):
                c,d = trig[i]
                p,q = (nr*c,nr*d,nz), (nr*a,nr*b,nz)
                points = [(r0*c,r0*d,z0),(r0*a,r0*b,z0),(r1*a,r1*b,z1),(r1*c,r1*d,z1)]
                if r1 == 0:
                    self.face(points[:3],m,(ao0,ao0,ao1),[p,q,q])
                elif r0 == 0:
                    self.face(points[1:],m,(ao0,ao1,ao1),[q,q,p])
                else:
                    self.face(points,m,(ao0,ao0,ao1,ao1),[p,q,q,p])

    def ring(self, r, width, z, depth, mat, edge=0., n=48, trim=None, full=True):
        """r 是外径的一半，width 沿半径向内，允许闭合成圆盘。"""
        i = max(r-width,0.)
        t,b = z+depth*.5, z-depth*.5
        e = min(edge,width*.4,depth*.4)
        hi = mat if trim is None else trim
        path = [(r,b,mat,.5),(r,t-e,mat,.87)]
        if e:
            path.append((r-e,t,hi,1.12))
        if i:
            path.append((i+e,t,mat,.9))
            if e:
                path.append((i,t-e,hi,.96))
            path.append((i,b,mat,.46))
        else:
            path.append((0,t,mat,.86))
        if full:
            if not i:
                path.pop()
                self.turn([path[-1],(0,t,mat,.86)],n)
                path.insert(0,(0,b,mat,.6))
            else:
                path.append((r,b,mat,.64))
        self.turn(path,n)

    def ink(self, r, w, z, mat, n=64, start=0., sweep=tau):
        """平面上的镶线。"""
        self.turn([(r,z,mat,1.),(r-w,z,mat,1.)],n,start,sweep)

    def stripe(self, x,y,z,w,h,mat):
        self.face([(x-w*.5,y-h*.5,z),(x+w*.5,y-h*.5,z),(x+w*.5,y+h*.5,z),(x-w*.5,y+h*.5,z)],mat)

    def bolts(self, radius, count, z, size, mat=GOLD, start=0., slot=False):
        for a in circle(count, start):
            with self.at(*polar(radius,a),z,a*3):
                self.ring(size,size,0,size*.52,mat,n=6,full=False)
                if slot:
                    self.stripe(0,0,size*.27,size*1.3,size*.17,BLACK)

    def write(self, file):
        """归并硬表面共享顶点，写入引擎封装器读取的临时流。"""
        registry = {}
        vertices = []
        for row in self.verts:
            key = tuple(round(n, 5) for n in row)
            vertices.append(registry.setdefault(key,len(registry)))
        ids = array('I')
        for start in range(0,len(self.ids),3):
            tri = [vertices[i] for i in self.ids[start:start+3]]
            if len(set(tri)) == 3:
                ids.extend(tri)
        name = self.name.encode('ascii')
        file.write(struct.pack('<III', len(name), len(registry), len(ids)))
        file.write(name)
        for start,stop in [(0,3),(3,6),(6,8)]:
            data = array('f',(n for row in registry for n in row[start:stop]))
            data.tofile(file)
        ids.tofile(file)
        print(f'{self.name:<18} {len(registry):>7} vertices {len(ids)//3:>7} triangles')
