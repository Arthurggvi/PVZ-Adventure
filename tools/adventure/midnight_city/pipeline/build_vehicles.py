"""不日城 v0.3 车辆原始模型：米制网格、独立灯具、固定摄影机挂点。

本模块只创建模型。清场、保存 .blend、多通道烘焙均由统一生产入口负责。
所有车辆车头朝 -X，镜头可见主侧面朝 -Y；不包含地面、反光、植物或光晕。
"""

import math
import random

import bpy
from mathutils import Vector

import pipeline_common as C


# 六个模型共享 48 世界像素/米，远近变化由运行时整体缩放处理。
ASSET_IDS = (
    "player_platform", "tractor", "boss_car", "sedan", "taxi", "news_helicopter",
)
PPM = 48.0
# 台面上表面严格对应原生 720×360 棋盘，不能靠烘焙后拉伸补齐。
DECK_Z = 1.924500897
DECK_HALF = 7.5
CELL_X = 15.0 / 9.0
CELL_Y = 3.0
# 牵引车采用与平台相同的坐标原点，移到平台左前侧露出驾驶舱。
TRACTOR_CENTER = (-10.85, -4.6, 0.0)
TRACTOR_HITCH = (-7.5, -4.6, 1.25)


def _palette(prefix):
    """prefix 为资产名；返回中性哑光车漆与独立暖/冷灯具材质。"""
    return {
        "paint": C.mat(prefix + "_蓝灰车漆", (.235, .295, .320), .56, .23),
        "light_paint": C.mat(prefix + "_侧舱灰漆", (.335, .380, .395), .64, .16),
        "dark_paint": C.mat(prefix + "_深蓝灰车漆", (.095, .135, .155), .54, .25),
        "deck": C.mat(prefix + "_平整种植床", (.245, .280, .278), .94, .0),
        "deck_edge": C.mat(prefix + "_种植床缝", (.135, .165, .168), .85, .05),
        "chassis": C.mat(prefix + "_底盘石墨钢", (.073, .094, .105), .73, .48),
        "metal": C.mat(prefix + "_喷砂金属", (.370, .415, .435), .48, .68),
        "bright_metal": C.mat(prefix + "_金属刃边", (.535, .575, .580), .33, .74),
        "rubber": C.mat(prefix + "_轮胎橡胶", (.023, .029, .032), .95, .0),
        "tread": C.mat(prefix + "_轮胎胎块", (.038, .044, .046), .97, .0),
        "black": C.mat(prefix + "_开口与密封", (.019, .030, .037), .83, .0),
        "glass": C.mat(prefix + "_深色玻璃", (.050, .091, .119), .22, .18),
        "glass_light": C.mat(prefix + "_侧窗玻璃", (.078, .126, .149), .25, .15),
        "warm": C.mat(prefix + "_暖灯独立组", (.60, .405, .190), .22, .05,
                      emission=(1.0, .52, .18), emission_group=1),
        "cool": C.mat(prefix + "_冷灯独立组", (.43, .62, .73), .19, .05,
                      emission=(.46, .78, 1.0), emission_group=2),
        "red": C.mat(prefix + "_尾灯独立组", (.33, .043, .030), .23, .04,
                     emission=(.82, .075, .035), emission_group=1),
    }


def _box(name, loc, size, material, bevel=.025, rotation=None):
    """loc/size 为中心/米制尺寸；rotation 可选弧度欧拉角，不参与图像后拉伸。"""
    obj = C.box(name, loc, size, material, bevel=bevel)
    if rotation is not None:
        obj.rotation_euler = rotation
    return obj


def _tube(name, start, end, radius, material, vertices=16):
    """start/end 是真实杆件两端，radius 为截面半径；创建实心圆柱杆。"""
    begin = Vector(start)
    finish = Vector(end)
    direction = finish - begin
    if direction.length < .00001:
        raise ValueError("杆件两端不能重合: " + name)
    return C.cylinder(name, tuple((begin + finish) * .5), radius, direction.length,
                      material, rotation=tuple(direction.to_track_quat("Z", "Y").to_euler()),
                      vertices=vertices)


def _prism_y(name, profile, y_center, width, material, bevel=.02):
    """profile 是按逆时针排列的 X/Z 剪影；沿 Y 形成有厚度的封闭车身部件。"""
    count = len(profile)
    vertices = [(x, y_center - width * .5, z) for x, z in profile]
    vertices += [(x, y_center + width * .5, z) for x, z in profile]
    faces = [tuple(range(count)), tuple(range(2 * count - 1, count - 1, -1))]
    faces += [(i, i + count, (i + 1) % count + count, (i + 1) % count)
              for i in range(count)]
    return C.mesh(name, vertices, faces, material, bevel=bevel)


def _side_panel(name, profile, y, material, thickness=.014):
    """profile 是侧窗/舱门的 X/Z 轮廓，y 为面中心，保持真实微小厚度。"""
    return _prism_y(name, profile, y, thickness, material, bevel=min(.008, thickness * .3))


def _loft_x(name, sections, material, bevel=.02, smooth=False):
    """sections 为 [(x, [(y,z), ...]), ...]，同序横截面生成封闭纵向壳体。"""
    ring_size = len(sections[0][1])
    vertices = [(x, y, z) for x, ring in sections for y, z in ring]
    faces = [tuple(range(ring_size - 1, -1, -1))]
    for index in range(len(sections) - 1):
        base = index * ring_size
        following = base + ring_size
        for corner in range(ring_size):
            next_corner = (corner + 1) % ring_size
            faces.append((base + corner, base + next_corner,
                          following + next_corner, following + corner))
    faces.append(tuple(range((len(sections) - 1) * ring_size, len(vertices))))
    obj = C.mesh(name, vertices, faces, material, bevel=bevel)
    if smooth:
        for polygon in obj.data.polygons:
            polygon.use_smooth = len(polygon.vertices) == 4
    return obj


def _body_sections(stations, y_center=0.0):
    """stations 每项为 x/半宽/底高/肩高/顶半宽/顶高，得到有肩线的六边截面。"""
    sections = []
    for x, half_width, bottom, shoulder, top_half, top in stations:
        sections.append((x, [
            (y_center - half_width, bottom), (y_center + half_width, bottom),
            (y_center + half_width, shoulder), (y_center + top_half, top),
            (y_center - top_half, top), (y_center - half_width, shoulder),
        ]))
    return sections


