## V9 approved director: production ownership and combat cues, unchanged choreography.
extends Node
signal committed
signal finished
signal cancelled
const Actor=preload("res://scripts/character/zombie_boss/john/phase_two/actor.gd")
const Fx=preload("res://scripts/character/zombie_boss/john/phase_two/world_fx.gd")
const Structure=preload("res://scripts/character/zombie_boss/john/phase_two/structure.gd")
const Post=preload("res://scripts/character/zombie_boss/john/phase_two/cinematic_post.gdshader")
const CameraRig=preload("res://scripts/character/zombie_boss/john/phase_two/camera_rig.gd")
const MotionRig=preload("res://scripts/character/zombie_boss/john/phase_two/motion_rig.gd")
const Timeline=preload("res://scripts/character/zombie_boss/john/phase_two/timeline.gd")
const NativeGravity=preload("res://scripts/character/zombie_boss/john/phase_two/native_gravity.gd")
const NativeStellar=preload("res://scripts/character/zombie_boss/john/phase_two/native_stellar.gd")
const NativeIdle=preload("res://scripts/character/zombie_boss/john/idle_fx.gd")
const EnergyCatalog=preload("res://scripts/character/zombie_boss/john/energy_event_catalog.gd")
const CollapseService=preload("res://scripts/character/zombie_boss/john/phase_two/collapse_service.gd")
const Combat=preload("res://scripts/character/zombie_boss/john/phase_two/transition_combat.gd")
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
const HANDOVER=57.65
var camera_rig:CameraRig=CameraRig.new()
var motion:MotionRig=MotionRig.new()
var timeline:Timeline=Timeline.new()
var native_gravity:NativeGravity=NativeGravity.new()
var native_stellar:NativeStellar=NativeStellar.new()
var native_idle:NativeIdle
var collapse:CollapseService
var combat:Combat=Combat.new()
var game:MainGameManager
var furnace:Node
var boss:ZB000Base
var actor:Actor
var fx:Fx
var structure:Structure
var limiter:Structure
var cam:MainGameCamera
var post_mat:ShaderMaterial
var home:Vector2
var return_home:Vector2
var full_center:Vector2
var base_zoom:Vector2
var viewport_size:Vector2
var targets:Array[Vector2]=[]
var target_cells:Array[PlantCell]=[]
var hud:Array[CanvasLayer]=[]
var hud_visibility:Dictionary={}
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
var _layers:Array[CanvasLayer]=[]
var _bank:RefCounted
var _committed:bool=false
var _closed:bool=false
var _cancel_requested:bool=false
var _ready_visual:bool=false
var preparation_failed:bool=false
var energy_catalog:EnergyCatalog
var _gravity_bound:bool=false
var _stellar_bound:bool=false
## [param host] 为已经停止普通出招的约翰，[param prepared] 为当前战场准备好的首章资源。
func begin(host:ZB000Base,prepared:RefCounted)->bool:
	boss=host;_bank=prepared
	if not combat.begin(boss):return false
	game=combat.context.game;furnace=game.get_node("FurnaceDirector");cam=game.get_node("Camera2D")
	home=boss.global_position;return_home=combat.return_to_third()
	if not return_home.is_finite():return false
	board_art_position=game.get_node("CanvasLayerBG/BoardArt").position
	viewport_size=game.get_viewport().get_visible_rect().size
	cam.stop_shake()
	base_zoom=cam.zoom;full_center=game.get_viewport().get_canvas_transform().affine_inverse()*(viewport_size*.5)
	_base_pos=cam.global_position;_base_offset=cam.offset;_base_anchor=cam.anchor_mode
	_base_rotation=cam.rotation;_base_ignore=cam.ignore_rotation
	_camera_limits=Vector4i(cam.limit_left,cam.limit_top,cam.limit_right,cam.limit_bottom)
	cam.anchor_mode=Camera2D.ANCHOR_MODE_DRAG_CENTER;cam.ignore_rotation=false;cam.offset=Vector2.ZERO
	cam.limit_left=-100000;cam.limit_top=-100000;cam.limit_right=100000;cam.limit_bottom=100000
	cam.global_position=full_center;cam.force_update_scroll()
	for i:int in range(4):
		target_cells.append(null);targets.append(home)
	actor=Actor.new();game.add_child(actor);actor.global_position=home;actor.setup(furnace.call("john_disk_texture"),prepared)
	# Actual Boss remains the authoritative HP, hurtbox and registration; only its renderer is leased.
	boss.get("presentation").hide()
	var bg:CanvasLayer=_layer(-8)
	structure=Structure.new();bg.add_child(structure);structure.foot=home;structure.impact_time=IMPACT
	var front:CanvasLayer=_layer(8)
	limiter=Structure.new();limiter.is_limiter=true;limiter.breaker_time=CRUSH;game.add_child(limiter);limiter.z_index=3901
	fx=Fx.new();front.add_child(fx)
	var post:CanvasLayer=_layer(55,false)
	var back:=BackBufferCopy.new();back.copy_mode=BackBufferCopy.COPY_MODE_VIEWPORT;post.add_child(back)
	var rect:=ColorRect.new();rect.size=viewport_size;rect.mouse_filter=Control.MOUSE_FILTER_IGNORE;post.add_child(rect)
	post_mat=ShaderMaterial.new();post_mat.shader=Post;rect.material=post_mat
	for n:String in ["CanvasLayerCardSlot","CanvasLayerCardSlotFront","CanvasLayerUI"]:
		var layer:CanvasLayer=game.get_node_or_null(n) as CanvasLayer
		if layer!=null:hud.append(layer);hud_visibility[layer.get_instance_id()]=layer.visible;layer.hide()
	for i:int in range(10):
		var p:=AudioStreamPlayer.new();p.bus=&"SFX";add_child(p);sounds.append(p)
	actor.sample(0.,"idle",0.,0.,0.,0.,0.);_last_pos=home
	motion.bind(self);timeline.bind(self)
	# Native presentation and cinematic share the same immutable seeded events.
	energy_catalog=boss.get("presentation")._fx.event_catalog
	if energy_catalog==null:energy_catalog=EnergyCatalog.new()
	native_idle=NativeIdle.new();native_idle.pose=actor.pose;native_idle.puff=prepared.resource(ROOT+"steam.png");actor.add_child(native_idle);native_idle.z_index=1
	collapse=CollapseService.new();collapse.name=&"JohnPhase2Collapse";furnace.add_child(collapse);collapse.configure(game)
	camera_rig.bind(self);camera_rig._apply_camera(0.,0.,0.)
	_ready_visual=true;active=true
	print("JOHN_PHASE2_CINEMATIC_BEGIN real_boss=",boss.get_instance_id()," from=",home," return=",return_home)
	return true
