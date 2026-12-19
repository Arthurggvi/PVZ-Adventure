## 矩形弹体连续几何查询；广查不漏密集受击框，窄查按首次真实接触排序。回旋镖默认十像素方形。
extends RefCounted
class_name BloomerangFlightQuery

## 沿用弹体场景的十像素方形受击范围，不随美术旋转改变命中宽度。
const HALF_SIZE: float = 5.0
## 固定次数的接触比例二分，不使用可能无法结束的逼近循环。
const CONTACT_STEPS: int = 16

## 连续扫掠的原始矩形，供形状间运动检测使用。
var _probe := RectangleShape2D.new()
## 线段两端矩形的凸包，用于物理空间广查候选。
var _sweep := ConvexPolygonShape2D.new()
## 借用通用完整查询的几何配置，不触发爆炸伤害或表现。
var _profile := CombatExplosionProfile.new()
## 接镖枪口的半像素接触点，返回实际扫掠接触而不是仅比较横坐标。
var _catch_point: CircleShape2D

## [param size] 为弹种真实世界矩形尺寸；默认保持回旋镖原有尺寸。
## 每枚弹独享几何资源，避免并发查询互相修改共享形状。
func _init(size: Vector2 = Vector2.ONE * HALF_SIZE * 2.0) -> void:
	_probe.size = size
	_profile.shape = _sweep

## 将 [param node] 当前视口经画布逆变换映射到世界边界，每帧读取以跟随镜头变化。
static func screen_rect(node: Node2D) -> Rect2:
	return node.get_canvas_transform().affine_inverse() * node.get_viewport_rect()

## 返回 [param slope] 在 [param world_x] 的公共高度；平地或已移除坡面返回零。
static func height_at(slope: MainGameSlope, world_x: float) -> float:
	return slope.get_all_slope_y(world_x) if is_instance_valid(slope) else 0.0

## 将 [param start] 至 [param finish] 按 [param slope] 折点拆成真实直线段。
## [param level_y] 是扣除坡面高度后的固定飞行高度。
static func path_points(start: Vector2, finish: Vector2,
		slope: MainGameSlope, level_y: float) -> Array[Vector2]:
	var breaks: Array[float] = [] # 只保存本次有限路径内部的斜面起止点。
	if is_instance_valid(slope):
		for part: Slope in slope.all_slopes: # 防止低帧率一步越过屋顶坡折时抄近路。
			if not is_instance_valid(part):
				continue
			for boundary: float in [part.slope_global_pos_x_range.x, part.slope_global_pos_x_range.y]: # 当前斜面的两个折点。
				if boundary > minf(start.x, finish.x) and boundary < maxf(start.x, finish.x) \
						and not breaks.has(boundary):
					breaks.append(boundary)
	breaks.sort()
	if finish.x < start.x:
		breaks.reverse()
	var points: Array[Vector2] = [start] # 顺序就是实际飞行顺序。
	for boundary: float in breaks: # 每个折点使用相同高度权威，避免扫描和显示的弹道分叉。
		points.append(Vector2(boundary, level_y + height_at(slope, boundary)))
	points.append(finish)
	return points

## 广查 [param node] 世界中的 [param start] 至 [param finish]，只取 [param mask] 指定受击层。
func areas(node: Node2D, start: Vector2, finish: Vector2, mask: int) -> Array[Area2D]:
	var motion: Vector2 = finish - start # 凸包以起点为局部原点，保留大世界坐标精度。
	var half: Vector2 = _probe.size * 0.5 # 广查与精确形状使用同一弹种尺寸。
	var corners := PackedVector2Array() # 两端原始矩形的八个顶点，生成精确的扫掠体积。
	for corner: Vector2 in [Vector2(-half.x, -half.y), Vector2(half.x, -half.y),
			Vector2(half.x, half.y), Vector2(-half.x, half.y)]:
		corners.append(corner)
		corners.append(corner + motion)
	_sweep.set_point_cloud(corners)
	_profile.collision_mask = mask
	return CombatExplosion.query_areas(node.get_world_2d().direct_space_state, _profile, start)

