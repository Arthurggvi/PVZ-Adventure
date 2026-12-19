## 单目标投影保留手动追踪，从正式任务行中挑选可执行的一个目标与至多两个候选。
extends RefCounted

## 所有“前往”动作共用的稳定目的地。
const Destination = preload("res://scripts/adventure/quests/quest_destination.gd")

## [param state] 当前有效档案，[param scene_path] 仅用于判定所在地区，不记录地图进度。
static func project(state: AdventureState, scene_path: String) -> Dictionary:
	var rows := AdventureQuestService.rows(state) # 每次状态变更读取一次，帧轮询不调用。
	var ordered: Array[Dictionary] = [] # 自动推荐优先可推进的普通主线；首关明确提醒领取研究资源。
	var order := {} # 相同优先级保持正式任务目录顺序。
	var manual: Dictionary = {} # 手动目标不因其他任务达标而被抢回。
	for row: Dictionary in rows:
		if row.id == state.quests.tracked_id:
			manual = row
		if row.status == "claimed" or not row.get("mode_seen", true) or row.get("letter", false):
			continue
		order[row.id] = ordered.size()
		ordered.append(row)
	ordered.sort_custom(func(a: Dictionary, b: Dictionary):
		return int(order[a.id]) < int(order[b.id]) if _priority(a) == _priority(b) else _priority(a) < _priority(b))
	var current: Dictionary = manual if state.quests.tracking_manual else (ordered[0] if not ordered.is_empty() else {})
	var alternatives: Array[Dictionary] = [] # 仅保留两个不同目标；完整目录仍可手动选择任意任务。
	for row: Dictionary in ordered:
		if row.id != current.get("id", "") and alternatives.size() < 2:
			alternatives.append(row)
	var dest: Dictionary = {} # 不把不可发行或已移除的手动任务替换为自动推荐。
	if not current.is_empty():
		dest = Destination.for_row(state, current)
		if not state.quests.tracking_manual and scene_path == "res://scenes/adventure/wonderland_map.tscn" \
				and not AdventureStageCatalog.is_cleared(state, AdventureStageRegistry.stage_id(101), StagePhaseDefinition.Kind.NORMAL) \
				and not Destination.water_ready(state):
			dest = Destination.water(state, Global.adventure_inventory, Global.global_game_state)
			current = {"id": "", "title": "未雨绸缪", "objective": dest.get("hint", ""), "status": "active"}
	return {"row": current, "destination": dest, "alternatives": alternatives}

## [param row] 的权重仅用于默认推荐，不写入持久追踪。
static func _priority(row: Dictionary) -> int:
	if row.id == "first_expedition":
		return 0
	if row.group == AdventureQuestCatalog.source_group_caption("main"):
		return 2 if row.status == "active" else 4
	return 9 if row.daily else 6

## 请求保存 [param id]、[param manual]、[param collapsed]，只在正式写盘成功后通知重新投影。
static func track(state: AdventureState, id: String, manual: bool, collapsed: bool) -> bool:
	if not AdventureQuestService.set_tracking(state, Global.global_game_state, Global.save_service.save_now, id, manual, collapsed):
		return false
	Global.quests_changed.emit()
	return true
