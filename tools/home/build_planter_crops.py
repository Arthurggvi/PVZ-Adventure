"""生成陶盆的米制土层、共用幼苗和金盏花；位置相对 PotInterior。"""

import math
import random
from pathlib import Path

from starter_gltf import Mesh, Scene, add, cross, dot, mul, sub, unit

UP = (0., 1., 0.)
SOIL_LEVEL = .235
SOIL_EDGE = .222
OUTPUT = Path(__file__).resolve().parents[2] / "assets/home/models/starter/planter_crops.glb"
# GLB 的材质保留编辑意义。花瓣外圈与近花心各有一个染色槽。
FINISHES = ("matte", "satin", "glass", "oak")
MATERIALS = (
    ("Soil and stems", .89, False),
    ("Leaf blades", .74, True),
    ("Marigold outer petals", .84, True),
    ("Marigold inner petals", .77, True),
)


def linear(hex_color):
    """把手绘 sRGB 色板转换为 GLB 顶点色所需的线性色。"""
    rgb = (int(hex_color[i:i+2], 16) / 255 for i in (0, 2, 4))
    return tuple(c / 12.92 if c <= .04045 else ((c + .055) / 1.055) ** 2.4 for c in rgb)


def mix(a, b, amount):
    amount = max(0., min(amount, 1.))
    return add(mul(a, 1. - amount), mul(b, amount))


EARTH_DARK = linear("3c2118")
EARTH_LIGHT = linear("72503a")
STEM_DARK = linear("3d692c")
STEM_LIGHT = linear("7d9b47")
LEAF_DARK = linear("27603a")
LEAF_LIGHT = linear("6f9b43")
LEAF_VEIN = linear("a5b86b")
PETAL_ROOT = linear("9b5730")
PETAL_FACE = linear("fae6b8")
PETAL_LIGHT = linear("fff8e2")


def patch(mesh, finish, sample, row_count, column_count):
    """将 [0,1]² 上的曲面采样为共享顶点网格，导数给出连续法线。"""
    vertices, indices = mesh.surfaces.setdefault(finish, ([], []))
    first = len(vertices)
    stride = column_count + 1
    for row in range(row_count + 1):
        u = row / row_count
        for column in range(column_count + 1):
            v = column / column_count
            position, color = sample(u, v)
            along = sub(sample(min(1., u + .001), v)[0], sample(max(0., u - .001), v)[0])
            across = sub(sample(u, min(1., v + .001))[0], sample(u, max(0., v - .001))[0])
            normal = unit(cross(across, along))
            vertices.append((*position, *normal, u, v, *color))
    for row in range(row_count):
        for column in range(column_count):
            a = first + row * stride + column
            b = a + stride
            indices.extend((a, a + 1, b + 1, a, b + 1, b))


def arc(start, bend, end, amount):
    return mix(mix(start, bend, amount), mix(bend, end, amount), amount)


def tube(mesh, start, bend, end, lower, upper, rows=7, columns=9, colors=(STEM_DARK, STEM_LIGHT)):
    """有弧度的收尖实心茎；端头由土层、叶片或花萼搭接。"""
    reference = (0., 0., 1.) if abs(dot(unit(sub(end, start)), (0., 0., 1.))) < .9 else (1., 0., 0.)

    def sample(u, v):
        center = arc(start, bend, end, u)
        tangent = unit(sub(mix(bend, end, u), mix(start, bend, u)))
        first = unit(cross(tangent, reference))
        second = cross(tangent, first)
        direction = add(mul(first, math.cos(math.tau * v)), mul(second, math.sin(math.tau * v)))
        radius = lower * (1. - u) + upper * u
        color = mix(colors[0], colors[1], .20 + .45 * u + .17 * math.cos(math.tau * v))
        return add(center, mul(direction, radius)), color

    patch(mesh, "matte", sample, rows, columns)


