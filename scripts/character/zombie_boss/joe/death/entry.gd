## 正式死亡交接。先捕获原生姿态，再撤销旧战斗回调；资源走既有分帧批次。
extends Node
const ROOT="res://scripts/character/zombie_boss/joe/death/"
const Batch=preload("res://scripts/ui/transitions/resource_load_batch.gd")
## 复用战场既有准备预算，不额外缓存资源。
const PrepBudget = preload("res://scripts/character/zombie_boss/shared/furnace_preparation_budget.gd")
const Motion=preload("res://scripts/character/zombie_boss/joe/joe_motion.gd")
const Prepared=preload("prepared_assets.gd")
var boss:ZB000Base
var source:Node2D
var body:Node2D
var game:MainGameManager
var authority:Node
var batch:Batch
var paths:=PackedStringArray()
var assets_ready:Dictionary={}
var full:bool=false
var dead:bool=false
var handed:bool=false
var closed:bool=false
var prepared_full:bool=false
var initial:Dictionary={}
var settle:float=0.
var settle_duration:float=0.
var clock:float=0.
var energy:float=.08
var round_id:int
var action_name:StringName
var prepared:Prepared
var director:Node
var director_ready:bool=false

## [param battle] 的正式末波中，只有当前登记的乔本人可以用终爆清场并移交持续断电。
## [param host] 为死亡导演的原生演员。独立召唤的全长演出继续使用临时灯光和混音。
static func ends_battle(battle:MainGameManager,host:ZB000Base)->bool:
	return FurnaceBossRuntime.ends_battle(battle,host)

func setup(host:ZB000Base,p:Node2D)->void:
	boss=host;source=p;body=p.get("_body");game=Global.main_game
	round_id=game.curr_game_round;process_priority=145;set_process(false)

## 只在低血量或实际死亡时准备；常态待机不持有任何死亡专属纹理。
func prepare(phase_two:bool)->void:
	if closed or handed:return
	if (batch!=null or not assets_ready.is_empty()) and prepared_full==phase_two:return
	if batch!=null:batch.cancel();batch=null
	assets_ready.clear();prepared_full=phase_two
	paths=body.resource_paths(&"voltage")
	for n:String in ["parent","left_upper","left_fore","right_upper","right_fore"]:
		paths.append(ROOT+"body/"+n+"_mask.png")
	paths.append(ROOT+"field/density_atlas.png")
	paths.append(ROOT+"audio/"+("final.ogg" if phase_two else "local.ogg"))
	paths.append(ROOT+"director.gd")
	batch=Batch.new()
	if batch.start(paths,12000)!=OK:
		batch.cancel();batch=null
	set_process(true)

func begin()->bool:
	if dead or closed or not is_instance_valid(body):return false
	# 捕获真实材质与骨段状态，而不是从 idle 重新播放。
	initial=body.state.duplicate(true);action_name=body.action
	clock=float(body.get("_clock"))
	energy=float(body.get("_body").get_shader_parameter("energy"))
	initial["energy"]=energy
	initial["strain"]=float(body.get("_body").get_shader_parameter("strain"))
	settle_duration=.68 if float(initial.get("mix",0.))>.002 or absf(float(initial.get("lean",0.)))>.001 or absf(float(initial.get("sink",0.)))>.1 else 0.
	var phase:Node=boss.get_node_or_null("JoePhaseTwo")
	if is_instance_valid(phase):authority=phase.call("take_death_authority")
	full=bool(boss.get("phase_two_authority")) and is_instance_valid(authority) and authority.get("_bound") and game.zombie_manager.get_living_bosses().is_empty()
	source.call("take_death_body")
	dead=true
	var warm:Node=game.get_node_or_null("FurnaceDirector/BossRootWarm")
	if is_instance_valid(warm):prepared=warm.take_joe_death_assets()
	prepare(full);set_process(true)
	print("JOE_D3_DEATH_CAPTURE phase=",2 if full else 1," action=",action_name," mix=",initial.get("mix",0.)," real_hp=",boss.hp_component.curr_hp)
	return true

