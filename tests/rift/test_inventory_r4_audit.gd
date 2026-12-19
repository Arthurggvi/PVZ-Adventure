## 第四轮：正常领奖/跨房间交接、回执补读、重复完成通知与原生输入边界。
extends Node
const Fixture=preload("res://tests/rift/event_rework_fixture.gd")
const Interior=preload("res://scripts/rift/ui/production/rift_satchel_inventory.gd")
var passed:int=0
var failed:int=0

func check(ok:bool,label:String)->bool:
	if ok: passed+=1
	else:
		failed+=1
		printerr("RIFT_R4 FAIL ",label)
	return ok

func _copy(state:RiftRunState)->RiftRunState:
	return RiftRunState.decode(state.rules,JSON.parse_string(JSON.stringify(state.to_dict())))

func _ready()->void:
	_run.call_deferred()

func _host(state:RiftRunState)->RiftProgressView:
	var host:=RiftProgressView.new()
	add_child(host)
	host.setup()
	host.render(state,false)
	return host

func _ready_event(host:RiftProgressView)->bool:
	for _frame:int in range(480):
		if not host._event_view._locked:return true
		await get_tree().process_frame
	return false

## 同房间真实事务已成功，通用刷新必须读出新回执而非仅更新父指针。
func _event_reconcile(rules:RiftRunRules)->void:
	var state:RiftRunState=Fixture.create(rules)
	if not check(Fixture.enter(state,"mail"),"mail fixture"):return
	var host:RiftProgressView=_host(state)
	if not check(await _ready_event(host),"mail entry ready"):
		host.queue_free();return
	var next:RiftRunState=_copy(state)
	var before:int=state.build.base_ids().size()+state.build.projectile_ids().size()
	if not check(RiftRunFlow.room_action(next,"open",{}),"real mail reward"):
		host.queue_free();return
	next.data.revision+=1
	next=_copy(next)
	if not check(next!=null and next.build.base_ids().size()+next.build.projectile_ids().size()>before,"actual card granted"):
		host.queue_free();return
	host.render(next,false)
	await get_tree().process_frame
	check(host._state==next,"new authoritative host state")
	check(host._event_view._state.data.revision==next.data.revision and host._event_view._public.stage==next.data.event.stage,"same-room refresh projects committed receipt")
	print("EVENT_REFRESH host_rev=",host._state.data.revision," child_rev=",host._event_view._state.data.revision," host_stage=",next.data.event.stage," child_stage=",host._event_view._public.stage)
	host.queue_free()
	await get_tree().process_frame

## 同一份已存结果连续通知不应重播或重复释放控制器。
func _completion(rules:RiftRunRules)->void:
	var state:RiftRunState=Fixture.create(rules)
	if not check(Fixture.enter(state,"mail"),"duplicate event fixture"):return
	var host:RiftProgressView=_host(state)
	if not check(await _ready_event(host),"duplicate event ready"):
		host.queue_free();return
	var next:RiftRunState=_copy(state)
	if not check(RiftRunFlow.room_action(next,"open",{}),"duplicate fixture actual reward"):
		host.queue_free();return
	next.data.revision+=1
	var calls:Array[int]=[0]
	var done:=func(): calls[0]+=1
	if check(host.complete_event(next,done),"first event completion accepted"):
		for _frame:int in range(600):
			if calls[0]>0:break
			await get_tree().process_frame
		check(calls[0]==1,"first completion delivered once")
		var epoch:RefCounted=host._presentation_epoch
		host._finish_handoff(next,epoch)
		check(calls[0]==1,"duplicate current-epoch completion ignored")
		# 正常控制器有输入锁；此处为专门注入已提交结果的重复交付。
		var repeated:bool=host.complete_event(_copy(next),done)
		check(not repeated,"duplicate committed event cannot start second presentation")
		print("DUPLICATE_EVENT accepted=",repeated," callback_count=",calls[0])
	host.queue_free()
	await get_tree().process_frame

## 连续两个真实等级奖励，检查宿主、子桌、背包和库存守恒。
func _levels(rules:RiftRunRules)->void:
	# 使用真实抽取器寻找两轮都含目标奖励的种子，而不是篡改冻结候选。
	var seed_value:int=-1
	for candidate:int in range(1,512):
		if "books" in RiftOfferGenerator.levels(rules,candidate,1) and "cards" in RiftOfferGenerator.levels(rules,candidate,2):
			seed_value=candidate
			break
	if not check(seed_value>0,"seed supports both legitimate reward choices"):return
	var state:RiftRunState=Fixture.create(rules,seed_value)
	state.data.xp=rules.level_threshold(2)
	state.after_room()
	state=_copy(state)
	if not check(state!=null and state.data.phase==RiftRunState.LEVEL,"two level fixture"):return
	var host:RiftProgressView=_host(state)
	for round_index:int in range(2):
		var desk:Control=host._level_choice
		if not check(is_instance_valid(desk),"actual level desk round "+str(round_index)):break
		for _frame:int in range(360):
			if not desk._moving:break
			await get_tree().process_frame
		if not check(not desk._moving,"level cards ready "+str(round_index)):break
		var id:String="books" if round_index==0 else "cards"
		var selected:Control
		for tile:Control in desk._tiles:
			if tile.id==id:selected=tile;break
		if not check(is_instance_valid(selected),"frozen choice "+id):break
		desk._choose(selected)
		var next:RiftRunState=_copy(state)
		var old_books:int=state.data.books.size()
		var old_cards:int=state.build.base_ids().size()+state.build.projectile_ids().size()
		if not check(RiftRunFlow.choose_level(next,id),"actual level grant "+id):break
		next.data.revision+=1
		next=_copy(next)
		var calls:Array[int]=[0]
		if not check(host.complete_desk_choice(next,id,func():calls[0]+=1),"actual desk accepts "+id):break
		for _frame:int in range(850):
			if calls[0]>0:break
			await get_tree().process_frame
		check(calls[0]==1,"level animation unlock once "+id)
		check(host._state==next,"level host state "+id)
		check(next.data.books.size()-old_books==(3 if id=="books" else 0) and next.build.base_ids().size()+next.build.projectile_ids().size()-old_cards==(3 if id=="cards" else 0),"level exact reward "+id)
		state=next
		if state.data.phase!=RiftRunState.LEVEL:break
	if check(state.data.phase==RiftRunState.ROUTE and is_instance_valid(host._route_view),"both levels returned to route"):
		host.show_inventory()
		await get_tree().create_timer(0.7).timeout
		var view:RiftInventoryView=host._inventory
		if check(is_instance_valid(view) and view._gesture.enabled,"actual bag opened after levels"):
			view._switch("book")
			check(view._collection._order.size()==state.data.books.size(),"level reward visible count")
			for category:String in ["base","projectile"]:
				view._switch(category)
				check(view._collection._order.size()==state.build.inventory.ids(category).size(),"level reward visible "+category)
			check(view._state.to_dict()==state.to_dict(),"all acquired assets identical")
	host.queue_free()
	await get_tree().process_frame

func _run()->void:
	if not OS.get_user_data_dir().contains("pvz-rift-inventory-r4-audit"):
		get_tree().quit(2);return
	Global.save_service.stop_autosave()
	var rules:RiftRunRules=load(RiftModeAccess.RULES)
	await _event_reconcile(rules)
	await _completion(rules)
	await _levels(rules)
	print("RIFT_R4_RESULT passed=",passed," failed=",failed)
	get_tree().quit(int(failed>0))
