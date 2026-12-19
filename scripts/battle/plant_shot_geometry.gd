## 移动平台的直射几何：保持原生水平弹道；实际射线不可达时才按真实受击点修正。
extends RefCounted

const Query = preload("res://scripts/battle/plant_target_query.gd")

## 只对声明可重新定向的固定直射武器、动态行投影棋盘生效。
static func uses_projection(game: MainGameManager) -> bool:
	return is_instance_valid(game) and game.board != null and game.board.uses_projected_combat_lanes()

## [param native] 是弹体容器局部方向。返回同一坐标系中的单位方向。
## 不创建追踪弹，不调整射程、速度、伤害、碰撞盒或逻辑行。
static func aim(weapon: AttackComponentBulletBase, origin: Vector2,
		native: Vector2, lane: int) -> Vector2:
	var game: MainGameManager = Global.main_game
	if not uses_projection(game) or not is_instance_valid(weapon.bullets) \
			or not is_instance_valid(weapon.owner) or not weapon.owner.phase_allows_aim() \
			or weapon.phase_charges_unbound() or absf(native.x) < 0.95 or absf(native.y) > 0.05:
		return native
	var forward: float = signf(native.x)
	var best_rect := Rect2()
	var best_distance: float = INF
	# 使用本次弹药实际行及当前状态掩码，不借用其他弹口或历史选敌缓存。
	for target: Character000Base in weapon.detect_component.active_lane_targets(lane, forward, weapon.can_attack_zombie_status):
		var rect: Rect2 = Query.bounds(target)
		if not rect.has_area():
			continue
		var edge: float = rect.position.x if forward > 0.0 else rect.end.x
		var distance: float = maxf(0.0, (edge - origin.x) * forward)
		if not Query.in_direction(rect, origin.x, forward, -1.0) or distance >= best_distance:
			continue
		best_distance = distance
		best_rect = rect
	if not best_rect.has_area():
		return native
	# 水平线已能接触受击区时保留原始弹道，不施加无意义的瞄准辅助。
	if origin.y >= best_rect.position.y and origin.y <= best_rect.end.y:
		return native
	var point: Vector2 = best_rect.get_center()
	# 对贴脸的宽目标使用炮口前方的真实受击区内部，而不是朝身后倒射。
	if (point.x - origin.x) * forward <= 0.0:
		point.x = lerpf(origin.x, best_rect.end.x if forward > 0.0 else best_rect.position.x, 0.5)
	if (point.x - origin.x) * forward <= 0.0:
		return native
	return (weapon.bullets.to_local(point) - weapon.bullets.to_local(origin)).normalized()
