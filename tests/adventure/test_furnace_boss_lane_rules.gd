## 两位熔炉Boss的第一行开放验收；使用真实棋盘、工厂、换行和完整重力动作。
extends Node

## 复用隔离存档、正式选卡和场景退出，不另造战场。
const Stage = preload("res://tests/adventure/joe_acceptance_stage.gd")
## 有界原生状态观察，所有动作时间只读。
const Checks = preload("res://tests/adventure/furnace_boss_lane_checks.gd")
## 工厂显式请求第一行的第十列，仍使用零起始地址。
const SPAWN_COLUMN: int = 9
## 唯一坚果位于第一行第四列；第二行同列保持为空。
const PLANT_COLUMN: int = 3
## 本次正式战场，由Stage正常关闭。
var _battle: MainGameManager
## 仍由本入口负责清理的正式Boss，不保留已释放对象。
var _actors: Array[ZB000Base] = []
## 单次检查器，不持有其他关卡的资源。
var _checks: Checks = Checks.new()
## 单次JSON证据路径，默认在隔离用户目录。
var _report_path: String = ""
## 超时使用墙钟，不能被动作准备或暂停绕过。
var _deadline: int = 0
## 正常结束与超时共享幂等清理。
var _closing: bool = false

## 仅允许原生图形和自然时钟；不使用seek、MovieMaker或固定模拟步长。
func _ready() -> void:
	get_tree().current_scene = null; process_mode = Node.PROCESS_MODE_ALWAYS
	for argument: String in OS.get_cmdline_user_args(): # 唯一入口参数为证据保存路径。
		if argument.begins_with("--report="): _report_path = argument.trim_prefix("--report=")
	if _report_path.is_empty(): _report_path = ProjectSettings.globalize_path("user://furnace_boss_lane_rules.json")
	_deadline = Time.get_ticks_msec() + 150000
	_run.call_deferred()

## [param _delta]不用于推进动作；墙钟超时只结束验收，不缩短产品时钟。
func _process(_delta: float) -> void:
	if not _closing and _deadline > 0 and Time.get_ticks_msec() >= _deadline:
		_finish.call_deferred("wall_timeout")

## 布置唯一4000HP植物，核验两个原生定位入口，再完整播放约翰撕裂重力。
func _run() -> void:
	_checks.report.engine = Engine.get_version_info(); _checks.report.display = DisplayServer.get_name()
	if not _checks.require(DisplayServer.get_name() != "headless" and is_equal_approx(Engine.time_scale, 1.0), "native_graphics_and_time_required"):
		await _finish("invalid_mode"); return
	for argument: String in OS.get_cmdline_args(): # 本入口结果不冒充离线录片帧率。
		if argument.begins_with("--fixed-fps") or argument.begins_with("--write-movie"):
			await _finish("fixed_time_or_movie_rejected"); return
	_battle = await Stage.open(self, false, false, false)
	if _closing: return
	_checks.game = _battle
	_clear_initial_plants()
	for frame: int in 2: await get_tree().process_frame # 原生铲除先释放正式占格。
	if _closing: return
	var source: PlantCell = _battle.board.cell_at(Vector2i(0, PLANT_COLUMN)) # 原随机目标唯一所在格。
	var plant: Plant000Base = source.create_plant(CharacterRegistry.PlantType.P004WallNut, false, false, false, false, null, PlantCell.PlacementOrigin.LevelSetup) # 使用原生默认4000血量，不改HP。
	if not _checks.require(is_instance_valid(plant), "native_wallnut_creation"):
		await _finish("fixture_failed"); return
	if not _checks.require(plant.hp_component.max_hp == 4000 and plant.hp_component.curr_hp == 4000, "native_wallnut_4000_hp"):
		await _finish("fixture_failed"); return
	_checks.base_control(_battle.zombie_manager.zombie_boss_root.to_local(_battle.board.cell_at(Vector2i(0, SPAWN_COLUMN)).get_spawn_global_position()))
	var john: ZB000Base # 最后保留约翰执行完整真实技能。
	for kind: CharacterRegistry.ZombieBossType in [CharacterRegistry.ZombieBossType.ZB009Joe, CharacterRegistry.ZombieBossType.ZB008John]: # 两个正式注册类型。
		var actor: ZB000Base = await _spawn_case(kind) # 工厂定位及原生换行都不手写最终坐标。
		if _closing: return
		if actor == null: await _finish("factory_or_lane_failed"); return
		if kind == CharacterRegistry.ZombieBossType.ZB008John: john = actor
		else:
			_actors.erase(actor); actor.queue_free()
			for frame: int in 2: await get_tree().process_frame # 乔完成定位验收后先退出，避免重叠演员。
	if _closing: return
	_checks.verify_target_pool(john, plant)
	if not _checks.observe_gravity(john, plant, Vector2i(0, PLANT_COLUMN)):
		await _finish("gravity_fixture_failed"); return
	var accepted: bool = bool(john.call("play_action", &"stomp")) # 唯一强制动作仍走生产公开请求，不直接调用结算或改elapsed。
	_checks.report.request = {"accepted": accepted, "duplicate_rejected": accepted and not bool(john.call("play_action", &"stomp"))}
	if not _checks.require(accepted and bool(_checks.report.request.duplicate_rejected), "native_stomp_request"):
		await _finish("action_request_failed"); return
	print("FURNACE_BOSS_LANE_READY natural_gravity=true source_cell=[0,3] center=[0,3]")
	while not _closing and not _checks.done:
		await get_tree().process_frame
		if not _closing and not _battle.zombie_manager.is_game_running():
			await _finish("battle_ended"); return
	if not _closing: await _finish("complete")

