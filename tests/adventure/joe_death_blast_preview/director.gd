## 仅在真实熔炉关卡的隔离审片中驱动爆炸死亡，不接管正式结算。
extends Node
const ROOT="res://tests/adventure/joe_death_blast_preview/"
const Stage=preload("res://tests/adventure/joe_acceptance_stage.gd")
const Score=preload(ROOT+"score.gd")
const Rig=preload(ROOT+"rig.gd")
const FX=preload(ROOT+"blast_fx.gd")
const Fragments=preload(ROOT+"fragments.gd")
const Optics=preload(ROOT+"optics.gdshader")
const Light=preload("res://scripts/character/zombie_boss/joe/phase_two/lighting.gd")
const CameraRig=preload("res://scripts/character/zombie_boss/joe/phase_two/camera.gd")
const Focus=preload("res://scripts/character/zombie_boss/shared/furnace_death_focus.gd")
var game:MainGameManager
var furnace:Node
var joe:ZB000Base
var john:ZB000Base
var rig:Rig=Rig.new()
var fx:FX
var fragments:Fragments
var camera:CameraRig=CameraRig.new()
var lighting:Light=Light.new()
var focus:Focus=Focus.new()
var screen:ShaderMaterial
var player:AudioStreamPlayer
var alarm:AudioStreamPlayer
var p2:bool
var main_at:float
var t:float=-.85
var last:float=-.86
var active:bool=false
var began:bool=false
var cues:Array[Dictionary]
var next_cue:int=0
var snapshot:Dictionary={}
var bgm:float
var frozen:Dictionary={}
func _ready()->void:
	get_tree().current_scene=null
	process_mode=Node.PROCESS_MODE_ALWAYS
	p2=OS.get_cmdline_user_args().has("--phase2")
	main_at=Score.main_time(p2);cues=Score.events(p2)
	_run.call_deferred()
func _run()->void:
	game=await Stage.open(self,false,true,false)
	assert(is_instance_valid(game))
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
	var p:Node2D=joe.get("presentation")
	p.stop();p.set_process(false)
	var body:Node2D=p.get("_body")
	var board:Sprite2D=game.get_node("CanvasLayerBG/BoardArt")
	var disk:Texture2D=furnace.call("john_disk_texture")
	if p2:
		lighting.bind(game,body);lighting.sample(41.)
		for name:String in ["CanvasLayerCardSlot","CanvasLayerCardSlotFront","CanvasLayerUI"]:
			var hud:CanvasLayer=game.get_node_or_null(name) as CanvasLayer
			if hud!=null:hud.hide()
		alarm=AudioStreamPlayer.new();alarm.bus=&"SFX";alarm.volume_db=-13.
		add_child(alarm);alarm.stream=load("res://scripts/character/zombie_boss/joe/phase_two/alarm.res");alarm.play()
	else:
		focus.bind(john,joe,john.get("presentation"))
	rig.bind(body,disk,p2)
	camera.bind(game)
	fx=FX.new();game.add_child(fx);fx.bind(game,p2,rig.foot)
	fragments=Fragments.new();game.add_child(fragments);fragments.bind(rig,game)
	var layer:=CanvasLayer.new();layer.layer=9;game.add_child(layer)
	var back:=BackBufferCopy.new();back.copy_mode=BackBufferCopy.COPY_MODE_VIEWPORT;layer.add_child(back)
	var rect:=ColorRect.new();rect.size=game.get_viewport().get_visible_rect().size
	rect.mouse_filter=Control.MOUSE_FILTER_IGNORE;layer.add_child(rect)
	screen=ShaderMaterial.new();screen.shader=Optics;rect.material=screen
	var pcm:=AudioStreamWAV.new();pcm.format=AudioStreamWAV.FORMAT_16_BITS;pcm.mix_rate=48000;pcm.stereo=true
	pcm.data=FileAccess.get_file_as_bytes(ROOT+("phase2.pcm" if p2 else "phase1.pcm"))
	assert(pcm.data.size()>0)
	player=AudioStreamPlayer.new();player.bus=&"SFX";player.volume_db=-.6;player.stream=pcm;add_child(player)
	bgm=SoundManager.bgm_play.volume_db
	print("JOE_BLAST_BEGIN phase=",2 if p2 else 1," frame=",Engine.get_frames_drawn()," source=",rig.foot)
	active=true
	while active:await get_tree().process_frame
	camera.bounds.report()
	assert(rig.destroyed and next_cue==cues.size())
	print("JOE_BLAST_END phase=",2 if p2 else 1," frame=",Engine.get_frames_drawn(),
		" cues=",next_cue," parts=",fragments.released.size()," destroyed=",rig.destroyed," capture=false")
	get_tree().quit()

func _freeze()->void:
	for z:Zombie000Base in game.zombie_manager.all_zombies_1d:
		if not is_instance_valid(z) or z.is_death:continue
		var key:int=z.get_instance_id()
		if not frozen.has(key):
			frozen[key]=true
			if is_instance_valid(z.move_component):z.move_component.set_move_rate_source(get_instance_id(),0.)

