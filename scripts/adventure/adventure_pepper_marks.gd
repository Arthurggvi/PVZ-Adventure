## 爆燃、鬼烧与火种共用一个目标侧监听器。状态各自保留来源，传播资格按承伤者共享。
extends Node

## 所有授予和传导均经通用负面入口复核免疫与阵营。
const Effects = preload("res://scripts/adventure/adventure_plant_negative_effects.gd")
## 复用离手来源的原生灼烧登记。
const Shot = preload("res://scripts/bullet/pepperpult_shot_context.gd")
## 死亡九宫格与投射物复用同一棋盘几何。
const PepperArea = preload("res://scripts/adventure/research/pepperpult_area.gd")
## 在实伤阶段已触发的火系反应。火炬灼火在附魔成功时补充触发，同次实伤只算一次。
const REACTIVE_TAGS: int = CombatHitScope.HitTag.BURN | CombatHitScope.HitTag.FIRE_SPLASH
## 每个单位两次传播之间最少经过的战斗秒数。
const SPREAD_INTERVAL: float = 0.2
## 受伤时对每个附近敌人追加的比例，自身状态不消耗。
const HIT_FRACTION: float = 0.25
## 容忍传播冷却到期帧的浮点误差。
const TIME_EPSILON: float = 0.00001

## 一次传导冻结的内容。死亡后不再从已清空的状态节点读取数值。
class Spread:
	## 仅死亡时传导鬼烧本身。
	var ghost: RepeaterShotContext
	## 火种负责数值传递与死亡爆炸，不向邻居复制火种标签。
	var fire_seed: RepeaterShotContext
	## 本次向每个目标叠加的实际灼烧秒数。
	var seconds: float = 0.0
	## 本次叠加的引爆值，保留小数。
	var points: float = 0.0
	## 延迟引爆及后续死亡只继承传播资格，不复用伤害去重。
	var chain: CombatHitScope.Propagation

## 真实承伤僵尸，换行不更换状态身份。
var _target: Zombie000Base
## 每个标签只保留最近一次合法来源，重施不能重置冷却。
var _sources: Dictionary[int, RepeaterShotContext] = {}
## 当前战局身份，跨轮后即使同一角色被复用也不继承状态。
var _battle: RepeaterShotContext
## 当前承伤者与所有施加者共享的传播剩余冷却。
var _cooldown: float = 0.0
## 最近已计时的物理帧，避免受击回调与节点执行顺序使冷却少算或多算一步。
var _clock_frame: int = -1

## [param target] 已通过免疫检查；为 [param kind] 单独登记 [param shot]，不重复连接实伤信号。
static func apply_to(target: Zombie000Base, kind: Effects.Kind, shot: RepeaterShotContext) -> bool:
	if not target.hp_component is HpComponentZombie or target.retiring_from_battle:
		return false
	var marks = target.get_node_or_null(^"AdventurePepperMarks") # 目标唯一实例，随角色一起释放。
	if marks == null:
		marks = new()
		marks.name = &"AdventurePepperMarks"
		marks._target = target
		target.add_child(marks)
	elif marks._battle != null and not marks._battle.is_same_battle():
		marks.clear()
	marks._battle = shot
	marks._sources[kind] = shot
	marks.set_physics_process(true)
	return true

## 死亡前读取尚未清空的灼烧与引爆值，普通受伤只在实伤确认后处理。
func _ready() -> void:
	var hp := _target.hp_component as HpComponentZombie # 代伤已由此生命组件的原生路由决定。
	hp.combat_damage_resolved.connect(_on_damage)
	hp.before_death.connect(_before_death)
	_target.signal_character_be_hypno.connect(clear)
	_target.signal_character_death.connect(clear)

## [param delta] 按有效战斗秒推进冷却，暂停和停战窗口不计时。
func _physics_process(delta: float) -> void:
	if _battle == null or not _battle.is_same_battle() or _target.is_death or _target.is_hypno:
		clear()
	elif _cooldown > 0.0 and _battle.is_active() and _target.phase_allows_hit():
		_advance_cooldown(delta)

## 同一物理步最多扣除一次 [param delta]。用帧号去重，时长只按游戏秒计算。
func _advance_cooldown(delta: float) -> void:
	var frame: int = Engine.get_physics_frames() # 不以固定帧数代替时长，兼容战斗倍速。
	if frame != _clock_frame:
		_clock_frame = frame
		_cooldown = maxf(0.0, _cooldown - delta)

