"""可在现有家园房间摆放的阳台风格家具，沿用共享米制图集和材质。"""
import math

from catalog_household_models import (
    BRASS, CREAM, HONEY, INK, OAK, ROSE, SAGE, SEA, STEEL, WALNUT,
    _ellipse, _ellipsoid, _loft, _pad, _pipe, _turned,
)
from starter_geometry import beam, box, cylinder, extrude
from starter_gltf import cross, mul, sub, unit


def _cloth(mesh, rows, strips, tints, *, folded=.004):
    """按由左到右、由前到后的格线生成有独立背面的薄布。"""
    for column in range(strips):
        tint = tints[column % len(tints)]
        for i in range(len(rows) - 1):
            first, second = rows[i], rows[i + 1]
            face = (first[column], first[column + 1], second[column + 1], second[column])
            normal = unit(cross(sub(face[1], face[0]), sub(face[2], face[0])))
            back = [(x - normal[0] * folded, y - normal[1] * folded, z - normal[2] * folded)
                    for x, y, z in face]
            uv = ((0., 0.), (1., 0.), (1., 1.), (0., 1.))
            mesh.face(face, normal, "plaster", uv, tint)
            mesh.face(back, mul(normal, -1.), "plaster", uv, mul(tint, .88))


def clothes_drying_rack(mesh):
    """独立晾衣架由成对折叠 X 腿、横向凉衣杆和搭晾的两幅布构成。"""
    for x in (-.524, .524):
        for side in (-1, 1):
            beam(mesh, (x, .016, side * .321), (x, 1.113, side * -.230), .046, .036,
                 "timber", OAK, .010, axis=(1., 0., 0.))
            _pipe(mesh, [(x - .060, .026, side * .321), (x + .060, .026, side * .321)],
                  .024, "rubber", INK, sides=7)
        cylinder(mesh, (x - .038, .658, 0.), (x + .040, .658, 0.), .024, "metal", BRASS, "satin", 12)
        box(mesh, (x - .026, 1.074, -.270), (x + .026, 1.123, .270), "timber", .008, WALNUT, longitudinal=2)
    for z in (-.245, -.126, -.006, .115, .236):
        _pipe(mesh, [(-.543, 1.121, z), (.543, 1.121, z)], .015, "metal", STEEL, "satin")
    _pipe(mesh, [(-.522, .382, -.108), (.523, .382, -.108)], .020, "timber", OAK)
    for x, width, z, drop, tint, name in ((-.431, .392, .237, .375, CREAM, "MotionDryingLinen"),
                                          (.065, .313, -.126, .324, SEA, "MotionDryingTowel")):
        cloth = mesh.part(name, (x + width * .5, 1.121, z))
        y = 1.134
        fold = ((y - drop * .67, z - .026), (y - .045, z - .024), (y + .006, z),
                (y - .046, z + .027), (y - drop, z + .053))
        rows = [[(x + width * j / 9, line_height, depth + .006 * math.sin(j * 2.1))
                 for j in range(10)] for line_height, depth in fold]
        _cloth(cloth, rows, 9, (tint, tint, mul(tint, .94)))


