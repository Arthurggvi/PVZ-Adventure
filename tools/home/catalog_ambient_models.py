"""构造家园目录的灯具、水族、植物与原创玩偶，尺寸单位为米。"""
from math import cos, pi, sin, tau

from starter_geometry import box, cylinder, extrude, lathe
from starter_gltf import add, cross, mul, sub, unit


BRASS = (.98, .70, .35)
DARK_METAL = (.38, .43, .47)
WARM_LIGHT = (1., .89, .57)
GLASS = (.88, .97, 1.)


def globe(mesh, center, radii, color, finish="porcelain", material="matte",
          up=(0., 1., 0.), sides=14, rows=8):
    """椭球的上轴可随枝叶、耳朵和饰件方向倾斜。"""
    y_axis = unit(up)
    x_axis = unit(cross(y_axis, (0., 0., 1.) if abs(y_axis[2]) < .9 else (1., 0., 0.)))
    z_axis = cross(x_axis, y_axis)

    def ring(y_angle, t):
        local = (cos(y_angle) * cos(t), sin(y_angle), cos(y_angle) * sin(t))
        offset = (0., 0., 0.)
        normal = (0., 0., 0.)
        for component, radius, axis in zip(local, radii, (x_axis, y_axis, z_axis)):
            offset = add(offset, mul(axis, component * radius))
            normal = add(normal, mul(axis, component / radius))
        return add(center, offset), unit(normal)

    rings = [[ring(pi * (row / rows - .5), tau * i / sides) for i in range(sides)]
             for row in range(rows + 1)]
    for row in range(rows):
        for i in range(sides):
            j = (i + 1) % sides
            corners = [(row, i, i), (row, j, i + 1), (row + 1, j, i + 1), (row + 1, i, i)]
            if row == 0:
                corners.pop(1)
            elif row == rows - 1:
                corners.pop(3)
            vertices, normals = zip(*(rings[r][s] for r, s, _ in corners))
            uv = [(t / sides, 1. - r / rows) for r, _, t in corners]
            mesh.face(vertices, normals[0], finish, uv, color, material, normals)


def tube(mesh, points, radius, color, finish="metal", material="satin", sides=10):
    for start, end in zip(points, points[1:]):
        cylinder(mesh, start, end, radius, finish, color, material, sides)


def profile(mesh, low, high, rings, color, finish="porcelain", material="matte",
            x=0., z=0., sides=18):
    lathe(mesh, (x, low, z), (x, high, z), rings, finish, color, material, sides)


def hanging_stem(mesh, y_bottom, y_top, color=BRASS):
    """顶帽保留在天花板，吊杆和灯体共用顶帽内的吊点。"""
    profile(mesh, y_top - .047, y_top, ((0., .081), (.25, .105), (1., .102)),
            color, "metal", "satin")
    pivot = (0., y_top - .039, 0.)
    pendant = mesh.part("MotionPendant", pivot)
    tube(pendant, [(0., y_bottom, 0.), pivot], .012, color)
    return pendant


def glass_pendant(mesh):
    mesh = hanging_stem(mesh, .35, .73)
    profile(mesh, .295, .37, ((0., .061), (.18, .068), (.82, .059), (1., .045)),
            BRASS, "metal", "satin")
    profile(mesh, .067, .326, ((0., .198), (.05, .202), (.17, .19), (.68, .134), (1., .066)),
            GLASS, "porcelain", "glass", sides=24)
    profile(mesh, .063, .08, ((0., .195), (.5, .204), (1., .2)), BRASS, "metal", "satin", sides=24)
    globe(mesh, (0., .192, 0.), (.071, .091, .071), WARM_LIGHT, material="lamp")
    return {"LightAnchor": (0., .19, 0.)}


def vintage_chandelier(mesh):
    copper = (.86, .53, .27)
    mesh = hanging_stem(mesh, .14, .82, copper)
    profile(mesh, .095, .34, ((0., .014), (.21, .053), (.53, .074), (.83, .035), (1., .018)),
            copper, "metal", "satin")
    for index in range(6):
        angle = tau * index / 6
        point = lambda radius, y: (cos(angle) * radius, y, sin(angle) * radius)
        tube(mesh, [point(.035, .239), point(.141, .161), point(.229, .171),
                    point(.31, .229), point(.325, .293)], .014, copper)
        x, _, z = point(.325, 0.)
        profile(mesh, .275, .333, ((0., .029), (.22, .046), (.58, .050), (1., .029)),
                copper, "metal", "satin", x, z)
        profile(mesh, .32, .447, ((0., .023), (.22, .027), (.91, .024), (1., .02)),
                (1., .86, .66), x=x, z=z, sides=12)
        globe(mesh, (x, .463, z), (.019, .034, .019), WARM_LIGHT, material="lamp", sides=10, rows=6)
    return {"LightAnchor": (0., .395, 0.)}


def crystal_chandelier(mesh):
    nickel = (.74, .82, .91)
    mesh = hanging_stem(mesh, .44, .77, nickel)
    profile(mesh, .385, .48, ((0., .1), (.22, .239), (.38, .248), (.5, .227), (1., .06)),
            nickel, "metal", "satin", sides=24)
    for ring, radius, length, count in ((0, .218, .205, 12), (1, .143, .272, 9), (2, .071, .338, 6)):
        for index in range(count):
            angle = tau * (index + ring * .45) / count
            x, z = radius * cos(angle), radius * sin(angle)
            low = .43 - length + .017 * (index % 3)
            profile(mesh, low, .418, ((0., .009), (.17, .024), (.60, .018), (.89, .02), (1., .013)),
                    (.78 + .06 * (index % 3), .88, 1.), "porcelain", "glass", x, z, 5)
    globe(mesh, (0., .3, 0.), (.066, .091, .066), (1., .96, .81), material="lamp")
    return {"LightAnchor": (0., .31, 0.)}


def industrial_sconce(mesh):
    box(mesh, (-.094, .045, -.019), (.094, .289, .014), "metal", .014, DARK_METAL, "satin")
    for height in (.079, .25):
        cylinder(mesh, (0., height, .012), (0., height, .025), .012, "metal", BRASS, "satin", 8)
    tube(mesh, [(0., .239, .019), (0., .239, .087), (0., .204, .13)], .019, DARK_METAL)
    profile(mesh, .178, .215, ((0., .116), (.23, .116), (1., .054)),
            DARK_METAL, "metal", "satin", z=.13)
    globe(mesh, (0., .122, .13), (.056, .063, .056), WARM_LIGHT, material="lamp")
    for index in range(7):
        angle = tau * index / 7
        x, z = cos(angle), sin(angle)
        tube(mesh, [(x * .092, .179, .13 + z * .092), (x * .078, .073, .13 + z * .078),
                    (x * .038, .034, .13 + z * .038)], .0045, DARK_METAL, sides=7)
    profile(mesh, .025, .039, ((0., .038), (1., .046)), DARK_METAL, "metal", "satin", z=.13)
    return {"LightAnchor": (0., .12, .13)}


def star_garland(mesh):
    points = [(-.68 + .17 * i, .118 + .17 * ((i - 4) / 4) ** 2, .015) for i in range(9)]
    tube(mesh, points, .006, (.40, .37, .31), sides=8)
    for index in (0, 8):
        x, y, _ = points[index]
        cylinder(mesh, (x, y, -.009), (x, y, .024), .021, "metal", BRASS, "satin")
    for index, (x, y, z) in enumerate(points[1:-1]):
        height = y - .044 - .017 * (index % 2)
        star = mesh.part(f"MotionStar{index + 1}", (x, y, z))
        tube(star, [(x, y, z), (x, height, .029)], .004, BRASS, sides=7)
        radius = .047 if index % 2 == 0 else .037
        edge = [(x + radius * (1. if i % 2 == 0 else .46) * sin(i * pi / 5),
                 height + radius * (1. if i % 2 == 0 else .46) * cos(i * pi / 5)) for i in range(10)]
        for i, p in enumerate(edge):
            # 每个三角形从中心到下一星角，保住星形轮廓的凹口。
            extrude(star, [(x, height), p, edge[(i + 1) % 10]], .023, .044,
                    "porcelain", (1., .87 + .02 * (index % 3), .49), "lamp")
    return {"LightAnchor": (0., .10, .055)}


def shoji_lamp(mesh):
    stain = (.88, .71, .58)
    paper = (1., .92, .70)
    box(mesh, (-.245, .013, -.236), (.245, .074, .236), "timber", .014, stain)
    box(mesh, (-.189, .075, -.181), (.189, .993, .181), "plaster", .029, paper, "lamp")
    box(mesh, (-.216, .978, -.208), (.216, 1.02, .208), "timber", .012, stain)
    for x in (-.189, .189):
        for z in (-.182, .182):
            box(mesh, (x - .02, 0., z - .02), (x + .02, 1.012, z + .02), "timber", .005, stain)
    for y in (.105, .268, .435, .607, .78, .95):
        for z in (-.19, .19):
            box(mesh, (-.194, y - .008, z - .011), (.194, y + .008, z + .011), "timber", .003, stain)
        for x in (-.197, .197):
            box(mesh, (x - .011, y - .008, -.184), (x + .011, y + .008, .184), "timber", .003, stain)
    return {"LightAnchor": (0., .58, 0.)}


