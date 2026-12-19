## 机枪石榴单颗种子的冻结来源。只允许主弹产生子弹，命中载荷不绑定弹体节点。
extends RepeaterShotContext

## 原生弹体参数键。
const P = Bullet000NormBase.E_InitParasAttr
## 公共异常类型。
const K = AdventurePlantNegativeEffects.Kind
## 相位交接时，已离手但尚不能入树的弹药交由战斗队列保管。
const Deferred = preload("res://scripts/battle/phase_deferred_call.gd")
## 普通弹不附加状态，其余编号同时用于弹药轮换与交叉感染。
enum Ammo { NORMAL = -1, BURN = 0, FREEZE, SHOCK, POISON }
## 已冻结的转职事件。
var rules: Dictionary
## 这一枚种子离手时确定的弹药类型。
var ammo: int = Ammo.NORMAL
## 派生弹不能再次产生任何弹药。
var derived: bool
## 破片排除原实际承伤者，包括代伤目标。
var excluded: int
## 快照不包含自身引用，防止循环持有。
var emission: Dictionary[Bullet000NormBase.E_InitParasAttr, Variant] = {}

## 从 [param source] 复制战局及发射身份，[param params] 保存真实几何；[param factor] 只乘一次。
## [param promotion] 为整轮只读配方，[param element] 为本弹的元素编号。
## [param delay] 为战斗秒，[param child] 禁用派生，[param exclude] 为不可再击中的身份。
static func launch(source: RepeaterShotContext, params: Dictionary, promotion: Dictionary, element: int,
		factor: float, delay: float, child: bool, exclude: int = 0) -> void:
	if source == null or not source.is_active():
		return
	var shot := new() # 每枚弹药独立持有来源，不按路径重新加载本脚本。
	shot.game = source.game
	shot.board = source.board
	shot.round_index = source.round_index
	shot.phase = source.phase
	shot.source_id = source.source_id
	shot._source_ref = source._source_ref
	shot.damage_multiplier = source.damage_multiplier
	shot.attack_context = source.attack_context
	shot.lane = source.lane
	shot.cell_pitch = source.cell_pitch
	shot.rules = promotion
	shot.ammo = element
	shot.derived = child
	shot.excluded = exclude
	shot.emission.assign(params)
	shot.emission.erase(P.AttackSource)
	shot.emission[P.DamageMultiplier] = float(params[P.DamageMultiplier]) * factor
	if delay <= 0.0 and not child:
		shot.publish()
		return
	var release := func() -> void: shot.publish() # 强引用只保留到延迟结束，避免离手快照提前释放。
	if delay > 0.0:
		source.game.get_tree().create_timer(delay, false, true).timeout.connect(release, CONNECT_ONE_SHOT)
	else:
		release.call_deferred() # 物理命中信号内不直接添加碰撞节点。

## 原生弹体发布或交给正式相位弹药缓存。
func publish() -> void:
	if not is_active() or not is_instance_valid(game.bullets) or game.bullets.is_queued_for_deletion():
		return
	var params := emission.duplicate() # 只有交付给弹体的副本引用来源，避免自身循环持有。
	params[P.AttackSource] = self
	var scene: PackedScene = Global.bullet_registry.get_bullet_scenes(BulletRegistry.BulletType.Bullet019PamegranateSeed) # 当前战场的原生种子场景。
	if scene == null:
		return
	if not BattlePhasePolicy.execution_open(game):
		var policy: BattlePhasePolicy = game.battle_phase_policy # 黑白期先存原生弹药，胶片恢复碰撞前的空档改存一次性任务。
		if is_instance_valid(policy) and not policy.store_native_projectile(scene, params, PhaseAttackPayload.Aim.FIXED, INF):
			var pending := self # 队列必须保留本枚已离手弹药，执行时重新核对战局。
			policy.store_committed_attack(Deferred.capture(func() -> void: pending.publish()))
		return
	var projectile := scene.instantiate() as BulletLinear000Base # 沿用原生弹体的碰撞和回收。
	projectile.init_bullet(params)
	ProjectileRuntime.attach(game.bullets, projectile)

## 返回本战场的共享感电运行时，仅 [param create] 为真且尚未创建时才挂载。
func shock_runtime(create: bool = false) -> Node:
	if not is_active() or not is_instance_valid(game.bullets):
		return null
	var runtime: Node = game.bullets.get_node_or_null(^"CactusBattleEffects") # 共享既有感电标记和电链冷却。
	if runtime == null and create:
		runtime = load("res://scripts/adventure/research/cactus_battle_effects.gd").new(game)
		game.bullets.add_child(runtime)
	return runtime

## [param target] 当前实际存在的四类异常。冻结值、完整冻结与减速只计一类。
func active_elements(target: Character000Base) -> Array[int]:
	var states: Array[int] = [] # 按固定顺序为每类状态保留一次抽取资格。
	var burn := target.get_node_or_null(^"AdventureBurnEffect") as AdventurePeriodicDamageEffect # 节点休眠时不计入。
	var poison := target.get_node_or_null(^"AdventurePoisonEffect") as AdventurePeriodicDamageEffect # 中毒独立于灼烧。
	if burn != null and burn.is_effect_active():
		states.append(Ammo.BURN)
	if target.is_cold_slowed(): # 公共查询已包含冻结、减速和冻结值。
		states.append(Ammo.FREEZE)
	var runtime: Node = shock_runtime() # 只读查询不会为非感电弹创建运行时。
	if runtime != null and runtime.has_active_shock(target):
		states.append(Ammo.SHOCK)
	if poison != null and poison.is_effect_active():
		states.append(Ammo.POISON)
	return states

