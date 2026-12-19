extends Node
const Fixture=preload("res://tests/rift/event_rework_fixture.gd")
var failures: int=0
var passed: int=0

func _ready() -> void:
	call_deferred("_run")

func check(ok: bool,label: String) -> bool:
	if ok:
		passed+=1
		print("PASS: "+label)
	else:
		failures+=1
		push_error("FAIL: "+label)
	return ok

func _run() -> void:
	var rules: RiftRunRules=load("res://resources/rift/run_event_rework_v2.tres")
	if not check(rules!=null and rules.is_valid(),"staged rules valid"):
		get_tree().quit(1)
		return
	for id: String in rules.events.events:
		var state: RiftRunState=Fixture.create(rules)
		if not check(state!=null,"fixture "+id):
			continue
		if id=="contract":
			state=_contract(rules)
			if not check(state!=null,"draw "+id):
				continue
		elif not check(Fixture.enter(state,id),"draw "+id):
			continue
		check(Fixture.roundtrip(state),"choice reload "+id)
		var choice: Dictionary=rules.events.events[id].choices[0]
		if id=="clockdoor":
			for item: Dictionary in rules.events.events[id].choices:
				if RiftEventPuzzle.correct(state,item.id):
					choice=item
					break
		var args: Dictionary=Fixture.arguments(state,str(choice.target))
		if not check(RiftEventFlow.available(state,choice.id,args),"eligible "+id):
			continue
		if not check(RiftRunFlow.room_action(state,choice.id,args),"execute "+id):
			continue
		check(Fixture.roundtrip(state),"result reload "+id)
		while state.data.event.stage=="followup":
			var pending: Dictionary=state.data.event.pending
			var action: String=""
			var fields: Dictionary={}
			if pending.kind=="compound":
				var options: Array[int]=RiftEventComposite.options(state)
				if options.is_empty():
					break
				action="compound_pick"
				fields={"index":options[0]}
			elif pending.kind=="socket_marks":
				var options: Array[String]=RiftEventSocketMarks.options(state.build)
				if options.is_empty():
					break
				action="pick_socket"
				fields={"socket":options[0]}
			else:
				break
			if not check(RiftRunFlow.room_action(state,action,fields),"followup "+id):
				break
			check(Fixture.roundtrip(state),"followup reload "+id)
		check(state.data.event.stage=="result","settled "+id)
		if state.data.event.stage=="result":
			check(RiftRunFlow.room_action(state,"continue",{}),"continue "+id)
			check(Fixture.roundtrip(state),"next checkpoint "+id)
	print("EVENT_TESTS ",passed," PASS ",failures," FAIL")
	get_tree().quit(int(failures>0))


## 试炼与房间抽取必须使用同一个真实 Run seed。
func _contract(rules: RiftRunRules) -> RiftRunState:
	for seed_value: int in range(1,500):
		var state: RiftRunState=Fixture.create(rules,seed_value)
		for floor_index: int in [1,2]:
			state.data.room=RiftRunRules.ROOMS_PER_FLOOR
			state.data.route=[]
			RiftCycleFlow.end_floor(state)
			var choice_id: String=""
			for trial: String in state.data.trial_offers:
				var d: Dictionary=rules.cycle.trial_definition(trial,floor_index)
				if not d.has("grant") and not d.has("death_damage") and (d.has("global_limit") or d.has("body_factor") or d.has("armor_factor") or d.has("boss_factor")):
					choice_id=trial
					break
			if choice_id.is_empty():
				break
			RiftCycleFlow.choose_trial(state,choice_id)
		if state.data.trials.size()==2 and Fixture.enter(state,"contract",true):
			return state
	return null
