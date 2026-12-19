"""电脑椅模型，按底座、转向轮、升降杆、座盘及后仰机构分别输出。"""
import math

from starter_geometry import beam, box, cylinder, lathe, quaternion_y, shade
from starter_gltf import Mesh, add, cross, mul, sub, unit

HEIGHT = .468
WHEEL_RADIUS = .053


def _seat(mesh):
    # 有弧度的承托泡棉、薄壳及略突出的双线包边。
    sections = ((-.062, .96, .90), (-.049, 1.0, .98), (-.016, 1.0, 1.0),
                (.044, .995, .99), (.083, .957, .941), (.096, .83, .875), (.101, .52, .57))
    outlines = []
    for y, sx, sz in sections:
        outline = []
        for index in range(40):
            angle = index * math.tau / 40
            cosine, sine = math.cos(angle), math.sin(angle)
            x = math.copysign(abs(cosine) ** .56, cosine) * sx * (.277 + .021 * sine)
            z = math.copysign(abs(sine) ** .57, sine) * sz * .286 + .028
            outline.append((x, y + .013 * sine, z))
        outlines.append(outline)
    for layer, (lower, upper) in enumerate(zip(outlines, outlines[1:])):
        for i in range(40):
            j = (i + 1) % 40
            poly = (lower[i], lower[j], upper[j], upper[i])
            elevation = (-.38, -.08, .12, .71, 1.75, 3.0)
            normals = [unit((p[0] * 3.0, elevation[layer + index // 2] if layer < 5 else elevation[5],
                             (p[2] - .028) * 2.9)) for index, p in enumerate(poly)]
            normal = (lower[i][0], .03, lower[i][2] - .028)
            uv = [(p[0] + .50, p[2] + .48) for p in poly]
            mesh.face(poly, normal, "graphite" if layer < 2 else "weave", uv,
                      shade((.83, .76, .82, 1.05, 1.03, 1.03)[layer]), normals=normals)
    for outline, normal, finish in ((outlines[0], (0, -1, 0), "graphite"), (outlines[-1], (0, 1, 0), "weave")):
        mesh.face(outline, normal, finish, [(p[0] + .50, p[2] + .48) for p in outline], shade(1.04))
    seam = outlines[3]
    for i in range(len(seam)):
        mesh.face([add(seam[i - 1], (0, -.0017, 0)), add(seam[i], (0, -.0017, 0)),
                   add(mul(seam[i], 1.003), (0, .001, 0)), add(mul(seam[i - 1], 1.003), (0, .001, 0))],
                  (seam[i][0], .05, seam[i][2] - .02), "rubber", tint=shade(1.17))


def _sample_spine(points, index, fraction):
    a, b, c, d = [points[min(len(points) - 1, max(0, index + offset))] for offset in (-1, 0, 1, 2)]
    t = fraction
    return b + .5 * t * ((c - a) + t * ((2 * a - 5 * b + 4 * c - d) + t * (3 * b - 3 * c + d - a)))


def _back_skin(mesh):
    # 细采样的光顺椅背，腰区前凸、肩区后收，低饱和织物包在模压壳内。
    profiles = ((.12, .153, .062, .007), (.151, .228, .052, .036), (.224, .255, .050, .054),
                (.345, .263, .031, .058), (.476, .268, -.005, .052), (.612, .252, -.054, .044),
                (.694, .222, -.084, .036), (.735, .172, -.095, .024), (.749, .102, -.098, .011),
                (.752, .016, -.096, .005))
    channels = list(zip(*profiles))
    levels = [tuple(_sample_spine(channel, row, step / 3) for channel in channels)
              for row in range(len(profiles) - 1) for step in range(3)] + [profiles[-1]]
    front, rear = [], []
    columns = 24
    for y, width, depth, thickness in levels:
        coords = []
        for col in range(columns + 1):
            u = math.sin((col / columns - .5) * math.pi)
            x = u * width
            z = depth + .075 * u * u + .013 * math.exp(-((y - .33) * 8) ** 2)
            coords.append((x, y, z))
        front.append([(x, hy, z + thickness * .50 * (1. - .74 * abs(x / width) ** 6)) for x, hy, z in coords])
        rear.append([(x, hy, z - thickness * .50 * (1. - .74 * abs(x / width) ** 6)) for x, hy, z in coords])

    def skin_normals(surface, side, y, x):
        across = sub(surface[y][min(columns, x + 1)], surface[y][max(0, x - 1)])
        vertical = sub(surface[min(len(surface) - 1, y + 1)][x], surface[max(0, y - 1)][x])
        normal = unit(mul(cross(across, vertical), side))
        rim = (2 * x / columns - 1.) ** 11 * .53
        return unit(add(normal, (rim, 0., 0.)))

    for y in range(len(levels) - 1):
        for x in range(columns):
            corners = ((y, x), (y, x + 1), (y + 1, x + 1), (y + 1, x))
            for surface, sign in ((front, 1.), (rear, -1.)):
                poly = [surface[row][col] for row, col in corners]
                lip = x in (0, 1, columns - 2, columns - 1) or y in (0, len(levels) - 2)
                finish = "graphite" if lip or sign < 0. else "weave"
                normals = [skin_normals(surface, sign, row, col) for row, col in corners]
                mesh.face(poly, (0, 0, sign), finish, [(p[0] + .5, 1.015 - p[1]) for p in poly],
                          shade(.92 if lip else (1.05 if sign > 0. else .81)), normals=normals)
        for x, side in ((0, -1), (columns, 1)):
            mesh.face((front[y][x], rear[y][x], rear[y + 1][x], front[y + 1][x]),
                      (side, 0, 0), "graphite", tint=shade(.87))
    for y, normal in ((0, (0, -1, 0)), (-1, (0, 1, 0))):
        for x in range(columns):
            mesh.face((front[y][x], front[y][x + 1], rear[y][x + 1], rear[y][x]),
                      normal, "graphite", tint=shade(.92))


def _back(mesh):
    _back_skin(mesh)
    # 铰链、椅背支架、螺头与分块的腰托壳。
    for side in (-1, 1):
        x = side * .187
        beam(mesh, (x, -.014, .011), (x * .88, .215, -.025), .050, .060, "graphite", shade(.72), axis=(0, 0, 1))
        beam(mesh, (x * .88, .181, -.023), (x * .64, .377, -.034), .052, .043, "graphite", shade(.86), axis=(0, 0, 1))
        cylinder(mesh, (x - .028, .002, 0), (x + .028, .002, 0), .043, "metal", shade(.80), "satin", 16)
        cylinder(mesh, (x * .68 - .010, .365, -.058), (x * .68 - .010, .365, -.048), .015, "metal", shade(.92), "satin", 12)
    box(mesh, (-.141, .257, -.055), (.141, .335, -.003), "graphite", .023, shade(.89))


def _arms(mesh):
    for side in (-1, 1):
        x = side * .297
        beam(mesh, (side * .205, -.058, .015), (x, .083, .024), .048, .068, "graphite", shade(.88))
        beam(mesh, (x, .064, .024), (x, .264, -.036), .054, .068, "graphite", shade(.91))
        box(mesh, (x - .041, .245, -.155), (x + .041, .285, .144), "graphite", .018)
        box(mesh, (x - .042, .274, -.164), (x + .042, .304, .156), "rubber", .013, shade(1.25))
    box(mesh, (-.218, -.116, -.176), (.219, -.054, .200), "graphite", .026, shade(.74))
    for offset in (-.088, -.051, .0, .051, .088):
        box(mesh, (offset - .009, -.121, -.102), (offset + .011, -.111, .136), "graphite", .004, shade(.94))
    cylinder(mesh, (.155, -.102, .108), (.322, -.102, .17), .010, "metal", shade(.89), "satin", 10)
    box(mesh, (.303, -.118, .146), (.371, -.079, .205), "graphite", .010, shade(1.06))
    cylinder(mesh, (-.088, -.095, .172), (-.088, -.158, .172), .031, "graphite", shade(.89), sides=12)


def _base(mesh):
    lathe(mesh, (0, .082, 0), (0, .384, 0), ((0., .070), (.17, .072), (.23, .050), (.81, .046), (1., .038)),
          "graphite", shade(.82), "satin", 20)
    cylinder(mesh, (0, .367, 0), (0, .396, 0), .046, "rubber", shade(1.18), sides=18)
    sections = ((.04, .148, .066), (.111, .146, .068), (.202, .135, .056), (.289, .112, .043),
                (.353, .104, .034), (.389, .097, .028))
    for leg in range(5):
        angle = leg * math.tau / 5 + .13
        sine, cosine = math.sin(angle), math.cos(angle)
        shapes = []
        for z, y, radius in sections:
            shapes.append([(x * cosine + z * sine, y + height, z * cosine - x * sine)
                           for x, height in ((-radius, 0.), (-radius * .66, .032), (radius * .66, .032),
                                             (radius, 0.), (radius * .67, -.021), (-radius * .67, -.021))])
        for index, (a, b) in enumerate(zip(shapes, shapes[1:])):
            for i in range(6):
                j = (i + 1) % 6
                normal = ((a[i][0] + a[j][0]) * .5 - sections[index][0] * sine,
                          (a[i][1] + a[j][1]) * .5 - sections[index][1],
                          (a[i][2] + a[j][2]) * .5 - sections[index][0] * cosine)
                mesh.face((a[i], a[j], b[j], b[i]), normal, "graphite", tint=shade(1.06 if i == 1 else .82))
        mesh.face(shapes[-1], (sine, 0, cosine), "graphite", tint=shade(.96))


def _castor_meshes():
    fork, wheel = Mesh(), Mesh()
    cylinder(fork, (0, -.006, 0), (0, .031, 0), .024, "metal", shade(.99), "satin", 12)
    for side in (-1, 1):
        x = side * .037
        beam(fork, (0, .014, 0), (x, -.013, -.029), .023, .044, "graphite", shade(.92))
        cylinder(fork, (x - .008, -.022, -.031), (x + .008, -.022, -.031), .019, "graphite", shade(.85))
        lathe(wheel, (x - .013, 0, 0), (x + .013, 0, 0), ((0., .045), (.17, .050), (.35, WHEEL_RADIUS),
                                                           (.68, WHEEL_RADIUS), (.87, .051), (1., .045)),
              "rubber", shade(.91), sides=18)
        cylinder(wheel, (x - .015, 0, 0), (x + .015, 0, 0), .033, "graphite", shade(1.11), sides=16)
        cylinder(wheel, (x - .016, 0, 0), (x + .016, 0, 0), .016, "metal", shade(.78), "satin", 12)
        box(wheel, (x + side * .014 - .0023, .023, -.005), (x + side * .014 + .0023, .034, .005),
            "graphite", .001, shade(.45))
    cylinder(wheel, (-.048, 0, 0), (.048, 0, 0), .012, "metal", shade(.86), "satin", 10)
    return fork, wheel


def build_chair(scene):
    base, seat, back, piston = Mesh(), Mesh(), Mesh(), Mesh()
    _base(base)
    _seat(seat)
    _arms(seat)
    _back(back)
    scene.node("Base", mesh=base)
    forks, wheel_pairs = _castor_meshes()
    fork_mesh = scene.mesh("Swivel Fork", forks)
    wheel_mesh = scene.mesh("Dual Caster", wheel_pairs)
    casters = scene.node("Casters")
    for leg in range(5):
        angle = leg * math.tau / 5 + .13
        name = "Caster%d" % leg
        pivot = scene.node(name, casters, position=(math.sin(angle) * .367, .075, math.cos(angle) * .367),
                           rotation=quaternion_y(angle + .23))
        scene.node(name + "Fork", pivot, fork_mesh)
        scene.node(name + "Axle", pivot, wheel_mesh, position=(0., -.022, -.031))
    rise = scene.node("Height", position=(0., HEIGHT, 0.))
    cylinder(piston, (0, -.263, 0), (0, -.024, 0), .027, "metal", shade(1.05), "satin", 18)
    cylinder(piston, (0, -.128, 0), (0, -.023, 0), .035, "graphite", shade(.94), sides=18)
    scene.node("GasPiston", rise, piston)
    swivel = scene.node("Swivel", rise)
    scene.node("SeatAndArms", swivel, seat)
    scene.node("BackTilt", swivel, back, position=(0, -.071, -.237))
