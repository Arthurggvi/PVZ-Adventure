"""使用家园现有米制网格和共享图集的日常家具。前方统一为本地 +Z。"""
import math

from interior_furniture import pottery_surface
from starter_geometry import beam, box, cylinder, extrude, lathe
from starter_gltf import add, cross, dot, mul, sub, unit


# 各色均为现有图集的顶点染色。材质名映射到标准 GLB 表面。
OAK = (.94, .84, .73)
WALNUT = (.72, .60, .49)
BRASS = (1., .76, .46)
STEEL = (.88, .96, 1.)
INK = (.60, .69, .73)
CREAM = (1., .96, .86)
SAGE = (.68, .88, .74)
SEA = (.51, .82, .85)
ROSE = (.92, .63, .55)
HONEY = (1., .80, .47)


def _loft(mesh, rings, finish, tint, *, sides=20, exponent=1., material="matte", caps=True):
    """按米制中心与半径连接椭圆圈。圈格式为 y、rx、rz、cx、cz。"""
    angles = [math.tau * index / sides for index in range(sides)]
    basis = [(math.copysign(abs(math.cos(angle)) ** exponent, math.cos(angle)),
              math.copysign(abs(math.sin(angle)) ** exponent, math.sin(angle))) for angle in angles]
    outlines = [[(x + rx * cx, y, z + rz * cz) for cx, cz in basis] for y, rx, rz, x, z in rings]
    normals = []
    for index, outline in enumerate(outlines):
        before = outlines[max(0, index - 1)]
        after = outlines[min(len(outlines) - 1, index + 1)]
        normals.append([unit(cross(sub(after[j], before[j]), sub(outline[(j + 1) % sides], outline[j - 1])))
                        for j in range(sides)])
    for index, (lower, upper) in enumerate(zip(outlines, outlines[1:])):
        v0, v1 = index / (len(outlines) - 1), (index + 1) / (len(outlines) - 1)
        for i in range(sides):
            j = (i + 1) % sides
            vertex_normals = (normals[index][i], normals[index + 1][i], normals[index + 1][j], normals[index][j])
            uv = ((i / sides, v0), (i / sides, v1), ((i + 1) / sides, v1), ((i + 1) / sides, v0))
            mesh.face((lower[i], upper[i], upper[j], lower[j]), vertex_normals[0], finish,
                      uv, tint, material, normals=vertex_normals)
    if caps:
        uv = [(.5 + math.cos(angle) * .46, .5 + math.sin(angle) * .46) for angle in angles]
        mesh.face(outlines[0], (0., -1., 0.), finish, uv, tint, material)
        mesh.face(outlines[-1], (0., 1., 0.), finish, uv, tint, material)


def _pad(mesh, x, z, low, high, rx, rz, tint, finish="plaster", rounding=.52):
    """接地软包以四道鼓弧和顶部压线区构成，边缘没有硬直角。"""
    rings = [(low + (high - low) * t, rx * f, rz * f, x, z)
             for t, f in ((0., .83), (.20, .97), (.49, 1.), (.81, .97), (1., .83))]
    _loft(mesh, rings, finish, tint, exponent=rounding)


def _ellipsoid(mesh, center, radii, finish, tint, *, sides=14, material="matte"):
    """小件使用两极收拢的曲面，保留球形法线和少量顶点。"""
    x, y, z = center
    rx, ry, rz = radii
    rings = []
    for i in range(9):
        angle = math.radians(-89 + 178 * i / 8)
        rings.append((y + ry * math.sin(angle), rx * math.cos(angle), rz * math.cos(angle), x, z))
    _loft(mesh, rings, finish, tint, sides=sides, material=material)


def _turned(mesh, start, end, rings, finish, tint, material="matte", sides=16):
    """用样条圈车出瓶肩和窄脚。局部朝 +Y 建面后转到任意轴，保持朝外绕序。"""
    height = math.dist(start, end)
    axis = unit(sub(end, start))
    world_x = (1., 0., 0.)
    across = unit(sub(world_x, mul(axis, dot(world_x, axis)))) if abs(axis[0]) < .90 else (0., 1., 0.)
    across = unit(sub(across, mul(axis, dot(across, axis))))
    right = cross(across, axis)
    first = len(mesh.surfaces.get(material, ([], []))[0])
    _loft(mesh, [(y * height, r, r, 0., 0.) for y, r in rings], finish, tint, sides=sides, material=material)
    buffer, _ = mesh.surfaces[material]
    for i in range(first, len(buffer)):
        x, y, z, nx, ny, nz, *finish_values = buffer[i]
        point = add(start, add(mul(across, x), add(mul(axis, y), mul(right, z))))
        normal = add(mul(across, nx), add(mul(axis, ny), mul(right, nz)))
        buffer[i] = (*point, *normal, *finish_values)


def _pipe(mesh, path, radius, finish, tint, material="matte", sides=8):
    """沿空间折线连续扫掠管或编条。radius 也可提供与折线等长的半径序列。"""
    loops, radials = [], []
    closed = path[0] == path[-1]
    radii = [radius] * len(path) if isinstance(radius, (int, float)) else radius
    for i, point in enumerate(path):
        previous = path[i - 1] if i > 0 else path[-2] if closed else point
        following = path[i + 1] if i + 1 < len(path) else path[1] if closed else point
        axis = unit(add(unit(sub(point, previous)), unit(sub(following, point))))
        basis = (0., 1., 0.) if abs(axis[1]) < .86 else (1., 0., 0.)
        u = unit(cross(axis, basis))
        if radials and dot(u, radials[-1][0]) < 0.:
            u = mul(u, -1.)
        v = cross(axis, u)
        circle = [add(mul(u, math.cos(math.tau * j / sides)), mul(v, math.sin(math.tau * j / sides)))
                  for j in range(sides)]
        radials.append(circle)
        loops.append([add(point, mul(normal, radii[i])) for normal in circle])
    for i, (first, second) in enumerate(zip(loops, loops[1:])):
        for j in range(sides):
            k = (j + 1) % sides
            normals = (radials[i][j], radials[i][k], radials[i + 1][k], radials[i + 1][j])
            uv = ((j / sides, i / len(loops)), ((j + 1) / sides, i / len(loops)),
                  ((j + 1) / sides, (i + 1) / len(loops)), (j / sides, (i + 1) / len(loops)))
            mesh.face((first[j], first[k], second[k], second[j]), normals[0], finish, uv, tint,
                      material, normals=normals)
    if not closed:
        mesh.face(loops[0], sub(path[0], path[1]), finish, tint=tint, material=material)
        mesh.face(loops[-1], sub(path[-1], path[-2]), finish, tint=tint, material=material)


def _ellipse(center, rx, ry, *, plane="xy", segments=24, start=0., end=math.tau):
    """生成定向椭圆弧；整圆复用起点，管线可以无缝闭合。"""
    x, y, z = center
    points = []
    for i in range(segments + 1):
        angle = start + (end - start) * i / segments
        u, v = rx * math.cos(angle), ry * math.sin(angle)
        points.append((x + u, y + v, z) if plane == "xy" else (x + u, y, z + v))
    if math.isclose(end - start, math.tau):
        points[-1] = points[0]
    return points


def _glass(mesh, points, direction=(0., 0., 1.), tint=(.90, 1., .99)):
    """单层玻璃使用已有双面透光材质，避免两片面叠加过深。"""
    mesh.face(points, direction, "glaze", ((.03, .95), (.97, .95), (.97, .05), (.03, .05)),
              tint=tint, material="glass")


def _pull(mesh, x, y, z, span, tint=BRASS, vertical=False):
    """轻弯拉手的两端固接在门板，闭合空间真实可见。"""
    offsets = ((-span, 0.), (-span, .020), (-span * .72, .034),
               (span * .72, .034), (span, .020), (span, 0.))
    path = [(x, y + offset, z + depth) if vertical else (x + offset, y, z + depth)
            for offset, depth in offsets]
    _pipe(mesh, path, .010, "metal", tint, "satin")


def _splayed_feet(mesh, x, z, height, *, width=.037, tint=WALNUT):
    """把四只微张的原木支脚接到家具底面。"""
    for sx, sz in ((-1, -1), (-1, 1), (1, -1), (1, 1)):
        beam(mesh, (sx * x * 1.06, .003, sz * z * 1.05), (sx * x, height, sz * z),
             width, width, "timber", tint, .009)


def _swivel_base(mesh, tint, seat_y, radius=.31):
    """五点支架内含升降柱，滚轮的轴朝向实际轮辐。"""
    cylinder(mesh, (0., .055, 0.), (0., .265, 0.), .063, "graphite", INK, "satin")
    cylinder(mesh, (0., .242, 0.), (0., seat_y, 0.), .037, "metal", tint, "satin")
    for spoke in range(5):
        angle = spoke * math.tau / 5 - math.pi / 2
        u, v = math.cos(angle), math.sin(angle)
        _pipe(mesh, [(0., .105, 0.), (u * radius * .62, .081, v * radius * .62),
                     (u * radius, .075, v * radius)], .027, "metal", tint, "satin")
        x, z = u * radius, v * radius
        cylinder(mesh, (x - v * .026, .037, z + u * .026), (x + v * .026, .037, z - u * .026),
                 .035, "rubber", INK, sides=12)


def floor_lounger(mesh):
    """柔塌的落地懒人沙发，由浅座包、斜背和两枚卷边扶手构成。"""
    _pad(mesh, 0., .034, 0., .298, .484, .513, (.65, .80, .63))
    seat = mesh.part("MotionLoungeSeat", (0., .251, .218))
    _pad(seat, 0., .218, .251, .428, .365, .338, (.79, .89, .68))
    back = ((.235, .383, .203, 0., -.252), (.421, .436, .226, 0., -.294),
            (.648, .414, .163, 0., -.358), (.798, .333, .123, 0., -.384),
            (.843, .253, .089, 0., -.386))
    _loft(mesh, back, "plaster", SAGE, exponent=.48)
    for sign in (-1, 1):
        _pad(mesh, sign * .397, .105, .219, .526, .120, .357, (.72, .85, .68), rounding=.76)
        _pipe(seat, [(sign * .337, .278, .480), (sign * .318, .321, .505),
                     (sign * .261, .347, .528)], .007, "weave", OAK, sides=6)
    _pipe(mesh, [(-.287, .499, -.079), (-.321, .607, -.124), (-.286, .718, -.198),
                 (-.202, .778, -.267), (0., .798, -.275), (.202, .778, -.267),
                 (.286, .718, -.198), (.321, .607, -.124), (.287, .499, -.079)],
          .006, "weave", (.78, .87, .72), sides=6)