def wind_chime(mesh):
    """吊装风铃顶部带挂环，长短音管空心，中央保留摆槌和独立风摆。"""
    anchor = _ellipse((0., .560, 0.), .026, .035, segments=15)
    _pipe(mesh, anchor, .006, "metal", BRASS, "satin", 7)
    _pipe(mesh, [(-.092, .407, -.055), (0., .531, 0.), (.092, .407, -.055)], .0032, "metal", STEEL, "satin", 6)
    _pipe(mesh, [(0., .409, .107), (0., .531, 0.)], .0032, "metal", STEEL, "satin", 6)
    cylinder(mesh, (0., .393, 0.), (0., .426, 0.), .112, "timber", OAK, sides=20)
    for index in range(6):
        angle = math.tau * index / 6
        x, z = .083 * math.cos(angle), .083 * math.sin(angle)
        lower = .151 + .021 * (index % 4)
        upper = .338 + .006 * (index % 2)
        tube = mesh.part(f"MotionChimeTube{index + 1}", (x, .400, z))
        _pipe(tube, [(x, upper - .010, z), (x, .400, z)], .0026, "metal", STEEL, "satin", 6)
        pulse = ((lower, .013, .013, x, z), (lower + .009, .014, .014, x, z),
                 (upper - .007, .014, .014, x, z), (upper, .012, .012, x, z),
                 (upper, .009, .009, x, z), (lower, .009, .009, x, z),
                 (lower, .013, .013, x, z))
        _loft(tube, pulse, "metal", BRASS if index % 2 else STEEL, sides=11, material="satin", caps=False)
    pendulum = mesh.part("MotionChimeSail", (0., .401, 0.))
    _pipe(pendulum, [(0., .031, 0.), (0., .401, 0.)], .003, "metal", STEEL, "satin", 7)
    cylinder(pendulum, (0., .229, 0.), (0., .250, 0.), .041, "timber", WALNUT, sides=16)
    profile = [(0., 0.), (.040, .039), (.034, .082), (0., .111), (-.034, .082), (-.039, .042)]
    extrude(pendulum, profile, -.008, .008, "glaze", SEA, "satin")


def freestanding_hammock(mesh):
    """低重心独立吊床，吊带扇形收束到两端钩，条纹布有连续下垂。"""
    frame = [(-1.040, .904, 0.), (-1.014, .685, 0.), (-.895, .315, 0.),
             (-.704, .100, 0.), (-.411, .060, 0.), (.411, .060, 0.),
             (.704, .100, 0.), (.895, .315, 0.), (1.014, .685, 0.), (1.04, .904, 0.)]
    _pipe(mesh, frame, .044, "timber", OAK, sides=12)
    for x in (-.654, .654):
        _pipe(mesh, [(x, .028, -.399), (x, .045, -.277), (x, .069, 0.),
                     (x, .045, .277), (x, .028, .399)], .029, "metal", INK, "satin")
    sling = mesh.part("MotionHammockSling", (0., .915, 0.))  # 两只挂钩仍固定在支架上。
    rows = []
    for index in range(17):
        t = index / 8 - 1.
        spread = .396 - .131 * abs(t) ** 1.65
        line = []
        for j in range(13):
            side = j / 6 - 1.
            y = .333 + .395 * abs(t) ** 1.91 + .066 * side * side * (1 - .48 * abs(t))
            line.append((t * .772, y, side * spread))
        rows.append(line)
    _cloth(sling, rows, 12, (CREAM, CREAM, ROSE, SEA, SEA, CREAM))
    for edge in (0, -1):
        _pipe(sling, [row[edge] for row in rows], .011, "plaster", (.98, .84, .61), sides=7)
    for sign, end in ((-1, rows[0]), (1, rows[-1])):
        _pipe(sling, end, .012, "timber", OAK, sides=8)
        hook = (sign * 1.042, .896, 0.)
        _pipe(mesh, [hook, (sign * 1.057, .925, 0.), (sign * 1.033, .951, 0.),
                     (sign * 1.002, .933, 0.), (sign * 1.006, .903, 0.)],
              .010, "metal", BRASS, "satin", 9)
        for point in end[::2]:
            _pipe(sling, [point, (sign * .908, .822, point[2] * .55),
                         (sign * 1.015, .915, 0.)], .0041, "plaster", CREAM, sides=6)


