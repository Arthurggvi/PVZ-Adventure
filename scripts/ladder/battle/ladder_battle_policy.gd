## 天梯战斗策略：原生选卡、场景和能力，独立挑战凭证与结算。
extends BattleModePolicy
class_name LadderBattlePolicy

## 本层冻结配置。
var _plan: LadderEncounterPlan
## 绑定真实档案的仓库。
var _repository: LadderRepository
## 本场独立冒险能力快照。
var _context: AdventureCombatContext
## 确认卡组时冻结的选卡材料，正式开战时随扣次一并保存。
var _card_configuration: Dictionary = {}
## 当前已持久化的挑战凭证。
var _attempt: Dictionary = {}
## 场景持有的天梯运行时。
var _runtime: LadderBattleRuntime
## Independent aid and event budgets for this battle only.
const Aid = preload("res://scripts/ladder/battle/ladder_aid_budget.gd")
var _aid: RefCounted
var _event_matches: Dictionary = {}
## 本场原生卡槽容量，包含已购买扩容。
var _capacity: int

## [param plan]、[param repository]、[param state] 与 [param capacity] 在入场时绑定。
func _init(plan: LadderEncounterPlan, repository: LadderRepository, state: AdventureState,
		capacity: int) -> void:
	_plan = plan
	_repository = repository
	_context = AdventureCombatContext.new(plan.phase, state)
	_capacity = capacity

## 沿用真实冒险选卡、阳光与原生开战流程。
func uses_native_combat_flow() -> bool:
	return true

## 不允许任何主线掉落、任务或通关奖励。
func allows_profile_rewards() -> bool:
	return false

## 固定一倍速，保证同层计时口径。
func allows_battle_speed() -> bool:
	return false

## 本场已学习主动技能开场可用，后续仍走原生冷却。
func native_skills_ready_on_start() -> bool:
	return true

## 返回当前模式拥有的唯一原生能力快照。
func adventure_context() -> AdventureCombatContext:
	return _context

## 校验并冻结玩家确认的 [param cards]，保留本场开战时要保存的选卡材料。
func confirm_native_cards(cards: Array[Card]) -> bool:
	if _context.has_selection() or not _context.is_current():
		return false
	var selection: Dictionary = AdventureBattleAdapter.selection_for(cards, Global.adventure_inventory, _capacity) # 按权威库存和槽位预算校验。
	if selection.is_empty() or not _context.install_selection(selection, cards):
		return false
	_card_configuration = ChallengeReceipt.card_configuration(Global.global_game_state.adventure_state, selection.uids)
	return true

## [param game] 是已完成子管理器初始化的原生战场。
func prepare_battle(game: MainGameManager) -> void:
	if _plan.floor.is_boss():
		_aid = Aid.new(game.zombie_manager, _plan.aid_config, _plan.continuous, game.board.extent.x)
		for encounter: BossEncounterDefinition in _plan.phase.boss_encounters:
			encounter.skill_summon_admission = _aid.permits
	_runtime = LadderBattleRuntime.new()
	_runtime.configure(game, _plan, _repository, _context)
	game.add_child(_runtime)
	var cap: int = game.zombie_manager.max_live_enemies # 保留场景更严格的原生容量。
	game.zombie_manager.max_live_enemies = mini(cap, 64) if cap > 0 else 64
	if not _plan.floor.is_boss():
		game.zombie_manager.zombie_wave_manager.zombie_wave_create_manager.set_adventure_seed(_plan.floor.number)
	else:
		game.zombie_manager.zombie_wave_manager.flag_progress_bar.hide()

## [param game] 进入正式可种植阶段。扣次存档成功后开启时钟，失败则终止开战。
func native_battle_started(game: MainGameManager) -> void:
	if not _attempt.is_empty():
		return
	if is_instance_valid(_runtime) and _context.is_current() and not _card_configuration.is_empty():
		_attempt = _repository.begin(_plan.floor.number, _card_configuration)
		_card_configuration.clear()
		if not _attempt.is_empty():
			_runtime.start(_attempt)
			return
	game.finish_mode_battle(false)

## 胜利只接受已由实际遭遇锁定的结果。
func can_accept_victory(_game: MainGameManager) -> bool:
	return is_instance_valid(_runtime) and _runtime.has_victory()

## 已锁定的讨伐胜利仍允许原生死亡演出结束。
func allows_defeat_presentation() -> bool:
	return is_instance_valid(_runtime) and _runtime.has_victory()

## [param game] 的敌人突破防线；已锁定胜利不被迟到信号推翻。
func request_breach(game: MainGameManager) -> void:
	if is_instance_valid(_runtime):
		_runtime.request_failure("breach")
	else:
		game.finish_mode_battle(false)

## [param victory] 是宿主一次性结果锁；持久化交由本局运行时。
func finish_battle(_game: MainGameManager, victory: bool) -> void:
	if is_instance_valid(_runtime):
		_runtime.finish(victory)

## [param _game] 是当前战场；正式开战前离场不扣次，开战后退出按放弃结算。
func request_exit(_game: MainGameManager) -> bool:
	return is_instance_valid(_runtime) and _runtime.request_exit()

## 释放策略与本场运行时的相互引用。
func release_battle(_game: MainGameManager) -> void:
	_context.active = false
	_runtime = null

## All enemy sources, including those without a Boss-specific admission callback, use the factory.
func prepare_enemy_spawn(zombie: Zombie000Base) -> bool:
	return _aid == null or _aid.admit(zombie)

func admit_stage_event(event: StageEventDefinition) -> bool:
	if not _plan.event_limits.has(event.event_id):
		return true
	var used: int = int(_event_matches.get(event.event_id, 0))
	if used >= int(_plan.event_limits[event.event_id]):
		return false
	_event_matches[event.event_id] = used + 1
	return true

func owns_continuous_boss_support() -> bool:
	return _plan.floor.is_boss()

func boss_formation_tier(default_tier: StringName) -> StringName:
	return StringName(_plan.aid_config.get("giant_tier", default_tier))

func reserve_enemy_formation(species: int, tier: StringName, count: int, mandatory: bool) -> int:
	return _aid.reserve(species, tier, count, mandatory) if _aid != null else 0

func release_enemy_formation(token: int) -> void:
	if _aid != null:
		_aid.release(token)

func native_combat_clock() -> NativeModeBattleClock:
	return _runtime.combat_clock() if is_instance_valid(_runtime) else null
