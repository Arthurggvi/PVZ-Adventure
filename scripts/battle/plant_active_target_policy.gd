## 主动攻击范围的唯一查询策略。接触判定不经此层。
extends RefCounted

const Query = preload("res://scripts/battle/plant_target_query.gd")

## 正式战场身份，拒绝展示角色与其他场景。
static func game_for(detector: DetectComponent) -> MainGameManager:
	if detector.owner is MainGameManager:
		return detector.owner
	var game: MainGameManager = Global.main_game
	if detector.owner is Plant000Base and detector.owner.character_init_type == Character000Base.E_CharacterInitType.IsNorm \
			and is_instance_valid(game) and game.is_ancestor_of(detector.owner):
		return game
	return null

## 正反方向读取原生弹道，而不是默认所有射手朝右。
static func facing(detector: DetectComponent) -> float:
	if detector.ray_area_direction.is_empty():
		return 1.0
	return -1.0 if detector.ray_area_direction[0].x < 0.0 else 1.0

## 实际攻击行使用当前逻辑行，查询起点与有效状态由攻击者声明。
static func lane_targets(detector: DetectComponent, row: int, direction: float,
		states: int, first_only: bool) -> Array[Character000Base]:
	var game: MainGameManager = game_for(detector)
	var plant := detector.owner as Plant000Base
	if not is_instance_valid(game) or not is_instance_valid(plant) or not plant.phase_allows_aim():
		return []
	var mask: int = detector.can_attack_zombie_status if states < 0 else states & detector.can_attack_zombie_status
	return _lane_query(detector,game,plant,row,direction,mask,first_only)

## 已校验战场、相位与状态位后的行查询；普通单弹口直接进入共享行索引。
static func _lane_query(detector: DetectComponent, game: MainGameManager, plant: Plant000Base,
		row: int, direction: float, mask: int, first_only: bool) -> Array[Character000Base]:
	var reach: float = detector.active_reach # 原生或转职射程；负数为整行。
	var mouths: Array[Marker2D] = detector.active_linear_muzzles # 当前武器声明的真实炮口。
	if mouths.is_empty():
		return game.plant_target_query.lane_targets(game,row,plant.global_position.x,direction,mask,reach,first_only)
	# 出生碰撞宽相覆盖完整实际半径，不假定接触通知必定发生在首次移动之后。
	# 动画中的炮口可能继续移动；不能以单一采样步提前排除合法接触。
	var radius: float = detector.active_linear_radius
	if mouths.size()==1 and is_instance_valid(mouths[0]) and not detector.ray_area_direction.is_empty() \
			and detector.ray_area_direction[0].x*direction>0.0:
		return game.plant_target_query.lane_targets(game,row,mouths[0].global_position.x-direction*radius,direction,mask,
			reach+radius*2.0 if reach>=0.0 else reach,first_only)
	# 多弹口求同向并集，仍只查询一次行索引；反向头独立。
	var origin: float = INF if direction>0.0 else -INF # 所有同向炮口最靠后的横坐标。
	var edge: float = -origin # 所有同向炮口最远的横坐标。
	for index: int in mouths.size():
		if index>=detector.ray_area_direction.size() or detector.ray_area_direction[index].x*direction<=0.0:
			continue
		var muzzle: Marker2D = mouths[index] # 本次几何读取真实动画位置。
		if not is_instance_valid(muzzle):
			continue
		var x: float = muzzle.global_position.x # 世界横坐标。
		origin = minf(origin,x) if direction>0.0 else maxf(origin,x)
		edge = maxf(edge,x) if direction>0.0 else minf(edge,x)
	if not is_finite(origin):
		origin = plant.global_position.x
	else:
		if reach>=0.0:
			reach += absf(edge-origin)+radius*2.0
		origin -= direction*radius
	return game.plant_target_query.lane_targets(game,row,origin,direction,mask,reach,first_only)


## 扩展范围既用于开火许可，也用于实际锁定。先本行、再邻行，跨行对象只出现一次。
static func collect(detector: DetectComponent, first_only: bool, states: int) -> Array[Character000Base]:
	var result: Array[Character000Base] = []
	var game: MainGameManager = game_for(detector)
	if not is_instance_valid(game) or (detector.owner is Character000Base and not detector.owner.phase_allows_aim()):
		return result
	var mask: int = detector.can_attack_zombie_status if states < 0 else states & detector.can_attack_zombie_status
	if mask == 0:
		return result
	var filter: Callable = detector.active_candidate_filter
	var early: bool = first_only and not filter.is_valid()
	if detector.owner is MainGameManager or detector.active_scope == Query.Scope.FIELD:
		# 有载荷几何过滤器时直接短路共享名册，不先分配完整候选数组。
		if not filter.is_valid():
			return game.plant_target_query.field_targets(game, mask, first_only)
		for target: Variant in game.plant_target_query.field(game):
			if is_instance_valid(target) and Query.eligible(target,mask) and filter.call(target):
				result.append(target)
				if first_only:
					break
		return result
	var plant := detector.owner as Plant000Base
	if plant == null:
		return result
	var forward: float = facing(detector) # 原生首个方向。
	if detector.active_scope == Query.Scope.LANE_FORWARD and not filter.is_valid():
		return _lane_query(detector,game,plant,plant.lane,forward,mask,first_only)
	var rows: Array[int] = [plant.lane] # 仅跨行载荷需要临时数组。
	if detector.active_scope == Query.Scope.NEIGHBOR_FORWARD:
		rows.append_array([plant.lane - 1, plant.lane + 1])
	for row: int in rows:
		for target: Character000Base in _lane_query(detector,game,plant,row,forward,mask,early):
			if result.has(target) or (filter.is_valid() and not filter.call(target)):
				continue
			result.append(target)
			if first_only:
				return result
	if detector.active_scope == Query.Scope.LANE_BOTH:
		for target: Character000Base in _lane_query(detector,game,plant,plant.lane,-forward,mask,early):
			if result.has(target) or (filter.is_valid() and not filter.call(target)):
				continue
			result.append(target)
			if first_only:
				return result
	return result
