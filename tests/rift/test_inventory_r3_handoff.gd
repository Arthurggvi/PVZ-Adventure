## 验证发布身份、正向右栏装配与正式演出交接。仅使用隔离目录。
extends Node
const Fixture=preload("res://tests/rift/event_rework_fixture.gd")
var passed:int=0
var failed:int=0

func check(ok:bool,label:String)->bool:
	if ok: passed+=1
	else:
		failed+=1
		printerr("RIFT_R3_HANDOFF FAIL ",label)
	return ok

func _ready()->void:
	_run.call_deferred()

func _copy(state:RiftRunState)->RiftRunState:
	return RiftRunState.decode(state.rules,JSON.parse_string(JSON.stringify(state.to_dict())))

func _done(counter:Array[int])->void:
	counter[0]+=1

## 运行真实装配按钮；有效按钮必须仍然能执行，并只能执行一次。
func _inspector(state:RiftRunState,compact:bool)->void:
	var view:=RiftInventoryView.new()
	add_child(view)
	view.setup_run(_copy(state),compact)
	view._switch("base")
	view._choose_card(view._build.base_ids()[0])
	view._switch("projectile")
	var ammo:String=""
	for uid:String in view._build.projectile_ids():
		if uid!=view._build.sockets(view._uid)[0] and view._can_equip(0,uid):
			ammo=uid
			break
	if not check(not ammo.is_empty(),"inspector candidate"):
		view.queue_free()
		return
	view._select_item(ammo)
	var button:Button=view._detail._equip_button
	var base:String=view._uid
	var calls:Array[Dictionary]=[]
	view.equip_requested.connect(func(uid:String,slot:int,projectile:String):
		var next:RiftRunState=_copy(view._state)
		if check(RiftRunFlow.equip(next,uid,slot,projectile),"production equip operation"):
			next.data.revision+=1
			calls.append({"base":uid,"slot":slot,"ammo":projectile})
			check(view.update_run(next),"positive quote committed rebind"))
	if check(is_instance_valid(button) and not button.disabled,"valid action button"):
		button.pressed.emit()
		button.pressed.emit()
		check(calls==[{"base":base,"slot":0,"ammo":ammo}] and view._build.sockets(base)[0]==ammo,"positive quote executes exact target once")
	# Disabled phase blocks even a synthetic late signal and does not change selection.
	view.set_interaction_enabled(false)
	var prior:String=view._uid
	view._change_base(1)
	check(view._uid==prior,"disabled phase prevents base selection")
	view.queue_free()
	await get_tree().process_frame

## 真实选择桌接纳状态之后，正常的相纸演出必须交还一次操作权限。
func _route(state:RiftRunState)->void:
	var host:=RiftProgressView.new()
	add_child(host)
	host.setup()
	host.render(state,false)
	var next:RiftRunState=_copy(state)
	var id:String=""
	for option:String in next.data.route:
		if RiftRunRules.is_combat(next.rules.kind_of(option)):
			id=option
			break
	if not check(not id.is_empty() and RiftRunFlow.select_room(next,id),"real combat route selection"):
		host.queue_free();return
	next.data.revision+=1
	var calls:Array[int]=[0]
	if check(host.complete_route(id,_done.bind(calls),next),"route handoff accepts published result"):
		check(host._state==next,"route immediately publishes new snapshot")
		var epoch:RefCounted=host._presentation_epoch
		await get_tree().create_timer(2.6).timeout
		check(calls[0]==1,"normal route handoff releases controller once")
		host.show_encounter(next)
		var current:RefCounted=host._presentation_epoch
		host._finish_handoff(next,epoch)
		check(calls[0]==1 and current!=epoch,"superseded callback of same snapshot ignored")
		var stale:RiftRunState=_copy(state)
		host.render(stale,false)
		check(host._state==next and host._presentation_epoch==current,"rejected stale render leaves publication identity")
		var conflict:RiftRunState=_copy(next)
		conflict.data.books.clear()
		host.show_encounter(conflict)
		check(host._state==next and host._presentation_epoch==current,"same-revision conflict rejected at direct encounter")
		var unrelated:RiftRunState=Fixture.create(state.rules)
		host.render(unrelated,false)
		check(host._state==next,"unrelated active run cannot replace current view")
	host.queue_free()
	await get_tree().process_frame

## 事件正常接受真实收益：不能为了拒绝旧回调而吞掉正常事件结果。
func _event(state:RiftRunState)->void:
	var event:RiftRunState=_copy(state)
	if not check(Fixture.enter(event,"mail"),"event fixture enters mail"): return
	var host:=RiftProgressView.new()
	add_child(host)
	host.setup()
	host.render(event,false)
	# 模拟正常玩家：章节入场/朗读完毕才允许选择，不重入尚未结束的阅读。
	for _frame: int in range(360):
		if not host._event_view._locked: break
		await get_tree().process_frame
	if not check(not host._event_view._locked,"event entry settles before choice"):
		host.queue_free();return
	var next:RiftRunState=_copy(event)
	if not check(RiftRunFlow.room_action(next,"open",{}),"mail reward transaction"):
		host.queue_free();return
	next.data.revision+=1
	var calls:Array[int]=[0]
	if check(host.complete_event(next,_done.bind(calls)),"event handoff accepts actual result"):
		var epoch:RefCounted=host._presentation_epoch
		check(host._state==next,"event publishes exact reward snapshot")
		check(not host.complete_event(event,_done.bind(calls)) and host._presentation_epoch==epoch,"event rejects stale callback before animation")
		for _frame: int in range(600):
			if calls[0]>0: break
			await get_tree().process_frame
		check(calls[0]==1,"normal event presentation releases controller once")
	host.queue_free()
	await get_tree().process_frame

func _run()->void:
	if not OS.get_user_data_dir().contains("pvz-rift-inventory-r3-audit"):
		get_tree().quit(2);return
	Global.save_service.stop_autosave()
	var rules:RiftRunRules=load(RiftModeAccess.RULES)
	var state:RiftRunState=Fixture.create(rules)
	if not check(state!=null,"fixture ready"):
		get_tree().quit(1);return
	for compact:bool in [false,true]: await _inspector(state,compact)
	await _route(_copy(state))
	await _event(_copy(state))
	print("RIFT_R3_HANDOFF_RESULT passed=",passed," failed=",failed)
	get_tree().quit(int(failed>0))
