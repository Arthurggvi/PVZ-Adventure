## 第四轮扩展：真实流程、中断恢复与交接完成权限。只读隔离测试档。
extends Node
const Fixture=preload("res://tests/rift/event_rework_fixture.gd")
var passed:int=0
var failed:int=0

func check(ok:bool,label:String)->bool:
	if ok: passed+=1
	else:
		failed+=1
		printerr("R4_LIFECYCLE FAIL ",label)
	return ok

func _copy(state:RiftRunState)->RiftRunState:
	return RiftRunState.decode(state.rules,JSON.parse_string(JSON.stringify(state.to_dict())))

func _wait(predicate:Callable,seconds:float=8.0)->bool:
	var until:int=Time.get_ticks_msec()+int(seconds*1000)
	while Time.get_ticks_msec()<until:
		if predicate.call():return true
		await get_tree().process_frame
	return predicate.call()

func _host(state:RiftRunState,lobby:bool=false)->RiftProgressView:
	var host:=RiftProgressView.new()
	add_child(host)
	host.setup()
	host.render(state,lobby)
	return host

func _event_interrupt(rules:RiftRunRules)->void:
	var state:RiftRunState=Fixture.create(rules)
	if not check(Fixture.enter(state,"mail"),"mail fixture"):return
	var host:RiftProgressView=_host(state)
	if not check(await _wait(func():return not host._event_view._locked),"event entry ready"):
		host.queue_free();return
	var chapter:Control=host._event_view
	var next:RiftRunState=_copy(state)
	if not check(RiftRunFlow.room_action(next,"open",{}),"real event reward"):
		host.queue_free();return
	next.data.revision+=1
	next=_copy(next)
	var completed:Array[int]=[0]
	var interruptions:Array[int]=[0]
	host.handoff_interrupted.connect(func():interruptions[0]+=1)
	if not check(host.complete_event(next,func():completed[0]+=1),"committed result starts handoff"):
		host.queue_free();return
	var epoch:RefCounted=host._presentation_epoch
	host.render(_copy(next),false)
	check(host._presentation_epoch==epoch and host._event_view==chapter and host._handoff_pending(),"equal refresh does not cancel active receipt")
	check(not host.complete_event(_copy(next),func():completed[0]+=1),"duplicate commit cannot replace running receipt")
	var newer:RiftRunState=_copy(next)
	check(RiftRunStatistics.add_time(newer,1000),"actual checkpoint time")
	newer.data.revision+=1
	host.render(newer,false,"检查点已恢复")
	check(interruptions[0]==1 and completed[0]==0 and not host._handoff_pending(),"superseded handoff cancels once without old success")
	check(host._event_view!=chapter and not chapter.is_inside_tree(),"obsolete chapter detached")
	host._finish_handoff(next,epoch)
	check(completed[0]==0,"old completion revoked")
	check(host._event_view._state==newer and host._event_view._public.stage=="result","restored receipt exact")
	if not check(await _wait(func():return not host._event_view._locked),"restored chapter unlocks"):
		host.queue_free();return
	var actual:Control=host._event_view
	host.render(_copy(newer),false)
	check(host._event_view==actual,"equal settled receipt remains same page")
	var intents:Array[String]=[]
	host.requested.connect(func(cmd:String,id:String,_args:Dictionary):
		if cmd=="action":intents.append(id))
	var leave:Button=actual._arrivals.back()
	leave.pressed.emit()
	check(intents==["continue"],"real restored continue button usable")
	var route:RiftRunState=_copy(newer)
	if check(RiftRunFlow.room_action(route,"continue",{}),"real leave event transaction"):
		route.data.revision+=1
		var done:Array[int]=[0]
		check(host.complete_event(route,func():done[0]+=1),"event departure accepted")
		check(await _wait(func():return done[0]>0) and done[0]==1 and host._state==route and is_instance_valid(host._route_view),"normal event exit reaches route exactly once")
		host.show_inventory()
		await get_tree().create_timer(.7).timeout
		check(is_instance_valid(host._inventory) and host._inventory._state.to_dict()==route.to_dict(),"event reward in actual satchel")
	host.queue_free()
	await get_tree().process_frame

