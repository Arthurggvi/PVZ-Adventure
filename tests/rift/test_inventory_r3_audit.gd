## 第三轮对抗审计；直接调用正式视图和操作按钮。故意保留失败断言。
extends Node
const Fixture=preload("res://tests/rift/event_rework_fixture.gd")
const Interior=preload("res://scripts/rift/ui/production/rift_satchel_inventory.gd")
const Satchel=preload("res://scripts/rift/ui/production/rift_satchel_view.gd")
var passed:int=0
var failed:int=0
var intents:Array[Dictionary]=[]

func check(ok:bool,label:String)->bool:
	if ok: passed+=1
	else:
		failed+=1
		printerr("R3 FAIL ",label)
	return ok

func clone_run(state:RiftRunState)->RiftRunState:
	return RiftRunState.decode(state.rules,JSON.parse_string(JSON.stringify(state.to_dict())))

func _ready()->void:
	_run.call_deferred()

func _view(state:RiftRunState,compact:bool)->RiftInventoryView:
	var view:=Interior.new()
	view.size=Vector2(1336,752)
	add_child(view)
	view.setup_run(state,compact)
	view.fit_satchel()
	view.equip_requested.connect(func(base:String,slot:int,ammo:String):
		intents.append({"base":base,"slot":slot,"ammo":ammo}))
	return view

func _active_quote(view:RiftInventoryView,base:String,ammo:String)->Button:
	view._switch("base")
	view._choose_card(base)
	view._switch("projectile")
	view._select_item(ammo)
	return view._detail._equip_button

func _fixture(rules:RiftRunRules)->RiftRunState:
	var state:RiftRunState=Fixture.create(rules)
	# Add dense rewards to expose cross-page selection and scroll placement.
	if state==null or not RiftRewardBundle.apply(state,[{"op":"draw_cards","kind":"base","count":15},{"op":"draw_cards","kind":"projectile","count":15},{"op":"draw_catalog_books","count":15}],"r3-fixture","level"):
		return null
	return clone_run(state)

func _actions(state:RiftRunState,compact:bool)->void:
	var view:RiftInventoryView=_view(clone_run(state),compact)
	await get_tree().process_frame
	var bases:Array[String]=view._build.base_ids().filter(func(id):return not view._build.sockets(id).is_empty())
	var first:String=bases[0]
	var second:String=bases[1]
	var ammo:String=""
	for id:String in view._build.projectile_ids():
		if id!=view._build.sockets(first)[0] and id!=view._build.sockets(second)[0] and view._build.can_equip(first,0,id) and view._build.can_equip(second,0,id):
			ammo=id
			break
	if not check(not ammo.is_empty(),"two legal targets and one ammo compact="+str(compact)):
		view.queue_free()
		return
	var old_action:Button=_active_quote(view,first,ammo)
	if not check(is_instance_valid(old_action) and not old_action.disabled,"active real inspector action"):
		view.queue_free()
		return
	var old_info:Button=view._detail._preview._info
	view._switch("base")
	view._choose_card(second)
	check(not old_action.is_inside_tree(),"obsolete action detached")
	var count:int=intents.size()
	old_action.pressed.emit()
	check(intents.size()==count,"detached inspector action cannot equip another base compact="+str(compact))
	if intents.size()!=count: print("STALE_ACTION previous=",first," current=",second," emitted=",intents.back())
	# Hidden persistent preview button must not retain a model from the previous quote.
	check(old_info.get_meta("assembly_detail",{}).is_empty(),"hidden preview clears previous quote compact="+str(compact))
	# Model-specific button from the old detail tree must not create a floating panel.
	view._switch("book")
	var header:Node=view._detail._body.get_child(0)
	var info:Button=header.get_child(header.get_child_count()-1)
	view._switch("base")
	info.pressed.emit()
	check(not is_instance_valid(view._hover_service._panel) and view._hover_service._payload.is_empty(),"detached detail cannot pin ghost tooltip compact="+str(compact))
	view._hover_service.dismiss()
	# A normal navigation path: old base near end, switch to projectile, press next base.
	view._choose_card(first)
	view._switch("projectile")
	view._change_base(1)
	var visible:Array=[]
	for row:Node in view._collection._list.get_children():
		var m:Dictionary=row.get_meta("assembly_detail",{})
		if m.get("kind")=="base":visible.append(m.uid)
	check(visible.has(view._uid),"base navigation aligns selected card and visible page compact="+str(compact))
	print("NAV selected=",view._uid," visible=",visible)
	view.queue_free()
	await get_tree().process_frame

