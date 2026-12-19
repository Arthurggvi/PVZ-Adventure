## 路线特权与失败待决策；只在原Run候选事务修改，绝不自行保存。
extends RefCounted
class_name RiftEventJourney

const FORWARD: String="__rift_branch_forward"

static func pending_rewind(state: RiftRunState) -> bool:
	return not state.data.get("event_perks",{}).get("rewind_pending",{}).is_empty()

static func can_rewind(state: RiftRunState) -> bool:
	return state.data.phase==RiftRunState.ROOM and RiftRunRules.is_combat(str(state.room_definition().get("kind",""))) and int(state.data.get("event_perks",{}).get("rewinds",0))>0 and not pending_rewind(state)

## 保存战败但未扣命，时间只累计一次。下次打开仍必须先做决定。
static func hold_defeat(state: RiftRunState,facts: Dictionary) -> bool:
	if not can_rewind(state):
		return false
	for key: String in ["elapsed_ms","total","destroyed","ended_at"]:
		if not PlantCardInstance.is_nonnegative_integer(facts.get(key)):
			return false
	if int(facts.destroyed)>int(facts.total) or not RiftRunStatistics.add_time(state,int(facts.elapsed_ms)):
		return false
	state.data.event_perks.rewind_pending={"total":int(facts.total),"destroyed":int(facts.destroyed),"elapsed_ms":0,"ended_at":int(facts.ended_at)}
	return true

## 放弃回溯时走原战败结算；使用时不计威胁分、不扣容错、不推进合同。
static func decide_rewind(state: RiftRunState,use: bool) -> bool:
	if not pending_rewind(state) or int(state.data.event_perks.rewinds)<=0:
		return false
	var facts: Dictionary=state.data.event_perks.rewind_pending.duplicate(true)
	state.data.event_perks.rewind_pending={}
	if use:
		state.data.event_perks.rewinds-=1
		return true
	return RiftRunFlow.settle_battle(state,false,state.build.to_dict(),0,{},facts,null,false)

## 在清理本房之前冻结未选路线；第二房无权再生成支路。
static func capture_branch(state: RiftRunState) -> void:
	if not state.data.has("event_perks"):
		return
	var perks: Dictionary=state.data.event_perks
	if not perks.branch_route.is_empty():
		perks.branch_route={}
		return
	if int(perks.branch_passes)<=0 or state.data.phase!=RiftRunState.ROOM:
		return
	var options: Array[String]=[]
	for id: String in state.data.route:
		if id!=state.data.selected and state.rules.kind_of(id)!="event":
			options.append(id)
	if options.is_empty():
		return
	perks.branch_route={"floor":int(state.data.floor),"room":int(state.data.room),"source":str(state.data.selected),"mode":"offer","options":options}

## 领取等级奖励后也可返回同一个分叉，不改变房间号。
static func offer_branch(state: RiftRunState) -> bool:
	var branch: Dictionary=state.data.get("event_perks",{}).get("branch_route",{})
	if branch.is_empty() or branch.mode!="offer":
		return false
	state.data.phase=RiftRunState.ROUTE
	state.data.route=route(state)
	return true

static func route(state: RiftRunState) -> Array[String]:
	var branch: Dictionary=state.data.get("event_perks",{}).get("branch_route",{})
	var result: Array[String]=[]
	if not branch.is_empty():
		result.assign(branch.options)
		result.append(FORWARD)
	return result

static func choose_branch(state: RiftRunState,id: String) -> bool:
	var branch: Dictionary=state.data.get("event_perks",{}).get("branch_route",{})
	if branch.is_empty():
		return id!=FORWARD
	if branch.mode!="offer" or int(state.data.event_perks.branch_passes)<=0:
		return false
	if id==FORWARD:
		state.data.event_perks.branch_route={}
		state.data.route=[]
		state.advance_room()
		return true
	if id not in branch.options:
		return false
	state.data.event_perks.branch_passes-=1
	branch.mode="active"
	return true

static func valid(state: RiftRunState,raw: Dictionary) -> bool:
	if not raw.get("rewind_pending") is Dictionary or not raw.get("branch_route") is Dictionary:
		return false
	var pending: Dictionary=raw.rewind_pending
	if not pending.is_empty():
		if pending.size()!=4 or int(raw.rewinds)<=0 or state.data.phase!=RiftRunState.ROOM or not RiftRunRules.is_combat(str(state.room_definition().get("kind",""))):
			return false
		for key: String in ["elapsed_ms","total","destroyed","ended_at"]:
			if not PlantCardInstance.is_nonnegative_integer(pending.get(key)):
				return false
			pending[key]=int(pending[key])
		if pending.elapsed_ms!=0 or pending.destroyed>pending.total:
			return false
	var branch: Dictionary=raw.branch_route
	if branch.is_empty():
		return true
	if branch.size()!=5 or not branch.get("mode") in ["offer","active"] or not branch.get("options") is Array or int(branch.get("floor",-1))!=int(state.data.floor) or int(branch.get("room",-1))!=int(state.data.room):
		return false
	var original: Array[String]=RiftOfferGenerator.routes(state.rules,int(state.data.seed),int(state.data.floor),int(state.data.room),str(state.data.get("theme","")))
	if branch.get("source") not in original:
		return false
	var expected: Array[String]=[]
	for id: String in original:
		if id!=branch.source and state.rules.kind_of(id)!="event":
			expected.append(id)
	if branch.options!=expected or expected.is_empty():
		return false
	if branch.mode=="offer":
		return int(raw.branch_passes)>0 and state.data.phase in [RiftRunState.ROUTE,RiftRunState.LEVEL] and state.data.selected.is_empty()
	return state.data.phase==RiftRunState.ROOM and state.data.selected in expected
