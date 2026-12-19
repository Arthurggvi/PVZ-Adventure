## Reproducible clarity comparison on the actual Furnace battle.
## Capture and benchmark are separate; GPU readback never enters the timing sample.
extends Node
const Stage=preload("res://tests/adventure/joe_acceptance_stage.gd")
const CameraRig=preload("res://scripts/character/zombie_boss/joe/phase_two/camera.gd")
var game:MainGameManager
var out:String
var low:bool=false
var record:bool=false
var _measuring:bool=false
var _last:int=0
var _frames:Array[float]=[]
var _peak_video:int=0
var _peak_texture:int=0
var _peak_draw:int=0

func _ready()->void:
	get_tree().current_scene=null
	process_mode=Node.PROCESS_MODE_ALWAYS
	for a:String in OS.get_cmdline_user_args():
		if a.begins_with("--output="):out=a.trim_prefix("--output=")
		if a=="--low":low=true
		if a=="--record":record=true
	assert(out.contains("furnace-review"))
	DirAccess.make_dir_recursive_absolute(out)
	get_tree().create_timer(100.,true,false,true).timeout.connect(func():push_error("CLARITY_STAGE_TIMEOUT");get_tree().quit(2))
	_run.call_deferred()

func _process(_delta:float)->void:
	var now:int=Time.get_ticks_usec()
	if _measuring and _last>0:
		_frames.append(float(now-_last)/1000.)
		_peak_video=maxi(_peak_video,int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)))
		_peak_texture=maxi(_peak_texture,int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)))
		_peak_draw=maxi(_peak_draw,int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	_last=now

func _wait(t:float)->void:
	await get_tree().create_timer(t).timeout

func _capture(name:String)->void:
	await RenderingServer.frame_post_draw
	var im:Image=get_viewport().get_texture().get_image()
	assert(im.save_png(out+"/"+name+".png")==OK)
	print("CLARITY_CAPTURE ",name," ",im.get_size())

func _run()->void:
	Engine.time_scale=1.
	Engine.max_fps=60
	seed(8111)
	game=await Stage.open(self,low,true,false)
	if not is_instance_valid(game):get_tree().quit(1);return
	var renderer:Sprite2D=game.get_node("CanvasLayerBG/BoardArt")
	var director:Node=game.get_node("FurnaceDirector")
	var cam:Camera2D=game.get_node("Camera2D")
	var start_zoom:Vector2=cam.zoom
	await _wait(.6)
	director._elapsed=0.
	director._event_at=3.6
	director._hit=false
	renderer.reset_clock()
	print("CLARITY_PIPELINE ",JSON.stringify({"low":low,"disk":str(renderer._disk.size),"detail":str(renderer.get("_disk_detail").size) if renderer.get("_disk_detail")!=null else str(renderer._disk.size),"targets":renderer.target_bytes(),"platform":str(renderer.platform_texture.get_size()),"view":str(get_viewport().get_visible_rect().size),"window":str(DisplayServer.window_get_size())}))
	if record:
		print("CLARITY_MOVIE_BEGIN ",Engine.get_frames_drawn())
	else:
		_measuring=true
		await _wait(7.)
		_measuring=false
		_frames.sort()
		var stalls:int=0
		for value:float in _frames:
			if value>33.333:stalls+=1
		print("CLARITY_PERF ",JSON.stringify({"frames":_frames.size(),"p95":_frames[ceili(_frames.size()*.95)-1],"max":_frames[-1],"over33":stalls,"video":_peak_video,"texture":_peak_texture,"draw":_peak_draw,"low":low}))
		director._elapsed=0.
		director._event_at=3.6
		director._hit=false
		renderer.reset_clock()
	await _wait(2.)
	await _capture("wide")
	# Native camera close-up retains all actors and the authored stage shader.
	var camera_guard:CameraRig=CameraRig.new();camera_guard.bind(game)
	var start_pos:Vector2=camera_guard.centre
	var elapsed:float=0.
	while elapsed<1.4:
		await get_tree().process_frame
		elapsed+=get_process_delta_time()
		var u:float=smoothstep(0.,1.4,elapsed)
		cam.zoom=start_zoom.lerp(start_zoom*1.62,u)
		cam.global_position=start_pos.lerp(Vector2(680.,335.),u)
		cam.force_update_scroll();camera_guard.bounds.enforce(elapsed)
	await _wait(.4)
	await _capture("close")
	if record:
		await _wait(2.4)
		var back:float=0.
		while back<1.2:
			await get_tree().process_frame
			back+=get_process_delta_time()
			var u:float=smoothstep(0.,1.2,back)
			cam.zoom=(start_zoom*1.62).lerp(start_zoom,u)
			cam.global_position=Vector2(680.,335.).lerp(start_pos,u)
			cam.force_update_scroll();camera_guard.bounds.enforce(elapsed+back+2.4)
		await _wait(.65)
	print("CLARITY_MOVIE_END ",Engine.get_frames_drawn())
	camera_guard.cleanup()
	await Stage.close(self,game)
	get_tree().quit(0)
