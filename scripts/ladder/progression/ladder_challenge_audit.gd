## 天梯开局/终局的本地材料投影；扣次、战果和材料始终由同一仓库事务保存。
extends RefCounted

## 比较 [param previous] 与 [param candidate]，向 [param state] 追加已接受的状态变化材料。
## [param configuration] 仅开局提供实际选卡；旧局缺失开局材料时不推断历史。
static func record_transition(state: AdventureState, previous: Dictionary, candidate: Dictionary,
		configuration: Dictionary) -> void:
	var active: Dictionary = candidate.get("active", {}) # 当前候选是否开始新尝试。
	var old_active: Dictionary = previous.get("active", {}) # 事务前的已提交尝试。
	if not active.is_empty() and old_active.get("id", "") != active.id:
		var floor: LadderFloorDefinition = LadderFloorCatalog.floor_at(int(active.floor)) # 已被规则层校验的冻结层定义。
		var record: Dictionary = ChallengeReceipt.start(state, "ladder", str(active.id), str(active.revision),
			ChallengeReceipt.configuration(floor), configuration, ChallengeReceipt.origin(state))
		state.integrity.record_challenge(record)
	elif active.is_empty() and not old_active.is_empty():
		var opening: Dictionary = ChallengeReceipt.opening(state, "ladder", str(old_active.id)) # 只认同一次持久入场。
		var history: Array = candidate.get("history", []) # 规则层把最新回执插在首位。
		if not opening.is_empty() and not history.is_empty() and history[0].get("id") == old_active.id:
			state.integrity.record_challenge(ChallengeReceipt.finish(opening, state,
				str(history[0].result), int(history[0].elapsed_ms)))
