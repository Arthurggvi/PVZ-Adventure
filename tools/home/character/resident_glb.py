"""把封板场景的蒙皮、表情与原地动作写入家园 GLB。单位为米。"""
import json
import struct
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix

# 从 Blender 的 Z 向上转换为 glTF 的 Y 向上，保留正手坐标系。
BASIS = np.array(((1, 0, 0), (0, 0, 1), (0, -1, 0)), dtype=np.float32)
CONVERSION = Matrix(BASIS.tolist()).to_4x4()
INVERSE_CONVERSION = CONVERSION.inverted()
# 只输出这三段动作真正使用的面部形变。其他脸型调整已烘入中性素体。
SHAPES = (
    "Fcl_EYE_Close", "Fcl_BRW_Sorrow", "Fcl_MTH_A", "Fcl_MTH_Fun",
    "Fcl_MTH_Up", "Fcl_MTH_Down", "Fcl_MTH_Sorrow", "Gardener / tears",
)
VECTORS = {"translation": "VEC3", "rotation": "VEC4"}


def read_array(collection, prop, width, dtype):
    """从 Blender 的集合批量读出逐元素数据；一维属性仍保留元素维。"""
    values = np.empty(len(collection) * width, dtype=dtype)
    collection.foreach_get(prop, values)
    return values.reshape(-1, width)


def local_transform(bone):
    """以父骨为基准的位移、四元数 XYZW 和缩放。"""
    local = bone.parent.matrix.inverted() @ bone.matrix if bone.parent else bone.matrix
    translation, rotation, scale = (CONVERSION @ local @ INVERSE_CONVERSION).decompose()
    return {
        "translation": list(translation),
        "rotation": [rotation.x, rotation.y, rotation.z, rotation.w],
        "scale": list(scale),
    }


def capture(rig, face):
    """逐帧求值 Blender 驱动，再回到待机起点供静态网格烘焙。"""
    scene = bpy.context.scene
    animation_data = rig.animation_data
    bones = list(rig.pose.bones)
    keys = face.data.shape_keys.key_blocks
    clips = {}
    for track in animation_data.nla_tracks:
        track.mute = True
    for name in ("Idle", "Cry", "Walk"):
        action = bpy.data.actions[name]
        animation_data.action = action
        animation_data.action_slot = action.slots[0]
        samples = []
        first, last = map(round, action.frame_range)
        for frame in range(first, last + 1):
            scene.frame_set(frame)
            samples.append((
                [local_transform(bone) for bone in bones],
                [keys[key].value for key in SHAPES],
                [rig[key] for key in ("Sob", "Tears", "Wipe")],
            ))
        clips[name] = samples
    idle = bpy.data.actions["Idle"]
    animation_data.action = idle
    animation_data.action_slot = idle.slots[0]
    scene.frame_set(round(idle.frame_range[0]))
    return bones, clips


class Document:
    """组织 GLB 二进制块及 JSON 索引，图片、动画与索引缓冲都四字节对齐。"""

    def __init__(self):
        self.binary = bytearray()
        self.data = {
            key: [] for key in ("buffers", "bufferViews", "accessors", "nodes", "meshes",
                                "skins", "animations", "images", "textures", "materials")
        }
        self.data.update(
            asset={"version": "2.0", "generator": "PVZ-Adventure / Shipa gardener"},
            samplers=[{"magFilter": 9729, "minFilter": 9987, "wrapS": 33071, "wrapT": 33071}],
            scene=0, scenes=[{"nodes": [0]}],
        )

    def append(self, table, item):
        entries = self.data[table]
        entries.append(item)
        return len(entries) - 1

    def buffer_view(self, payload, target=None):
        self.binary.extend(bytes(-len(self.binary) % 4))
        view = {"buffer": 0, "byteOffset": len(self.binary), "byteLength": len(payload)}
        if target is not None:
            view["target"] = target
        self.binary.extend(payload)
        return self.append("bufferViews", view)

    def accessor(self, values, kind, component=5126, target=None, bounds=False):
        # GL_FLOAT、UNSIGNED_INT、UNSIGNED_SHORT 对应 glTF 2.0 componentType。
        dtype = {5126: "<f4", 5125: "<u4", 5123: "<u2"}[component]
        array = np.ascontiguousarray(values, dtype=dtype)
        item = {"bufferView": self.buffer_view(array.tobytes(), target),
                "componentType": component, "count": len(array), "type": kind}
        if bounds:
            rows = array.reshape(len(array), -1)
            item.update(min=rows.min(axis=0).tolist(), max=rows.max(axis=0).tolist())
        return self.append("accessors", item)

    def paint(self, name, png):
        image = self.append("images", {"name": name, "mimeType": "image/png",
                                      "bufferView": self.buffer_view(png)})
        texture = self.append("textures", {"source": image, "sampler": 0})
        return self.append("materials", {
            "name": name, "doubleSided": True, "alphaMode": "MASK", "alphaCutoff": .40,
            "pbrMetallicRoughness": {"baseColorTexture": {"index": texture},
                                     "metallicFactor": 0, "roughnessFactor": 1},
        })

    def save(self, path):
        self.binary.extend(bytes(-len(self.binary) % 4))
        self.data["buffers"] = [{"byteLength": len(self.binary)}]
        header = json.dumps(self.data, separators=(",", ":")).encode()
        header += b" " * (-len(header) % 4)
        with Path(path).open("wb") as output:
            output.write(struct.pack("<4sII", b"glTF", 2, 28 + len(header) + len(self.binary)))
            output.write(struct.pack("<I4s", len(header), b"JSON"))
            output.write(header)
            output.write(struct.pack("<I4s", len(self.binary), b"BIN\0"))
            output.write(self.binary)


