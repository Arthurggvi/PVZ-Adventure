## 洛基随机抽取能独立发射的真实植物弹药，复用其飞行、命中脚本与爆炸场景。
extends RefCounted

const Transfer = preload("res://scripts/bullet/torchwood_projectile_transfer.gd")
## 范围弹药同样按实际伤害和引爆权重结算。
## 1至12为普通豆、孢子、火豆、尖刺、星弹和投手；13是敌方篮球。
const POOL: Array[int] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 14, 15, 16, 101]
const MORNING_STAR: int = 101
## 新弹种的基础伤害只由新原生场景决定；旧弹提供冻结的真实出手及离手倍率。
static func source_multiplier(source: Bullet000Base) -> float:
	return source.morph_damage_multiplier()

## 以实际过火行、方向寻找新弹的合法目标；无目标时使用前方地面落点。
static func _aim(game: MainGameManager, origin: Vector2, lane: int, heading: Vector2) -> Character000Base:
	var best: Character000Base
	var distance: float = INF
	var candidates: Array = game.zombie_manager.all_zombies_1d.duplicate()
	candidates.append_array(game.zombie_manager.get_living_bosses())
	for entry: Variant in candidates:
		if not is_instance_valid(entry) or not CombatExplosion.can_hit_plant_blast(entry, lane, 0, 63):
			continue
		var delta: Vector2 = entry.hurt_box_component.global_position - origin
		if delta.dot(heading) < 0.0:
			continue
		if delta.length_squared() < distance:
			best = entry
			distance = delta.length_squared()
	return best

## [param source] 已获取唯一过火印记；[param forced_kind] 仅供逐弹种回归。
static func morph(source: Bullet000NormBase, forced_kind: int = 0) -> bool:
	var infusion: RefCounted = source.torchwood_infusion
	if source.is_queued_for_deletion() or infusion == null or not infusion.shot.is_active():
		return false
	var params: Dictionary = source.get_bullet_paras()
	params[Bullet000NormBase.E_InitParasAttr.BulletLane] = infusion.shot.lane
	var next: Node = _build(params, source.global_position, source_multiplier(source), infusion, forced_kind, source.umbrella_reflected, source.torchwood_charge_ledger)
	if next == null:
		return false
	Transfer.inherit_payload(source, next)
	if next is Bullet000NormBase:
		Transfer.inherit_native_contact(source, next, false)
	elif next is Bullet016CobCannon and not source.promotion_hit_factors.is_empty():
		# 炮弹只有一次爆炸触点，采用原贯穿词条尚未消耗的下一档。
		var index: int = mini(source.curr_attack_num, source.promotion_hit_factors.size() - 1)
		next.scale_projectile_damage(source.promotion_hit_factors[index])
	# 完整倍率已经进入新弹原生初始化；将来新增修正只计算增量。
	next.morph_source_multiplier = source_multiplier(source)
	return ProjectileRuntime.replace_deferred(source.get_parent(), source, next, next.is_attack_active)

## 电能球等使用连续扫掠而非 Area2D 的特殊弹体，共用同一真实变形工厂。
static func morph_electric(source: Node2D, infusion: RefCounted, multiplier: float, forced_kind: int = 0) -> bool:
	var game: MainGameManager = infusion.shot.game
	var attrs := Bullet000NormBase.E_InitParasAttr
	var params: Dictionary[Bullet000NormBase.E_InitParasAttr, Variant] = {
		attrs.Position: game.bullets.to_local(source.global_position),
		attrs.Direction: source.flight_direction,
		attrs.BulletLane: infusion.shot.lane,
		attrs.AttackContext: source.shot.attack_context,
		attrs.AttackValidity: source.shot.is_active,
	}
	var next: Node = _build(params, source.global_position, multiplier, infusion, forced_kind, false, source._torchwood_charge_ledger)
	if next == null:
		return false
	next.torchwood_base_boosted = source.torchwood_base_boosted # 电球的基础点火已包含在离手倍率。
	next.morph_source_multiplier = multiplier
	if source.shot.hit_observer.is_valid():
		next.combat_hit_resolved.connect(ElectricPeaShotContext.forward_external_receipt.bind(source.shot))
	next.hit_scope = source._hit_scope # 同一逻辑电球的真实承伤记录不随洛基重置。
	if next is Bullet000NormBase:
		next.unique_target_hits = true
		next._promotion_hit_ids.assign(source._contact_ids)
	return ProjectileRuntime.replace_deferred(game.bullets, source, next, next.is_attack_active)

