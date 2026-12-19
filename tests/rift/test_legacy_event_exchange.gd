## 已完成旧书交换的事件快照：历史支付物不能因新规则失效而锁死后续。
extends Node
const Fixture=preload("res://tests/rift/event_rework_fixture.gd")
const Archive=preload("res://scripts/rift/run/rift_draw_archive.gd")
const Batch=preload("res://scripts/rift/run/events/rift_event_book_batch.gd")
const Outcome=preload("res://scripts/rift/run/events/rift_event_outcome.gd")
var passed:int=0
var failed:int=0
func _ready()->void:
	_run.call_deferred()
func check(ok:bool,label:String)->bool:
	if ok:passed+=1
	else:failed+=1
	print("LEGACY EVENT ","PASS " if ok else "FAIL ",label)
	return ok
func _run()->void:
	var rules:RiftRunRules=load("res://resources/rift/run_v1.tres")
	var donor:Dictionary={"id":RiftEventComposite.identity([{"id":"magazine_full","quality":0},{"id":"classic_haste","quality":2},{"id":"magazine_mix","quality":0}]),"quality":0}
	var state:RiftRunState=Fixture.create(rules,7)
	var archived:RiftBuildCatalog=Archive.catalog(state,Archive.BEFORE_CAPABILITY_AUDIT,true)
	if not check(archived.affix_catalog.valid_book(donor,2) and not state.valid_book(donor),"old legal compound now unusable"):
		_finish();return
	var choice:Dictionary=rules.events.choice_for("lostfound","return")
	var branch:int=-1
	var scope:String=""
	var batch:Dictionary={}
	for seed:int in range(1,201):
		state=Fixture.create(rules,seed)
		state.data.floor=3
		state.data.room=7
		state.data.trials=[]
		for floor:int in [1,2]:
			var offered:Array=rules.cycle.trial_offers(seed,floor,"regular",state.data.trials,str(state.data.theme))
			state.data.trials.append({"id":offered[0],"floor":floor,"context":"regular"})
		state.data.books.append(donor)
		if not Fixture.enter(state,"lostfound",true):
			continue
		branch=RiftEventFlow.branch_for(state,choice)
		scope=RiftRunFlow.action_scope(state,"event:lostfound:return:%d:0"%branch)
		batch=Batch.generate(state,scope,2,donor,Archive.BEFORE_CAPABILITY_AUDIT)
		if batch.get("items",[]).size()==2:break
	if not check(batch.get("items",[]).size()==2,"actual event with archived legitimate exchange draw"):
		_finish();return
	var count:int=state.data.books.size()
	var before:Dictionary=Outcome.capture(state)
	state.data.event.choice="return"
	state.data.event.branch=branch
	var plan:Dictionary={"text":choice.branches[branch].text,"actions":[{"op":"pick_books","items":batch.items,"take":1,"donor_index":count-1,"donor":donor,"scope":scope,"draws":batch.draws}]}
	if not check(RiftEventExecution.apply(state,plan),"actual exchange consumes historical book"):
		_finish();return
	state.data.event["effects"]=Outcome.changes(before,state)
	var raw:Dictionary=state.to_dict()
	raw.event.pending.erase("draws")
	var restored:RiftRunState=RiftRunState.decode(rules,JSON.parse_string(JSON.stringify(raw)),3)
	if check(restored!=null,"old revealed exchange survives upgrade"):
		var pending:Dictionary=restored.data.event.pending
		check(pending.donor==donor and pending.items==batch.items and restored.data.books.size()==count-1,"no donor duplication or replacement draw")
		var forged:Dictionary=restored.to_dict()
		forged.event.pending.donor={"id":"no_such_book","quality":0}
		check(RiftRunState.decode(rules,forged)==null,"unknown historical donor rejected")
		forged=restored.to_dict()
		forged.event.pending.draws[0].version=Archive.CURRENT
		check(RiftRunState.decode(rules,forged)==null,"historical donor cannot use current draw version")
		for row:Dictionary in restored.data.event.effects:
			if row.key=="book" and row.id==donor.id:
				var tile:Dictionary=preload("res://scripts/rift/ui/production/event/rift_event_tiles.gd").outcome(restored,row)
				check(tile.detail=="历史回执" and not tile.has("readout"),"retired book display cannot expose equipable detail")
		var current:RiftRunState=RiftRunState.decode(rules,JSON.parse_string(JSON.stringify(restored.to_dict())))
		if check(current!=null and AdventureState.is_json_value(restored.to_dict()),"historical donor proof survives strict v4"):
			check(RiftRunFlow.room_action(current,"pick_book",{"index":0}) and current.data.books.back()==batch.items[0] and current.data.books.size()==count,"exact historical revealed candidate granted")
			check(not RiftRunFlow.room_action(current,"pick_book",{"index":0}),"selection cannot be granted twice")
			check(RiftRunState.decode(rules,JSON.parse_string(JSON.stringify(current.to_dict())))!=null,"historical consumed donor receipt remains readable")
			var impossible:Dictionary=current.to_dict()
			impossible.books.append(donor)
			check(RiftRunState.decode(rules,impossible)==null,"historical receipt cannot reactivate retired inventory book")
	_finish()
func _finish()->void:
	print("LEGACY_EVENT_RESULT passed=",passed," failed=",failed)
	get_tree().quit(int(failed>0))
