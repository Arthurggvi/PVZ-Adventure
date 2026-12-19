## Production transaction around the exact approved V4 presentation samples.
## No fixture, replacement actor, or parallel battle HP. All hits and births
## are delivered through the registered Boss and native combat entries.
extends Node

## 主线熔炉数值表；非主线保持原生技能。
const MainlineBalance = preload("res://scripts/character/zombie_boss/shared/furnace_mainline_balance.gd")
signal finished
signal cancelled
const ROOT="res://scripts/character/zombie_boss/joe/phase_two/"
const Authority=preload(ROOT+"authority.gd")
const Camera=preload(ROOT+"camera.gd")
const Storm=preload(ROOT+"storm_field.gd")
const Impact=preload(ROOT+"storm_impact.gd")
const Optics=preload(ROOT+"storm_optics.gd")
const Sweep=preload(ROOT+"grid_discharge.gd")
const Voltage=preload(ROOT+"refraction.gd")
const Summon=preload(ROOT+"summon.gd")
const Hit=preload("res://scripts/character/zombie_boss/joe/joe_voltage_hit.gd")
const NativeSummon=preload("res://scripts/character/zombie_boss/joe/joe_summon_combat.gd")
const ART="res://assets/adventure/zombies/joe/"
const HANDOVER:float=41.
var boss:ZB000Base
var game:MainGameManager
var presentation:Node2D
var body:Node2D
var authority:Authority
var furnace:Node
var camera:Camera=Camera.new()
var grid:Sweep
var grid_far:Storm
var grid_near:Storm
var grid_impact:Impact
var grid_optics:Optics
var volts:Voltage=Voltage.new()
var summon:Summon=Summon.new()
var _attacks:Node2D
var _foreground:Node2D
var _background:Node2D
var _ctx:RefCounted
var audio:Dictionary={}
var t:float=0.
var last:float=-.01
var active:bool=false
var _closed:bool=false
var _camera_bound:bool=false
var _source_id:int=0
var _cues:int=0
var _sweep_seen:Dictionary={}
var _refraction_hits:int=0
var _ready:Dictionary={}
var _round:int=-1
const Retirement=preload(ROOT+"retirement.gd")
var _retirement:Retirement=Retirement.new()
var _visual_stage:int=0
var max_visual_prepare_ms:float=0.
func prepare(host:ZB000Base,p:Node2D,ready:Dictionary)->bool:
	boss=host;presentation=p;body=p.get("_body");_ready=ready
	game=Global.main_game;furnace=game.get_node("FurnaceDirector");_round=game.curr_game_round
	authority=Authority.new();authority.name=&"JoeEmergencyAuthority";furnace.add_child(authority);authority.setup(boss,p)
	_ctx=p.context_for_action();_ctx.configure(p,body.body_height);_ctx.refresh(body.anchors,body.state)
	_attacks=Node2D.new();authority.world.add_child(_attacks)
	if not summon.prepare(game,_attacks,_ctx.data,ready[NativeSummon.SCENE],ready[ART+"summon.ogg"]):return false
	volts.bind(_attacks,_ctx.data,ready[ART+"voltage.ogg"],_ctx,_refraction_hit)
	grid=Sweep.new();_attacks.add_child(grid);grid.bind(game,_grid_hit)
	_source_id=presentation.get_instance_id()
	_audio("takeover",-2.);_audio("power",-3.);_audio("sweep",-1.)
	set_process(false);return true
