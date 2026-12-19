## Isolated acceptance scene, not a production phase controller.
## Native John death, native Joe rig, original skill effects and real lighting receivers.
extends Node
const Stage=preload("res://tests/adventure/joe_acceptance_stage.gd")
const Capture=preload("res://tests/adventure/furnace_capture_audio.gd")
const Lighting=preload("res://tests/adventure/joe_phase2_preview/lighting.gd")
const Rig=preload("res://tests/adventure/joe_phase2_preview/command_rig.gd")
const Camera=preload("res://tests/adventure/joe_phase2_preview/camera.gd")
const Hud=preload("res://tests/adventure/joe_phase2_preview/hud.gd")
const Routes=preload("res://tests/adventure/joe_phase2_preview/power_routes.gd")
const Storm=preload("res://tests/adventure/joe_phase2_preview/storm_field.gd")
const Impact=preload("res://tests/adventure/joe_phase2_preview/storm_impact.gd")
const Optics=preload("res://tests/adventure/joe_phase2_preview/storm_optics.gd")
const Sweep=preload("res://tests/adventure/joe_phase2_preview/grid_discharge.gd")
const Voltage=preload("res://tests/adventure/joe_phase2_preview/refraction.gd")
const Summon=preload("res://tests/adventure/joe_phase2_preview/summon.gd")
const ROOT="res://tests/adventure/joe_phase2_preview/"
const FINISH:float=53.5
var game:MainGameManager
var joe:ZB000Base
var john:ZB000Base
var presentation:Node2D
var body:Node2D
var furnace:Node
var capture:Capture
var lighting:Lighting=Lighting.new()
var rig:Rig=Rig.new()
var camera:Camera=Camera.new()
var hud:Hud
var far:Routes
var near:Routes
var grid:Sweep
var grid_far:Storm
var grid_near:Storm
var grid_impact:Impact
var grid_optics:Optics
var volts:Voltage=Voltage.new()
var summon:Summon=Summon.new()
var world:Node2D
var disk:Texture2D
var audio:Dictionary={}
var t:float=0.
var last:float=-.01
var active:bool=false
var _frozen:Dictionary={}
var _source_id:int=0
var _cues:int=0
func _ready()->void:
	get_tree().current_scene=null;process_mode=Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()
func arg(prefix:String)->String:
	for a:String in OS.get_cmdline_user_args():
		if a.begins_with(prefix):return a.trim_prefix(prefix)
	return ""
func _layer(depth:int)->Node2D:
	var layer:=CanvasLayer.new();layer.layer=depth;layer.follow_viewport_enabled=true;game.add_child(layer)
	var node:=Node2D.new();layer.add_child(node);return node
func _audio(key:String,db:float)->void:
	var player:=AudioStreamPlayer.new();player.bus=furnace.call("boss_environment_audio_bus")
	player.stream=load(ROOT+key+".res") as AudioStream
	player.volume_db=db;add_child(player);audio[key]=player
func _run()->void:
	get_tree().create_timer(150.,true,false,true).timeout.connect(func():push_error("JOE_PREVIEW_TIMEOUT");get_tree().quit(2))
	game=await Stage.open(self,false,true,false)
	assert(is_instance_valid(game))
	furnace=game.get_node("FurnaceDirector")
	john=game.zombie_manager.try_create_boss_from_card(CharacterRegistry.ZombieBossType.ZB008John)
	joe=game.zombie_manager.try_create_boss_from_card(CharacterRegistry.ZombieBossType.ZB009Joe)
	assert(is_instance_valid(john) and is_instance_valid(joe))
	var manager:ZombieManager=game.zombie_manager
	john.place_boss_at_spawn(manager,john.get_default_boss_spawn_position(manager,1))
	joe.place_boss_at_spawn(manager,joe.get_default_boss_spawn_position(manager,2))
	john.get_node("FurnaceBossRuntime").call("suspend_for_phase")
	joe.get_node("FurnaceBossRuntime").call("suspend_for_phase")
	var support:Node=manager.get_node_or_null("FurnaceBossReinforcements")
	if support!=null:support.set_process(false)
	await get_tree().create_timer(1.0).timeout
	presentation=joe.get("presentation");presentation.stop();presentation.set_process(false)
	body=presentation.get("_body");rig.bind(body)
	var ctx:RefCounted=presentation.context_for_action();ctx.configure(presentation,body.body_height)
	ctx.refresh(body.anchors,body.state)
	disk=furnace.call("john_disk_texture")
	world=_layer(7)
	var pre:bool=await summon.prepare(game,world,ctx.data)
	assert(pre)
	volts.bind(world,ctx.data,load("res://assets/adventure/zombies/joe/voltage.ogg"))
	grid=Sweep.new();world.add_child(grid);grid.bind(game)
	_audio("takeover",-2.);_audio("alarm",-2.);_audio("power",-3.);_audio("sweep",-1.0)
	_source_id=presentation.get_instance_id()
	capture=Capture.new();add_child(capture)
	print("CINEMATIC_BGM ",SoundManager.bgm_play.stream.resource_path)
	if not await capture.begin(arg("--capture-sync="),"joe_authority_preview",30.,100.):get_tree().quit(1);return
	# Original registered John dies, including V6 grey ash and black-hole
	# suction. Joe's preview does not replace or modify that production code.
	await get_tree().create_timer(.7).timeout
	capture.mark(&"john_native_death")
	var id:int=john.get_instance_id();john.hp_component.Hp_loss_death(false)
	assert(john.is_death)
	var deadline:int=Time.get_ticks_msec()+22000
	while is_instance_id_valid(id) and Time.get_ticks_msec()<deadline:
		await get_tree().process_frame
	assert(not is_instance_id_valid(id) and not joe.is_death)
	print("JOE_PREVIEW_BROTHER_DEATH_COMPLETE")
	# In this disposable visual fixture, remove the native reward pickup only
	# after the real death has settled so it cannot cover Joe's body close-ups.
	var drops:Node2D=game.drop_item_manager.dim_coin.all_drop_coin_parent
	for child:Node in drops.get_children():
		if child is Coin:child.queue_free()
	lighting.bind(game,body)
	var board:Sprite2D=lighting.board
	far=Routes.new();var rear_world:Node2D=_layer(-8);rear_world.add_child(far);far.bind(board,lighting.points,true)
	grid_far=Storm.new();rear_world.add_child(grid_far);grid_far.bind(grid,board,true)
	grid_near=Storm.new();world.add_child(grid_near);grid_near.bind(grid,board,false)
	grid_impact=Impact.new();world.add_child(grid_impact);grid_impact.bind(grid)
	grid_optics=Optics.new();game.add_child(grid_optics);grid_optics.bind(grid)
	near=Routes.new();world.add_child(near);near.bind(board,lighting.points,false)
	camera.bind(game)
	hud=Hud.new();game.add_child(hud);hud.bind(game)
	audio.takeover.play()
	capture.mark(&"joe_takeover_start")
	active=true
	while active:await get_tree().process_frame
	volts.report()
	assert(grid.hits==44 and summon.landed==4)
	print("JOE_PREVIEW_COMPLETE seconds=",t," cues=",_cues," grid=",grid.hits," giants=",summon.landed," no_production_install=true")
	if not await capture.finish(20.):get_tree().quit(1);return
	hud.restore();camera.cleanup();lighting.cleanup();summon.cleanup()
	await Stage.close(self,game);get_tree().quit(0)