def skin_weights(obj, joint_index):
    """保留最有影响的四根骨骼，截断后重新归一化。"""
    groups = {group.index: joint_index[group.name] for group in obj.vertex_groups
              if group.name in joint_index}
    joints = np.zeros((len(obj.data.vertices), 4), dtype=np.uint16)
    weights = np.zeros(joints.shape, dtype=np.float32)
    for vertex in obj.data.vertices:
        contributions = [(binding.weight, groups[binding.group]) for binding in vertex.groups
                         if binding.group in groups and binding.weight > 0]
        if not contributions:
            raise ValueError(f"网格 {obj.name} 的顶点 {vertex.index} 缺少蒙皮权重")
        for slot, (weight, joint) in enumerate(sorted(contributions, reverse=True)[:4]):
            joints[vertex.index, slot] = joint
            weights[vertex.index, slot] = weight
    weights /= weights.sum(axis=1)[:, None]
    return joints, weights


def write_mesh(doc, obj, material, joint_index, original_face=None, neutral_weights=None):
    mesh = obj.data
    mesh.calc_loop_triangles()
    corners = read_array(mesh.loop_triangles, "loops", 3, "i").ravel()
    vertices = read_array(mesh.loops, "vertex_index", 1, "i")
    normals = read_array(mesh.corner_normals, "vector", 3, "f")
    uv = read_array(mesh.uv_layers["Game atlas"].data, "uv", 2, "f")
    uv[:, 1] = 1 - uv[:, 1]  # glTF 使用图像左上角坐标。
    columns = [vertices[corners], normals[corners].round(5), uv[corners]]
    if original_face:
        tear_uv = read_array(mesh.uv_layers["Gardener tears"].data, "uv", 2, "f")
        # 第二套 UV 是从眼睑向下展开的局部参数，不是图片坐标。
        columns.append(np.clip(tear_uv[corners], -1, 2))
    # 只在 UV 缝、法线缝和顶点索引真正不同的地方拆点。
    rows, indices = np.unique(np.column_stack(columns), axis=0, return_inverse=True)
    source_ids = rows[:, 0].astype("i")
    positions = read_array(mesh.vertices, "co", 3, "f")[source_ids]
    joints, weights = skin_weights(obj, joint_index)
    primary_uv = rows[:, 4:6] * (.5 if original_face else 1)
    attributes = {
        "NORMAL": doc.accessor(rows[:, 1:4] @ BASIS.T, "VEC3", target=34962),
        "TEXCOORD_0": doc.accessor(primary_uv, "VEC2", target=34962),
        "JOINTS_0": doc.accessor(joints[source_ids], "VEC4", 5123, 34962),
        "WEIGHTS_0": doc.accessor(weights[source_ids], "VEC4", target=34962),
    }
    primitive = {"attributes": attributes, "material": material,
                 "indices": doc.accessor(indices, "SCALAR", 5123 if len(rows) < 65536 else 5125, 34963)}
    result = {"name": obj.name, "primitives": [primitive]}
    if original_face:
        original_ids = read_array(mesh.attributes["Face source"].data, "value", 1, "i").ravel()[source_ids]
        attributes["TEXCOORD_1"] = doc.accessor(rows[:, 6:8], "VEC2", target=34962)
        primitive["targets"] = []
        for name, weight in zip(SHAPES, neutral_weights):
            key = original_face.data.shape_keys.key_blocks[name]
            delta = (read_array(key.data, "co", 3, "f")
                     - read_array(key.relative_key.data, "co", 3, "f"))[original_ids]
            # 烘焙时母版带默认微笑，基础位置先扣回，避免播放时叠加两次。
            positions -= weight * delta
            primitive["targets"].append({"POSITION": doc.accessor(delta @ BASIS.T, "VEC3",
                                                                    target=34962, bounds=True)})
        names = [key.removeprefix("Gardener / ").removeprefix("Fcl_") for key in SHAPES]
        result.update(weights=neutral_weights, extras={"targetNames": names})
    attributes["POSITION"] = doc.accessor(positions @ BASIS.T, "VEC3", target=34962, bounds=True)
    print(f"{obj.name}: {len(rows)} vertices, {len(corners) // 3} triangles", flush=True)
    return doc.append("meshes", result)