def hanging_egg_chair(mesh):
    """独立铁支架悬起半开放藤篮，细腰弧、篮口和编条都是真几何。"""
    foot = _ellipse((0., .043, -.077), .528, .535, plane="xz", segments=25,
                    start=.19, end=math.tau - .19)
    _pipe(mesh, foot, .042, "metal", (.57, .72, .69), "satin")
    _pipe(mesh, [(0., .07, -.608), (0., .28, -.594), (0., .78, -.582), (0., 1.33, -.556),
                 (0., 1.73, -.435), (0., 1.94, -.211), (0., 2.006, -.029), (0., 1.982, .112)],
          .040, "metal", (.58, .72, .70), "satin", 12)
    _pipe(mesh, [(-.32, .049, -.476), (0., .075, -.593), (.32, .049, -.476)], .024, "metal", STEEL, "satin")
    mesh = mesh.part("MotionEggBasket", (0., 1.947, .118))  # 支架和配重留在地面，编篮绕悬点摆动。
    cylinder(mesh, (0., 1.598, .122), (0., 1.947, .118), .020, "metal", BRASS, "satin", 10)
    rim_y, rim_z, width, height = 1.025, .151, .444, .568
    _pipe(mesh, _ellipse((0., rim_y, rim_z), width, height, segments=26), .027, "timber", HONEY)
    # 门形纵编条在坐面和椅冠收拢，胸口前方整个留空。
    for i in range(9):
        angle = -math.pi / 2 + math.pi * i / 8
        path = []
        for j in range(15):
            t = -.5 * math.pi + math.pi * j / 14
            side = math.cos(t)
            path.append((width * math.sin(angle) * side, rim_y + height * math.sin(t),
                         rim_z - .395 * math.cos(angle) * side))
        _pipe(mesh, path, .012, "timber", HONEY if i % 2 else OAK, sides=7)
    for level in (-.72, -.50, -.26, .0, .24, .48, .70):
        spread = math.sqrt(1. - level * level)
        weave = _ellipse((0., rim_y + level * height, rim_z), width * spread, .397 * spread,
                         plane="xz", segments=13, start=math.pi, end=math.tau)
        _pipe(mesh, weave, .009, "timber", (.89, .77, .58), sides=6)
    _pad(mesh, 0., -.021, .505, .662, .308, .236, CREAM, rounding=.70)
    _loft(mesh, ((.584, .233, .108, 0., -.025), (.76, .273, .118, 0., -.109),
                 (.988, .250, .078, 0., -.155), (1.1, .187, .044, 0., -.143)),
          "plaster", SEA, exponent=.74)


def rocking_chair(mesh):
    """榫接摇椅以连续弯木滑轨、低木扶手及扇形靠背成形。"""
    mesh = mesh.part("MotionRockingFrame", (0., .450, -.015))  # 让转轴靠近弧轨曲率中心，减小扫掠和地面穿入。
    for x in (-.274, .274):
        runner = [(x, .033 + .151 * (j / 6 - 1.) ** 2, -.53 + 1.03 * j / 12) for j in range(13)]
        _pipe(mesh, runner, .033, "timber", OAK, sides=10)
        for z, join_z in ((-.314, -.215), (.284, .210)):
            beam(mesh, (x, .066, z), (x * .83, .453, join_z), .047, .046, "timber", WALNUT, .010)
        beam(mesh, (x * .90, .415, -.224), (x * 1.06, .710, -.219), .039, .043, "timber", OAK)
        beam(mesh, (x * .88, .419, .209), (x * 1.06, .702, .216), .041, .040, "timber", OAK)
        _pipe(mesh, [(x * 1.07, .706, -.301), (x * 1.07, .722, -.08),
                     (x * 1.07, .714, .216), (x * 1.07, .683, .291)], .033, "timber", OAK)
    _pad(mesh, 0., -.008, .425, .494, .264, .274, OAK, "timber", rounding=.72)
    for x in (-.251, -.122, 0., .122, .251):
        beam(mesh, (x * .91, .467, -.225), (x, 1.024 + .055 * (1. - abs(x) / .27), -.374),
             .042 if abs(x) > .2 else .033, .036, "timber", OAK, .008)
    _pipe(mesh, [(-.270, 1.013, -.373), (-.131, 1.071, -.385), (0., 1.087, -.389),
                 (.131, 1.071, -.385), (.270, 1.013, -.373)], .038, "timber", OAK)
    _pad(mesh, 0., .013, .490, .545, .201, .213, ROSE, rounding=.68)


def bean_bag_chair(mesh):
    """豆袋随重力铺开底部，向后收成偏心梨形，留有环形缝和拉链。"""
    mesh = mesh.part("MotionBeanBag", (0., .004, .020))  # 布壳和拉链随底部固定的软包一起压缩。
    rings = ((.004, .358, .332, -.015, .028), (.079, .450, .434, -.018, .048),
             (.199, .474, .447, -.013, .025), (.336, .443, .395, .020, -.033),
             (.466, .386, .326, .047, -.075), (.615, .276, .255, .061, -.126),
             (.744, .143, .158, .065, -.153), (.781, .069, .095, .061, -.143))
    _loft(mesh, rings, "plaster", (.89, .65, .46), sides=24, exponent=.87)
    _pipe(mesh, _ellipse((-.017, .135, .037), .472, .447, plane="xz", segments=24),
          .006, "weave", (.90, .78, .59), sides=6)
    _pipe(mesh, [(.084, .764, -.242), (.155, .725, -.274), (.193, .682, -.294),
                 (.220, .639, -.309), (.242, .595, -.319)], .006, "weave", (1., .87, .66), sides=6)
    box(mesh, (.224, .601, -.328), (.257, .627, -.303), "metal", .005, BRASS, "satin")


def leather_swivel_chair(mesh):
    """焦糖皮革转椅有铜脚升降盘、弯木扶手和三道宽软包。"""
    _swivel_base(mesh, BRASS, .425)
    mesh = mesh.part("MotionLeatherSeat", (0., .425, 0.))  # 转动发生在升降柱上端，五脚底座保持静止。
    _pad(mesh, 0., .029, .407, .557, .279, .264, (.83, .55, .32), rounding=.64)
    _loft(mesh, ((.453, .258, .108, 0., -.188), (.59, .295, .119, 0., -.219),
                 (.774, .283, .116, 0., -.254), (.941, .250, .098, 0., -.288),
                 (1.028, .201, .071, 0., -.292)), "plaster", (.75, .47, .27), exponent=.62)
    for y, z, w in ((.60, -.137, .231), (.741, -.171, .246), (.885, -.211, .229)):
        _pad(mesh, 0., z, y, y + .142, w, .070, (.89, .62, .38), rounding=.59)
        for x in (-.117, .117):
            cylinder(mesh, (x, y + .064, z + .061), (x, y + .064, z + .075), .014,
                     "card", WALNUT, sides=10)
    for side in (-1, 1):
        _pipe(mesh, [(side * .201, .482, .120), (side * .305, .557, .165), (side * .326, .652, .175),
                     (side * .313, .692, .057), (side * .287, .654, -.129), (side * .254, .617, -.223)],
              .029, "timber", WALNUT, sides=10)


def tatami_seat(mesh):
    """三幅压边席面嵌入低木榻，净空和压边都可在低机位看清。"""
    _splayed_feet(mesh, .537, .350, .106, width=.082)
    box(mesh, (-.636, .077, -.446), (.636, .155, .446), "timber", .022, WALNUT, longitudinal=0)
    for z in (-.420, .420):
        box(mesh, (-.648, .142, z - .029), (.648, .208, z + .029), "timber", .012, OAK, longitudinal=0)
    for x in (-.622, .622):
        box(mesh, (x - .024, .149, -.398), (x + .024, .204, .398), "timber", .011, OAK, longitudinal=2)
    center_mat = mesh.part("MotionTatamiCenter", (0., .158, 0.))
    for panel in range(3):
        x = -.595 + panel * .399
        mat = center_mat if panel == 1 else mesh
        box(mat, (x, .158, -.387), (x + .389, .231, .387), "card", .017, (.86, .86, .57), longitudinal=2)
        for edge in (x + .017, x + .373):
            box(mat, (edge - .010, .228, -.367), (edge + .010, .235, .367),
                "weave", .003, (.72, .86, .69), longitudinal=2)
        for i in range(12):
            z = -.348 + i * .062
            box(mat, (x + .034, .228, z), (x + .350, .233, z + .007), "card", .001, (.74, .78, .57), longitudinal=0)


def gaming_chair(mesh):
    """高背赛车椅使用桶形侧翼、穿孔头枕与海绿色包边。"""
    _swivel_base(mesh, (.59, .73, .77), .469, radius=.344)
    mesh = mesh.part("MotionGamingSeat", (0., .469, 0.))
    _pad(mesh, 0., .025, .442, .563, .285, .294, INK, "graphite", rounding=.53)
    _pad(mesh, 0., .059, .543, .622, .203, .240, (.77, .87, .92), "graphite")
    for side in (-1, 1):
        x = side * .245
        _pipe(mesh, [(x, .580, .292), (x * 1.07, .601, .159), (x * 1.05, .618, -.065),
                     (x * .98, .638, -.194)], .018, "glaze", SEA)
        # 侧翼在肩部独立成片，头枕和下背之间露出两侧孔。
        profile = [(side * a, b) for a, b in ((.17, .603), (.309, .633), (.309, 1.114),
                                              (.271, 1.268), (.211, 1.337), (.172, 1.235))]
        if side == -1:
            profile.reverse()
        extrude(mesh, profile, -.336, -.202, "graphite", (.81, .88, .91))
        _pipe(mesh, [(side * .248, .642, -.195), (side * .269, .857, -.195),
                     (side * .265, 1.112, -.195), (side * .238, 1.214, -.198)],
              .013, "glaze", (.74, 1., .99))
        beam(mesh, (side * .283, .537, .049), (side * .326, .736, .049), .038, .038, "metal", INK)
        _pad(mesh, side * .327, .055, .717, .768, .050, .165, INK, "graphite")
    box(mesh, (-.182, .605, -.339), (.182, 1.064, -.231), "graphite", .036, (.86, .94, .99))
    box(mesh, (-.034, 1.043, -.335), (.034, 1.23, -.220), "graphite", .020, INK)
    _pad(mesh, 0., -.254, 1.182, 1.417, .236, .101, (.82, .91, .99), "graphite")
    _pad(mesh, 0., -.185, .708, .808, .173, .059, (.64, .87, .92), "glaze", rounding=.69)


