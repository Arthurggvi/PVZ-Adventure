## 天梯单场生命周期。时钟、普通清场、Boss 逻辑死亡与持久结算不依赖主线会话。
extends Node
class_name LadderBattleRuntime

## 战果冻结仅作用于本局交战实体。
const Closure = preload("res://scripts/battle/native_mode_battle_closure.gd")
## 独立战果提交与切场边界。
const Settlement = preload("res://scripts/ladder/battle/ladder_battle_settlement.gd")
## 战场继续使用与天梯页相同的海雾过渡。
const Chrome = preload("res://scripts/ladder/ui/ladder_panel_skin.gd")

## 所属原生战场。
var _game: MainGameManager
## 冻结的本层配置。
var _plan: LadderEncounterPlan
## 冻结本场战果、提交结算并负责返回天梯。
var _settlement: RefCounted
## 原生战斗能力上下文。
var _context: AdventureCombatContext
## 已扣次的挑战凭证。
var _attempt: Dictionary = {}
## 唯一有效战斗时钟。
var _clock: NativeModeBattleClock
## Boss 连续自然出怪，仅讨伐层创建。
var _continuous: LadderContinuousSpawnDirector
## 本场轻量 HUD 与结果窗。
var _hud: LadderBattleHud
## 是否已提交过十秒登场请求。
var _boss_started: bool = false
## 实际击败的遭遇 ID 集合；不按场上 Boss 数量猜测。
var _defeated: Dictionary[StringName, bool] = {}
## 一次性结果，空串表示仍在战斗。
var _result: String = ""
## 锁定的有效战斗用时。
var _elapsed_ms: int = 0
## 持久化失败时保留的原始完成度，范围 0–1000。
var _completion: int = 0
## 等待死亡演出时仅低频检查，不延迟成绩锁定。
var _presentation_poll: float = 0.0

## 绑定战场 [param game]、楼层 [param plan]、档案仓库 [param repository] 与出战 [param context]。
func configure(game: MainGameManager, plan: LadderEncounterPlan, repository: LadderRepository,
		context: AdventureCombatContext) -> void:
	_game = game
	_plan = plan
	_settlement = Settlement.new(game, repository)
	_context = context

## 初始化本局节点与原生遭遇信号。
func _ready() -> void:
	set_process(false)
	_apply_display_settings(Global.config_service.optional_rendering_disabled)
	Global.config_service.optional_rendering_changed.connect(_apply_display_settings)
	_clock = NativeModeBattleClock.new()
	add_child(_clock)
	_clock.advanced.connect(_advance)
	_hud = LadderBattleHud.new()
	_hud.configure(_plan.floor)
	_game.canvas_layer_ui.add_child(_hud)
	_hud.hide()
	_game.adventure_runtime.mode_boss_defeated.connect(_on_boss_defeated)
	_game.adventure_runtime.mode_boss_exited.connect(_on_boss_exited)
	_game.adventure_runtime.mode_boss_failed.connect(_on_boss_failed)
	if _plan.continuous != null:
		_continuous = LadderContinuousSpawnDirector.new(_game.zombie_manager, _plan.continuous, _plan.floor.number)

## [param disabled] 关闭可选效果时恢复正式遮幕默认材质。
func _apply_display_settings(disabled: bool) -> void:
	Chrome.style_curtain(_game.get_node_or_null("SceneTransition"), disabled)

## [param attempt] 为已成功保存的唯一挑战凭证；可种植时开始计时。
func start(attempt: Dictionary) -> void:
	_attempt = attempt.duplicate(true)
	_context.active = true
	_hud.appear()
	_clock.start()
	_game.adventure_runtime.start_phase()

## [param seconds] 为同一有效时钟；不另设墙钟或伪波次。
func _advance(seconds: float) -> void:
	if not _result.is_empty():
		return
	if not _context.is_current():
		request_failure("interrupted")
		return
	_hud.update_time(_clock.elapsed_ms(), _boss_started)
	if _clock.elapsed_ms() >= int(_attempt.limit_ms):
		request_failure("timeout")
		return
	_game.adventure_runtime.advance_mode_time(seconds)
	if _plan.floor.is_boss():
		if not _boss_started and seconds >= LadderFloorDefinition.BOSS_DELAY_SECONDS:
			_boss_started = true
			_game.adventure_runtime.begin_mode_bosses()
			_continuous.start(seconds)
		_continuous.advance(seconds)
	elif _ordinary_cleared():
		_lock("victory")

