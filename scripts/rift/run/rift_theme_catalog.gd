## 主题选择、特色物种及难度政策。与实际环境/战斗技能执行分离。
extends Resource
class_name RiftThemeCatalog

## 主题稳定身份 -> 数值规则；原场景与Boss身份仍由循环目录维护。
@export var policies: Dictionary={}
## 特色来源概率、每次复访的预算/生命倍率。
@export var featured_percent: int=75
@export var repeat_budget: float=1.7
@export var repeat_boss: float=1.6
@export var repeat_health: float=1.25

## [param cycle] 循环元数据，[param catalog] 评分权威；不加载美术或场景。
func is_valid(cycle: RiftCycleRules,catalog: RiftBuildCatalog) -> bool:
	if policies.size()!=cycle.themes.size() or featured_percent<0 or featured_percent>100:
		return false
	for factor: float in [repeat_budget,repeat_boss,repeat_health]:
		if not is_finite(factor) or factor<1.0:
			return false
	for id: String in cycle.themes:
		var row: Dictionary=policies.get(id,{}) # 主题原生身份必须显式绑定Boss。
		if row.is_empty() or not cycle.bosses.has(cycle.themes[id].get("native_boss")) or not row.get("weights") is Dictionary or not PlantCardInstance.is_positive_integer(row.get("rank")):
			return false
		for key: String in ["budget","boss_hp","boss_pressure"]:
			var factor: float=float(row.get(key,0))
			if not is_finite(factor) or factor<=0.0:
				return false
		var sum: int=0 # 主题内归一先验。
		for key: String in row.weights:
			if not key.is_valid_int() or catalog.enemy_threat.definition(int(key)).is_empty() or not PlantCardInstance.is_positive_integer(row.weights[key]):
				return false
			sum+=int(row.weights[key])
		if sum!=100 or not row.get("phase") in ["normal","nightmare"] or not row.get("boss_phase") in ["normal","nightmare"] or not row.get("unlock",{}) is Dictionary:
			return false
		for key: String in row.get("unlock",{}):
			if not row.weights.has(key) or not PlantCardInstance.is_positive_integer(row.unlock[key]):
				return false
		for capability: String in ["water","airship","graves"]:
			if row.has(capability) and not row[capability] is bool:
				return false
	return true

## [param id] 当前主题，[param visits] 本轮以前的访问次数。仅用于生成及Boss投影。
func projection(id: String,visits: int) -> Dictionary:
	var result: Dictionary=policies[id].duplicate(true)
	result["featured_percent"]=featured_percent
	result["budget_factor"]=minf(1000.0,float(result.budget)*pow(repeat_budget,visits))
	result["boss_factor"]=minf(1000.0,float(result.boss_hp)*pow(repeat_boss,visits))
	result["health_factor"]=minf(1000.0,pow(repeat_health,visits))
	result["visits"]=visits
	return result

## [param id] 当前主题，[param seed_value] Run种子，[param floor_index] Boss结束层，[param history] 已访问身份（含本轮），[param count] 候选数。
func offers(_id: String,seed_value: int,floor_index: int,history: Array,count: int) -> Array[String]:
	var pool: Array=policies.keys() # 允许立即复访；固定顺序再用独立随机流。
	pool.sort()
	var unseen: Array=[]
	for key: String in pool:
		if not key in history:
			unseen.append(key)
	var rng: RandomNumberGenerator=RiftRandom.stream(seed_value,"theme:%d"%floor_index)
	var result: Array[String]=[]
	if not unseen.is_empty():
		var first: String=unseen[rng.randi_range(0,unseen.size()-1)]
		result.append(first)
		pool.erase(first)
	while result.size()<count and not pool.is_empty():
		result.append(str(pool.pop_at(rng.randi_range(0,pool.size()-1))))
	return result