def window_bench(mesh):
    """低窗边长椅有贯通鞋格、支柱和不同材质的两只靠垫。"""
    _splayed_feet(mesh, .662, .206, .142, width=.051)
    for y in (.126, .366):
        box(mesh, (-.728, y, -.257), (.728, y + .054, .257), "timber", .014, OAK, longitudinal=0)
    for x in (-.707, -.236, .236, .707):
        box(mesh, (x - .026, .158, -.243), (x + .026, .385, .224), "timber", .009, OAK)
    box(mesh, (-.704, .158, -.253), (.704, .378, -.226), "timber", .008, WALNUT, longitudinal=0)
    _pad(mesh, 0., .017, .414, .529, .690, .232, SAGE, rounding=.44)
    for x, tint, part in ((-.472, CREAM, "MotionWindowLeftPillow"), (.459, (.73, .83, .92), "MotionWindowRightPillow")):
        pillow = mesh.part(part, (x, .523, -.107))  # 座面中部是可承载区，只让两端靠枕缓动。
        _loft(pillow, ((.521, .164, .094, x, -.120), (.602, .192, .111, x, -.121),
                     (.696, .173, .069, x, -.155), (.723, .123, .046, x, -.159)),
              "plaster", tint, exponent=.58)


def plush_floor_cushion(mesh):
    """低矮的绒垫有压陷中心、圆润边缘和一圈细色滚边。"""
    mesh = mesh.part("MotionPlushPad", (0., 0., 0.))
    rings = ((0., .282, .237, 0., 0.), (.035, .351, .295, 0., 0.),
             (.083, .362, .307, 0., 0.), (.128, .336, .277, 0., 0.),
             (.162, .250, .202, 0., 0.), (.166, .129, .103, 0., 0.), (.147, .031, .029, 0., 0.))
    _loft(mesh, rings, "plaster", (.80, .68, .87), sides=24, exponent=.70)
    _pipe(mesh, _ellipse((0., .073, 0.), .362, .307, plane="xz", segments=30),
          .007, "plaster", (.66, .51, .69), sides=6)
    cylinder(mesh, (0., .145, 0.), (0., .153, 0.), .027, "plaster", (.72, .60, .79), sides=14)


def solid_wood_bookcase(mesh):
    """实木书架保留外露榫架、厚搁板和几组高低错落的书脊。"""
    _splayed_feet(mesh, .426, .135, .112, width=.060)
    for x in (-.462, .462):
        box(mesh, (x - .039, .094, -.199), (x + .039, 1.72, .192), "timber", .017, OAK)
        box(mesh, (x - .025, .162, .185), (x + .025, 1.66, .214), "timber", .009, WALNUT)
    for x in (-.326, -.109, .109, .326):
        box(mesh, (x - .108, .145, -.203), (x + .107, 1.697, -.173), "timber", .004, WALNUT)
    for y in (.13, .491, .849, 1.212, 1.690):
        box(mesh, (-.469, y, -.197), (.469, y + .046, .209), "timber", .013, OAK, longitudinal=0)
    box(mesh, (-.526, 1.723, -.216), (.526, 1.781, .232), "timber", .018, OAK, longitudinal=0)
    books = ((.176, -.374, (.055, .037, .060, .048, .069, .045)),
             (.537, .068, (.043, .056, .055, .052, .048)),
             (.895, -.368, (.046, .061, .041, .056)),
             (1.258, -.142, (.054, .036, .052, .058, .040, .042, .052)))
    for level, (y, x, widths) in enumerate(books):
        for i, width in enumerate(widths):
            tint = (SAGE, ROSE, SEA, HONEY, CREAM)[(i + level * 2) % 5]
            high = y + .158 + .031 * ((i * 3 + level) % 4)
            front = .102 + .011 * (i % 3)
            book = mesh.part("MotionBookSpine", (x + width * .5, y, front)) if level == 2 and i == 1 else mesh
            box(book, (x, y, -.082), (x + width, high, front), "plaster", .005, tint)
            box(book, (x + .004, high - .019, front - .001), (x + width - .004, high - .009, front + .004),
                "card", .001, HONEY, longitudinal=0)
            x += width + .008


def glass_display_cabinet(mesh):
    """两扇真实透光的玻璃门内摆小瓷器，金属窄框露出搁板深度。"""
    _splayed_feet(mesh, .343, .141, .13, width=.045)
    for y in (.133, .534, .942, 1.339):
        box(mesh, (-.387, y, -.205), (.387, y + .032, .187), "timber", .010, WALNUT, longitudinal=0)
    box(mesh, (-.411, .106, -.220), (.411, .160, .219), "timber", .017, OAK, longitudinal=0)
    box(mesh, (-.428, 1.56, -.229), (.428, 1.618, .229), "timber", .016, OAK, longitudinal=0)
    for x in (-.393, .393):
        for z in (-.202, .206):
            box(mesh, (x - .021, .133, z - .022), (x + .021, 1.575, z + .022), "timber", .006, WALNUT)
        _glass(mesh, ((x, .176, -.176), (x, .176, .182), (x, 1.555, .182), (x, 1.555, -.176)),
               (math.copysign(1., x), 0., 0.))
    box(mesh, (-.391, .159, -.220), (.391, 1.574, -.192), "timber", .005, WALNUT)
    for name, left, right, pivot, pull_x in (("MotionDisplayLeft", -.375, -.010, -.375, -.061),
                                             ("MotionDisplayRight", .010, .375, .375, .061)):
        door = mesh.part(name, (pivot, .850, .206))
        for x in (left, right):
            box(door, (x - .010, .162, .19), (x + .010, 1.558, .229), "metal", .004, BRASS, "satin")
        for y in (.172, 1.547):
            box(door, (left, y - .010, .19), (right, y + .010, .229), "metal", .004, BRASS, "satin", 0)
        _glass(door, ((left, .178, .212), (right, .178, .212), (right, 1.547, .212), (left, 1.547, .212)))
        _pull(door, pull_x, .872, .230, .075, vertical=True)
    for x, y, tint, height in ((-.146, .566, CREAM, .233), (.127, .565, SEA, .166), (-.013, .974, ROSE, .239)):
        _turned(mesh, (x, y, -.008), (x, y + height, -.008),
                ((0., .048), (.17, .075), (.44, .078), (.72, .047), (.88, .034), (1., .049)),
                "porcelain", tint, sides=16)
    pottery_surface(mesh, .068, -.049, ((.164, .078, .071), (.227, .116, .117), (.235, .110, .109),
                                      (.219, .103, .101), (.178, .074, .068)), CREAM, sides=17)


def record_cabinet(mesh):
    """低唱片柜有斜开的选片槽、真实唱片和编织音箱面。"""
    _splayed_feet(mesh, .493, .158, .16, width=.042)
    box(mesh, (-.562, .135, -.227), (.562, .190, .223), "timber", .022, WALNUT, longitudinal=0)
    box(mesh, (-.557, .162, -.228), (.557, .665, -.198), "timber", .010, OAK)
    for x in (-.546, .017, .546):
        box(mesh, (x - .022, .160, -.225), (x + .022, .665, .225), "timber", .010, OAK)
    box(mesh, (-.568, .639, -.232), (.570, .694, .228), "timber", .017, OAK, longitudinal=0)
    box(mesh, (-.511, .213, .173), (-.021, .607, .223), "timber", .018, WALNUT)
    box(mesh, (-.479, .249, .216), (-.053, .569, .237), "weave", .012, (1., .86, .67), longitudinal=2)
    for x in (-.381, -.149):
        _pipe(mesh, _ellipse((x, .407, .239), .077, .077, segments=18), .009, "timber", WALNUT, sides=7)
    for i, tint in enumerate((ROSE, SAGE, HONEY, CREAM)):
        x = .112 + i * .080
        extrusion = .012 + .036 * i
        box(mesh, (x - .076, .185, extrusion), (x + .148, .417, extrusion + .008),
            "card", .003, tint, longitudinal=0)
    # 上面开口的唱片侧放托架压住封套下沿。
    box(mesh, (.047, .178, .207), (.523, .255, .242), "timber", .012, OAK, longitudinal=0)
    box(mesh, (-.327, .689, -.167), (.365, .739, .159), "timber", .020, WALNUT, longitudinal=0)
    vinyl = mesh.part("MotionVinyl", (-.158, .747, -.004))
    for y, radius in ((.750, .117), (.758, .109), (.763, .031)):
        cylinder(vinyl, (-.158, y - .006, -.004), (-.158, y, -.004), radius,
                 "graphite" if radius > .050 else "porcelain", INK if radius > .050 else ROSE, sides=24)
    # 纸签只有一小段明纹，旋转方向在俯视图里也看得出来。
    vinyl.face(((-.176, .764, .002), (-.156, .764, .002), (-.156, .764, .010), (-.176, .764, .010)),
               (0., 1., 0.), "porcelain", tint=CREAM)
    cylinder(mesh, (-.158, .758, -.004), (-.158, .774, -.004), .006, "metal", BRASS, "satin", 8)
    # 留在上台面的金属唱臂基础与短针杆。
    cylinder(mesh, (.273, .739, -.098), (.273, .774, -.098), .027, "metal", BRASS, "satin")
    _pipe(mesh, [(.273, .774, -.098), (.237, .797, -.051), (.044, .791, .040), (-.076, .766, .044)],
          .010, "metal", BRASS, "satin")


