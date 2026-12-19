## D3 审定时间轴的正式导演。原生死亡登记完成后才进入，不重复扣血或造奖杯。
extends Node
const ROOT="res://scripts/character/zombie_boss/joe/death/"
const Score=preload("score.gd")
const Prepared=preload("prepared_assets.gd")
## 正式遭遇和非终场演出使用相同的结算资格判断。
const DeathEntry=preload("entry.gd")
const World=preload("stage/world.gd")
const Native=preload("body/native_driver.gd")
const Debris=preload("body/debris.gd")
const Spatial=preload("spatial/renderer.gd")
const Routes=preload("field/routes.gd")
## 与钢桥共用透视的贴地风压和炉灰。
const DeckGale=preload("field/deck_gale.gd")
const Composite=preload("field/compositor.gd")
const Warning=preload("stage/warning.gd")
const Mix=preload("audio/mix_lease.gd")
var world:World=World.new()
var rig:Native=Native.new()
var mix:Mix=Mix.new()
var debris:Debris
var spatial:Spatial
## 桥板上方、角色脚下的气流层。
var gale:DeckGale
var routes:Array[Routes]=[]
var optical:Composite
var warning:Warning
var sound:AudioStreamPlayer
var boss:ZB000Base
var final:bool
## 全长镜头在本轮真实胜利条件下才有权清除余敌并永久停电、停乐。
var terminal_end:bool=false
var t:float=0.
var last:float=-.001
var next_visual:float=0.
var elapsed:float=0.
var closed:bool=false
var completed:bool=false
var round_id:int
var frozen_origin:Vector2
var captured:bool=false
var core:Vector2
var main_at:float
var all_lights:Array[Vector4]=[]
var last_stage:int=-1
var low:bool
var samples:int=0
var max_cpu_usec:int=0
var total_cpu_usec:int=0

## 入口在资源到齐后创建本导演；每自然帧最多推进一个不可抢占阶段。
var _prepare_phase:int=0
var _ready_assets:Dictionary={}
var _prepared:Prepared
var _source:Node2D
var _authority:Node
var _last_prepare_frame:int=-1
var _max_prepare_usec:int=0
var _started:bool=false

func configure(host:ZB000Base,source:Node2D,authority:Node,p2:bool,ready:Dictionary,prepared:Prepared=null)->void:
	boss=host;final=p2;main_at=Score.main(final)
	terminal_end=final and DeathEntry.ends_battle(Global.main_game,host)
	low=Global.config_service.optional_rendering_disabled
	round_id=Global.main_game.curr_game_round
	_source=source;_authority=authority;_ready_assets=ready;_prepared=prepared
	process_priority=155;set_process(false)

