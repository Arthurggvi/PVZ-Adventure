## 五列十星电能豌豆专项。只由隔离性能工具运行，不给正式游戏安装逐击监听。
extends "res://tools/performance/speed_matrix_probe.gd"

## 常用预设。其余组合可以直接按一至四转传入四本书名，用加号连接。
const ROUTES := {
	"matrix": ["static_cling", "spread", "pulse_split", "matrix"],
	"pull": ["charge_pull", "spread", "pulse_split", "matrix"],
	"stun": ["static_cling", "spread", "overload", "matrix"],
	"jump": ["static_cling", "arc_jump", "overload", "matrix"],
	"aura": ["static_cling", "spread", "pulse_split", "symbiosis"],
}
## 所有进程使用同一个初始战斗种子。
const BATTLE_SEED: int = 20261206
## 每组的三种正式敌人，每种同时投入五行。
const WAVE_TYPES := [CharacterRegistry.ZombieType.Z001Norm, CharacterRegistry.ZombieType.Z003Cone,
	CharacterRegistry.ZombieType.Z005Bucket]
## 本场五列植物共用的路线。
var _route: String
## 首次回调只对齐显示帧边界，避免把半帧计入帧耗时。
var _has_boundary: bool = false


## 返回报告和隔离用户的专项标识，派生的五列战斗共用同一套帧边界。
func _mode() -> String:
	return "electric"


## 仅统计完整的显示帧间隔，保留父类的子弹数量峰值采样。
func _measure_frame() -> void:
	if not _has_boundary:
		_has_boundary = true
		_metrics.begin()
		return
	super._measure_frame()


## 返回预设或四本完整的技能书名，保持运行器给出的转职次序。
func _selected_books() -> PackedStringArray:
	var books := PackedStringArray(ROUTES[_route]) if ROUTES.has(_route) else _route.split("+") # 兼容已有命令行预设。
	assert(books.size() == 4)
	return books


## 返回选定路线的独立出生快照，走真实战斗成长和技能书处理。
func _profile() -> PlantSpawnProfile:
	var record := PlantCardInstance.new() # 一张十星卡重复种植。
	record.uid = "PC000052"
	record.plant_type = 52
	record.stars = 10
	var books := _selected_books() # 仍由正式研究目录逐株核验。
	for index: int in 4: # 安装每转的正式词条。
		record.set_promotion(index + 1, "promotion_electric_pea_" + books[index])
	assert(AdventurePromotionCatalog.is_valid_chain(record))
	return PlantSpawnProfile.create(record.to_dict(), AdventureResearchBattleEffects.new())


## 每次在五行各生成一组普通、路障和铁桶精英。保留原始血量、装备、移动、啃食与死亡流程。
func _reinforce() -> void:
	for column: int in WAVE_TYPES.size(): # 三种敌人按固定顺序进入战场。
		var kind: int = WAVE_TYPES[column] # 正式物种编号。
		for row: int in 5: # 同一物种连续覆盖五行。
			var foot: Vector2 = _game.board.cell_at(Vector2i(row, 8)).get_spawn_global_position() # 右端地块的行基准。
			var zombie := _game.zombie_manager.create_skill_zombie(kind, row, foot.x + column * 32.0 - 20.0, &"elite") # 不参与自然刷新。
			assert(is_instance_valid(zombie))
			_enemies.append(zombie)


## [param steps] 为采样物理步数，[param interval] 为每批间隔步数。
## 在 [param before] 追加新目标的初始总血池。返回实际存活负载，避免把空场时间当成持续战斗。
func _sample_waves(steps: int, interval: int, before: PackedInt64Array) -> Dictionary:
	var live_steps: int = 0 # 至少有一名敌人的物理步数。
	var total: int = 0 # 累计在场数。
	var peak: int = 0 # 同时存活峰值。
	for tick: int in steps: # 首批进入采样窗口，其后按游戏时间补入。
		if tick % interval == 0:
			var first: int = _enemies.size() # 只记录本次新生成的血池。
			_reinforce()
			for index: int in range(first, _enemies.size()): # 退场的旧目标留在原位，结算时按零读取。
				before.append(_enemies[index].hp_component.get_all_hp())
		await get_tree().physics_frame
		var live: int = _game.zombie_manager.curr_zombie_num # 同一物理边界读取在场数。
		peak = maxi(peak, live)
		total += live
		live_steps += int(live > 0)
	return {"spawned": _enemies.size(), "alive_peak": peak, "alive_end": _game.zombie_manager.curr_zombie_num,
		"live_steps": live_steps, "alive_mean": float(total) / steps}


