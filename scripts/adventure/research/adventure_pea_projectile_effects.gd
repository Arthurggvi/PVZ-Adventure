## 冒险豌豆转职的命中结算；子弹仍由原版投射物组件执行正常伤害。
extends RefCounted
class_name AdventurePeaProjectileEffects

## [param bullet] 已结算直接伤害的原版子弹；[param target] 直接目标。
## [param position] 命中位置；[param skills] 来自权威转职目录的效果参数。
static func impact(target: Character000Base, position: Vector2,
		bullet: Bullet000NormBase, skills: Dictionary) -> void:
	if target == null or not is_instance_valid(bullet):
		return
	var receipt: Variant = bullet._impact_receipt() # 普通弹与换形弹共用实际承伤者的击前防具快照。
	var recipient := HpComponent.hit_recipient(receipt) # 溅射排除原碰撞者，直击控制随转伤。
	if recipient is Zombie000Base and not recipient.is_death and not recipient.is_hypno:
		# 淬火允许击退带防具的僵尸；震撼不影响二类防具。
		var knockback: float = 0.0 # 同弹多个击退词条按最强距离提交一次。
		if skills.has("pea_fire"): # 淬火在发射时已经冻结，洛基换形不重新抽取。
			knockback = float(skills["pea_fire"].get("knockback", 0.0))
		if skills.has("pea_shock") and not receipt.get("had_armor2", false):
			knockback = maxf(knockback, float(skills["pea_shock"].get("knockback", 0.0)))
		if knockback > 0.0:
			recipient.apply_projectile_knockback(knockback)
	if skills.has("pea_splash"):
		_splash(target, position, bullet, skills["pea_splash"])

## 仅在实际命中时遍历一次存活敌人；不按帧扫描、不伤害魅惑僵尸和直击目标。
static func _splash(direct: Character000Base, position: Vector2,
		bullet: Bullet000Base, rule: Dictionary) -> void:
	var game: MainGameManager = Global.main_game
	if not is_instance_valid(game) or not is_instance_valid(game.zombie_manager):
		return
	var radius: float = maxf(0.0, float(rule.get("radius", 0.0)))
	var damage: int = maxi(0, roundi(float(bullet.last_impact_damage) * float(rule.get("damage", 0.0))))
	if damage <= 0 or radius <= 0.0:
		return
	var manager: ZombieManager = game.zombie_manager
	for candidate: Variant in manager.all_zombies_1d.duplicate():
		if not bullet.is_attack_active():
			return
		if not is_instance_valid(candidate):
			continue
		var zombie: Zombie000Base = candidate as Zombie000Base # 同步死亡可能释放后续对象。
		if zombie == direct or zombie == null or zombie.is_death \
				or zombie.is_queued_for_deletion() or zombie.is_hypno \
				or not is_instance_valid(zombie.hurt_box_component) \
				or not zombie.hurt_box_component.is_enabling:
			continue
		if zombie.hurt_box_component.global_position.distance_to(position) <= radius:
			_hit_splash(zombie, damage, bullet)
	if not is_instance_valid(manager.zombie_boss_root):
		return
	for entry: Node in manager.zombie_boss_root.get_children():
		if not bullet.is_attack_active():
			return
		if not is_instance_valid(entry):
			continue
		var boss: ZB000Base = entry as ZB000Base
		if not is_instance_valid(boss) or boss == direct or boss.is_death \
				or not is_instance_valid(boss.hurt_box_component) \
				or not boss.hurt_box_component.is_enabling:
			continue
		if boss.hurt_box_component.global_position.distance_to(position) <= radius:
			_hit_splash(boss, damage, bullet)

## [param target] 的比例溅射已应用母弹伤害倍率；只登记真实承伤者的范围过火资格。
static func _hit_splash(target: Character000Base, damage: int, bullet: Bullet000Base) -> void:
	var receipt: Variant = {} if bullet.torchwood_infusion != null else null # 无过火词条不产生额外字典。
	target.be_attacked_bullet(damage, BulletRegistry.AttackMode.Norm, true, false, 0, -1, receipt)
	bullet.note_torchwood_receipt(receipt, true)
