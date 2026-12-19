"""离线读取家具真实模型源；不向游戏导出三角网格或运行时扫描。"""
from collections import defaultdict
from importlib import import_module
from math import floor, ceil

from furniture_models import FURNITURE_BUILDERS, FurnitureMesh

FAMILIES = ("media", "household", "ambient", "decor", "building", "outdoor")
EPSILON = 0.00005  # 焊接、平面检测的米制容差。


def builders():
    """正式目录的编译入口；初始专用四个资源使用原定义。"""
    result = dict(FURNITURE_BUILDERS)
    for family in FAMILIES:
        result.update(import_module(f"catalog_{family}_models").BUILDERS)
    return result


def geometry(build):
    """返回与 compile_furniture 相同的底部中心、原始网格及实测包络。"""
    mesh = FurnitureMesh()
    build(mesh)
    parts = [mesh, *(part for _, part in mesh.parts.values())]
    points = [v[:3] for part in parts for vertices, _ in part.surfaces.values() for v in vertices]
    mins = tuple(min(p[i] for p in points) for i in range(3))
    maxs = tuple(max(p[i] for p in points) for i in range(3))
    origin = ((mins[0]+maxs[0])*.5, mins[1], (mins[2]+maxs[2])*.5)
    return origin, parts, points, tuple(b-a for a,b in zip(mins,maxs))


def horizontal_triangles(parts):
    """以几何面绕序识别真实朝上的水平三角形，排除垂直面和玻璃。"""
    result = defaultdict(list)
    for part in parts:
        for material, (vertices, indices) in part.surfaces.items():
            if material == "glass":
                continue
            for index in range(0, len(indices), 3):
                a,b,c = (vertices[indices[j]][:3] for j in range(index,index+3))
                if max(a[1],b[1],c[1])-min(a[1],b[1],c[1]) > EPSILON:
                    continue
                signed = (b[2]-a[2])*(c[0]-a[0])-(b[0]-a[0])*(c[2]-a[2])
                if signed > EPSILON*EPSILON:
                    result[round(a[1],4)].append((a,b,c))
    return result


def contains_xz(tri, x, z):
    """三角形内部或边界；不借用包络填补真实平面上的空洞。"""
    sides = [(b[0]-a[0])*(z-a[2])-(b[2]-a[2])*(x-a[0])
             for a,b in zip(tri, (*tri[1:],tri[0]))]
    return min(sides) >= -EPSILON**2 or max(sides) <= EPSILON**2


def verify_surface(planes, rect, height):
    """以实际水平面三角形核验作者定义的承托区域（5×5 探针）。"""
    triangles = planes.get(round(height,4), ())
    x0,z0,x1,z1 = rect
    for i in range(5):
        for j in range(5):
            x,z = x0+(x1-x0)*i/4,z0+(z1-z0)*j/4
            if not any(contains_xz(t,x,z) for t in triangles):
                raise ValueError(f"unsupported surface sample {(x,height,z)} in {rect}")


def component_boxes(parts, origin, transparent=False):
    """对源部件的焊接连通分量取局部包络，保留各实体之间的空隙。
    玻璃单独处理；平面给予 4mm 真实碰撞厚度。无运行时网格计算。
    """
    boxes = []
    for part in parts:
        parent, verts, ids = [], [], {}
        def index(point, plane):
            vertex = tuple(round(t,5) for t in point[:3])
            key = (plane, vertex)
            if key not in ids:
                ids[key] = len(parent)
                parent.append(len(parent))
                verts.append(vertex)
            return ids[key]
        def find(i):
            while parent[i] != i:
                parent[i] = parent[parent[i]]
                i = parent[i]
            return i
        for material,(vertices,indices) in part.surfaces.items():
            if (material == "glass") != transparent:
                continue
            for i in range(0,len(indices),3):
                triangle = [vertices[indices[j]][:3] for j in range(i,i+3)]
                # 不把共边的玻璃侧板、背板焊成实心柜体；平面分别成组。
                plane = None
                if transparent:
                    for axis in range(3):
                        if max(p[axis] for p in triangle)-min(p[axis] for p in triangle)<EPSILON:
                            plane=(axis,round(triangle[0][axis],4))
                            break
                a,b,c = (index(point,plane) for point in triangle)
                parent[find(b)] = find(a)
                parent[find(c)] = find(a)
        groups = defaultdict(list)
        for i, vertex in enumerate(verts):
            groups[find(i)].append(vertex)
        for points in groups.values():
            low = [min(p[i] for p in points)-origin[i] for i in range(3)]
            high = [max(p[i] for p in points)-origin[i] for i in range(3)]
            # 不把纯装饰的无体积标线变成实体；透明板本身具有实体。
            if not transparent and min(b-a for a,b in zip(low,high)) < .0002:
                continue
            if transparent:
                for i in range(3):
                    if high[i]-low[i] < .004:
                        low[i] -= .002
                        high[i] += .002
            # 毫米以下的导出误差向外舍入，不遗漏实际实体。
            boxes.append((tuple(floor(a*10000)/10000 for a in low),
                          tuple(ceil(b*10000)/10000 for b in high)))
    # 被较大包络完全覆盖的部件不重复登记；不跨空隙合并。
    ordered = sorted(set(boxes),key=lambda b:-volume(b))
    result = []
    for low,high in ordered:
        if not any(all(a<=c+EPSILON and b>=d-EPSILON for a,b,c,d in zip(lo,hi,low,high)) for lo,hi in result):
            result.append((low,high))
    return sorted(result)


def volume(box):
    """包络体积，只用于消除包含关系。"""
    low,high = box
    return (high[0]-low[0])*(high[1]-low[1])*(high[2]-low[2])


def contact_rect(points, origin, bounds):
    """底部 2cm 实物支承的保守包络；过小或偏心支承沿用完整占地。"""
    band = [p for p in points if p[1] <= origin[1] + min(.02,bounds[1]*.1)]
    if not band:
        return None
    low = [min(p[i] for p in band)-origin[i] for i in (0,2)]
    high = [max(p[i] for p in band)-origin[i] for i in (0,2)]
    if any(a>0 or b<0 for a,b in zip(low,high)):
        return None
    if (high[0]-low[0])*(high[1]-low[1]) < bounds[0]*bounds[2]*.25:
        return None
    return (*low, *high)
