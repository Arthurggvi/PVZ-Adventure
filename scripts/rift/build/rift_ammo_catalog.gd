## 已批准弹药池及可调整数值，独立于开发路线、起始库存及基座定义。
extends Resource
class_name RiftAmmoCatalog

## 稳定 ID -> 美术来源、基础伤害、容量、射程及命中机制。
@export var definitions: Dictionary = {}

## 检查弹药目录纯数据，不实例化任何原生场景。
func is_valid() -> bool:
	if definitions.is_empty():
		return false
	for id: String in definitions: # 单个独立弹药定义。
		var data: Dictionary = definitions[id] # 所有数值由资源给出。
		if not RiftRarity.valid_definition(data,false) or data.has("affix_limit"):
			return false # 随机实例上限不属于静态弹药定义。
		if id.is_empty() or not data.get("name") is String or not PlantCardInstance.is_positive_integer(data.get("bullet")) or not PlantCardInstance.is_nonnegative_integer(data.get("capacity")) or not PlantCardInstance.is_positive_integer(data.get("damage")):
			return false
		if not int(data.bullet) in [1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 15]:
			return false # 仅审核过的线性/抛射原生素材可用。
		if data.has("skin") and not data.skin in RiftAmmoRules.SKINS:
			return false
		var count: Variant = data.get("split_count", 0) # 非递归星弹派生数。
		if not PlantCardInstance.is_nonnegative_integer(count) or int(count) > 16:
			return false
		if int(count) > 0 and (not data.has("split_range_cells") or not data.has("split_factor")):
			return false
		for key: String in ["range_cells", "split_range_cells", "split_factor", "speed", "minimum_scale"]: # 正数几何、倍率和速度。
			if data.has(key) and (not (data[key] is int or data[key] is float) or not is_finite(data[key]) or float(data[key]) <= 0.0):
				return false
		if data.has("damage_mode") and (not PlantCardInstance.is_nonnegative_integer(data.damage_mode) or not int(data.damage_mode) in [BulletRegistry.AttackMode.Norm, BulletRegistry.AttackMode.Penetration, BulletRegistry.AttackMode.Real]):
			return false
		var effects: Variant = data.get("effects", []) # 组合式效果规则。
		if not RiftAmmoRules.valid_effects(effects):
			return false
		if not RiftAmmoRules.find(effects, "splash").is_empty() and not int(data.bullet) in [6, 12, 15]:
			return false # 复用真实原生溅射区域，不能配置在无区域弹体上。
		var blast: Dictionary = RiftAmmoRules.find(effects, "blast")
		if not blast.is_empty() and (int(blast.rows) % 2 == 0 or not RiftAmmoRules.find(effects, "splash").is_empty() or (int(blast.primary) == 1 and (int(blast.damage) != int(data.damage) or int(data.get("damage_mode",-1)) != BulletRegistry.AttackMode.Penetration))):
			return false
	return true