## 魅惑、死亡、跨轮或真正离场清空来源，休眠节点可由同一角色重用。
func clear() -> void:
	_sources.clear()
	_battle = null
	_cooldown = 0.0
	set_physics_process(false)

## 换行时角色会短暂离树，保留原有标签与冷却。
func _exit_tree() -> void:
	if not is_instance_valid(_target) or not _target.is_changing_lane:
		clear()

## 排除撤场、阵营变化和原战局结束。死亡前观察时生命组件已死亡，不能据此过滤。
func _can_react() -> bool:
	return _battle != null and _battle.is_active() and not _target.is_hypno and not _target.retiring_from_battle \
		and _target.can_receive_negative_effects() and not _target.negative_effects_suppressed()

## 原生无显式伤害群组的单次攻击从当前承伤处开始传导。
func _chain() -> CombatHitScope.Propagation:
	var scope: CombatHitScope = _target.hp_component.active_body_hit_scope # 当前真实命中，包括护卫代伤。
	return scope.propagation if scope != null else CombatHitScope.Propagation.new()

## [param chain] 内每单位最多传播一次，且不同事务也须共享同一传播冷却。
func _claim_spread(chain: CombatHitScope.Propagation) -> bool:
	_advance_cooldown(get_physics_process_delta_time())
	if _cooldown > TIME_EPSILON or not chain.claim(_target.get_instance_id()):
		return false
	_cooldown = SPREAD_INTERVAL
	return true

## [param hit_tags] 是同次实伤的伤害类型。原生火焰溅射已经响应；其他命中在灼火生效后响应。
func on_scorch_hit(hit_tags: int) -> void:
	if hit_tags & REACTIVE_TAGS or not _can_react():
		return
	_react_to_fire()
	# 受伤时若没有可传递的状态，本次灼火新增的秒数和点数仍可触发火种。
	_try_spread()

## 普通跳伤、火焰溅射和灼火命中共用一次续燃和充能，不产生额外伤害事件。
func _react_to_fire() -> void:
	if _sources.has(Effects.Kind.GHOST_FIRE):
		Shot.grant_burn(_target, 1.0, _sources[Effects.Kind.GHOST_FIRE], true)
	if _sources.has(Effects.Kind.FLASHOVER):
		_charge(_target, 1.0, _sources[Effects.Kind.FLASHOVER], _chain())

## [param amount] 含实际防具损失。[param _cause] 是死因，触发条件只看 [param tags] 的伤害类型。
func _on_damage(amount: int, _cause: CombatHitScope.DeathCause, tags: int) -> void:
	if amount <= 0 or _target.hp_component.is_death or not _can_react():
		return
	if tags & REACTIVE_TAGS:
		_react_to_fire()
	_try_spread()

## 只有存在可传递状态和可接收邻敌时才消费火种的传播机会。
func _try_spread() -> void:
	if not _sources.has(Effects.Kind.FIRE_SEED):
		return
	_advance_cooldown(get_physics_process_delta_time())
	if _cooldown > TIME_EPSILON:
		return
	var spread: Spread = _snapshot(HIT_FRACTION) # 包含本击刚刚增加的秒数与点数。
	if spread.seconds <= 0.0 and spread.points <= 0.0:
		return
	var center: Vector2 = AdventureJalapenoFootprint.hit_center(_target) # 同行火豆大小的范围以实际受击形状为中心。
	var areas: Array[Area2D] = CombatExplosion.query_shape(_target.get_world_2d().direct_space_state,
		Bullet006PeaFire.native_splash_shape(), Transform2D(0.0, center), RepeaterFieldQueries.ENEMY_HURT_MASK) # 实际受击层。
	var targets: Array[Character000Base] = [] # 只有存在可接收状态的邻敌才消费传播冷却。
	for neighbor: Character000Base in CombatExplosion.plant_blast_targets(areas, _target.lane, 0, PepperArea.TARGET_STATES): # 按火豆实际受击形状去重。
		if neighbor != _target and neighbor is Zombie000Base and not neighbor.retiring_from_battle and neighbor.can_receive_negative_effects():
			targets.append(neighbor)
	if not targets.is_empty() and _claim_spread(spread.chain):
		_distribute(spread, targets)

## 读取火种持有者的原生时限和点数，按 [param fraction] 冻结，不重置原有节拍。
func _snapshot(fraction: float) -> Spread:
	var spread := Spread.new() # 本次派生效果只携带数值和离手来源。
	spread.chain = _chain()
	spread.fire_seed = _sources.get(Effects.Kind.FIRE_SEED)
	if spread.fire_seed != null:
		var burn := _target.get_node_or_null(NodePath(AdventureBurnEffect.NODE_NAME)) as AdventureBurnEffect # 弱化后备时限不转成满伤。
		spread.seconds = burn.remaining_seconds() * fraction if burn != null else 0.0
		spread.points = AdventureDetonationChargeEffect.points_on(_target) * fraction
	return spread

