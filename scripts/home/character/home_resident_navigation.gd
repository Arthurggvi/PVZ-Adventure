## 以客厅地坪为统一米制坐标的居民寻路。只有直达路线受阻时才建立当前房间的小网格。
extends RefCounted

## 扣除肩宽的单侧通行余量，单位米。
const RADIUS := .24
## 站立的头顶高度，避开身体碰得到的桌面和墙挂件。
const HEIGHT := 1.21
## 绕过家具时沿用家装的四分之一米格点间距。
const CELL := HomeStarterLayout.LEGACY_GRID
## 阁楼开口及其三面栏杆的实物投影，负 Z 端留出上楼后的转身位置。
const STAIRWELL := Rect2(-.61, -1.69, 1.43, 3.72)
## 旋梯的平面轴心，同旋梯建模源件。
const SPIRAL_AXIS := Vector2(.104, -1.08)
## 旋梯踏面的十八级各转过 26 度，最后一级通往负 Z 侧的平台。
const TREADS := 18
## 最后一级出口的平面极角，单位弧度。
const SPIRAL_END := -1.32

## 当前家园的真实房间、连接口及家具集合。
var _world: HomeStarterWorld
## 统一坐标原点，包括二层和各扩建房的路径。
var _house: Node3D
## 当前房间中脚心可以达到的墙内范围。
var _floor: Rect2
## 当前地面相对客厅的高度，单位米。
var _height := 0.0
## 当前决策使用的地面障碍，每个包络已计入居民身高及半径。
var _obstacles: Array[AABB] = []
## 同一次同步决策的原始家具包络，用于座面及手臂接触校验。
var _slot_bounds: Dictionary[HomeInteractable, AABB] = {}
## 当前一次寻路决策的真实分件，用于手臂与视线判定。
var _slot_solids: Dictionary = {}
## 同一次决策里多个家具候选可复用的寻路网格。
var _grid: AStarGrid2D

## [param world] 提供已经装配的户型与实时家具姿态。
func _init(world: HomeStarterWorld) -> void:
	_world = world
	_house = world.room(HomeStarterLayout.LIVING_ID)

## 更新 [param id] 的地坪与实体；未观察的房间也沿用其实际布置。
func read_floor(id: StringName) -> void:
	var origin := _house.to_local(_world.room(id).global_position) # 地坪中心在统一坐标中的位置。
	_height = origin.y
	_floor = HomeStarterLayout.interior_floor(id).grow(-RADIUS)
	_floor.position += Vector2(origin.x, origin.z)
	_slot_bounds.clear()
	_slot_solids.clear()
	_obstacles = furniture_obstacles(id, true)
	_grid = null
	var structure := Rect2() # 楼下拦住台阶，楼上拦住开口与栏杆。
	if id == &"attic" or (id == HomeStarterLayout.LIVING_ID and _world.stair_style() == &"straight"):
		structure = STAIRWELL
	elif id == HomeStarterLayout.LIVING_ID and _world.stair_style() == &"spiral":
		structure = Rect2(SPIRAL_AXIS - Vector2.ONE * .51, Vector2.ONE * 1.02)
	if structure.has_area():
		structure = structure.grow(RADIUS)
		_obstacles.append(AABB(Vector3(structure.position.x, _height - .1, structure.position.y),
				Vector3(structure.size.x, .2, structure.size.y)))

## 返回 [param id] 中会与居民相交的包络。物理拖动后的旋转、高度和位置均来自场景实例。
func furniture_obstacles(id: StringName, record_slots := false) -> Array[AABB]:
	var result: Array[AABB] = [] # 每次路线决策及步行中的低频复查读取。
	var inverse := _house.global_transform.affine_inverse() # 同一批家具共享房间基准。
	for piece: HomeInteractable in _world.furnishings.room_pieces(id): # 搬起预览的原件已隐藏。
		if not piece.visible or piece.structure_proxy or HomeDecorCatalog.ASSETS[piece.definition.asset_id].get("rug", false):
			continue
		var transform := inverse * piece.global_transform # 保留游玩刚体的真实旋转。
		var bounds := _bounds(piece, inverse) # 粗包络只用于接近方向，不再替代实际分件。
		var solids: Array[AABB] = [] # 只有动作资格检查需要保留每个零件。
		var body_bounds := AABB() # 对身体高度内的实体合并，避免网格寻路负载按零件数扩大。
		var has_body := false
		for local: AABB in piece.definition.spatial_solids():
			var box := transform * local # 与实际物理代理使用同源轮廓。
			if record_slots:
				solids.append(box)
			if box.end.y < _height + .015 or box.position.y > _height + HEIGHT:
				continue
			body_bounds = body_bounds.merge(box) if has_body else box
			has_body = true
		if record_slots:
			_slot_bounds[piece] = bounds
			_slot_solids[piece] = solids
		if not has_body:
			continue
		body_bounds.position -= Vector3(RADIUS, HEIGHT, RADIUS)
		body_bounds.size += Vector3(RADIUS * 2.0, HEIGHT - .015, RADIUS * 2.0)
		result.append(body_bounds)
	return result

