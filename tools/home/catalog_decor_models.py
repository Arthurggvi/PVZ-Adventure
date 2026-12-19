"""家园墙饰、生活杂物与原创艺术品的米制模型。"""
from math import cos, pi, sin, tau

from catalog_ambient_models import BRASS, globe, leaf, profile, tube
from starter_geometry import beam, box, cylinder, extrude
from starter_gltf import add, cross, mul, sub, unit


PAPER = (1., .95, .82)
WALNUT = (.73, .55, .40)
CHARCOAL = (.56, .60, .65)
PALE_BRASS = (1., .84, .53)
SEA = (.39, .67, .74)
OCHRE = (.99, .74, .46)


def face(mesh, outline, depth, color, finish="porcelain"):
    mesh.face([(x, y, depth) for x, y in outline], (0., 0., 1.), finish, tint=color)


def disc(mesh, x, y, z, radius, color, thickness=.012, finish="porcelain", material="matte", sides=24):
    cylinder(mesh, (x, y, z), (x, y, z + thickness), radius, finish, color, material, sides)


def frame(mesh, width, height, trim=WALNUT, backing=PAPER, inner="porcelain"):
    """背面位于 −Z，饰面位于 +Z，框口按统一高度留出画面。"""
    half = width * .5
    box(mesh, (-half, 0., -.024), (half, height, .003), inner, .009, backing)
    bar = .035
    for side in (-1., 1.):
        x = side * (half - bar * .5)
        box(mesh, (x - bar * .5, 0., -.021), (x + bar * .5, height, .036),
            "timber", .007, trim)
    for y in (bar * .5, height - bar * .5):
        box(mesh, (-half + bar, y - bar * .5, -.021), (half - bar, y + bar * .5, .036),
            "timber", .006, trim)


def coast_paint(mesh, x, bottom, z, width, height):
    def paint(outline, color, layer=.000):
        face(mesh, [(x + u * width, bottom + v * height) for u, v in outline], z + layer, color)

    paint([(-.5, 0.), (.5, 0.), (.5, 1.), (-.5, 1.)], (1., .87, .69))
    for i in range(4):
        v = .53 + .115 * i
        paint([(-.5, v), (.5, v - .016), (.5, v + .042), (-.5, v + .027)],
              (1., .81 + .026 * i, .65 + .035 * i), .001)
    disc(mesh, x + .18 * width, bottom + .758 * height, z + .003, .094 * height,
         (1., .85, .52), .002, sides=20)
    paint([(-.5, .51), (.5, .51), (.5, 0.), (-.5, 0.)], (.45, .72, .77), .002)
    paint([(-.5, .34), (-.20, .305), (.08, .195), (.19, .065), (-.5, 0.)],
          (.68, .72, .58), .003)
    paint([(-.5, .44), (-.4, .60), (-.18, .56), (.023, .48), (.16, .38), (-.5, .32)],
          (.36, .62, .60), .004)
    paint([(-.5, .284), (-.31, .322), (-.086, .22), (.094, .103), (.18, 0.), (-.5, 0.)],
          (.48, .65, .47), .005)
    for u, v, w in ((.02, .29, .19), (.29, .13, .15), (.236, .364, .22), (.115, .419, .11)):
        paint([(u, v), (u + w, v + .018), (u + w * .75, v + .028), (u + .008, v + .009)], PAPER, .006)
    paint([(.166, .279), (.184, .416), (.242, .295)], PAPER, .007)
    paint([(.249, .268), (.146, .263), (.170, .243), (.231, .247)], (.81, .53, .42), .008)


def framed_painting(mesh):
    frame(mesh, .89, .626)
    face(mesh, [(-.372, .076), (.372, .076), (.372, .550), (-.372, .550)], .005, (.77, .71, .58))
    coast_paint(mesh, 0., .091, .007, .714, .444)
    for x in (-.389, .389):
        tube(mesh, [(x, .046, .013), (x, .578, .013)], .003, OCHRE, "porcelain", sides=6)


def cork_board(mesh):
    frame(mesh, .85, .63, (.89, .77, .59), (.93, .76, .51), "card")
    for i, (x, y, w, h, tilt, color) in enumerate((
            (-.251, .417, .168, .174, -.15, PAPER), (-.074, .312, .151, .179, .13, (1., .83, .56)),
            (.198, .416, .238, .168, .10, (.89, .95, .88)), (.188, .183, .133, .127, -.16, (.82, .90, .98)),
            (-.239, .178, .153, .131, -.09, (1., .80, .71)))):
        def note(u, v):
            return x + u * cos(tilt) - v * sin(tilt), y + u * sin(tilt) + v * cos(tilt)

        pin_x, pin_y = note(-.014, h * .41)
        paper = mesh.part(f"MotionNote{i}", (pin_x, pin_y, .009 + .002 * i)) if i in (1, 3) else mesh
        face(paper, [note(-w / 2, -h / 2), note(w / 2, -h / 2),
                    note(w / 2, h / 2), note(-w / 2, h / 2)], .009 + .002 * i, color, "plaster")
        for line in range(3 if i < 4 else 2):
            v = .027 - line * .027
            face(paper, [note(-w * .35, v), note(w * (.3 - .052 * line), v),
                        note(w * (.3 - .052 * line), v - .005), note(-w * .35, v - .005)],
                 .011 + .002 * i, (.63, .64, .57), "card")
        disc(mesh, pin_x, pin_y, .012 + .002 * i, .012, (1., .55 + .060 * i, .47), .014, sides=10)


# 自绘的群岛海图和家用地球仪使用同一套陆块轮廓，点为经纬归一坐标。
LANDS = (
    ((.18, .59), ((.067, .60), (.08, .73), (.16, .80), (.27, .78), (.28, .68), (.24, .62),
                   (.28, .53), (.23, .48), (.22, .38), (.17, .27), (.14, .36), (.12, .47), (.14, .52))),
    ((.50, .63), ((.35, .68), (.41, .78), (.50, .76), (.54, .82), (.63, .77), (.66, .67), (.61, .63),
                   (.65, .58), (.59, .54), (.55, .553), (.52, .47), (.45, .43), (.44, .56), (.38, .57))),
    ((.72, .41), ((.65, .44), (.69, .51), (.74, .48), (.795, .50), (.81, .43), (.77, .38), (.78, .32),
                   (.69, .31), (.66, .35))),
    ((.86, .66), ((.81, .68), (.84, .75), (.895, .738), (.924, .687), (.905, .63), (.85, .62))),
    ((.46, .25), ((.409, .26), (.44, .29), (.48, .275), (.51, .22), (.45, .21))),
    ((.89, .33), ((.873, .347), (.903, .356), (.918, .328), (.9, .307))),
)


