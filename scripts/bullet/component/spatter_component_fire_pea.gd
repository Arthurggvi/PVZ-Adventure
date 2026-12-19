extends SpatterComponent
## 火豌豆实际造成的溅射伤害也能点燃探险家的火把。


## 原版防火、同行、目标数分摊只作用于原生火豆；独立弹药模式保留自己的协议。
func _classic() -> bool:
	var projectile: Bullet000NormBase = get_parent() as Bullet000NormBase
	return projectile != null and projectile.use_native_payload_status

func _can_spatter_character(enemy: Character000Base, lane: int) -> bool:
	if not super(enemy, lane):
		return false
	if not _classic():
		return true
	return not Bullet006PeaFire.is_fire_resistant(enemy) and (not enemy is Zombie000Base or not enemy.is_hypno)

## 火炬生成的火豆先应用独立预算；天然火豆保留原版三分之一及原分摊。
func _splash_damage_for_count(count: int) -> int:
	if not _classic():
		return super(count)
	var base: int = sum_attack_value
	var projectile: Bullet000NormBase = get_parent() as Bullet000NormBase
	# 贯穿的每段衰减同时影响由火炬产生的本次原生溅射，避免后续火豆溅射回到满伤。
	if projectile != null and projectile.last_torchwood_column >= 0 and not projectile.promotion_hit_factors.is_empty():
		var index: int = clampi(projectile.impact_ordinal() - 1, 0, projectile.promotion_hit_factors.size() - 1)
		base = maxi(0, roundi(float(base) * projectile.promotion_hit_factors[index]))
	if projectile is Bullet006PeaFire and projectile.torchwood_generated_splash:
		return mini(base / Bullet000Base.TorchRules.FIRE_SPLASH_TARGET_DIVISOR,
			(base / Bullet000Base.TorchRules.FIRE_SPLASH_TOTAL_DIVISOR) / maxi(1, count))
	var splash: int = base / 3 # 天然火豆原版分摊。
	if splash * count > base:
		splash = maxi(1, base * base / (splash * count * 3))
	return splash

## [param enemy] 溅射命中的有效目标。
## [param damage_per_enemy] 本次分摊的溅射伤害。
func attack_enemy(enemy: Character000Base, damage_per_enemy: int, receipt: Variant = null) -> void:
	# 实际扣血量用于区分有效火伤和免疫、格挡。
	var hp_before: int = enemy.hp_component.get_all_hp() if enemy is Zombie027Explorer else 0 # 普通目标无需为火把重燃读取血池。
	var scope := CombatHitScope.for_cause(CombatHitScope.DeathCause.FIRE) # 仅溅射触发对应反应，直击仍为普通火伤。
	scope.hit_tags = CombatHitScope.HitTag.FIRE_SPLASH
	enemy.be_attacked_bullet(damage_per_enemy, damage_mode, true, false, 0, -1, receipt, scope)
	if receipt is Dictionary:
		receipt["hit_tags"] = scope.hit_tags # 火炬结算沿用本次火焰溅射已经触发的反应。
	if is_instance_valid(enemy) and enemy is Zombie027Explorer \
		and enemy.hp_component.get_all_hp() < hp_before:
		enemy.relight_from_fire()
