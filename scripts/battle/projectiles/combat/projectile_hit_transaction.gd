## 同步结算单次投射物接触，统一来源、原生命命中和击杀资格。弹种独有伤害及表现仍由原钩子分派。
extends RefCounted

## 为已登记一次有效接触的 [param shot] 立即结算 [param target]。空目标沿用撞地协议。
## 跨目标贯穿和同步信号允许重入，每一击的来源资格、首次命中和穿透判定均由当前调用栈持有。
static func resolve_native(shot: Bullet000NormBase, target: Character000Base) -> void:
	var nested: bool = shot._inside_native_hit # 同一弹可能在受击、回执或状态回调中命中另一个目标。
	var outer: Variant = null # 只在真实的同弹重入时冻结外层事件的临时字段。
	if nested:
		outer = shot._suspend_native_hit()
	else:
		shot._native_base_damage = shot.attack_value
		shot._inside_native_hit = true
	var base: int = shot.attack_value # 本次伤害完成后恢复冻结前的原生基础值。
	var ordinal: int = shot.curr_attack_num # 同一弹的后续同步命中可以增加总次数。
	shot._native_hit_ordinal = ordinal
	var boss_hit: bool = is_instance_valid(target) and target is ZB000Base # 死亡回调前冻结特效位置类型。
	var damage: int = base # 穿透、弹种、冰系技能及来源按既有次序计算。
	if not shot.promotion_hit_factors.is_empty():
		var index: int = mini(ordinal - 1, shot.promotion_hit_factors.size() - 1) # 末档系数适用于剩余命中。
		damage = maxi(0, roundi(float(base) * shot.promotion_hit_factors[index]))
	shot.attack_value = damage
	shot.attack_value = shot._modify_impact_damage(damage, target)
	shot.attack_value = roundi(float(shot.attack_value) * CharacterSkillRuntime.cold_projectile_scale_for(shot))
	var context: PlantAttackContext = shot.attack_context # 击杀由本击开始时的来源领取。
	var reward_frame: int = -1 # 空目标和没有光能词条的伤害没有奖励资格。
	if context != null and is_instance_valid(target):
		shot.attack_value = context.damage_for_hit(shot.attack_value, target)
		reward_frame = context.reward_frame_for_hit(shot.attack_value)
	shot.last_impact_damage = shot.attack_value
	shot.last_impact_casualty = null
	var continues: bool = shot._continues_after_hit(target) # 防具在本击被打碎时仍可阻截贯穿。
	var has_impact: bool = shot._impact_effect.is_valid() and is_instance_valid(target) # 普通弹不读额外状态。
	var first: bool = ordinal == 1 # 第一次命中资格不会因同步回调重入而改变。
	var report: bool = shot.combat_hit_resolved.has_connections() # 无订阅者的普通弹无需记录接触身份。
	var receipt: Variant = shot.require_impact_receipt() if has_impact or shot.payload_impact_effect.is_valid() \
		else shot._impact_receipt() # 直击附带效果和伤害共用生命路由返回的实际接收者。
	var contact_id: int = target.get_instance_id() if report and is_instance_valid(target) else 0 # 原接触者可在转伤后存活。
	if receipt is Dictionary:
		receipt.clear()
	shot._attack_enemy(target)
	var released: CombatHitScope = shot._plant_hit_scope
	if released != null and released.source_faction == CombatHitScope.Relations.Side.FRIENDLY \
			and is_instance_valid(shot.last_impact_casualty) and shot.last_impact_casualty is Zombie000Base \
			and is_instance_id_valid(released.attacker_id):
		var source := instance_from_id(released.attacker_id) as Zombie000Base
		if is_instance_valid(source) and source.signal_hypno_enemy_killed.has_connections():
			source.report_hypno_kill(shot.last_impact_casualty as Zombie000Base)
	shot.attack_value = base
	continues = shot._resolve_hit_continuation(target,receipt,base,continues)
	if shot.torchwood_infusion != null and not shot.uses_deferred_torchwood_impact():
		shot.note_torchwood_receipt(receipt)
	if report and receipt is Dictionary and not receipt.is_empty() and not bool(receipt.get("duplicate_hit", false)):
		shot.combat_hit_resolved.emit(receipt, shot.global_position, contact_id)
	if context != null:
		context.resolve_hit_kill(shot.last_impact_casualty, reward_frame)
	if has_impact and shot._impact_effect.is_valid():
		dispatch_impact(shot._impact_effect, receipt, first)
	shot._present_native_hit(target, boss_hit, continues, ordinal)
	if shot.payload_impact_effect.is_valid():
		shot.payload_impact_effect.call(target, shot.global_position, shot)
	shot.impact_resolved.emit(target, shot.global_position)
	shot.flush_torchwood_receipts()
	if not continues:
		shot._finish_projectile(Bullet000NormBase.ExitCause.TERRAIN if target == null else Bullet000NormBase.ExitCause.IMPACT)
	if nested:
		shot._restore_native_hit(outer)
	else:
		shot._inside_native_hit = false

## 原生与紧凑弹道共用 [param receipt] 的实际承伤者和击前防具。[param first] 保留本弹首次接触语义。
## 无有效承伤者时不调用 [param effect]，表现与范围事件仍使用原碰撞点。
static func dispatch_impact(effect: Callable, receipt: Variant, first: bool) -> void:
	var recipient := HpComponent.hit_recipient(receipt) # 护卫也以自己的击前防具参与击退判定。
	if is_instance_valid(recipient) and effect.is_valid():
		effect.call(recipient, first, first and bool(receipt.get("had_armor2", false)))

## 对 [param target] 扣除 [param damage] 的生命，使用 [param mode]、[param armor] 和 [param bonus]。
## [param play_sfx] 沿用弹种受击声。[param receipt] 和 [param scope] 透传至防具与护卫路由。返回实际死者。
static func apply_zombie_damage(target: Zombie000Base, damage: int, mode: BulletRegistry.AttackMode,
		play_sfx: bool, armor: float, bonus: Vector2i, receipt: Variant = null, scope: CombatHitScope = null) -> Zombie000Base:
	return (target.hp_component as HpComponentZombie).apply_hit(damage, mode, true, play_sfx,
		true, armor, bonus.x, bonus.y, receipt, scope)

## 为紧凑直射弹对已获准的 [param target] 结算 [param base]。按 [param direction] 决定背击，并使用
## [param context] 的防具倍率和逐击奖励，按需向 [param receipt] 写入命中结果，返回实际死者。
static func resolve_linear_zombie(target: Zombie000Base, base: int, direction: Vector2,
		context: PlantAttackContext, receipt: Variant = null) -> Zombie000Base:
	var damage: int = context.damage_for_hit(base, target) if context != null else base # 共享一份来源的多发弹独立计算。
	var reward_frame: int = context.reward_frame_for_hit(damage) if context != null else -1 # 扣血可能同步结束战局。
	var armor: float = context.armor_multiplier if context != null else 1.0 # 普通豌豆与晨星都沿用原生装备路由。
	var mode: BulletRegistry.AttackMode = BulletRegistry.AttackMode.Real if direction.x < 0.0 else BulletRegistry.AttackMode.Norm # 从后方命中可穿盾。
	var casualty: Zombie000Base = apply_zombie_damage(target, damage, mode, true, armor, Vector2i(0, -1), receipt) # 只认生命路由的真实死者。
	if is_instance_valid(target) and is_instance_valid(target.body):
		target.body.body_light()
	if context != null:
		context.resolve_hit_kill(casualty, reward_frame)
	return casualty
