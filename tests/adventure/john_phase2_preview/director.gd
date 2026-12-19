## 独立熔炉电影化预览：不改正式 Boss、伤害、地图或玩家存档。
extends Node
const Stage=preload("res://tests/adventure/joe_acceptance_stage.gd")
const Capture=preload("res://tests/adventure/furnace_capture_audio.gd")
const Actor=preload("res://tests/adventure/john_phase2_preview/actor.gd")
const Fx=preload("res://tests/adventure/john_phase2_preview/world_fx.gd")
const Structure=preload("res://tests/adventure/john_phase2_preview/structure.gd")
const JoeBody=preload("res://scripts/character/zombie_boss/joe/joe_body.gd")
const Post=preload("res://tests/adventure/john_phase2_preview/cinematic_post.gdshader")
const CameraRig=preload("res://tests/adventure/john_phase2_preview/camera_rig.gd")
var camera_rig:CameraRig=CameraRig.new()
const MotionRig=preload("res://tests/adventure/john_phase2_preview/motion_rig.gd")
const Timeline=preload("res://tests/adventure/john_phase2_preview/timeline.gd")
var motion:MotionRig=MotionRig.new()
var timeline:Timeline=Timeline.new()
const NativeGravity=preload("res://tests/adventure/john_phase2_preview/native_gravity.gd")
var native_gravity:NativeGravity=NativeGravity.new()
const NativeStellar=preload("res://tests/adventure/john_phase2_preview/native_stellar.gd")
var native_stellar:NativeStellar=NativeStellar.new()
const NativeIdle=preload("res://scripts/character/zombie_boss/john/idle_fx.gd")
var native_idle:NativeIdle
const Collapse=preload("res://tests/adventure/john_phase2_preview/collapse/collapse_director.gd")
var collapse:Collapse=Collapse.new()
const ROOT="res://assets/adventure/zombies/john/"
const CRUSH=7.0
const EARTH_START=8.5
const FOOT_RAISE=13.8
const FOOT_HOLD=15.1
const FOOT_DIVE=16.45
const IMPACT=16.72
const EARTH_END=22.8
const ATTACK_START=24.8
const INTERVAL=2.45
const RETURN_HOME=35.2
const STAR_ENTRY=36.0
const STAR_CHARGE=37.7
const RELEASE=52.1
const STAR_RECOVER=53.2
const STAR_END=55.9
const PHASE2=56.5
const DURATION=65.5
var game:MainGameManager
var furnace:Node
var capture:Capture
var actor:Actor
var joe:JoeBody
var fx:Fx
var structure:Structure
var limiter:Structure
var cam:MainGameCamera
var post_mat:ShaderMaterial
var home:Vector2
var joe_home:Vector2
var full_center:Vector2
var base_zoom:Vector2
var viewport_size:Vector2
var targets:Array[Vector2]=[]
var hud:Array[CanvasLayer]=[]
var sounds:Array[AudioStreamPlayer]=[]
var sfx_pool:int=0
var t:float=0.
var last:float=-.001
var active:bool=false
var next_echo:float=PHASE2
var first_crush_point:Vector2
var _event_count:int=0
var _last_pos:Vector2
var _camera_limits:Vector4i
var _base_rotation:float=0.
var _base_anchor:int=0
var _base_pos:Vector2
var _base_offset:Vector2
var _base_ignore:bool=true
var board_art_position:Vector2

func _ready()->void:
	get_tree().current_scene=null
	process_mode=Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()
func arg(prefix:String)->String:
	for a:String in OS.get_cmdline_user_args():
		if a.begins_with(prefix):return a.trim_prefix(prefix)
	return ""
