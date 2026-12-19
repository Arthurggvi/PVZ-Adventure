## 原生出生及Boss适配；仅此执行层将纯试炼参数投影到实际组件。
extends RefCounted
class_name RiftTrialSpawnAdapter

## [param projection] 已冻结试炼，[param zombie] 已应用原生等阶的树外角色；复用血池及破损阈值组件。
static func apply_health(projection: RiftTrialProjection,zombie: Zombie000Base) -> bool:
	if not is_finite(projection.body_factor) or not is_finite(projection.armor_factor) or projection.body_factor <= 0.0 or projection.armor_factor <= 0.0:
		return false
	if is_equal_approx(projection.body_factor, 1.0) and is_equal_approx(projection.armor_factor, 1.0):
		return true
	var health: HpComponentZombie = zombie.get_node_or_null("HpComponent") as HpComponentZombie # 树外真实生命组件。
	if health == null or zombie.is_inside_tree():
		return false
	if float(health.max_hp) * projection.body_factor > PlantCardInstance.MAX_JSON_INTEGER or float(health.max_hp_armor1) * projection.armor_factor > PlantCardInstance.MAX_JSON_INTEGER or float(health.max_hp_armor2) * projection.armor_factor > PlantCardInstance.MAX_JSON_INTEGER:
		return false
	health.max_hp = maxi(1, AdventureZombieTierCatalog.scaled(health.max_hp, projection.body_factor))
	health.max_hp_armor1 = AdventureZombieTierCatalog.scaled(health.max_hp_armor1, projection.armor_factor)
	health.max_hp_armor2 = AdventureZombieTierCatalog.scaled(health.max_hp_armor2, projection.armor_factor)
	if health.scale_death_hp_on_promotion:
		health.death_hp = AdventureZombieTierCatalog.scaled(health.death_hp, projection.body_factor)
	health.combat_minimum_hp = AdventureZombieTierCatalog.scaled(health.combat_minimum_hp, projection.body_factor)
	var stages: HpStageChangeComponent = zombie.get_node_or_null("HpStageChangeComponent") as HpStageChangeComponent # 原生阈值权威。
	if stages != null:
		stages.scale_spawn_thresholds(projection.body_factor, projection.armor_factor)
	return true

## [param projection] 已冻结试炼，[param source] 独立 Boss 遭遇资源；返回本场副本，不修改原冒险配置。
static func boss_config(projection: RiftTrialProjection,source: BossEncounterDefinition) -> BossEncounterDefinition:
	if source == null or not is_finite(projection.boss_factor) or projection.boss_factor <= 0.0:
		return null
	var result: BossEncounterDefinition = source.duplicate(true) as BossEncounterDefinition # 工厂仍负责入树前血量缩放。
	result.max_health_multiplier *= projection.boss_factor
	return result

## [param projection] 本场，[param zombie] 入树前已应用原生等阶的敌人。
static func apply_bite(projection: RiftTrialProjection,zombie: Zombie000Base) -> void:
	var attack: AttackComponentZombieNorm=zombie.get_node_or_null("AttackComponent") as AttackComponentZombieNorm
	if attack!=null:
		attack.init_attack_value_per_min=roundi(attack.init_attack_value_per_min*projection.theme_effects.factor("bite_factor"))

## [param projection] 本场，[param plant] 实际树外植物，[param health] 原生生命组件。
static func apply_plant(projection: RiftTrialProjection,plant: Plant000Base,health: HpComponent) -> void:
	plant.cold_duration_factor=projection.theme_effects.factor("cold_factor")
	health.incoming_heal_factor=projection.theme_effects.factor("heal_factor")
	if health is HpComponentPlant:
		health.area_damage_taken_factor=projection.theme_effects.factor("area_factor")
