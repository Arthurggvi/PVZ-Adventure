## 只持久化每三层选中的主题身份；重复次数、试炼来源与界面预览均由它推导。
extends RefCounted
class_name RiftThemeHistory

## [param state] 新Run。
static func initialize(state: RiftRunState) -> void:
	if state.rules.cycle!=null and state.rules.cycle.theme_catalog!=null:
		state.data["theme_history"]=[state.rules.cycle.initial_theme]

## [param state] 已提交局，[param id] 下轮主题；追加一次，不修改过去。
static func append(state: RiftRunState,id: String) -> void:
	if state.rules.cycle.theme_catalog!=null:
		state.data.theme_history.append(id)

## [param state] 当前局，[param id] 待进入主题；计入已有历史。
static func prior_visits(state: RiftRunState,id: String) -> int:
	return state.data.get("theme_history",[]).count(id)

## [param state] 当前局，[param floor_index] 试炼发生层。
static func at_floor(state: RiftRunState,floor_index: int) -> String:
	var history: Array=state.data.get("theme_history",[])
	return str(history[(floor_index-1)/3]) if not history.is_empty() and (floor_index-1)/3<history.size() else str(state.data.get("theme",""))

## [param state] 当前局；本轮复访次数不计当前访问。
static func current(state: RiftRunState) -> Dictionary:
	var cycle: RiftCycleRules=state.rules.cycle
	if cycle==null or cycle.theme_catalog==null:
		return {}
	return cycle.theme_catalog.projection(str(state.data.theme),maxi(0,prior_visits(state,str(state.data.theme))-1))

## [param state] 解码候选；逐次重建当时合法主题候选，不能伪造历史规避重复倍率。
static func validate(state: RiftRunState) -> bool:
	var rules: RiftCycleRules=state.rules.cycle
	if rules.theme_catalog==null:
		return not state.data.has("theme_history")
	var raw: Variant=state.data.get("theme_history")
	if not raw is Array or raw.size()!=1+(int(state.data.floor)-1)/3 or raw.is_empty() or raw[0]!=rules.initial_theme or raw.back()!=state.data.theme:
		return false
	var visited: Array=[rules.initial_theme]
	for index: int in range(1,raw.size()):
		if not raw[index] is String or not raw[index] in rules.theme_offers(str(visited.back()),int(state.data.seed),index*3,visited):
			return false
		visited.append(raw[index])
	state.data.theme_history=visited
	return true

## [param state] 当前主题选择阶段，[param id] 候选主题；显示实际复访代价。
static func label(state: RiftRunState,id: String) -> String:
	var cycle: RiftCycleRules=state.rules.cycle
	var caption: String=str(cycle.themes[id].label)
	if cycle.theme_catalog==null:
		return caption
	var visits: int=prior_visits(state,id)
	var plan: Dictionary=cycle.theme_catalog.projection(id,visits)
	return "%s · %d级 · 第%d次进入\n威胁×%.2f · Boss生命×%.2f · %s"%[caption,int(plan.rank),visits+1,float(plan.budget_factor),float(plan.boss_factor),cycle.bosses[cycle.themes[id].native_boss].label]
