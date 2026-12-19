## 跨房间规则改造账本。计数与永久反转独立于旧合同、战斗实体及历史试炼。
extends RefCounted
class_name RiftEventRunPerks

static func initialize(state: RiftRunState) -> void:
	if state.rules.events!=null and state.rules.events.revision>=2:
		state.data["event_perks"]={"stasis":{},"trial_edits":{},"rewinds":0,"branch_passes":0,"rewind_pending":{},"branch_route":{}}

static func valid(state: RiftRunState) -> bool:
	if state.rules.events==null or state.rules.events.revision<2:
		return not state.data.has("event_perks")
	var raw: Variant=state.data.get("event_perks")
	if not raw is Dictionary or raw.size()!=6 or not raw.get("stasis") is Dictionary or not raw.get("trial_edits") is Dictionary:
		return false
	for key: String in ["rewinds","branch_passes"]:
		if not PlantCardInstance.is_nonnegative_integer(raw.get(key)) or int(raw[key])>1000000:
			return false
		raw[key]=int(raw[key])
	if not raw.stasis.is_empty():
		if raw.stasis.size()!=2 or not PlantCardInstance.is_positive_integer(raw.stasis.get("left")) or int(raw.stasis.left)>3 or not float(raw.stasis.get("seconds",0.0)) in [1.0,1.5,2.0]:
			return false
		raw.stasis={"left":int(raw.stasis.left),"seconds":float(raw.stasis.seconds)}
	for key: Variant in raw.trial_edits:
		if not key is String or not key.is_valid_int() or str(int(key))!=key or int(key)<0 or int(key)>=state.data.get("trials",[]).size() or not raw.trial_edits[key] in ["reverse","erase"]:
			return false
		if raw.trial_edits[key]=="reverse" and not _numeric_trial(state,int(key)):
			return false
	return RiftEventJourney.valid(state,raw)

static func free_sockets(build: RiftBuildState) -> int:
	var count: int=0
	for uid: String in build.base_ids():
		if RiftEventMirrors.locked(build.inventory,uid):
			continue
		var card: Dictionary=build.inventory.card(uid)
		var slots: int=int(card.slot_count)
		if slots>=1:
			count+=slots-card.get("event_mods",{}).get("socket_affixes",{}).size()
	return count

static func _numeric_trial(state: RiftRunState,index: int) -> bool:
	if index<0 or index>=state.data.get("trials",[]).size():
		return false
	var trial: Dictionary=state.data.trials[index]
	var definition: Dictionary=state.rules.cycle.trial_definition(str(trial.id),int(trial.floor))
	return not definition.has("grant") and not definition.has("death_damage") and (definition.has("global_limit") or definition.has("body_factor") or definition.has("armor_factor") or definition.has("boss_factor"))

static func can_reverse(state: RiftRunState,index: int) -> bool:
	return _numeric_trial(state,index) and not state.data.get("event_perks",{}).get("trial_edits",{}).has(str(index)) and not RiftEventContracts.suspended(state,index)

## 反转只在单场快照生效；历史选择、重复试炼规则及原目录均保持原样。
static func trial_history(state: RiftRunState,boss: bool) -> Array:
	var history: Array=state.data.get("trials",[])
	var result: Array=[]
	var edits: Dictionary=state.data.get("event_perks",{}).get("trial_edits",{})
	for index: int in history.size():
		if (not boss and RiftEventContracts.suspended(state,index)) or edits.get(str(index),"")=="erase":
			continue
		var record: Dictionary=history[index].duplicate(true)
		if edits.get(str(index),"")=="reverse":
			record["event_reverse"]=true
		result.append(record)
	return result

## 非Boss真实完成才消耗时停；回溯失败不进入此入口。
static func settle(state: RiftRunState,boss: bool) -> void:
	if boss or not state.data.has("event_perks"):
		return
	var stasis: Dictionary=state.data.event_perks.stasis
	if not stasis.is_empty():
		stasis.left=int(stasis.left)-1
		if int(stasis.left)<=0:
			state.data.event_perks.stasis={}

static func battle(state: RiftRunState,boss: bool) -> Dictionary:
	return {} if boss else state.data.get("event_perks",{}).get("stasis",{}).duplicate(true)