def antique_cupboard(mesh):
    """古董柜使用带弧顶的深木框、两道浮雕门心和黄铜圆环。"""
    for x in (-.417, .417):
        for z in (-.168, .168):
            _turned(mesh, (x, 0., z), (x, .201, z),
                    ((0., .030), (.17, .047), (.48, .032), (.69, .055), (1., .055)), "timber", WALNUT, sides=12)
    box(mesh, (-.488, .177, -.239), (.488, 1.619, .190), "timber", .026, WALNUT)
    box(mesh, (-.513, .168, -.250), (.513, .253, .223), "timber", .028, OAK, longitudinal=0)
    for x in (-.458, .458):
        box(mesh, (x - .038, .239, .162), (x + .038, 1.616, .248), "timber", .015, OAK)
    crest = [(-.50, 1.555), (.50, 1.555)]
    crest.extend((.50 * math.cos(i * math.pi / 16), 1.583 + .201 * math.sin(i * math.pi / 16)) for i in range(17))
    extrude(mesh, crest, -.247, .238, "timber", OAK)
    inner = _ellipse((0., 1.60, .251), .420, .137, segments=18, start=.06, end=math.pi - .06)
    _pipe(mesh, inner, .014, "timber", WALNUT)
    for x in (-.211, .211):
        door = mesh.part("MotionCupboardLeft" if x < 0. else "MotionCupboardRight",
                         (x + math.copysign(.191, x), .912, .196))
        box(door, (x - .194, .290, .181), (x + .194, 1.515, .231), "timber", .025, OAK)
        for low, high in ((.398, .812), (.910, 1.434)):
            box(door, (x - .152, low, .223), (x + .152, high, .263), "timber", .019, WALNUT)
            box(door, (x - .119, low + .039, .251), (x + .119, high - .039, .277), "timber", .019, OAK)
        knob = x - math.copysign(.133, x)
        cylinder(door, (knob, .931, .253), (knob, .931, .285), .021, "metal", BRASS, "satin")
        _pipe(door, _ellipse((knob, .895, .287), .023, .038, segments=14), .007, "metal", BRASS, "satin")


def steel_locker(mesh):
    """铁皮柜两扇窄门分开压边，带百叶风口、编号片和拉锁。"""
    body = (.50, .67, .69)
    for x in (-.288, .288):
        box(mesh, (x - .042, 0., -.198), (x + .042, .107, .190), "metal", .010, INK, "satin")
    box(mesh, (-.343, .088, -.235), (.343, 1.626, .207), "metal", .025, body, "satin")
    box(mesh, (-.355, 1.576, -.247), (.355, 1.654, .225), "metal", .013, STEEL, "satin", 0)
    for x in (-.168, .168):
        door = mesh.part("MotionLockerLeft" if x < 0. else "MotionLockerRight",
                         (x + math.copysign(.150, x), .863, .205))
        box(door, (x - .153, .165, .191), (x + .153, 1.559, .235), "metal", .011, (.65, .85, .84), "satin")
        for group in (.366, 1.312):
            for row in range(4):
                y = group + row * .033
                box(door, (x - .096, y, .233), (x + .096, y + .015, .239), "graphite", .004, INK, "satin", 0)
                box(door, (x - .094, y + .013, .236), (x + .094, y + .023, .249), "metal", .003,
                    (.83, .94, .89), "satin", 0)
        box(door, (x - .066, 1.235, .228), (x + .066, 1.283, .250), "metal", .004, STEEL, "satin")
        box(door, (x - .047, 1.248, .248), (x + .047, 1.272, .253), "porcelain", .004, CREAM)
        handle = x + .090
        box(door, (handle - .027, .773, .232), (handle + .027, .906, .252), "graphite", .005, INK, "satin")
        _pull(door, handle, .843, .249, .041, STEEL, vertical=True)


def floating_shelf(mesh):
    """墙挂置物架有长短两层板及背面暗色钢挂条，正面朝 +Z。"""
    for x in (-.36, .305):
        box(mesh, (x - .029, .003, -.093), (x + .029, .479, -.035), "metal", .009, INK, "satin")
    box(mesh, (-.588, .033, -.081), (.492, .106, .207), "timber", .017, OAK, longitudinal=0)
    box(mesh, (-.419, .409, -.081), (.561, .477, .164), "timber", .017, OAK, longitudinal=0)
    for x, y in ((-.36, .370), (.305, .370), (-.36, .015), (.305, .015)):
        points = [(x, y - .012, -.067), (x, y + .041, -.045), (x, y + .043, .071)]
        _pipe(mesh, points, .015, "metal", INK, "satin")
    for x in (-.36, .305):
        cylinder(mesh, (x, .288, -.034), (x, .288, -.025), .012, "metal", BRASS, "satin", 10)


def vanity_desk(mesh):
    """梳妆台留有膝部空间，以椭圆铜镜、右侧抽屉和细腿识别。"""
    _splayed_feet(mesh, .462, .213, .672, width=.050, tint=OAK)
    _pad(mesh, 0., .015, .658, .739, .565, .295, OAK, "timber", rounding=.46)
    box(mesh, (-.520, .594, -.245), (.535, .669, -.177), "timber", .013, WALNUT, longitudinal=0)
    box(mesh, (.176, .370, -.228), (.513, .681, .251), "timber", .017, OAK)
    for y, name in ((.393, "MotionVanityLower"), (.520, "MotionVanityUpper")):
        drawer = mesh.part(name, (.343, y, .250))
        box(drawer, (.193, y, .232), (.493, y + .114, .267), "timber", .012, WALNUT, longitudinal=0)
        _pull(drawer, .342, y + .061, .268, .083)
    for x in (-.171, .171):
        box(mesh, (x - .020, .713, -.206), (x + .020, 1.024, -.152), "timber", .009, WALNUT)
    center = (0., 1.185, -.159)
    edge = _ellipse(center, .276, .369, segments=26)
    _pipe(mesh, edge, .027, "metal", BRASS, "satin", 10)
    mesh.face(_ellipse((0., 1.185, -.150), .269, .362, segments=26)[:-1], (0., 0., 1.),
              "glaze", tint=(.95, 1., .98), material="satin")
    mesh.face(_ellipse((0., 1.185, -.178), .266, .361, segments=26)[:-1], (0., 0., -1.),
              "timber", tint=WALNUT)


def home_bar_counter(mesh):
    """小吧台看得到竖纹木裙、圆角石台和前侧黄铜踏杆。"""
    for x in (-.641, .641):
        box(mesh, (x - .052, .017, -.247), (x + .052, 1.008, .271), "timber", .024, WALNUT)
    for y in (.102, .525):
        box(mesh, (-.645, y, -.243), (.645, y + .048, .245), "timber", .013, OAK, longitudinal=0)
    box(mesh, (-.646, .149, .192), (.646, 1.018, .231), "timber", .015, WALNUT)
    for j in range(24):
        x = -.637 + j * .054
        box(mesh, (x, .178, .228), (x + .044, .999, .260), "timber", .009, OAK if j % 3 else WALNUT)
    box(mesh, (-.755, .986, -.360), (.755, 1.089, .359), "granite", .022, (1., .94, .80), longitudinal=0)
    _pipe(mesh, [(-.611, .174, .256), (-.611, .174, .386), (.611, .174, .386), (.611, .174, .256)],
          .021, "metal", BRASS, "satin", 10)


def bed_end_storage_bench(mesh):
    """床尾凳用封闭木箱承托整幅软面，前侧双搭扣和盖缝连成一体。"""
    _splayed_feet(mesh, .492, .175, .154, width=.064)
    box(mesh, (-.583, .128, -.235), (.583, .445, .237), "timber", .027, WALNUT, longitudinal=0)
    box(mesh, (-.574, .231, .223), (.574, .402, .258), "timber", .017, OAK, longitudinal=0)
    for x, name in ((-.386, "MotionBenchLeftLatch"), (.386, "MotionBenchRightLatch")):
        latch = mesh.part(name, (x, .426, .257))  # 只动前扣，保留有物件承载的整幅座面。
        box(latch, (x - .034, .252, .252), (x + .034, .427, .271), "weave", .005, ROSE)
        cylinder(latch, (x, .278, .269), (x, .278, .281), .013, "metal", BRASS, "satin", 10)
    box(mesh, (-.601, .443, -.246), (.601, .471, .250), "timber", .010, OAK, longitudinal=0)
    _pad(mesh, 0., .004, .459, .583, .586, .241, (.84, .74, .83), rounding=.43)
    _pipe(mesh, [(-.520, .525, .231), (-.402, .532, .243), (0., .536, .246),
                 (.402, .532, .243), (.520, .525, .231)], .005, "weave", (.80, .67, .79), sides=6)


def _faucet(mesh, x, y, z, reach=.16, tint=BRASS):
    """落座水龙头朝 +Z 折向浴盆，水嘴与底盘使用同一金属。"""
    cylinder(mesh, (x, y, z), (x, y + .028, z), .037, "metal", tint, "satin", 14)
    _pipe(mesh, [(x, y + .014, z), (x, y + .109, z), (x, y + .164, z + reach * .23),
                 (x, y + .172, z + reach * .66), (x, y + .142, z + reach),
                 (x, y + .106, z + reach)], .016, "metal", tint, "satin", 10)