## 巨人准备完成后，每个自然帧只构造一个表现阶段。
## 本体受伤保护与暂停租约仍由原控制器持有；镜头与音频直到 begin 才开始。
func prepare_next(budget_usec:int=4000)->int:
	var profile:Node=furnace.get("_cpu_profile")
	var before:int=Time.get_ticks_usec() if is_instance_valid(profile) else 0
	var summon_ready: bool = summon.driver.is_prepared() # 此前已完成才可继续装配下一表现阶段。
	var status:int=summon.prepare_next(budget_usec)
	if is_instance_valid(profile):profile.record(&"joe_summon_prepare_step",Time.get_ticks_usec()-before)
	if status!=ResourceLoader.THREAD_LOAD_LOADED:return status
	if not summon_ready:return ResourceLoader.THREAD_LOAD_IN_PROGRESS
	var started:int=Time.get_ticks_usec()
	var stage_done:bool=true
	match _visual_stage:
		0:
			stage_done=authority.bind_step(_ready,_ready[ROOT+"alarm.res"])
		1:
			var board:Sprite2D=authority.lighting.board
			_background=Node2D.new();authority.rear_world.add_child(_background)
			grid_far=Storm.new();_background.add_child(grid_far);grid_far.bind(grid,board,true);grid_far.hide()
		2:
			var board:Sprite2D=authority.lighting.board
			_foreground=Node2D.new();authority.world.add_child(_foreground)
			grid_near=Storm.new();_foreground.add_child(grid_near);grid_near.bind(grid,board,false);grid_near.hide()
		3:
			grid_impact=Impact.new();_foreground.add_child(grid_impact);grid_impact.bind(grid);grid_impact.hide()
			grid_optics=Optics.new();authority.add_child(grid_optics);grid_optics.bind(grid)
		_:
			return ResourceLoader.THREAD_LOAD_LOADED
	if is_instance_valid(profile):profile.record(StringName("joe_visual_prepare_%d"%_visual_stage),Time.get_ticks_usec()-started)
	max_visual_prepare_ms=maxf(max_visual_prepare_ms,float(Time.get_ticks_usec()-started)/1000.)
	if stage_done:_visual_stage+=1
	return ResourceLoader.THREAD_LOAD_IN_PROGRESS
func _audio(key:String,db:float)->void:
	var player:=AudioStreamPlayer.new();player.bus=furnace.call("boss_environment_audio_bus")
	player.stream=_ready[ROOT+key+".res"];player.volume_db=db;add_child(player);audio[key]=player
func begin()->void:
	if not _valid():abort();return
	camera.bind(game);_camera_bound=true
	print("JOE_AUTHORITY_VISUAL_PREP max_slice_ms=",max_visual_prepare_ms)
	audio.takeover.play()
	active=true;set_process(true)
	print("JOE_AUTHORITY_CINEMATIC_BEGIN real_boss=",boss.get_instance_id()," hp=",boss.hp_component.curr_hp)
func _valid()->bool:
	return is_instance_valid(boss) and not boss.is_death and not boss.is_queued_for_deletion() \
		and is_instance_valid(game) and game==Global.main_game and not game.is_queued_for_deletion() \
		and game.curr_game_round==_round and game.zombie_manager.is_game_running()
func _refraction_hit(plant:Plant000Base)->void:
	if not active or not _valid() or not is_instance_valid(plant) or plant.is_death:return
	if Hit.hit(boss,plant,0):_refraction_hits+=1
func _grid_hit(address:Vector2i)->void:
	if not active or not _valid():return
	var cell:PlantCell=game.board.cell_at(address)
	if not is_instance_valid(cell):return
	for plant:Plant000Base in cell.living_plants():
		if not _valid() or not active:return
		if not is_instance_valid(plant) or plant.is_death or _sweep_seen.has(plant.get_instance_id()):continue
		_sweep_seen[plant.get_instance_id()]=true
		var damage: int = MainlineBalance.TAKEOVER_DAMAGE if MainlineBalance.active(game) else 800 # 转场扫格和狂暴常规电压独立结算。
		Hit.hit(boss,plant,damage)
		print("JOE_AUTHORITY_GRID_DAMAGE cell=",address," damage=",damage," stun=2")
func _event(at:float,label:StringName)->bool:
	if last<at and t>=at:
		_cues+=1;print("JOE_AUTHORITY_CUE ",label," time=",t);return true
	return false
