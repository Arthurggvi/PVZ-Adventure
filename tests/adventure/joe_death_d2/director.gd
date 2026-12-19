## D2 director consumes one clock, one native body, and the actual battle-owned authority.
## Isolated preview only: never writes HP, invokes death signals or calls trophy.
extends Node
const Score=preload("score.gd")
const World=preload("stage/world.gd")
const Native=preload("body/native_driver.gd")
const Debris=preload("body/debris.gd")
const Spatial=preload("spatial/renderer.gd")
const Routes=preload("field/routes.gd")
const Composite=preload("field/compositor.gd")
const Warning=preload("stage/warning.gd")
const Mix=preload("audio/mix_lease.gd")
var world:World=World.new()
var rig:Native=Native.new()
var mix:Mix=Mix.new()
var debris:Debris
var spatial:Spatial
var routes:Array[Routes]=[]
var optical:Composite
var warning:Warning
var sound:AudioStreamPlayer
var final:bool=true
var frame:int=0
var warmup:float=.40
var t:float=-Score.LEAD
var last:float=-Score.LEAD
var started:bool=false
var finishing:bool=false
var frozen_origin:Vector2
var captured:bool=false
var core:Vector2
var main_at:float
var all_lights:Array[Vector4]=[]
var last_stage:int=-1
func _ready()->void:
	get_tree().current_scene=null;process_mode=Node.PROCESS_MODE_ALWAYS;set_process(false)
	final=not OS.get_cmdline_user_args().has("--local")
	main_at=Score.main(final)
	if not await world.bind(self,final):
		push_error("D2 stage bind failed");get_tree().quit(2);return
	rig.bind(world.body,final)
	debris=Debris.new();world.owner.add_child(debris);debris.bind(rig,main_at,world.near)
	spatial=Spatial.new();world.owner.add_child(spatial);spatial.bind(world.board,world.game,rig.foot)
	debris.network.view_projection=spatial.render_arc
	for pass_index:int in range(2):
		var back:bool=pass_index==0
		var root:Node2D=world.far if back else world.near
		var route:=Routes.new();root.add_child(route);route.bind(world.game,world.points,back);route.network.view_projection=spatial.render_arc;routes.append(route)
		route.z_index=5
	optical=Composite.new();world.owner.add_child(optical);optical.bind(spatial)
	warning=Warning.new();world.owner.add_child(warning);warning.bind()
	mix.bind(world.furnace)
	sound=AudioStreamPlayer.new();add_child(sound);sound.bus=&"SFX";sound.volume_db=0.
	var name:String="final.ogg" if final else "local.ogg"
	sound.stream=AudioStreamOggVorbis.load_from_buffer(FileAccess.get_file_as_bytes(get_script().resource_path.get_base_dir()+"/audio/"+name))
	assert(sound.stream!=null)
	core=world.body.anchors.chest;frozen_origin=core
	_sample_lead(t)
	print("D2_PREVIEW_READY final=",final," main=",main_at," duration=",Score.end(final)," lead=",Score.LEAD)
	set_process(true)
func _sample_lead(at:float)->void:
	world.lead(at)
	var q:Dictionary=Score.state(at,final)
	core=world.body.anchors.chest
	spatial.sample(q,core,core,world.lens());optical.sample(q);warning.sample(q)
func _process(delta:float)->void:
	if finishing:return
	if warmup>0.:
		warmup-=delta;_sample_lead(-Score.LEAD);return
	if frame==0:
		world.start_recording()
		print("D2_CAPTURE_BEGIN movie_frame=",Engine.get_frames_drawn())
	t=float(frame)/30.-Score.LEAD
	if t>=Score.end(final):_finish();return
	if t<0.:
		_sample_lead(t)
	else:
		if not started:
			started=true;world.lead(0.);world.begin();rig.begin();rig.sample(0.);debris.prepare_ash()
			sound.play();print("D2_DEATH_BEGIN movie_frame=",Engine.get_frames_drawn()," native_actor=",world.body.get_instance_id())
		_sample(t)
	last=t;frame+=1
func crossed(at:float)->bool:return last<at and t>=at
func _sample(at:float)->void:
	var q:Dictionary=Score.state(at,final)
	rig.sample(at);core=rig.anchors.chest
	if crossed(main_at-.88):
		debris.release(1,.53 if final else .43)
	if crossed(main_at-.38):
		debris.release(2,.61 if final else .44)
	if crossed(main_at):
		captured=true;frozen_origin=core
		debris.release(3,1.22 if final else .85)
		print("D2_MAIN_BURST frame=",frame," origin=",core)
	if crossed(main_at+.10):debris.release(-1,1.07 if final else .77)
	debris.sample(at,1./30.)
	var origin:Vector2=frozen_origin if captured else core
	for r:Routes in routes:r.sample(q,rig.anchors,origin)
	all_lights.clear();all_lights.append_array(routes[1].candidates)
	all_lights.append_array(routes[0].candidates)
	all_lights.append_array(debris.lights())
	all_lights.sort_custom(func(a:Vector4,b:Vector4)->bool:return a.w>b.w)
	if all_lights.size()>4:all_lights.resize(4)
	var data:Dictionary=world.environment(q,core,all_lights)
	rig.lighting(all_lights,data,world.disk)
	spatial.sample(q,core,origin,world.lens());optical.sample(q);warning.sample(q);mix.sample(q)
	if last_stage!=int(q.stage):
		last_stage=int(q.stage)
		print("D3_CUE stage=",last_stage," t=",at," load=",q.load," column=",q.column," reach=",q.reach)
	if crossed(float(q.launch)):print("D3_COLUMN_LAUNCH source=",core," at=",at)
	if crossed(float(q.main)-.62):print("D3_CUE containment_hush")
	if crossed(main_at+2.6):print("D2_CUE cascade_end remaining_parts=",debris.parts.size())
func _finish()->void:
	finishing=true;set_process(false)
	await RenderingServer.frame_post_draw
	print("D2_END final=",final," frames=",frame," plates=",debris.released.size()," ash=",debris.ash_index,
		" body_destroyed=",rig.destroyed," no_capture=true")
	get_tree().paused=true
	mix.cleanup();spatial.cleanup();world.restore();get_tree().quit()
func _exit_tree()->void:
	mix.cleanup()
	if is_instance_valid(spatial):spatial.cleanup()
	world.restore()