def write_clips(doc, clips, neutral, face_node, control_node, fps):
    # 即使某个动作里肩膀不动，也要写回该关节，才能在擦泪后恢复原步态。
    moving = [
        (index, path) for index, base in enumerate(neutral[0]) for path in VECTORS
        if any(np.max(np.abs(np.asarray([frame[0][index][path] for frame in clip]) - base[path])) > 1e-5
               for clip in clips.values())
    ]
    for name, samples in clips.items():
        animation = {"name": name, "samplers": [], "channels": []}
        seconds = np.arange(len(samples)) / fps
        full_time = doc.accessor(seconds, "SCALAR", bounds=True)
        end_time = doc.accessor(seconds[[0, -1]], "SCALAR", bounds=True)

        def channel(node, path, values, kind):
            array = np.asarray(values, dtype="f")
            constant = np.max(np.abs(array - array[0])) < 1e-6
            if constant:
                array = array[[0, -1]]
            if path == "rotation":
                # 四元数相反数代表同一朝向；统一半球后插值不会整圈反转。
                for index in range(1, len(array)):
                    if array[index] @ array[index - 1] < 0:
                        array[index] *= -1
            output = doc.accessor(array.ravel() if path == "weights" else array, kind)
            sampler = len(animation["samplers"])
            animation["samplers"].append({"input": end_time if constant else full_time,
                                          "output": output, "interpolation": "LINEAR"})
            animation["channels"].append({"sampler": sampler, "target": {"node": node, "path": path}})

        for index, path in moving:
            channel(index + 1, path, [sample[0][index][path] for sample in samples], VECTORS[path])
        channel(face_node, "weights", [sample[1] for sample in samples], "SCALAR")
        channel(control_node, "translation", [sample[2] for sample in samples], "VEC3")
        doc.append("animations", animation)


def export(path, body, head, original_face, bones, clips, body_png, face_png):
    doc = Document()
    nodes = doc.data["nodes"]
    neutral = clips["Idle"][0]
    nodes.append({"name": "Gardener", "children": []})
    joint_index = {bone.name: index for index, bone in enumerate(bones)}
    for index, bone in enumerate(bones):
        nodes.append({"name": bone.name, **neutral[0][index]})
        parent = joint_index[bone.parent.name] + 1 if bone.parent else 0
        nodes[parent].setdefault("children", []).append(index + 1)
    inverse_bind = [
        np.asarray((CONVERSION @ bone.bone.matrix_local @ INVERSE_CONVERSION).inverted()).T.ravel()
        for bone in bones
    ]
    doc.append("skins", {"name": "Shipa", "skeleton": nodes[0]["children"][0],
                         "joints": list(range(1, len(bones) + 1)),
                         "inverseBindMatrices": doc.accessor(inverse_bind, "MAT4")})
    for obj, name, png in ((body, "Outfit", body_png), (head, "Face", face_png)):
        face = original_face if obj == head else None
        mesh = write_mesh(doc, obj, doc.paint(name + " paint", png), joint_index, face, neutral[1])
        node = doc.append("nodes", {"name": name, "mesh": mesh, "skin": 0})
        nodes[0]["children"].append(node)
        if face:
            face_node = node
    # 非骨骼控制节点承载三个独立的面部墨色通道，随动画与形变同步求值。
    control = doc.append("nodes", {"name": "ExpressionControl"})
    nodes[0]["children"].append(control)
    render = bpy.context.scene.render
    write_clips(doc, clips, neutral, face_node, control, render.fps / render.fps_base)
    doc.save(path)
