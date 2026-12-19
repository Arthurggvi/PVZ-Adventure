"""可独立落地的室内隔断、屏风和壁炉，尺寸和五金均沿海滨小屋的米制比例。"""

from math import atan2, cos, pi, sin, tau

from starter_geometry import beam, box, cylinder, extrude, lathe
from starter_gltf import Mesh, Scene, add, cross, mul, sub, unit


# 只调图集的顶点颜色，玻璃、石灰石、木纹及五金继续共用正式材质。
CREAM = (.94, .90, .79)
STONE = (.98, .91, .80)
MORTAR = (.67, .57, .45)
BRASS = (1., .74, .38)
RUBBER = (.41, .48, .49)
DARK = (.42, .45, .46)
JADE = (.49, .76, .66)
WALNUT = (.75, .52, .34)
HONEY = (.98, .76, .51)
IRON = (.53, .54, .55)


def _piece(mesh, center, size, finish, tint, bevel=.008, material="matte", grain=1):
    """以中心和三轴米制尺寸放置单件实体。"""
    half = mul(size, .5)  # 三轴半径用于进入共用倒角盒。
    box(mesh, sub(center, half), add(center, half), finish, bevel, tint, material, longitudinal=grain)


def _pane(mesh, x0, x1, y0, y1, finish, tint):
    """在卡槽中装入一张双面玻璃，边缘厚度由有实体的橡胶和压条表现。"""
    mesh.face(((x0, y0, 0.), (x1, y0, 0.), (x1, y1, 0.), (x0, y1, 0.)),
              (0., 0., 1.), finish, ((.08, .92), (.92, .92), (.92, .08), (.08, .08)),
              tint, "glass")


def glass_partition(mesh):
    """三开间奶油漆玻璃隔断。两座落地鞍脚夹住下横梁。"""
    opening = .422  # 单开玻璃扇的净跨度。
    lower, crossbar, upper = .203, .536, 1.738  # 下槛、磨砂腰袢和上框的轴线。
    for x in (-.450, .450):  # 每座矮鞍脚横跨隔断前后，橡胶底板保护地坪。
        _piece(mesh, (x, .018, 0.), (.176, .036, .446), "rubber", RUBBER, .015)
        _piece(mesh, (x, .045, 0.), (.156, .039, .413), "metal", BRASS, .015, "satin", 2)
        _piece(mesh, (x, .081, 0.), (.111, .074, .166), "porcelain", CREAM, .014)
        for z in (-.144, .144):
            cylinder(mesh, (x, .062, z), (x, .068, z), .011,
                     "metal", IRON, "satin", 12)
    for x in (-.669, -.217, .217, .669):  # 四根铰接立挺各有防滑压条和装饰铜脚。
        _piece(mesh, (x, .965, 0.), (.045, 1.598, .070), "porcelain", CREAM, .012)
        _piece(mesh, (x, .237, 0.), (.059, .133, .082), "metal", BRASS, .009, "satin")
        for z in (-.038, .038):
            _piece(mesh, (x, 1.016, z), (.015, 1.378, .008), "metal", BRASS, .002, "satin")
    for y, width, height, depth in ((lower, 1.435, .059, .080), (crossbar, 1.379, .042, .061),
                                    (upper, 1.433, .060, .088)):  # 实厚上下轨与磨砂分带。
        _piece(mesh, (0., y, 0.), (width, height, depth), "porcelain", CREAM, .010, grain=0)
        for z in (-depth * .46, depth * .46):
            _piece(mesh, (0., y, z), (width * .965, .012, .009), "metal", BRASS, .002, "satin", 0)
    for center in (-.443, 0., .443):  # 三扇等间距，上清下磨砂。
        x0, x1 = center - opening * .5, center + opening * .5
        _pane(mesh, x0, x1, lower + .028, crossbar - .015, "glaze", (.80, .91, .86))
        _pane(mesh, x0, x1, crossbar + .014, upper - .029, "porcelain", (.84, .97, 1.))
        for x in (x0 + .005, x1 - .005):  # 缝边真实包住玻璃面。
            _piece(mesh, (x, (lower + upper) * .5, 0.), (.012, upper - lower - .022, .031),
                   "rubber", RUBBER, .003)
        for y in (lower + .023, crossbar - .015, crossbar + .015, upper - .025):
            _piece(mesh, (center, y, 0.), (opening, .012, .029), "rubber", RUBBER, .003)
        for y in (.565, .599):  # 腰线高出的两道淡色磨砂标保留原画空间。
            mesh.face(((x0 + .007, y, .001), (x1 - .007, y, .001), (x1 - .007, y + .005, .001),
                       (x0 + .007, y + .005, .001)), (0., 0., 1.), "porcelain",
                      tint=(.93, .99, .96), material="glass")
    for x in (-.711, .711):  # 边框圆盖使外廓摆进通道时没有尖角。
        _piece(mesh, (x, upper, 0.), (.035, .064, .093), "metal", BRASS, .014, "satin")
    # 两枚鞍脚之间的腹撑将下轨与底座连在一起。
    for x in (-.450, .450):
        _piece(mesh, (x, .137, 0.), (.072, .113, .071), "porcelain", JADE, .009)


def _insert_leaf(mesh, leaf, x, z, angle):
    """把一扇独立屏叶沿其合页坐标旋入折叠姿态。"""
    cos_yaw, sin_yaw = cos(angle), sin(angle)  # Y 轴不变，局部 +Z 随折页转向。
    for slot, (points, indices) in leaf.surfaces.items():
        vertices, triangles = mesh.surfaces.setdefault(slot, ([], []))
        offset = len(vertices)
        vertices.extend((x + px * cos_yaw + pz * sin_yaw, y, z - px * sin_yaw + pz * cos_yaw,
                         nx * cos_yaw + nz * sin_yaw, ny, -nx * sin_yaw + nz * cos_yaw, *attributes)
                        for px, y, pz, nx, ny, nz, *attributes in points)
        triangles.extend(offset + index for index in indices)


