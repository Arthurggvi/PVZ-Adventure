"""不日城 v0.3：统一相机下的真实几何、多通道烘焙和机器可读资产契约。"""
import bpy
import math
import json
import hashlib
from pathlib import Path
from mathutils import Vector

# 所有资产共用的视线，X向右、Y远离镜头、Z向上。
ELEVATION = math.radians(30.0)
VIEW_UP = Vector((0.0, math.sin(ELEVATION), math.cos(ELEVATION)))
VIEW_TO_CAMERA = Vector((0.0, -math.cos(ELEVATION), math.sin(ELEVATION)))


def mat(name, color, roughness=0.8, metallic=0.0, emission=(0, 0, 0), emission_group=0):
    """name为材质标识；color为线性基础色；其余值只描述表面、独立灯具。"""
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    material.diffuse_color = (*color[:3], 1.0)
    material["city_color"] = list(color[:3])
    material["city_roughness"] = roughness
    material["city_metallic"] = metallic
    material["city_emission"] = list(emission[:3])
    material["city_group"] = int(emission_group)
    _set_material_pass(material, "base")
    return material


def _finish(obj, name, material, bevel):
    """统一对象命名、材质及真实倒角；不使用会改变剪影的屏幕绘制。"""
    obj.name = name
    if material is not None:
        obj.data.materials.append(material)
    if bevel > 0:
        modifier = obj.modifiers.new("真实边缘倒角", "BEVEL")
        modifier.width = bevel
        modifier.segments = 2
        modifier.limit_method = "ANGLE"
        modifier.affect = "EDGES"
        normal = obj.modifiers.new("加权表面法线", "WEIGHTED_NORMAL")
        normal.keep_sharp = True
        normal.weight = 40
    return obj


def box(name, loc, size, material, bevel=0.03):
    """loc为米制中心、size为实际XYZ尺寸，所有尺度先应用再倒角。"""
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc)
    obj = bpy.context.object
    obj.dimensions = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return _finish(obj, name, material, bevel)


def cylinder(name, loc, radius, depth, material, rotation=(0, 0, 0), vertices=20):
    """圆柱默认沿Z轴；rotation以弧度指定轴向，车辆轮胎由构建器旋转至Y轴。"""
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth,
                                       end_fill_type="NGON", location=loc, rotation=rotation)
    obj = bpy.context.object
    for poly in obj.data.polygons:
        poly.use_smooth = len(poly.vertices) == 4
    return _finish(obj, name, material, min(radius * 0.045, depth * 0.12, 0.025))


def mesh(name, vertices, faces, material, bevel=0.0):
    """vertices与faces为实际网格，不以贴图伪造多面体。"""
    data = bpy.data.meshes.new(name + "_mesh")
    data.from_pydata(vertices, [], faces)
    data.update()
    obj = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(obj)
    return _finish(obj, name, material, bevel)


def clear_scene():
    """只清理当前批处理scene，不读取或修改用户交互会话。"""
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for database in (bpy.data.meshes, bpy.data.materials, bpy.data.cameras, bpy.data.lights):
        for block in list(database):
            if block.users == 0:
                database.remove(block)


def _window_pattern(tree):
    """窗内发光由帘褶、侧帘和纵向照度组成；只影响独立窗灯，不把楼体反射画死。"""
    coordinates = tree.nodes.new("ShaderNodeTexCoord")
    split = tree.nodes.new("ShaderNodeSeparateXYZ")
    tree.links.new(coordinates.outputs["Generated"], split.inputs[0])
    info = tree.nodes.new("ShaderNodeObjectInfo")

    def operation(kind, first, second=None):
        # 局部数学节点，接受常数或上一节点插槽。
        node = tree.nodes.new("ShaderNodeMath")
        node.operation = kind
        for index, value in enumerate((first, second)):
            if value is None:
                continue
            if isinstance(value, (int, float)):
                node.inputs[index].default_value = value
            else:
                tree.links.new(value, node.inputs[index])
        return node.outputs[0]

    # 很弱的细褶和大块暗帘形成真实窗内层次，亮窗不再是一整块平涂。
    fold_phase = operation("ADD", operation("MULTIPLY", split.outputs["X"], 43.98),
                           operation("MULTIPLY", info.outputs["Random"], 12.7))
    folds = operation("ADD", operation("MULTIPLY", operation("SINE", fold_phase), .08), .92)
    side = tree.nodes.new("ShaderNodeMapRange")
    side.interpolation_type = "SMOOTHSTEP"
    side.inputs["From Min"].default_value = .20
    side.inputs["From Max"].default_value = .75
    side.inputs["To Min"].default_value = .24
    side.inputs["To Max"].default_value = .88
    tree.links.new(split.outputs["X"], side.inputs["Value"])
    vertical = operation("ADD", operation("MULTIPLY", split.outputs["Z"], .66), .30)
    pattern = operation("MULTIPLY", operation("MULTIPLY", folds, side.outputs["Result"]), vertical)
    # 顶部窄亮带近似室内间接灯，下面保留家具和帘面的暗部。
    ceiling = tree.nodes.new("ShaderNodeMapRange")
    ceiling.interpolation_type = "SMOOTHSTEP"
    ceiling.inputs["From Min"].default_value = .87
    ceiling.inputs["From Max"].default_value = .99
    ceiling.inputs["To Max"].default_value = .15
    tree.links.new(split.outputs["Z"], ceiling.inputs["Value"])
    return operation("ADD", pattern, ceiling.outputs["Result"])


