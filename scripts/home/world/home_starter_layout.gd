
## 起始小屋的米制平面坐标。所有可扩建模块独立连接至初始房间。
extends RefCounted
class_name HomeStarterLayout

## 初始房间永久身份，既有家具坐标始终相对此房间。
const LIVING_ID: StringName = &"living_room"
## 装修吸附间距（米）；居民寻路独立使用旧的四分之一米精度。
const GRID := 0.05
## 台面小物件独立使用 1cm 格点，避免狭窄平面因地面网格错位无合法中心。
const SURFACE_GRID := 0.01
## V8 台面坐标使用地坪 5cm 格点；迁移倍率为 5。
const SURFACE_GRID_SCALE := 5
## 第七版及之前的持久格点、以及居民导航的原始间距。
const LEGACY_GRID := 0.25
## 从旧格点迁移到当前整数格点的精确倍率。
const GRID_SCALE := 5
## 初始客厅的基准范围，内饰与家具不突破这条结构边界。
const LIVING_FOOTPRINT := Rect2(-3.0, -3.0, 6.0, 6.0)
## 地面扩建的建筑占地，XY 分别对应 XZ。门洞中心统一以墙外沿为对接面。
const EXTENSIONS := {
	&"living_wing": {"bounds": Rect2(-6.0, -3.0, 3.0, 6.0), "point": Vector3(-3.0, 0.0, 0.91),
		"outward": Vector3.LEFT, "wall": &"WallLeft", "infill": "LivingWing"},
	&"kitchen_dining": {"bounds": Rect2(3.0, -3.0, 4.0, 6.0), "point": Vector3(3.0, 0.0, -0.57),
		"outward": Vector3.RIGHT, "wall": &"WallRight", "infill": "Kitchen"},
	&"bedroom": {"bounds": Rect2(-3.0, -7.0, 4.0, 4.0), "point": Vector3(-1.86, 0.0, -3.0),
		"outward": Vector3.FORWARD, "wall": &"WallBack", "infill": "Bedroom"},
	&"bathroom": {"bounds": Rect2(1.0, -7.0, 2.0, 4.0), "point": Vector3(1.93, 0.0, -3.0),
		"outward": Vector3.FORWARD, "wall": &"WallBack", "infill": "Bath"},
}
## 二层标高由 [member ATTIC_LANDING] 定义。
const ATTIC_FOOTPRINT := Rect2(-2.8, -2.9, 5.6, 5.8)
## 与 interior_modules.py 的屋脊 2.77m、膝墙 1.96m 和半跨 2.74m 同源。
## 从屋脊扣除 7cm 木椽净空，房间高度沿 Z 坡降。
const ATTIC_RIDGE := 2.70
const ATTIC_SLOPE := (2.77 - 1.96) / 2.74
## 一楼吊装完成面，单位米。
const FLAT_CEILING := 3.16
## 卫生间共享隔墙在地坪左侧之外；使用两侧实际踢脚线之间的非对称净空。
const BATHROOM_CLEAR_FLOOR := Rect2(-.94, -1.62, 1.56, 3.24)
## 楼梯起步点与楼板开口保持在原客厅净空内。
const STAIR_FOOT := Vector3(0.10, 0.0, 1.95)
## 二层楼梯出口，单位米。
const ATTIC_LANDING := Vector3(0.10, 3.2, -2.16)
## 包含二层贯通的楼板开口、栏杆与出口转身区。
const ATTIC_STAIR_CLEARANCE := Rect2(-0.63, -2.58, 1.47, 4.62)
## 前门的实物门槛及入门净空；不是整间屋的导航预留。
const FRONT_ENTRY := Rect2(.64, 2.10, 1.44, .59)
## 仅在对应扩建开工或解锁后，保留真正的对接门槛。
const CONNECTORS := {
	&"living_wing": Rect2(-2.69, .27, .59, 1.28),
	&"kitchen_dining": Rect2(2.10, -1.21, .59, 1.28),
	&"bedroom": Rect2(-2.50, -2.69, 1.28, .59),
	&"bathroom": Rect2(1.29, -2.69, 1.28, .59),
}
## 直梯仅在阁楼施工或开放时存在；沿用原梯体安全包络。
const STRAIGHT_STAIR := Rect2(-.52, -2.12, 1.26, 4.54)
## 旋梯与落地平台的实际投影（保留转换回直梯前的事务校验）。
const SPIRAL_STAIR := Rect2(-.52, -2.12, 1.26, 2.55)

## 导航菜单中的房间身份与名称。
const ROOM_NAMES := {
	&"living_room": "客厅",
	&"living_wing": "起居室",
	&"kitchen_dining": "厨房餐厅",
	&"bedroom": "卧室",
	&"bathroom": "卫生间",
	&"attic": "阁楼",
}

