## 火鸡投手：原版投掷动作与正常投手弹道，落地生成独立友军。
extends Plant000Base

## 原版一级数据表中的攻击周期、首次冷却和 30 FPS 离手帧。
const MIN_PERIOD: float = 5.0
const MAX_PERIOD: float = 5.0
const FIRST_DELAY: float = 1.0
const RELEASE_TIME: float = 20.0 / 30.0
const RETRY_TIME: float = 0.12
## 原版普通地面与离地目标；水下、钻地和拖拽状态仍遵循原生受击限制。
const TARGET_STATES: int = Zombie000Base.E_BeAttackStatusZombie.IsNorm
const Param = Bullet000NormBase.E_InitParasAttr
## 起手到离手之间的目标身份与备用落点。
const Aim = preload("res://scripts/character/plant/lobber_aim.gd")
## 同一轮共用离手快照，每只火鸡独立抽取防具。
const TurkeyShot = preload("res://scripts/bullet/turkeypult_shot.gd")
const ROUND: PackedScene = preload("res://scenes/bullet/turkeypult_round.tscn")
const SOUND: AudioStream = preload("res://assets/adventure/plants/turkeypult/audio/attack.tres")

## 原版甩篮与真实离手帧共享一个局部挂点。
@onready var _release: Marker2D = $Body/BodyCorrect/Release
@onready var _animation: AnimationPlayer = ($AnimComponent as AnimComponentPlayer).animation_player
## 当前冷却与动作的基础游戏秒。
var _cooldown: float = FIRST_DELAY
var _elapsed: float = 0.0
var _attacking: bool = false
var _released: bool = false
## 只在投掷前摇期间保留，离手后交给原生弹道追踪。
var _aim: Aim
## 本次动作所属战场。
var _board: BoardRuntime
var _round: int = -1
var _phase: StagePhaseDefinition
## 只保存本卡已选的转职事件，重复派发不会累乘。
var _promotions: Dictionary = {}

## [param event] 来自已验证的本卡转职链。后续发射只读取选择，不改写书目。
func configure_turkey_promotion(event: Dictionary) -> void:
	_promotions[event.kind] = event

## 展示实例只播放源动画，不发弹。
func _ready() -> void:
	super()
	_animation.play(&"idle")
	var battle: bool = character_init_type == E_CharacterInitType.IsNorm
	set_physics_process(battle)
	if battle:
		_animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL

## [param delta] 推进同一投掷动作和冷却时钟。
func _physics_process(delta: float) -> void:
	var game: MainGameManager = _active_game()
	if game == null:
		return
	var phase: StagePhaseDefinition = AdventureSession.get_active_phase(game.game_para)
	if game.board != _board or game.curr_game_round != _round or phase != _phase:
		_board = game.board
		_round = game.curr_game_round
		_phase = phase
		_reset_cycle()
	var owner_speed: float = speed_factor_product()
	var step: float = delta * owner_speed * character_skill_attack_rate
	if not is_finite(step) or step <= 0.0:
		return
	_cooldown = maxf(0.0, _cooldown - step)
	_animation.speed_scale = 1.0
	if _attacking:
		_elapsed += step
		_animation.seek(minf(_elapsed, _animation.get_animation(&"attack").length), true)
		if not _released and _elapsed >= RELEASE_TIME:
			_released = true
			_fire(game)
			_aim = null
		if _elapsed >= _animation.get_animation(&"attack").length:
			_attacking = false
			_animation.play(&"idle")
		return
	_animation.advance(delta * owner_speed)
	if _cooldown > 0.0:
		return
	var blind: bool = is_instance_valid(battle_phase_policy) and battle_phase_policy.allows_unbound_actor_charge(self) # 无目标储弹由相位决定。
	var target: Character000Base = null if blind else _choose_target(game, lane) # 本行仍决定是否起手。
	if not blind and target == null:
		_cooldown = RETRY_TIME
		return
	var row: int = target.lane if target != null and target.lane >= 0 else lane # 储弹和无行目标沿用本行。
	_aim = Aim.new(row, target, global_position)
	_elapsed = 0.0
	_released = false
	_attacking = true
	_cooldown = randf_range(MIN_PERIOD, MAX_PERIOD)
	_animation.play(&"attack")
	_animation.seek(0.0, true)
	SoundManager.play_world_sfx(SOUND, self, _release.global_position, 4.0, 1.0, &"turkeypult_attack")

## 清除旧战局中的未离手动作。
func _reset_cycle() -> void:
	_cooldown = FIRST_DELAY
	_attacking = false
	_released = false
	_aim = null
	_elapsed = 0.0
	_animation.play(&"idle")

