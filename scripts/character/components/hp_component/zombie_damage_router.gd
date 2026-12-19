## The only authority for zombie damage-mode routing. Calling HpComponentZombie
## resolves block/DR/shields once before entering; bowling/hammer specify their
## own impact payload. Effect-trigger callbacks can grant armor mid-hit.
extends RefCounted
class_name ZombieDamageRouter

## 对 [param hp] 按 [param bullet_mode] 分流 [param attack_value]；返回本体、一类、二类受击位标志。
## [param armor_multiplier] 只传给装备防具，保留穿透、背击与脚本强制扣血规则。
## [param receipt] 为可选本击回执，扣本体前记录实际容量，不受随后回调的治疗影响。
## [param hit_scope] 可在最终扣除生命前观察本击；强制血量调整不进入观察口。
static func route(hp: HpComponentZombie, bullet_mode: BulletRegistry.AttackMode,
        attack_value: int, armor_multiplier: float = 1.0, receipt: Variant = null,
        hit_scope: CombatHitScope = null) -> int:
	var flag_loss: int = 0
	# 明确本体流失仍使用原生本体扣血、单击上限、死亡与回执。
	if hit_scope != null and hit_scope.direct_health_loss and not hp._bypass_damage_block:
		if hp.is_damage_immune() or hp.is_death:
			return 0
		var loss: int = mini(attack_value, maxi(0,hp.curr_hp - hp.combat_minimum_hp))
		if hit_scope.maximum_health_loss:
			# 冥炎不突破真实免疫或存活下限，不可将僵王误路由到削上限分支。
			if not hp.owner_character is Zombie000Base or hp.combat_minimum_hp > maxi(0, hp.death_hp):
				return 0
			if loss > 0:
				hp.max_hp = maxi(maxi(1, hp.death_hp), hp.max_hp - attack_value)
		if loss > 0:
			# 仅明确的冥炎和斩戈直扣绕过单击上限；其他技能直扣保持原行为。
			_lose_body(hp, loss, receipt, hit_scope, false,
				not (hit_scope.maximum_health_loss or hit_scope.execute_fraction > 0.0))
			return 1
		return 0
	# 特殊模式自身决定主伤；普通模式已由实际承伤组件完成减伤。
	var special: bool=bullet_mode in [BulletRegistry.AttackMode.BowlingFront,BulletRegistry.AttackMode.BowlingSide,BulletRegistry.AttackMode.Hammer]
	if special:
		var multiplier: float = hit_scope.special_damage_multiplier if hit_scope != null else 1.0 # 护卫实际装备决定基础值，离手强化只乘一次。
		attack_value=hp.reduce_area_damage(hp.resolve_damage(roundi(_special_amount(hp,bullet_mode)*multiplier)),hit_scope)
	if hp.hit_barrier_charges>0 and attack_value>0 and not hp._bypass_damage_block and not hp.is_death and not hp.is_damage_immune():
		hp.hit_barrier_charges-=1 # 一次实际攻击只消费一层，穿透/破甲不重复扣层。
		return _barrier_hit(hp,bullet_mode,receipt,hit_scope)
	attack_value=hp._absorb_bonus_armor(attack_value)
	if hit_scope != null and hit_scope.ignore_equipment and not hp._bypass_damage_block:
		if attack_value > 0 and hp.curr_hp > 0:
			_lose_body(hp, attack_value, receipt, hit_scope)
			return 1
		return 0
	match bullet_mode:
		## 普通子弹
		BulletRegistry.AttackMode.Norm:
			if hp.curr_hp_armor2 > 0 and attack_value > 0:
				attack_value = hp._hit_armor2(attack_value, armor_multiplier, receipt)
				flag_loss |= 4
				if hp.is_damage_immune() and not hp._bypass_damage_block:
					attack_value = 0
				else:
					attack_value = hp._absorb_bonus_armor(attack_value)
			if hp.curr_hp_armor1 > 0 and attack_value > 0:
				attack_value = hp._hit_armor1(attack_value, armor_multiplier, receipt)
				flag_loss |= 2
				attack_value = hp._absorb_bonus_armor(attack_value)
			if hp.curr_hp > 0 and attack_value > 0:
				_lose_body(hp, attack_value, receipt, hit_scope)
				flag_loss |= 1

		## Penetration hits outer armor separately and preserves its original
		## inner-armor/body behavior; only the outer pool receives gear-specific DR.
		BulletRegistry.AttackMode.Penetration:
			if hp.curr_hp_armor2 > 0 and attack_value > 0:
				hp._hit_armor2(attack_value, armor_multiplier, receipt)
				flag_loss |= 4
				if hp.is_damage_immune() and not hp._bypass_damage_block:
					attack_value = 0
				else:
					attack_value = hp._absorb_bonus_armor(attack_value)
			if hp.curr_hp_armor1 > 0 and attack_value > 0:
				attack_value = hp._hit_armor1(attack_value, armor_multiplier, receipt)
				flag_loss |= 2
				attack_value = hp._absorb_bonus_armor(attack_value)
			if hp.curr_hp > 0 and attack_value > 0:
				_lose_body(hp, attack_value, receipt, hit_scope)
				flag_loss |= 1

		BulletRegistry.AttackMode.Real:
			if hp.curr_hp_armor1 > 0 and attack_value > 0:
				attack_value = hp._hit_armor1(attack_value, armor_multiplier, receipt)
				flag_loss |= 2
				attack_value = hp._absorb_bonus_armor(attack_value)
			if hp.curr_hp > 0 and attack_value > 0:
				_lose_body(hp, attack_value, receipt, hit_scope)
				flag_loss |= 1

		## Front/side bowling and hammer use one resolved payload per impact.
		## This avoids double block/DR on a hit that crosses multiple pools.
		BulletRegistry.AttackMode.BowlingFront:
			var front_damage: int=attack_value # 已在统一入口解析特殊伤害与屏障。
			if front_damage > 0:
				if hp.curr_hp_armor2 > 0:
					hp._hit_armor2(front_damage, armor_multiplier, receipt)
					flag_loss |= 4
				elif hp.curr_hp_armor1 > 0:
					hp._hit_armor1(front_damage, armor_multiplier, receipt)
					flag_loss |= 2
				else:
					_lose_body(hp, front_damage, receipt, hit_scope)
					flag_loss |= 1

		BulletRegistry.AttackMode.BowlingSide:
			var side_damage: int=attack_value # 已在统一入口解析特殊伤害与屏障。
			if side_damage > 0:
				if hp.curr_hp_armor2 > 0:
					hp._hit_armor2(side_damage, armor_multiplier, receipt)
					flag_loss |= 4
				elif hp.curr_hp_armor1 > 0:
					hp._hit_armor1(side_damage, armor_multiplier, receipt)
					flag_loss |= 2
				else:
					_lose_body(hp, side_damage, receipt, hit_scope)
					flag_loss |= 1

		BulletRegistry.AttackMode.Hammer:
			var hammer_damage: int=attack_value # 已在统一入口解析特殊伤害与屏障。
			if hammer_damage > 0:
				if hp.curr_hp_armor1 > 0:
					hp._hit_armor1(hammer_damage, armor_multiplier, receipt)
					flag_loss |= 2
				elif hp.curr_hp > 0:
					_lose_body(hp, hammer_damage, receipt, hit_scope)
					flag_loss |= 1

	return flag_loss

