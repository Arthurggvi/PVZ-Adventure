## 原生熔炉双Boss/John单招观察入口；自然战斗、真实血量和完整动作信号决定结果。
extends Node
## 复用正式选卡与原生植物/僵尸；combat=true保留真实射击、移动、掉落和Boss援军。
const Stage = preload("res://tests/adventure/joe_acceptance_stage.gd")
## 独立只读观察，不修改产品调度、动作或伤害。
const Observer = preload("res://tests/adventure/furnace_pair_observer.gd")
## --focus只接纳John四招；空值自然观察双Boss各至少两次完整结束。
const JOHN_ACTIONS: Array[StringName] = [&"stomp", &"stellar", &"earthbreaker", &"barrage"]
## 正式入口接纳的当前战场。
var _battle: MainGameManager
## 仅保存本次经工厂登记的角色，死亡与释放仍由生产系统处理。
var _bosses: Array[ZB000Base] = []
## 每个自然帧共用一份观察时钟。
var _observer: Observer = Observer.new()
## 单招名字，空值为双人自动抽招。
var _focus: StringName = &""
## JSON保存路径，默认位于本次隔离user目录。
var _report_path: String = ""
## 游戏秒有限观察上限；另有不受暂停影响的墙钟超时。
var _limit: float = 120.0
## 准备初始阵容后才开始观察，不把初始布阵成本混入技能。
var _observing: bool = false
## 防止正常结束与超时重复关闭。
var _closing: bool = false
## 本入口的真实墙钟起点，仅用于说明超时与自然游戏秒的区别。
var _wall_begin: int = 0

## 入口不代替正式场景；自然钟在生产节点之前更新，状态观察在同帧末尾执行。
func _ready() -> void:
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS; process_priority = -10000
	_wall_begin = Time.get_ticks_usec()
	get_tree().create_timer(240.0, true, false, true).timeout.connect(_timeout)
	_run.call_deferred()

## 返回[param prefix]之后的命令行值，缺省为空。
func _argument(prefix: String) -> String:
	for argument: String in OS.get_cmdline_user_args(): # 只读取本次验收参数。
		if argument.begins_with(prefix): return argument.substr(prefix.length())
	return ""

