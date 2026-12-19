"""把封板 Blender 场景的笔触、脸部驱动和骨骼动作烘为家园使用的 GLB。"""
import sys
import tempfile
from pathlib import Path

import bmesh
import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.dont_write_bytecode = True
import resident_glb

ATLAS = "Game atlas"
SOURCE_UV = "PigmentUV"


def select_only(objects):
    bpy.ops.object.select_all(action="DESELECT")
    for ob in objects:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]


def make_proxies(rig, face):
    """读取静止骨架下的封板变形与自定义顶点属性，保留每个顶点的关节权重。"""
    source = [o for o in rig.children if o.type == "MESH" and not o.hide_render
              and o.name in bpy.context.view_layer.objects and o.visible_get()]
    indices = face.data.attributes.new("Face source", "INT", "POINT")
    indices.data.foreach_set("value", np.arange(len(face.data.vertices), dtype="i"))
    for ob in source:
        for modifier in ob.modifiers:
            if modifier.type == "ARMATURE":
                modifier.show_viewport = False
    bpy.context.view_layer.update()
    graph = bpy.context.evaluated_depsgraph_get()
    body = []
    for original in source:
        mesh = bpy.data.meshes.new_from_object(original.evaluated_get(graph),
                                               preserve_all_data_layers=True, depsgraph=graph)
        proxy = original.copy()
        proxy.data = mesh
        proxy.modifiers.clear()
        proxy.animation_data_clear()
        proxy.parent = None
        bpy.context.collection.objects.link(proxy)
        proxy.matrix_world = original.matrix_world
        layers = mesh.uv_layers
        render_uv = next((u for u in layers if u.active_render), None)
        if render_uv:
            data = np.empty(2 * len(mesh.loops), dtype="f")
            render_uv.data.foreach_get("uv", data)
            layers.new(name=SOURCE_UV).data.foreach_set("uv", data)
        removed = {i for i, mat in enumerate(mesh.materials)
                   if mat and mat.name == "Covered surfaces / transparent"}
        if removed:
            bm = bmesh.new()
            bm.from_mesh(mesh)
            bmesh.ops.delete(bm, geom=[p for p in bm.faces if p.material_index in removed],
                             context="FACES")
            bm.to_mesh(mesh)
            bm.free()
        if not mesh.polygons:
            bpy.data.objects.remove(proxy, do_unlink=True)
            continue
        if not any(v.groups for v in mesh.vertices):
            # 直接挂在骨骼上的配件需转换为同名骨骼的刚性权重。
            bone_name = original.parent_bone
            if not bone_name:
                raise ValueError(f"没有蒙皮或骨骼挂点: {original.name}")
            group = proxy.vertex_groups.new(name=bone_name)
            group.add(list(range(len(mesh.vertices))), 1, "REPLACE")
        if original == face:
            head = proxy
        else:
            body.append(proxy)
    select_only(body)
    bpy.ops.object.join()
    outfit = bpy.context.object
    outfit.name = "Gardener outfit"
    head.name = "Gardener face"
    for ob in (outfit, head):
        select_only([ob])
        # 即使没有三角面，Cycles 也会清空空材质槽的活动图像。
        # 帽檐与帽冠共用草编原图，必须先移除这些空槽再创建烘焙目标。
        bpy.ops.object.material_slot_remove_unused()
        if ob.data.uv_layers.new(name=ATLAS) is None:
            raise ValueError(f"无法创建烘焙 UV: {ob.name}")
        ob.data.uv_layers.active_index = ob.data.uv_layers.find(ATLAS)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=.0025)
        bpy.ops.object.mode_set(mode="OBJECT")
        print("UV", ob.name, len(ob.data.vertices), [u.name for u in ob.data.uv_layers], flush=True)
    return outfit, head