def _screen_leaf(wood, width, crown):
    """用两根独立立柱、扇顶渐弧横梁、下护板和倾斜木百叶制作一扇屏。"""
    leaf = Mesh()  # 先在各扇自己的平面内建模，后续围绕真实合页翻折。
    for x in (.026, width - .026):
        _piece(leaf, (x, .794, 0.), (.044, 1.547, .057), "timber", wood, .011)
        _piece(leaf, (x, .024, 0.), (.052, .048, .071), "rubber", RUBBER, .012)
        _piece(leaf, (x, .064, 0.), (.048, .037, .065), "metal", BRASS, .005, "satin")
    for y in (.119, .674, .741, 1.484):
        _piece(leaf, (width * .5, y, 0.), (width - .068, .042, .059), "timber", WALNUT, .008, grain=0)
    _piece(leaf, (width * .5, .395, 0.), (width - .087, .514, .034), "timber", wood, .014)
    for front in (-1., 1.):  # 两面的护板各向外隆起，避免从背后只看到空盒。
        z = front * .018
        _piece(leaf, (width * .5, .395, z), (width - .152, .439, .027), "timber", HONEY, .010)
        _piece(leaf, (width * .5, .398, front * .031), (width - .193, .381, .018), "timber", wood, .006)
        for x in (.103, width - .103):
            _piece(leaf, (x, .392, front * .041), (.007, .304, .005), "metal", BRASS, .0015, "satin")
    # 叶片绕横轴微微倾斜，与上下木百叶留有真实通缝。
    rail_axis = (0., sin(.39), cos(.39))
    for index in range(13):
        y = .775 + index * .0525
        beam(leaf, (.042, y, 0.), (width - .042, y, 0.), .030, .050, "timber",
             HONEY if index % 4 else wood, .004, axis=rail_axis)
    arc = [(.025 + (width - .050) * index / 8., 1.539 + crown * sin(pi * index / 8.), 0.)
           for index in range(9)]  # 八段细弧格开每片屏风的顶部。
    for a, b in zip(arc, arc[1:]):
        beam(leaf, a, b, .038, .058, "timber", WALNUT, .005)
    for index in range(1, 8):  # 木扇顶上的窄竖缝延伸到拱冠下沿。
        x, y, z = arc[index]
        beam(leaf, (x, 1.48, z), (x, y, z), .014, .037, "timber", wood, .003)
    return leaf


def wooden_screen(mesh):
    """三扇胡桃木屏风呈浅折线布置，露出完整合页、簧销和脚套。"""
    width = .475  # 扇宽相同，中央轮廓稍高。
    x, z = -.665, -.011  # 其余合页从第一扇左下沿累计取得。
    joints = []
    for index, (angle, wood, crown) in enumerate(((-.408, WALNUT, .098), (.563, HONEY, .133),
                                                (-.361, WALNUT, .098))):
        next_x, next_z = x + width * cos(angle), z - width * sin(angle)
        if index == 0:
            left_leaf = mesh.part("MotionScreenLeft", (next_x, 0., next_z + .036))
            target = left_leaf
        elif index == 2:
            right_leaf = mesh.part("MotionScreenRight", (x, 0., z - .036))
            target = right_leaf
        else:
            target = mesh
        _insert_leaf(target, _screen_leaf(wood, width, crown), x, z, angle)
        x, z = next_x, next_z
        if index < 2:
            joints.append((x, z, 1. if index == 0 else -1.))
    for joint, (x, joint_z, side) in enumerate(joints):
        z = joint_z + side * .032
        outer_leaf = left_leaf if joint == 0 else right_leaf
        for y in (.279, .877, 1.391):
            for dx in (-.026, .026):
                # 外侧铜片和螺钉跟随屏叶，另一半和铜轴固定在中扇。
                target = outer_leaf if dx * side < 0. else mesh
                _piece(target, (x + dx, y, z), (.052, .061, .011), "metal", BRASS, .005, "satin")
                for dy in (-.018, .018):
                    cylinder(target, (x + dx, y + dy, z), (x + dx, y + dy, z + side * .009),
                             .0046, "metal", IRON, "satin", 8)
            cylinder(mesh, (x, y - .033, z + side * .004), (x, y + .033, z + side * .004),
                     .012, "metal", BRASS, "satin", 14)
            for dy in (-.037, .037):
                cylinder(mesh, (x, y + dy - .004, z + side * .004), (x, y + dy + .004, z + side * .004),
                         .014, "metal", BRASS, "satin", 12)


def _arched_surround(mesh, center_y, inside, outside, rear, front):
    """沿半圆砌九枚独立拱券石，保留贯穿前后的实际洞口。"""
    steps = 9  # 中轴处一块略亮的兜尖石，其余以小缝隔开。
    for stone in range(steps):
        a = stone * pi / steps + .006
        b = (stone + 1) * pi / steps - .006
        outline = [(rad * cos(angle), center_y + rad * sin(angle))
                   for rad, angle in ((inside, a), (outside, a), (outside, b), (inside, b))]
        tint = STONE if stone % 3 else (.93, .83, .70)
        extrude(mesh, outline, rear, front + (.013 if stone == 4 else 0.), "limestone", tint)