## 将 [param piece] 的实际尺寸转换到 [param inverse] 指定的建筑坐标。
static func _bounds(piece: HomeInteractable, inverse: Transform3D) -> AABB:
	var size := piece.definition.hit_size # 与家具自身的选取代理使用同一资产定义。
	return inverse * piece.global_transform * AABB(piece.definition.hit_center - size * .5, size)

## 判断 [param point] 是否可站立，范围取自最近一次 [method read_floor]。
func can_stand(point: Vector3) -> bool:
	if not _floor.has_point(Vector2(point.x, point.z)):
		return false
	for box: AABB in _obstacles: # 只看当前地坪的高度切面。
		if box.has_point(point):
			return false
	return true

## 检查 [param start] 至 [param goal] 会否穿过 [param boxes]。[param leaving] 允许从刚占据脚下的家具退出。
static func blocked(boxes: Array[AABB], start: Vector3, goal: Vector3, leaving := false) -> bool:
	for box: AABB in boxes: # 逐段精确相交，拐点之间也不会切进家具。
		if leaving and box.has_point(start):
			continue
		if box.intersects_segment(start, goal) != null:
			return true
	return false

## 为出生或装修后的 [param point] 查找最近的可达净空；没有合法位置时返回无穷坐标。
func nearest_clear(point: Vector3) -> Vector3:
	if can_stand(point):
		return point
	_prepare_grid()
	var best := Vector3.INF # 全屋第一次落脚或原地被新家具占用时才遍历这一小间房。
	var distance := INF # 当前最近合法地坪点的平方距离。
	for y: int in _grid.region.size.y: # 网格纵轴对应房间 Z。
		for x: int in _grid.region.size.x: # 能从旧落脚点直接走出重叠包络。
			var cell := Vector2i(x, y) # 当前静态寻路点。
			if _grid.is_point_solid(cell):
				continue
			var candidate := _point(cell) # 现有房间的真实地坪高度。
			var apart := candidate.distance_squared_to(point) # 只对更近的候选检查路径。
			if apart < distance and not blocked(_obstacles, point, candidate, true):
				best = candidate
				distance = apart
	return best

## 仅检查直达路线；自主短步不会接受绕路，因此无需初始化 A* 网格。
func can_walk_direct(start: Vector3, goal: Vector3) -> bool:
	return can_stand(goal) and not blocked(_obstacles, start, goal)

## 从 [param start] 在当前房间内走到 [param goal]。空路径表示墙面或家具阻断了行程。
func floor_path(start: Vector3, goal: Vector3) -> PackedVector3Array:
	if not can_stand(goal):
		return PackedVector3Array()
	if not blocked(_obstacles, start, goal):
		return PackedVector3Array([goal])
	_prepare_grid()
	var first := _nearby_cell(start) # 入口非格点时也须能真实走到第一步。
	var last := _nearby_cell(goal) # 终点靠近墙脚或摆件时选择无遮挡的相邻格。
	if first.x < 0 or last.x < 0:
		return PackedVector3Array()
	var cells := _grid.get_id_path(first, last) # 没有完整通路时保留原地。
	if cells.is_empty():
		return PackedVector3Array()
	var path := PackedVector3Array() # 去掉同一直线能看通的格点，步态不会沿格线抖动。
	var anchor := start # 上一个确定保留的拐点。
	var previous := _point(first) # 下个候选被挡时，前一个格点必在安全动线上。
	for cell: Vector2i in cells: # 引擎已排除穿越相邻实体的对角线。
		var next := _point(cell) # 转回脚底所在高度。
		if blocked(_obstacles, anchor, next):
			path.append(previous)
			anchor = previous
		previous = next
	if blocked(_obstacles, anchor, goal):
		path.append(previous)
	path.append(goal)
	return path

