## 魔术菇的普通攻击：双向择一、后方优先。一个机械时钟控制分层动作与真实发射。
extends Plant000Base

## 原生直线弹体参数。
const Param = Bullet000NormBase.E_InitParasAttr
## 同排目标及移动甲板轨道由共用计划解析。
const Aim = preload("res://scripts/battle/plant_attack_plan.gd")
## 转职规则、原生弹工厂和特殊攻击服务。
const Rules = preload("res://scripts/adventure/research/magicshroom_rules.gd")
const Cards = preload("res://scripts/adventure/research/magicshroom_card_factory.gd")
const Tricks = preload("res://scripts/adventure/research/magicshroom_tricks.gd")
const Deferred = preload("res://scripts/battle/phase_deferred_call.gd")
## 特殊攻击在同一机械时钟内逐步消费；没有候选时低频重试。
const TRICK_RECHECK: float = 0.12
## 递归连发沿原动作的两倍播放节奏逐次推进，不进行同步无限循环。
const REPEAT_RATE: float = 2.0
## 原版扑克飞行场景。
const CARD_ROUND: PackedScene = preload("res://scenes/bullet/magicshroom_card_round.tscn")
## 原版攻击音效。
const ATTACK_SOUND: AudioStream = preload("res://assets/adventure/plants/magicshroom/audio/attack.ogg")
## 普攻、追击和戏法共用掷牌声的播放增益，单位 dB。
const ATTACK_DB: float = -6.0
## 资料记录的普通基础攻击周期，单位秒。
const ATTACK_PERIOD: float = 1.4
## 普通攻击的第一处原版 fire 指令，30 FPS。
const RELEASE_TIME: float = 14.0 / 30.0
## 空场不必每个物理帧扫描两次。
const RETRY_TIME: float = 0.10
## 同排普通地面目标；特殊无效受击状态由统一查询过滤。
const TARGET_STATES: int = Zombie000Base.E_BeAttackStatusZombie.IsNorm

## 真实原版分层表现，只有本节点会在攻击时镜像。
@onready var _visual: Node2D = $Body/BodyCorrect/MagicShroomVisual
## 原生动画播放器：战斗时由唯一机械时钟手动推进。
@onready var _animation: AnimationPlayer = ($AnimComponent as AnimComponentPlayer).animation_player
## 从原版第14帧定位的出手点，随动作方向和动态地块移动。
@onready var _muzzle: Marker2D = $Body/BodyCorrect/MagicShroomVisual/Muzzle
## 本次起手的方向相对于原生身体方向；0 表示无攻击。
var _attack_direction: int = 0
## 当前攻击动作已消耗的基础时间，0 为首帧。
var _elapsed: float = 0.0
## 发射凭据只消费一次；不会误将高阶原始 fire 事件作为基础额外子弹。
var _released: bool = false
## 距离下一次起手的基础游戏时间。
var _cooldown: float = 0.0
## 机械周期所属棋盘、轮次和阶段，不允许延迟攻击跨战斗。
var _board: BoardRuntime
var _round: int = -1
var _phase: StagePhaseDefinition
## 出生时冻结的选项与各项攻击次数。
var _rules := Rules.new()
## 下一次连发资格与当前是否为加速连发动作。
var _repeat_pending: bool = false
var _chain_attack: bool = false
## 下次可尝试特殊攻击的有效战斗秒数。
var _trick_retry: float = 0.0

## [param event] 为研究出生事务的单条冻结事件。
func configure_magic_promotion(event: Dictionary) -> void:
	_rules.configure(event)

## 展示态只播放循环待机，不建立攻击事务。
func _ready() -> void:
	super()
	_animation.play(&"idle")
	var battle: bool = character_init_type == E_CharacterInitType.IsNorm # 图鉴、手持预览等不参加战斗。
	set_physics_process(battle)
	if battle:
		_animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL

