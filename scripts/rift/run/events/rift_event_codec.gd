## 事件快照规范化与确定性校验；不重抽、不重新兑现。
extends RefCounted
class_name RiftEventCodec

## 新版只读回执与真实分支一起保存，既有六字段存档仍合法。
const Outcome := preload("res://scripts/rift/run/events/rift_event_outcome.gd")

## [param state] 完整候选；事件身份、已选分支、后续候选必须与房间一致。
static func validate(state: RiftRunState,schema: int=RiftRunStorage.ENVELOPE_VERSION) -> bool:
	if not RiftEventContracts.validate(state) or not RiftEventRunPerks.valid(state):
		return false
	if not RiftEventFlow.active(state):
		return not state.data.has("event")
	var event: Variant=state.data.get("event")
	if not event is Dictionary:
		return false
	var modern: bool=state.rules.events.revision>=2
	var pool: Array=[]
	if modern:
		if not event.get("pool") is Array or event.pool.is_empty():
			return false
		pool=event.pool
		var seen: Dictionary={}
		for id: Variant in pool:
			if not id is String or seen.has(id) or not state.rules.events.events.has(id):
				return false
			seen[id]=true
		var sorted: Array=pool.duplicate()
		sorted.sort()
		if pool!=sorted:
			return false # 已冻结事件池不与新版可用性重算结果比较。
	if event.size()!=6+int(event.has("effects"))+int(modern) or event.get("id")!=state.rules.events.draw(state,pool) or not event.get("stage") in ["choice","followup","result"] or not event.get("choice") is String or not event.get("pending") is Dictionary or not event.get("receipt") is Array or not state.data.used_actions.is_empty():
		return false
	if event.stage=="choice":
		return not event.has("effects") and event.choice=="" and event.branch==-1 and event.receipt.is_empty() and event.pending.is_empty()
	if event.has("effects") and not Outcome.valid(state,event.effects):
		return false
	var choice: Dictionary=state.rules.events.choice_for(event.id,event.choice)
	if choice.is_empty() or not PlantCardInstance.is_nonnegative_integer(event.get("branch")) or int(event.branch)!=RiftEventFlow.branch_for(state,choice) or event.receipt.is_empty():
		return false
	var floor_index: int=int(state.data.floor)
	if floor_index<int(choice.min_floor) or (int(choice.max_floor)>0 and floor_index>int(choice.max_floor)):
		return false
	event.branch=int(event.branch)
	for line: Variant in event.receipt:
		if not line is String or line.is_empty() or line.length()>2048:
			return false
	if event.stage=="result":
		return event.pending.is_empty()
	return _pending(state,event,choice,schema)

## [param state] 当前Run，[param event] 已选事件，[param choice] 原定义。
static func _pending(state: RiftRunState,event: Dictionary,choice: Dictionary,schema: int) -> bool:
	var pending: Dictionary=event.pending
	var effects: Array=choice.branches[int(event.branch)].ops
	for index: int in effects.size():
		var effect: Dictionary=effects[index]
		if effect.op=="compound" and pending.get("kind")=="compound":
			return RiftEventComposite.valid_pending(state,pending,effect)
		if effect.op=="socket_marks" and pending.get("kind")=="socket_marks":
			return RiftEventSocketMarks.valid(state,pending,effect)
		if effect.op=="pick_stars" and pending.get("kind")=="stars":
			if pending.size()!=2 or not PlantCardInstance.is_positive_integer(pending.get("left")) or int(pending.left)>int(effect.count):
				return false
			pending.left=int(pending.left)
			return true
		if effect.op in ["pick_books","exchange_books"] and pending.get("kind")=="books":
			var scope: String=RiftRunFlow.action_scope(state,"event:%s:%s:%d:%d"%[event.id,choice.id,int(event.branch),index])
			return _books(state,pending,effect,scope,schema)
	return false

## [param state] 当前Run，[param pending] 已揭晓书堆，[param effect] 原定义，[param scope] 稳定用途。
static func _books(state: RiftRunState,pending: Dictionary,effect: Dictionary,scope: String,schema: int) -> bool:
	if pending.size() not in ([6,7] if schema<RiftRunStorage.ENVELOPE_VERSION else [7]) or pending.get("scope")!=scope or not pending.get("items") is Array or pending.items.size()!=int(effect.count) or not PlantCardInstance.is_positive_integer(pending.get("take")) or int(pending.take)!=int(effect.take) or not pending.get("picked") is Array or pending.picked.size()>=int(pending.take) or not pending.get("donor") is Dictionary:
		return false
	var donor: Dictionary=pending.donor
	if effect.op=="exchange_books":
		# 交出的材料已不在库存；精确归档抽取回放负责校验其历史合法性。
		if donor.size()!=2 or not donor.get("id") is String or not PlantCardInstance.is_nonnegative_integer(donor.get("quality")):
			return false
		pending.donor={"id":str(donor.id),"quality":int(donor.quality)}
	elif not donor.is_empty():
		return false
	var seen: Array[int]=[]
	for raw: Variant in pending.picked:
		if not PlantCardInstance.is_nonnegative_integer(raw) or int(raw)>=pending.items.size() or int(raw) in seen:
			return false
		seen.append(int(raw))
	var items: Array[Dictionary]=[]
	for raw: Variant in pending.items:
		if not state.valid_book(raw):
			return false
		items.append({"id":str(raw.id),"quality":int(raw.quality)})
	var draws: Variant=preload("res://scripts/rift/run/events/rift_event_book_batch.gd").restore(state,scope,items,pending.donor,pending.get("draws"),schema)
	if draws==null:
		return false
	pending["draws"]=draws
	pending.items=items
	pending.picked=seen
	pending.take=int(pending.take)
	return true
