## 后续领取的操作与预览必须共用本页权限；真实回执连续提交，保留原资产约束。
extends Node
const Fixture=preload("res://tests/rift/event_rework_fixture.gd")
var passed:int=0
var failed:int=0
func check(ok:bool,label:String)->bool:
	if ok:passed+=1
	else:
		failed+=1
		printerr("R5_FOLLOWUP FAIL ",label)
	return ok
func _ready()->void:
	_run.call_deferred()
func _copy(state:RiftRunState)->RiftRunState:
	return RiftRunState.decode(state.rules,JSON.parse_string(JSON.stringify(state.to_dict())))
func _wait(chapter:Control)->bool:
	var end:int=Time.get_ticks_msec()+10000
	while Time.get_ticks_msec()<end:
		if not chapter._locked:return true
		await get_tree().process_frame
	return false
func _host(state:RiftRunState)->RiftProgressView:
	var host:=RiftProgressView.new()
	add_child(host)
	host.setup()
	host.render(state,false)
	return host
func _rows(chapter:Control)->Array[Button]:
	var result:Array[Button]=[]
	for node:Button in chapter._body.find_children("*","Button",true,false):
		if node.has_meta("target_value") and not node.disabled:result.append(node)
	return result

func _star(rules:RiftRunRules)->void:
	var state:RiftRunState=Fixture.create(rules)
	if not check(Fixture.enter(state,"forge") and RiftRunFlow.room_action(state,"light_early",{}) and state.data.event.pending.kind=="stars","formal star followup fixture"):return
	var host:RiftProgressView=_host(state)
	var chapter:Control=host._event_view
	if not check(await _wait(chapter),"star restored page unlocked"):host.queue_free();return
	var rows:Array[Button]=_rows(chapter)
	if not check(rows.size()>=2,"at least two eligible plants"):host.queue_free();return
	var intents:Array[Dictionary]=[]
	host.requested.connect(func(cmd:String,id:String,args:Dictionary):
		if cmd=="action":intents.append({"id":id,"args":args.duplicate(true)}))
	var uid:String=str(rows[0].get_meta("target_value"))
	var before:int=chapter._props._revision
	rows[0].disabled=true
	rows[0].pressed.emit()
	check(intents.is_empty() and chapter._props._revision==before and not chapter._locked,"disabled star cannot preview")
	rows[0].disabled=false
	rows[0].pressed.emit()
	var projected:int=chapter._props._revision
	rows[1].pressed.emit()
	check(projected==before+1 and chapter._props._revision==projected and intents==[{"id":"pick_star","args":{"target":uid}}],"second star cannot replace first preview")
	var next:RiftRunState=_copy(state)
	if check(RiftRunFlow.room_action(next,"pick_star",{"target":uid}),"formal star actual operation"):
		next.data.revision+=1
		var done:Array[int]=[0]
		check(host.complete_event(next,func():done[0]+=1),"star receipt accepted")
		check(await _wait(chapter) and done[0]==1 and chapter._public.stage=="result","star result unlocked")
		check(int(next.build.inventory.card(uid).stars)==int(state.build.inventory.card(uid).stars)+1,"exact one star")
	host.queue_free()
	await get_tree().process_frame

func _compound()->void:
	var rules:RiftRunRules=load("res://resources/rift/run_event_rework_v2.tres")
	var state:RiftRunState=Fixture.create(rules)
	if not check(Fixture.enter(state,"pages"),"staged compound fixture"):return
	var choice:Dictionary=rules.events.events["pages"].choices[0]
	if not check(RiftRunFlow.room_action(state,choice.id,Fixture.arguments(state,str(choice.target))) and state.data.event.pending.kind=="compound","real compound pending"):return
	var host:RiftProgressView=_host(state)
	var chapter:Control=host._event_view
	var intents:Array[Dictionary]=[]
	host.requested.connect(func(cmd:String,id:String,args:Dictionary):
		if cmd=="action":intents.append({"id":id,"args":args.duplicate(true)}))
	var count:int=int(state.data.event.pending.count)
	var initial:int=state.data.books.size()
	for round_index:int in range(count):
		if not check(await _wait(chapter),"compound round ready "+str(round_index)):break
		var rows:Array[Button]=_rows(chapter)
		if not check(not rows.is_empty(),"actual compound choices"):break
		var id:int=int(rows[0].get_meta("target_value"))
		var old:int=intents.size()
		rows[0].pressed.emit()
		rows[0].pressed.emit()
		if rows.size()>1:rows[1].pressed.emit()
		if not check(intents.size()==old+1 and intents.back()=={"id":"compound_pick","args":{"index":id}},"one material intent per page"):break
		var next:RiftRunState=_copy(state)
		if not check(RiftRunFlow.room_action(next,"compound_pick",{"index":id}),"actual compound operation"):break
		next.data.revision+=1
		var done:Array[int]=[0]
		if not check(host.complete_event(next,func():done[0]+=1),"compound receipt accepted"):break
		check(await _wait(chapter) and done[0]==1 and chapter._state.to_dict()==next.to_dict(),"compound receipt complete")
		state=next
	check(state.data.event.stage=="result" and state.data.books.size()==initial-count+1,"exact material consumption and one output")
	check(str(state.data.books.back().id).begins_with(RiftEventComposite.PREFIX),"actual composite in inventory")
	host.queue_free()
	await get_tree().process_frame

func _run()->void:
	if not OS.get_user_data_dir().contains("pvz-rift-inventory-r5-audit"):
		get_tree().quit(2);return
	Global.save_service.stop_autosave()
	await _star(load(RiftModeAccess.RULES))
	await _compound()
	print("R5_FOLLOWUP_RESULT passed=",passed," failed=",failed)
	get_tree().quit(int(failed>0))
