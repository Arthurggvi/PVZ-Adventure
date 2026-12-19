## 投手共享锁定：正常起手与胶片兑现使用同一行、状态和次要设施优先级。
extends RefCounted

const Query=preload("res://scripts/battle/plant_target_query.gd")
const Plan=preload("res://scripts/battle/plant_attack_plan.gd")

## [param scope] 由实际载荷声明，返回共享行索引的合法目标并去重。
static func candidates(game: MainGameManager,row: int,x: float,states: int,scope: int) -> Array[Character000Base]:
	if scope==Query.Scope.FIELD:
		return game.plant_target_query.field_targets(game,states)
	var result: Array[Character000Base]=game.plant_target_query.lane_targets(game,row,x,1.0,states)
	if scope==Query.Scope.NEIGHBOR_FORWARD:
		for side: int in [row-1,row+1]:
			for target: Character000Base in game.plant_target_query.lane_targets(game,side,x,1.0,states):
				if not result.has(target):
					result.append(target)
	return result

## [param targets] 已按实际攻击范围过滤；同行优先，次要设施不抢占主敌。
static func choose(game: MainGameManager,targets: Array[Character000Base],row: int,x: float,states: int) -> Character000Base:
	var best: Character000Base
	var rank: int=99
	var best_x: float=INF
	for reference: Variant in targets:
		if not is_instance_valid(reference) or not Query.eligible(reference,states):
			continue
		var target: Character000Base=reference
		var local: bool=Plan.lane_accepts(game,target,row,Vector2(x,0),1.0,states)
		var priority: int=(0 if local else 1)+(2 if target.is_in_group(&"lobber_secondary_targets") else 0)
		var at: float=target.hurt_box_component.global_position.x
		if priority<rank or (priority==rank and at<best_x):
			best=target
			rank=priority
			best_x=at
	return best

## [param target] 无固定行时沿用发射行。
static func target_row(target: Character000Base,fallback: int) -> int:
	return target.lane if is_instance_valid(target) and target.lane>=0 else fallback

## 无目标的原生投手仍向同行末格落下；不凭空攻击或扩大范围。
static func fallback(game: MainGameManager,row: int,origin: Vector2) -> Vector2:
	var cells: Array[PlantCell]=game.board.row_cells(row)
	return cells.back().get_spawn_global_position()+Vector2(0,-40) if not cells.is_empty() else origin+Vector2(160,0)