func _event(event:Dictionary,tm:float)->void:
	var kind:String=event.kind
	var anchor:String=event.anchor
	if kind=="main":snapshot=rig.anchors.duplicate()
	var point:Vector2=snapshot.get(anchor,rig.anchors[anchor]) if kind=="secondary" else rig.anchors[anchor]
	fx.emit(event,point)
	var group:int=event.group
	if group>0:
		fragments.release(group,point,event.axis,float(event.amp));rig.release(group,tm)
	elif group==-1:
		fragments.release(-1,point,event.axis,float(event.amp));print("JOE_BLAST_MAIN frame=",Engine.get_frames_drawn()," centre=",point)
func _environment(tm:float)->Dictionary:
	if not p2:return {}
	lighting.sample(41.+tm,fx.flash)
	var cut:float=smoothstep(main_at+.12,main_at+.93,tm)
	var rows:Vector4=lighting.row_power
	var lamps:Array[Vector4]=lighting.lamps.duplicate()
	var banks:=Vector4(.20,.20,.20,.20)
	for i:int in range(4):
		var off:float=smoothstep(main_at+.13+float(i)*.095,main_at+.43+float(i)*.15,tm)
		rows[i]*=1.-off;banks[i]=lerpf(.16,.29,off)
	for i:int in range(lamps.size()):lamps[i].z=rows[floori(float(i)/2.)]*1.65
	var env:Dictionary={"em_active":1.,"em_clock":41.+tm,"em_banks":banks,"em_rows":rows,"em_alarm":1.-cut,
		"em_disk_power":lerpf(.64+.14*lighting.disk_power,.47,cut),"em_instability":lighting.unstable*(1.-cut),"em_lamps":lamps}
	for mat:ShaderMaterial in lighting.materials:
		if is_instance_valid(mat):
			for key:String in env:mat.set_shader_parameter(key,env[key])
	if is_instance_valid(alarm):
		alarm.volume_db=-13.-27.*smoothstep(main_at-.38,main_at-.17,tm)
		if tm>=main_at:alarm.stop()
	return env

func _process(delta:float)->void:
	if not is_instance_valid(game):return
	_freeze()
	if not active:return
	last=t;t+=delta
	if t>Score.duration(p2):active=false;return
	var tm:float=maxf(0.,t)
	if t>=0. and not began:
		began=true;player.play();print("JOE_BLAST_SCORE_START frame=",Engine.get_frames_drawn())
	rig.sample(tm)
	while next_cue<cues.size() and t>=float(cues[next_cue].at):
		_event(cues[next_cue],tm);next_cue+=1
	fx.precharge(tm,rig.anchors,main_at)
	fx.sample(tm);fragments.advance(delta)
	if not p2:
		if t>=0. and not rig.destroyed:focus.advance(delta)
		elif rig.destroyed:focus.cleanup()
	var env:Dictionary=_environment(tm)
	rig.illuminate(fx.lights,env)
	# The owner MUST be a child of the native battle. Otherwise the furnace
	# rejects the lease and the glow never reaches real plants/platforms.
	var tint:=Color(.54,.76,1.) if p2 and tm>=main_at else Color(1.,.52,.16)
	furnace.call("set_skill_lights",fx.get_instance_id(),fx.lights,minf(.88,fx.flash*.70),tint)
	_camera(tm)
	var core:Vector2=fx.main_origin if tm>=main_at else rig.anchors.chest
	var vp:Vector2=game.get_viewport().get_visible_rect().size
	screen.set_shader_parameter("origin_uv",(game.get_viewport().get_canvas_transform()*core)/vp)
	screen.set_shader_parameter("shock_age",tm-main_at if tm>=main_at else -1.)
	screen.set_shader_parameter("strength",1.0 if p2 else .65)
	screen.set_shader_parameter("flash",minf(1.25,fx.flash))
	screen.set_shader_parameter("quiet",smoothstep(main_at-.31,main_at-.17,tm)*(1.-smoothstep(main_at-.05,main_at,tm)))
	screen.set_shader_parameter("blue",p2 and tm>=main_at)
	screen.set_shader_parameter("viewport_aspect",vp.x/vp.y)
	var duck:float=smoothstep(.0,.23,tm)*6.+smoothstep(main_at-.32,main_at-.14,tm)*12.
	if not p2:duck*=1.-smoothstep(main_at+.85,Score.duration(p2)-.25,tm)
	SoundManager.bgm_play.volume_db=bgm-duck

func _camera(tm:float)->void:
	var core:Vector2=rig.anchors.chest
	var close:float=smoothstep(.10,.90,tm)*(1.-smoothstep(main_at-.08,main_at+.25,tm))
	var look:Vector2=core+Vector2(-41.,32.)
	var target:Vector2=camera.centre.lerp(look,close*(.93 if p2 else .78))
	var a:float=tm-main_at
	var recoil:float=exp(-a*11.)*sin(a*32.) if a>=0. else 0.
	var slam:float=exp(-a*12.) if a>=0. else 0.
	camera.cam.global_position=target+Vector2(-25.,10.)*slam*(1. if p2 else .6)+Vector2(7.,-4.)*recoil
	camera.cam.zoom=camera.zoom*(1.+close*(.80 if p2 else .38)+slam*.05)
	camera.cam.rotation=(.014*recoil if p2 else .007*recoil)
	camera.cam.force_update_scroll();camera.bounds.enforce(tm)
