## 统一基座出生与战中词条投影。生命上限由原生阶段组件处理；不重新生成现有角色。
extends RefCounted
class_name RiftPlantProjection

## [param snapshot] 冻结基座，含星级、临时比例及当前有效词条。
static func damage(snapshot: Dictionary) -> float:
	var growth: Dictionary=AdventurePlantGrowthCatalog.modifiers(int(snapshot.stars))
	return float(snapshot.get("spawn_scale",1.0))*(1.0+float(growth.get("damage",{}).get("percent",0.0)))*RiftAffixCatalog.multiply_effect(snapshot.affixes,"damage_multiplier")

## [param raw_maximum] 原物种基础上限，[param snapshot] 当前出生配方。返回不含附魔坚韧的本体上限。
static func nominal_health(raw_maximum: int,snapshot: Dictionary) -> int:
	var growth: Dictionary=AdventurePlantGrowthCatalog.modifiers(int(snapshot.stars),int(snapshot.get("species",0))) # 教学样本缺少物种时仍使用通用曲线。
	return maxi(1,roundi(raw_maximum*float(snapshot.get("spawn_scale",1.0))*(1.0+float(growth.get("max_health",{}).get("percent",0.0)))))

## [param nominal] 不含坚韧的成长上限，[param records] 当前有效词条，[param legacy] 本场继承生命加值。
static func maximum(nominal: int,records: Array,legacy: int) -> int:
	return maxi(1,roundi(nominal*(1.0+RiftAffixCatalog.sum_effect(records,"sturdy")))+legacy)

## [param plant] 真实实体或离树植物，[param health] 原生生命组件，[param maximum_hp] 目标上限，[param spawning] 是否首次出生。
static func project_health(plant: Plant000Base,health: HpComponent,maximum_hp: int,spawning: bool) -> void:
	if health.max_hp==maximum_hp:
		return
	var stages: HpStageChangeComponent=plant.get_node_or_null("HpStageChangeComponent") as HpStageChangeComponent
	if stages!=null:
		if spawning:
			stages.set_spawn_max_health(maximum_hp)
		else:
			stages.resize_combat_health(maximum_hp)
	elif spawning:
		health.set_spawn_max_health(maximum_hp)
	else:
		health.resize_combat_health(maximum_hp)

## [param plant] 存活真实基座，[param actor] 当前状态，[param snapshot] 最新临时配方。
static func refresh(plant: Plant000Base,actor: RiftClassicActor,snapshot: Dictionary) -> void:
	plant.set_battle_card_damage_multiplier(damage(snapshot))
	project_health(plant,plant.hp_component,maximum(actor.nominal_health,snapshot.affixes,actor.legacy_health),false)
	var hp: HpComponentPlant=plant.hp_component as HpComponentPlant
	if hp!=null:
		hp.combat_fragile=actor.rules.has("glass")
