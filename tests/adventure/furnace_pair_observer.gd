## 同一自然时钟观察双Boss请求、准备、完整结束和四秒冷却；不接管自动抽招或技能时间。
extends RefCounted
## 只读原生生命、状态与援军证据。
const Snapshot = preload("res://tests/adventure/furnace_pair_snapshot.gd")
## 完整结束后的生产协议秒数，仅核对、不驱动计时器。
const COOLDOWN: float = 4.0
## 当前观察自然游戏秒；暂停期间不增加。
var clock: float = 0.0
## 当前处理帧长度，用于说明边界采样容差。
var frame_delta: float = 0.0
## 最终JSON仅存值，事件有界于有限观察时长。
var report: Dictionary = {"events": [], "samples": [], "violations": [], "bosses": {}, "state_peaks": {"burning_plants": 0, "stunned_plants": 0, "burning_zombies": 0, "haste_zombies": 0}}
## 场景快照只借本次战斗引用。
var snapshot: Snapshot = Snapshot.new()
## 每名Boss的观察状态；不会写回原生控制器。
var _records: Dictionary[StringName, Dictionary] = {}
## 周期快照间隔半秒；不用逐帧全树遍历。
var _next_sample: float = 0.0
## 同一类问题只保存首个证据，避免错误日志无限增长。
var _errors: Dictionary[String, bool] = {}
## 退出后忽略已排队的只读采样。
var _closed: bool = false

## [param game]是正式熔炉；此时已布好原生初始阵容。
func configure(game: MainGameManager) -> void:
	snapshot.game = game
	report.initial = snapshot.capture(true)

## [param label]区分兄弟；[param actor]必须来自原生工厂且已完成登记与入树。
func watch(label: StringName, actor: ZB000Base) -> void:
	var presentation: Node = actor.get("presentation") as Node # 两种wrapper的公开引用。
	var runtime: Node = actor.get_node_or_null(^"FurnaceBossRuntime") # 原调度器而非验收替身。
	assert(presentation != null and runtime != null)
	_records[label] = {"boss": actor, "presentation": presentation, "runtime": runtime, "action": &"", "request": -1.0, "started": -1.0,
		"last_finish": -1.0, "completed": 0, "prep_frames": 0, "cooldown_hold": 0.0, "returned": false, "spawn": clock,
		"pre_cue": false, "barrage_peak": 0, "stellar_peak": 0, "gravity_checks": [], "home_x": actor.boss_home_x, "impact_lane": -1} # 所有时间均属于同一个观察钟，原出生home线单独冻结。
	presentation.connect(&"action_started", _started.bind(label)); presentation.connect(&"action_finished", _finished.bind(label))
	presentation.connect(&"action_cue", _cue.bind(label)); presentation.connect(&"action_failed", _failed.bind(label))
	if presentation.has_signal(&"action_cancelled"): presentation.connect(&"action_cancelled", _cancelled.bind(label))
	if label == &"john": presentation.connect(&"action_sampling", _before_sample.bind(label))
	actor.signal_character_death.connect(_died.bind(label))
	var initial: Dictionary = snapshot.boss(actor) # 在敌我下一自然帧攻击前记录真实三十万生命。
	report.bosses[String(label)] = {"initial": initial}
	if int(initial.max_hp) != 300000 or int(initial.hp) != 300000 or not bool(initial.registered) or bool(initial.is_show): _violation(label, "invalid_factory_identity_or_hp", initial)
	_event(label, "spawn", {"state": initial})

## [param delta]由入口在本帧生产节点之前累计；实际状态延后至同一帧所有节点更新之后读取。
func advance(delta: float) -> void:
	clock += delta; frame_delta = delta
	poll.call_deferred()

## [param label]、[param action]记录一次公开手动请求；[param accepted]、[param call_ms]、[param duplicate_rejected]均为真实返回。
func manual_request(label: StringName, action: StringName, accepted: bool, call_ms: float, duplicate_rejected: bool) -> void:
	_event(label, "manual_request", {"action": String(action), "accepted": accepted, "call_ms": call_ms, "duplicate_rejected": duplicate_rejected})
	if not accepted or not duplicate_rejected: _violation(label, "manual_request_contract", {})
	if accepted: _accepted(label, action, true)