def neon_sign(mesh):
    box(mesh, (-.43, .012, -.018), (.43, .343, .025), "graphite", .027, (.66, .77, .91), "satin")
    for x in (-.389, .389):
        for y in (.049, .307):
            cylinder(mesh, (x, y, .024), (x, y, .034), .009, "metal", (.88, .91, .94), "satin", 8)
    # 两道不同相位的海浪和一轮小太阳组成原创灯牌图案。
    for base, phase, color in ((.124, 0., (.55, 1., 1.)), (.186, -.5, (.66, .89, 1.))):
        wave = [(-.32 + .043 * i, base + .033 * sin(i * .62 + phase), .046) for i in range(16)]
        tube(mesh, wave, .009, color, "porcelain", "lamp_satin", sides=8)
    sun = [(.158 + .062 * cos(tau * i / 22), .254 + .062 * sin(tau * i / 22), .047) for i in range(23)]
    tube(mesh, sun, .008, (1., .59, .68), "porcelain", "lamp_warm", sides=8)
    return {"LightAnchor": (0., .18, .075)}


def lava_lamp(mesh):
    copper = (.90, .58, .40)
    profile(mesh, 0., .132, ((0., .113), (.1, .123), (.34, .12), (.89, .073), (1., .071)),
            copper, "metal", "satin")
    profile(mesh, .111, .421, ((0., .072), (.49, .094), (.63, .09), (1., .042)),
            (.97, .73, .89), "porcelain", "glass")
    profile(mesh, .403, .474, ((0., .047), (.29, .045), (.89, .029), (1., .021)),
            copper, "metal", "satin")
    blobs = ((-.015, .165, .009, .038, .041, (.29, 1., 0.)),
             (.027, .243, -.018, .029, .045, (-.38, 1., .14)),
             (-.035, .300, .027, .022, .026, (.32, 1., 0.)),
             (.005, .354, -.012, .027, .022, (0., 1., 0.)))
    for i, (x, y, z, radius, length, up) in enumerate(blobs, 1):
        center = (x, y, z)
        wax = mesh.part(f"MotionWax{i}", center)
        globe(wax, center, (radius, length, radius * .85), (1., .29 + y, .38), material="lamp", up=up, sides=12)
    return {"LightAnchor": (0., .235, 0.)}


def mushroom_nightlight(mesh):
    profile(mesh, 0., .176, ((0., .112), (.12, .12), (.34, .081), (.75, .06), (1., .074)),
            (.92, .83, .72), "porcelain", "satin")
    profile(mesh, .145, .284, ((0., .158), (.09, .174), (.24, .177), (.47, .16), (.74, .118), (.93, .06), (1., .012)),
            (1., .60, .42), "porcelain", "lamp_satin", sides=24)
    for index in range(12):
        angle = tau * index / 12
        x, z = cos(angle), sin(angle)
        tube(mesh, [(x * .065, .152, z * .065), (x * .158, .155, z * .158)],
             .0025, (1., .89, .65), "porcelain", "lamp_satin", sides=6)
    for angle, y, r in ((.43, .238, .133), (1.65, .257, .106), (2.85, .221, .153),
                        (4.18, .269, .073), (5.25, .237, .134)):
        globe(mesh, (r * cos(angle), y, r * sin(angle)), (.022, .009, .019),
              (1., .88, .71), up=(cos(angle) * .6, .8, sin(angle) * .6), sides=10, rows=6)
    return {"LightAnchor": (0., .168, 0.)}


def jelly(mesh, name, center, radius, length, color, tentacles=7, *, emits_light=False):
    """水母灯的伞盖、内芯和触须发光，水族缸沿用原有材质。"""
    mesh = mesh.part(name, center)
    x, y, z = center
    profile(mesh, y - radius * .16, y + radius * .61,
            ((0., radius * .82), (.14, radius), (.33, radius * .96), (.64, radius * .77),
             (.89, radius * .45), (1., radius * .10)),
            color, "porcelain", "lamp_glass" if emits_light else "glass", x, z, 18)
    globe(mesh, (x, y - radius * .08, z), (radius * .68, radius * .16, radius * .68),
          color, material="lamp" if emits_light else "matte", sides=14, rows=6)
    for index in range(tentacles):
        angle = tau * index / tentacles
        points = []
        for step in range(6):
            t = step / 5
            reach = radius * (.40 + .18 * t + .13 * sin(t * tau + index))
            twist = angle + t * .54 * (-1. if index % 2 else 1.)
            points.append((x + reach * cos(twist), y - t * length * (.77 + .1 * (index % 3)),
                           z + reach * sin(twist)))
        tube(mesh, points, radius * .023, color, "porcelain", "lamp_satin" if emits_light else "satin", sides=7)


def moon_jelly_lamp(mesh):
    tint = (.74, .77, .97)
    profile(mesh, 0., .084, ((0., .141), (.12, .149), (.70, .149), (1., .134)),
            tint, "metal", "satin")
    profile(mesh, .078, .403, ((0., .139), (.89, .139), (.96, .128), (1., .104)),
            (.85, .93, 1.), "porcelain", "glass", sides=24)
    jelly(mesh, "MotionJelly1", (0., .303, 0.), .098, .187, (.83, .73, 1.), emits_light=True)
    bubbles = mesh.part("MotionBubbles", (0., .216, 0.))
    for angle in (.52, 2.4, 4.75):
        globe(bubbles, (.112 * cos(angle), .16 + .024 * angle, .112 * sin(angle)), (.009, .013, .009),
              (.84, .98, 1.), sides=9, rows=5)
    return {"LightAnchor": (0., .235, 0.)}


BUILDERS = {
    "catalog_glass_pendant": glass_pendant,
    "catalog_vintage_chandelier": vintage_chandelier,
    "catalog_crystal_chandelier": crystal_chandelier,
    "catalog_industrial_sconce": industrial_sconce,
    "catalog_star_garland": star_garland,
    "catalog_shoji_lamp": shoji_lamp,
    "catalog_neon_sign": neon_sign,
    "catalog_lava_lamp": lava_lamp,
    "catalog_mushroom_nightlight": mushroom_nightlight,
    "catalog_moon_jelly_lamp": moon_jelly_lamp,
}

ITEMS = {
    "catalog_glass_pendant": dict(name="玻璃挂灯", category="light", mount="ceiling", light=(1., .79, .50),
                                  light_energy=.33, motion=[
                                      ("MotionPendant", "rx", 1.3, 5.4, "idle"),
                                      ("MotionPendant", "rz", 1.9, 5.4, "idle", 1.3),
                                  ]),
    "catalog_vintage_chandelier": dict(name="复古吊灯", category="light", mount="ceiling", light=(1., .74, .44),
                                       light_energy=.43, motion=[
                                           ("MotionPendant", "rx", .8, 6.9, "idle"),
                                           ("MotionPendant", "rz", 1.15, 6.9, "idle", 1.6),
                                       ]),
    "catalog_crystal_chandelier": dict(name="水晶吊灯", category="light", mount="ceiling", light=(.88, .93, 1.),
                                       light_energy=.40, motion=[
                                           ("MotionPendant", "rx", 1.05, 6.1, "idle"),
                                           ("MotionPendant", "rz", 1.45, 6.1, "idle", 1.5),
                                       ]),
    "catalog_industrial_sconce": dict(name="工业壁灯", category="light", mount="wall", light=(1., .76, .47), light_energy=.26),
    "catalog_star_garland": dict(name="星星串灯", category="light", mount="wall", light=(1., .79, .45),
                                light_energy=.16, motion=[
                                    (f"MotionStar{i}", "rz", 2.2 + .38 * (i % 3), 2.7 + .20 * (i % 2),
                                     "idle", i * .36) for i in range(1, 8)
                                ]),
    "catalog_shoji_lamp": dict(name="日式纸灯", category="light", light=(1., .81, .53), light_energy=.31),
    "catalog_neon_sign": dict(name="霓虹灯牌", category="light", mount="wall", light=(.47, .76, 1.), light_energy=.22),
    "catalog_lava_lamp": dict(name="熔岩灯", category="light", tabletop=True, light=(1., .42, .59),
                             light_energy=.17, motion=[
                                 ("MotionWax1", "y", .011, 4.9, "idle", .5),
                                 ("MotionWax1", "sy", .10, 4.9, "idle", 1.7),
                                 ("MotionWax2", "y", .024, 6.4, "idle", 2.2),
                                 ("MotionWax2", "sy", .14, 6.4, "idle", .6),
                                 ("MotionWax3", "y", .013, 5.7, "idle", 1.1),
                                 ("MotionWax4", "y", .012, 7.2, "idle", 3.4),
                                 ("MotionWax4", "sy", .12, 7.2, "idle", 1.6),
                             ]),
    "catalog_mushroom_nightlight": dict(name="蘑菇夜灯", category="light", tabletop=True, light=(1., .65, .38), light_energy=.17),
    "catalog_moon_jelly_lamp": dict(name="海月水母灯", category="light", tabletop=True, light=(.62, .73, 1.),
                                  light_energy=.22, motion=[
                                      ("MotionJelly1", "y", .015, 3.9, "idle"),
                                      ("MotionJelly1", "rz", 2.3, 3.9, "idle", .95),
                                      ("MotionJelly1", "sx", .035, 3.9, "idle", .95),
                                      ("MotionBubbles", "y", .022, 5.0, "idle", 1.1),
                                  ]),
}