def world_map(mesh):
    frame(mesh, 1.047, .671, (.73, .62, .47), (.67, .82, .80))
    color = (.75, .83, .60)
    for i in range(1, 10):
        x = -.448 + .09 * i
        tube(mesh, [(x, .09, .005), (x, .596, .005)], .0019, (.76, .87, .84),
             "porcelain", "matte", sides=6)
    for i in range(6):
        y = .098 + .096 * i
        tube(mesh, [(-.452, y, .005), (.452, y, .005)], .0019, (.79, .88, .84),
             "porcelain", "matte", sides=6)
    for i, (center, coast) in enumerate(LANDS):
        positions = [(x * .955 - .478, .032 + y * .59) for x, y in coast]
        mid = (center[0] * .955 - .478, .032 + center[1] * .59)
        for point, other in zip(positions, [*positions[1:], positions[0]]):
            face(mesh, [mid, point, other], .011, color if i % 2 else (.85, .85, .59))
            tube(mesh, [(point[0], point[1], .012), (other[0], other[1], .012)],
                 .0017, (.65, .72, .52), "porcelain", "matte", sides=6)
    x, y = .365, .15
    disc(mesh, x, y, .011, .041, PAPER, .002, sides=20)
    for i in range(4):
        a = tau * i / 4
        dx, dy = cos(a), sin(a)
        face(mesh, [(x + dx * .054, y + dy * .054), (x - dy * .009, y + dx * .009),
                    (x - dx * .012, y - dy * .012), (x + dy * .009, y - dx * .009)],
             .015, (.54, .64, .62) if i % 2 else (.85, .65, .44))


def botanical_frame(mesh):
    frame(mesh, .621, .782, (.75, .62, .46))
    face(mesh, [(-.245, .067), (.245, .067), (.245, .716), (-.245, .716)], .006, (1., .96, .86))
    dark = (.54, .69, .42)
    sun = (.77, .79, .50)
    curve = [(-.103 + .169 * i / 11, .151 + .047 * i, .019) for i in range(12)]
    tube(mesh, curve, .006, dark, "porcelain", sides=8)
    for i, root in enumerate(curve[1:-1]):
        for flip in (-1, 1):
            x, y, z = root
            reach = .124 - .006 * i
            ti = (x + flip * reach, y + .066 - .0036 * i, z + .001)
            leaf(mesh, root, ti, .016 + .006 * (i % 2), dark if flip == -1 else sun,
                 (0., 0., 1.))
    for j in range(6):
        root = (-.105, .155, .018)
        point = (-.164 + .025 * j, .093 + .008 * (j % 2), .019)
        tube(mesh, [root, ((root[0] + point[0]) / 2, .121, .019), point],
             .0026, (.67, .53, .41), "card", "matte", sides=6)
    face(mesh, [(.08, .083), (.223, .083), (.223, .143), (.08, .143)], .013, (.95, .85, .63))
    for y in (.101, .121):
        tube(mesh, [(.096, y, .014), (.203, y, .014)], .002, (.63, .59, .49), "card", sides=6)


def insect_frame(mesh):
    frame(mesh, .657, .647, (.69, .63, .49))
    backing = (1., .95, .85)
    face(mesh, [(-.258, .067), (.258, .067), (.258, .58), (-.258, .58)], .006, backing)
    for idx, (x, y, w, primary, edge) in enumerate((
        (0., .441, .139, (.54, .76, .90), (.38, .51, .67)),
        (-.129, .247, .078, (.95, .74, .46), (.71, .52, .42)),
        (.134, .243, .083, (.91, .63, .67), (.67, .46, .53)),
    )):
        for side in (-1., 1.):
            def wing(points, depth, color):
                face(mesh, [(x + side * a * w, y + b * w) for a, b in points], depth, color)

            wing([(.0, -.13), (.20, .58), (.77, .79), (1., .51), (.89, .19), (.50, -.10)],
                 .018, edge)
            wing([(.09, -.08), (.24, .51), (.74, .70), (.92, .49), (.80, .24), (.46, -.04)],
                 .021, primary)
            wing([(.05, .06), (.69, -.05), (.82, -.32), (.48, -.55), (.19, -.42)],
                 .020, edge)
            wing([(.11, .015), (.65, -.09), (.70, -.33), (.46, -.48), (.24, -.34)],
                 .023, primary)
            tube(mesh, [(x, y + .15 * w, .023), (x + side * .18 * w, y + .68 * w, .024)],
                 .0022, CHARCOAL, "graphite", "matte", sides=6)
        globe(mesh, (x, y + .008, .023), (w * .066, w * .41, w * .052),
              (.68, .57, .48), "graphite", sides=9, rows=6)
        face(mesh, [(x - .043, y - .103), (x + .043, y - .103), (x + .043, y - .08),
                    (x - .043, y - .08)], .012, (.9, .81, .65))


def deer_sculpture(mesh):
    extrude(mesh, [(-.242, .097), (-.219, .501), (-.126, .573), (.126, .573),
                   (.219, .501), (.242, .097), (0., .017)], -.032, .034,
            "timber", (.75, .59, .44))
    fawn = (.93, .74, .56)
    antler = (.72, .56, .43)
    globe(mesh, (0., .323, .107), (.151, .156, .105), fawn, up=(0., .96, -.36), sides=10, rows=5)
    globe(mesh, (0., .264, .194), (.091, .124, .093), (1., .85, .64),
          up=(0., .45, -.94), sides=10, rows=5)
    globe(mesh, (0., .207, .258), (.055, .031, .025), (.68, .53, .42),
          "graphite", sides=9, rows=5)
    for s in (-1., 1.):
        globe(mesh, (s * .100, .347, .186), (.019, .012, .010),
              (.54, .46, .40), "graphite", sides=8, rows=5)
        globe(mesh, (s * .165, .439, .116), (.051, .099, .024), fawn,
              up=(s * .86, .53, 0.), sides=10, rows=6)
        main = [(s * .080, .443, .101), (s * .12, .587, .092), (s * .191, .674, .078),
                (s * .255, .769, .059), (s * .268, .85, .049)]
        for i, (a, b) in enumerate(zip(main, main[1:])):
            tube(mesh, [a, b], .028 - .0045 * i, antler, "porcelain", sides=9)
        for i, (x, y) in enumerate(((.13, .753), (.226, .858), (.33, .808))):
            root = main[1 + i % 3]
            mid = ((root[0] + s * x) / 2, (root[1] + y) / 2, .063)
            tube(mesh, [root, mid], .015, antler, "porcelain", sides=8)
            tube(mesh, [mid, (s * x, y, .059)], .009, antler, "porcelain", sides=8)


def dial(mesh, x, y, z, r, trim, background, time_angle=1.0):
    disc(mesh, x, y, z, r, trim, .026, "metal", "satin", 36)
    disc(mesh, x, y, z + .025, r * .898, background, .012, sides=36)
    for i in range(12):
        a = tau * i / 12
        start = r * (.734 if i % 3 == 0 else .798)
        tube(mesh, [(x + cos(a) * start, y + sin(a) * start, z + .040),
                    (x + cos(a) * r * .85, y + sin(a) * r * .85, z + .040)],
             .007 * (r / .20), (.67, .62, .52), "graphite", sides=7)
    for name, a, size in (("MotionMinuteHand", time_angle, .68), ("MotionHourHand", time_angle + 1.63, .486)):
        hand = mesh.part(name, (x, y, z + .047))
        dx, dy = cos(a), sin(a)
        face(hand, [(x - dx * r * .15, y - dy * r * .15), (x - dy * .023, y + dx * .023),
                    (x + dx * r * size, y + dy * r * size), (x + dy * .016, y - dx * .016)],
             z + .047, (.62, .56, .49), "graphite")
    disc(mesh, x, y, z + .047, r * .085, trim, .009, "metal", "satin", 12)


