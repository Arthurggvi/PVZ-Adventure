## 苹果迫击炮：原版同步炮击动作，三行分别锁定单体，使用原生抛射及相位缓冲。
extends Plant000Base

## 6.1.1 一级数值及原 PAM 事件（30 FPS）。
const MIN_PERIOD: float = 1.75
const MAX_PERIOD: float = 2.0
const FIRST_DELAY: float = 1.0
const RETRY_TIME: float = 0.12
const START_CUE: float = 1.0 / 30.0
const FIRE_CUE: float = 23.0 / 30.0
const RELEASE_TIME: float = 24.0 / 30.0
const TARGET_STATES: int = Zombie000Base.E_BeAttackStatusZombie.IsNorm | Zombie000Base.E_BeAttackStatusZombie.IsJump | Zombie000Base.E_BeAttackStatusZombie.IsSky
const Param = Bullet000NormBase.E_InitParasAttr
const Query = preload("res://scripts/battle/plant_target_query.gd")
const Plan = preload("res://scripts/battle/plant_attack_plan.gd")
const ROUND: PackedScene = preload("res://scenes/bullet/applemortar_round.tscn")
## 离手后由齐射快照持有每一行的宝石及其状态参数。
const AppleShot = preload("res://scripts/bullet/applemortar_shot.gd")
## 仅实际装配宝石的炮台需要准备折射材质。
const GemPreparation = preload("res://scripts/fx/bullet_effect/apple_gem_preparation.gd")
const START_SOUND: AudioStream = preload("res://assets/adventure/plants/applemortar/audio/start.tres")
const FIRE_SOUND: AudioStream = preload("res://assets/adventure/plants/applemortar/audio/fire.tres")

## 原版离手前一帧三颗果核中心映射到三处炮口，按上、中、下行排序。
const MUZZLES: Array[Vector2] = [Vector2(-13,-112),Vector2(-8,-91),Vector2(18,-112)]
@onready var _visual: Node2D = $Body/BodyCorrect/AppleMortarVisual
@onready var _animation: AnimationPlayer = ($AnimComponent as AnimComponentPlayer).animation_player

## 每一轮的三个独立射击计划不跨战局保存；起手后允许目标自然失效。
class Aim:
	var row: int
	var offset: int
	var target_ref: WeakRef
	var landing: Vector2

var _plans: Array[Aim] = []
var _cooldown: float = FIRST_DELAY
var _elapsed: float = 0.0
var _attacking: bool = false
var _cue: int = 0
var _board: BoardRuntime
var _round: int = -1
var _phase: StagePhaseDefinition
## 合法转职链每阶只会贡献一种宝石，空位发射普通苹果。
var _gems: Array[Dictionary] = []

## [param event] 来自本株冻结卡牌。重复安装相同分支不改变概率。
func configure_apple_gem(event: Dictionary) -> void:
	if not _gems.has(event):
		_gems.append(event)
		if _gems.size() == 1:
			GemPreparation.request(Global.main_game, event.gem)

func _ready() -> void:
	super()
	_animation.play(&"idle")
	var battle: bool = character_init_type == E_CharacterInitType.IsNorm
	set_physics_process(battle)
	if battle:
		_animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL

## [param delta] 推进唯一动作时钟；减速、攻速与暂停只在此处消费一次。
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
	var intrinsic: float = speed_factor_product()
	var step: float = delta * intrinsic * character_skill_attack_rate
	if not is_finite(step) or step <= 0.0:
		return
	_cooldown = maxf(0.0,_cooldown-step)
	_animation.speed_scale = 1.0
	if _attacking:
		_elapsed += step
		var length: float = _animation.get_animation(&"attack").length
		_animation.seek(minf(_elapsed,length),true)
		# 先消费事件，再执行音频/生成回调，防止同步回调重复离手。
		if _cue == 0 and _elapsed >= START_CUE:
			_cue = 1
			SoundManager.play_world_sfx(START_SOUND, self, _visual.global_position, -7.0, 1.0, &"applemortar_start")
		if _cue == 1 and _elapsed >= FIRE_CUE:
			_cue = 2
			SoundManager.play_world_sfx(FIRE_SOUND, self, _visual.to_global(MUZZLES[1]), -13.0, 1.0, &"applemortar_fire")
		if _cue == 2 and _elapsed >= RELEASE_TIME:
			_cue = 3
			_fire(game)
		if _elapsed >= length:
			_attacking = false
			_plans.clear()
			_animation.play(&"idle")
		return
	_animation.advance(delta * intrinsic)
	if _cooldown > 0.0:
		return
	_plan_volley(game)
	if _plans.is_empty():
		_cooldown = RETRY_TIME
		return
	_attacking = true
	_cue = 0
	_elapsed = 0.0
	_cooldown = randf_range(MIN_PERIOD,MAX_PERIOD)
	_animation.play(&"attack")
	_animation.seek(0.0,true)

