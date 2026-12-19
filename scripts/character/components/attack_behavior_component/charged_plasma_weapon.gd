## 蓄能直射组件。挂在 Plant000Base 下面，通过信号和节点路径绑定已有表现。
extends Node2D

## 当前周期的蓄能开始。动画可按 [param seconds] 对齐基础动作时长。
signal charge_started(seconds: float)
## 蓄满进入可持续等待的姿态。
signal charge_ready
## 在开始普攻出手动作时发出。
signal windup_started
## 弹体已进入飞行或交给相位队列时发出。
signal shot_released

## 原生初始化和相位储弹共用的参数键。
const Param = Bullet000NormBase.E_InitParasAttr
## 同排候选及移动平台弹道使用共用棋盘计划。
const Aim = preload("res://scripts/battle/plant_attack_plan.gd")
## 满能后在空场重查的游戏秒数。
const RETRY_SECONDS: float = 0.05
## 6.1.1 原版弹体能接触地面和离地僵尸；潜水和钻地仍由原生受击状态排除。
const TARGET_STATES: int = Zombie000Base.E_BeAttackStatusZombie.IsNorm \
	| Zombie000Base.E_BeAttackStatusZombie.IsJump | Zombie000Base.E_BeAttackStatusZombie.IsSky

## 可清晰区分停止、充能、待发、已经起手和收招。
enum State { INACTIVE, CHARGING, READY, WINDUP, RECOVERY }

## 来自实际动画的世界离手位置。
@export var muzzle: Marker2D
## 同行单体直射的弹体场景。
@export var projectile_scene: PackedScene
## 用户给定的基础档资料中，6.4 秒为基础时间的 80%，据此采用 8 秒。
@export_range(0.01, 60.0, 0.01, "or_greater") var charge_seconds: float = 8.0
## 普攻起手至离手事件的基础动作秒数。
@export_range(0.0, 10.0, 0.01, "or_greater") var windup_seconds: float = 0.0
## 发射后至下一次开始充能的基础动作秒数。
@export_range(0.0, 10.0, 0.01, "or_greater") var recovery_seconds: float = 0.0

## 实际拥有本组件的原生植株；展示实例不会开始战斗时钟。
@onready var _plant: Plant000Base = get_parent() as Plant000Base
## 当前动作状态。
var _state: State = State.INACTIVE
## 当前状态的剩余秒数；待发态用于限制空场索敌频率。
var _remaining: float = 0.0
## 已开始机械周期所属的棋盘，换板时清除未离手动作。
var _board: BoardRuntime
## 已开始机械周期所属的轮次，下一轮不能继承旧起手。
var _round: int = -1
## 普通和噩梦阶段可在同一棋盘内切换，另外保存本次状态归属。
var _phase: StagePhaseDefinition
## 通用角色动作时标。冻结、眩晕及倍速沿用角色信号。
var _plant_speed: float = 1.0

## 可选武器配方：仅提供时长、额外瞄准与整轮离手任务，不接管基础状态机。
var charge_duration_provider: Callable
var extra_aim_provider: Callable
var volley_task_provider: Callable
var _charge_duration: float = 8.0
var _charge_credit: float = 0.0
var _pending_credit: float = 0.0
var _duration_check: float = 0.0


## 展示和无完整绑定的场景不启动战斗。实际出战时只连接本株的时标信号。
func _ready() -> void:
	set_physics_process(false)
	if not is_instance_valid(_plant) or _plant.character_init_type != Character000Base.E_CharacterInitType.IsNorm:
		return
	if not is_instance_valid(muzzle) or projectile_scene == null or not projectile_scene.can_instantiate() \
			or not is_finite(charge_seconds) or charge_seconds <= 0.0:
		push_error("蓄能直射组件需要真实离手点、普通弹和已核实的蓄能时长")
		return
	_plant_speed = _plant.speed_factor_product()
	_plant.signal_update_speed.connect(_update_plant_speed)
	set_physics_process(true)


## [param value] 是角色各动作速度因素的乘积，零表示停止推进本株动作。
func _update_plant_speed(value: float) -> void:
	_plant_speed = value