def _ellipsoid(name, center, radii, material, segments=24, rings=12):
    """center/radii 是吊舱或轮毂鼓包的中心和三个半轴，输出可编辑闭合曲面。"""
    vertices = []
    for latitude in range(rings + 1):
        phi = math.pi * latitude / rings
        for longitude in range(segments):
            theta = math.tau * longitude / segments
            vertices.append((center[0] + radii[0] * math.sin(phi) * math.cos(theta),
                             center[1] + radii[1] * math.sin(phi) * math.sin(theta),
                             center[2] + radii[2] * math.cos(phi)))
    faces = []
    for latitude in range(rings):
        for longitude in range(segments):
            next_longitude = (longitude + 1) % segments
            a = latitude * segments + longitude
            b = latitude * segments + next_longitude
            c = (latitude + 1) * segments + next_longitude
            d = (latitude + 1) * segments + longitude
            if latitude == 0:
                faces.append((a, d, c))
            elif latitude == rings - 1:
                faces.append((a, c, b))
            else:
                faces.append((a, d, c, b))
    obj = C.mesh(name, vertices, faces, material)
    for polygon in obj.data.polygons:
        polygon.use_smooth = True
    return obj


def _wheel(name, center, radius, width, materials, face_sign=-1, detailed=True):
    """center/radius/width 描述接地轮胎；face_sign 指外露轮毂朝哪一侧 Y。"""
    # 胎肩由五圈真实截面塑形，中心 Z 等于半径时最下点恰在地面。
    segments = 32
    profile = [(-width * .5, radius * .87), (-width * .39, radius * .985),
               (0.0, radius), (width * .39, radius * .985),
               (width * .5, radius * .87)]
    vertices = []
    for depth, ring_radius in profile:
        for step in range(segments):
            angle = math.tau * step / segments
            vertices.append((center[0] + math.cos(angle) * ring_radius,
                             center[1] + depth,
                             center[2] + math.sin(angle) * ring_radius))
    faces = [tuple(range(segments))]
    for ring in range(len(profile) - 1):
        for step in range(segments):
            following = (step + 1) % segments
            a = ring * segments
            b = a + segments
            faces.append((a + step, b + step, b + following, a + following))
    faces.append(tuple(range(len(vertices) - 1, len(vertices) - segments - 1, -1)))
    tire = C.mesh(name + "_有胎肩轮胎", vertices, faces, materials["rubber"])
    for polygon in tire.data.polygons:
        polygon.use_smooth = len(polygon.vertices) == 4

    # 合并为一件网格的胎块，避免每个胎纹都成为单独对象。
    tread_vertices = []
    tread_faces = []
    for step in range(24):
        middle = math.tau * step / 24
        for band in (-1, 1):
            start = len(tread_vertices)
            low_y = center[1] + band * width * .055
            high_y = center[1] + band * width * .34
            for radial in (radius * .990, radius):
                for depth, twist in ((low_y, -.012 * band), (high_y, .012 * band)):
                    for angle in (middle - .055 + twist, middle + .055 + twist):
                        tread_vertices.append((center[0] + math.cos(angle) * radial,
                                               depth,
                                               center[2] + math.sin(angle) * radial))
            tread_faces += [tuple(start + i for i in face) for face in
                            ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1),
                             (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3))]
    C.mesh(name + "_分块胎纹", tread_vertices, tread_faces, materials["tread"])

    # 外露轮辋、凹槽、鼓包与螺栓都是实体，未以贴图圆环冒充轮组。
    hub_y = center[1] + face_sign * (width * .5 + .012)
    C.cylinder(name + "_轮辋", (center[0], hub_y, center[2]), radius * .57, .045,
               materials["metal"], rotation=(math.pi * .5, 0, 0), vertices=24)
    C.cylinder(name + "_轮辋内凹", (center[0], hub_y + face_sign * .028, center[2]),
               radius * .43, .018, materials["chassis"],
               rotation=(math.pi * .5, 0, 0), vertices=24)
    C.cylinder(name + "_轴头", (center[0], hub_y + face_sign * .053, center[2]),
               radius * .22, .09, materials["metal"],
               rotation=(math.pi * .5, 0, 0), vertices=16)
    if detailed:
        for bolt in range(8):
            angle = math.tau * bolt / 8
            C.cylinder(name + "_螺栓%02d" % bolt,
                       (center[0] + math.cos(angle) * radius * .34,
                        hub_y + face_sign * .045,
                        center[2] + math.sin(angle) * radius * .34),
                       radius * .037, .045, materials["bright_metal"],
                       rotation=(math.pi * .5, 0, 0), vertices=6)
    return {"center_world": list(center), "radius_m": radius,
            "width_m": width, "ground_contact_world": [center[0], center[1], center[2] - radius]}


def _wheel_arch(name, x, y, z, inner, thickness, depth, material):
    """x/y/z 是轮心；上半圆护翼有真实厚度，保留轮胎与车身之间的开口。"""
    vertices = []
    steps = 20
    for side in (-1, 1):
        for ring_radius in (inner, inner + thickness):
            for step in range(steps + 1):
                angle = math.pi * step / steps
                vertices.append((x + math.cos(angle) * ring_radius,
                                 y + side * depth * .5, z + math.sin(angle) * ring_radius))
    stride = steps + 1
    faces = []
    for step in range(steps):
        faces += [(step, step + 1, stride + step + 1, stride + step),
                  (2 * stride + step, 3 * stride + step, 3 * stride + step + 1, 2 * stride + step + 1),
                  (step, 2 * stride + step, 2 * stride + step + 1, step + 1),
                  (stride + step, stride + step + 1, 3 * stride + step + 1, 3 * stride + step)]
    faces += [(0, stride, 3 * stride, 2 * stride),
              (steps, 2 * stride + steps, 3 * stride + steps, stride + steps)]
    # 此截面先按内表面绕序连出，统一翻转以使封闭护翼的法线朝外。
    faces = [tuple(reversed(face)) for face in faces]
    return C.mesh(name, vertices, faces, material, bevel=.008)


