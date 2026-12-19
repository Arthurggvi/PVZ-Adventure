"""不日城 v0.3：可编辑的模块化临街建筑与城市构件。

所有模型使用米制、X 沿街、Y 远离镜头、Z 向上；临街面朝 -Y。
本文件只构建网格与挂点，不清空场景、不配置相机、不启动渲染。
参数、材质通道与输出姿态遵守同目录 PRODUCTION_CONTRACT.md。
"""

from math import cos, pi, sin

import pipeline_common as C


# 可供公共管线逐个构建的资产编号；主楼、变体、远城和近景构件分别可复用。
ASSET_IDS = (
    "hotel", "glass", "commercial",
    "hotel_annex", "glass_step", "commercial_arcade",
    "far_city_a", "far_city_b", "landmark",
    "streetlamp", "near_pier", "near_eave",
)


class Architecture:
    """单项资产的构建上下文。

    [param asset_id] 为稳定资产编号，用于网格和材质命名。
    成员 objects 收集网格；screens 与 lights 记录真实三维挂点。
    """

    def __init__(self, asset_id):
        # 当前资产编号，避免不同楼体的对象名称混淆。
        self.asset_id = asset_id
        # 此次新增的可编辑网格对象。
        self.objects = []
        # 独立内屏与局部灯的挂点记录，供运行时建立真实内容和局部光。
        self.screens = []
        self.lights = []
        # 材质字典；基础色保持冷灰，发光强度独立保存到通道。
        self.materials = self._make_materials()

    def _make_materials(self):
        """创建本资产的哑光材料；返回以用途命名的材料字典。"""
        # 每项依次为基础 RGB、粗糙度、金属度、独立发光 RGB 和分组。
        specifications = {
            "stone": ((0.205, 0.220, 0.238), 0.82, 0.0, (0, 0, 0), 0),
            "stone_light": ((0.285, 0.300, 0.314), 0.79, 0.0, (0, 0, 0), 0),
            "stone_dark": ((0.115, 0.132, 0.151), 0.86, 0.0, (0, 0, 0), 0),
            "metal": ((0.092, 0.111, 0.130), 0.58, 0.55, (0, 0, 0), 0),
            "metal_light": ((0.290, 0.319, 0.342), 0.48, 0.62, (0, 0, 0), 0),
            "frame_detail": ((0.142, 0.158, 0.172), 0.65, 0.36, (0, 0, 0), 0),
            "curtain": ((0.174, 0.181, 0.183), 0.97, 0.0, (0, 0, 0), 0),
            "glass": ((0.063, 0.088, 0.113), 0.39, 0.18, (0, 0, 0), 0),
            "glass_alt": ((0.078, 0.100, 0.121), 0.43, 0.12, (0, 0, 0), 0),
            "warm_window": ((0.092, 0.101, 0.108), 0.48, 0.05, (0.42, 0.30, 0.20), 1),
            "warm_window_dim": ((0.077, 0.090, 0.105), 0.48, 0.05, (0.30, 0.225, 0.17), 1),
            "cool_window": ((0.075, 0.102, 0.123), 0.43, 0.12, (0.24, 0.31, 0.38), 2),
            "warm_lamp": ((0.320, 0.318, 0.296), 0.64, 0.0, (0.90, 0.74, 0.57), 1),
            "cool_lamp": ((0.255, 0.300, 0.333), 0.58, 0.0, (0.45, 0.68, 0.82), 2),
            "warm_slot": ((0.176, 0.174, 0.160), 0.72, 0.0, (0.28, 0.225, 0.17), 1),
            "cool_slot": ((0.154, 0.174, 0.187), 0.68, 0.0, (0.19, 0.25, 0.29), 2),
            "screen": ((0.034, 0.043, 0.056), 0.92, 0.0, (0, 0, 0), 0),
            "screen_support": ((0.062, 0.074, 0.091), 0.88, 0.08, (0, 0, 0), 0),
            "roof_dark": ((0.043, 0.053, 0.066), 0.94, 0.0, (0, 0, 0), 0),
            "interior": ((0.049, 0.061, 0.073), 0.88, 0.0, (0, 0, 0), 0),
            "upholstery": ((0.135, 0.155, 0.164), 0.94, 0.0, (0, 0, 0), 0),
            "pot": ((0.155, 0.174, 0.186), 0.90, 0.0, (0, 0, 0), 0),
            "foliage": ((0.054, 0.086, 0.073), 0.97, 0.0, (0, 0, 0), 0),
            "far_wall": ((0.172, 0.198, 0.222), 0.90, 0.0, (0, 0, 0), 0),
            "far_dark": ((0.143, 0.170, 0.195), 0.89, 0.0, (0, 0, 0), 0),
            "far_window": ((0.163, 0.190, 0.213), 0.72, 0.0, (0.12, 0.17, 0.22), 2),
        }
        # 已创建的公共管线材质，以用途字符串索引。
        result = {}
        # 名称与配方同时用于可读命名和显式材质通道。
        for name, specification in specifications.items():
            # 解包基础色、粗糙度、金属度、发光颜色和暖冷分组。
            color, roughness, metallic, emission, group = specification
            result[name] = C.mat(
                self.asset_id + "_" + name, color,
                roughness=roughness, metallic=metallic,
                emission=emission, emission_group=group,
            )
        return result

    def box(self, name, loc, size, material="stone", bevel=0.025):
        """添加实心盒体；[param name] 名称，[param loc] 中心，[param size] 尺寸。

        [param material] 为材质用途键，[param bevel] 为米制倒角宽度。
        """
        # 公共几何函数返回的实际 Blender 网格对象。
        obj = C.box(self.asset_id + "_" + name, loc, size, self.materials[material], bevel=bevel)
        self.objects.append(obj)
        return obj

    def cylinder(self, name, loc, radius, depth, material="metal", rotation=(0, 0, 0), vertices=16):
        """添加圆柱；[param name] 名称，[param loc] 中心，[param radius] 半径。

        [param depth] 为轴长，[param material] 为材质键，[param rotation] 为弧度欧拉角，
        [param vertices] 为圆周分段；默认圆柱轴朝 Z。
        """
        # 圆柱用于真实灯杆、盆器、顶层环廊和门厅家具。
        obj = C.cylinder(
            self.asset_id + "_" + name, loc, radius, depth,
            self.materials[material], rotation=rotation, vertices=vertices,
        )
        self.objects.append(obj)
        return obj

    def mesh(self, name, vertices, faces, material="stone", bevel=0.0):
        """添加自定义网格；[param name] 名称，[param vertices] 顶点，[param faces] 面。

        [param material] 为材质用途键，[param bevel] 为倒角宽度。
        """
        # 保留真实拓扑，方便后续直接在源 blend 中调整轮廓。
        obj = C.mesh(
            self.asset_id + "_" + name, vertices, faces,
            self.materials[material], bevel=bevel,
        )
        self.objects.append(obj)
        return obj

    def boxes_mesh(self, name, boxes, material="frame_detail", bevel=0.008):
        """把同材质细部合成可编辑网格，减少大量小框造成的对象开销。

        [param name] 为名称，[param boxes] 为中心和尺寸的二元组列表，
        [param material] 为材质键，[param bevel] 为每个盒体的倒角宽度。
        各盒仍保留独立连通拓扑，进入编辑模式即可分别选择和修改。
        """
        # 合并后的顶点和面保持每个小盒的外向绕序。
        vertices = []
        faces = []
        for center, size in boxes:
            # 当前小盒的半宽、半深、半高以及顶点起始编号。
            half_x, half_y, half_z = (value * 0.5 for value in size)
            offset = len(vertices)
            for dx, dy, dz in ((-half_x, -half_y, -half_z), (half_x, -half_y, -half_z),
                               (half_x, half_y, -half_z), (-half_x, half_y, -half_z),
                               (-half_x, -half_y, half_z), (half_x, -half_y, half_z),
                               (half_x, half_y, half_z), (-half_x, half_y, half_z)):
                vertices.append((center[0] + dx, center[1] + dy, center[2] + dz))
            for face in ((0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4),
                         (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)):
                faces.append(tuple(offset + corner for corner in face))
        if vertices:
            return self.mesh(name, vertices, faces, material, bevel)
        return None

    def light(self, name, position, color, group=1, radius=3.0,
              bake_spill=False, energy_w=0.0, target_world=None):
        """记录挂点；[param name] 编号，[param position] 位置，[param color] RGB。

        [param group] 为暖 1 / 冷 2，[param radius] 为建议影响半径，单位米。
        [param bake_spill] 标记只烘到独立发光遮罩的洗墙灯，[param energy_w] 为瓦数，
        [param target_world] 为三维瞄准点。本函数不把灯色写进base，也不实例化世界灯。
        """
        # 默认挂点维持原格式；明确授权的外墙灯才附带烘焙光照参数。
        record = {
            "id": name, "position_world": list(position), "color": list(color),
            "group": group, "radius_m": radius,
        }
        if bake_spill:
            record.update({"bake_spill": True, "energy_w": float(energy_w),
                           "target_world": list(target_world), "type": "spot",
                           "spot_degrees": 38.0, "spot_blend": 0.72})
        self.lights.append(record)

    def uplight(self, name, x, target_z, group=1, energy_w=440.0, y=-1.45):
        """建立真实地脚洗墙灯与独立烘焙挂点。

        [param name] 名称，[param x] 横向位置，[param target_z] 立面瞄准高度，
        [param group] 为暖1或冷2，[param energy_w] 为能量，[param y] 为离墙前距。
        """
        # 灯体、支座、透镜各自具有几何，不用无来源的发光点替代。
        self.box(name + "_mount", (x, y, 0.075), (0.42, 0.46, 0.15), "metal", 0.028)
        self.cylinder(name + "_housing", (x, y, 0.22), 0.18, 0.22, "metal_light", vertices=12)
        self.cylinder(name + "_lens", (x, y, 0.345), 0.125, 0.035,
                      "warm_lamp" if group == 1 else "cool_lamp", vertices=12)
        self.light(name, (x, y, 0.37),
                   (1.0, 0.82, 0.63) if group == 1 else (0.73, 0.85, 1.0),
                   group=group, radius=4.0, bake_spill=True, energy_w=energy_w,
                   target_world=(x, 0.0, target_z))

    def shell(self, name, x, y, width, depth, height, material="stone", bottom=0.0):
        """建立后退的主体；[param name] 名称，[param x] 横向中心，[param y] 前缘。

        [param width] 宽，[param depth] 深，[param height] 高，[param material] 材质，
        [param bottom] 底部标高。前缘后退 1.2 m 给窗盒和门厅保留真实凹进空间。
        """
        self.box(name, (x, y + (depth + 1.2) / 2, bottom + height / 2),
                 (width, depth - 1.2, height), material, 0.055)

    def window_grid(self, name, width, columns, rows, bottom=7.2, floor_height=3.6,
                    x=0.0, y=0.0, glass_tower=False, phase=0, room_detail=False):
        """按开间建立有厚度窗盒与连续框架。

        [param name] 前缀；[param width] 宽；[param columns] 开间数；[param rows] 层数；
        [param bottom] 首层标高；[param floor_height] 层高；[param x]、[param y] 立面偏移；
        [param glass_tower] 决定细金属框或厚石肋；[param phase] 选择固定的房间亮灯簇。
        [param room_detail] 为酒店开启薄次框、局部折帘和室内暗剪影，亮区只占窗内一部分。
        """
        # 窗宽与框厚分开建模，真实退进在法线通道中仍可辨识。
        bay = width / columns
        rib = 0.14 if glass_tower else 0.50
        # 单块玻璃面与上下不透明层间带的尺寸。
        pane_height = floor_height - (0.42 if glass_tower else 0.72)
        frame_material = "metal" if glass_tower else "stone_light"
        # 同材质细部按网格批次归并，避免逐窗增加大量独立对象。
        detail_batches = {key: [] for key in (
            "frame_detail", "curtain", "interior", "warm_window", "warm_window_dim",
        )}
        # 各层与各开间按连续房间簇配光，不使用逐格随机棋盘。
        for row in range(rows):
            for column in range(columns):
                # 固定的横纵房间组；同组连续两开间、三层，可形成可读节奏。
                room_band = (row + phase) // 3
                room_pair = (column + phase) // 2
                lit = (room_band * 2 + room_pair * 3 + phase) % 7 in (1, 2)
                # 暖酒店与冷办公楼共用几何，但亮窗色和比例不同。
                material = "glass_alt" if (column // 3 + row // 5) % 2 else "glass"
                if lit and not room_detail:
                    material = "cool_window" if glass_tower else (
                        "warm_window_dim" if room_band % 2 else "warm_window"
                    )
                # 玻璃前面位于 Y=0.44，竖肋前面约 Y=-0.36。
                center_x = x - width / 2 + bay * (column + 0.5)
                center_z = bottom + floor_height * (row + 0.5)
                pane_width = bay - rib - 0.10
                self.box(f"{name}_pane_{row:02d}_{column:02d}",
                         (center_x, y + (0.90 if room_detail else 0.50), center_z),
                         (pane_width, 0.12, pane_height), material, 0.012)
                if room_detail:
                    # 次框细于主肋，深度在主肋与房间暗底之间，形成第二级结构。
                    frame_boxes = detail_batches["frame_detail"]
                    for side in (-1, 1):
                        frame_boxes.append(((center_x + side * (pane_width / 2 - 0.045), y + 0.31, center_z),
                                            (0.075, 0.20, pane_height)))
                        frame_boxes.append(((center_x, y + 0.31, center_z + side * (pane_height / 2 - 0.045)),
                                            (pane_width, 0.20, 0.075)))
                    frame_boxes.append(((center_x + 0.12, y + 0.30, center_z),
                                        (0.055, 0.20, pane_height - 0.12)))
                    # 少量下横梃与连续房间的边界错开，减少巨型同形亮矩形。
                    if (row + column) % 3 == 0:
                        frame_boxes.append(((center_x, y + 0.30, center_z - 0.64),
                                            (pane_width - 0.10, 0.18, 0.055)))
                    if lit:
                        # 亮片是退入窗内的局部墙面，其余窗面保持暗；不让整窗成为灯板。
                        lit_material = "warm_window_dim" if room_band % 2 else "warm_window"
                        lit_x = center_x + (-0.29 if column % 2 else 0.28)
                        detail_batches[lit_material].append(((lit_x, y + 0.78, center_z + 0.15),
                                                             (pane_width * 0.53, 0.045, pane_height * 0.69)))
                        # 桌沿与床头只用局部暗剪影打断灯面，保留房间内部可读尺度。
                        detail_batches["interior"].append(((center_x - 0.12, y + 0.49, center_z - 0.48),
                                                           (pane_width * 0.69, 0.20, 0.13)))
                        if (row + column) % 2 == 0:
                            detail_batches["interior"].append(((center_x + 0.40, y + 0.52, center_z - 0.14),
                                                               (0.39, 0.16, 0.58)))
                    if lit or (row + column) % 3 == 0:
                        # 只有部分窗有折帘，三条前后错开的窄片构成真实折叠轮廓。
                        curtain_side = -1 if (row + column) % 2 else 1
                        for fold in range(3):
                            curtain_x = center_x + curtain_side * (pane_width / 2 - 0.17 - fold * 0.105)
                            detail_batches["curtain"].append(((curtain_x, y + 0.51 + 0.055 * (fold % 2), center_z),
                                                              (0.14, 0.08, pane_height - 0.20)))
            # 层间带以较宽阴影面区分楼层，不靠发光描边。
            self.box(f"{name}_spandrel_{row:02d}",
                     (x, y + 0.15, bottom + floor_height * row),
                     (width, 0.44, 0.28 if glass_tower else 0.40),
                     "metal" if glass_tower else "stone_dark", 0.015)
        # 竖向构件连续贯穿楼层，避免每层都被横带割碎。
        for column in range(columns + 1):
            # 每道竖肋在完整高度内保持真实厚度。
            center_x = x - width / 2 + bay * column
            self.box(f"{name}_rib_{column:02d}",
                     (center_x, y + 0.04, bottom + rows * floor_height / 2),
                     (rib, 0.80 if not glass_tower else 0.50, rows * floor_height),
                     frame_material, 0.018)
        # 细框、窗帘和室内剪影按材质合并，但保持真实几何和独立面法线。
        for detail_material, detail_boxes in detail_batches.items():
            self.boxes_mesh(name + "_" + detail_material + "_details", detail_boxes, detail_material)

    def planter(self, name, x, y, z=0.18):
        """建立门厅盆栽剪影；[param name] 前缀，[param x]、[param y] 位置，[param z] 基底。"""
        self.cylinder(name + "_pot", (x, y, z + 0.28), 0.32, 0.56, "pot", vertices=12)
        self.cylinder(name + "_stem", (x, y, z + 1.05), 0.028, 1.05, "foliage", vertices=8)
        # 五片有朝向的宽叶，以轮廓区分植物和立面直线。
        for index in range(5):
            # 叶片方向、端点高度与横向展开量有固定差异。
            angle = index * 2 * pi / 5
            radius = 0.45 if index % 2 else 0.36
            tip = (x + cos(angle) * radius, y + sin(angle) * radius,
                   z + 1.45 + 0.11 * (index % 3))
            # 薄叶使用单层网格；公共材质不剔背面，避免重叠反向面争深度。
            vertices = [
                (x, y, z + 0.72),
                (x + cos(angle) * radius * 0.52 - sin(angle) * 0.16,
                 y + sin(angle) * radius * 0.52 + cos(angle) * 0.16, z + 1.17),
                tip,
                (x + cos(angle) * radius * 0.52 + sin(angle) * 0.16,
                 y + sin(angle) * radius * 0.52 - cos(angle) * 0.16, z + 1.17),
            ]
            self.mesh(f"{name}_leaf_{index}", vertices, [(0, 1, 2, 3)], "foliage")

    def lobby(self, width, height=7.2, door_x=0.0, name="lobby", furniture=True,
              back_y=0.98, door_y=0.30, open_center_width=0.0):
        """建立有进深的门厅；[param width] 宽，[param height] 高，[param door_x] 入口中心。

        [param name] 名称前缀，[param furniture] 控制少量沙发、桌面与植物剪影。
        [param back_y] 为真实背墙位置，[param door_y] 为门扇进深，
        [param open_center_width] 让酒店大门廊中央避免被通用幕墙柱截断。
        背墙后退，家具与窗框分开，避免门厅只剩一张平面玻璃。
        """
        self.box(name + "_back", (0, back_y, height / 2), (width - 0.3, 0.12, height), "interior")
        self.box(name + "_floor", (0, back_y / 2, 0.11), (width, back_y + 0.5, 0.22), "stone_dark")
        self.box(name + "_ceiling", (0, back_y / 2, height - 0.15), (width, back_y + 0.6, 0.30), "stone_dark")
        # 柱间结构和背后少量亮室，保留足够暗面积。
        columns = max(4, round(width / 3.0))
        for index in range(columns + 1):
            # 每根底层柱对应上方开间；中间门口另加细框。
            column_x = -width / 2 + index * width / columns
            if abs(column_x - door_x) < open_center_width * 0.5:
                continue
            self.box(f"{name}_post_{index:02d}", (column_x, -0.02, height / 2),
                     (0.24, 0.76, height), "metal", 0.022)
        # 门扇和门框都有厚度；暗背板仍可作为玻璃的低反射底色。
        for side in (-1, 1):
            # 两扇宽门分别独立，便于后续调整入口比例。
            self.box(f"{name}_door_{side}", (door_x + side * 0.78, door_y, 2.25),
                     (1.48, 0.13, 4.22), "glass_alt", 0.012)
            self.box(f"{name}_jamb_{side}", (door_x + side * 1.60, door_y - 0.42, 2.38),
                     (0.14, 0.32, 4.76), "metal_light", 0.012)
            self.box(f"{name}_handle_{side}", (door_x + side * 0.18, door_y - 0.22, 2.18),
                     (0.045, 0.13, 0.75), "metal_light", 0.008)
        self.box(name + "_door_head", (door_x, door_y - 0.42, 4.77), (3.34, 0.34, 0.16), "metal_light")
        self.box(name + "_entry_lamp", (door_x, -0.16, height - 0.53),
                 (2.4, 0.20, 0.12), "warm_lamp", 0.012)
        self.light(name + "_entry", (door_x, -0.35, height - 0.55), (1.0, 0.85, 0.69), radius=4.5)
        if furniture:
            # 两处家具留在门侧，数量固定，不把底层塞满。
            for side in (-1, 1):
                # 家具中心远离主入口；使用压低的灰度避免抢主体轮廓。
                seat_x = side * width * 0.32
                self.box(f"{name}_sofa_seat_{side}", (seat_x, 0.27, 0.63),
                         (2.20, 0.66, 0.38), "upholstery", 0.06)
                self.box(f"{name}_sofa_back_{side}", (seat_x, 0.64, 1.02),
                         (2.20, 0.22, 0.92), "upholstery", 0.055)
                self.box(f"{name}_sofa_arm_{side}", (seat_x + side * 1.07, 0.26, 0.86),
                         (0.22, 0.72, 0.68), "upholstery", 0.045)
                self.cylinder(f"{name}_table_top_{side}", (seat_x - side * 1.6, 0.02, 0.78),
                              0.38, 0.07, "metal_light", vertices=16)
                self.cylinder(f"{name}_table_leg_{side}", (seat_x - side * 1.6, 0.02, 0.44),
                              0.055, 0.65, "metal", vertices=8)
                self.planter(f"{name}_plant_{side}", side * (width / 2 - 0.92), 0.16)
                self.box(f"{name}_room_glow_{side}", (seat_x, back_y - 0.09, 3.75),
                         (1.8, 0.07, 2.6), "warm_window_dim", 0.01)

    def hotel_portal(self, x):
        """建立酒店专用深门廊；[param x] 为门廊中心，楼宽保持不变。"""
        # 厚柱与深门头共同形成可遮蔽门扇的实体入口，替代一片薄雨篷。
        for side in (-1, 1):
            self.box(f"portal_pier_{side}", (x + side * 3.85, -0.35, 3.35),
                     (0.92, 2.90, 6.70), "stone_light", 0.075)
            self.box(f"portal_pier_base_{side}", (x + side * 3.85, -0.37, 0.34),
                     (1.10, 3.00, 0.68), "stone_dark", 0.045)
            self.box(f"portal_pier_flute_{side}", (x + side * 3.85, -1.83, 3.75),
                     (0.19, 0.09, 4.50), "metal", 0.012)
        self.box("portal_entablature", (x, -0.38, 6.78), (9.05, 3.15, 0.82), "stone", 0.065)
        self.box("portal_frieze", (x, -1.99, 6.73), (8.75, 0.13, 0.42), "metal_light", 0.018)
        self.box("portal_inner_soffit", (x, 0.35, 6.26), (6.78, 3.6, 0.16), "metal", 0.025)
        # 门头凹槽与两盏底灯提供局部尺度，不沿全栋围亮边。
        for side in (-1, 1):
            self.box(f"portal_ceiling_slot_{side}", (x + side * 1.64, -0.30, 6.16),
                     (0.78, 1.20, 0.06), "warm_lamp", 0.015)
        self.box("portal_upper_transom", (x, 1.50, 5.36), (3.48, 0.12, 0.92), "warm_window_dim", 0.012)

    def canopy(self, name, x, width, z=5.4, depth=2.3):
        """建立可见厚度雨篷；[param name] 名称，[param x] 中心，[param width] 宽。

        [param z] 为上缘标高，[param depth] 为朝道路挑出的进深。
        """
        self.box(name + "_slab", (x, -depth / 2 + 0.18, z),
                 (width, depth, 0.36), "metal", 0.07)
        self.box(name + "_fascia", (x, -depth + 0.15, z - 0.02),
                 (width + 0.08, 0.14, 0.42), "metal_light", 0.018)
        # 顶部三条细缝与下方两处灯分别建模，光源不沿全周描边。
        for index in (-1, 0, 1):
            self.box(f"{name}_seam_{index}", (x + index * width * 0.25, -depth / 2, z + 0.19),
                     (0.035, depth - 0.20, 0.015), "stone_dark", 0)
        for side in (-1, 1):
            self.box(f"{name}_downlight_{side}", (x + side * width * 0.30, -depth * 0.62, z - 0.20),
                     (0.65, 0.32, 0.045), "warm_lamp", 0.008)

    def screen(self, name, x, bottom, width=16.0, height=9.0):
        """建立独立内屏及四边框；[param name] 编号，[param x] 中心，[param bottom] 下缘。

        [param width] 与 [param height] 是真实面板尺寸。四角顺序为 TL、TR、BR、BL。
        """
        # 屏面朝 -Y，挂点略向外偏移，运行时覆盖层不会与基底争深度。
        surface_y = -0.55
        obj = self.box(name + "_surface", (x, surface_y + 0.05, bottom + height / 2),
                       (width, 0.10, height), "screen", 0.015)
        obj["attachment_type"] = "billboard_surface"
        # 四边框使用实体构件；内屏始终保持独立对象和纯哑光暗底。
        for side in (-1, 1):
            self.box(f"{name}_vertical_frame_{side}",
                     (x + side * (width / 2 + 0.22), surface_y + 0.09, bottom + height / 2),
                     (0.42, 0.52, height + 0.88), "metal_light", 0.045)
            self.box(f"{name}_horizontal_frame_{side}",
                     (x, surface_y + 0.09, bottom + height / 2 + side * (height / 2 + 0.22)),
                     (width, 0.52, 0.42), "metal_light", 0.035)
        self.screens.append({
            "id": name, "object_name": obj.name,
            "aspect_ratio": width / height, "width_m": width, "height_m": height,
            "corners_world": [
                [x - width / 2, surface_y - 0.01, bottom + height],
                [x + width / 2, surface_y - 0.01, bottom + height],
                [x + width / 2, surface_y - 0.01, bottom],
                [x - width / 2, surface_y - 0.01, bottom],
            ],
        })

    def arch(self, name, x, width=3.0, spring_height=3.3):
        """建立实体拱门；[param name] 前缀，[param x] 中心，[param width] 净宽。

        [param spring_height] 为起拱标高；使用有进深的环带拓扑。
        """
        # 拱带内外半径和前后深度。
        inner_radius = width / 2
        outer_radius = inner_radius + 0.27
        vertices = []
        faces = []
        # 每段四点依次为前内、前外、后内、后外。
        for index in range(13):
            angle = index * pi / 12
            for y, radius in ((-0.36, inner_radius), (-0.36, outer_radius),
                              (0.48, inner_radius), (0.48, outer_radius)):
                vertices.append((x + cos(angle) * radius, y,
                                 spring_height + sin(angle) * radius))
        # 四条连接面围合环带，保留清楚的拱券厚度。
        for index in range(12):
            base = index * 4
            following = base + 4
            faces.extend([
                (base, following, following + 1, base + 1),
                (base + 2, base + 3, following + 3, following + 2),
                (base, base + 2, following + 2, following),
                (base + 1, following + 1, following + 3, base + 3),
            ])
        faces.extend([(0, 1, 3, 2), (48, 50, 51, 49)])
        # 统一环带外向绕序，前表面法线朝 -Y，保证法线通道不把凹凸反转。
        faces = [tuple(reversed(face)) for face in faces]
        self.mesh(name + "_arch", vertices, faces, "stone_light", 0.012)
        for side in (-1, 1):
            self.box(f"{name}_pier_{side}", (x + side * (inner_radius + 0.135), 0.06, spring_height / 2),
                     (0.27, 0.84, spring_height), "stone_light", 0.025)

    def result(self, ppm, category, notes):
        """返回管线契约；[param ppm] 像素密度，[param category] 类型，[param notes] 设计说明。"""
        return {
            "objects": self.objects,
            "ppm": float(ppm),
            "metadata": {
                "asset_id": self.asset_id, "category": category,
                "ground_anchor": [0.0, 0.0, 0.0], "front_axis": "-Y",
                "screens": self.screens, "lights": self.lights,
                "notes": notes,
            },
        }


def build_hotel(asset_id, annex=False):
    """建酒店；[param asset_id] 资产编号，[param annex] 选择带高侧塔的宽附楼。"""
    # 构建上下文、统一开间和标准层数。
    model = Architecture(asset_id)
    width = 30.0 if annex else 24.0
    columns = 10 if annex else 8
    rows = 12 if annex else 18
    height = 7.2 + rows * 3.6
    # 上部实体从首层楼板开始，底层为真正内退的门厅空间。
    model.shell("main_mass", 0, 0, width, 12.0, height - 7.2, bottom=7.2)
    model.window_grid("upper", width, columns, rows, phase=2 if annex else 0, room_detail=True)
    model.lobby(width, door_x=6.0 if annex else 0.0,
                back_y=2.85, door_y=1.80, open_center_width=7.5)
    model.hotel_portal(6.0 if annex else 0.0)
    model.box("plinth", (0, 0.18, 0.28), (width + 0.25, 0.86, 0.56), "stone_dark", 0.025)
    model.box("roof_cap", (0, 5.7, height + 0.24), (width + 0.32, 12.3, 0.48), "stone_dark", 0.045)
    # 两端厚肋稳定建筑体块，中间留出深窗的暗节奏。
    for side in (-1, 1):
        model.box(f"end_pier_{side}", (side * (width / 2 - 0.35), 0.12, height / 2),
                  (0.76, 1.10, height), "stone", 0.05)
    if annex:
        # 附楼左侧再抬高四层，使变体的轮廓不只是换色。
        model.shell("left_tower", -9.0, 0, 12.0, 11.5, 14.4, bottom=height)
        model.window_grid("left_tower_windows", 12.0, 4, 4, bottom=height, x=-9.0, phase=3,
                          room_detail=True)
        model.box("left_tower_cap", (-9.0, 5.6, height + 14.65),
                  (12.3, 12.0, 0.50), "stone_dark", 0.045)
        model.canopy("side_canopy", -8.0, 5.6, z=5.0, depth=1.8)
    else:
        # 主酒店顶端中央退台，形成清晰的高楼识别轮廓。
        model.box("roof_service", (0, 6.6, height + 2.1), (7.8, 6.8, 4.2), "stone_dark", 0.08)
        model.box("roof_service_cap", (0, 6.6, height + 4.28), (8.1, 7.1, 0.28), "metal", 0.035)
    # 每两开间一盏上照灯，四个真实灯体把竖肋亮度集中在下部几层。
    uplight_positions = (-12.0, -6.0, 0.0, 12.0) if annex else (-9.0, -3.0, 3.0, 9.0)
    for index, lamp_x in enumerate(uplight_positions):
        model.uplight(f"facade_uplight_{index}", lamp_x, 12.0 if index % 2 else 14.0,
                      group=1, energy_w=520.0)
        model.box(f"lower_pilaster_light_slot_{index}", (lamp_x, -0.385, 9.05),
                  (0.075, 0.055, 2.35), "warm_slot", 0.012)
    return model.result(14.0, "street_building", "石材深窗与薄次框、局部折帘和室内暗剪影；深门廊；四盏独立暖色洗墙灯。")


def build_glass(asset_id, stepped=False):
    """建玻璃办公楼；[param asset_id] 编号，[param stepped] 选择偏心退台轮廓。"""
    # 主塔和变体共享细窗框模块，体量与顶部组织不同。
    model = Architecture(asset_id)
    width = 27.0 if stepped else 30.0
    columns = 9 if stepped else 10
    rows = 18 if stepped else 22
    height = 7.2 + rows * 3.6
    model.shell("main_mass", 0, 0, width, 14.0, height, "metal")
    model.window_grid("curtain_wall", width, columns, rows, glass_tower=True, phase=4 if stepped else 1)
    model.lobby(width, door_x=3.0 if stepped else 0.0)
    model.canopy("flat_entry", 3.0 if stepped else 0.0, 6.0, z=5.6, depth=1.9)
    # 每四层一道较深结构带，保留主体纵向节奏。
    for row in range(4, rows, 4):
        model.box(f"structural_band_{row}", (0, 0.13, 7.2 + row * 3.6),
                  (width + 0.12, 0.72, 0.52), "metal_light", 0.018)
    model.box("roof_trim", (0, 6.9, height + 0.22), (width + 0.20, 14.2, 0.44), "metal", 0.025)
    if stepped:
        # 左侧高出五层，右侧保留低平台和可见机械层。
        model.shell("setback_mass", -6.0, 0, 15.0, 11.0, 18.0, "metal", bottom=height)
        model.window_grid("setback_wall", 15.0, 5, 5, bottom=height, x=-6.0, glass_tower=True, phase=3)
        model.box("setback_roof", (-6.0, 5.4, height + 18.2), (15.2, 11.2, 0.4), "metal", 0.025)
        model.box("right_roof_plant", (8.0, 7.0, height + 1.0), (5.0, 4.0, 2.0), "stone_dark", 0.05)
    else:
        model.box("recessed_roof_plant", (0, 7.8, height + 1.5), (13.0, 7.0, 3.0), "metal", 0.04)
    # 只有两侧下部结构接受冷白洗墙光，避免整栋均匀发亮。
    for side in (-1, 1):
        edge_x = side * (width / 2 - 0.43)
        model.box(f"lower_edge_fin_{side}", (edge_x, -0.01, 8.8),
                  (0.48, 0.76, 17.6), "metal_light", 0.035)
        model.box(f"edge_light_recess_{side}", (edge_x, -0.41, 8.25),
                  (0.18, 0.12, 3.45), "metal", 0.018)
        model.box(f"edge_light_slot_{side}", (edge_x, -0.48, 8.25),
                  (0.055, 0.035, 2.95), "cool_slot", 0.008)
        model.uplight(f"office_uplight_{side}", edge_x, 15.0,
                      group=2, energy_w=300.0, y=-1.65)
    return model.result(12.0, "street_building", "细金属竖梃和深灰玻璃，成簇冷光办公室；两侧下部独立低能量冷白洗墙灯。")


def build_commercial(asset_id, arcade=False):
    """建大屏商业楼；[param asset_id] 编号，[param arcade] 选择偏屏和拱廊版本。"""
    # 大屏基座偏矮，给高楼之间留下层次；变体拥有独立侧塔。
    model = Architecture(asset_id)
    width = 30.0 if arcade else 24.0
    height = 25.2 if arcade else 26.4
    model.shell("retail_mass", 0, 0, width, 10.0, height, "stone_dark")
    model.lobby(width, height=6.6, door_x=-7.5 if arcade else 0.0)
    model.window_grid("mezzanine", width, 10 if arcade else 8, 1,
                      bottom=6.6, floor_height=4.6, glass_tower=True, phase=2)
    model.box("screen_backing", (4.7 if arcade else 0, 0.30, 17.6),
              (17.2 if arcade else 19.4, 1.20, 11.3), "screen_support", 0.06)
    model.screen("main_billboard", 4.7 if arcade else 0.0, 12.7,
                 width=12.8 if arcade else 16.0, height=7.2 if arcade else 9.0)
    # 暗屋面与实体女儿墙分开，取消整片亮灰色帽子；总宽仍保持旧包围盒。
    model.box("roof_deck", (0, 4.8, height + 0.20), (width + 0.5, 10.4, 0.40), "roof_dark", 0.035)
    model.box("front_parapet", (0, -0.25, height + 0.59),
              (width + 0.5, 0.24, 1.18), "stone_dark", 0.045)
    model.box("back_parapet", (0, 9.88, height + 0.48),
              (width + 0.5, 0.24, 0.96), "stone_dark", 0.035)
    for side in (-1, 1):
        model.box(f"side_parapet_{side}", (side * (width / 2 + 0.10), 4.80, height + 0.51),
                  (0.30, 10.0, 1.02), "stone_dark", 0.035)
    model.box("retail_roof_plant", (0, 6.5, height + 1.1),
              (8.0, 4.0, 2.2), "roof_dark", 0.05)
    # 机械间正面的五道实心百叶与屋面上的两组风口提供真实细节。
    for row in range(5):
        model.box(f"roof_plant_louver_{row}", (0, 4.44, height + 0.52 + row * 0.30),
                  (7.3, 0.18, 0.11), "metal", 0.012)
    for side in (-1, 1):
        model.box(f"roof_vent_base_{side}", (side * 2.35, 6.45, height + 2.24),
                  (2.1, 2.9, 0.20), "metal", 0.025)
        for slat in range(6):
            model.box(f"roof_vent_slat_{side}_{slat}",
                      (side * 2.35, 5.35 + slat * 0.44, height + 2.37),
                      (1.85, 0.16, 0.12), "frame_detail", 0.012)
    for seam in (-2, -1, 1, 2):
        model.box(f"roof_deck_joint_{seam}", (seam * width * 0.18, 3.4, height + 0.42),
                  (0.045, 5.8, 0.04), "metal", 0.005)
    # 屏幕左右的厚墙段和下方暗带给屏幕真正的结构支撑。
    for side in (-1, 1):
        model.box(f"retail_edge_pier_{side}", (side * (width / 2 - 0.35), 0.10, height / 2),
                  (0.82, 1.0, height), "stone_light", 0.035)
    if arcade:
        model.shell("left_stair_tower", -10.3, 0, 9.4, 9.0, 7.2,
                    "stone", bottom=height)
        model.window_grid("tower_clerestory", 8.6, 3, 2, bottom=height,
                          x=-10.3, glass_tower=False, phase=1)
        # 只有左侧三跨采用拱券，偏心屏和侧塔形成明显变体。
        for index in range(3):
            model.arch(f"arcade_portal_{index}", -11.3 + index * 3.6, width=2.8)
        model.canopy("right_shop_canopy", 7.0, 11.0, z=5.5, depth=1.7)
    else:
        model.canopy("retail_entry_canopy", 0.0, 7.5, z=5.4, depth=2.0)
    # 两处暖白地脚灯照亮屏幕两侧承重区，屏内画面仍完全独立。
    for side in (-1, 1):
        model.uplight(f"retail_uplight_{side}", side * (width / 2 - 2.0), 12.5,
                      group=1, energy_w=390.0, y=-1.50)
        model.box(f"retail_edge_light_recess_{side}",
                  (side * (width / 2 - 0.35), -0.43, 8.10),
                  (0.20, 0.12, 2.75), "metal", 0.015)
        model.box(f"retail_edge_light_slot_{side}",
                  (side * (width / 2 - 0.35), -0.50, 8.10),
                  (0.065, 0.035, 2.30), "warm_slot", 0.008)
    return model.result(16.0, "street_building", "暗承托背板与独立16:9内屏；真实女儿墙、风口、两盏独立暖白洗墙灯。")


def build_far_city(asset_id, second=False):
    """建远城组；[param asset_id] 编号，[param second] 选择另一组高低与退进关系。"""
    # 每个元组为横向中心、离街退进、宽度、深度、高度。
    profiles = (
        [(-30, 2, 9, 9, 64), (-18, 11, 12, 8, 45), (-3, 5, 13, 11, 88),
         (12, 0, 14, 9, 59), (28, 8, 12, 10, 76)]
        if second else
        [(-27, 8, 10, 8, 41), (-15, 2, 12, 8, 56), (0, 10, 14, 10, 76),
         (15, 0, 12, 7, 49), (27, 7, 10, 8, 63)]
    )
    model = Architecture(asset_id)
    # 各楼独立为真实体块；同组也保持前后遮挡。
    for index, (x, y, width, depth, height) in enumerate(profiles):
        model.box(f"tower_{index}", (x, y + depth / 2, height / 2),
                  (width, depth, height), "far_wall" if index % 2 else "far_dark", 0.04)
        model.box(f"crown_{index}", (x, y + depth / 2, height + 1.0),
                  (width * 0.68, depth * 0.70, 2.0), "far_dark", 0.035)
        # 远层只保留三列宽窗簇，减少高频窗格与主楼竞争。
        rows = int((height - 4) / 6)
        for row in range(rows):
            for column in range(3):
                # 每次出现连续几层的办公簇，其余保留暗实体。
                if ((row // 3) * 2 + column + index) % 4 != 1:
                    continue
                model.box(f"window_cluster_{index}_{row}_{column}",
                          (x + (column - 1) * width * 0.27, y - 0.045, 5 + row * 6),
                          (width * 0.15, 0.09, 2.6), "far_window", 0.0)
        if index in (1, 3):
            model.cylinder(f"antenna_{index}", (x, y + depth / 2, height + 3.3),
                           0.09, 4.6, "far_dark", vertices=8)
    return model.result(8.0, "far_city", "低频远城体块；不同高度、退进和稀疏窗簇，雾化交由运行时处理。")


def build_landmark(asset_id):
    """建独立广播观景塔；[param asset_id] 为资产编号。"""
    model = Architecture(asset_id)
    # 细长塔身用有真实斜面的截锥，避免只有一根细直线。
    vertices = [(-2.0, 0.0, 0), (2.0, 0.0, 0), (2.0, 4.0, 0), (-2.0, 4.0, 0),
                (-0.95, 1.05, 44), (0.95, 1.05, 44), (0.95, 2.95, 44), (-0.95, 2.95, 44)]
    faces = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5),
             (2, 3, 7, 6), (3, 0, 4, 7)]
    model.mesh("tapered_shaft", vertices, faces, "stone_light", 0.035)
    model.box("base", (0, 2.0, 0.8), (5.8, 5.3, 1.6), "stone_dark", 0.12)
    model.cylinder("lower_observation_disc", (0, 2.0, 43.0), 4.4, 0.70, "metal_light", vertices=40)
    model.cylinder("observation_hall", (0, 2.0, 45.0), 3.55, 3.40, "glass", vertices=40)
    model.cylinder("upper_observation_disc", (0, 2.0, 46.95), 4.25, 0.50, "metal_light", vertices=40)
    model.cylinder("ring_lamp", (0, 2.0, 47.28), 3.85, 0.10, "cool_lamp", vertices=40)
    # 环厅分段竖框给轮廓明确尺度；不将所有框线设成灯。
    for index in range(16):
        angle = index * 2 * pi / 16
        model.cylinder(f"hall_mullion_{index}",
                       (3.58 * cos(angle), 2.0 + 3.58 * sin(angle), 45.0),
                       0.065, 3.45, "metal", vertices=8)
    model.cylinder("antenna_base", (0, 2.0, 49.2), 0.75, 4.0, "metal_light", vertices=16)
    model.cylinder("antenna", (0, 2.0, 57.8), 0.14, 13.2, "metal", vertices=10)
    model.cylinder("top_beacon", (0, 2.0, 64.6), 0.22, 0.32, "warm_lamp", vertices=12)
    model.light("observation_ring", (0, 2.0, 47.3), (0.54, 0.73, 0.86), group=2, radius=5.0)
    model.light("beacon", (0, 2.0, 64.7), (1.0, 0.66, 0.42), radius=0.8)
    return model.result(14.0, "landmark", "细长实心塔身、环形观景层与独立天线；少量冷白环灯和小型顶灯。")


def build_streetlamp(asset_id):
    """建可重复路灯；[param asset_id] 为资产编号，地面锚点在杆轴底端。"""
    model = Architecture(asset_id)
    model.cylinder("foot", (0, 0, 0.18), 0.34, 0.36, "stone_dark", vertices=12)
    model.cylinder("pole", (0, 0, 4.35), 0.105, 8.40, "metal", vertices=12)
    model.cylinder("collar", (0, 0, 7.90), 0.17, 0.22, "metal_light", vertices=12)
    model.box("arm", (0, -1.0, 8.45), (0.16, 2.18, 0.20), "metal", 0.06)
    model.box("lamp_head", (0, -2.05, 8.40), (0.48, 0.98, 0.28), "metal_light", 0.08)
    model.box("diffuser", (0, -2.12, 8.245), (0.34, 0.68, 0.035), "warm_lamp", 0.012)
    model.light("street_lamp", (0, -2.12, 8.20), (1.0, 0.86, 0.71), radius=6.5)
    return model.result(24.0, "street_prop", "短悬臂暖白路灯；发光扩散板与光源挂点独立。")


def build_near_pier(asset_id):
    """建近镜头结构柱；[param asset_id] 为资产编号。"""
    model = Architecture(asset_id)
    model.box("foot", (0, 0.70, 0.23), (2.10, 1.75, 0.46), "stone_dark", 0.07)
    model.box("core", (0, 0.70, 4.30), (1.55, 1.30, 8.30), "stone", 0.06)
    # 前后错开的三条真实竖肋，较近时可看到深缝和连接件。
    for index in (-1, 0, 1):
        model.box(f"front_flute_{index}", (index * 0.55, -0.035, 4.25),
                  (0.18, 0.22, 8.12), "metal_light" if index else "metal", 0.028)
    model.box("capital", (0, 0.70, 8.55), (2.40, 1.95, 0.48), "metal", 0.07)
    model.box("single_light", (0.66, -0.17, 5.90), (0.10, 0.10, 1.45), "warm_lamp", 0.018)
    # 四颗连接螺栓保留体积和法线，低于主轮廓的视觉权重。
    for side in (-1, 1):
        for z in (0.72, 7.95):
            model.cylinder(f"bolt_{side}_{z}", (side * 0.53, -0.17, z),
                           0.075, 0.10, "metal_light", rotation=(pi / 2, 0, 0), vertices=6)
    model.light("pier_light", (0.66, -0.23, 5.90), (1.0, 0.86, 0.72), radius=2.2)
    return model.result(24.0, "near_prop", "近景竖柱、深槽和连接件；只保留一处强局部灯。")


def build_near_eave(asset_id):
    """建近景檐角模块；[param asset_id] 为资产编号。"""
    model = Architecture(asset_id)
    model.box("roof_slab", (0, 1.65, 0.95), (14.0, 3.30, 0.34), "metal", 0.06)
    model.box("front_fascia", (0, -0.035, 0.72), (14.0, 0.18, 0.68), "stone_dark", 0.025)
    model.box("left_return", (-6.92, 1.60, 0.72), (0.18, 3.20, 0.68), "stone_dark", 0.025)
    # 大块屋面由少量立缝分割，运行时裁切后仍有可读尺度。
    for index in range(-3, 4):
        model.box(f"standing_seam_{index}", (index * 1.80, 1.65, 1.14),
                  (0.045, 3.20, 0.05), "metal_light", 0.008)
    # 下方三道支撑只形成局部结构，不生成贯穿屏幕的密集栅栏。
    for index in (-1, 0, 1):
        model.box(f"underside_brace_{index}", (index * 4.7, 1.45, 0.37),
                  (0.22, 2.85, 0.48), "metal", 0.02)
    model.box("warm_fixture", (3.6, -0.15, 0.72), (1.90, 0.10, 0.075), "warm_lamp", 0.012)
    model.light("eave_fixture", (3.6, -0.23, 0.72), (1.0, 0.85, 0.68), radius=2.8)
    return model.result(24.0, "near_prop", "近景大檐角、稀疏立缝和单一灯具；保留充分暗面。")


def build_asset(asset_id):
    """公共构建入口；[param asset_id] 必须为 ASSET_IDS 中的编号。

    返回 objects、metadata、ppm。场景生命周期、保存和渲染由 pipeline_common 的驱动负责。
    """
    # 明确分派保持每种资产独立可重建，不偷偷清理其他资产或启动渲染。
    builders = {
        "hotel": lambda: build_hotel(asset_id),
        "hotel_annex": lambda: build_hotel(asset_id, annex=True),
        "glass": lambda: build_glass(asset_id),
        "glass_step": lambda: build_glass(asset_id, stepped=True),
        "commercial": lambda: build_commercial(asset_id),
        "commercial_arcade": lambda: build_commercial(asset_id, arcade=True),
        "far_city_a": lambda: build_far_city(asset_id),
        "far_city_b": lambda: build_far_city(asset_id, second=True),
        "landmark": lambda: build_landmark(asset_id),
        "streetlamp": lambda: build_streetlamp(asset_id),
        "near_pier": lambda: build_near_pier(asset_id),
        "near_eave": lambda: build_near_eave(asset_id),
    }
    if asset_id not in builders:
        raise ValueError("未知建筑资产：" + str(asset_id))
    return builders[asset_id]()

