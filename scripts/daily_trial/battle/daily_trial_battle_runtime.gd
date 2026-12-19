## 每日试炼战斗生命周期。准备、单次登场、真实击败、独立结算。
extends Node
class_name DailyTrialBattleRuntime

## 每10有效游戏秒掉落50阳光。
const SUPPLY_INTERVAL: float = 10.0
const SUPPLY_VALUE: int = 50
## 原生战场。
var _game: MainGameManager
## 本局独立遭遇计划。
var _plan: DailyTrialEncounterPlan
## 本局能力上下文。
var _context: AdventureCombatContext
## 当前持久挑战凭证。
var _attempt: Dictionary = {}
## 通用有效战斗时钟。
var _clock: NativeModeBattleClock
## 从准备倒计时过渡到强敌登场，只接受本局时钟。
var _warning: DailyTrialWarning
## 是否已提交 Boss 登场请求。
var _boss_started: bool = false
## 本局结果：-1未锁定，0失败，1胜利。
var _result: int = -1
## 下次补给的有效秒数。
var _next_supply: float = SUPPLY_INTERVAL
## 持久结算及结果 UI 所有者。
var _settlement: DailyTrialBattleSettlement
## 等死亡演出的低频轮询。
var _presentation_poll: float = 0.0

## [param game]、[param plan]、[param repo]、[param offer]、[param context] 均为当前战斗所有权。
func configure(game: MainGameManager, plan: DailyTrialEncounterPlan, repo: DailyTrialRepository,
		offer: Dictionary, context: AdventureCombatContext) -> void:
	_game = game
	_plan = plan
	_context = context
	_settlement = DailyTrialBattleSettlement.new(game, repo, offer, plan.spec)

## 注册原生遭遇回调；不在选卡或场景载入期计时。
func _ready() -> void:
	set_process(false)
	_clock = NativeModeBattleClock.new()
	add_child(_clock)
	_clock.advanced.connect(_advance)
	_warning = DailyTrialWarning.new()
	_warning.name = "DailyTrialWarning"
	_game.canvas_layer_ui.add_child(_warning)
	_game.adventure_runtime.mode_boss_defeated.connect(_on_defeated)
	_game.adventure_runtime.mode_boss_exited.connect(_on_exited)
	_game.adventure_runtime.mode_boss_failed.connect(_on_failed)

## [param event] 仅在确认阵容前处理系统返回，走相同的试炼返回事务。
func _unhandled_key_input(event: InputEvent) -> void:
	if _game.main_game_progress != MainGameManager.E_MainGameProgress.CHOOSE_CARD or PVZCheat.is_open() \
			or not event.is_action_pressed(&"ui_cancel") or event.is_echo():
		return
	if _settlement.return_lobby():
		get_viewport().set_input_as_handled()

## [param attempt] 为同档案持久凭证。正式可种植时开启，不触发主线开局。
func start(attempt: Dictionary) -> void:
	_attempt = attempt.duplicate(true)
	_context.active = true
	_warning.begin_preparation(DailyTrialEncounterPlan.PREPARATION_SECONDS)
	_game.adventure_runtime.start_phase()
	_clock.start()

## 已过准备期且未结束，才准许普通敌方出生。
func admits_enemy() -> bool:
	return _boss_started and _result == -1 and _context.is_current()

## [param seconds] 为累计有效秒数；暂停及应用后台不推进。
func _advance(seconds: float) -> void:
	if _result != -1:
		return
	if not _context.is_current():
		request_failure()
		return
	if seconds >= _next_supply:
		_next_supply += SUPPLY_INTERVAL
		_drop_supply()
	var since_arrival: float = seconds - DailyTrialEncounterPlan.PREPARATION_SECONDS # 负值是剩余准备时间，零点仍由战斗时钟决定。
	if since_arrival < 0.0:
		_warning.update_preparation(-since_arrival)
	elif not _boss_started:
		_boss_started = true # 先开放该 Boss 的正常技能召唤，再提交唯一登场请求。
		_game.adventure_runtime.begin_mode_bosses()
		if _result == -1:
			_warning.show_arrival(DailyTrialDisplayText.field(_plan.spec.trial_id, "title", _plan.spec.title))
			if not Global.config_service.optional_rendering_disabled:
				EventBus.push_event(MainGameCamera.SHAKE_EVENT, [Vector2(4.0, 5.0), 0.25])
	else:
		if _warning.visible:
			_warning.update_arrival(since_arrival)
		_game.adventure_runtime.advance_mode_time(since_arrival)