## [param delta] 由游戏引擎统一处理全局倍速，实际攻速和角色减速各乘一次。
func _physics_process(delta: float) -> void:
	var game: MainGameManager = _active_game() # 只推进真实、有效战场的活动实例。
	if game == null:
		return
	var phase: StagePhaseDefinition = AdventureSession.get_active_phase(game.game_para) # 同场景阶段也有独立身份。
	if game.board != _board or game.curr_game_round != _round or phase != _phase:
		_board = game.board
		_round = game.curr_game_round
		_phase = phase
		_reset_attack()
	var owner_speed: float = speed_factor_product() # 包含原生控制、角色等阶及光环。
	var step: float = delta * owner_speed * character_skill_attack_rate * _rules.attack_rate() # 所有独立攻速只在机械时钟乘一次。
	if _chain_attack:
		step *= REPEAT_RATE
	if step <= 0.0 or not is_finite(step):
		return
	_cooldown = maxf(0.0, _cooldown - step)
	_trick_retry = maxf(0.0,_trick_retry-step)
	if _rules.promoted() and _trick_retry <= 0.0:
		_try_special(game)
	_animation.speed_scale = 1.0 # 手动推进已经使用权威合成速度，禁止二次乘算。
	if _attack_direction != 0:
		_elapsed += step
		_animation.seek(minf(_elapsed, _animation.get_animation(&"attack").length), true)
		if not _released and _elapsed >= RELEASE_TIME:
			_released = true # 在外部生成弹体前先消费凭据，防止同步重入重复发射。
			_fire(game)
		if _elapsed >= _animation.get_animation(&"attack").length:
			_attack_direction = 0
			_chain_attack = false
			_animation.play(&"idle")
		return
	_animation.advance(delta * owner_speed)
	if _cooldown > 0.0:
		return
	var direction: int = _choose_direction(game) # 后方优先；没有目标则只重查，不播放攻击。
	if direction == 0:
		_cooldown = RETRY_TIME
		return
	_chain_attack = _repeat_pending
	_repeat_pending = false
	_attack_direction = direction
	_visual.scale.x = float(direction)
	_elapsed = 0.0
	_released = false
	_cooldown = ATTACK_PERIOD
	_animation.play(&"attack")
	_animation.seek(0.0, true)

## 清除上一轮的未发动作和方向，不影响已经离手的真实投射物。
func _reset_attack() -> void:
	_attack_direction = 0
	_elapsed = 0.0
	_released = false
	_cooldown = 0.0
	_repeat_pending = false
	_chain_attack = false
	_trick_retry = 0.0
	_visual.scale.x = 1.0
	_animation.play(&"idle")

## 同一权威战场的生命周期门禁；休眠、冻住、失能和相位停战都停止时钟。
func _active_game() -> MainGameManager:
	if is_death or is_queued_for_deletion() or is_sleeping or is_cold_frozen() \
			or is_activity_blocked() or get_tree().paused or not phase_allows_attack() \
			or not is_instance_valid(plant_cell):
		return null
	var game: MainGameManager = Global.main_game # 每次核对实体与棋盘、开放行的归属。
	if not is_instance_valid(game) or game.is_queued_for_deletion() or not game.is_ancestor_of(self) \
			or game.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME \
			or game.board == null or plant_cell.board != game.board or not is_instance_valid(game.zombie_manager) \
			or not game.zombie_manager.is_lane_open(lane):
		return null
	return game

## [param game] 为已确认的实际战局。方向相对原本身体朝向，而不是上一发镜像。
func _choose_direction(game: MainGameManager) -> int:
	var front: float = -1.0 if _visual.get_parent().global_transform.x.x < 0.0 else 1.0 # 当前棋盘上本株原生正向。
	if is_instance_valid(battle_phase_policy) and battle_phase_policy.allows_unbound_actor_charge(self):
		return 1
	if not phase_allows_aim() or not BattlePhasePolicy.execution_open(game):
		return 0
	if not _rules.has("magic_diamond") and Aim.nearest_in_lane(game, lane, _visual.global_position, -front, TARGET_STATES) != null:
		return -1
	if Aim.nearest_in_lane(game, lane, _visual.global_position, front, TARGET_STATES) != null:
		return 1
	# 没有本行目标时，仍可由实际装备的附加散射弹道触发普通攻击。
	if battle_extra_projectile_route.is_valid():
		var facing: Vector2 = Vector2(front,0.0)
		var origin: Vector2 = _muzzle.global_position
		origin.x = _visual.global_position.x + absf(origin.x-_visual.global_position.x)*front
		if not (battle_extra_projectile_route.call(origin,facing,TARGET_STATES) as Dictionary).is_empty():
			return 1
	return 0