def _fire_log(mesh, start, end, radius):
    """带不规则粗树皮、两端木芯和较暗外缘的未点燃劈柴。"""
    delta = sub(end, start)  # 铜格栅上的木柴各沿不同方位叠放。
    lathe(mesh, start, end, ((0., radius * .88), (.15, radius), (.48, radius * .92),
                             (.79, radius * 1.09), (1., radius * .78)),
          "timber", (.47, .31, .21), sides=10)
    for point, scalar in ((start, -.006), (end, .006)):
        outward = add(point, mul(delta, scalar / .38))
        cylinder(mesh, point, outward, radius * .71, "timber", HONEY, sides=12)
        cylinder(mesh, outward, add(outward, mul(delta, scalar / .42)), radius * .32,
                 "timber", WALNUT, sides=10)


def fireplace(mesh):
    """浅色石砌独立壁炉，开放的砖内膛包含铁格栅与冷木柴。"""
    _piece(mesh, (0., .050, .044), (1.375, .100, .744), "limestone", STONE, .032, grain=0)
    _piece(mesh, (0., .109, .097), (1.136, .036, .630), "limestone", (.90, .80, .67), .014, grain=0)
    _piece(mesh, (0., .584, -.257), (1.067, .968, .117), "limestone", MORTAR, .018)
    _piece(mesh, (0., 1.020, -.067), (1.160, .184, .387), "limestone", (.91, .82, .70), .019)
    for side in (-1., 1.):  # 两个承重外柱和后部砖井形成可见的内侧深度。
        x = side * .460
        _piece(mesh, (x, .529, -.018), (.279, .883, .473), "limestone", STONE, .019)
        _piece(mesh, (x, .150, .206), (.317, .077, .112), "limestone", CREAM, .012, grain=0)
        for row in range(6):
            y = .215 + row * .108
            _piece(mesh, (x, y, .230), (.255, .102, .042), "limestone",
                   STONE if row % 2 else (.94, .84, .73), .007, grain=0)
            inner_x = side * .324
            for depth in (-.150, -.007, .133):  # 短边炉砖不跨越前方敞口。
                _piece(mesh, (inner_x, y - .001, depth), (.019, .092, .132), "timber",
                       (.61, .36, .25), .004, grain=2)
    _arched_surround(mesh, .598, .327, .457, -.220, .252)
    # 背墙铺交错耐火砖，颜色向内膛上半部轻微炭化。
    for y_index in range(8):
        y = .171 + y_index * .091
        for x_index in range(6):
            x = (x_index - 2.5) * .103 + (.043 if y_index % 2 else 0.)
            shade = (.64 - y_index * .027, .40 - y_index * .018, .28 - y_index * .012)
            _piece(mesh, (x, y, -.194), (.098, .083, .025), "timber", shade, .003, grain=0)
    _piece(mesh, (0., .126, .004), (.644, .031, .422), "graphite", DARK, .007)
    _piece(mesh, (0., 1.079, .064), (1.243, .065, .577), "limestone", CREAM, .011, grain=0)
    _piece(mesh, (0., 1.135, .063), (1.363, .086, .627), "timber", WALNUT, .023, "satin", 0)
    _piece(mesh, (0., 1.176, .063), (1.287, .020, .566), "timber", HONEY, .009, "satin", 0)
    for x in (-.221, .221):  # 生铁炉架与下方的炉脚。
        for z in (-.104, .096):
            _piece(mesh, (x, .171, z), (.043, .063, .038), "metal", IRON, .009, "satin")
        _piece(mesh, (x, .196, -.003), (.028, .027, .272), "metal", IRON, .006, "satin")
    for z in (-.121, .121):
        _piece(mesh, (0., .199, z), (.473, .030, .026), "metal", IRON, .006, "satin", 0)
    for x in (-.175, -.117, -.060, 0., .060, .117, .175):  # 炉栅有连续的可见通缝。
        cylinder(mesh, (x, .207, -.126), (x, .207, .130), .007, "metal", IRON, "satin", 8)
    _fire_log(mesh, (-.188, .243, -.071), (.198, .229, .074), .048)
    _fire_log(mesh, (-.201, .224, .076), (.166, .252, -.097), .048)
    top_log = mesh.part("MotionHearthLog", (.0015, .2765, -.0015))
    _fire_log(top_log, (-.123, .272, -.096), (.126, .281, .093), .035)
    for x in (-.437, .437):  # 黄铜撑片固定在壁炉前沿的梁下。
        _piece(mesh, (x, 1.024, .277), (.077, .104, .058), "metal", BRASS, .010, "satin")


# 真窗洞宽 1.26 米，标准高 1.194 米；可见窗套向厚墙外各盖约三厘米。
STANDARD_WINDOW_HEIGHT = 1.250
TALL_WINDOW_HEIGHT = 2.180
WINDOW_HALF = .665


def _wall_window_trim(mesh, height, facing=CREAM, color=WALNUT, stone=False):
    """两面窗套及穿墙的四周深框，中央矩形保留实际开口。"""
    outer_finish = "limestone" if stone else "timber"  # 与既有墙面或木饰面同图集。
    for sign in (-1., 1.):  # 两个可见立面都收住原矩形墙孔。
        z = sign * .192
        _piece(mesh, (0., .030, z), (WINDOW_HALF * 2., .060, .058), outer_finish, facing, .010, grain=0)
        _piece(mesh, (0., height - .031, z), (WINDOW_HALF * 2., .061, .052), outer_finish, facing, .010, grain=0)
        for x in (-.622, .622):
            _piece(mesh, (x, height * .5, z), (.083, height - .071, .055), outer_finish, facing, .011)
    for x in (-.612, .612):  # 穿过墙厚的窗侧梁。
        _piece(mesh, (x, height * .5, 0.), (.081, height - .067, .369), "timber", color, .006)
    for y in (.053, height - .048):
        _piece(mesh, (0., y, 0.), (1.237, .052, .371), "timber", color, .007, grain=0)


