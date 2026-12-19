## 纯物种及词条资格；评分预检与实际出生共用，不依赖角色节点。
extends RefCounted
class_name RiftEnemySpawnTraits

## 已核验普通步行入场物种。
const FLASH_SPECIES: Array[int]=[1,2,3,5,6,7,8,20,22,25,26,27,31]
## 已核验原生普通啃咬物种。
const BITE_SPECIES: Array[int]=[1,2,3,4,5,6,7,8,9,10,11,12,15,16,17,18,19,20,22,25,26,27,31,32,33,41,42]
## 稳定出生形态身份；原生枚举映射留在出生适配器。
const ROCKET_FORMS: Array[String]=["bare","cone","bucket"]
## 仅在具备空军和浮台战斗协议的主题使用。
const AIR: Array[int]=[34,38,39,40,41,42]
## 已明确固定实际攻防行的特殊出生适配；实际横向位置仍按保守估价。
const FIXED_LANE_SPECIAL: Array[int]=[30,39,40]

## [param species] 物种，[param rules] 已解析机制；不接受不兼容的敌方题目。
static func compatible(species: int,rules: Dictionary) -> bool:
	if rules.has("entry_shift") and not species in FLASH_SPECIES:
		return false
	return not (rules.has("first_bite") or rules.has("death_bite") or rules.has("bite_leech")) or species in BITE_SPECIES
