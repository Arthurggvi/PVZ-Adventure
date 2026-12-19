## 循环字段解码校验；不让损坏快照跳过 Boss、试炼选择或主题切换。
extends RefCounted
class_name RiftCycleCodec

## [param state] 已解析普通 Run 字段。校验并规范化当前循环字段。
static func validate(state: RiftRunState) -> bool:
	var data: Dictionary = state.data # 已独立复制的候选。
	var rules: RiftCycleRules = state.rules.cycle # P3 旧模板不含循环。
	if rules == null:
		return int(data.room) <= RiftRunRules.ROOMS_PER_FLOOR and not data.phase in [RiftRunState.BOSS, RiftRunState.THEME]
	if not data.get("theme") is String or not rules.themes.has(data.theme) or not PlantCardInstance.is_nonnegative_integer(data.get("boss_wins")):
		return false
	if not data.get("boss_id") is String or not data.get("trial_context") is String or not data.get("payout_receipt") is Dictionary:
		return false
	if data.phase != RiftRunState.FINISHED and not data.payout_receipt.is_empty():
		return false
	for key: String in ["trial_offers", "trial_picks", "trials", "theme_offers"]: # 所有循环列表必须存在。
		if not data.get(key) is Array:
			return false
	var floor_index: int = int(data.floor) # 当前层。
	var boss_floor: bool = floor_index % RiftCycleRules.FLOORS_PER_CYCLE == 0
	var boss_room: bool = int(data.room) == RiftRunRules.ROOMS_PER_FLOOR + 1
	if boss_room and not boss_floor:
		return false
	var retired: bool = data.phase == RiftRunState.FINISHED and data.result == "retired" # 主动结束可以发生在守关战前或胜利后的选择中。
	if data.phase == RiftRunState.FINISHED and not retired and (boss_room != (data.result == "boss_defeat")):
		return false
	var prior_bosses: int = floori(float(floor_index - 1) / RiftCycleRules.FLOORS_PER_CYCLE) # 已经完整结束的轮数。
	var boss_finished: bool = boss_floor and boss_room and (data.phase in [RiftRunState.LEVEL, RiftRunState.FLOOR, RiftRunState.THEME] \
		or (retired and int(data.boss_wins) == prior_bosses + 1)) # 终局不再保留选择阶段，沿用已入账的本层胜场。
	if int(data.boss_wins) != prior_bosses + int(boss_finished):
		return false
	data.boss_wins = int(data.boss_wins)
	var can_have_after_boss_trials: bool = boss_finished and (data.phase in [RiftRunState.FLOOR, RiftRunState.THEME] or retired) # 已签试炼随守关胜场写入历史。
	if not RiftThemeHistory.validate(state) or not _history_valid(state, can_have_after_boss_trials):
		return false
	if data.phase == RiftRunState.BOSS:
		return boss_floor and boss_room and data.boss_id == rules.boss_for(data.theme, int(data.seed), floor_index) and _empty_choices(data)
	if data.phase == RiftRunState.LEVEL and boss_finished:
		if data.boss_id != rules.boss_for(data.theme, int(data.seed), floor_index):
			return false
	elif not data.boss_id.is_empty():
		return false
	if data.phase == RiftRunState.FLOOR:
		var context: String = data.trial_context # 当前选择批次。
		var expected_context: String = "after_boss" if boss_finished else ("before_boss" if boss_floor else "regular")
		if context != expected_context or (context == "before_boss" and rules.boss_floor_trial_order != "before_and_after") or (not boss_room and int(data.room) != RiftRunRules.ROOMS_PER_FLOOR):
			return false
		if data.trial_offers != rules.trial_offers(int(data.seed),floor_index,context,data.trials,str(data.theme)) or not data.theme_offers.is_empty():
			return false
		var picked: Array[String] = [] # 当前批次的持久选择，必须和历史一致。
		for record: Dictionary in data.trials: # 只取当前批次。
			if int(record.floor) == floor_index and record.context == context:
				picked.append(record.id)
		return data.trial_picks == picked and picked.size() < (2 if context == "after_boss" else 1)
	if data.phase == RiftRunState.THEME:
		return boss_finished and data.theme_offers == rules.theme_offers(data.theme,int(data.seed),floor_index,data.get("theme_history",[])) and data.trial_context.is_empty() and data.trial_offers.is_empty() and data.trial_picks.is_empty()
	if boss_room and data.phase not in [RiftRunState.LEVEL, RiftRunState.FINISHED]:
		return false
	if not _empty_choices(data):
		return false
	if data.phase == RiftRunState.FINISHED:
		return RiftPayoutPlan.valid_receipt(state)
	return data.payout_receipt.is_empty()