## 选择真实弹种。新弹默认使用自己的原生状态掩码、速度、攻击模式及弹道。
static func _build(params: Dictionary, origin: Vector2, multiplier: float, infusion: RefCounted, forced_kind: int, reflected: bool = false, ledger: RefCounted = null) -> Node:
	var game: MainGameManager = infusion.shot.game
	var attrs := Bullet000NormBase.E_InitParasAttr
	var kind: int = POOL.pick_random() if forced_kind == 0 else forced_kind
	if not POOL.has(kind):
		return null
	var lane: int = int(params[attrs.BulletLane])
	var heading: Vector2 = params.get(attrs.Direction, Vector2.RIGHT)
	# 直线弹不需要重新索敌。仅抛射、追踪及炮弹读取当前候选。
	var target: Character000Base = _aim(game, origin, lane, heading) if kind in [9, 10, 11, 12, 14, 15, 16] else null
	var aim: Vector2 = target.hurt_box_component.global_position if is_instance_valid(target) else origin + heading.normalized() * 160.0
	var context: PlantAttackContext = params.get(attrs.AttackContext)
	if kind == int(BulletRegistry.BulletType.Bullet016CobCannon):
		return _build_cannon(game, origin, aim, multiplier, infusion, params, lane, reflected, ledger)
	var next: Bullet000NormBase
	if kind == MORNING_STAR:
		var shot := RepeaterShotContext.new()
		shot.game = game
		shot.board = game.board
		shot.round_index = game.curr_game_round
		shot.phase = AdventureSession.get_active_phase(game.game_para)
		shot.source_id = infusion.shot.source_id
		shot.cell_pitch = infusion.shot.cell_pitch
		shot.lane = lane
		shot.attack_context = context
		shot.damage_multiplier = multiplier
		next = RepeaterProjectileFactory.create(&"star_dark", shot, roundi(20 * multiplier), 1)
	else:
		var scene: PackedScene = Global.bullet_registry.get_bullet_scenes(kind as BulletRegistry.BulletType) # 注册表缺失时保留原弹。
		if scene != null:
			next = scene.instantiate() as Bullet000NormBase
	if next == null:
		return null
	if kind == 4:
		next.attack_kind = AttackInteraction.Kind.PROJECTILE
		# 大喷原生弹的表现由母株动画承担，随机离手时必须补上可见弹体。
		var sprite: Sprite2D = next.get_node("Body/BulletBody") as Sprite2D
		sprite.texture = preload("res://assets/image/particles/bullet/PuffShroom_puff1.png")
		sprite.scale = Vector2(1.45, 1.1)
		sprite.modulate = Color(0.88, 0.58, 1.0, 0.92)
		next.unique_target_hits = true
	params[attrs.DamageMultiplier] = 1.0 if kind == MORNING_STAR else multiplier
	params[attrs.MorphSourceMultiplier] = multiplier
	params[attrs.Enemy] = target
	params[attrs.EnemyGloPos] = aim
	params.erase(attrs.CanAttackZombieState)
	params.erase(attrs.CanAttackPlantState)
	params[attrs.IsActivateLane] = false if next is Bullet000TrackBase else next.default_is_activate_lane
	# 无上下文的原生弹也不得在阶段结束后留下旧弹。
	var prior: Callable = params.get(attrs.AttackValidity, Callable())
	params[attrs.AttackValidity] = _active.bind(infusion, prior)
	next.init_bullet(params)
	if next is Bullet006PeaFire:
		next.torchwood_generated_splash = true # 洛基随机产生的原生火豆也是火炬授予的溅射。
	next.is_can_up = false
	next.torchwood_infusion = infusion
	next.torchwood_charge_ledger = ledger
	next.umbrella_reflected = reflected
	return next

static func _active(infusion: RefCounted, prior: Callable) -> bool:
	return infusion.shot.is_active() and (not prior.is_valid() or bool(prior.call()))

## 原生炮弹负责完整飞行和爆炸，工厂仅冻结来源。
static func _build_cannon(game: MainGameManager, origin: Vector2, aim: Vector2, multiplier: float,
		infusion: RefCounted, params: Dictionary, lane: int, reflected: bool, ledger: RefCounted = null) -> Bullet016CobCannon:
	var cannon: Bullet016CobCannon = Global.bullet_registry.get_bullet_scenes(BulletRegistry.BulletType.Bullet016CobCannon).instantiate()
	cannon.position = game.bullets.to_local(origin)
	cannon.init_cannon(aim, multiplier)
	var attrs := Bullet000NormBase.E_InitParasAttr # 与其他新弹种共用完整离手资格。
	cannon.attack_validity = params.get(attrs.AttackValidity, Callable())
	cannon.attack_context = params.get(attrs.AttackContext)
	cannon.attack_source = params.get(attrs.AttackSource)
	cannon._impact_effect = params.get(attrs.ImpactEffect, Callable())
	cannon.lane = lane
	cannon.torchwood_infusion = infusion
	cannon.umbrella_reflected = reflected
	cannon.torchwood_charge_ledger = ledger
	return cannon
