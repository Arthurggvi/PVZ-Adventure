## 愈灵净化：复用公共植物负面效果门面和实际治疗入口，只发布真实净化和治疗结果。
extends CharacterSkillEffect

## [param rank] 级最多作用的独立植物数。
static func target_count(rank: int) -> int:
	return roundi(CharacterSkillRoster.rank_value(4.0, 12.0, rank))

## [param rank] 级恢复的最大生命比例。
static func heal_fraction(rank: int) -> float:
	return CharacterSkillRoster.rank_value(0.30, 0.60, rank)

## [param rank] 的真实效果说明。
func rank_description(rank: int) -> String:
	return "优先净化带有负面状态的植物，其次选择血量比例最低的受伤植物，最多%d株。移除其可净化负面效果并恢复自身最大生命的%s%%。" % [target_count(rank), String.num(heal_fraction(rank)*100.0, 2).trim_suffix(".0")]

## [param rank] 的成长指标。
func rank_metrics(rank: int) -> Dictionary[String, String]:
	return {"目标上限": str(target_count(rank)), "最大生命治疗": "%s%%" % String.num(heal_fraction(rank)*100.0, 2).trim_suffix(".0")}

## [param context] 必须属于当前合法战场。
func can_execute(context: CharacterSkillContext) -> bool:
	return context != null and context.is_active()

## 在 [param context] 只选取确实可净化或受伤的活株，多格单位由公共查询去重。
func execute(context: CharacterSkillContext) -> bool:
	if not can_execute(context):
		return false
	var candidates: Array[Dictionary] = [] # 每个候选只查询一次实际负面状态。
	for plant: Plant000Base in CharacterSkillTargetQuery.friendly_plants(context):
		if not is_instance_valid(plant) or plant.is_death or plant.is_queued_for_deletion() or plant.is_zombie_mode or not is_instance_valid(plant.hp_component):
			continue
		var hp: HpComponent = plant.hp_component # 原生本体生命，不含护甲。
		var afflicted: bool = AdventurePlantNegativeEffects.has_purgeable(plant)
		if afflicted or hp.curr_hp < hp.max_hp:
			candidates.append({"plant": plant, "afflicted": afflicted, "ratio": float(hp.curr_hp)/maxi(1,hp.max_hp), "id": plant.get_instance_id()})
	candidates.sort_custom(_prioritize)
	var affected: PackedInt64Array = [] # 实际结果供战场演出读取，不保留节点引用。
	var cleansed: PackedInt64Array = [] # 成功移除状态的实际目标。
	var limit: int = target_count(context.rank)
	for item: Dictionary in candidates:
		if affected.size() >= limit or not context.is_active():
			break
		var plant: Plant000Base = item.plant
		if not is_instance_valid(plant) or plant.is_death or plant.is_queued_for_deletion():
			continue
		var afflicted: bool = AdventurePlantNegativeEffects.has_purgeable(plant) # 同步回调后再次确认真实目标。
		if afflicted:
			AdventurePlantNegativeEffects.purge(plant, true)
			cleansed.append(item.id)
		var restored: int = plant.hp_component.heal(roundi(plant.hp_component.max_hp * heal_fraction(context.rank))) if is_instance_valid(plant) and not plant.is_death else 0
		if afflicted or restored > 0:
			affected.append(item.id)
	if affected.is_empty():
		return false
	context.game.character_skill_runtime.publish_plant_purification(context, affected, cleansed)
	return true

## 按负面状态、当前血量比例、稳定实例身份排序，避免浪费净化名额。
static func _prioritize(a: Dictionary, b: Dictionary) -> bool:
	if a.afflicted != b.afflicted:
		return a.afflicted
	if a.ratio != b.ratio:
		return a.ratio < b.ratio
	return a.id < b.id