## 唯一准备步骤是正常初始布阵和生产工厂登场；技能、抽招、死亡全由真实战斗推进。
func _run() -> void:
	assert(DisplayServer.get_name() != "headless" and is_equal_approx(Engine.time_scale, 1.0), "Native graphics and real time required")
	for argument: String in OS.get_cmdline_args(): # 固定帧率离线录片不能冒充真实战斗计时。
		assert(not argument.begins_with("--fixed-fps") and not argument.begins_with("--write-movie"))
	_focus = StringName(_argument("--focus=")); assert(_focus.is_empty() or _focus in JOHN_ACTIONS)
	_report_path = _argument("--report=")
	if _report_path.is_empty(): _report_path = ProjectSettings.globalize_path("user://furnace_pair.json")
	var seconds: String = _argument("--seconds=") # 可缩小观察上限，但不会缩短任何动作。
	if not seconds.is_empty(): _limit = clampf(float(seconds), 30.0, 180.0)
	_observer.report.merge({"subject": "furnace_pair" if _focus.is_empty() else "john_focus", "focus": String(_focus),
		"scope": "native_factory_combat_and_lifecycle_observation", "sampling": "natural_clock_no_seek", "game_seconds_limit": _limit,
		"initial_wave_policy": "Stage suspends ordinary waves; native Boss reinforcements remain active", "time_scale": Engine.time_scale})
	_battle = await Stage.open(self, false, false, true)
	if _closing: return
	_observer.report.frame_options = _frame_options()
	await _plant_protection()
	if _closing: return
	if not _running(): await _end("battle_ended_during_setup"); return
	_observer.configure(_battle)
	var frame: int = Engine.get_process_frames() # 两次工厂调用之间不等待，采用管理器正式配对分路。
	var john: ZB000Base = _battle.zombie_manager.try_create_boss_from_card(CharacterRegistry.ZombieBossType.ZB008John) # 默认原生行末；不手改home/lane。
	assert(is_instance_valid(john)); _bosses.append(john)
	if _focus.is_empty():
		var joe: ZB000Base = _battle.zombie_manager.try_create_boss_from_card(CharacterRegistry.ZombieBossType.ZB009Joe) # 同帧第二名由原生工厂定位第四路。
		assert(is_instance_valid(joe)); _bosses.append(joe)
	_observer.watch(&"john", john)
	if _bosses.size() == 2: _observer.watch(&"joe", _bosses[1])
	_observer.report.factory_same_frame = frame == Engine.get_process_frames()
	_observer.report.factory_spawn_lanes = [john.lane, _bosses[1].lane] if _bosses.size() == 2 else [john.lane]
	if _bosses.size() == 2: assert(john.lane == 1 and _bosses[1].lane == 3)
	_observing = true
	print("FURNACE_PAIR_READY focus=", _focus, " count=", _bosses.size(), " frame=", frame, " tick_us=", Time.get_ticks_usec())
	if not _focus.is_empty():
		await _wait(.75)
		if not _running(): await _end("battle_ended_before_manual_request"); return
		var started: int = Time.get_ticks_usec() # 测公开入口实际返回，不把后台资源等待混入本次调用。
		var accepted: bool = bool(john.call("play_action", _focus)) # 只手动发这一招，之后不接管Runtime。
		var call_ms: float = float(Time.get_ticks_usec() - started) / 1000.0 # 实测同步主线程请求成本。
		var duplicate_rejected: bool = accepted and not bool(john.call("play_action", _focus)) # 同名重入必须真实返回false。
		_observer.manual_request(&"john", _focus, accepted, call_ms, duplicate_rejected)
		if not accepted or not duplicate_rejected: await _end("manual_request_failed"); return
	var settled_at: float = -1.0 # 单招结束后仍观察一秒真实冷却，不让下一次自动抽招混入焦点片。
	while _running() and _observer.clock < _limit:
		await get_tree().process_frame
		if _closing: return
		if _observer.completed(2 if _focus.is_empty() else 1):
			if _focus.is_empty(): await _end("pair_completed_two_each"); return
			if settled_at < 0.0: settled_at = _observer.clock + 1.0
			if _observer.clock >= settled_at: await _end("focus_completed"); return
		if _boss_lost(): await _end("boss_died_before_target"); return
	if not _closing: await _end("game_timeout" if _running() else "battle_ended")

## 仅接明确的本进程帧上限/同步选项；默认沿用实际游戏配置，观察结果不冒充无插桩性能基准。
func _frame_options() -> Dictionary:
	var cap: String = _argument("--frame-cap=") # 零为解除软件上限，空值保留当前值。
	var vsync: String = _argument("--vsync=") # 显式on/off才改变本进程呈现策略。
	var uncapped: bool = "--uncapped" in OS.get_cmdline_user_args() # 与非零显式上限不能冲突。
	assert(cap.is_empty() or (cap.is_valid_int() and int(cap) >= 0))
	assert(vsync.is_empty() or vsync in ["on", "off"])
	assert(not uncapped or cap.is_empty() or int(cap) == 0)
	if uncapped or not cap.is_empty(): Engine.max_fps = 0 if uncapped else int(cap)
	if not vsync.is_empty(): DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync == "on" else DisplayServer.VSYNC_DISABLED)
	return {"requested_cap": cap, "uncapped_requested": uncapped, "requested_vsync": vsync, "frame_cap": Engine.max_fps,
		"vsync_mode": DisplayServer.window_get_vsync_mode(), "performance_claim": false, "profile_viewports_supported": false,
		"profile_viewports_requested": "--profile-viewports" in OS.get_cmdline_user_args()}

