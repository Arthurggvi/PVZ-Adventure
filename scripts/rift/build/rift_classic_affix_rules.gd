## 经典机制参数契约；新增词条复用原目录的品质、对象和上限校验。
extends RefCounted
class_name RiftClassicAffixRules

## 已接入原生机制的闭区间；未实现的词条不得占位注册。
const LIMITS: Dictionary = {
	"multi_fire": [1, 1],
	"twin": [1, 1],
	"haste": [0.15, 0.65],
	"crit": [0.15, 0.5],
	"capacity_add": [1, 1],
	"kill_reset": [1, 1],
	"hit_cooldown": [0.15, 0.55],
	"spinup": [0.03, 0.03],
	"reload_reset": [1, 1],
	"charge": [0.15, 0.15],
	"blood_cost": [0.1, 0.1],
	"blood_growth": [0.2, 0.2],
	"berserker": [0.01, 0.04],
	"bath": [0.08, 0.08],
	"low_groups": [0.25, 0.25],
	"blood_blade": [0.02, 0.02],
	"lifesteal": [0.08, 0.25],
	"bank": [1, 1],
	"blood_contract": [0.05, 0.05],
	"adrenaline": [0.4, 0.4],
	"regen": [0.015, 0.06],
	"doom": [5, 5],
	"shield": [1, 1],
	"block": [15, 100],
	"sturdy": [0.25, 1.2],
	"thorns": [0.25, 1],
	"unyielding": [0.5, 0.5],
	"shot_armor": [0.02, 0.02],
	"adapt": [0.02, 0.02],
	"colony": [1, 1],
	"pea_signal": [0.15, 0.15],
	"nut_guard": [0.08, 0.22],
	"lob_support": [1, 1],
	"ash_faith": [1, 1],
	"same_aura": [0.25, 0.25],
	"diversity": [0.15, 0.15],
	"lone": [1, 1],
	"war_flag": [1, 1],
	"focus": [0.5, 0.5],
	"swallow": [1, 1],
	"darkstar": [0.15, 0.15],
	"summon_master": [0.15, 0.15],
	"death_repeat": [1, 1],
	"requiem": [1, 1],
	"giant": [0.01, 0.01],
	"erosion": [0.02, 0.1],
	"sniper": [0.15, 0.15],
	"spare_damage": [0.04, 0.04],
	"wealth_damage": [0.15, 0.15],
	"interest": [0.1, 0.1],
	"bounty": [2, 5],
	"veteran": [3, 3],
	"treasure": [3, 3],
	"guard_share": [0.5, 0.5],
	"rescue": [1, 1],
	"vengeance_attacks": [3, 3],
	"will_transfer": [1, 1],
	"will_health": [0.5, 0.5],
	"breed": [0.5, 0.5],
	"reserve": [1, 1],
	"execution": [0.05, 0.15],
}
## 离散计数、持续次数和容量只接纳整数。
const INTEGERS: Array[String] = ["multi_fire","twin","capacity_add","block","colony","war_flag","swallow","veteran","treasure","bounty","rescue","vengeance_attacks","will_transfer","reserve"]

## [param key] 已知机制，[param value] 参数。与旧目录统一校验，不维护第二份词条定义。
static func valid(key: String,value: Variant) -> bool:
	if not LIMITS.has(key) or not (value is int or value is float) or not is_finite(value):
		return false
	var bounds: Array = LIMITS[key] # 合法闭区间。
	return float(value)>=float(bounds[0]) and float(value)<=float(bounds[1]) and (not key in INTEGERS or PlantCardInstance.is_nonnegative_integer(value))

## [param values] 冻结组合机制。派生保留被明确允许的被动命中规则，不继承主弹生成权限。
static func impact(values: Dictionary) -> Dictionary:
	var result: Dictionary={} # 每发弹药只保留少量真正参与命中的字段。
	for key: String in ["giant","sniper","focus","erosion","hit_cooldown","lifesteal","kill_reset","bounty","blood_blade","execution"]:
		if values.has(key):
			result[key]=values[key]
	return result

## [param sun] 开战前实际阳光，[param step_bonus] 每50阳光的前段增伤。
## 保留储蓄构筑价值；500内全额、500至1500半额、其后不增伤。
static func wealth_bonus(sun: int,step_bonus: float) -> float:
	var early: int=mini(500,maxi(0,sun)) # 前段持有阳光。
	var tail: int=clampi(sun-500,0,1000) # 次段最多1000阳光。
	return step_bonus*(floorf(early/50.0)+0.5*floorf(tail/50.0))