def _curve_fill(mesh, arc_y, radius, bottom, top, center, *, arch=False, finish="timber", tint=WALNUT):
    """用围绕圆/拱实际轮廓的实体板填满矩形孔角，不覆盖玻璃开口。"""
    half_w = .592  # 侧梁内缘再搭接几毫米。
    corners = [(-half_w, bottom), (half_w, bottom), (half_w, top), (-half_w, top)]
    corner_angles = [atan2(y - arc_y, x) % tau for x, y in corners]  # 补入矩形四角方向，包围板没有三角漏缝。
    hit_angles = [tau * i / 48 for i in range(48)]
    if arch:
        lower = arc_y - center  # 直拱下半部沿两个竖边和门形玻璃底部延伸。
        hit_angles += [atan2(-lower, radius) % tau, atan2(-lower, -radius) % tau]
    angles = sorted({round(a, 10) for a in (*corner_angles, *hit_angles)})
    arcs, surround = [], []
    for angle in angles:
        x, y = cos(angle), sin(angle)
        limit_x = half_w / max(abs(x), 1.e-10)
        limit_y = ((top - arc_y) / y if y > 1.e-10 else (bottom - arc_y) / y
                   if y < -1.e-10 else 100.)
        padding = min(limit_x, limit_y)
        reach = radius
        if arch and y < -1.e-10:
            reach = min(radius / max(abs(x), 1.e-10), (arc_y - center) / -y)
        arcs.append((x * reach, arc_y + y * reach))
        surround.append((x * padding, arc_y + y * padding))
    for index, point in enumerate(arcs):  # 四边形由开口内侧延伸到矩形木色包围。
        j = (index + 1) % len(arcs)
        color = mul(tint, .94 + .021 * (index % 4))
        extrude(mesh, (point, surround[index], surround[j], arcs[j]), -.183, .181, finish, color)
    return arcs


def _lead_ring(mesh, points, y_depth, thickness, tint=BRASS):
    """在既有玻璃轮廓上镶接逐段金属窗压条。"""
    for index, (x, y) in enumerate(points):
        other_x, other_y = points[(index + 1) % len(points)]
        if abs(x - other_x) + abs(y - other_y) < .0005:  # 矩形射线有机会落到同一小角。
            continue
        beam(mesh, (x, y, y_depth), (other_x, other_y, y_depth), thickness, .021,
             "metal", tint, .002)


def stained_glass_arch(mesh):
    """木色矩形套内的彩色拱窗，半圆放射玻璃与三条直格都是真实透光片。"""
    height, spring, radius, sill = STANDARD_WINDOW_HEIGHT, .657, .459, .098
    _wall_window_trim(mesh, height, HONEY)
    opening = _curve_fill(mesh, spring, radius, .068, height - .066, sill, arch=True, tint=WALNUT)
    _lead_ring(mesh, opening, .185, .017, BRASS)
    _lead_ring(mesh, opening, -.177, .012, BRASS)
    segments = 12  # 暖黄、海青、浅红以小块相邻，构成原创日出扇形。
    shades = ((.97, .77, .37), (.93, .48, .32), (.80, .89, .39),
              (.39, .84, .89), (.42, .62, .91), (.73, .56, .82))
    junction = (0., spring, .008)  # 放射拼花的汇合点。
    for index in range(segments):
        a, b = index * pi / segments, (index + 1) * pi / segments
        first = (radius * cos(a), spring + radius * sin(a), .008)
        second = (radius * cos(b), spring + radius * sin(b), .008)
        mesh.face((junction, first, second), (0., 0., 1.), "porcelain",
                  ((.50, .96), (.19, .12), (.89, .13)), shades[index % len(shades)], "glass")
        beam(mesh, (0., spring, .026), (first[0], first[1], .026), .009, .010,
             "metal", (1., .79, .48), .0015)
    for index, (x0, x1) in enumerate(((-radius, -.236), (-.236, 0.), (0., .236), (.236, radius))):
        _pane(mesh, x0, x1, sill, spring, "porcelain", shades[(index + 2) % len(shades)])
        if index:
            beam(mesh, (x0, sill, .020), (x0, spring, .020), .016, .022, "metal", BRASS, .003)
    _piece(mesh, (0., spring, .020), (.929, .022, .023), "metal", BRASS, .004, "satin", 0)
    center, ring_radius = (.0, .912), .119  # 中央一圈线条不覆盖透光色片。
    rosette = [(center[0] + cos(i * tau / 12) * ring_radius, center[1] + sin(i * tau / 12) * ring_radius)
               for i in range(12)]
    _lead_ring(mesh, rosette, .027, .009, BRASS)
    _piece(mesh, (0., .054, .215), (1.270, .074, .045), "timber", HONEY, .012, grain=0)


