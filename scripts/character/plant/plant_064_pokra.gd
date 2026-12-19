## 尖刺秋葵：逐步加速的1/2/3/4次戳刺，随后贯穿终结弹及三秒休息。
## 原版姿态、命中帧和机械时钟共用同一源时间轴。
extends Plant000Base

const Query = preload("res://scripts/battle/plant_target_query.gd")
const Plan = preload("res://scripts/battle/plant_attack_plan.gd")
const Hit = preload("res://scripts/battle/projectiles/combat/projectile_hit_transaction.gd")
const Art = preload("res://scripts/character/plant/pokra_hit_art.gd")
const Anchor = preload("res://scripts/battle/imported_impact_anchor.gd")
const Param = Bullet000NormBase.E_InitParasAttr
const SPIKE: PackedScene = preload("res://scenes/bullet/pokra_spike_round.tscn")
const START: AudioStream = preload("res://assets/adventure/plants/pokra/audio/start.tres")
const FAST_START: AudioStream = preload("res://assets/adventure/plants/pokra/audio/start_fast.tres")
const JAB: AudioStream = preload("res://assets/adventure/plants/pokra/audio/jab.tres")
const FIRE: AudioStream = preload("res://assets/adventure/plants/pokra/audio/fire.tres")
const DAMAGE: int = 25
const TARGET_STATES: int = Zombie000Base.E_BeAttackStatusZombie.IsNorm
const ATTACK_REACH: float = 2.0
const REST_SECONDS: float = 3.0
const ACTIONS: Array[StringName] = [&"combo1",&"combo2",&"combo3",&"combo4",&"attack3"]
const DURATIONS: Array[float] = [0.9,0.8,0.7,0.6,0.5]
## 构建器保留原始 use_hit 与 use_action 的时间；重复源循环追加对应事件。
const EVENTS: Array = [[8],[8,18],[8,18,30],[8,18,30,40],[18]]
const SOURCE_FPS: float = 30.0

@onready var _visual: Node2D = $Body/BodyCorrect/PokraVisual
@onready var _animation: AnimationPlayer = ($AnimComponent as AnimComponentPlayer).animation_player
var _stage: int = 0
var _clock: float = 0.0
var _cursor: int = 0
var _rest: float = 0.0
var _retry: float = 0.0
var _playing: bool = false
var _board: BoardRuntime
var _round: int = -1
var _phase: StagePhaseDefinition

func _ready() -> void:
	super()
	_animation.play(&"idle")
	var battle: bool = character_init_type == E_CharacterInitType.IsNorm
	set_physics_process(battle)
	if battle:
		_animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL

## [param delta] 同步原生攻速、动作暂停及冷却；没有独立延迟命中任务。
func _physics_process(delta: float) -> void:
	var game: MainGameManager = _active_game()
	if game == null:
		return
	var phase: StagePhaseDefinition = AdventureSession.get_active_phase(game.game_para)
	if game.board != _board or game.curr_game_round != _round or phase != _phase:
		_board = game.board
		_round = game.curr_game_round
		_phase = phase
		_stage = 0
		_clock = 0.0
		_cursor = 0
		_rest = 0.0
		_retry = 0.0
		_playing = false
		_animation.play(&"idle")
	var intrinsic: float = speed_factor_product()
	var step: float = delta * intrinsic * character_skill_attack_rate
	if not is_finite(step) or step <= 0.0:
		return
	_animation.speed_scale = 1.0
	if _rest > 0.0:
		_rest = maxf(0.0,_rest-step)
		_animation.advance(delta*intrinsic)
		return
	if not _playing:
		_retry = maxf(0.0,_retry-step)
		if _retry > 0.0:
			_animation.advance(delta*intrinsic)
			return
		if _stage < 4 and _targets(game).is_empty():
			_retry = 0.1
			_animation.advance(delta*intrinsic)
			return
		_clock = 0.0
		_cursor = 0
		_playing = true
		_animation.play(ACTIONS[_stage])
		_animation.seek(0.0,true)
		# 起手音源比终结弹轻约 20 dB，连刺时仍须让出命中声。
		var windup: AudioStream = FIRE if _stage == 4 else (START if _stage == 0 else FAST_START) # 对应本段原始音源。
		var gain_db: float = -5.0 if _stage == 4 else (8.0 if _stage == 0 else 5.0) # 终结弹、首段、加速段的增益。
		SoundManager.play_world_sfx(windup, self, global_position, gain_db, 0.8, &"pokra_windup")
	_clock = minf(DURATIONS[_stage],_clock+step)
	var source_time: float = _clock / DURATIONS[_stage] * _animation.get_animation(ACTIONS[_stage]).length
	_animation.seek(source_time,true)
	var events: Array = EVENTS[_stage]
	while _cursor < events.size() and source_time + 0.00001 >= float(events[_cursor])/SOURCE_FPS:
		_cursor += 1 # 消费原始动作事件后才分派真实伤害；避免信号重入。
		if _stage == 4:
			_fire(game)
		else:
			_jab(game)
		if is_death or is_queued_for_deletion() or game != Global.main_game:
			return
	if _clock >= DURATIONS[_stage]:
		_playing = false
		_stage += 1
		_animation.play(&"idle")
		if _stage == ACTIONS.size():
			_stage = 0
			_rest = REST_SECONDS

