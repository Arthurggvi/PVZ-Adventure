extends SceneTree
## 普通暂停的真实战场渲染预算合同；必须使用独立用户目录及图形后端。
var marker_path: String
var budget: Node
var rain_mode: bool
var probe_manager: Node
var expected_count: int

func _initialize() -> void:
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _sample(label: String, seconds: float = 5.0, keep_awake: bool = false) -> void:
	await _frames(10)
	await RenderingServer.frame_post_draw
	var marker := FileAccess.open(marker_path, FileAccess.WRITE)
	marker.store_string(label)
	marker.close()
	assert(probe_manager.curr_zombie_num==expected_count, label+" start count")
	print("BEGIN ", label, " paused=",paused," cap=",Engine.max_fps," count=",probe_manager.curr_zombie_num)
	var start := Time.get_ticks_usec()
	var prev := start
	var last_wake := start
	var samples: Array[float] = []
	var cpu: Array[float] = []
	var draws: Array[float] = []
	while Time.get_ticks_usec() - start < seconds * 1000000:
		await process_frame
		var now := Time.get_ticks_usec()
		if keep_awake and now-last_wake>350000:
			budget._wake() # 诊断连续交互期间原始刷新负载，不更改生产代码。
			last_wake=now
		samples.append(float(now-prev)/1000.0)
		prev = now
		cpu.append(Performance.get_monitor(Performance.TIME_PROCESS)*1000.0)
		draws.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))
	samples.sort()
	cpu.sort()
	draws.sort()
	var elapsed := float(Time.get_ticks_usec()-start)/1000000.0
	print("BENCH ",label," fps=",snappedf(samples.size()/elapsed,0.01)," p50_ms=",samples[samples.size()/2]," p95_ms=",samples[floori((samples.size()-1)*0.95)]," process_p50_ms=",cpu[cpu.size()/2]," draws=",draws[draws.size()/2]," video_mib=",snappedf(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)/1048576.0,0.01))
	assert(probe_manager.curr_zombie_num==expected_count, label+" end count")
	print("COUNT_SEGMENT ",label," ",probe_manager.curr_zombie_num)
	var done := FileAccess.open(marker_path,FileAccess.WRITE)
	done.store_string("transition")
	done.close()

func _reset(zombies: Array[Node]) -> void:
	for i in zombies.size():
		if is_instance_valid(zombies[i]):
			zombies[i].global_position.x = 720.0+float((i*19)%180)

