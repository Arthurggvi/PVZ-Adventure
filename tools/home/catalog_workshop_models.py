"""家园工作台模型。用 export_collection.py --families workshop 单独导出，米制、正面朝 +Z。"""
from math import cos, sin, tau

from catalog_ambient_models import globe, leaf, profile, tube
from starter_geometry import beam, box, cylinder, lathe

# 三件共用的线性顶点颜色，按部件区分外壳、五金和试剂。
INK = (.055, .16, .17)  # 机脚、台垫与刻度的深绿。
JADE = (.09, .45, .34)  # 外壳和抽屉的翡翠釉。
MINT = (.40, .91, .56)  # 嫩叶和绿色药液。
BRASS = (1., .62, .19)  # 铜箍、转轴与镶边。
CREAM = (1., .93, .69)  # 白瓷表盘和器皿高光。
AQUA = (.10, .85, .98)  # 催化瓶液面和蓝色试剂。
CORAL = (1., .20, .11)  # 指针、握柄与红色试剂。
BERRY = (.67, .25, .90)  # 紫色试剂和笔记本封皮。
OAK = (1., .86, .64)  # 叠加在橡木纹理上的暖色。


def drum(mesh, y, height, radius, color, x=0., z=0.):
    """带双倒角的圆形箍件，端面保留一圈亮边。"""
    profile(mesh, y, y + height, ((0., radius * .92), (.14, radius), (.86, radius), (1., radius * .92)),
            color, "porcelain", "matte", x, z, 24)


def dial(mesh, x, y, z):
    """有独立枢轴的铜边压力表，轻点后表针回摆。"""
    for offset, radius, color in ((0., .094, INK), (.018, .086, BRASS), (.028, .074, CREAM)):  # 三层表壳。
        cylinder(mesh, (x, y, z + offset), (x, y, z + offset + .021), radius, "porcelain", color, sides=20)
    for i in range(-3, 4):  # 刻度跨过表盘上半周。
        dx, dy = sin(i * .47), cos(i * .47)  # 当前刻线的径向单位向量。
        cylinder(mesh, (x + dx * .051, y + dy * .051, z + .05),
                 (x + dx * .065, y + dy * .065, z + .05), .004, "porcelain", INK, sides=6)
    hand = mesh.part("MotionNeedle", (x, y, z + .054))  # 表针以真实中心转动。
    beam(hand, (x - .015, y - .012, z + .054), (x + .043, y + .032, z + .054), .012, .009, "porcelain", CORAL)
    cylinder(mesh, (x, y, z + .053), (x, y, z + .065), .013, "porcelain", INK)


def mixer(mesh):
    """蜂蜜色发酵罐，投料漏斗、嫩芽徽记、侧轮与出料斗。"""
    for x in (-.24, .24):  # 四只落地脚。
        for z in (-.19, .19):  # 前后脚留出底盘倒角。
            drum(mesh, 0., .12, .068, INK, x, z)
    box(mesh, (-.365, .075, -.31), (.365, .22, .31), "porcelain", .045, JADE)
    box(mesh, (-.194, .125, .244), (.194, .27, .418), "porcelain", .027, BRASS)
    box(mesh, (-.17, .238, .308), (.17, .274, .398), "porcelain", .012, INK)
    profile(mesh, .18, .91, ((0., .245), (.17, .323), (.74, .323), (.93, .285), (1., .20)),
            (1., .52, .075), sides=28)
    for y, radius in ((.285, .337), (.687, .343)):  # 抱箍及正面铆钉。
        drum(mesh, y, .064, radius, JADE)
        for i in range(12):  # 每道抱箍一圈十二颗。
            angle = tau * i / 12  # 沿罐体周长等距放置。
            globe(mesh, (radius * sin(angle), y + .032, radius * cos(angle)), (.015,) * 3, BRASS, sides=8, rows=4)
    drum(mesh, .808, .045, .295, BRASS)
    drum(mesh, .841, .096, .24, INK)
    profile(mesh, .90, 1.16, ((0., .127), (.3, .127), (.9, .278), (1., .278)), JADE, sides=24)
    drum(mesh, 1.13, .045, .293, BRASS)
    drum(mesh, 1.168, .01, .259, INK)
    # 罐口几颗可辨认的种子和叶片。
    for i in range(7):  # 黄色和绿色颗粒交错露出。
        globe(mesh, (.15 * cos(i * .89), 1.179, .15 * sin(i * .89)), (.06, .046, .054),
              BRASS if i % 2 == 0 else MINT, sides=10, rows=5)
    for sign in (-1, 1):  # 罐口的两片新芽。
        leaf(mesh, (0, 1.17, 0), (sign * .21, 1.36 - sign * .04, -.045), .092, MINT)
    cylinder(mesh, (0, .51, .29), (0, .51, .341), .146, "porcelain", INK, sides=24)
    for sign in (-1, 1):  # 正面徽章两侧的叶形浮雕。
        leaf(mesh, (0., .475, .348), (sign * .104, .575 - sign * .02, .348), .045, MINT)
    cylinder(mesh, (0., .416, .348), (0., .505, .348), .009, "porcelain", MINT)
    dial(mesh, -.175, .783, .256)
    # 铜制侧轮与朱红色握柄。
    cylinder(mesh, (.286, .5, 0), (.41, .5, 0), .049, "metal", INK)
    wheel = mesh.part("MotionCrank", (.392, .5, 0))  # 侧轮轴向与罐体横轴重合。
    rim = [(.392, .5 + .159 * sin(i * tau / 16), .159 * cos(i * tau / 16)) for i in range(17)]  # 十六段闭合铜环。
    tube(wheel, rim, .018, BRASS, "porcelain", "matte")
    for i in (0, 4, 8, 12):  # 四根辐条连接中心轴。
        cylinder(wheel, (.392, .5, 0), rim[i], .016, "porcelain", BRASS)
    cylinder(wheel, rim[4], (.492, .659, 0), .027, "porcelain", CORAL)


