"""导出海滨小屋所在的微缩镇区，沿用房间的米制原点。"""
import argparse
from bisect import bisect_right
from itertools import chain
from math import atan2, cos, exp, hypot, pi, sin, tau
from pathlib import Path
from random import Random
import struct

from starter_geometry import beam, box, cylinder, extrude
from starter_gltf import Mesh, Scene, mul, unit


FLOOR_HEIGHT = -.191
HOUSE_CLEARANCE = ((-6.65, -3.58, 7.65, 3.58), (-3.58, -7.62, 3.58, -2.81))
ROWS = (-59., -46., -34., -27., -23., -20.4, -18.3, -16.5, -14.8, -13.2, -11.7, -10.2,
        -8.84, -7.62, -6.41, -5.08, -3.58, -2.81, -1.45, 0., 1.48, 2.81, 3.58, 3.77,
        4.29, 5.28, 6.41, 7.77, 9.22, 10.73, 12.36, 14.12, 16.18, 18.17,
        20.65, 24., 29., 38., 48., 59.)
COLUMNS = (-59., -47., -34., -28., -24., -21.3, -19.31, -17.39, -15.43, -13.6, -11.87,
           -10.41, -9.13, -7.77, -6.65, -5.18, -3.58, -2.19, -.72, .57, 1.35, 2.13,
           3.58, 4.84, 6.19, 7.65, 8.93, 10.07, 11.39, 12.88, 14.42, 15.94, 17.65,
           19.51, 21.33, 23.46, 26.39, 30., 37., 47., 59.)
UP = (0., 1., 0.)

# 各节点记录 XZ 与半路宽。前方主街较宽，两侧支巷错开，后街顺着镇区地势收窄。
ROADS = (
    ((-27., 10.2, 1.76), (-19.7, 8.1, 1.94), (-13.4, 6.46, 2.00), (-8.8, 6.07, 1.95),
     (-4.0, 6.56, 2.09), (.44, 6.89, 2.49), (5.28, 6.57, 2.13), (9.54, 6.46, 1.98),
     (15.5, 7.77, 1.88), (21.7, 9.90, 1.8), (28.1, 13.1, 1.62)),
    ((-10.97, 6.23, 1.7), (-10.15, 2.63, 1.60), (-9.8, -.44, 1.50), (-9.42, -5.15, 1.51),
     (-8.97, -7.76, 1.41), (-6.77, -10.43, 1.62)),
    ((9.92, 6.58, 1.67), (10.54, 3.10, 1.39), (10.68, -.19, 1.57), (10.56, -4.64, 1.41),
     (9.14, -8.13, 1.41), (6.92, -10.59, 1.69)),
    ((-24.77, -14.37, 1.6), (-18.9, -12.7, 1.71), (-15.3, -11.58, 1.72),
     (-9.9, -10.48, 1.73), (-5.80, -10.63, 1.64), (-.87, -10.48, 1.68),
     (3.97, -10.83, 1.83), (8.57, -10.98, 1.66), (13.7, -11.94, 1.7),
     (21.5, -13.8, 1.52), (26.4, -16.45, 1.42)),
    ((-4.28, -11.23, 1.59), (-3.18, -15.98, 1.4), (-2.48, -19.66, 1.35), (-3.83, -24.26, 1.35)),
)
ROAD_SEGMENTS = tuple((a, b) for route in ROADS for a, b in zip(route, route[1:]))


def pigment(rgb):
    """把美术色样转换为 glTF 顶点色所需的线性值。"""
    channels = [int(rgb[i:i + 2], 16) / 255. for i in (0, 2, 4)]
    return tuple(value / 12.92 if value < .04045 else ((value + .055) / 1.055) ** 2.4
                 for value in channels)


GREEN = pigment("81895a")
DRY_GRASS = pigment("a3a875")
HOUSE_LAWN = pigment("92986c")
SAND = pigment("bd9f7b")
SAND_LIGHT = pigment("cdb391")
SLATE = pigment("8b8b7e")
LIMESTONE = pigment("b8ad97")
LEAF_DARK = pigment("52694a")
LEAF_LIGHT = pigment("8a9b59")
HEATHER = pigment("c0b47c")
WOOD = pigment("74634f")
PICKET = pigment("d9d2be")


def lerp(first, second, weight):
    return first + (second - first) * weight


def mix(first, second, weight):
    return tuple(lerp(a, b, weight) for a, b in zip(first, second))


def ease(low, high, value):
    t = min(1., max(0., (value - low) / (high - low)))
    return t * t * (3. - 2. * t)


def clearance_distance(x, z):
    return min(hypot(max(left - x, x - right, 0.), max(near - z, z - far, 0.))
               for left, near, right, far in HOUSE_CLEARANCE)