def weighted_parasol(mesh):
    """带配重圆座的八骨遮阳伞，伞布浅深交错并有真实波浪裙边。"""
    _turned(mesh, (0., 0., 0.), (0., .129, 0.), ((0., .246), (.15, .276), (.72, .260), (1., .179)),
            "granite", (.86, .86, .81), sides=22)
    cylinder(mesh, (0., .112, 0.), (0., 1.971, 0.), .020, "timber", WALNUT, sides=13)
    cylinder(mesh, (0., .13, 0.), (0., .218, 0.), .035, "metal", BRASS, "satin", 13)
    cylinder(mesh, (0., 1.440, 0.), (0., 1.559, 0.), .035, "metal", STEEL, "satin", 13)
    cylinder(mesh, (0., 1.970, 0.), (0., 2.026, 0.), .029, "timber", OAK, sides=13)
    canopy = mesh.part("MotionParasolCanopy", (0., 1.59, 0.))  # 伞面和斜撑同绕轴转，配重不动。
    colors = ((.78, .89, .69), (.98, .91, .71))
    for sector in range(8):
        angle = math.tau * sector / 8
        phi = angle + math.tau / 8
        tint = colors[sector % 2]
        # 每片独立布从伞冠向边缘鼓出，收边下垂 7 厘米。
        rings = []
        for radius, height in ((.017, 1.986), (.239, 1.932), (.486, 1.814),
                               (.697, 1.658), (.708, 1.602)):
            row = []
            for j in range(5):
                fraction = j / 4
                a = angle + fraction * (phi - angle)
                bow = math.sin(math.pi * fraction)
                curtain = -.025 * bow if height < 1.62 else .020 * bow * radius
                row.append((math.cos(a) * (radius + .011 * bow), height + curtain,
                            math.sin(a) * (radius + .011 * bow)))
            rings.append(row)
        _cloth(canopy, rings, 4, (tint,), folded=.003)
        rib = [row[0] for row in rings[:-1]]
        rib = [(x, y - .010, z) for x, y, z in rib]
        _pipe(canopy, rib, .006, "timber", OAK, sides=7)
        x, y, z = rib[2]
        _pipe(canopy, [(0., 1.542, 0.), (x * .58, 1.651, z * .58), (x, y, z)],
              .007, "metal", STEEL, "satin", 7)


def pedestal_bird_feeder(mesh):
    """自带立柱和宽底的鸟食器，小屋形屋檐下露出敞开的食盘。"""
    _pad(mesh, 0., 0., 0., .108, .277, .249, OAK, "timber", rounding=.60)
    lathed = ((0., .089), (.12, .080), (.47, .055), (.85, .057), (1., .068))
    _turned(mesh, (0., .090, 0.), (0., 1.026, 0.), lathed, "timber", WALNUT, sides=14)
    for side in (-1, 1):
        beam(mesh, (0., .739, 0.), (side * .184, 1.010, 0.), .030, .042,
             "timber", OAK, .008, axis=(0., 0., 1.))
    _pad(mesh, 0., 0., .997, 1.091, .239, .206, OAK, "timber", rounding=.44)
    for x in (-.208, .208):
        for z in (-.147, .147):
            box(mesh, (x - .019, 1.060, z - .017), (x + .019, 1.366, z + .017), "timber", .007, OAK)
    for x in (-.216, .216):
        box(mesh, (x - .020, 1.077, -.186), (x + .020, 1.119, .186), "timber", .006, WALNUT, longitudinal=2)
    for z in (-.185, .185):
        box(mesh, (-.222, 1.077, z - .020), (.222, 1.119, z + .020), "timber", .007, WALNUT, longitudinal=0)
    for side in (-1, 1):
        a, b = sorted((0., side * .263))
        low_a, low_b = 1.468 - .63 * abs(a), 1.468 - .63 * abs(b)
        roof = [(a, low_a), (b, low_b), (b, low_b + .044), (a, low_a + .044)]
        extrude(mesh, roof, -.217, .222, "porcelain", SAGE)
        for z in (-.180, -.090, 0., .090, .180):
            _pipe(mesh, [(0., 1.505, z), (side * .136, 1.426, z), (side * .264, 1.347, z)],
                  .009, "porcelain", (.55, .76, .63), sides=7)
    _pipe(mesh, [(0., 1.507, -.223), (0., 1.507, .227)], .018, "timber", OAK, sides=8)
    for i in range(7):
        x, z = -.142 + .046 * i, -.083 + .071 * (i % 3)
        _ellipsoid(mesh, (x, 1.092, z), (.018, .010, .014), "card", HONEY, sides=8)