func _layer(index:int,follow:bool=true)->CanvasLayer:
	var layer:=CanvasLayer.new();layer.layer=index;layer.follow_viewport_enabled=follow;game.add_child(layer);_layers.append(layer);return layer
func select_strike(index:int)->void:
	if is_instance_valid(target_cells[index]):return
	var cell:PlantCell=combat.choose()
	if cell!=null:target_cells[index]=cell;targets[index]=cell.get_spawn_global_position()
func move_boss(cell:PlantCell)->void:combat.move(cell)
func resolve_strike(index:int)->void:combat.strike(index,target_cells[index])
func move_home()->void:combat.return_home(return_home)
func resolve_stellar(index:int,center:Vector2,radius:float)->void:combat.sphere(index,center,radius)
func event(at:float,label:String)->bool:
	if last<at and t>=at:
		_event_count+=1;print("JOHN_PHASE2_CUE ",label," ",t)
		if label=="native_earthbreaker_foot_contact":combat.earthbreaker_impact(motion.foot)
		if label=="native_earthbreaker_eruption":combat.earthbreaker()
		if label=="earthbreaker_recover_complete":_bank.release_files(["earthbreaker_pose.res","stand_shape.res","earthbreaker_lift_shape.res","earthbreaker_land_shape.res","earthbreaker.ogg"])
		if label=="return_home":_bank.release_files(["stomp_stand.res","stomp_air.res","stomp_land.res","air.webp","land.webp"])
		return true
	return false
func sound(path:String,db:float=-5.,pitch:float=1.,start:float=0.,duration:float=.8)->void:
	var p:AudioStreamPlayer=sounds[sfx_pool%sounds.size()];sfx_pool+=1
	var stream:AudioStream=_bank.resource(path) as AudioStream
	if stream==null:return
	p.stop();p.stream=stream;p.volume_db=db;p.pitch_scale=pitch;p.play(start)
	var id:int=sfx_pool;p.set_meta("lease",id)
	get_tree().create_timer(duration,false).timeout.connect(_stop_sound.bind(p.get_instance_id(),id))
