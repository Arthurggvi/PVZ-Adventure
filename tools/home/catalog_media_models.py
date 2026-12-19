"""海滨小屋的电器与乐器。+Z 是操作面，定位点与图集均沿用正式家具导出。"""

from math import cos, pi, sin, tau

from starter_geometry import beam, box, cylinder, extrude, lathe
from starter_gltf import Mesh, add, cross, dot, mul, sub, unit


# 在线性顶点色中调色，底色与木纹来自现有家具图集。
IVORY = (.99, .94, .82)
SAND = (.84, .72, .54)
SMOKE = (.69, .77, .78)
DARK = (.46, .53, .56)
BLACK = (.24, .28, .30)
TEAL = (.36, .76, .72)
PETROL = (.27, .51, .57)
RUBY = (.86, .33, .24)
BRASS = (1., .77, .40)
SILVER = (.81, .91, 1.)
WALNUT = (.74, .49, .33)
HONEY = (1., .78, .50)
PIANO = (.43, .34, .31)
WHITE_KEY = (.99, .97, .90)

# 毛玻璃正前沿保留小间隙；宽高既用于模型，也作为实际视频平面的尺寸（米）。
SCREENS = {
    "crt_tv": (.490, .350), "retro_computer": (.400, .280),
    "dual_monitor_pc": (.472, .2655), "arcade_cabinet": (.478, .344),
    "handheld_console": (.202, .126), "projector": (1.52, .855),
}


def _case(mesh, center, size, finish="porcelain", tint=IVORY, bevel=.012, material="matte", grain=1):
    """以米制中心和尺寸放置倒角外壳、按键与近景配件。"""
    half = mul(size, .5)  # 三轴的半尺寸。
    box(mesh, sub(center, half), add(center, half), finish, bevel, tint, material, longitudinal=grain)


def _round_rect(x, y, width, height, radius, steps=4):
    """生成有实体内外缘的圆角轮廓，返回逆时针点序。"""
    half_x, half_y = width * .5 - radius, height * .5 - radius  # 各弧的圆心偏移。
    return [
        (x + sx * half_x + radius * cos(start + pi * step / (2 * steps)),
         y + sy * half_y + radius * sin(start + pi * step / (2 * steps)))
        for sx, sy, start in ((1, 1, 0.), (-1, 1, pi * .5), (-1, -1, pi), (1, -1, pi * 1.5))
        for step in range(steps + 1)
    ]


def _screen(mesh, center, size, front, mask=SMOKE, bezel=.060, curved=False):
    """实体护框与暗屏穿插；视频锚点排在全部显示面之前。"""
    x, y = center  # 屏幕发光区的中心点，并非整个机器重心。
    width, height = size  # 屏幕平面的米制宽高。
    outer = _round_rect(x, y, width + bezel, height + bezel, min(.052, bezel * .46))
    inner = _round_rect(x, y, width + .023, height + .021, .019 if curved else .012)
    glass = _round_rect(x, y, width + .017, height + .016, .016 if curved else .009)
    extrude(mesh, outer, front - .027, front, "porcelain", mask)
    extrude(mesh, inner, front - .002, front + .004, "graphite", BLACK)
    extrude(mesh, glass, front + .003, front + .012, "glaze", (.19, .29, .33), "satin")
    return (x, y, front + .0138)


def _foot_pad(mesh, x, z, width=.070, depth=.067, height=.023):
    """略向内缩的橡胶脚垫，给模型留下接地阴影。"""
    _case(mesh, (x, height * .5, z), (width, height, depth), "rubber", DARK, .009)


def _dial(mesh, x, y, front, radius, color=BRASS, depth=.018, motion=None):
    """双层旋钮带深色缝、实体金属面和可见刻线。"""
    cylinder(mesh, (x, y, front - .003), (x, y, front + depth * .38), radius * 1.16,
             "graphite", BLACK, sides=12)
    knob = mesh.part(motion, (x, y, front)) if motion else mesh  # 轴心与固定旋钮座一致。
    cylinder(knob, (x, y, front + .002), (x, y, front + depth), radius,
             "metal", color, "satin", 14)
    _case(knob, (x + radius * .22, y + radius * .48, front + depth + .0003),
          (radius * .14, radius * .57, .002), "porcelain", IVORY, .0005)


def _front_slots(mesh, x, y, z, width, count, pitch=.014, height=.004):
    """在前面板制作有阴影的条形散热口。"""
    for row in range(count):  # 排列顺序由上到下。
        _case(mesh, (x, y - row * pitch, z), (width, height, .003), "graphite", BLACK, .001)


def _speaker_driver(mesh, x, y, z, radius, rim=BRASS, cone=SMOKE, motion=None):
    """向前的凹锥、独立悬边、扬声器中央防尘帽。"""
    # 同一旋转截面沿 +Z 打开，中间低、外圈高。
    rings = [(0., radius * .25), (.19, radius * .31), (.39, radius * .53),
             (.88, radius * .78), (1., radius * .94)]
    cylinder(mesh, (x, y, z - .002), (x, y, z + .014), radius, "graphite", BLACK, sides=22)
    membrane = mesh.part(motion, (x, y, z + .018)) if motion else mesh  # 只有振膜及防尘帽沿喇叭轴行程。
    _turned_rim(membrane, (x, y), [(z + .014 + .014 * depth, r) for depth, r in reversed(rings)], "weave", cone,
                sides=22, closed=False)
    # 外部两道窄环通过封闭截面建模，内侧保持黑边。
    sections = ((z + .010, radius * .91), (z + .012, radius * 1.00),
                (z + .023, radius * 1.00), (z + .027, radius * .91),
                (z + .018, radius * .87))
    _turned_rim(mesh, (x, y), sections, "metal", rim, sides=20)
    cylinder(membrane, (x, y, z + .020), (x, y, z + .035), radius * .27, "graphite", cone, sides=14)
    return membrane


def _turned_rim(mesh, center, sections, finish, tint, sides=20, axis="z", closed=True):
    """沿轴扫掠开放圆环；截面首尾相接但不会封住内孔。"""
    angles = [tau * index / sides for index in range(sides)]  # 一圈的等角度接缝顶点。
    circles = []  # 每组由轴坐标、半径生成。
    a, b = center  # 两个与轴垂直的基准坐标。
    for along, radius in sections:
        radial = [(a + cos(angle) * radius, b + sin(angle) * radius) for angle in angles]
        circles.append([(u, v, along) if axis == "z" else (u, along, v) for u, v in radial])
    for row, (head, tail) in enumerate(zip(circles, circles[1:] + (circles[:1] if closed else []))):
        for index in range(sides):  # 环件侧面沿轮廓外法线着色。
            other = (index + 1) % sides
            first, second = sections[row], sections[(row + 1) % len(sections)]
            dr, axial = second[0] - first[0], first[1] - second[1]
            angle = (angles[index] + tau / sides * .5)
            normal = (cos(angle) * dr, sin(angle) * dr, axial)
            if axis == "y":
                normal = (normal[0], normal[2], normal[1])
            mesh.face((head[index], head[other], tail[other], tail[index]), normal, finish,
                      ((index / sides, row / len(sections)), (other / sides, row / len(sections)),
                       (other / sides, (row + 1) / len(sections)), (index / sides, (row + 1) / len(sections))),
                      tint, "satin")


def crt_tv(mesh):
    """胡桃木显像管电视，右置织网扬声器及频道旋钮。"""
    for x in (-.310, .310):  # 四枚矮脚使木壳略离台面。
        for z in (-.142, .156):
            _foot_pad(mesh, x, z, .088, .079, .035)
    _case(mesh, (0., .287, -.021), (.800, .504, .455), "timber", WALNUT, .037, grain=0)
    _case(mesh, (0., .286, -.185), (.690, .402, .223), "graphite", DARK, .038)
    _case(mesh, (0., .282, .209), (.744, .447, .042), "porcelain", SAND, .019)
    anchor = _screen(mesh, (-.098, .291), SCREENS["crt_tv"], .240, IVORY, .082, True)
    _case(mesh, (.271, .297, .239), (.135, .313, .019), "weave", (.93, .89, .80), .007)
    _front_slots(mesh, .271, .389, .249, .097, 7, .019, .004)
    _dial(mesh, .266, .196, .248, .025, motion="MotionCrtChannel")
    _dial(mesh, .266, .130, .248, .017, SILVER, .014, "MotionCrtFineTuning")
    _case(mesh, (-.291, .083, .234), (.135, .012, .003), "metal", BRASS, .001, "satin")
    _case(mesh, ( .321, .089, .232), (.014, .011, .005), "porcelain", RUBY, .003)
    for y in (.259, .285, .311, .337):  # 背后显像管罩上的散热肋。
        _case(mesh, (0., y, -.292), (.374, .011, .018), "graphite", BLACK, .002)
    return {"ScreenAnchor": anchor}


def _cabinet_stations(mesh, stations, side_tint, front_tint, side_finish="porcelain"):
    """按高度连接等宽或收分的箱体站形。每站定义高度、半宽、后沿、前沿。"""
    rims = [[(-width, y, rear), (width, y, rear), (width, y, face), (-width, y, face)]
            for y, width, rear, face in stations]  # 四角沿实体周缘编号。
    for bottom, top in zip(rims, rims[1:]):  # 各站融合为侧板与实际倾斜的操控区。
        for side, normal in enumerate(((0., 0., -1.), (1., 0., 0.), (0., 0., 1.), (-1., 0., 0.))):
            next_side = (side + 1) % 4
            mesh.face((bottom[side], bottom[next_side], top[next_side], top[side]), normal,
                      side_finish if side in (1, 3) else "graphite",
                      ((0., 1.), (1., 1.), (1., 0.), (0., 0.)), side_tint if side in (1, 3) else front_tint)
    mesh.face(rims[0], (0., -1., 0.), side_finish, tint=side_tint)
    mesh.face(rims[-1], (0., 1., 0.), side_finish, tint=side_tint)