LEAF_GREEN = (.43, .78, .37)
FERN_GREEN = (.55, .83, .34)
RIVER_GREEN = (.25, .64, .45)
SILT = (.63, .53, .41)


def leaf(mesh, base, tip, width, color, facing=(0., .45, .9), ridge=.17):
    """让主脉凸起的薄叶可在各个方向展开，边缘保持清楚。"""
    axis = unit(sub(tip, base))
    side = unit(cross(axis, facing))
    normal = cross(side, axis)
    middle = add(base, mul(sub(tip, base), .47))
    down, up = add(middle, mul(side, -width)), add(middle, mul(side, width))
    vein = add(middle, mul(normal, width * ridge))
    for i, (a, b) in enumerate(((base, down), (down, tip), (tip, up), (up, base))):
        paint = mul(color, .83 if i < 2 else 1.)
        mesh.face([a, b, vein], normal, "porcelain", tint=paint)
        mesh.face([a, b, vein], mul(normal, -1.), "porcelain", tint=mul(paint, .75))


def panes(mesh, width, depth, bottom, top, color=GLASS, front=True):
    x, z = width / 2, depth / 2
    # 前窗只用单层面，能透过浅色玻璃看见鱼与水草。
    panels = (((-x, z), (x, z), (0., 0., 1.)),
              ((x, z), (x, -z), (1., 0., 0.)),
              ((x, -z), (-x, -z), (0., 0., -1.)),
              ((-x, -z), (-x, z), (-1., 0., 0.)))
    for a, b, normal in (panels if front else panels[1:]):
        mesh.face([(a[0], bottom, a[1]), (b[0], bottom, b[1]),
                   (b[0], top, b[1]), (a[0], top, a[1])], normal,
                  "porcelain", tint=color, material="glass")


def aquarium_case(mesh, width, depth, height, trim, finish="metal", wall=False):
    x, z = width / 2, depth / 2
    rail = .037 if wall else .019
    box(mesh, (-x - rail, 0., -z - rail), (x + rail, .058, z + rail), finish, .009, trim, "satin")
    box(mesh, (-x + .01, .053, -z + .01), (x - .01, .079, z - .01), "earth", .005, SILT)
    panes(mesh, width, depth, .058, height, (.76, .90, .96))
    for side in (-1., 1.):
        sx = side * x
        for sz in (-z, z):
            box(mesh, (sx - rail, .055, sz - .011), (sx + rail, height, sz + .013),
                finish, .004, trim, "satin")
        sz = side * z
        box(mesh, (-x - rail, height - rail, sz - .014), (x + rail, height + .008, sz + .015),
            finish, .004, trim, "satin")
        box(mesh, (sx - rail, height - rail, -z), (sx + rail, height + .008, z),
            finish, .004, trim, "satin")
    mesh.face([(-x, height - .064, z), (x, height - .064, z), (x, height - .064, -z),
               (-x, height - .064, -z)], (0., 1., 0.), "glaze", tint=(.73, .89, .94), material="glass")
    if wall:
        box(mesh, (-x - rail, .03, -z - .026), (x + rail, height, -z - .013),
            "glaze", .005, (.51, .72, .88))
        for v in (.1, height - .058):
            box(mesh, (-x - rail / 2, v - .013, z + .014), (x + rail / 2, v, z + .031),
                finish, .004, mul(trim, .94), "satin")


def fish(mesh, name, center, size, direction, body, fin, veiled=False):
    mesh = mesh.part(name, center)
    x, y, z = center

    def point(u, v, w=0.):
        return x + size * u * direction, y + size * v, z + size * w

    def fin_face(outline, tint):
        vertices = [point(*v) for v in outline]
        for normal in ((0., 0., 1.), (0., 0., -1.)):
            mesh.face(vertices, normal, "porcelain", tint=tint)

    globe(mesh, center, (.48 * size, .26 * size, .164 * size), body, sides=14)
    tail = 1.10 if veiled else .84
    fin_face([(-.31, 0.), (-tail, .33, .09), (-tail + .05, .10, .13), (-.64, -.037, .10)], fin)
    fin_face([(-.32, -.025), (-.62, .01, .10), (-tail + .08, -.27, .15), (-tail + .02, -.38, .07)],
             mul(fin, .85))
    fin_face([(-.36, .13), (-.51, .34, -.02), (-.14, .37), (.12, .18)], fin)
    fin_face([(.10, -.04, .15), (-.19, -.19, .22), (-.35, -.14, .20)], mul(fin, .89))
    fin_face([(.10, -.04, -.15), (-.19, -.19, -.22), (-.35, -.14, -.20)], mul(fin, .89))
    if veiled:
        fin_face([(-.24, -.12), (-.74, -.34, -.06), (-.47, -.36, -.01), (.12, -.17)], fin)
        for offset in (-.21, 0., .18):
            tube(mesh, [point(-.39, 0., .015), point(-.67, offset * .67, .10),
                        point(-tail + .11, offset, .105)], size * .013, mul(fin, .78),
                 "porcelain", sides=6)
    for side in (-1., 1.):
        globe(mesh, point(.285, .082, side * .138), (.05 * size, .058 * size, .023 * size),
              (1., .98, .83), sides=9, rows=5)
        globe(mesh, point(.30, .084, side * .156), (.025 * size, .035 * size, .015 * size),
              (.52, .58, .57), "graphite", sides=9, rows=5)


def river_grass(mesh, root, height, color, spread=.08):
    x, y, z = root
    for index in range(7):
        angle = index * 2.399
        length = height * (.65 + .14 * (index % 3))
        leaf(mesh, root, (x + spread * cos(angle), y + length, z + spread * sin(angle)),
             .013 + .005 * (index % 3), mul(color, .83 + .08 * (index % 3)),
             facing=(cos(angle + .8), .14, sin(angle + .8)))


def riverbed(mesh, x, y, z, width, depth, color=SILT):
    for i in range(12):
        px = x + width * .40 * sin(i * 2.6)
        pz = z + depth * .41 * cos(i * 2.1)
        r = .014 + .013 * (i % 4)
        globe(mesh, (px, y + r * .16, pz), (r * 1.24, r * .53, r), mul(color, .73 + .12 * (i % 3)),
              "limestone", sides=8, rows=4)


def bubble_column(mesh, center, radius=.006):
    """少量珠形气泡保留原水线下的安全空间。"""
    bubbles = mesh.part("MotionBubbles", center)
    for i in range(4):
        x = center[0] + .006 * sin(i * 2.)
        y = center[1] + .023 * i
        z = center[2] + .004 * cos(i * 2.)
        size = radius * (1. + .14 * i)
        globe(bubbles, (x, y, z), (size, size * 1.2, size), (.83, .98, 1.),
              material="glass", sides=8, rows=5)


def goldfish_tank(mesh):
    trim = (.78, .70, .53)
    aquarium_case(mesh, .65, .36, .45, trim, "timber")
    riverbed(mesh, 0., .086, 0., .66, .34)
    river_grass(mesh, (-.235, .08, -.105), .22, FERN_GREEN, .066)
    river_grass(mesh, (.225, .08, -.079), .16, RIVER_GREEN, .050)
    fish(mesh, "MotionFish1", (.078, .30, .055), .153, 1., (1., .62, .25), (1., .83, .40))
    fish(mesh, "MotionFish2", (-.084, .223, -.012), .126, -1., (1., .80, .38), (1., .49, .28), True)
    bubble_column(mesh, (.221, .234, -.094))
    globe(mesh, (.136, .099, -.065), (.067, .039, .043), (.55, .64, .60), "granite", sides=9, rows=5)