## 只按生产初始布阵接口增加16株原生坚果；不补假血量、不授予免疫、不复活被毁植物。
func _plant_protection() -> void:
	var placed: Array[Dictionary] = [] # 真实种植结果和初始生命写入证据。
	for row: int in range(4): # 同一四路正式棋盘。
		for column: int in [2, 4, 6, 7]: # 保护前场射手并给持续援军留下真实啃食时间。
			var cell: PlantCell = _battle.board.cell_at(Vector2i(row, column)) # 不替换已有生产占位。
			if cell == null or not cell.living_plants().is_empty(): continue
			var plant: Plant000Base = cell.create_plant(CharacterRegistry.PlantType.P004WallNut, false, false, false, false, null, PlantCell.PlacementOrigin.LevelSetup) # 原生坚果场景、伤害和死亡。
			assert(is_instance_valid(plant) and not plant.is_show)
			placed.append({"id": plant.get_instance_id(), "cell": [row, column], "hp": plant.hp_component.curr_hp, "max_hp": plant.hp_component.max_hp})
			await get_tree().process_frame
			if _closing or not _battle.zombie_manager.is_game_running(): return
	_observer.report.initial_wallnuts = placed

## [param delta]只推进观察钟；游戏暂停或胜负结束时不替生产节点继续计时。
func _process(delta: float) -> void:
	if _observing and _running() and not get_tree().paused: _observer.advance(delta)

## 当前正式战斗是否还存在且运行，不根据画面或植物数量猜测胜负。
func _running() -> bool:
	return not _closing and is_instance_valid(_battle) and is_instance_valid(_battle.zombie_manager) and _battle.zombie_manager.is_game_running()

## 原生死亡或删除可以使目标未完成，报告必须保留这个原因。
func _boss_lost() -> bool:
	for boss: ZB000Base in _bosses: # 仅观察本入口生成的正式角色。
		if not is_instance_valid(boss) or boss.is_death or boss.is_queued_for_deletion(): return true
	return false

## [param seconds]只用于短观察间隔，期间真实攻击、移动和援军继续运行。
func _wait(seconds: float) -> void:
	var until: float = _observer.clock + seconds # 与技能记录相同的自然钟。
	while _running() and _observer.clock < until: await get_tree().process_frame

## 墙钟限制独立于暂停和游戏结果，超时先保存已有证据，绝不伪造技能完成。
func _timeout() -> void:
	if _closing: get_tree().quit(2)
	else: _end.call_deferred("wall_timeout")

## [param reason]说明自然结束或未完成原因；保存后走原验收关闭场景，不强行发送finished。
func _end(reason: String) -> void:
	if _closing: return
	_closing = true; _observing = false
	_observer.poll(); _observer.finish(reason)
	var complete: bool = reason in ["pair_completed_two_each", "focus_completed"] # 仅真正收到足够结束信号才达成观察目标。
	_observer.report.observation_complete = complete
	_observer.report.lifecycle_checks_passed = _observer.report.violations.is_empty() and bool(_observer.report.arena_same)
	_observer.report.wall_seconds = float(Time.get_ticks_usec() - _wall_begin) / 1000000.0
	if _report_path.is_empty(): _report_path = ProjectSettings.globalize_path("user://furnace_pair.json")
	assert(DirAccess.make_dir_recursive_absolute(_report_path.get_base_dir()) == OK)
	var output: FileAccess = FileAccess.open(_report_path, FileAccess.WRITE) # 完整观测只写指定JSON，不逐帧刷终端。
	assert(output != null); output.store_string(JSON.stringify(_observer.report, "\t")); output.close()
	var accepted: bool = complete and bool(_observer.report.lifecycle_checks_passed) # 只表示本入口观察目标及生命周期核对，不声称覆盖所有正式关卡。
	print("FURNACE_PAIR_END reason=", reason, " complete=", complete, " lifecycle_ok=", _observer.report.lifecycle_checks_passed, " report=", _report_path)
	_observer.release(); _bosses.clear()
	if is_instance_valid(_battle): await Stage.close(self, _battle)
	get_tree().quit(0 if accepted else 1)
