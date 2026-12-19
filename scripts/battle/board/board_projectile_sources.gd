## 棋盘独占的临时弹道轮廓；只保存世界几何，来源结束时独立撤销，不修改固定障碍。
extends RefCounted

## 单场同时活动的临时屏障上限，避免失控来源无限增加每弹查询成本。
const MAX_SOURCES: int = 16
## 单一轮廓只接受有限顶点；屏障矩形或四边形远低于此值。
const MAX_VERTICES: int = 32
## 来源实例ID到冻结的世界轮廓，不保留角色或特效节点。
var _outlines: Dictionary[int, PackedVector2Array] = {}
## 挂载或移动屏障时才重建的外包矩形。
var _bounds: Dictionary[int, Rect2] = {}
var _masks: Dictionary[int, int] = {}

## [param identity] 为来源实例ID，[param outline] 为世界闭合轮廓，最后一点不必重复首点。
## 非有限/退化/过大输入拒绝且保留该来源的旧轮廓；同源替换不影响其他来源。
func set_source(identity: int, outline: PackedVector2Array, blocking: int = AttackInteraction.PROJECTILE) -> bool:
	# RefCounted的ObjectID高位用于标记引用计数，GDScript有符号int可为负；仅0表示无效身份。
	if identity == 0 or outline.size() < 3 or outline.size() > MAX_VERTICES or blocking <= 0 or (blocking & ~AttackInteraction.ALL) != 0:
		return false
	if not _outlines.has(identity) and _outlines.size() >= MAX_SOURCES:
		return false
	var bounds: Rect2 = Rect2(outline[0], Vector2.ZERO) # 世界轮廓仅在来源改变时构建包围盒。
	for point: Vector2 in outline: # 校验所有实际世界顶点，避免NaN污染整场弹道。
		if not point.is_finite(): return false
		bounds = bounds.expand(point)
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0: return false
	_outlines[identity] = outline.duplicate()
	_bounds[identity] = bounds
	_masks[identity] = blocking
	return true

## [param identity] 仅撤销本来源；死亡/到期/离场重复通知均安全。
func clear_source(identity: int) -> void:
	_outlines.erase(identity); _bounds.erase(identity); _masks.erase(identity)

## 无活动来源时调用方可立即走原弹道，不构建射线矩形。
func has_sources() -> bool:
	return not _outlines.is_empty()

## [param start] 到 [param finish] 的连续世界线段返回最近阻挡，未命中为Vector2.INF。
## 起点在屏障内返回起点；高速跨越仍只结算最近一面，不做Area逐帧补偿。
func first_contact(start: Vector2, finish: Vector2, attack_mask: int = AttackInteraction.ALL) -> Vector2:
	if _outlines.is_empty() or not start.is_finite() or not finish.is_finite(): return Vector2.INF
	var trace: Rect2 = Rect2(start, finish - start).abs() # 双向和零长度段沿用同一广相排除。
	var nearest: Vector2 = Vector2.INF # 保留无命中与刚好终点命中的区别。
	var distance: float = INF # 从当前步起点的最短平方距离。
	for identity: int in _outlines: # 不分配keys/values临时数组，来源数量有界。
		if not AttackInteraction.blocks(_masks[identity], attack_mask) or not _bounds[identity].intersects(trace, true): continue
		var outline: PackedVector2Array = _outlines[identity] # 只读已有轮廓，不复制每弹数据。
		if Geometry2D.is_point_in_polygon(start, outline): return start
		for edge: int in outline.size(): # 首尾封闭，任意行和任意来向都检查。
			var contact: Variant = Geometry2D.segment_intersects_segment(start, finish,
				outline[edge], outline[(edge + 1) % outline.size()]) # 原生几何交点。
			if contact is Vector2:
				var offset: float = start.distance_squared_to(contact) # 所有来源共同比较最近接触。
				if offset < distance: nearest = contact; distance = offset
	return nearest

## 返回真实接触点[param point]所属临时来源；固定地形返回0，只在弹体最终退场时调用。
func source_at(point: Vector2, attack_mask: int = AttackInteraction.ALL) -> int:
	for identity: int in _outlines: # 同时活动来源有界，先用已有包围盒排除。
		if not AttackInteraction.blocks(_masks[identity], attack_mask) or not _bounds[identity].grow(0.1).has_point(point): continue
		var outline: PackedVector2Array = _outlines[identity] # 复用原世界轮廓，不创建碰撞代理。
		if Geometry2D.is_point_in_polygon(point, outline): return identity
		for edge: int in outline.size(): # 边界浮点误差不漏掉刚好接触的弹体。
			if Geometry2D.get_closest_point_to_segment(point, outline[edge], outline[(edge + 1) % outline.size()]).distance_squared_to(point) <= 0.01: return identity
	return 0