def round_porthole(mesh):
    """矩形木包围里的黄铜圆舷窗，实体内外环和分布螺栓。"""
    height, center_y, radius = STANDARD_WINDOW_HEIGHT, .638, .445
    _wall_window_trim(mesh, height, WALNUT, color=WALNUT)
    opening = _curve_fill(mesh, center_y, radius, .069, height - .060, center_y, tint=(.60, .48, .34))
    _lead_ring(mesh, opening, .183, .063, BRASS)
    _lead_ring(mesh, opening, -.166, .051, IRON)
    ring = [(cos(i * tau / 48) * .410, center_y + sin(i * tau / 48) * .410) for i in range(48)]
    _lead_ring(mesh, ring, .158, .037, IRON)
    clear = [(x, y, .066) for x, y in ring]  # 整块圆玻璃在密封内圈之后，后面无底板。
    mesh.face(clear, (0., 0., 1.), "glaze", [(.5 + x / .91, .5 - (y - center_y) / .91) for x, y in ring],
              (.83, .99, .95), "glass")
    for i in range(14):  # 舷窗螺栓沿圆环外缘等间距。
        angle = i * tau / 14.
        x, y = cos(angle) * .441, center_y + sin(angle) * .441
        cylinder(mesh, (x, y, .186), (x, y, .204), .017,
                 "metal", (1., .86, .52), "satin", 9)
        _piece(mesh, (x, y, .204), (.016, .003, .0024), "graphite", IRON, .001)
    for side in (-1., 1.):  # 两枚实际有厚度的窗闩坐在外侧竖边。
        x = side * .517
        _piece(mesh, (x, center_y, .185), (.051, .128, .032), "metal", BRASS, .006, "satin")
        latch = mesh.part("MotionPortholeLeft" if side < 0. else "MotionPortholeRight",
                          (x, center_y + .013, .216))
        _piece(latch, (x - side * .026, center_y + .013, .216), (.104, .021, .036),
               "metal", IRON, .006, "satin")


def louvered_window(mesh):
    """两扇橄榄木百叶窗具有穿光细缝、窗框侧缝和实厚窗闩。"""
    height = STANDARD_WINDOW_HEIGHT
    _wall_window_trim(mesh, height, (.86, .83, .69), color=WALNUT)
    for side in (-1., 1.):  # 两侧各一扇闭合的可透光百叶。
        x0, x1 = (-.581, -.014) if side < 0. else (.014, .581)
        for x in (x0 + .023, x1 - .023):
            _piece(mesh, (x, .625, .017), (.045, 1.098, .089), "timber", (.63, .83, .61), .008)
        for y in (.100, 1.151):
            _piece(mesh, ((x0 + x1) * .5, y, .017), (x1 - x0, .046, .086), "timber", JADE, .009, grain=0)
        angle = .49 if side < 0. else .52
        axis = (0., sin(angle), cos(angle))  # 向外俯斜的板仍能看到相邻的透光缝。
        side_name = "L" if side < 0. else "R"
        for notch in range(15):
            y = .157 + notch * .0668
            slat = mesh.part(f"MotionSlat{side_name}{notch:02d}", ((x0 + x1) * .5, y, 0.))
            beam(slat, (x0 + .043, y, 0.), (x1 - .043, y, 0.), .023, .067,
                 "timber", (.81, .93, .72) if notch % 4 else JADE, .004, axis=axis)
        for y in (.239, .945):  # 窗框上的固定铰链与活动叶有独立搭接。
            x = side * .575
            _piece(mesh, (x, y, .073), (.076, .045, .023), "metal", BRASS, .006, "satin")
            cylinder(mesh, (x, y - .030, .092), (x, y + .030, .092), .010,
                     "metal", IRON, "satin", 11)
    _piece(mesh, (0., .582, .077), (.174, .049, .023), "metal", BRASS, .008, "satin")
    lever = mesh.part("MotionLouverLever", (-.082, .569, .091))
    beam(lever, (-.082, .569, .091), (.084, .616, .091), .023, .020, "graphite", IRON, .004)
    _piece(mesh, (0., .048, .207), (1.308, .077, .063), "limestone", STONE, .011, grain=0)


def quartz_picture_window(mesh):
    """窄石英色边缘、两幅通高实玻璃与底部埋在室内的窗轨。"""
    height = TALL_WINDOW_HEIGHT
    _wall_window_trim(mesh, height, STONE, color=(.55, .67, .68), stone=True)
    for y in (.073, height - .063):  # 窗轨从外墙穿到内侧，不用实板挡住开口。
        _piece(mesh, (0., y, .028), (1.223, .053, .226), "metal", (1., .99, .95),
               .009, "satin", 0)
    _piece(mesh, (0., .045, .202), (1.320, .080, .068), "limestone", (1., .96, .90), .015, grain=0)
    for x in (-.570, 0., .570):  # 两块窗的窄金属竖边和中梃。
        _piece(mesh, (x, height * .5, 0.), (.039 if x else .031, height - .113, .083),
               "metal", (1., .96, .85), .005, "satin")
        _piece(mesh, (x, height * .5, .053), (.010, height - .144, .027), "porcelain", CREAM, .002)
    for x0, x1 in ((-.552, -.013), (.013, .552)):
        _pane(mesh, x0, x1, .086, height - .084, "porcelain", (.77, .92, .97))
    _piece(mesh, (0., .901, .050), (.026, .116, .041), "metal", BRASS, .006, "satin")
    handle = mesh.part("MotionQuartzHandle", (.004, .883, .075))
    _piece(handle, (.018, .916, .075), (.036, .087, .026), "metal", BRASS, .005, "satin")