def _light(name, position, size, material, lights, group, direction=(0, -1, 0), housing=None):
    """position/size 为独立灯罩；lights 收集运行时光源挂点，group 为暖1/冷2。"""
    if housing is not None:
        _box(name + "_灯座", position, (size[0] + .055, size[1] + .03, size[2] + .055),
             housing, bevel=.018)
    # 灯罩朝对应车侧突出灯座；远侧也保持真实可见表面。
    side_sign = 1.0 if direction[1] > 0 else -1.0
    lens_position = (position[0], position[1] + side_sign * .022, position[2])
    lens = _box(name + "_灯罩", lens_position,
                size, material, bevel=min(.02, min(size) * .18))
    lens["luminaire_group"] = group
    lights.append({"name": name, "position_world": list(lens_position),
                   "direction_world": list(direction), "emission_group": group,
                   "size_m": list(size), "geometry_only_no_baked_spill": True})
    return lens


def _platform():
    """构建五轴双胎重载种植运输台，台面格点严格继承原生战斗坐标。"""
    materials = _palette("platform")
    lights = []
    wheels = []
    cells = []
    # 土床与蓝灰金属底盘分开：无金属感、近黑灰褐中带轻微灰绿，避免水泥板观感。
    soil_base = (.116, .112, .087)
    soil_tones = [C.mat("platform_灰褐土床_%d" % index,
                        tuple(channel * tone for channel in soil_base), .97, .0)
                  for index, tone in enumerate((.965, .985, 1.0, 1.025))]
    soil_clumps = [C.mat("platform_浅土团_%d" % index,
                         tuple(channel * tone for channel in soil_base), .97, .0)
                   for index, tone in enumerate((.88, .95, 1.035, 1.09))]
    soil_details = []

    # 内部连续承重箱梁和横向腹板，使载台具备可见底盘体积。
    for y in (-5.8, -2.1, 2.1, 5.8):
        _box("平台_纵向箱梁_%.1f" % y, (0, y, 1.03), (14.62, .34, .78),
             materials["chassis"], bevel=.055)
    for x in (-6.6, -4.25, -1.4, 1.4, 4.25, 6.6):
        _box("平台_贯通横梁_%.2f" % x, (x, 0, 1.19), (.28, 14.1, .48),
             materials["chassis"], bevel=.035)
    _box("平台_连续承载箱体", (0, 0, 1.49), (14.85, 14.85, .40),
         materials["paint"], bevel=.065)
    _box("平台_顶板下连续垫层", (0, 0, DECK_Z - .145), (15.0, 15.0, .19),
         materials["deck_edge"], bevel=.025)

    # 45 个薄床面都以同一高度收口，缝隙与微倒角不会移动实际交互边界。
    for row in range(5):
        y_far = DECK_HALF - row * CELL_Y
        y_near = y_far - CELL_Y
        for col in range(9):
            # 每格独立固定种子，后续增加其他模型不会改变已有土团排列。
            soil_random = random.Random(30312012 + (row * 9 + col) * 7919)
            x_left = -DECK_HALF + col * CELL_X
            x_right = x_left + CELL_X
            center = ((x_left + x_right) * .5, (y_near + y_far) * .5, DECK_Z)
            _box("平台_种植床_R%d_C%d" % (row, col),
                 (center[0], center[1], DECK_Z - .030),
                 (CELL_X - .035, CELL_Y - .035, .060), soil_random.choice(soil_tones), bevel=.006)
            # 土团下半部埋入床面，仅露出1.5～3.5cm；守住边界与植物脚点周围空隙。
            count = soil_random.randint(5, 8)
            for grain in range(count):
                radius = soil_random.uniform(.03, .08)
                height = soil_random.uniform(.015, .035)
                for attempt in range(32):
                    grain_x = soil_random.uniform(x_left + .16, x_right - .16)
                    grain_y = soil_random.uniform(y_near + .20, y_far - .20)
                    if math.hypot(grain_x - center[0], grain_y - (y_near + .5)) > .28 + radius:
                        break
                else:
                    raise RuntimeError("固定种子土团无法避开植物脚点")
                clump = _ellipsoid("平台_浅土团_R%d_C%d_%d" % (row, col, grain),
                                   (grain_x, grain_y, DECK_Z - .003),
                                   (radius, radius * soil_random.uniform(.68, 1.0), height + .003),
                                   soil_random.choice(soil_clumps), segments=8, rings=4)
                clump["soil_cell"] = [row, col]
                clump["soil_radius_m"] = radius
                clump["soil_visible_height_m"] = height
                soil_details.append({"row": row, "column": col, "radius_m": radius,
                                     "visible_height_m": height,
                                     "center_world": [grain_x, grain_y, DECK_Z]})
            cells.append({"row": row, "column": col, "center_world": list(center),
                          "corners_world": [[x_left, y_far, DECK_Z], [x_right, y_far, DECK_Z],
                                            [x_right, y_near, DECK_Z], [x_left, y_near, DECK_Z]],
                          "plant_foot_world": [center[0], y_near + .5, DECK_Z]})
    # 甲板上缘只留窄金属收口；前侧大面承担动态冷暖灯的形体变化。
    for side in (-1, 1):
        _box("平台_侧面承重裙板_%d" % side, (0, side * 7.405, 1.575),
             (14.9, .15, .51), materials["light_paint"], bevel=.035)
        _box("平台_侧面下折边_%d" % side, (0, side * 7.495, 1.335),
             (14.8, .055, .10), materials["metal"], bevel=.012)
        _box("平台_上口窄压条_%d" % side, (0, side * 7.465, DECK_Z - .037),
             (15, .070, .074), materials["metal"], bevel=.009)
        for x in (-6.6, -3.95, -1.35, 1.35, 3.95, 6.6):
            _box("平台_侧裙检修接缝_%.1f_%d" % (x, side),
                 (x, side * 7.491, 1.57), (.025, .014, .37), materials["chassis"], bevel=.003)
            _box("平台_检修扣_%.1f_%d" % (x, side),
                 (x + .12, side * 7.515, 1.56), (.12, .026, .052), materials["metal"], bevel=.007)
    for x in (-7.43, 7.43):
        _box("平台_端面厚横梁_%.2f" % x, (x, 0, 1.48),
             (.14, 14.8, .64), materials["paint"], bevel=.025)

    # 五根完整车轴，每侧双轮；外露轮毂保持明确承重比例。
    for axle_index, x in enumerate((-5.70, -2.85, 0.0, 2.85, 5.70)):
        _tube("平台_车轴_%d" % axle_index, (x, -6.94, .69), (x, 6.94, .69),
              .16, materials["chassis"], vertices=20)
        _box("平台_差速与转向座_%d" % axle_index, (x, 0, .78),
             (.72, 1.25, .50), materials["chassis"], bevel=.08)
        for side in (-1, 1):
            for twin, y_offset in enumerate((6.80, 5.95)):
                wheels.append(_wheel("平台_轴%d_侧%d_胎%d" % (axle_index, side, twin),
                                     (x, side * y_offset, .69), .69, .77,
                                     materials, face_sign=side, detailed=twin == 0))
            _wheel_arch("平台_上半护翼_%d_%d" % (axle_index, side),
                        x, side * 7.26, .69, .735, .09, .16, materials["paint"])
            _tube("平台_斜置悬挂_%d_%d" % (axle_index, side),
                  (x - .39, side * 6.48, .80), (x + .25, side * 6.48, 1.40),
                  .09, materials["metal"], vertices=14)
            _box("平台_悬挂承座_%d_%d" % (axle_index, side),
                 (x, side * 5.82, 1.27), (1.12, .36, .25), materials["chassis"], bevel=.04)

    # 轮组之间的深侧舱、百叶和脚踏，保证近侧不是一片薄板配圆圈。
    for side in (-1, 1):
        for bay_index, x in enumerate((-4.25, -1.42, 1.42, 4.25)):
            _box("平台_侧舱_%d_%d" % (side, bay_index), (x, side * 6.98, .91),
                 (1.12, .60, .73), materials["light_paint"], bevel=.065)
            _box("平台_侧舱内凹_%d_%d" % (side, bay_index), (x, side * 7.288, .94),
                 (.84, .018, .42), materials["black"], bevel=.02)
            for vent in range(5):
                _box("平台_侧舱百叶_%d_%d_%d" % (side, bay_index, vent),
                     (x, side * 7.31, .80 + vent * .075), (.80, .045, .027),
                     materials["metal"], bevel=.006)
            _box("平台_舱下踏板_%d_%d" % (side, bay_index),
                 (x, side * 7.12, .50), (1.16, .55, .08), materials["chassis"], bevel=.018)
        for x in (-6.85, -4.1, 0.0, 4.1, 6.85):
            # 远侧灯同样独立；灯罩摆位只影响几何，不烘发光溢出。
            _light("平台_侧标灯_%.2f_%d" % (x, side),
                          (x, side * 7.52, 1.63), (.19, .045, .07),
                          materials["warm"], lights, 1, direction=(0, side, 0),
                          housing=materials["chassis"])

    # 左前侧铰接座与牵引车共用坐标，不从甲板中央穿出。
    _box("平台_左前铰接承座", (-7.35, -4.6, 1.24), (.48, 1.05, .39),
         materials["chassis"], bevel=.055)
    C.cylinder("平台_铰接主销", TRACTOR_HITCH, .19, .44,
               materials["metal"], vertices=24)
    for y in (-.25, .25):
        _tube("平台_铰接保险销_%.2f" % y, (-7.4, -4.6 + y, 1.30),
              (-7.4, -4.6 + y, 1.55), .038, materials["bright_metal"], vertices=10)
    for x, material, group in ((-7.24, materials["cool"], 2), (7.24, materials["red"], 1)):
        _light("平台_近侧角灯_%.1f" % x, (x, -7.53, 1.47), (.32, .045, .12),
               material, lights, group, housing=materials["chassis"])

    return {"lights": lights, "attachments": {
                "ground_center": (0, 0, 0), "deck_center": (0, 0, DECK_Z),
                "tractor_hitch": TRACTOR_HITCH,
                "front_fascia_light_target": (0, -7.50, 1.58),
            }, "deck": {"bounds_xy_m": [-7.5, -7.5, 7.5, 7.5],
                         "surface_z_m": DECK_Z, "grid_rows": 5, "grid_columns": 9,
                         "cell_size_m": [CELL_X, CELL_Y], "cells": cells,
                         "soil_roughness": .97, "soil_seed": 30312012,
                         "soil_details": soil_details,
                         "runtime_ground_anchor": [590, 596],
                         "runtime_rect": [230, 336, 720, 360]},
            "wheels": wheels, "axles": 5, "tyres": 20,
            "design": "宽体五轴双胎重载平台；完整箱梁、悬挂、检修侧舱与上半护翼"}


