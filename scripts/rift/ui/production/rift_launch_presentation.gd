## 大厅只投影仓库的生命周期状态；不从 null 推断是否有旧局。
extends RefCounted
class_name RiftLaunchPresentation

static func build(state: RiftRunState, kind: int, ledger: Dictionary, message: String) -> Dictionary:
	var result: Dictionary = {"command":"create","action":"开启旅程","sealed":true,"enabled":false,"gesture":false,"summary":"","message":message,"history":not ledger.is_empty(),"last":false,"efficiency":-1.0,"daily_coins":-1,"daily_coin_cap":0,"abandon":false,"can_abandon":false,"abandon_command":"abandon","abandon_action":"放弃旅程"}
	match kind:
		RiftCheckpointRead.Kind.EMPTY:
			result.enabled = true
			result.gesture = true
		RiftCheckpointRead.Kind.ACTIVE, RiftCheckpointRead.Kind.FINISHED:
			if state != null:
				_project_run(result, state)
		RiftCheckpointRead.Kind.REPAIRABLE, RiftCheckpointRead.Kind.UNREADABLE:
			var repairable: bool = kind == RiftCheckpointRead.Kind.REPAIRABLE
			result.command = "recover" if repairable else "retry_checkpoint"
			result.action = "修复旅程" if repairable else "重新读取"
			result.enabled = true
			result.sealed = false
			result.abandon = true
			result.can_abandon = true
			result.abandon_command = "discard_checkpoint"
			result.abandon_action = "放弃异常局"
			if message.is_empty():
				result.message = "修复可能移除退役内容，原档将备份。" if repairable else "原旅程无法读取。可重试或放弃本局。"
		RiftCheckpointRead.Kind.BLOCKED:
			result.command = "retry_checkpoint"
			result.action = "重新读取"
			result.enabled = true
			if message.is_empty():
				result.message = "奖励账本暂不可用，原记录已保留。"
		_:
			result.action = "旅程暂不可用"
			if message.is_empty():
				result.message = "玩家档案或玩法配置暂不可用。"
	if not ledger.is_empty():
		result.efficiency = float(ledger.efficiency)
		result.daily_coins = int(ledger.get("daily_coins",-1))
		result.daily_coin_cap = int(ledger.get("daily_coin_cap",0))
	return result

static func _project_run(result: Dictionary, state: RiftRunState) -> void:
	result.enabled = true
	result.gesture = true
	if state.data.phase == RiftRunState.FINISHED:
		result.command = "restart"
		result.action = "再次启程"
		result.last = true
		return
	result.command = "continue"
	result.action = "继续旅程"
	result.sealed = false
	result.abandon = true
	result.can_abandon = RiftRunFlow.can_retire(state)
	result.summary = "%s · 第 %d 层" % [str(state.rules.cycle.themes[state.data.theme].label), int(state.data.floor)]
	result["detail"] = "第 %d 室 · 生命 %d/%d · 等级 %d\n已保存耗时 %s" % [int(state.data.room),int(state.data.lives),RiftRunRules.INITIAL_LIVES,int(state.data.level),RiftSettlementPanel.duration(int(state.data.statistics.elapsed_ms))]
