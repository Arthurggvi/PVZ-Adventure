## 第五轮：真实正式场景控制器、存档事务、连续领取与战场回执。
extends Node
const Fixture=preload("res://tests/rift/event_rework_fixture.gd")
const Fault=preload("res://tests/support/save_disk_fault.gd")
const Source=preload("res://scripts/time/game_time_source.gd")
var passed:int=0
var failed:int=0
var rules:RiftRunRules
var repo:RiftRunRepository

class ClockSource extends Source:
	func sample()->Dictionary:
		return {"wall_ms":1796700000000,"device_ms":3600000,"boot_count":7,"session_ms":0,"desktop_compat":false}

func check(ok:bool,label:String)->bool:
	if ok:passed+=1
	else:
		failed+=1
		printerr("R5_CONTROLLER FAIL ",label)
	return ok

func _ready()->void:
	_run.call_deferred()

func wait_for(predicate:Callable,seconds:float=12.0)->bool:
	var end:int=Time.get_ticks_msec()+int(seconds*1000)
	while Time.get_ticks_msec()<end:
		if predicate.call():return true
		await get_tree().process_frame
	return predicate.call()

func submit(state:RiftRunState,op:Callable)->RiftRunState:
	return repo.transact(str(state.data.run_id),int(state.data.revision),op)

func ready_profile()->bool:
	GameTimeService._source=ClockSource.new()
	if not check(Global.start_profile_services(),"profile services"):return false
	Global.save_service.stop_autosave()
	var user:String="rift-r5-%d"%Time.get_ticks_usec()
	if not check(Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user(),"isolated real profile"):return false
	Global.global_game_state.adventure_state.quests.facts["rift_layer"]=true
	rules=load(RiftModeAccess.RULES)
	repo=RiftRunRepository.new(rules)
	return check(RiftModeAccess.available() and Global.save_service.save_now(),"formal entry permission")

func _library_fixture(state:RiftRunState)->bool:
	state.data.sun=1000
	return RiftRewardBundle.apply(state,[{"op":"draw_cards","kind":"base","count":7},{"op":"draw_cards","kind":"projectile","count":7},{"op":"draw_catalog_books","count":7}],"r5-dense","level") and Fixture.enter(state,"library")

func _screen()->Control:
	var screen:Control=load(RiftModeAccess.PLAY_SCENE).instantiate()
	add_child(screen)
	return screen

func _event_ready(screen:Control)->bool:
	return is_instance_valid(screen._view._event_view) and not screen._selecting and not screen._view._event_view._locked

func _choice_button(chapter:Control,id:String)->Button:
	for option:Dictionary in chapter._public.choices:
		if option.id!=id:continue
		for button:Button in chapter._body.find_children("*","Button",true,false):
			if button.text==str(option.label).trim_suffix("。"):return button
	return null

func _book_button(chapter:Control,index:int)->Button:
	for button:Button in chapter._body.find_children("*","Button",true,false):
		if int(button.get_meta("book_index",-1))==index:return button
	return null

func _library(state:RiftRunState)->RiftRunState:
	var screen:Control=_screen()
	if not check(await wait_for(_event_ready.bind(screen)),"official screen library unlocked"):
		screen.queue_free();return null
	var before:int=state.data.books.size()
	var choice:Button=_choice_button(screen._view._event_view,"rescue")
	if not check(is_instance_valid(choice) and not choice.disabled,"real rescue button"):
		screen.queue_free();return null
	choice.pressed.emit()
	choice.pressed.emit()
	if not check(await wait_for(_event_ready.bind(screen)) and screen._state.data.event.stage=="followup","rescue actual followup"):
		screen.queue_free();return null
	check(repo.current().data.books.size()==before,"revealed books not yet credited")
	for i:int in range(2):
		var checkpoint:RiftRunState=repo.current()
		var pending:Dictionary=checkpoint.data.event.pending
		var expected:Dictionary=pending.items[i].duplicate(true)
		var button:Button=_book_button(screen._view._event_view,i)
		if not check(is_instance_valid(button) and not button.disabled,"live book choice "+str(i)):
			screen.queue_free();return null
		if i==0:
			# Real disk-failure injection through UI intent, then retry same frozen item.
			var path:String=Global.save_service._get_save_game_path()
			var backup:String=path+SaveFileStore.BACKUP_SUFFIX
			var hash_before:String=FileAccess.get_sha256(path)
			if check(Fault.install(backup),"inject book save fault"):
				button.pressed.emit()
				check(repo.current().to_dict()==checkpoint.to_dict() and FileAccess.get_sha256(path)==hash_before,"failed selection no credit or disk change")
				check(Fault.remove(backup),"remove book save fault")
				if not check(await wait_for(_event_ready.bind(screen)),"failed book choice unlocks"):
					screen.queue_free();return null
				button=_book_button(screen._view._event_view,i)
		button.pressed.emit()
		button.pressed.emit()
		if not check(await wait_for(_event_ready.bind(screen)),"book presentation settles "+str(i)):
			screen.queue_free();return null
		var current:RiftRunState=repo.current()
		check(current.data.books.size()==before+i+1 and current.data.books.back()==expected,"exact single real book credit "+str(i))
		check(screen._state.to_dict()==current.to_dict() and screen._view._event_view._state.to_dict()==current.to_dict(),"controller host event and disk agree "+str(i))
		if i==0:
			check(_book_button(screen._view._event_view,0).disabled,"picked book disabled")
			# Use actual pause checkpoint with a nonzero held segment.
			screen._clock._held+=1000
			screen._save_time()
			check(repo.current().data.revision==int(current.data.revision)+1 and repo.current().data.books==current.data.books,"background clock save preserves inventory")
			check(screen._state.to_dict()==repo.current().to_dict(),"controller uses newest checkpoint")
	var result:RiftRunState=repo.current()
	if not check(result.data.event.stage=="result","library both picks complete"):
		screen.queue_free();return null
	var leave:Button=screen._view._event_view._arrivals.back()
	leave.pressed.emit()
	if not check(await wait_for(func():return not screen._selecting and is_instance_valid(screen._view._route_view) and screen._state.data.phase==RiftRunState.ROUTE),"real event exit to route"):
		screen.queue_free();return null
	screen._request("inventory","",{})
	await get_tree().create_timer(.75).timeout
	var bag:RiftInventoryView=screen._view._inventory
	if check(is_instance_valid(bag) and bag._gesture.enabled,"real screen opened bag"):
		bag._switch("book")
		check(bag._collection._order.size()==before+2 and bag._state.to_dict()==repo.current().to_dict(),"all books visible after event")
		screen._view._satchel.dismiss()
		check(await wait_for(func():return not is_instance_valid(screen._view._inventory)),"bag closes")
	var saved:RiftRunState=repo.current()
	screen.queue_free()
	await get_tree().process_frame
	return saved