## 返回 [param node] 从 [param start] 至 [param finish] 在 [param mask] 中的有序接触。
## [param already_hit_ids] 为本程已受击的角色实例 ID，这些角色无需再次做高成本的窄相检测。
## [param accept_area] 可在窄查前筛掉不属于弹种的候选；[param known_area] 允许已锁定的实时几何加入广查快照。
## 每项含 area 与 fraction；使用形状边缘而非角色中心排序，僵王大受击框也遵守实际先后。
func contacts(node: Node2D, start: Vector2, finish: Vector2, mask: int,
		already_hit_ids: Dictionary[int, bool] = {}, accept_area: Callable = Callable(),
		known_area: Area2D = null) -> Array[Dictionary]:
	var result: Array[Dictionary] = [] # 该线段的实际接触候选，伤害资格由弹体逐项复核。
	var seen: Dictionary[int, bool] = {} # 同一 Area 的多个形状只窄查一次。
	var candidates: Array[Area2D] = areas(node, start, finish, mask) # 原物理空间广查。
	if is_instance_valid(known_area):
		candidates.append(known_area)
	for area: Area2D in candidates: # 广查只给候选，不提前消耗穿透次数。
		if not is_instance_valid(area) or area.is_queued_for_deletion() or seen.has(area.get_instance_id()):
			continue
		seen[area.get_instance_id()] = true
		if (area.collision_layer & mask) == 0 or (is_instance_valid(area.owner) and already_hit_ids.has(area.owner.get_instance_id())):
			continue # 层已改变或本程已命中，不再窄查。
		if accept_area.is_valid() and not bool(accept_area.call(area)):
			continue
		var fraction: float = area_fraction(area, start, finish) # 首次进入真实形状的路径比例。
		if is_finite(fraction):
			result.append({"area": area, "fraction": fraction})
	# a、b 是两个已经窄查的接触；完全同时的形状以实例身份固定顺序。
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.area.get_instance_id() < b.area.get_instance_id() if a.fraction == b.fraction \
			else a.fraction < b.fraction)
	return result

## 检查 [param area] 是否仍真实横穿 [param points] 描述的完整折线路径。
## 用于复用已验证的前方目标，失效或移出路线时由发射弹重新扫描全部目标。
func area_intersects_path(area: Area2D, points: Array[Vector2]) -> bool:
	for index: int in range(points.size() - 1): # 与正式逐段扫描使用相同的坡面路径。
		if is_finite(area_fraction(area, points[index], points[index + 1])):
			return true
	return false

## 返回 [param area] 在 [param start] 至 [param finish] 上的最早接触比例，无接触为 INF。
func area_fraction(area: Area2D, start: Vector2, finish: Vector2) -> float:
	if not is_instance_valid(area) or area.is_queued_for_deletion():
		return INF
	var first: float = INF # 多形状 Area 只取最早的真实接触。
	var half: Vector2 = _probe.size * 0.5 # 真实矩形扫掠的外包范围，仅用于排除严格分离的目标。
	var sweep_bounds := Rect2(start.min(finish) - half, (finish - start).abs() + _probe.size).grow(0.001)
	for owner_id: int in area.get_shape_owners(): # 读取当前形状变换，支持身体位移与镜像。
		if area.is_shape_owner_disabled(owner_id):
			continue
		var transform: Transform2D = area.global_transform * area.shape_owner_get_transform(owner_id) # 形状世界变换。
		for index: int in range(area.shape_owner_get_shape_count(owner_id)): # 同一区域可能有多个实体形状。
			var shape: Shape2D = area.shape_owner_get_shape(owner_id, index) # 已知锁定目标可能远离本步轨迹。
			if shape == null:
				continue
			var bounds: Rect2 = transform * shape.get_rect() # 有限形状才可安全粗筛；未知边界保留原查询。
			if not shape is WorldBoundaryShape2D and bounds.has_area() and bounds.position.is_finite() and bounds.size.is_finite() \
					and not sweep_bounds.intersects(bounds, true):
				continue
			first = minf(first, _shape_fraction(shape, transform, start, finish))
	return first

## 用 [param point] 的当前世界坐标检查 [param start] 至 [param finish] 是否真实接触接镖点。
func marker_fraction(point: Vector2, start: Vector2, finish: Vector2) -> float:
	if _catch_point == null:
		_catch_point = CircleShape2D.new()
		_catch_point.radius = 0.5
	return _shape_fraction(_catch_point, Transform2D(0.0, point), start, finish)

## 求 [param shape] 在 [param transform] 处与 [param start] 至 [param finish] 的首次接触。
## 固定上界二分只查询前缀扫掠，先检测出生重叠，避免把宽僵王的中心当命中点。
func _shape_fraction(shape: Shape2D, transform: Transform2D, start: Vector2, finish: Vector2) -> float:
	if shape == null:
		return INF
	var origin := Transform2D(0.0, start) # 矩形碰撞体不跟随美术旋转。
	var motion: Vector2 = finish - start # 当前真实直线路径，不使用母镖尚未走完的路径。
	if _probe.collide(origin, shape, transform):
		return 0.0
	if not _probe.collide_with_motion(origin, motion, shape, transform, Vector2.ZERO):
		return INF
	var lower: float = 0.0 # 已确认尚未接触的前缀。
	var upper: float = 1.0 # 已确认包含首次接触的前缀。
	for _step: int in range(CONTACT_STEPS): # 次数固定，最差大步长下也不会挂起物理帧。
		var middle: float = (lower + upper) * 0.5 # 当前二分前缀比例。
		if _probe.collide_with_motion(origin, motion * middle, shape, transform, Vector2.ZERO):
			upper = middle
		else:
			lower = middle
	return upper
