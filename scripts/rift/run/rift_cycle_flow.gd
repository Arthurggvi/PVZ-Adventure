## 层末、强制 Boss 及试炼选择的纯状态流转；仍由同一 Run 仓库提交。
extends RefCounted
class_name RiftCycleFlow

## [param state] 初始化循环字段；未配置 P4 内容时保留 P3 边界。
static func initialize(state: RiftRunState) -> void:
	if state.rules.cycle == null:
		return
	state.data.merge({"theme": state.rules.cycle.initial_theme, "boss_id": "", "boss_wins": 0,
		"trial_context": "", "trial_offers": [], "trial_picks": [], "trials": [], "theme_offers": [],
		"payout_receipt": {}}, true)
	RiftThemeHistory.initialize(state)

## [param state] 十个常规房间结束；第 3/6/9 层触发配置的 Boss 顺序。
static func end_floor(state: RiftRunState) -> void:
	if state.rules.cycle == null:
		state.data.phase = RiftRunState.FLOOR
		return
	if int(state.data.floor) % RiftCycleRules.FLOORS_PER_CYCLE != 0:
		_offer_trials(state, "regular")
	elif state.rules.cycle.boss_floor_trial_order == "before_and_after":
		_offer_trials(state, "before_boss")
	else:
		_enter_boss(state)

## [param state] 已确认 Boss 胜利且等级选择处理完毕。
static func after_boss(state: RiftRunState) -> void:
	state.data.boss_id = ""
	_offer_trials(state, "after_boss")

## [param context] 单层普通/前置试炼选一；Boss 后同一五选池选二。
static func _offer_trials(state: RiftRunState, context: String) -> void:
	state.data.phase = RiftRunState.FLOOR
	state.data.trial_context = context
	state.data.trial_picks = []
	state.data.trial_offers = state.rules.cycle.trial_offers(int(state.data.seed),int(state.data.floor),context,state.data.trials,str(state.data.theme))

## [param id] 只接受冻结候选，不重复选择同一批中的试炼。
static func choose_trial(state: RiftRunState, id: String) -> bool:
	if state.rules.cycle == null or state.data.phase != RiftRunState.FLOOR or not id in state.data.trial_offers or id in state.data.trial_picks:
		return false
	var context: String = state.data.trial_context # 当前选择批次。
	state.data.trial_picks.append(id)
	state.data.trials.append({"id": id, "floor": int(state.data.floor), "context": context})
	var required: int = 2 if context == "after_boss" else 1 # 用户明确的选择数量。
	if state.data.trial_picks.size() < required:
		return true
	state.data.trial_context = ""
	state.data.trial_offers = []
	state.data.trial_picks = []
	match context:
		"regular":
			_next_floor(state)
		"before_boss":
			_enter_boss(state)
		"after_boss":
			state.data.phase = RiftRunState.THEME
			state.data.theme_offers = state.rules.cycle.theme_offers(str(state.data.theme), int(state.data.seed),int(state.data.floor),state.data.get("theme_history",[]))
	return true

## 强制额外第十一房，不进入普通三选一路线。
static func _enter_boss(state: RiftRunState) -> void:
	state.data.room = RiftRunRules.ROOMS_PER_FLOOR + 1
	state.data.phase = RiftRunState.BOSS
	state.data.boss_id = state.rules.cycle.boss_for(str(state.data.theme), int(state.data.seed), int(state.data.floor))

## [param id] 新主题必须属于已冻结候选；仅在 Boss 后切换。
static func choose_theme(state: RiftRunState, id: String) -> bool:
	if state.rules.cycle == null or state.data.phase != RiftRunState.THEME or not id in state.data.theme_offers:
		return false
	RiftThemeHistory.append(state,id)
	state.data.theme = id
	state.data.theme_offers = []
	_next_floor(state)
	return true

## 正常推进下一层，累计试炼不重置；每三层的主题切换由上层已完成。
static func _next_floor(state: RiftRunState) -> void:
	state.data.floor = int(state.data.floor) + 1
	state.data.room = 1
	state.data.phase = RiftRunState.ROUTE
	state.refresh_route()

## [param state] 待结算的事务候选，[param result] 终止原因。清除待选内容，按已保存的战果和构筑结算。
static func finish(state: RiftRunState, result: String) -> void:
	RiftCommerceFlow.clear(state)
	RiftEventFlow.clear(state)
	state.data.erase("starter_offers")
	if state.data.has("event_perks"):
		state.data.event_perks.branch_route={}
		state.data.event_perks.rewind_pending={}
	state.data.phase = RiftRunState.FINISHED
	state.data.result = result
	state.data.selected = ""
	state.data.route = []
	state.data.used_actions = []
	state.data.level_offers = []
	if state.rules.cycle != null:
		state.data.boss_id = ""
		state.data.trial_context = ""
		state.data.trial_offers = []
		state.data.trial_picks = []
		state.data.theme_offers = []