## 核对当前战场、地块和状态，展示、死亡、停战、眩晕不执行。
func _active_game() -> MainGameManager:
	if is_death or is_queued_for_deletion() or is_sleeping or is_cold_frozen() or is_activity_blocked() \
			or get_tree().paused or not phase_allows_attack() or not is_instance_valid(plant_cell):
		return null
	var game: MainGameManager = Global.main_game
	if not is_instance_valid(game) or game.is_queued_for_deletion() or not game.is_ancestor_of(self) \
			or game.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME \
			or game.board == null or plant_cell.board != game.board or not is_instance_valid(game.zombie_manager) \
			or not game.zombie_manager.is_lane_open(lane):
		return null
	return game

## 查询 [param game] 的 [param row] 行前方真实受击区域，优先正常僵尸而非次要墓碑。
func _choose_target(game: MainGameManager, row: int) -> Character000Base:
	if not phase_allows_aim() or not BattlePhasePolicy.execution_open(game):
		return null
	var facing: float = -1.0 if _release.global_transform.x.x < 0.0 else 1.0
	var best: Character000Base
	var best_rank: int = 99
	var distance: float = INF
	for target: Character000Base in game.plant_target_query.lane_targets(game, row, global_position.x, facing, TARGET_STATES):
		var rank: int = 1 if target.is_in_group(&"lobber_secondary_targets") else 0
		var next: float = (target.hurt_box_component.global_position.x - global_position.x) * facing
		if rank < best_rank or (rank == best_rank and next < distance):
			best = target
			best_rank = rank
			distance = next
	return best

## [param game] 的原生抛物线发射及学校相位储弹，共用同一个冻结来源。
func _fire(game: MainGameManager) -> void:
	var shot := TurkeyShot.new(_promotions) # 三只火鸡共用归属与数值，但不共享生命和防具。
	if RepeaterShotContext.from_plant(self, shot) == null:
		return
	var target := _aim.track(TARGET_STATES) # 原目标失效时仍在起手落点生成友军。
	_launch(shot, _aim, target, 0.0)
	if not shot.army or not shot.is_active():
		return
	var rows: Array[int] = [] # 破损平台、落水行和盘外行不能接收援军。
	for row: int in [lane - 1, lane + 1]: # 以发射者而非移动中的主目标为中心。
		if game.zombie_manager.is_lane_open(row) and not game.board.row_cells(row).is_empty():
			rows.append(row)
	if rows.is_empty():
		return
	for i: int in 2: # 边行的两枚副弹沿略微错开的弧线投向唯一相邻行。
		var row := rows[i % rows.size()] # 正常棋盘上下各一枚。
		var neighbor := _choose_target(game, row) # 相邻行独立锁敌，空行也保留真实投掷。
		var cell := game.board.nearest_cell(_aim.point, row) # 只借用地块几何，不把主目标绑到别行。
		if not is_instance_valid(cell):
			continue
		var landing := cell.get_spawn_global_position() # 空行按主弹横坐标落地，异形盘限制在最近格内。
		var bounds := cell.get_global_rect() # 包含移动平台的实时位移。
		landing.x = clampf(_aim.point.x, bounds.position.x, bounds.end.x)
		_launch(shot, Aim.new(row, neighbor, landing), neighbor, -10.0 if i == 0 else 10.0)

## [param shot] 为本轮快照，[param aim] 保存独立行和落点，[param target] 可以为空。
## [param offset_y] 只错开篮口出射位置，所有弹体仍走同一抛射和相位储弹协议。
func _launch(shot: TurkeyShot, aim: Aim, target: Character000Base, offset_y: float) -> void:
	if not shot.is_active() or not shot.game.zombie_manager.is_lane_open(aim.row):
		return
	var layer: Node2D = shot.game.bullets # 已离场的弹体层不接收新弹。
	if not is_instance_valid(layer) or layer.is_queued_for_deletion():
		return
	var facing: float = -1.0 if _release.global_transform.x.x < 0.0 else 1.0 # 保留镜像投掷方向。
	var params: Dictionary[Bullet000NormBase.E_InitParasAttr, Variant] = { # 每弹独立参数，储弹不会覆盖主弹。
		Param.BulletLane: aim.row,
		Param.Position: layer.to_local(_release.global_position) + Vector2(0.0, offset_y),
		Param.Direction: Vector2(facing, 0.0),
		Param.Enemy: target,
		Param.EnemyGloPos: aim.point,
		Param.CanAttackZombieState: TARGET_STATES,
		Param.DamageMultiplier: shot.damage_multiplier,
		Param.AttackContext: shot.attack_context,
		Param.AttackSource: shot,
	}
	if not BattlePhasePolicy.execution_open(shot.game):
		if is_instance_valid(battle_phase_policy):
			battle_phase_policy.store_native_projectile(ROUND, params, PhaseAttackPayload.Aim.LOB)
		return
	var projectile := ROUND.instantiate() as Bullet000ParabolaBase # 仅实际命中或自然落地时生成一只友军。
	projectile.init_bullet(params)
	ProjectileRuntime.attach(layer, projectile)

## 阶段暂停时保留未发动作，禁止向别的棋盘补发。
func phase_holds_animation() -> bool:
	return _attacking and not phase_allows_attack()
