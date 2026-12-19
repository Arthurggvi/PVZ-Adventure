## 原版窝瓜落地结算；普通关卡与已提交的目标动作共用，不持有额外战场状态。
extends RefCounted

static func resolve(source: Plant018Squash) -> void:
	# 多个受击区域属于同一角色时只伤害一次。
	var seen_ids: Dictionary[int, bool] = {}
	# 当前落地区域，不使用起跳前的目标作为必中的依据。
	for area_reference: Variant in source.area_2d_squash_attack.get_overlapping_areas():
		if not is_instance_valid(area_reference):
			continue
		# 伤害回调可能释放后续区域，确认有效后才转换。
		var area := area_reference as Area2D
		# 非角色区域安全跳过，不强制转换成普通僵尸。
		var enemy := area.owner as Character000Base
		if not is_instance_valid(enemy) or enemy.is_death or enemy.is_queued_for_deletion() or not enemy.phase_allows_hit():
			continue
		# 本次攻击已处理的角色编号。
		var instance_id: int = enemy.get_instance_id()
		if seen_ids.has(instance_id):
			continue
		seen_ids[instance_id] = true
		if enemy is ZB000Base or (enemy is EnemyStructureBase and enemy.lane == source.lane):
			if (source.can_attack_zombie_status & Zombie000Base.E_BeAttackStatusZombie.IsNorm) != 0:
				# 僵王伤害入口再次检查受击窗口，致死时保留状态机死亡演出。
				var damage: int=source.battle_damage(source.attack_value) # 真实灰烬式单次压砸遵守可选遭遇上限。
				if enemy is ZB000Base:
					damage=enemy.encounter_ash_cap(damage)
				enemy.be_attacked_bullet(damage,BulletRegistry.AttackMode.Penetration,false,false)
		elif enemy is Zombie000Base and enemy.lane == source.lane:
			if (enemy.curr_be_attack_status & source.can_attack_zombie_status) != 0:
				enemy.be_squash(source.battle_damage(source.attack_value))

## 原生脚点或僵王的真实受击中心。
static func target_x(enemy: Character000Base) -> float:
	return enemy.hurt_box_component.global_position.x if enemy is ZB000Base else enemy.shadow.global_position.x
