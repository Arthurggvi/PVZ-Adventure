"""米制倒角、扫掠、拱券与家具轮廓的共用几何。"""
import math
from itertools import product

from starter_gltf import add, cross, dot, mul, sub, unit
from starter_surfaces import REPEAT

AXES = ((1., 0., 0.), (0., 1., 0.), (0., 0., 1.))


def shade(factor, warm=0.):
    return (factor + warm, factor, factor - warm)


def quaternion_y(angle):
    return (0., math.sin(angle / 2), 0., math.cos(angle / 2))


def _paint(mesh, points, normal, finish, tint, material, origin, extent, longitudinal, uv_rect):
    if finish in REPEAT:
        mesh.face(points, normal, finish, tint=tint, material=material)
        return
    dominant = max(range(3), key=lambda axis: abs(normal[axis]))
    axes = [axis for axis in range(3) if axis != dominant]
    v = longitudinal if longitudinal in axes else max(axes, key=lambda axis: extent[axis])
    u = axes[0] if axes[1] == v else axes[1]
    u0, v0, u1, v1 = uv_rect
    uv = [(u0 + (u1 - u0) * (point[u] - origin[u]) / extent[u],
           v0 + (v1 - v0) * (point[v] - origin[v]) / extent[v]) for point in points]
    mesh.face(points, normal, finish, uv, tint, material)


def box(mesh, low, high, finish, bevel=0., tint=(1., 1., 1.), material="matte", longitudinal=1, uv_rect=(0., 0., 1., 1.)):
    """六个平面加斜边和角面；纵轴用于控制木纹方向。"""
    extent = sub(high, low)
    bevel = min(bevel, min(extent) * .46)
    if min(extent) < .0001:
        return
    center = mul(add(low, high), .5)
    half = mul(extent, .5)

    def point(signs, flush_axis):
        return tuple(center[axis] + signs[axis] * (half[axis] if axis == flush_axis else half[axis] - bevel)
                     for axis in range(3))

    cycle = ((-1, -1), (1, -1), (1, 1), (-1, 1))
    for axis, direction in enumerate(AXES):
        for side in (-1, 1):
            signs = [list(row) for row in cycle]
            for row in signs:
                row.insert(axis, side)
            points = [point(row, axis) for row in signs]
            _paint(mesh, points, mul(direction, side), finish, tint, material, low, extent, longitudinal, uv_rect)
    if bevel <= 0.:
        return
    for axis, direction in enumerate(AXES):
        first, second = [other for other in range(3) if other != axis]
        for sides in product((-1, 1), repeat=2):
            a, b = list(sides), list(sides)
            a.insert(axis, -1)
            b.insert(axis, 1)
            normal = add(mul(AXES[first], sides[0]), mul(AXES[second], sides[1]))
            points = (point(a, first), point(b, first), point(b, second), point(a, second))
            _paint(mesh, points, normal, finish, tint, material, low, extent, longitudinal, uv_rect)
    for signs in product((-1, 1), repeat=3):
        _paint(mesh, [point(signs, axis) for axis in range(3)], signs, finish, tint, material, low, extent, longitudinal, uv_rect)


def beam(mesh, start, end, width, depth, finish, tint=(1., 1., 1.), bevel=.018, axis=(0., 0., 1.)):
    """斜撑与檐口使用同一个有实体棱边的矩形木料。"""
    spine = sub(end, start)
    v = unit(spine)
    u = unit(cross(v, axis))
    w = cross(u, v)
    length = dot(spine, v)
    block = type(mesh)()
    box(block, (-width * .5, 0., -depth * .5), (width * .5, length, depth * .5),
        finish, bevel, tint, longitudinal=1)
    for material, (vertices, indices) in block.surfaces.items():
        dst, faces = mesh.surfaces.setdefault(material, ([], []))
        offset = len(dst)
        for x, y, z, nx, ny, nz, *surface in vertices:
            p = add(start, add(add(mul(u, x), mul(v, y)), mul(w, z)))
            normal = add(add(mul(u, nx), mul(v, ny)), mul(w, nz))
            dst.append((*p, *normal, *surface))
        faces.extend(index + offset for index in indices)


def extrude(mesh, profile, low, high, finish, tint=(1., 1., 1.), material="matte"):
    """沿局部 Z 挤出 XY 凸轮廓，用于连续墙带、木门和窗洞拱券。"""
    u0, v0 = (min(point[axis] for point in profile) for axis in range(2))
    u1, v1 = (max(point[axis] for point in profile) for axis in range(2))
    front = [(x, y, high) for x, y in profile]
    back = [(x, y, low) for x, y in profile]
    uv = None if finish in REPEAT else [((x - u0) / (u1 - u0), 1 - (y - v0) / (v1 - v0)) for x, y in profile]
    mesh.face(front, (0, 0, 1), finish, uv, tint, material)
    mesh.face(back, (0, 0, -1), finish, uv, tint, material)
    for i, (x, y) in enumerate(profile):
        j = (i + 1) % len(profile)
        normal = (profile[j][1] - y, x - profile[j][0], 0)
        mesh.face([back[i], back[j], front[j], front[i]], normal, finish,
                  ((0., 0.), (0., 1.), (1., 1.), (1., 0.)) if uv is not None else None, tint, material)


def lathe(mesh, start, end, rings, finish, tint=(1., 1., 1.), material="matte", sides=16):
    """rings 为轴向位置比例及半径。连续圆周法线保留机械件的金属轮廓。"""
    axis = unit(sub(end, start))
    u = unit(cross(axis, (1., 0., 0.) if abs(axis[0]) < .85 else (0., 1., 0.)))
    v = cross(axis, u)
    circles, normals = [], []
    for step, (along, radius) in enumerate(rings):
        previous = rings[max(0, step - 1)]
        following = rings[min(len(rings) - 1, step + 1)]
        slope = (previous[1] - following[1]) / max(.0001, (following[0] - previous[0]) * math.dist(start, end))
        center = add(start, mul(sub(end, start), along))
        radials = [add(mul(u, math.cos(i * math.tau / sides)), mul(v, math.sin(i * math.tau / sides))) for i in range(sides)]
        circles.append([add(center, mul(radial, radius)) for radial in radials])
        normals.append([unit(add(radial, mul(axis, slope))) for radial in radials])
    for ring, (lower, upper) in enumerate(zip(circles, circles[1:])):
        for i in range(sides):
            j = (i + 1) % sides
            uv = [(i / sides, rings[ring][0]), ((i + 1) / sides, rings[ring][0]),
                  ((i + 1) / sides, rings[ring + 1][0]), (i / sides, rings[ring + 1][0])]
            mesh.face((lower[i], lower[j], upper[j], upper[i]), sub(lower[i], start), finish, uv, tint, material,
                      (normals[ring][i], normals[ring][j], normals[ring + 1][j], normals[ring + 1][i]))
    for circle, outward in ((circles[0], mul(axis, -1.)), (circles[-1], axis)):
        mesh.face(circle, outward, finish, [(0.5 + .5 * math.cos(i * math.tau / sides), .5 + .5 * math.sin(i * math.tau / sides))
                                           for i in range(sides)], tint, material)


def cylinder(mesh, start, end, radius, finish, tint=(1., 1., 1.), material="matte", sides=14):
    lathe(mesh, start, end, ((0., radius * .89), (.12, radius), (.88, radius), (1., radius * .89)),
          finish, tint, material, sides)
