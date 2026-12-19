## Pure combat progression values for permanent plant card stars.
## The battle adapter applies these to one frozen instance; no save/UI dependencies.
extends RefCounted
class_name AdventurePlantGrowthCatalog

const MAX_STARS := PlantCardInstance.MAX_STARS
const ATTACK_PER_STAR := 1.05
const HEALTH_PER_STAR := 1.04
const SUN_RATE_PER_STAR := 0.015
const SUN_RATE_CAP := 0.15

## [param stars] 为卡片星级，[param plant_type] 为实际物种；未提供物种时返回通用成长曲线。
## 魅惑菇死亡是核心能力，不随星级增加本体生命。
static func modifiers(stars: int, plant_type: int = 0) -> Dictionary:
	if stars < 1 or stars > MAX_STARS:
		return {}
	var result: Dictionary = { # 保留其他通用成长项，仅按物种撤销生命成长。
		"damage": {"flat": 0.0, "percent": pow(ATTACK_PER_STAR, stars) - 1.0},
		"sun_production_rate": {
			"flat": 0.0, "percent": minf(SUN_RATE_CAP, SUN_RATE_PER_STAR * float(stars))
		}
	}
	if plant_type != CharacterRegistry.PlantType.P013HypnoShroom:
		result["max_health"] = {"flat": 0.0, "percent": pow(HEALTH_PER_STAR, stars) - 1.0}
	return result