def ellipsoid(mesh, center, radii, up, finish, colors, rows, columns):
    """圆实的种壳、花萼和花心底，指定短轴朝向。"""
    side = unit(cross(up, (0., 0., 1.)))
    forward = cross(up, side)

    def sample(u, v):
        latitude = (u - .5) * (math.pi - .002)
        azimuth = math.tau * v
        x = math.cos(latitude) * math.cos(azimuth)
        y = math.sin(latitude)
        z = math.cos(latitude) * math.sin(azimuth)
        ripple = 1. + .034 * math.cos(azimuth * 6. + latitude * 3.)
        offset = add(add(mul(side, x * radii[0] * ripple), mul(up, y * radii[1])), mul(forward, z * radii[2] * ripple))
        return add(center, offset), mix(colors[0], colors[1], u * .85 + x * .15)

    patch(mesh, finish, sample, rows, columns)


def soil():
    """浅碗面略微隆起，坡脚搭接内壁，米制高度低于现有陶唇约九厘米。"""
    result = Mesh()

    def sample(u, v):
        angle = math.tau * v
        radius = .0003 + u * (SOIL_EDGE - .0003)
        ripples = (.0019 * math.sin(angle * 6. + u * 7.) + .0012 * math.cos(angle * 12. - u * 14.)) * min(u * 3., 1.)
        y = SOIL_LEVEL - .009 * u ** 3 + ripples
        variation = .32 + .22 * math.sin(angle * 5. + u * 25.) * u + .13 * math.sin(angle * 13. - u * 29.) * u
        return (math.cos(angle) * radius, y, math.sin(angle) * radius), mix(EARTH_DARK, EARTH_LIGHT, variation)

    patch(result, "matte", sample, 10, 52)
    rng = random.Random(2339)
    for _ in range(130):
        angle = rng.uniform(0., 1.)
        radius = math.sqrt(rng.uniform(.008, .986)) * .97
        center, _ = sample(radius, angle)
        size = rng.uniform(.0022, .0095)
        height = rng.uniform(.0011, .0057)
        corners = [add(center, (size * math.cos(turn * math.tau / 5.),
                                -.002, size * math.sin(turn * math.tau / 5.))) for turn in range(5)]
        crown = add(center, (size * .14, height, 0.))
        # 细碎有棱的土粒用随机分布，亮屑集中在近景能看清的尺寸。
        color = mix(EARTH_DARK, linear("a07852"), rng.uniform(.26, .74))
        for i in range(5):
            result.face((corners[i], corners[(i + 1) % 5], crown), UP, "porcelain",
                        tint=mul(color, .75 + .25 * rng.random()))
    return result


def seeds():
    """三颗暖色种粒略露于土面，两端顺着各自倾斜的种壳。"""
    result = Mesh()
    for (x, z, tilt, size) in ((-.043, -.008, -.59, .023), (.032, .016, .73, .026), (.006, -.049, -.2, .017)):
        up = unit((math.sin(tilt) * .5, 1., math.cos(tilt) * .34))
        ellipsoid(result, (x, .242, z), (size, size * .48, size * .62), up, "matte",
                  (linear("73513a"), linear("e6bc77")), 7, 12)
    return result


def blade(mesh, start, direction, length, width, rise, serration, shade=0.):
    """有主叶脉、拱面与锯齿轮廓的叶片；[rise] 调节叶尖高度。"""
    axis = unit((direction[0], 0., direction[2]))
    side = cross(axis, UP)

    def sample(u, v):
        edge = v * 2. - 1.
        width_profile = max(.014, math.sin(math.pi * u) ** .78 * (1.13 - .32 * u))
        teeth = 1. - serration * abs(edge) * abs(math.sin(u * math.pi * 8. + .5))
        arch = rise * u + .23 * length * math.sin(math.pi * u)
        cup = - .42 * width * edge * edge * width_profile + edge * width * (u - .4) * .30
        point = add(start, add(mul(axis, u * length), add(mul(side, edge * width * width_profile * teeth), (0., arch + cup, 0.))))
        painter = .26 + .33 * u + .11 * math.sin(u * 33. - abs(edge) * 9.) + shade
        color = mix(LEAF_DARK, LEAF_LIGHT, painter - .14 * abs(edge))
        color = mix(color, LEAF_VEIN, .62 * (1. - abs(edge)) ** 30 * math.sin(math.pi * u) ** .45)
        return point, color

    patch(mesh, "satin", sample, 12 if serration > 0. else 8, 6)