func _close(state:RiftRunState)->void:
	var source:=Control.new()
	source.size=Vector2(1440,810)
	add_child(source)
	var satchel:=Satchel.new()
	add_child(satchel)
	satchel.size=Vector2(1440,810)
	satchel.setup(clone_run(state),source,func(base:String,slot:int,ammo:String): intents.append({"base":base,"slot":slot,"ammo":ammo}))
	await get_tree().create_timer(0.65).timeout
	var view:RiftInventoryView=satchel.inventory
	view._switch("projectile")
	var ammo:String=view._build.projectile_ids().back()
	view._drag_start(ammo)
	var token:Dictionary=view._gesture.payload()
	var row:Control=view._collection._list.get_child(0)
	row.force_drag(token,Control.new())
	if check(get_viewport().gui_is_dragging(),"native close test drag started"):
		satchel.dismiss()
		check(not get_viewport().gui_is_dragging() and not view._gesture.accepts(token),"dismiss immediately cancels drag before close animation")
		print("CLOSING active=",get_viewport().gui_is_dragging()," token=",view._gesture.accepts(token)," mouse_lock=",view.mouse_behavior_recursive)
	# 正常收合完成后的宿主释放；与正式 RiftProgressView._drop_satchel 同序。
	var closed: Array[bool]=[false]
	satchel.closed.connect(func():
		closed[0]=true
		satchel.release_source()
		remove_child(satchel)
		satchel.queue_free(),CONNECT_ONE_SHOT)
	if "--early-detach" in OS.get_cmdline_user_args():
		satchel.release_source()
		remove_child(satchel)
		satchel.queue_free()
	else:
		await get_tree().create_timer(0.65).timeout
		check(closed[0],"normal close callback completed")
	source.queue_free()
	await get_tree().process_frame

func _handoff(state:RiftRunState)->void:
	var room_state:RiftRunState=clone_run(state)
	for id:String in room_state.data.route:
		if RiftRunRules.is_combat(room_state.rules.kind_of(id)):
			if RiftRunFlow.select_room(room_state,id):break
	if not check(room_state.data.phase==RiftRunState.ROOM,"encounter fixture"):return
	var next:RiftRunState=clone_run(room_state)
	next.data.revision+=1
	next.data.books.append(room_state.data.books[0].duplicate(true))
	var host:=RiftProgressView.new()
	add_child(host)
	host.setup()
	host.show_encounter(next)
	host.show_encounter(room_state)
	check(host._state==next,"encounter handoff rejects older same-run state")
	host.queue_free()
	await get_tree().process_frame

func _run()->void:
	if not OS.get_user_data_dir().contains("pvz-rift-inventory-r3-audit"):
		get_tree().quit(2);return
	Global.save_service.stop_autosave()
	var rules:RiftRunRules=load(RiftModeAccess.RULES)
	var state:RiftRunState=_fixture(rules)
	if not check(state!=null and state.data.books.size()>0 and state.build.base_ids().size()>5,"valid fixture"):
		get_tree().quit(1);return
	if "--close-only" in OS.get_cmdline_user_args():
		await _close(state)
	else:
		for compact:bool in [false,true]:
			await _actions(state,compact)
		await _handoff(state)
	print("RIFT_R3_RESULT passed=",passed," failed=",failed)
	get_tree().quit(int(failed>0))
