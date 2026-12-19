## 树脂投手：原版投掷动作，固定地格落点的零伤害松果。
extends Plant000Base

## 原版一级数据表中的攻击周期、首次冷却和 30 FPS 离手帧。
const MIN_PERIOD: float = 2.85
const MAX_PERIOD: float = 3.0
const FIRST_DELAY: float = 1.0
const RELEASE_TIME: float = 20.0 / 30.0
const RETRY_TIME: float = 0.12
## 原版普通地面与离地目标；水下、钻地和拖拽状态仍遵循原生受击限制。
const TARGET_STATES: int = Zombie000Base.E_BeAttackStatusZombie.IsNorm
const Param = Bullet000NormBase.E_InitParasAttr
## 起手到离手之间的目标身份与备用落点。
const Aim = preload("res://scripts/character/plant/lobber_aim.gd")
const ROUND: PackedScene = preload("res://scenes/bullet/sapfling_round.tscn")
const SOUND: AudioStream = preload("res://assets/adventure/plants/sapfling/audio/attack.tres")
const RELOAD: AudioStream = preload("res://assets/adventure/plants/sapfling/audio/reload.tres")
const Field = preload("res://scripts/battle/sapfling_puddle_field.gd")
## 正式转职配方与原生相位储弹共享的专用来源。
const Rules = preload("res://scripts/adventure/research/sapfling_promotion_rules.gd")
const SapShot = preload("res://scripts/bullet/sapfling_shot_context.gd")
## 入树前由目录配置，发射时复制为独立配方。
var _rules := Rules.new()

const RELOAD_TIME: float = 62.0 / 30.0

## 原版甩篮与真实离手帧共享一个局部挂点。
@onready var _release: Marker2D = $Body/BodyCorrect/Release
@onready var _animation: AnimationPlayer = ($AnimComponent as AnimComponentPlayer).animation_player
## 当前冷却与动作的基础游戏秒。
var _cooldown: float = FIRST_DELAY
var _elapsed: float = 0.0
var _attacking: bool = false
var _released: bool = false
var _reloaded: bool = false
## 前摇时记录目标，离手按脚点选格，松果本身不追踪实体。
var _aim: Aim
## 本次动作所属战场。
var _board: BoardRuntime
var _round: int = -1
var _phase: StagePhaseDefinition

## 展示实例只播放源动画，不发弹。
## [param event] 是实际出战卡片的冻结研究事件。
func configure_sapfling_promotion(event: Dictionary) -> void:
	_rules.configure(event)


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
		if not _reloaded and _elapsed >= RELOAD_TIME:
			_reloaded = true
			SoundManager.play_world_sfx(RELOAD, self, _release.global_position, -14.0, 1.0, &"sapfling_reload")
		if _elapsed >= _animation.get_animation(&"attack").length:
			_attacking = false
			_animation.play(&"idle")
		return
	_animation.advance(delta * owner_speed)
	if _cooldown > 0.0:
		return
	var target := _choose_target(game) # 树脂投手必须有真实目标才起手。
	if target == null:
		_cooldown = RETRY_TIME
		return
	_aim = Aim.new(target.lane if target.lane >= 0 else lane, target)
	_elapsed = 0.0
	_released = false
	_reloaded = false
	_attacking = true
	_cooldown = randf_range(MIN_PERIOD, MAX_PERIOD)
	_animation.play(&"attack")
	_animation.seek(0.0, true)
	SoundManager.play_world_sfx(SOUND, self, _release.global_position, -18.0, 1.0, &"sapfling_attack")

## 清除旧战局中的未离手动作。
func _reset_cycle() -> void:
	_cooldown = FIRST_DELAY
	_attacking = false
	_released = false
	_reloaded = false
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

