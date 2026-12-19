## Real registered bosses; two paths exercise the same production death transaction.
extends Node
const Stage=preload("res://tests/adventure/joe_acceptance_stage.gd")
## 以真实声轨长度为验收余量，蓄力的改动不会提前截断结算。
const Score=preload("res://scripts/character/zombie_boss/john/death/charge_score.gd")
const Capture=preload("res://tests/adventure/furnace_capture_audio.gd")
var game:MainGameManager
var john:ZB000Base
var joe:ZB000Base
var capture:Capture
var _frozen:Dictionary={}
var _trophies:int=0
func _ready()->void:
	get_tree().current_scene=null;process_mode=Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()
func arg(prefix:String)->String:
	for a:String in OS.get_cmdline_user_args():
		if a.begins_with(prefix):return a.trim_prefix(prefix)
	return ""
func wait(seconds:float)->void:
	await get_tree().create_timer(seconds).timeout
func _process(_delta:float)->void:
	if not is_instance_valid(game):return
	for z:Zombie000Base in game.zombie_manager.all_zombies_1d:
		if not is_instance_valid(z) or z.is_death:continue
		var id:int=z.get_instance_id()
		if not _frozen.has(id):
			_frozen[id]=true
			if is_instance_valid(z.move_component):z.move_component.set_move_rate_source(get_instance_id(),0.)
func _run()->void:
	get_tree().create_timer(150.,true,false,true).timeout.connect(func():push_error("DEATH_TEST_TIMEOUT");get_tree().quit(1))
	var p2:bool=arg("--death-scenario=")=="phase2"
	game=await Stage.open(self,false,true,false)
	assert(is_instance_valid(game))
	john=game.zombie_manager.try_create_boss_from_card(CharacterRegistry.ZombieBossType.ZB008John)
	joe=game.zombie_manager.try_create_boss_from_card(CharacterRegistry.ZombieBossType.ZB009Joe)
	assert(is_instance_valid(john) and is_instance_valid(joe))
	john.signal_trophy_requested.connect(func(_point:Vector2):_trophies+=1;print("DEATH_TEST_TROPHY count=",_trophies))
	await wait(.8)
	var p:Node2D=john.get("presentation")
	var phase:Node=john.get_node("JohnPhaseTwo")
	if p2:
		joe.hp_component.apply_unblocked_loss(int(joe.hp_component.get_all_hp()*.85),BulletRegistry.AttackMode.Norm,false,false)
		await wait(.7)
		joe.hp_component.Hp_loss_death(false)
		var deadline:int=Time.get_ticks_msec()+90000
		while (not bool(phase.get("committed")) or bool(phase.get("transitioning"))) and Time.get_ticks_msec()<deadline:
			await get_tree().process_frame
		assert(bool(john.get("phase_two_overloaded")) and not bool(phase.get("transitioning")))
		assert(john.lane==2)
		print("DEATH_TEST_ACTUAL_PHASE2_READY")
	else:
		# Keep Joe alive, suppress his automatic actions in this specific capture.
		joe.get_node("FurnaceBossRuntime").call("suspend_for_phase")
		assert(not bool(john.get("phase_two_overloaded")))
	capture=Capture.new();add_child(capture)
	print("CINEMATIC_BGM ",SoundManager.bgm_play.stream.resource_path)
	if not await capture.begin(arg("--capture-sync="),"john_death_"+("phase2" if p2 else "phase1"),30.,45.):get_tree().quit(1);return
	var action:StringName=&"earthbreaker" if p2 else &"stomp"
	assert(john.play_action(action))
	var deadline:int=Time.get_ticks_msec()+25000
	var ready:bool=false
	while Time.get_ticks_msec()<deadline:
		await get_tree().process_frame
		if p2:
			var inverse:Node=p._extended.get("_pose")
			if is_instance_valid(inverse) and inverse.is_visible_in_tree() and p.elapsed>=4.5:
				ready=true;break
		elif p._mesh.visible and p._mesh.clip_name=="stomp_air":
			ready=true;break
	assert(ready,"native active pose did not become ready")
	print("DEATH_TEST_SOURCE action=",action," clip=",p._mesh.clip_name," elapsed=",p.elapsed," phase=",john.boss_phase)
	capture.mark(&"native_hp_death")
	var id:int=john.get_instance_id()
	john.hp_component.Hp_loss_death(false)
	assert(john.is_death and john.has_node("JohnDeath"))
	assert(game.zombie_manager.has_pending_boss_defeat_presentation())
	await wait(2.0)
	assert(is_instance_valid(john) and _trophies==0)
	var finish_at:int=Time.get_ticks_msec()+ceili((Score.END+3.)*1000.)
	while is_instance_id_valid(id) and Time.get_ticks_msec()<finish_at:
		await get_tree().process_frame
	assert(not is_instance_id_valid(id) and _trophies==1)
	assert(not game.zombie_manager.has_pending_boss_defeat_presentation())
	if not p2:assert(is_instance_valid(joe) and not joe.is_death)
	await wait(.9)
	print("JOHN_DEATH_TEST_COMPLETE phase=",2 if p2 else 1," trophy_requests=",_trophies," source=",action," pending=false")
	if not await capture.finish(20.):get_tree().quit(1);return
	await Stage.close(self,game);get_tree().quit(0)