## 返回 ResourceLoader 兼容状态；全程不开始音轨、镜头和伤害时间轴。
func prepare_next()->int:
	var frame:int=Engine.get_process_frames()
	if frame==_last_prepare_frame:return ResourceLoader.THREAD_LOAD_IN_PROGRESS
	_last_prepare_frame=frame
	var started:int=Time.get_ticks_usec()
	var ok:bool=true
	match _prepare_phase:
		0:ok=world.bind(boss,_source,_authority,final,true)
		1:ok=rig.bind(world.body,final,_ready_assets,low)
		2:
			debris=Debris.new();world.owner.add_child(debris);debris.bind(rig,main_at,world.near,_prepared)
		3:debris.prepare_ash(_prepared)
		4:
			if _prepared!=null:
				var warm:Node=world.game.get_node_or_null("FurnaceDirector/BossRootWarm")
				if is_instance_valid(warm):spatial=warm.take_joe_volume(world.owner) as Spatial
			if not is_instance_valid(spatial):
				spatial=Spatial.new();world.owner.add_child(spatial)
			spatial.bind(world.board,world.game,rig.foot,_ready_assets[ROOT+"field/density_atlas.png"],final,boss,low,true)
		5:
			if final:spatial.bind_relief(world.game,boss,low)
		6:
			gale=DeckGale.new();world.far.add_child(gale);gale.bind(spatial,world.row_bounds,rig.foot)
			debris.network.view_projection=spatial.render_arc
		7,8:
			var back:bool=_prepare_phase==7
			var root:Node2D=world.far if back else world.near
			var route:=Routes.new();root.add_child(route);route.bind(world.game,world.points,back)
			route.network.view_projection=spatial.render_arc;routes.append(route);route.z_index=5
		9:
			optical=Composite.new();world.owner.add_child(optical);optical.bind(spatial)
		10:
			if final:
				warning=Warning.new();world.owner.add_child(warning);warning.bind()
			sound=AudioStreamPlayer.new();add_child(sound);sound.bus=&"SFX";sound.volume_db=0.
			sound.stream=_ready_assets.get(ROOT+"audio/"+("final.ogg" if final else "local.ogg")) as AudioStream
			ok=sound.stream!=null
		_:
			return ResourceLoader.THREAD_LOAD_LOADED
	var spent:int=Time.get_ticks_usec()-started
	_max_prepare_usec=maxi(_max_prepare_usec,spent)
	if not ok:return ResourceLoader.THREAD_LOAD_FAILED
	_prepare_phase+=1
	return ResourceLoader.THREAD_LOAD_LOADED if _prepare_phase>=11 else ResourceLoader.THREAD_LOAD_IN_PROGRESS

## 唯一原子提交：同一帧转移真实身体、镜头与音轨。此前入口仍采样旧姿态。
func start_prepared()->bool:
	if _started or _prepare_phase<11:return false
	world.activate()
	if not rig.begin():return false
	mix.bind(world.furnace)
	core=rig.anchors.get("chest",world.body.anchors.chest);frozen_origin=core
	_sample(0.,0.)
	_ready_assets={};_prepared=null;_source=null;_authority=null
	sound.play()
	_started=true;set_process(true)
	print("JOE_D3_DEATH_BEGIN phase=",2 if final else 1," real_hp=",boss.hp_component.curr_hp," duration=",Score.end(final)," low=",low," prepare_max_ms=",float(_max_prepare_usec)/1000.)
	return true

## 取消前尚未建立 world 租约时，由原入口负责归还authority。
func cancel_preparation()->bool:
	var owned:bool=world.active
	_dispose()
	return owned

func _valid()->bool:
	return is_instance_valid(boss) and boss.is_death and is_instance_valid(world.game) and world.game==Global.main_game 		and not world.game.is_queued_for_deletion() and world.game.curr_game_round==round_id 		and world.game.zombie_manager.allows_boss_defeat_presentation(boss)

func _process(delta:float)->void:
	if closed:return
	if not _valid():
		_dispose()
		if is_instance_valid(boss) and boss.is_death and not boss.is_queued_for_deletion():boss.queue_free()
		return
	spatial.observe_frame(delta)
	elapsed+=delta
	if elapsed+0.00001<next_visual:return
	var now:float=minf(elapsed,Score.end(final))
	var dt:float=now-t
	last=t;t=now;next_visual=(floorf(elapsed*30.)+1.)/30.
	var cpu:int=Time.get_ticks_usec()
	_sample(t,dt)
	var cost:int=Time.get_ticks_usec()-cpu
	samples+=1;total_cpu_usec+=cost;max_cpu_usec=maxi(max_cpu_usec,cost)
	if t>=Score.end(final):_complete()

func crossed(at:float)->bool:return last<at and t>=at
func _local_kick(at:float,amp:Vector2)->void:
	if not final and crossed(at) and not world.game.zombie_manager.get_living_bosses().is_empty():
		world.actual_cam.shake_once(amp,.52,11.)