## 核实从已可达的 [param door] 到 [param piece] 的 [param slot] 之间有容身空间。
## [param kind] 为观看、拍打或浇水时，再核对眼睛或手与目标间是否被另一件家具挡住。
func can_use_slot(piece: HomeInteractable, kind: StringName, door: Vector3, slot: Dictionary) -> bool:
	var anchor := _house.to_local(slot.anchor) # 座面或互动脚点换到建筑坐标。
	var feet := Vector3(anchor.x, _height, anchor.z) # 就位过程中身体水平经过的位置。
	if not _floor.has_point(Vector2(feet.x, feet.z)):
		return false
	var target := _house.to_local(slot.target) # 屏幕、盆土或掌心要碰的表面。
	var sight := feet + Vector3.UP * .93 # 注视时从实际眼高检查；伸手时先在台沿外抬起掌或壶嘴。
	if kind != &"watch":
		sight.y = clampf(target.y + .07, feet.y + .68, feet.y + 1.22)
	for other: HomeInteractable in _slot_bounds: # 与本次 read_floor 使用同一帧的家具坐标。
		if other == piece:
			continue
		for box: AABB in _slot_solids[other]: # 手臂和视线按实物零件，而非整个柜体空气。
			var body := box.grow(.12) # 就位时肩膀稍收。
			body.position.y -= HEIGHT - .12
			body.size.y += HEIGHT - .15
			if body.has_point(feet) or body.intersects_segment(door, feet) != null:
				return false
			if kind in [&"watch", &"pat", &"water"] and box.intersects_segment(sight, target) != null:
				return false
	return true

## 找出 [param start] 能靠近真实 [param piece] 的一面；四边均遮挡时放弃互动。
func approach(start: Vector3, piece: HomeInteractable) -> PackedVector3Array:
	var box := _bounds(piece, _house.global_transform.affine_inverse()) # 家具临时移位也会改变接近点。
	if box.position.y > _height + HEIGHT or box.end.y < _height:
		return PackedVector3Array()
	var near_x := clampf(start.x, box.position.x, box.end.x) # 尽量朝向邻近的可触及边缘。
	var near_z := clampf(start.z, box.position.z, box.end.z) # 长桌也可以从近端停靠。
	var gap := RADIUS + .09 # 给触碰时的身体前倾留出距离。
	var sides: Array[Vector3] = [Vector3(box.position.x - gap, _height, near_z),
			Vector3(box.end.x + gap, _height, near_z), Vector3(near_x, _height, box.position.z - gap),
			Vector3(near_x, _height, box.end.z + gap)] # 优先从玩家实际放得下的一侧靠近。
	sides.sort_custom(func(a: Vector3, b: Vector3) -> bool: return start.distance_squared_to(a) < start.distance_squared_to(b))
	for side: Vector3 in sides: # 绕行只在直达被挡时请求引擎寻路。
		var path := floor_path(start, side) # 必须能走到家具旁才接纳这次互动。
		if not path.is_empty():
			return path
	return PackedVector3Array()

## 返回 [param point] 面前 [param piece] 包络上的最近点，供抵达时复核距离与朝向。
func contact(point: Vector3, piece: HomeInteractable) -> Vector3:
	var box := _bounds(piece, _house.global_transform.affine_inverse()) # 玩家可能在居民途中拖动了摆件。
	return point.clamp(box.position, box.end)

## 只为当前狭小房间生成可复用的避障格；同一决策中最多生成一次。
func _prepare_grid() -> void:
	if _grid != null:
		return
	_grid = AStarGrid2D.new()
	var count := Vector2i((_floor.size / CELL).floor()) + Vector2i.ONE # 两侧均保留可通行的中心格。
	_grid.region = Rect2i(Vector2i.ZERO, count)
	_grid.cell_size = Vector2.ONE * CELL
	_grid.offset = _floor.get_center() - Vector2(count - Vector2i.ONE) * CELL * .5
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	for box: AABB in _obstacles: # 与头顶以下相交的实体一次性标记为不可通行。
		if _height < box.position.y or _height > box.end.y:
			continue
		var low := Vector2i(((Vector2(box.position.x, box.position.z) - _grid.offset) / CELL).ceil()) # 包络内的首格。
		var high := Vector2i(((Vector2(box.end.x, box.end.z) - _grid.offset) / CELL).floor()) # 包络内的末格。
		var area := _grid.region.intersection(Rect2i(low, high - low + Vector2i.ONE)) # 只写入当前房间。
		if area.has_area():
			_grid.fill_solid_region(area)