## [param _cause] 不限制死因。致死一击只触发一次全量传导，冷却内死亡仍保留火种爆炸。
func _before_death(_cause: CombatHitScope.DeathCause) -> void:
	if not _can_react() or not _target.hp_component.death_effects_allowed():
		return
	var spread: Spread = _snapshot(1.0) # 角色死亡信号会同步清空原生状态。
	spread.ghost = _sources.get(Effects.Kind.GHOST_FIRE)
	var scope: CombatHitScope = _target.hp_component.active_body_hit_scope # 致死实伤通知晚于状态清空，在快照中结算最后一跳。
	if scope != null and scope.hit_tags & REACTIVE_TAGS:
		if _sources.has(Effects.Kind.FLASHOVER):
			var points: float = AdventureDetonationChargeEffect.balance_after(AdventureDetonationChargeEffect.points_on(_target), 1.0) # 不向死者重新挂状态。
			if points == 0.0:
				RepeaterAreaEffects.detonate(_target.global_position, _target.lane, _sources[Effects.Kind.FLASHOVER], Callable(), spread.chain)
			if spread.fire_seed != null:
				spread.points = points
		if spread.ghost != null and spread.fire_seed != null:
			spread.seconds += 1.0
	if spread.ghost == null and spread.fire_seed == null:
		return
	if not _claim_spread(spread.chain):
		spread.ghost = null
		spread.seconds = 0.0
		spread.points = 0.0
	if spread.fire_seed != null or spread.ghost != null:
		_resolve_death.call_deferred(spread, _target.global_position, _target.lane, _target.get_instance_id())

## 在死亡信号栈外按 [param foot]、[param row] 结算 [param spread]，排除 [param source_id] 自身。
## 先移交状态，再结算爆炸，连环死亡逐次入队而不递归扣血。
static func _resolve_death(spread: Spread, foot: Vector2, row: int, source_id: int) -> void:
	var shot: RepeaterShotContext = spread.fire_seed if spread.fire_seed != null else spread.ghost # 任一存续的离手来源均可验证战场。
	if not shot.is_active() or not BattlePhasePolicy.execution_open(shot.game):
		return
	var center: PlantCell = shot.board.cell_at_ground_point(foot, row) # 死亡位置的真实逻辑格。
	var targets: Array[Character000Base] = PepperArea.grid_targets(shot.game, center, 1, PepperArea.TARGET_STATES, source_id) # 共享九宫格。
	if center == null:
		var point: Vector2 = foot - Vector2(0.0, shot.pitch_at(foot, row).y * 0.5) # 盘外死亡仍以原地为中心，不吸附到最后一列。
		targets = CombatExplosion.plant_blast_targets(RepeaterFieldQueries.area(shot, point, row, 3.0), row, 1, PepperArea.TARGET_STATES)
	_distribute(spread, targets)
	if spread.fire_seed != null:
		PepperArea.blast(spread.fire_seed, foot, targets, spread.chain, 180)

## 把 [param spread] 的一份冻结状态分别加到 [param targets]，不触发投射物直击和新的地火。
static func _distribute(spread: Spread, targets: Array[Character000Base]) -> void:
	for target: Character000Base in targets: # 负面免疫在通用入口检查。
		if not target is Zombie000Base or target.retiring_from_battle:
			continue
		if spread.ghost != null:
			Effects.apply(target, Effects.Kind.GHOST_FIRE, spread.ghost.source_id, 0.0, 0.0, {"shot": spread.ghost})
		if spread.seconds > 0.0:
			Shot.grant_burn(target, spread.seconds, spread.fire_seed, true)
		if spread.points > 0.0:
			_charge(target, spread.points, spread.fire_seed, spread.chain)

## 为 [param target] 累加 [param points]，十点清零和引爆仍由原生状态执行。
## [param shot] 记录来源，[param chain] 保留引爆前已传播的单位。
static func _charge(target: Character000Base, points: float, shot: RepeaterShotContext,
		chain: CombatHitScope.Propagation) -> void:
	Effects.apply(target, Effects.Kind.DETONATION_CHARGE, shot.source_id, points, 0.0, {
		"on_detonate": RepeaterAreaEffects.detonate.bind(shot, Callable(), chain),
	})
