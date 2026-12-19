## 浮光战场离线基线。固定原生种植、射击和混合泳队，输出目录与存档必须由独立运行器提供。
extends Node

## 只引用正式入口和统一的分位数采集器。
const Battle := preload("res://scripts/adventure/sunlit_stream/battle.gd")
## 以相邻呈现帧之间的单调时钟为准。
const Metrics := preload("res://tools/performance/metrics.gd")
## 水客的局部动作随机源单独固定。
const Swimmer := preload("res://scripts/character/zombie/sunlit_stream/swimmer.gd")
## 花叶与战斗各用独立的确定性来源。
const SEED := 20261124
## 同行三个距离，包含原生水上装甲、潜水和所有新增水客。
const CREW := [5, 68, 5, 67, 3, 12, 69, 70, 5, 71, 1, 2, 67, 68, 69]
## 测量期间持有实际战场。
var game: Battle
## 每段单独重置。
var metrics := Metrics.new()
## 稳态时长对应的物理步数。
var ticks := 0
## 同一场中的开阔水面和交战窗口。
var report: Dictionary
## 原生弹体创建次数。
var shots := 0
## 僵尸生命与装备受到的伤害。
var damage := 0

## 首帧后再加入战场，保留当前进程的原生全局服务。
func _ready() -> void:
	get_tree().current_scene = null
	process_mode = PROCESS_MODE_ALWAYS
	_run.call_deferred()

## 只计入 [param node] 中真实挂上的弹体。
func _fired(node: Node) -> void:
	if node is Bullet000Base:
		shots += 1

## [param amount] 是本次扣血。[param _wave] 对手动编队没有自然波次含义。
func _hit(amount: int, _wave: int) -> void:
	damage += amount

## 用实际放置流程叠种五行植物，保持睡莲、接触水面和倒影同时工作。
func _deploy() -> void:
	var line := [2, 1, 8, 1] # 四列全覆盖，避免只有单行交战。
	for row: int in 5: # 每条水路都有原生射手。
		for col: int in line.size(): # 从当前可种的最左列开始。
			var cell := game.board.cell_at(Vector2i(row, col + 2)) # 初始左侧两列在画外。
			for species: int in [17, line[col]]: # 支撑层先于主层。
				var plant := cell.create_plant(species, false, false, false, false, null, PlantCell.PlacementOrigin.LevelSetup) # 原生节点。
				assert(is_instance_valid(plant))
	for i: int in CREW.size(): # 五行分三列下水，按真实伤害减员。
		var enemy := game.zombie_manager.create_skill_zombie(CREW[i], i % 5, 645.0 + floori(i / 5.0) * 102.0, &"base") # 直接走关卡出生工厂。
		assert(is_instance_valid(enemy))
		enemy.signal_zombie_hp_loss.connect(_hit)
		if enemy is Swimmer:
			enemy.dice.seed = SEED + i

## 保留实战负载边界，便于判断分位点能否比较。
func _state() -> Dictionary:
	return {"shots": shots, "damage": damage, "enemies": game.zombie_manager.all_zombies_1d.size(),
		"pads": game.waterline.sunlight_at.size(), "drift": game.waterline.channel.distance,
		"floating": game.stream.drift.bodies.size(), "rain": game.stream.weather.rain}

## [param label] 标识连续窗口，采样期间不回读图像或扫描资源清单。
func _sample(label: String) -> void:
	await get_tree().process_frame
	var start := _state() # 保留初始的真实种植、移速和血量信号。
	var first := Engine.get_physics_frames() # 固定步和自由帧都以模拟时长划窗。
	metrics.begin()
	while Engine.get_physics_frames() - first < ticks:
		await get_tree().process_frame
		metrics.tick()
	var result := metrics.finish() # 本阶段各帧分位值和峰值。
	result.start = start
	result.end = _state()
	result.physics_steps = Engine.get_physics_frames() - first
	assert(result.frames > 0 and result.draw_calls.max > 0 and not get_tree().paused)
	assert(game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME)
	assert(not report.environment.fixed or (result.frames == ticks and result.physics_steps == ticks))
	report[label] = result
	print("BASELINE_SAMPLE ", label, " frames=", result.frames, " p95=", result.frame_ms.p95)

## [param seconds] 以实际游戏时间等待预热，计时窗口不包含强制生成。
func _settle(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

## 预览入口与海图共享真实战场，固定布阵只用于隔离测量，不打开玩家档。
func _run() -> void:
	var args := OS.get_cmdline_user_args() # 输出、每段秒数、帧模式。
	assert(args.size() == 3 and OS.get_user_data_dir().contains("pvz-perf-appdata"))
	assert(DisplayServer.get_name() != "headless" and Global.start_profile_services())
	Global.save_service.stop_autosave()
	var user := "stream-" + str(Time.get_ticks_usec()) # 本进程独立的临时角色。
	assert(Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user())
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	seed(SEED)
	game = load("res://scenes/adventure/sunlit_stream_battle.tscn").instantiate()
	get_tree().root.add_child(game)
	get_tree().current_scene = game
	var creek := game.stream # 在开始演出之前统一固定局内随机源。
	creek.weather.variant = .37
	for branch: Variant in [creek.dragon, creek.fireflies, creek.shower, creek.strider, creek.wildlife, game.waterline.wakes, game.waterline.wakes.props]: # 分支内部仍独立取样。
		branch.dice.seed = SEED
	creek.drift.chance.seed = SEED
	while game.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME:
		await get_tree().process_frame
	game.zombie_manager.zombie_wave_manager.stop_wave_refresh()
	ticks = roundi(float(args[1]) * Engine.physics_ticks_per_second)
	report = {"mode": "stream", "environment": {"engine": Engine.get_version_info().string,
		"adapter": RenderingServer.get_video_adapter_name(), "viewport": str(get_tree().root.size),
		"creek": str(creek.optics.view.size), "compact": creek.compact,
		"physics_hz": Engine.physics_ticks_per_second, "speed": Engine.time_scale, "seed": SEED,
		"fixed": args[2] == "fixed", "max_fps": Engine.max_fps, "vsync": DisplayServer.window_get_vsync_mode(),
		"renderer": ProjectSettings.get_setting("rendering/renderer/rendering_method")}}
	await _settle(1.3)
	await _sample("open_water")
	seed(SEED)
	game.bullets.child_entered_tree.connect(_fired)
	_deploy()
	await _settle(1.2)
	await _sample("swimmers")
	assert(shots > 0 and damage > 0 and report.swimmers.start.pads == 20)
	report.battle = metrics.snapshot(game)
	game.bullets.child_entered_tree.disconnect(_fired)
	var old := weakref(game) as WeakRef # 离场检查不持有战场。
	get_tree().current_scene = null
	game.queue_free()
	game = null
	for frame: int in 60: # 让排队释放及渲染线程完成回收。
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	assert(old.get_ref() == null)
	report.released = metrics.snapshot(null)
	report.released.orphans = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var output := FileAccess.open(args[0], FileAccess.WRITE) # 仅写入本次独立输出目录。
	assert(output != null)
	output.store_string(JSON.stringify(report))
	output.close()
	print("BASELINE_PASS stream")
	get_tree().quit(0)
