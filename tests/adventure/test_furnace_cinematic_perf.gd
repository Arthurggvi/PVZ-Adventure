## Reproducible desktop rendering benchmark, real Furnace stage and native actors.
extends Node
const Stage=preload("res://tests/adventure/joe_acceptance_stage.gd")
var game:MainGameManager
var _phase:String=""
var _samples:Dictionary={}
var _last:int=0
var _max_vram:int=0
var _max_draws:int=0
var _collect:bool=false
# Optional root GPU timings. A zero driver readout is unavailable, not zero work.
var _detail:bool=false
var _gpu:Dictionary={}
var _cpu:Dictionary={}
var _draws:Dictionary={}
var _cine:WeakRef
var _branch:String="john"
var _worst:Array[Dictionary]=[]
var _root:RID
var _last_section:String=""
var _max_section_count:int=25000
var _section_mem:Dictionary={}
var _script_cpu:Dictionary={}
var _speed:float=3.
var _phase_started:int=0
var _detail_phase:String=""
var _rounds:int=1
var _round_index:int=0
var _alternate:bool=false
var _event_log:Array[Dictionary]=[]
var _recent_spawn_count:int=-1
var _exit_samples:Array[Dictionary]=[]
var _support:Node
var _last_sun:int=-1
var _last_action:String=""
var _handover_usec:int=0
var _physics_count:int=0
var _physics_frames:Dictionary={}
var _fps_limit:int=120
var _last_physics_count:int=0
var _dying:WeakRef
var _terminal:bool=false
var _volume_trace:Array[Dictionary]=[]
var _last_volume_key:String=""
var _volume_peaks:Dictionary={}

## Memory samples are read from the real frame, never from a forced GPU readback.
func _volume_section()->String:
	var owner:Node=_dying.get_ref() if _dying!=null else null
	if not is_instance_valid(owner):return ""
	var death:Node=owner.get_node_or_null("JoeDeath")
	if not is_instance_valid(death):return ""
	var spatial:Node=death.get("spatial")
	if not is_instance_valid(spatial):return ""
	var t:float=float(death.get("t"))
	var a:float=t-float(death.get("main_at"))
	var label:String="joe_final_" if bool(death.get("final")) else "joe_local_"
	var stage:String=str(death.get("last_stage"))
	var key:String=label+stage
	var views:Array=spatial.get("views")
	var view_sizes:Array=[]
	var draws:int=0
	for view:SubViewport in views:
		if is_instance_valid(view):
			view_sizes.append(str(view.size))
			draws+=view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var mem:Dictionary={"t":t,"age":a,"video":int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)),"texture":int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)),"buffer":int(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)),"draw":int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),"volume_draw":draws,"sizes":view_sizes,"active":spatial.get("active"),"body_destroyed":death.get("rig").get("destroyed")}
	var old:Dictionary=_volume_peaks.get(key,{})
	if old.is_empty() or int(mem.video)>int(old.video):_volume_peaks[key]=mem
	if _last_volume_key!=key:
		_last_volume_key=key
		_volume_trace.append(mem)
	return key

func _physics_process(_delta:float)->void:
	_physics_count+=1

func _section()->String:
	if _phase in ["death","terminal_death"]:
		var label:String=_volume_section()
		if not label.is_empty():return label
	if _phase!="transition":return _phase
	var node:Node=_cine.get_ref() as Node if _cine!=null else null
	if not is_instance_valid(node):return _phase
	var t:float=float(node.get("t"))
	if _branch=="joe":
		return "joe_%s"%("command" if t<8.35 else ("blackout" if t<12.18 else ("power" if t<21. else ("refraction" if t<26.70 else ("sweep" if t<33.25 else "summon")))))
	return "john_%s"%("reaction" if t<8.5 else ("earthbreaker" if t<22.8 else ("gravity" if t<35.2 else ("stellar" if t<55.9 else "handover"))))

func _push(target:Dictionary,key:String,value:float,positive:bool=false)->void:
	if positive and value<=0.:return
	if not target.has(key):target[key]=[]
	if target[key].size()<_max_section_count:target[key].append(value)

