## 经典援护的真实选择及单次消费；原生分配负责实际伤害和多份回执。
extends RefCounted
class_name RiftClassicProtection

## [param program] 本场门面，[param actor] 真承伤者，[param scope] 同击资格。
static func candidate(program: RiftAffixProgram,actor: RiftClassicActor,scope: CombatHitScope) -> RiftClassicActor:
	if not program.flags.has("rescue") or (scope!=null and not scope.allow_plant_transfer):
		return null
	var plant: Plant000Base=actor.living()
	if plant==null:
		return null
	for uid: String in program.neighbors(plant):
		var ally: RiftClassicActor=program.classic.actors.get(uid)
		if ally==null or ally.rescue_used or not ally.rules.has("rescue") or ally.living()==null:
			continue
		if ally.living().hp_component is HpComponentPlant and (scope==null or scope.can_claim(ally.living())):
			return ally
	return null

## [param program] 本场门面，[param actor] 原目标，[param amount] 原本致死本体损失，[param scope] 真实归因，[param receipt] 原回执。
## 保护者先消费资格，再实际承伤。其自身护甲、圣盾或免死仍有效，不可再触发另一援护。
static func rescue(program: RiftAffixProgram,actor: RiftClassicActor,amount: int,scope: CombatHitScope,receipt: Variant) -> bool:
	var ally: RiftClassicActor=candidate(program,actor,scope)
	if ally==null:
		return false
	ally.rescue_used=true
	return PlantDamageDistribution.transfer_lethal(ally.living().hp_component as HpComponentPlant,amount,scope,receipt)