def prepare_material(material):
    tree = material.node_tree
    nodes = tree.nodes
    output = next(n for n in nodes if n.type == "OUTPUT_MATERIAL" and n.is_active_output)
    source = output.inputs["Surface"].links[0].from_node
    emission = next((n for n in nodes if n.type == "EMISSION"), None)
    if emission is None:
        raise ValueError(f"角色材质缺少绘制颜色: {material.name}")
    alpha = source.inputs[0].links[0].from_socket if source.type == "MIX_SHADER" else None
    uv = nodes.new("ShaderNodeUVMap")
    uv.uv_map = SOURCE_UV
    for node in list(nodes):
        if node.type == "TEX_IMAGE" and not node.inputs["Vector"].is_linked:
            tree.links.new(uv.outputs[0], node.inputs["Vector"])
        elif node.type == "SHADERTORGB":
            # 将封板 Eevee 色阶在统一的柔光方向采样，运行时由房间灯光补足环境明暗。
            geometry = nodes.new("ShaderNodeNewGeometry")
            dot = nodes.new("ShaderNodeVectorMath")
            dot.operation = "DOT_PRODUCT"
            dot.inputs[1].default_value = (-.35, -.60, .72)
            tree.links.new(geometry.outputs["Normal"], dot.inputs[0])
            light = nodes.new("ShaderNodeMath")
            light.operation = "MULTIPLY_ADD"
            light.inputs[1].default_value = .35
            light.inputs[2].default_value = .80
            tree.links.new(dot.outputs["Value"], light.inputs[0])
            for edge in list(node.outputs["Color"].links):
                tree.links.new(light.outputs[0], edge.to_socket)
            nodes.remove(node)
    opacity = nodes.new("ShaderNodeEmission")
    opacity.inputs["Color"].default_value = (1, 1, 1, 1)
    if alpha:
        tree.links.new(alpha, opacity.inputs["Color"])
    target = nodes.new("ShaderNodeTexImage")
    return tree, output, emission, opacity, target


def bake(ob, materials, size, alpha=False):
    select_only([ob])
    image = bpy.data.images.new("Atlas pass", width=size, height=size, alpha=True)
    if alpha:
        image.colorspace_settings.name = "Non-Color"
    for tree, output, pigment, opacity, target in materials:
        tree.links.new((opacity if alpha else pigment).outputs[0], output.inputs["Surface"])
        target.image = image
        tree.nodes.active = target
    bpy.ops.object.bake(type="EMIT", margin=4, margin_type="EXTEND", uv_layer=ATLAS, use_clear=True)
    pixels = np.empty(4 * size * size, "f")
    image.pixels.foreach_get(pixels)
    for tree, output, pigment, opacity, target in materials:
        target.image = None
    bpy.data.images.remove(image)
    return pixels.reshape(size, size, 4)


def save_png(path, array):
    """Blender 像素使用线性颜色和左下角原点，写入 sRGB PNG 时只转换一次。"""
    h, w, _ = array.shape
    image = bpy.data.images.new("Packed paint", width=w, height=h, alpha=True)
    image.alpha_mode = "STRAIGHT"
    image.pixels.foreach_set(np.ascontiguousarray(array).ravel())
    image.filepath_raw = str(path)
    image.file_format = "PNG"
    image.save()
    bpy.data.images.remove(image)
    return path.read_bytes()


def main(out):
    scene = bpy.context.scene
    rig = bpy.data.objects["Shipa mannequin"]
    face = bpy.data.objects["Face"]
    pose, animations = resident_glb.capture(rig, face)
    outfit, head = make_proxies(rig, face)
    used = {}
    for ob in (outfit, head):
        for polygon in ob.data.polygons:
            mat = ob.data.materials[polygon.material_index]
            if mat not in used:
                used[mat] = prepare_material(mat)
    def materials(ob):
        return [used[m] for m in dict.fromkeys(ob.data.materials) if m in used]
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 1
    scene.cycles.device = "CPU"
    # 只按指定物体自身的 UV 烘色，其他场景网格不参与投射。
    with tempfile.TemporaryDirectory(dir=out.parent, prefix="gardener-paint-") as cache:
        cache = Path(cache)
        cloth = bake(outfit, materials(outfit), 2048)
        cloth[:, :, 3] = bake(outfit, materials(outfit), 2048, True)[:, :, 0]
        body_png = save_png(cache / "outfit.png", cloth)
        del cloth
        size = 1024
        atlas = np.zeros((2 * size, 2 * size, 4), "f")
        facial = materials(head)
        alpha = bake(head, facial, size, True)[:, :, 0].copy()
        tree = bpy.data.materials["Gardener / Cheeks and lips"].node_tree
        for driver in list(tree.animation_data.drivers):
            tree.driver_remove(driver.data_path, driver.array_index) if driver.array_index else tree.driver_remove(driver.data_path)
        for sob, wet, row, col in [(0, 0, 1, 0), (1, 0, 1, 1), (1, 1, 0, 0)]:
            tree.nodes["Crying"].outputs[0].default_value = sob
            tree.nodes["Tear length"].outputs[0].default_value = wet
            tree.nodes["Right cheek wiped"].outputs[0].default_value = 0
            tile = bake(head, facial, size)
            tile[:, :, 3] = alpha
            atlas[row*size:(row+1)*size, col*size:(col+1)*size] = tile
        face_png = save_png(cache / "face.png", atlas)
        resident_glb.export(out, outfit, head, face, pose, animations, body_png, face_png)
    print("Gardener GLB", out, out.stat().st_size, flush=True)


if __name__ == "__main__":
    main(Path(sys.argv[sys.argv.index("--") + 1]).resolve())