def _bay_platform(mesh, outline, low, high, tint):
    """把凸窗截面沿米制 Y 挤出实体窗台与顶部盖。"""
    for y, sign in ((low, -1.), (high, 1.)):
        mesh.face(tuple((x, y, z) for x, z in outline), (0., sign, 0.), "timber",
                  tuple(((x + .66) / 1.32, (z + .24) / .48) for x, z in outline),
                  tint if sign > 0 else mul(tint, .85), "satin")
    for i, (x, z) in enumerate(outline):  # 连续斜板的木纹沿着前后走。
        xx, zz = outline[(i + 1) % len(outline)]
        face = ((x, low, z), (xx, low, zz), (xx, high, zz), (x, high, z))
        outward = (zz - z, 0., x - xx)
        mesh.face(face, outward, "timber", ((0., 1.), (1., 1.), (1., 0.), (0., 0.)), tint, "satin")


def bay_window(mesh):
    """三个玻璃面向外微凸，室内侧有完整接合的木质高窗台。"""
    height = STANDARD_WINDOW_HEIGHT
    _wall_window_trim(mesh, height, HONEY)
    course = ((-.575, -.007), (-.383, -.193), (.383, -.193), (.575, -.007))
    platform = ((-.648, .221), (.648, .221), (.648, -.021), (.399, -.226),
                (-.399, -.226), (-.648, -.021))  # 室内正面 +Z，窗格向外侧负 Z 伸出。
    _bay_platform(mesh, platform, .036, .117, HONEY)
    _bay_platform(mesh, tuple((x * .963, z * .935) for x, z in platform), 1.159, 1.211, WALNUT)
    for x, z in course:  # 三开间端部的窗棂保留实体厚度。
        _piece(mesh, (x, .639, z), (.058, 1.072, .066), "timber", WALNUT, .009)
    for (x0, z0), (x1, z1) in zip(course, course[1:]):
        for y in (.134, .650, 1.150):  # 三道木轨沿凸出的三个面转角。
            beam(mesh, (x0, y, z0), (x1, y, z1), .043, .040,
                 "timber", HONEY, .005, axis=(0., 1., 0.))
        for lower, upper in ((.145, .640), (.659, 1.140)):
            mesh.face(((x0, lower, z0), (x1, lower, z1), (x1, upper, z1), (x0, upper, z0)), (0., 0., 1.),
                      "porcelain", ((0., 1.), (1., 1.), (1., 0.), (0., 0.)), (.82, .95, .96), "glass")
    _piece(mesh, (0., .098, .221), (1.292, .035, .026), "timber", WALNUT, .009, "satin", 0)
    for name, x in (("MotionBayLeft", -.226), ("MotionBayRight", .226)):
        latch = mesh.part(name, (x, .657, -.179))
        _piece(latch, (x, .657, -.184), (.049, .031, .025), "metal", BRASS, .004, "satin")


def skylight(mesh):
    """从天花板内侧安装的浅坡天窗，中央留有完整玻璃开口。"""
    for x in (-.481, .481):  # 长边下方有实厚压框及黑色防水胶条。
        _piece(mesh, (x, .032, 0.), (.118, .064, .867), "timber", HONEY, .013, grain=2)
        _piece(mesh, (x, .092, 0.), (.091, .061, .801), "metal", IRON, .010, "satin", 2)
        beam(mesh, (x, .135, -.401), (x, .233, .401), .087, .068,
             "metal", SILVER_SKY, .009, axis=(1., 0., 0.))
    for sign in (-1., 1.):  # 前、后端各有雨槽与檐口封边。
        z, rise = sign * .387, .183 + sign * .047
        _piece(mesh, (0., .032, z), (.965, .064, .111), "timber", HONEY, .013, grain=0)
        _piece(mesh, (0., rise * .46, z), (.936, rise * .87, .086), "metal", IRON, .009, "satin", 0)
        _piece(mesh, (0., rise, z), (1.026, .065, .096), "metal", SILVER_SKY, .012, "satin", 0)
    sash = mesh.part("MotionSkylightSash", (0., .132, -.353))
    for x in (-.432, 0., .432):  # 两张玻璃和封条围绕后端共同抬起。
        beam(sash, (x, .127, -.350), (x, .220, .350), .023, .022, "rubber", RUBBER, .004, axis=(1., 0., 0.))
    for x0, x1 in ((-.426, -.012), (.012, .426)):
        sash.face(((x0, .132, -.353), (x0, .220, .353), (x1, .220, .353), (x1, .132, -.353)),
                  (0., 1., 0.), "porcelain", ((.07, .09), (.07, .91), (.93, .91), (.93, .09)),
                  (.86, .97, 1.), "glass")
    _piece(mesh, (0., .119, -.436), (.947, .026, .044), "metal", BRASS, .006, "satin", 0)


# 露在天窗框上方的银灰加工面与家具的其他镀层复用同一图集。
SILVER_SKY = (.89, .99, .98)

# 旋梯保持原客厅坐标；上口与现有阁楼楼板的负 Z 开口衔接。
SPIRAL_AXIS = (.104, -1.08)
SPIRAL_RISE = 3.20
SPIRAL_TREADS = 18
SPIRAL_ARC = 26. * pi / 180. * SPIRAL_TREADS
SPIRAL_END = -1.32
SPIRAL_RADIUS = .493
SPIRAL_PORTAL = -1.65


def _spiral_point(theta, radius, y):
    """以客厅原坐标计算围绕中心立柱的一点。"""
    x, z = SPIRAL_AXIS
    return (x + cos(theta) * radius, y, z + sin(theta) * radius)


