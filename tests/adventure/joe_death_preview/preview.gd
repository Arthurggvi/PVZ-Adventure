## 只读正式关卡与资源的隔离预览入口。两条演出不触发死亡结算。
extends Node
const Stage=preload("res://tests/adventure/joe_acceptance_stage.gd")
const Pose=preload("res://tests/adventure/joe_death_preview/pose.gd")
const FX=preload("res://tests/adventure/joe_death_preview/fx.gd")
const Light=preload("res://scripts/character/zombie_boss/joe/phase_two/lighting.gd")
const Camera=preload("res://scripts/character/zombie_boss/joe/phase_two/camera.gd")
const Focus=preload("res://scripts/character/zombie_boss/shared/furnace_death_focus.gd")
const Post=preload("res://tests/adventure/joe_death_preview/optics.gdshader")
var game:MainGameManager
var joe:ZB000Base
var john:ZB000Base
var body:Node2D
var p:Node2D
var furnace:Node
var pose:Pose=Pose.new()
var fx:FX
var lighting:Light=Light.new()
var camera:Camera=Camera.new()
var screen:ShaderMaterial
var world:Node2D
var disk:Texture2D
var phase2:bool=false
var t:float=-1.4
var last:float=-2.
var active:bool=false
var events:Dictionary={}
var native_audio:Dictionary={}
var id:int
var frozen:Dictionary={}
var survivor_focus:Focus=Focus.new()
var bgm_original:float=0.
func _ready()->void:
	get_tree().current_scene=null;process_mode=Node.PROCESS_MODE_ALWAYS
	phase2=OS.get_cmdline_user_args().has("--phase2")
	_run.call_deferred()
func _run()->void:
	game=await Stage.open(self,false,true,false)
	assert(is_instance_valid(game))
	furnace=game.get_node("FurnaceDirector")
	var manager:ZombieManager=game.zombie_manager
	if not phase2:
		john=manager.try_create_boss_from_card(CharacterRegistry.ZombieBossType.ZB008John)
		john.place_boss_at_spawn(manager,john.get_default_boss_spawn_position(manager,1))
		john.get_node("FurnaceBossRuntime").call("suspend_for_phase")
	joe=manager.try_create_boss_from_card(CharacterRegistry.ZombieBossType.ZB009Joe)
	assert(is_instance_valid(joe))
	joe.place_boss_at_spawn(manager,joe.get_default_boss_spawn_position(manager,2))
	joe.get_node("FurnaceBossRuntime").call("suspend_for_phase")
	var support:Node=manager.get_node_or_null("FurnaceBossReinforcements")
	if support!=null:support.set_process(false)
	await get_tree().create_timer(.8).timeout
	p=joe.get("presentation");p.stop();p.set_process(false)
	body=p.get("_body");pose.bind(body,phase2)
	disk=furnace.call("john_disk_texture")
	id=get_instance_id()
	var layer:=CanvasLayer.new();layer.layer=8;layer.follow_viewport_enabled=true;game.add_child(layer)
	world=Node2D.new();layer.add_child(world)
	fx=FX.new();world.add_child(fx);fx.bind(game,phase2)
	var optics:=CanvasLayer.new();optics.layer=9;game.add_child(optics)
	var back:=BackBufferCopy.new();back.copy_mode=BackBufferCopy.COPY_MODE_VIEWPORT;optics.add_child(back)
	var rect:=ColorRect.new();rect.size=game.get_viewport().get_visible_rect().size;rect.mouse_filter=Control.MOUSE_FILTER_IGNORE;optics.add_child(rect)
	screen=ShaderMaterial.new();screen.shader=Post;rect.material=screen
	if phase2:
		lighting.bind(game,body);lighting.sample(41.)
		camera.bind(game)
		# 模拟已接管的场景初态，不调用正式二阶段进入及战斗状态机。
		for name:String in ["CanvasLayerCardSlot","CanvasLayerCardSlotFront","CanvasLayerUI"]:
			var hud:CanvasLayer=game.get_node_or_null(name) as CanvasLayer
			if hud!=null:hud.hide()
		_sound("alarm","res://scripts/character/zombie_boss/joe/phase_two/alarm.res",-7.)
		native_audio.alarm.play()
	_sound("power","res://scripts/character/zombie_boss/joe/phase_two/power.res",-10.)
	_sound("arc","res://assets/adventure/zombies/joe/voltage.ogg",-7.)
	_sound("impact","res://scripts/character/zombie_boss/joe/phase_two/sweep.res",-4.)
	_sound("release","res://assets/adventure/zombies/joe/boundary.ogg",-11.)
	print("JOE_DEATH_PREVIEW_BEGIN phase=",2 if phase2 else 1," frame=",Engine.get_frames_drawn()," foot=",body.global_position)
	bgm_original=SoundManager.bgm_play.volume_db
	if not phase2:survivor_focus.bind(john,joe,john.get("presentation"))
	active=true
	while active:await get_tree().process_frame
	print("JOE_DEATH_PREVIEW_END phase=",2 if phase2 else 1," frame=",Engine.get_frames_drawn()," elapsed=",t," events=",events)
	get_tree().quit()