def clawfoot_bathtub(mesh):
    """独立猫脚浴缸带卷口、高背和真正凹下去的陶盆。"""
    # 长轴沿 X，泡澡时靠背略高的一端位于左侧。
    rings = ((.162, .627, .280, -.029, 0.), (.228, .700, .314, -.015, 0.),
             (.515, .790, .365, -.022, 0.), (.602, .825, .383, -.018, 0.),
             (.642, .807, .367, -.023, 0.), (.635, .767, .331, -.018, 0.),
             (.566, .737, .297, -.019, 0.), (.254, .587, .247, -.021, 0.),
             (.228, .556, .236, -.025, 0.))
    _loft(mesh, rings, "porcelain", CREAM, sides=28, exponent=.79)
    # 盆沿一侧的加厚扶唇收住朝上的边缘。
    rim_curve = _ellipse((-.019, .606, 0.), .808, .371, plane="xz", segments=28)
    rim_curve = [(x, y + .031 * max(0., -x - .38) / .45, z) for x, y, z in rim_curve]
    _pipe(mesh, rim_curve, .025, "porcelain", (1., .98, .91), sides=9)
    for x in (-.553, .513):
        for sign in (-1, 1):
            z = sign * .218
            _pipe(mesh, [(x, .218, z), (x, .128, z + sign * .022),
                         (x, .082, z + sign * .066)], (.045, .040, .050), "metal", BRASS, "satin", 9)
            # 三瓣趾和弯腿连成自然猫爪轮廓。
            for toe in (-1, 0, 1):
                _ellipsoid(mesh, (x + toe * .028, .034, z + sign * (.075 if toe else .095)),
                           (.026, .034, .039), "metal", BRASS, sides=9, material="satin")
    _faucet(mesh, .385, .631, -.294, .212)
    for x in (.286, .484):
        tap = mesh.part("MotionBathTapLeft" if x < .4 else "MotionBathTapRight", (x, .619, -.303))
        cylinder(tap, (x, .619, -.303), (x, .671, -.303), .027, "metal", BRASS, "satin", 10)
    cylinder(mesh, (.581, .230, .009), (.581, .242, .009), .034, "metal", STEEL, "satin", 14)


def wooden_bath_barrel(mesh):
    """宽口浴桶的木箍、内壁、长凳和金属束带都有可见实体。"""
    sections = ((.034, .389, .375, 0., 0.), (.103, .433, .412, 0., 0.),
                (.41, .493, .468, 0., 0.), (.692, .469, .449, 0., 0.),
                (.732, .455, .438, 0., 0.), (.730, .417, .401, 0., 0.),
                (.688, .404, .384, 0., 0.), (.118, .348, .323, 0., 0.))
    _loft(mesh, sections, "timber", OAK, sides=28)
    for y, rx, rz in ((.146, .446, .430), (.372, .495, .473), (.650, .479, .459)):
        _pipe(mesh, _ellipse((0., y, 0.), rx, rz, plane="xz", segments=29),
              .024, "metal", (.67, .65, .57), "satin", 9)
        for sign in (-1, 1):
            cylinder(mesh, (sign * .055, y + .003, rz + .017), (sign * .055, y + .003, rz + .031),
                     .012, "metal", BRASS, "satin", 8)
    for i in range(20):
        angle = math.tau * i / 20
        c, s = math.cos(angle), math.sin(angle)
        _pipe(mesh, [(c * .392, .042, s * .377), (c * .445, .145, s * .424),
                     (c * .491, .413, s * .469), (c * .466, .694, s * .448)],
              .0045, "timber", WALNUT, sides=5)
    for x in (-.171, .171):
        box(mesh, (x - .034, .109, -.293), (x + .034, .315, -.180), "timber", .015, WALNUT)
    box(mesh, (-.286, .303, -.316), (.286, .354, -.129), "timber", .020, OAK, longitudinal=0)
    cylinder(mesh, (0., .116, .017), (0., .128, .017), .035, "metal", BRASS, "satin", 14)


def glass_shower(mesh):
    """薄透明片组成淋浴房，带独立底盘、移门缝和可见水件。"""
    _pad(mesh, 0., 0., 0., .081, .486, .482, (1., .95, .87), "porcelain", rounding=.43)
    box(mesh, (-.410, .078, -.409), (.410, .102, .411), "wall_tile", .009, CREAM)
    for x in (-.457, .457):
        for z in (-.450, .450):
            box(mesh, (x - .018, .062, z - .017), (x + .018, 1.999, z + .017), "metal", .007, STEEL, "satin")
        _glass(mesh, ((x, .106, -.432), (x, .106, .432), (x, 1.976, .432), (x, 1.976, -.432)),
               (math.copysign(1., x), 0., 0.), (.90, .95, .96))
        for y in (.095, 1.984):
            box(mesh, (x - .019, y - .016, -.466), (x + .019, y + .016, .466), "metal", .007,
                STEEL, "satin", longitudinal=2)
    for y in (.094, 1.983):
        for z in (-.448, .448):
            box(mesh, (-.463, y - .016, z - .017), (.463, y + .016, z + .017), "metal", .007,
                STEEL, "satin", longitudinal=0)
    box(mesh, (-.432, .098, -.454), (.435, 1.980, -.421), "wall_tile", .012, (.76, .89, .86))
    # 前方只占半幅，另一半保留真实入口和相同的门轨。
    slider = mesh.part("MotionShowerSlider", (-.195, 1.02, .451))
    _glass(slider, ((-.443, .105, .451), (.051, .105, .451), (.051, 1.967, .451), (-.443, 1.967, .451)))
    box(slider, (.042, .091, .431), (.073, 1.986, .471), "metal", .005, STEEL, "satin")
    _pull(slider, .010, 1.021, .464, .106, BRASS, vertical=True)
    _pipe(mesh, [(-.205, .952, -.402), (-.205, 1.697, -.402), (-.205, 1.82, -.350),
                 (-.205, 1.848, -.187), (-.205, 1.808, -.142)], .015, "metal", BRASS, "satin")
    cylinder(mesh, (-.205, 1.778, -.142), (-.205, 1.817, -.142), .101, "metal", STEEL, "satin", 22)
    cylinder(mesh, (-.206, .991, -.413), (-.206, .991, -.353), .060, "metal", STEEL, "satin", 16)
    cylinder(mesh, (.014, .100, .185), (.014, .110, .185), .052, "metal", STEEL, "satin", 14)


def whirlpool_bathtub(mesh):
    """按摩浴缸采用低矮矩形圆弧外裙、深盆、侧壁喷口和有色枕垫。"""
    outer = ((0., .714, .451, 0., 0.), (.089, .791, .488, 0., 0.),
             (.494, .842, .517, 0., 0.), (.598, .851, .525, 0., 0.),
             (.648, .826, .512, 0., 0.), (.646, .727, .404, -.033, .0),
             (.613, .689, .379, -.032, 0.), (.299, .599, .304, -.018, .0),
             (.266, .568, .287, -.018, .0))
    _loft(mesh, outer, "porcelain", (.84, .94, .94), sides=28, exponent=.43)
    box(mesh, (-.552, .127, .467), (.552, .448, .536), "timber", .025, WALNUT, longitudinal=0)
    for x in (-.46, -.35, -.24, -.13, -.02, .09, .20, .31, .42, .53):
        box(mesh, (x, .149, .528), (x + .018, .427, .542), "timber", .006, OAK)
    for x in (-.403, -.185, .067, .282):
        for sign in (-1, 1):
            z = sign * .342
            cylinder(mesh, (x, .453, z + sign * .016), (x, .465, z - sign * .007),
                     .027, "metal", STEEL, "satin", 10)
    controls = mesh.part("MotionTubControls", (.58, .640, -.270))
    for y, x in ((.647, .47), (.651, .58), (.646, .69)):
        cylinder(controls, (x, y - .009, -.270), (x, y + .016, -.270), .027, "metal", BRASS, "satin", 10)
    _pad(mesh, -.659, .031, .556, .666, .138, .237, SEA, rounding=.76)
    _faucet(mesh, .516, .637, -.427, .228, STEEL)


def washing_machine(mesh):
    """滚筒洗衣机用同心铰链门、玻璃鼓窗和面板旋钮辨识。"""
    for x in (-.260, .260):
        for z in (-.232, .232):
            cylinder(mesh, (x, 0., z), (x, .052, z), .037, "rubber", INK, sides=10)
    box(mesh, (-.314, .037, -.271), (.314, .846, .267), "porcelain", .031, (.84, .92, .91))
    box(mesh, (-.314, .736, .240), (.314, .853, .289), "metal", .015, STEEL, "satin", 0)
    box(mesh, (-.272, .761, .283), (-.087, .822, .305), "porcelain", .010, CREAM, longitudinal=0)
    box(mesh, (.026, .773, .283), (.228, .820, .310), "graphite", .008, INK, "satin")
    for x in (.052, .085, .117):
        box(mesh, (x, .787, .308), (x + .017, .808, .313), "glaze", .003, SEA, "satin")
    cylinder(mesh, (.265, .797, .286), (.265, .797, .337), .035, "metal", STEEL, "satin", 14)
    door = mesh.part("MotionWasherDoor", (-.226, .430, .288))
    lathe(door, (0., .430, .250), (0., .430, .375),
          ((0., .189), (.23, .238), (.73, .247), (1., .221)), "metal", STEEL, "satin", 26)
    cylinder(door, (0., .430, .371), (0., .430, .384), .193, "graphite", (.68, .82, .89), "satin", 26)
    cylinder(door, (0., .430, .379), (0., .430, .400), .164, "glaze", (.63, .77, .82), "glass", 26)
    _pull(door, .203, .433, .373, .054, STEEL, vertical=True)
    box(mesh, (-.253, .392, .267), (-.195, .472, .353), "metal", .013, INK, "satin")


