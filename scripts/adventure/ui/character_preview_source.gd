## 角色展示身份与按需场景入口；不引入图鉴数值、转职目录或展示脚本。
extends RefCounted

## 返回 [param kind]、[param type_id] 的展示身份，与卡牌工厂共用编号。
static func card_reference(kind: String, type_id: int) -> ResourceCardReference:
	return ResourceCardReference.create(ResourceCardReference.CardType.Plant if kind == "plant" else ResourceCardReference.CardType.Zombie, type_id)

## 返回 [param tier]（1–5）对应的僵尸阶级 ID，顺序读取玩法目录。
static func tier_id(tier: int) -> StringName:
	var ids: Array[StringName] = AdventureZombieTierCatalog.tier_ids() # 与实战阶级共享顺序和稳定标识。
	return ids[clampi(tier - 1, 0, ids.size() - 1)]

## 返回 [param kind]、[param type_id] 的注册场景；只用于读取参数或生成展示副本。
static func scene_for(kind: String, type_id: int) -> PackedScene:
	if kind == "plant":
		return Global.character_registry.get_plant_scene(type_id)
	return Global.character_registry.get_zombie_info(type_id, CharacterRegistry.ZombieInfoAttribute.ZombieScenes) as PackedScene