## [param id] 为房间身份；未定义时返回空矩形。
static func footprint(id: StringName) -> Rect2:
	if id == LIVING_ID:
		return LIVING_FOOTPRINT
	if id == &"attic":
		return ATTIC_FOOTPRINT
	return EXTENSIONS[id].bounds if EXTENSIONS.has(id) else Rect2()

## 返回 [param id] 的室内地坪净空，使用相对于该房间中心的米制坐标。
static func interior_floor(id: StringName) -> Rect2:
	var outer := footprint(id) # 将建筑投影转换为以该房间为原点的室内区域。
	if not outer.has_area():
		return Rect2()
	var margin := .34 if id == &"attic" else .37 # 一楼踢脚线深入 0.363 米，阁楼保留旧存档格点。
	return BATHROOM_CLEAR_FLOOR if id == &"bathroom" else Rect2(-outer.size * .5, outer.size).grow(-margin)

## [param room] 在 [param z] 处的室内完成面净高，单位米。
static func ceiling_height(room: StringName, z: float) -> float:
	return ATTIC_RIDGE - ATTIC_SLOPE * absf(z) if room == &"attic" else FLAT_CEILING

## [param room] 中 [param box] 的实际实体是否进入斜顶；分件轮廓不会以高靠背覆盖低座面。
static func fits_headroom(room: StringName, box: AABB) -> bool:
	var edge := maxf(absf(box.position.z), absf(box.end.z)) # 坡面在最外侧位置最低。
	return box.end.y <= ceiling_height(room, edge) + .002

## [param point] 为房间内米制 XZ，逐轴吸附到 5 厘米装修网格。
static func snap(point: Vector2, supported := false) -> Vector2:
	var step := placement_grid(supported) # 仅承托物使用精细格点。
	return point.snapped(Vector2(step, step))

## [param supported] 决定持久化坐标精度，不影响居民寻路。
static func placement_grid(supported: bool) -> float:
	return SURFACE_GRID if supported else GRID

## 核对家具的落点。[param id] 为房间身份。[param point] 与 [param size] 为当地 XZ 中心和占地米数。
## [param quarter_turns] 为 90° 步数。[param occupied] 是同坐标系中既有家具占地。
static func can_place(id: StringName, point: Vector2, size: Vector2, quarter_turns: int,
		occupied: Array[Rect2] = []) -> bool:
	if not placement_issue(id, point, size, quarter_turns).is_empty():
		return false
	var candidate := placed_rect(point, size, quarter_turns) # 用同一个旋转包络比较已占位置。
	for area: Rect2 in occupied: # 装饰事务已按需求排除正在移动的件。
		if area.intersects(candidate):
			return false
	return true

## 检查 [param id] 的平面边界与动线。[param point]、[param size] 为局部米制，[param turns] 为 90° 步数。
## [param active_rooms] 是施工及已开放区域，[param spiral] 表示实际安装旋梯。
## 房间外返回 outside，实体门槛、楼梯或落脚区返回 passage，合法时返回空身份。
static func placement_issue(id: StringName, point: Vector2, size: Vector2, turns: int,
		active_rooms: Array = [], spiral := false) -> StringName:
	if not point.is_finite() or not size.is_finite() or size.x <= 0.0 or size.y <= 0.0 or not snap(point).is_equal_approx(point):
		return &"outside"
	var local := interior_floor(id) # 对齐真实墙脚内缘及浴室不对称的隔墙。
	if not local.has_area():
		return &"outside"
	var candidate := placed_rect(point, size, turns) # 以家具锚点为中心的占地。
	if not local.encloses(candidate):
		return &"outside"
	if id == &"attic" and ATTIC_STAIR_CLEARANCE.intersects(candidate):
		return &"passage"
	if id == LIVING_ID:
		if FRONT_ENTRY.intersects(candidate):
			return &"passage"
		for area: StringName in CONNECTORS: # 尚未开工的封墙不是通道。
			if String(area) in active_rooms and CONNECTORS[area].intersects(candidate):
				return &"passage"
		if "attic" in active_rooms and (SPIRAL_STAIR if spiral else STRAIGHT_STAIR).intersects(candidate):
			return &"passage"
	return &""

## 将 [param size] 按 [param turns] 旋转后计算以 [param point] 为中心的局部占地。
static func placed_rect(point: Vector2, size: Vector2, turns: int) -> Rect2:
	var rotated := size if posmod(turns, 2) == 0 else Vector2(size.y, size.x) # 直角更新宽深。
	return Rect2(point - rotated * .5, rotated)