def freestanding_towel_rack(mesh):
    """落地毛巾架保留踏底和双横杆，毛巾是有下垂折面的薄布。"""
    for x in (-.306, .306):
        _pipe(mesh, [(x, .033, -.215), (x, .033, .221)], .031, "metal", INK, "satin", 9)
        _pipe(mesh, [(x, .032, -.009), (x, .697, -.024), (x, 1.057, -.112)],
              .024, "metal", STEEL, "satin", 10)
    for y, z in ((.725, .087), (1.061, -.105)):
        _pipe(mesh, [(-.307, y, z - .111), (-.306, y, z), (.306, y, z), (.306, y, z - .111)],
              .022, "metal", BRASS, "satin", 10)
    for x, width, y, z, length, tint, name in ((-.230, .303, 1.08, -.104, .395, SAGE, "MotionTowelUpper"),
                                               (.068, .183, .745, .088, .288, CREAM, "MotionTowelLower")):
        towel = mesh.part(name, (x + width * .5, y - .020, z))
        profile = ((y - length * .72, z - .047), (y - .034, z - .025), (y + .009, z),
                   (y - .031, z + .026), (y - length, z + .060))
        for column in range(12):
            left, right = x + width * column / 12, x + width * (column + 1) / 12
            offsets = (.007 * math.sin(column * 1.88), .007 * math.sin((column + 1) * 1.88))
            for (y0, z0), (y1, z1) in zip(profile, profile[1:]):
                face = ((left, y0, z0 + offsets[0]), (right, y0, z0 + offsets[1]),
                        (right, y1, z1 + offsets[1]), (left, y1, z1 + offsets[0]))
                reverse = ((left, y0, z0 + offsets[0] - .003), (right, y0, z0 + offsets[1] - .003),
                           (right, y1, z1 + offsets[1] - .003), (left, y1, z1 + offsets[0] - .003))
                cloth = tint if column % 3 else mul(tint, .92)
                normal = unit(cross(sub(face[1], face[0]), sub(face[2], face[0])))
                towel.face(face, normal, "plaster", tint=cloth)
                towel.face(reverse, mul(normal, -1.), "plaster", tint=cloth)


def rubber_duck(mesh):
    """可上台面的橙喙小黄鸭，圆腹、尾翘和双眼都是实体。"""
    mesh = mesh.part("MotionRubberDuck", (0., 0., -.026))
    yellow = (1., .86, .30)
    _ellipsoid(mesh, (0., .079, -.026), (.106, .079, .147), "porcelain", yellow, sides=20)
    _ellipsoid(mesh, (0., .091, -.124), (.080, .056, .049), "porcelain", HONEY)
    _ellipsoid(mesh, (0., .165, .050), (.072, .075, .066), "porcelain", yellow, sides=18)
    _ellipsoid(mesh, (0., .153, .107), (.054, .027, .053), "porcelain", (1., .52, .22), sides=16)
    _ellipsoid(mesh, (0., .141, .122), (.052, .011, .045), "card", (1., .63, .28), sides=14)
    for sign in (-1, 1):
        _ellipsoid(mesh, (sign * .086, .082, -.043), (.027, .036, .083), "porcelain", (1., .84, .27), sides=14)
        _ellipsoid(mesh, (sign * .055, .190, .082), (.010, .014, .013), "graphite", (.46, .45, .40), sides=10)
        _ellipsoid(mesh, (sign * .058, .196, .089), (.0030, .004, .005), "porcelain", CREAM, sides=8)


def laundry_basket(mesh):
    """开口藤编脏衣篮有深色内衬、双耳和可见的织条起伏。"""
    _loft(mesh, ((0., .151, .132, 0., 0.), (.055, .168, .146, 0., 0.),
                 (.408, .219, .176, 0., 0.), (.445, .226, .184, 0., 0.),
                 (.441, .203, .166, 0., 0.), (.416, .192, .153, 0., 0.),
                 (.079, .141, .119, 0., 0.)), "card", OAK, exponent=.62, sides=20)
    for index in range(10):
        t = index / 9
        y = .066 + t * .355
        path = _ellipse((0., y, 0.), .173 + t * .053, .146 + t * .038, plane="xz", segments=24)
        _pipe(mesh, path, .008, "timber", OAK if index % 2 else HONEY, sides=6)
    for i in range(14):
        angle = i * math.tau / 14
        u, v = math.cos(angle), math.sin(angle)
        path = [(u * (.169 + j * .009), .043 + j * .061,
                 v * (.143 + j * .0064)) for j in range(7)]
        _pipe(mesh, path, .007, "timber", HONEY, sides=6)
    for sign in (-1, 1):
        x = sign * .213
        handle = mesh.part("MotionLaundryLeft" if sign < 0 else "MotionLaundryRight", (x, .380, 0.))
        _pipe(handle, [(x, .379, -.090), (sign * .257, .413, -.080), (sign * .270, .478, -.048),
                     (sign * .270, .481, .048), (sign * .251, .417, .081), (x, .384, .092)],
              .014, "timber", OAK)
    _loft(mesh, ((.083, .141, .120, 0., 0.), (.292, .174, .141, 0., 0.),
                 (.407, .196, .162, 0., 0.), (.422, .203, .169, 0., 0.)),
          "plaster", (.50, .62, .76), exponent=.69, sides=20, caps=False)


def retro_refrigerator(mesh):
    """圆角复古冰箱的独立冷冻门配横铬把手，底部有通风格。"""
    cold = (.61, .86, .82)
    for x in (-.252, .252):
        for z in (-.223, .238):
            cylinder(mesh, (x, 0., z), (x, .054, z), .033, "rubber", INK, sides=10)
    body = ((.039, .300, .272, 0., -.021), (.102, .332, .309, 0., -.021),
            (.178, .337, .313, 0., -.021), (1.446, .337, .313, 0., -.021),
            (1.562, .331, .305, 0., -.021), (1.635, .290, .270, 0., -.021))
    _loft(mesh, body, "porcelain", cold, exponent=.53)
    for low, high, name in ((.111, 1.046, "MotionFridgeDoor"), (1.064, 1.572, "MotionFreezerDoor")):
        door = mesh.part(name, (-.318, (low + high) * .5, .294))
        box(door, (-.326, low + .012, .247), (.326, high - .012, .320), "rubber", .026, INK)
        box(door, (-.327, low, .278), (.327, high, .383), "porcelain", .044, cold)
        _pull(door, -.092, high - .117, .381, .155, STEEL)
        if name == "MotionFreezerDoor":
            box(door, (.171, 1.441, .377), (.267, 1.482, .396), "metal", .009, BRASS, "satin")
    for x in (-.187, -.134, -.081, -.028, .025, .078, .131, .184):
        box(mesh, (x, .053, .293), (x + .018, .100, .308), "metal", .003, STEEL, "satin")


def espresso_machine(mesh):
    """台面咖啡机留出冲煮口，能看到滤柄、蒸汽杆和接水盘。"""
    for x in (-.154, .154):
        for z in (-.134, .129):
            cylinder(mesh, (x, 0., z), (x, .029, z), .026, "rubber", INK, sides=9)
    _pad(mesh, 0., .005, .018, .072, .194, .170, INK, "graphite", rounding=.51)
    box(mesh, (-.182, .058, -.162), (.182, .321, -.067), "metal", .025, STEEL, "satin")
    box(mesh, (-.182, .290, -.163), (.182, .393, .126), "porcelain", .036, ROSE, longitudinal=0)
    box(mesh, (-.177, .309, .107), (.177, .375, .156), "metal", .014, STEEL, "satin", 0)
    cylinder(mesh, (-.102, .340, .142), (-.102, .340, .171), .024, "graphite", INK, "satin", 12)
    for x in (-.014, .039, .103):
        cylinder(mesh, (x, .341, .152), (x, .341, .165), .014, "porcelain", SAGE, sides=10)
    cylinder(mesh, (-.029, .272, .051), (-.029, .313, .051), .061, "metal", STEEL, "satin", 20)
    filter_handle = mesh.part("MotionPortafilter", (-.029, .280, .051))
    _pipe(filter_handle, [(-.052, .279, .072), (-.094, .280, .110), (-.166, .286, .138)], .016,
          "graphite", INK, "satin")
    steam_wand = mesh.part("MotionSteamWand", (.116, .284, .054))
    _pipe(steam_wand, [(.116, .284, .054), (.166, .241, .082), (.166, .162, .089), (.152, .138, .114)],
          .010, "metal", STEEL, "satin")
    box(mesh, (-.147, .059, -.064), (.147, .076, .164), "metal", .005, STEEL, "satin")
    for i in range(9):
        x = -.128 + .032 * i
        box(mesh, (x, .073, -.056), (x + .009, .081, .143), "graphite", .003, INK, longitudinal=2)
    pottery_surface(mesh, -.033, .040, ((.077, .031, .031), (.141, .045, .045), (.143, .039, .039),
                                      (.129, .036, .035), (.084, .028, .029)), CREAM, sides=13)
    _pipe(mesh, _ellipse((.011, .116, .041), .027, .021, segments=12, start=-math.pi / 2, end=math.pi / 2),
          .007, "porcelain", CREAM)


def toaster(mesh):
    """浅珐琅烤面包机顶部留双狭槽，外露拨杆和圆旋钮。"""
    body = ((.012, .166, .096, 0., 0.), (.048, .198, .121, 0., 0.),
            (.153, .198, .121, 0., 0.), (.193, .183, .108, 0., 0.))
    _loft(mesh, body, "porcelain", (.73, .86, .69), exponent=.49, caps=False)
    box(mesh, (-.177, .009, -.105), (.177, .048, .105), "graphite", .012, INK)
    for x in (-.150, .150):
        for z in (-.076, .076):
            cylinder(mesh, (x, 0., z), (x, .023, z), .022, "rubber", INK, sides=8)
    # 中间三根铬条分开，槽内可看到深色凹面。
    for z0, z1 in ((-.106, -.068), (-.025, .025), (.068, .106)):
        box(mesh, (-.163, .183, z0), (.163, .201, z1), "metal", .009, STEEL, "satin", 0)
    for x in (-.166, .166):
        box(mesh, (x - .020, .178, -.094), (x + .020, .199, .096), "metal", .007, STEEL, "satin")
    box(mesh, (-.179, .147, -.102), (.179, .159, .102), "graphite", .009, INK)
    bread = [(-.092, .163), (.089, .163), (.092, .235), (.075, .258), (.033, .269),
             (-.046, .270), (-.084, .255), (-.098, .234)]
    toast = mesh.part("MotionToastSlice", (0., .193, -.044))
    extrude(toast, bread, -.053, -.035, "card", HONEY)
    core = [(x * .90, .171 + (y - .171) * .89) for x, y in bread]
    extrude(toast, core, -.054, -.033, "porcelain", HONEY)
    box(mesh, (.183, .066, -.022), (.202, .147, .022), "graphite", .005, INK)
    lever = mesh.part("MotionToasterLever", (.198, .145, 0.))
    box(lever, (.198, .132, -.020), (.239, .157, .027), "metal", .007, STEEL, "satin")
    cylinder(mesh, (.112, .097, .114), (.112, .097, .134), .027, "metal", BRASS, "satin", 13)