def _water_disk(mesh, y, radius):
    """水面用单片共享玻璃材质，柔浅蓝绿，不写贴花。"""
    outline = _ellipse((0., y, 0.), radius, radius, plane="xz", segments=25)
    uv = [(.5 + x / (radius * 2.2), .5 + z / (radius * 2.2)) for x, _, z in outline[:-1]]
    mesh.face(outline[:-1], (0., 1., 0.), "glaze", uv, (.66, .94, .99), "glass")


def small_fountain(mesh):
    """低矮双层庭院喷泉有独立真石盆、清水面和短溢流。"""
    stone = (.94, .92, .83)
    base = ((0., .281, .281, 0., 0.), (.070, .326, .326, 0., 0.), (.180, .378, .378, 0., 0.),
            (.239, .387, .387, 0., 0.), (.264, .375, .375, 0., 0.), (.259, .345, .345, 0., 0.),
            (.224, .333, .333, 0., 0.), (.117, .286, .286, 0., 0.))
    _loft(mesh, base, "limestone", stone, sides=28)
    _turned(mesh, (0., .103, 0.), (0., .572, 0.),
            ((0., .119), (.19, .111), (.49, .073), (.72, .077), (.89, .103), (1., .113)),
            "limestone", stone, sides=19)
    upper = ((.486, .092, .092, 0., 0.), (.524, .141, .141, 0., 0.), (.568, .201, .201, 0., 0.),
             (.597, .212, .212, 0., 0.), (.608, .198, .198, 0., 0.), (.595, .176, .176, 0., 0.),
             (.558, .147, .147, 0., 0.), (.545, .083, .083, 0., 0.))
    _loft(mesh, upper, "limestone", stone, sides=22)
    _water_disk(mesh, .203, .326)
    _water_disk(mesh, .577, .167)
    cylinder(mesh, (0., .548, 0.), (0., .655, 0.), .031, "metal", BRASS, "satin", 14)
    jet = mesh.part("MotionFountainJet", (0., .654, 0.))
    _pipe(jet, [(0., .654, 0.), (0., .725, .021), (.016, .730, .062),
                 (.025, .671, .099), (.043, .594, .113)], .007, "glaze", SEA, "glass", 8)
    overflow = mesh.part("MotionFountainOverflow", (.125, .579, .155))
    _pipe(overflow, [(.125, .579, .155), (.132, .535, .172), (.146, .410, .183),
                 (.165, .294, .199), (.174, .207, .209)], .008, "glaze", SEA, "glass", 8)


def courtyard_stone_lantern(mesh):
    """庭院石灯以四柱托檐，中央暖色灯芯和石刻层次清楚可辨。"""
    stone = (.87, .93, .88)
    _pad(mesh, 0., 0., 0., .094, .180, .155, stone, "granite", rounding=.54)
    _turned(mesh, (0., .079, 0.), (0., .394, 0.),
            ((0., .100), (.19, .083), (.46, .065), (.76, .072), (.92, .105), (1., .102)),
            "limestone", stone, sides=14)
    box(mesh, (-.158, .361, -.141), (.158, .410, .141), "granite", .018, stone)
    for x in (-.112, .112):
        for z in (-.101, .101):
            box(mesh, (x - .024, .401, z - .024), (x + .024, .619, z + .024), "limestone", .013, stone)
    _turned(mesh, (0., .410, 0.), (0., .579, 0.), ((0., .054), (.17, .068), (.74, .070), (1., .057)),
            "porcelain", HONEY, "lamp", sides=16)
    roof = ((.594, .192, .166, 0., 0.), (.624, .202, .175, 0., 0.), (.650, .179, .154, 0., 0.),
            (.687, .123, .102, 0., 0.), (.729, .084, .071, 0., 0.), (.760, .052, .045, 0., 0.))
    _loft(mesh, roof, "granite", (.74, .82, .80), sides=20, exponent=.45)
    _ellipsoid(mesh, (0., .768, 0.), (.047, .037, .042), "limestone", stone, sides=13)
    return {"LightAnchor": (0., .4945, 0.)}