def sprout(leafy):
    """初芽为双子叶，大叶期保留同一弯茎姿态并长出侧叶。"""
    result = Mesh()
    top = (.026, .542 if leafy else .409, .008)
    tube(result, (0., SOIL_LEVEL - .017, 0.), (-.029, .343, .007), top, .014 if leafy else .011, .007)
    if not leafy:
        blade(result, top, (-.91, 0., -.35), .103, .041, .028, 0., .14)
        blade(result, top, (.89, 0., .66), .124, .044, .043, 0., .24)
        return result
    for (origin, direction, length, width, rise) in (
            ((-.007, .335, .003), (-.82, 0., .56), .163, .043, .044),
            ((.003, .408, .007), (.82, 0., -.63), .191, .058, .065),
            ((.012, .461, .009), (-.73, 0., -.52), .174, .056, .072),
            ((.018, .494, .009), (.58, 0., .86), .168, .053, .041),
            (top, (-.36, 0., .9), .095, .032, .064),
            (top, (.52, 0., -.83), .093, .030, .046)):
        blade(result, origin, direction, length, width, rise, .12, .08)
    return result


def compound_leaf(mesh, base, angle, length, rise):
    """金盏花垂直错落的细茎与成对形变叶片。"""
    axis = (math.cos(angle), 0., math.sin(angle))
    side = cross(axis, UP)
    end = add(base, add(mul(axis, length), (0., rise, 0.)))
    bend = add(base, add(mul(axis, length * .48), (0., rise * .88, 0.)))
    tube(mesh, base, bend, end, .0065, .0018, 5, 6)
    for index, t in enumerate((.31, .51, .69)):
        origin = arc(base, bend, end, t)
        span = length * (.43 - .06 * index)
        for sign in (-1., 1.):
            direction = add(mul(axis, .51), mul(side, sign))
            blade(mesh, origin, direction, span, span * .26, .018 - index * .011, .20, .035 * index)
    blade(mesh, arc(base, bend, end, .82), axis, length * .31, length * .082, -.007, .20, .18)


def petal(mesh, base, normal, direction, length, half_width, climb, cup, skew, phase, finish, center=False):
    """匙状花瓣曲面：纵向折皱、起翘的边沿与瓣尖小褶。"""
    side = cross(direction, normal)

    def sample(u, v):
        across = v * 2. - 1.
        spread = .07 + .92 * math.sin(u * math.pi * .75) ** .88
        # 褶皱让端部成为多个连续圆瓣；靠萼端收成单柄。
        fold = math.cos(across * math.pi * 2.15 + phase)
        edge_tip = 1. - .122 * across * across + .043 * fold
        cupping = cup * (u * across * across + .12 * fold * u)
        height = climb * u + cupping + length * .115 * math.sin(math.pi * u)
        point = add(base, add(mul(direction, length * u * edge_tip),
                              add(mul(side, u * u * skew + across * half_width * spread), mul(normal, height))))
        color = mix(PETAL_ROOT, PETAL_FACE, min(1., .07 + u * 1.36 + .093 * fold))
        tip_paint = max(0., (u - .59) * 1.68 + .05 * fold)
        color = mix(color, PETAL_LIGHT, tip_paint)
        return point, color

    patch(mesh, finish, sample, 4 if center else 6, 6)