def grade_height(x, z):
    """扩建内沿用完成标高，远离家园后以缓丘托住街坊与树带。"""
    open_ground = ease(.45, 5.6, clearance_distance(x, z))
    northern = .57 * exp(-((x + 6.) / 23.) ** 2 - ((z + 19.) / 15.) ** 2)
    eastern = .34 * exp(-((x - 18.) / 13.) ** 2 - ((z - 1.) / 14.) ** 2)
    horizon = .71 * ease(17., 43., hypot(x, z))
    ripple = .065 * sin(x * .27 - z * .17) + .045 * cos(z * .39 + x * .19)
    return FLOOR_HEIGHT + open_ground * (northern + eastern + horizon + ripple)


def road_edge(x, z):
    """至街面外沿的有符号距离。节点之间以同一宽度曲线拼成一个连通面。"""
    closest = float("inf")
    for (x0, z0, w0), (x1, z1, w1) in ROAD_SEGMENTS:
        dx, dz = x1 - x0, z1 - z0
        t = min(1., max(0., ((x - x0) * dx + (z - z0) * dz) / (dx * dx + dz * dz)))
        closest = min(closest, hypot(x - x0 - t * dx, z - z0 - t * dz) - lerp(w0, w1, t))
    verge = .125 * sin(.89 * x + .37 * z) + .077 * cos(.57 * x - 1.64 * z)
    return max(closest + verge, .10 - clearance_distance(x, z))


def ground_color(x, z):
    """草地随街巷变浅，门槛至院门的浅灰铺面与同一地坪齐平。"""
    patch = .52 + .20 * sin(x * .28 + z * .17) + .15 * cos(z * .66 - x * .27)
    turf = mix(GREEN, DRY_GRASS, patch)
    turf = mix(HOUSE_LAWN, turf, ease(.25, 4.8, clearance_distance(x, z)))
    turf = mix(turf, SAND, .38 * (1. - ease(0., .78, road_edge(x, z))))
    entrance = ((1. - ease(.67, .89, abs(x - 1.35))) * ease(2.8, 3.1, z) * (1. - ease(3.63, 3.93, z)))
    return mix(turf, LIMESTONE, entrance * .68)


class TownGrade:
    """由同一批地形三角面承接街面和建筑底座。"""

    def __init__(self):
        self.heights = [[grade_height(x, z) for x in COLUMNS] for z in ROWS]

    def cells(self):
        """按照颜色和路面公用的绕序提供近似不等宽地块。"""
        for j, (near, far) in enumerate(zip(ROWS, ROWS[1:])):
            for i, (left, right) in enumerate(zip(COLUMNS, COLUMNS[1:])):
                a = (j, i)
                b = (j, i + 1)
                c = (j + 1, i + 1)
                d = (j + 1, i)
                faces = ((a, b, c), (a, c, d)) if (i + j) % 2 else ((a, b, d), (b, c, d))
                yield (left, near, right, far), faces

    def point(self, row, column):
        return COLUMNS[column], self.heights[row][column], ROWS[row]

    def build(self, mesh):
        colors = [[ground_color(x, z) for x in COLUMNS] for z in ROWS]
        normals = [[self.normal(x, z) for x in COLUMNS] for z in ROWS]
        for _, faces in self.cells():
            for face in faces:
                mesh.face([self.point(r, v) for r, v in face], UP, "plaster",
                          normals=[normals[r][v] for r, v in face], colors=[colors[r][v] for r, v in face])

    @staticmethod
    def normal(x, z):
        d = .03
        return unit((grade_height(x - d, z) - grade_height(x + d, z), 2 * d,
                     grade_height(x, z - d) - grade_height(x, z + d)))

    def top(self, x, z):
        x, z = min(COLUMNS[-1], max(COLUMNS[0], x)), min(ROWS[-1], max(ROWS[0], z))
        j = min(len(ROWS) - 2, bisect_right(ROWS, z) - 1)
        i = min(len(COLUMNS) - 2, bisect_right(COLUMNS, x) - 1)
        u = (x - COLUMNS[i]) / (COLUMNS[i + 1] - COLUMNS[i])
        v = (z - ROWS[j]) / (ROWS[j + 1] - ROWS[j])
        a, b = self.heights[j][i:i + 2]
        d, c = self.heights[j + 1][i:i + 2]
        if (i + j) % 2:
            return a * (1. - u) + b * (u - v) + c * v if u > v else a * (1. - v) + c * u + d * (v - u)
        return a * (1. - u - v) + b * u + d * v if u + v < 1. else b * (1. - v) + c * (u + v - 1.) + d * (1. - u)