func _run() -> void:
	assert("pause-audit" in OS.get_user_data_dir())
	assert(DisplayServer.get_name() != "headless")
	assert(Engine.max_fps == 60)
	var args:=OS.get_cmdline_user_args()
	marker_path = args[0]
	rain_mode = args.has("rain")
	seed(20261124)
	var g = root.get_node("Global")
	g.save_service.stop_autosave()
	var level = load("res://resources/adventure/island_lawn.tres").duplicate(true)
	level.is_day=false
	if rain_mode:
		level.is_rain=true
		level.weather_lens_profile=load("res://resources/weather/rainstorm_wet_lens.tres")
	level.look_show_zombie=false
	level.can_choosed_card=false
	level.monster_mode=ConstLevelData.E_MonsterMode.Null
	level.is_day_sun=false
	level.init_tombstone_num=0
	level.start_sun=5000
	level.prechosen_cards.clear()
	level.prechosen_cards.append(ResourceCardReference.create(ResourceCardReference.CardType.Plant,CharacterRegistry.PlantType.P002SunFlower))
	g.game_para=level
	assert(change_scene_to_file("res://scenes/main/MainGame01Front.tscn")==OK)
	var deadline:=Time.get_ticks_msec()+15000
	while Time.get_ticks_msec()<deadline and (not is_instance_valid(g.main_game) or g.main_game.main_game_progress!=3):
		await process_frame
	var battle=g.main_game
	assert(is_instance_valid(battle) and battle.main_game_progress==3)
	await _frames(30)
	var menu=battle.get_node("CanvasLayerUI/All_UI/BattlePauseMenu")
	budget=menu.get_node("PauseRenderBudget")
	var manager=battle.zombie_manager
	probe_manager=manager
	var maker=manager.zombie_wave_manager.zombie_wave_create_manager
	var binding=load("res://scripts/adventure/adventure_zombie_tier_binding.gd")
	var pause_mgr=root.get_node("TreePauseManager")
	var zombies:Array[Node]=[]
	var types=[1,3,5,7,8,6]
	var rows:int=manager.all_zombie_rows.size()
	Engine.time_scale=1.0
	print("CONFIG ",RenderingServer.get_video_adapter_name()," vsync=",DisplayServer.window_get_vsync_mode()," cap=",Engine.max_fps)
	for count:int in ([60] if rain_mode else [300]):
		expected_count=count
		for i in range(zombies.size(),count):
			var z=maker.wave_create_zombie(types[i%types.size()],i%rows,-1,Callable(),false,binding.new(&"tier5"))
			assert(is_instance_valid(z))
			z.global_position.x=720.0+float((i*19)%180)
			zombies.append(z)
			if i%6==5: await process_frame
		await _frames(15)
		_reset(zombies)
		await _sample(str(count)+"_live")
		_reset(zombies)
		menu._set_menu_open(true)
		assert(paused and menu.visible and Engine.max_fps==60)
		await _sample(str(count)+"_menu_interactive",5.0,true)
		# 等待真实时钟宽限，不用直接写 Engine.max_fps 冒充新调度。
		await create_timer(1.3,true,false,true).timeout
		assert(Engine.max_fps==15,"idle cap")
		var weather_contract: RefCounted
		if rain_mode:
			weather_contract=load("res://tests/adventure/pause_weather_contract.gd").new()
			await weather_contract.capture(battle)
		await _sample(str(count)+"_menu_idle")
		if rain_mode:
			await weather_contract.verify_frozen()
		# 真实视口输入路径，鼠标/触摸变化唤醒；再进入静置。
		var motion:=InputEventMouseMotion.new()
		motion.position=Vector2(515,330)
		motion.relative=Vector2(5,0)
		root.push_input(motion,true)
		await process_frame
		assert(Engine.max_fps==60,"pointer wake")
		await create_timer(1.2,true,false,true).timeout
		assert(Engine.max_fps==15,"pointer settles")
		var touch:=InputEventScreenTouch.new()
		touch.position=Vector2(8,8)
		touch.pressed=true
		root.push_input(touch,true)
		await process_frame
		assert(Engine.max_fps==60,"touch wake")
		touch=touch.duplicate()
		touch.pressed=false
		root.push_input(touch,true)
		await process_frame
		# 其他暂停因素独立持有暂停权：不得在演出中降帧。
		pause_mgr.start_tree_pause(4)
		assert(paused and Engine.max_fps==60 and not budget._leased)
		pause_mgr.end_tree_pause(4)
		await create_timer(1.2,true,false,true).timeout
		assert(Engine.max_fps==15)
		menu._set_menu_open(false)
		assert(not paused and Engine.max_fps==60 and not menu.visible)
		if rain_mode:
			weather_contract.verify_resume()
		_reset(zombies)
		await _sample(str(count)+"_resume",3.0)
		assert(manager.curr_zombie_num==count)
		print("PASS MENU_INTERACTION_AND_RESUME")
	# 测试原上限30、无限帧及禁止暂停规则；不改游戏逻辑。
	Engine.max_fps=30
	menu._set_menu_open(true)
	assert(Engine.max_fps==30)
	await create_timer(1.2,true,false,true).timeout
	assert(Engine.max_fps==15)
	menu._set_menu_open(false)
	assert(Engine.max_fps==30)
	Engine.max_fps=0
	menu._set_menu_open(true)
	assert(Engine.max_fps==60)
	await create_timer(1.2,true,false,true).timeout
	assert(Engine.max_fps==15)
	menu._set_menu_open(false)
	assert(Engine.max_fps==0)
	Engine.max_fps=60
	var blocker:=Node.new()
	battle.add_child(blocker)
	pause_mgr.block_menu_pause(blocker)
	menu._set_menu_open(true)
	assert(menu.visible and not paused and Engine.max_fps==60 and not budget._leased)
	menu._set_menu_open(false)
	blocker.queue_free()
	await _frames(3)
	menu._set_menu_open(true)
	await create_timer(1.2,true,false,true).timeout
	assert(Engine.max_fps==15)
	battle.queue_free()
	await _frames(5)
	assert(Engine.max_fps==60,"scene exit restores exact cap")
	pause_mgr.end_tree_pause_clear_all_pause_factors()
	print("PASS PAUSE_OWNERSHIP_EXIT")
	print("PASS PAUSE_AUDIT")
	await _frames(10)
	quit()