func _starter(rules:RiftRunRules)->void:
	var state:RiftRunState=RiftRunState.create(rules,SaveProfileIdentity.create_uid(),19)
	var host:RiftProgressView=_host(state)
	for index:int in range(2):
		var draft:Control=host._draft_view
		if not check(await _wait(func():return is_instance_valid(draft) and not draft._busy and not draft._loading and not draft._keys.is_empty()),"starter ready "+str(index)):break
		draft._inspect(0)
		if not check(await _wait(func():return not draft._busy and not draft._active.is_empty()),"starter inspect ready "+str(index)):break
		var id:String=draft._active
		draft._choose()
		var next:RiftRunState=_copy(state)
		if not check(RiftRunFlow.choose_starter(next,id),"starter production grant "+str(index)):break
		next.data.revision+=1
		next=_copy(next)
		var done:Array[int]=[0]
		if not check(host.complete_starter(next,id,func():done[0]+=1),"starter committed handoff "+str(index)):break
		var epoch:RefCounted=host._presentation_epoch
		host.render(_copy(next),false)
		check(host._presentation_epoch==epoch and host._handoff_pending(),"starter duplicate refresh preserves handoff "+str(index))
		check(await _wait(func():return done[0]>0,12.0) and done[0]==1,"starter completes "+str(index))
		host._finish_handoff(next,epoch)
		check(done[0]==1 and host._state==next,"starter single completion "+str(index))
		state=next
	if check(state.data.phase==RiftRunState.ROUTE and is_instance_valid(host._route_view),"two starters reach actual route"):
		host.show_inventory()
		await get_tree().create_timer(.7).timeout
		check(is_instance_valid(host._inventory) and host._inventory._build.base_ids().size()==1 and host._inventory._build.projectile_ids().size()==1,"initial inventory visible")
	host.queue_free()
	await get_tree().process_frame

## 合法历史夹具：快进前两层，实际冻结并签署每份试炼；不修改正式流程。
func _boss_trials(rules:RiftRunRules)->RiftRunState:
	var state:RiftRunState=Fixture.create(rules)
	for _floor:int in range(3):
		state.data.room=RiftRunRules.ROOMS_PER_FLOOR
		state.data.route=[]
		RiftCycleFlow.end_floor(state)
		if state.data.phase==RiftRunState.FLOOR:
			if not RiftCycleFlow.choose_trial(state,state.data.trial_offers[0]):return null
	if state.data.phase!=RiftRunState.BOSS:return null
	state.data.wins+=1
	state.data.cleared+=1
	state.data.boss_wins+=1
	RiftCycleFlow.after_boss(state)
	return _copy(state)

func _trial_theme(rules:RiftRunRules)->void:
	var state:RiftRunState=_boss_trials(rules)
	if not check(state!=null,"valid two-trial boss fixture"):return
	var host:RiftProgressView=_host(state)
	for index:int in range(2):
		var desk:Control=host._trial_choice
		if not check(await _wait(func():return is_instance_valid(desk) and not desk._moving),"trial desk ready "+str(index)):break
		var available:int=-1
		for j:int in desk._tiles.size():
			if not desk._tiles[j].disabled:available=j;break
		if not check(available>=0,"real trial available"):break
		desk._select(available)
		var id:String=desk._tiles[available].id
		desk._send()
		var next:RiftRunState=_copy(state)
		if not check(RiftCycleFlow.choose_trial(next,id),"real trial choice "+str(index)):break
		next.data.revision+=1
		next=_copy(next)
		var done:Array[int]=[0]
		if not check(next!=null and host.complete_desk_choice(next,id,func():done[0]+=1),"trial handoff "+str(index)):break
		var epoch:RefCounted=host._presentation_epoch
		check(await _wait(func():return done[0]>0,12.0) and done[0]==1,"trial completes "+str(index))
		host._finish_handoff(next,epoch)
		check(done[0]==1 and host._state==next,"trial single completion "+str(index))
		state=next
	if check(state.data.phase==RiftRunState.THEME and is_instance_valid(host._theme_choice),"theme desk reached"):
		var desk:Control=host._theme_choice
		if check(await _wait(func():return not desk._moving),"theme ready"):
			desk._preview(0)
			var id:String=desk._photos[0].id
			desk._submit()
			var next:RiftRunState=_copy(state)
			if check(RiftCycleFlow.choose_theme(next,id),"real theme choice"):
				next.data.revision+=1
				next=_copy(next)
				var done:Array[int]=[0]
				if check(next!=null and host.complete_desk_choice(next,id,func():done[0]+=1),"theme handoff"):
					check(await _wait(func():return done[0]>0,12.0) and done[0]==1,"theme completes")
					check(host._state==next and next.data.floor==4 and is_instance_valid(host._route_view),"new theme authoritative route")
	host.queue_free()
	await get_tree().process_frame

func _ready()->void:
	_run.call_deferred()

func _run()->void:
	if not OS.get_user_data_dir().contains("pvz-rift-inventory-r4-audit"):
		get_tree().quit(2);return
	Global.save_service.stop_autosave()
	var rules:RiftRunRules=load(RiftModeAccess.RULES)
	await _event_interrupt(rules)
	await _starter(rules)
	await _trial_theme(rules)
	print("R4_LIFECYCLE_RESULT passed=",passed," failed=",failed)
	get_tree().quit(int(failed>0))