def gear(mesh, name, x, y, z, radius, teeth, color, shift):
    mesh = mesh.part(name, (x, y, z))
    for i in range(teeth):
        a, da = shift + tau * i / teeth, tau / teeth
        outline = [(x + r * cos(a + da * fraction), y + r * sin(a + da * fraction))
                   for r, fraction in ((radius * .61, 0.), (radius * .83, 0.), (radius, .20),
                                       (radius, .67), (radius * .83, 1.), (radius * .61, 1.))]
        extrude(mesh, outline, z, z + .009, "metal", color, "satin")
    for i in range(3):
        a = tau * i / 3 + shift
        tube(mesh, [(x, y, z + .003), (x + radius * .64 * cos(a), y + radius * .64 * sin(a), z + .003)],
             radius * .06, color, sides=8)
    disc(mesh, x, y, z - .002, radius * .205, color, .018, "metal", "satin", 12)


def mechanical_wall_clock(mesh):
    disc(mesh, 0., .384, -.026, .336, (.66, .55, .44), .035, "timber", "matte", 36)
    dial(mesh, 0., .47, .015, .235, BRASS, (.93, .83, .63), .82)
    gear(mesh, "MotionGear1", -.122, .224, .03, .085, 13, BRASS, .15)
    gear(mesh, "MotionGear2", .025, .185, .032, .073, 11, (.75, .77, .80), .22)
    gear(mesh, "MotionGear3", .138, .259, .027, .069, 10, (.86, .63, .41), .31)
    for side in (-1., 1.):
        disc(mesh, side * .273, .36, .011, .012, BRASS, .012, "metal", "satin", 10)


def tapestry(mesh):
    width, height = .711, .774
    tube(mesh, [(-.423, .861, .026), (.423, .861, .026)], .017, WALNUT, "timber", "matte")
    for x in (-.43, .43):
        globe(mesh, (x, .861, .026), (.028, .028, .028), OCHRE, "timber", sides=12, rows=7)
    tube(mesh, [(-.365, .864, .022), (0., 1.013, -.002), (.365, .864, .022)],
         .008, PAPER, "card", "matte", sides=8)
    mesh = mesh.part("MotionTapestry", (0., .858, .026))
    for i in range(10):
        x = -.351 + width * i / 10
        z = .026 + .005 * (i % 2)
        box(mesh, (x, .082, z), (x + width / 10, height + .052, z + .014),
            "plaster", .003, (.83, .65 + .012 * (i % 2), .53))
        tube(mesh, [(x + .032, height + .036, z + .016), (x + .03, .866, z + .016)],
             .008, PAPER, "card", "matte", sides=6)
    face(mesh, [(-.354, .132), (.358, .132), (.358, .315), (-.354, .315)], .05, (.57, .72, .70), "plaster")
    for i, (y, h, color) in enumerate(((.266, .202, (.78, .57, .45)), (.353, .237, (.96, .75, .51)),
                                       (.487, .182, (.64, .73, .65)))):
        face(mesh, [(-.355, y), (.355, y), (.355, y + .095), (.098, y + h * .61),
                    (-.111, y + h), (-.356, y + h * .75)], .052 + .004 * i, color, "plaster")
    disc(mesh, .161, .665, .044, .066, PAPER, .012, "plaster", sides=20)
    for i in range(23):
        x = -.34 + .03 * i
        tip = .016 + .009 * (i % 4)
        tube(mesh, [(x, .09, .036), (x, .046, .040), (x + .006 * sin(i), tip, .039)],
             .0047, PAPER, "card", "matte", sides=6)


def vinyl_record(mesh, name, x, y, r, z, label):
    mesh = mesh.part(name, (x, y, z))
    disc(mesh, x, y, z, r, (.51, .55, .60), .012, "graphite", "satin", 40)
    for i in range(5):
        radius = r * (.47 + .10 * i)
        for j in range(32):
            first, last = tau * j / 32, tau * (j + 1) / 32
            face(mesh, [(x + ring * cos(a), y + ring * sin(a)) for ring, a in
                        ((radius, first), (radius + .0016, first),
                         (radius + .0016, last), (radius, last))],
                 z + .013, (.75, .78, .80), "graphite")
    disc(mesh, x, y, z + .012, r * .265, label, .004, sides=20)
    disc(mesh, x, y, z + .016, r * .058, CHARCOAL, .003, "graphite", "satin", 12)
    # 谱标上的短色带让转动本身可读，避免只有同心刻纹移动。
    face(mesh, [(x + r * .089, y + r * .039), (x + r * .213, y + r * .076),
                (x + r * .213, y + r * .032), (x + r * .089, y + r * .004)],
         z + .017, PAPER)


def vinyl_wall(mesh):
    for i, (x, y, color) in enumerate(((-.328, .403, (.75, .77, .60)),
                                        (.238, .423, (.91, .60, .50)),
                                        (-.042, .017, (.58, .76, .82)))):
        box(mesh, (x - .151, y, -.022), (x + .151, y + .302, .014), "plaster", .008, color)
        face(mesh, [(x - .111, y + .071), (x + .111, y + .101), (x + .094, y + .218), (x - .078, y + .179)],
             .016, PAPER)
        disc(mesh, x + .049, y + .175, .018, .054, [SEA, OCHRE, (.87, .68, .67)][i], .005, sides=20)
    vinyl_record(mesh, "MotionRecord1", -.032, .544, .141, .015, OCHRE)
    vinyl_record(mesh, "MotionRecord2", .267, .195, .137, .016, (.71, .88, .82))


BUILDERS = {
    "catalog_framed_painting": framed_painting,
    "catalog_cork_board": cork_board,
    "catalog_world_map": world_map,
    "catalog_botanical_frame": botanical_frame,
    "catalog_insect_frame": insect_frame,
    "catalog_deer_sculpture": deer_sculpture,
    "catalog_mechanical_wall_clock": mechanical_wall_clock,
    "catalog_tapestry": tapestry,
    "catalog_vinyl_wall": vinyl_wall,
}

ITEMS = {
    "catalog_framed_painting": dict(name="挂画", mount="wall"),
    "catalog_cork_board": dict(name="软木留言板", mount="wall", motion=[
        ("MotionNote1", "rx", -11., 1.24, "open"),
        ("MotionNote3", "rx", -8., 1.16, "open", .11),
    ]),
    "catalog_world_map": dict(name="原创世界地图", mount="wall"),
    "catalog_botanical_frame": dict(name="植物标本框", mount="wall"),
    "catalog_insect_frame": dict(name="昆虫标本框", mount="wall"),
    "catalog_deer_sculpture": dict(name="鹿头雕塑", mount="wall"),
    "catalog_mechanical_wall_clock": dict(name="机械挂钟", mount="wall", motion=[
        ("MotionMinuteHand", "rz", -360., 96., "loop"),
        ("MotionHourHand", "rz", -360., 1152., "loop"),
        ("MotionGear1", "rz", -360., 19.5, "loop"),
        ("MotionGear2", "rz", 360., 16.5, "loop"),
        ("MotionGear3", "rz", -360., 15., "loop"),
    ]),
    "catalog_tapestry": dict(name="挂毯", mount="wall", motion=[
        ("MotionTapestry", "rx", .88, 4.9, "idle"),
    ]),
    "catalog_vinyl_wall": dict(name="黑胶唱片墙", mount="wall", motion=[
        ("MotionRecord1", "rz", -360., 1.52, "spin"),
        ("MotionRecord2", "rz", -360., 1.68, "spin", .26),
    ]),
}