func _dist(data:Array)->Dictionary:
	if data.is_empty():return {"n":0}
	var sorted:Array=data.duplicate();sorted.sort()
	var n:int=sorted.size()
	var total:float=0.
	for v:float in sorted:total+=v
	return {"n":n,"mean":total/n,"p95":sorted[clampi(ceili(n*.95)-1,0,n-1)],"max":sorted[-1]}

func _ready()->void:
	get_tree().current_scene=null
	process_mode=Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(650.,true,false,true).timeout.connect(func():push_error("FURNACE_PERF_TIMEOUT");get_tree().quit(2))
	_run.call_deferred()

func _process(_delta:float)->void:
	var now:int=Time.get_ticks_usec()
	if _collect and not _phase.is_empty() and _last>0:
		if not _samples.has(_phase):_samples[_phase]=[]
		var elapsed:float=float(now-_last)/1000.
		_samples[_phase].append(elapsed)
		var ticks:int=_physics_count-_last_physics_count
		if not _physics_frames.has(_phase):_physics_frames[_phase]={}
		_physics_frames[_phase][ticks]=int(_physics_frames[_phase].get(ticks,0))+1
		if _detail:
			var section:String=_section()
			if _phase!=_detail_phase:
				_detail_phase=_phase;_phase_started=now
			var video:int=int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
			var texture:int=int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED))
			var buffer:int=int(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED))
			var record:Dictionary=_section_mem.get(section,{"video":0,"texture":0,"buffer":0,"static":0})
			record.video=maxi(record.video,video);record.texture=maxi(record.texture,texture);record.buffer=maxi(record.buffer,buffer)
			record.static=maxi(record.static,int(Performance.get_monitor(Performance.MEMORY_STATIC)))
			_section_mem[section]=record
			_push(_script_cpu,section,Performance.get_monitor(Performance.TIME_PROCESS)*1000.)
			_push(_gpu,section,RenderingServer.viewport_get_measured_render_time_gpu(_root),true)
			_push(_cpu,section,RenderingServer.viewport_get_measured_render_time_cpu(_root),true)
			_push(_draws,section,Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			if _phase=="phase2_idle":_watch_handover(now,elapsed)
			if elapsed>33.333 and _worst.size()<100:
				var cine:Node=_cine.get_ref() as Node if _cine!=null else null
				_worst.append({"section":section,"ms":elapsed,"t":float(cine.get("t")) if is_instance_valid(cine) else -1.,"phase_ms":float(now-_phase_started)/1000.,"physics_ticks":ticks,"process_frame":Engine.get_process_frames()})

		_max_vram=maxi(_max_vram,int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)))
		_max_draws=maxi(_max_draws,int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	_last=now;_last_physics_count=_physics_count

func _wait(s:float)->void:await get_tree().create_timer(s).timeout

func _report(branch:String,spawn_ms:float)->void:
	var report:Dictionary={}
	for key:String in _samples:
		var data:Array=_samples[key]
		data.sort()
		var n:int=data.size()
		if n==0:continue
		var total:float=0.
		var stalls:int=0
		for v:float in data:
			total+=v
			if v>33.333:stalls+=1
		report[key]={"n":n,"mean":total/n,"p95":data[clampi(ceili(n*.95)-1,0,n-1)],"p99":data[clampi(ceili(n*.99)-1,0,n-1)],"max":data[-1],"over33ms":stalls}
	if _detail:
		var detailed:Dictionary={}
		for section:String in _draws:
			detailed[section]={"gpu":_dist(_gpu.get(section,[])),"cpu":_dist(_cpu.get(section,[])),"draws":_dist(_draws[section]),"mem":_section_mem.get(section,{}),"process_cpu":_dist(_script_cpu.get(section,[]))}
		print("FURNACE_PERF_DETAIL ",JSON.stringify({"branch":branch,"sections":detailed,"stalls":_worst,"viewport":str(get_viewport().get_visible_rect().size),"speed":_speed,"round":_round_index,"handover_events":_event_log,"physics_counts":_physics_frames,"max_fps":Engine.max_fps,"vsync":DisplayServer.window_get_vsync_mode(),"volume_entries":_volume_trace,"volume_peaks":_volume_peaks}))
	print("FURNACE_PERF ",JSON.stringify({"branch":branch,"spawn_ms":spawn_ms,"frames_ms":report,"peak_vram":_max_vram,"peak_draws":_max_draws,"environment":game.get_node("FurnaceDirector").furnace_cpu_profile_report().get("sections",{})}))

func _run()->void:
	var branch:String="john"
	var low:bool=false
	for a:String in OS.get_cmdline_user_args():
		if a.begins_with("--branch="):branch=a.trim_prefix("--branch=")
		if a=="--low":low=true
		if a=="--detail":_detail=true
		if a.begins_with("--speed="):_speed=clampf(float(a.trim_prefix("--speed=")),1.,4.)
		if a.begins_with("--rounds="):_rounds=clampi(int(a.trim_prefix("--rounds=")),1,6)
		if a=="--alternate":_alternate=true
		if a=="--terminal":_terminal=true
		if a.begins_with("--fps="):_fps_limit=clampi(int(a.trim_prefix("--fps=")),30,240)
	Engine.max_fps=_fps_limit
	for index:int in _rounds:
		_round_index=index+1
		_reset_samples()
		var selected:String=("john" if index%2==0 else "joe") if _alternate else branch
		await _battle(selected,low)
		if not is_inside_tree():return
		var gone:bool=not is_instance_valid(game)
		assert(gone,"Battle root still alive after close")
		for i:int in 45:await get_tree().process_frame
		var sample:Dictionary=_snapshot()
		sample.round=_round_index;sample.branch=selected;sample.battle_freed=gone
		_exit_samples.append(sample);print("FURNACE_EXIT_MEMORY ",JSON.stringify(sample))
	print("FURNACE_REPEAT_DONE ",JSON.stringify(_exit_samples))
	get_tree().quit(0)

func _snapshot()->Dictionary:
	return {"video":int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)),"texture":int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)),"buffer":int(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)),"static":int(Performance.get_monitor(Performance.MEMORY_STATIC)),"nodes":int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),"resources":int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),"subviewports":get_tree().root.find_children("*","SubViewport",true,false).size()}

