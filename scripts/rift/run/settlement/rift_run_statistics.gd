## Run累计统计仅两个整数：实际前台毫秒、已结算击破四倍分。胜负沿用原权威记录。
extends RefCounted
class_name RiftRunStatistics

## [param state] 新局；旧配置不新增持久字段。
static func initialize(state: RiftRunState) -> void:
	if state.rules.settlement!=null:
		state.data["statistics"]={"elapsed_ms":0,"threat_x4":0}

## [param state] 解码候选；规范JSON整数。
static func validate(state: RiftRunState) -> bool:
	if state.rules.settlement==null:
		return not state.data.has("statistics")
	var raw: Variant=state.data.get("statistics")
	if not raw is Dictionary or raw.size()!=2:
		return false
	for key: String in ["elapsed_ms","threat_x4"]:
		if not PlantCardInstance.is_nonnegative_integer(raw.get(key)):
			return false
		raw[key]=int(raw[key])
	return true

## [param state] 当前候选，[param elapsed_ms] 本段尚未提交的实际前台时长；失败不修改已保存值。
static func add_time(state: RiftRunState,elapsed_ms: int) -> bool:
	if state.rules.settlement==null:
		return elapsed_ms==0
	if elapsed_ms<0 or int(state.data.statistics.elapsed_ms)>PlantCardInstance.MAX_JSON_INTEGER-elapsed_ms:
		return false
	state.data.statistics.elapsed_ms+=elapsed_ms
	return true

## [param state] 已选真实房间，[param victory] 胜负，[param boss] 是否Boss，[param facts] 运行时冻结的实际战果。
static func battle(state: RiftRunState,victory: bool,boss: bool,facts: Dictionary) -> bool:
	if state.rules.settlement==null:
		return true
	for key: String in ["elapsed_ms","total","destroyed","ended_at"]:
		if not PlantCardInstance.is_nonnegative_integer(facts.get(key)):
			return false
	if int(facts.destroyed)>int(facts.total) or not add_time(state,int(facts.elapsed_ms)):
		return false
	if boss:
		return true # Boss只通过进度分奖励，不重复计算援军。
	var band: Dictionary=state.rules.encounter_curve.spec(int(state.data.floor),int(state.data.room),state.room_definition().kind=="elite")
	var cap: int=2*int(band.budget) # 未含主题与试炼的基准上限。
	var gain: int=4*mini(int(facts.total),cap) if victory else mini(int(facts.destroyed),4*cap)
	if gain<0 or int(state.data.statistics.threat_x4)>PlantCardInstance.MAX_JSON_INTEGER-gain:
		return false
	state.data.statistics.threat_x4+=gain
	return true
