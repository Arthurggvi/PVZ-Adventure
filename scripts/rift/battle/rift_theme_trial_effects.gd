## 主题试炼的纯参数与独立概率源。正式敌方词条保持原目录；同源取强不叠加。
extends RefCounted
class_name RiftThemeTrialEffects

## 全局作用域及机制边界。倍率不允许把构筑永久冻结或归零。
const GLOBALS: Dictionary={"move_factor":[1.0,2.0],"bite_factor":[1.0,3.0],"bullet_factor":[0.5,1.0],"cold_factor":[1.0,2.0],"heal_factor":[0.4,1.0],"arrival_factor":[0.5,1.0],"area_factor":[1.0,2.0]}
## 概率赋予只作用于计划根实体；原生子体继承全局与原有爆破，不递归获得分裂。
const GRANTS: Array[String]=["command_rate","entry_immunity","death_spawn","regen_fraction","death_heal","death_bite","entry_shift","entry_freeze","area_reduction","hit_barrier","suppress_rate","legion_reduction","death_blast"]
## 已冻结全局倍率与机制概率。
var factors: Dictionary={}
var grants: Dictionary={}

## [param raw] 单项主题试炼资源结构。不存在执行入口的配置拒绝。
static func valid(raw: Dictionary) -> bool:
	if not raw.get("theme") is String or str(raw.theme).is_empty():
		return false
	if raw.has("global_limit"):
		var key: String=str(raw.global_limit)
		if not GLOBALS.has(key) or not raw.has(key) or not raw.has("limit") or raw.size()!=5:
			return false
		var bounds: Array=GLOBALS[key]
		var factor: float=float(raw[key])
		return is_finite(factor) and factor>=float(bounds[0]) and factor<=float(bounds[1]) and factor!=1.0 and is_equal_approx(float(raw.limit),float(bounds[0] if factor<1.0 else bounds[1]))
	var grant: Variant=raw.get("grant")
	if not grant is Dictionary or not grant.get("effect") in GRANTS or not PlantCardInstance.is_positive_integer(grant.get("percent")) or int(grant.percent)>100:
		return false
	var key: String=str(grant.effect)
	var bounds: Array=RiftEnemyAffixCatalog.LIMITS[key]
	var value: float=float(grant.get("value",0))
	if not is_finite(value) or value<float(bounds[0]) or value>float(bounds[1]) or (key in RiftEnemyAffixCatalog.INTEGER_EFFECTS and value!=floorf(value)):
		return false
	if grant.has("by_cycle"):
		if key!="death_blast" or not grant.by_cycle is Array or grant.by_cycle.is_empty() or grant.by_cycle[0]!=grant.value:
			return false
		var previous: int=0
		for amount: Variant in grant.by_cycle:
			if not PlantCardInstance.is_positive_integer(amount) or int(amount)<previous or int(amount)>int(bounds[1]):
				return false
			previous=int(amount)
	return true

## [param definition] 已冻结取得时数值；同机制概率以独立并集叠加。
func add(definition: Dictionary) -> void:
	if definition.has("global_limit"):
		var key: String=str(definition.global_limit)
		var bounds: Array=GLOBALS[key]
		var current: float=factor(key)
		# 已被事件反转至原范围外的来源不得被后续普通试炼抹除。
		factors[key]=clampf(current*float(definition[key]),minf(float(bounds[0]),current),maxf(float(bounds[1]),current))
	if definition.has("grant"):
		var grant: Dictionary=definition.grant
		var key: String=str(grant.effect)
		if not grants.has(key):
			grants[key]=[]
		# 每个历史来源保持自己的取得周期值；只对真正命中的来源取强。
		grants[key].append({"chance":float(grant.percent)/100.0,"value":grant.value,"label":definition.label})

## 事件反转允许与普通试炼相反的倍率；不放宽普通目录校验。
func add_reversed(definition: Dictionary) -> void:
	if definition.has("global_limit"):
		var key: String=str(definition.global_limit)
		factors[key]=clampf(factor(key)*float(definition[key]),0.25,4.0)

## [param key] 全局倍率；无对应试炼为1。
func factor(key: String) -> float:
	return float(factors.get(key,1.0))

## [param entry] 计划根实体，[param seed_value] 房间种子，[param scope] 遭遇与根索引，[param sparse] 浮台棋盘。
func freeze(entry: Dictionary,seed_value: int,scope: String,sparse: bool) -> void:
	var rules: Dictionary={}
	var labels: Array[String]=[]
	var keys: Array=grants.keys()
	keys.sort()
	for key: String in keys:
		if sparse and key=="entry_shift":
			continue
		var rng: RandomNumberGenerator=RiftRandom.stream(seed_value,scope+":trial:"+key)
		for rule: Dictionary in grants[key]:
			if not RiftEnemySpawnTraits.compatible(int(entry.species),{key:rule.value}) or rng.randf()>=float(rule.chance):
				continue
			rules[key]=_stronger(key,float(rules.get(key,rule.value)),float(rule.value))
			if not str(rule.label) in labels:
				labels.append(str(rule.label))
	if not rules.is_empty():
		entry["trial_rules"]=rules
		entry["trial_names"]=labels

## [param entry] 已冻结根记录，[param rules] 原固定词条机制；同源取强，保持数值合法。
static func merge(entry: Dictionary,rules: Dictionary) -> bool:
	var weak: Variant=entry.get("trial_rules",{})
	if not weak is Dictionary:
		return false
	for key: String in weak:
		if not key in GRANTS:
			return false
		var value: float=float(weak[key])
		var bounds: Array=RiftEnemyAffixCatalog.LIMITS[key]
		if not is_finite(value) or value<float(bounds[0]) or value>float(bounds[1]):
			return false
		rules[key]=_stronger(key,float(rules.get(key,value)),value)
	return true

## [param key] 同源机制，[param a]、[param b] 两个候选真实数值。
static func _stronger(key: String,a: float,b: float) -> float:
	return minf(a,b) if key=="suppress_rate" else maxf(a,b)