def _spiral_tread(mesh, start, end, y, tint):
    """内侧贴柱、外缘有薄圆角的扇形实木踏板。"""
    divisions = 7  # 连续外弧由七段曲边组成。
    radius = SPIRAL_RADIUS
    bore = .060
    depth = .056  # 踏板实际厚度，底面向内收四毫米。
    angles = [start + (end - start) * i / divisions for i in range(divisions + 1)]
    inside = [_spiral_point(angle, bore, y) for angle in angles]
    outside = [_spiral_point(angle, radius, y) for angle in angles]
    heel = [_spiral_point(angle, bore, y - depth) for angle in angles]
    rim = [_spiral_point(angle, radius - .004, y - depth) for angle in angles]
    for i in range(divisions):  # 台面纹理以同一径向区间铺进每一级。
        j = i + 1
        board_uv = ((.08, i / divisions), (.92, i / divisions),
                    (.92, j / divisions), (.08, j / divisions))
        mesh.face((inside[i], outside[i], outside[j], inside[j]), (0., 1., 0.),
                  "timber", board_uv, tint, "satin")
        mesh.face((heel[i], rim[i], rim[j], heel[j]), (0., -1., 0.),
                  "timber", board_uv, mul(tint, .78))
        direction = (cos((angles[i] + angles[j]) * .5), 0., sin((angles[i] + angles[j]) * .5))
        mesh.face((outside[i], outside[j], rim[j], rim[i]), direction, "timber", tint=mul(tint, .86))
        mesh.face((inside[i], inside[j], heel[j], heel[i]), mul(direction, -1.),
                  "timber", tint=mul(tint, .71))
    for i, sign in ((0, 1.), (-1, -1.)):  # 真实前后缘而非绘制在板面上的线。
        angle = angles[i]
        normal = (sign * -sin(angle), 0., sign * cos(angle))
        mesh.face((inside[i], outside[i], rim[i], heel[i]), normal, "timber", tint=mul(tint, .81))
    # 迎脚端压一条窄的洁亮包边，和踏板共用圆滑端帽。
    beam(mesh, inside[0], outside[0], .013, .015, "timber", HONEY, .003, axis=(0., 1., 0.))


def _spiral_level(progress):
    """扶手和钢带沿螺旋连续升高，跨过台阶的分段标高。"""
    return SPIRAL_RISE * (1. + (SPIRAL_TREADS - 1.) * progress) / SPIRAL_TREADS


def _spiral_tube(mesh, radius, elevation, tube_radius, finish, tint, stop):
    """截面沿真实螺旋扫掠，扶手与外侧梯梁均没有折断的端面。"""
    sides, segments = 9, 81
    rings, normals = [], []
    for index in range(segments + 1):
        progress = stop * index / segments  # 顶部扶手比最后一级略早结束，腾出直走的出口。
        theta = SPIRAL_END + (1. - progress) * SPIRAL_ARC
        center = _spiral_point(theta, radius, _spiral_level(progress) + elevation)
        right = (cos(theta), 0., sin(theta))
        tangent = unit((sin(theta) * radius * SPIRAL_ARC, SPIRAL_RISE, -cos(theta) * radius * SPIRAL_ARC))
        up = unit(cross(tangent, right))  # 在当前曲线切线内建立圆截面。
        section = [add(mul(right, cos(side * tau / sides)), mul(up, sin(side * tau / sides)))
                   for side in range(sides)]
        rings.append([add(center, mul(direction, tube_radius)) for direction in section])
        normals.append(section)
    for row, (lower, upper) in enumerate(zip(rings, rings[1:])):
        for side in range(sides):  # 扶手与梯梁的顶点法线由实际圆截面给出。
            j = (side + 1) % sides
            direction = normals[row][side]
            mesh.face((lower[side], lower[j], upper[j], upper[side]), direction, finish,
                      ((side / sides, row / segments), (j / sides, row / segments),
                       (j / sides, (row + 1) / segments), (side / sides, (row + 1) / segments)),
                      tint, "satin", (direction, normals[row][j], normals[row + 1][j], normals[row + 1][side]))
    for layer, direction in ((0, sub(rings[0][0], rings[1][0])),
                             (-1, sub(rings[-1][0], rings[-2][0]))):
        mesh.face(rings[layer], direction, finish,
                  [(.5 + .49 * cos(i * tau / sides), .5 + .49 * sin(i * tau / sides)) for i in range(sides)],
                  tint, "satin")


