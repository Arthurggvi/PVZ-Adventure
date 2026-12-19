## D3 实装验收：真实登记的 Joe、真实死亡信号、隔离用户目录和原生奖杯。
extends Node
const Stage=preload("res://tests/adventure/joe_acceptance_stage.gd")
var game:MainGameManager
var joe:ZB000Base
var john:ZB000Base
var trophy_count:int=0
var final:bool
var low:bool
var measured:bool=false
var peak:Vector3=Vector3.ZERO
var baseline:Vector3
var death_id:int
var authority:Node
var initial_drain:int
var last_stage:int=-1
var native_body_id:int
var start_ticks:int
var render_frames:int=0
func _ready()->void:
	get_tree().current_scene=null;process_mode=Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()
func wait(seconds:float)->void:await get_tree().create_timer(seconds).timeout
func memory()->Vector3:
	return Vector3(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED),Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED),Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED))
func _process(_delta:float)->void:
	if not measured:return
	var m:Vector3=memory();peak=peak.max(m);render_frames+=1
	if is_instance_valid(authority):assert(authority.drain_ticks==initial_drain,"dead authority drained sun")
	if is_instance_valid(joe):
		var d:Node=joe.get_node_or_null("JoeDeath")
		if is_instance_valid(d):
			var stage:int=d.last_stage
			if stage!=last_stage:
				last_stage=stage
				print("JOE_D3_TEST_METRIC stage=",stage," bytes=",m," current_rt=",d.spatial.views[0].size)
func _run()->void:
	get_tree().create_timer(105.,true,false,true).timeout.connect(func():push_error("JOE_D3_TEST_TIMEOUT");get_tree().quit(1))
	final=OS.get_cmdline_user_args().has("--final")
	low=OS.get_cmdline_user_args().has("--low")
	game=await Stage.open(self,low,true,false)
	assert(is_instance_valid(game))
	var mgr:ZombieManager=game.zombie_manager
	if not final:
		john=mgr.try_create_boss_from_card(CharacterRegistry.ZombieBossType.ZB008John)
		assert(is_instance_valid(john))
		john.place_boss_at_spawn(mgr,john.get_default_boss_spawn_position(mgr,1))
		john.get_node("FurnaceBossRuntime").call("suspend_for_phase")
	joe=mgr.try_create_boss_from_card(CharacterRegistry.ZombieBossType.ZB009Joe)
	assert(is_instance_valid(joe))
	joe.place_boss_at_spawn(mgr,joe.get_default_boss_spawn_position(mgr,2))
	joe.get_node("FurnaceBossRuntime").call("suspend_for_phase")
	joe.signal_trophy_requested.connect(func(_p:Vector2):trophy_count+=1)
	await wait(.7)
	if final:
		# Exercise actual supported saved-live restoration, not preview authority.
		joe.call("restore_phase_state",{"authority":true,"clock":43.17})
		await wait(.5)
		var phase:Node=joe.get_node("JoePhaseTwo")
		authority=phase.get("_authority")
		assert(is_instance_valid(authority) and joe.boss_phase==2 and authority.alarm_player.playing)
		joe.get_node("FurnaceBossRuntime").call("suspend_for_phase")
		joe.get("presentation").stop()
		print("JOE_D3_TEST_PHASE2 clock=",authority.t)
	# Warm death resources via the actual HP signal; no override of HP/death.
	joe.hp_component.apply_unblocked_loss(int(joe.hp_component.get_all_hp()*.85),BulletRegistry.AttackMode.Norm,false,false)
	await wait(1.4)
	if not final:
		assert(joe.play_action(&"voltage"))
		var deadline:int=Time.get_ticks_msec()+20000
		while joe.get("presentation").elapsed<.65 and Time.get_ticks_msec()<deadline:
			await get_tree().process_frame
		assert(joe.get("presentation").elapsed>=.65)
	native_body_id=joe.get("presentation").get("_body").get_instance_id()
	baseline=memory();peak=baseline;start_ticks=Time.get_ticks_msec()
	print("JOE_D3_TEST_CAPTURE movie_frame=",Engine.get_frames_drawn()," baseline=",baseline," action=",joe.get("presentation").action)
	await wait(.65)
	if is_instance_valid(authority):initial_drain=authority.drain_ticks
	death_id=joe.get_instance_id()
	joe.hp_component.Hp_loss_death(false)
	assert(joe.is_death and mgr.has_pending_boss_defeat_presentation())
	print("JOE_D3_TEST_HP_ZERO movie_frame=",Engine.get_frames_drawn())
	measured=true
	await wait(2.)
	assert(is_instance_valid(joe) and trophy_count==0)
	var director:Node=joe.get_node_or_null("JoeDeath")
	assert(is_instance_valid(director),"D3 not started")
	assert(director.rig.body.get_instance_id()==native_body_id)
	assert(director.final==final)
	var limit:float=32. if final else 22.
	var elapsed:float=0.
	while is_instance_id_valid(death_id) and elapsed<limit:
		await wait(.20);elapsed+=.20
	assert(not is_instance_id_valid(death_id) and trophy_count==1,"native completion missing")
	assert(not mgr.has_pending_boss_defeat_presentation())
	if not final:assert(is_instance_valid(john) and not john.is_death)
	measured=false
	await wait(.45)
	print("JOE_D3_TEST_PASS phase=",2 if final else 1," trophy=",trophy_count," peak_bytes=",peak," baseline_bytes=",baseline," after_bytes=",memory()," wall_ms=",Time.get_ticks_msec()-start_ticks," frames=",render_frames)
	await Stage.close(self,game)
	get_tree().quit()