def _tractor():
    """在平台共享坐标左前侧构建三轴低底盘牵引车，头部朝 -X。"""
    materials = _palette("tractor")
    lights = []
    wheels = []
    cx, cy, _ = TRACTOR_CENTER

    # 低车架与后部第五轮托座，留出肉眼可见的铰接间隙。
    for y in (cy - .85, cy + .85):
        _box("牵引车_纵梁_%.2f" % y, (cx + .30, y, .91), (5.7, .19, .34),
             materials["chassis"], bevel=.035)
    _box("牵引车_后平台", (cx + 1.62, cy, 1.17), (2.40, 2.85, .22),
         materials["paint"], bevel=.045)
    C.cylinder("牵引车_鞍座盘", (cx + 1.68, cy, 1.32), .58, .13,
               materials["chassis"], vertices=24)
    _tube("牵引车_铰接牵引杆", (cx + 1.75, cy, 1.25), TRACTOR_HITCH,
          .16, materials["metal"], vertices=20)
    for side in (-1, 1):
        _tube("牵引车_铰接三角撑_%d" % side, (cx + 1.25, cy + side * .52, 1.19),
              (-7.54, cy, 1.25), .065, materials["chassis"], vertices=12)

    # 驾驶舱前倾风挡与厚重底部保险杠构成完整车头，侧窗留较大明暗面。
    cabin = [(cx - 2.88, .98), (cx - .24, .98), (cx + .05, 2.82),
             (cx - .24, 3.40), (cx - 2.10, 3.40), (cx - 2.72, 2.70)]
    _prism_y("牵引车_整体驾驶舱", cabin, cy, 3.18, materials["paint"], bevel=.105)
    _box("牵引车_车顶薄帽", (cx - 1.14, cy, 3.40), (1.98, 3.22, .16),
         materials["light_paint"], bevel=.08)
    _box("牵引车_宽保险杠", (cx - 2.85, cy, .98), (.34, 3.38, .46),
         materials["light_paint"], bevel=.075)
    _box("牵引车_前进气深腔", (cx - 3.035, cy, 1.48), (.035, 2.52, .62),
         materials["black"], bevel=.018)
    for bar in range(5):
        _box("牵引车_前格栅_%d" % bar, (cx - 3.059, cy, 1.25 + bar * .115),
             (.04, 2.48, .036), materials["metal"], bevel=.008)
    # 正面风挡也是实体斜面，尽管零 yaw 主镜头主要看到侧窗。
    C.mesh("牵引车_前风挡", [(cx - 2.755, cy - 1.35, 2.30),
                          (cx - 2.755, cy + 1.35, 2.30),
                          (cx - 2.165, cy + 1.35, 3.18),
                          (cx - 2.165, cy - 1.35, 3.18)],
           [(0, 3, 2, 1)], materials["glass"])
    for side in (-1, 1):
        side_y = cy + side * 1.605
        _side_panel("牵引车_驾驶侧窗_%d" % side,
                    [(cx - 2.48, 2.10), (cx - .36, 2.10), (cx - .38, 3.15),
                     (cx - 1.95, 3.15), (cx - 2.48, 2.62)],
                    side_y, materials["glass_light"])
        _tube("牵引车_窗中柱_%d" % side, (cx - 1.15, side_y + side * .018, 2.10),
              (cx - 1.15, side_y + side * .018, 3.15), .038, materials["paint"], vertices=10)
        _box("牵引车_舱门下钣金_%d" % side, (cx - 1.22, side_y, 1.68),
             (1.92, .055, .61), materials["light_paint"], bevel=.035)
        _box("牵引车_门把手_%d" % side, (cx - .43, side_y + side * .045, 1.97),
             (.25, .055, .06), materials["metal"], bevel=.012)
        for step in range(2):
            _box("牵引车_登车踏步_%d_%d" % (side, step),
                 (cx - 1.28, cy + side * 1.72, .61 + step * .28),
                 (1.22, .38, .075), materials["metal"], bevel=.014)
        _tube("牵引车_后视镜杆_%d" % side, (cx - 2.38, side_y, 2.60),
              (cx - 2.44, cy + side * 2.0, 2.62), .035, materials["chassis"], vertices=10)
        _box("牵引车_后视镜_%d" % side, (cx - 2.44, cy + side * 2.0, 2.60),
             (.16, .13, .40), materials["chassis"], bevel=.04)
        _light("牵引车_前角灯_%d" % side, (cx - 2.72, side_y + side * .035, 1.73),
               (.29, .05, .19), materials["cool"], lights, 2, direction=(-1, side * .2, -.05),
               housing=materials["chassis"])
        _light("牵引车_车顶示宽_%d" % side, (cx - 1.12, cy + side * 1.37, 3.50),
               (.28, .12, .085), materials["warm"], lights, 1)

    for axle_index, offset in enumerate((-1.80, 1.05, 2.28)):
        x = cx + offset
        _tube("牵引车_车轴_%d" % axle_index, (x, cy - 1.39, .67),
              (x, cy + 1.39, .67), .12, materials["chassis"], vertices=16)
        for side in (-1, 1):
            wheels.append(_wheel("牵引车_轮%d_%d" % (axle_index, side),
                                 (x, cy + side * 1.43, .67), .67, .47,
                                 materials, face_sign=side))
            _wheel_arch("牵引车_护翼%d_%d" % (axle_index, side), x, cy + side * 1.70,
                        .67, .72, .09, .12, materials["paint"])
    # 车后燃料箱与竖向冷却百叶不是空壳贴花。
    _box("牵引车_后部冷却器", (cx + .28, cy, 1.72), (.44, 2.52, .93),
         materials["chassis"], bevel=.06)
    for vent in range(8):
        _box("牵引车_侧冷却百叶%d" % vent, (cx + .28, cy - 1.28, 1.38 + vent * .095),
             (.35, .045, .028), materials["metal"], bevel=.006)
    for side in (-1, 1):
        _box("牵引车_燃料箱_%d" % side, (cx + .16, cy + side * 1.13, .82),
             (.78, .62, .59), materials["metal"], bevel=.11)
    return {"lights": lights, "wheels": wheels, "axles": 3,
            "attachments": {"ground_center": TRACTOR_CENTER, "platform_hitch": TRACTOR_HITCH,
                            "cab_light_target": (cx - 1.30, cy - 1.65, 2.4)},
            "shared_platform_origin": True, "offset_world": list(TRACTOR_CENTER),
            "design": "左前侧三轴宽体牵引车；前倾驾驶舱、镂空格栅、侧窗与独立铰接"}


