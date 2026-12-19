## 装修落点投影与初始位置搜索。只读取已解析占位，不创建实体或写盘。
extends RefCounted

## 5cm 初始落点以几何差分网格预筛，不逐点扫描家具。
const Search = preload("res://scripts/home/editing/home_decor_search.gd")

## [param room]、[param asset] 的最近合法初始点；落地和吊装使用几何索引，墙挂只搜索切向。
static func near_center(room: StringName, asset: StringName, turns: int, occupied: Dictionary,
		moving: String, opened: Array) -> Vector2:
	var mount := HomeDecorLayout.Mount.kind(asset) # 墙挂仅搜索切向。
	var preferred := Vector2(0., .43) # 默认预览中心。
	var direct := HomeStarterLayout.snap(preferred)
	if mount == &"wall":
		direct = HomeDecorLayout.Mount.grid_wall_point(room, direct, asset, turns)
	if HomeDecorLayout.issue(room, direct, asset, turns, occupied, moving, "", 0, opened).is_empty():
		return direct
	if mount.is_empty() or mount == &"ceiling":
		return Search.nearest(room, asset, turns, occupied, moving, opened, preferred)
	var best := Vector2.INF # 无合法墙挂点时保留手动预览。
	var distance := INF # 当前最佳中心距离平方。
	var grid := HomeStarterLayout.GRID # 墙挂同样使用新坐标精度。
	var half := (HomeStarterLayout.footprint(room).size * .5 / grid).floor()
	var horizontal := turns % 2 == 0 # 墙面切向轴。
	var limit := int(half.x if horizontal else half.y)
	for cell: int in range(-limit, limit + 1):
		var point := Vector2(cell * grid, 0.0) if horizontal else Vector2(0.0, cell * grid)
		point = HomeDecorLayout.Mount.grid_wall_point(room, point, asset, turns)
		var cost := point.distance_squared_to(preferred)
		if cost < distance and HomeDecorLayout.issue(room, point, asset, turns, occupied, moving, "", 0, opened).is_empty():
			best = point
			distance = cost
	return best

## [param screen] 投影到 [param room] 的实际安装面；不再用地面替代墙和吊装。
static func project_room(screen: Vector2, camera: Camera3D, world: HomeStarterWorld,
		room: StringName, asset: StringName, turns: int) -> Vector2:
	var base := room_origin(world, room) # 房间实体根。
	var ray := camera.project_ray_origin(screen) - base # 局部射线。
	var direction := camera.project_ray_normal(screen)
	var hit: Variant = HomeDecorLayout.Mount.project_ray(room, asset, turns, ray, direction)
	return Vector2(hit.x, hit.z) if hit is Vector3 else Vector2.INF

## [param screen] 的普通落地/吊装目标；[param offset] 是抓取时的局部位移。
## 各可见房间使用自己的真实安装面与建筑投影。
static func installation_at(screen: Vector2, camera: Camera3D, world: HomeStarterWorld, upstairs: bool,
		asset: StringName, turns: int, offset: Vector2) -> Dictionary:
	var result := {} # 最近的合法房间投影，不替代最终碰撞判定。
	var nearest := INF # 同层房间接缝按射线距离消除歧义。
	var eye := camera.project_ray_origin(screen)
	for room: StringName in HomeStarterLayout.ROOM_NAMES:
		if (room == &"attic") != upstairs or not world.room_in_view(room):
			continue
		var point := project_room(screen, camera, world, room, asset, turns) # 以目标安装面求交。
		if not point.is_finite():
			continue
		var center := point + offset # 保留抓取偏移。
		var footprint := HomeStarterLayout.footprint(room).size # 房间局部建筑范围。
		if not Rect2(-footprint * .5, footprint).has_point(center):
			continue
		var physical := HomeDecorLayout.Mount.local_point(room, point, asset, turns)
		var distance := eye.distance_squared_to(room_origin(world, room) + physical)
		if distance < nearest:
			nearest = distance
			result = {"room": room, "point": center}
	return result

## [param preferred] 是当前搬动目标；不可见时退回当前编辑房间，而非原家具房间。
static func wall_room(world: HomeStarterWorld, preferred: StringName, current: StringName) -> StringName:
	if world.room_in_view(preferred):
		return preferred
	return current if world.room_in_view(current) else &""

