## 事件目标选择器扩展对抗：真实控件、分页、跨步骤回调、预览权限与正常提交。
extends Node
const Fixture=preload("res://tests/rift/event_rework_fixture.gd")
var passed:int=0
var failed:int=0

func check(ok:bool,label:String)->bool:
	if ok:passed+=1
	else:
		failed+=1
		printerr("R5_PICKER_EDGES FAIL ",label)
	return ok

func _ready()->void:
	_run.call_deferred()

func _copy(state:RiftRunState)->RiftRunState:
	return RiftRunState.decode(state.rules,JSON.parse_string(JSON.stringify(state.to_dict())))

func _wait(chapter:Control,seconds:float=10.0)->bool:
	var end:int=Time.get_ticks_msec()+int(seconds*1000)
	while Time.get_ticks_msec()<end:
		if is_instance_valid(chapter) and not chapter._locked:return true
		await get_tree().process_frame
	return false

func _host(state:RiftRunState)->RiftProgressView:
	var host:=RiftProgressView.new()
	add_child(host)
	host.setup()
	host.render(state,false)
	return host

func _button(chapter:Control,caption:String)->Button:
	for node:Button in chapter._body.find_children("*","Button",true,false):
		if node.text==caption:return node
	return null

func _targets(chapter:Control)->Array[Button]:
	var rows:Array[Button]=[]
	for node:Button in chapter._body.find_children("*","Button",true,false):
		if node.has_meta("target_value") and not node.disabled:rows.append(node)
	return rows

func _option(chapter:Control,id:String)->Button:
	for option:Dictionary in chapter._public.choices:
		if option.id==id:return _button(chapter,str(option.label).trim_suffix("。"))
	return null

func _fingerprint(chapter:Control)->Array:
	return [chapter._action,chapter._step,chapter._page,chapter._args.duplicate(true),chapter._chosen.duplicate(),chapter._props._revision]

func _page_edges(rules:RiftRunRules)->void:
	var state:RiftRunState=Fixture.create(rules)
	if not check(RiftRewardBundle.apply(state,[{"op":"draw_catalog_books","count":10}],"picker-dense","level") and Fixture.enter(state,"lostfound"),"dense formal event fixture"):return
	var host:RiftProgressView=_host(state)
	var chapter:Control=host._event_view
	if not check(await _wait(chapter),"formal chapter ready"):host.queue_free();return
	var before:Dictionary=state.to_dict()
	var requests:Array[String]=[]
	host.requested.connect(func(cmd:String,id:String,_args:Dictionary):requests.append(cmd+":"+id))
	var choice:Button=_option(chapter,"return")
	if not check(is_instance_valid(choice),"return option"):host.queue_free();return
	chapter.mouse_behavior_recursive=Control.MOUSE_BEHAVIOR_DISABLED
	choice.pressed.emit()
	check(chapter._action.is_empty() and not chapter._locked,"covered chapter cannot start picker")
	chapter.mouse_behavior_recursive=Control.MOUSE_BEHAVIOR_INHERITED
	choice.pressed.emit()
	if not check(await _wait(chapter) and chapter._step==0,"dense picker ready"):host.queue_free();return
	var prev:Button=_button(chapter,"‹")
	var next:Button=_button(chapter,"›")
	var targets:Array[Button]=_targets(chapter)
	if not check(is_instance_valid(prev) and prev.disabled and is_instance_valid(next) and not next.disabled and targets.size()==6,"actual first page boundaries"):host.queue_free();return
	var initial:Array=_fingerprint(chapter)
	prev.pressed.emit()
	check(_fingerprint(chapter)==initial and not chapter._locked,"disabled previous inert")
	var old_back:Button=chapter._back_button
	next.pressed.emit()
	var locked:Array=_fingerprint(chapter)
	targets[0].pressed.emit()
	old_back.pressed.emit()
	next.pressed.emit()
	chapter._tools[0].pressed.emit()
	check(chapter._locked and chapter._page==1 and _fingerprint(chapter)==locked and requests.is_empty(),"page change claims before every other mutation")
	if not check(await _wait(chapter) and _targets(chapter).size()==6,"second page ready"):host.queue_free();return
	check(int(_targets(chapter)[0].get_meta("target_value"))==6,"second page real book identity")
	var old_target:Button=_targets(chapter)[0]
	var old_next:Button=_button(chapter,"›")
	old_back=chapter._back_button
	# 正式重建函数同步移出旧节点；在 queue_free 实际发生前送达旧信号。
	chapter._render_picker()
	var same:Array=_fingerprint(chapter)
	old_target.pressed.emit()
	old_next.pressed.emit()
	old_back.pressed.emit()
	check(not chapter._locked and _fingerprint(chapter)==same,"detached previous generation inert")
	var target:Button=_targets(chapter)[0]
	var selected:Variant=target.get_meta("target_value")
	target.pressed.emit()
	if not check(await _wait(chapter) and chapter._step==1 and chapter._args.book==selected,"selected exact second page book"):host.queue_free();return
	var back:Button=chapter._back_button
	back.pressed.emit()
	var restored:Array=_fingerprint(chapter)
	back.pressed.emit()
	check(chapter._step==0 and chapter._args.is_empty() and chapter._chosen.is_empty() and _fingerprint(chapter)==restored,"double back consumes one step")
	if not check(await _wait(chapter),"back to picker settles"):host.queue_free();return
	# 当前页键盘取消经真实返回按钮取得相同权限。
	var key:=InputEventAction.new()
	key.action="ui_cancel"
	key.pressed=true
	chapter._unhandled_input(key)
	chapter._unhandled_input(key)
	check(await _wait(chapter) and chapter._action.is_empty() and chapter._steps.is_empty() and chapter._args.is_empty() and chapter._chosen.is_empty(),"keyboard cancels once and clears all selection facts")
	check(state.to_dict()==before and requests.is_empty(),"local interactions no asset transactions")
	host.queue_free()
	await get_tree().process_frame