def arcade_cabinet(mesh):
    """有操控台、夹灯招牌和侧板的青铜色街机。"""
    _cabinet_stations(mesh, ((.025, .339, -.344, .328), (.61, .349, -.342, .266),
                            (.735, .352, -.338, .369), (.846, .352, -.333, .376),
                            (.938, .352, -.326, .267), (1.391, .352, -.305, .267),
                            (1.478, .352, -.291, .320), (1.641, .346, -.285, .320),
                            (1.704, .312, -.264, .274)), PETROL, BLACK)
    _case(mesh, (0., .038, -.010), (.725, .076, .725), "graphite", DARK, .024)
    _case(mesh, (0., .858, .286), (.708, .044, .232), "porcelain", TEAL, .017)
    _case(mesh, (0., .873, .301), (.642, .019, .181), "graphite", DARK, .007)
    anchor = _screen(mesh, (0., 1.173), SCREENS["arcade_cabinet"], .299, SAND, .094, True)
    _case(mesh, (0., 1.561, .328), (.645, .125, .030), "porcelain", (.71, .62, .46), .014)
    _case(mesh, (0., 1.569, .348), (.597, .078, .018), "porcelain", (.45, .73, .68), .008)
    _case(mesh, (0., 1.538, .357), (.508, .014, .009), "porcelain", HONEY, .005)
    for i in range(5):  # 顶牌的砖片图案是原创装饰，轮廓像半升的太阳。
        height = .042 - .006 * abs(i - 2)
        _case(mesh, ((i - 2) * .030, 1.565 + height * .26, .359),
              (.025, height, .007), "porcelain", BRASS, .0015)
    _case(mesh, (0., .924, .298), (.533, .042, .015), "weave", SMOKE, .008)
    for x in (-.181, .176):  # 独立格栅孔列。
        _front_slots(mesh, x, .933, .306, .111, 3, .008, .003)
    cylinder(mesh, (-.208, .881, .322), (-.208, .895, .322), .037, "rubber", DARK, sides=16)
    stick = mesh.part("MotionArcadeStick", (-.208, .891, .322))  # 摇杆在胶套内同轴偏转。
    cylinder(stick, (-.208, .888, .322), (-.208, .964, .322), .011, "metal", SILVER, "satin", 12)
    lathe(stick, (-.208, .950, .322), (-.208, 1.012, .322),
          ((0., .010), (.13, .022), (.37, .031), (.62, .033), (.83, .026), (1., .011)),
          "porcelain", RUBY, sides=18)
    for index, (x, z, color) in enumerate(((.062, .303, RUBY), (.143, .281, BRASS),
                                         (.205, .344, TEAL), (.080, .367, IVORY))):
        cylinder(mesh, (x, .878, z), (x, .899, z), .0215, "rubber", BLACK, sides=12)
        cap = mesh.part(f"MotionArcadeButton{index}", (x, .899, z))  # 键帽穿过固定胶圈做不同节拍。
        cylinder(cap, (x, .895, z), (x, .912, z), .0177, "porcelain", color, sides=13)
    _case(mesh, (0., .410, .296), (.296, .244, .032), "graphite", SMOKE, .013)
    _case(mesh, (0., .470, .319), (.134, .051, .019), "metal", BRASS, .005, "satin")
    _case(mesh, (0., .474, .331), (.074, .006, .005), "rubber", BLACK, .001)
    _case(mesh, (0., .351, .322), (.135, .054, .016), "rubber", BLACK, .005)
    for side in (-1., 1.):  # 两条嵌入侧板的弧向配色线，正侧光下仍有轮廓。
        for lower, upper in (((side * .354, .332, -.145), (side * .354, .760, .122)),
                             ((side * .354, .761, .122), (side * .354, 1.294, -.133))):
            beam(mesh, lower, upper, .022, .007, "porcelain", HONEY, .002, axis=(1., 0., 0.))
    return {"ScreenAnchor": anchor}


# 与 build_collection_media.tune 中实际发声的音高、起拍位置对应。
# 三角琴和立式琴从 A0 编号，电子琴从 C2 编号。
PIANO_PHRASE = ((16, .00), (20, .045), (22, .112), (25, .179), (27, .246))
KEYBOARD_PHRASE = ((11, .00), (15, .206), (18, .446), (16, .686))


def _piano_keys(mesh, x_min, width, whites, y, front, depth, first=5, phrase=()):
    """独立象牙白键和 2/3 分组黑键，操作面沿 +Z。"""
    step = width / whites  # 所有半音间距的基准为一枚白键宽。
    moving = {index for index, _ in phrase}  # 每台琴拆分实际演奏的键。
    for index in range(whites):  # 倒角强化琴键的细窄反光，端面微微泛暖。
        center = x_min + (index + .5) * step
        color = WHITE_KEY if index % 5 else (1., .945, .81)
        cap = mesh
        if index in moving:
            cap = mesh.part(f"MotionWhiteKey{index:02d}", (center, y + .010, front - depth * .94))
        _case(cap, (center, y + .012, front - depth * .5), (step - .0014, .024, depth),
              "porcelain", color, .002, grain=2)
        if index < whites - 1 and (first + index) % 7 not in (2, 6):
            _case(mesh, (center + step * .5, y + .032, front - depth * .690),
                  (step * .55, .030, depth * .59), "graphite", BLACK, .0032, "satin", 2)


def _pedals(mesh, width, y, z):
    """三枚铜踏板以暗槽分开，延伸到前方。"""
    _case(mesh, (0., y, z), (width, .078, .034), "graphite", BLACK, .013)
    for x in (-width * .27, 0., width * .27):  # 中央弱音踏板略窄。
        pedal = mesh.part("MotionPianoDamper", (x, y - .013, z + .005)) if x > 0. else mesh
        _case(pedal, (x, y - .013, z + .046), (width * .18, .025, .125),
              "metal", BRASS, .010, "satin", 2)


def upright_piano(mesh):
    """深栗木立式钢琴，翻盖、裙边、琴键、踏板及腿部结构都保留。"""
    _case(mesh, (0., .095, -.051), (1.506, .130, .545), "timber", PIANO, .028, grain=0)
    _case(mesh, (0., .670, -.113), (1.456, 1.095, .425), "timber", WALNUT, .030, grain=1)
    _case(mesh, (0., 1.235, -.108), (1.525, .079, .511), "timber", PIANO, .019, "satin", 0)
    _case(mesh, (0., .971, .116), (1.365, .315, .051), "timber", PIANO, .018, "satin", 0)
    for x, width in ((-.422, .331), (0., .458), (.422, .331)):  # 面板中的暖栗色压框，每道木纹各自延伸。
        _case(mesh, (x, .974, .145), (width, .226, .027), "timber", WALNUT, .015, grain=1)
        _case(mesh, (x, .974, .158), (width - .073, .152, .020), "timber", (.82, .57, .40), .009, grain=0)
    _case(mesh, (0., .316, .111), (1.298, .282, .052), "timber", PIANO, .018, grain=0)
    _case(mesh, (0., .661, .243), (1.489, .147, .293), "timber", PIANO, .023, "satin", 0)
    _case(mesh, (0., .735, .301), (1.284, .027, .211), "graphite", BLACK, .006)
    _piano_keys(mesh, -.614, 1.228, 52, .741, .406, .184, phrase=PIANO_PHRASE)
    _case(mesh, (0., .776, .194), (1.289, .046, .035), "timber", WALNUT, .010, "satin", 0)
    _case(mesh, (0., .805, .203), (1.264, .009, .019), "metal", BRASS, .002, "satin", 0)
    for side in (-1., 1.):  # 琴床前端下方的独立立柱和小脚轮。
        x = side * .689
        _case(mesh, (x, .731, .290), (.111, .113, .237), "timber", WALNUT, .022, "satin", 2)
        lathe(mesh, (x, .050, .320), (x, .650, .311), ((0., .047), (.21, .044), (.59, .049), (.87, .059), (1., .069)),
              "timber", WALNUT, sides=11)
        cylinder(mesh, (x - .024, .034, .320), (x + .024, .034, .320), .034, "metal", BRASS, "satin", 12)
        _foot_pad(mesh, side * .660, -.275, .110, .070, .035)
    _pedals(mesh, .249, .120, .208)
    _case(mesh, (0., .866, .193), (.449, .022, .114), "timber", HONEY, .005, "satin", 0)
    _case(mesh, (0., .906, .160), (.421, .077, .032), "timber", WALNUT, .006, "satin", 0)


def _pc_keyboard(mesh, x, z, width, depth, y, color, dark=False, switches=()):
    """带真实空格键、留缝键帽与高低梯度的电脑键盘。"""
    keycase = DARK if dark else SAND  # 机身背衬在键缝中可见。
    _case(mesh, (x, y + .015, z), (width, .030, depth), "graphite" if dark else "porcelain", keycase, .011)
    spacing = width * .89 / 14.  # 主键区十四列。
    keyed = {(row, column): label for row, column, label in switches}  # 稀疏拆键，保留其余键帽的静态批次。
    for row in range(4):  # 上排远离操作者，机身随之渐高。
        for column in range(14):
            if row == 3 and 3 <= column <= 9:  # 留给中部长空格键。
                continue
            x_pos = x + (column - 6.5) * spacing
            z_pos = z - depth * .33 + row * depth * .211
            shade = color if (column + 2 * row) % 6 else SILVER if dark else SAND
            center = (x_pos, y + .035 - row * .0025, z_pos)  # 键帽沿自身的竖直轴下行。
            name = keyed.get((row, column))
            cap = mesh.part(name, center) if name else mesh
            _case(cap, center, (spacing - .002, .014, depth * .165),
                  "porcelain", shade, .0023, grain=2)
    center = (x - spacing * .5, y + .027, z + depth * .30)  # 空格键有单独的节奏。
    space = mesh.part("MotionComputerSpace", center) if switches else mesh
    _case(space, center, (spacing * 6.6, .014, depth * .16), "porcelain", color, .003, grain=2)


def _mouse(mesh, x, z, dark=False):
    """两键间留出滚轮槽的小鼠标。"""
    _case(mesh, (x, .023, z), (.083, .046, .104), "graphite" if dark else "porcelain", DARK if dark else IVORY, .019)
    _case(mesh, (x, .042, z + .010), (.008, .008, .048), "graphite", BLACK, .003)
    cylinder(mesh, (x - .006, .047, z + .008), (x + .006, .047, z + .008), .009,
             "rubber", SILVER if dark else DARK, sides=12)