def closed_book(mesh, x, z, bottom, width, depth, thick, cover):
    low_x, high_x = x - width / 2, x + width / 2
    low_z, high_z = z - depth / 2, z + depth / 2
    for y in (bottom, bottom + thick - .007):
        box(mesh, (low_x, y, low_z), (high_x, y + .007, high_z), "plaster", .003, cover)
    box(mesh, (low_x + .007, bottom + .006, low_z + .009),
        (high_x - .008, bottom + thick - .006, high_z - .007), "plaster", .003, PAPER)
    box(mesh, (low_x - .008, bottom, low_z), (low_x + .013, bottom + thick, high_z),
        "plaster", .006, cover)
    for n in range(3):
        y = bottom + thick * (.28 + .18 * n)
        tube(mesh, [(low_x + .017, y, high_z - .006), (high_x - .012, y, high_z - .006)],
             .0012, (.72, .68, .61), "card", "matte", sides=6)


def scattered_books(mesh):
    closed_book(mesh, -.161, -.038, 0., .246, .173, .049, (.65, .77, .87))
    closed_book(mesh, -.156, -.023, .048, .210, .158, .037, (.80, .57, .47))
    closed_book(mesh, -.178, -.034, .084, .164, .119, .031, (.68, .78, .57))
    x = .131
    for side in (-1., 1.):
        extrude(mesh, [(x, .012), (x + side * .172, .005), (x + side * .173, .017), (x, .021)],
                -.087, .147, "plaster", (.91, .68, .49))
        extrude(mesh, [(x, .022), (x + side * .064, .043), (x + side * .160, .025),
                       (x + side * .161, .016), (x, .013)],
                -.080, .137, "plaster", PAPER)
        page = mesh
        if side > 0.:
            # 上层单张书页从装订中缝掀起，下面的页块原位保留。
            page = mesh.part("MotionPage", (x, .022, 0.))
            for (from_x, from_y), (to_x, to_y) in (((x, .024), (x + .064, .045)),
                                                    ((x + .064, .045), (x + .160, .027))):
                page.face([(from_x, from_y, -.080), (to_x, to_y, -.080), (to_x, to_y, .137),
                           (from_x, from_y, .137)], (0., 1., 0.), "plaster", tint=PAPER)
                page.face([(from_x, from_y, -.080), (to_x, to_y, -.080), (to_x, to_y, .137),
                           (from_x, from_y, .137)], (0., -1., 0.), "plaster", tint=mul(PAPER, .91))
        for index in range(6):
            z = .096 - .026 * index
            rise = .002 if side > 0. else 0.
            tube(page, [(x + side * .045, .038 + rise, z), (x + side * .067, .043 + rise, z),
                        (x + side * (.14 if index % 3 else .112), .032 + rise, z)],
                 .00135, (.64, .61, .53), "card", "matte", sides=6)
    box(mesh, (x - .010, .014, .136), (x + .012, .025, .168),
        "plaster", .002, (.90, .55, .44))


def shell(mesh, x, z, rings, color, finish="porcelain", material="matte", sides=24):
    """轮廓可沿内壁折回，保留杯口、桶口和玻璃器皿的凹陷。"""
    for (bottom, lo), (top, hi) in zip(rings, rings[1:]):
        for i in range(sides):
            first, last = tau * i / sides, tau * (i + 1) / sides
            points = [(x + r * cos(a), y, z + r * sin(a)) for r, y, a in
                      ((lo, bottom, first), (lo, bottom, last), (hi, top, last), (hi, top, first))]
            mid = (first + last) / 2
            normal = unit(((top - bottom) * cos(mid), lo - hi, (top - bottom) * sin(mid)))
            uv = [(i / sides, bottom), ((i + 1) / sides, bottom),
                  ((i + 1) / sides, top), (i / sides, top)]
            mesh.face(points, normal, finish, uv, color, material)


def unfinished_coffee(mesh):
    glaze = (.69, .83, .83)
    profile(mesh, 0., .018, ((0., .107), (.29, .124), (.79, .127), (1., .118)),
            glaze, "porcelain", "satin", sides=26)
    shell(mesh, 0., 0., ((.021, .047), (.028, .057), (.057, .062), (.121, .071), (.149, .075),
                         (.154, .072), (.154, .066), (.146, .064), (.066, .052), (.049, .045)),
          glaze, material="satin")
    profile(mesh, .087, .09, ((0., .055), (1., .056)), (.77, .51, .34), "timber", "satin", sides=24)
    surface = mesh.part("MotionCoffeeFoam", (0., .09, 0.))
    foam = [(r * cos(t), .091 + .0003 * i, r * sin(t)) for i in range(15)
            for r, t in [(.029 - .0012 * i, i * .38)]]
    tube(surface, foam, .0021, (1., .83, .60), "plaster", "matte", sides=6)
    tube(mesh, [(.058, .124, .003), (.093, .133, .003), (.117, .114, .003), (.121, .088, .003),
                (.106, .061, .003), (.068, .056, .003)], .0086, glaze, "porcelain", "satin", 10)
    tube(mesh, [(-.090, .023, -.035), (-.091, .027, .044)], .0039, (.67, .76, .77), sides=8)
    globe(mesh, (-.09, .029, .055), (.013, .004, .026), (.72, .80, .80),
          "metal", "satin", sides=12, rows=5)


def slippers(mesh):
    for side in (-1., 1.):
        x, z = side * .081, side * .024
        shift = side * .022
        sole = (.77, .69, .57)
        wool = (.66, .83, .79) if side < 0 else (.62, .78, .76)
        globe(mesh, (x, .014, z), (.066, .014, .137), sole, "card", up=(shift, 1., 0.), sides=16, rows=6)
        globe(mesh, (x, .029, z), (.063, .015, .133), PAPER, "plaster", sides=16, rows=6)
        # 鞋面为留出后跟入口的弧拱，脚掌底色从开口可见。
        rings = []
        for i, (front, y, r) in enumerate(((-.132, .038, .012), (-.109, .039, .055),
                                          (-.067, .042, .064), (-.016, .040, .054))):
            rings.append([(x + shift * i * .35 + r * cos(pi * j / 12), y + r * sin(pi * j / 12),
                           z + front) for j in range(13)])
        for i, (start, end) in enumerate(zip(rings, rings[1:])):
            for j in range(12):
                points = [start[j], start[j + 1], end[j + 1], end[j]]
                normal = (cos(pi * (j + .5) / 12), sin(pi * (j + .5) / 12), 0.)
                mesh.face(points, normal, "plaster", tint=wool)
                mesh.face(points, mul(normal, -1.), "plaster", tint=mul(wool, .75))
        tube(mesh, rings[-1], .0047, PAPER, "plaster", "matte", sides=6)
        for i in range(4):
            xi = x - .028 + i * .017
            tube(mesh, [(xi, .087, z - .079), (xi + .007, .092, z - .035)],
                 .0025, (.93, .91, .79), "plaster", "matte", sides=6)


