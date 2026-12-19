## Boss技能援军许可。读取原生存活列表，按同一威胁目录估计新增压力，不维护第二份敌军列表。
extends RefCounted
class_name RiftBossAidAdmission

## 本场冻结评分、试炼与允许的在场根实体压力。
var _catalog: RiftEnemyThreatCatalog
var _projection: RiftTrialProjection
var _limit: int

## [param catalog] 权威评分，[param projection] 实际试炼，[param limit] 基准技能在场预算。
func _init(catalog: RiftEnemyThreatCatalog,projection: RiftTrialProjection,limit: int) -> void:
	_catalog=catalog
	_projection=projection
	_limit=limit

## [param manager] 原生战场，[param species] 待生物种，[param tier] 实际等阶。
func allows(manager: ZombieManager,species: int,tier: StringName) -> bool:
	if _limit<=0:
		return true
	var next: int=_cost(species,str(tier),"") # 新召唤保守计入未确定防具。
	if next<0:
		return false
	var total: int=next
	for zombie: Zombie000Base in manager.all_zombies_1d:
		if not RiftEnemyArea.alive(zombie):
			continue
		var cost: int=_cost(int(zombie.zombie_type),str(zombie.adventure_tier_id),RiftEnemySpawnPlan.actual_form(zombie))
		if cost<0:
			return false
		total+=cost
		if total>_limit:
			return false
	return total<=_limit

## [param species] 原生身份，[param tier] 等阶，[param form] 实际出生形态。
func _cost(species: int,tier: String,form: String) -> int:
	var parts: Dictionary=RiftEnemyThreatValue.project(_catalog,species,"base" if tier.is_empty() else tier,form,_projection)
	# 新的原生子体也会进入真实存活列表；这里按本体+预付保守估价。
	return -1 if parts.is_empty() else RiftEnemyThreatValue.with_trial(_catalog,parts,species,form,_projection)