def retro_computer(mesh):
    """一套象牙塑料复古电脑，带显像管、主机、软盘仓、键盘与鼠标。"""
    for x in (-.249, .249):  # 桌面主机支承显示器。
        for z in (-.189, .079):
            _foot_pad(mesh, x, z, .066, .057, .019)
    _case(mesh, (0., .080, -.046), (.598, .126, .392), "porcelain", SAND, .021)
    _case(mesh, (0., .084, .157), (.572, .091, .029), "porcelain", IVORY, .011)
    _case(mesh, (.096, .090, .175), (.217, .016, .007), "graphite", BLACK, .002)
    eject = mesh.part("MotionFloppyEject", (.158, .073, .176))  # 旧软驱按钮的实际落点。
    _case(eject, (.158, .073, .176), (.043, .013, .006), "porcelain", SAND, .003)
    _front_slots(mesh, -.149, .109, .173, .131, 4, .014, .003)
    _case(mesh, (.232, .056, .176), (.032, .013, .006), "porcelain", TEAL, .002)
    _case(mesh, (0., .167, -.062), (.345, .051, .252), "porcelain", SAND, .016)
    _case(mesh, (0., .360, -.098), (.539, .382, .283), "porcelain", IVORY, .037)
    _case(mesh, (0., .359, -.245), (.468, .287, .146), "porcelain", SAND, .028)
    anchor = _screen(mesh, (0., .368), SCREENS["retro_computer"], .065, SAND, .071, True)
    _case(mesh, (.161, .199, .082), (.053, .013, .007), "porcelain", TEAL, .002)
    for index in range(8):  # 管罩顶部通风，塑料外壳保留小缝。
        _case(mesh, (-.154 + index * .044, .551, -.116), (.019, .007, .081), "graphite", SMOKE, .002)
    _pc_keyboard(mesh, -.048, .277, .489, .166, 0., IVORY,
                 switches=((1, 4, "MotionRetroKeyA"), (2, 8, "MotionRetroKeyB")))
    _mouse(mesh, .273, .282)
    return {"ScreenAnchor": anchor}


def _fan_blades(mesh, x, y, z):
    """固定护网背后的五叶转子，轮廓完全留在原有风机外圈内。"""
    for blade in range(5):  # 每片转子叶片有宽外缘，转速在特写中可辨。
        angle = blade * tau / 5.
        profile = [(x + cos(angle + n) * r, y + sin(angle + n) * r)
                   for r, n in ((.014, -.12), (.049, -.14), (.051, .20), (.025, .73))]
        extrude(mesh, profile, z - .004, z, "porcelain", TEAL, "satin")


def dual_monitor_pc(mesh):
    """双屏暗青电脑，独立屏架、宽键盘和可见双风扇的立式塔箱。"""
    anchors = {}  # 两块发光面同宽高且都朝 +Z。
    for name, x in (("ScreenAnchor", -.320), ("ScreenAnchor2", .198)):
        _case(mesh, (x, .018, -.035), (.280, .036, .228), "graphite", SMOKE, .013, "satin", 0)
        _case(mesh, (x, .138, -.073), (.084, .239, .057), "metal", SILVER, .011, "satin")
        _case(mesh, (x, .342, -.069), (.508, .303, .062), "graphite", DARK, .014, "satin", 0)
        anchors[name] = _screen(mesh, (x, .344), SCREENS["dual_monitor_pc"], -.026, PETROL, .037)
        _case(mesh, (x + .204, .197, -.006), (.013, .005, .006), "porcelain", TEAL, .001)
    for z in (-.164, .083):  # 塔箱在桌面有两道独立脚垫。
        _foot_pad(mesh, .612, z, .146, .055, .021)
    _case(mesh, (.612, .244, -.035), (.225, .447, .298), "graphite", SMOKE, .021)
    _case(mesh, (.612, .250, .124), (.190, .414, .036), "graphite", BLACK, .010)
    for row, y in enumerate((.167, .295)):  # 发色护框固定，内部扇叶各绕一根轴转动。
        rotor = _speaker_driver(mesh, .612, y, .139, .061, TEAL, PETROL, f"MotionTowerFan{row}")
        _fan_blades(rotor, .612, y, .167)
        for x in (.588, .611, .635):
            _case(mesh, (x, y, .166), (.005, .074, .004), "graphite", BLACK, .001)
    _case(mesh, (.612, .409, .145), (.122, .021, .011), "metal", SILVER, .003, "satin")
    _case(mesh, (.619, .397, .153), (.021, .003, .004), "porcelain", TEAL, .001)
    _case(mesh, (.730, .244, -.041), (.019, .285, .223), "glaze", PETROL, .009, "glass")
    _case(mesh, (.742, .240, -.044), (.005, .258, .011), "porcelain", TEAL, .001, "satin")
    _pc_keyboard(mesh, -.044, .211, .626, .176, 0., SMOKE, True,
                 ((1, 6, "MotionDualKeyA"), (1, 8, "MotionDualKeyB"), (2, 10, "MotionDualKeyC")))
    _mouse(mesh, .407, .218, True)
    return anchors


def handheld_console(mesh):
    """立在旅行支架上的横向掌机，屏、方向键与圆角握把各自成型。"""
    back = _round_rect(0., .134, .446, .246, .052, 5)  # 深色四角避开太薄的长方形剪影。
    face = _round_rect(0., .137, .428, .227, .043, 5)
    extrude(mesh, back, -.085, .039, "graphite", DARK)
    extrude(mesh, face, .039, .061, "porcelain", (.53, .71, .63))
    for x in (-.176, .176):  # 两端加厚的握把与上方肩键。
        _case(mesh, (x, .133, -.033), (.107, .193, .127), "rubber", (.65, .77, .66), .034)
        _case(mesh, (x, .252, -.036), (.090, .023, .070), "porcelain", IVORY, .011)
    anchor = _screen(mesh, (0., .143), SCREENS["handheld_console"], .075, PETROL, .035)
    direction = mesh.part("MotionHandheldPad", (-.158, .131, .074))  # 十字整体绕中心跷动。
    _case(direction, (-.158, .131, .071), (.064, .017, .022), "graphite", BLACK, .006)
    _case(direction, (-.158, .131, .073), (.018, .065, .024), "graphite", BLACK, .006)
    for index, (x, y, radius, tint) in enumerate(((.173, .150, .0134, RUBY), (.149, .122, .0126, BRASS),
                                                  (.055, .053, .006, PETROL), (-.055, .053, .006, PETROL))):
        cap = mesh.part(f"MotionHandheldButton{index}", (x, y, .074)) if index < 2 else mesh
        cylinder(cap, (x, y, .064), (x, y, .086), radius, "porcelain", tint, sides=12)
    for side in (-1., 1.):  # 通风录音孔和身前两条短支承脚。
        _front_slots(mesh, side * .167, .079, .067, .044, 3, .009, .003)
        _foot_pad(mesh, side * .141, -.035, .058, .112, .020)
    _case(mesh, (0., .048, -.119), (.205, .096, .095), "graphite", BLACK, .017)
    beam(mesh, (0., .038, -.159), (0., .134, -.072), .102, .022, "metal", SILVER, .005)
    return {"ScreenAnchor": anchor}


def _speaker_cabinet(mesh, x, height, width, depth, z, big=False, woofer=None):
    """低音圆锥、顶置高音和圆角木箱，用同一部件搭配两种音响。"""
    _case(mesh, (x, .028, z), (width * 1.07, .056, depth * 1.09), "rubber", DARK, .014)
    _case(mesh, (x, height * .5 + .025, z), (width, height, depth), "timber",
          WALNUT if big else HONEY, .021, grain=1)
    front = z + depth * .5  # 前方声学面板留有木质边框。
    _case(mesh, (x, height * .53, front + .002), (width * .85, height * .89, .029), "weave", DARK, .012)
    if big:
        _speaker_driver(mesh, x, height * .31, front + .015, width * .335, PETROL, SMOKE, "MotionBassCone")
        _speaker_driver(mesh, x, height * .60, front + .015, width * .335, PETROL, SMOKE, "MotionMidCone")
    else:
        _speaker_driver(mesh, x, height * .36, front + .015, width * .330, BRASS, DARK, woofer)
    _speaker_driver(mesh, x, height * .81, front + .017, width * .161, BRASS, SMOKE)
    _case(mesh, (x, height * .116, front + .018), (width * .36, .011, .006), "metal", BRASS, .002, "satin")


def stereo(mesh):
    """可分辨的两枚书架音箱与双层收音带机组件。"""
    _speaker_cabinet(mesh, -.358, .317, .185, .219, -.039, woofer="MotionStereoLeft")
    _speaker_cabinet(mesh, .358, .317, .185, .219, -.039, woofer="MotionStereoRight")
    for x in (-.159, .159):
        _foot_pad(mesh, x, .035)
    _case(mesh, (0., .118, -.011), (.465, .197, .305), "timber", WALNUT, .020, grain=0)
    _case(mesh, (0., .118, .147), (.437, .178, .033), "metal", SILVER, .010, "satin", 0)
    _case(mesh, (-.055, .163, .169), (.261, .041, .017), "graphite", BLACK, .006)
    _case(mesh, (-.048, .165, .181), (.214, .019, .005), "glaze", (.76, .94, .47), .002, "satin")
    for index in range(9):  # 调谐刻度与一枚细游标，不使用额外贴图。
        _case(mesh, (-.139 + index * .023, .164, .184), (.002, .011, .002), "porcelain", IVORY, .0006)
    _case(mesh, (.033, .165, .186), (.004, .020, .003), "porcelain", RUBY, .001)
    _case(mesh, (-.047, .086, .168), (.226, .070, .017), "graphite", DARK, .006)
    for index, x in enumerate((-.100, .005)):  # 独立卷带轴通过一对深色刻槽显出转动。
        reel = mesh.part(f"MotionTapeReel{index}", (x, .086, .178))
        cylinder(reel, (x, .086, .172), (x, .086, .180), .0165, "metal", SILVER, "satin", 10)
        cylinder(reel, (x, .086, .181), (x, .086, .185), .007, "graphite", BLACK, sides=10)
        for side in (-1., 1.):
            _case(reel, (x + side * .010, .086, .181), (.004, .007, .002), "graphite", DARK, .0007)
    _dial(mesh, .153, .157, .167, .034, BRASS, .019, "MotionStereoVolume")
    for index in range(3):
        center = (.113 + index * .035, .071, .170)
        button = mesh.part("MotionStereoPlay", center) if index == 0 else mesh
        _case(button, center, (.024, .018, .020), "porcelain", SAND, .004)
    _front_slots(mesh, 0., .214, .147, .260, 2, .006, .003)