def catalyst(mesh):
    """青蓝圆腹催化瓶，双立柱托住回流铜管，玻璃内有气泡。"""
    drum(mesh, 0., .093, .339, INK)
    drum(mesh, .071, .192, .357, (.085, .33, .5))
    drum(mesh, .231, .047, .36, BRASS)
    drum(mesh, .27, .078, .277, INK)
    dial(mesh, 0., .16, .346)
    for sign in (-1, 1):  # 侧面调节旋钮和护架。
        x = sign * .327  # 两根支架关于瓶身对称。
        cylinder(mesh, (x, .17, -.06), (x, .97, -.06), .031, "porcelain", JADE)
        drum(mesh, .924, .062, .055, BRASS, x, -.06)
        cylinder(mesh, (sign * .184, .157, .27), (sign * .184, .157, .344), .042, "porcelain", CORAL)
    profile(mesh, .31, 1.05, ((0., .154), (.14, .264), (.34, .303), (.54, .272),
            (.75, .136), (.83, .106), (1., .106)), (.68, .95, 1.), "porcelain", "glass", sides=28)
    profile(mesh, .321, .646, ((0., .149), (.31, .25), (.69, .286), (.94, .283), (1., .269)),
            (.036, .64, .86), sides=28)
    drum(mesh, .625, .023, .272, AQUA)
    bubbles = mesh.part("MotionBubbles", (0., .65, 0.))  # 一组小气泡共享上浮轨道。
    for x, h, z, r in ((-.12, .70, .12, .036), (.078, .774, .083, .048), (0., .838, 0., .026), (.153, .696, -.05, .03)):  # 气泡中心及半径。
        globe(bubbles, (x, h, z), (r,) * 3, CREAM, sides=10, rows=6)
    drum(mesh, .944, .112, .14, JADE)
    drum(mesh, 1.02, .05, .15, BRASS)
    drum(mesh, 1.058, .062, .107, INK)
    tube(mesh, [(0., 1.1, 0.), (0., 1.237, 0.), (.054, 1.294, 0.), (.28, 1.294, -.06),
                (.327, 1.24, -.06), (.327, .96, -.06)], .028, BRASS, "porcelain", "matte")
    # 左侧铜管环绕透明瓶颈，细白釉高光勾出玻璃弧面。
    coil = [(.166 * cos(i * tau / 16), .907 + .006 * i, .166 * sin(i * tau / 16)) for i in range(33)]  # 每段抬高六毫米，盘绕两周。
    tube(mesh, [(-.327, .96, -.06), (-.327, 1.15, -.06), (-.23, 1.15, -.06), *reversed(coil)],
         .014, BRASS, "porcelain", "matte", sides=8)
    tube(mesh, [(-.157, .64, .252), (-.147, .708, .23), (-.113, .775, .203)], .014, CREAM, "porcelain")


def flask(mesh, x, z, y, height, color):
    """带液面、白瓷口和软木塞的锥形瓶。"""
    r = height * .303  # 瓶底半径按高度换算。
    profile(mesh, y, y + height, ((0., r), (.13, r), (.68, r * .34), (.93, r * .34), (1., r * .41)),
            (.87, 1., 1.), "porcelain", "glass", x, z, 16)
    profile(mesh, y + .004, y + .51 * height, ((0., r * .90), (.23, r * .90), (1., .48 * r)),
            color, x=x, z=z, sides=16)
    drum(mesh, y + height * .938, .022, .46 * r, CREAM, x, z)
    drum(mesh, y + height, .035, r * .294, BRASS, x, z)