def stone(mesh, ground, rng, x, z, width, depth, height, yaw, color, edge=.78):
    """圆磨碎石与石板都落在坡面，露出窄切面和不规则边缘。"""
    outline = ((-.47, -.40), (.26, -.50), (.51, -.22), (.47, .30), (.14, .50), (-.50, .34))
    along_x, along_z = cos(yaw), sin(yaw)
    upper = []
    lower = []
    for u, v in outline:
        u *= width * rng.uniform(.88, 1.08)
        v *= depth * rng.uniform(.87, 1.08)
        xx, zz = x + u * along_x - v * along_z, z + v * along_x + u * along_z
        base = ground.top(xx, zz)
        lower.append((xx, base - .024, zz))
        px, pz = lerp(x, xx, .91), lerp(z, zz, .91)
        upper.append((px, ground.top(px, pz) + height * rng.uniform(.89, 1.10), pz))
    mesh.face(upper, UP, "limestone", colors=[mul(color, rng.uniform(.90, 1.07)) for _ in outline])
    for i, a in enumerate(lower):
        j = (i + 1) % len(lower)
        normal = (a[0] + lower[j][0] - 2 * x, .14, a[2] + lower[j][2] - 2 * z)
        mesh.face([a, lower[j], upper[j], upper[i]], normal, "limestone", tint=mul(color, edge))


def grass_tuft(mesh, ground, rng, x, z, height, width):
    """一小丛草由朝向不同的窄叶组成，镜头侧转时仍有轮廓。"""
    base_color = mix(LEAF_DARK, LEAF_LIGHT, rng.uniform(.16, .71))
    for i in range(rng.randint(4, 7)):
        angle = tau * i / 6. + rng.uniform(-.39, .39)
        dx, dz = cos(angle), sin(angle)
        x0, z0 = x + dx * width * .11, z + dz * width * .11
        y0 = ground.top(x0, z0) - .012
        length = height * rng.uniform(.54, 1.04)
        lean = width * rng.uniform(.41, .82)
        rim = width * rng.uniform(.075, .113)
        lower = [(x0 - dz * rim, y0, z0 + dx * rim), (x0 + dz * rim, y0, z0 - dx * rim)]
        knee = (x0 + dx * lean * .37, y0 + length * .61, z0 + dz * lean * .37)
        upper = [(knee[0] - dz * rim * .50, knee[1], knee[2] + dx * rim * .50),
                 (knee[0] + dz * rim * .50, knee[1], knee[2] - dx * rim * .50)]
        tip = (x0 + dx * lean, y0 + length, z0 + dz * lean)
        mesh.face([lower[0], lower[1], upper[1], upper[0]], (dx, .32, dz), "plaster",
                  colors=[mul(base_color, .78), mul(base_color, .83), base_color, base_color])
        mesh.face([upper[0], upper[1], tip], (dx, .32, dz), "plaster",
                  colors=[base_color, base_color, mix(base_color, HEATHER, .38)])


def crown(mesh, rng, center, extents, layers, color, sides=9):
    """共用低面数的丘状轮廓。叶团、岛礁和远处树冠使用不同的高宽截面。"""
    x, y, z = center
    rx, ry, rz = extents
    angles = [tau * i / sides for i in range(sides)]
    irregular = [rng.uniform(.84, 1.12) for _ in angles]
    rings = []
    for height, width, shift in layers:
        rings.append([(x + rx * (shift + width * spread * cos(a)), y + ry * height,
                       z + rz * width * spread * sin(a)) for a, spread in zip(angles, irregular)])
    for k, (lower, upper) in enumerate(zip(rings, rings[1:])):
        for i, angle in enumerate(angles):
            j = (i + 1) % sides
            tint = mul(color, (.80 + .12 * k) * (.97 + .085 * cos(angle - .94)))
            mesh.face([lower[i], lower[j], upper[j], upper[i]],
                      (cos(angle + pi / sides), .4, sin(angle + pi / sides)), "plaster", tint=tint)
    mesh.face(rings[-1], UP, "plaster", tint=mul(color, 1.11))



def road_color(x, z, distance):
    grain = .57 + .15 * sin(.75 * x + .51 * z) + .15 * cos(.46 * x - .81 * z)
    sand = mix(SAND, SAND_LIGHT, grain)
    return mix(sand, SAND, .37 * ease(-.57, 0., distance))


def street_surface(mesh, ground):
    """沿地形三角面剪出相连的街面，所有交汇处共用同一材质和标高。"""
    edge = [[road_edge(x, z) for x in COLUMNS] for z in ROWS]
    for (left, near, right, far), faces in ground.cells():
        if right < -30. or left > 32. or far < -26. or near > 17.:
            continue
        for face in faces:
            polygon = [(ground.point(r, c), edge[r][c]) for r, c in face]
            visible = []
            for i, (current, distance) in enumerate(polygon):
                previous, previous_distance = polygon[i - 1]
                if (distance <= 0.) != (previous_distance <= 0.):
                    t = previous_distance / (previous_distance - distance)
                    visible.append((tuple(lerp(a, b, t) for a, b in zip(previous, current)), 0.))
                if distance <= 0.:
                    visible.append((current, distance))
            if len(visible) > 2:
                mesh.face([(x, y + .018, z) for (x, y, z), _ in visible], UP, "limestone",
                          normals=[ground.normal(x, z) for (x, _, z), _ in visible],
                          colors=[road_color(x, z, d) for (x, _, z), d in visible])