def _set_material_pass(material, channel):
    """四个通道共用几何和相机；normal/mask输出线性数值，绝不经过sRGB曲线。"""
    tree = material.node_tree
    tree.nodes.clear()
    output = tree.nodes.new("ShaderNodeOutputMaterial")
    surface = tree.nodes.new("ShaderNodeEmission")
    surface.inputs["Strength"].default_value = 1.0
    tree.links.new(surface.outputs[0], output.inputs["Surface"])
    window_pattern = _window_pattern(tree) if channel != "normal" and any(
        token in material.name for token in ("warm_window", "cool_window")) else None
    if channel.startswith("lighting_"):
        # 灯具漫反射响应另存通道；禁止镜面项，基础材质本身仍不含彩光或反射。
        diffuse = tree.nodes.new("ShaderNodeBsdfDiffuse")
        diffuse.inputs["Color"].default_value = (*material.get("city_color", (.2, .2, .2)), 1.0)
        diffuse.inputs["Roughness"].default_value = .78
        tree.links.new(diffuse.outputs[0], output.inputs["Surface"])
        return
    if channel == "normal":
        geometry = tree.nodes.new("ShaderNodeNewGeometry")
        # 显式投影到已锁定的相机基向量，避免不同Blender相机节点的前向Z约定。
        transform = tree.nodes.new("ShaderNodeCombineXYZ")
        for index, direction in enumerate(((1.0, 0.0, 0.0), VIEW_UP, VIEW_TO_CAMERA)):
            dot = tree.nodes.new("ShaderNodeVectorMath")
            dot.operation = "DOT_PRODUCT"
            dot.inputs[1].default_value = direction
            tree.links.new(geometry.outputs["Normal"], dot.inputs[0])
            tree.links.new(dot.outputs["Value"], transform.inputs[index])
        scale = tree.nodes.new("ShaderNodeVectorMath")
        scale.operation = "SCALE"
        scale.inputs["Scale"].default_value = 0.5
        tree.links.new(transform.outputs["Vector"], scale.inputs[0])
        bias = tree.nodes.new("ShaderNodeVectorMath")
        bias.operation = "ADD"
        bias.inputs[1].default_value = (0.5, 0.5, 0.5)
        tree.links.new(scale.outputs[0], bias.inputs[0])
        tree.links.new(bias.outputs[0], surface.inputs["Color"])
    elif channel == "mask":
        group = int(material.get("city_group", 0))
        strength = min(1.0, max(material.get("city_emission", (0, 0, 0))))
        surface.inputs["Color"].default_value = (material.get("city_roughness", .8),
              strength if group == 1 else 0.0, strength if group == 2 else 0.0, 1.0)
        if window_pattern is not None:
            combine = tree.nodes.new("ShaderNodeCombineColor")
            combine.mode = "RGB"
            combine.inputs[0].default_value = material.get("city_roughness", .8)
            value = tree.nodes.new("ShaderNodeMath")
            value.operation = "MULTIPLY"
            value.inputs[1].default_value = strength
            tree.links.new(window_pattern, value.inputs[0])
            tree.links.new(value.outputs[0], combine.inputs[1 if group == 1 else 2])
            tree.links.new(combine.outputs[0], surface.inputs["Color"])
    elif channel == "emission":
        surface.inputs["Color"].default_value = (*material.get("city_emission", (0, 0, 0)), 1.0)
        if window_pattern is not None:
            room = tree.nodes.new("ShaderNodeMixRGB")
            room.blend_type = "MULTIPLY"
            room.inputs[0].default_value = 1.0
            room.inputs[1].default_value = surface.inputs["Color"].default_value
            tree.links.new(window_pattern, room.inputs[2])
            tree.links.new(room.outputs[0], surface.inputs["Color"])
    else:
        # 基础色只带弱中性形体明暗，不包含天空映像、彩色溢光或地面反射。
        geometry = tree.nodes.new("ShaderNodeNewGeometry")
        dot = tree.nodes.new("ShaderNodeVectorMath")
        dot.operation = "DOT_PRODUCT"
        dot.inputs[1].default_value = Vector((-0.38, -0.55, 0.74)).normalized()
        tree.links.new(geometry.outputs["Normal"], dot.inputs[0])
        shade = tree.nodes.new("ShaderNodeMapRange")
        shade.inputs["From Min"].default_value = -1.0
        shade.inputs["From Max"].default_value = 1.0
        shade.inputs["To Min"].default_value = 0.64
        shade.inputs["To Max"].default_value = 1.0
        shade.clamp = True
        tree.links.new(dot.outputs["Value"], shade.inputs["Value"])
        color = tree.nodes.new("ShaderNodeMixRGB")
        color.blend_type = "MULTIPLY"
        color.inputs[0].default_value = 1.0
        color.inputs[1].default_value = (*material.get("city_color", (.2, .2, .2)), 1.0)
        tree.links.new(shade.outputs["Result"], color.inputs[2])
        # 只保留窄缝与接触处的中性遮蔽；不会固定一束重要舞台光或反射。
        occlusion = tree.nodes.new("ShaderNodeAmbientOcclusion")
        occlusion.inputs["Distance"].default_value = 0.85
        occlusion.samples = 16
        remap = tree.nodes.new("ShaderNodeMapRange")
        remap.inputs["From Min"].default_value = 0.0
        remap.inputs["From Max"].default_value = 1.0
        remap.inputs["To Min"].default_value = 0.52
        remap.inputs["To Max"].default_value = 1.0
        tree.links.new(occlusion.outputs["AO"], remap.inputs["Value"])
        contact = tree.nodes.new("ShaderNodeMixRGB")
        contact.blend_type = "MULTIPLY"
        contact.inputs[0].default_value = 1.0
        tree.links.new(color.outputs[0], contact.inputs[1])
        tree.links.new(remap.outputs["Result"], contact.inputs[2])
        # 哑光石材/橡胶可见微弱材料颗粒；玻璃保持安静，避免把噪点当高级细节。
        noise = tree.nodes.new("ShaderNodeTexNoise")
        noise.inputs["Scale"].default_value = 9.0
        noise.inputs["Detail"].default_value = 2.0
        tree.links.new(geometry.outputs["Position"], noise.inputs["Vector"])
        grain_range = tree.nodes.new("ShaderNodeMapRange")
        grain_range.inputs["To Min"].default_value = .94 if material.get("city_roughness", .8) > .65 else .988
        grain_range.inputs["To Max"].default_value = 1.025
        tree.links.new(noise.outputs["Fac"], grain_range.inputs["Value"])
        grain = tree.nodes.new("ShaderNodeMixRGB")
        grain.blend_type = "MULTIPLY"
        grain.inputs[0].default_value = 1.0
        tree.links.new(contact.outputs[0], grain.inputs[1])
        tree.links.new(grain_range.outputs["Result"], grain.inputs[2])
        if window_pattern is not None:
            room_tone = tree.nodes.new("ShaderNodeMapRange")
            room_tone.inputs["To Min"].default_value = .46
            room_tone.inputs["To Max"].default_value = 1.0
            tree.links.new(window_pattern, room_tone.inputs["Value"])
            window = tree.nodes.new("ShaderNodeMixRGB")
            window.blend_type = "MULTIPLY"
            window.inputs[0].default_value = 1.0
            tree.links.new(grain.outputs[0], window.inputs[1])
            tree.links.new(room_tone.outputs["Result"], window.inputs[2])
            tree.links.new(window.outputs[0], surface.inputs["Color"])
        else:
            tree.links.new(grain.outputs[0], surface.inputs["Color"])