func _process(delta:float)->void:
	if not active:return
	if not _valid():abort();return
	last=t;t+=delta
	# V4's post-39.5 second section is the permanent idle state; transfer
	# its exact lighting clock at 41s, rather than replaying the preview tail.
	if t>=HANDOVER:_complete();return
	authority.rig.sample(t)
	var anchors:Dictionary=body.anchors
	_ctx.refresh(anchors,body.state)
	var bounds:Rect2=game.get_viewport().get_canvas_transform().affine_inverse()*game.get_viewport().get_visible_rect()
	volts.sample(t,anchors,bounds)
	if not active or not _valid():abort();return
	grid.sample(t)
	if not active or not _valid():abort();return
	if is_instance_valid(grid_far):grid_far.sample(t);grid_near.sample(t);grid_impact.sample(t)
	summon.sample(t,bounds)
	var flash:float=maxf(volts.flash,grid.flash)
	var lights:Array[Vector4]=grid.lights().duplicate() if not grid.fronts.is_empty() else volts.lights().duplicate()
	if grid.fronts.is_empty():lights.append_array(summon.lights())
	if t>=15.5 and grid.fronts.is_empty():
		lights.append_array(authority.core_lights(t))
	lights.sort_custom(func(a:Vector4,b:Vector4)->bool:return a.w>b.w)
	if lights.size()>4:lights.resize(4)
	body.set_lighting(lights,authority.disk)
	furnace.call("set_skill_lights",_source_id,lights,minf(1.,flash),Color(.38,.74,1.))
	authority.sample(t,flash,grid.fronts)
	camera.advance(t,body,flash,grid.shock)
	if is_instance_valid(grid_optics):grid_optics.sample(t)
	_retirement.advance(self)
	_event(4.,"authority_gesture");_event(5.55,"command_sent");_event(8.35,"bank1_off")
	_event(8.87,"bank2_off");_event(9.40,"bank3_off");_event(10.02,"bank4_off")
	_event(10.42,"blackout");_event(11.22,"alarm_begin")
	if _event(11.22,"emergency_supply"):authority.begin_alarm(t)
	if _event(15.2,"reverse_energy"):audio.power.play()
	_event(21.,"three_refractions")
	if _event(26.70,"sweep_charge"):audio.sweep.play()
	_event(33.25,"four_giant_dispatch")
	_event(39.50,"persistent_emergency")
func _release_transient()->void:
	active=false;set_process(false)
	if _camera_bound:camera.cleanup();_camera_bound=false
	if is_instance_valid(furnace):furnace.call("clear_skill_lights",_source_id)
	summon.cleanup()
	for player:AudioStreamPlayer in audio.values():player.stop();player.stream=null
	for n:Node in [_attacks,_foreground,_background,grid_optics]:
		if is_instance_valid(n):n.queue_free()
	_ready.clear()
func _complete()->void:
	if _closed:return
	_closed=true
	volts.report()
	print("JOE_AUTHORITY_TRANSITION_COMPLETE cues=",_cues," cells=",grid.hits," unique_plants=",_sweep_seen.size()," refractions_stunned=",_refraction_hits," giants=",summon.landed)
	_release_transient()
	finished.emit()
	queue_free()
## 死亡时撤销未完成攻击并归还镜头，转交已经取得的实际权限。
func detach_for_death()->Node:
	if _closed:return null
	_closed=true;_release_transient()
	var result:Node=authority
	authority=null
	if is_instance_valid(result) and not bool(result.get("_bound")):
		result.stop();result.queue_free();result=null
	if is_instance_valid(result):result.suspend_for_death()
	queue_free()
	return result

func abort()->void:
	if _closed:return
	_closed=true
	_release_transient()
	if is_instance_valid(authority):authority.stop();authority.queue_free()
	cancelled.emit();queue_free()
func _exit_tree()->void:
	if not _closed:
		_closed=true;_release_transient()
		if is_instance_valid(authority):authority.stop();authority.queue_free()

