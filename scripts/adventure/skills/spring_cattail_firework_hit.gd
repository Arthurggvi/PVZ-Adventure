## 烟花共享3×3真实格判定及原生承伤、灼烧入口。
extends RefCounted

## 在 [param context] 的 [param center] 周围3×3格结算 [param damage]。
## [param burn] 非零时向实际承伤者施加原版灼烧；每次独立爆点各有自己的代伤去重。
static func strike(context: CharacterSkillContext, battle: RepeaterShotContext,
		center: PlantCell, damage: int, burn: float) -> void:
	var cells: Array[PlantCell] = CharacterSkillTargetQuery.grid_footprint(context.board, center) # 缺格不作为有效爆区。
	if cells.is_empty():
		return
	var scope := CombatHitScope.new() # 一次范围事件仅对同一承伤者扣损一次。
	var receipt: Dictionary = {} # 各候选复用同步回执。
	for target: Character000Base in context.hostile_targets(): # 重新读取落地时的真实名单。
		if not battle.is_active() or not context.is_active():
			return
		if not CharacterSkillTargetQuery.is_valid_hostile(context, target):
			continue
		var covered: bool = cells.has(CharacterSkillTargetQuery.grid_target_cell(context.board, target)) # 普通僵尸依照实际所在格。
		if target is ZB000Base and not covered:
			covered = CombatExplosion.overlaps_grid_hurtbox(target, cells, true)
		if not covered:
			continue
		receipt.clear()
		target.be_attacked_bullet(damage, BulletRegistry.AttackMode.Norm, true, false, 0, -1, receipt, scope)
		var recipient: Variant = receipt.get("recipient") # 防护转移以实际受伤者为准。
		if burn > 0.0 and int(receipt.get("actual_loss", 0)) > 0 and is_instance_valid(recipient) and battle.is_active():
			AdventureBurnEffect.apply_to(recipient, burn, Callable(), {"source_active": battle.is_active})