## [param game] 的同排原生单体弹路由。学校等相位储弹复用公共任务入口。
func _fire(game: MainGameManager) -> void:
	var shot: RepeaterShotContext = RepeaterShotContext.from_plant(self) # 离手即冻结本次攻击倍率和来源。
	var layer: Node2D = game.bullets # 子弹世界空间容器。
	if shot == null or not is_instance_valid(layer) or layer.is_queued_for_deletion():
		return
	var origin: Vector2 = _muzzle.global_position # 真实挂点及方向随原版镜像变换。
	var forward := Vector2(-1.0 if _muzzle.global_transform.x.x < 0.0 else 1.0, 0.0)
	var rail = Aim.lane_rail(game, shot.lane, shot.lane, origin, forward, origin.y, TARGET_STATES, phase_allows_aim()) # 移动甲板使用同一轨道解析。
	if _rules.promoted():
		_fire_promoted(game,shot,origin,forward,rail.entry_y)
		return
	var start: Vector2 = layer.to_local(origin) # 容器局部起点。
	var params: Dictionary[Bullet000NormBase.E_InitParasAttr, Variant] = { # 相位和实时发射使用相同数据。
		Param.BulletLane: shot.lane,
		Param.Position: start,
		Param.Direction: (layer.to_local(origin + forward) - start).normalized(),
		Param.CanAttackZombieState: TARGET_STATES,
		Param.DamageMultiplier: shot.damage_multiplier,
		Param.AttackContext: shot.attack_context,
		Param.AttackSource: shot,
	}
	if not BattlePhasePolicy.execution_open(game):
		if not is_instance_valid(battle_phase_policy) or not battle_phase_policy.store_native_projectile(CARD_ROUND, params, PhaseAttackPayload.Aim.FIXED, rail.entry_y):
			return
	else:
		var projectile := CARD_ROUND.instantiate() as BulletLinear000Base # 同一原生直线碰撞和扣血路径。
		projectile.init_bullet(params)
		ProjectileRuntime.attach(layer, projectile)
		if is_instance_valid(projectile) and not projectile.is_queued_for_deletion() and is_finite(rail.entry_y):
			projectile.change_y(rail.entry_y)
	battle_projectile_volley_released.emit(shot,origin,forward)
	SoundManager.play_world_sfx(ATTACK_SOUND, self, origin, ATTACK_DB, 1.0, &"magicshroom_attack")

## 一轮真实离手冻结全部牌面；迷雾阶段只提交无活动母株依赖的原生任务。
func _fire_promoted(game: MainGameManager, shot: RepeaterShotContext, origin: Vector2, forward: Vector2, entry_y: float) -> void:
	var cards: Array[Rules.SuitPayload] = _rules.draw_volley() # 每枚散射牌独立抽取。
	if not BattlePhasePolicy.execution_open(game):
		if not is_instance_valid(battle_phase_policy) or not battle_phase_policy.store_committed_attack(
				Deferred.capture(Cards.volley.bind(shot,origin,forward,cards,entry_y),cards.size())):
			return
	else:
		Cards.volley(shot,origin,forward,cards,entry_y)
	_rules.note_attack()
	battle_projectile_volley_released.emit(shot,origin,forward)
	if _rules.has("magic_spade") and randf() < Rules.SPADE_REPEAT_CHANCE:
		_repeat_pending = true # 每一次续攻的实际发射再次抽取，不设置连发上限。
		_cooldown = 0.0
	SoundManager.play_world_sfx(ATTACK_SOUND, self, origin, ATTACK_DB, 1.0, &"magicshroom_attack")

## 同一机械时钟消费最多一个已就绪特殊事件；特殊攻击可推进其他技能但不递归调用自己。
func _try_special(game: MainGameManager) -> void:
	var ready: Array[String] = _rules.ready_specials()
	if ready.is_empty():
		return
	_trick_retry = TRICK_RECHECK
	var shot: RepeaterShotContext = RepeaterShotContext.from_plant(self)
	if shot == null:
		return
	var sign_x: float = -1.0 if _visual.get_parent().global_transform.x.x < 0.0 else 1.0
	var forward := Vector2(sign_x,0.0)
	# 当前动画可能后向镜像；飞刀必须从原生身体正向出手。
	var origin: Vector2 = _muzzle.global_position
	if _visual.scale.x < 0.0:
		origin.x = _visual.global_position.x + absf(origin.x-_visual.global_position.x)*sign_x
	for kind: String in ready:
		if Tricks.submit(kind,shot,origin,forward,_rules.has("magic_hat"),battle_phase_policy):
			_rules.consume_special(kind)
			SoundManager.play_world_sfx(ATTACK_SOUND, self, origin, ATTACK_DB, 0.85, &"magicshroom_trick")
			break

## 仅持久化已累计攻击次数；未离手的动作和连发不从存档重放。
func gat_save_game_data_plant() -> Dictionary:
	var state: Dictionary = super()
	if _rules.promoted():
		state["magic_counts"] = _rules.save_counts()
	return state

## 旧档没有魔术计数时仍保持合法。
func accepts_save_state(state: Dictionary) -> bool:
	return super(state) and Rules.valid_counts(state.get("magic_counts",{}))

## [param state] 由原生出生事务验证并恢复，计数仅应用于本次选择的事件。
func load_game_data_plant(state: Dictionary) -> void:
	super(state)
	_rules.restore_counts(state.get("magic_counts",{}))

## 相位停战保留未完成动作，恢复时沿唯一机械时钟继续。
func phase_holds_animation() -> bool:
	return _attack_direction != 0 and not phase_allows_attack()