def planted_tank(mesh):
    aquarium_case(mesh, .83, .385, .46, (.49, .53, .54))
    riverbed(mesh, 0., .082, .018, .80, .35, (.62, .68, .49))
    creekwood = (.62, .47, .31)
    tube(mesh, [(-.27, .106, -.074), (-.09, .163, -.062), (.051, .186, -.068),
                (.186, .284, -.114)], .025, creekwood, "timber", "matte")
    tube(mesh, [(-.068, .171, -.062), (-.028, .247, -.106), (-.096, .332, -.12)],
         .014, creekwood, "timber", "matte")
    for x, z, height, color in ((-.34, -.074, .28, RIVER_GREEN), (-.24, -.124, .21, LEAF_GREEN),
                                 (-.1, -.064, .16, FERN_GREEN), (.12, -.132, .193, RIVER_GREEN),
                                 (.27, -.119, .248, LEAF_GREEN), (.34, .073, .137, FERN_GREEN)):
        river_grass(mesh, (x, .082, z), height, color, .062)
    for i in range(4):
        fish(mesh, f"MotionFish{i + 1}", (.07 + .071 * i, .207 + .021 * (i % 3), .07 - .016 * i), .057, 1.,
             (.50, .91, 1.), (1., .46, .40))
    bubble_column(mesh, (.28, .269, -.11), .0045)


def coral_branch(mesh, x, z, h, color, y=.078):
    for side in (-1, 0, 1):
        end = (x + side * h * .53, y + h * (.85 if side else 1.), z - side * h * .23)
        tube(mesh, [(x, y, z), (x + side * h * .28, y + h * .50, z), end],
             h * .116, color, "porcelain", sides=9)
        globe(mesh, end, (h * .103, h * .125, h * .103), mul(color, .98), sides=9, rows=6)


def coral_tank(mesh):
    aquarium_case(mesh, .83, .45, .51, (.64, .73, .77))
    riverbed(mesh, 0., .082, 0., .74, .37, (1., .91, .67))
    coral_branch(mesh, -.215, .018, .228, (1., .56, .53))
    coral_branch(mesh, .223, -.071, .282, (.86, .55, .88))
    coral_branch(mesh, .04, -.041, .179, (1., .77, .43))
    for i in range(4):
        x = -.125 + i * .055
        globe(mesh, (x, .103, .15 - i * .023), (.037, .036, .031), (.57, .82, .66), sides=10, rows=5)
    fish(mesh, "MotionFish1", (-.081, .335, .047), .105, 1., (.62, .83, 1.), (.91, .98, .62))
    fish(mesh, "MotionFish2", (.141, .241, .099), .102, -1., (1., .66, .42), (1., .91, .72))
    bubble_column(mesh, (.268, .282, -.11))


def jellyfish_tank(mesh):
    radius = .213
    profile(mesh, 0., .071, ((0., radius), (.19, .229), (.79, .229), (1., radius)),
            (.49, .58, .72), "metal", "satin", sides=28)
    profile(mesh, .068, .611, ((0., radius), (1., radius)), GLASS, "porcelain", "glass", sides=28)
    profile(mesh, .602, .637, ((0., radius), (.23, .224), (.83, .224), (1., .203)),
            (.61, .69, .88), "metal", "satin", sides=28)
    jelly(mesh, "MotionJelly1", (-.066, .408, .062), .084, .169, (.73, .82, 1.), 6)
    jelly(mesh, "MotionJelly2", (.093, .329, -.077), .069, .154, (.89, .72, .97), 6)
    jelly(mesh, "MotionJelly3", (.078, .508, .066), .051, .13, (.88, .96, 1.), 5)
    bubbles = mesh.part("MotionBubbles", (0., .303, 0.))
    for i in range(7):
        r = .121 + .013 * (i % 3)
        globe(bubbles, (r * cos(i * 2.399), .116 + i * .063, r * sin(i * 2.399)),
              (.009, .011, .009), (.85, 1., 1.), material="glass", sides=8, rows=5)


def betta_tank(mesh):
    aquarium_case(mesh, .39, .305, .37, (.56, .66, .69))
    riverbed(mesh, 0., .083, 0., .34, .25, (.74, .68, .59))
    river_grass(mesh, (-.091, .076, -.099), .156, RIVER_GREEN, .046)
    river_grass(mesh, (.108, .076, -.089), .12, FERN_GREEN, .043)
    fish(mesh, "MotionFish1", (.047, .218, .024), .145, 1., (.70, .63, 1.), (1., .56, .83), True)
    bubble_column(mesh, (-.117, .177, -.071), .004)
    globe(mesh, (-.091, .104, -.084), (.045, .046, .036), (.69, .67, .62), "granite", sides=9, rows=5)


def wall_aquarium(mesh):
    aquarium_case(mesh, 1.47, .234, .568, (.74, .70, .61), wall=True)
    riverbed(mesh, 0., .096, 0., 1.40, .20, (.89, .82, .65))
    for x, color in ((-.52, FERN_GREEN), (-.34, RIVER_GREEN), (.18, LEAF_GREEN), (.55, RIVER_GREEN)):
        river_grass(mesh, (x, .082, -.034), .33 if x < 0. else .25, color, .068)
    for x, h, color in ((-.59, .28, (1., .57, .51)), (-.18, .19, (.84, .59, .92)),
                        (.42, .26, (.99, .75, .51))):
        coral_branch(mesh, x, .022, h, color)
    for i, (x, y) in enumerate(((-.43, .36), (-.24, .30), (.021, .426), (.25, .306), (.47, .39))):
        fish(mesh, f"MotionFish{i + 1}", (x, y, .012), .115 + .014 * (i % 2), (-1.) ** i,
             (.52, .78 + .05 * (i % 3), 1.), (1., .61 + .10 * (i % 3), .42))
    bubble_column(mesh, (.38, .344, -.056), .0045)


def micro_ecosphere(mesh):
    profile(mesh, 0., .031, ((0., .121), (.22, .132), (.86, .132), (1., .119)),
            (.86, .75, .58), "timber")
    globe(mesh, (0., .15, 0.), (.131, .144, .125), GLASS, material="glass", sides=24, rows=12)
    globe(mesh, (0., .056, 0.), (.102, .035, .097), SILT, "earth", sides=16, rows=6)
    riverbed(mesh, 0., .075, 0., .18, .14, (.82, .75, .61))
    for x, z, height in ((-.059, -.024, .125), (.035, -.041, .103), (.014, .036, .088)):
        river_grass(mesh, (x, .074, z), height, RIVER_GREEN, .032)
    globe(mesh, (.047, .095, .035), (.027, .027, .016), (1., .63, .48), sides=12, rows=6)
    bubbles = mesh.part("MotionBubbles", (0., .178, 0.))
    for angle in (.3, 1.8, 3., 4.8):
        globe(bubbles, (.071 * cos(angle), .128 + .020 * angle, .068 * sin(angle)),
              (.006, .010, .006), (.88, 1., 1.), material="glass", sides=8, rows=5)


BUILDERS.update({
    "catalog_goldfish_tank": goldfish_tank,
    "catalog_planted_tank": planted_tank,
    "catalog_coral_tank": coral_tank,
    "catalog_jellyfish_tank": jellyfish_tank,
    "catalog_betta_tank": betta_tank,
    "catalog_wall_aquarium": wall_aquarium,
    "catalog_micro_ecosphere": micro_ecosphere,
})

ITEMS.update({
    "catalog_goldfish_tank": dict(name="金鱼缸", tabletop=True, motion=[
        ("MotionFish1", "x", .081, 6.2, "idle"),
        ("MotionFish1", "y", .010, 6.2, "idle", 1.5),
        ("MotionFish1", "ry", 9., 6.2, "idle", 1.5),
        ("MotionFish2", "x", .063, 7.4, "idle", 2.1),
        ("MotionFish2", "y", .013, 7.4, "idle", .3),
        ("MotionFish2", "ry", 12., 7.4, "idle", .3),
        ("MotionBubbles", "y", .037, 4.2, "idle", .9),
    ]),
    "catalog_planted_tank": dict(name="草缸", tabletop=True, motion=[
        *((f"MotionFish{i}", "x", .063, 5.5, "idle", i * .25) for i in range(1, 5)),
        *((f"MotionFish{i}", "y", .009, 5.5, "idle", 1.35 + i * .25) for i in range(1, 5)),
        ("MotionBubbles", "y", .025, 4.8, "idle", 1.2),
    ]),
    "catalog_coral_tank": dict(name="海水珊瑚缸", tabletop=True, motion=[
        ("MotionFish1", "x", .093, 7.9, "idle", .55),
        ("MotionFish1", "y", .014, 7.9, "idle", 2.5),
        ("MotionFish2", "x", .068, 6.4, "idle", 1.3),
        ("MotionFish2", "y", .011, 6.4, "idle", 2.9),
        ("MotionBubbles", "y", .041, 5.2, "idle"),
    ]),
    "catalog_jellyfish_tank": dict(name="圆柱形水母缸", tabletop=True, motion=[
        ("MotionJelly1", "y", .024, 4.4, "idle"),
        ("MotionJelly1", "rz", 3., 4.4, "idle", 1.1),
        ("MotionJelly2", "y", .028, 5.7, "idle", 2.1),
        ("MotionJelly2", "rz", -2.7, 5.7, "idle", .65),
        ("MotionJelly3", "y", .019, 4.9, "idle", 2.4),
        ("MotionJelly3", "sx", .045, 4.9, "idle", 1.2),
        ("MotionBubbles", "y", .025, 5.4, "idle", 1.5),
    ]),
    "catalog_betta_tank": dict(name="桌面斗鱼缸", tabletop=True, motion=[
        ("MotionFish1", "x", .035, 6.8, "idle"),
        ("MotionFish1", "y", .009, 6.8, "idle", 1.7),
        ("MotionFish1", "ry", 9., 6.8, "idle", 1.7),
        ("MotionBubbles", "y", .022, 4.2, "idle", .7),
    ]),
    "catalog_wall_aquarium": dict(name="大型嵌墙鱼缸", mount="wall", motion=[
        *((f"MotionFish{i}", "x", .086 + .010 * (i % 2), 6.7 + .32 * i, "idle", i * .51)
          for i in range(1, 6)),
        *((f"MotionFish{i}", "y", .012, 6.7 + .32 * i, "idle", 1.67 + i * .61)
          for i in range(1, 6)),
        ("MotionBubbles", "y", .041, 5.7, "idle", 2.3),
    ]),
    "catalog_micro_ecosphere": dict(name="微型生态瓶", tabletop=True,
                                    motion=[("MotionBubbles", "y", .014, 5.8, "idle", 1.6)]),
})