def doorstep(mesh, ground, rng):
    """三道薄石级接进门坪，小石缝只出现在阶外和街口。"""
    gray = pigment("b5ad9c")
    for x0, x1, z0, z1, top in ((.38, 2.32, 3.614, 4.67, -.150),
                                (.51, 2.19, 3.614, 4.16, -.096),
                                (.60, 2.10, 3.614, 3.922, -.042)):
        box(mesh, (x0, FLOOR_HEIGHT - .051, z0), (x1, top, z1),
            "limestone", .016, gray, longitudinal=0)
        joints = (x0, x0 + (x1 - x0) * .30, x0 + (x1 - x0) * .62, x1)
        for i, (left, right) in enumerate(zip(joints, joints[1:])):
            front = z1 - .007 + rng.uniform(-.004, .004)
            box(mesh, (left + .013, top - .002, z0 + .015),
                (right - .008, top + .012, front), "limestone",
                .005, mul(gray, rng.uniform(.96, 1.10)), longitudinal=0)
    for x, z, width, depth, heading in (
            (.46, 4.86, .56, .31, .04), (1.09, 4.88, .51, .36, -.11),
            (1.74, 4.88, .62, .31, .12), (2.17, 5.08, .42, .28, -.10),
            (.74, 5.28, .46, .29, .07), (1.36, 5.30, .55, .29, -.06),
            (-8.79, 5.25, .65, .40, .2), (-8.31, 5.10, .43, .36, -.13),
            (-8.13, 5.55, .44, .33, -.11), (8.69, 5.61, .50, .33, .22),
            (9.29, 5.38, .47, .31, .17), (9.43, 6.03, .55, .29, -.08),
            (-4.75, -10.65, .59, .31, -.08), (-4.19, -10.61, .55, .33, .15),
            (-4.38, -10.97, .55, .33, .07), (5.19, -11.35, .38, .40, -.32)):
        sand_gray = mix(SAND, gray, rng.uniform(.37, .64))
        stone(mesh, ground, rng, x, z, width, depth, .025, heading, sand_gray, edge=.92)


def move_mesh(mesh, source, origin, yaw):
    x, y, z = origin
    c, s = cos(yaw), sin(yaw)
    for material, (vertices, indices) in source.surfaces.items():
        dst, triangles = mesh.surfaces.setdefault(material, ([], []))
        base = len(dst)
        dst.extend((x + px * c - pz * s, y + py, z + px * s + pz * c,
                    nx * c - nz * s, ny, nx * s + nz * c, *rest)
                   for px, py, pz, nx, ny, nz, *rest in vertices)
        triangles.extend(base + index for index in indices)


def fence(mesh, ground, rng, first, last, height=.65):
    """白栅的门口留空，板条与横档跟随这一小段实际地势。"""
    x, z = first
    dx, dz = last[0] - x, last[1] - z
    length = hypot(dx, dz)
    yaw = atan2(dz, dx)
    for h in (.225, .442):
        y0, y1 = ground.top(*first) + h, ground.top(*last) + h
        beam(mesh, (x, y0, z), (last[0], y1, last[1]), .055, .073,
             "timber", mul(PICKET, .83), 0., axis=UP)
    count = round(length / .29)
    for n in range(count + 1):
        px, pz = x + dx * n / count, z + dz * n / count
        base = ground.top(px, pz)
        picket = Mesh()
        if n in (0, count) or n % 7 == 0:
            extrude(picket, [(-.077, -.031), (.077, -.031), (.077, height - .031),
                             (.033, height + .012), (-.032, height + .012), (-.077, height - .031)],
                    -.062, .059, "timber", PICKET)
        else:
            tip = height - rng.uniform(.033, .074)
            extrude(picket, [(-.051, -.013), (.051, -.013), (.051, tip - .088),
                             (0., tip), (-.051, tip - .088)], -.026, .027,
                    "timber", mul(PICKET, rng.uniform(.89, 1.02)))
        move_mesh(mesh, picket, (px, base, pz), yaw)


