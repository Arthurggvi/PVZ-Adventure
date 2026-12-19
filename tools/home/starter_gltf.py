"""把家园米制网格写入 GLB。贴图单独引用，因此三个资产可共享同一张图集。"""
import json
import struct
from copy import deepcopy
from pathlib import Path

from starter_surfaces import atlas_uv


class Mesh:
    """按材质累积面与顶点颜色，输出前统一计算正面绕序。"""

    def __init__(self):
        self.surfaces = {}

    def face(self, points, direction, finish, uv=None, tint=(1., 1., 1.), material="matte", normals=None, colors=None):
        """direction 为外侧法线参考，uv 为纹理单元内的米制或归一化坐标。"""
        if len(points) < 3:
            return
        delta = sub(points[1], points[0])
        normal = unit(cross(delta, sub(points[2], points[0])))
        if normal == (0., 0., 0.):
            return
        reversed_face = dot(normal, direction) < 0.
        normal = mul(normal, -1.) if reversed_face else normal
        vertices, indices = self.surfaces.setdefault(material, ([], []))
        base = len(vertices)
        if uv is None:
            major = max(range(3), key=lambda axis: abs(normal[axis]))
            u, v = ((2, 1), (0, 2), (0, 1))[major]
            uv = [(point[u], point[v]) for point in points]
        for index, (point, st) in enumerate(zip(points, uv)):
            paint = tuple(min(1., max(0., value)) for value in (tint if colors is None else colors[index]))
            vertex_normal = normals[index] if normals is not None else normal
            vertices.append((*point, *vertex_normal, *atlas_uv(finish, *st), *paint))
        for offset in range(1, len(points) - 1):
            ends = (base + offset + 1, base + offset) if reversed_face else (base + offset, base + offset + 1)
            indices.extend((base, *ends))

    def triangle_count(self):
        return sum(len(indices) // 3 for _, indices in self.surfaces.values())


def add(a, b):
    return tuple(x + y for x, y in zip(a, b))


def sub(a, b):
    return tuple(x - y for x, y in zip(a, b))


def mul(a, scalar):
    return tuple(x * scalar for x in a)


def dot(a, b):
    return sum(x * y for x, y in zip(a, b))


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def unit(v):
    length = dot(v, v) ** .5
    return mul(v, 1. / length) if length > 1.e-12 else (0., 0., 0.)


class Scene:
    """GLB 树中的节点就是可装配部件；传入已有网格编号可共享网格。"""

    # 通电阶段由家园控制，这些材质只为灯芯保留与普通表面相同的底色和光泽。
    _BASE_SURFACES = ("matte", "satin", "glass", "oak")
    _EMITTER_SURFACES = {
        "lamp": ("matte", "LampEmitter"),
        "lamp_satin": ("satin", "LampEmitterSatin"),
        "lamp_glass": ("glass", "LampEmitterGlass"),
        "lamp_shade": ("matte", "LampEmitterShade"),
        "lamp_warm": ("satin", "LampEmitterWarm"),
    }

    def __init__(self, name, room_floor=False):
        self.binary = bytearray()
        self.triangles = []
        self._emitter_indices = {}  # 仅含本模型实际使用的灯材质，不扩大普通家具的文件。
        self.doc = {
            "asset": {"version": "2.0", "generator": "PVZ-Adventure · Starter House"},
            "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"name": name}],
            "meshes": [], "accessors": [], "bufferViews": [],
            "samplers": [{"magFilter": 9729, "minFilter": 9987, "wrapS": 33071, "wrapT": 33071}],
            "images": [{"uri": "starter_surfaces.png"}, {"uri": "starter_roughness.png"}],
            "textures": [{"sampler": 0, "source": 0}, {"sampler": 0, "source": 1}],
            "materials": [
                self._material("Painted surfaces", 1., 0., rough_texture=True),
                self._material("Satin hardware", .72, .17, rough_texture=True),
                self._material("Sea-green glazing", .36, 0., .57),
            ],
        }
        if room_floor:
            self.doc["images"].append({"uri": "starter_oak.png"})
            self.doc["textures"].append({"sampler": 0, "source": 2})
            self.doc["materials"].append(self._material("Oil-finished oak", .73, 0., base=2))

    @staticmethod
    def _material(name, roughness, metallic, alpha=1., base=0, rough_texture=False):
        finish = {"baseColorTexture": {"index": base}, "baseColorFactor": [1., 1., 1., alpha],
                  "roughnessFactor": roughness, "metallicFactor": metallic}
        if rough_texture:
            finish["metallicRoughnessTexture"] = {"index": 1}
        material = {"name": name, "pbrMetallicRoughness": finish}
        if alpha < 1.:
            material.update(alphaMode="BLEND", doubleSided=True)
        return material

    def node(self, name, parent=0, mesh=None, position=None, rotation=None):
        node = {"name": name}
        if mesh is not None:
            node["mesh"] = mesh if isinstance(mesh, int) else self.mesh(name, mesh)
        if position is not None:
            node["translation"] = position
        if rotation is not None:
            node["rotation"] = rotation
        index = len(self.doc["nodes"])
        self.doc["nodes"].append(node)
        self.doc["nodes"][parent].setdefault("children", []).append(index)
        return index

    def mesh(self, name, mesh):
        primitives = []
        for material, (vertices, indices) in mesh.surfaces.items():
            columns = ((0, 3, "POSITION"), (3, 6, "NORMAL"), (6, 8, "TEXCOORD_0"), (8, 11, "COLOR_0"))
            attributes = {}
            for start, end, meaning in columns:
                values = [vertex[start:end] for vertex in vertices]
                data = struct.pack("<" + "f" * (len(values) * (end - start)), *(v for row in values for v in row))
                accessor = self._access(data, 5126, f"VEC{end - start}", len(values), 34962)
                if meaning == "POSITION":
                    self.doc["accessors"][accessor].update(
                        min=[min(column) for column in zip(*values)], max=[max(column) for column in zip(*values)])
                attributes[meaning] = accessor
            kind, code = ("H", 5123) if len(vertices) < 65536 else ("I", 5125)
            elements = self._access(struct.pack("<" + kind * len(indices), *indices), code, "SCALAR", len(indices), 34963)
            primitives.append({"attributes": attributes, "indices": elements, "material": self._material_index(material)})
        index = len(self.doc["meshes"])
        self.doc["meshes"].append({"name": name, "primitives": primitives})
        self.triangles.append(mesh.triangle_count())
        return index

    def _material_index(self, surface):
        """按模型实际使用的表面 [surface] 返回标准或发光材质的位置。"""
        if surface not in self._EMITTER_SURFACES:
            return self._BASE_SURFACES.index(surface)
        if surface not in self._emitter_indices:
            base, name = self._EMITTER_SURFACES[surface]
            materials = self.doc["materials"]
            emitter = deepcopy(materials[self._BASE_SURFACES.index(base)])
            emitter["name"] = name
            self._emitter_indices[surface] = len(materials)
            materials.append(emitter)
        return self._emitter_indices[surface]

    def _access(self, data, component, shape, count, target):
        offset = len(self.binary)
        self.binary.extend(data)
        self.binary.extend(b"\0" * (-len(self.binary) % 4))
        view = len(self.doc["bufferViews"])
        self.doc["bufferViews"].append({"buffer": 0, "byteOffset": offset, "byteLength": len(data), "target": target})
        access = len(self.doc["accessors"])
        self.doc["accessors"].append({"bufferView": view, "componentType": component, "count": count, "type": shape})
        return access

    def write(self, path: Path):
        root = self.doc["nodes"].pop(0)
        self.doc["scenes"] = [{"name": root["name"], "nodes": [index - 1 for index in root["children"]]}]
        for node in self.doc["nodes"]:
            if "children" in node:
                node["children"] = [index - 1 for index in node["children"]]
        self.doc["buffers"] = [{"byteLength": len(self.binary)}]
        header = json.dumps(self.doc, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
        header += b" " * (-len(header) % 4)
        length = 28 + len(header) + len(self.binary)
        with path.open("wb") as glb:
            glb.write(struct.pack("<4sII", b"glTF", 2, length))
            glb.write(struct.pack("<I4s", len(header), b"JSON"))
            glb.write(header)
            glb.write(struct.pack("<I4s", len(self.binary), b"BIN\0"))
            glb.write(self.binary)
        triangles = sum(self.triangles[node["mesh"]] for node in self.doc["nodes"] if "mesh" in node)
        print(f"{path.name}: {triangles:,} triangles across {len(self.doc['meshes'])} meshes")
