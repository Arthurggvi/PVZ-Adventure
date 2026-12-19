"""车制底座、暖铜立杆和有内衬的细褶亚麻灯罩。"""
import math

from starter_geometry import cylinder, lathe, shade
from starter_gltf import Mesh, Scene


def _shade_ring(radius, height, pleat=0., sides=72):
    ring = []
    for i in range(sides):
        angle = i * math.tau / sides
        r = radius + pleat * math.cos(angle * 18)
        ring.append((r * math.cos(angle), height, r * math.sin(angle)))
    return ring


def build_lamp():
    scene = Scene("FloorLamp")
    art = Mesh()
    bronze = (.82, .60, .37)
    green = (.53, .70, .62)
    lathe(art, (0, .002, 0), (0, .081, 0),
          ((0., .205), (.12, .229), (.40, .239), (.70, .233), (.91, .210), (1., .152)),
          "graphite", green, "satin", 32)
    cylinder(art, (0, .060, 0), (0, .096, 0), .048, "metal", bronze, "satin", 16)
    cylinder(art, (0, .092, 0), (0, 1.425, 0), .022, "metal", bronze, "satin", 16)
    for y in (.138, .991, 1.403):
        cylinder(art, (0, y, 0), (0, y + .037, 0), .033, "metal", bronze, "satin", 16)
    for angle in (0., math.tau / 3, math.tau * 2 / 3):
        dx, dz = math.cos(angle), math.sin(angle)
        cylinder(art, (.018 * dx, 1.425, .018 * dz), (.109 * dx, 1.642, .109 * dz),
                 .0075, "metal", bronze, "satin", 8)
    outer_low = _shade_ring(.264, 1.36, .0045)
    outer_high = _shade_ring(.147, 1.695, .002)
    inner_low = _shade_ring(.254, 1.359, .0045)
    inner_high = _shade_ring(.139, 1.692, .002)
    for i, a in enumerate(outer_low):
        j = (i + 1) % len(outer_low)
        radial = (a[0], .06, a[2])
        high = (i / len(outer_low), .12)
        low = (i / len(outer_low), .88)
        next_high = ((i + 1) / len(outer_low), .12)
        next_low = ((i + 1) / len(outer_low), .88)
        linen = shade(.94 if i % 4 in (0, 3) else .86, .026)
        art.face((a, outer_high[i], outer_high[j], outer_low[j]), radial, "porcelain",
                 (low, high, next_high, next_low), linen, "lamp_shade")
        art.face((inner_low[i], inner_high[i], inner_high[j], inner_low[j]),
                 (-a[0], -.06, -a[2]), "porcelain", (low, high, next_high, next_low), shade(.77, .04), "lamp_shade")
        art.face((a, inner_low[i], inner_low[j], outer_low[j]), (0, -1, 0), "timber",
                 ((0,.48),(1,.48),(1,.52),(0,.52)), shade(.93))
        art.face((outer_high[i], inner_high[i], inner_high[j], outer_high[j]), (0, 1, 0), "timber",
                 ((0,.48),(1,.48),(1,.52),(0,.52)), shade(.93))
    scene.node("LampArt", mesh=art)
    return scene