def bread_basket(mesh):
    """浅编织面包篮含长面包、两只圆餐包和一整圈双股提边。"""
    frame = ((.007, .135, .095, 0., 0.), (.045, .166, .118, 0., 0.),
             (.097, .218, .149, 0., 0.), (.115, .221, .153, 0., 0.),
             (.112, .197, .130, 0., 0.), (.061, .149, .096, 0., 0.), (.024, .123, .081, 0., 0.))
    _loft(mesh, frame, "card", HONEY, sides=22, exponent=.72)
    for y, rx, rz in ((.066, .193, .132), (.107, .220, .152), (.120, .216, .151)):
        _pipe(mesh, _ellipse((0., y, 0.), rx, rz, plane="xz", segments=27), .008, "timber", OAK, sides=7)
    for i in range(20):
        a = math.tau * i / 20
        u, v = math.cos(a), math.sin(a)
        _pipe(mesh, [(u * .140, .015, v * .099), (u * .179, .061, v * .125),
                     (u * .215, .106, v * .148)], .005, "timber", HONEY, sides=6)
    loaf = mesh.part("MotionBasketLoaf", (0., .069, -.038))
    _pad(loaf, 0., -.038, .069, .201, .162, .065, HONEY, "card", rounding=.85)
    for x, d in ((-.116, .069), (.092, .077)):
        _ellipsoid(mesh, (x, .115, .061), (d, .063, .065), "card", (1., .90, .57), sides=13)
    for x in (-.077, -.021, .035, .088):
        _pipe(loaf, [(x - .010, .198, -.070), (x + .002, .203, -.044), (x + .014, .196, -.023)],
              .004, "porcelain", HONEY, sides=6)


def wine_cabinet(mesh):
    """木酒柜以开放瓶架、倾斜格挡和六瓶真正的细颈瓶构成。"""
    _splayed_feet(mesh, .307, .157, .108, width=.065)
    for x in (-.357, .357):
        box(mesh, (x - .028, .085, -.218), (x + .028, 1.139, .214), "timber", .015, OAK)
    box(mesh, (-.368, .102, -.226), (.368, 1.108, -.193), "timber", .009, WALNUT)
    for y in (.095, .354, .609, .867, 1.086):
        box(mesh, (-.388, y, -.223), (.388, y + .048, .229), "timber", .013, OAK, longitudinal=0)
    for x in (-.209, .0, .209):
        for y in (.452, .706):
            tint = (.67, .83, .49) if (x == .0) else (.58, .76, .57)
            z = -.163
            _turned(mesh, (x, y, z), (x, y, .204), ((0., .053), (.09, .063), (.61, .060), (.72, .038),
                    (.80, .022), (.94, .022), (.98, .028), (1., .026)), "glaze", tint, "satin", sides=13)
            cylinder(mesh, (x, y, -.067), (x, y, -.018), .064, "porcelain", ROSE if x < 0 else HONEY, sides=14)
            cylinder(mesh, (x, y, .197), (x, y, .211), .023, "card", HONEY, sides=11)
            # 每瓶颈两边各有一道斜挡，避免在小图中只见横向箱格。
            for sign in (-1, 1):
                beam(mesh, (x + sign * .096, y - .091, .201), (x + sign * .057, y - .038, .219),
                     .030, .032, "timber", WALNUT, .008)
    for x in (-.168, .168):
        door = mesh.part("MotionWineLeft" if x < 0. else "MotionWineRight",
                         (x + math.copysign(.141, x), .247, .207))
        box(door, (x - .147, .153, .198), (x + .147, .340, .241), "timber", .014, WALNUT)
        _pull(door, x, .263, .244, .065)


def microwave_oven(mesh):
    """台面微波炉的彩边玻璃门、窄拉手和独立操作区明显分开。"""
    for x in (-.192, .192):
        for z in (-.125, .108):
            cylinder(mesh, (x, 0., z), (x, .026, z), .023, "rubber", INK, sides=9)
    box(mesh, (-.246, .022, -.166), (.246, .304, .154), "porcelain", .025, CREAM)
    door = mesh.part("MotionMicrowaveDoor", (-.228, .160, .155))
    box(door, (-.237, .043, .147), (.104, .283, .179), "metal", .012, STEEL, "satin")
    box(door, (-.212, .069, .170), (.080, .259, .185), "graphite", .010, (.53, .60, .66), "satin")
    _glass(door, ((-.204, .076, .187), (.071, .076, .187), (.071, .253, .187), (-.204, .253, .187)),
           tint=(.67, .86, .92))
    _pull(door, .090, .162, .181, .068, STEEL, vertical=True)
    box(mesh, (.125, .046, .146), (.229, .283, .176), "metal", .012, STEEL, "satin")
    box(mesh, (.139, .220, .175), (.218, .263, .182), "graphite", .004, INK)
    for x in (.155, .180, .202):
        box(mesh, (x, .231, .180), (x + .007, .247, .184), "glaze", .003, SEA)
    for y in (.122, .153, .184):
        for x in (.156, .184, .212):
            cylinder(mesh, (x, y, .176), (x, y, .185), .009, "porcelain", CREAM, sides=8)
    cylinder(mesh, (.183, .080, .175), (.183, .080, .195), .022, "metal", STEEL, "satin", 13)


def ice_cream_machine(mesh):
    """家用冰淇淋机有圆顶、前悬拨杆和留空的接杯工作区。"""
    mint = (.66, .89, .80)
    _pad(mesh, 0., .013, 0., .064, .173, .159, mint, "porcelain", rounding=.58)
    _loft(mesh, ((.041, .115, .129, 0., -.031), (.069, .165, .134, 0., -.022),
                 (.281, .165, .134, 0., -.022), (.365, .161, .133, 0., -.020),
                 (.403, .131, .112, 0., -.018)), "porcelain", mint, exponent=.56)
    _pad(mesh, 0., .062, .249, .393, .146, .089, CREAM, "porcelain", rounding=.55)
    box(mesh, (-.135, .062, .051), (.135, .242, .116), "metal", .016, STEEL, "satin")
    box(mesh, (-.107, .079, .112), (.107, .234, .119), "graphite", .008, INK)
    cylinder(mesh, (0., .191, .140), (0., .264, .140), .033, "metal", BRASS, "satin", 16)
    lever = mesh.part("MotionIceCreamLever", (.083, .288, .133))
    _pipe(lever, [(.083, .288, .133), (.113, .313, .153), (.118, .359, .172)], .012, "metal", STEEL, "satin")
    _ellipsoid(lever, (.118, .361, .173), (.025, .035, .011), "porcelain", ROSE, sides=12)
    box(mesh, (-.104, .053, .076), (.103, .072, .174), "metal", .014, STEEL, "satin")
    for x in (-.081, -.041, .0, .041, .081):
        box(mesh, (x - .006, .070, .085), (x + .006, .076, .157), "graphite", .003, INK)
    pottery_surface(mesh, 0., .131, ((.072, .022, .022), (.106, .044, .041), (.117, .043, .041),
                                   (.115, .037, .034), (.076, .021, .020)), ROSE, sides=14)
    lathe(mesh, (0., .109, .131), (0., .185, .131),
          ((0., .036), (.16, .037), (.30, .032), (.48, .030), (.60, .023), (.77, .016), (1., .005)),
          "porcelain", CREAM, sides=13)


def hanging_cookware_rack(mesh):
    """墙挂厨具架上的三类用具各有空隙，从正面可辨锅铲、汤勺和打蛋器。"""
    box(mesh, (-.449, .404, -.072), (.449, .503, -.006), "timber", .016, OAK, longitudinal=0)
    for x in (-.389, .389):
        _pipe(mesh, [(x, .445, -.015), (x, .438, .042), (x, .426, .083)], .016, "metal", STEEL, "satin")
        cylinder(mesh, (x, .460, -.005), (x, .460, .005), .012, "metal", BRASS, "satin", 9)
    _pipe(mesh, [(-.415, .429, .087), (.415, .429, .087)], .016, "metal", BRASS, "satin", 10)
    for x in (-.246, -.008, .237):
        _pipe(mesh, [(x, .418, .083), (x, .444, .101), (x, .422, .126),
                     (x, .385, .119), (x, .368, .096)], .008, "metal", STEEL, "satin", 7)
    spatula = mesh.part("MotionSpatula", (-.246, .368, .096))
    box(spatula, (-.269, .174, .079), (-.224, .367, .103), "timber", .010, OAK)
    for x in (-.299, -.263, -.227, -.193):
        box(spatula, (x - .008, .047, .063), (x + .008, .188, .092), "metal", .005, STEEL, "satin")
    for y in (.057, .179):
        box(spatula, (-.308, y - .010, .063), (-.181, y + .010, .093), "metal", .006, STEEL, "satin", 0)
    ladle = mesh.part("MotionLadle", (-.008, .368, .096))
    _pipe(ladle, [(-.008, .370, .096), (-.008, .276, .099), (-.012, .195, .108), (-.016, .128, .114)],
          .013, "metal", STEEL, "satin")
    _ellipsoid(ladle, (-.015, .102, .116), (.055, .064, .021), "metal", STEEL, sides=15, material="satin")
    _pipe(ladle, _ellipse((-.015, .102, .131), .053, .060, segments=17), .007, "metal", BRASS, "satin")
    whisk = mesh.part("MotionWhisk", (.237, .368, .096))
    box(whisk, (.221, .222, .075), (.254, .374, .103), "timber", .009, OAK)
    for direction in (-1, 0, 1):
        span = .045 - abs(direction) * .012
        path = _ellipse((.238, .129, .093), span, .100, segments=15)
        _pipe(whisk, [(x, y, z + direction * (y - .229) * .24) for x, y, z in path],
              .0045, "metal", STEEL, "satin", 6)


