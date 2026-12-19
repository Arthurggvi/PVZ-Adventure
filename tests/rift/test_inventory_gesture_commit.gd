## 独立交互回归：真实弹槽触发装配意图、成功后旧手势失效、离开时取消原生拖拽。
extends Node
const Interior=preload("res://scripts/rift/ui/production/rift_satchel_inventory.gd")
var passed: int=0
var failed: int=0
var commits: int=0

func check(ok: bool,label: String)->bool:
	if ok: passed+=1
	else:
		failed+=1
		printerr("RIFT_GESTURE FAIL ",label)
	return ok

func _ready()->void:
	_run.call_deferred()

func _run()->void:
	if not OS.get_user_data_dir().contains("pvz-rift-inventory-test"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	var rules: RiftRunRules=load(RiftModeAccess.RULES)
	var initial: RiftRunState=RiftRunState.create(rules,SaveProfileIdentity.create_uid(),19)
	while initial.is_starter_draft():
		if not RiftRunFlow.choose_starter(initial,RiftStartProfile.offer_id(initial.data.starter_offers[0])):
			get_tree().quit(2)
			return
	if not check(RiftRewardBundle.apply(initial,[{"op":"draw_cards","kind":"projectile","count":6}],"gesture-regression","level"),"ammo grants"):
		get_tree().quit(1)
		return
	for compact: bool in [false,true]:
		await _case(initial,compact)
	print("RIFT_GESTURE_RESULT passed=",passed," failed=",failed)
	get_tree().quit(int(failed>0))

func _case(initial: RiftRunState,compact: bool)->void:
	var state: RiftRunState=RiftRunState.decode(initial.rules,initial.to_dict())
	var view:=Interior.new()
	view.size=Vector2(1336,752)
	add_child(view)
	view.setup_run(state,compact)
	view.fit_satchel()
	await get_tree().process_frame
	view._switch("projectile")
	var ammo: String=""
	for uid: String in state.build.projectile_ids():
		if uid!=state.build.sockets(view._uid)[0] and view._can_equip(0,uid):
			ammo=uid
			break
	if not check(not ammo.is_empty(),"valid replacement"):
		view.queue_free()
		return
	# 接入生产装配操作，模拟仓库已提交的新版本，不直接篡改槽位或 UI。
	view.equip_requested.connect(func(base: String,slot: int,uid: String):
		var next: RiftRunState=RiftRunState.decode(view._state.rules,view._state.to_dict())
		if check(RiftRunFlow.equip(next,base,slot,uid),"actual equip accepted"):
			next.data.revision+=1
			commits+=1
			check(view.update_run(next),"committed equip rebind"))
	var previous: int=commits
	var target: RiftAssemblyDrag=view._stage._slots[0]
	view._drag_start(ammo)
	var data: Dictionary=view._gesture.payload()
	check(target._can_drop_data(Vector2.ZERO,data),"actual slot accepts drag")
	target._drop_data(Vector2.ZERO,data)
	check(commits==previous+1 and view._build.sockets(view._uid)[0]==ammo and not view._gesture.accepts(data),"single committed equip and revoke gesture")
	target._drop_data(Vector2.ZERO,data)
	check(commits==previous+1,"detached target rejects second drop")
	await get_tree().process_frame
	var current: RiftAssemblyDrag=view._stage._slots[0]
	view._drag_start(ammo)
	var closing: Dictionary=view._gesture.payload()
	current.force_drag(closing,Control.new())
	check(get_viewport().gui_is_dragging(),"native drag before close")
	remove_child(view)
	check(not view._gesture.accepts(closing),"forced detach revokes intent synchronously")
	await get_tree().process_frame
	check(not get_viewport().gui_is_dragging() and not view._gesture.accepts(closing),"closing view revokes native drag")
	view.queue_free()
	await get_tree().process_frame
