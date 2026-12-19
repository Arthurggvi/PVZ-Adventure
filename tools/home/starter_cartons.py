"""真实瓦楞纸厚度与活动折盖。印记由小几何贴花构成。"""
import math

from starter_geometry import box, shade
from starter_gltf import Mesh


def _marks(mesh, width, height, depth):
    z = depth * .5 + .0004
    left, top = -.39 * width, .63 * height
    # 朝上和防潮标记，避免印字贴图字形模糊。
    for shift in (0., .047):
        x = left + shift
        mesh.face(((x - .006, top - .071, z), (x + .006, top - .071, z), (x + .006, top - .014, z),
                   (x - .006, top - .014, z)), (0, 0, 1), "ink", tint=shade(.76))
        mesh.face(((x - .021, top - .014, z), (x + .021, top - .014, z), (x, top + .013, z)),
                  (0, 0, 1), "ink", tint=shade(.76))
    for index, size in enumerate((.112, .086, .079, .102, .066)):
        x = width * .087
        y = height * .574 - index * .018
        mesh.face(((x, y, z), (x + size, y, z), (x + size, y + .006, z), (x, y + .006, z)),
                  (0, 0, 1), "ink", tint=shade(.83))


def _flap(mesh, width, length, height, at, rotation, across):
    thickness = .012
    z, y = math.cos(rotation) * length, math.sin(rotation) * length
    vertical = (0, math.cos(rotation) * thickness, -math.sin(rotation) * thickness)
    points = [(-width / 2, 0., 0.), (width / 2, 0., 0.), (width / 2, y, z), (-width / 2, y, z)]
    points = [(x + at, h + height, d) if across else (x, h + height, d + at)
              for x, h, d in ([(z, y, -x) for x, y, z in points] if across else points)]
    lift = (vertical[2], vertical[1], 0) if across else vertical
    high = [(x + lift[0], y + lift[1], z + lift[2]) for x, y, z in points]
    uv = ((0., 0.), (1., 0.), (1., 1.), (0., 1.))
    mesh.face(points, tuple(-v for v in lift), "card", uv, shade(.81, .022))
    mesh.face(high, lift, "card", uv, shade(1.08, .028))
    for i in range(4):
        j = (i + 1) % 4
        center = tuple(sum(p[axis] for p in points) * .25 for axis in range(3))
        side = tuple((points[i][axis] + points[j][axis]) * .5 - center[axis] for axis in range(3))
        mesh.face((points[i], points[j], high[j], high[i]), side, "card", uv, shade(.56, .031))


def build_carton(scene, open_box):
    mesh = Mesh()
    width, height, depth = (.66, .428, .492) if open_box else (.481, .333, .401)
    x, z = width * .5, depth * .5
    thickness = .014
    box(mesh, (-x, 0., -z), (x, thickness, z), "card", .003, shade(.85))
    for side in (-1, 1):
        a, b = sorted((side * (x - thickness), side * x))
        box(mesh, (a, .006, -z), (b, height, z), "card", .0025, shade(.91 + .024 * side, .029))
        a, b = sorted((side * (z - thickness), side * z))
        box(mesh, (-x + thickness, .006, a), (x - thickness, height, b), "card", .0025,
            shade(.98 + .029 * side, .033))
    if open_box:
        _flap(mesh, width - .023, depth * .51, height, -z, .60, False)
        _flap(mesh, width - .023, depth * .51, height, z, 1.86, False)
        _flap(mesh, depth - .049, width * .30, height, -x, .17, True)
        _flap(mesh, depth - .049, width * .41, height, x, 2.29, True)
    else:
        for u0, u1 in ((-x, -.003), (.003, x)):
            box(mesh, (u0, height - .002, -z), (u1, height + .015, z), "card", .0025, shade(1.02, .026))
        box(mesh, (-.031, height + .015, -z - .002), (.034, height + .017, z + .001), "tape", .0004, shade(1.06))
        box(mesh, (-.031, height - .073, z + .001), (.034, height + .016, z + .003), "tape", .0004, shade(.96))
        box(mesh, (-.031, height - .063, -z - .003), (.034, height + .015, -z - .001), "tape", .0004, shade(.92))
    _marks(mesh, width, height, depth)
    scene.node("FoldedCardboard", mesh=mesh)
