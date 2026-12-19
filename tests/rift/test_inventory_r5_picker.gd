## 事件目标选择器对抗：双击、同帧不同按钮、迟到目标回调。
extends Node
const Fixture=preload("res://tests/rift/event_rework_fixture.gd")
var passed:int=0
var failed:int=0
func check(ok:bool,label:String)->bool:
	if ok:passed+=1
	else:
		failed+=1
		printerr("R5_PICKER FAIL ",label)
	return ok
func _ready()->void:
	_run.call_deferred()
func _wait(predicate:Callable,seconds:float=8.0)->bool:
	var until:int=Time.get_ticks_msec()+int(seconds*1000)
	while Time.get_ticks_msec()<until:
		if predicate.call():return true
		await get_tree().process_frame
	return predicate.call()
func _case(rules:RiftRunRules)->void:
	var state:RiftRunState=Fixture.create(rules)
	if not check(Fixture.enter(state,"lostfound"),"lostfound fixture"):return
	var host:=RiftProgressView.new()
	add_child(host)
	host.setup()
	host.render(state,false)
	var chapter:Control=host._event_view
	if not check(await _wait(func():return not chapter._locked),"chapter unlocked"):
		host.queue_free();return
	var choice:Dictionary={}
	for option:Dictionary in chapter._public.choices:
		if option.id=="return":choice=option;break
	var button:Button
	for node:Button in chapter._body.find_children("*","Button",true,false):
		if node.text==str(choice.label).trim_suffix("。"):button=node;break
	if not check(is_instance_valid(button),"real target option"):
		host.queue_free();return
	button.pressed.emit()
	if not check(await _wait(func():return not chapter._locked) and chapter._step==0 and chapter._steps.size()==1,"real book picker"):
		host.queue_free();return
	var targets:Array[Button]=[]
	for node:Button in chapter._body.find_children("*","Button",true,false):
		if node.has_meta("target_value"):targets.append(node)
	if not check(targets.size()>=2,"two visible actual books"):
		host.queue_free();return
	var before:Dictionary=state.to_dict()
	targets[0].pressed.emit()
	var expected:Variant=chapter._args.get("book")
	# During page transition, another already delivered pressed callback must be harmless.
	targets[1].pressed.emit()
	check(chapter._step==1 and chapter._args.get("book")==expected and chapter._chosen.size()==1,"same-frame second target cannot mutate intent")
	check(await _wait(func():return not chapter._locked),"confirm page settles")
	check(state.to_dict()==before,"picker never mutates assets")
	host.queue_free()
	await get_tree().process_frame
func _run()->void:
	if not OS.get_user_data_dir().contains("pvz-rift-inventory-r5-audit"):
		get_tree().quit(2);return
	Global.save_service.stop_autosave()
	var rules:RiftRunRules=load(RiftModeAccess.RULES)
	await _case(rules)
	print("R5_PICKER_RESULT passed=",passed," failed=",failed)
	get_tree().quit(int(failed>0))