def flower(mesh, center, normal, size, rng, layers):
    """从外沿向内构造错位花冠，内部以短卷瓣占满花托。"""
    side = unit(cross(normal, (0., 0., 1.)))
    tangent = cross(normal, side)
    ellipsoid(mesh, add(center, mul(normal, -.016 * size)), (.062 * size, .041 * size, .062 * size),
              normal, "matte", (STEM_DARK, STEM_LIGHT), 9, 17)
    for n, radius, length, width, down, climb, finish in layers:
        start = rng.random() * math.tau
        for index in range(n):
            angle = start + index * math.tau / n + rng.uniform(-.083, .083)
            direction = add(mul(side, math.cos(angle)), mul(tangent, math.sin(angle)))
            root = add(center, add(mul(direction, size * radius), mul(normal, size * down)))
            petal(mesh, root, normal, direction, size * length * rng.uniform(.88, 1.11),
                  size * width * rng.uniform(.83, 1.18), size * climb * rng.uniform(.82, 1.17),
                  size * rng.uniform(.012, .027), size * rng.uniform(-.018, .018), rng.random() * 5., finish)
    heart = add(center, mul(normal, .062 * size))
    ellipsoid(mesh, heart, (.049 * size, .022 * size, .049 * size), normal, "oak",
              (PETAL_ROOT, linear("d8a84b")), 8, 16)
    for index in range(31):
        angle = index * 2.399963
        radius = math.sqrt(index / 31.) * .043 * size
        direction = add(mul(side, math.cos(angle)), mul(tangent, math.sin(angle)))
        base = add(heart, add(mul(direction, radius), mul(normal, (.022 - .15 * radius) * size)))
        petal(mesh, base, normal, direction, size * rng.uniform(.013, .026), size * rng.uniform(.005, .008),
              size * rng.uniform(.003, .019), .007 * size, 0., angle, "oak", center=True)


def marigold():
    """一朵主花、一朵侧花和一枝花苞，四个米制轮廓保持一致。"""
    result = Mesh()
    rng = random.Random(3905)
    head = (.019, .711, .028)
    side = (.146, .608, -.062)
    bud = (-.141, .571, -.024)
    tube(result, (0., SOIL_LEVEL - .013, 0.), (-.069, .51, .022), head, .015, .010, 13, 10)
    tube(result, (-.023, .424, .012), (.087, .494, -.082), side, .011, .007)
    tube(result, (-.024, .467, .019), (-.124, .516, .017), bud, .009, .004)
    for origin, angle, length, rise in (
            ((-.016, .326, .013), .89, .217, .047),
            ((-.022, .378, .015), 3.44, .224, .061),
            ((-.022, .426, .017), -.43, .193, .059),
            ((-.029, .471, .020), 2.11, .171, .056),
            ((.027, .472, -.043), .67, .142, .041)):
        compound_leaf(result, origin, angle, length, rise)
    ellipsoid(result, bud, (.025, .031, .025), unit((-.24, 1., .09)), "matte",
              (STEM_DARK, linear("b5a34b")), 9, 14)
    for index in range(5):
        angle = index * math.tau / 5
        petal(result, add(bud, (.0, .025, 0.)), UP, (math.cos(angle), 0., math.sin(angle)),
              .024, .009, .012, .004, .003, angle, "glass")
    rings = (
        (15, .028, .146, .042, -.038, .010, "glass"),
        (14, .025, .134, .042, -.022, .043, "glass"),
        (13, .020, .106, .038, -.005, .068, "glass"),
        (11, .016, .078, .031, .013, .078, "oak"),
        (9, .013, .056, .024, .038, .073, "oak"),
        (6, .007, .038, .017, .053, .058, "oak"),
    )
    flower(result, head, unit((-.22, .82, .59)), 1., rng, rings)
    flower(result, side, unit((.53, .81, -.19)), .57, rng, rings[1:5])
    return result


def main():
    """各阶段输出一个共享网格；GLB 与既有家园模型使用同一单位。"""
    scene = Scene("PlanterCrops")
    for optional in ("images", "textures", "samplers"):
        scene.doc.pop(optional)
    scene.doc["materials"] = [
        {"name": name, "doubleSided": double,
         "pbrMetallicRoughness": {"metallicFactor": 0.0, "roughnessFactor": roughness}}
        for name, roughness, double in MATERIALS
    ]
    for name, mesh in (("Soil", soil()), ("Seed", seeds()), ("Sprout", sprout(False)),
                       ("Leaves", sprout(True)), ("Marigold", marigold())):
        # 材质槽的固定顺序也用于两层花瓣染色。
        mesh.surfaces = {finish: mesh.surfaces[finish] for finish in FINISHES if finish in mesh.surfaces}
        scene.node(name, mesh=mesh)
    scene.write(OUTPUT)


if __name__ == "__main__":
    main()