func _two_step()->void:
	var rules:RiftRunRules=load("res://resources/rift/run_event_rework_v2.tres")
	var state:RiftRunState=Fixture.create(rules)
	if not check(Fixture.enter(state,"gear"),"staged v2 multi-step fixture"):return
	var host:RiftProgressView=_host(state)
	var chapter:Control=host._event_view
	if not check(await _wait(chapter),"multi-step chapter ready"):host.queue_free();return
	var option:Dictionary=chapter._public.choices[0]
	var choice:Button=_option(chapter,str(option.id))
	if not check(is_instance_valid(choice) and not choice.disabled,"gear actual choice"):host.queue_free();return
	choice.pressed.emit()
	if not check(await _wait(chapter) and chapter._steps.size()==2,"gear target picker ready"):host.queue_free();return
	var rows:Array[Button]=_targets(chapter)
	if not check(not rows.is_empty(),"eligible actual base"):host.queue_free();return
	var uid:String=str(rows[0].get_meta("target_value"))
	rows[0].pressed.emit()
	if rows.size()>1:rows[1].pressed.emit()
	check(chapter._step==1 and chapter._args=={"target":uid},"second target signal cannot fill next field")
	if not check(await _wait(chapter),"slot picker ready"):host.queue_free();return
	var slots:Array[Button]=_targets(chapter)
	if not check(not slots.is_empty(),"eligible actual socket"):host.queue_free();return
	var slot:int=int(slots[0].get_meta("target_value"))
	slots[0].pressed.emit()
	slots[0].pressed.emit()
	check(await _wait(chapter) and chapter._step==2 and chapter._args=={"target":uid,"slot":slot},"exact two-step selection")
	var intents:Array[Dictionary]=[]
	host.requested.connect(func(cmd:String,id:String,args:Dictionary):
		if cmd=="action":intents.append({"id":id,"args":args.duplicate(true)}))
	var confirm:Button=chapter._arrivals.back()
	if check(not confirm.disabled,"real confirmation enabled"):
		confirm.pressed.emit()
		confirm.pressed.emit()
		check(intents==[{"id":option.id,"args":{"target":uid,"slot":slot}}],"exact single confirmation")
		var next:RiftRunState=_copy(state)
		if check(RiftRunFlow.room_action(next,str(option.id),intents[0].args),"production multi-target operation"):
			next.data.revision+=1
			var done:Array[int]=[0]
			check(host.complete_event(next,func():done[0]+=1),"committed multi-target receipt accepted")
			check(await _wait(chapter) and done[0]==1 and chapter._action.is_empty() and chapter._steps.is_empty(),"real receipt resets local selection")
	host.queue_free()
	await get_tree().process_frame

func _run()->void:
	if not OS.get_user_data_dir().contains("pvz-rift-inventory-r5-audit"):
		get_tree().quit(2);return
	Global.save_service.stop_autosave()
	await _page_edges(load(RiftModeAccess.RULES))
	await _two_step()
	print("R5_PICKER_EDGES_RESULT passed=",passed," failed=",failed)
	get_tree().quit(int(failed>0))
