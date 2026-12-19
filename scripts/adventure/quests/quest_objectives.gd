## 以已保存的正常通关、背包与永久事实核对目标。
extends RefCounted

## 节点任务共用地图、入口与钥匙来源的可达查询。
const Route = preload("res://scripts/adventure/quests/wonderland_route_query.gd")

## [param state] 当前的存档事实是否可能推进已生效的 [param task]，仅用于跳过没有写入机会的轮询。
static func can_reconcile(state: AdventureState, task: Dictionary) -> bool:
	if task.has("collect_items") or task.has("stages") or task.has("evidence"):
		return true
	if task.has("fact"):
		return state.quests.facts.get(task.fact, false)
	return str(task.event).is_empty() or task.accept_history

## 根据 [param state] 及 [param record] 中可直接核实的事实判定 [param task]。
static func objective_met(state: AdventureState, task: Dictionary, record: Dictionary) -> bool:
	# 指定不可逆里程碑使用已结算证据；实时 Boss 退出事件不能抢先完成或漏记历史。
	if task.get("evidence", "") == "temple_doctor_defeated":
		return AdventureStageCatalog.temple_doctor_defeated(state)
	if task.has("stages"):
		var chapter: Dictionary = chapter_progress(state, task, false) # 周期核账不需要查找目标入口及钥匙来源。
		record.progress = chapter.current
		return chapter.done
	if task.has("fact"):
		return state.quests.facts.get(task.fact, false)
	if task.has("collect_items"):
		return int(record.progress) >= int(task.count)
	if str(task.event).is_empty():
		return state.player_level >= int(task.get("completion_level", 0))
	if not task.accept_history:
		return false
	if task.has("history_claim"):
		return state.claimed_rewards.get(task.history_claim, false) == true
	return task.event == "stage_cleared" and _was_stage_cleared(state, task.target)

## [param state] 的实际阶段通关证据；[param task] 可指定任取N个及必经节点。
## 仅在 [param with_route] 为真时查询下一站，优先可直接挑战的目标，其次回溯前置或真实钥匙来源。
static func chapter_progress(state: AdventureState, task: Dictionary, with_route: bool = true) -> Dictionary:
	var count := 0 # 每个节点最多计一次。
	var kind: int = int(task.get("stage_kind", StagePhaseDefinition.Kind.NORMAL)) # 旧章节默认普通。
	var required: Array = task.get("required_stages", []) # 必经节点须额外满足。
	var missing_required: Array[int] = [] # 未达成的必经节点优先引导。
	var pending: Array[int] = [] # 其余未完成候选。
	for index: int in task.stages: # 目录顺序仅用于打破同优先级，不决定解锁。
		var id: StringName = AdventureStageRegistry.stage_id(index) # 正式关卡身份。
		if id == &"":
			continue
		var clear: bool = AdventureStageCatalog.is_cleared(state, id, kind) # 只使用持久化通关事实。
		if clear and task.get("require_boss_clear", false):
			# 本版五个Boss关的噩梦均为必杀遭遇；正式清场与首通击杀资格共同作证。
			clear = bool(state.claimed_rewards.get("first_clear/%s.nightmare" % str(id), false))
		if clear:
			count += 1
		elif index in required:
			missing_required.append(index)
		elif with_route:
			pending.append(index)
	var done: bool = count >= int(task.count) and missing_required.is_empty() # 保留必经节点约束。
	var current: int = mini(count, int(task.count)) # 任取N个时不得显示超额计数。
	if not missing_required.is_empty():
		current = mini(current, int(task.count) - 1)
	var next: Dictionary = {} # 目标已达成时不再引导。
	if with_route and not done:
		var candidates: Array[int] = missing_required if not missing_required.is_empty() else pending # 优先必经节点。
		for index: int in candidates: # 已持有钥匙且开放者优先。
			if Route.chapter_ready(state, index, kind):
				next = Route.chapter_destination(state, index, kind)
				break
		if next.is_empty():
			for index: int in candidates: # 追溯未开放前置或缺少钥匙的来源。
				next = Route.chapter_destination(state, index, kind)
				if not next.is_empty():
					break
	return {"current": current, "done": done, "next_stage": str(next.get("id", "")), "next_hint": str(next.get("hint", ""))}

## 将 [param target_id] 中的关卡和阶段映射到 [param state] 的永久通关记录。
static func _was_stage_cleared(state: AdventureState, target_id: String) -> bool:
	var target: PackedStringArray = target_id.split("/") # 前段为关卡 ID，后段为阶段。
	if target.size() != 2:
		return false
	var stage_id := StringName(target[0]) # 使用与关卡目录一致的稳定身份。
	match target[1]:
		"normal":
			return AdventureStageCatalog.is_cleared(state, stage_id, StagePhaseDefinition.Kind.NORMAL)
		"nightmare":
			return AdventureStageCatalog.is_cleared(state, stage_id, StagePhaseDefinition.Kind.NIGHTMARE)
		"terminal":
			return AdventureStageCatalog.is_cleared(state, stage_id, StagePhaseDefinition.Kind.TERMINAL)
	return false

## 把 [param state] 的持有或使用证据记到 [param record]；[param goals] 映射物品 ID 到对应通关证据。
## 返回证据列表是否改变，即使新旧计数相同也需保存不同的物品身份。
static func update_collection(state: AdventureState, goals: Dictionary, record: Dictionary) -> bool:
	var previous: Array = record.get("collected_items", []) # 每种物品独立记录，后续消费不会丢掉进度。
	var collected: Array[String] = [] # 只计入当前目标中的物品，每种只计一次。
	for id: String in goals: # 目标值可为空，表示仅以库存或已记录的收集为证。
		var evidence: String = goals[id] # 兼容已经使用钥匙并通关相应阶段的存档。
		if id in previous or int(state.items.get(id, 0)) > 0 \
				or (not evidence.is_empty() and _was_stage_cleared(state, evidence)):
			collected.append(id)
	if collected != previous:
		record["collected_items"] = collected
		record.progress = collected.size()
		return true
	return false