## 使用原生阳光拾取、寿命与下落表现，不直接写阳光余额。
func _drop_supply() -> void:
	var manager: DaySunsManagner = _game.day_suns_manager # 复用本地图原生落点范围。
	var x: float = randf_range(manager.sun_x_min, manager.sun_x_max) # 横向落点。
	var y: float = randf_range(manager.sun_y_min, manager.sun_y_max) # 纵向落点。
	var origin: Vector2 = _game.suns.to_global(Vector2(x, manager.sun_y_ori)) # 世界起点。
	var target: Vector2 = _game.suns.to_global(Vector2(x, y)) # 世界终点。
	BattleSunDrop.spawn_falling(_game, origin, target, SUPPLY_VALUE, maxf(0.1, absf(y - manager.sun_y_ori) / maxf(1.0, manager.sun_y_speed)))

## [param id] 必须是本次唯一遭遇；非登记敌人死亡不算通关。
func _on_defeated(id: StringName) -> void:
	if _boss_started and id == _plan.phase.boss_encounters[0].encounter_id:
		_lock(true)

## [param id] 为实际离场的遭遇，[param reason] 为原生离场原因。
func _on_exited(id: StringName, reason: int) -> void:
	if reason == StageEventDefinition.BossExitReason.DEFEATED:
		_on_defeated(id)
	elif id == _plan.phase.boss_encounters[0].encounter_id:
		request_failure()

## [param _id] 遭遇创建失败，不发奖励。
func _on_failed(_id: StringName) -> void:
	request_failure()

## 仅原生逻辑死亡锁定的结果为胜利。
func has_victory() -> bool:
	return _result == 1

## 外部真实失败事件入口。
func request_failure() -> void:
	_lock(false)

## [param victory] 唯一胜负锁；先禁止后续出怪，再在物理回调外进入宿主结束。
func _lock(victory: bool) -> void:
	if _result != -1 or _attempt.is_empty():
		return
	_result = 1 if victory else 0
	_clock.freeze()
	_warning.clear()
	_context.active = false
	_game.zombie_manager.zombie_wave_manager.stop_wave_refresh()
	_finish_locked.call_deferred()

## 在物理信号结束后清理残敌并触发宿主唯一结算。
func _finish_locked() -> void:
	if not is_instance_valid(_game) or not _game.is_inside_tree():
		return
	if has_victory():
		_game.zombie_manager.clear_enemy_zombies_on_final_defeat()
	_game.finish_mode_battle(has_victory())

## [param victory] 为宿主结束结果；只提交被冻结的挑战凭证。
func finish(victory: bool) -> void:
	if _result == -1:
		_result = 0 # 未收到真实击败信号的宿主结束绝不能发奖。
	_context.active = false
	_clock.freeze()
	_warning.clear()
	_game.adventure_runtime.finish_battle(victory and has_victory())
	NativeModeBattleClosure.freeze_combat(_game)
	_settlement.commit(_attempt, has_victory(), _clock.elapsed_ms())
	if has_victory() and _game.zombie_manager.has_pending_boss_defeat_presentation():
		set_process(true)
	else:
		_settlement.present()

## [param delta] 仅低频等待原生死亡演出，战果与时钟已经冻结。
func _process(delta: float) -> void:
	_presentation_poll += delta
	if _presentation_poll >= 0.1:
		_presentation_poll = 0.0
		if not _game.zombie_manager.has_pending_boss_defeat_presentation():
			set_process(false)
			_settlement.present()

## [param attempt] 为确认选卡后持久凭证；退出不扣次、不发奖。
func request_exit(attempt: Dictionary) -> bool:
	if _result != -1:
		return false
	if attempt.is_empty():
		return _settlement.return_lobby()
	_settlement.record_withdrawal()
	_attempt = attempt.duplicate(true)
	if _game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME:
		_lock(false)
	else:
		_result = 0
		_game.main_game_progress = MainGameManager.E_MainGameProgress.GAME_OVER
		finish(false)
	return true