func _sample(at:float,dt:float)->void:
	var q:Dictionary=Score.state(at,final)
	if final and crossed(main_at):
		terminal_end=DeathEntry.ends_battle(world.game,boss) # 在实际重拍再核对当前遭遇，防止中途新出现另一名 Boss。
		if terminal_end:world.game.zombie_manager.clear_enemy_zombies_on_final_defeat()
	q.terminal_end=terminal_end
	# 慢帧跨过接触点时，让身体和镜头至少共用一个完整冲击帧，随后的余光仍按原声时钟衰减。
	if (crossed(float(q.launch)) and float(q.launch_age)<.20) or (crossed(main_at) and float(q.age)<.20):
		q.strike_ink=1.
	if not rig.destroyed:rig.sample(at,q)
	core=rig.anchors.chest
	if crossed(main_at-.88):debris.release(1,.53 if final else .43)
	if crossed(main_at-.38):debris.release(2,.61 if final else .44)
	if crossed(main_at):
		captured=true;frozen_origin=core;debris.release(3,1.22 if final else .85)
		print("JOE_D3_MAIN_BURST t=",at," origin=",core)
	if crossed(main_at+.10):debris.release(-1,1.07 if final else .77)
	debris.sample(at,dt)
	var origin:Vector2=frozen_origin if captured else core
	for r:Routes in routes:r.sample(q,rig.anchors,origin)
	all_lights.clear()
	for r:Routes in routes:all_lights.append_array(r.candidates)
	all_lights.append_array(debris.lights())
	all_lights.sort_custom(func(a:Vector4,b:Vector4)->bool:return a.w>b.w)
	if all_lights.size()>4:all_lights.resize(4)
	var data:Dictionary=world.environment(q,origin,all_lights,dt)
	if not rig.destroyed:rig.lighting(all_lights,data,world.disk)
	spatial.sample(q,core,origin,world.lens());optical.sample(q)
	gale.sample(q)
	if is_instance_valid(spatial.relief):
		debris.project_surface(spatial.relief.host_plane)
	# Both cutoffs are irreversible on the production monotonic score. The
	# last visible sample has already been published; no shortened effect.
	if not spatial.retired and float(q.age)>=3.65:
		optical.retire_fields();spatial.retire_volume(at)
	if final and world.cinematic.shot==7 and is_instance_valid(spatial.relief) and not spatial.relief.active:
		optical.retire_relief();spatial.retire_relief()
	if rig.destroyed and not rig.art_retired and debris.ash_index>=debris.ash_catalog.size():
		rig.retire_art()
	if is_instance_valid(warning):warning.sample(q)
	mix.sample(q)
	_local_kick(float(q.launch),Vector2(24.,12.));_local_kick(main_at,Vector2(32.,17.))
	if last_stage!=int(q.stage):
		last_stage=int(q.stage);print("JOE_D3_CUE stage=",last_stage," t=",at)
	if crossed(float(q.launch)):print("JOE_D3_COLUMN_LAUNCH t=",at," source=",core)

func _complete()->void:
	if closed:return
	completed=true
	print("JOE_D3_DEATH_COMPLETE phase=",2 if final else 1," seconds=",t," plates=",debris.released.size(),
		" ash=",debris.ash_index," cpu_avg_ms=",float(total_cpu_usec)/maxi(1,samples)/1000.,
		" cpu_max_ms=",max_cpu_usec/1000.," render=",spatial.render_report())
	for r:Routes in routes:
		print("JOE_D3_GEOMETRY_POOL vertices=",r.network.pool.peak_vertices," allocations=",r.network.pool.rebuilds," capacity=",r.network.pool.capacity)
	print("JOE_D3_ASH_POOL vertices=",debris.ash_pool.peak_vertices," allocations=",debris.ash_pool.rebuilds)
	_dispose()
	if is_instance_valid(boss) and boss.is_death and not boss.is_queued_for_deletion():
		boss.request_trophy();boss.queue_free()

func _dispose()->void:
	if closed:return
	closed=true;set_process(false)
	if is_instance_valid(sound):sound.stop();sound.stream=null
	mix.cleanup()
	if is_instance_valid(optical):optical.retire_fields();optical.retire_relief()
	if is_instance_valid(spatial):spatial.cleanup()
	world.restore(completed)

func _exit_tree()->void:_dispose()