## 只在采样结束后按 [param frames] 的完整显示间隔统计，含未达 60 和 30 帧的数量及最长连续超时。
## 用实际样本总时长计算帧率，避免计入窗口两端的半帧或把固定步误认成实时速度。
static func _frame_budget(frames: Array) -> Dictionary:
	var elapsed: float = 0.0 # 所有完整显示间隔的墙钟总毫秒数。
	var over_60: int = 0 # 超过 1000/60 毫秒的间隔数。
	var over_30: int = 0 # 超过 1000/30 毫秒的间隔数。
	var streak: int = 0 # 当前连续超出 60 帧预算的间隔数。
	var longest: int = 0 # 本窗口内最长的连续超时区间。
	var over_20_ms: int = 0 # 60 帧限速下，单独报告超过 20 毫秒的明显迟到。
	var late_run: int = 0 # 当前连续超过 20 毫秒的显示间隔数。
	var max_late: int = 0 # 连续明显迟到的最大长度。
	for ms: float in frames: # 读取未排序的原始帧间隔，保留相邻关系。
		elapsed += ms
		if ms > 20.0:
			over_20_ms += 1
			late_run += 1
			max_late = maxi(max_late, late_run)
		else:
			late_run = 0
		if ms > 1000.0 / 60.0:
			over_60 += 1
			streak += 1
			longest = maxi(longest, streak)
			over_30 += int(ms > 1000.0 / 30.0)
		else:
			streak = 0
	return {"fps": frames.size() * 1000.0 / elapsed if elapsed > 0.0 else 0.0,
		"over_60": over_60, "over_30": over_30, "longest_over_60": longest,
		"over_20_ms": over_20_ms, "longest_over_20_ms": max_late}


