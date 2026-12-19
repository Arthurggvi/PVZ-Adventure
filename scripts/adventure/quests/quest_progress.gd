## 任务激活、历史检查点和事件计数。全部状态变更由调用方合并保存。
extends RefCounted

## 关卡与库存目标使用已持久化的事实。
const Objectives = preload("res://scripts/adventure/quests/quest_objectives.gd")
## 原领域事件的永久事实。
const History = preload("res://scripts/adventure/quests/quest_history.gd")
const StoryProgress = preload("res://scripts/adventure/tutorial/tutorial_progress.gd")

## 查询 [param id] 是否已完成；领奖后的任务仍满足前置条件。
static func completed(state: AdventureState, id: String) -> bool:
	return state.quests.records.get(id, {}).get("status", "") in ["complete", "claimed"]

## 查询 [param state] 中 [param id] 的奖励是否已成功提交；完成不等同领奖。
static func claimed(state: AdventureState, id: String) -> bool:
	return state.quests.records.get(id, {}).get("status", "") == "claimed"

## 检查 [param task] 的玩法资格；[param state] 非空时检验本档解锁，保留已有可领奖记录。
static func available(task: Dictionary, state: AdventureState = null) -> bool:
	if task.get("requires_wonderland", false) and state != null and not AdventureStageCatalog.wonderland_unlocked(state) and not completed(state, task.id):
		return false
	if task.get("requires_rift", false):
		# 解锁检查已经包含资源可用性；仅无档案和旧的已完成记录需要单独验资源。
		if state == null or completed(state, task.id):
			if not RiftModeAccess.has_content():
				return false
		elif not RiftModeAccess.is_unlocked(state):
			return false
	if task.get("requires_ladder", false):
		if state != null and not LadderEntry.is_unlocked(state) and not completed(state, task.id):
			return false
	return true

## 检查 [param state] 对 [param task] 的真实前置；已创建的旧主线记录不重新关闭。
static func eligible(state: AdventureState, task: Dictionary) -> bool:
	if not available(task, state):
		return false
	if task.has("requires_step") and not StoryProgress.story_resolved(state, task.requires_step):
		return false
	if task.has("entry_fact") and not state.quests.facts.get(task.entry_fact, false):
		return false
	if task.has("requires_feature") and not feature_unlocked(state, task.requires_feature):
		return false
	if task.get("promotion_goal", false) and not (state.quests.facts.get("four_stars", false) or state.quests.facts.get("promoted", false)):
		return false
	if task.get("crystal_goal", false) and not state.quests.facts.get("trained", false):
		var equipment := PlayerEquipmentService.new(state.equipment) # 资格与研究室使用同一装备查询。
		var has_character := false # 至少一名可用角色有晶石身份。
		for character: StringName in equipment.valid_owned_definition_ids(CharacterSkillRoster.CHARACTERS): # 已拥有且仍有效的角色。
			if not CharacterSkillRoster.crystal_id(character).is_empty():
				has_character = true
				break
		if not has_character:
			return false
	var checks: Array[bool] = [] # 未配置等级门槛时不加入恒真项，避免破坏 any 语义。
	if int(task.min_level) > 0:
		checks.append(state.player_level >= int(task.min_level))
	if task.has("required_normal_clear"):
		checks.append(AdventureStageCatalog.is_cleared(state, task.required_normal_clear, StagePhaseDefinition.Kind.NORMAL))
	for id: String in task.requires_completed: # 前置使用完成状态而非领取状态。
		checks.append(completed(state, id))
	for id: String in task.get("requires_claimed", []): # 领奖前置独立配置，保留原有完成与等级语义。
		checks.append(claimed(state, id))
	if checks.is_empty():
		return true
	return checks.has(true) if task.activation_mode == "any" else not checks.has(false)

