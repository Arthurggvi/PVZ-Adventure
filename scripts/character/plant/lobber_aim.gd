## 一次投掷从起手到离手的瞄准记录。落点独立于目标寿命，原目标失效后不重新索敌。
extends RefCounted

## 与起手索敌共用的阵营、状态和受击资格。
const Query = preload("res://scripts/battle/plant_target_query.gd")

## 本弹的逻辑行，跨行投掷时每行独立保存。
var row: int
## 世界坐标落点。空行可暂存 [constant Vector2.INF]，由本轮其他行补齐。
var point: Vector2
## 跨动画帧只保存原目标身份，未锁敌的投掷为空。
var _target_ref: WeakRef

## 锁定 [param initial_row] 行和 [param target] 的受击点。无目标时使用 [param fallback]。
func _init(initial_row: int, target: Character000Base, fallback: Vector2 = Vector2.INF) -> void:
	row = initial_row
	point = fallback
	if target != null:
		_target_ref = weakref(target)
		point = target.hurt_box_component.global_position

## 离手时按 [param states] 复核原目标。已释放、离场或不再可受击时返回空，保留起手落点。
func resolve_target(states: int) -> Character000Base:
	if _target_ref == null:
		return null
	var target := _target_ref.get_ref() as Character000Base # 已释放的实体在进入强类型查询前解析为空。
	return target if target != null and Query.eligible(target, states) else null

## 追踪弹按 [param states] 复核目标并更新落点，返回交给弹道的实体。无行目标沿用原行。
func track(states: int) -> Character000Base:
	var target := resolve_target(states) # 位置、逻辑行与弹道绑定使用同一实例。
	if target != null:
		point = target.hurt_box_component.global_position
		if target.lane >= 0:
			row = target.lane
	return target