func _stop_sound(node_id:int,lease:int)->void:
	var player:AudioStreamPlayer=instance_from_id(node_id) as AudioStreamPlayer
	if is_instance_valid(player) and int(player.get_meta("lease",-1))==lease:player.stop();player.stream=null
func impulse(at:float,width:float)->float:return exp(-pow((t-at)/width,2.))
func decay(at:float,rate:float)->float:return exp(-(t-at)*rate) if t>=at else 0.
func request_handover()->void:
	if _committed:return
	_committed=true
	for layer:CanvasLayer in hud:
		if is_instance_valid(layer):layer.visible=bool(hud_visibility.get(layer.get_instance_id(),true))
	committed.emit()
func request_cancel()->void:_cancel_requested=true
func _process(delta:float)->void:
	if not active:return
	if _cancel_requested or not combat.context.is_active():_close(false);return
	var status:int=_bank.advance(t,t+delta,EARTH_END,STAR_ENTRY)
	if status==ResourceLoader.THREAD_LOAD_FAILED:
		preparation_failed=true;_close(false);return
	if status!=ResourceLoader.THREAD_LOAD_LOADED:return
	if _bank.gravity_ready and not _gravity_bound and t<EARTH_END:
		native_gravity.bind(self);_gravity_bound=true
	if _bank.stellar_ready and not _stellar_bound and t<STAR_ENTRY:
		motion.prepare_stellar();native_stellar.bind(self);_stellar_bound=true
	last=t;t+=delta
	timeline.sample()
	if not combat.context.is_active():_close(false);return
	if _gravity_bound:
		native_gravity.advance(t)
		if t>=ATTACK_START+3.*INTERVAL+1.40+NativeGravity.TAIL_SECONDS:
			native_gravity.cleanup();_gravity_bound=false
	if _stellar_bound:
		native_stellar.advance(t)
		if t>=RELEASE+NativeStellar.TAIL_SECONDS:
			native_stellar.cleanup();_stellar_bound=false
			# STAR_END already restored the idle pose; the native visual tail has
			# now ended as well. The existing sound player retains its own stream.
			_bank.release_files(["stellar.res","charge.webp","charge_mask.webp","stellar.ogg","plasma_noise.png"])
	native_idle.visible=actor.pose.visible and actor.actual_pose=="idle"
	if native_idle.visible:native_idle.clock=fposmod(t*.88,27.);native_idle.queue_redraw()
	if t>=HANDOVER:_close(true)
func _close(success:bool)->void:
	if _closed:return
	_closed=true;active=false;set_process(false)
	if _ready_visual:
		combat.report()
		actor.clear_echoes();motion.cleanup();native_gravity.cleanup();native_stellar.cleanup()
		camera_rig._restore_camera()
		collapse.report()
		if t>=IMPACT:collapse.continue_live()
		else:collapse.queue_free()
		for n:Node in [actor,limiter]:
			if is_instance_valid(n):n.queue_free()
		for layer:CanvasLayer in _layers:
			if is_instance_valid(layer):layer.hide();layer.queue_free()
		if is_instance_valid(boss) and not boss.is_death:boss.get("presentation").show()
		for p:AudioStreamPlayer in sounds:p.stop();p.stream=null
	combat.release()
	if _bank!=null:_bank.stop();_bank=null
	if success:print("JOHN_PHASE2_CINEMATIC_END events=",_event_count);finished.emit()
	else:cancelled.emit()
	queue_free()
func _exit_tree()->void:
	if not _closed:
		# Parent may leave during a cue. Do not emit any new battle events during exit.
		if _ready_visual and is_instance_valid(game) and not game.is_queued_for_deletion():
			actor.clear_echoes();motion.cleanup();native_gravity.cleanup();native_stellar.cleanup()
			camera_rig._restore_camera()
			for n:Node in [actor,limiter]:
				if is_instance_valid(n):n.queue_free()
			for layer:CanvasLayer in _layers:
				if is_instance_valid(layer):layer.queue_free()
		combat.release()
		if _bank!=null:_bank.stop();_bank=null