def _spiral_parts():
    """构造实际两段结构，主楼梯上端在两个取景模式下都能实体接层。"""
    stairs = Mesh()  # 台阶、柱体和连续栏杆合并到原楼梯的独立可选择网格。
    x, z = SPIRAL_AXIS
    cylinder(stairs, (x, 0., z), (x, .079, z), .113, "metal", BRASS, "satin", 18)
    lathe(stairs, (x, .033, z), (x, 3.42, z), ((0., .063), (.026, .070), (.082, .060),
                                              (.92, .060), (.973, .055), (1., .045)),
          "metal", IRON, "satin", 18)
    cylinder(stairs, (x, 3.389, z), (x, 3.449, z), .057, "metal", BRASS, "satin", 16)
    step_arc = SPIRAL_ARC / SPIRAL_TREADS
    for index in range(SPIRAL_TREADS):  # 共十八级，最后一级准确抵达阁楼的 3.20 m。
        theta = SPIRAL_END + (SPIRAL_TREADS - index) * step_arc
        y = SPIRAL_RISE * (index + 1) / SPIRAL_TREADS
        tint = mul(HONEY, .94 + (index % 4) * .027)
        _spiral_tread(stairs, theta, theta - step_arc, y, tint)
        anchor = _spiral_point(theta - step_arc * .45, .071, y - .028)
        cylinder(stairs, (anchor[0], y - .051, anchor[2]), (anchor[0], y + .016, anchor[2]), .087,
                 "metal", IRON, "satin", 12)
        for picket in (.27, .75):  # 每个开间有两条竖杆，最高处留出真正的出口。
            progress = (index + picket) / SPIRAL_TREADS
            if progress > .963:
                continue
            angle = theta - step_arc * picket
            foot = _spiral_point(angle, .473, y - .023)
            cap = _spiral_point(angle, .473, _spiral_level(progress) + .831)
            cylinder(stairs, foot, cap, .0105 if picket > .5 else .014,
                     "metal", BRASS if picket < .5 else IRON, "satin", 8)
            collar = _spiral_point(angle, .473, y + .018)
            cylinder(stairs, foot, collar, .0189, "metal", BRASS, "satin", 10)
    _spiral_tube(stairs, .473, .831, .019, "timber", WALNUT, .966)
    _spiral_tube(stairs, .431, -.074, .020, "metal", IRON, .990)
    # 负 Z 出口的短接板是楼梯本体的一部分，隐藏取景板后仍能接上旧阁楼。
    front = -1.475
    _piece(stairs, (.198, SPIRAL_RISE - .037, (front + SPIRAL_PORTAL - .012) * .5),
           (.656, .074, front - SPIRAL_PORTAL + .012), "timber", HONEY, .007, "satin", 2)
    _piece(stairs, (.181, SPIRAL_RISE - .093, -1.584), (.638, .047, .144),
           "metal", IRON, .010, "satin", 0)

    landing = Mesh()  # 总览时补齐真实落脚平台，阁楼视图仍沿用已有 ViewLanding 切换逻辑。
    _piece(landing, (.104, SPIRAL_RISE - .051, -2.073), (1.162, .102, .854),
           "timber", HONEY, .014, "satin", 2)
    _piece(landing, (.104, SPIRAL_RISE - .026, -2.510), (1.170, .052, .069),
           "timber", WALNUT, .012, "satin", 0)
    for sign in (-1., 1.):  # 两侧栏杆保护落脚区域，后沿朝向负 Z 保持畅通。
        x = .104 + sign * .535
        for z in (-1.709, -1.990, -2.221, -2.444):
            _piece(landing, (x, SPIRAL_RISE + .407, z), (.036, .819, .039),
                   "timber", WALNUT, .005)
        beam(landing, (x, SPIRAL_RISE + .815, -1.688), (x, SPIRAL_RISE + .815, -2.466),
             .071, .066, "timber", HONEY, .011, axis=(1., 0., 0.))
    return stairs, landing


def spiral_installation():
    """实际替代直梯的结构场景，保持已有场景委托使用的两个网格名。"""
    stairs, landing = _spiral_parts()
    scene = Scene("CollectionSpiralStair")
    scene.node("StepsAndBalustrade", mesh=stairs)
    scene.node("ViewLanding", mesh=landing)
    return scene


def spiral_staircase(mesh):
    """将同一机构和平台合为目录缩略图网格，归一化由家具导出器完成。"""
    for part in _spiral_parts():
        for material, (points, indices) in part.surfaces.items():
            vertices, triangles = mesh.surfaces.setdefault(material, ([], []))
            start = len(vertices)
            vertices.extend(points)
            triangles.extend(start + index for index in indices)


BUILDERS = {
    "glass_partition": glass_partition, "wooden_screen": wooden_screen, "fireplace": fireplace,
    "stained_glass_arch": stained_glass_arch, "round_porthole": round_porthole,
    "louvered_window": louvered_window, "quartz_picture_window": quartz_picture_window,
    "bay_window": bay_window, "skylight": skylight, "spiral_staircase": spiral_staircase,
}
ITEMS = {
    "glass_partition": {"name": "玻璃隔断"},
    "wooden_screen": {"name": "木质屏风"},
    "fireplace": {"name": "壁炉"},
    "stained_glass_arch": {"name": "拱形彩绘玻璃窗", "mount": "window"},
    "round_porthole": {"name": "圆舷窗", "mount": "window"},
    "louvered_window": {"name": "百叶窗", "mount": "window"},
    "quartz_picture_window": {"name": "石英落地窗", "mount": "window"},
    "bay_window": {"name": "飘窗", "mount": "window"},
    "skylight": {"name": "天窗", "mount": "ceiling"},
    "spiral_staircase": {"name": "旋转楼梯", "mount": "stairs"},
}


MOTIONS = {
    "wooden_screen": [
        ("MotionScreenLeft", "ry", 16., .92, "open"),
        ("MotionScreenRight", "ry", 19., .90, "open", .08),
    ],
    "fireplace": [
        ("MotionHearthLog", "rx", 7., .68, "swing"),
        ("MotionHearthLog", "y", .012, .41, "press"),
    ],
    "round_porthole": [
        ("MotionPortholeLeft", "rz", 28., .72, "open"),
        ("MotionPortholeRight", "rz", -28., .69, "open", .09),
    ],
    "louvered_window": [
        ("MotionLouverLever", "rz", 19., .95, "open"),
        # 拨动连杆后，两扇叶片沿水平转轴错开一拍打开通光缝。
        *[(f"MotionSlat{side}{notch:02d}", "rx", 23., .78, "open", round(offset + notch * .006, 3))
          for side, offset in (("L", .06), ("R", .10)) for notch in range(15)],
    ],
    "quartz_picture_window": [("MotionQuartzHandle", "rz", -35., .82, "open")],
    "bay_window": [
        ("MotionBayLeft", "rz", -24., .63, "open"),
        ("MotionBayRight", "rz", 24., .63, "open", .10),
    ],
    "skylight": [("MotionSkylightSash", "rx", -9., 1.05, "open")],
}
for asset, tracks in MOTIONS.items():
    ITEMS[asset]["motion"] = tracks
