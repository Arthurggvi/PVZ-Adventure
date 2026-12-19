## 只运行独立审片，不改 Boss 死亡、阶段切换、结算或存档逻辑。
extends Node

const Stage=preload("res://tests/adventure/joe_acceptance_stage.gd")
const Rig=preload("res://tests/adventure/joe_death_rebuild/body_rig.gd")
const Effects=preload("res://tests/adventure/joe_death_rebuild/effects.gd")
const Post=preload("res://tests/adventure/joe_death_rebuild/optics.gdshader")
const Lighting=preload("res://scripts/character/zombie_boss/joe/phase_two/lighting.gd")
const CameraRig=preload("res://scripts/character/zombie_boss/joe/phase_two/camera.gd")
const Focus=preload("res://scripts/character/zombie_boss/shared/furnace_death_focus.gd")
const Grid=preload("res://tests/adventure/joe_death_rebuild/rupture_grid.gd")
const Debris=preload("res://tests/adventure/joe_death_rebuild/debris.gd")
const Storm=preload("res://scripts/character/zombie_boss/joe/phase_two/storm_field.gd")
const Impact=preload("res://scripts/character/zombie_boss/joe/phase_two/storm_impact.gd")
const StormOptics=preload("res://scripts/character/zombie_boss/joe/phase_two/storm_optics.gd")

var game:MainGameManager
var joe:ZB000Base
var john:ZB000Base
var rig:Rig
var fx:Effects
var furnace:Node
var lighting:Lighting=Lighting.new()
var camera:CameraRig=CameraRig.new()
var focus:Focus=Focus.new()
var grid:Grid
var debris:Debris
var rear:Storm
var front:Storm
var impact:Impact
var optics:StormOptics
var post:ShaderMaterial
var sound:AudioStreamPlayer
var alarm:AudioStreamPlayer
var p2:bool=false
var active:bool=false
var t:float=-1.10
var previous:float=-1.10
var owner_id:int
var bgm_db:float
var frozen:Dictionary={}
var began:bool=false

func _ready()->void:
	get_tree().current_scene=null
	process_mode=Node.PROCESS_MODE_ALWAYS
	p2=OS.get_cmdline_user_args().has("--phase2")
	_run.call_deferred()

func _run()->void:
	game=await Stage.open(self,false,true,false)
	assert(is_instance_valid(game))
	owner_id=get_instance_id()
	furnace=game.get_node("FurnaceDirector")
	var manager:ZombieManager=game.zombie_manager
	if not p2:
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
	var presentation:Node2D=joe.get("presentation")
	presentation.stop();presentation.set_process(false)
	var body:Node2D=presentation.get("_body")
	var board:Sprite2D=game.get_node("CanvasLayerBG/BoardArt")
	var disk:Texture2D=furnace.call("john_disk_texture")
	rig=Rig.new();game.add_child(rig);rig.bind(body,board,disk,p2)
	presentation.hide()
	fx=Effects.new();game.add_child(fx);fx.bind(rig,p2)
	camera.bind(game)
	# 只有二阶段最后一名 Boss 才进入独立的终局镜头。
	if p2:
		lighting.bind(game,body);lighting.sample(41.)
		for name:String in ["CanvasLayerCardSlot","CanvasLayerCardSlotFront","CanvasLayerUI"]:
			var hud:CanvasLayer=game.get_node_or_null(name) as CanvasLayer
			if hud!=null:hud.hide()
		_setup_discharge(board)
		alarm=AudioStreamPlayer.new();alarm.bus=&"SFX";alarm.volume_db=-13.
		add_child(alarm);alarm.stream=load("res://scripts/character/zombie_boss/joe/phase_two/alarm.res")
		alarm.play()
	else:
		focus.bind(john,joe,john.get("presentation"))
	var layer:=CanvasLayer.new();layer.layer=9;game.add_child(layer)
	var back:=BackBufferCopy.new();back.copy_mode=BackBufferCopy.COPY_MODE_VIEWPORT;layer.add_child(back)
	var rect:=ColorRect.new();rect.size=game.get_viewport().get_visible_rect().size
	rect.mouse_filter=Control.MOUSE_FILTER_IGNORE;layer.add_child(rect)
	post=ShaderMaterial.new();post.shader=Post;rect.material=post
	# 从独立的PCM文件读入新设计的事件音轨，避免用旧技能长音频冒充死亡。
	var pcm:=AudioStreamWAV.new();pcm.format=AudioStreamWAV.FORMAT_16_BITS
	pcm.mix_rate=48000;pcm.stereo=true
	pcm.data=FileAccess.get_file_as_bytes("res://tests/adventure/joe_death_rebuild/phase2.pcm" if p2 else "res://tests/adventure/joe_death_rebuild/phase1.pcm")
	assert(pcm.data.size()>0)
	sound=AudioStreamPlayer.new();sound.bus=&"SFX";sound.volume_db=-1.5
	add_child(sound);sound.stream=pcm
	bgm_db=SoundManager.bgm_play.volume_db
	print("JOE_REBUILD_BEGIN phase=",2 if p2 else 1," frame=",Engine.get_frames_drawn()," foot=",rig.feet)
	active=true
	while active:await get_tree().process_frame
	camera.bounds.report()
	print("JOE_REBUILD_END phase=",2 if p2 else 1," frame=",Engine.get_frames_drawn()," elapsed=",t," alpha=",rig.alpha)
	get_tree().quit()

