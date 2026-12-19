## 可达的扇形子弹路线；只查询当前武器真正拥有的弹种、射程与出射方向。
extends RefCounted

const Query = preload("res://scripts/battle/plant_target_query.gd")
const NativeRange: float = 2000.0 # cactus 与长程孢子均继承原生弹体场景的 max_distance。
const ProbeRadius: float = 20.0 # 同上，原生无覆盖 CircleShape2D 的默认半径。

## [param probe] 为真实弹体碰撞形状。窄相使用运动扫掠，不以目标中心角度替代实际接触。
static func intersects(target: Character000Base, start: Vector2, finish: Vector2, probe: Shape2D) -> bool:
	if not is_instance_valid(target) or not is_instance_valid(target.hurt_box_component):
		return false
	var area: Area2D = target.hurt_box_component.hurt_box_real
	if not is_instance_valid(area):
		return false
	var pose := Transform2D(0.0, start)
	var motion: Vector2 = finish - start
	for id: int in area.get_shape_owners():
		if area.is_shape_owner_disabled(id):
			continue
		var other_pose: Transform2D = area.global_transform * area.shape_owner_get_transform(id)
		for i: int in area.shape_owner_get_shape_count(id):
			var shape: Shape2D = area.shape_owner_get_shape(id, i)
			if shape != null and probe.collide_with_motion(pose, motion, shape, other_pose, Vector2.ZERO):
				return true
	return false

## 线段与世界矩形的低成本宽相，用于避免每个空弹道都调用窄相。
static func entry_fraction(rect: Rect2, start: Vector2, finish: Vector2) -> float:
	var entry: float = 0.0
	var exit: float = 1.0
	var motion: Vector2 = finish - start
	for axis: int in range(2):
		if is_zero_approx(motion[axis]):
			if start[axis] < rect.position[axis] or start[axis] > rect.end[axis]:
				return INF
			continue
		var a: float = (rect.position[axis] - start[axis]) / motion[axis]
		var b: float = (rect.end[axis] - start[axis]) / motion[axis]
		entry = maxf(entry, minf(a,b))
		exit = minf(exit, maxf(a,b))
		if entry > exit:
			return INF
	return entry

## 给定方向的真实可用终点；地形先截断弹道，不能因地形后方目标获得开火资格。
static func end_at(game: MainGameManager, start: Vector2, direction: Vector2, reach: float, type_: int, lane: int = -1, include_roof: bool = true) -> Vector2:
	var finish: Vector2 = start + direction * reach
	return AttackPath.end_at(game, start, finish, lane, Global.bullet_registry.obstacle_mask_for_type(type_), include_roof)

## 高速返程弹按世界线段求第一处真实受击接触，不依赖登记顺序。
static func first_lane_contact(game: MainGameManager, start: Vector2, finish: Vector2,
		lane: int, states: int, probe: CircleShape2D) -> Dictionary:
	var radius: float = probe.radius
	var best: float = INF
	var chosen: Character000Base
	for target: Character000Base in game.plant_target_query.lane_targets(
			game, lane, start.x - radius, 1.0, states, maxf(0.0, finish.x - start.x) + radius * 2.0):
		var entry: float = entry_fraction(Query.bounds(target).grow(radius), start, finish)
		if not is_finite(entry) or entry > best:
			continue
		var low: float = 0.0
		var high: float = minf(1.0, best)
		if not intersects(target, start, start.lerp(finish, high), probe):
			continue
		# Refine only actual contacts, using the existing narrow-phase shape sweep.
		for _step: int in range(10):
			var mid: float = (low + high) * 0.5
			if intersects(target, start, start.lerp(finish, mid), probe):
				high = mid
			else:
				low = mid
		if high < best or (is_equal_approx(high, best) and
				(chosen == null or target.get_instance_id() < chosen.get_instance_id())):
			best = high
			chosen = target
	return {} if chosen == null else {"target": chosen, "point": start.lerp(finish, best)}

