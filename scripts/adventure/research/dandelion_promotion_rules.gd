## 单株出战转职配置：入树前累加，发出的种子只读同一份冻结规则。
extends RefCounted

## 未获得全行词条时只命中普通及跳跃目标。
const GROUND_STATES: int = 3
## 岚外岚同时覆盖空中目标，保持水下、地下免疫。
const AIR_STATES: int = 11
## 相邻行原版轮询顺序。
const LOCAL_OFFSETS: Array[int] = [0, 1, -1]
## 单次子轮可选择的不同敌人数量。
var targets: int = 1
## 每轮依次释放的子轮数。
var volleys: int = 1
## 一颗弹体可直接接触的不同敌人数量。
var contacts: int = 1
## 是否扩大索敌至所有开放行及空中单位。
var all_lanes: bool = false
## 是否在真实命中后施加灼烧。
var burn: bool = false
## 是否使用3×3溅射。
var wide: bool = false
## 是否在每次有效直接接触后分裂。
var split: bool = false
## 是否在真实命中后施加眩晕。
var stun: bool = false
## 当前轮询位置只由原株推进，不被弹体读取。
var cursor: int = 0

## 消费 [param event] 的单个冻结书目词条。
func install(event: Dictionary) -> void:
	match str(event.get("kind", "")):
		"dandelion_targets": targets += int(event.get("count", 0))
		"dandelion_volley": volleys += int(event.get("count", 0))
		"dandelion_pierce": contacts += int(event.get("count", 0))
		"dandelion_all_lanes": all_lanes = true
		"dandelion_burn": burn = true
		"dandelion_wide": wide = true
		"dandelion_split": split = true
		"dandelion_stun": stun = true

## 返回弹体和索敌共用的状态掩码。
func states() -> int:
	return AIR_STATES if all_lanes else GROUND_STATES

## [param plant] 的真实战场内选择本子轮不同敌人；普通路线仍按原版行轮询。
## 每个目标描述只保存实例ID与攻击行，不持有跨帧角色引用。
func select(plant: Plant000Base, game: MainGameManager, muzzle: Marker2D) -> Array[Dictionary]:
	var facing: float = signf(muzzle.global_transform.x.x) # 镜像地图使用实际朝向。
	var cell: Rect2 = plant.plant_cell.get_global_rect() # 包含正在啃食原株的合法目标。
	var front: float = cell.position.x if facing >= 0.0 else cell.end.x
	return select_at(game, plant.lane, front, facing)

## [param game] 的 [param source_lane]、[param front] 和 [param facing] 均可来自离手快照。
## 普通攻击与相位兑现共享轮询状态；不在黑白阶段提前锁定敌人。
func select_at(game: MainGameManager, source_lane: int, front: float, facing: float) -> Array[Dictionary]:
	var order: Array[int] = [] # 本行、下行、上行，然后远行。
	var manager: ZombieManager = game.zombie_manager
	for offset: int in LOCAL_OFFSETS:
		if manager.is_lane_open(source_lane + offset):
			order.append(source_lane + offset)
	if all_lanes:
		for distance: int in range(2, manager.all_zombie_rows.size()):
			for row: int in [source_lane + distance, source_lane - distance]:
				if manager.is_lane_open(row):
					order.append(row)
	var selected: Array[Dictionary] = []
	if order.is_empty():
		return selected
	var groups: Dictionary = {} # 行→同一行内按接近原株程度排列的候选。
	for enemy: Character000Base in game.plant_target_query.field_targets(game, states()): # 本株状态掩码独立于全场默认9。
		if not DetectComponent.matches_homing_target(enemy, states()):
			continue
		var point: Node2D = DetectComponent.homing_target_point(enemy) # 真实受击中心。
		if (point.global_position.x - front) * facing < 0.0:
			continue
		var row: int = enemy.lane # 僵王使用受击中心投影到真实行。
		if enemy is ZB000Base:
			row = manager.get_boss_lane_at_y(point.global_position.y + 30.0)
		if enemy is Zombie000Base and not order.has(row):
			for candidate: int in order: # 跨行目标允许覆盖原株的攻击行。
				if enemy.covers_attack_lane(candidate):
					row = candidate
					break
		if not order.has(row):
			continue
		var candidates: Array = groups.get(row, []) # 单行内按离发射点的距离排序。
		candidates.append({"id":enemy.get_instance_id(),"distance":absf(point.global_position.x-front)})
		groups[row] = candidates
	if targets > 1 or all_lanes:
		for row: int in groups: # 仅实际锁定分支需要对行内目标排序。
			groups[row].sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.distance) < float(b.distance))
	var start: int = posmod(cursor, order.size()) # 上次实际出手之后的下一行。
	var used: Dictionary[int, bool] = {} # 子轮内禁止重复锁定同一实体。
	for _pass_index: int in range(targets): # 优先跨行，只有同一行还有敌人时再次扫描。
		for step: int in range(order.size()): # 每次依次读取真实开放行。
			var index: int = (start + step) % order.size() # 此次轮询下标。
			var row: int = order[index] # 子弹实际攻击行。
			var candidates: Array = groups.get(row, []) # 空行不消耗发射名额。
			for candidate: Dictionary in candidates: # 找到尚未被本子轮锁定的敌人。
				var id: int = int(candidate.id) # 只冻结身份，不冻结敌人位置。
				if used.has(id):
					continue
				used[id] = true
				if selected.is_empty():
					cursor = (index + 1) % order.size()
				# 普通弹保留原生漂移；多目标或全行路线才真正锁定对象。
				selected.append({"row": row, "id": id if targets > 1 or all_lanes else 0})
				if selected.size() >= targets:
					return selected
				break
	return selected