## [param state] 当前候选，[param can_have_after_boss_trials] 本层是否已能持有守关后的试炼。
## 历史必须属于已有试炼目录，同批不得重复，跨层按既有规则校验。
static func _history_valid(state: RiftRunState, can_have_after_boss_trials: bool) -> bool:
	var seen: Dictionary = {} # floor/context/id 去重。
	var counts: Dictionary = {} # 每批已经选取的数量。
	var normalized: Array = [] # JSON 整数恢复。
	var previous_floor: int=0 # 历史必须按真实选择顺序，不允许重排规避周期限制。
	for raw: Variant in state.data.trials: # 每次选择是稳定记录。
		if not raw is Dictionary or not raw.get("id") is String or not state.rules.cycle.trials.has(raw.id) or not PlantCardInstance.is_positive_integer(raw.get("floor")) or int(raw.floor) > int(state.data.floor) or not raw.get("context") in ["regular", "before_boss", "after_boss"]:
			return false
		var floor_index: int = int(raw.floor) # 试炼发生层。
		if floor_index<previous_floor:
			return false
		previous_floor=floor_index
		if (floor_index % RiftCycleRules.FLOORS_PER_CYCLE == 0) == (raw.context == "regular"):
			return false
		if raw.context == "before_boss" and state.rules.cycle.boss_floor_trial_order != "before_and_after":
			return false
		var batch: String = "%d:%s" % [floor_index, raw.context] # 同一选择池。
		var key: String = batch + ":" + raw.id # 同批唯一。
		if seen.has(key) or not raw.id in state.rules.cycle.trial_offers(int(state.data.seed),floor_index,raw.context,normalized,RiftThemeHistory.at_floor(state,floor_index)):
			return false
		seen[key] = true
		counts[batch] = int(counts.get(batch, 0)) + 1
		if int(counts[batch]) > (2 if raw.context == "after_boss" else 1):
			return false
		normalized.append({"id": raw.id, "floor": floor_index, "context": raw.context})
	var floor_index: int = int(state.data.floor) # 历史层数及当前批次完整度。
	var prior_bosses: int = floori(float(floor_index - 1) / RiftCycleRules.FLOORS_PER_CYCLE) # 已结束三层周期。
	var before_and_after: bool = state.rules.cycle.boss_floor_trial_order == "before_and_after"
	var expected_prior: int = floor_index - 1 + prior_bosses * (2 if before_and_after else 1) # 普通层一项；Boss 层两项或三项。
	var actual_prior: int = 0 # 历史选择数已由每批上限约束。
	for record: Dictionary in normalized: # 只统计过去层。
		if int(record.floor) < floor_index:
			actual_prior += 1
	if actual_prior != expected_prior:
		return false
	var regular: int = int(counts.get("%d:regular" % floor_index, 0)) # 当前层普通批次。
	var before: int = int(counts.get("%d:before_boss" % floor_index, 0)) # Boss 前批次。
	var after: int = int(counts.get("%d:after_boss" % floor_index, 0)) # Boss 后批次。
	if regular != 0:
		return false # 普通选择完成即推进下一层。
	var boss_room: bool = int(state.data.room) == RiftRunRules.ROOMS_PER_FLOOR + 1 # 是否已进入额外房间。
	if before != int(boss_room and before_and_after):
		return false
	if after != 0 and not can_have_after_boss_trials:
		return false
	if state.data.phase == RiftRunState.THEME and after != 2:
		return false
	state.data.trials = normalized
	return true

## 非试炼/主题选择阶段无残留待选择数据。
static func _empty_choices(data: Dictionary) -> bool:
	return data.trial_context.is_empty() and data.trial_offers.is_empty() and data.trial_picks.is_empty() and data.theme_offers.is_empty()