def headphones(mesh):
    blue = (.55, .68, .83)
    padding = (.78, .76, .74)
    arch = [(.151 * cos(tau * i / 40), .142 + .165 * sin(tau * i / 40), -.035)
            for i in range(21)]
    tube(mesh, arch, .020, CHARCOAL, "graphite", "satin", sides=10)
    plush = [(.143 * cos(tau * i / 40), .137 + .146 * sin(tau * i / 40), -.035)
             for i in range(3, 18)]
    tube(mesh, plush, .018, padding, "plaster", "matte", sides=10)
    for side in (-1., 1.):
        x = side * .138
        tube(mesh, [(side * .152, .164, -.035), (side * .152, .121, -.032), (x, .101, -.011)],
             .012, (.67, .73, .82))
        cup = mesh.part("MotionCupLeft" if side < 0. else "MotionCupRight", (x, .101, -.011))
        globe(cup, (x, .072, 0.), (.043, .069, .062), blue, "porcelain", "satin", sides=16, rows=8)
        globe(cup, (x - side * .030, .070, .001), (.025, .065, .058), (.55, .52, .55),
              "graphite", sides=16, rows=8)
        globe(cup, (x + side * .035, .074, .004), (.012, .034, .031), (.83, .86, .84),
              "metal", "satin", sides=14, rows=7)
    tube(mesh, [(-.145, .030, .030), (-.148, .009, .073), (-.116, .006, .115),
                (-.059, .006, .115), (-.033, .006, .091)], .0036,
         CHARCOAL, "graphite", "matte", sides=7)


def inside_polygon(u, v, polygon):
    inside = False
    for a, b in zip(polygon, [*polygon[1:], polygon[0]]):
        if (a[1] > v) != (b[1] > v) and u < a[0] + (b[0] - a[0]) * (v - a[1]) / (b[1] - a[1]):
            inside = not inside
    return inside


def desk_globe(mesh):
    profile(mesh, 0., .061, ((0., .144), (.14, .154), (.5, .141), (.88, .079), (1., .066)),
            WALNUT, "timber", "satin")
    profile(mesh, .049, .165, ((0., .039), (.14, .043), (.69, .024), (1., .028)),
            BRASS, "metal", "satin")
    y, radius = .292, .178
    mapped_sphere = mesh.part("MotionGlobe", (0., y, 0.))

    def sphere(u, v):
        lat, lon = pi * (v - .5), tau * (u - .5)
        x, vertical = cos(lat) * cos(lon), sin(lat)
        offset = (radius * (x * .95 + vertical * .312), radius * (vertical * .95 - x * .312),
                  radius * cos(lat) * sin(lon))
        return add((0., y, 0.), offset), unit(offset)

    # 地图采样用比球架更细的格线，海岸保留弯折与岛屿。
    columns, rows = 64, 32
    rings = [[sphere(i / columns, j / rows) for i in range(columns + 1)] for j in range(rows + 1)]
    for j in range(rows):
        for i in range(columns):
            land = any(inside_polygon((i + .5) / columns, (j + .5) / rows, coast) for _, coast in LANDS)
            tint = (.83, .85, .59) if land else (.58, .79, .86)
            coordinates = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
            if j == 0:
                coordinates.pop(1)
            elif j == rows - 1:
                coordinates.pop(3)
            vertices, normals = zip(*(rings[v][u] for u, v in coordinates))
            mapped_sphere.face(vertices, normals[0], "porcelain",
                               [(u / columns, v / rows) for u, v in coordinates], tint, "satin", normals)
    # 将支架的两处轴承对到球心轴，转动时底座和支架保持固定。
    arc = [(.205 * cos(a), y + .205 * sin(a), 0.) for i in range(25)
           for a in (-pi / 2 - i * pi / 24,)]
    tube(mesh, arc, .013, BRASS, sides=10)
    for side in (-1., 1.):
        bearing = (0., y + .205 * side, 0.)
        tube(mesh, [bearing, (0., y + .170 * side, 0.)], .009, BRASS, sides=8)
        globe(mesh, bearing, (.019, .019, .019), PALE_BRASS, "metal", "satin", sides=11, rows=6)