def floor_speaker(mesh):
    """高箱体的独立落地音箱，双低音单元与木质侧贴。"""
    _speaker_cabinet(mesh, 0., 1.069, .322, .337, -.039, True)
    _case(mesh, (0., .984, .134), (.173, .021, .016), "metal", SILVER, .005, "satin")
    for side in (-1, 1):  # 外露的窄木饰边由踢脚基座延伸至高音顶罩。
        _case(mesh, (side * .153, .546, .118), (.020, 1.007, .046), "timber", HONEY, .006)
    _case(mesh, (0., .108, -.210), (.134, .082, .018), "graphite", BLACK, .008)
    for x in (-.032, .032):
        cylinder(mesh, (x, .111, -.214), (x, .111, -.233), .0115, "metal", BRASS, "satin", 12)


def _horn_shell(mesh, start, end):
    """有喉管和真实开口的喇叭，花瓣形边唇朝前上方。"""
    axis = unit(sub(end, start))  # 轴线连接细管与外张喇叭口。
    u = unit(cross(axis, (0., 1., 0.)))  # 与轴相交的水平切线。
    v = cross(axis, u)
    steps = ((0., .024), (.16, .024), (.34, .032), (.54, .053), (.69, .080),
             (.81, .111), (.90, .146), (.967, .178), (1., .186))
    sections = []  # 内外喇叭壁共用曲线，各有不同的反照率。
    count = 32
    for surface in (0., .008):
        rings = []
        for along, radius in steps:
            center = add(start, mul(sub(end, start), along))
            ring = []
            for side in range(count):
                a = side * tau / count
                fluting = .0067 * along**4 * cos(a * 7)  # 靠近卷口才出现七条冲压波纹。
                radial = add(mul(u, cos(a)), mul(v, sin(a)))
                ring.append(add(center, mul(radial, radius - surface + fluting)))
            rings.append(ring)
        sections.append(rings)
    for skin, rings in enumerate(sections):
        color = BRASS if skin == 0 else (.77, .51, .22)
        for band, (a, b) in enumerate(zip(rings, rings[1:])):
            pole = add(start, mul(sub(end, start), steps[band][0]))
            for side in range(count):
                next_side = (side + 1) % count
                outward = sub(a[side], pole)
                mesh.face((a[side], a[next_side], b[next_side], b[side]), outward if skin == 0 else mul(outward, -1.),
                          "metal", ((side / count, band / 9), (next_side / count, band / 9),
                                    (next_side / count, (band + 1) / 9), (side / count, (band + 1) / 9)),
                          color, "satin")
    outside, inside = sections[0][-1], sections[1][-1]  # 单独的窄亮面使口缘确实有厚度。
    for side in range(count):
        next_side = (side + 1) % count
        mesh.face((outside[side], outside[next_side], inside[next_side], inside[side]), axis,
                  "metal", tint=(1., .88, .58), material="satin")
    cylinder(mesh, start, add(start, mul(axis, .009)), .019, "graphite", BLACK, sides=12)


def gramophone(mesh):
    """唱片、斜音臂、发条柄和可看见内壁的黄铜留声喇叭。"""
    _case(mesh, (0., .028, 0.), (.571, .056, .479), "timber", PIANO, .017, grain=0)
    _case(mesh, (0., .120, 0.), (.527, .174, .431), "timber", WALNUT, .023, grain=0)
    _case(mesh, (0., .205, 0.), (.564, .045, .459), "timber", HONEY, .011, "satin", 0)
    x, z = -.055, .009  # 转盘偏向左侧，为立式喇叭与发条留空。
    platter = mesh.part("MotionRecordPlatter", (x, .246, z))  # 唱片、铝盘与轴心一并旋转。
    cylinder(platter, (x, .220, z), (x, .247, z), .170, "metal", BRASS, "satin", 26)
    cylinder(platter, (x, .246, z), (x, .253, z), .160, "rubber", DARK, "satin", 28)
    for radius in (.094, .109, .125, .140, .151):  # 浅浮雕唱片沟纹与铜片中轴。
        _turned_rim(platter, (x, z), ((.2525, radius), (.254, radius), (.254, radius - .0012),
                                     (.2525, radius - .0012)), "graphite", SMOKE, 28, "y")
    cylinder(platter, (x, .253, z), (x, .256, z), .068, "porcelain", TEAL, sides=22)
    cylinder(platter, (x, .256, z), (x, .269, z), .008, "metal", BRASS, "satin", 10)
    _case(platter, (x + .032, .257, z + .013), (.047, .002, .009), "porcelain", IVORY, .0006)
    _case(platter, (x + .030, .257, z + .026), (.030, .002, .004), "porcelain", IVORY, .0006)
    for start, end in (((.193, .226, -.081), (.193, .329, -.092)),
                       ((.193, .329, -.092), (.171, .407, -.107)),
                       ((.171, .407, -.107), (.118, .438, -.090))):
        cylinder(mesh, start, end, .022, "metal", BRASS, "satin", 14)
    _horn_shell(mesh, (.118, .438, -.090), (-.114, .584, .153))
    cylinder(mesh, (.183, .228, -.113), (.183, .311, -.113), .019, "metal", BRASS, "satin", 12)
    arm = mesh.part("MotionTonearm", (.183, .311, -.113))  # 唱臂绕固定支柱落向唱片。
    cylinder(arm, (.183, .313, -.113), (.035, .309, -.021), .010, "metal", BRASS, "satin", 10)
    cylinder(arm, (.035, .309, -.021), (.014, .262, -.007), .008, "metal", SILVER, "satin", 10)
    crank = mesh.part("MotionWindingCrank", (.245, .133, .058))  # 发条柄沿真实的机侧轴转动。
    cylinder(crank, (.245, .133, .058), (.311, .135, .058), .013, "metal", BRASS, "satin", 12)
    cylinder(crank, (.310, .135, .057), (.322, .178, .107), .010, "metal", BRASS, "satin", 10)
    cylinder(crank, (.322, .178, .107), (.363, .179, .109), .016, "timber", PIANO, sides=11)
    _case(mesh, (.120, .127, .221), (.139, .041, .014), "metal", BRASS, .006, "satin")


def projector(mesh):
    """负 Z 出光的老式投影仪，底座厚实，机身有镜筒、把手和循环散热口。"""
    for x in (-.182, .182):
        for z in (-.112, .100):
            _foot_pad(mesh, x, z, .067, .070, .021)
    _case(mesh, (0., .103, .014), (.491, .165, .305), "porcelain", IVORY, .029)
    _case(mesh, (0., .173, .023), (.478, .029, .284), "porcelain", TEAL, .009, "satin", 0)
    _case(mesh, (-.039, .096, .174), (.333, .093, .024), "weave", SMOKE, .007)
    _front_slots(mesh, -.054, .128, .189, .244, 5, .013, .0035)
    _dial(mesh, .181, .105, .176, .018, BRASS)
    x, y = .139, .134  # 偏侧的镜头即使从把手一侧也露出玻璃与外环。
    lens = mesh.part("MotionProjectorFocus", (x, y, -.193))  # 镜筒调焦沿负 Z 伸出，投影平面的锚点保持原位。
    lathe(lens, (x, y, -.228), (x, y, -.132),
          ((0., .085), (.17, .084), (.27, .078), (.46, .082), (.71, .076), (1., .070)),
          "metal", DARK, "satin", 27)
    _turned_rim(lens, (x, y), ((-.229, .067), (-.231, .082), (-.241, .079),
                              (-.243, .070), (-.238, .063)), "metal", BRASS, 24)
    cylinder(lens, (x, y, -.236), (x, y, -.229), .065, "glaze", (.62, .85, .93), "glass", 27)
    for x_pos in (-.135, .074):  # 与水平方向一致的提手保留中间通孔。
        _case(mesh, (x_pos, .216, .038), (.028, .071, .046), "metal", BRASS, .007, "satin")
    _case(mesh, (-.031, .248, .038), (.241, .031, .047), "graphite", DARK, .010)
    switch = mesh.part("MotionProjectorSwitch", (-.116, .190, .119))  # 顶部按钮沿壳体按下。
    _case(switch, (-.116, .190, .119), (.054, .013, .021), "porcelain", RUBY, .004)
    for index in range(6):
        _case(mesh, (-.208 + index * .031, .193, -.050), (.017, .007, .060), "graphite", SMOKE, .002)
    return {"ScreenAnchor": (0., .624, -.682)}


def _profile_shell(mesh, outline, low, high, tint, finish="timber", bevel=.014, axis="z",
                   center=(0., 0.), cap_tint=None):
    """用包围盒中心收分三角化的鼓面。用于有内凹腰部的琴身和轮廓不对称的钢琴。"""
    mid_x, mid_y = center  # 各轮廓绕位于星形内部的点收分。
    xy0, xy1 = tuple(min(row[k] for row in outline) for k in (0, 1)), tuple(max(row[k] for row in outline) for k in (0, 1))
    width, height = sub(xy1, xy0)
    inset = min(.065, 2. * bevel / min(width, height))
    sign = 1. if sum(u * outline[(i + 1) % len(outline)][1] - v * outline[(i + 1) % len(outline)][0]
                     for i, (u, v) in enumerate(outline)) > 0. else -1.

    def position(u, v, depth):
        return (u, v, depth) if axis == "z" else (u, depth, v)

    def uv(u, v):
        return ((u - xy0[0]) / width, 1. - (v - xy0[1]) / height)

    levels = ((low, 1. - inset), (low + bevel, 1.), (high - bevel, 1.), (high, 1. - inset))
    rings = [[(mid_x + (u - mid_x) * factor, mid_y + (v - mid_y) * factor, depth) for u, v in outline]
             for depth, factor in levels]
    shades = (.77, .90, 1.)  # 侧壳靠底端较暗，近上盖过渡为主体漆色。
    for layer, (start, end) in enumerate(zip(rings, rings[1:])):
        for index, (u, v) in enumerate(outline):  # 外缘两层倒角和中间实厚侧板。
            other = (index + 1) % len(outline)
            direction = ((outline[other][1] - v) * sign, (u - outline[other][0]) * sign)
            segment = (start[index], start[other], end[other], end[index])
            panel_color = mul(tint, shades[layer])
            mesh.face(tuple(position(*point) for point in segment), position(*direction, 0.), finish,
                      ((index / len(outline), 1.), (other / len(outline), 1.),
                       (other / len(outline), 0.), (index / len(outline), 0.)), panel_color, "satin")
    for cap, points in ((-1., rings[0]), (1., rings[-1])):
        depth = points[0][2]  # 一整个背盖或面板都落在本截面的平面。
        pivot = (mid_x, mid_y, depth)
        color = tint if cap < 0. or cap_tint is None else cap_tint
        for index, point in enumerate(points):  # 由内部中心扇出，不跨过琴腰的凹边。
            trio = (pivot, point, points[(index + 1) % len(points)])
            mesh.face(tuple(position(*value) for value in trio), position(0., 0., cap), finish,
                      tuple(uv(u, v) for u, v, _ in trio), color, "satin")


