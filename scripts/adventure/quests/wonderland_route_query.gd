## 任务导航的只读查询；从唯一关卡图回溯实际可执行入口，不修改进度。
extends RefCounted

## [param state] 对 [param number] 的目标阶段是否能在本次挑战中取得入场资格。
static func chapter_ready(state: AdventureState, number: int, kind: int) -> bool:
	if not AdventureStageCatalog.is_unlocked(number, state):
		return false
	if kind == StagePhaseDefinition.Kind.NORMAL:
		return true
	return kind == StagePhaseDefinition.Kind.NIGHTMARE and state != null and int(state.items.get(str(AdventureStageRegistry.key_id(number)), 0)) > 0

## 为 [param state] 的未完成关卡 [param number] 和 [param kind] 解析可执行节点。
## [param visited] 防止钥匙循环递归；只返回真实开放的普通入口及目标阶段提示。
static func chapter_destination(state: AdventureState, number: int, kind: int, visited: PackedStringArray = PackedStringArray()) -> Dictionary:
	var id: String = str(AdventureStageRegistry.stage_id(number)) # 目标稳定身份。
	if id.is_empty():
		return {}
	var identity: String = "%s/%d" % [id, kind] # 同关不同阶段分别查找。
	if identity in visited:
		return {}
	var trail: PackedStringArray = visited.duplicate() # 各候选路线独立防环。
	trail.append(identity)
	if chapter_ready(state, number, kind):
		var phase_hint: String = "噩梦（普通通关后用钥匙续战）" if kind == StagePhaseDefinition.Kind.NIGHTMARE else "普通" # 提示实际目标阶段及正式续战方式。
		return {"id": id, "hint": "%s·%s" % [AdventureStageRegistry.display_name(number), phase_hint]}
	if not AdventureStageRegistry.WONDERLAND.has_node(id):
		return {}
	if not AdventureStageCatalog.is_unlocked(number, state):
		for parent: String in AdventureStageRegistry.WONDERLAND.parents(id): # 任意可达前置。
			var route: Dictionary = chapter_destination(state, AdventureStageRegistry.number_for_id(parent), StagePhaseDefinition.Kind.NORMAL, trail)
			if not route.is_empty():
				return route
		return {}
	for source: Dictionary in AdventureStageRegistry.WONDERLAND.key_sources(id): # 当前缺钥匙，追溯真实产地。
		var source_kind: int = StagePhaseDefinition.Kind.NIGHTMARE if source.phase == "nightmare" else StagePhaseDefinition.Kind.NORMAL
		var source_number: int = AdventureStageRegistry.number_for_id(source.id) # 产地正式编号。
		var route: Dictionary = chapter_destination(state, source_number, source_kind, trail) # 循环内最先可执行的节点。
		if not route.is_empty():
			return route
	return {}