func _valid()->bool:
	return is_instance_valid(boss) and not boss.is_queued_for_deletion() and is_instance_valid(game) and game==Global.main_game and game.curr_game_round==round_id

func _pose(delta:float)->void:
	clock+=delta
	if settle_duration>0. and settle<settle_duration:
		settle=minf(settle_duration,settle+delta)
		var u:float=smoothstep(0.,settle_duration,settle)
		var ending:Dictionary=Motion.pose(&"summon",2.05) if action_name==&"summon" else Motion.pose(&"idle",0.)
		ending.energy=energy;ending.strain=0.
		var state:Dictionary=initial.duplicate()
		for k:String in ending:
			if initial.has(k):state[k]=lerpf(float(initial[k]),float(ending[k]),u)
		body.apply_pose(state,clock)
	else:
		# Only switch the native art group once the previous morph has reached zero.
		body.select(&"idle")
		var state:Dictionary=Motion.pose(&"idle",0.)
		state.energy=energy;body.apply_pose(state,clock)
	if is_instance_valid(authority) and authority.get("_bound"):
		authority.sample(float(authority.t)+delta)

func _process(delta:float)->void:
	if not _valid():_release();queue_free();return
	if dead and not game.zombie_manager.allows_boss_defeat_presentation(boss):
		_release()
		if is_instance_valid(boss) and not boss.is_queued_for_deletion():boss.queue_free()
		queue_free();return
	if dead:_pose(delta)
	if batch==null and assets_ready.is_empty():
		if dead:_fallback("resource preparation failed")
		else:set_process(false)
		return
	var work: PrepBudget.FrameWork = PrepBudget.current(game) # 死亡准备与存活兄弟共用账本。
	if assets_ready.is_empty():
		var status:int=batch.poll(work, &"joe_death_load")
		if status==ResourceLoader.THREAD_LOAD_FAILED or status==ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			batch.cancel();batch=null
			if dead:_fallback("resource batch failed")
			else:set_process(false)
			return
		if status!=ResourceLoader.THREAD_LOAD_LOADED:return
		for p:String in paths:assets_ready[p]=batch.get_resource(p)
		batch.abandon();batch=null
	if not dead:set_process(false);return
	if PrepBudget.allowance(work,&"joe_death_assembly")<=0:return
	var started:int=Time.get_ticks_usec()
	if not is_instance_valid(director):
		var driver:Script=assets_ready.get(ROOT+"director.gd")
		if driver==null:_fallback("director missing");return
		director=driver.new();director.name="JoeDeathPreparing";boss.add_child(director)
		director.configure(boss,source,authority,full,assets_ready,prepared)
	elif not director_ready:
		var result:int=director.prepare_next()
		if result==ResourceLoader.THREAD_LOAD_FAILED:
			PrepBudget.charge(work,started);_fallback("director preparation failed");return
		director_ready=result==ResourceLoader.THREAD_LOAD_LOADED
	elif settle>=settle_duration:
		if not director.start_prepared():
			PrepBudget.charge(work,started);_fallback("director commit failed");return
		director.name="JoeDeath";director=null
		handed=true;authority=null;assets_ready.clear();prepared=null;queue_free()
	PrepBudget.charge(work,started)

func _fallback(reason:String)->void:
	push_warning("JOE_D3_DEATH_FALLBACK "+reason)
	if full and ends_battle(game,boss):game.zombie_manager.clear_enemy_zombies_on_final_defeat()
	_release()
	if _valid() and boss.is_death:
		boss.request_trophy();boss.queue_free()

func _release()->void:
	if closed:return
	closed=true;set_process(false)
	if batch!=null:batch.cancel();batch=null
	assets_ready.clear();prepared=null
	if is_instance_valid(director):
		if director.cancel_preparation():authority=null
		director.queue_free();director=null
	if is_instance_valid(authority):authority.stop();authority.queue_free()
	authority=null

func _exit_tree()->void:_release()