## 从 [param hp] 本体扣除 [param amount]；[param receipt] 只记录本击真实可消耗的生命。
## 在生命属性发出死亡信号前冻结损失量，保留原有扣血与死亡顺序。
## [param hit_scope] 可在即将致死时冻结姿势，其回调不接管实际死亡。
## [param allow_execution] 控制常规本体处决；[param apply_body_cap] 仅明确直扣可关闭单击上限。
static func _lose_body(hp: HpComponentZombie, amount: int, receipt: Variant,
        hit_scope: CombatHitScope, allow_execution: bool = true, apply_body_cap: bool = true) -> void:
	if not hp._bypass_damage_block and not hp.is_death:
		if hit_scope != null and allow_execution:
			amount=hp.resolve_execution(amount,hit_scope.execute_fraction) # 处决与硬化均由真实本体路由处理。
		if apply_body_cap and hp.body_hit_cap_fraction>0.0:
			amount=mini(amount,maxi(1,floori(hp.max_hp*hp.body_hit_cap_fraction)))
		if hp.combat_body_filter.is_valid():
			amount = clampi(int(hp.combat_body_filter.call(amount, hit_scope, receipt)), 0, amount)
		if hit_scope!=null:
			hit_scope.before_body_loss(hp,amount)
	var unspent: int = 0 # 只计实际进入本体后的超量；防具、格挡和伤害上限均已结算。
	if receipt is Dictionary:
		unspent = maxi(0,amount-hp.curr_hp)
		receipt["body_loss"] = int(receipt.get("body_loss", 0)) + mini(maxi(0, amount), hp.curr_hp)
	var prior_tags: int = hp._body_loss_tags # 死亡观察与嵌套扣血保持各自独立归因。
	hp._body_loss_tags = hit_scope.hit_tags if hit_scope != null else 0
	hp.apply_body_loss(amount, hit_scope.death_cause if hit_scope != null else CombatHitScope.DeathCause.NORMAL)
	hp._body_loss_tags = prior_tags
	if receipt is Dictionary and hp.is_death and not hp._bypass_damage_block:
		receipt["unspent_damage"] = unspent # 未被本击真实血池消费的已结算容量。

## [param hp] 真承伤者，[param mode] 原生特殊模式；返回其原本定义的基础伤害。
static func _special_amount(hp: HpComponentZombie,mode: BulletRegistry.AttackMode) -> int:
	match mode:
		BulletRegistry.AttackMode.BowlingFront:
			return 400 if hp.curr_hp_armor2>0 else (800 if hp.curr_hp_armor1>0 else 1800)
		BulletRegistry.AttackMode.BowlingSide:
			return 800 if hp.curr_hp_armor2<=0 and hp.curr_hp_armor1>0 else 1800
		BulletRegistry.AttackMode.Hammer:
			return 900 if hp.curr_hp_armor1>0 else hp.curr_hp
	return 0

## [param hp] 真承伤者，[param mode] 原分流，[param receipt] 实伤回执，[param scope] 原命中归因。
## 屏障固定只消耗一个实际血池的一点生命；不将穿透复制为多次1点、不让额外处决突破屏障。
static func _barrier_hit(hp: HpComponentZombie,mode: BulletRegistry.AttackMode,receipt: Variant,scope: CombatHitScope) -> int:
	if hp._absorb_bonus_armor(1)==0:
		return 0
	if scope != null and scope.ignore_equipment:
		if hp.curr_hp > 0:
			_lose_body(hp, 1, receipt, scope, false)
			return 1
		return 0
	if hp.curr_hp_armor2>0 and mode not in [BulletRegistry.AttackMode.Real,BulletRegistry.AttackMode.Hammer]:
		hp._hit_armor2(1,1.0,receipt,true)
		return 4
	if hp.curr_hp_armor1>0:
		hp._hit_armor1(1,1.0,receipt,true)
		return 2
	if hp.curr_hp>0:
		_lose_body(hp,1,receipt,scope,false)
		return 1
	return 0
