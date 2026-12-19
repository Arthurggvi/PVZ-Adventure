## Native combat audit: real scene, real physics, real repository.
extends Node
const Fixture=preload("res://tests/rift/event_rework_fixture.gd")
const Native=preload("res://tests/rift/event_native_stage.gd")
const Scenario=preload("res://tests/rift/event_native_scenarios.gd")
const Observer=preload("res://tests/rift/event_native_observer.gd")
var failures: int=0
var passed: int=0
var _observer: RefCounted
var _rt: RiftBattleRuntime
var last_report: Dictionary={}

func _ready() -> void:
	process_mode=Node.PROCESS_MODE_ALWAYS
	call_deferred("_run")

func check(ok: bool,label: String) -> bool:
	if ok:
		passed+=1
		print("PASS ",label)
	else:
		failures+=1
		push_error("FAIL "+label)
	return ok

func _physics_process(_delta: float) -> void:
	if _observer!=null:
		_observer.sample()

func _fight(repo: RiftRunRepository,state: RiftRunState,strong: bool,label: String) -> RiftRunState:
	var start_revision: int=int(state.data.revision)
	var battle: MainGameManager=await Native.open(self,repo,state)
	if not check(is_instance_valid(battle),"native scene opens "+label):
		return null
	_rt=Native.runtime(battle)
	_observer=Observer.new()
	_observer.attach(_rt)
	check(Scenario.deploy(_rt,strong),"deploy "+label)
	_rt._start()
	if not check(_rt._is_fighting(),"start native combat "+label):
		await Native.close(self,battle)
		_observer=null
		return null
	Engine.time_scale=4.0
	Engine.physics_ticks_per_second=240
	Engine.max_physics_steps_per_frame=16
	var deadline: int=Time.get_ticks_msec()+65000
	while not _rt._finished and Time.get_ticks_msec()<deadline:
		await get_tree().process_frame
	Engine.time_scale=1.0
	check(_rt._finished,"natural battle finishes "+label)
	var receipt: Dictionary=_rt._bridge.battle_receipt()
	var saved: RiftRunState=repo.current()
	last_report=_observer.report()
	last_report["counts"]=_rt._effects.program.fire.counts.duplicate()
	last_report["attack_cycles"]=_rt._effects.program.fire.attack_cycles.duplicate()
	print("BATTLE ",label," receipt=",JSON.stringify({"victory":receipt.get("victory"),"lives_before":receipt.get("lives_before"),"lives_after":receipt.get("lives_after"),"next_phase":receipt.get("next_phase"),"sun":receipt.get("sun"),"xp":receipt.get("xp")})," observe=",JSON.stringify(last_report))
	check(saved!=null and int(saved.data.revision)>start_revision and _rt._pending_result.is_empty(),"native result persisted "+label)
	check(not receipt.is_empty() and bool(receipt.victory)==strong,"expected natural result "+label)
	check(int(last_report.max_zombies)>0 and (not strong or not last_report.counts.is_empty()),"actual combat evidence "+label)
	_observer=null
	await Native.close(self,battle)
	_rt=null
	Engine.physics_ticks_per_second=60
	return saved

func _run() -> void:
	if not check(OS.get_user_data_dir().to_lower().contains("rift-event-audit"),"isolated user directory "+OS.get_user_data_dir()):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	var user: String="rift-audit-%s"%Time.get_ticks_usec()
	if not check(Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user(),"isolated profile loaded"):
		get_tree().quit(2)
		return
	var rules: RiftRunRules=load("res://resources/rift/run_event_rework_v2.tres")
	var repo:=RiftRunRepository.new(rules)
	if not check(repo.is_bound(),"formal repository ready"):
		get_tree().quit(2)
		return
	var ids: Array[String]=["gear","watch","ammo","scrap","vending","nail","pages","copy","clockdoor","lamp","road"]
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--only="):
			ids.assign(argument.trim_prefix("--only=").split(","))
	for id: String in ids:
		var state: RiftRunState=Scenario.create(rules,id)
		if not check(state!=null,"event committed "+id):
			continue
		Scenario.reinforce(state,id)
		if not check(Scenario.select_combat(state),"combat selected "+id) or not check(repo._persist(state),"checkpoint saved "+id):
			continue
		var weak: bool=id in ["clockdoor","lamp"]
		var before: Dictionary=state.data.event_perks.duplicate(true)
		var saved: RiftRunState=await _fight(repo,state,not weak,id)
		if saved==null:
			continue
		match id:
			"gear":
				check(int(last_report.counts.get("B1",0))>0,"modified base actually shoots")
			"watch":
				check(int(last_report.counts.get("B1",0))+int(last_report.counts.get("B2",0))>0,"clock modified bases shoot")
			"ammo":
				check(int(last_report.counts.get("P1",0))>0,"grafted ammunition fires")
			"vending":
				check(last_report.kinds.get("P1",{}).size()>=2,"chaos actually changes emitted payload")
			"nail":
				check(not last_report.marks.is_empty(),"slot inscription reaches live bullet")
			"clockdoor":
				check(int(last_report.freeze_frames)>0 and int(last_report.resumed_frames)>0 and int(last_report.missed_freeze)==0,"stasis and thaw occur in actual battle")
				check(int(saved.data.event_perks.stasis.get("left",0))==int(before.stasis.left)-1,"stasis consumption")
			"lamp":
				check(RiftEventJourney.pending_rewind(saved) and int(saved.data.lives)==int(state.data.lives),"defeat held without consuming life")
				var restored: RiftRunState=repo.transact(str(saved.data.run_id),int(saved.data.revision),RiftEventJourney.decide_rewind.bind(true))
				if check(restored!=null,"rewind transaction"):
					check(restored.data.room==state.data.room and restored.data.selected==state.data.selected and int(restored.data.event_perks.rewinds)==int(before.rewinds)-1,"same encounter one rewind spent")
					await _fight(repo,restored,true,"lamp_replay")
			"road":
				while saved.data.phase==RiftRunState.LEVEL:
					saved=repo.transact(str(saved.data.run_id),int(saved.data.revision),RiftRunFlow.choose_level.bind(saved.data.level_offers[0]))
					if saved==null: break
				if check(saved!=null,"road level settlement"):
					check(RiftEventJourney.FORWARD in saved.data.route or saved.data.event_perks.branch_route.is_empty(),"road stable route")
	print("NATIVE_AUDIT passed=",passed," failures=",failures)
	if failures==0 and OS.get_cmdline_user_args().has("--drained-exit"):
		SoundManager.quit_after_audio_release()
	else:
		get_tree().quit(int(failures>0))
