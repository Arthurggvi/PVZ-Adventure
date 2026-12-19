## 任务窗口的只读投影，区分可领取的普通奖励和仍待选择的技能书。
extends RefCounted

## 共用实际发放清单，不从静态描述推测补发数量。
const Rewards = preload("res://scripts/adventure/quests/quest_reward_plan.gd")
## 共用地图普通阶段检查点。
const Objectives = preload("res://scripts/adventure/quests/quest_objectives.gd")
## 任务显示与任务入口共用玩法资格。
const Progress = preload("res://scripts/adventure/quests/quest_progress.gd")

## [param task] 在 [param state] 中仍有正式入口且已激活；旧档暂不可用记录仍保留。
static func visible(state: AdventureState, task: Dictionary) -> bool:
	if not state.quests.records.has(task.id) or not Progress.available(task, state):
		return false
	if task.has("entry_fact") and not state.quests.facts.get(task.entry_fact, false):
		return false
	if task.get("crystal_goal", false) and state.quests.records[task.id].status == "active":
		return Progress.eligible(state, task)
	return true

## [param state] 是否有当前可执行的奖励，暂时没有合法书目时保留资格但不亮红点。
static func has_claimable(state: AdventureState) -> bool:
	for task: Dictionary in AdventureQuestCatalog.TASKS: # 下架玩法或归档记录不向玩家催领。
		if visible(state, task):
			var record: Dictionary = state.quests.records[task.id] # 本期记录。
			# 必须选书时，以可用书目决定是否催领。
			var ready: bool = (not Rewards.choice_options(state, task.id).is_empty()
				if Rewards.choice_pending(task, record) else Rewards.payable(task, record))
			if ready:
				return true
	return false

## [param state] 已由外部同步；查询不改变追踪、进度和资产。
static func rows(state: AdventureState) -> Array[Dictionary]:
	var result: Array[Dictionary] = [] # 每条返回独立展示数据。
	var effects: PlayerEffects = PlayerEffects.resolve(state.equipment) # 整次查询只解析一次装配。
	for task: Dictionary in AdventureQuestCatalog.TASKS: # 按目录顺序输出已开放目标。
		if not visible(state, task):
			continue
		var record: Dictionary = state.quests.records[task.id] # 本期任务状态。
		var row: Dictionary = task.duplicate(true) # UI 改写不影响领域定义。
		var reward: Dictionary = Rewards.assets(state, task, record, effects) # 与本次领取内容共用同一规划。
		for key: String in ["coins", "exp", "items", "cards", "additional_equipment_rewards"]: # 对已领状态清除原资产。
			row[key] = reward[key]
		if reward.equipment_reward.is_empty():
			row.erase("equipment_reward")
			row.erase("equipment_label")
		row["current"] = int(record.progress)
		row["total"] = int(task.count)
		if task.has("completion_level"):
			row.total = int(task.completion_level)
			row.current = mini(state.player_level, row.total) if record.status == "active" else row.total
		var chapter: Dictionary = Objectives.chapter_progress(state, task) if task.has("stages") and record.status == "active" else {} # 单次投影实际目标。
		row["next_stage"] = chapter.get("next_stage", "")
		row["next_hint"] = chapter.get("next_hint", "")
		if task.has("stages"):
			row.current = mini(row.current, row.total) # 旧档已领章节保留完成资格，显示不超额。
			if record.status != "active":
				row.current = row.total
		row["progress"] = "%d / %d" % [row.current, row.total]
		row["status"] = record.status
		row["period"] = record.period
		row["choice_pending"] = Rewards.choice_pending(task, record)
		row["choice_id"] = task.get("choice_id", "")
		row["mode_seen"] = true
		if task.get("requires_ladder", false):
			row.mode_seen = state.quests.facts.get("ladder_seen", false)
		elif task.get("requires_rift", false):
			row.mode_seen = state.quests.facts.get("rift_seen", false)
		if record.status == "claimed":
			if Rewards.payable(task, record):
				row.status = "complete"
				row["additional_equipment_only"] = Rewards.equipment_pending(task, record) and not Rewards.pack_pending(task, record)
			elif not row.choice_pending:
				row.group = "completed"
		row.group = AdventureQuestCatalog.source_group_caption(str(row.group))
		for field: String in ["title", "description", "objective", "equipment_label"]: # 本地化不参与稳定身份。
			if row.has(field):
				row[field] = Global.localization.text("quest.%s.%s" % [str(row.id), field], str(row[field]))
		if task.has("double_battles"):
			var remaining := maxi(0, int(task.double_battles) - int(record.get("double_battles_used", 0))) # 胜场单独显示在进度栏。
			row.objective = str(row.objective).format({"remaining": remaining})
		result.append(row)
	return result