## [param target] 实时跳伤倍率，不扫描战场或覆写其他来源的状态。
func disaster_multiplier(target: Character000Base) -> float:
	return 1.0 + 0.5 * active_elements(target).size() if is_active() else 1.0

## [param casualty] 仅接受原生伤害回执中的实际死者。
func credit_kill(casualty: Character000Base) -> void:
	if not is_instance_valid(casualty) or not (casualty is Zombie000Base or casualty is ZB000Base) or not rules.has("pamegranate_arsenal"):
		return
	var plant: Plant000Base = source_plant() # 仅仍在原战场的原株可扩容。
	if plant != null:
		plant.call(&"credit_pamegranate_kill", casualty)

## 军火库才需要额外的感电击杀回执。
func tracks_secondary_kills() -> bool:
	return rules.has("pamegranate_arsenal")

## [param casualty] 为感电链实际死者。
func on_secondary_kill(casualty: Character000Base) -> void:
	credit_kill(casualty)

## [param casualty] 为持续伤害实际死者，同时结算军火库和原战斗击杀词条。
func on_periodic_kill(casualty: Character000Base) -> void:
	credit_kill(casualty)
	on_kill(casualty)

## [param target] 接收通过统一负面效果门面登记的弹药，不调用火豆解冻。
func apply_ammo(target: Character000Base) -> void:
	if ammo == Ammo.NORMAL or target.is_death or target.is_hypno or target.is_queued_for_deletion():
		return
	match ammo:
		Ammo.BURN, Ammo.POISON:
			var source := self # 持续伤害保留来源快照，弹体销毁后仍能结算。
			var context: Dictionary = {"on_kill": func(casualty: Character000Base) -> void: source.on_periodic_kill(casualty)} # 仅跳伤需要回调。
			if rules.has("pamegranate_disaster"):
				context["tick_multiplier"] = func(victim: Character000Base) -> float: return source.disaster_multiplier(victim)
			if ammo == Ammo.BURN:
				AdventurePlantNegativeEffects.apply(target, K.BURN, source_id, 2.0, 0.0, context)
			else:
				AdventurePlantNegativeEffects.apply(target, K.POISON, source_id, 3.0, 0.0, context)
		Ammo.FREEZE:
			AdventurePlantNegativeEffects.apply(target, K.FREEZE_CHARGE, source_id, 2.0, 0.0, {"control_only": true})
		Ammo.SHOCK:
			AdventurePlantNegativeEffects.apply(target, K.CACTUS_SHOCK, source_id, 1.0, 0.0, {"cactus_runtime": shock_runtime(true), "shot": self})

## [param receipt] 是实际承伤回执，[param point] 为命中世界坐标，[param _contact] 为原接触身份，本分支按真实承伤者结算。
## 火炬换形仍使用原弹药来源；破片和感染只继承过火前伤害比例。
func resolve_hit(receipt: Dictionary, point: Vector2, _contact: int) -> void:
	if not is_active() or int(receipt.get("actual_loss", 0)) <= 0:
		return
	if is_instance_valid(receipt.get("casualty")):
		credit_kill(receipt.get("casualty") as Character000Base)
	if not is_instance_valid(receipt.get("recipient")):
		return
	var target := receipt.get("recipient") as Character000Base # 代伤后仅认实际承伤者。
	if not (target is Zombie000Base or target is ZB000Base) or target.is_hypno:
		return
	if derived or not (rules.has("pamegranate_fragment") or rules.has("pamegranate_infection")):
		apply_ammo(target)
		return
	var recipient_id: int = target.get_instance_id() # 施加状态可能触发同步回调，先冻结破片排除身份。
	var previous: Array[int] = [] # 无感染、致死命中均保留有类型的空数组。
	if rules.has("pamegranate_infection") and not target.is_death and not target.is_queued_for_deletion():
		previous = active_elements(target)
	apply_ammo(target)
	if not is_active() or not is_instance_valid(game.bullets) or game.bullets.is_queued_for_deletion():
		return
	var impact: Vector2 = game.bullets.to_local(point) # 派生弹与离手参数共用弹层坐标。
	if rules.has("pamegranate_fragment"):
		for angle: float in [-28.0, 0.0, 28.0]: # 三个独立真实碰撞的破片。
			var params := emission.duplicate() # 不改写后续破片的基准方向。
			var ray: Vector2 = (params[P.Direction] as Vector2).rotated(deg_to_rad(angle)) # 相对原主弹的扇形角。
			params[P.Direction] = ray
			params[P.Position] = impact + ray * 9.0
			params[P.NativeMaxDistance] = cell_pitch.x * 1.5
			launch(self, params, rules, ammo, 0.2, 0.0, true, recipient_id)
	if previous.is_empty():
		return
	var direction: Vector2 = (impact - (emission[P.Position] as Vector2)).normalized() # 从原离手点指向命中点。
	if direction.is_zero_approx():
		return
	for element: int in previous: # 每种命中前已有异常各自独立抽一次。
		if randf() < 0.25:
			var params := emission.duplicate() # 感染弹保留主弹的发射位置及倍率。
			params[P.Direction] = direction
			launch(self, params, rules, element, 1.0, 0.0, true)
