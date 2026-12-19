## 正式裂隙局的旅程事实与原有存档事务同进同退；开发模板不产生任务进度。
extends RefCounted

## 同一正式局的快照补认和实时事务共用统计口径。
const Evidence = preload("res://scripts/rift/run/rift_quest_evidence.gd")

## [param adventure]、[param wallet] 和 [param inventory] 为同一档案；[param run] 是已校验的候选局。
## [param checkpoint] 与可选 [param receipt] 由原仓库生成。只调用一次 [param save]，失败恢复所有任务事实。
static func publish(adventure: AdventureState, run: RiftRunState, checkpoint: Dictionary, receipt: Dictionary,
		wallet: GlobalGameState, inventory: AdventureInventoryService, save: Callable) -> bool:
	if adventure != wallet.adventure_state or not inventory.owns_state(adventure):
		return false
	var before: Dictionary = adventure.quests.to_dict() # 回滚包括可能的日界变化。
	var changed := false # 发出通知时资产和任务已成功写盘。
	if not run.rules.development_only:
		changed = Evidence.rift_result(adventure, run)
		var rooms: int = Evidence.advanced_rooms(run) # 当前局独立计算。
		if not receipt.is_empty() and rooms >= RiftRunRules.ROOMS_PER_FLOOR:
			changed = AdventureQuestService.record_event(adventure, "rift_settled", "", GameTimeService.date_at(int(receipt.ended_at))) or changed
		elif changed:
			AdventureQuestService.synchronize(adventure, "")
	if not RiftSettlementStore.publish(checkpoint, receipt, wallet, inventory, save):
		if changed:
			adventure.quests = AdventureQuestState.from_dict(before)
		return false
	if changed and wallet.adventure_state == adventure:
		Global.quests_changed.emit()
	return true