## [param screen] 所指的最近兼容承托面；[param offset] 是玩家抓取时保留的偏差。
## 仅查询当前可见房间与可支撑该物件的层板，落点碰撞由统一规则校验。
static func tabletop_at(screen: Vector2, camera: Camera3D, world: HomeStarterWorld, upstairs: bool,
		occupied: Dictionary, asset: StringName, turns: int, moving: String, offset: Vector2) -> Dictionary:
	var result := {} # 最近兼容承托面的候选。
	var nearest := INF # 射线实际距离的平方。
	var ray_origin := camera.project_ray_origin(screen) # 与地坪投影共用摄影机。
	var ray_direction := camera.project_ray_normal(screen) # 透视或正交投影方向。
	var blockers := {} # 首次有效层板候选才计算遮挡，之后所有候选共享。
	var traced := false
	for room: StringName in occupied:
		if not world.room_in_view(room) or (room == &"attic") != upstairs:
			continue
		var origin := room_origin(world, room) # 当前房间的正式世界坐标。
		for id: String in occupied[room]:
			if id == moving or not _visible_piece(world, id):
				continue
			var piece: Dictionary = occupied[room][id] # 候选承托者。
			if not piece.support.is_empty():
				continue
			for index: int in piece.surfaces.size():
				var top := HomeDecorLayout.Surfaces.resolve(piece, index) # 真实层板。
				if not HomeDecorLayout.Surfaces.fits(asset, turns, top):
					continue
				var hit: Variant = Plane(Vector3.UP, origin.y + float(top.height)).intersects_ray(ray_origin, ray_direction)
				if not hit is Vector3:
					continue
				var point := Vector2(hit.x - origin.x, hit.z - origin.z) # 局部 XZ。
				var distance := ray_origin.distance_squared_to(hit) # 仅最靠近视点的候选可选。
				if distance >= nearest or not top.rect.has_point(point):
					continue
				var fitted := HomeDecorLayout.Surfaces.fit_center(asset, turns, point + offset, top)
				if not fitted.is_finite():
					continue
				# 同一帧的可见实体射线只求一次；真实层板也会被所属家具的其他部件挡住。
				if not traced:
					blockers = _trace_blockers(world, upstairs, occupied, ray_origin, ray_direction, moving)
					traced = true
				if _occluded(blockers, id, piece.asset, sqrt(distance)):
					continue
				nearest = distance
				result = {"room": room, "point": fitted, "id": id, "surface": index}
	return result

## [param origin]、[param direction] 定义当前镜头射线。返回每件实体最前面的命中距离。
## 只查询已缓存的几何，不扫描模型顶点；[param moving] 及承托组不参与遮挡。
static func _trace_blockers(world: HomeStarterWorld, upstairs: bool, occupied: Dictionary,
		origin: Vector3, direction: Vector3, moving: String) -> Dictionary:
	var result := {} # 物件 ID 到最前方实物距离。
	var end := origin + direction * 150.0 # 家园镜头最远距离远小于该射线范围。
	for room: StringName in occupied:
		if not world.room_in_view(room) or (room == &"attic") != upstairs:
			continue
		var base := room_origin(world, room) # 房间局部几何。
		var local_origin := origin - base # 同一房间只转换一次射线。
		var local_end := end - base
		for id: String in occupied[room]:
			var piece: Dictionary = occupied[room][id] # 只考虑真实已摆、未拿起的家具。
			if id == moving or (not moving.is_empty() and piece.support == moving) or not _visible_piece(world, id):
				continue
			var nearest := INF # 分件中最靠近相机的实体。
			for solid: AABB in piece.ray_boxes:
				var hit: Variant = solid.intersects_segment(local_origin, local_end)
				if hit is Vector3:
					nearest = minf(nearest, local_origin.distance_to(hit))
			if nearest < INF:
				result[id] = nearest
	return result

## [param id] 对应的正式家具当前是否仍属于可选取的渲染集合。
## 与正式射线层共享可见性，收起的墙挂件不会在纯几何投影中形成隐形障碍。
static func _visible_piece(world: HomeStarterWorld, id: String) -> bool:
	var piece := world.furnishings.placed_piece(id) # 实际装配的稳定身份。
	if not is_instance_valid(piece) or not piece.surface_pickable():
		return false
	if piece.support_id.is_empty():
		return true
	var support := world.furnishings.placed_piece(piece.support_id) # 承托者裁切时一起移出可选集合。
	return is_instance_valid(support) and support.surface_pickable()

## [param blockers] 来自同一指针射线；[param support] 的实物层板允许真实的自遮挡。
## 无细分数据的承托家具只能使用完整包络，其内部不据此推断遮挡。
static func _occluded(blockers: Dictionary, support: String, asset: StringName, distance: float) -> bool:
	for id: String in blockers:
		if id == support and not HomeDecorLayout.Geometry.detailed(asset):
			continue
		if float(blockers[id]) < distance - .015:
			return true
	return false

## [param room] 没有地面空位时，为 [param asset] 寻找一个确有空间的承托面。
static func initial_surface(room: StringName, asset: StringName, turns: int, occupied: Dictionary,
		moving: String, opened: Array) -> Dictionary:
	var neighbors: Dictionary = occupied.get(room, {}) # 只搜索当前房间。
	for id: String in neighbors:
		if id == moving:
			continue
		var piece: Dictionary = neighbors[id] # 现存承托家具。
		for index: int in piece.surfaces.size():
			var top := HomeDecorLayout.Surfaces.resolve(piece, index) # 真实承托面。
			if not HomeDecorLayout.Surfaces.fits(asset, turns, top):
				continue
			var point := Search.nearest_surface(room, asset, turns, occupied, moving, opened, id, index, top)
			if point.is_finite():
				return {"point": point, "id": id, "surface": index}
	return {}

## [param room] 的完成地坪原点，和实体装配共享建筑坐标。
static func room_origin(world: HomeStarterWorld, room: StringName) -> Vector3:
	var node := world.room(room) # 真实已装配房间优先，避免跨房投影偏差。
	if is_instance_valid(node):
		return node.global_position
	var center := HomeStarterLayout.footprint(room).get_center() # 未挂载房间仅用于计划坐标。
	return world.to_global(Vector3(center.x, HomeStarterLayout.ATTIC_LANDING.y if room == &"attic" else 0.0, center.y))