def copper_kettle(mesh):
    """铜壶使用压鼓腹、向上收细的壶嘴、口沿和木握把。"""
    copper = (1., .66, .39)
    edge = (1., .79, .51)
    body = ((0., .107, .105, -.039, 0.), (.020, .129, .123, -.037, 0.),
            (.076, .153, .144, -.038, 0.), (.149, .150, .146, -.040, 0.),
            (.205, .109, .109, -.039, 0.), (.227, .085, .087, -.039, 0.))
    _loft(mesh, body, "metal", copper, sides=25, material="satin")
    for y, rx, rz in ((.023, .133, .128), (.221, .090, .093)):
        _pipe(mesh, _ellipse((-.039, y, 0.), rx, rz, plane="xz", segments=25),
              .009, "metal", edge, "satin", 8)
    lid = mesh.part("MotionKettleLid", (-.039, .222, 0.))
    lathe(lid, (-.039, .217, 0.), (-.039, .270, 0.),
          ((0., .082), (.23, .094), (.50, .081), (.81, .049), (1., .024)), "metal", copper, "satin", 20)
    cylinder(lid, (-.039, .266, 0.), (-.039, .300, 0.), .022, "timber", WALNUT, sides=13)
    _pipe(mesh, [(.073, .105, 0.), (.131, .124, 0.), (.170, .159, 0.),
                 (.192, .222, 0.), (.223, .268, 0.), (.253, .277, 0.)],
          (.059, .052, .044, .034, .027, .024), "metal", copper, "satin", 12)
    cylinder(mesh, (.247, .275, 0.), (.258, .279, 0.), .017, "graphite", INK, "satin", 14)
    handle = [(-.172, .144, -.035), (-.208, .230, -.043), (-.200, .299, -.045),
              (-.153, .345, -.042), (-.077, .358, -.036), (-.015, .343, -.030), (.034, .277, -.022)]
    _pipe(mesh, handle, .014, "metal", edge, "satin", 10)
    _pipe(mesh, handle[2:6], .024, "timber", WALNUT, sides=10)


# 目录身份与独立建模函数一一对应。
BUILDERS = {
    "floor_lounger": floor_lounger,
    "hanging_egg_chair": hanging_egg_chair,
    "rocking_chair": rocking_chair,
    "bean_bag_chair": bean_bag_chair,
    "leather_swivel_chair": leather_swivel_chair,
    "tatami_seat": tatami_seat,
    "gaming_chair": gaming_chair,
    "window_bench": window_bench,
    "plush_floor_cushion": plush_floor_cushion,
    "solid_wood_bookcase": solid_wood_bookcase,
    "glass_display_cabinet": glass_display_cabinet,
    "record_cabinet": record_cabinet,
    "antique_cupboard": antique_cupboard,
    "steel_locker": steel_locker,
    "floating_shelf": floating_shelf,
    "vanity_desk": vanity_desk,
    "home_bar_counter": home_bar_counter,
    "bed_end_storage_bench": bed_end_storage_bench,
    "clawfoot_bathtub": clawfoot_bathtub,
    "wooden_bath_barrel": wooden_bath_barrel,
    "glass_shower": glass_shower,
    "whirlpool_bathtub": whirlpool_bathtub,
    "washing_machine": washing_machine,
    "freestanding_towel_rack": freestanding_towel_rack,
    "rubber_duck": rubber_duck,
    "laundry_basket": laundry_basket,
    "retro_refrigerator": retro_refrigerator,
    "espresso_machine": espresso_machine,
    "toaster": toaster,
    "bread_basket": bread_basket,
    "wine_cabinet": wine_cabinet,
    "microwave_oven": microwave_oven,
    "ice_cream_machine": ice_cream_machine,
    "hanging_cookware_rack": hanging_cookware_rack,
    "copper_kettle": copper_kettle,
}

# 按稳定导出顺序提供目录名称、摆放方式和围绕实际铰点的动画。
ITEMS = {
    "floor_lounger": {"name": "懒人沙发", "motion": [("MotionLoungeSeat", "sy", -.16, .48, "press")]},
    "hanging_egg_chair": {"name": "吊篮椅", "motion": [("MotionEggBasket", "rx", -6.0, 1.72, "swing")]},
    "rocking_chair": {"name": "摇椅", "motion": [("MotionRockingFrame", "rx", 5.0, 1.58, "swing")]},
    "bean_bag_chair": {"name": "豆袋椅", "motion": [("MotionBeanBag", "sy", -.085, .61, "press")]},
    "leather_swivel_chair": {"name": "皮质转椅", "motion": [("MotionLeatherSeat", "ry", 12., 1.05, "swing"),
                                                     ("MotionLeatherSeat", "y", -.013, .46, "press")]},
    "tatami_seat": {"name": "榻榻米", "motion": [("MotionTatamiCenter", "sy", -.12, .43, "press")]},
    "gaming_chair": {"name": "电竞椅", "motion": [("MotionGamingSeat", "ry", -15., .91, "swing"),
                                              ("MotionGamingSeat", "y", -.016, .39, "press")]},
    "window_bench": {"name": "窗边长椅", "top_height": .532, "top": (-.24, -.15, .48, .31),
                     "motion": [("MotionWindowLeftPillow", "rx", -7., .72, "swing"),
                                ("MotionWindowRightPillow", "rx", -5., .78, "swing")]},
    "plush_floor_cushion": {"name": "毛绒坐垫", "motion": [("MotionPlushPad", "sy", -.19, .52, "press")]},
    "solid_wood_bookcase": {"name": "实木书架", "motion": [("MotionBookSpine", "z", .038, .69, "open")]},
    "glass_display_cabinet": {"name": "玻璃展示柜", "motion": [("MotionDisplayLeft", "ry", -6.5, .76, "open"),
                                                             ("MotionDisplayRight", "ry", 6.5, .79, "open", .072)]},
    "record_cabinet": {"name": "唱片柜", "motion": [("MotionVinyl", "ry", 360., 1.72, "spin")]},
    "antique_cupboard": {"name": "古董橱柜", "motion": [("MotionCupboardLeft", "ry", -6., .91, "open"),
                                                       ("MotionCupboardRight", "ry", 6., .98, "open")]},
    "steel_locker": {"name": "铁皮储物柜", "motion": [("MotionLockerLeft", "ry", -6., .55, "open"),
                                                    ("MotionLockerRight", "ry", 5., .66, "open")]},
    "floating_shelf": {"name": "悬浮置物架", "mount": "wall"},
    "vanity_desk": {"name": "梳妆台", "top_height": .737, "top": (-.392, -.115, .784, .320),
                    "motion": [("MotionVanityUpper", "z", .037, .66, "open"),
                               ("MotionVanityLower", "z", .024, .68, "open", .070)]},
    "home_bar_counter": {"name": "吧台", "top_height": 1.072, "top": (-.70, -.31, 1.40, .62)},
    "bed_end_storage_bench": {"name": "床尾储物凳", "top_height": .586, "top": (-.405, -.173, .81, .317),
                              "motion": [("MotionBenchLeftLatch", "rx", -8., .62, "swing"),
                                         ("MotionBenchRightLatch", "rx", -6., .75, "swing")]},
    "clawfoot_bathtub": {"name": "猫脚浴缸", "motion": [("MotionBathTapLeft", "y", -.015, .43, "press"),
                                                        ("MotionBathTapRight", "y", -.010, .51, "press")]},
    "wooden_bath_barrel": {"name": "圆形木质浴桶"},
    "glass_shower": {"name": "玻璃淋浴间", "motion": [("MotionShowerSlider", "x", .094, .76, "open")]},
    "whirlpool_bathtub": {"name": "按摩浴缸", "motion": [("MotionTubControls", "y", -.011, .45, "press")]},
    "washing_machine": {"name": "洗衣机", "top_height": .846, "top": (-.265, -.298, .530, .425),
                        "motion": [("MotionWasherDoor", "ry", -5., .79, "open")]},
    "freestanding_towel_rack": {"name": "毛巾架", "motion": [("MotionTowelUpper", "rx", -7., 1.11, "swing"),
                                                           ("MotionTowelLower", "rx", 8., .97, "swing")]},
    "rubber_duck": {"name": "小黄鸭", "tabletop": True, "motion": [("MotionRubberDuck", "sy", -.16, .43, "press")]},
    "laundry_basket": {"name": "脏衣篮", "motion": [("MotionLaundryLeft", "rz", -8., .73, "swing"),
                                                  ("MotionLaundryRight", "rz", 8., .82, "swing")]},
    "retro_refrigerator": {"name": "复古冰箱", "motion": [("MotionFreezerDoor", "ry", -4., .72, "open"),
                                                        ("MotionFridgeDoor", "ry", -4.5, .80, "open", .105)]},
    "espresso_machine": {"name": "咖啡机", "tabletop": True,
                         "motion": [("MotionPortafilter", "ry", -13., .67, "open"),
                                    ("MotionSteamWand", "rx", -10., .71, "open", .124)]},
    "toaster": {"name": "吐司机", "tabletop": True,
                "motion": [("MotionToastSlice", "y", .067, .42, "press", .097),
                           ("MotionToasterLever", "y", -.044, .32, "press")]},
    "bread_basket": {"name": "面包篮", "tabletop": True, "motion": [("MotionBasketLoaf", "sy", -.13, .46, "press")]},
    "wine_cabinet": {"name": "酒柜", "motion": [("MotionWineLeft", "ry", -7., .74, "open"),
                                             ("MotionWineRight", "ry", 7., .83, "open")]},
    "microwave_oven": {"name": "微波炉", "tabletop": True,
                       "motion": [("MotionMicrowaveDoor", "ry", -6.5, .71, "open")]},
    "ice_cream_machine": {"name": "冰淇淋机", "tabletop": True,
                          "motion": [("MotionIceCreamLever", "rx", 18., .65, "open")]},
    "hanging_cookware_rack": {"name": "挂式厨具架", "mount": "wall",
                              "motion": [("MotionSpatula", "rz", 6., 1.02, "swing"),
                                         ("MotionLadle", "rz", -7., 1.18, "swing"),
                                         ("MotionWhisk", "rz", 5., .91, "swing")]},
    "copper_kettle": {"name": "铜制水壶", "tabletop": True,
                      "motion": [("MotionKettleLid", "y", .023, .61, "open")]},
}
