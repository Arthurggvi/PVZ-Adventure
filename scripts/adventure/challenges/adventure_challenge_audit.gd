## 冒险会话独占的挑战材料生命周期；开局和结算各沿既有主档事务保存一次。
extends RefCounted

## 当前阶段已经提交的开局材料；不持有场景、资源或另一份背包。
var _opening: Dictionary = {}
## 开局时真实发布的档案实例，同 UID 恢复后不再使用该开局。
var _owner: AdventureState
## 本进程确认选卡后的单调毫秒起点；只用于审核参考，不作为经济时钟。
var _started_ms: int = 0
## 首次请求结算时冻结的时长；保存失败重试不继续累计。
var _ended_ms: int = -1

## 为 [param state] 的 [param stage]、[param phase] 和 [param loadout] 提交开局材料。
## 返回 false 时恢复材料域；调用方继续按原合同回滚卡组或钥匙。
func begin(state: AdventureState, stage: StageDefinition, phase: StagePhaseDefinition,
		loadout: Array[Dictionary]) -> bool:
	var parent: Dictionary = ChallengeReceipt.origin(state) # 正式档案必须能取得有效提交上下文。
	if parent.is_empty():
		return false
	var record: Dictionary = _opening_record(parent, state, stage, phase, loadout) # 续战沿用同步钥匙事务。
	var before: Array[Dictionary] = state.integrity.challenge_evidence.duplicate(true) # 同步保存失败完整恢复滚动窗口。
	state.integrity.record_challenge(record)
	if not Global.save_service.save_now():
		state.integrity.challenge_evidence.assign(before)
		return false
	_adopt(state, record)
	return true

## 选卡确认的独立候选。只给写线程传纯值，迟到的成功提交仍属于原档案，不能打开第二个战场。
class DeckCommit extends "res://scripts/persistence/profile_exclusive_plan.gd":
	## 主线程已发布且可安全开战时才为真。
	signal settled(published: bool)
	## 与普通保存共用外层协议。
	const Snapshot = preload("res://scripts/persistence/profile_snapshot.gd")
	## 预约时的档案实例，切档后不得复用。
	var state: AdventureState
	## 原生选卡已核验过的 UID 顺序。
	var uids: Array[String]
	## 与 UID 同序的真实卡片字段，提交前核对库存是否仍一致。
	var loadout: Array[Dictionary]
	## 点击所属战局和阶段在取得写入权时仍须有效。
	var current: Callable
	## 由主线程在前笔写入完成后按真实父提交制作开局材料。
	var make_record: Callable
	## 通过正式提交后交给本局的原始材料。
	var record: Dictionary
	## 发布时核对未发生旁路写入。线程只读取由该快照分离的提交数据。
	var _base: Dictionary

	## [param context] 是已排空旧写入的本档提交身份，磁盘核对和备份由同一写线程完成。
	func prepare(context: Dictionary) -> Dictionary:
		var rejected := {"result": {"ok": false}} # 未启动写入时可直接退回原选卡状态。
		var wallet: GlobalGameState = Global.global_game_state # 独占期间不能通过面向玩家的入口另开事务。
		if not current.is_valid() or not current.call() or wallet.adventure_state != state \
				or not Global.adventure_inventory.owns_state(state) or context.get("profile_uid") != state.equipment.profile_uid:
			return rejected
		_base = Snapshot.capture(wallet)
		if _base.is_empty() or uids.is_empty() or uids.size() != loadout.size():
			return rejected
		var adventure: Dictionary = _base.adventure.duplicate() # 只分离本次会替换的卡组及证据域，其余沿用只读纯值。
		for index: int in uids.size(): # 不用界面上的旧星级、转职或失效的库存实例。
			if adventure.cards.get(uids[index]) != loadout[index]:
				return rejected
		var parent: Dictionary = context.duplicate() # 只给开局材料附加摘要，强化协议仍使用原有的四字段上下文。
		parent["digest"] = parent_digest
		record = make_record.call(parent)
		var evidence := AdventureState.Integrity.new(state.integrity.rng_root, state.integrity.lineage_origin) # 不提前改变正式材料窗口。
		evidence.challenge_evidence.assign(adventure.integrity.challenge_evidence)
		evidence.record_challenge(record)
		if evidence.challenge_evidence.is_empty() or evidence.challenge_evidence.back() != record:
			return rejected
		adventure.selected_card_uids = uids.duplicate()
		adventure.integrity = adventure.integrity.duplicate()
		adventure.integrity.challenge_evidence = evidence.challenge_evidence
		var data: Dictionary = _base.duplicate() # 写线程仅添加提交元数据，不持有运行态。
		data.adventure = adventure
		return {"data": data, "result": {"ok": true, "quests_changed": false}}

	## 仅当正式头已晋升且运行态仍匹配才发布。场景已离开时也必须完成已落盘的历史卡组。
	func publish() -> bool:
		var wallet: GlobalGameState = Global.global_game_state # 同名切档也要求同一内存实例。
		if wallet.adventure_state != state or not Global.adventure_inventory.owns_state(state) or Snapshot.capture(wallet) != _base:
			return false
		if not Global.adventure_inventory.set_deck(uids):
			return false
		state.integrity.record_challenge(record)
		return true

	## [param result] 由存档服务在解除独占后交回，落盘但需重新载入时不得开局。
	func complete(result: Dictionary) -> void:
		_base = {}
		settled.emit(result.get("published_async", false))

