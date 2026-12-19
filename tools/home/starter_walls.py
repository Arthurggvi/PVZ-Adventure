"""室内墙体、双面灰泥、门窗和可卸下的连接填墙。"""
import math
from dataclasses import dataclass

from starter_geometry import box, extrude, quaternion_y, shade
from starter_gltf import Mesh
from starter_joinery import door, interior_door, window

THICKNESS = .32


@dataclass(frozen=True)
class Opening:
    kind: str
    x: float
    width: float
    bottom: float
    top: float
    name: str = ""

    def half_at(self, y):
        radius = self.width * .5
        if self.kind != "door" or y <= self.top - radius:
            return radius
        return math.sqrt(max(0., radius ** 2 - (y - self.top + radius) ** 2))


def _plaster(mesh, profile, low, high, paint, side=-1, tile=False):
    """把墙脚和墙角的柔和接触暗部写入顶点。窗孔、门孔均为真实几何。"""
    left0, base = profile[0]
    right0 = profile[1][0]
    right1, top = profile[2]
    left1 = profile[3][0]
    parts = max(1, math.ceil(max(right0 - left0, right1 - left1) / (.38 if tile else .39)))
    for i in range(parts):
        a, b = i / parts, (i + 1) / parts
        points = [(left + (right - left) * f, y, side * .162)
                  for y, left, right, f in ((base, left0, right0, a), (base, left0, right0, b),
                                           (top, left1, right1, b), (top, left1, right1, a))]
        colors = []
        for x, y, _ in points:
            contact = math.exp(-y / .205)
            corner = math.exp(-max(0., min(x - low, high - x)) / .25)
            colors.append(tuple(v * (1.0 - .15 * contact - .095 * corner) for v in paint))
        mesh.face(points, (0, 0, side), "wall_tile" if tile else "plaster",
                  ((0, 1), (1, 1), (1, 0), (0, 0)) if tile else None, colors=colors)


def _wall_shell(core, inside, reverse_parts, low, high, height, gaps, paint, tiled):
    fixed = (0., .17, .44, .81, 1.16, 2.76, height)
    edges = {y for y in fixed if y <= height}
    for gap in gaps:
        edges.update((gap.bottom, gap.top))
        if gap.kind == "door":
            radius = gap.width * .5
            edges.update(gap.top - radius + radius * math.sin(step * math.pi / 32) for step in range(16))
    edges = sorted(edges)
    for base, top in zip(edges, edges[1:]):
        cursor = (low, low)
        active = sorted((gap for gap in gaps if gap.bottom < top - .0001 and gap.top >= top - .0001),
                        key=lambda gap: gap.x)
        for gap in [*active, None]:
            edge = (high, high) if gap is None else tuple(gap.x - gap.half_at(y) for y in (base, top))
            if min(edge[0] - cursor[0], edge[1] - cursor[1]) > .001:
                profile = [(cursor[0], base), (edge[0], base), (edge[1], top), (cursor[1], top)]
                # 剖面的哑光芯材稍深，顶光下仍与米灰色面漆有层次。
                extrude(core, profile, -THICKNESS * .5, THICKNESS * .5, "plaster", shade(.55, .015))
                _plaster(inside, profile, low, high, paint, tile=tiled and top <= 1.161)
                for left, right, _, reverse in reverse_parts:
                    # 共用墙芯，背面的饰面在两个房间的接缝处独立。
                    x0, x1 = max(left, cursor[0]), min(right, edge[0])
                    x2, x3 = max(left, cursor[1]), min(right, edge[1])
                    if min(x1-x0, x3-x2) > .001:
                        clipped = ((x0,base),(x1,base),(x3,top),(x2,top))
                        _plaster(reverse, clipped, low, high, (.97, .96, .94), 1)
            if gap is not None:
                cursor = tuple(gap.x + gap.half_at(y) for y in (base, top))


def _skirting(mesh, low, high):
    for sign in (-1, 1):
        inner, outer = sorted((sign * .154, sign * .203))
        box(mesh, (low, .009, inner), (high, .118, outer), "timber", .009, shade(.83), longitudinal=0)


def _jamb(mesh, x0, x1, height):
    for sign in (-1, 1):
        inner, outer = sorted((sign * .152, sign * .208))
        for x in (x0, x1):
            box(mesh, (x - .044, .012, inner), (x + .044, height + .07, outer), "timber", .009, shade(.92))
        box(mesh, (x0 - .064, height - .039, inner), (x1 + .064, height + .076, outer),
            "timber", .012, shade(.92), longitudinal=0)


