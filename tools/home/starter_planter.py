"""海滨家园的空陶花盆与承水托盘，共用室内陶器材质。"""
from interior_furniture import pottery_surface

# 赤陶、圆唇磨痕与薄釉的线性色，叠在共享陶瓷图集上。
FOOT = (.57, .29, .19)
CLAY = (.90, .51, .36)
BURNISHED = (.98, .62, .45)
INNER = (.64, .34, .23)
SEA_GLASS = (.45, .67, .62)
IVORY = (.94, .87, .73)

# 托盘有独立的卷边和浅槽，最底一圈贴地。每圈为米制高度、半径和色调。
SAUCER = (
    (.000, .238, FOOT), (.003, .252, FOOT), (.010, .269, FOOT),
    (.023, .282, CLAY), (.037, .289, CLAY), (.051, .290, CLAY),
    (.062, .285, BURNISHED), (.066, .277, BURNISHED),
    (.061, .269, CLAY), (.051, .265, CLAY),
    (.036, .253, INNER), (.032, .237, INNER),
)

# 从盆底排水孔下缘绕过盆脚、盆壁、厚唇及内壁，再回到孔下缘。
BOWL = (
    (.036, .026, FOOT), (.036, .146, FOOT), (.032, .157, FOOT),
    (.032, .176, FOOT), (.042, .183, CLAY), (.059, .186, CLAY),
    (.074, .194, BURNISHED), (.091, .200, CLAY),
    (.158, .214, CLAY), (.230, .230, CLAY), (.290, .244, CLAY),
    (.303, .248, CLAY), (.305, .249, IVORY), (.311, .251, IVORY),
    (.313, .252, SEA_GLASS), (.333, .259, SEA_GLASS),
    (.340, .268, SEA_GLASS), (.352, .276, SEA_GLASS),
    (.354, .277, IVORY), (.371, .280, IVORY),
    (.387, .275, IVORY), (.396, .267, IVORY), (.399, .257, IVORY),
    (.396, .247, IVORY), (.387, .241, IVORY),
    (.379, .239, BURNISHED), (.356, .237, BURNISHED),
    (.309, .224, CLAY), (.228, .204, INNER), (.121, .179, INNER),
    (.085, .167, INNER), (.074, .155, INNER), (.071, .141, INNER),
    (.070, .034, INNER), (.065, .026, FOOT), (.057, .023, FOOT),
    (.042, .023, FOOT), (.036, .026, FOOT),
)


def flower_pot(mesh):
    """写入盆身和托盘，返回盆内底部的局部定位点。"""
    for profile, closed in ((SAUCER, False), (BOWL, True)):
        rings = [(height, radius, radius) for height, radius, _ in profile]  # 连续圆形截面。
        colors = [tint for _, _, tint in profile]  # 盆缘釉线与裸陶共用一个材质槽。
        pottery_surface(mesh, 0., 0., rings, sides=40, ring_colors=colors, closed=closed)
    return {"PotInterior": (0., .071, 0.)}
