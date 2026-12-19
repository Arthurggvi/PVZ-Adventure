## 正式裂隙的当前局、已结算历史和房间推进共用真实证据，其他内容版本不能解锁奖励。
extends RefCounted

## [param state] 所属正式局 [param run] 已通过运行规则验证；普通失败推进房间，耗尽生命当场不推进。
static func rift_result(state: AdventureState, run: RiftRunState) -> bool:
	if run.rules.development_only:
		return false
	return _rift_result(state, advanced_rooms(run) >= RiftRunRules.ROOMS_PER_FLOOR, int(run.data.boss_wins) >= 1)

## [param run] 真实完成的推进房数，包含层末待选奖励；耗尽生命当场不会推进。
static func advanced_rooms(run: RiftRunState) -> int:
	return int(run.data.cleared) + int(run.data.losses) - int(run.data.result == "no_lives")

## [param state] 根据已验证的 [param layer] 和 [param victory] 单向确认门槛与首领胜利。
static func _rift_result(state: AdventureState, layer: bool, victory: bool) -> bool:
	var facts: Dictionary = state.quests.facts # 首领胜利本身证明已经完成一层。
	var changed: bool = (layer or victory) and not facts.get("rift_layer", false) # 后续正式局仍有机会触发。
	changed = changed or not facts.get("rift_seen", false)
	facts["rift_seen"] = true
	if layer or victory:
		facts["rift_layer"] = true
	if victory:
		changed = changed or not facts.get("rift_boss", false)
		facts["rift_boss"] = true
	return changed

## 仅在加载确有裂隙数据的 [param checkpoint] 时，为 [param state] 读取正式局与结算摘要。
static func observe(state: AdventureState, checkpoint: Dictionary) -> void:
	var rules := load(RiftModeAccess.RULES) as RiftRunRules # 新玩家和发行裁剪包都无需加载模式资源。
	if rules == null or rules.development_only or rules.settlement == null:
		return
	var envelope: Variant = RiftRunStorage.envelope(checkpoint, rules) # 兼容正式接管的旧内容身份。
	var run: RiftRunState = RiftCheckpointRead.decode(rules, envelope) # v1/v2 只认已通过严格解码的证据。
	if run != null:
		rift_result(state, run)
	if state.quests.facts.get("rift_boss", false):
		return
	var ledger: Dictionary = RiftDailyRewardLedger.read(checkpoint, rules.settlement) # 仅加载时扫描一次有限历史。
	for row: Dictionary in ledger.get("history", []): # 同账本其他测试模板的成绩无效。
		if row.content_id == rules.content_id:
			# 旧摘要第一层第十房也可能尚未完成便退出，不能凭当前房号冒认。
			_rift_result(state, int(row.floor) > 1 or int(row.room) > RiftRunRules.ROOMS_PER_FLOOR, int(row.bosses) >= 1)
			if state.quests.facts.get("rift_boss", false):
				return