## 扩张AABB对扇区三个半平面的最大投影；不可能相交才剔除，真实碰撞仍由窄相确认。
static func fan_bounds(rect: Rect2, origin: Vector2, forward: Vector2, half_angle: float) -> bool:
	var center: Vector2 = rect.get_center()-origin
	var half: Vector2 = rect.size*0.5
	if center.dot(forward)+half.dot(forward.abs()) < 0.0:
		return false
	var side_a: Vector2 = forward.rotated(half_angle-PI*0.5)
	var side_b: Vector2 = forward.rotated(PI*0.5-half_angle)
	return center.dot(side_a)+half.dot(side_a.abs()) >= 0.0 \
		and center.dot(side_b)+half.dot(side_b.abs()) >= 0.0

## [param fixed_count] > 0 时只接受真实离散弹道；为 0 时允许扇区中任一实际方向。
## 返回可达目标与实际角度。随机散射只在原生攻击没有目标时使用一条合法射线。
static func fan(game: MainGameManager, origin: Vector2, forward: Vector2, states: int,
		half_angle: float, type_: int, fixed_count: int = 0) -> Dictionary:
	if not is_instance_valid(game) or game.board == null or forward.is_zero_approx():
		return {}
	var probe := CircleShape2D.new()
	probe.radius = ProbeRadius
	# 扇区不随目标变化；提前展开轴，避免在密集无目标查询内反复计算三角函数。
	var horizontal: bool = forward.y == 0.0
	var side_a: Vector2 = forward.rotated(half_angle-PI*0.5)
	var side_b: Vector2 = forward.rotated(PI*0.5-half_angle)
	var abs_forward: Vector2 = forward.abs()
	var abs_a: Vector2 = side_a.abs()
	var abs_b: Vector2 = side_b.abs()
	var directions := PackedVector2Array()
	var endpoints := PackedVector2Array()
	for index: int in range(fixed_count):
		var angle: float = lerpf(-half_angle, half_angle, float(index) / float(maxi(1,fixed_count-1)))
		var ray: Vector2 = forward.rotated(angle).normalized()
		directions.append(ray)
		endpoints.append(end_at(game,origin,ray,NativeRange,type_))
	for reference: Variant in game.plant_target_query.field(game):
		if not is_instance_valid(reference) or not is_instance_valid(reference.hurt_box_component):
			continue
		var target: Character000Base = reference
		var rect: Rect2 = Query.bounds(target)
		if not rect.has_area():
			continue
		# 水平扇区的背面是精确半平面；该分支不创建扩张矩形和三次点积。
		if horizontal and ((forward.x>0.0 and rect.end.x+ProbeRadius<origin.x) or
				(forward.x<0.0 and rect.position.x-ProbeRadius>origin.x)):
			continue
		var broad: Rect2 = rect.grow(ProbeRadius)
		var center: Vector2 = broad.get_center()-origin
		var half: Vector2 = broad.size*0.5
		if center.dot(forward)+half.dot(abs_forward)<0.0 \
				or center.dot(side_a)+half.dot(abs_a)<0.0 \
				or center.dot(side_b)+half.dot(abs_b)<0.0 or not Query.eligible(target,states):
			continue
		if fixed_count > 0:
			for index: int in directions.size():
				if is_finite(entry_fraction(broad,origin,endpoints[index])) and intersects(target,origin,endpoints[index],probe):
					return {"target":target,"direction":directions[index]}
		else:
			# 中心、四角和扇区边缘给出可达射线候选；每一条都必须通过真实受击形状。
			var points: Array[Vector2] = [rect.get_center(), rect.position, rect.end,
				Vector2(rect.end.x,rect.position.y),Vector2(rect.position.x,rect.end.y)]
			for point: Vector2 in points:
				var offset: Vector2 = point-origin
				if offset.length_squared() > (NativeRange+rect.size.length()+probe.radius)**2:
					continue
				var angle: float = clampf(forward.angle_to(offset),-half_angle,half_angle)
				var ray: Vector2 = forward.rotated(angle).normalized()
				if not is_finite(entry_fraction(broad,origin,origin+ray*NativeRange)):
					continue
				var finish: Vector2 = end_at(game,origin,ray,NativeRange,type_)
				if is_finite(entry_fraction(broad,origin,finish)) and intersects(target,origin,finish,probe):
					return {"target":target,"direction":ray}
	return {}