## 只读本帧最终状态；冷却冻结逐帧核对，较重的演员快照每半秒一次。
func poll() -> void:
	if _closed: return
	for label: StringName in _records: # 固定一至两名Boss，不扫描场景树。
		var record: Dictionary = _records[label] # 对应的观察记录。
		var actor: ZB000Base = record.boss as ZB000Base # 本体可被正常死亡流程释放。
		if not is_instance_valid(actor) or actor.is_death: continue
		var presentation: Node = record.presentation as Node # 同一动作时钟。
		var action: StringName = StringName(presentation.get("action")) # 非idle包含准备占用。
		var cooldown: float = float(record.runtime.get("cooldown_remaining")) # 真实调度剩余秒数。
		if action != &"idle" and StringName(record.action).is_empty(): _accepted(label, action, false)
		if action != &"idle":
			if not is_equal_approx(cooldown, float(record.cooldown_hold)): _violation(label, "cooldown_advanced_while_busy", {"actual": cooldown, "accepted": record.cooldown_hold})
			if float(record.started) < 0.0:
				record.prep_frames += 1
				if not is_zero_approx(float(presentation.get("elapsed"))): _violation(label, "preparation_advanced_action_clock", {})
		elif float(record.last_finish) >= 0.0 and not bool(record.runtime.get("busy")):
			var expected: float = maxf(0.0, COOLDOWN - (clock - float(record.last_finish))) # 完整结束帧的delta不提前扣除。
			if absf(expected - cooldown) > maxf(.04, frame_delta * 2.0): _violation(label, "cooldown_not_from_finished", {"expected": expected, "actual": cooldown})
		if label == &"john": _john_progress(record)
	if clock >= _next_sample:
		_next_sample = clock + .5
		var state: Dictionary = snapshot.capture() # 重状态每半秒读一次，报告不作为无插桩性能基准。
		for key: String in report.state_peaks: report.state_peaks[key] = maxi(int(report.state_peaks[key]), int(state.get(key, 0))) # 保留原生激活峰值。
		report.samples.append({"time": clock, "frame": Engine.get_process_frames(), "state": state})

## [param label]、[param action]是已被生产入口接纳的动作；[param manual]只区分首招来源。
func _accepted(label: StringName, action: StringName, manual: bool) -> void:
	var record: Dictionary = _records[label] # 复用本名Boss的观察状态。
	var gap: float = clock - float(record.last_finish) if float(record.last_finish) >= 0.0 else clock - float(record.spawn) # 准备开始与动作开始分开。
	if not manual and (float(record.last_finish) >= 0.0 or int(record.runtime.get("failed_actions")) == 0) and gap < COOLDOWN - maxf(.04, frame_delta * 2.0): _violation(label, "accepted_before_four_seconds", {"gap": gap})
	record.action = action; record.request = clock; record.started = -1.0; record.prep_frames = 0
	record.cooldown_hold = float(record.runtime.get("cooldown_remaining")); record.returned = false; record.pre_cue = false; record.impact_lane = -1
	_event(label, "accepted", {"action": String(action), "manual": manual, "since_finished": gap if float(record.last_finish) >= 0.0 else null,
		"since_spawn": clock - float(record.spawn), "runtime_busy": bool(record.runtime.get("busy")), "controller_busy": true, "cooldown": record.cooldown_hold})

## [param action]由资源就绪后的原信号发出；[param label]只用于分开两个角色。
func _started(action: StringName, label: StringName) -> void:
	if _closed: return
	var record: Dictionary = _records[label] # 准备时长不能并入完整演出。
	if StringName(record.action).is_empty(): _accepted(label, action, false)
	record.started = clock
	_event(label, "started", {"action": String(action), "prepare_seconds": clock - float(record.request), "prepare_observed_frames": record.prep_frames,
		"runtime_busy": record.runtime.get("busy"), "preparation": record.presentation.call("get_preparation_metrics")})

## [param cue]记录真实结算后的同帧状态；[param label]决定来源身份。
func _cue(cue: StringName, label: StringName) -> void:
	if _closed: return
	if label == &"john" and cue == &"stomp_impact": _records[label].impact_lane = int(_records[label].boss.lane)
	_event(label, "cue", {"cue": String(cue), "state": snapshot.capture(true)})

## [param action]、[param time]来自原John采样信号；[param label]固定为John，只在真实cue前记录一次HP。
func _before_sample(action: StringName, time: float, label: StringName) -> void:
	if _closed: return
	var record: Dictionary = _records[label] # 只读采样，不seek、不写elapsed。
	var threshold: float = {&"stomp": 9.7, &"stellar": 15.9, &"earthbreaker": 9.42, &"barrage": 9.9}.get(action, INF) # 原视觉事件的既有时点。
	if not bool(record.pre_cue) and time >= threshold:
		record.pre_cue = true
		_event(label, "before_mechanism_cue", {"action": String(action), "state": snapshot.capture(true)})

## [param record]为John现有模块；保留命中峰值，避免完整结束清理后把真实结果误写成零。
func _john_progress(record: Dictionary) -> void:
	var combat: Node = record.boss.get_node_or_null(^"JohnCombat") # 原模块的只读游标。
	if combat == null: return
	var state: Dictionary = snapshot.john_state(combat) # 只含固定数量字段，不枚举演员。
	record.barrage_peak = maxi(int(record.barrage_peak), int(state.barrage_hits)); record.stellar_peak = maxi(int(record.stellar_peak), int(state.stellar_consumed))
	if StringName(record.action) == &"stomp" and bool(state.gravity_returned) and not bool(record.returned):
		record.returned = true
		_check_return(&"john", record, "return_hidden_frame")