func _reset_samples()->void:
	_volume_trace.clear();_volume_peaks.clear();_last_volume_key="";_dying=null
	_physics_frames.clear();_samples.clear();_gpu.clear();_cpu.clear();_draws.clear();_section_mem.clear();_script_cpu.clear();_worst.clear();_event_log.clear()
	_last=0;_max_vram=0;_max_draws=0;_phase="";_detail_phase="";_cine=null;_support=null
	_recent_spawn_count=-1;_last_sun=-1;_last_action="";_handover_usec=0

func _watch_handover(now:int,elapsed:float)->void:
	if not is_instance_valid(game) or _event_log.size()>=80:return
	var time_ms:float=float(now-_handover_usec)/1000.
	var events:Dictionary={}
	if is_instance_valid(_support):
		var count:int=int(_support.get("_spawn_count"))
		if count!=_recent_spawn_count:
			_recent_spawn_count=count;events.support_spawn_count=count;events.support_spawn_max_ms=float(_support.get("_spawn_max_ms"))
	var slot:CardSlotBattle=game.card_manager.card_slot_battle
	if is_instance_valid(slot) and int(slot.sun_value)!=_last_sun:
		_last_sun=int(slot.sun_value);events.sun=_last_sun
	var bosses:Array=game.zombie_manager.get_living_bosses()
	if bosses.size()==1:
		var presentation:Node=bosses[0].get("presentation")
		if is_instance_valid(presentation):
			var action:String=str(presentation.get("action"))
			if action!=_last_action:_last_action=action;events.action=action
	if elapsed>25.:events.frame_ms=elapsed
	if not events.is_empty():events.time_ms=time_ms;_event_log.append(events)

func _watch_zombie_birth(zombie:Zombie000Base)->void:
	if _phase!="phase2_idle" or _event_log.size()>=80:return
	_event_log.append({"birth_type":int(zombie.zombie_type),"time_ms":float(Time.get_ticks_usec()-_handover_usec)/1000.})

