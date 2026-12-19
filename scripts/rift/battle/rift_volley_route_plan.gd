## 全弹的弹口分配：先选确实存在可攻击目标的原生方向，再轮转分配有限弹药。
## 不创建替代瞄准、不增加弹量；原生检测、行索引和实际离手参数仍是权威。
extends RefCounted

const Query = preload("res://scripts/battle/plant_target_query.gd")

## [param base] 原生发射位；返回逻辑发射位索引，而非实际物理弹槽编号。
static func eligible_sites(attack: AttackComponentBulletBase,base: Dictionary) -> Array[int]:
	var sites: Array=base.emission_sites
	var result: Array[int]=[]
	if sites.is_empty():
		return result
	var distinct: Dictionary={}
	for logical: int in sites.size():
		var site: int=int(sites[logical])
		if distinct.has(site):
			continue
		distinct[site]=true
		result.append(logical)
	if result.size()==1:
		return result
	var active: Array[int]=[]
	var plant: Plant000Base=attack.owner as Plant000Base
	var game: MainGameManager=Global.main_game
	if plant==null or not is_instance_valid(game):
		return result
	var detector: DetectComponent=attack.detect_component
	var topology: String=str(base.get("topology",""))
	for logical: int in result:
		var site: int=int(sites[logical])
		if topology=="lanes":
			var lane: int=plant.lane+site-1
			# 边行折回本行由原生投影处理；有效方向排序时只计真实不同的行。
			if game.zombie_manager.is_lane_open(lane) and not detector.active_lane_targets(lane,1.0,attack.can_attack_zombie_status,true).is_empty():
				active.append(logical)
		elif detector.uses_active_scope():
			var facing: float=signf(detector.ray_area_direction[site].x)
			if not is_zero_approx(facing) and (not detector.active_lane_targets(plant.lane,facing,attack.can_attack_zombie_status,true).is_empty() or is_instance_valid(attack.reflected_target(site,attack.can_attack_zombie_status))):
				active.append(logical)
		elif _physical_target(detector,site,attack.can_attack_zombie_status):
			active.append(logical)
	# 若目标在离手瞬间离开检测范围，保留原生方向，不凭空改为追踪弹。
	return active if not active.is_empty() else result

## 原生物理检测（如普通杨桃）逐方向读取当前真实重叠，并复核阵营、相位与状态。
static func _physical_target(detector: DetectComponent,site: int,states: int) -> bool:
	if site<0 or site>=detector.all_ray_area.size():
		return false
	for area: Area2D in detector.all_ray_area[site].get_overlapping_areas():
		var target: Character000Base=area.owner as Character000Base
		if Query.eligible(target,states) and detector._judge_enemy_is_can_be_attack(target):
			return true
	return false

## [param count] 本轮实际装填弹药数；候选方向多于弹药时按请求序号轮换，避免固定饿死某一路。
static func assign(attack: AttackComponentBulletBase,base: Dictionary,count: int,serial: int) -> Array[int]:
	var result: Array[int]=[]
	var choices: Array[int]=eligible_sites(attack,base)
	if choices.is_empty():
		return result
	for index: int in count:
		result.append(choices[posmod(serial-1+index,choices.size())])
	return result