def _world_points(objects):
    """从所有可渲染对象真实包围盒取得投影边界，保留跨通道完全一致的裁切。"""
    return [obj.matrix_world @ Vector(corner)
            for obj in objects if obj.type == "MESH" for corner in obj.bound_box]


def frame_asset(objects, ppm, padding=12):
    """ppm为每米像素；padding只留透明边，不改变镜头姿态或资产比例。"""
    bpy.context.view_layer.update()
    points = _world_points(objects)
    if not points:
        raise ValueError("资产没有可渲染几何")
    projected = [(point.x, point.dot(VIEW_UP)) for point in points]
    xmin = math.floor(min(p[0] for p in projected) * ppm) / ppm - padding / ppm
    xmax = math.ceil(max(p[0] for p in projected) * ppm) / ppm + padding / ppm
    vmin = math.floor(min(p[1] for p in projected) * ppm) / ppm - padding / ppm
    vmax = math.ceil(max(p[1] for p in projected) * ppm) / ppm + padding / ppm
    width = int(round((xmax - xmin) * ppm))
    height = int(round((vmax - vmin) * ppm))
    center = Vector(((xmin + xmax) * .5, 0, 0)) + VIEW_UP * ((vmin + vmax) * .5)
    distance = max(250.0, max((p - center).length for p in points) * 3.0)
    camera_data = bpy.data.cameras.new("不日城统一30度正交镜头")
    camera_data.type = "ORTHO"
    camera_data.ortho_scale = (height / ppm) if width <= height else (width / ppm)
    camera_data.clip_start = .1
    camera_data.clip_end = distance * 4.0
    camera = bpy.data.objects.new("CityCamera", camera_data)
    bpy.context.collection.objects.link(camera)
    camera.location = center + VIEW_TO_CAMERA * distance
    camera.rotation_euler = (-VIEW_TO_CAMERA).to_track_quat("-Z", "Y").to_euler()
    scene = bpy.context.scene
    scene.camera = camera
    scene.render.resolution_x = width
    scene.render.resolution_y = height
    scene.render.resolution_percentage = 100
    scene.render.pixel_aspect_x = 1.0
    scene.render.pixel_aspect_y = 1.0
    return {"ppm": ppm, "image_size": [width, height],
            "anchor_px": [-xmin * ppm, vmax * ppm],
            "projection_bounds_m": [xmin, vmin, xmax, vmax],
            "world_bounds_m": [[min(p[i] for p in points) for i in range(3)],
                               [max(p[i] for p in points) for i in range(3)]]}


