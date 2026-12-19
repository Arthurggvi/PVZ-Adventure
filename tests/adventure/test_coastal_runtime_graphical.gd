extends SceneTree
## 海滨菜单真实启动、各时态和悬停、调度及最小化恢复验收；只允许隔离用户目录。
func _initialize():
	_run.call_deferred()
func _frames(n:int):
	for i:int in n:
		await process_frame
	await RenderingServer.frame_post_draw
func _mem(label:String):
	print("MEM ",label," texture_mib=",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)/1048576.0," video_mib=",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)/1048576.0," draws=",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)," nodes=",Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
func _run():
	assert("coastal-shipping" in OS.get_user_data_dir())
	assert(Engine.max_fps == 60,"production FPS budget")
	root.get_node("Global").save_service.stop_autosave()
	assert(change_scene_to_file("res://scenes/main/00Bootstrap.tscn")==OK)
	await preload("res://tests/support/startup_input.gd").confirm(self)
	var deadline:int=Time.get_ticks_msec()+20000
	while Time.get_ticks_msec()<deadline:
		if is_instance_valid(current_scene) and current_scene.scene_file_path=="res://scenes/main/01StartMenuCoastal.tscn" and current_scene.is_visual_ready() and not current_scene.get_node("SceneTransition").busy:
			break
		await process_frame
	var menu=current_scene
	assert(menu.scene_file_path=="res://scenes/main/01StartMenuCoastal.tscn" and menu.is_visual_ready(),"real menu ready")
	print("READY ",OS.get_user_data_dir()," cap=",Engine.max_fps)
	var host=menu.host
	menu.motion_paused=true
	menu.entry_layer.set_process(false)
	menu.set_process(false)
	var args: PackedStringArray=OS.get_cmdline_user_args() # 可选输出目录，不默认生成图片。
	var out: String=args[0] if not args.is_empty() else ""
	var check:Script=load("res://tests/adventure/coastal_frame_check.gd")
	for hour:float in [0.0,5.5,12.0,18.5,21.0]:
		menu.set_preview_hour(hour)
		for step:int in [0,1,2]:
			host.set_elapsed(float(step)*2.37)
			host.set_entry_hover("home" if step==1 else ("harbor" if step==2 else ""),"available")
			host.advance_entry_hover(3.0)
			host.set_entry_guide("harbor",1.0 if step==2 else 0.0)
			await _frames(5)
			var image:Image=host.capture_image()
			assert(check.error_for(image).is_empty(),check.error_for(image))
			if not out.is_empty():
				assert(image.save_png(out+"/frame_"+str(hour)+"_"+str(step)+".png")==OK)
	_mem("full_menu")
	assert(check.sampler_budget_error(host).is_empty(),"compatibility sampler budget")
	# 18 个技术区域固定，入口蒙版随正式建筑清单增减。
	assert(host.assets.regions.size() == 18 + menu.entry_layer.entries.size(), "技术区域和入口蒙版数量不符")
	for entry_id: String in menu.entry_layer.entries: # 核对各个入口对应的实际蒙版，避免总数一致但缺项。
		assert(host.assets.regions.has("entry_assets/%s.png" % entry_id), "缺少入口蒙版：" + entry_id)
	assert(host.assets.regions["entry_assets/harbor.png"] == Rect2i(0, 0, 1672, 941), "harbor retains its full sampling grid")
	var native_bytes: int = 0 # 运行时只检查已加载纹理尺寸和磁盘实际资源。
	for path: String in host.assets.catalog.values():
		var file := FileAccess.open(menu.PACK.path_join(path),FileAccess.READ)
		native_bytes += file.get_length()
		file.close()
	assert(native_bytes <= 20*1024*1024,"native menu texture disk budget")
	# Fixed manual daylight; no hover and live motion, wait warm-up.
	host.set_entry_hover("","available")
	host.advance_entry_hover(3.0)
	host.set_entry_guide("harbor",0.0)
	menu.set_preview_hour(12.0)
	menu.motion_paused=false
	menu.set_process(true)
	await _frames(30)
	var before:Dictionary=host.render_state() if host.has_method("render_state") else {}
	# uncapped throughput, same device and same code path; actual shipping cap tested separately.
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps=0
	var start:int=Time.get_ticks_usec()
	var last:int=start
	var samples:Array[float]=[]
	while Time.get_ticks_usec()-start<3000000:
		await process_frame
		var now:int=Time.get_ticks_usec()
		samples.append(float(now-last)/1000.0)
		last=now
	samples.sort()
	print("BENCH idle fps=",float(samples.size())/3.0," p50=",samples[samples.size()/2]," p95=",samples[floori((samples.size()-1)*0.95)]," p99=",samples[floori((samples.size()-1)*0.99)])
	print("SCHEDULE_BEFORE ",before)
	print("SCHEDULE_AFTER ",host.render_state() if host.has_method("render_state") else {})
	if host.has_method("render_state"):
		assert(host.render_state().RELIGHT.updates==before.RELIGHT.updates,"stable relight no updates")
		assert(host.render_state().ENTRY.updates==before.ENTRY.updates,"stable highlight no updates")
		Engine.max_fps=60
		root.mode=Window.MODE_MINIMIZED
		await create_timer(1.5).timeout
		var stopped:Dictionary=host.render_state()
		await create_timer(1.5).timeout
		assert(stopped==host.render_state(),"minimized schedule stops")
		root.mode=Window.MODE_WINDOWED
		await _frames(10)
		assert(host.render_state().HARBOR.updates>stopped.HARBOR.updates,"restore draws")
		print("PASS MINIMIZE_RESTORE")
	print("PASS MENU_VISUAL")
	menu.queue_free()
	await _frames(10)
	quit()