## 将 [param cell] 投影回当前房间地面。
func _point(cell: Vector2i) -> Vector3:
	var planar := _grid.get_point_position(cell) # 米制 XZ，以客厅为原点。
	return Vector3(planar.x, _height, planar.y)

## 返回能与 [param point] 用直线接通的最近格点；负坐标代表附近被围住。
func _nearby_cell(point: Vector3) -> Vector2i:
	var center := Vector2i(((Vector2(point.x, point.z) - _grid.offset) / CELL).round()) # 脚下的最近格。
	var best := Vector2i(-1, -1) # 附近不存在同侧落点时放弃路线。
	var distance := INF # 比较真实房间坐标的平方距离。
	for y: int in range(center.y - 2, center.y + 3): # 狭窄角落允许连接到第二圈。
		for x: int in range(center.x - 2, center.x + 3): # 直线相交检查防止跨过薄家具。
			var cell := Vector2i(x, y) # 同一个网格内的连接候选。
			if not _grid.region.has_point(cell) or _grid.is_point_solid(cell):
				continue
			var spot := _point(cell) # 房间地坪上的实际落点。
			var apart := point.distance_squared_to(spot) # 仅比较更近的可见格点。
			if apart < distance and not blocked(_obstacles, point, spot):
				best = cell
				distance = apart
	return best

## 返回穿过 [param extension] 的实际门槛或楼梯路线。[param outward] 决定从客厅出发还是返回。
func passage(extension: StringName, outward: bool) -> PackedVector3Array:
	var path := PackedVector3Array() # 两端均延伸到房间内可正常寻路的地坪。
	if _world.room(extension) == null:
		return path
	if extension == &"attic":
		path = _stair_path()
	else:
		var door := _world.socket(extension) # 使用实际装配该扩建时对齐的接缝。
		var socket := _house.global_transform.affine_inverse() * door.global_transform # +Z 指向扩建房。
		var across := socket.basis.z.normalized() * .8 # 沿门洞法线走完两侧墙厚。
		path = PackedVector3Array([socket.origin - across, socket.origin, socket.origin + across])
	if not outward:
		path.reverse()
	return path

## 从楼下净空出发，沿已安装的实际踏板中心线走到二层落脚点。
func _stair_path() -> PackedVector3Array:
	var path := PackedVector3Array() # 所有点均以客厅完成地坪为基准。
	var landing := HomeStarterLayout.ATTIC_LANDING # 两款楼梯共用二层入口。
	var foot := HomeStarterLayout.STAIR_FOOT # 直梯第一级前沿。
	match _world.stair_style():
		&"straight":
			path.append(foot + Vector3.BACK * .40)
			path.append(foot)
			path.append(foot + Vector3(0, landing.y / TREADS, -.10))
			path.append(Vector3(foot.x, landing.y, -1.55))
		&"spiral":
			var turn := deg_to_rad(26.0) # 与源模型逐级旋转角相同。
			var start_angle := SPIRAL_END + turn * TREADS # 最底一级朝向入口的踏鼻。
			var start := Vector3(SPIRAL_AXIS.x + .30 * cos(start_angle), 0, SPIRAL_AXIS.y + .30 * sin(start_angle)) # 第一级中央的踏鼻。
			var forward := Vector3(sin(start_angle), 0, -cos(start_angle)) # 进梯后顺踏面切向转身。
			path.append(start - forward * .84)
			path.append(start)
			for i: int in TREADS: # 每一级取踏板中线，沿中心柱连续盘旋。
				var angle := start_angle - (i + .5) * turn # 当前踏板的中间方向。
				path.append(Vector3(SPIRAL_AXIS.x + .30 * cos(angle), landing.y * (i + 1) / TREADS,
						SPIRAL_AXIS.y + .30 * sin(angle)))
			path.append(Vector3(.19, landing.y, -1.58))
		_:
			return path
	path.append(landing)
	return path