func _run()->void:
	get_tree().create_timer(160.,true,false,true).timeout.connect(func():push_error("CINEMATIC_TIMEOUT");get_tree().quit(2))
	game=await Stage.open(self,false,true,false)
	assert(is_instance_valid(game))
	furnace=game.get_node("FurnaceDirector")
	board_art_position=game.get_node("CanvasLayerBG/BoardArt").position
	cam=game.get_node("Camera2D")
	await get_tree().process_frame
	viewport_size=game.get_viewport().get_visible_rect().size
	base_zoom=cam.zoom; full_center=game.get_viewport().get_canvas_transform().affine_inverse()*(viewport_size*.5)
	_base_pos=cam.global_position;_base_offset=cam.offset;_base_anchor=cam.anchor_mode
	_base_rotation=cam.rotation;_base_ignore=cam.ignore_rotation
	_camera_limits=Vector4i(cam.limit_left,cam.limit_top,cam.limit_right,cam.limit_bottom)
	cam.stop_shake();cam.anchor_mode=Camera2D.ANCHOR_MODE_DRAG_CENTER
	cam.ignore_rotation=false;cam.offset=Vector2.ZERO
	cam.limit_left=-100000;cam.limit_top=-100000;cam.limit_right=100000;cam.limit_bottom=100000
	cam.global_position=full_center;cam.force_update_scroll()
	home=game.board.cell_at(Vector2i(1,9)).get_spawn_global_position()
	joe_home=game.board.cell_at(Vector2i(3,9)).get_spawn_global_position()
	for address:Vector2i in [Vector2i(2,3),Vector2i(1,6),Vector2i(3,2),Vector2i(2,8)]:
		targets.append(game.board.cell_at(address).get_spawn_global_position())
	actor=Actor.new();game.add_child(actor);actor.global_position=home;actor.setup(furnace.call("john_disk_texture"))
	joe=JoeBody.new();joe.body_height=270.;game.add_child(joe);joe.global_position=joe_home;joe.z_index=3800
	var bg:=CanvasLayer.new();bg.layer=-8;bg.follow_viewport_enabled=true;game.add_child(bg)
	structure=Structure.new();bg.add_child(structure);structure.foot=home;structure.impact_time=IMPACT
	var front:=CanvasLayer.new();front.layer=8;front.follow_viewport_enabled=true;game.add_child(front)
	limiter=Structure.new();limiter.is_limiter=true;limiter.breaker_time=CRUSH;game.add_child(limiter);limiter.z_index=3901
	fx=Fx.new();front.add_child(fx)
	var post:=CanvasLayer.new();post.layer=55;game.add_child(post)
	var back:=BackBufferCopy.new();back.copy_mode=BackBufferCopy.COPY_MODE_VIEWPORT;post.add_child(back)
	var rect:=ColorRect.new();rect.size=viewport_size;rect.mouse_filter=Control.MOUSE_FILTER_IGNORE;post.add_child(rect)
	post_mat=ShaderMaterial.new();post_mat.shader=Post;rect.material=post_mat
	for name:String in ["CanvasLayerCardSlot","CanvasLayerCardSlotFront","CanvasLayerUI"]:
		var h:=game.get_node_or_null(name) as CanvasLayer
		if h!=null:hud.append(h);h.hide()
	for i:int in range(10):
		var p:=AudioStreamPlayer.new();p.bus=&"SFX";game.add_child(p);sounds.append(p)
	actor.sample(0.,"idle",0.,0.,0.,0.,0.);_last_pos=home
	motion.bind(self)
	timeline.bind(self)
	native_gravity.bind(self)
	native_stellar.bind(self)
	native_idle=NativeIdle.new();native_idle.pose=actor.pose;native_idle.puff=load(ROOT+"steam.png");actor.add_child(native_idle);native_idle.z_index=1
	collapse.bind(self)
	camera_rig.bind(self)
	camera_rig._apply_camera(0.,0.,0.)
	SoundManager.play_bgm_if_changed(load("res://assets/adventure/wonderland/audio/john_furnace/boss.ogg"))
	assert(SoundManager.bgm_play.playing and SoundManager.bgm_play.stream.resource_path.ends_with("/boss.ogg"))
	print("CINEMATIC_BGM ",SoundManager.bgm_play.stream.resource_path)
	capture=Capture.new();add_child(capture)
	if not await capture.begin(arg("--capture-sync="),"john_phase2_prototype",30.,85.):get_tree().quit(1);return
	active=true
	while active and is_instance_valid(game):await get_tree().process_frame
	actor.clear_echoes()
	motion.cleanup()
	native_gravity.cleanup()
	native_stellar.cleanup()
	if not await capture.finish(20.):get_tree().quit(1);return
	collapse.report()
	collapse.cleanup()
	camera_rig._restore_camera()
	print("JOHN_PHASE2_PREVIEW_COMPLETE events=",_event_count," runtime=",t," geometry_echoes=true")
	await Stage.close(self,game);get_tree().quit(0)

func event(at:float,label:String)->bool:
	if last<at and t>=at:
		_event_count+=1;capture.mark(StringName(label));print("CINE_CUE ",label," ",t);return true
	return false
func sound(path:String,db:float=-5.,pitch:float=1.,start:float=0.,duration:float=.8)->void:
	var p:AudioStreamPlayer=sounds[sfx_pool%sounds.size()];sfx_pool+=1
	p.stop();p.stream=load(path);p.volume_db=db;p.pitch_scale=pitch;p.play(start)
	var id:int=sfx_pool;p.set_meta("lease",id)
	get_tree().create_timer(duration,true,false,true).timeout.connect(func():
		if is_instance_valid(p) and int(p.get_meta("lease",-1))==id:p.stop())
func impulse(at:float,width:float)->float:return exp(-pow((t-at)/width,2.))
func decay(at:float,rate:float)->float:return exp(-(t-at)*rate) if t>=at else 0.
func _process(delta:float)->void:
	if not active:return
	last=t;t+=delta
	if t>=DURATION:active=false;return
	timeline.sample()
	native_gravity.advance(t)
	native_stellar.advance(t)
	native_idle.visible=actor.pose.visible and actor.actual_pose=="idle"
	if native_idle.visible:
		native_idle.clock=fposmod(t*.88,27.);native_idle.queue_redraw()