def project_point(point, frame):
    """将米制挂点投到与base同一张透明画布，返回左上起点的像素坐标。"""
    vector = Vector(point)
    return [frame["anchor_px"][0] + vector.x * frame["ppm"],
            frame["anchor_px"][1] - vector.dot(VIEW_UP) * frame["ppm"]]


def configure_render(samples=24):
    """批处理使用透明Eevee；所有通道相同抗锯齿，没有后期光晕。"""
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    if hasattr(scene, "eevee") and hasattr(scene.eevee, "taa_render_samples"):
        scene.eevee.taa_render_samples = samples
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.image_settings.color_depth = "8"
    scene.render.image_settings.compression = 30
    scene.render.use_file_extension = True
    scene.render.use_compositing = False
    scene.render.use_sequencer = False
    scene.render.dither_intensity = 0.0
    scene.view_settings.look = "None"
    scene.view_settings.exposure = 0.0
    scene.view_settings.gamma = 1.0
    scene.world.color = (0.0, 0.0, 0.0)
    scene.world.use_nodes = True
    scene.world.node_tree.nodes.get("Background").inputs["Strength"].default_value = 0.0


def add_spill_lights(metadata, group):
    """为指定暖/冷组创建独立实体Spot；位置来自对应模型，不使用任意屏幕灯位。"""
    created = []
    for lamp in metadata.get("lights", []):
        if not lamp.get("bake_spill", False) or int(lamp.get("group", 1)) != group:
            continue
        data = bpy.data.lights.new("wash_" + lamp["id"], "SPOT")
        # 响应贴图采用统一16倍曝光归一化，运行时仍可单独调强度；不宣称此值是现实照度。
        data.energy = float(lamp.get("energy_w", 420.0)) * 16.0
        data.color = (1.0, 1.0, 1.0)
        data.shadow_soft_size = .08
        data.spot_size = math.radians(float(lamp.get("cone_degrees", lamp.get("spot_degrees", 55.0))))
        data.spot_blend = float(lamp.get("spot_blend", .65))
        light = bpy.data.objects.new(data.name, data)
        bpy.context.collection.objects.link(light)
        light.location = lamp["position_world"]
        light.location.z += .045
        target = Vector(lamp.get("target_world", (light.location.x, .0, 12.0)))
        light.rotation_euler = (target - light.location).to_track_quat("-Z", "Y").to_euler()
        created.append(light)
    return created


