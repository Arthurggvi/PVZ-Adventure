## 登录候选中的历史剧情兼容。只解释已持久化的真实进度，绝不发奖、假造通关或改写已播对白。
extends RefCounted

const Progress = preload("res://scripts/adventure/tutorial/tutorial_progress.gd")

## 返回候选是否变化；调用方将此修改与正式登录迁移一起原子提交。
static func reconcile(state: AdventureState) -> bool:
	if state == null or not AdventureStageCatalog.has_wonderland_progress(state):
		return false
	var steps: Dictionary = state.tutorial_steps
	if steps.get(Progress.LEGACY_WONDERLAND_ROUTE, false):
		return false
	if steps.get(Progress.EDGAR_ESCAPE, false) and steps.get(Progress.WONDERLAND_ARRIVAL, false):
		return false
	steps[Progress.LEGACY_WONDERLAND_ROUTE] = true
	return true
