## 同一玩家主存档上的 Run 检查点事务。复用 SaveService，不创建另一套文件或全局运行时。
extends RefCounted
class_name RiftRunRepository

## 当前活动旅程的外围存档协议；旧版只读兼容。
const VERSION: int = RiftRunStorage.ENVELOPE_VERSION
## 图鉴只投影已验证快照，不参与物品生成。
const AlmanacDiscovery = preload("res://scripts/rift/run/rift_almanac_discovery.gd")
## 材料只投影当前 Run 的开局与终局，不解释为可复算的战斗日志。
const ChallengeAudit = preload("res://scripts/rift/run/rift_challenge_audit.gd")
## 本次会话绑定的档案 UID，不以可改昵称作为身份。
var _profile: String
## 同一 UID 经恢复也会换代；仓库仅对创建时实际发布的状态有效。
var _owner: AdventureState
## 只读内容契约。
var _rules: RiftRunRules
## 未提交终局的冻结身份和 UTC 秒；主档保存失败跨日重试不变。
var _pending_terminal: Dictionary = {}

## [param rules] 当前内容版本；仅在已登录的开发模式中使用。
func _init(rules: RiftRunRules) -> void:
	_rules = rules
	_owner = Global.global_game_state.adventure_state
	_profile = _owner.equipment.profile_uid

## 当前档案身份仍与会话相同。
func is_bound() -> bool:
	if Global.global_game_state.adventure_state != _owner:
		_pending_terminal.clear()
		return false
	return (OS.has_feature("editor") if _rules.development_only else RiftModeAccess.has_content()) and not (_rules.development_only and _rules.content_id==RiftRunStorage.PROMOTED_ID) and Global.save_service.is_current_profile_loaded() and not _profile.is_empty() and Global.global_game_state.adventure_state.equipment.profile_uid == _profile

## 普通事务只读取严格校验且可写的活动快照，不隐式迁移。
func current() -> RiftRunState:
	if not is_bound() or not RiftRunStorage.can_write(Global.global_game_state.rift_checkpoint, _rules):
		return null
	return RiftCheckpointRead.decode(_rules, _envelope())

## 大厅需要完整生命周期语义，而不只判断 null。
func inspect() -> RiftCheckpointRead:
	if not is_bound():
		return RiftCheckpointRead.new(RiftCheckpointRead.Kind.UNAVAILABLE, "profile_unbound")
	return RiftCheckpointLifecycle.inspect(Global.global_game_state.rift_checkpoint, _rules)

## 是否存在任何旧快照（包括不能解码的版本）。
func has_checkpoint() -> bool:
	return is_bound() and (_envelope() != null or not RiftRunStorage.can_write(Global.global_game_state.rift_checkpoint, _rules))

## 为当前档案返回权威玩法定义和已发现条目；旧档的现存卡只读补录。
func almanac_snapshot() -> Dictionary:
	if not is_formal():
		return {}
	return {
		"rules": _rules,
		"known": AlmanacDiscovery.read(Global.global_game_state.rift_checkpoint, current()),
	}

## 保留 P3 旧 active_run；新模板各自独立子键，不互相覆盖。
func _envelope() -> Variant:
	return RiftRunStorage.envelope(Global.global_game_state.rift_checkpoint,_rules)

## 创建新局；已有快照不被无提示替换。
func create() -> RiftRunState:
	if not is_bound() or has_checkpoint() or not _rules.is_valid():
		return null
	if _rules.settlement!=null and RiftDailyRewardLedger.read(Global.global_game_state.rift_checkpoint,_rules.settlement).is_empty():
		return null # 日账本异常不创建无法兑现奖励的局。
	var state: RiftRunState = RiftRunState.create(_rules, SaveProfileIdentity.create_uid(), randi()) # 新 Run 独立身份与精确种子。
	return state if _persist(state) else null

## [param run_id] 与 [param revision] 为读取身份；[param operation] 仅修改候选；[param elapsed_ms] 本段耗时；[param ended_at] 冻结终局UTC秒，-1为同步事务当前时刻。
## 失败不发布任何扣费、发卡、房间推进或奖励。
func transact(run_id: String, revision: int, operation: Callable,elapsed_ms: int=0,ended_at: int=-1) -> RiftRunState:
	var candidate: RiftRunState = current() # 每次重新从已保存快照解码，避免旧 UI 双提交。
	if candidate == null or candidate.data.run_id != run_id or int(candidate.data.revision) != revision or not operation.is_valid():
		return null
	var prior_discoveries: Dictionary = AlmanacDiscovery.from_run(candidate) # 先读取被本次事务消费前的条目。
	if not RiftRunStatistics.add_time(candidate,elapsed_ms) or not bool(operation.call(candidate)):
		return null
	candidate.data.revision = revision + 1
	if RiftRunState.decode(_rules, candidate.to_dict()) == null:
		return null
	return candidate if _persist(candidate,ended_at,prior_discoveries) else null

