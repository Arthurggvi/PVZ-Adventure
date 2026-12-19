"""按家园物品 ID 导出可单独摆放的米制家具。"""
import interior_furniture as fixtures
import interior_lounge as lounge
from starter_gltf import Mesh, Scene
from starter_planter import flower_pot

# 导出文件名作为家园家具目录中的稳定模型 ID。
FURNITURE_BUILDERS = {
    "lounge_sofa": lounge.lounge_sofa,
    "lounge_coffee_table": lounge.lounge_coffee_table,
    "lounge_rug": lounge.lounge_rug,
    "kitchen_counter": fixtures.kitchen_counter,
    "kitchen_dining_table": fixtures.kitchen_dining_table,
    "kitchen_bench": fixtures.kitchen_bench,
    "kitchen_spice_rack": fixtures.kitchen_spice_rack,
    "bedroom_bed": fixtures.bedroom_bed,
    "bedroom_nightstand": fixtures.bedroom_nightstand,
    "bedroom_table_lamp": fixtures.bedroom_table_lamp,
    "bedroom_rug": fixtures.bedroom_rug,
    "bathroom_tub": fixtures.bathroom_tub,
    "bathroom_vanity": fixtures.bathroom_vanity,
    "bathroom_toilet": fixtures.bathroom_toilet,
    "attic_desk": lounge.attic_desk,
    "attic_stool": lounge.attic_stool,
    "attic_chest": lounge.attic_chest,
    "attic_rug": lounge.attic_rug,
    "attic_table_lamp": lounge.attic_table_lamp,
    "ceramic_flower_pot": flower_pot,
}


class FurnitureMesh(Mesh):
    """保留同一米制坐标下的固定部分和可动部件。"""

    def __init__(self):
        super().__init__()
        self.parts = {}

    def part(self, name, pivot):
        """为独立部件建立实际铰点，顶点仍按源坐标绘制。"""
        if name not in self.parts:
            self.parts[name] = (pivot, Mesh())
        origin, part = self.parts[name]
        if origin != pivot:
            raise ValueError(f"Conflicting pivot for {name}: {origin} and {pivot}")
        return part


def furniture_models(identifiers=None):
    """生成底部中心对齐的家具。可指定一组目录身份单独烘焙。"""
    for identifier in FURNITURE_BUILDERS if identifiers is None else identifiers:
        scene, _ = compile_furniture(identifier, FURNITURE_BUILDERS[identifier])
        yield identifier, scene


def compile_furniture(identifier, build, compact=False):
    """共用实体底部、包络和锚点坐标。增量家具可去重相同顶点。"""
    mesh = FurnitureMesh()
    anchors = build(mesh) or {}
    meshes = [mesh, *(part for _, part in mesh.parts.values())]
    xs, ys, zs = zip(*(vertex[:3] for item in meshes for vertices, _ in item.surfaces.values() for vertex in vertices))
    center_x, center_z = (min(xs) + max(xs)) * .5, (min(zs) + max(zs)) * .5
    floor_y = min(ys)
    scene = Scene(identifier)
    if mesh.surfaces:
        _offset_mesh(mesh, (center_x, floor_y, center_z), compact)
        scene.node("FurnitureArt", mesh=mesh)
    for name, (pivot, part) in mesh.parts.items():
        if not part.surfaces:
            raise ValueError(f"Empty motion part {name} in {identifier}")
        x, y, z = pivot
        _offset_mesh(part, pivot, compact)
        scene.node(name, mesh=part, position=(x - center_x, y - floor_y, z - center_z))
    for name, (x, y, z) in anchors.items():
        scene.node(name, position=(x - center_x, y - floor_y, z - center_z))
    return scene, (max(xs) - min(xs), max(ys) - floor_y, max(zs) - min(zs))


def _offset_mesh(mesh, origin, compact):
    """换算到实际锚点，保持材质索引和法线。"""
    center_x, floor_y, center_z = origin
    for vertices, indices in mesh.surfaces.values():
        vertices[:] = [(x - center_x, y - floor_y, z - center_z, *attributes)
                       for x, y, z, *attributes in vertices]
        if compact:
            # 只合并完整属性相同的顶点，法线、UV 缝及硬边保留。
            by_attributes = {}
            points = []
            for i in range(len(indices)):
                vertex = vertices[indices[i]]
                key = tuple(round(value, 8) for value in vertex)
                if key not in by_attributes:
                    by_attributes[key] = len(points)
                    points.append(vertex)
                indices[i] = by_attributes[key]
            vertices[:] = points
