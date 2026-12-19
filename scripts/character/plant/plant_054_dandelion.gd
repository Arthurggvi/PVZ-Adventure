## 蒲公英按本行、下行、上行轮流发射种子。受到三叶草的风时会散射小种子并重新长出绒球。
extends Plant000Base
## 入树前冻结的独立转职规则。
const Rules = preload("res://scripts/adventure/research/dandelion_promotion_rules.gd")
## 按冻结转数装配蒲公英的常驻居家配饰。
const PromotionArt = preload("res://scripts/adventure/plant_art/adventure_dandelion_promotion_art.gd")
## 普通种子与联动种子共用弹体。
const SeedVolley = preload("res://scripts/character/plant/dandelion_seed_volley.gd")
## 已离手数据进入原生相位队列。
const Deferred = preload("res://scripts/battle/phase_deferred_call.gd")
## 普攻动作音效，延迟与随机音层已写入资源。
const ATTACK_SOUND: AudioStream = preload("res://assets/adventure/plants/dandelion/audio/attack.tres")
## 联动时钟独立于普攻调度，固定原版吹散和再生逻辑。
const WindCycle = preload("res://scripts/character/plant/dandelion_wind_cycle.gd")
const Feedback = preload("res://scripts/adventure/research/dandelion_promotion_visual.gd") ## 原素材连发反馈。
## 初次起手、后续起手和空场重查间隔，单位为战斗秒。
const FIRST_ATTACK_DELAY: float = 1.0
const ATTACK_INTERVAL: float = 2.0
const EMPTY_RECHECK: float = 0.12
## 普攻动画以 30 帧每秒采样，起手声在第 1 帧，种子在第 31 帧离手。
const ATTACK_SOUND_TIME: float = 1.0 / 30.0
const RELEASE_TIME: float = 31.0 / 30.0
## 一级普通种子的基础伤害，由出战卡在离手时修正。
const SEED_DAMAGE: int = 50
## 连续攻击子轮的错峰离手间隔，以原攻击动画倍率推进。
const VOLLEY_GAP: float = 0.22
## 当前攻击的棋盘、轮次与来源；清除待发状态不撤回已经离手的种子。
var _sequence: RepeaterShotContext
## 入树前冻结的单株转职规则。
var _rules := Rules.new()
## 待发子轮的第一组目标描述。
var _pending_targets: Array[Dictionary] = []
## 当前攻击尚未释放的子轮数。
var _volleys_left: int = 0
## 子轮之间剩余的动作秒。
var _volley_next: float = 0.0
## 自然起手还剩的时间。空场时只按重查间隔查询一次。
var _cooldown: float = FIRST_ATTACK_DELAY
## 每次正常攻击的原版起手声只触发一次。
var _attack_sound_pending: bool = false
## 原株专属三叶草联动时钟。
var _wind := WindCycle.new()
var _feedback := Feedback.new() ## 每株只保存一份动作反馈。
## 通用动画组件处理停顿、冻结和减速。
@onready var _animation: AnimationPlayer = ($AnimComponent as AnimComponentPlayer).animation_player
## 普攻和吹散各使用原资料提供的离手高度。
@onready var _launch: Marker2D = $Body/BodyCorrect/Launch
@onready var _wind_launch: Marker2D = $Body/BodyCorrect/WindLaunch
## 图鉴和花园沿用原待机。只有出战实例连接攻击时钟和三叶草联动。
func _ready() -> void:
	if plant_spawn_profile != null:
		PromotionArt.apply_to_body($Body/BodyCorrect, plant_spawn_profile.promotion_tier())
	super()
	set_physics_process(character_init_type == E_CharacterInitType.IsNorm)
	_animation.animation_finished.connect(_on_action_animation_finished)
## [param event] 由研究出生事务在入树前安装。
func configure_dandelion_promotion(event: Dictionary) -> void:
	_rules.install(event)

