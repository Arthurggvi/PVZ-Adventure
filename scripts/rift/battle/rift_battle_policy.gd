## 乱流战斗模式策略；状态由本场运行时持有，不建立额外 Autoload。
extends BattleModePolicy
class_name RiftBattlePolicy

## 肉鸽额外运行时合图显存上限（字节）；不计原始分件，原冒险仍使用原预算。
const SPRITE_ATLAS_BUDGET: int = 8 * 1024 * 1024

## 局内构筑权威。
var _build: RiftBuildState
## 固定遭遇。
var _encounter: RiftEncounterDefinition
## 主题阶段的天气及环境，仅投影视觉。
var _visual_phase: StagePhaseDefinition
## 本战场独占运行时。
var _runtime: RiftBattleRuntime
## 可选房间结算回调，独立单场探针不安装。
var _settlement: Callable
## 新版战果与时长桥；旧单场为空。
var _bridge: RiftRunBattleBridge
## 战斗结束或中断后的来源场景。
var _return_scene: String
## 仅在修改器命令同步申请胜利时允许跳过遭遇判定。
var _cheat_victory_requested: bool = false

## [param build] 独立构筑；[param encounter] 固定阵容；[param visual_phase] 仅用于环境。
## [param settlement] 房间结果提交回调；[param return_scene] 来源场景。
func _init(build: RiftBuildState, encounter: RiftEncounterDefinition, visual_phase: StagePhaseDefinition,
		settlement: Callable = Callable(), return_scene: String = "res://scenes/adventure/wonderland_map.tscn",bridge: RiftRunBattleBridge=null) -> void:
	_build = build
	_encounter = encounter
	_visual_phase = visual_phase
	_settlement = settlement
	_bridge=bridge
	_return_scene = return_scene

## 不创建原生选卡及阳光卡槽。
func uses_native_cards() -> bool:
	return false

## 禁止正式档案掉落、击杀及图鉴进度。
func allows_profile_rewards() -> bool:
	return false

## [param game] 宿主完成初始化后安装独立运行时。
func prepare_battle(game: MainGameManager) -> void:
	if is_instance_valid(game.zombie_manager.periodic_updates):
		game.zombie_manager.periodic_updates.set_atlas_budget(SPRITE_ATLAS_BUDGET)
	game.background_manager.apply_phase_weather(_visual_phase)
	_visual_phase = null # 天气控制器已接管当前环境，不再保留原冒险阶段资源。
	_runtime = RiftBattleRuntime.new()
	_runtime.setup(game, _build, _encounter, _settlement, _return_scene,_bridge)
	game.add_child(_runtime)
## 分帧入场装配复用原生 SceneTransition 的视觉就绪屏障。
func native_entry_visual_ready(_game: MainGameManager) -> bool:
	return is_instance_valid(_runtime) and _runtime._entry_ready

## [param zombie] 统一原生出生回调；不改变冒险或原版角色。
func prepare_enemy_spawn(zombie: Zombie000Base) -> bool:
	return is_instance_valid(_runtime) and _runtime.prepare_enemy_spawn(zombie)

## [param _game] 已绑定的宿主；自然胜利必须完成遭遇，快速胜利仍由宿主一次性锁定。
func can_accept_victory(_game: MainGameManager) -> bool:
	return is_instance_valid(_runtime) and (_cheat_victory_requested or _runtime.can_win())

## 在 [param game] 对应的正式战场中提交快速胜利；备战时无需部署即可进入结算。
## 返回宿主是否接纳本次胜利请求；落盘及重试由正常乱流结算负责。
func request_cheat_victory(game: MainGameManager) -> bool:
	if not PVZCheat.is_open() or _bridge == null or not _bridge.is_formal() \
			or not is_instance_valid(_runtime) or not _runtime.accepts_input():
		return false
	var transition: Node = game.get_node_or_null("SceneTransition") # 离场中的战场不能再提交胜利。
	if transition != null and transition.busy:
		return false
	if game.main_game_progress == MainGameManager.E_MainGameProgress.PREPARE and not game.start_mode_battle():
		return false
	if not AssistedOperation.save("rift.quick_win"):
		return false
	_cheat_victory_requested = true
	var accepted: bool = game.finish_mode_battle(true) # 复用胜负锁、战斗回执与待保存重试。
	_cheat_victory_requested = false
	return accepted

## [param victory] 宿主已锁定结果。
func finish_battle(_game: MainGameManager, victory: bool) -> void:
	if is_instance_valid(_runtime):
		_runtime.finish(victory)

## [param _game] 当前战场；原型不允许重开。
func request_exit(_game: MainGameManager) -> bool:
	return is_instance_valid(_runtime) and _runtime.request_exit()

## [param _game] 正式离树；撤销引用，运行时由场景释放。
func release_battle(_game: MainGameManager) -> void:
	_runtime = null