def green_border(mesh, ground, rng, x, z, length, girth, height, angle, count):
    """不规则深浅叶团在短栅外铺成连续绿边，草叶只从脚边探出。"""
    c, s = cos(angle), sin(angle)
    profile = ((0., .77, .0), (.37, 1., -.07), (1., .24, .04))
    for i in range(count):
        u = length * (i / (count - 1) - .5)
        v = rng.uniform(-.09, .087)
        xx, zz = x + u * c - v * s, z + u * s + v * c
        y = ground.top(xx, zz)
        tint = mix(LEAF_DARK, LEAF_LIGHT, rng.uniform(.42, .79))
        reach = rng.uniform(.82, 1.08)
        crown(mesh, rng, (xx, y - .043, zz), (girth * reach, height * reach, girth * .83),
              profile, tint, sides=7)
        if i == 1:
            ux, uz = xx - s * girth * .52, zz + c * girth * .52
            low = ground.top(ux, uz)
            crown(mesh, rng, (ux, low - .019, uz), (girth * .73, height * .56, girth * .72),
                  profile, mix(tint, LEAF_LIGHT, .35), sides=6)
        offset = girth * rng.uniform(.81, 1.14)
        gx, gz = xx - s * offset, zz + c * offset
        if i % 2 == 0:
            grass_tuft(mesh, ground, rng, gx, gz, height * .57, girth * .45)
        if i in (1, count - 2):
            for tip in (-.071, .062):
                px, pz = gx + tip * c, gz + tip * s
                py = ground.top(px, pz) + .097
                mesh.face([(px - .024, py, pz), (px + .018, py + .024, pz + .008),
                           (px + .025, py, pz + .013)], (0., 1., .5), "plaster", tint=HEATHER)


def yard_verge(mesh, ground, rng):
    fence(mesh, ground, rng, (-5.78, 4.32), (.28, 4.28), .65)
    fence(mesh, ground, rng, (2.43, 4.28), (6.01, 4.27), .64)
    fence(mesh, ground, rng, (-7.61, -4.33), (-7.59, -7.10), .62)
    fence(mesh, ground, rng, (8.62, 1.16), (8.74, -1.92), .60)
    for patch in ((-4.56, 4.21, 1.76, .337, .48, .08, 5), (-2.27, 4.17, 1.32, .33, .53, -.04, 4),
                  (-.54, 4.16, .71, .261, .40, .08, 3), (3.56, 4.21, 1.48, .335, .47, .08, 5),
                  (5.67, 4.18, 1.18, .329, .50, .12, 4), (-7.7, -.01, 2.02, .39, .51, -1.3, 5),
                  (-7.63, -4.19, 1.56, .44, .52, .63, 5), (-6.06, -7.46, 1.24, .34, .59, .51, 4),
                  (-3.12, -8.62, 1.36, .35, .51, .16, 4), (1.39, -8.66, 1.55, .43, .52, .21, 4),
                  (5.41, -6.89, 1.19, .322, .54, .53, 4), (8.65, -.31, 1.41, .31, .47, 1.59, 4),
                  (8.42, 2.53, 1.48, .36, .53, 1.36, 4)):
        green_border(mesh, ground, rng, *patch)
    for x, z, w, d, h in ((-7.69, -4.68, .57, .38, .13), (-7.52, -5.02, .33, .27, .074),
                          (-4.17, 4.53, .33, .24, .064), (4.25, 4.53, .42, .34, .10),
                          (5.72, -7.31, .51, .35, .084), (8.11, 2.63, .47, .36, .093)):
        stone(mesh, ground, rng, x, z, w, d, h, rng.uniform(-.9, .9), mix(SLATE, LIMESTONE, .34))


def house_window(mesh, x, y, z, direction, width, height, lining, shutters):
    center = y + height * .5
    arch = .11
    sill = pigment("bcb19c")
    glass = pigment("677973")
    z0, z1 = sorted((z - .014 * direction, z + .068 * direction))
    outline = [(x - width / 2, y), (x + width / 2, y), (x + width / 2, y + height - arch),
               (x + width * .33, y + height - .02), (x - width * .34, y + height),
               (x - width / 2, y + height - arch)]
    extrude(mesh, outline, z0, z1, "plaster", lining)
    for left, bottom, right, top, toward, tint in (
            (x - width * .41, y + .089, x + width * .41, y + height - .094, .074, glass),
            (x - .026, y + .06, x + .025, y + height - .075, .076, sill),
            (x - width * .41, center - .020, x + width * .41, center + .023, .077, sill)):
        pane = z + toward * direction
        mesh.face([(left, bottom, pane), (right, bottom, pane), (right, top, pane), (left, top, pane)],
                  (0., 0., direction), "porcelain", tint=tint)
    a, b = sorted((z - .010 * direction, z + .115 * direction))
    box(mesh, (x - width * .62, y - .032, a), (x + width * .62, y + .044, b),
        "limestone", tint=sill)
    if shutters:
        for sign in (-1., 1.):
            side = x + sign * width * .61
            box(mesh, (side - .088, y + .030, z0), (side + .088, y + height - .061, z1),
                "timber", tint=pigment("8d7967"))