func _event(at:float,label:StringName)->bool:
	if last<at and t>=at:
		_cues+=1;capture.mark(label,&"takeover",t);print("JOE_PREVIEW_CUE ",label," time=",t);return true
	return false
func _process(delta:float)->void:
	if not is_instance_valid(game):return
	# Capture isolation only; do not write player save or change actual stage rules.
	for z:Zombie000Base in game.zombie_manager.all_zombies_1d:
		if not is_instance_valid(z) or z.is_death:continue
		var id:int=z.get_instance_id()
		if not _frozen.has(id):
			_frozen[id]=true
			if is_instance_valid(z.move_component):z.move_component.set_move_rate_source(get_instance_id(),0.)
	if not active:return
	last=t;t+=delta
	if t>=FINISH:active=false;return
	rig.sample(t)
	var anchors:Dictionary=body.anchors
	var bounds:Rect2=game.get_viewport().get_canvas_transform().affine_inverse()*game.get_viewport().get_visible_rect()
	volts.sample(t,anchors,bounds);grid.sample(t);grid_far.sample(t);grid_near.sample(t);grid_impact.sample(t);summon.sample(t,bounds)
	var flash:float=maxf(volts.flash,grid.flash)
	var lights:Array[Vector4]=grid.lights().duplicate() if not grid.fronts.is_empty() else volts.lights().duplicate()
	if grid.fronts.is_empty():lights.append_array(summon.lights())
	if t>=15.5 and grid.fronts.is_empty():
		var core:Vector2=anchors.chest
		var power:float=smoothstep(15.5,18.8,t)*(.45+.55*pow(.5+.5*sin(t*4.5),2.))
		lights.append(Vector4(core.x,core.y,200.,power*1.5))
	lights.sort_custom(func(a:Vector4,b:Vector4)->bool:return a.w>b.w)
	if lights.size()>4:lights.resize(4)
	body.set_lighting(lights,disk)
	furnace.call("set_skill_lights",_source_id,lights,minf(1.,flash),Color(.38,.74,1.))
	lighting.sample(t,flash,grid.fronts);far.sample(t,anchors,lighting.row_power);near.sample(t,anchors,lighting.row_power)
	camera.advance(t,body,flash,grid.shock)
	grid_optics.sample(t)
	hud.sample(t,lighting.alarm,lighting.alarm_phase)
	_event(4.,"authority_gesture");_event(5.55,"command_sent");_event(8.35,"bank1_off")
	_event(8.87,"bank2_off");_event(9.40,"bank3_off");_event(10.02,"bank4_off")
	_event(10.42,"blackout");_event(11.22,"alarm_begin")
	if _event(11.22,"emergency_supply"):audio.alarm.play()
	if _event(15.2,"reverse_energy"):audio.power.play()
	_event(21.,"three_refractions")
	if _event(26.70,"sweep_charge"):audio.sweep.play()
	_event(33.25,"four_giant_dispatch")
	_event(39.50,"persistent_emergency")