## 为 [param state] 的 [param stage] 和 [param phase] 提交已核验的 [param selection]。
## [param current] 在开写前核对战局，只有本次成功发布并仍属原局才交接开局材料。
func begin_selection(state: AdventureState, stage: StageDefinition, phase: StagePhaseDefinition,
		selection: Dictionary, current: Callable) -> bool:
	var plan := DeckCommit.new() # 候选由存档服务持有，选卡节点释放不影响事务收尾。
	plan.state = state
	plan.uids = selection.uids
	plan.loadout = selection.snapshots
	plan.current = current
	plan.make_record = _opening_record.bind(state, stage, phase, plan.loadout)
	if not Global.save_service.begin_exclusive_commit(plan, plan.complete):
		return false
	var published: bool = await plan.settled # UI 继续绘制，不在输入帧同步等磁盘。
	if not published or not current.is_valid() or not current.call():
		return false
	_adopt(state, plan.record)
	return true

## [param parent] 提供已确认头。以 [param state] 的 [param loadout]、[param stage] 和 [param phase] 生成相同格式的开局材料。
func _opening_record(parent: Dictionary, state: AdventureState, stage: StageDefinition,
		phase: StagePhaseDefinition, loadout: Array[Dictionary]) -> Dictionary:
	var config: Dictionary = {"cards": loadout, "equipment": state.equipment.to_dict(),
		"skills": state.character_skills.to_dict()} # 使用本次出战的实际装配基础值。
	var rules: Dictionary = {"stage": str(stage.stage_id), "phase": ChallengeReceipt.configuration(phase),
		"capacity": stage.max_selected_cards, "version": str(ProjectSettings.get_setting("application/config/version", ""))}
	return ChallengeReceipt.start(state, "adventure", SaveProfileIdentity.create_uid(),
		"adventure-phase-v1", rules, config, parent) # 不把本地摘要称为官方挑战认证。

## 为 [param state] 启用已提交的 [param record]。开局计时不包括等待写入的时间。
func _adopt(state: AdventureState, record: Dictionary) -> void:
	_owner = state
	_opening = record
	_started_ms = Time.get_ticks_msec()
	_ended_ms = -1

## 保存 [param state] 的 [param result] 与既有奖励；[param assisted_reason] 仅记录已接受的快速通关。
## 缺少开局材料时不伪造补齐历史，保存失败恢复本次来源及材料。
func save_result(state: AdventureState, result: String, assisted_reason: String = "") -> bool:
	if not _opening.is_empty() and (_owner != state or Global.global_game_state.adventure_state != state):
		return false
	if _ended_ms < 0:
		_ended_ms = maxi(0, Time.get_ticks_msec() - _started_ms)
	var before: Array[Dictionary] = state.integrity.challenge_evidence.duplicate(true) # 奖励回滚由原结算事务负责。
	var reasons: Array[String] = state.integrity.assistance_reasons.duplicate() # 直接快速通关也经过同一来源边界。
	if not assisted_reason.is_empty():
		state.integrity.mark_assisted(assisted_reason)
	if not _opening.is_empty():
		state.integrity.record_challenge(ChallengeReceipt.finish(_opening, state, result, _ended_ms))
	if Global.save_service.save_now():
		_opening = {}
		return true
	state.integrity.challenge_evidence.assign(before)
	state.integrity.assistance_reasons.assign(reasons)
	return false

## 把已知的 [param result] 加入开局所属档案；没有资产变动，交给已有脏保存重试。
func close_without_reward(result: String) -> void:
	if _opening.is_empty() or _owner != Global.global_game_state.adventure_state or not Global.save_service.is_current_profile_loaded():
		return
	var elapsed: int = maxi(0, Time.get_ticks_msec() - _started_ms) # 实际确认失败或离开的单调耗时。
	_owner.integrity.record_challenge(ChallengeReceipt.finish(_opening, _owner, result, elapsed))
	_opening = {}
	Global.save_service.mark_dirty()