def _car(asset_id):
    """asset_id 选择普通轿车、出租车或带 Boss 站立面的加长追击车。"""
    materials = _palette(asset_id)
    lights = []
    wheels = []
    is_boss = asset_id == "boss_car"
    is_taxi = asset_id == "taxi"
    length = 6.65 if is_boss else 4.90
    width = 2.27 if is_boss else 1.93
    half = width * .5
    wheel_radius = .46 if is_boss else .405
    front_axle = -length * .315
    rear_axle = length * .325
    roof_z = 1.75 if is_boss else 1.57
    cabin_front = -length * .18
    cabin_rear = length * .245
    if is_boss:
        materials["paint"] = C.mat("boss_car_烟灰半哑光漆", (.155, .180, .195), .48, .33)
        materials["roof"] = C.mat("boss_car_浅灰车顶", (.315, .335, .340), .55, .28)
    elif is_taxi:
        materials["paint"] = C.mat("taxi_低饱和沙金漆", (.390, .330, .175), .60, .18)
        materials["roof"] = materials["paint"]
    else:
        materials["roof"] = materials["paint"]

    # 车身采用多道收束截面，前机盖、肩线、尾箱都有实际体积。
    stations = [(-length * .50, half * .78, .54, .72, half * .67, .85),
                (-length * .43, half * .96, .49, .87, half * .86, 1.02),
                (-length * .25, half, .48, .99, half * .88, 1.12),
                (length * .22, half, .48, 1.00, half * .88, 1.13),
                (length * .43, half * .97, .51, .94, half * .84, 1.04),
                (length * .50, half * .82, .56, .83, half * .75, .94)]
    _loft_x(asset_id + "_完整肩线车身", _body_sections(stations), materials["paint"], bevel=.045)
    _box(asset_id + "_底部车架", (0, 0, .49), (length * .84, width * .78, .25),
         materials["chassis"], bevel=.045)
    cabin_profile = [(cabin_front - .30, 1.02), (cabin_rear + .30, 1.02),
                     (cabin_rear - .04, roof_z - .05), (cabin_rear - .27, roof_z),
                     (cabin_front + .38, roof_z), (cabin_front + .14, roof_z - .07)]
    _prism_y(asset_id + "_立体车舱", cabin_profile, 0, width * .77,
             materials["roof"], bevel=.055)
    # 风挡分别沿前后斜面覆盖；玻璃与钣金有不同粗糙度。
    C.mesh(asset_id + "_前风挡",
           [(cabin_front - .315, -half * .68, 1.055), (cabin_front - .315, half * .68, 1.055),
            (cabin_front + .34, half * .65, roof_z + .006),
            (cabin_front + .34, -half * .65, roof_z + .006)],
           [(0, 3, 2, 1)], materials["glass"])
    C.mesh(asset_id + "_后风挡",
           [(cabin_rear + .315, -half * .68, 1.055), (cabin_rear - .20, -half * .65, roof_z + .006),
            (cabin_rear - .20, half * .65, roof_z + .006),
            (cabin_rear + .315, half * .68, 1.055)],
           [(0, 3, 2, 1)], materials["glass"])
    pillar_x = .18 if is_boss else .05
    for side in (-1, 1):
        y = side * (width * .385 + .012)
        _side_panel(asset_id + "_前侧窗_%d" % side,
                    [(cabin_front - .16, 1.11), (pillar_x - .06, 1.11),
                     (pillar_x - .06, roof_z - .08), (cabin_front + .40, roof_z - .08)],
                    y, materials["glass_light"])
        _side_panel(asset_id + "_后侧窗_%d" % side,
                    [(pillar_x + .055, 1.11), (cabin_rear + .15, 1.11),
                     (cabin_rear - .26, roof_z - .08), (pillar_x + .055, roof_z - .08)],
                    y, materials["glass"])
        _box(asset_id + "_车窗下金属线_%d" % side, ((cabin_front + cabin_rear) * .5, y, 1.09),
             (cabin_rear - cabin_front + .35, .027, .032), materials["bright_metal"], bevel=.006)
        _box(asset_id + "_侧裙_%d" % side, (0, side * half * .98, .59),
             (length * .73, .10, .14), materials["dark_paint"], bevel=.024)
        for door_x in (cabin_front + .28, cabin_rear - .30):
            _box(asset_id + "_门把手_%.2f_%d" % (door_x, side),
                 (door_x, side * half * 1.002, .97), (.20, .037, .046),
                 materials["metal"], bevel=.009)
        _tube(asset_id + "_后视镜臂_%d" % side,
              (cabin_front - .08, y, 1.19), (cabin_front - .17, side * (half + .13), 1.19),
              .027, materials["chassis"], vertices=10)
        _box(asset_id + "_后视镜_%d" % side, (cabin_front - .18, side * (half + .16), 1.20),
             (.25, .16, .13), materials["paint"], bevel=.045)
        for axle_index, axle_x in enumerate((front_axle, rear_axle)):
            wheels.append(_wheel(asset_id + "_轮%d_%d" % (axle_index, side),
                                 (axle_x, side * (half - .03), wheel_radius),
                                 wheel_radius, .27, materials, face_sign=side))
            _wheel_arch(asset_id + "_轮眉%d_%d" % (axle_index, side), axle_x,
                        side * (half + .12), wheel_radius, wheel_radius + .025,
                        .045, .045, materials["paint"])
        _light(asset_id + "_前角灯_%d" % side,
               (-length * .433, side * half * .965, .87), (.40, .050, .13),
               materials["cool"], lights, 2, direction=(-1, side * .15, 0),
               housing=materials["chassis"])
        _light(asset_id + "_尾角灯_%d" % side,
               (length * .435, side * half * .955, .88), (.34, .046, .10),
               materials["red"], lights, 1, direction=(1, side * .15, 0))
    # 正面的实体格栅和保险杠保留在模型中，允许后续换视角继续使用。
    _box(asset_id + "_前保险杠", (-length * .488, 0, .62), (.15, width * .84, .19),
         materials["metal"] if is_boss else materials["dark_paint"], bevel=.045)
    _box(asset_id + "_前格栅深口", (-length * .502, 0, .80), (.025, width * .51, .24),
         materials["black"], bevel=.009)
    for bar in range(9):
        _box(asset_id + "_前格栅竖片_%d" % bar,
             (-length * .516, (bar - 4) * width * .051, .80), (.027, .019, .21),
             materials["metal"], bevel=.003)
    _box(asset_id + "_后保险杠", (length * .485, 0, .63), (.12, width * .82, .16),
         materials["metal"] if is_boss else materials["dark_paint"], bevel=.03)

    attachments = {"ground_center": (0, 0, 0), "roof_center": (0, 0, roof_z)}
    if is_boss:
        # 白爵士双脚真正落在加固平台上，挂点用于原生 Boss 精灵，不烘人物。
        stand_z = roof_z + .12
        _box("boss_car_加固站立台", (.28, 0, roof_z + .070), (1.72, 1.20, .10),
             materials["dark_paint"], bevel=.025)
        for side in (-1, 1):
            _box("boss_car_站台侧压条_%d" % side, (.28, side * .58, stand_z - .015),
                 (1.72, .04, .03), materials["metal"], bevel=.006)
        attachments["boss_stand"] = (.28, 0, stand_z)
        attachments["standing_point"] = (.28, 0, stand_z)
        attachments["boss_left_foot"] = (.05, -.12, stand_z)
        attachments["boss_right_foot"] = (.51, .12, stand_z)
        attachments["broadcast_boss_target"] = (.28, 0, stand_z + 1.1)
    if is_taxi:
        _box("taxi_车顶灯箱底座", (0, 0, roof_z + .065), (.73, .40, .10),
             materials["chassis"], bevel=.035)
        _light("taxi_车顶独立灯箱", (0, 0, roof_z + .19), (.64, .32, .20),
               materials["warm"], lights, 1, direction=(0, -1, .15))
        # 号码牌与双短横线提供出租车识别，不把整车刷成高饱和黄块。
        for side in (-1, 1):
            _box("taxi_门牌_%d" % side, (.12, side * half * 1.006, .83),
                 (.59, .018, .22), materials["light_paint"], bevel=.015)
            for stripe in (-1, 1):
                _box("taxi_短识别条_%d_%d" % (side, stripe),
                     (.12 + stripe * .16, side * half * 1.018, .83),
                     (.20, .015, .043), materials["chassis"], bevel=.003)
    return {"lights": lights, "wheels": wheels, "attachments": attachments,
            "dimensions_m": [length, width, max(roof_z, attachments.get("boss_stand", (0, 0, roof_z))[2])],
            "design": "低饱和半哑光实体轿车；独立玻璃、车门、轮组、格栅、角灯与真实顶面"}