def cottage(mesh, ground, rng, x, z, width, depth, eave, rise, angle, wall, roof, hip=False, details=True):
    """错开门和屋脊，檐部也真实成形。从街道两边观察时可见不同正反立面。"""
    part = Mesh()
    w, d = width * .5, depth * .5
    roof_w, roof_d = w + .14, d + .14
    ridge = eave + rise
    ridge_w = roof_w * (.62 if hip else 1.)
    box(part, (-w - .028, -.12, -d - .035), (w + .028, .226, d + .035),
        "limestone", .013 if details else 0., mix(SLATE, LIMESTONE, .59))
    box(part, (-w, .17, -d), (w, eave + .016, d), "plaster", tint=wall)
    for side in (-1., 1.):
        xx = side * w
        if not hip:
            part.face([(xx, eave - .009, -d), (xx, eave - .009, d), (xx, ridge - .012, 0.)],
                      (side, 0., 0.), "plaster", tint=wall)
        else:
            a = side * roof_w
            part.face([(a, eave, -roof_d), (a, eave, roof_d), (side * ridge_w, ridge, 0.)],
                      (side, 1., 0.), "plaster", tint=mul(roof, .91))
        shell = [(-ridge_w, ridge, 0.), (ridge_w, ridge, 0.),
                 (roof_w, eave, side * roof_d), (-roof_w, eave, side * roof_d)]
        part.face(shell, (0., 1., .4 * side), "plaster", tint=mul(roof, 1. if side > 0. else .87))
        part.face([shell[2], shell[3], (-roof_w, eave - .084, side * roof_d),
                   (roof_w, eave - .084, side * roof_d)], (0., 0., side), "timber", tint=WOOD)
        if details:
            for stripe in range(5):
                a, b = .071 + stripe * .177, .204 + stripe * .177
                roof_a, roof_b = lerp(ridge_w, roof_w, a), lerp(ridge_w, roof_w, b)
                for t in range(7):
                    if (t + 2 * stripe) % 4 == 0:
                        continue
                    f = .025 + .131 * (t + .28 * (stripe % 2))
                    g = f + rng.uniform(.082, .118)
                    strip = [((-1. + 2. * u) * r, lerp(ridge, eave, v) + .010, side * v * roof_d)
                             for u, v, r in ((f, a, roof_a), (g, a, roof_a), (g, b, roof_b), (f, b, roof_b))]
                    part.face(strip, (0., 1., .4 * side), "plaster", tint=mul(roof, rng.uniform(.81, 1.12)))
    beam(part, (-ridge_w, ridge + .009, 0.), (ridge_w, ridge + .009, 0.), .125, .066,
         "plaster", mul(roof, .84), .008 if details else 0., axis=UP)
    if details:
        trim = mix(wall, LIMESTONE, .32)
        for side in (-1, 1):
            house_window(part, side * width * .275, .93, d, 1., .67, .95, trim, not hip)
        house_window(part, -.19 * width, .96, -d, -1., .64, .92, trim, False)
        door_x = -.05 + (.23 if hip else -.23)
        extrude(part, [(door_x - .45, .208), (door_x + .45, .208),
                      (door_x + .45, 1.66), (door_x + .28, 1.88), (door_x - .28, 1.88), (door_x - .45, 1.66)],
                d - .02, d + .121, "limestone", trim)
        box(part, (door_x - .327, .226, d + .117), (door_x + .327, 1.615, d + .137),
            "timber", .008, pigment("827a63"))
        for y, away in ((.12, .33), (.22, .20)):
            box(part, (door_x - .57, -.078, d), (door_x + .57, y, d + away),
                "limestone", .010 if y > .15 else 0., mix(SLATE, LIMESTONE, .73))
        for side in (-1., 1.):
            q = side * (w - .061)
            for i in range(3):
                y = .237 + .19 * (i if side < 0. else i + 1)
                box(part, (q - .13, y, d - .003), (q + .13, y + .09, d + .020),
                    "limestone", tint=mul(trim, .90 + .039 * i))
        if not hip:
            xx = w * (1. if angle >= 0. else -1.)
            a, b = sorted((xx, xx + .033 * (1. if angle >= 0. else -1.)))
            box(part, (a, eave + .20, -.17), (b, eave + .60, .17),
                "porcelain", tint=pigment("6d786e"))
        if hip or rise < 1.1:
            k = w * .44
            box(part, (k - .149, ridge - .58, -d * .54), (k + .149, ridge + .19, -.52 * d + .21),
                "plaster", tint=mul(roof, .82))
            box(part, (k - .177, ridge + .141, -d * .54 - .021), (k + .177, ridge + .240, -.52 * d + .23),
                "limestone", .011, trim)
    c, s = cos(angle), sin(angle)
    y = min(ground.top(x + u * c - v * s, z + u * s + v * c)
            for u in (-w, w) for v in (-d, d))
    move_mesh(mesh, part, (x, y, z), angle)