## [param state] 已校验候选，[param ended_at] 可选实际终局UTC秒，[param prior_discoveries] 提交前的发现。
## 主存档保存失败恢复所有本次修改。
func _persist(state: RiftRunState,ended_at: int=-1,prior_discoveries: Dictionary={}) -> bool:
	if not is_bound() or state == null or state.rules != _rules:
		return false
	var previous: Dictionary = Global.global_game_state.rift_checkpoint # 旧快照不被候选修改。
	var candidate: Dictionary = previous.duplicate(true) # 保留未来正式模式与其他子域。
	var new_receipt: Dictionary={} # 首次终局冻结唯一成绩和实际奖励。
	if _rules.settlement!=null and state.data.phase==RiftRunState.FINISHED and state.data.payout_receipt.is_empty():
		# 终局收益先持久化时间锚；冻结时刻必须在已确认逻辑时间以内。
		var stamp: int = _terminal_stamp(state, ended_at)
		var committed: int = GameTimeService.checkpoint_unix_seconds()
		if stamp <= 0 or committed < stamp or not RiftDailyRewardLedger.prepare(state,candidate,stamp):
			return false
		new_receipt=state.data.payout_receipt
	if not RiftRunStorage.put(candidate,_rules,{"schema_version":VERSION,"active_run":state.to_dict()}):
		return false
	AlmanacDiscovery.record(candidate,state,prior_discoveries)
	if not AdventureState.is_json_value(candidate):
		return false
	var adventure: AdventureState = Global.global_game_state.adventure_state # 材料必须跟随同一档案和事务。
	var evidence: Array[Dictionary] = adventure.integrity.challenge_evidence.duplicate(true) # 任何结算失败都恢复。
	ChallengeAudit.record_transition(adventure, previous, state)
	var published: bool = preload("res://scripts/rift/run/rift_quest_commit.gd").publish(
		adventure, state, candidate, new_receipt, Global.global_game_state, Global.adventure_inventory,
		Global.save_service.save_now) # 旅程检查点、首领事实和可能的终局收益只保存一次。
	if published:
		_pending_terminal.clear()
	else:
		adventure.integrity.challenge_evidence.assign(evidence)
	return published

## 冻结 [param state] 的终局身份和结束时刻；[param observed] 为战斗已确认的时间，-1 表示主动结算。
func _terminal_stamp(state: RiftRunState, observed: int) -> int:
	# 同一 Run、候选版本及结果重试，禁止重新计算每日收益日期。
	var key: Array = [state.data.run_id, state.data.revision, state.data.result]
	if _pending_terminal.get("key", []) == key:
		return int(_pending_terminal.stamp)
	var stamp: int = observed if observed > 0 else GameTimeService.now_unix_seconds()
	if stamp > 0:
		_pending_terminal = {"key": key, "stamp": stamp}
	return stamp

## [param run_id]、[param revision] 当前已知 Run；仅显式开发重置允许丢弃本模式快照。
func discard(run_id: String, revision: int) -> bool:
	var state: RiftRunState = current()
	if state == null or state.data.run_id != run_id or int(state.data.revision) != revision or not _rules.development_only or (_rules.settlement != null and state.data.phase != RiftRunState.FINISHED):
		return false
	var candidate: Dictionary = Global.global_game_state.rift_checkpoint.duplicate(true)
	if RiftRunStorage.detach(candidate, _rules).is_empty():
		return false
	return _publish_recovery(candidate)

## [param expected] 大厅确认时的异常快照，[param discard_run] 是否无奖励放弃。
## 只提交当前乱流子域，不调用终局、发奖、任务或挑战凭证入口。
func resolve_checkpoint(expected: RiftCheckpointRead, discard_run: bool) -> bool:
	if not is_formal():
		return false
	var candidate: Dictionary = RiftCheckpointLifecycle.prepare(Global.global_game_state.rift_checkpoint, _rules, expected, discard_run)
	return not candidate.is_empty() and _publish_recovery(candidate)

func _publish_recovery(candidate: Dictionary) -> bool:
	if not is_bound() or not AdventureState.is_json_value(candidate):
		return false
	if not RiftSettlementStore.publish(candidate, {}, Global.global_game_state, Global.adventure_inventory, Global.save_service.save_now):
		return false
	_pending_terminal.clear()
	return true

## [param page] 零起始历史页，[param size] 每页最多20条。只读取摘要，不解码历史构筑。
func history_page(page: int,size: int=10) -> Dictionary:
	if not is_bound() or _rules.settlement==null or page<0 or size<1 or size>20:
		return {}
	var ledger: Dictionary=RiftDailyRewardLedger.read(Global.global_game_state.rift_checkpoint,_rules.settlement) # 有界纯数据。
	if ledger.is_empty():
		return {}
	var count: int=ledger.history.size()
	var first: int=mini(count,page*size)
	var now: int = GameTimeService.now_unix_seconds()
	if now > 0:
		RiftDailyRewardLedger.advance_day(ledger,_rules.settlement,now)
	return {"rows":ledger.history.slice(first,mini(count,first+size)),"count":count,"page":page,"size":size,"daily_runs":ledger.runs,"daily_raw":ledger.raw,"daily_coins":ledger.daily_coins,"daily_coin_cap":RiftSettlementProfile.DAILY_COIN_CAP,"total_ms":ledger.total_ms,"total_runs":ledger.total_runs,"day_offset":_rules.settlement.day_offset_seconds,"efficiency":_rules.settlement.efficiency(int(ledger.raw))}

## [param run_id]、[param revision] 已结束且已发奖的旧局；一次保存替换活动局，不删除历史账本。
func restart(run_id: String,revision: int) -> RiftRunState:
	var old: RiftRunState=current() # 检查已经发奖的当前局身份。
	if old==null or _rules.settlement==null or old.data.phase!=RiftRunState.FINISHED or old.data.run_id!=run_id or int(old.data.revision)!=revision:
		return null
	if RiftDailyRewardLedger.read(Global.global_game_state.rift_checkpoint,_rules.settlement).is_empty():
		return null
	var fresh: RiftRunState=RiftRunState.create(_rules,SaveProfileIdentity.create_uid(),randi()) # 仅新的Run UID可再次发奖。
	return fresh if fresh!=null and _persist(fresh,-1,AlmanacDiscovery.from_run(old)) else null

## 本仓库是否已绑定正式模式，战斗桥只读取此许可。
func is_formal() -> bool:
	return not _rules.development_only and is_bound()
