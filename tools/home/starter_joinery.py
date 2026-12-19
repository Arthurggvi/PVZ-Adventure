"""带玻璃、压线、真实门板开孔和活动构件外形的门窗。"""
import math

from starter_geometry import box, cylinder, extrude, shade


def _profile(x, bottom, spring, radius, segments=16):
    return [(x - radius, bottom), (x + radius, bottom), *[
        (x + radius * math.cos(i * math.pi / segments), spring + radius * math.sin(i * math.pi / segments))
        for i in range(segments + 1)]]


def _arch_band(mesh, x, spring, inner, outer, low, high, finish, courses, gap=0., tint=1.):
    for index in range(courses):
        start, end = math.pi * index / courses + gap, math.pi * (index + 1) / courses - gap
        points = [(x + radius * math.cos(angle), spring + radius * math.sin(angle))
                  for radius, angle in ((inner, start), (outer, start), (outer, end), (inner, end))]
        extrude(mesh, points, low, high + (.008 if index == courses // 2 else 0.),
                finish, shade(tint + (index % 4) * .033))


def window(mesh, left, right, bottom, top):
    """三段式窗框穿过墙厚，包含室内窗台、交叉木棂与四片玻璃。"""
    mid, center = (left + right) * .5, (bottom + top) * .5
    # 双面窗套收住厚墙的窗洞。
    for sign in (-1, 1):
        inner, outer = sorted((sign * .126, sign * .225))
        box(mesh, (left - .067, bottom - .10, inner), (right + .067, bottom + .014, outer),
            "limestone", .016, shade(.98))
        for x in (left, right):
            box(mesh, (x - .048, bottom + .015, inner), (x + .058, top + .036, outer),
                "timber", .013, shade(.77 if sign == 1 else .88))
        box(mesh, (left - .08, top - .048, inner), (right + .08, top + .055, outer),
            "timber", .013, shade(.90), longitudinal=0)
    for x in (left + .021, right - .021):
        box(mesh, (x - .036, bottom, -.15), (x + .036, top, .165), "timber", .009, shade(.89))
    box(mesh, (mid - .031, bottom, -.067), (mid + .031, top, .061), "timber", .009, shade(.91))
    for y in (bottom + .033, center, top - .032):
        box(mesh, (left + .034, y - .031, -.074), (right - .034, y + .031, .065),
            "timber", .009, shade(.96), longitudinal=0)
    for u0, u1 in ((left + .057, mid - .027), (mid + .027, right - .057)):
        for v0, v1 in ((bottom + .059, center - .030), (center + .030, top - .059)):
            mesh.face(((u0, v0, .006), (u1, v0, .006), (u1, v1, .006), (u0, v1, .006)),
                      (0, 0, 1), "glaze", ((.02, .96), (.98, .96), (.98, .04), (.02, .04)), material="glass")


def door(mesh, x, spring, radius):
    """木门在拱形砌体洞口中，玻璃上方靠真实弧形木料闭合。"""
    outer = radius - .055
    glass = .339
    glass_bottom = 1.305
    slab_back, slab_front = .059, .139
    for index in range(7):
        a = x - outer + (2 * outer * index / 7)
        b = x - outer + (2 * outer * (index + 1) / 7)
        box(mesh, (a + .002, .038, slab_back), (b - .002, glass_bottom + .003, slab_front),
            "timber", .004, shade(.76 + (index % 3) * .07, .048))
    for side in (-1, 1):
        u0, u1 = sorted((x + side * glass, x + side * outer))
        box(mesh, (u0, glass_bottom, slab_back), (u1, spring + .003, slab_front),
            "timber", .009, shade(.82, .05))
        u0, u1 = sorted((x + side * .105, x + side * .371))
        for z in (.048, .140):
            box(mesh, (u0, .30, z), (u1, 1.03, z + .018), "timber", .016, shade(.70, .036))
            box(mesh, (u0 + .037, .343, z + .012), (u1 - .037, .987, z + .025), "timber", .015, shade(.91, .039))
    _arch_band(mesh, x, spring, glass, outer, slab_back, slab_front, "timber", 16, tint=.80)
    for y in (.204, 1.115, 1.265):
        for z in (.036, .135):
            box(mesh, (x - outer + .019, y, z), (x + outer - .019, y + .068, z + .032),
                "timber", .012, shade(.87, .026), longitudinal=0)
    glazing = _profile(x, glass_bottom, spring, glass - .018)
    extrude(mesh, glazing, .091, .098, "glaze", material="glass")
    box(mesh, (x - .024, glass_bottom, .073), (x + .024, spring + glass - .013, .153), "timber", .006)
    box(mesh, (x - glass, spring - .018, .074), (x + glass, spring + .021, .151), "timber", .006, longitudinal=0)
    # 木门套与拱券收住完整门洞。
    for side in (-1, 1):
        u0, u1 = sorted((x + side * outer, x + side * (radius + .054)))
        box(mesh, (u0, .016, -.19), (u1, spring + .001, .231), "timber", .012, shade(.80, .029))
    _arch_band(mesh, x, spring, outer, radius + .049, -.198, .233, "timber", 16, tint=.79)
    box(mesh, (x - radius - .079, .005, -.197), (x + radius + .080, .049, .236),
        "granite", .014, shade(.95), longitudinal=0)
    for y in (.47, 1.45):
        box(mesh, (x - .488, y, .153), (x - .307, y + .037, .183), "graphite", .007, shade(.76), "satin")
    for front in (-1, 1):
        z = .1 + .051 * front
        knob_x = x + .366
        cylinder(mesh, (knob_x, 1.00, z), (knob_x, 1.00, z + .021 * front), .047,
                 "metal", (.94, .65, .34), "satin")
        cylinder(mesh, (knob_x, 1.00, z + .011 * front), (knob_x, 1.00, z + .075 * front), .029,
                 "metal", (1.20, .80, .43), "satin")


def interior_door(mesh, x0, x1, height):
    """单间观察用的实木门扇，保留门缝、双侧压线与铜柄。"""
    box(mesh, (x0+.042,.022,-.043), (x1-.042,height-.047,.044),
        "timber", .012, (.77,.83,.78))
    for sign in (-1, 1):
        thin, deep = sorted((sign*.041, sign*.063))
        for bottom, top in ((.27,1.03),(1.16,height-.252)):
            box(mesh, (x0+.163,bottom,thin), (x1-.163,top,deep),
                "timber", .012, (.62,.70,.67))
            inner, outer = sorted((sign*.061, sign*.072))
            box(mesh, (x0+.194,bottom+.030,inner), (x1-.194,top-.030,outer),
                "timber", .008, (.82,.89,.83))
        knob = x1-.186
        cylinder(mesh, (knob,1.06,sign*.045), (knob,1.06,sign*.100), .034,
                 "metal", (.99,.71,.43), "satin", 12)
        cylinder(mesh, (knob-.052,1.06,sign*.098), (knob+.025,1.06,sign*.098), .013,
                 "metal", (.99,.71,.43), "satin", 10)
