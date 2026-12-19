## 导入植物的命中表现锚点。只读实际受击几何，不参与攻击资格、碰撞或伤害结算。
extends RefCounted

const Query = preload("res://scripts/battle/plant_target_query.gd")

## [param point] 为弹体或武器的真实世界接触位置。受击框退役时保留已冻结的接触点。
static func contact(target: Character000Base, point: Vector2) -> Vector2:
	if not is_instance_valid(target):
		return point
	var rect: Rect2 = Query.bounds(target)
	if not rect.has_area():
		return point if point.is_finite() else target.global_position
	if not point.is_finite():
		return rect.get_center()
	# 向包围框内收少量边距，避免半透明冲击在可见身体轮廓外漂浮。
	var inset: Vector2 = rect.size * 0.12
	return Vector2(clampf(point.x,rect.position.x+inset.x,rect.end.x-inset.x),
		clampf(point.y,rect.position.y+inset.y,rect.end.y-inset.y))

## [param height_point] 是源动作刺尖的世界高度；逐个目标定位面向攻击者的实际接触侧。
static func melee_contact(target: Character000Base, height_point: Vector2, facing: float) -> Vector2:
	var rect: Rect2 = Query.bounds(target)
	if not rect.has_area():
		return contact(target,height_point)
	var x: float = rect.position.x + rect.size.x * (0.28 if facing >= 0.0 else 0.72)
	return contact(target,Vector2(x,height_point.y))