def planter(mesh, x, z, bottom, height, radius, color):
    profile(mesh, bottom, bottom + height, ((0., radius * .65), (.09, radius * .72),
            (.74, radius * .92), (.78, radius), (.96, radius), (1., radius * .95)),
            color, "porcelain", "satin", x, z)
    soil = bottom + height
    profile(mesh, soil, soil + .005, ((0., radius * .83), (1., radius * .84)), SILT, "earth", x=x, z=z)
    return soil + .005


def hanging_pothos(mesh):
    canopy = (0., .943, 0.)
    profile(mesh, .925, .975, ((0., .037), (.29, .061), (.92, .067), (1., .064)),
            BRASS, "metal", "satin")
    mesh = mesh.part("MotionHangingPot", canopy)
    soil = planter(mesh, 0., 0., .435, .177, .194, (.77, .82, .72))
    for angle in (.35, 2.45, 4.55):
        x, z = .167 * cos(angle), .167 * sin(angle)
        tube(mesh, [(x, .578, z), (x * .78, .674, z * .78), canopy],
             .007, (.91, .79, .59), "card", "matte", sides=8)
    for index in range(5):
        angle = index * tau / 5
        points = [(0., soil, 0.)]
        for step in range(5):
            reach = .173 + .021 * step
            curl = angle + sin(step * 1.3) * .25
            points.append((cos(curl) * reach, soil + .052 - step * (.10 + .006 * index), sin(curl) * reach))
        tube(mesh, points, .006, RIVER_GREEN, "porcelain", sides=7)
        for step, base in enumerate(points[1:]):
            tilt = angle + (-.64 if step % 2 else .60)
            tip = add(base, (.118 * cos(tilt), -.082 + .013 * (step % 2), .118 * sin(tilt)))
            leaf(mesh, base, tip, .043 + .006 * (step % 3), LEAF_GREEN if step % 2 else FERN_GREEN,
                 (cos(angle), .55, sin(angle)))


def monstera_leaf(mesh, base, tip, width):
    direction = sub(tip, base)
    side = unit(cross(direction, (0., .55, .84)))
    # 圆齿错开并留出间隙，使龟背叶的裂边在缩略图上仍然可见。
    for index in range(4):
        along = .16 + .16 * index
        join = add(base, mul(direction, along))
        reach = width * (1. - abs(.42 - along) * .83)
        for flip in (-1., 1.):
            end = add(add(join, mul(direction, .18)), mul(side, flip * reach))
            leaf(mesh, join, end, width * .22, LEAF_GREEN if flip < 0. else (.38, .71, .36))
    leaf(mesh, add(base, mul(direction, .47)), tip, width * .30, LEAF_GREEN)
    tube(mesh, [base, add(base, mul(direction, .49)), tip], .004,
         (.67, .83, .40), "porcelain", sides=7)


def monstera(mesh):
    soil = planter(mesh, 0., 0., 0., .34, .232, (.88, .75, .59))
    leaves = ((-.183, .83, .105, -.24, .12, .145), (.163, .881, .105, .265, .10, .16),
              (-.103, 1.01, -.102, -.200, .12, .147), (.096, 1.109, -.058, .152, .13, .148),
              (.18, .748, -.198, .22, .044, .137), (-.136, .712, .17, -.148, -.022, .102))
    for i, (x, y, z, offset, rise, width) in enumerate(leaves, 1):
        root = (x * .15, soil, z * .14)
        frond = mesh.part(f"MotionFrond{i}", root)
        stem = (x, y, z)
        tube(frond, [root, (x * .38, .565, z * .4), stem],
             .011, (.39, .67, .34), "porcelain", sides=8)
        monstera_leaf(frond, stem, (x + offset, y + rise, z + .097), width)


def cactus_arm(mesh, x, z, bottom, height, radius, color):
    profile(mesh, bottom, bottom + height, ((0., radius * .76), (.18, radius), (.72, radius),
            (.92, radius * .80), (1., radius * .38)), color, x=x, z=z, sides=9)
    for spoke in range(0, 9, 2):
        a = tau * spoke / 9
        for level in range(3):
            y = bottom + height * (.28 + .23 * level)
            p = (x + radius * .955 * cos(a), y, z + radius * .955 * sin(a))
            globe(mesh, p, (.006, .009, .006), (.91, .85, .57), sides=7, rows=4)


def cactus_arrangement(mesh):
    soil = planter(mesh, 0., 0., 0., .146, .206, (.91, .68, .56))
    cactus_arm(mesh, -.062, -.04, soil, .248, .067, RIVER_GREEN)
    cactus_arm(mesh, -.127, -.022, soil + .072, .122, .035, (.37, .69, .42))
    cactus_arm(mesh, .058, .045, soil, .118, .064, LEAF_GREEN)
    cactus_arm(mesh, .08, -.071, soil, .177, .045, (.56, .74, .39))
    bloom = mesh.part("MotionBloom", (.057, soil + .118, .044))
    for index in range(6):
        a = tau * index / 6
        globe(bloom, (.057 + .022 * cos(a), soil + .127, .044 + .022 * sin(a)), (.014, .013, .014),
              (1., .47, .50), sides=8, rows=5)
    globe(bloom, (.057, soil + .135, .044), (.012, .010, .012), (1., .82, .45), sides=8, rows=5)
    riverbed(mesh, 0., soil, 0., .246, .22, (.88, .79, .60))


def bonsai(mesh):
    blue = (.66, .79, .92)
    box(mesh, (-.245, .016, -.151), (.245, .116, .151), "porcelain", .021, blue, "satin")
    box(mesh, (-.247, .095, -.155), (.247, .128, .155), "porcelain", .012, blue, "satin")
    for x in (-.16, .16):
        for z in (-.095, .095):
            box(mesh, (x - .041, 0., z - .032), (x + .041, .035, z + .032),
                "porcelain", .006, blue, "satin")
    box(mesh, (-.211, .122, -.121), (.211, .136, .121), "earth", .007, SILT)
    bark = (.66, .5, .34)
    trunk = [(0., .132, .01), (.047, .208, -.02), (.012, .299, -.027),
             (.089, .393, -.048), (.061, .495, -.030)]
    for i, (a, b) in enumerate(zip(trunk, trunk[1:])):
        tube(mesh, [a, b], .044 - .009 * i, bark, "timber", "matte")
    clusters = ((-.148, .295, .049, .123, .066, 1), (.178, .402, .050, .117, .092, 2),
                (-.074, .463, -.083, .133, .099, 3), (.089, .529, -.037, .114, .09, 4))
    for x, y, z, width, depth, level in clusters:
        branch = mesh.part(f"MotionBranch{level}", trunk[level])
        tube(branch, [trunk[level], (x * .68, y - .035, z * .53), (x, y, z)], .017,
             bark, "timber", "matte")
        for i in range(4):
            angle = i * pi / 2 + level * .5
            color = mul(LEAF_GREEN, .84 + .06 * i)
            globe(branch, (x + .55 * width * cos(angle), y + .016 * (i % 3), z + .49 * depth * sin(angle)),
                  (width * .62, .035 + .006 * (i % 2), depth * .74), color, sides=10, rows=5)


def moss_terrarium(mesh):
    profile(mesh, 0., .283, ((0., .113), (.075, .155), (.62, .164), (.81, .155), (1., .093)),
            GLASS, "porcelain", "glass", sides=24)
    profile(mesh, .264, .305, ((0., .088), (.29, .104), (.92, .104), (1., .09)),
            (.91, .75, .49), "card", sides=18)
    globe(mesh, (0., .042, 0.), (.143, .034, .138), SILT, "earth", sides=16, rows=5)
    for i in range(13):
        angle, r = i * 2.399, .025 + .02 * (i % 5)
        p = (r * cos(angle), .070 + .006 * (i % 3), r * sin(angle))
        globe(mesh, p, (.044, .025 + .007 * (i % 4), .037), mul(FERN_GREEN, .72 + .08 * (i % 4)),
              sides=10, rows=5)
    for i in range(3):
        x, z, top = -.032 + .036 * i, .027 - .020 * i, .144 + .024 * (i % 2)
        root = (x, .091, z)
        mushroom = mesh.part(f"MotionMushroom{i + 1}", root)
        tube(mushroom, [root, (x, top, z)], .0065, (1., .82, .65), "porcelain", sides=7)
        globe(mushroom, (x, top, z), (.021, .014, .019), (1., .56, .43), sides=9, rows=5)