## 自然末波真正完成且无敌人、再生、延迟额外配额。
func _ordinary_cleared() -> bool:
	var zombies: ZombieManager = _game.zombie_manager # 原生登记事实。
	var waves: ZombieWaveManager = zombies.zombie_wave_manager # 真实零基波号。
	return zombies.is_end_wave and waves.curr_wave + 1 == _plan.floor.waves \
		and zombies.curr_zombie_num == 0 and not zombies.has_pending_fungal_rebirth() \
		and not _game.adventure_runtime.has_pending_bonus_spawns()

## [param id] 为原生遭遇全部成员的逻辑击败，不等待演出。
func _on_boss_defeated(id: StringName) -> void:
	if not _result.is_empty() or not _boss_started:
		return
	for encounter: BossEncounterDefinition in _plan.phase.boss_encounters:
		if encounter.encounter_id == id:
			_defeated[id] = true
	if _defeated.size() == _plan.phase.boss_encounters.size():
		_lock("victory")

## [param id] 与 [param reason] 来自原生编排器；活着离场不能算击败。
func _on_boss_exited(id: StringName, reason: int) -> void:
	if reason == StageEventDefinition.BossExitReason.DEFEATED:
		_on_boss_defeated(id)
	else:
		request_failure("breach")

## [param _id] 的遭遇无法实例化，不能继续本场。
func _on_boss_failed(_id: StringName) -> void:
	request_failure("interrupted")

## 是否已经锁定真实胜利。
func has_victory() -> bool:
	return _result == "victory"

## [param reason] 为实际失败原因，迟到信号不覆盖已锁定结果。
func request_failure(reason: String) -> void:
	_lock(reason)

## [param result] 为唯一结果。锁定时立即停表、停自然刷怪，再离开物理查询执行宿主结算。
func _lock(result: String) -> void:
	if not _result.is_empty() or _attempt.is_empty():
		return
	_result = result
	_elapsed_ms = _clock.freeze()
	_completion = _progress()
	_context.active = false
	if _continuous != null:
		_continuous.stop()
	_game.zombie_manager.zombie_wave_manager.stop_wave_refresh()
	_finish_locked.call_deferred()

## 等待本次物理回调退出后，进入统一宿主结果锁。
func _finish_locked() -> void:
	if is_instance_valid(_game) and _game.is_inside_tree():
		_game.finish_mode_battle(has_victory())

## 本次失败时可解释的完成度；Boss 不按剩余普通僵尸数量计。
func _progress() -> int:
	if _plan.floor.is_boss():
		return _defeated.size() * 1000 / maxi(1, _plan.floor.bosses.size())
	return clampi((_game.zombie_manager.zombie_wave_manager.curr_wave + 1) * 1000 / _plan.floor.waves, 0, 1000)

## [param victory] 为宿主锁定结果；先存档，再等可选原生死亡演出。
func finish(victory: bool) -> void:
	if _result.is_empty():
		_result = "victory" if victory else "interrupted"
		_elapsed_ms = _clock.freeze()
	_context.active = false
	if _continuous != null:
		_continuous.stop()
	_game.adventure_runtime.finish_battle(victory)
	Closure.freeze_combat(_game) # 不杀死残敌，不中断已登记的 Boss 演出。
	_settlement.commit(_attempt, _result, _elapsed_ms, _completion)
	_hud.hide()
	if victory and _game.zombie_manager.has_pending_boss_defeat_presentation():
		set_process(true)
	else:
		_settlement.present(_result, _elapsed_ms)

## [param delta] 只用于低频检查原生死亡演出完成。
func _process(delta: float) -> void:
	_presentation_poll += delta
	if _presentation_poll < 0.1:
		return
	_presentation_poll = 0.0
	if not _game.zombie_manager.has_pending_boss_defeat_presentation():
		set_process(false)
		_settlement.present(_result, _elapsed_ms)

## 正式开战前直接返回天梯；开战后按放弃锁定战果。
func request_exit() -> bool:
	if not _result.is_empty():
		return false
	if _attempt.is_empty():
		return _settlement.return_to_ladder()
	_lock("abandoned")
	return true

## Native cinematics pause the same effective clock used by the ladder.
func combat_clock() -> NativeModeBattleClock:
	return _clock