def bake_asset(asset_id, result, output_root, source_root, passes=("base", "normal", "mask", "emission")):
    """result为builder结果；每个asset产出可编辑blend、四通道PNG和包含SHA256的metadata。"""
    output = Path(output_root) / asset_id
    output.mkdir(parents=True, exist_ok=True)
    Path(source_root).mkdir(parents=True, exist_ok=True)
    objects = result["objects"]
    configure_render()
    frame = frame_asset(objects, float(result.get("ppm", 16.0)))
    metadata = dict(result.get("metadata", {}))
    metadata.update(frame)
    metadata["asset_id"] = asset_id
    metadata["version"] = "0.3.0"
    metadata["camera"] = {"projection": "orthographic", "elevation_degrees": 30.0,
                          "yaw_degrees": 0.0, "normal_space": "camera_x_right_y_up_z_toward_viewer"}
    metadata["channels"] = {"base": "sRGB, neutral geometric shading only",
                            "normal": "linear RGB = camera normal * .5 + .5; alpha=coverage",
                            "mask": "linear R=roughness G=warm_emission B=cool_emission; alpha=coverage",
                            "emission": "sRGB independent luminaire color, no bloom or spill"}
    metadata["geometry"] = {"objects": len(objects),
                             "vertices": sum(len(o.data.vertices) for o in objects if o.type == "MESH"),
                             "faces": sum(len(o.data.polygons) for o in objects if o.type == "MESH")}
    for screen in metadata.get("screens", []):
        screen["corners_px"] = [project_point(p, frame) for p in screen["corners_world"]]
    for lamp in metadata.get("lights", []):
        lamp["position_px"] = project_point(lamp["position_world"], frame)
    for name, point in metadata.get("attachments", {}).items():
        if isinstance(point, (list, tuple)) and len(point) == 3:
            metadata.setdefault("attachment_pixels", {})[name] = project_point(point, frame)
    previous_metadata = output / "metadata.json"
    metadata["files"] = json.loads(previous_metadata.read_text(encoding="utf-8")).get("files", {}) if previous_metadata.exists() else {}
    for channel in passes:
        for material in bpy.data.materials:
            if "city_color" in material:
                _set_material_pass(material, channel)
        bpy.context.scene.view_settings.view_transform = "Raw" if channel in ("normal", "mask") else "Standard"
        path = output / (channel + ".png")
        bpy.context.scene.render.filepath = str(path)
        bpy.ops.render.render(write_still=True)
        metadata["files"][channel] = {"path": asset_id + "/" + path.name,
            "sha256": hashlib.sha256(path.read_bytes()).hexdigest(), "bytes": path.stat().st_size}
    for group, channel in ((1, "lighting_warm"), (2, "lighting_cool")):
        lamps = add_spill_lights(metadata, group)
        if not lamps:
            continue
        for material in bpy.data.materials:
            if "city_color" in material:
                _set_material_pass(material, channel)
        bpy.context.scene.view_settings.view_transform = "Raw"
        path = output / (channel + ".png")
        bpy.context.scene.render.filepath = str(path)
        bpy.ops.render.render(write_still=True)
        metadata["files"][channel] = {"path": asset_id + "/" + path.name,
            "sha256": hashlib.sha256(path.read_bytes()).hexdigest(), "bytes": path.stat().st_size}
        for lamp in lamps:
            bpy.data.objects.remove(lamp, do_unlink=True)
    metadata["channels"]["lighting"] = "independent diffuse-only luminaire response; R=warm, G=cool; no specular reflection"
    metadata["lighting_response_exposure_gain"] = 16.0
    metadata["baker_blender_version"] = bpy.app.version_string
    for material in bpy.data.materials:
        if "city_color" in material:
            _set_material_pass(material, "base")
    bpy.context.scene.view_settings.view_transform = "Standard"
    bpy.context.scene.render.filepath = "//preview_" + asset_id + ".png"
    bpy.ops.wm.save_as_mainfile(filepath=str(Path(source_root) / (asset_id + ".blend")), compress=True)
    (output / "metadata.json").write_text(json.dumps(metadata, ensure_ascii=False, indent=2), encoding="utf-8")
    return metadata