func _active_game() -> MainGameManager:
	if is_death or is_queued_for_deletion() or is_sleeping or is_cold_frozen() or is_activity_blocked() \
			or get_tree().paused or not phase_allows_attack() or not is_instance_valid(plant_cell):
		return null
	var game: MainGameManager = Global.main_game
	if not is_instance_valid(game) or game.is_queued_for_deletion() or not game.is_ancestor_of(self) \
			or game.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME or game.board == null \
			or plant_cell.board != game.board or not is_instance_valid(game.zombie_manager) \
			or not game.zombie_manager.is_lane_open(lane) or not BattlePhasePolicy.execution_open(game):
		return null
	return game

func _facing() -> float:
	return -1.0 if _visual.global_transform.x.x < 0.0 else 1.0

## 近战每次真实出手重查当前同排两格范围，地形遮挡截断。
func _targets(game: MainGameManager) -> Array[Character000Base]:
	var result: Array[Character000Base] = []
	if not phase_allows_aim():
		return result
	var facing: float = _facing()
	var origin: Vector2 = global_position
	var width: float = game.board.local_pitch(plant_cell).x
	for target: Character000Base in game.plant_target_query.lane_targets(game,lane,origin.x,facing,TARGET_STATES,width*ATTACK_REACH):
		var rect: Rect2 = Query.bounds(target)
		var start: Vector2 = _visual.to_global(Vector2(10,-45))
		var finish := Vector2(clampf(start.x,rect.position.x,rect.end.x),clampf(start.y,rect.position.y,rect.end.y))
		if not AttackPath.first_contact(game,start,finish,lane,AttackInteraction.blocking_mask(AttackInteraction.Kind.DIRECT,true)).is_finite():
			result.append(target)
	return result

## 每次戳刺覆盖全部实际合格敌人，共用当次代伤去重账本；下一刺重新建立一次结算。
func _jab(game: MainGameManager) -> void:
	var shot: RepeaterShotContext = RepeaterShotContext.from_plant(self)
	if shot == null:
		return
	var targets: Array[Character000Base] = _targets(game)
	SoundManager.play_world_sfx(JAB, self, global_position, -2.0, 0.65, &"pokra_jab")
	var scope: CombatHitScope = CombatHitScope.for_area()
	scope.attacker_id = shot.source_id
	for enemy: Character000Base in targets:
		if not shot.is_active() or not Query.eligible(enemy,TARGET_STATES):
			continue
		var point: Vector2 = Anchor.melee_contact(enemy,_visual.to_global(Vector2(0,-34)),_facing())
		var damage: int = roundi(DAMAGE*shot.damage_multiplier)
		var context: PlantAttackContext = shot.attack_context
		if context != null:
			damage = context.damage_for_hit(damage,enemy)
		if damage <= 0:
			continue
		var reward: int = context.reward_frame_for_hit(damage) if context != null else -1
		var receipt: Dictionary = {}
		var casualty: Character000Base
		if enemy is Zombie000Base:
			casualty = Hit.apply_zombie_damage(enemy,damage,BulletRegistry.AttackMode.Norm,false,context.armor_multiplier if context != null else 1.0,Vector2i(0,-1),receipt,scope)
		else:
			enemy.be_attacked_bullet(damage,BulletRegistry.AttackMode.Norm,true,false,0,-1,receipt,scope)
			casualty = receipt.get("casualty") as Character000Base
		if context != null:
			context.resolve_hit_kill(casualty,reward)
		if receipt.get("duplicate_hit",false) or int(receipt.get("actual_loss",0)) <= 0:
			continue
		var recipient := receipt.get("recipient",enemy) as Character000Base
		if is_instance_valid(recipient):
			Art.play(game,recipient,_facing(),_stage>=2,point)
			AdventurePlantNegativeEffects.apply(recipient,AdventurePlantNegativeEffects.Kind.STALL,shot.source_id,2.0,0.0,{"battle":shot})

## 终结刺弹独立于母株生命周期，真实贯穿并按每个命中回执登记三秒迟缓。
func _fire(game: MainGameManager) -> void:
	var shot: RepeaterShotContext = RepeaterShotContext.from_plant(self)
	var layer: Node2D = game.bullets
	if shot == null or not is_instance_valid(layer) or layer.is_queued_for_deletion():
		return
	var origin: Vector2 = _visual.to_global(Vector2(81.8,-58.1))
	var facing: float = _facing()
	var forward := Vector2(facing,0)
	var rail = Plan.lane_rail(game,lane,lane,origin,forward,origin.y,TARGET_STATES,phase_allows_aim())
	var start: Vector2 = layer.to_local(origin)
	var params: Dictionary[Bullet000NormBase.E_InitParasAttr,Variant] = {
		Param.BulletLane:lane,Param.Position:start,
		Param.Direction:(layer.to_local(origin+forward)-start).normalized(),
		Param.CanAttackZombieState:TARGET_STATES,Param.DamageMultiplier:shot.damage_multiplier,
		Param.AttackContext:shot.attack_context,Param.AttackSource:shot,
	}
	var projectile := SPIKE.instantiate() as BulletLinear000Base
	projectile.init_bullet(params)
	ProjectileRuntime.attach(layer,projectile)
	if is_instance_valid(projectile) and is_finite(rail.entry_y):
		projectile.change_y(rail.entry_y)

func phase_holds_animation() -> bool:
	return _playing and not phase_allows_attack()
