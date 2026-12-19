## V7 隔离审片：原生待机先完整保留，死亡表演由独立世界节点接管。
extends Node
const StageEnv=preload("stage/environment.gd")
const Rig=preload("rig/player.gd")
const Idle=preload("rig/idle_handoff.gd")
const Energy=preload("vfx/energy.gd")
const Field=preload("vfx/disaster_field.gd")
const Ash=preload("vfx/source_ash.gd")
const Fragments=preload("fragments/player.gd")
const OpticsLayer=preload("stage/compositor.gd")
const Score=preload("score.gd")
const Focus=preload("res://scripts/character/zombie_boss/shared/furnace_death_focus.gd")
var environment=StageEnv.new()
var context:Dictionary={}
var body:Node2D
var handoff:Node2D
var energy:Node2D
var field:Node2D
var ash:Node2D
var fragments:Node2D
var optics:Node2D
var sound:AudioStreamPlayer
var continuing:bool=false
var time:float=-Score.LEAD
var warmup:float=.60
var frame:int=0
var started:bool=false
var finishing:bool=false
var capture_dir:String
var bgm_db:float
var focus:Focus=Focus.new()
func _ready()->void:
	get_tree().current_scene=null;process_mode=Node.PROCESS_MODE_ALWAYS;set_process(false)
	continuing=OS.get_environment("JOE_VARIANT")=="continue"
	capture_dir=OS.get_environment("JOE_CAPTURE_FRAMES")
	context=await environment.bind(self,continuing)
	if context.is_empty():push_error("Joe V7 stage failed");get_tree().quit(2);return
	var owner:Node2D=context.fx_owner
	body=Rig.new();body.render_shader=load(get_script().resource_path.get_base_dir()+"/rig/body_scene.gdshader")
	owner.add_child(body);body.global_position=context.origin;body.bind(false)
	handoff=Idle.new();owner.add_child(handoff);handoff.global_position=context.origin;handoff.z_index=11
	handoff.bind(body,context.native_body)
	energy=Energy.new();owner.add_child(energy)
	energy.get_node("EnergyBack").z_index=-20;energy.get_node("EnergyFront").z_index=40
	fragments=Fragments.new();owner.add_child(fragments);fragments.global_position=context.origin;fragments.z_index=16;fragments.bind()
	var shell_material:=ShaderMaterial.new()
	shell_material.shader=load(get_script().resource_path.get_base_dir()+"/fragments/surface.gdshader")
	for holder:Node in fragments.get_children():
		for face:Node in holder.get_children():
			if face is Sprite2D:face.material=shell_material
	field=Field.new();owner.add_child(field);field.z_index=48;field.bind(not continuing,context.game,fragments)
	ash=Ash.new();owner.add_child(ash);ash.z_index=18;ash.bind(body)
	var surfaces:Array[ShaderMaterial]=body.materials.duplicate()
	surfaces.append(shell_material);surfaces.append(handoff.surface);assert(environment.configure_body(surfaces))
	optics=OpticsLayer.new();owner.add_child(optics);optics.bind(75)
	sound=AudioStreamPlayer.new();add_child(sound);sound.bus=&"SFX";sound.volume_db=-.5
	var variant:String="continue" if continuing else "final"
	sound.stream=AudioStreamOggVorbis.load_from_buffer(FileAccess.get_file_as_bytes(get_script().resource_path.get_base_dir()+"/audio/joe_death_"+variant+".ogg"))
	assert(sound.stream!=null)
	bgm_db=SoundManager.bgm_play.volume_db
	_sample(-Score.LEAD);set_process(true)
	print("JOE_V7_READY variant=",variant," origin=",context.origin)
func _process(delta:float)->void:
	if finishing:return
	if warmup>0.:
		warmup-=delta;_sample(-Score.LEAD);return
	if frame==0:print("JOE_V7_CAPTURE_BEGIN movie_frame=",Engine.get_frames_drawn())
	time=float(frame)/30.-Score.LEAD
	if time>=Score.duration(not continuing):_finish();return
	if time>=0. and not started:
		started=true;environment.begin_death();sound.play()
		if continuing and is_instance_valid(context.john):focus.bind(context.john,context.joe,context.john.get("presentation"))
		print("JOE_V7_DEATH movie_frame=",Engine.get_frames_drawn()," native_idle=true")
	_sample(time)
	if not capture_dir.is_empty():_capture.call_deferred(frame)
	frame+=1
func _sample(at:float)->void:
	var main_at:float=Score.main_time(not continuing)
	if at<0.:
		handoff.sample(at)
		environment.sample(at,main_at,continuing)
		optics.sample(at,main_at,context.native_body.anchors.chest,.08,continuing)
		return
	body.sample(at,not continuing)
	handoff.sample(at)
	# 保留旧V6压力体，同时增加真实空间场和源灰；各节点共享实际爆点。
	energy.present(at,main_at,body.state,1.20 if not continuing else 1.05)
	fragments.sample(at,main_at,body.state)
	field.sample(at,body.state,fragments)
	ash.sample(at)
	if continuing:
		if at<10.65:focus.advance(1./30.)
		else:focus.cleanup()
	environment.publish_lights(field.light_out,float(body.state.damage),Color(.56,.81,1.))
	environment.sample(at,main_at,continuing)
	optics.sample(at,main_at,body.anchors.chest,float(body.state.energy),continuing)
	# 只在过载临界让音乐退场，重击后由余响占据声场。
	var duck:float=5.*smoothstep(0.,.6,at)+10.*smoothstep(3.1,6.25,at)+17.*smoothstep(6.38,6.57,at)
	if continuing:duck*=1.-smoothstep(main_at+.75,11.30,at)
	else:duck=lerpf(duck,21.,smoothstep(main_at+.3,main_at+2.1,at))
	SoundManager.bgm_play.volume_db=bgm_db-duck
	if frame==roundi((Score.LEAD+main_at)*30.):print("JOE_V7_MAIN frame=",frame," lights=",field.light_out.size()," core=",body.anchors.chest)
func _capture(index:int)->void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(capture_dir.path_join("frame_%04d.png"%index))
func _finish()->void:
	finishing=true;set_process(false)
	await RenderingServer.frame_post_draw
	print("JOE_V7_END frames=",frame," lights=",field.light_out.size()," ash=",ash.seeds.size())
	get_tree().paused=true;SoundManager.bgm_play.volume_db=bgm_db
	focus.cleanup();environment.restore();get_tree().quit()
func _exit_tree()->void:
	if environment!=null:environment.restore()