func _setup_discharge(board:Sprite2D)->void:
	grid=Grid.new();game.add_child(grid);grid.bind(game)
	debris=Debris.new();game.add_child(debris);debris.z_index=3962
	rear=Storm.new();game.add_child(rear);rear.z_index=3945;rear.bind(grid,board,true)
	front=Storm.new();game.add_child(front);front.z_index=3957;front.bind(grid,board,false)
	impact=Impact.new();game.add_child(impact);impact.z_index=3958;impact.bind(grid)
	optics=StormOptics.new();game.add_child(optics);optics.bind(grid)
	print("JOE_REBUILD_DISCHARGE real_relay_contacts=",grid._records.size())

func _cross(at:float)->bool:
	return previous<at and t>=at

func _freeze_actors()->void:
	for z:Zombie000Base in game.zombie_manager.all_zombies_1d:
		if not is_instance_valid(z) or z.is_death:continue
		var key:int=z.get_instance_id()
		if not frozen.has(key):
			frozen[key]=true
			if is_instance_valid(z.move_component):z.move_component.set_move_rate_source(owner_id,0.)

func _process(delta:float)->void:
	if not is_instance_valid(game):return
	_freeze_actors()
	if not active:return
	previous=t;t+=delta
	if t>= (10.8 if p2 else 7.7):
		active=false;return
	var tm:float=maxf(0.,t)
	rig.sample(tm);fx.sample(tm)
	var core:Vector2=rig.anchors.chest
	var lights:Array[Vector4]=fx.sources.duplicate()
	var em:Dictionary={}
	if t>=0. and not began:
		began=true;sound.play();print("JOE_REBUILD_DEATH_CUE frame=",Engine.get_frames_drawn())
	if not p2:
		if t>=0. and rig.alpha>.012:focus.advance(delta)
		elif t>=0.:focus.cleanup()
	else:
		var vt:float=26.85+(tm-5.46)*2.6
		grid.sample(vt);rear.sample(vt);front.sample(vt);impact.sample(vt);optics.sample(vt)
		lights.append_array(grid.lights())
		lighting.sample(41.+tm,maxf(fx.flash,grid.flash),grid.fronts)
		var cutoff:float=smoothstep(5.38,6.48,tm)
		var banks:=Vector4(.19,.19,.19,.19)
		var rows:Vector4=lighting.row_power
		var lamps:Array[Vector4]=lighting.lamps.duplicate()
		for i:int in range(4):
			var dead:float=smoothstep(5.48+Grid.DELAY[i]/2.6,6.05+Grid.DELAY[i]/2.6,tm)
			rows[i]=lerpf(maxf(.14,rows[i]*.65),0.,dead)
			banks[i]=lerpf(.17,.27,dead)
		for i:int in range(lamps.size()):
			lamps[i].z=rows[floori(float(i)/2.)]*1.6
		# 供电系统熄灭后仍保留吸积盘自身热光，非纯黑背景。
		em={"em_active":1.,"em_clock":41.+tm,"em_banks":banks,"em_rows":rows,"em_alarm":1.-cutoff,
			"em_disk_power":lerpf(.52+.20*lighting.disk_power,.46,cutoff),"em_instability":lighting.unstable*(1.-cutoff),"em_lamps":lamps}
		for mat:ShaderMaterial in lighting.materials:
			if not is_instance_valid(mat):continue
			for key:String in em:mat.set_shader_parameter(key,em[key])
		if is_instance_valid(alarm):
			alarm.volume_db=-13.-25.*smoothstep(4.78,5.13,tm)
			if tm>5.20:alarm.stop()
	lights.sort_custom(func(a:Vector4,b:Vector4)->bool:return a.w>b.w)
	if lights.size()>4:lights.resize(4)
	rig.light(lights,em)
	var flash:float=fx.flash if not p2 else maxf(fx.flash,grid.flash*.30)
	furnace.call("set_skill_lights",owner_id,lights,minf(.75,flash*.7),Color(.38,.68,1.))
	_camera(tm,core)
	var vp:Vector2=game.get_viewport().get_visible_rect().size
	post.set_shader_parameter("subject",(game.get_viewport().get_canvas_transform()*core)/vp)
	var prep:float=smoothstep(1.55,4.65,tm)*(1.-smoothstep(4.94,5.24,tm)) if p2 else 0.
	post.set_shader_parameter("breath",prep)
	post.set_shader_parameter("strike",exp(-maxf(0.,tm-5.28)*6.)*float(tm>=5.28) if p2 else 0.)
	post.set_shader_parameter("shock",clampf((tm-5.28)*1.7,0.,1.))
	post.set_shader_parameter("end_grade",smoothstep(5.5,7.4,tm) if p2 else 0.)
	if p2:
		SoundManager.bgm_play.volume_db=bgm_db-5.-11.*smoothstep(1.5,4.98,tm)-12.*smoothstep(4.94,5.2,tm)
		if _cross(5.28):
			debris.release(rig.anchors);print("JOE_REBUILD_BREAKDOWN frame=",Engine.get_frames_drawn())
		debris.sample(tm-5.28)
		if _cross(6.16):print("JOE_REBUILD_CONTACT frame=",Engine.get_frames_drawn())
	else:
		SoundManager.bgm_play.volume_db=bgm_db-4.*smoothstep(.0,.35,tm)+4.*smoothstep(6.8,7.5,tm)
	if _cross(rig.capture_time):print("JOE_REBUILD_CAPTURE frame=",Engine.get_frames_drawn())