func _battle(state:RiftRunState)->void:
	var selected:String=""
	for id:String in state.data.route:
		if RiftRunRules.is_combat(state.rules.kind_of(id)):selected=id;break
	if not check(not selected.is_empty(),"next route has combat"):return
	state=submit(state,RiftRunFlow.select_room.bind(selected))
	if not check(state!=null,"combat room committed"):return
	var bridge:=RiftRunBattleBridge.new(repo,state)
	var before:Dictionary=state.to_dict()
	var facts:Dictionary={"elapsed_ms":1000,"total":100,"destroyed":100,"ended_at":GameTimeService.now_unix_seconds()}
	if not check(bridge.settle(true,state.build.to_dict(),0,{},facts),"formal bridge victory"):return
	var saved:RiftRunState=repo.current()
	var receipt:Dictionary=bridge.battle_receipt()
	check(receipt.cards.size()==saved.build.base_ids().size()+saved.build.projectile_ids().size()-state.build.base_ids().size()-state.build.projectile_ids().size(),"victory exact card count")
	check(receipt.books.size()==saved.data.books.size()-state.data.books.size(),"victory exact book count")
	for card:Dictionary in receipt.cards:
		check(saved.build.inventory.card(card.uid)==card.instance,"receipt card exists by UID")
	var projected:Array[Dictionary]=RiftBattleRewardSheet.objects(receipt,state.build)
	check(projected.size()==receipt.cards.size()+receipt.books.size()+receipt.upgrades.size(),"reward sheet exact list")
	for item:Dictionary in projected:
		check(RiftBattleRewardSheet.materialize(item).icon!=null,"reward icon resolves "+item.uid)
	check(not bridge.settle(true,state.build.to_dict(),0,{},facts),"repeat victory rejected")
	check(repo.current().to_dict()==saved.to_dict(),"repeat leaves full inventory unchanged")
	check(Global.reload_session_for_current_user(),"real profile reload after battle")
	repo=RiftRunRepository.new(rules)
	check(repo.current().to_dict()==saved.to_dict(),"real disk battle exact")
	var screen:Control=_screen()
	check(screen._state.to_dict()==saved.to_dict(),"official return scene loads committed battle")
	# 玩家必须等原生遮幕揭开；直接模拟未揭幕点击会被正常输入门禁拒绝。
	if not check(await wait_for(func():return not screen._transition.busy),"battle return curtain revealed"):
		screen.queue_free();return
	if screen._state.data.phase==RiftRunState.LEVEL:
		if not check(await wait_for(func():return is_instance_valid(screen._view._level_choice) and not screen._view._level_choice._moving),"battle return level desk ready"):
			screen.queue_free();return
	print("RETURN phase=",screen._state.data.phase," busy=",screen._transition.busy," bag_allowed=",screen._view._can_present_satchel())
	screen._request("inventory","",{})
	await get_tree().create_timer(.75).timeout
	var bag:RiftInventoryView=screen._view._inventory
	if check(is_instance_valid(bag),"battle return actual bag"):
		for category:String in ["base","projectile","book"]:
			bag._switch(category)
			var expected:int=saved.data.books.size() if category=="book" else saved.build.inventory.ids(category).size()
			check(bag._collection._order.size()==expected,"battle return category "+category)
	print("BATTLE_REWARD cards=",receipt.cards.size()," books=",receipt.books.size()," upgrades=",receipt.upgrades.size())
	screen.queue_free()
	await get_tree().process_frame

func _run()->void:
	if not OS.get_user_data_dir().contains("pvz-rift-inventory-r5-audit"):
		get_tree().quit(2);return
	if not ready_profile():
		get_tree().quit(1);return
	var state:RiftRunState=repo.create()
	while state!=null and state.is_starter_draft():
		state=submit(state,RiftRunFlow.choose_starter.bind(RiftStartProfile.offer_id(state.data.starter_offers[0])))
	if check(state!=null,"real starter persisted"):
		state=submit(state,_library_fixture)
		if check(state!=null,"formal library fixture persisted"):
			state=await _library(state)
			if state!=null:await _battle(state)
	print("R5_CONTROLLER_RESULT passed=",passed," failed=",failed)
	get_tree().quit(int(failed>0))