def dried_bouquet(mesh):
    profile(mesh, 0., .305, ((0., .094), (.12, .104), (.46, .121), (.74, .089), (.93, .056), (1., .061)),
            (.91, .74, .63), "porcelain", "satin")
    profile(mesh, .296, .31, ((0., .047), (1., .047)), (.54, .44, .38), "earth")
    palettes = ((.99, .80, .53), (.89, .60, .60), (.97, .90, .68))
    for i in range(15):
        angle = i * 2.399
        r = .076 + .034 * (i % 4)
        x, y, z = r * cos(angle), .45 + .041 * (i % 7), r * sin(angle)
        root = (x * .13, .3, z * .13)
        # 只让伸出束口最远的五枝摆动，紧密的中心随花瓶静置。
        stalk = mesh.part(f"MotionStalk{i}", root) if i in (2, 5, 6, 10, 13) else mesh
        tube(stalk, [root, (x * .68, .37, z * .68), (x, y, z)], .0037,
             (.86, .70, .48), "card", "matte", sides=7)
        for j in range(4):
            branch = (x + cos(angle + 1.) * .015 * (j - 1.5), y + .010 * j, z + sin(angle) * .018)
            globe(stalk, branch, (.010, .019, .012), palettes[i % 3], "porcelain",
                  up=(cos(angle) * .4, 1., sin(angle) * .4), sides=7, rows=5)


def vine_wall(mesh):
    frame = (.81, .72, .60)
    for x in (-.395, .395):
        box(mesh, (x - .023, 0., -.017), (x + .023, .71, .034), "timber", .007, frame)
    for y in (.034, .235, .432, .674):
        box(mesh, (-.413, y - .016, -.016), (.413, y + .016, .033), "timber", .006, frame)
    for i in range(4):
        start = -.30 + .197 * i
        points = [(start + .065 * sin(1.14 * step + i), .048 + .066 * step,
                   .043 + .017 * sin(step * .75 + i)) for step in range(10)]
        tube(mesh, points, .009, (.30, .57, .30), "porcelain", sides=7)
        for step, base in enumerate(points[1:]):
            flip = 1. if (step + i) % 2 else -1.
            tip = add(base, (flip * (.10 + .018 * (i % 2)), .041, .020))
            blade = mesh.part(f"MotionVine{i + 1}Leaf{step}", base) if step in (2, 6) else mesh
            leaf(blade, base, tip, .033 + .008 * (step % 3), FERN_GREEN if i % 2 else LEAF_GREEN)


def greenhouse_cabinet(mesh):
    width, depth, height = .82, .46, 1.19
    x, z = width / 2, depth / 2
    painted = (.57, .72, .65)
    glass = (.81, .94, .90)
    panes(mesh, width, depth, .15, height - .023, glass, front=False)
    for sx in (-x, x):
        for sz in (-z, z):
            box(mesh, (sx - .020, 0., sz - .019), (sx + .020, height, sz + .019),
                "porcelain", .006, painted, "satin")
    for y in (.142, .475, .792, 1.143):
        box(mesh, (-x - .014, y - .015, -z - .015), (x + .014, y + .016, z + .015),
            "porcelain", .008, painted, "satin")
    for side in (-1., 1.):
        door = mesh.part("MotionDoorLeft" if side < 0. else "MotionDoorRight", (side * x, .16, z + .008))
        outside = side * x
        low, high = sorted((0., outside))
        door.face([(low, .15, z), (high, .15, z), (high, height - .023, z), (low, height - .023, z)],
                  (0., 0., 1.), "porcelain", tint=glass, material="glass")
        box(door, (low + .012, .16, z + .003), (high - .012, .183, z + .024),
            "metal", .005, painted, "satin")
        center_low, center_high = sorted((.002 * side, .014 * side))
        box(door, (center_low, .158, z + .003), (center_high, 1.14, z + .024), "metal", .003, painted, "satin")
        tube(door, [(side * .063, .685, z + .020), (side * .063, .685, z + .051), (side * .063, .585, z + .051),
                    (side * .063, .585, z + .020)], .007, BRASS, sides=8)
    for i, (px, py, pz) in enumerate(((-.23, .807, -.052), (0., .807, .035), (.215, .807, -.04),
                                        (-.205, .491, .05), (.183, .491, -.051),
                                        (-.167, .158, .018), (.175, .158, .022))):
        soil = planter(mesh, px, pz, py, .068 + .013 * (i % 2), .065 + .007 * (i % 3),
                       (.83 + .048 * (i % 3), .73 - .05 * (i % 2), .65 - .045 * (i % 2)))
        root = (px, soil, pz)
        foliage = mesh.part(f"MotionSprig{i}", root) if i in (1, 3, 6) else mesh
        river_grass(foliage, root, .12 + .027 * (i % 4), FERN_GREEN if i % 2 else LEAF_GREEN, .081)


def giant_mushroom(mesh):
    soil = planter(mesh, 0., 0., 0., .253, .237, (.79, .69, .58))
    cream = (1., .90, .70)
    profile(mesh, soil, .733, ((0., .108), (.12, .116), (.42, .096), (.81, .081), (1., .124)),
            cream, x=-.037, z=.004)
    cap = mesh.part("MotionMushroomCap", (-.036, .713, .009))
    profile(cap, .65, .991, ((0., .294), (.07, .328), (.23, .341), (.52, .301), (.81, .196), (1., .048)),
            (.87, .46, .36), x=-.036, z=.009, sides=24)
    for i in range(16):
        a = tau * i / 16
        dx, dz = cos(a), sin(a)
        tube(cap, [(-.037 + .100 * dx, .662, .004 + .100 * dz),
                    (-.037 + .286 * dx, .650 + .006 * (i % 2), .004 + .286 * dz)],
             .009, cream, "porcelain", sides=8)
    for i in range(10):
        a = 2.399 * i
        y, radius = ((.801, .328), (.877, .28), (.95, .156))[i % 3]
        position = (-.036 + radius * cos(a), y, .009 + radius * sin(a))
        globe(cap, position, (.034 + .010 * (i % 3), .009, .031), cream,
              up=(cos(a), .55 + .40 * (i % 3), sin(a)), sides=10, rows=5)
    for x, z, high in ((.132, .085, .184), (.041, .142, .125), (-.155, .105, .163)):
        tube(mesh, [(x, soil, z), (x, soil + high, z)], .019, cream, "porcelain", sides=9)
        globe(mesh, (x, soil + high, z), (.064, .042, .056), (.96, .68, .42), sides=14, rows=6)


BUILDERS.update({
    "catalog_hanging_pothos": hanging_pothos,
    "catalog_monstera": monstera,
    "catalog_cactus_arrangement": cactus_arrangement,
    "catalog_bonsai": bonsai,
    "catalog_moss_terrarium": moss_terrarium,
    "catalog_dried_bouquet": dried_bouquet,
    "catalog_vine_wall": vine_wall,
    "catalog_greenhouse_cabinet": greenhouse_cabinet,
    "catalog_giant_mushroom": giant_mushroom,
})

ITEMS.update({
    "catalog_hanging_pothos": dict(name="吊挂绿萝", mount="ceiling", motion=[
        ("MotionHangingPot", "rx", 1.1, 6.7, "idle"),
        ("MotionHangingPot", "rz", 1.6, 6.7, "idle", 1.65),
    ]),
    "catalog_monstera": dict(name="龟背竹", motion=[
        (f"MotionFrond{i}", "rz" if i % 2 else "rx", 1.7 + .24 * (i % 3), 4.4 + .2 * i, "idle", i * .42)
        for i in range(1, 7)
    ]),
    "catalog_cactus_arrangement": dict(name="仙人掌组合", tabletop=True, motion=[
        ("MotionBloom", "sx", .075, 5.3, "idle"),
        ("MotionBloom", "sz", .075, 5.3, "idle"),
    ]),
    "catalog_bonsai": dict(name="室内盆景", tabletop=True, motion=[
        (f"MotionBranch{i}", "rz" if i % 2 else "rx", 1.65 + .24 * i, 4.2 + .31 * i, "idle", i * .55)
        for i in range(1, 5)
    ]),
    "catalog_moss_terrarium": dict(name="苔藓瓶", tabletop=True, motion=[
        (f"MotionMushroom{i}", "rz", 2.8 + .28 * i, 4.8 + .34 * i, "idle", i * .66)
        for i in range(1, 4)
    ]),
    "catalog_dried_bouquet": dict(name="干花束", tabletop=True, motion=[
        (f"MotionStalk{i}", "rz" if i % 2 else "rx", 1.45 + .23 * (i % 3), 4.9 + .3 * (i % 4),
         "idle", .34 * (i % 5)) for i in (2, 5, 6, 10, 13)
    ]),
    "catalog_vine_wall": dict(name="藤蔓墙", mount="wall", motion=[
        (f"MotionVine{i}Leaf{step}", "ry", 6.1 - .4 * i, 3.8 + .23 * i,
         "idle", .43 * i + .14 * step) for i in range(1, 5) for step in (2, 6)
    ]),
    "catalog_greenhouse_cabinet": dict(name="玻璃温室柜", motion=[
        ("MotionDoorLeft", "ry", -25., 1.7, "open"),
        ("MotionDoorRight", "ry", 25., 1.7, "open", .08),
        *((f"MotionSprig{i}", "rz", 3.2, 4.6, "idle", i * .48) for i in (1, 3, 6)),
    ]),
    "catalog_giant_mushroom": dict(name="巨型蘑菇盆栽", motion=[
        ("MotionMushroomCap", "sy", -.11, .53, "press"),
        ("MotionMushroomCap", "sx", .073, .53, "press"),
        ("MotionMushroomCap", "sz", .073, .53, "press"),
    ]),
})