## 仅准备专项初始阵容；全部清除走原铲除入口，不留下僵尸可咬的幽灵占位。
func _clear_initial_plants() -> void:
	var seen: Dictionary[int, bool] = {} # 多格或伴生植物只铲一次。
	for cell: PlantCell in _battle.board.cells(): # 不改地块、波次或正式关卡资源。
		for plant: Plant000Base in cell.living_plants(): # 原格内活体快照。
			if seen.has(plant.get_instance_id()): continue
			seen[plant.get_instance_id()] = true; plant.be_shovel_kill()
	_checks.report.fixture_policy = "Stage pauses ordinary waves/shooting/movement; native shovel leaves one default WallNut; only this gate suspends Boss auto requests and untracks its reinforcement owners."

## [param kind]经生产工厂显式第一行出生，再由原生连续换行入口处理目标0，不生成替身。
func _spawn_case(kind: CharacterRegistry.ZombieBossType) -> ZB000Base:
	var manager: ZombieManager = _battle.zombie_manager # 正式管理器和Boss容器。
	var source: PlantCell = _battle.board.cell_at(Vector2i(0, SPAWN_COLUMN)) # 原请求格。
	var destination: PlantCell = source # 请求第一行不再重定向。
	var local_point: Vector2 = manager.zombie_boss_root.to_local(source.get_spawn_global_position()) # 原生工厂接收本地坐标。
	var actor: ZB000Base = manager.try_create_boss_from_card(kind, local_point) # 不手动写入lane或position冒充工厂效果。
	if not _checks.require(is_instance_valid(actor), "native_factory_" + str(kind)): return null
	_actors.append(actor)
	var runtime: Node = actor.get_node_or_null(^"FurnaceBossRuntime") # 本专项手动请求技能，禁止其他随机招式混入。
	if not _checks.require(runtime != null, "native_runtime_present"): return null
	runtime.set_process(false)
	var support: Node = manager.get_node_or_null(^"FurnaceBossReinforcements") # 只撤本测试角色的资格，避免投篮等额外伤害污染HP证据。
	if support != null: support.call("untrack", actor.get_instance_id())
	_checks.spawn(actor, kind, destination)
	var fourth: Vector2 = _battle.board.cell_at(Vector2i(3, SPAWN_COLUMN)).get_spawn_global_position() # 由正式定位接口先放第四行，验证确实发生跨行。
	actor.place_boss_at_spawn(manager, manager.zombie_boss_root.to_local(fourth))
	var before: Vector2 = actor.global_position # 只记录，不手写实际移动结果。
	var home_x: float = actor.boss_home_x # 冻结换行前待机列，不能用修改后的值证明列位。
	actor.boss_target_lane = 0
	var arrived: bool = false # 只有原生advance返回完成才结束这项检查。
	while not _closing and not arrived:
		await get_tree().process_frame
		if _closing: return null
		arrived = actor.advance_boss_lane_change(manager, 450.0 * get_process_delta_time())
	_checks.lane_change(actor, kind, before, home_x)
	return actor

## [param reason]只说明真实退出原因；先记录完整检查，再解除监听并沿Stage关闭原生场景。
func _finish(reason: String) -> void:
	if _closing: return
	_closing = true
	_checks.finish(reason)
	var passed: bool = bool(_checks.report.passed) # 只由所有真实检查和完整动作完成共同决定。
	DirAccess.make_dir_recursive_absolute(_report_path.get_base_dir())
	var output: FileAccess = FileAccess.open(_report_path, FileAccess.WRITE) # 只写隔离JSON，不修改任何生产资源。
	if output != null: output.store_string(JSON.stringify(_checks.report, "\t")); output.close()
	else: passed = false; push_error("Cannot save lane acceptance report: " + _report_path)
	_checks.release()
	for actor: ZB000Base in _actors: # 结束验收只回收自己创建的Boss。
		if is_instance_valid(actor): actor.queue_free()
	_actors.clear()
	if is_instance_valid(_battle):
		await Stage.close(self, _battle)
	_battle = null
	print("FURNACE_BOSS_LANE_RULES_COMPLETE passed=", passed, " reason=", reason, " report=", _report_path)
	get_tree().quit(0 if passed else 1)