func _sound(key:String,path:String,db:float)->void:
	var player:=AudioStreamPlayer.new();player.bus=&"SFX";player.stream=load(path);player.volume_db=db;add_child(player);native_audio[key]=player
func _cross(at:float,name:String)->bool:
	if last<at and t>=at:
		events[name]=t;print("JOE_DEATH_PREVIEW_CUE ",name," t=",t," frame=",Engine.get_frames_drawn());return true
	return false
func _process(delta:float)->void:
	if not is_instance_valid(game):return
	for z:Zombie000Base in game.zombie_manager.all_zombies_1d:
		if not is_instance_valid(z) or z.is_death:continue
		var key:int=z.get_instance_id()
		if not frozen.has(key):
			frozen[key]=true
			if is_instance_valid(z.move_component):z.move_component.set_move_rate_source(id,0.)
	if not active:return
	last=t;t+=delta
	if t>= (13.6 if phase2 else 10.2):
		active=false;return
	pose.sample(maxf(0.,t))
	if not phase2:
		if t<9.45:survivor_focus.advance(delta)
		else:survivor_focus.cleanup()
	if t<0.:return
	fx.sample(t,body.anchors)
	furnace.call("set_skill_lights",id,fx.lights,minf(.95,fx.flashes*.84),Color(.36,.68,1.))
	body.set_lighting(fx.lights,disk)
	var death:float=7.12 if phase2 else 4.63
	if phase2:SoundManager.bgm_play.volume_db=bgm_original-12.*smoothstep(6.40,6.95,t)*(1.-smoothstep(7.12,7.7,t))-9.*smoothstep(7.9,9.1,t)
	var core:Vector2=body.anchors.chest
	var peak:float=fx.flashes
	screen.set_shader_parameter("subject",(game.get_viewport().get_canvas_transform()*core)/game.get_viewport().get_visible_rect().size)
	screen.set_shader_parameter("clock",t)
	screen.set_shader_parameter("flash",peak)
	screen.set_shader_parameter("gather",smoothstep(5.2,6.9,t)*(1.-smoothstep(6.95,7.12,t)) if phase2 else 0.)
	screen.set_shader_parameter("shock",exp(-pow((t-death-.08)/.28,2.)) if phase2 else 0.)
	screen.set_shader_parameter("local_only",0. if phase2 else 1.)
	if phase2:
		lighting.sample(41.+t,peak)
		var rows:=Vector4.ONE
		for row:int in range(4):rows[row]=1.-smoothstep(7.72+float(row)*.18,8.05+float(row)*.18,t)
		for mat:ShaderMaterial in lighting.materials:
			mat.set_shader_parameter("em_rows",lighting.row_power*rows)
			mat.set_shader_parameter("em_alarm",lighting.alarm*(1.-smoothstep(7.65,8.6,t)))
			mat.set_shader_parameter("em_instability",lighting.unstable*(1.-smoothstep(7.8,8.9,t)))
			mat.set_shader_parameter("em_disk_power",maxf(.30,lighting.disk_power*(1.-smoothstep(7.8,8.9,t))))
			var lamps:Array[Vector4]=lighting.lamps.duplicate()
			for i:int in range(lamps.size()):lamps[i].z*=rows[floori(float(i)/2.)]
			mat.set_shader_parameter("em_lamps",lamps)
		# 镜头前移审视失序，击穿前快速撤回，峰值不裁剪全场。
		var focus:float=smoothstep(.15,3.0,t)*(1.-smoothstep(6.20,7.1,t))
		var kick:float=exp(-pow((t-7.19)/.27,2.))
		camera.cam.zoom=camera.zoom*(1.+.50*focus+.035*kick)
		camera.cam.global_position=camera.centre.lerp(core+Vector2(-15.,30.),focus*.84)+Vector2(sin(t*57.)*10.,cos(t*69.)*7.)*kick
		camera.cam.rotation=-.022*focus+.018*kick*sin(t*24.)
		camera.cam.force_update_scroll();camera.bounds.enforce(t)
		if _cross(2.6,"reverse_supply"):native_audio.power.play()
		if _cross(6.78,"critical_silence"):
			native_audio.alarm.volume_db=-27.;native_audio.power.volume_db=-22.
		if _cross(7.12,"catastrophic_breakdown"):native_audio.impact.play()
		if _cross(7.48,"prosthetic_separation"):pose.detach(world,t)
		if _cross(8.32,"emergency_cutoff"):native_audio.alarm.stop();native_audio.power.stop()
		pose.update_parts(t)
	else:
		if _cross(.14,"actuator_stall"):native_audio.arc.play()
		if _cross(2.65,"failed_command"):native_audio.arc.play(.18)
		if _cross(4.63,"life_support_failure"):native_audio.release.play()
		if _cross(5.6,"power_off"):native_audio.arc.stop();native_audio.release.stop()
	if _cross(8.85 if phase2 else 6.18,"gravity_capture"):
		native_audio.release.volume_db=-15.;native_audio.release.play()
	if t> (12.8 if phase2 else 9.5):furnace.call("clear_skill_lights",id)