def build_wall(scene, name, low, high, position, angle, gaps=(), height=3.2, paint=(1., .99, .97),
               tiled=False, reverse_sections=()):
    node = scene.node(name, position=position, rotation=quaternion_y(angle))
    core, inside, trim, frames = Mesh(), Mesh(), Mesh(), Mesh()
    reverse_parts = [(left, right, suffix, Mesh()) for left, right, suffix in (reverse_sections or ((low,high,""),))]
    _wall_shell(core, inside, reverse_parts, low, high, height, gaps, paint, tiled)
    cursor = low
    for gap in sorted((opening for opening in gaps if opening.kind != "window"), key=lambda item: item.x):
        x0, x1 = gap.x - gap.width * .5, gap.x + gap.width * .5
        _skirting(trim, cursor, x0)
        if gap.kind == "portal":
            tag = "Infill" + gap.name
            insert = scene.node(tag, node)
            skin, opposite, slab = Mesh(), Mesh(), Mesh()
            box(slab, (x0, 0., -.16), (x1, gap.top, .16), "plaster", tint=shade(.78, .018))
            bands = (0., .17, .44, .81, gap.top)
            for base, top in zip(bands, bands[1:]):
                profile = ((x0, base), (x1, base), (x1, top), (x0, top))
                _plaster(skin, profile, low, high, paint)
                _plaster(opposite, profile, low, high, (.97, .96, .94), 1)
            _skirting(slab, x0, x1)
            scene.node(tag + "Core", insert, slab)
            scene.node(tag + "InteriorFinish", insert, skin)
            scene.node(tag + "ReverseFinish", insert, opposite)
            jamb = Mesh()
            _jamb(jamb, x0, x1, gap.top)
            scene.node("Reveal" + gap.name, node, jamb)
            threshold = Mesh()
            box(threshold, (x0+.013,-.073,-.181), (x1-.013,.005,.181), "timber", .006, shade(.91), longitudinal=0)
            scene.node("Threshold" + gap.name, mesh=threshold, position=position, rotation=quaternion_y(angle))
            leaf = Mesh()
            interior_door(leaf, x0, x1, gap.top)
            scene.node("RoomDoor" + gap.name, node, leaf)
        if gap.kind == "interior":
            _jamb(frames, x0, x1, gap.top)
            interior_door(frames, x0, x1, gap.top)
        if gap.kind == "door":
            door(frames, gap.x, gap.top - gap.width * .5, gap.width * .5)
        cursor = x1
    _skirting(trim, cursor, high)
    if height > 2.5:
        for sign in (-1, 1):
            depth = sorted((sign * .151, sign * .232))
            box(trim, (low, height - .204, depth[0]), (high, height - .047, depth[1]),
                "timber", .012, shade(.77), longitudinal=0)
    for gap in gaps:
        if gap.kind == "window":
            window(frames, gap.x - gap.width / 2., gap.x + gap.width / 2., gap.bottom, gap.top)
    scene.node(name + "Core", node, core)
    scene.node(name + "InteriorFinish", node, inside)
    for _, _, suffix, reverse in reverse_parts:
        scene.node(name + "ReverseFinish" + suffix, node, reverse)
    scene.node(name + "Dressing", node, trim)
    if frames.surfaces:
        scene.node(name + "WindowAndDoor", node, frames)
    return node


def build_walls(scene):
    build_wall(scene, "WallFront", -3., 3., (0., 0., 2.84), 0., [
        Opening("window", -1.37, 1.24, 1.046, 2.207), Opening("door", 1.34, 1.30, 0., 2.199)])
    build_wall(scene, "WallBack", -3., 3., (0., 0., -2.84), math.pi, [
        Opening("portal", -1.93, 1.12, 0., 2.26, "Bath"),
        Opening("portal", 1.86, 1.12, 0., 2.26, "Bedroom")],
        reverse_sections=((-3.,-1.,"Bath"),(-1.,3.,"Bedroom")))
    build_living_left(scene)
    build_wall(scene, "WallRight", -2.68, 2.68, (2.84, 0., 0.), math.pi / 2, [
        Opening("portal", .57, 1.12, 0., 2.26, "Kitchen")])


def build_living_left(scene, tall_window=False):
    """客厅左墙从原墙轴和同一个入口生成，可把原窗洞下沿延至地坪。"""
    return build_wall(scene, "WallLeft", -2.68, 2.68, (-2.84, 0., 0.), -math.pi / 2, [
        Opening("window", -1.06, 1.26, .10 if tall_window else 1.03, 2.224),
        Opening("portal", .91, 1.12, 0., 2.26, "LivingWing")])
