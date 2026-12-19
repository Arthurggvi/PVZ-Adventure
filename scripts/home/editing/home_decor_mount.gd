## 选择正式房间的墙面与吊装标高，沿用已有房间格点。
extends RefCounted

## 离线由源模型顶点求出的屋顶支撑函数，避免将整件家具压入斜顶。
const Profiles = preload("res://scripts/home/editing/home_decor_refined_profiles.gd")
## 已开放的客厅墙洞与其稳定扩建身份；其他门窗是真实永久开口。
const PORTALS := {0: {0: "bedroom", 1: "bathroom"}, 1: {1: "living_wing"}, 3: {0: "kitchen_dining"}}

## 本地正 Z 为模型正面，四个方向按原有四分之一圈旋转。
const WALL_NORMALS := [Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(-1, 0, 0)]
const WALL_NAMES := [&"WallBack", &"WallLeft", &"WallFront", &"WallRight"]
## 建筑件使用既有主客厅窗位与阁楼洞，模型坐标基于原结构。
const WINDOW_GRID := Vector2(-2.75, -1.0)
const STAIR_GRID := Vector2(0.0, -1.0)
## 不在临时展示的入口封墙上摆挂件。
const SIDES := {
	&"living_room": [0, 1, 2, 3],
	&"living_wing": [0, 1, 2],
	&"kitchen_dining": [0, 2, 3],
	&"bedroom": [0, 1, 3],
	&"bathroom": [0, 1, 3],
	&"attic": [0, 1, 2, 3],
}
## 门窗保留毫米级框边余量。坐标为沿墙切向的米数与地坪高度，沿用 starter_walls.py 和 interior_modules.py。
const OPENINGS := {
	&"living_room": {
		0: [Rect2(-2.47, 0, 1.24, 2.31), Rect2(1.31, 0, 1.24, 2.31)],
		1: [Rect2(-1.76, .98, 1.40, 1.31), Rect2(.28, 0, 1.26, 2.31)],
		2: [Rect2(-2.06, .99, 1.38, 1.28), Rect2(.61, 0, 1.46, 2.25)],
		3: [Rect2(-1.20, 0, 1.26, 2.31)],
	},
	&"living_wing": {1: [Rect2(-.39, .95, 1.60, 1.34)], 2: [Rect2(-.60, .99, 1.45, 1.30)]},
	&"kitchen_dining": {2: [Rect2(-1.24, 1.05, 1.54, 1.30)], 3: [Rect2(-2.35, 1.01, 1.36, 1.26)]},
	&"bedroom": {0: [Rect2(-.15, 1.13, 1.68, 1.32)]},
	&"bathroom": {0: [Rect2(-.52, 1.42, 1.04, .98)]},
	&"attic": {1: [Rect2(-.72, .88, 1.34, .98)], 3: [Rect2(-.62, .88, 1.34, .98)]},
}

## [param asset] 的安装类型。旧家具沿用空串代表地坪或台面。
static func kind(asset: StringName) -> StringName:
	return HomeDecorCatalog.ASSETS.get(asset, {}).get("mount", &"")

## 按 [param room] 的墙内侧与 [param turns] 调整 [param point] 的法向格点。
static func grid_wall_point(room: StringName, point: Vector2, asset: StringName, turns: int) -> Vector2:
	var position := local_point(room, point, asset, turns) # 实体模型贴墙，存档使用同一法线的最近格点。
	return HomeStarterLayout.snap(Vector2(position.x, position.z))

## 求 [param room] 中 [param asset] 在 [param point]、[param turns] 的实际装配坐标。
static func local_point(room: StringName, point: Vector2, asset: StringName, turns: int, legacy := false, revision := 10) -> Vector3:
	var data: Dictionary = HomeDecorCatalog.ASSETS.get(asset, {}) # 安装标高与包络随物品类型。
	var position := Vector3(point.x, 0.0, point.y) # 默认地坪上的模型根。
	match data.get("mount", &""):
		&"wall":
			var floor := HomeStarterLayout.interior_floor(room).grow(.048) # 回到灰泥完成面而非踢脚外沿。
			var reveal := float(data.size.y) * .5 + .004 # 背板刚好坐在墙面之内。
			match turns:
				0: position.z = floor.position.y + reveal
				1: position.x = floor.position.x + reveal
				2: position.z = floor.end.y - reveal
				3: position.x = floor.end.x - reveal
			position.y = float(data.get("mount_height", 1.05))
		&"ceiling":
			position.y = (2.70 if room == &"attic" else 3.16) - float(data.height) if legacy else HomeStarterLayout.ceiling_height(room, point.y) - float(data.height)
			if not legacy and revision >= 10 and room == &"attic" and Profiles.ROOF.has(asset):
				var coefficients := roof_coefficients(asset, turns, point.y) # 两半屋顶同时约束全部顶点。
				position.y = minf(HomeStarterLayout.ATTIC_RIDGE - coefficients.x + HomeStarterLayout.ATTIC_SLOPE * point.y,
						HomeStarterLayout.ATTIC_RIDGE - coefficients.y - HomeStarterLayout.ATTIC_SLOPE * point.y)
		&"window":
			position = Vector3(-2.84, .070 if asset == &"quartz_picture_window" else 1.002, -1.06)
		&"stairs":
			position = Vector3(.104, 0, -1.565) # 完整旋梯连同平台的包络中心。
	return position

## [param asset] 的屋顶支撑函数：[负坡截距修正, 正坡截距修正]，单位米。
static func roof_coefficients(asset: StringName, turns: int, z: float) -> Vector2:
	var profiles: Array = Profiles.ROOF[asset] # 普通吊灯保持垂直，天窗按屋面选择倾斜姿态。
	var row: Array = profiles[1 if profiles.size() == 2 and z >= 0.0 else 0][posmod(turns, 4)]
	return Vector2(row[0], row[1])