## 启用现有共享索敌组件。组成员随植株离场自动清理。
func ready_norm() -> void:
	super()
	add_to_group(Plant028Blover.SEED_WIND_RECIPIENTS)
	var game: MainGameManager = Global.main_game # 只在出战场景读取共享检测区域。
	if is_instance_valid(game):
		game.detect_component_global.enable_component(ComponentNormBase.E_IsEnableFactor.Global)

## 以 [param delta] 推进光秃再生或普通攻击；旧棋盘的待发动作不会进入新阶段。
func _physics_process(delta: float) -> void:
	if _sequence != null and not _sequence.is_active():
		_reset_action()
	var game: MainGameManager = Global.main_game # 先核对当前战斗，再读取行与发射容器。
	if not _can_act(game):
		return
	var elapsed: float = delta * _animation.speed_scale # 植株冻结、减速与正常动画倍率同源。
	_feedback.advance($Body/BodyCorrect/DandelionVisual, elapsed)
	if _wind.active():
		if _wind.advance(self, elapsed, _animation, _wind_launch, _launch, _emit_seed):
			_reset_action()
			_cooldown = 0.0
		return
	_cooldown = maxf(0.0, _cooldown - elapsed * character_skill_attack_rate)
	if _volleys_left > 0:
		_advance_volley(elapsed, game)
		return
	if _cooldown > 0.0:
		return
	var blind: bool = is_instance_valid(battle_phase_policy) and battle_phase_policy.allows_unbound_actor_charge(self)
	var targets: Array[Dictionary] = [] # 迷雾中不建立真实锁定。
	if not blind:
		targets = _rules.select(self, game, _launch)
	if not blind and targets.is_empty():
		_cooldown = EMPTY_RECHECK
		return
	var shot: RepeaterShotContext = RepeaterShotContext.from_plant(self) # 真正占格的植株才能开火。
	if shot == null:
		_cooldown = EMPTY_RECHECK
		return
	_sequence = shot
	_pending_targets = targets
	_volleys_left = _rules.volleys
	_volley_next = RELEASE_TIME
	_cooldown = ATTACK_INTERVAL
	_attack_sound_pending = true
	_animation.stop()
	_animation.play(&"attack", -1.0, character_skill_attack_rate)

## [param elapsed] 为角色动作秒；每一子轮先重新验证目标，后续子轮按真实攻速错峰。
func _advance_volley(elapsed: float, game: MainGameManager) -> void:
	_volley_next -= elapsed * character_skill_attack_rate
	if _volley_next <= RELEASE_TIME - ATTACK_SOUND_TIME:
		_play_attack_sound()
	while _volleys_left > 0 and _volley_next <= 0.0:
		var keep_initial: bool = _volleys_left == _rules.volleys and lane == _sequence.lane
		var targets: Array[Dictionary] = [] # 胶片的实际选择由冻结任务完成。
		if not is_instance_valid(battle_phase_policy) or not battle_phase_policy.allows_unbound_actor_charge(self):
			targets = _pending_targets if keep_initial else _rules.select(self, game, _launch)
		_release_volley(targets)
		_volleys_left -= 1
		_volley_next += VOLLEY_GAP
	if _volleys_left == 0:
		_pending_targets.clear()
		_sequence = null

## [param game] 须为本株所在的活动战斗，休眠、冻结和暂时无效化时暂停当前动作。
func _can_act(game: MainGameManager) -> bool:
	return (
		is_instance_valid(game) and game.is_ancestor_of(self)
		and game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME
		and not is_death and not is_queued_for_deletion() and not is_sleeping and phase_allows_attack()
		and can_process() and not get_tree().paused and _animation.speed_scale > 0.0
		and is_instance_valid(plant_cell) and game.board == plant_cell.board
		and game.zombie_manager.is_lane_open(lane)
	)

## 消费当前攻击的声音事件，普通弹从原版同一处出手时刻沿用双层音效。
func _play_attack_sound() -> void:
	if _attack_sound_pending:
		_attack_sound_pending = false
		SoundManager.play_world_sfx(ATTACK_SOUND, self, _launch.global_position, 0.0, 1.0, &"dandelion_shoot")