## [param delta] 是本物理步的游戏秒。一个步骤最多提交一枚真实弹体。
func _physics_process(delta: float) -> void:
	var game: MainGameManager = _active_game() # 同一次状态推进共用实际战局。
	if game == null:
		return
	_sync_round(game)
	if _state == State.CHARGING and charge_duration_provider.is_valid():
		_duration_check -= delta
		if _duration_check <= 0.0:
			_duration_check = 0.2
			var progress: float = charge_progress()
			_charge_duration = _effective_duration()
			_remaining = _charge_duration * (1.0 - progress)
	var scaled: float = delta * _plant_speed * _plant.character_skill_attack_rate # 蓄能和起手服从本株速度。
	_remaining = maxf(0.0, _remaining - (delta if _state == State.READY else scaled))
	if _remaining > 0.0:
		return
	match _state:
		State.CHARGING:
			_state = State.READY
			charge_ready.emit()
			_try_begin_shot(game)
		State.READY:
			_try_begin_shot(game)
		State.WINDUP:
			if not _commit_shot(game):
				_remaining = RETRY_SECONDS
		State.RECOVERY:
			_start_charge()


## 返回 0–1 的充能进度，供绑定的原有显示节点使用。满能等待与起手期间保持 1。
func charge_progress() -> float:
	if _state == State.READY or _state == State.WINDUP:
		return 1.0
	if _state == State.CHARGING:
		return clampf(1.0 - _remaining / _charge_duration, 0.0, 1.0)
	return 0.0


## 返回仍允许本株推进攻击周期的真实战场。停战、冻住及无效地块不推进时钟。
func _active_game() -> MainGameManager:
	if not is_physics_processing() or not is_instance_valid(_plant) or get_parent() != _plant \
			or not is_instance_valid(muzzle) \
			or _plant.is_death or _plant.is_queued_for_deletion() or _plant.is_sleeping \
			or _plant.is_cold_frozen() or _plant.is_activity_blocked() \
			or get_tree().paused or not is_finite(_plant_speed) or _plant_speed <= 0.0:
		return null
	var game: MainGameManager = Global.main_game # 每次重新核对实际战局、棋盘和开放行。
	if not is_instance_valid(game) or game.is_queued_for_deletion() or not game.is_ancestor_of(_plant) \
			or game.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME \
			or not _plant.phase_allows_attack() or not is_instance_valid(_plant.plant_cell) \
			or game.board == null or _plant.plant_cell.board != game.board \
			or not is_instance_valid(game.zombie_manager) or not game.zombie_manager.is_lane_open(_plant.lane):
		return null
	return game


## 首次进入 [param game] 或换轮时重新充能；尚未兑现的旧起手不延续。
func _sync_round(game: MainGameManager) -> void:
	var phase: StagePhaseDefinition = AdventureSession.get_active_phase(game.game_para) # 同轮阶段切换也重开周期。
	if _board == game.board and _round == game.curr_game_round and _phase == phase:
		return
	_board = game.board
	_round = game.curr_game_round
	_phase = phase
	_charge_credit = 0.0
	_pending_credit = 0.0
	_start_charge()


## 重启基础蓄能，将归一化的动画播放时长交给既有表现。
func _start_charge() -> void:
	_state = State.CHARGING
	_charge_duration = _effective_duration()
	_duration_check = 0.2
	_remaining = _charge_duration * (1.0 - _pending_credit)
	_pending_credit = 0.0
	charge_started.emit(_charge_duration)


## 充能时长由单一状态机持有；外部配方只修改基准值。
func _effective_duration() -> float:
	return maxf(0.01, float(charge_duration_provider.call(charge_seconds))) if charge_duration_provider.is_valid() else charge_seconds


## 击杀回充按下一发周期累计，收招中保留尚未开始的充能额度。
func grant_charge_fraction(fraction: float, limit: float) -> void:
	if _active_game() == null or _state not in [State.CHARGING, State.RECOVERY]:
		return
	var grant: float = clampf(fraction, 0.0, maxf(0.0, limit - _charge_credit))
	if _state == State.CHARGING:
		grant = minf(grant, _remaining / _charge_duration)
		_remaining = maxf(0.0, _remaining - grant * _charge_duration)
	else:
		_pending_credit += grant
	_charge_credit += grant


## [param game] 的正式发射要求本行前方有真实目标。明确允许无目标生产的相位使用相位队列。
func _has_launch_permission(game: MainGameManager) -> bool:
	var policy: BattlePhasePolicy = _plant.battle_phase_policy # 废弃学校等场地的原生规则。
	if is_instance_valid(policy) and policy.allows_unbound_actor_charge(_plant):
		return true
	if not _plant.phase_allows_aim() or not BattlePhasePolicy.execution_open(game):
		return false
	if Aim.nearest_in_lane(game, _plant.lane, muzzle.global_position, _facing(), TARGET_STATES) != null:
		return true
	return extra_aim_provider.is_valid() and bool(extra_aim_provider.call(game, muzzle.global_position, Vector2(_facing(), 0.0), TARGET_STATES))


