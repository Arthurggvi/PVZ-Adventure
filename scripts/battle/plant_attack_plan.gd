## 单次真实弹道计划。候选只在规划时读取，不保存跨帧全局锁敌状态。
extends RefCounted

const Query = preload("res://scripts/battle/plant_target_query.gd")
const Geometry = preload("res://scripts/battle/plant_shot_geometry.gd")

var origin: Vector2
var lane: int
var states: int
var direction: Vector2
var entry_y: float = INF
var target: Character000Base

## 使用实际本次弹药状态，而非武器检测器的混合状态。
static func nearest_in_lane(game: MainGameManager, row: int, muzzle: Vector2, facing: float,
		mask: int, reach: float = -1.0) -> Character000Base:
	var best: Character000Base
	var distance: float = INF
	for candidate: Character000Base in game.plant_target_query.lane_targets(game,row,muzzle.x,facing,mask,reach):
		var rect: Rect2 = Query.bounds(candidate)
		var edge: float = rect.position.x if facing > 0.0 else rect.end.x
		var next: float = maxf(0.0,(edge-muzzle.x)*facing)
		if next < distance:
			best = candidate
			distance = next
	return best

## 轨道由当前炮口、目标行、真实受击区确定。普通棋盘保留旧的入行轨迹。
## 动态甲板允许同行及邻行从真实炮口收敛到可达受击轨道；不扩大攻击行。
static func lane_rail(game: MainGameManager, source_lane: int, row: int, muzzle: Vector2,
		native: Vector2, nominal_y: float, mask: int, can_aim: bool = true) -> RefCounted:
	var plan = new()
	plan.origin = muzzle
	plan.lane = row
	plan.states = mask
	plan.direction = native
	if can_aim and Geometry.uses_projection(game):
		plan.target = nearest_in_lane(game,row,muzzle,signf(native.x),mask)
	plan.entry_y = _entry_for_target(plan.target, source_lane, row, muzzle, nominal_y)
	return plan

## 只需实际入行高度的发射器使用此入口，避免每颗弹构造临时计划对象。
## [param game]、[param source_lane]、[param row] 为当前战场与行；[param muzzle]、[param native]、[param nominal_y] 为真实出射数据。
## [param mask] 为弹药受击掩码，[param can_aim] 为当前瞄准资格；INF 表示原生水平发射。
static func lane_entry_y(game: MainGameManager, source_lane: int, row: int, muzzle: Vector2,
		native: Vector2, nominal_y: float, mask: int, can_aim: bool = true) -> float:
	if not can_aim or not Geometry.uses_projection(game):
		return nominal_y if row != source_lane else INF
	var target: Character000Base = nearest_in_lane(game,row,muzzle,signf(native.x),mask) # 与完整计划共享真实目标选择。
	return _entry_for_target(target, source_lane, row, muzzle, nominal_y)

## [param target] 为当前轨道目标；缺失时依据 [param source_lane]、[param row]、[param nominal_y] 返回原生入行。
## [param muzzle] 为炮口位置，同行时无须改变高度则返回 INF。
static func _entry_for_target(target: Character000Base, source_lane: int, row: int, muzzle: Vector2, nominal_y: float) -> float:
	var fallback: float = nominal_y if row != source_lane else INF # 无目标时保留原入行轨迹。
	if not is_instance_valid(target):
		return fallback
	var rect: Rect2 = Query.bounds(target) # 当前真实受击区，而非缓存的目标位置。
	var rail: float = clampf(nominal_y,rect.position.y+minf(5.0,rect.size.y*0.5),rect.end.y-minf(5.0,rect.size.y*0.5))
	# 贴近边界的目标也沿真实碰撞盒内部飞行。静止棋盘不改变原始行为。
	return rail if not is_equal_approx(rail,muzzle.y) or row != source_lane else fallback

## 检查指定候选是否属于当前真实向前攻击行；调用者选择具体载荷而不是无条件并集。
static func lane_accepts(game: MainGameManager, target: Character000Base, row: int, muzzle: Vector2,
		facing: float, mask: int, reach: float = -1.0) -> bool:
	if not Query.eligible(target,mask) or not game.zombie_manager.is_lane_open(row):
		return false
	var rect: Rect2 = Query.bounds(target)
	if not Query.in_direction(rect,muzzle.x,facing,reach):
		return false
	if target is ZB000Base:
		return Query._covers_boss_row(game,row,rect)
	return target.lane == row or (target is Zombie000Base and target.covers_attack_lane(row))
