"""底座、铺地、门廊与房间内连续标高。"""
import random

from starter_geometry import beam, box, shade
from starter_gltf import Mesh
from starter_oak import HALF_SPAN

# 地板顶 Y=0；石质踏步最下一级接 -0.54 m 的地面。
ENTRY = (.28, 2.35, 1.51, 2.7)


def build_floor_section(scene):
    # 室内剖面地台和木地坪齐平，板侧提供完整厚度。
    mesh = Mesh()
    box(mesh, (-3., -.177, -3.), (3., -.037, 3.), "timber", .018, shade(.67, .024), longitudinal=2)
    scene.node("FloorSection", mesh=mesh)


def _wood_deck(scene):
    mesh = Mesh()
    r = HALF_SPAN
    u0, u1, v0, _ = ENTRY
    # 连续的木地坪实体，中间预留石砖玄关。木板缝与纹理在同一米制采样中。
    for left, right, front in ((-r, u0, r), (u0, u1, v0), (u1, r, r)):
        for height, normal in ((0., (0, 1, 0)), (-.039, (0, -1, 0))):
            quad = [(left, height, -r), (right, height, -r), (right, height, front), (left, height, front)]
            uv = [(.5 + x / (2. * r), .5 + z / (2. * r)) for x, _, z in quad]
            mesh.face(quad, normal, "oak_room", uv, material="oak")
    outline = ((-r, -r), (r, -r), (r, r), (u1, r), (u1, v0), (u0, v0), (u0, r), (-r, r))
    for (x, z), (next_x, next_z) in zip(outline, (*outline[1:], outline[0])):
        points = [(x, 0., z), (next_x, 0., next_z), (next_x, -.039, next_z), (x, -.039, z)]
        # 把边沿的厚度映回板面内侧，顶部纹理连续，立面也有独立的 UV 面积。
        edge_length = abs(next_z - z) + abs(next_x - x)
        nx, nz = (next_z - z) / edge_length, (x - next_x) / edge_length
        uv = [(.5 + (px + y * nx) / (2. * r), .5 + (pz + y * nz) / (2. * r)) for px, y, pz in points]
        mesh.face(points, (nx, 0, nz), "oak_room", uv, shade(.78), "oak")
    scene.node("FloorOak", mesh=mesh)


def build_floor(scene):
    _wood_deck(scene)
    rng = random.Random(182)
    u0, u1, v0, v1 = ENTRY
    tile = Mesh()
    box(tile, (u0, -.045, v0), (u1, -.004, v1), "granite", .003, shade(.55))
    for col in range(6):
        for row in range(3):
            left, right = u0 + (u1 - u0) * col / 6, u0 + (u1 - u0) * (col + 1) / 6
            near, far = v0 + (v1 - v0) * row / 3, v0 + (v1 - v0) * (row + 1) / 3
            box(tile, (left + .005, -.026, near + .005), (right - .005, .001, far - .005),
                "entry", .005, shade(rng.uniform(.85, 1.02), rng.uniform(-.025, .026)))
    box(tile, (u0 - .022, -.018, v0 - .028), (u1 + .023, .003, v0 + .013), "timber", .004, shade(.67), longitudinal=0)
    scene.node("EntryTiles", mesh=tile)