def broadleaf(mesh, ground, rng, x, z, height, size, color, distant=False):
    """主枝藏在相互咬合的阔叶团中。远树简化枝干、保留叶缘的大轮廓。"""
    y = ground.top(x, z)
    profile = ((0., .72, .06), (.27, 1., -.03), (.67, .83, -.07), (1., .31, -.11))
    simple_profile = ((0., .73, .07), (.38, 1., -.05), (1., .38, -.11))
    lean = rng.uniform(-.19, .18)
    if not distant:
        elbow = (x + lean * .48, y + height * .40, z + .06)
        joint = (x + lean, y + height * .61, z)
        cylinder(mesh, (x, y - .065, z), elbow, .127 * size, "timber", WOOD, sides=6)
        beam(mesh, elbow, joint, .151 * size, .148 * size, "timber", mul(WOOD, .93), 0.)
        for side in (-1., 1.):
            beam(mesh, elbow, (x + lean + side * .66 * size, y + height * .64, z + side * .21),
                 .092 * size, .089 * size, "timber", WOOD, 0.)
        lobes = ((-.72, .43, .28, .75, .49), (.57, .42, -.24, .75, .50),
                 (-.10, .44, -.48, .77, .53), (.14, .59, .09, .74, .49),
                 (.37, .49, .54, .68, .46))
    else:
        lobes = ((-.45, .04, -.06, .91, .85), (.47, .12, .16, .92, .84))
    for dx, by, dz, radius, top in lobes:
        tint = mix(color, LEAF_LIGHT, rng.uniform(.09, .34))
        crown(mesh, rng, (x + (lean + dx) * size, y + height * by, z + dz * size),
              (radius * size, height * top, radius * size * .92),
              simple_profile if distant or radius < .70 else profile, tint, sides=7)


def town_blocks(mesh, ground, rng):
    # 刻意用岗巷、转角小屋及林间空档打断屋脊，不按环形等距排房。
    roofs = (
        (-13.04, -.96, 4.10, 3.35, 2.61, 1.04, -1.39, "c7b393", "ac6c54", False),
        (-14.06, -6.05, 3.45, 2.84, 2.47, 1.03, -1.73, "d0c0a5", "a86855", True),
        (-13.57, 3.76, 3.22, 2.87, 2.39, .97, -1.61, "c4b397", "985f4b", False),
        (-6.71, -14.50, 3.75, 3.16, 2.48, 1.07, .22, "d1c0a4", "ac765b", False),
        (.81, -15.38, 4.40, 3.48, 2.73, 1.19, -.14, "c9b79a", "a46b51", True),
        (6.51, -14.97, 3.89, 3.20, 2.66, 1.23, .32, "c3b9a4", "a4634c", False),
        (13.43, -8.94, 3.84, 3.21, 2.58, 1.19, 1.04, "cbb797", "aa7459", True),
        (14.75, -3.53, 4.31, 3.23, 2.73, 1.13, 1.54, "d1c2a7", "a46b54", False),
        (15.38, 2.45, 3.60, 2.86, 2.52, .99, 1.71, "c3b297", "ad7156", True),
        (9.32, 12.29, 3.67, 3.18, 2.43, .96, 2.82, "ccbea1", "a87156", False),
        (-9.07, 11.95, 3.94, 3.23, 2.54, 1.08, -2.84, "cbbda1", "a36b50", True),
    )
    for x, z, w, d, h, rise, angle, stone_color, tiles, hip in roofs:
        cottage(mesh, ground, rng, x, z, w, d, h, rise, angle, pigment(stone_color), pigment(tiles), hip)
    far_roofs = ((-19.4, -1.29, .1), (-22.5, -9.0, -.11), (-16.7, -16.29, .23),
                 (-10.1, -21.44, -.13), (3.96, -21.26, .29), (13.35, -18.2, -.34),
                 (19.94, -8.9, .25), (22.0, 3.42, -.28), (18.4, 12.34, -.45),
                 (3.12, 18.92, .15), (-4.94, 17.37, -.47), (-17.31, 13.82, .41))
    for i, (x, z, yaw) in enumerate(far_roofs):
        wall = mix(pigment("beb5a0"), pigment("cebea1"), .33 + .14 * (i % 3))
        tile = mix(pigment("855e4f"), pigment("a87760"), .22 + .16 * (i % 3))
        cottage(mesh, ground, rng, x, z, 3.24 + .59 * (i % 3), 2.7 + .44 * (i % 3),
                2.44 + .17 * (i % 4), .9 + .14 * (i % 3), yaw, wall, tile, bool(i % 2), details=False)