## [param action]必须真正完成；[param label]的四秒计时只能由此信号建立。
func _finished(action: StringName, label: StringName) -> void:
	if _closed: return
	var record: Dictionary = _records[label] # Runtime与Combat先订阅，故这里看到实际回位和刚重置的冷却。
	if StringName(record.presentation.get("action")) != &"idle" or float(record.started) < 0.0: _violation(label, "finished_without_completed_action", {})
	if not is_equal_approx(float(record.runtime.get("cooldown_remaining")), COOLDOWN): _violation(label, "finished_did_not_reset_four_seconds", {})
	if label == &"john" and action == &"stomp": _check_return(label, record, "finished")
	record.completed += 1; record.last_finish = clock
	_event(label, "finished", {"action": String(action), "native_seconds": clock - float(record.started), "completed": record.completed, "state": snapshot.capture(true)})
	record.action = &""; record.started = -1.0

## [param label]、[param record]提供真实John；[param phase]说明是收势回位还是完整结束复核。
func _check_return(label: StringName, record: Dictionary, phase: String) -> void:
	var check: Dictionary = snapshot.return_position(record.boss as ZB000Base, float(record.home_x)) # 使用出生时冻结的home线，不能用回位后被改写的坐标自证正确。
	check.phase = phase; check.time = clock; record.gravity_checks.append(check)
	if not bool(check.valid) or float(check.distance) > 1.0: _violation(label, "gravity_not_at_current_lane_end", check)
	if int(record.impact_lane) >= 0 and int(check.lane) != int(record.impact_lane): _violation(label, "gravity_return_changed_attack_lane", check)
	_event(label, "gravity_return", check)

## [param action]准备失败单独记为失败，不冒充完成；[param label]为来源。
func _failed(action: StringName, label: StringName) -> void:
	if _closed: return
	_violation(label, "action_failed", {"action": String(action)}); _event(label, "failed", {"action": String(action)})
	_records[label].action = &""; _records[label].started = -1.0; _records[label].last_finish = -1.0 # 准备失败的两秒退避不能误套完整结束后的四秒规则。
## [param action]和[param label]为自然取消，死亡与场景结束仍须如实记录。
func _cancelled(action: StringName, label: StringName) -> void:
	_event(label, "cancelled", {"action": String(action)})
## [param label]本体原生死亡，不复活或补血延长观察。
func _died(label: StringName) -> void:
	_event(label, "death", {"state": snapshot.capture(true)})

## [param label]、[param kind]定义事件；[param details]只含当前实际观测的值。
func _event(label: StringName, kind: String, details: Dictionary) -> void:
	if _closed: return
	var event: Dictionary = {"boss": String(label), "kind": kind, "time": clock, "frame": Engine.get_process_frames(), "draw_frame": Engine.get_frames_drawn(), "wall_us": Time.get_ticks_usec()} # 同一自然时钟加原始帧号便于对片。
	if _records.has(label) and is_instance_valid(_records[label].presentation): event.elapsed = float(_records[label].presentation.get("elapsed"))
	event.merge(details); report.events.append(event)
	print("FURNACE_PAIR_EVENT ", label, " ", kind, " time=", clock, " frame=", event.frame)

## [param label]、[param code]定位实际违反的协议；[param details]保留首帧证据。
func _violation(label: StringName, code: String, details: Dictionary) -> void:
	var key: String = String(label) + ":" + code # 同类错误不逐帧刷屏。
	if _errors.has(key): return
	_errors[key] = true; report.violations.append({"boss": String(label), "code": code, "time": clock, "details": details})

## 返回每名观察对象是否至少完成[param minimum]次原生动作；死亡或未完成绝不补计数。
func completed(minimum: int) -> bool:
	for record: Dictionary in _records.values(): # 本入口最多两个固定成员。
		if int(record.completed) < minimum: return false
	return not _records.is_empty()

## [param reason]明确退出原因；保留真实末态和机制计数，不宣称已覆盖正式五十波入口。
func finish(reason: String) -> void:
	_closed = true; report.reason = reason; report.seconds = clock; report.final = snapshot.capture(true)
	report.arena_same = report.get("initial", {}).get("scene_id", -1) == report.final.get("scene_id", -2)
	for label: StringName in _records: # 最终结果只存数值，不保留角色强引用。
		var record: Dictionary = _records[label] # 每个角色独立计数和回位证据。
		report.bosses[String(label)].merge({"completed": record.completed, "barrage_hits_peak": record.barrage_peak, "stellar_consumed_peak": record.stellar_peak, "gravity_returns": record.gravity_checks})

## 原生场景关闭前断开观察持有，不修改任何产品生命周期。
func release() -> void:
	_closed = true; _records.clear(); snapshot.game = null