func _reset_cycle() -> void:
	_plans.clear()
	_cooldown = FIRST_DELAY
	_elapsed = 0.0
	_cue = 0
	_attacking = false
	_animation.play(&"idle")

## 只允许真实出战、所属当前棋盘的存活实例推进。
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

func _facing() -> float:
	return -1.0 if _visual.global_transform.x.x < 0.0 else 1.0

## 同一逻辑行优先普通敌人，再选择墓碑等次要障碍；不会把普通邻行敌人混成一个全场目标。
func _choose(game: MainGameManager,row: int) -> Character000Base:
	var facing: float = _facing()
	var best: Character000Base
	var priority: int = 99
	var distance: float = INF
	for target: Character000Base in game.plant_target_query.lane_targets(game,row,global_position.x,facing,TARGET_STATES):
		var rank: int = 1 if target.is_in_group(&"lobber_secondary_targets") else 0
		var rect: Rect2 = Query.bounds(target)
		var edge: float = rect.position.x if facing > 0.0 else rect.end.x
		var next: float = maxf(0.0,(edge-global_position.x)*facing)
		if rank < priority or (rank == priority and next < distance):
			best = target
			priority = rank
			distance = next
	return best

## [param game] 的开放邻行最多三个。迷雾允许无目标储弹时，仍按三行独立保存。
func _plan_volley(game: MainGameManager) -> void:
	_plans.clear()
	var blind: bool = is_instance_valid(battle_phase_policy) and battle_phase_policy.allows_unbound_actor_charge(self)
	if not blind and (not phase_allows_aim() or not BattlePhasePolicy.execution_open(game)):
		return
	for offset: int in range(-1,2):
		var row: int = lane + offset
		if not game.zombie_manager.is_lane_open(row):
			continue
		var cells: Array[PlantCell] = game.board.row_cells(row)
		if cells.is_empty():
			continue
		var target: Character000Base = null if blind else _choose(game,row)
		if not blind and target == null:
			continue
		var aim := Aim.new()
		aim.row = row
		aim.offset = offset
		aim.target_ref = weakref(target) if is_instance_valid(target) else null
		aim.landing = target.hurt_box_component.global_position if target != null else cells.back().get_spawn_global_position()
		_plans.append(aim)

## [param game] 离手冻结攻击来源一次，三个实体分别走同一原生碰撞/攻击/过火协议。
func _fire(game: MainGameManager) -> void:
	var source := RepeaterShotContext.from_plant(self, AppleShot.new()) as AppleShot # 三路沿用同一次攻击归属。
	var layer: Node2D = game.bullets
	if source == null or not is_instance_valid(layer) or layer.is_queued_for_deletion():
		return
	var facing: float = _facing()
	for aim: Aim in _plans:
		if not source.is_active() or not game.zombie_manager.is_lane_open(aim.row):
			continue
		var target: Character000Base = aim.target_ref.get_ref() as Character000Base if aim.target_ref != null else null
		if is_instance_valid(target) and Plan.lane_accepts(game,target,aim.row,global_position,facing,TARGET_STATES):
			aim.landing = target.hurt_box_component.global_position
		elif BattlePhasePolicy.execution_open(game):
			target = _choose(game,aim.row)
			if is_instance_valid(target):
				aim.landing = target.hurt_box_component.global_position
		else:
			target = null
		var params: Dictionary[Bullet000NormBase.E_InitParasAttr,Variant] = {
			Param.BulletLane: aim.row,
			Param.Position: layer.to_local(_visual.to_global(MUZZLES[aim.offset+1])),
			Param.Direction: Vector2(facing,0.0),
			Param.Enemy: target,
			Param.EnemyGloPos: aim.landing,
			Param.CanAttackZombieState: TARGET_STATES,
			Param.DamageMultiplier: source.damage_multiplier * source.roll(aim.row, _gems),
			Param.AttackContext: source.attack_context,
			Param.AttackSource: source,
		}
		if not BattlePhasePolicy.execution_open(game):
			if is_instance_valid(battle_phase_policy):
				battle_phase_policy.store_native_projectile(ROUND,params,PhaseAttackPayload.Aim.LOB)
			continue
		var projectile := ROUND.instantiate() as Bullet000ParabolaBase
		projectile.init_bullet(params)
		ProjectileRuntime.attach(layer,projectile)

func phase_holds_animation() -> bool:
	return _attacking and not phase_allows_attack()