def _add_rolled(mesh, tool, x, y, angle):
    """将 [tool] 的琴盖绕左侧铰链转开，顶点和法线保持同一旋转。"""
    c, s = cos(angle), sin(angle)
    for slot, (vertices, indices) in tool.surfaces.items():
        output, triangles = mesh.surfaces.setdefault(slot, ([], []))
        start = len(output)  # 新琴盖并入现有材质槽，不增加活动部件。
        output.extend((x + (px - x) * c - (py - y) * s, y + (px - x) * s + (py - y) * c, z,
                       nx * c - ny * s, nx * s + ny * c, nz, *paint)
                      for px, py, z, nx, ny, nz, *paint in vertices)
        triangles.extend(start + index for index in indices)


def grand_piano(mesh):
    """雕有三条腿、打开的大漆琴盖、可见音板与弦线的三角钢琴。"""
    outline = ((-.687, .575), (-.743, .505), (-.744, -.307), (-.729, -.650), (-.659, -.853),
               (-.532, -.959), (-.374, -.995), (-.194, -.969), (-.033, -.866), (.066, -.714),
               (.153, -.509), (.286, -.328), (.466, -.201), (.621, -.151), (.712, -.039),
               (.748, .134), (.747, .497), (.677, .575))  # XZ 翼形的低音尾和高音曲腰。
    _profile_shell(mesh, outline, .733, .917, PIANO, bevel=.024, axis="y", center=(-.16, -.12))
    inset = tuple((-.15 + (x + .15) * .939, -.12 + (z + .12) * .937) for x, z in outline)  # 音板嵌于木壳内。
    _profile_shell(mesh, inset, .918, .953, HONEY, bevel=.008, axis="y", center=(-.16, -.12),
                   cap_tint=(.96, .78, .49))
    for line in range(26):  # 可见的弦段朝窄尾汇拢，使用连续铜色高光。
        start_x = -.59 + line * .043  # 靠近琴键的挂点。
        end_x = -.55 + line * .026
        end_z = -.768 + line * .031
        cylinder(mesh, (start_x, .963 + (line % 3) * .002, .481), (end_x, .971, end_z),
                 .0023 if line < 13 else .0017, "metal", BRASS if line < 10 else SILVER, "satin", 5)
    beam(mesh, (-.624, .958, -.598), (.624, .958, .448), .036, .013, "timber", WALNUT, .005, axis=(0., 1., 0.))
    _case(mesh, (0., .711, .637), (1.509, .146, .291), "timber", PIANO, .021, "satin", 0)
    _case(mesh, (0., .786, .681), (1.300, .017, .222), "graphite", BLACK, .009)
    _piano_keys(mesh, -.622, 1.244, 52, .791, .793, .198, phrase=PIANO_PHRASE)
    _case(mesh, (0., .824, .588), (1.300, .039, .031), "timber", PIANO, .008, "satin", 0)
    for x, z in ((-.637, .565), (.637, .565), (-.365, -.749)):  # 三脚与带小轮的铜脚杯。
        lathe(mesh, (x, .050, z), (x, .746, z), ((0., .035), (.18, .041), (.66, .055), (.84, .083), (1., .098)),
              "timber", WALNUT, sides=11)
        cylinder(mesh, (x - .022, .034, z), (x + .022, .034, z), .034, "metal", BRASS, "satin", 13)
    for side in (-1., 1.):  # 踏板下方两根支撑件。
        x = side * .096
        beam(mesh, (x, .127, .231), (x * 1.07, .653, .336), .043, .043, "timber", PIANO, .005)
    _pedals(mesh, .244, .122, .256)
    lid = Mesh()  # 琴盖与底壳同样有可见的纹理端部和宽倒边。
    _profile_shell(lid, outline, .977, 1.017, PIANO, bevel=.010, axis="y", center=(-.16, -.12),
                   cap_tint=(.57, .38, .29))
    _add_rolled(mesh, lid, -.736, .978, .502)
    beam(mesh, (.351, .918, -.068), (.333, 1.566, -.034), .019, .021, "metal", BRASS, .004)
    _case(mesh, (-.711, .964, -.094), (.035, .024, .587), "metal", BRASS, .004, "satin", 2)
    _case(mesh, (0., .880, .546), (.483, .064, .054), "timber", WALNUT, .009, "satin", 0)


def _instrument_stand(mesh, span, shelf, depth):
    """独立软垫琴架。木琴下缘落在两支托叉上。"""
    for side in (-1., 1.):
        x = side * span * .52
        _case(mesh, (x, .023, depth * .17), (.042, .046, depth * .92), "rubber", DARK, .008)
        beam(mesh, (x, .031, depth * .36), (x * .71, shelf - .003, .028), .027, .026,
             "metal", SMOKE, .005)
        _case(mesh, (x * .76, shelf, .057), (.062, .026, .075), "rubber", DARK, .009)
        beam(mesh, (x * .83, .041, -depth * .162), (x * .53, shelf + .285, -.068), .029, .027,
             "graphite", DARK, .005)
    _case(mesh, (0., shelf + .277, -.066), (span * .72, .034, .034), "rubber", DARK, .009)


def _symmetry(right):
    """由半身纵剖面生成左右对称的琴头、琴腰。"""
    return tuple(right) + tuple((-x, y) for x, y in reversed(right) if x > .0001)


# 选中弦的编号和拨片抵达时间。分段点位于弦桥到弦枕的有效弦长上。
ACOUSTIC_STRUM = ((1, .00), (2, .022), (3, .068), (4, .114), (5, .16))
ELECTRIC_STRUM = ((0, .00), (1, .221), (2, .461), (3, .701))
STRING_PLUCK = .34


def _string_part(index, end):
    """桥侧与弦枕侧分别绕固定端点振动。"""
    return f"MotionString{index}{end}"