## [param game] 提供实时目标；空场保持满能。有零时长起手的场景在同一物理步发射。
func _try_begin_shot(game: MainGameManager) -> void:
	if not _has_launch_permission(game):
		_remaining = RETRY_SECONDS
		return
	_state = State.WINDUP
	_remaining = windup_seconds
	windup_started.emit()
	if _remaining <= 0.0 and not _commit_shot(game):
		_remaining = RETRY_SECONDS


## 在 [param game] 的原生弹体容器兑现已起手攻击；只有接纳后才进入收招。
func _commit_shot(game: MainGameManager) -> bool:
	var shot: RepeaterShotContext = RepeaterShotContext.from_plant(_plant) # 冻结来源，弹体离手后独立于母株。
	var layer: Node2D = game.bullets # 原生子弹父坐标。
	if shot == null or not is_instance_valid(layer) or layer.is_queued_for_deletion():
		return false
	var origin: Vector2 = muzzle.global_position # 真实离手帧的挂点位置。
	var forward := Vector2(_facing(), 0.0) # 口部朝向，不把子弹变成追踪弹。
	var lane_plan = Aim.lane_rail(game, shot.lane, shot.lane, origin, forward, origin.y, \
		TARGET_STATES, _plant.phase_allows_aim()) # 动态甲板上仅在离手时计算当前行的入轨高度。
	if volley_task_provider.is_valid():
		var task: PhaseCombatTask = volley_task_provider.call(shot, origin, forward, lane_plan.entry_y, projectile_scene)
		if task == null:
			return false
		if not BattlePhasePolicy.execution_open(game):
			var policy: BattlePhasePolicy = _plant.battle_phase_policy
			if not is_instance_valid(policy) or not policy.store_committed_attack(task):
				task.discard()
				return false
			_consume_shot()
		else:
			_consume_shot()
			task.execute()
		shot_released.emit()
		return true
	var start: Vector2 = layer.to_local(origin) # 子弹初始化使用容器局部坐标。
	var direction: Vector2 = (layer.to_local(origin + forward) - start).normalized() # 消除容器变换差异。
	var params: Dictionary[Bullet000NormBase.E_InitParasAttr, Variant] = { # 与相位队列共用的冻结数据。
		Param.BulletLane: shot.lane,
		Param.Position: start,
		Param.Direction: direction,
		Param.CanAttackZombieState: TARGET_STATES,
		Param.DamageMultiplier: shot.damage_multiplier,
		Param.AttackContext: shot.attack_context,
		Param.AttackSource: shot,
	}
	if not BattlePhasePolicy.execution_open(game):
		var policy: BattlePhasePolicy = _plant.battle_phase_policy # 关闭执行窗口时只允许正式储弹。
		if not is_instance_valid(policy) or not policy.store_native_projectile(
				projectile_scene, params, PhaseAttackPayload.Aim.FIXED, lane_plan.entry_y):
			return false
		_consume_shot()
		shot_released.emit()
		return true
	var root: Node = projectile_scene.instantiate() # 错误配置的外部场景保留引用以便释放离树实例。
	var projectile := root as BulletLinear000Base # 沿用正常直线碰撞及原生命中结算。
	if projectile == null:
		if is_instance_valid(root):
			root.free()
		set_physics_process(false)
		push_error("蓄能直射组件的弹体场景必须继承原生直线弹体")
		return false
	projectile.init_bullet(params)
	_consume_shot()
	ProjectileRuntime.attach(layer, projectile)
	if is_instance_valid(projectile) and not projectile.is_queued_for_deletion() and is_finite(lane_plan.entry_y):
		projectile.change_y(lane_plan.entry_y)
	shot_released.emit()
	return true


## 入树及声音等外部回调前先消费该次发射，防止同一动作重复兑现。
func _consume_shot() -> void:
	_state = State.RECOVERY
	_remaining = recovery_seconds
	_charge_credit = 0.0
	_pending_credit = 0.0


## 返回物理世界 X 轴上的前向符号。
func _facing() -> float:
	return -1.0 if muzzle.global_transform.x.x < 0.0 else 1.0