## [param room] 中实际安装朝向。天窗的底框沿坡面，吊灯、绿萝保持重力方向。
static func local_basis(room: StringName, point: Vector2, asset: StringName, turns: int, revision := 10) -> Basis:
	var yaw := Basis(Vector3.UP, float(turns) * PI * .5) # 仍使用原有四个离散朝向。
	if revision >= 10 and room == &"attic" and asset == &"skylight":
		var angle := atan(HomeStarterLayout.ATTIC_SLOPE) * (-1.0 if point.y < 0.0 else 1.0)
		return Basis(Vector3.RIGHT, angle) * yaw
	return yaw

## [param room]、[param asset]、[param turns] 的根部投影；射线在房间局部坐标。
## 斜顶按真正的安装支撑函数求交，回验每个候选确实属于当前姿态的根面。
static func project_ray(room: StringName, asset: StringName, turns: int,
		ray_origin: Vector3, ray_direction: Vector3) -> Variant:
	var mount := kind(asset) # 选择家具实际根部安装面。
	var base := local_point(room, Vector2.ZERO, asset, turns)
	if mount == &"wall":
		return Plane(WALL_NORMALS[turns], base).intersects_ray(ray_origin, ray_direction)
	if mount != &"ceiling" or room != &"attic":
		return Plane(Vector3.UP, base.y).intersects_ray(ray_origin, ray_direction)
	var nearest: Variant = null
	var distance := INF
	for tilt: float in ([-1.0, 1.0] if asset == &"skylight" else [0.0]):
		var coefficients := roof_coefficients(asset, turns, tilt)
		for side: float in [-1.0, 1.0]:
			var normal := Vector3(0., 1., side * HomeStarterLayout.ATTIC_SLOPE).normalized()
			var intercept := HomeStarterLayout.ATTIC_RIDGE - (coefficients.x if side < 0.0 else coefficients.y)
			var hit: Variant = Plane(normal, normal.y * intercept).intersects_ray(ray_origin, ray_direction)
			if not hit is Vector3 or (tilt != 0.0 and hit.z * tilt < 0.0):
				continue
			var root := local_point(room, Vector2(hit.x, hit.z), asset, turns)
			if absf(root.y - hit.y) > .0005: # 该半坡可能不是当前模型真正的限制面。
				continue
			var cost := ray_origin.distance_squared_to(hit)
			if cost < distance:
				nearest = hit
				distance = cost
	return nearest

## 校验 [param asset] 在 [param room]、[param point]、[param turns] 的安装面和门窗净空。
static func issue(room: StringName, point: Vector2, asset: StringName, turns: int, legacy := false, opened: Array = [], revision := 10) -> StringName:
	if not HomeStarterLayout.ROOM_NAMES.has(room) or not point.is_finite() or not HomeStarterLayout.snap(point).is_equal_approx(point):
		return &"outside"
	var bounds := HomeStarterLayout.interior_floor(room) # 吊装保持在当前顶面投影内。
	var data: Dictionary = HomeDecorCatalog.ASSETS[asset] # 调整后的实际包络，单位米。
	if data.mount == &"window":
		return &"" if room == &"living_room" and turns == 1 and point.is_equal_approx(WINDOW_GRID) else &"window"
	if data.mount == &"stairs":
		return &"" if room == &"living_room" and turns == 0 and point.is_equal_approx(STAIR_GRID) else &"stairs"
	var origin := local_point(room, point, asset, turns, legacy, revision) # 导入模型的底部坐标。
	if origin.y < .10:
		return &"outside"
	if data.mount == &"ceiling":
		var footprint := HomeStarterLayout.placed_rect(point, data.size, turns) # 普通吊灯保持垂直。
		if not legacy and revision >= 10 and room == &"attic" and asset == &"skylight":
			var local := AABB(Vector3(-data.size.x * .5, 0, -data.size.y * .5), Vector3(data.size.x, data.height, data.size.y))
			var fitted: AABB = Transform3D(local_basis(room, point, asset, turns, revision), origin) * local
			footprint = Rect2(fitted.position.x, fitted.position.z, fitted.size.x, fitted.size.z)
			if footprint.position.y < 0.0 and footprint.end.y > 0.0:
				return &"ceiling" # 刚性天窗不能横跨两片不同坡面的屋脊。
		elif room == &"attic" and absf(point.y) > .48:
			return &"ceiling"
		return &"" if bounds.encloses(footprint) else &"outside"
	if turns not in SIDES[room] or not grid_wall_point(room, point, asset, turns).is_equal_approx(point):
		return &"wall"
	var ceiling := 1.91 if room == &"attic" else 3.02 # 为顶角线保留空间。
	if origin.y + float(data.height) > ceiling:
		return &"wall"
	var tangent := origin.x if turns % 2 == 0 else origin.z # 沿可安装墙宽测距。
	var low := bounds.position.x if turns % 2 == 0 else bounds.position.y # 滑轨起点。
	var high := bounds.end.x if turns % 2 == 0 else bounds.end.y # 滑轨终点。
	var panel := Rect2(tangent - float(data.size.x) * .5, origin.y, data.size.x, data.height) # 墙面上的平面包络。
	if panel.position.x < low or panel.end.x > high:
		return &"wall"
	var openings: Array = OPENINGS.get(room, {}).get(turns, []) # 只对已存在的实际门窗留空。
	for index: int in openings.size():
		if not legacy and revision >= 10 and room == &"living_room":
			var portal: String = PORTALS.get(turns, {}).get(index, "")
			if not portal.is_empty() and portal not in opened:
				continue
		if panel.intersects(openings[index]):
			return &"opening"
	return &""