## 释放 [param targets] 中仍有效的不同锁定；过期对象不产生额外空弹。
func _release_volley(targets: Array[Dictionary]) -> void:
	var shot: RepeaterShotContext = _sequence # 同一轮的原株和战局快照。
	if shot == null or not _can_act(shot.game) or shot.source_plant() != self:
		return
	# 每个子轮独享来源与命中上下文，旧弹不被后续出手覆盖。
	shot = RepeaterShotContext.from_plant(self)
	if shot == null:
		return
	if is_instance_valid(battle_phase_policy) and battle_phase_policy.allows_unbound_actor_charge(self):
		var facing: float = signf(_launch.global_transform.x.x) # 离手方向。
		var cell: Rect2 = plant_cell.get_global_rect()
		var front: float = cell.position.x if facing >= 0.0 else cell.end.x
		var task: PhaseCombatTask = Deferred.capture(SeedVolley.execute.bind(shot, _rules, _launch.global_position, lane, front, facing, battle_damage(SEED_DAMAGE)), _rules.targets)
		if battle_phase_policy.store_committed_attack(task) and _rules.volleys > 1:
			_feedback.kick($Body/BodyCorrect/DandelionVisual, _volleys_left != _rules.volleys)
		return
	var fired: bool = false # 只在真正离手后表现后坐。
	for target: Dictionary in targets: # 每个身份最多出现一次。
		var row: int = int(target.row) # 此弹真正攻击行。
		var id: int = int(target.id) # 64位实例身份。
		if not shot.game.zombie_manager.is_lane_open(row):
			continue
		if id != 0 and not DetectComponent.matches_homing_target(instance_from_id(id) as Character000Base if is_instance_id_valid(id) else null, _rules.states()):
			continue
		_emit_seed(shot, row, battle_damage(SEED_DAMAGE), false, id)
		fired = true
	if fired and _rules.volleys > 1:
		_feedback.kick($Body/BodyCorrect/DandelionVisual, _volleys_left != _rules.volleys)

## 接收 [param game] 的一次三叶草吹风；成功时停止尚未释放的普攻子轮。
func start_blover_seed_burst(game: MainGameManager) -> bool:
	if _wind.active() or not _can_act(game):
		return false
	var shot: RepeaterShotContext = RepeaterShotContext.from_plant(self) # 联动来源只属于当前战局。
	if not _wind.begin(self, shot, _animation):
		return false
	_feedback.reset($Body/BodyCorrect/DandelionVisual)
	_sequence = shot
	_pending_targets.clear()
	_volleys_left = 0
	_attack_sound_pending = false
	return true

## 让 [param shot] 的弹体飞往 [param target_lane]，按 [param damage] 以及 [param wind] 配置该颗弹体。
func _emit_seed(shot: RepeaterShotContext, target_lane: int, damage: int, wind: bool, target_id: int = 0) -> void:
	var source: Marker2D = _wind_launch if wind else _launch # 原版两个离手挂点。
	var facing: float = signf(source.global_transform.x.x)
	if wind and is_instance_valid(battle_phase_policy) and battle_phase_policy.allows_unbound_actor_charge(self):
		battle_phase_policy.store_committed_attack(Deferred.capture(SeedVolley.execute_wind.bind(shot, _rules, source.global_position, lane, target_lane, facing, damage)))
		return
	SeedVolley.emit(shot, _rules, source.global_position, lane, target_lane, facing, damage, wind, target_id)

## [param clip] 结束后恢复对应待机；攻击时钟与错峰子轮保持单一权威。
func _on_action_animation_finished(clip: StringName) -> void:
	if clip == &"attack":
		_animation.play(&"idle")
	elif clip == &"special_attack_start":
		_wind.on_start_finished(self, _animation)

## 清空未出手的动作与再生时钟，已入树种子的原战斗快照仍完整。
func _reset_action() -> void:
	_sequence = null
	_pending_targets.clear()
	_volleys_left = 0
	_attack_sound_pending = false
	_wind.reset()
	_cooldown = FIRST_ATTACK_DELAY
	_animation.play(&"idle")