def bench(mesh):
    """橡木实验台、铜制显微镜、样品架与彩色药瓶。"""
    for x in (-.52, .52):  # 实木方腿、铜脚套。
        for z in (-.235, .235):  # 支撑台面前后缘。
            box(mesh, (x - .052, .036, z - .052), (x + .052, .768, z + .052), "timber", .012, OAK)
            box(mesh, (x - .058, 0., z - .058), (x + .058, .11, z + .058), "porcelain", .013, JADE)
    box(mesh, (-.562, .164, -.265), (.562, .218, .245), "timber", .009, OAK, longitudinal=0)
    box(mesh, (-.563, .51, -.268), (.563, .736, .27), "porcelain", .015, INK)
    for x in (-.255, .255):  # 釉面小抽屉和铜拉手。
        box(mesh, (x - .239, .533, .262), (x + .239, .714, .303), "porcelain", .012, JADE)
        cylinder(mesh, (x, .625, .301), (x, .625, .346), .035, "porcelain", BRASS)
    box(mesh, (-.632, .724, -.36), (.632, .816, .36), "timber", .024, OAK, longitudinal=0)
    box(mesh, (-.61, .811, -.343), (.61, .836, .343), "porcelain", .01, INK)
    for x in (-.54, .54):  # 后排架。
        cylinder(mesh, (x, .82, -.27), (x, 1.196, -.27), .024, "porcelain", BRASS)
    box(mesh, (-.596, 1.172, -.349), (.596, 1.212, -.155), "timber", .01, OAK, longitudinal=0)
    for i, color in enumerate((AQUA, CORAL, BERRY, MINT)):  # 架上高低交替的四份样品。
        flask(mesh, -.49 + i * .164, -.244, 1.212, .196 if i % 2 else .236, color)
    # 样品托盘随点击在原位转一圈。
    tray = mesh.part("MotionTray", (.311, .86, .086))  # 中心定位在台面右侧。
    drum(tray, .836, .048, .236, BRASS, .311, .086)
    drum(tray, .877, .012, .214, JADE, .311, .086)
    for x, z, h, color in ((.224, .124, .338, MINT), (.419, .145, .264, BERRY), (.344, -.024, .246, CORAL)):  # 托盘上三只试剂瓶的落点、高度和颜色。
        flask(tray, x, z, .886, h, color)
    # 左侧显微镜的弧形支架、镜筒和样品台。
    drum(mesh, .836, .06, .195, JADE, -.287, .078)
    tube(mesh, [(-.201, .871, .078), (-.141, 1.023, .078), (-.151, 1.169, .078),
                (-.244, 1.261, .078), (-.332, 1.261, .078)], .04, BRASS, "porcelain", "matte")
    box(mesh, (-.447, .982, -.022), (-.167, 1.014, .187), "porcelain", .008, CREAM)
    lathe(mesh, (-.302, 1.074, .078), (-.422, 1.431, .078),
          ((0., .038), (.13, .039), (.18, .067), (.78, .067), (.8, .045), (1., .045)), "porcelain", JADE)
    cylinder(mesh, (-.418, 1.415, .078), (-.432, 1.456, .078), .061, "porcelain", INK)
    cylinder(mesh, (-.169, 1.144, .028), (-.169, 1.144, .149), .049, "porcelain", CORAL)
    for i, color in enumerate((BERRY, CREAM, JADE)):  # 下层的实验笔记。
        box(mesh, (-.39, .218 + i * .059, -.086), (.01 - i * .012, .275 + i * .059, .197),
            "porcelain", .009, color)
    flask(mesh, .302, .066, .218, .224, AQUA)


# 目录顺序固定，动效仅在家具特写或轻触时采样。
ITEMS = {
    "fertilizer_mixer": {"name": "化肥合成机", "motion": [
        ["MotionCrank", "rx", 360., 1.13, "spin"], ["MotionNeedle", "rz", 64., .82, "swing"]]},
    "growth_catalyst": {"name": "生长剂催化机", "motion": [
        ["MotionBubbles", "y", .044, 1.75, "idle"], ["MotionNeedle", "rz", 52., .92, "swing"]]},
    "lab_bench": {"name": "实验台", "motion": [["MotionTray", "ry", 360., 1.82, "spin"]]},
}
# 稳定模型身份对应的离线建模入口。
BUILDERS = {"fertilizer_mixer": mixer, "growth_catalyst": catalyst, "lab_bench": bench}
