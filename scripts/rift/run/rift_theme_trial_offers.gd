## 当前主题的试炼候选分层；已选历史的真正投影仍由 RiftTrialProjection 负责。
extends RefCounted
class_name RiftThemeTrialOffers

## [param cycle] 目录，[param seed_value] Run种子，[param floor_index] 当前层，[param context] 批次，
## [param pool] 已排除同周期重复的候选，[param history] 历史，[param theme] 取得时主题。
static func draw(cycle: RiftCycleRules,seed_value: int,floor_index: int,context: String,pool: Array,history: Array,theme: String) -> Array[String]:
	var common: Array=[]
	var featured: Array=[]
	for id: String in pool:
		var rule: Dictionary=cycle.trials[id]
		var owner: String=str(rule.get("theme",""))
		if _at_limit(cycle,id,history,floor_index):
			continue
		if owner.is_empty():
			common.append(id)
		elif floor_index>=3 and owner==theme:
			featured.append(id)
	var scope: String="trial:%d:%s"%[floor_index,context]
	var result: Array[String]=RiftOfferGenerator.unique_ids(seed_value,scope+":theme",featured,mini(2,featured.size()))
	var regular: Array[String]=RiftOfferGenerator.unique_ids(seed_value,scope+":common",common,mini(5-result.size(),common.size()))
	result.append_array(regular)
	# 通用池不足时允许多抽本主题合法试炼；不强制重复或抽取其他主题。
	if result.size()<5:
		for id: String in result:
			featured.erase(id)
		result.append_array(RiftOfferGenerator.unique_ids(seed_value,scope+":fill",featured,mini(5-result.size(),featured.size())))
	return result

## [param cycle] 目录，[param id] 候选，[param history] 历史，[param floor_index] 当前批次；
## 全局削弱达到边界后不再提供同机制。当前批次不改已冻结候选。
static func _at_limit(cycle: RiftCycleRules,id: String,history: Array,floor_index: int) -> bool:
	var rule: Dictionary=cycle.trials[id]
	if not rule.has("global_limit"):
		return false
	var field: String=str(rule.global_limit)
	var value: float=1.0 # 不假定未来同字段试炼拥有相同倍率。
	for record: Dictionary in history:
		var prior: Dictionary=cycle.trials[record.id]
		if int(record.floor)<floor_index and prior.get("global_limit","")==field:
			value*=float(prior[field])
	return value<=float(rule.limit)+0.000001 if float(rule[field])<1.0 else value>=float(rule.limit)-0.000001