def _helicopter():
    """构建头朝 -X、长尾朝 +X 的新闻直升机，镜头吊舱与追光灯分离。"""
    materials = _palette("news_helicopter")
    lights = []
    materials["body"] = C.mat("news_helicopter_冷灰机身", (.290, .355, .385), .62, .24)
    materials["stripe"] = C.mat("news_helicopter_低饱和新闻涂装", (.420, .450, .450), .69, .14)

    # 每项为 X、Y半径、Z半径、Z中心；机腹/座舱/机尾通过真实连续曲面衔接。
    stations = [(-2.45, .18, .28, 1.48), (-2.15, .58, .65, 1.61),
                (-1.50, .98, .96, 1.72), (-.55, 1.10, 1.05, 1.76),
                (.65, 1.00, .95, 1.78), (1.40, .70, .68, 1.82),
                (1.90, .37, .38, 1.86), (3.5, .20, .23, 1.93),
                (5.7, .10, .14, 2.02)]
    segments = 32
    sections = []
    for x, ry, rz, zc in stations:
        sections.append((x, [(ry * math.cos(math.tau * step / segments),
                              zc + rz * math.sin(math.tau * step / segments))
                             for step in range(segments)]))
    _loft_x("新闻直升机_连续流线机体与细长尾梁", sections, materials["body"],
            bevel=0, smooth=True)

    def surface_patch(name, source_sections, angle_low, angle_high, material, lift=.018):
        """在同一机身截面外铺贴薄实体面；仅替换玻璃/涂装材质，不伪造体积。"""
        vertices = []
        count = 12
        for x, ry, rz, zc in source_sections:
            for sample in range(count + 1):
                angle = angle_low + (angle_high - angle_low) * sample / count
                vertices.append((x, (ry + lift) * math.cos(angle),
                                 zc + (rz + lift) * math.sin(angle)))
        faces = []
        for ring in range(len(source_sections) - 1):
            for sample in range(count):
                a = ring * (count + 1) + sample
                b = a + count + 1
                faces.append((a, a + 1, b + 1, b))
        obj = C.mesh(name, vertices, faces, material)
        for polygon in obj.data.polygons:
            polygon.use_smooth = True
        return obj

    # 玻璃罩沿机鼻曲面连续包裹，前后窗间以结构框明确分隔。
    surface_patch("新闻直升机_近侧前驾驶罩", stations[0:4], math.radians(104), math.radians(194),
                  materials["glass"])
    surface_patch("新闻直升机_远侧前驾驶罩", stations[0:4], math.radians(-14), math.radians(76),
                  materials["glass_light"])
    surface_patch("新闻直升机_近侧客舱窗", stations[3:5], math.radians(118), math.radians(174),
                  materials["glass_light"], lift=.022)
    surface_patch("新闻直升机_远侧客舱窗", stations[3:5], math.radians(6), math.radians(62),
                  materials["glass"], lift=.022)
    surface_patch("新闻直升机_近侧新闻横带", stations[3:6], math.radians(181), math.radians(201),
                  materials["stripe"], lift=.025)
    surface_patch("新闻直升机_远侧新闻横带", stations[3:6], math.radians(-21), math.radians(-1),
                  materials["stripe"], lift=.025)
    for side in (-1, 1):
        # 框架按机身曲面布点，连接窗下、窗角与机顶结构。
        _tube("新闻直升机_驾驶窗竖框_%d" % side, (-.55, side * 1.10, 1.64),
              (-.55, side * .61, 2.64), .037, materials["body"], vertices=10)
        _tube("新闻直升机_舱后框_%d" % side, (.71, side * .99, 1.72),
              (.70, side * .53, 2.57), .040, materials["body"], vertices=10)
        _box("新闻直升机_舱门把手_%d" % side, (.28, side * 1.09, 1.60),
             (.25, .07, .045), materials["metal"], bevel=.01)
        _box("新闻直升机_新闻标牌_%d" % side, (.30, side * 1.10, 1.39),
             (.62, .026, .14), materials["dark_paint"], bevel=.014)

    # 机顶发动机舱、进气百叶、真实主轴与四片纤薄旋翼。
    _ellipsoid("新闻直升机_发动机罩", (.55, 0, 2.67), (1.00, .52, .37), materials["dark_paint"])
    for side in (-1, 1):
        _box("新闻直升机_发动机进气_%d" % side, (.56, side * .48, 2.70),
             (.72, .04, .23), materials["black"], bevel=.025)
        for vent in range(6):
            _box("新闻直升机_进气隔片_%d_%d" % (side, vent),
                 (.26 + vent * .115, side * .51, 2.70), (.027, .025, .19),
                 materials["metal"], bevel=.005)
    _tube("新闻直升机_主旋翼轴", (-.15, 0, 2.66), (-.15, 0, 3.42),
          .11, materials["metal"], vertices=20)
    C.cylinder("新闻直升机_主旋翼毂", (-.15, 0, 3.36), .34, .16,
               materials["chassis"], vertices=20)
    for blade in range(4):
        angle = math.radians(17) + blade * math.pi * .5
        # 局部桨叶由粗根部收束到细尖，只有实体不画半透明旋转圆盘。
        local = [(.30, -.12, -.025), (4.85, -.17, -.005), (5.32, -.08, .015),
                 (5.30, .10, .015), (.65, .18, .025)]
        vertices = []
        for lift in (0, .040):
            for radial, lateral, height in local:
                vertices.append((-.15 + radial * math.cos(angle) - lateral * math.sin(angle),
                                 radial * math.sin(angle) + lateral * math.cos(angle),
                                 3.41 + height + lift))
        faces = [(0, 4, 3, 2, 1), (5, 6, 7, 8, 9)]
        faces += [(i, (i + 1) % 5, (i + 1) % 5 + 5, i + 5) for i in range(5)]
        C.mesh("新闻直升机_主旋翼_%d" % blade, vertices, faces, materials["chassis"], bevel=.008)
        _tube("新闻直升机_桨距连杆_%d" % blade, (-.15, 0, 3.17),
              (-.15 + .55 * math.cos(angle), .55 * math.sin(angle), 3.38),
              .027, materials["metal"], vertices=10)

    # 长尾翼、水平安定面、外露尾旋翼和轴座体现真实直升机结构。
    _prism_y("新闻直升机_垂直尾翼", [(4.95, 1.97), (6.20, 1.94),
                                          (6.14, 3.12), (5.85, 3.12), (5.38, 2.39)],
             0, .13, materials["paint"], bevel=.025)
    _box("新闻直升机_水平安定面", (4.87, 0, 2.14), (.85, 2.34, .08),
         materials["paint"], bevel=.025)
    _tube("新闻直升机_尾桨轴", (5.83, .16, 2.29), (5.83, -.31, 2.29),
          .08, materials["metal"], vertices=16)
    C.cylinder("新闻直升机_尾桨毂", (5.83, -.34, 2.29), .16, .10,
               materials["chassis"], rotation=(math.pi * .5, 0, 0), vertices=16)
    for blade in range(4):
        angle = math.radians(24) + blade * math.pi * .5
        tip = (5.83 + .80 * math.cos(angle), -.40, 2.29 + .80 * math.sin(angle))
        start = (5.83 + .12 * math.cos(angle), -.40, 2.29 + .12 * math.sin(angle))
        _tube("新闻直升机_尾旋翼_%d" % blade, start, tip, .043,
              materials["chassis"], vertices=6)

    # 滑橇只有接地两条细杆，端头上翘；支腿从机腹实际连接到滑橇。
    for side in (-1, 1):
        skid_y = side * 1.08
        points = [(-2.23, skid_y, .34), (-1.91, skid_y, .065),
                  (1.70, skid_y, .065), (1.99, skid_y, .22)]
        for segment in range(len(points) - 1):
            _tube("新闻直升机_滑橇_%d_%d" % (side, segment), points[segment], points[segment + 1],
                  .065, materials["metal"], vertices=14)
        for x in (-1.23, 1.05):
            _tube("新闻直升机_滑橇支腿_%.2f_%d" % (x, side), (x, side * .64, .99),
                  (x + .15, skid_y, .14), .067, materials["chassis"], vertices=14)

    # 新闻摄像机是可编辑球形三轴吊舱，光学镜头与大口径追光灯完全分开。
    camera_center = (-1.62, -.24, .66)
    _tube("新闻直升机_摄影吊架", (-1.62, -.24, 1.00), camera_center, .10,
          materials["metal"], vertices=16)
    _ellipsoid("新闻直升机_新闻摄像机吊舱", camera_center, (.34, .32, .31), materials["light_paint"])
    camera_axis = Vector((-.30, -.80, -.48)).normalized()
    camera_lens = Vector(camera_center) + camera_axis * .31
    _tube("新闻直升机_摄像机镜筒", camera_center, tuple(camera_lens), .15,
          materials["chassis"], vertices=24)
    _tube("新闻直升机_摄像机玻璃", tuple(camera_lens), tuple(camera_lens + camera_axis * .015),
          .12, materials["glass"], vertices=24)
    search_center = (-.28, -.79, .83)
    search_axis = Vector((-.10, -.50, -1.0)).normalized()
    search_lens = Vector(search_center) + search_axis * .23
    _ellipsoid("新闻直升机_独立追光灯外壳", search_center, (.26, .26, .25), materials["chassis"])
    search_object = _tube("新闻直升机_追光灯透镜", tuple(search_lens),
                          tuple(search_lens + search_axis * .018), .205,
                          materials["cool"], vertices=28)
    search_object["luminaire_group"] = 2
    lights.append({"name": "新闻直升机_独立追光", "position_world": list(search_lens),
                   "direction_world": list(search_axis), "emission_group": 2,
                   "size_m": [.41, .41, .018], "geometry_only_no_baked_spill": True})
    _light("新闻直升机_尾部航行灯", (6.10, -.08, 3.11), (.15, .11, .09),
           materials["red"], lights, 1)
    _light("新闻直升机_机腹警示灯", (.65, -.12, .81), (.15, .13, .08),
           materials["warm"], lights, 1, direction=(0, 0, -1))
    _tube("新闻直升机_顶部天线", (1.12, 0, 2.61), (1.42, 0, 3.02),
          .019, materials["chassis"], vertices=10)
    _tube("新闻直升机_尾部天线", (3.68, 0, 2.13), (4.12, 0, 2.51),
          .014, materials["chassis"], vertices=8)

    return {"lights": lights, "attachments": {
                "ground_center": (0, 0, 0), "fuselage_center": (0, 0, 1.76),
                "main_rotor": (-.15, 0, 3.41), "tail_rotor": (5.83, -.40, 2.29),
                "news_camera": camera_center, "news_camera_lens": tuple(camera_lens),
                "searchlight": tuple(search_lens),
                "broadcast_label": (.30, -1.12, 1.39),
            }, "searchlight_direction_world": list(search_axis),
            "rotor_radius_m": 5.32,
            "design": "完整流线座舱、细长尾梁、双旋翼、滑橇、新闻摄像吊舱和独立追光灯"}


def build_asset(asset_id):
    """asset_id 是 ASSET_IDS 中的名称；返回本次新增网格、米制挂点与统一 ppm。"""
    if asset_id not in ASSET_IDS:
        raise ValueError("未知车辆资产: " + str(asset_id))
    before = set(bpy.data.objects)
    if asset_id == "player_platform":
        metadata = _platform()
    elif asset_id == "tractor":
        metadata = _tractor()
    elif asset_id == "news_helicopter":
        metadata = _helicopter()
    else:
        metadata = _car(asset_id)
    objects = [obj for obj in bpy.data.objects if obj not in before and obj.type == "MESH"]
    # 在 .blend 内记录角色，便于后续选择修改；不改变任何公共 pipeline 数据。
    for obj in objects:
        obj["city_asset_id"] = asset_id
        obj["vehicle_travel_axis"] = "-X"
    metadata.update({"model_units": "meters", "forward_axis": "-X", "near_side_axis": "-Y",
                     "ground_plane_z_m": 0.0, "no_baked_ground_or_reflection": True,
                     "no_baked_people_or_plants": True, "emission_groups": {"warm": 1, "cool": 2}})
    return {"objects": objects, "metadata": metadata, "ppm": PPM}
