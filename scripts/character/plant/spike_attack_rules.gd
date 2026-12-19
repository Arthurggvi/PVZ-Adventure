## 两种地刺共用原版普通扎刺与车辆特殊伤害分流。
extends RefCounted
class_name SpikeAttackRules

const SpikeEffects = preload("res://scripts/adventure/research/spike_promotion_effects.gd")

## 初代仅造冰车与投篮车使用 1800 点扎刺伤害。
static func is_original_vehicle(enemy: Character000Base) -> bool:
	return enemy is Zombie000Base and (enemy as Zombie000Base).zombie_type in [
		CharacterRegistry.ZombieType.Z013Zamboni, CharacterRegistry.ZombieType.Z023Catapult]

## [param enemy] 可能为空或为无轮胎的碾压者。只有明确支持反击的敌人接收它。
static func counter_vehicle(enemy: Character000Base,extra_damage: int = 0) -> void:
	if is_instance_valid(enemy) and not enemy.is_death and not enemy.is_queued_for_deletion() \
			and enemy.has_method(&"be_caltrop"):
		if is_original_vehicle(enemy):
			enemy.call(&"be_caltrop",extra_damage)
		else:
			enemy.call(&"be_caltrop")

## [param amount] 已包含原有强化倍率。每个有效受击者仅结算一次。
static func strike(source: Plant000Base, detector: DetectComponent, amount: int,
		mode: BulletRegistry.AttackMode, promotion: SpikeEffects = null, vehicle_hit: Callable = Callable()) -> void:
	if source.is_death or source.is_queued_for_deletion() or not is_instance_valid(detector):
		return
	if is_instance_valid(source.battle_phase_policy):
		if not source.phase_allows_attack() or source.is_cold_frozen() or not detector.is_enabling:
			return
		# 原生动画的真实攻击帧提交无目标接触脉冲；后续接触不进入主动索敌管线。
		var pulse := PhaseContactPulse.new()
		var reference: WeakRef = weakref(promotion) if is_instance_valid(promotion) else null
		pulse.configure(detector, _resolve_prepared.bind(amount, mode, reference, vehicle_hit, RepeaterShotContext.from_plant(source)))
		source.battle_phase_policy.store_committed_attack(pulse)
		return
	var shot: RepeaterShotContext = RepeaterShotContext.from_plant(source) if promotion != null else null
	_resolve_targets(source, detector.get_all_enemy_can_be_attacked(), amount, mode, promotion, vehicle_hit, shot)

## 已承诺接触脉冲只有在真实接触时进入与普通关卡相同的伤害分流。
static func _resolve_prepared(source: Plant000Base, targets: Array[Character000Base], amount: int,
		mode: BulletRegistry.AttackMode, reference: WeakRef, vehicle_hit: Callable, shot: RepeaterShotContext) -> void:
	var promotion := reference.get_ref() as SpikeEffects if reference != null else null
	if shot != null and shot.is_active():
		_resolve_targets(source, targets, amount, mode, promotion, vehicle_hit, shot)

static func _resolve_targets(source: Plant000Base, targets: Array[Character000Base], amount: int,
		mode: BulletRegistry.AttackMode, promotion: SpikeEffects, vehicle_hit: Callable, shot: RepeaterShotContext) -> void:
	SoundManager.play_character_SFX("Throw")
	var enemy_count: int = 0
	var visual_points: PackedVector2Array = []
	if promotion != null:
		for target: Character000Base in targets:
			if is_instance_valid(target) and target is Zombie000Base and not target.is_death and not target.is_queued_for_deletion():
				enemy_count += 1
		amount = promotion.ordinary_damage(amount, enemy_count)
	# 同一脉冲先冻结并结算所有普通触点，再消耗有限的载具反击耐久。
	# 避免引擎重叠数组顺序决定死亡后哪些普通目标仍能被本次扎伤。
	var vehicles: Array[Character000Base] = []
	for target: Character000Base in targets:
		if not is_instance_valid(target) or target.is_death or target.is_queued_for_deletion():
			continue
		var extra: int = promotion.missing_health_bonus(target) if promotion != null else 0
		if is_original_vehicle(target):
			vehicles.append(target)
			continue
		if not (target is Zombie000Base or target is ZB000Base or target is EnemyStructureBase):
			continue
		if promotion != null and visual_points.size()<4:
			visual_points.append(target.global_position)
		var receipt: Variant = {} if promotion != null else null # 真实承伤者接收本次地刺的击退和冻结值。
		target.be_attacked_bullet(amount, mode, true, true, extra, -1, receipt)
		if promotion != null:
			promotion.after_hit(HpComponent.hit_recipient(receipt), shot)
	# 先处理最接近植物左侧的载具，坐标相同则使用实例ID稳定排序。
	vehicles.sort_custom(func(a: Character000Base,b: Character000Base)->bool:
		return a.get_instance_id()<b.get_instance_id() if is_equal_approx(a.global_position.x,b.global_position.x) else a.global_position.x<b.global_position.x)
	for target: Character000Base in vehicles:
		if not is_instance_valid(target) or target.is_death or target.is_queued_for_deletion():
			continue
		if source.is_death or source.is_queued_for_deletion():
			break
		var extra: int = promotion.missing_health_bonus(target) if promotion != null else 0
		if promotion != null and visual_points.size()<4:
			visual_points.append(target.global_position)
		if vehicle_hit.is_valid():
			vehicle_hit.call(target,extra)
		else:
			source.be_flattened_from_enemy(target)
		if promotion != null:
			promotion.after_hit(target,shot)
	if promotion!=null and not visual_points.is_empty():
		promotion.present_pulse(enemy_count,visual_points)
