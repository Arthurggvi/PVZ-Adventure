## 试炼原生战斗策略。真实卡组和装备，独立挑战与结算，不进入主线状态机。
extends BattleModePolicy
class_name DailyTrialBattlePolicy

## 每场每日试炼最多出战的真实卡片数量，包含免槽卡。
const MAX_SELECTED_CARDS: int = 10

## 本次冻结遭遇。
var _plan: DailyTrialEncounterPlan
## 绑定当前档案的事务入口。
var _repo: DailyTrialRepository
## 当日不可变资产包。
var _offer: Dictionary
## 本局原生冒险能力。
var _context: AdventureCombatContext
## 已持久化的唯一入场凭证。
var _attempt: Dictionary = {}
## 场景拥有的运行时。
var _runtime: DailyTrialBattleRuntime
## 原生卡槽容量。
var _capacity: int

## [param plan]、[param repo]、[param offer]、[param state] 和 [param capacity] 由统一入场服务绑定。
func _init(plan: DailyTrialEncounterPlan, repo: DailyTrialRepository, offer: Dictionary, state: AdventureState,
		capacity: int) -> void:
	_plan = plan
	_repo = repo
	_offer = offer.duplicate(true)
	_context = AdventureCombatContext.new(plan.phase, state)
	_capacity = capacity

## 采用原生选卡、冷却、阳光及角色技能。
func uses_native_combat_flow() -> bool:
	return true

## 每位玩家在本次原生选卡中共用同一个实际卡数上限。
func native_card_selection_limit() -> int:
	return MAX_SELECTED_CARDS

## 禁用所有直接写入档案的战场掉落和主线进度。
func allows_profile_rewards() -> bool:
	return false

## 使用统一有效战斗秒，禁止全局倍速。
func allows_battle_speed() -> bool:
	return false

## 交给本场演出暂停规则和普通交战实体一起冻结。
func native_combat_clock() -> NativeModeBattleClock:
	return _runtime._clock if is_instance_valid(_runtime) else null

## 开战时已学角色技能正常可用。
func native_skills_ready_on_start() -> bool:
	return true

## 返回唯一独立冒险战斗快照。
func adventure_context() -> AdventureCombatContext:
	return _context

## [param cards] 为玩家确认的真实卡槽；超限、跨档案或跨日均拒绝启动。
func confirm_native_cards(cards: Array[Card]) -> bool:
	if cards.size() > MAX_SELECTED_CARDS or not _attempt.is_empty() or not _context.is_current():
		return false
	var selection: Dictionary = AdventureBattleAdapter.selection_for(cards, Global.adventure_inventory, _capacity) # 权威 UID 校验。
	if selection.is_empty():
		return false
	_attempt = _repo.begin(_offer, selection.uids)
	if _attempt.is_empty():
		return false
	if not _context.install_selection(selection, cards):
		if not _repo.settle(str(_attempt.id), false, 0).is_empty():
			_attempt.clear()
		return false
	return true

## [param game] 原生管理器初始化完成，首轮预览接管入场镜头，独立运行时随场景销毁。
func prepare_battle(game: MainGameManager) -> void:
	game.camera_2d.uses_trial_preview_handoff = true
	_runtime = DailyTrialBattleRuntime.new()
	_runtime.name = "DailyTrialRuntime"
	_runtime.configure(game, _plan, _repo, _offer, _context)
	game.add_child(_runtime)
	game.zombie_manager.zombie_wave_manager.flag_progress_bar.hide()

## [param game] 正式可种植时开启30秒准备时钟。
func native_battle_started(game: MainGameManager) -> void:
	if not is_instance_valid(_runtime) or _attempt.is_empty() or not _context.is_current():
		game.finish_mode_battle(false)
		return
	_runtime.start(_attempt)

## [param _zombie] 为原生普通敌方创建；准备期及战果锁定后禁止实际出生。
func prepare_enemy_spawn(_zombie: Zombie000Base) -> bool:
	return is_instance_valid(_runtime) and _runtime.admits_enemy()

## [param transport_tier] 为本场援军或技能召出的运输舰等阶，出舱战斗机沿用它。
func transport_fighter_tier(transport_tier: StringName) -> StringName:
	return transport_tier

## [param _game] 为当前战场；胜利必须来自指定真实遭遇死亡。
func can_accept_victory(_game: MainGameManager) -> bool:
	return is_instance_valid(_runtime) and _runtime.has_victory()

## 死亡演出不覆盖已经冻结的胜负。
func allows_defeat_presentation() -> bool:
	return is_instance_valid(_runtime) and _runtime.has_victory()

## 每日试炼唯一正式遭遇的死亡可使用原生终场。
func uses_terminal_boss_presentation() -> bool:
	return true

## [param game] 原生进家失败；迟到信号不能覆盖已锁定胜利。
func request_breach(game: MainGameManager) -> void:
	if is_instance_valid(_runtime):
		_runtime.request_failure()
	else:
		game.finish_mode_battle(false)

## [param victory] 为宿主一次性结束结果。
func finish_battle(_game: MainGameManager, victory: bool) -> void:
	if is_instance_valid(_runtime):
		_runtime.finish(victory)

## [param _game] 当前场景；选卡退出无需奖励，已确认的战斗须完成退出事务。
func request_exit(_game: MainGameManager) -> bool:
	return is_instance_valid(_runtime) and _runtime.request_exit(_attempt)

## [param _game] 离树，解除本局能力和策略引用。
func release_battle(_game: MainGameManager) -> void:
	_context.active = false
	_runtime = null