def _guitar_neck(mesh, lower, upper, bridge_y, head_y, strings=6, maple=False, inline=False, strum=()):
    """品丝、弦和弦钮共享的制作方法，可切换枫木琴颈与单侧弦钮。"""
    _case(mesh, (0., (lower + upper) * .5, -.009), (.057, upper - lower + .020, .064), "timber",
          HONEY if maple else WALNUT, .010)
    profile = ((-.034, lower), (.034, lower), (.026, upper), (-.026, upper))  # 指板向弦枕略收窄。
    extrude(mesh, profile, .024, .046, "timber", (.35, .30, .25) if not maple else HONEY, "satin")
    for fret in range(15):  # 向琴身的一端品距逐步缩小。
        t = ((1. - .943874**fret) / (1. - .943874**14))
        y = upper - .012 - (upper - lower - .019) * t
        radius = .023 + .008 * t
        cylinder(mesh, (-radius, y, .0468), (radius, y, .0468), .0014, "metal", SILVER, "satin", 5)
        if fret in (3, 5, 7, 9, 12):
            cylinder(mesh, (0., y + .005, .0461), (0., y + .005, .0477), .0036, "porcelain", IVORY, sides=8)
    head = ((-.029, upper - .003), (.031, upper - .003), (.043, head_y - .011), (.032, head_y),
            (-.040, head_y), (-.061 if inline else -.043, head_y - .012))  # 一边排列弦钮的琴头较宽。
    _profile_shell(mesh, head, -.031, .043, HONEY if maple else WALNUT, bevel=.009,
                   center=(0., (upper + head_y) * .5))
    _case(mesh, (0., upper + .002, .048), (.056, .008, .007), "porcelain", IVORY, .0017)
    plucked = {index for index, _ in strum}
    for i in range(strings):  # 每根弦扣在自己的一枚金属弦钮上。
        side = -1. if inline or i < strings // 2 else 1.
        group = i if inline else i % (strings // 2)
        peg_y = upper + .018 + group * (.016 if inline else .026)
        at = (i - (strings - 1) * .5) * .008
        peg_x = side * .036
        cylinder(mesh, (peg_x, peg_y, .032), (peg_x, peg_y, .056), .0064, "metal", SILVER, "satin", 9)
        cylinder(mesh, (peg_x, peg_y, .015), (side * .067, peg_y, .015), .0046, "metal", SILVER, "satin", 8)
        _case(mesh, (side * .068, peg_y, .015), (.014, .011, .017), "porcelain", IVORY, .005)
        wire = .00073 if i < 3 else .00048
        bridge = (at * 1.29, bridge_y, .086)
        nut = (at, upper + .003, .053)
        if i in plucked:
            meeting = add(bridge, mul(sub(nut, bridge), STRING_PLUCK))  # 拨弦位置是振幅最大、两段相接的一点。
            lower_wire = mesh.part(_string_part(i, "Bridge"), bridge)
            upper_wire = mesh.part(_string_part(i, "Nut"), nut)
            cylinder(lower_wire, bridge, meeting, wire, "metal", SILVER, "satin", 5)
            cylinder(upper_wire, meeting, nut, wire, "metal", SILVER, "satin", 5)
        else:
            cylinder(mesh, bridge, nut, wire, "metal", SILVER, "satin", 5)
        cylinder(mesh, nut, (peg_x, peg_y, .054), wire, "metal", SILVER, "satin", 5)


def acoustic_guitar(mesh):
    """蜂蜜木面的六弦木吉他，带独立声孔、镶边、金属丝弦和架子。"""
    right = ((0., .134), (.076, .145), (.132, .176), (.171, .224), (.183, .277), (.174, .325),
             (.145, .370), (.114, .399), (.103, .429), (.110, .456), (.132, .492), (.135, .531),
             (.118, .569), (.085, .595), (.041, .609), (0., .614))
    outline = _symmetry(right)
    _instrument_stand(mesh, .326, .134, .262)
    _profile_shell(mesh, outline, -.070, .069, WALNUT, bevel=.014, center=(0., .398), cap_tint=HONEY)
    inlay = tuple((x * .947, .394 + (y - .394) * .969) for x, y in outline)  # 贴合外侧的细暖白皮条。
    _profile_shell(mesh, inlay, .065, .075, IVORY, bevel=.003, center=(0., .398))
    top = tuple((x * .975, .394 + (y - .394) * .977) for x, y in inlay)
    _profile_shell(mesh, top, .071, .079, (.98, .77, .51), bevel=.0027, center=(0., .398))
    cylinder(mesh, (0., .451, .079), (0., .451, .082), .053, "graphite", BLACK, sides=26)
    _turned_rim(mesh, (0., .451), ((.080, .058), (.082, .060), (.084, .058), (.083, .053)),
                "metal", BRASS, 26)
    _turned_rim(mesh, (0., .451), ((.079, .064), (.082, .065), (.082, .063)), "timber", WALNUT, 26)
    _case(mesh, (0., .293, .083), (.110, .034, .014), "timber", PIANO, .006, "satin", 0)
    _case(mesh, (0., .304, .091), (.072, .005, .006), "porcelain", IVORY, .0013)
    for index in range(6):  # 琴码上的六枚弦钉。
        x = (index - 2.5) * .011
        cylinder(mesh, (x, .286, .089), (x, .286, .094), .0036, "porcelain", IVORY, sides=8)
    guard = ((.075, .342), (.100, .371), (.117, .413), (.106, .449), (.081, .431), (.072, .393), (.052, .358))
    extrude(mesh, guard, .079, .081, "timber", (.45, .29, .25), "satin")
    _guitar_neck(mesh, .526, .928, .302, 1.046, strum=ACOUSTIC_STRUM)


def electric_guitar(mesh):
    """海绿双缺角电吉他，拾音器、护板、弦桥与复古旋钮清晰可见。"""
    outline = ((-.014, .139), (.087, .151), (.151, .183), (.176, .223), (.181, .272), (.164, .328),
               (.129, .370), (.106, .422), (.124, .470), (.078, .513), (.053, .510), (.051, .459),
               (.013, .440), (-.034, .456), (-.059, .521), (-.080, .558), (-.128, .547), (-.145, .508),
               (-.147, .454), (-.131, .408), (-.147, .366), (-.177, .324), (-.183, .268), (-.173, .219),
               (-.143, .180), (-.084, .152))
    _instrument_stand(mesh, .334, .141, .232)
    _profile_shell(mesh, outline, -.052, .064, TEAL, "porcelain", .011, center=(0., .337),
                   cap_tint=(.38, .79, .71))
    shield = ((-.088, .211), (.115, .236), (.136, .274), (.110, .309), (.071, .386),
              (.024, .425), (-.029, .431), (-.074, .393), (-.094, .327))  # 偏转护板围住两枚拾音器。
    _profile_shell(mesh, shield, .060, .072, IVORY, "porcelain", .003, center=(0., .330))
    for y in (.330, .377):  # 双线圈各有一排螺柱。
        _case(mesh, (0., y, .074), (.121, .032, .016), "graphite", BLACK, .004)
        for index in range(6):
            x = (index - 2.5) * .016
            cylinder(mesh, (x, y, .079), (x, y, .086), .0035, "metal", SILVER, "satin", 7)
    _case(mesh, (0., .268, .078), (.109, .030, .025), "metal", SILVER, .006, "satin", 0)
    for index, (x, y) in enumerate(((.094, .277), (.113, .238), (.083, .223))):
        _dial(mesh, x, y, .072, .009, BRASS, .009, "MotionGuitarVolume" if index == 0 else None)
    _guitar_neck(mesh, .412, .875, .272, .996, maple=True, inline=True, strum=ELECTRIC_STRUM)


def violin(mesh):
    """枫木小提琴和随琴架站立的弓，留出 F 孔、琴桥、腮托和旋头。"""
    right = ((0., .176), (.054, .181), (.099, .209), (.124, .253), (.121, .294), (.096, .320),
             (.074, .342), (.073, .374), (.091, .411), (.098, .449), (.078, .489), (.039, .508), (0., .515))
    outline = _symmetry(right)
    _instrument_stand(mesh, .206, .175, .182)
    _profile_shell(mesh, outline, -.054, .053, WALNUT, bevel=.012, center=(0., .349), cap_tint=HONEY)
    lid = tuple((x * .911, .347 + (y - .347) * .953) for x, y in outline)  # 枫木圆拱通过较小的上层轮廓形成。
    _profile_shell(mesh, lid, .049, .059, HONEY, bevel=.004, center=(0., .349))
    for side in (-1., 1.):  # F 孔用若干深色相连细段形成弯曲轮廓。
        stroke = ((side * .074, .315, .060), (side * .057, .335, .060), (side * .060, .365, .061),
                  (side * .051, .388, .061))
        for start, end in zip(stroke, stroke[1:]):
            beam(mesh, start, end, .008, .003, "graphite", BLACK, .001)
        for x, y, z in (stroke[0], stroke[-1]):
            cylinder(mesh, (x, y, z), (x, y, z + .002), .007, "graphite", BLACK, sides=10)
    bridge = ((-.044, .347), (-.033, .358), (-.018, .370), (.018, .370), (.033, .358), (.044, .347))
    extrude(mesh, bridge, .058, .090, "timber", IVORY, "satin")
    _case(mesh, (0., .549, -.006), (.039, .187, .055), "timber", HONEY, .007)
    board = ((-.030, .405), (.030, .405), (.016, .674), (-.016, .674))  # 指板无品丝，桥弦在它上方连贯。
    extrude(mesh, board, .042, .063, "graphite", BLACK, "satin")
    tail = ((-.031, .217), (.032, .217), (.023, .264), (.012, .300), (-.012, .300), (-.024, .264))
    extrude(mesh, tail, .047, .071, "graphite", DARK, "satin")
    _case(mesh, (-.050, .220, .053), (.085, .053, .031), "graphite", BLACK, .012)
    _case(mesh, (0., .682, -.001), (.055, .102, .052), "timber", WALNUT, .012)
    cylinder(mesh, (-.038, .728, .014), (.038, .728, .014), .028, "timber", HONEY, sides=16)
    cylinder(mesh, (-.042, .728, .014), (.042, .728, .014), .012, "timber", WALNUT, sides=14)
    for i in range(4):  # 四枚弦钮互相错开且连向弓桥。
        x = (i - 1.5) * .012
        y = .646 + i * .018
        sign = -1. if i % 2 else 1.
        cylinder(mesh, (0., y, .014), (sign * .045, y, .014), .006, "timber", PIANO, sides=8)
        cylinder(mesh, (x, .283, .072), (x * .89, .353, .094), .0009, "metal", SILVER, "satin", 5)
        cylinder(mesh, (x * .89, .353, .094), (x * .68, .672, .069), .0009, "metal", SILVER, "satin", 5)
    bow = mesh.part("MotionViolinBow", (.163, .364, .047))  # 弓杆、马尾及弓根一起向琴桥送弓。
    for start, end in (((.149, .020, .057), (.154, .246, .045)), ((.154, .246, .045), (.169, .491, .041)),
                       ((.169, .491, .041), (.187, .793, .031))):  # 薄弓杆略有向后弧度。
        cylinder(bow, start, end, .0051, "timber", WALNUT, sides=9)
    cylinder(bow, (.149, .047, .064), (.184, .790, .047), .0022, "porcelain", IVORY, sides=7)
    _case(bow, (.151, .061, .061), (.020, .056, .022), "graphite", BLACK, .006)


def _open_drum_hoop(mesh, center, axis, u, v, radius):
    """实体筒圈留出鼓皮行程，并保留旧圆箍的外轮廓。"""
    sections = ((-.008, .92115), (-.00512, 1.035), (.01312, 1.035), (.016, .92115),
                (.014, .903), (-.007, .903))  # 里沿转回鼓面下方，形成实际通孔。
    sides = 18
    directions = [add(mul(u, cos(i * tau / sides)), mul(v, sin(i * tau / sides))) for i in range(sides)]
    rounds = [[add(add(center, mul(axis, along)), mul(radial, ratio * radius)) for radial in directions]
              for along, ratio in sections]
    for row, (lower, upper) in enumerate(zip(rounds, rounds[1:] + rounds[:1])):
        along, radial = sections[row]
        next_along, next_radial = sections[(row + 1) % len(sections)]
        for i, direction in enumerate(directions):
            j = (i + 1) % sides
            normal = add(mul(direction, next_along - along), mul(axis, radial - next_radial))
            mesh.face((lower[i], lower[j], upper[j], upper[i]), normal, "metal",
                      ((i / sides, .0), ((i + 1) / sides, .0), ((i + 1) / sides, 1.), (i / sides, 1.)),
                      SILVER, "satin")


def _drum(mesh, start, end, radius, color, motion=None):
    """鼓皮、双鼓箍、上紧螺柱与实厚木鼓腔共用一根轴。"""
    direction = unit(sub(end, start))  # 鼓架可倾斜，每个零件保持同一轴线。
    u = unit(cross(direction, (1., 0., 0.)))  # 机架平面上的正交半径。
    v = cross(direction, u)
    cylinder(mesh, start, end, radius, "porcelain", color, sides=18)
    for place, normal in ((start, mul(direction, -1.)), (end, direction)):
        skin = mesh
        if motion and place == end:
            _open_drum_hoop(mesh, place, normal, u, v, radius)
            skin = mesh.part(motion, place)  # 前鼓皮内移时，固定圈不会盖住鼓皮。
        else:
            cylinder(mesh, add(place, mul(normal, -.008)), add(place, mul(normal, .016)),
                     radius * 1.035, "metal", SILVER, "satin", 18)
        cylinder(skin, add(place, mul(normal, .014)), add(place, mul(normal, .018)),
                 radius * .915, "porcelain", IVORY, sides=16)
    for lug in range(8):  # 沿鼓筒一圈排列的拉杆，从脚架外仍可见。
        angle = lug * tau / 8
        offset = mul(add(mul(u, cos(angle)), mul(v, sin(angle))), radius + .007)
        first, last = add(start, offset), add(end, offset)
        beam(mesh, add(first, mul(direction, .016)), add(last, mul(direction, -.016)), .007, .007,
             "metal", SILVER, 0., axis=u)
        for hub in (add(first, mul(direction, .043)), add(last, mul(direction, -.043))):
            _case(mesh, hub, (.018, .021, .018), "graphite", BLACK, 0.)


def _tripod(mesh, x, z, y, reach=.105):
    """带锁环、三条支脚及橡胶端帽的通用鼓架。"""
    cylinder(mesh, (x, .088, z), (x, y - .021, z), .015, "metal", SILVER, "satin", 12)
    cylinder(mesh, (x, y - .196, z), (x, y + .036, z), .010, "metal", BRASS, "satin", 12)
    cylinder(mesh, (x, .207, z), (x, .241, z), .026, "metal", SILVER, "satin", 12)
    for angle in (pi * .48, pi * 1.145, pi * 1.815):  # 张开三边，所有橡胶脚都贴地。
        x_end, z_end = x + cos(angle) * reach, z + sin(angle) * reach
        beam(mesh, (x, .194, z), (x_end, .027, z_end), .022, .025, "metal", SILVER, .005)
        _foot_pad(mesh, x_end, z_end, .041, .043, .030)


def _cymbal(mesh, x, y, z, radius, color=BRASS, motion=None):
    """碟形薄金属带中心钟和多道车削亮边。"""
    top = [(y, radius), (y + radius * .030, radius * .86), (y + radius * .070, radius * .57),
           (y + radius * .105, radius * .34), (y + radius * .218, radius * .17),
           (y + radius * .238, radius * .052)]
    bottom = [(level - .0039, r) for level, r in reversed(top)]
    plate = mesh.part(motion, (x, y + radius * .209, z)) if motion else mesh  # 铍片绕固定支杆顶端摆。
    _turned_rim(plate, (x, z), tuple(top + bottom), "metal", color, 24, "y")
    for fraction in (.59, .77, .89):  # 较细的压纹随盘片升高。
        r = radius * fraction
        level = y + radius * (.1315 - .126 * fraction)
        _turned_rim(plate, (x, z), ((level, r), (level + .0011, r), (level + .0011, r - .0012)),
                    "metal", (1., .84, .44), 22, "y", closed=False)
    cylinder(mesh, (x, y + radius * .16, z), (x, y + radius * .28, z), .015, "rubber", DARK, sides=10)


def drum_kit(mesh):
    """混合鼓皮、大小通鼓、踏镲和三脚支承的海绿色原声鼓组。"""
    _drum(mesh, (0., .335, -.215), (0., .335, .203), .306, PETROL, "MotionKickHead")  # 前方低音大鼓。
    for sign in (-1., 1.):  # 底鼓定位支脚与上方短通鼓架。
        beam(mesh, (sign * .251, .217, .068), (sign * .357, .028, .164), .026, .024,
             "metal", SILVER, .004)
        _foot_pad(mesh, sign * .357, .164, .057, .056, .031)
        cylinder(mesh, (sign * .094, .513, -.045), (sign * .163, .759, .022), .013,
                 "metal", SILVER, "satin", 11)
    _drum(mesh, (-.163, .655, -.004), (-.181, .875, .054), .135, TEAL, "MotionHighTom")
    _drum(mesh, (.162, .625, -.011), (.171, .868, .054), .153, TEAL, "MotionMiddleTom")
    _tripod(mesh, -.479, .122, .559, .126)
    _drum(mesh, (-.479, .540, .121), (-.475, .656, .143), .158, SAND, "MotionSnareHead")
    _drum(mesh, (.478, .255, .012), (.478, .590, .012), .214, PETROL, "MotionFloorTom")
    for angle in (0., tau / 3, 2. * tau / 3):
        x, z = .478 + .219 * cos(angle), .012 + .219 * sin(angle)
        beam(mesh, (x, .399, z), (x + .04 * cos(angle), .019, z + .04 * sin(angle)), .026, .025,
             "metal", SILVER, .004)
        _foot_pad(mesh, x + .04 * cos(angle), z + .04 * sin(angle), .040, .044, .026)
    for x, y, z, radius, motion in ((-.610, 1.074, -.025, .179, "MotionCrash"),
                                      (-.366, .849, .334, .131, None),
                                      (.494, 1.089, -.234, .214, "MotionRide")):
        _tripod(mesh, x, z, y, .134)
        _cymbal(mesh, x, y, z, radius, motion=motion)
    _cymbal(mesh, -.366, .866, .334, .134, (1., .86, .55), "MotionHiHat")  # 上镲合向固定下镲。
    _case(mesh, (0., .023, -.299), (.121, .046, .166), "graphite", DARK, .009)
    pedal = mesh.part("MotionKickPedal", (0., .023, -.379))  # 底鼓踏板绕下端铰链压下。
    beam(pedal, (0., .023, -.379), (0., .070, -.247), .075, .014, "metal", SILVER, .004)
    cylinder(mesh, (0., .072, -.233), (0., .212, -.228), .007, "metal", BRASS, "satin", 10)
    for hand, x in enumerate((-.516, -.443)):  # 鼓棒握端抬起后回到鼓皮，左右交错。
        stick = mesh.part(f"MotionDrumStick{hand}", (x + .029, .679, .235))
        cylinder(stick, (x, .677, .028), (x + .029, .679, .235), .005, "timber", HONEY, sides=9)


def electronic_keyboard(mesh):
    """双斜架上的六十一键电子琴，有扬声器孔列和控制台。"""
    for x in (-.429, .429):  # 左右两个脚杆朝前后延伸。
        _case(mesh, (x, .021, -.025), (.083, .042, .431), "rubber", DARK, .015)
        _case(mesh, (x, .711, -.031), (.075, .048, .404), "graphite", BLACK, .007)
    for z in (-.134, .112):
        beam(mesh, (-.429, .044, z), (.408, .718, z), .055, .040, "metal", SILVER, .010)
        beam(mesh, (.429, .044, z), (-.408, .718, z), .055, .040, "graphite", DARK, .010)
    cylinder(mesh, (0., .378, -.159), (0., .378, .147), .028,
             "metal", BRASS, "satin", 14)
    _case(mesh, (0., .762, .022), (1.217, .135, .397), "graphite", DARK, .023, "satin", 0)
    _case(mesh, (0., .827, -.086), (1.151, .041, .160), "porcelain", PETROL, .010)
    _case(mesh, (0., .827, .102), (1.146, .017, .228), "rubber", BLACK, .004)
    _piano_keys(mesh, -.552, 1.104, 36, .837, .218, .209, 0, KEYBOARD_PHRASE)
    for side in (-1., 1.):  # 左右端音箱都保留孔列，防止俯视上只见黑板。
        x = side * .457
        _case(mesh, (x, .853, -.080), (.155, .013, .091), "weave", DARK, .004)
        for groove in range(5):
            _case(mesh, (x, .861, -.115 + groove * .016), (.114, .003, .003), "graphite", BLACK, .001)
    _case(mesh, (0., .852, -.097), (.174, .013, .054), "graphite", BLACK, .004)
    _case(mesh, (0., .861, -.097), (.146, .008, .038), "glaze", (.51, .92, .72), .002, "satin")
    for i in range(7):  # 旋钮和橙色功能键在小图标中表现为有节奏的控制区。
        x = -.275 + i * .046 if i < 4 else .172 + (i - 4) * .044
        cylinder(mesh, (x, .849, -.086), (x, .865, -.086), .011, "porcelain",
                 RUBY if i in (0, 4) else SAND, sides=12)
        _case(mesh, (x, .851, -.047), (.025, .010, .015), "porcelain", SILVER, .002)
    wheel = mesh.part("MotionPitchBend", (-.588, .817, .083))  # 合成器的滑音拨轮绕固定轴轻压。
    _case(wheel, (-.588, .823, .111), (.027, .017, .090), "rubber", BLACK, .004)


# 褶轴以中央为原点，两端随风箱同距展开。
BELLOWS_SHIFT = .0295
BELLOWS_WIDTH = .246
ACCORDION_TREBLE = (5, 8, 12)


def accordion(mesh):
    """珊瑚红手风琴，真实展开的风箱、错开的键与贝司钮。"""
    treble = mesh.part("MotionAccordionTreble", (-.123, .19, .007))
    bass = mesh.part("MotionAccordionBass", (.123, .19, .007))
    for sign, side in ((-1., treble), (1., bass)):  # 两端琴壳、脚座和皮带随风箱实体平移。
        x = sign * .197
        _foot_pad(side, sign * .194, .0, .080, .156, .018)
        _case(side, (x, .193, .007), (.147, .354, .243), "porcelain", RUBY, .025, "satin")
        _case(side, (sign * .133, .192, .008), (.034, .333, .230), "porcelain", SAND, .009, "satin")
        _case(side, (x, .201, .137), (.129, .310, .033), "graphite", DARK, .012)
        for low, high in (((x, .082, -.083), (x, .101, -.143)), ((x, .101, -.143), (x, .274, -.174)),
                          ((x, .274, -.174), (x, .334, -.090))):
            beam(side, low, high, .030, .011, "rubber", BLACK, .003)
        for y in (.058, .333):
            _case(side, (sign * .210, y, .152), (.074, .018, .012), "metal", BRASS, .003, "satin")
    bellows = mesh.part("MotionAccordionBellows", (0., .19, .008))
    sections = []  # 实体纸褶使伸展时可见每一道阴面。
    for fold in range(23):
        x = -.123 + fold * BELLOWS_WIDTH / 22.
        broad = fold % 2 == 0
        floor = .046 if broad else .059
        ceiling = .333 if broad else .320
        low, high = (-.106, .112) if broad else (-.090, .095)
        sections.append([(x, floor, low), (x, ceiling, low), (x, ceiling, high), (x, floor, high)])
    for band, (start, end) in enumerate(zip(sections, sections[1:])):
        tint = (1., .78, .56) if band % 2 == 0 else (.59, .43, .34)
        for face, normal in enumerate(((0., 0., -1.), (0., 1., 0.), (0., 0., 1.), (0., -1., 0.))):
            other = (face + 1) % 4
            bellows.face((start[face], start[other], end[other], end[face]), normal, "weave",
                         ((0., 0.), (1., 0.), (1., 1.), (0., 1.)), tint)
    for index in range(18):  # 三个独立白键与琴壳同向，同时沿前后轴压下。
        y = .072 + index * .0146
        center = (-.205, y, .157)
        cap = mesh.part(f"MotionAccordionKey{index}", center) if index in ACCORDION_TREBLE else treble
        _case(cap, center, (.104, .0131, .020), "porcelain", WHITE_KEY, .0023)
        if index < 17 and (index + 5) % 7 not in (2, 6):
            _case(treble, (-.171, y + .0073, .170), (.056, .0071, .021), "graphite", BLACK, .0021, "satin")
    for row in range(7):  # 贝司钮里选一枚与低音拍子同步下行。
        for column in range(4):
            x = .156 + column * .0262
            y = .104 + row * .030 + .006 * (column % 2)
            button = mesh.part("MotionAccordionBassKey", (x, y, .159)) if (row, column) == (3, 2) else bass
            cylinder(button, (x, y, .152), (x, y, .167), .0071 if column != 0 else .0082,
                     "porcelain", IVORY if row % 3 else SAND, sides=10)


# 导出入口按橱窗中的电子设备、乐器顺序排列。
BUILDERS = {
    "crt_tv": crt_tv, "retro_computer": retro_computer, "dual_monitor_pc": dual_monitor_pc,
    "arcade_cabinet": arcade_cabinet, "handheld_console": handheld_console, "stereo": stereo,
    "gramophone": gramophone, "projector": projector, "floor_speaker": floor_speaker,
    "grand_piano": grand_piano, "upright_piano": upright_piano, "acoustic_guitar": acoustic_guitar,
    "electric_guitar": electric_guitar, "violin": violin, "drum_kit": drum_kit,
    "electronic_keyboard": electronic_keyboard, "accordion": accordion,
}
ITEMS = {
    "crt_tv": {"name": "老式显像管电视", "tabletop": True, "video": "coast", "screen": SCREENS["crt_tv"]},
    "retro_computer": {"name": "复古电脑", "tabletop": True, "video": "computer", "screen": SCREENS["retro_computer"]},
    "dual_monitor_pc": {"name": "双屏电脑", "tabletop": True, "video": "computer", "screen": SCREENS["dual_monitor_pc"]},
    "arcade_cabinet": {"name": "街机", "video": "arcade", "screen": SCREENS["arcade_cabinet"]},
    "handheld_console": {"name": "掌上游戏机", "tabletop": True, "video": "arcade", "screen": SCREENS["handheld_console"]},
    "stereo": {"name": "音响", "tabletop": True, "sound": "stereo"},
    "gramophone": {"name": "留声机", "tabletop": True, "sound": "gramophone"},
    "projector": {"name": "投影仪", "tabletop": True, "video": "coast", "screen": SCREENS["projector"]},
    "floor_speaker": {"name": "落地音箱", "sound": "floor_speaker"},
    "grand_piano": {"name": "三角钢琴", "sound": "grand_piano"},
    "upright_piano": {"name": "立式钢琴", "sound": "upright_piano"},
    "acoustic_guitar": {"name": "木吉他", "sound": "acoustic_guitar"},
    "electric_guitar": {"name": "电吉他", "sound": "electric_guitar"},
    "violin": {"name": "小提琴", "sound": "violin"},
    "drum_kit": {"name": "架子鼓", "sound": "drum_kit"},
    "electronic_keyboard": {"name": "电子琴", "sound": "electronic_keyboard"},
    "accordion": {"name": "手风琴", "tabletop": True, "sound": "accordion"},
}


def _keyboard_motion(phrase, travel, duration):
    """从实际拆键表产生分拍下行，转轴幅度为度。"""
    return [(f"MotionWhiteKey{index:02d}", "rx", travel, duration, "press", delay)
            for index, delay in phrase]


def _string_motion(phrase, travel, duration):
    """两根端点轴配比，使各半段在同一个拨弦位置相遇。"""
    return [(_string_part(index, end), "rz", travel * ratio, duration, "swing", delay)
            for index, delay in phrase
            for end, ratio in (("Bridge", 1.), ("Nut", -STRING_PLUCK / (1. - STRING_PLUCK)))]


# 每组时间来自部件实际行程。持续转动和振动只跟随设备的播放状态。
MOTIONS = {
    "crt_tv": [
        ("MotionCrtChannel", "rz", -58., .54, "open"),
        ("MotionCrtFineTuning", "rz", 24., .38, "swing", .07),
    ],
    "retro_computer": [
        ("MotionFloppyEject", "z", -.005, .20, "press"),
        ("MotionRetroKeyA", "y", -.007, .19, "press", .11),
        ("MotionRetroKeyB", "y", -.006, .20, "press", .23),
        ("MotionComputerSpace", "y", -.006, .24, "press", .38),
    ],
    "dual_monitor_pc": [
        ("MotionDualKeyA", "y", -.006, .16, "press"),
        ("MotionDualKeyB", "y", -.007, .17, "press", .082),
        ("MotionDualKeyC", "y", -.006, .16, "press", .18),
        ("MotionComputerSpace", "y", -.005, .20, "press", .27),
        ("MotionTowerFan0", "rz", 360., .56, "loop"),
        ("MotionTowerFan1", "rz", 360., .48, "loop", .09),
    ],
    "arcade_cabinet": [
        ("MotionArcadeStick", "rx", 17., .38, "swing"),
        ("MotionArcadeStick", "rz", -23., .35, "swing", .10),
        ("MotionArcadeButton0", "y", -.013, .20, "press", .095),
        ("MotionArcadeButton1", "y", -.012, .18, "press", .20),
        ("MotionArcadeButton2", "y", -.011, .18, "press", .285),
        ("MotionArcadeButton3", "y", -.010, .19, "press", .37),
    ],
    "handheld_console": [
        ("MotionHandheldPad", "rx", 18., .28, "press"),
        ("MotionHandheldPad", "ry", -15., .21, "press", .15),
        ("MotionHandheldButton0", "z", -.012, .22, "press", .24),
        ("MotionHandheldButton1", "z", -.011, .20, "press", .345),
    ],
    "stereo": [
        ("MotionStereoPlay", "z", -.008, .21, "press"),
        ("MotionStereoVolume", "rz", -41., .46, "open", .07),
        ("MotionTapeReel0", "rz", 360., .95, "loop"),
        ("MotionTapeReel1", "rz", 360., 1.11, "loop", .18),
        ("MotionStereoLeft", "z", .0025, .24, "idle"),
        ("MotionStereoRight", "z", .0025, .24, "idle", .062),
    ],
    "gramophone": [
        ("MotionWindingCrank", "rx", 360., .69, "spin"),
        ("MotionTonearm", "ry", -14., .83, "open", .24),
        ("MotionTonearm", "rx", 5.5, .83, "open", .24),
        ("MotionRecordPlatter", "ry", 360., .768, "loop"),
    ],
    "projector": [
        ("MotionProjectorSwitch", "y", -.008, .21, "press"),
        ("MotionProjectorFocus", "z", -.014, .72, "open", .11),
    ],
    "floor_speaker": [
        ("MotionBassCone", "z", .0065, .26, "idle"),
        ("MotionMidCone", "z", .0042, .22, "idle", .054),
    ],
    "grand_piano": [
        *_keyboard_motion(PIANO_PHRASE, 4.3, .34),
        ("MotionPianoDamper", "rx", 7.5, 1.20, "open"),
    ],
    "upright_piano": [
        *_keyboard_motion(PIANO_PHRASE, 4.8, .21),
        ("MotionPianoDamper", "rx", 8.3, .62, "open", .15),
    ],
    "acoustic_guitar": _string_motion(ACOUSTIC_STRUM, 2.0, .37),
    "electric_guitar": [
        *_string_motion(ELECTRIC_STRUM, 2.3, .29),
        ("MotionGuitarVolume", "rz", 31., .39, "open", .04),
    ],
    "violin": [
        ("MotionViolinBow", "rz", 80., 1.22, "open"),
        ("MotionViolinBow", "x", -.151, 1.22, "open"),
        ("MotionViolinBow", "z", .039, 1.22, "open"),
        ("MotionViolinBow", "y", -.021, 1.22, "open"),
    ],
    "drum_kit": [
        # 音轨依次为底鼓、踩镲、军鼓、通鼓、底鼓。
        ("MotionKickPedal", "rx", 8.8, .19, "press"),
        ("MotionKickHead", "z", -.009, .19, "press"),
        ("MotionDrumStick1", "rx", 68., .32, "press", .15),
        ("MotionDrumStick1", "ry", -123., .32, "press", .15),
        ("MotionHiHat", "y", -.013, .19, "press", .18),
        ("MotionDrumStick0", "rx", 32., .31, "open", .06),
        ("MotionSnareHead", "y", -.009, .16, "press", .34),
        ("MotionHighTom", "y", -.011, .18, "press", .575),
        ("MotionMiddleTom", "y", -.006, .19, "press", .595),
        ("MotionFloorTom", "y", -.004, .20, "press", .624),
        ("MotionCrash", "rx", 5., .56, "swing", .21),
        ("MotionRide", "rz", -4.5, .52, "swing", .61),
        ("MotionKickPedal", "rx", 8.8, .19, "press", .804),
        ("MotionKickHead", "z", -.009, .19, "press", .804),
    ],
    "electronic_keyboard": [
        *_keyboard_motion(KEYBOARD_PHRASE, 3.7, .18),
        ("MotionPitchBend", "rx", 17., .41, "open", .72),
    ],
    "accordion": [
        ("MotionAccordionBellows", "sx", 2. * BELLOWS_SHIFT / BELLOWS_WIDTH, 1.09, "open"),
        ("MotionAccordionTreble", "x", -BELLOWS_SHIFT, 1.09, "open"),
        ("MotionAccordionBass", "x", BELLOWS_SHIFT, 1.09, "open"),
        ("MotionAccordionBassKey", "x", BELLOWS_SHIFT, 1.09, "open"),
        ("MotionAccordionBassKey", "z", -.011, .29, "press", .02),
        *((f"MotionAccordionKey{key}", "x", -BELLOWS_SHIFT, 1.09, "open") for key in ACCORDION_TREBLE),
        *((f"MotionAccordionKey{key}", "z", -.008, .20, "press", delay)
          for key, delay in zip(ACCORDION_TREBLE, (.04, .07, .10))),
    ],
}
for asset, tracks in MOTIONS.items():
    ITEMS[asset]["motion"] = tracks