## 在原生物理边界读血池，同时采样真实显示帧墙钟。清场后复核节点释放。
func _run() -> void:
	var args := OS.get_cmdline_user_args() # 原六项后可追加波次间隔、血条开关和项目计时标志。
	assert(args.size() in [6, 8, 9] and OS.get_user_data_dir().contains("pvz-perf-appdata"))
	var interval: int = int(args[6]) if args.size() >= 8 else 0 # 游戏秒，零为定点靶。
	assert(interval in [0, 2, 4])
	assert(DisplayServer.get_name() != "headless" and Global.start_profile_services())
	Global.save_service.stop_autosave()
	var user := _mode() + "-" + str(Time.get_ticks_usec()) # 只在当前隔离存档内运行。
	assert(Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user())
	Global.config_service.display_zombie_HP_label = args.size() >= 8 and args[7] == "hp"
	_plant_columns = 5
	_route = args[2]
	_target_count = int(args[3]) if interval == 0 else 0
	_observe_hits = false
	var use_project_timing: bool = args.size() == 9 # 按项目实际限帧设置运行时，保留引擎的同步模式。
	if use_project_timing:
		assert(args[8] == "project" and args[5] == "free")
	else:
		Engine.max_fps = 0
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	seed(BATTLE_SEED)
	assert(await _open())
	get_tree().paused = true
	_populate()
	assert(_plants.size() == 25 and _enemies.size() == _target_count)
	_game.bullets.child_entered_tree.connect(_on_shot)
	get_tree().paused = false
	if interval == 0:
		await _steps(360)
	else:
		await _steps(25)
		_reinforce()
		await _steps(90)
	var game_hz: int = Engine.physics_ticks_per_second # 加速前的步率，决定游戏内两波的距离。
	if int(args[4]) == MainGameManager.BATTLE_FAST_FORWARD_MULTIPLIER:
		assert(_game._toggle_battle_speed())
	assert(is_equal_approx(Engine.time_scale, float(args[4])))
	await _steps(24)
	var hz: int = Engine.physics_ticks_per_second # 正式倍速依旧以每游戏秒六十步结算。
	var steps: int = roundi(float(args[1]) * hz) # 目标窗口的确定步数。
	var environment := {"engine": Engine.get_version_info().string, "adapter": RenderingServer.get_video_adapter_name(),
		"viewport": str(get_tree().root.size), "physics_hz": hz, "speed": Engine.time_scale,
		"fixed": args[5] == "fixed", "seed": BATTLE_SEED, "wave_interval": interval,
		"display_hp": Global.config_service.display_zombie_HP_label, "project_timing": use_project_timing,
		"max_fps": Engine.max_fps, "vsync": DisplayServer.window_get_vsync_mode(),
		"renderer": ProjectSettings.get_setting("rendering/renderer/rendering_method")} # 只汇总同条件样本。
	_shots = 0
	_peak = 0
	var before: PackedInt64Array = _hp_vector() # 无监听的逐目标实扣基准。
	var start: int = Time.get_ticks_usec() # 与物理步数独立的墙钟。
	var first: int = Engine.get_physics_frames() # 捕获真实补步数量。
	_measure_frames = true
	get_tree().process_frame.connect(_measure_frame)
	var waves: Dictionary = {} # 定点模式不额外采集即时存活数。
	if interval == 0:
		await _steps(steps)
	else:
		waves = await _sample_waves(steps, interval * game_hz, before)
	_measure_frames = false
	get_tree().process_frame.disconnect(_measure_frame)
	var elapsed: float = (Time.get_ticks_usec() - start) / 1000.0 # 实际经过毫秒。
	var advanced: int = Engine.get_physics_frames() - first # 全部物理步。
	var losses: PackedInt64Array = _hp_vector() # 逐目标扣血，保留原生成顺序。
	var total: int = 0 # 检查活跃交战。
	for index: int in losses.size(): # 不能仅比较总损血。
		losses[index] = before[index] - losses[index]
		total += losses[index]
	var result: Dictionary = _metrics.finish() # 每一帧的采样窗口在清场前关闭。
	result.merge({"physics_steps": advanced, "wall_ms": elapsed, "loss_vector": Array(losses),
		"damage": total, "balls": _shots, "peak_children": _peak, "enemies": _enemies.size(), "plants": _plants.size()})
	result.merge(waves)
	result.frame_budget = _frame_budget(_metrics._series.frame_ms)
	assert(advanced == steps and total > 0 and _shots > 0 and result.draw_calls.max > 0)
	assert(not environment.fixed or result.frames == steps / int(Engine.time_scale) - 1)
	assert((interval > 0 or _game.zombie_manager.curr_zombie_num == _target_count) and not get_tree().paused)
	assert(_game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME)
	var report := {"mode": _mode(), "environment": environment, "route": _route, "books": Array(_selected_books()),
		"battle": result, "active": _metrics.snapshot(_game)} # 所有状态采样均在计时外。
	_game._reset_battle_speed()
	_game.bullets.child_entered_tree.disconnect(_on_shot)
	var old_game: WeakRef = weakref(_game) # 禁止退出后仍有战场残留。
	_plants.clear()
	_enemies.clear()
	get_tree().current_scene = null
	_game.queue_free()
	_game = null
	for frame: int in 60: # 排空延迟释放和表现队列。
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	assert(old_game.get_ref() == null)
	report.released = _metrics.snapshot(null)
	var output := FileAccess.open(args[0], FileAccess.WRITE) # 单次测量只写一份结果。
	assert(output != null)
	output.store_string(JSON.stringify(report))
	output.close()
	print("BASELINE_PASS ", _mode())
	get_tree().quit(0)
