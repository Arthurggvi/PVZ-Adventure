## Real phase-II restore and terminal death, including cancellation with
## both spatial depth tiles and the relief mask still resident.
extends Node
const Stage=preload("res://tests/adventure/joe_acceptance_stage.gd")
var game:MainGameManager
var _last:int=0
var _frames:Array[float]=[]
var _capture:bool=false
var _peak:int=0
var _cancel:bool=false
var _low:bool=false
func _ready()->void:
	get_tree().current_scene=null
	process_mode=Node.PROCESS_MODE_ALWAYS
	for arg:String in OS.get_cmdline_user_args():
		if arg=="--cancel":_cancel=true
		if arg=="--low":_low=true
	get_tree().create_timer(100.,true,false,true).timeout.connect(func():push_error("JOE_TERMINAL_TEST_TIMEOUT");get_tree().quit(2))
	_run.call_deferred()
func _process(_delta:float)->void:
	var now:int=Time.get_ticks_usec()
	if _capture and _last>0:
		_frames.append(float(now-_last)/1000.)
		_peak=maxi(_peak,int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)))
	_last=now
func _run()->void:
	Engine.time_scale=1.;Engine.max_fps=60
	game=await Stage.open(self,_low,true,false)
	if not is_instance_valid(game):get_tree().quit(1);return
	var warm:Node=game.get_node("FurnaceDirector/BossRootWarm")
	var primed:Node=warm.get("_joe_volume")
	assert(is_instance_valid(primed),"Reveal must retain the real production volume")
	assert(not primed.active and primed.views.size()==1 and primed.volumes.size()==2)
	var warmed_id:int=primed.get_instance_id()
	var target_id:int=primed.views[0].get_instance_id()
	var original_target:Vector2i=primed.views[0].size
	assert(original_target.x>4 and original_target.y>2)
	assert(primed.views[0].render_target_update_mode==SubViewport.UPDATE_DISABLED)
	var joe:ZB000Base=game.zombie_manager.try_create_boss_from_card(CharacterRegistry.ZombieBossType.ZB009Joe)
	assert(is_instance_valid(joe))
	joe.get_node("FurnaceBossRuntime").call("suspend_for_phase")
	await get_tree().create_timer(4.).timeout
	joe.restore_phase_state({"authority":true,"clock":41.})
	var controller:Node=joe.get_node("JoePhaseTwo")
	var until:int=Time.get_ticks_msec()+10000
	while not bool(controller.get("committed")) and Time.get_ticks_msec()<until:await get_tree().process_frame
	assert(joe.boss_phase==2)
	joe.get_node("FurnaceBossRuntime").call("suspend_for_phase")
	var id:int=joe.get_instance_id()
	_capture=true
	joe.hp_component.Hp_loss_death(false)
	until=Time.get_ticks_msec()+45000
	var saw_depth:bool=false
	var saw_relief:bool=false
	var saw_retire:bool=false
	var saw_art_retire:bool=false
	while is_instance_id_valid(id) and Time.get_ticks_msec()<until:
		var death:Node=joe.get_node_or_null("JoeDeath")
		if is_instance_valid(death):
			assert(bool(death.final),"Must use the actual terminal death")
			var spatial:Node=death.spatial
			assert(spatial.get_instance_id()==warmed_id,"Must adopt the warmed renderer")
			if not spatial.retired:
				assert(spatial.views[0].get_instance_id()==target_id,"Atlas must be the same viewport")
				if not spatial.active and spatial.quality_tier==0:
					assert(spatial.views[0].size==original_target,"Inactive cue must not resize")
			if spatial.active:
				assert(spatial.views.size()==1 and spatial.volumes.size()==2)
				saw_depth=true
			if is_instance_valid(spatial.relief) and spatial.relief.active:saw_relief=true
			if spatial.retired:
				assert(spatial.views.is_empty() and spatial.atlas==null)
				assert(death.optical.mat.get_shader_parameter("volume_field")==null)
				saw_retire=true
			if death.rig.art_retired:
				assert(death.debris.ash_index==death.debris.ash_catalog.size())
				saw_art_retire=true
			if _cancel and saw_depth and saw_relief and float(death.t)>=8.6:
				_capture=false
				await Stage.close(self,game)
				assert(not is_instance_valid(game))
				assert(get_tree().root.find_children("*","SubViewport",true,false).is_empty())
				print("JOE_TERMINAL_CANCEL_PASS active_atlas_and_relief=true")
				get_tree().quit(0);return
		await get_tree().process_frame
	_capture=false
	assert(not is_instance_id_valid(id) and saw_depth and saw_relief and saw_retire and saw_art_retire)
	_frames.sort()
	var over:int=0
	for value:float in _frames:
		if value>33.333:over+=1
	print("JOE_TERMINAL_REALTIME ",JSON.stringify({"p95":_frames[ceili(_frames.size()*.95)-1],"max":_frames[-1],"frames":_frames.size(),"over33":over,"peak_vram":_peak,"low":_low}))
	await Stage.close(self,game)
	assert(not is_instance_valid(game))
	assert(get_tree().root.find_children("*","SubViewport",true,false).is_empty())
	print("JOE_TERMINAL_RESOURCE_PASS")
	get_tree().quit(0)