def parcel(mesh):
    cardboard = (.96, .81, .66)
    box(mesh, (-.209, 0., -.156), (.209, .293, .156), "card", .009, cardboard)
    box(mesh, (-.025, .290, -.16), (.025, .302, .159), "tape", .003, (.99, .86, .61))
    for side in (-1., 1.):
        z = side * .157
        box(mesh, (-.024, .216, z - .003), (.024, .292, z + .003), "tape", .002, (.99, .86, .61))
    box(mesh, (.046, .125, .156), (.178, .222, .16), "plaster", .002, PAPER)
    for i in range(7):
        x = .059 + .004 * (i // 2) + .011 * i
        box(mesh, (x, .139, .160), (x + (.004 if i % 2 else .007), .176, .162),
            "graphite", tint=CHARCOAL)
    tube(mesh, [(-.17, .069, .158), (-.17, .107, .158), (-.158, .096, .158)],
         .0038, CHARCOAL, "graphite", "matte", sides=6)
    tube(mesh, [(-.17, .107, .158), (-.183, .096, .158)], .0038,
         CHARCOAL, "graphite", "matte", sides=6)


def suitcase(mesh):
    green = (.59, .74, .70)
    blue = (.49, .63, .68)
    box(mesh, (-.218, .051, -.128), (.218, .603, .128), "plaster", .040, green)
    for side in (-1., 1.):
        z = side * .116
        box(mesh, (-.202, .072, z - .026), (.202, .579, z + .026), "porcelain", .037, blue, "satin")
        for x in (-.131, -.053, .053, .131):
            tube(mesh, [(x, .128, side * .142), (x, .527, side * .142)], .0061,
                 (.68, .80, .76), "porcelain", "satin", sides=7)
    handle = mesh.part("MotionTelescopingHandle", (0., .593, -.086))
    for x in (-.152, .152):
        tube(handle, [(x, .525, -.086), (x, .719, -.086)], .011, (.77, .77, .77))
        for z in (-.087, .087):
            cylinder(mesh, (x - .019, .028, z), (x + .019, .028, z), .029,
                     "rubber", (.69, .72, .73), sides=12)
    tube(handle, [(-.159, .719, -.086), (.159, .719, -.086)], .018, CHARCOAL, "graphite", sides=9)
    tube(mesh, [(-.067, .601, .025), (-.067, .631, .025), (.067, .631, .025), (.067, .6, .025)],
         .009, CHARCOAL, "graphite", sides=8)


def umbrella_stand(mesh):
    coated = (.57, .68, .79)
    profile(mesh, 0., .045, ((0., .161), (.16, .171), (1., .169)),
            coated, "metal", "satin", sides=24)
    shell(mesh, 0., 0., ((.031, .167), (.321, .185), (.37, .187), (.38, .180),
                         (.38, .169), (.345, .165), (.062, .145)),
          coated, "metal", "satin")
    for i in range(8):
        a = tau * i / 8
        tube(mesh, [(.173 * cos(a), .085, .173 * sin(a)), (.186 * cos(a), .315, .186 * sin(a))],
             .0058, (.73, .79, .83), sides=8)
    umbrellas = ((-.074, .012, .70, (.54, .77, .80), -.070),
                 (.057, -.065, .83, (.83, .56, .53), .056),
                 (.056, .060, .735, (.86, .78, .54), .108))
    for i, (x, z, y, color, shift) in enumerate(umbrellas):
        cane = mesh.part("MotionUmbrella", (x + shift * .46, .365, z + .007)) if i == 2 else mesh
        tube(cane, [(x, .065, z), (x + shift, y, z + .014)], .009, CHARCOAL, "graphite", sides=9)
        beam(cane, (x + shift * .17, .165, z), (x + shift * .82, y - .105, z + .01),
             .075, .059, "plaster", color, .015)
        top = x + shift
        tube(cane, [(top, y - .05, z + .014), (top, y, z + .014), (top + .019, y + .020, z + .014),
                    (top + .047, y + .020, z + .014), (top + .068, y, z + .014),
                    (top + .068, y - .026, z + .014)], .010, CHARCOAL, "graphite", sides=9)


def coat_rack(mesh):
    stain = (.82, .64, .49)
    profile(mesh, .045, 1.573, ((0., .046), (.11, .039), (.77, .035), (.94, .027), (1., .022)),
            stain, "timber", "satin")
    globe(mesh, (0., 1.582, 0.), (.04, .048, .04), stain, "timber", "satin", sides=13, rows=7)
    for i in range(4):
        a = tau * i / 4 + pi / 4
        dx, dz = cos(a), sin(a)
        beam(mesh, (dx * .03, .152, dz * .03), (dx * .37, .034, dz * .37),
             .070, .044, "timber", stain, .011, axis=(-dz, 0., dx))
        globe(mesh, (dx * .37, .025, dz * .37), (.045, .025, .045), stain, "timber", sides=10, rows=5)
        level = 1.23 + .104 * (i % 2)
        tube(mesh, [(dx * .03, level, dz * .03), (dx * .19, level + .025, dz * .19),
                    (dx * .225, level + .082, dz * .225)], .016, BRASS, sides=9)
        globe(mesh, (dx * .226, level + .086, dz * .226), (.024, .025, .024), PALE_BRASS,
              "metal", "satin", sides=11, rows=6)


def cat_scratcher(mesh):
    stain = (.88, .75, .57)
    for x in (-.167, .167):
        beam(mesh, (x, .216, -.306), (x, .041, .314), .050, .063, "timber", stain, .011)
    box(mesh, (-.194, 0., -.315), (.194, .047, .332), "timber", .009, stain)
    box(mesh, (-.167, .035, -.315), (.167, .204, -.281), "timber", .009, stain)
    for i in range(24):
        z = -.286 + .023 * i
        y = .199 - .0061 * i
        box(mesh, (-.142, y - .018, z), (.142, y + .001, z + .023), "card", .002,
            (.90, .76 - .026 * (i % 3), .53))
        if i % 2 == 0:
            tube(mesh, [(-.14, y + .001, z + .009), (.141, y + .001, z + .009)],
                 .002, (.86, .72, .48), "card", "matte", sides=6)
    center = (.061, .056, .284)
    ball = mesh.part("MotionToyBall", center)
    globe(ball, center, (.032, .031, .032), (.57, .78, .82), sides=12, rows=6)


BUILDERS.update({
    "catalog_scattered_books": scattered_books,
    "catalog_unfinished_coffee": unfinished_coffee,
    "catalog_slippers": slippers,
    "catalog_headphones": headphones,
    "catalog_globe": desk_globe,
    "catalog_parcel": parcel,
    "catalog_suitcase": suitcase,
    "catalog_umbrella_stand": umbrella_stand,
    "catalog_coat_rack": coat_rack,
    "catalog_cat_scratcher": cat_scratcher,
})

ITEMS.update({
    "catalog_scattered_books": dict(name="散落的书籍", tabletop=True,
                                    motion=[("MotionPage", "rz", 29., 1.28, "open")]),
    "catalog_unfinished_coffee": dict(name="没喝完的咖啡", tabletop=True,
                                     motion=[("MotionCoffeeFoam", "ry", 360., 20., "loop")]),
    "catalog_slippers": dict(name="拖鞋"),
    "catalog_headphones": dict(name="耳机", tabletop=True, motion=[
        ("MotionCupLeft", "ry", -13., .74, "swing"),
        ("MotionCupRight", "ry", 13., .74, "swing", .065),
    ]),
    "catalog_globe": dict(name="地球仪", tabletop=True, motion=[("MotionGlobe", "ry", 360., 1.65, "spin")]),
    "catalog_parcel": dict(name="快递箱", tabletop=True),
    "catalog_suitcase": dict(name="行李箱", motion=[("MotionTelescopingHandle", "y", .046, 1.38, "open")]),
    "catalog_umbrella_stand": dict(name="雨伞桶", motion=[("MotionUmbrella", "rz", -7., .87, "swing")]),
    "catalog_coat_rack": dict(name="衣帽架"),
    "catalog_cat_scratcher": dict(name="猫抓板", motion=[("MotionToyBall", "x", -.094, .84, "swing")]),
})


def marble_bust(mesh):
    marble = (.94, .96, 1.)
    accent = (.82, .86, .91)
    profile(mesh, 0., .137, ((0., .154), (.14, .163), (.31, .148), (.53, .112),
            (.84, .092), (1., .111)), accent, "porcelain", "satin")
    globe(mesh, (0., .248, -.019), (.183, .118, .091), marble, sides=14, rows=7)
    globe(mesh, (0., .361, -.005), (.069, .112, .063), marble, up=(.066, 1., -.16), sides=14, rows=7)
    globe(mesh, (.013, .508, .005), (.092, .112, .078), marble, up=(.066, 1., -.084), sides=16, rows=8)
    globe(mesh, (.013, .465, .038), (.068, .059, .058), marble, sides=14, rows=7)
    globe(mesh, (.027, .495, .084), (.018, .035, .024), marble, up=(0., 1., -.36), sides=12, rows=6)
    globe(mesh, (.024, .462, .088), (.031, .009, .011), accent, sides=12, rows=6)
    for side in (-1., 1.):
        globe(mesh, (.017 + side * .085, .493, .004), (.017, .034, .021), marble, sides=10, rows=6)
        globe(mesh, (.019 + side * .040, .519, .069), (.023, .010, .012),
              (.89, .92, .95), sides=11, rows=6)
    for i in range(7):
        a = pi * i / 6
        x = -.009 + .068 * cos(a)
        z = -.011 - .065 * sin(a)
        globe(mesh, (x, .558 + .026 * sin(a), z), (.042, .053, .042), mul(accent, .95 + .018 * (i % 3)),
              up=(cos(a) * .34, .88, sin(a) * .47), sides=10, rows=6)
    for side in (-1., 1.):
        tube(mesh, [(side * .160, .282, .031), (side * .121, .242, .061), (side * .046, .186, .060)],
             .012, (.87, .91, .97), "porcelain", sides=9)


def sculpture_band(mesh, center, radii, twist, color, trim, tilt=0.):
    sections = []
    for i in range(42):
        a = tau * i / 42
        dx, dy = cos(a), sin(a)
        bend = a + twist
        radial = (dx * cos(bend), dy * cos(bend), sin(bend))
        tangent = unit((tilt * dx - radii[0] * dy, radii[1] * dx, 2 * radii[2] * cos(a * 2)))
        lip = unit(cross(tangent, radial))
        base = add(center, (radii[0] * dx + tilt * dy, radii[1] * dy, radii[2] * sin(a * 2)))
        sections.append([add(base, add(mul(radial, u), mul(lip, v))) for u, v in
                         ((-.052, -.012), (.052, -.012), (.052, .012), (-.052, .012))])
    for before, after in zip(sections, [*sections[1:], sections[0]]):
        middle = mul(add(before[0], before[2]), .5)
        for i in range(4):
            j = (i + 1) % 4
            points = [before[i], before[j], after[j], after[i]]
            normal = sub(mul(add(before[i], before[j]), .5), middle)
            mesh.face(points, normal, "porcelain", tint=color if i % 2 == 0 else trim, material="satin")


def abstract_sculpture(mesh):
    box(mesh, (-.288, 0., -.198), (.288, .088, .198), "granite", .018, (.83, .83, .83))
    sculpture_band(mesh, (-.058, .420, -.016), (.236, .308, .086), -.23,
                   (.57, .80, .76), (.43, .56, .52), .099)
    sculpture_band(mesh, (.097, .356, .057), (.169, .238, .075), .98,
                   (.96, .75, .57), (.84, .59, .45), -.137)


def bronze_sculpture(mesh):
    bronze = (.94, .67, .43)
    patina = (.57, .78, .69)
    box(mesh, (-.178, 0., -.128), (.178, .056, .128), "granite", .011, (.68, .73, .72))
    globe(mesh, (0., .066, 0.), (.131, .028, .087), bronze, "metal", "satin", sides=14, rows=6)
    tube(mesh, [(.023, .074, .025), (.005, .205, .026), (.009, .339, .018)], .011, bronze, sides=8)
    tube(mesh, [(-.059, .112, -.033), (-.025, .226, -.034), (-.063, .316, -.020)], .010, bronze, sides=8)
    for angle in (-.7, 0., .65):
        tube(mesh, [(.023, .080, .025), (.023 + .048 * cos(angle), .073, .025 + .055 * sin(angle))],
             .005, bronze, sides=7)
    globe(mesh, (-.035, .339, .014), (.060, .121, .052), bronze, "metal", "satin",
          up=(1., .41, -.06), sides=18, rows=8)
    globe(mesh, (-.067, .359, .059), (.027, .098, .018), patina, "metal", "satin",
          up=(1., .26, .05), sides=14, rows=6)
    neck = [(.036, .364, .014), (.102, .404, .01), (.096, .469, .013),
            (.051, .513, .017), (.067, .572, .018), (.12, .599, .021)]
    for i, (first, last) in enumerate(zip(neck, neck[1:])):
        tube(mesh, [first, last], .027 - .0029 * i, bronze, sides=11)
    globe(mesh, (.13, .6, .021), (.043, .035, .027), bronze, "metal", "satin", sides=14, rows=7)
    extrude(mesh, [(.157, .581), (.281, .562), (.161, .609)], .010, .030, "metal", bronze, "satin")
    globe(mesh, (.143, .610, .047), (.008, .008, .004), (.62, .68, .58),
          "graphite", "satin", sides=8, rows=5)
    for i in range(3):
        p = (-.115 - .01 * i, .357 - .014 * i, .043 + .007 * i)
        end = (-.020 + .015 * i, .388 - .023 * i, .065 + .007 * i)
        tube(mesh, [p, end], .004, bronze, sides=7)


def classic_easel(mesh):
    wood = (.88, .73, .54)
    for side in (-1., 1.):
        beam(mesh, (side * .294, .029, .145), (side * .053, 1.408, -.089),
             .064, .057, "timber", wood, .012)
        box(mesh, (side * .294 - .036, 0., .108), (side * .294 + .036, .032, .179),
            "graphite", .007, CHARCOAL)
    beam(mesh, (0., .025, -.421), (0., 1.339, -.103), .064, .057, "timber", wood, .012)
    box(mesh, (-.035, 0., -.462), (.035, .035, -.391), "graphite", .007, CHARCOAL)
    beam(mesh, (0., .337, .137), (0., 1.477, -.073), .073, .048, "timber", WALNUT, .008)
    box(mesh, (-.279, .573, -.029), (.279, .625, .187), "timber", .012, wood)
    box(mesh, (-.279, .624, .151), (.279, .662, .19), "timber", .006, wood)
    box(mesh, (-.13, 1.215, -.084), (.13, 1.262, .041), "timber", .008, wood)
    box(mesh, (-.131, 1.198, .017), (.131, 1.239, .045), "timber", .005, wood)
    tube(mesh, [(0., .338, .13), (0., .331, -.389)], .007, BRASS, sides=8)
    for y, z in ((.602, .161), (1.247, .045), (1.394, -.062)):
        disc(mesh, 0., y, z, .013, BRASS, .013, "metal", "satin", 10)


def unfinished_oil_painting(mesh):
    wood = (.83, .66, .48)
    for x in (-.224, .224):
        beam(mesh, (x, .007, .094), (x * .30, .599, -.04), .035, .032, "timber", wood, .007)
    beam(mesh, (0., .008, -.183), (0., .514, -.043), .038, .035, "timber", wood, .007)
    box(mesh, (-.248, .124, .031), (.248, .158, .110), "timber", .006, wood)
    box(mesh, (-.225, .153, .028), (.225, .549, .067), "plaster", .008, PAPER)
    face(mesh, [(-.213, .166), (.153, .166), (.117, .219), (.178, .275),
                (.117, .296), (.085, .371), (.180, .410), (.034, .505), (-.213, .537)],
         .069, (.69, .80, .77), "plaster")
    face(mesh, [(-.214, .168), (.104, .168), (.155, .225), (.095, .273), (-.213, .271)],
         .071, (.85, .69, .55), "plaster")
    vase = [(-.146, .231), (-.173, .298), (-.156, .362), (-.127, .426),
            (-.127, .487), (-.074, .485), (-.066, .419), (-.045, .369), (-.058, .284), (-.079, .23)]
    face(mesh, vase, .074, (.58, .68, .76))
    face(mesh, [(-.153, .295), (-.134, .39), (-.113, .432), (-.102, .41),
                (-.123, .302), (-.126, .244)], .075, (.82, .86, .81))
    for x, y, size in ((-.023, .244, .050), (.044, .245, .043)):
        disc(mesh, x, y, .076, size, (.93, .77, .42), .002, sides=18)
        disc(mesh, x + .008, y + .023, .079, size * .65, (.99, .83, .53), .002, sides=16)
        tube(mesh, [(x + .009, y + .045, .081), (x + .022, y + .067, .081)], .0026,
             (.65, .55, .43), "card", "matte", sides=6)
    for start, end in (((.121, .34, .069), (.181, .392, .069)), ((.169, .381, .069), (.204, .456, .069)),
                       ((.077, .353, .069), (.116, .338, .069))):
        tube(mesh, [start, end], .00145, (.68, .67, .63), "card", "matte", sides=6)
    globe(mesh, (.166, .026, .145), (.107, .019, .073), OCHRE, "timber", sides=16, rows=6)
    for idx, color in enumerate(((.58, .77, .68), (.83, .64, .52), (.72, .79, .84))):
        globe(mesh, (.125 + .043 * idx, .044, .148), (.019, .006, .015), color, sides=9, rows=5)
    tube(mesh, [(.065, .045, .107), (.242, .059, .183)], .0043, WALNUT, "timber", "matte", sides=8)
    tube(mesh, [(.242, .059, .183), (.27, .062, .197)], .005, (.76, .72, .66), sides=8)


def antique_clock(mesh):
    dark = (.74, .55, .42)
    box(mesh, (-.253, 0., -.107), (.253, .071, .112), "timber", .015, dark)
    for side in (-1., 1.):
        x = side * .175
        profile(mesh, .058, .241, ((0., .055), (.13, .057), (.30, .039),
                (.81, .039), (.94, .050), (1., .055)), dark, "timber", x=x)
    box(mesh, (-.201, .065, -.077), (.201, .289, -.051), "timber", .009, dark)
    extrude(mesh, [(-.218, .222), (.218, .222), (.213, .366), (.189, .447), (.134, .507),
                   (.067, .54), (0., .547), (-.068, .54), (-.136, .503), (-.19, .447), (-.213, .366)],
            -.116, .078, "timber", dark, "satin")
    dial(mesh, 0., .382, .079, .148, PALE_BRASS, (.96, .88, .73), 1.42)
    pivot = (0., .22, .016)
    pendulum = mesh.part("MotionPendulum", pivot)
    tube(pendulum, [pivot, (0., .122, .016)], .008, BRASS, sides=8)
    disc(pendulum, 0., .122, .008, .049, BRASS, .022, "metal", "satin", 22)
    disc(pendulum, 0., .122, .030, .033, PALE_BRASS, .005, "metal", "satin", 22)
    for y in (.082, .208):
        tube(mesh, [(-.158, y, .07), (-.103, y, .07)], .004, BRASS, sides=7)
        tube(mesh, [(.103, y, .07), (.158, y, .07)], .004, BRASS, sides=7)


def hourglass(mesh):
    for y in (0., .356):
        profile(mesh, y, y + .037, ((0., .102), (.17, .125), (.79, .125), (1., .105)),
                WALNUT, "timber", "satin")
    for a in (pi / 2, pi * 7 / 6, pi * 11 / 6):
        x, z = .100 * cos(a), .100 * sin(a)
        tube(mesh, [(x, .028, z), (x, .359, z)], .0095, BRASS, sides=10)
        for y in (.053, .344):
            globe(mesh, (x, y, z), (.015, .017, .015), PALE_BRASS, "metal", "satin", sides=10, rows=5)
    glass = (.88, .96, 1.)
    shell(mesh, 0., 0., ((.036, .045), (.066, .072), (.105, .071), (.142, .045),
                         (.190, .008), (.205, .010), (.25, .052), (.284, .068), (.318, .069),
                         (.356, .041)), glass, "porcelain", "glass")
    sand = (.98, .81, .61)
    profile(mesh, .038, .122, ((0., .043), (.32, .067), (.46, .061), (.91, .016), (1., .005)), sand)
    profile(mesh, .217, .269, ((0., .021), (.92, .059), (1., .058)), sand)
    stream = mesh.part("MotionSandStream", (0., .17, 0.))
    tube(stream, [(0., .118, 0.), (0., .222, 0.)], .0018, sand, "porcelain", "matte", sides=6)
    for i, y in enumerate((.135, .160, .196)):
        globe(stream, (.0017 * sin(i * 2.), y, .0016 * cos(i * 2.)), (.003, .004, .003),
              sand, sides=7, rows=4)


def ceramic_vase(mesh):
    porcelain = (.82, .91, .92)
    shell(mesh, 0., 0., ((0., .084), (.022, .094), (.073, .117), (.164, .145), (.236, .128),
                         (.295, .075), (.342, .057), (.375, .074), (.387, .071), (.387, .062),
                         (.371, .055), (.34, .048), (.296, .063), (.223, .104), (.031, .079)),
          porcelain, material="satin", sides=28)
    profile(mesh, 0., .018, ((0., .082), (1., .084)), (.72, .83, .85))
    for i in range(18):
        first = tau * i / 18
        coords = [(first - .076, .151, .143), (first, .205, .138),
                  (first + .076, .151, .143), (first, .109, .131)]
        points = [(r * cos(a), y, r * sin(a)) for a, y, r in coords]
        mesh.face(points, (cos(first), .13, sin(first)), "porcelain",
                  tint=(.46, .69, .77) if i % 2 == 0 else (.64, .78, .82))
    for band in (((.033, .102), (.039, .104)), ((.276, .095), (.282, .090)),
                 ((.360, .069), (.366, .072))):
        shell(mesh, 0., 0., band, (.48, .69, .76), sides=28)


BUILDERS.update({
    "catalog_marble_bust": marble_bust,
    "catalog_abstract_sculpture": abstract_sculpture,
    "catalog_bronze_sculpture": bronze_sculpture,
    "catalog_classic_easel": classic_easel,
    "catalog_unfinished_oil_painting": unfinished_oil_painting,
    "catalog_antique_clock": antique_clock,
    "catalog_hourglass": hourglass,
    "catalog_ceramic_vase": ceramic_vase,
})

ITEMS.update({
    "catalog_marble_bust": dict(name="大理石半身像", tabletop=True),
    "catalog_abstract_sculpture": dict(name="抽象雕塑"),
    "catalog_bronze_sculpture": dict(name="青铜雕塑", tabletop=True),
    "catalog_classic_easel": dict(name="古典画架"),
    "catalog_unfinished_oil_painting": dict(name="未完成的油画", tabletop=True),
    "catalog_antique_clock": dict(name="古董座钟", tabletop=True, motion=[
        ("MotionMinuteHand", "rz", -360., 117., "loop"),
        ("MotionHourHand", "rz", -360., 1404., "loop"),
        ("MotionPendulum", "rz", 8.3, 2.24, "idle"),
    ]),
    "catalog_hourglass": dict(name="沙漏", tabletop=True,
                               motion=[("MotionSandStream", "sy", .15, 1.43, "idle", .29)]),
    "catalog_ceramic_vase": dict(name="陶瓷花瓶", tabletop=True),
})