def town_trees(mesh, ground, rng):
    trees = ((-11.94, -8.75, 3.93, 1.40), (-13.14, 7.7, 3.78, 1.26),
             (-11.40, 4.35, 3.42, 1.11), (-8.18, -10.12, 3.81, 1.34),
             (-4.82, -13.51, 4.27, 1.37), (3.60, -13.19, 3.86, 1.37),
             (10.01, -11.55, 4.11, 1.52), (12.80, -.55, 3.91, 1.34),
             (13.03, 5.95, 3.82, 1.21), (12.27, 9.82, 4.23, 1.48),
             (6.09, 11.86, 3.68, 1.20), (-4.25, 11.21, 3.75, 1.23),
             (-10.68, 10.12, 3.64, 1.29), (-16.15, -6.97, 4.33, 1.45))
    for x, z, height, size in trees:
        color = mix(LEAF_DARK, pigment("788b51"), rng.uniform(.24, .65))
        broadleaf(mesh, ground, rng, x, z, height, size, color)
    horizon = ((-23., -3.), (-22.3, 5.85), (-24., 10.8), (-19.2, -16.2),
               (-16.28, -19.44), (-12.79, -22.33), (-5.54, -25.31), (1.2, -24.73),
               (7.5, -23.05), (13.98, -21.86), (18.91, -17.2), (22.25, -13.75),
               (24.82, -6.12), (23.77, -.67), (23.86, 7.43), (21.56, 13.12),
               (16.66, 16.34), (10.89, 17.65), (5.1, 22.14), (-1.87, 20.26),
               (-7.59, 18.9), (-14.33, 17.1), (-22.35, 14.92))
    for x, z in horizon:
        color = mix(pigment("617553"), LEAF_LIGHT, rng.uniform(.14, .48))
        broadleaf(mesh, ground, rng, x, z, rng.uniform(2.99, 4.32),
                  rng.uniform(1.75, 2.83), color, distant=True)
    for x, z, length, angle in ((-11.91, -4.11, 1.84, -.2), (-10.59, -11.83, 1.88, .34),
                                 (3.79, -12.28, 1.74, -.15), (12.88, 4.66, 1.62, .21),
                                 (7.37, 10.64, 1.52, -.27), (-10.43, 8.47, 1.63, -.30)):
        green_border(mesh, ground, rng, x, z, length, .39, .62, angle, 4)


class BackdropScene(Scene):
    """共用 GLB 容器与节点格式，仅存坐标、法线和紧凑顶点色。"""

    def __init__(self):
        super().__init__("CoastalLandscape")
        for key in ("images", "textures", "samplers"):
            self.doc.pop(key)
        self.doc["materials"] = [{
            "name": "CoastalVertexColor",
            "doubleSided": True,
            "pbrMetallicRoughness": {
                "baseColorFactor": [1., 1., 1., 1.],
                "metallicFactor": 0.,
                "roughnessFactor": .94,
            },
        }]

    def mesh(self, name, mesh):
        vertices = []
        indices = []
        found = {}
        for surface, (source, triangles) in mesh.surfaces.items():
            if surface != "matte":
                raise ValueError(f"Unexpected backdrop material {surface}")
            for index in triangles:
                vertex = source[index]
                color = tuple(round(255 * value) for value in vertex[8:11])
                key = (*vertex[:6], *color)
                if key not in found:
                    found[key] = len(vertices)
                    vertices.append(key)
                indices.append(found[key])
        if not vertices or len(vertices) >= 65536:
            raise ValueError(f"Unexpected geometry size for {name}")
        positions = self.float_channel(vertices, 0)
        normals = self.float_channel(vertices, 3)
        colors = self._access(bytes(value for vertex in vertices for value in (*vertex[6:], 255)),
                              5121, "VEC4", len(vertices), 34962)
        self.doc["accessors"][colors]["normalized"] = True
        self.doc["accessors"][positions].update(
            min=[min(column) for column in zip(*(v[:3] for v in vertices))],
            max=[max(column) for column in zip(*(v[:3] for v in vertices))])
        elements = self._access(struct.pack(f"<{len(indices)}H", *indices), 5123, "SCALAR", len(indices), 34963)
        attributes = {"POSITION": positions, "NORMAL": normals, "COLOR_0": colors}
        result = len(self.doc["meshes"])
        self.doc["meshes"].append({"name": name, "primitives": [{"attributes": attributes, "indices": elements, "material": 0}]})
        self.triangles.append(len(indices) // 3)
        return result

    def float_channel(self, vertices, start):
        values = chain.from_iterable(v[start:start + 3] for v in vertices)
        return self._access(struct.pack(f"<{len(vertices) * 3}f", *values), 5126, "VEC3", len(vertices), 34962)


def build_backdrop():
    rng = Random(86319)
    ground = TownGrade()
    meshes = {name: Mesh() for name in ("Ground", "Verge", "Walkway", "Landmarks")}
    ground.build(meshes["Ground"])
    yard_verge(meshes["Verge"], ground, rng)
    street_surface(meshes["Walkway"], ground)
    doorstep(meshes["Walkway"], ground, rng)
    town_blocks(meshes["Landmarks"], ground, rng)
    town_trees(meshes["Landmarks"], ground, rng)
    scene = BackdropScene()
    for name, geometry in meshes.items():
        scene.node(name, mesh=geometry)
    return scene


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="输出 GLB 路径")
    output = parser.parse_args().output
    scene = build_backdrop()
    if sum(scene.triangles) >= 25_000 or len(scene.binary) >= 1_390_000:
        raise ValueError("Backdrop exceeds its mesh budget")
    output.parent.mkdir(parents=True, exist_ok=True)
    scene.write(output)


if __name__ == "__main__":
    main()
