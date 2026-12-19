## 原生图形环境的商店/铁匠跨桌、回执恢复与背包对账。禁止 headless 冒充过桌演出。
extends Node
const Fixture=preload("res://tests/rift/event_rework_fixture.gd")
var passed:int=0
var failed:int=0
var host:RiftProgressView

func check(ok:bool,label:String)->bool:
	if ok: passed+=1
	else:
		failed+=1
		printerr("R4_COMMERCE FAIL ",label)
	return ok

func _copy(state:RiftRunState)->RiftRunState:
	return RiftRunState.decode(state.rules,JSON.parse_string(JSON.stringify(state.to_dict())))

func _wait(predicate:Callable,seconds:float=12.0)->bool:
	var until:int=Time.get_ticks_msec()+int(seconds*1000)
	while Time.get_ticks_msec()<until:
		if predicate.call():return true
		await get_tree().process_frame
	return predicate.call()

func _route(rules:RiftRunRules,room:int)->RiftRunState:
	var state:RiftRunState=Fixture.create(rules,19)
	state.data.room=room
	state.data.sun=100000
	state.refresh_route()
	return _copy(state)

func _open(state:RiftRunState,kind:String)->RiftRunState:
	var next:RiftRunState=_copy(state)
	var id:String=""
	for candidate:String in state.data.route:
		if state.rules.kind_of(candidate)==kind:id=candidate;break
	if not check(not id.is_empty() and RiftRunFlow.select_room(next,id),"actual select "+kind):return null
	next.data.revision+=1
	next=_copy(next)
	var done:Array[int]=[0]
	if not check(next!=null and host.complete_route(id,func():done[0]+=1,next),"actual enter handoff "+kind):return null
	var epoch:RefCounted=host._presentation_epoch
	host.render(_copy(next),false)
	check(host._presentation_epoch==epoch and host._handoff_pending(),"equal notification retains entry "+kind)
	if not check(await _wait(func():return done[0]>0,25.0) and done[0]==1,"native commercial entry settled "+kind):return null
	host._finish_handoff(next,epoch)
	check(done[0]==1 and host._state==next and host._commerce_view.entry_ready and not is_instance_valid(host._route_view),"native entry once "+kind)
	return next

func _shop(state:RiftRunState)->RiftRunState:
	var shop:RiftShopRoom=host._commerce_view.room
	var before:Dictionary=state.build.inventory.to_dict()
	var next:RiftRunState=_copy(state)
	if not check(RiftRunFlow.room_action(next,"buy",{"slot":0,"quantity":7}),"actual shop purchase"):return state
	next.data.revision+=1
	next=_copy(next)
	# 直接读取已存购买结果，而非播放一次假的成交。
	host.render(next,false)
	check(host._commerce_view.state==next and shop.state==next and shop.counter.state==next,"all shop projections synchronized")
	check(not shop.counter.goods.has(0),"sold shelf item removed on reconcile")
	check(next.build.inventory.to_dict()!=before,"actual card inventory changed")
	check(not host.complete_commerce(_copy(next),true),"duplicate shop receipt rejected")
	check(not host.complete_commerce(state,true),"stale shop receipt rejected")
	host.show_inventory()
	await get_tree().create_timer(.7).timeout
	if check(is_instance_valid(host._inventory) and host._inventory._gesture.enabled,"shop satchel open"):
		check(host._inventory._state.to_dict()==next.to_dict(),"shop acquired assets exactly displayed")
		host._satchel.dismiss()
		check(await _wait(func():return not is_instance_valid(host._inventory)),"shop satchel closed")
	return next

func _forge(state:RiftRunState)->RiftRunState:
	var forge:RiftForgeRoom=host._commerce_view.room
	var args:Dictionary={}
	for uid:String in state.build.base_ids()+state.build.projectile_ids():
		for index:int in state.data.books.size():
			var candidate:Dictionary={"target":uid,"book":index,"affix":-1}
			if not RiftForgePlan.quote(state,"enchant",candidate).is_empty():
				args=candidate;break
		if not args.is_empty():break
	if not check(not args.is_empty(),"compatible forge book"):return state
	var next:RiftRunState=_copy(state)
	if not check(RiftRunFlow.room_action(next,"enchant",args),"actual forge consumes book"):return state
	next.data.revision+=1
	next=_copy(next)
	host.render(next,false)
	check(host._commerce_view.state==next and forge.state==next and forge.selection.state==next,"all forge projections synchronized")
	check(next.data.books.size()==state.data.books.size()-1,"one book consumed")
	check(not host.complete_commerce(_copy(next),true),"duplicate forge receipt rejected")
	check(await _wait(func():return not forge._arranging and not forge._mounting_tool),"forge layout reconciles")
	host.show_inventory()
	await get_tree().create_timer(.7).timeout
	if check(is_instance_valid(host._inventory) and host._inventory._gesture.enabled,"forge satchel open"):
		host._inventory._switch("book")
		check(host._inventory._collection._order.size()==next.data.books.size(),"forge book count visible")
		host._satchel.dismiss()
		check(await _wait(func():return not is_instance_valid(host._inventory)),"forge satchel closed")
	return next

func _leave(state:RiftRunState,kind:String)->void:
	var next:RiftRunState=_copy(state)
	if not check(RiftRunFlow.leave_room(next),"actual leave "+kind):return
	next.data.revision+=1
	next=_copy(next)
	var done:Array[int]=[0]
	if not check(next!=null and host.leave_commerce(next,func():done[0]+=1),"commercial departure accepted "+kind):return
	var epoch:RefCounted=host._presentation_epoch
	check(await _wait(func():return done[0]>0,25.0) and done[0]==1,"native departure settles "+kind)
	host._finish_handoff(next,epoch)
	check(done[0]==1 and host._state==next and is_instance_valid(host._route_view) and not is_instance_valid(host._commerce_view),"native departure once "+kind)

func _ready()->void:
	_run.call_deferred()

func _run()->void:
	if DisplayServer.get_name()=="headless" or not OS.get_user_data_dir().contains("pvz-rift-inventory-r4-audit"):
		get_tree().quit(2);return
	Global.save_service.stop_autosave()
	var rules:RiftRunRules=load(RiftModeAccess.RULES)
	print("R4_RENDERER ",RenderingServer.get_video_adapter_name())
	for kind:String in ["shop","blacksmith"]:
		var state:RiftRunState=_route(rules,3 if kind=="shop" else 7)
		host=RiftProgressView.new()
		add_child(host)
		host.setup()
		host.render(state,false)
		await get_tree().process_frame
		var opened:RiftRunState=await _open(state,kind)
		if opened!=null:
			opened=await _shop(opened) if kind=="shop" else await _forge(opened)
			await _leave(opened,kind)
		host.queue_free()
		await get_tree().process_frame
	print("R4_COMMERCE_RESULT passed=",passed," failed=",failed)
	get_tree().quit(int(failed>0))