func _battle(branch:String,low:bool)->void:
	seed(8111)
	get_tree().current_scene=null
	print("FURNACE_ENTRY_MEMORY ",JSON.stringify(_snapshot()))
	game=await Stage.open(self,low,true,false)
	if not is_instance_valid(game):get_tree().quit(1);return
	var manager:ZombieManager=game.zombie_manager
	if _detail:manager.signal_zombie_created.connect(_watch_zombie_birth)
	for row:int in range(4):
		for col:int in range(8):
			var cell:PlantCell=game.board.cell_at(Vector2i(row,col))
			if cell==null or not cell.living_plants().is_empty():continue
			var p:Plant000Base=cell.create_plant(CharacterRegistry.PlantType.P001PeaShooterSingle,false,false,false,false,null,PlantCell.PlacementOrigin.LevelSetup)
			if is_instance_valid(p):
				var attack:AttackComponentBase=p.get_node_or_null("AttackComponent") as AttackComponentBase
				if attack!=null:attack.disable_component(ComponentNormBase.E_IsEnableFactor.InitType)
	for i:int in range(12):
		var cell:PlantCell=game.board.cell_at(Vector2i(i%4,8+i%3))
		var z:Zombie000Base=manager.create_skill_zombie(CharacterRegistry.ZombieType.Z001Norm,i%4,cell.get_spawn_global_position().x)
		if is_instance_valid(z):z.move_component.set_move_rate_source(get_instance_id(),0.)
	await _wait(1.0)
	seed(8111)
	_branch=branch
	if _detail:
		_root=get_viewport().get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(_root,true)
	Engine.time_scale=_speed
	_phase="entrance";_collect=true
	var s:int=Time.get_ticks_usec()
	var john:ZB000Base=manager.try_create_boss_from_card(CharacterRegistry.ZombieBossType.ZB008John)
	var joe:ZB000Base=manager.try_create_boss_from_card(CharacterRegistry.ZombieBossType.ZB009Joe)
	var spawn_ms:float=float(Time.get_ticks_usec()-s)/1000.
	if not is_instance_valid(john) or not is_instance_valid(joe):get_tree().quit(1);return
	await _wait(7.)
	john.get_node("FurnaceBossRuntime").call("suspend_for_phase")
	joe.get_node("FurnaceBossRuntime").call("suspend_for_phase")
	var survivor:ZB000Base=john if branch=="john" else joe
	var peer:ZB000Base=joe if branch=="john" else john
	var c:Node=survivor.get_node("JohnPhaseTwo" if branch=="john" else "JoePhaseTwo")
	_phase="death";_dying=weakref(peer)
	peer.hp_component.Hp_loss_death(false)
	var deadline:int=Time.get_ticks_msec()+130000
	while bool(c.get("transitioning")) and Time.get_ticks_msec()<deadline:
		var cine:Node=c.get("_cine") as Node
		if is_instance_valid(cine) and bool(cine.get("active")):
			_phase="transition";_cine=weakref(cine)
		await get_tree().process_frame
	if not bool(c.get("committed")) or bool(c.get("transitioning")):push_error("FURNACE_PERF_HANDOFF_FAIL");get_tree().quit(1);return
	_phase="phase2_idle";_handover_usec=Time.get_ticks_usec()
	_support=game.zombie_manager.get_node_or_null("FurnaceBossReinforcements")
	await _wait(5.)
	if _terminal and branch=="joe":
		_phase="terminal_death";_dying=weakref(survivor)
		survivor.get_node("FurnaceBossRuntime").call("suspend_for_phase")
		var identity:int=survivor.get_instance_id()
		survivor.hp_component.Hp_loss_death(false)
		var until:int=Time.get_ticks_msec()+45000
		while is_instance_id_valid(identity) and Time.get_ticks_msec()<until:await get_tree().process_frame
		assert(not is_instance_id_valid(identity),"Terminal Joe death did not complete")
	_collect=false
	_report(branch,spawn_ms)
	Engine.time_scale=1.
	_support=null
	if _detail:RenderingServer.viewport_set_measure_render_time(_root,false)
	await Stage.close(self,game)