## [param game] 的同排前方真实受击区域；原生投手优先正常僵尸而非次要墓碑。
func _choose_target(game: MainGameManager) -> Character000Base:
	if not phase_allows_aim() or not BattlePhasePolicy.execution_open(game):
		return null
	var facing: float = -1.0 if _release.global_transform.x.x < 0.0 else 1.0
	var best: Character000Base # 最近且具有真实可落地位置的前方目标。
	var distance: float = INF # 横距优先，同距优先本行。
	var lane_distance: int = 999
	var rows: Array[int] = [lane] # 原版只选本行；泥沼使用实际开放行。
	if _rules.row_radius > 0:
		rows.clear()
		for row: int in range(game.zombie_manager.all_zombie_rows.size()):
			if game.zombie_manager.is_lane_open(row):
				rows.append(row)
	for row: int in rows:
		for target: Character000Base in game.plant_target_query.lane_targets(game,row,global_position.x,facing,TARGET_STATES):
			if not target is Zombie000Base or not Field.eligible(target,_rules.vehicle_rate < 1.0):
				continue
			if _rules.row_radius > 0 and not Field.accepts_cell(game.board.nearest_cell(target.global_position,row)):
				continue # 泥沼不把水面或没有实际地面的目标吸附到其他行。
			var next: float = (target.hurt_box_component.global_position.x-global_position.x)*facing # 真实向前距离。
			var delta_lane: int = absi(row-lane)
			if next < distance or (is_equal_approx(next,distance) and delta_lane < lane_distance):
				best=target
				distance=next
				lane_distance=delta_lane
	return best

## [param game] 的原生抛物线发射及学校相位储弹，共用同一个冻结来源。
func _fire(game: MainGameManager) -> void:
	var shot: RepeaterShotContext = SapShot.capture(self,_rules)
	var layer: Node2D = game.bullets
	if shot == null or not is_instance_valid(layer) or layer.is_queued_for_deletion():
		return
	var facing: float = -1.0 if _release.global_transform.x.x < 0.0 else 1.0
	var target := _aim.resolve_target(TARGET_STATES) as Zombie000Base # 树脂额外要求目标仍能接触地面。
	if Field.eligible(target, _rules.vehicle_rate < 1.0):
		_aim.point = target.global_position
		_aim.row = target.lane
	var cells: Array[PlantCell] = game.board.row_cells(_aim.row) # 只在最终行寻找落点。
	if cells.is_empty():
		return
	var desired: Vector2 = _aim.point - Vector2(shot.cell_pitch.x * 0.33 * facing,0.0) # 在目标前方约三分之一格铺设树脂。
	var cell: PlantCell
	var best: float = INF
	for candidate: PlantCell in cells:
		if not Field.accepts_cell(candidate):
			continue
		var distance: float = absf(candidate.get_global_rect().get_center().x - desired.x)
		if distance < best:
			cell = candidate
			best = distance
	if cell == null:
		return
	# 固定真实地块，松果不追踪敌人受击框；盘外敌人不吸附到过远地块。
	if best > shot.cell_pitch.x * 1.5:
		return
	var params: Dictionary[Bullet000NormBase.E_InitParasAttr, Variant] = {
		Param.BulletLane: _aim.row,
		Param.Position: layer.to_local(_release.global_position),
		Param.Direction: Vector2(facing, 0.0),
		Param.Enemy: null,
		Param.EnemyGloPos: cell.get_global_rect().get_center(),
		Param.CanAttackZombieState: 0,
		Param.DamageMultiplier: shot.damage_multiplier,
		Param.AttackContext: shot.attack_context,
		Param.AttackSource: shot,
	}
	if not BattlePhasePolicy.execution_open(game):
		if is_instance_valid(battle_phase_policy):
			battle_phase_policy.store_native_projectile(ROUND, params, PhaseAttackPayload.Aim.FIXED)
		return
	var projectile := ROUND.instantiate() as Bullet000ParabolaBase
	projectile.init_bullet(params)
	ProjectileRuntime.attach(layer, projectile)

## 阶段暂停时保留未发动作，禁止向别的棋盘补发。
func phase_holds_animation() -> bool:
	return _attacking and not phase_allows_attack()
