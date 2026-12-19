## 事件房唯一状态机；选择提交后才揭晓，后续选择不可重抽。
extends RefCounted
class_name RiftEventFlow

## 正式书页可在续局时读回已兑现的视觉回执，旧档保留原叙事。
const Outcome := preload("res://scripts/rift/run/events/rift_event_outcome.gd")

## [param state] 当前局；新版事件房专用。
static func active(state: RiftRunState) -> bool:
	return state.rules.events!=null and state.data.phase==RiftRunState.ROOM and state.rules.kind_of(str(state.data.selected))=="event"

## [param state] 已选路线候选；仅冻结身份。
static func enter(state: RiftRunState) -> bool:
	if active(state):
		var pool: Array=state.rules.events.eligible_ids(state)
		if pool.is_empty():
			return false
		state.data["event"]={"id":state.rules.events.draw(state,pool),"stage":"choice","choice":"","branch":-1,"receipt":[],"pending":{}}
		if state.rules.events.revision>=2:
			state.data.event["pool"]=pool
	return true

## [param state] 当前候选，[param id] 行动身份，[param args] 必要目标。
static func apply(state: RiftRunState,id: String,args: Dictionary) -> bool:
	var event: Dictionary=state.data.event # 本房事件账本。
	match str(event.stage):
		"choice":
			var choice: Dictionary=state.rules.events.choice_for(str(event.id),id)
			if choice.is_empty():
				return false
			var plans: Array[Dictionary]=RiftEventPlanner.prepare_choice(state,choice,args) # 只执行本次真实命中的候选。
			if plans.is_empty():
				return false
			var branch: int=branch_for(state,choice)
			var before: Dictionary=Outcome.capture(state) # 对照实际生效前后，不预告结果。
			event.choice=id
			event.branch=branch
			if not RiftEventExecution.apply(state,plans[branch]):
				return false
			event["effects"]=Outcome.changes(before,state)
			return true
		"followup":
			var before: Dictionary=Outcome.capture(state) if event.has("effects") else {} # 旧档继续沿用自己的完整文字回执。
			if not _followup(state,id,args):
				return false
			if not before.is_empty():
				event.effects.append_array(Outcome.changes(before,state))
			return true
		"result":
			if id!="continue":
				return false
			state.data.cleared=int(state.data.cleared)+1
			state.after_room()
			return true
	return false

## [param state] 房间，[param choice] 行动。分支随机与目标和其他随机调用无关。
static func branch_for(state: RiftRunState,choice: Dictionary) -> int:
	var weights: Array[int]=[] # 互斥分支权重。
	for branch: Dictionary in choice.branches:
		weights.append(int(branch.weight))
	var rng: RandomNumberGenerator=RiftRandom.stream(int(state.data.seed),RiftRunFlow.action_scope(state,"event:branch:"+str(state.data.event.id)+":"+str(choice.id)))
	return RiftRandom.weighted_index(weights,rng)

## [param state] 当前候选，[param id] 后续操作，[param args] 已揭晓物品或培养目标。
static func _followup(state: RiftRunState,id: String,args: Dictionary) -> bool:
	var event: Dictionary=state.data.event
	var pending: Dictionary=event.pending
	if id=="compound_pick" and pending.kind=="compound":
		if not RiftEventComposite.apply(state,args):
			return false
	elif id=="pick_socket" and pending.kind=="socket_marks":
		if not RiftEventSocketMarks.apply(state,args):
			return false
	elif id=="pick_book" and pending.kind=="books":
		var raw: Variant=args.get("index")
		if not PlantCardInstance.is_nonnegative_integer(raw) or int(raw)>=pending.items.size() or int(raw) in pending.picked:
			return false
		var index: int=int(raw)
		RiftEventDraw.grant_books(state,[pending.items[index]],event.receipt)
		pending.picked.append(index)
		if pending.picked.size()==int(pending.take):
			event.pending={}
	elif id=="pick_star" and pending.kind=="stars":
		var uid: String=str(args.get("target",""))
		if not RiftEventTarget.valid(state,"star",{"target":uid}):
			return false
		var card: Dictionary=state.build.inventory.card(uid)
		if not RiftEventTarget.execute(state,{"op":"star","uid":uid,"stars":int(card.stars)+1},event.receipt):
			return false
		pending.left=int(pending.left)-1
		if pending.left==0:
			event.pending={}
	else:
		return false
	if event.pending.is_empty():
		event.stage="result"
	return true

## [param state] 离开房间；仅清理临时事件。
static func clear(state: RiftRunState) -> void:
	state.data.erase("event")

## [param state] 当前事件。提交前仅公开行为文案及目标类别。
static func public_choices(state: RiftRunState) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	if not active(state) or state.data.event.stage!="choice":
		return result
	var definition: Dictionary=state.rules.events.events[state.data.event.id]
	for choice: Dictionary in definition.choices:
		var floor_index: int=int(state.data.floor)
		if floor_index<int(choice.min_floor) or (int(choice.max_floor)>0 and floor_index>int(choice.max_floor)):
			continue
		result.append({"id":choice.id,"label":choice.label,"target":choice.target})
	return result

## [param state] 当前事件，[param id] 公开选择，[param args] 用户目标。只返回可用性。
static func available(state: RiftRunState,id: String,args: Dictionary) -> bool:
	if not active(state) or state.data.event.stage!="choice":
		return false
	var choice: Dictionary=state.rules.events.choice_for(str(state.data.event.id),id)
	return not choice.is_empty() and RiftEventPlanner.eligible(state,choice,args)

## [param state] 只读事件视图；choice 阶段不包含真实分支、候选记录、支付金额或任何概率。
static func view(state: RiftRunState) -> Dictionary:
	if not active(state):
		return {}
	var event: Dictionary=state.data.event # 私有持久化记录。
	var definition: Dictionary=state.rules.events.events[event.id]
	var result: Dictionary={"name":definition.name,"stage":event.stage}
	if event.stage=="choice":
		result["story"]=definition.story
		result["clue"]=RiftEventPuzzle.clues(state,str(definition.puzzle))
		result["choices"]=public_choices(state)
	else:
		result["receipt"]=event.receipt.duplicate()
		if event.has("effects"):
			result["effects"]=event.effects.duplicate(true)
		if event.stage=="followup":
			var pending: Dictionary=event.pending # 只投影已揭晓的候选，不暴露抽取用途或交换来源。
			if pending.kind=="compound":
				result["pending"]={"kind":"compound","count":int(pending.count),"picked":pending.picked.duplicate()}
			elif pending.kind=="socket_marks":
				result["pending"]={"kind":pending.kind,"left":int(pending.left),"book":pending.book.duplicate(true)}
			else:
				result["pending"]={"kind":pending.kind,"items":pending.items.duplicate(true),"take":pending.take,"picked":pending.picked.duplicate()} if pending.kind=="books" else {"kind":"stars","left":pending.left}
	return result