func _camera(tm:float,core:Vector2)->void:
	var close:float=0.;var kick:float=0.;var target:Vector2=camera.centre
	if p2:
		close=smoothstep(.08,1.25,tm)*(.62+.38*smoothstep(1.9,4.55,tm))*(1.-smoothstep(5.31,5.76,tm))
		var final_close:float=.55*smoothstep(6.65,7.22,tm)*(1.-smoothstep(9.55,10.4,tm))
		close=maxf(close,final_close)
		target=camera.centre.lerp(core+Vector2(-12.,47.),close)
		kick=exp(-maxf(0.,tm-5.28)*8.)*float(tm>=5.28)
		# 主击穿只给一次定向镜头反冲，之后不再持续抖动。
		camera.cam.global_position=target+Vector2(-13.,5.)*kick
		camera.cam.zoom=camera.zoom*(1.+.99*close+.045*kick)
		camera.cam.rotation=-.014*close+.008*kick
	else:
		close=smoothstep(.10,.85,tm)*(1.-smoothstep(5.62,6.65,tm))
		target=camera.centre.lerp(core+Vector2(-40.,42.),close*.91)
		camera.cam.global_position=target
		camera.cam.zoom=camera.zoom*(1.+.55*close)
		camera.cam.rotation=0.
	camera.cam.force_update_scroll();camera.bounds.enforce(tm)