CREAM_CLOTH = (1., .93, .78)
THREAD = (.68, .60, .51)


def plush(mesh, center, radii, color, up=(0., 1., 0.)):
    globe(mesh, center, radii, color, "plaster", up=up, sides=16, rows=9)


def button(mesh, center, radius, color=(.66, .66, .62)):
    x, y, z = center
    globe(mesh, center, (radius, radius, radius * .37), color, "graphite", "satin", sides=12, rows=6)
    thread = (.99, .92, .72)
    for offset in (-.24, .24):
        tube(mesh, [(x - radius * .38, y + radius * offset, z + radius * .32),
                    (x + radius * .36, y + radius * offset, z + radius * .32)],
             radius * .065, thread, "plaster", "matte", sides=6)


def sewn_face(mesh, x, y, z, half_width, scale, happy=False):
    for side in (-1., 1.):
        globe(mesh, (x + side * half_width, y, z), (.014 * scale, .019 * scale, .009 * scale),
              (.56, .49, .41), "graphite", sides=10, rows=6)
    if happy:
        tube(mesh, [(x - .023 * scale, y - .031 * scale, z),
                    (x, y - .048 * scale, z + .008 * scale),
                    (x + .023 * scale, y - .031 * scale, z)],
             .004 * scale, THREAD, "graphite", "matte", sides=7)


def block_dog_plush(mesh):
    cream = (1., .88, .70)
    tan = (.78, .55, .39)
    box(mesh, (-.223, .055, -.131), (.226, .308, .137), "plaster", .053, cream)
    box(mesh, (-.181, .276, -.127), (.181, .569, .175), "plaster", .058, cream)
    for side in (-1., 1.):
        x = side * .192
        ear = mesh.part("MotionEarLeft" if side < 0. else "MotionEarRight", (side * .161, .535, -.008))
        plush(ear, (x, .436, -.008), (.080, .145, .057), tan if side < 0. else (.92, .69, .47),
              up=(side * -.29, 1., 0.))
        plush(mesh, (side * .151, .076, .138), (.076, .074, .074), CREAM_CLOTH)
    plush(mesh, (-.084, .414, .161), (.061, .072, .027), tan, up=(.17, 1., 0.))
    plush(mesh, (0., .367, .17), (.090, .064, .053), CREAM_CLOTH)
    sewn_face(mesh, 0., .437, .181, .076, .94)
    globe(mesh, (0., .382, .224), (.026, .018, .011), (.54, .46, .42), "graphite", sides=12, rows=6)
    extrude(mesh, [(-.109, .305), (.108, .305), (.046, .222), (-.027, .207)], .131, .146,
            "plaster", (.53, .76, .68))
    plush(mesh, (.217, .213, -.075), (.079, .096, .045), tan, up=(-.72, 1., -.2))


def sunflower_cushion(mesh):
    # 阳光黄布瓣包着无表情的菱形绗缝中心。
    petals = ((1., .83, .46), (1., .74, .32), (.97, .78, .41))
    for i in range(13):
        angle = tau * i / 13
        x, y = cos(angle), sin(angle)
        # 独立上排花瓣，下排继续承担完整落地轮廓。
        piece = mesh.part(f"MotionPetal{i}", (.205 * x, .426 + .212 * y, -.009)) if i in (1, 3, 5) else mesh
        plush(piece, (.294 * x, .426 + .292 * y, -.009 + .015 * (i % 2)),
              (.119, .144, .075), petals[i % 3], up=(x, y, 0.))
    plush(mesh, (0., .426, 0.), (.282, .267, .122), (.82, .60, .39))
    for row in range(-3, 4):
        for column in range(-3, 4):
            x = .061 * (column + .48 * (row % 2))
            dy = row * .059
            distance = (x / .282) ** 2 + (dy / .267) ** 2
            if distance > .76:
                continue
            z = .122 * (1. - distance) ** .5
            globe(mesh, (x, .426 + dy, z + .001), (.009, .014, .007), (.97, .77, .51), "card",
                  up=(.42, 1., 0.), sides=7, rows=4)


def seedling_doll(mesh):
    green = (.63, .83, .46)
    plush(mesh, (0., .183, -.028), (.112, .142, .095), green, up=(.21, 1., -.11))
    plush(mesh, (.005, .337, .009), (.122, .102, .095), (.72, .90, .52))
    sprout = mesh.part("MotionTuft", (.006, .407, -.007))
    plush(sprout, (.016, .453, -.009), (.028, .064, .022), green, up=(.34, 1., -.10))
    plush(sprout, (-.059, .503, -.010), (.035, .101, .026), (.52, .79, .54), up=(-1., .78, 0.))
    plush(sprout, (.081, .516, -.018), (.029, .079, .022), (.57, .82, .45), up=(.89, .77, 0.))
    for side in (-1., 1.):
        plush(mesh, (side * .082, .07, .046), (.055, .056, .078), CREAM_CLOTH)
    plush(mesh, (-.104, .182, -.01), (.033, .073, .033), (.61, .81, .50), up=(.85, 1., 0.))
    plush(mesh, (.113, .196, .005), (.035, .079, .034), green, up=(-.52, 1., -.1))
    plush(mesh, (0., .157, .044), (.071, .077, .028), CREAM_CLOTH)
    sewn_face(mesh, .013, .353, .094, .040, .68, True)
    button(mesh, (0., .153, .072), .016, (.68, .72, .57))


def shark_cushion(mesh):
    blue = (.53, .72, .91)
    sky = (.67, .83, .97)
    plush(mesh, (.039, .234, 0.), (.177, .419, .196), blue, up=(1., .05, 0.))
    plush(mesh, (.117, .159, .012), (.113, .34, .167), (.91, .95, .90), up=(1., -.041, 0.))
    plush(mesh, (-.013, .407, -.028), (.104, .139, .049), (.45, .64, .83), up=(-.49, .95, 0.))
    tail = mesh.part("MotionTail", (-.319, .256, -.015))
    plush(tail, (-.381, .264, -.017), (.104, .072, .083), sky, up=(.42, 1., 0.))
    plush(tail, (-.471, .329, -.02), (.068, .145, .060), blue, up=(-.71, .91, 0.))
    plush(tail, (-.477, .195, -.024), (.055, .122, .055), (.49, .67, .88), up=(.68, .84, 0.))
    for side in (-1., 1.):
        plush(mesh, (.008, .146, side * .175), (.046, .148, .097), sky, up=(-.62, -.14, side * .85))
        globe(mesh, (.284, .287, side * .143), (.022, .023, .014),
              (.45, .49, .51), "graphite", sides=10, rows=6)
        for i in range(3):
            x = .080 - .033 * i
            tube(mesh, [(x, .267, side * .176), (x - .006, .215, side * .178)],
                 .0038, (.58, .65, .69), "graphite", "matte", sides=6)
    tube(mesh, [(.278, .161, .141), (.375, .17, .105), (.434, .183, .045)],
         .007, (.57, .58, .53), "graphite", "matte", sides=7)


