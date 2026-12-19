## 伊芙的技能命中统一结算；启明星只在该次真实血池损失后独立判定。
extends RefCounted

## [param context] 为当前伊芙或借用技能身份；[param scope] 由同次攻击共享。
## [param charm] 是主动的原生魅惑概率，[param slow]、[param silence] 为原生状态秒数。
## [param random] 为技能独立随机流。[param receipt] 可接收原生承伤回执，每次调用先清空。
static func apply(context: CharacterSkillContext, target: Character000Base, damage: int, scope: CombatHitScope,
		charm: float, slow: float, silence: float, random: RandomNumberGenerator, receipt: Dictionary = {}) -> bool:
	receipt.clear()
	if not CharacterSkillTargetQuery.is_valid_hostile(context, target):
		return false
	target.be_attacked_bullet(damage, BulletRegistry.AttackMode.Norm, true, false, 0, -1, receipt, scope)
	var lost: bool = int(receipt.get("actual_loss", 0)) > 0
	if bool(receipt.get("duplicate_hit", false)) or not context.is_active():
		return lost
	var victim: Zombie000Base = HpComponent.hit_recipient(receipt) as Zombie000Base # 代伤时只判实际承伤者。
	if not CharacterSkillTargetQuery.can_receive_negative(context, victim):
		return lost
	if slow > 0.0:
		AdventureDeepCold.apply_to(victim, context.state_source(), slow, 0.0, AdventureIceShroomCast.ALL_ZOMBIE_STATUSES)
	if silence > 0.0:
		AdventurePlantNegativeEffects.apply(victim, AdventurePlantNegativeEffects.Kind.SILENCE, 0, silence)
	# 两次判定独立；主动魅惑成功后不对已转阵营单位重复施效。
	var extra: float = context.game.character_skill_runtime.eve_charm_chance() if lost else 0.0
	var base_success: bool = charm > 0.0 and random.randf() < charm
	var extra_success: bool = extra > 0.0 and random.randf() < extra
	if base_success or extra_success:
		var converted: bool = AdventurePlantNegativeEffects.apply(victim, AdventurePlantNegativeEffects.Kind.CHARM) # 原生回执确认阵营确实改变。
		if (converted and extra_success and not base_success
				and is_instance_valid(context.game) and is_instance_valid(context.game.bombs)):
			var battle: RepeaterShotContext = context.state_source() # 表现沿用只读战局身份，结算或换场就退场。
			if battle != null and is_instance_valid(victim):
				var visual: Script = load("res://scripts/adventure/skills/city_life/eve_dawn.gd") if context.outfit_id() == EquipmentCatalog.EVE_TRAFFIC else load("res://scripts/adventure/skills/eve_dawn_star_visual.gd") # 被动独立于所有主动技能画面，首次成功转阵营才载入。
				context.game.bombs.add_child(visual.new(battle, victim.get_instance_id()))
	return lost