def barbecue_grill(mesh):
    """三脚烤炉的烤网与翻开的釉红炉盖分离，底部有灰盘和一对轮。"""
    for x, z in ((-.241, -.145), (.241, -.145), (0., .286)):
        _pipe(mesh, [(x, .064, z), (x * .78, .204, z * .72), (x * .61, .521, z * .64)],
              .025, "metal", STEEL, "satin", 10)
    for x in (-.249, .249):
        cylinder(mesh, (x - .027, .052, -.148), (x + .027, .052, -.148), .051, "rubber", INK, sides=14)
    cylinder(mesh, (0., 0., .286), (0., .075, .286), .030, "rubber", INK, sides=12)
    cylinder(mesh, (0., .337, 0.), (0., .376, 0.), .149, "metal", STEEL, "satin", 18)
    bowl = ((.457, .151, .145, 0., 0.), (.514, .217, .216, 0., 0.), (.607, .272, .260, 0., 0.),
            (.700, .302, .288, 0., 0.), (.726, .292, .282, 0., 0.), (.716, .264, .254, 0., 0.),
            (.655, .238, .228, 0., 0.), (.524, .167, .159, 0., 0.))
    _loft(mesh, bowl, "graphite", (.70, .78, .83), sides=24, material="satin")
    _pipe(mesh, _ellipse((0., .712, 0.), .274, .260, plane="xz", segments=24), .014, "metal", STEEL, "satin")
    for i in range(-5, 6):
        z = .042 * i
        half = .260 * math.sqrt(1. - (z / .253) ** 2)
        _pipe(mesh, [(-half, .706, z), (half, .706, z)], .006, "metal", STEEL, "satin", 6)
    _pipe(mesh, [(-.096, .691, -.244), (-.097, .786, -.309), (.097, .786, -.309), (.096, .691, -.244)],
          .018, "metal", STEEL, "satin")
    lid = mesh.part("MotionGrillLid", (0., .786, -.309))
    _turned(lid, (0., .949, -.277), (0., 1.050, -.416),
            ((0., .276), (.24, .265), (.58, .215), (.82, .148), (1., .067)),
            "porcelain", (.93, .42, .34), "satin", 24)
    _pipe(lid, [(-.089, 1.050, -.399), (-.072, 1.103, -.431), (.072, 1.103, -.431),
                 (.089, 1.050, -.399)], .016, "graphite", INK, "satin", 10)


def weather_station(mesh):
    """独立杆式气象观测仪有三杯风速计、指向标、雨量漏斗和百叶罩。"""
    _pad(mesh, 0., 0., 0., .063, .247, .229, (.86, .87, .82), "granite", rounding=.58)
    _pipe(mesh, [(0., .038, 0.), (0., 1.532, 0.)], .022, "metal", STEEL, "satin", 12)
    for angle in (.1, .1 + math.tau / 3, .1 + math.tau * 2 / 3):
        x, z = .178 * math.cos(angle), .178 * math.sin(angle)
        _pipe(mesh, [(x, .061, z), (0., .286, 0.)], .012, "metal", INK, "satin", 8)
    _pipe(mesh, [(-.245, 1.066, 0.), (.229, 1.066, 0.)], .014, "metal", INK, "satin", 9)
    for index in range(5):
        y = .848 + .045 * index
        _turned(mesh, (-.201, y, 0.), (-.201, y + .029, 0.),
                ((0., .049), (.19, .063), (.65, .058), (1., .047)), "porcelain", CREAM, sides=16)
    _turned(mesh, (.187, 1.045, 0.), (.187, 1.287, 0.),
            ((0., .049), (.14, .056), (.70, .059), (.93, .076), (1., .074), (1., .061), (.87, .055)),
            "metal", STEEL, "satin", 18)
    vane = mesh.part("MotionWeatherVane", (0., 1.355, 0.))
    _pipe(vane, [(-.217, 1.355, 0.), (.202, 1.355, 0.)], .010, "metal", BRASS, "satin", 8)
    extrude(vane, [(.192, 1.311), (.278, 1.355), (.192, 1.403)], -.012, .012, "metal", BRASS, "satin")
    extrude(vane, [(-.257, 1.313), (-.165, 1.339), (-.165, 1.369), (-.256, 1.410)],
            -.011, .011, "graphite", INK, "satin")
    cylinder(mesh, (0., 1.476, 0.), (0., 1.558, 0.), .029, "metal", STEEL, "satin", 13)
    rotor = mesh.part("MotionWeatherCups", (0., 1.523, 0.))
    for i in range(3):
        angle = math.tau * i / 3
        x, z = .138 * math.cos(angle), .138 * math.sin(angle)
        cylinder(rotor, (0., 1.523, 0.), (x, 1.523, z), .008, "metal", BRASS, "satin", 9)
        finish = (.182 * math.cos(angle + .17), 1.524, .182 * math.sin(angle + .17))
        _turned(rotor, (x, 1.523, z), finish, ((0., .018), (.21, .030), (.73, .039),
                (1., .035), (1., .028), (.70, .023), (.38, .012)), "graphite", INK, "satin", 13)


