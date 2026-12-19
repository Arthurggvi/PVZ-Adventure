## Production saved phase-II restoration, after the old authored falls ended.
## The camera, HUD and native John remain in their ordinary battle mode.
extends Node
const Stage=preload("res://tests/adventure/joe_acceptance_stage.gd")
const Capture=preload("res://tests/adventure/furnace_capture_audio.gd")
var game:MainGameManager
var john:ZB000Base
var capture:Capture
var _frozen:Dictionary={}
func _ready()->void:
	get_tree().current_scene=null;process_mode=Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()
func arg(prefix:String)->String:
	for a:String in OS.get_cmdline_user_args():
		if a.begins_with(prefix):return a.trim_prefix(prefix)
	return ""
func _process(_delta:float)->void:
	if not is_instance_valid(game):return
	for z:Zombie000Base in game.zombie_manager.all_zombies_1d:
		if not is_instance_valid(z) or z.is_death:continue
		var id:int=z.get_instance_id()
		if not _frozen.has(id):
			_frozen[id]=true
			if is_instance_valid(z.move_component):z.move_component.set_move_rate_source(get_instance_id(),0.)
func _run()->void:
	get_tree().create_timer(120.,true,false,true).timeout.connect(func():push_error("SURGE_TEST_TIMEOUT");get_tree().quit(1))
	var low:bool=arg("--death-scenario=")=="low"
	game=await Stage.open(self,low,true,false)
	assert(is_instance_valid(game))
	john=game.zombie_manager.try_create_boss_from_card(CharacterRegistry.ZombieBossType.ZB008John)
	assert(is_instance_valid(john))
	await get_tree().create_timer(.8).timeout
	# Exercise the production restore entrance rather than writing a phase flag.
	john.call("restore_phase_state",{"overloaded":true,"collapse_clock":100.})
	var service:Node
	var deadline:int=Time.get_ticks_msec()+10000
	while Time.get_ticks_msec()<deadline:
		service=game.get_node_or_null("FurnaceDirector/JohnPhase2Collapse")
		if is_instance_valid(service) and bool(john.get("phase_two_overloaded")):break
		await get_tree().process_frame
	assert(is_instance_valid(service))
	assert(john.lane==2 and bool(john.get("phase_two_overloaded")))
	var director:RefCounted=service.get("_director")
	assert(director.surge)
	var scheduler:Node=john.get_node("FurnaceBossRuntime")
	# Environment is isolated from skill explosions for visual review. John
	# remains a native, visibly overloaded living boss.
	scheduler.call("suspend_for_phase")
	capture=Capture.new();add_child(capture)
	print("CINEMATIC_BGM ",SoundManager.bgm_play.stream.resource_path)
	if not await capture.begin(arg("--capture-sync="),"john_phase2_sustained_collapse",30.,40.):get_tree().quit(1);return
	var begin:float=service.t
	var falls:int=director.upper.live_events
	var sheds:int=director._surge_shed_count
	var quakes:int=director._surge_quakes
	var frames:int=director.upper.live_frames
	var visible:int=director.upper.live_visible_frames
	var dropped:int=director.pool.dropped
	print("SURGE_TEST_START late_clock=",begin," low=",low)
	await get_tree().create_timer(20.).timeout
	var new_falls:int=director.upper.live_events-falls
	var new_sheds:int=director._surge_shed_count-sheds
	var new_quakes:int=director._surge_quakes-quakes
	var samples:int=director.upper.live_frames-frames
	var visible_samples:int=director.upper.live_visible_frames-visible
	var delta_dropped:int=director.pool.dropped-dropped
	director.report()
	assert(new_falls>=8 if low else new_falls>=10)
	assert(new_sheds>=24 if low else new_sheds>=35)
	assert(new_quakes>=4)
	assert(director.upper.live_peak<=5)
	assert(director.pool._max_live<=director.pool._cap and delta_dropped==0)
	assert(float(visible_samples)/maxf(1.,float(samples))>.80)
	print("COLLAPSE_SURGE_ACCEPTANCE_COMPLETE low=",low," elapsed=",service.t-begin,
		" falls=",new_falls," sheds=",new_sheds," quakes=",new_quakes," visible_ratio=",float(visible_samples)/float(samples),
		" peak=",director.upper.live_peak," pool_peak=",director.pool._max_live," pool_cap=",director.pool._cap," dropped=",delta_dropped)
	if not await capture.finish(20.):get_tree().quit(1);return
	await Stage.close(self,game);get_tree().quit(0)