## 为 [param state] 在 [param day] 刷新周期并按前置依赖收敛生效状态，返回是否修改了存档数据。
## 收集任务分别记录已找到的物品；历史通关补记须显式启用 accept_history。
static func synchronize(state: AdventureState, day: String) -> bool:
	var records: Dictionary = state.quests.records # 只跟踪本次写入，避免每秒深复制全部任务与历史事实。
	var dirty := false # 进度变化也需要存档，只有创建和完成才需要再检查前置。
	# 时钟不可用时保留日常原样，永久任务仍可正常推进。
	var daily_available: bool = not day.is_empty()
	if daily_available and day > state.quests.day:
		state.quests.day = day
		dirty = true
	if daily_available:
		for task: Dictionary in AdventureQuestCatalog.TASKS: # 只给存在且过期的日常检查玩法资源，保留暂不可用的旧记录。
			if not task.daily or not records.has(task.id):
				continue
			if records[task.id].get("period", "") != state.quests.day and available(task):
				records.erase(task.id)
				dirty = true
	for iteration: int in AdventureQuestCatalog.TASKS.size(): # 有限次数处理目录中任意顺序的前置链。
		var changed := false # 无新生效或完成时立即停止。
		for task: Dictionary in AdventureQuestCatalog.TASKS: # 每个任务最多从缺失进入生效再完成。
			if task.daily and not daily_available:
				continue
			if not records.has(task.id):
				if not eligible(state, task):
					continue
				records[task.id] = {"period": state.quests.day if task.daily else "",
					"status": "active", "progress": 0}
				changed = true
			else:
				# 终态、纯事件以及尚无事实证据的目标不会在时钟刷新中推进，无需反复探测玩法资源。
				if records[task.id].get("status") != "active" or not Objectives.can_reconcile(state, task):
					continue
				if not available(task, state):
					continue
			var record: Dictionary = records[task.id] # 在权威记录上补记已满足的目标。
			if task.has("collect_items") and Objectives.update_collection(state, task.collect_items, record):
				dirty = true
			var previous: int = record.progress # 章节可能只改变部分计数，仍需保存和通知。
			if Objectives.objective_met(state, task, record):
				record.progress = task.count
				record.status = "complete"
				changed = true
			elif previous != record.progress:
				dirty = true
		if not changed:
			break
		dirty = true
	return dirty

## 接收 [param event]、[param target]，按 [param day] 计入当时已生效的任务；自身不写磁盘。
## [param played_plants] 为本次获胜阶段中实际使用的植物卡物种；其他事件留空。
## 同一次事件完成前置后，后继任务从下一次事件开始计数，允许补记的历史目标仍可在同步时完成。
static func record_event(state: AdventureState, event: String, target: String, day: String,
		played_plants: PackedInt32Array = PackedInt32Array()) -> bool:
	var before: Dictionary = state.quests.to_dict() # 上报事实前的任务域。
	History.observe_event(state, event, target)
	synchronize(state, day)
	for task: Dictionary in AdventureQuestCatalog.TASKS: # 此轮只处理已生效任务，后置刷新统一解锁后继。
		# 延迟结算的旧日战果不得计入已经刷新的新日。
		if not available(task, state) or (task.daily and (day.is_empty() or day != state.quests.day)):
			continue
		if task.has("fact") or task.has("stages") or task.has("evidence") or task.event != event or (not str(task.target).is_empty() and task.target != target):
			continue
		if task.has("required_plant_type") and not played_plants.has(int(task.required_plant_type)):
			continue
		_advance_record(state.quests.records.get(task.id, {}), int(task.count))
	synchronize(state, day)
	return before != state.quests.to_dict()

## 将真实战斗击杀计入 [param state] 的「横扫千军」，有进度或周期变化时返回 true。
## [param day] 为已确认的经济日；同日连杀直接更新计数，失败不修改日常。
static func record_zombie_defeat(state: AdventureState, day: String) -> bool:
	if day.is_empty():
		return false
	var task: Dictionary = AdventureQuestCatalog.FRONTLINE_SWEEP # 每次击杀直接使用目录中的同一任务规则。
	var needs_sync: bool = day > state.quests.day or not state.quests.records.has(task.id) # 兼顾跨日和旧档首次创建。
	var synchronized: bool = needs_sync and synchronize(state, day) # 先刷新当天记录，再将本次击杀计入当天。
	return (_advance_record(state.quests.records.get(task.id, {}), int(task.count)) if day == state.quests.day else false) or synchronized

## 为已生效的 [param record] 累计一次，达到 [param goal] 时标记完成并停止增加。
## 返回本次是否变更进度；空记录或已完成的任务不会重复发出完成状态。
static func _advance_record(record: Dictionary, goal: int) -> bool:
	if record.get("status", "") != "active":
		return false
	record.progress = mini(goal, int(record.progress) + 1)
	if record.progress >= goal:
		record.status = "complete"
	return true

## 返回 [param feature] 是否已由 [param state] 的任务、剧情或修改器开放。
static func feature_unlocked(state: AdventureState, feature: String) -> bool:
	if state == null:
		return false
	for task: Dictionary in AdventureQuestCatalog.TASKS: # 只识别任务目录中配置过的设施。
		if task.daily or feature not in task.unlocks:
			continue
		if state.facilities_unlocked_by_cheat:
			return true
		var required_step: String = task.get("unlock_after_step", "") # 有剧情前置时也必须完成指定节点。
		if not required_step.is_empty() and not state.tutorial_steps.get(required_step, false):
			continue
		if claimed(state, task.id) or (task.get("unlock_on_completion", false) and completed(state, task.id)):
			return true
	return false