# 只登记家具本身。风铃的顶部是吊点，落地件的最低位置是摆放平面。
BUILDERS = {
    "clothes_drying_rack": clothes_drying_rack,
    "wind_chime": wind_chime,
    "freestanding_hammock": freestanding_hammock,
    "weighted_parasol": weighted_parasol,
    "pedestal_bird_feeder": pedestal_bird_feeder,
    "small_fountain": small_fountain,
    "courtyard_stone_lantern": courtyard_stone_lantern,
    "barbecue_grill": barbecue_grill,
    "weather_station": weather_station,
}

ITEMS = {
    "clothes_drying_rack": {"name": "晾衣架", "motion": [("MotionDryingLinen", "rx", 4., 2.70, "idle"),
                                                      ("MotionDryingTowel", "rx", -3., 3.15, "idle", .54)]},
    "wind_chime": {"name": "风铃", "mount": "ceiling",
                   "motion": [("MotionChimeSail", "rx", -10., 1.73, "swing"),
                              ("MotionChimeSail", "rz", 5., 1.52, "swing"),
                              ("MotionChimeTube1", "rz", 6., 1.41, "swing", .035),
                              ("MotionChimeTube2", "rx", -7., 1.58, "swing", .085),
                              ("MotionChimeTube3", "rz", -5., 1.36, "swing", .139),
                              ("MotionChimeTube4", "rx", 7., 1.47, "swing", .109),
                              ("MotionChimeTube5", "rz", -6., 1.60, "swing", .059),
                              ("MotionChimeTube6", "rx", 5., 1.32, "swing", .021)]},
    "freestanding_hammock": {"name": "吊床", "motion": [("MotionHammockSling", "rx", 3.5, 1.57, "swing")]},
    "weighted_parasol": {"name": "遮阳伞", "motion": [("MotionParasolCanopy", "ry", -8., 1.23, "swing")]},
    "pedestal_bird_feeder": {"name": "鸟食器"},
    "small_fountain": {"name": "小型喷泉", "motion": [("MotionFountainJet", "sy", .18, 1.27, "idle"),
                                                   ("MotionFountainOverflow", "rx", 2.7, 1.69, "idle")]},
    "courtyard_stone_lantern": {"name": "庭院石灯", "category": "light"},
    "barbecue_grill": {"name": "烧烤炉", "motion": [("MotionGrillLid", "rx", 7., .88, "open")]},
    "weather_station": {"name": "气象观测仪", "motion": [("MotionWeatherCups", "ry", 360., 2.30, "loop"),
                                                      ("MotionWeatherVane", "ry", -11., 1.03, "swing")]},
}
