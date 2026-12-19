## Real higher-floor battle matrix. No forced victory or enemy HP edits.
extends Node
const Native=preload("res://tests/rift/event_native_stage.gd")
const Scenario=preload("res://tests/rift/event_deep_scenarios.gd")
const Observer=preload("res://tests/rift/event_native_observer.gd")
var failures: int=0
var passed: int=0
var _observer: RefCounted
var _rt: RiftBattleRuntime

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

func fight(repo: RiftRunRepository,state: RiftRunState,label: String) -> void:
	var battle: MainGameManager=await Native.open(self,repo,state)
	if not check(is_instance_valid(battle),"native opens "+label):
		return
	_rt=Native.runtime(battle)
	_observer=Observer.new()
	_observer.attach(_rt)
	var count: int=Scenario.deploy(_rt)
	check(count>=5,"deploy "+label+" count="+str(count))
	_rt._start()
	if not check(_rt._is_fighting(),"start "+label):
		await Native.close(self,battle)
		_observer=null
		_rt=null
		return
	Engine.time_scale=4.0
	Engine.physics_ticks_per_second=240
	Engine.max_physics_steps_per_frame=16
	var deadline: int=Time.get_ticks_msec()+90000
	while not _rt._finished and Time.get_ticks_msec()<deadline:
		await get_tree().process_frame
	Engine.time_scale=1.0
	check(_rt._finished,"natural finish "+label)
	var receipt: Dictionary=_rt._bridge.battle_receipt()
	var saved: RiftRunState=repo.current()
	var report: Dictionary=_observer.report()
	check(not receipt.is_empty() and saved!=null and int(saved.data.revision)>int(state.data.revision) and _rt._pending_result.is_empty(),"settlement "+label)
	check(not _rt._director.failed and not _rt._effects.enemy.failed,"no spawn failure "+label)
	check(not report.roots.is_empty(),"real roots "+label)
	check(not report.hits.is_empty(),"real hits "+label)
	var roots: int=0
	for value: int in report.roots.values():
		roots+=value
	var damage: int=0
	for value: int in report.hits.values():
		damage+=value
	print("DEEP_RESULT ",JSON.stringify({"case":label,"floor":state.data.floor,"theme":state.data.theme,"room":state.data.room,"boss":state.data.boss_id,"planned":_rt._encounter.enemies.size(),"max_live":report.max_zombies,"roots":roots,"damage":damage,"victory":receipt.get("victory"),"next_phase":receipt.get("next_phase"),"elapsed_game":_rt._director._elapsed,"freeze_frames":report.freeze_frames,"resumed_frames":report.resumed_frames,"missed_freeze":report.missed_freeze,"boss_started":_rt._director._boss_started,"boss_defeated":_rt._director._boss_defeated}))
	_observer=null
	await Native.close(self,battle)
	_rt=null
	Engine.physics_ticks_per_second=60

func _run() -> void:
	if not check(OS.get_user_data_dir().contains("rift-event-audit"),"isolated user directory"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	var user: String="rift-deep-%s"%Time.get_ticks_usec()
	if not check(Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user(),"profile loaded"):
		get_tree().quit(2)
		return
	var rules: RiftRunRules=load("res://resources/rift/run_event_rework_v2.tres")
	var repo:=RiftRunRepository.new(rules)
	if not check(repo.is_bound(),"repository ready"):
		get_tree().quit(2)
		return
	var cases: Array=[{"floor":4,"boss":false},{"floor":7,"boss":false},{"floor":10,"boss":false},{"floor":13,"boss":false},{"floor":3,"boss":true},{"floor":6,"boss":true}]
	for item: Dictionary in cases:
		var label: String=("boss_" if item.boss else "elite_")+str(item.floor)
		var state: RiftRunState=Scenario.combat(rules,int(item.floor),bool(item.boss))
		if not check(state!=null,"historical checkpoint "+label):
			continue
		if not check(Scenario.arm(state),"mixed build "+label):
			continue
		state.data.event_perks.stasis={"left":3,"seconds":1.5}
		state.data.event_perks.rewinds=0
		if not check(repo._persist(state),"persist "+label):
			continue
		await fight(repo,state,label)
	print("DEEP_AUDIT passed=",passed," failures=",failures)
	get_tree().quit(int(failures>0))