def teddy_bear(mesh):
    bear = (.82, .60, .42)
    paws = (.92, .77, .59)
    plush(mesh, (0., .332, -.040), (.226, .269, .174), bear)
    plush(mesh, (0., .342, .097), (.160, .182, .059), paws)
    plush(mesh, (0., .702, -.005), (.224, .188, .173), bear)
    for side in (-1., 1.):
        x = side * .165
        plush(mesh, (x, .84, -.028), (.104, .103, .058), bear, up=(side * .18, 1., 0.))
        plush(mesh, (x, .845, .020), (.059, .058, .019), paws)
        plush(mesh, (side * .221, .293, .037), (.085, .170, .090), bear, up=(side * -.41, 1., -.22))
        plush(mesh, (side * .149, .123, .116), (.112, .116, .130), bear)
        plush(mesh, (side * .149, .106, .220), (.072, .076, .040), paws)
    plush(mesh, (0., .642, .146), (.115, .075, .061), paws)
    sewn_face(mesh, 0., .722, .151, .074, 1.09)
    globe(mesh, (0., .671, .206), (.033, .020, .014), (.44, .41, .38), "graphite", sides=12, rows=6)
    tube(mesh, [(0., .668, .211), (0., .635, .204), (.024, .627, .2)],
         .005, (.54, .49, .43), "graphite", "matte", sides=7)
    bow = mesh.part("MotionBow", (0., .522, .148))
    for side in (-1., 1.):
        plush(bow, (side * .055, .522, .143), (.067, .034, .025), (.53, .74, .69),
              up=(side * .91, .42, 0.))
    button(mesh, (0., .522, .165), .025, (.61, .69, .54))


def duck_plush(mesh):
    yellow = (1., .88, .53)
    gold = (1., .72, .42)
    plush(mesh, (0., .132, -.031), (.145, .123, .162), yellow)
    plush(mesh, (0., .276, .03), (.109, .105, .115), yellow)
    plush(mesh, (0., .233, .126), (.072, .032, .058), (1., .57, .34))
    plush(mesh, (.013, .225, -.143), (.067, .060, .080), gold, up=(0., 1., -.44))
    plush(mesh, (-.027, .371, .028), (.021, .040, .024), gold, up=(-.52, 1., -.28))
    for side in (-1., 1.):
        plush(mesh, (side * .058, .028, .056), (.050, .026, .078), (1., .62, .41),
              up=(side * .12, 1., 0.))
        wing = mesh.part("MotionWingLeft" if side < 0. else "MotionWingRight", (side * .10, .173, -.014))
        plush(wing, (side * .123, .143, -.019), (.054, .074, .107), gold, up=(side * .41, .85, -.41))
    sewn_face(mesh, 0., .294, .120, .053, .70)
    tube(mesh, [(-.049, .231, .164), (0., .227, .183), (.048, .231, .164)], .0033,
         (.87, .57, .38), "card", "matte", sides=7)


def stitched_monster(mesh):
    violet = (.77, .64, .91)
    sage = (.58, .79, .72)
    plush(mesh, (0., .17, -.01), (.126, .159, .086), violet, up=(.17, 1., 0.))
    left = mesh.part("MotionEarLeft", (-.084, .265, -.009))
    right = mesh.part("MotionEarRight", (.070, .249, -.013))
    plush(left, (-.075, .292, -.016), (.057, .107, .044), violet, up=(.27, 1., -.16))
    plush(right, (.093, .288, -.019), (.046, .078, .042), sage, up=(-.61, 1., 0.))
    plush(mesh, (-.126, .173, -.015), (.038, .066, .035), sage, up=(.64, 1., 0.))
    plush(mesh, (.130, .181, .009), (.038, .081, .039), violet, up=(-.59, 1., 0.))
    plush(mesh, (-.072, .053, .047), (.049, .053, .052), sage)
    plush(mesh, (.073, .053, .047), (.049, .050, .054), (.91, .68, .78))
    plush(mesh, (.031, .112, .064), (.068, .049, .022), sage, up=(.21, 1., 0.))
    button(mesh, (-.041, .218, .067), .034, (.66, .70, .79))
    globe(mesh, (.051, .224, .071), (.015, .020, .010), (.56, .50, .56),
          "graphite", sides=9, rows=6)
    tube(mesh, [(-.032, .173, .081), (.001, .160, .086), (.045, .174, .083)],
         .004, THREAD, "graphite", "matte", sides=7)
    for i in range(5):
        x = -.007 + .019 * i
        tube(mesh, [(x, .091 + i * .006, .084), (x + .009, .100 + i * .006, .088)],
             .003, (.97, .90, .76), "plaster", "matte", sides=6)


def carton_cat(mesh):
    kraft = (.98, .86, .70)
    box(mesh, (-.238, 0., -.183), (.238, .047, .183), "card", .006, kraft)
    for x in (-.226, .226):
        box(mesh, (x - .012, .023, -.181), (x + .012, .262, .181), "card", .005, kraft)
    for z in (-.174, .174):
        box(mesh, (-.228, .018, z - .012), (.228, .257, z + .012), "card", .005, kraft)
    # 敞开的三片纸板让头与搭在前沿的两只爪清晰可见。
    tube(mesh, [(-.230, .259, -.179), (-.27, .296, -.179), (-.27, .296, .152)],
         .008, kraft, "card", "matte", sides=8)
    mesh.face([(-.228, .261, -.174), (-.267, .294, -.175), (-.267, .294, .157), (-.228, .261, .157)],
              (0., 1., 0.), "card", tint=kraft)
    mesh.face([(.229, .261, -.174), (.287, .284, -.174), (.287, .284, .168), (.229, .261, .168)],
              (0., 1., 0.), "card", tint=kraft)
    mesh.face([(-.224, .259, -.177), (.224, .259, -.177), (.225, .319, -.237), (-.226, .319, -.237)],
              (0., 1., 0.), "card", tint=kraft)
    tabby = (.70, .73, .76)
    plush(mesh, (0., .201, .013), (.142, .14, .119), tabby)
    # 纸箱、胸口和扒住纸箱的爪保持原状，连同耳朵和五官活动整颗头。
    head = mesh.part("MotionCatHead", (-.020, .272, .052))
    plush(head, (-.023, .348, .064), (.153, .110, .114), tabby)
    for side in (-1., 1.):
        x = -.024 + side * .097
        extrude(head, [(x - .050, .396), (x + .050, .396), (x + side * .025, .519)], .027, .124,
                "plaster", tabby)
        extrude(head, [(x - .029, .421), (x + .029, .421), (x + side * .017, .49)], .124, .127,
                "plaster", (.88, .68, .76))
        plush(mesh, (side * .084, .258, .169), (.052, .040, .063), CREAM_CLOTH)
        plush(head, (-.024 + side * .035, .318, .156), (.048, .039, .027), (.91, .91, .85))
    sewn_face(head, -.024, .359, .160, .050, .79)
    globe(head, (-.024, .330, .182), (.017, .011, .010),
          (.91, .57, .66), "plaster", sides=9, rows=5)
    for i in (-1, 0, 1):
        x = -.024 + i * .027
        tube(head, [(x * .94, .440, .126), (x * 1.11, .409, .153)], .004,
             (.62, .65, .68), "graphite", "matte", sides=7)
    box(mesh, (.061, .074, .185), (.168, .145, .188), "tape", .004, (.92, .90, .81))


BUILDERS.update({
    "catalog_block_dog_plush": block_dog_plush,
    "catalog_sunflower_cushion": sunflower_cushion,
    "catalog_seedling_doll": seedling_doll,
    "catalog_shark_cushion": shark_cushion,
    "catalog_teddy_bear": teddy_bear,
    "catalog_duck_plush": duck_plush,
    "catalog_stitched_monster": stitched_monster,
    "catalog_carton_cat": carton_cat,
})

ITEMS.update({
    "catalog_block_dog_plush": dict(name="方块小狗", tabletop=True, motion=[
        ("MotionEarLeft", "rz", -13., .65, "swing"),
        ("MotionEarRight", "rz", 11., .72, "swing", .045),
    ]),
    "catalog_sunflower_cushion": dict(name="巨大太阳花抱枕", motion=[
        (f"MotionPetal{i}", "rx", 11. + i, .64, "swing", .028 * i) for i in (1, 3, 5)
    ]),
    "catalog_seedling_doll": dict(name="豆苗布偶", tabletop=True, motion=[
        ("MotionTuft", "rz", 16., .73, "swing"),
        ("MotionTuft", "rx", 9., .64, "swing", .035),
    ]),
    "catalog_shark_cushion": dict(name="鲨鱼抱枕", motion=[
        ("MotionTail", "ry", 16., .87, "swing"),
        ("MotionTail", "rz", -6., .74, "swing", .065),
    ]),
    "catalog_teddy_bear": dict(name="巨型泰迪熊", motion=[
        ("MotionBow", "rz", 16., .69, "swing", .08),
    ]),
    "catalog_duck_plush": dict(name="鸭子玩偶", tabletop=True, motion=[
        ("MotionWingLeft", "rz", -18., .58, "swing"),
        ("MotionWingRight", "rz", 18., .62, "swing", .05),
    ]),
    "catalog_stitched_monster": dict(name="迷你缝布怪", tabletop=True, motion=[
        ("MotionEarLeft", "rz", 17., .71, "swing"),
        ("MotionEarRight", "rx", -20., .64, "swing", .09),
    ]),
    "catalog_carton_cat": dict(name="纸箱猫", tabletop=True, motion=[
        ("MotionCatHead", "rx", 12., .68, "press"),
        ("MotionCatHead", "rz", -9., .68, "press", .045),
    ]),
})
