## Environment-only review: same furnace and collapse director, no Boss actors or skills.
extends Node
const Stage=preload("res://tests/adventure/joe_acceptance_stage.gd")
const Capture=preload("res://tests/adventure/furnace_capture_audio.gd")
const Collapse=preload("res://tests/adventure/john_phase2_preview/collapse/collapse_director.gd")
const Bounds=preload("res://tests/adventure/john_phase2_preview/star_camera_bounds.gd")
const IMPACT:float=1.4
const EARTH_END:float=1.4
const DURATION:float=34.5
var game:MainGameManager
var furnace:Node
var cam:MainGameCamera
var capture:Capture
var collapse:Collapse=Collapse.new()
var bounds:Bounds=Bounds.new()
var center:Vector2
var base_zoom:Vector2
var t:float=0.
var active:bool=false
var began:bool=false
var atlas_proof:bool=false

func _ready()->void:
	get_tree().current_scene=null;process_mode=Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()
func arg(prefix:String)->String:
	for a:String in OS.get_cmdline_user_args():
		if a.begins_with(prefix):return a.trim_prefix(prefix)
	return ""
func _run()->void:
	get_tree().create_timer(120.,true,false,true).timeout.connect(func():push_error("ENV_TIMEOUT");get_tree().quit(2))
	game=await Stage.open(self,false,true,false)
	furnace=game.get_node("FurnaceDirector");cam=game.get_node("Camera2D")
	var board:Sprite2D=game.get_node("CanvasLayerBG/BoardArt")
	await get_tree().process_frame
	base_zoom=cam.zoom
	center=board.to_global(board.get_rect().get_center())
	cam.stop_shake();cam.anchor_mode=Camera2D.ANCHOR_MODE_DRAG_CENTER
	cam.ignore_rotation=false;cam.rotation=0.;cam.offset=Vector2.ZERO
	cam.limit_left=-100000;cam.limit_top=-100000;cam.limit_right=100000;cam.limit_bottom=100000
	cam.global_position=center;cam.zoom=base_zoom*1.055;cam.force_update_scroll()
	bounds.bind(board,cam);collapse.bind(self)
	for n:String in ["CanvasLayerCardSlot","CanvasLayerCardSlotFront","CanvasLayerUI"]:
		var layer:CanvasLayer=game.get_node_or_null(n) as CanvasLayer
		if layer!=null:layer.hide()
	SoundManager.play_bgm_if_changed(load("res://assets/adventure/wonderland/audio/john_furnace/boss.ogg"))
	assert(SoundManager.bgm_play.playing)
	print("CINEMATIC_BGM ",SoundManager.bgm_play.stream.resource_path)
	capture=Capture.new();add_child(capture)
	if not await capture.begin(arg("--capture-sync="),"furnace_collapse_environment",30.,55.):get_tree().quit(1);return
	active=true
	while active and is_instance_valid(game):await get_tree().process_frame
	if not await capture.finish(20.):get_tree().quit(1);return
	collapse.report();bounds.report();collapse.cleanup()
	print("COLLAPSE_ENV_PREVIEW_COMPLETE seconds=",t)
	await Stage.close(self,game);get_tree().quit(0)
func _process(delta:float)->void:
	if not active:return
	t+=delta
	if t>=DURATION:active=false;return
	if t>=IMPACT and not began:
		began=true;capture.mark(&"structural_failure_start")
		furnace.set("_target",1.0)
		furnace.set("_collapse_at",Vector2(float(furnace.get("_elapsed")),float(furnace.get("_elapsed"))+.38))
	var failure:float=smoothstep(IMPACT,IMPACT+.95,t)
	collapse.advance(t,failure)
	cam.global_position=center+collapse.camera_impulse(cam.zoom)
	cam.zoom=base_zoom*1.055;cam.force_update_scroll()
	bounds.enforce(t)
	collapse.align()
	if t>=6.0 and not atlas_proof:
		atlas_proof=true
		_verify_atlas.call_deferred()

func _verify_atlas()->void:
	await RenderingServer.frame_post_draw
	var image:Image=collapse.composite.viewport.get_texture().get_image()
	var path:String=arg("--capture-sync=").path_join("collapse_depth_atlas.png")
	print("COLLAPSE_ATLAS_READBACK size=",image.get_size()," save=",image.save_png(path))

