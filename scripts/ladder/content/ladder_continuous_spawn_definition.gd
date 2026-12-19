## 无波次 Boss 讨伐的自然出怪契约；只持有实际物种与等阶的加权候选。
extends RefCounted
class_name LadderContinuousSpawnDefinition

## 刷新间隔，使用有效战斗秒。
var interval_seconds: float
## 每次自然刷新最多实体数，不包含 Boss 的技能召唤。
var batch_count: int
## 独立自然来源存活上限；实际生成仍受全场容量控制。
var live_cap: int
## 每次刷新可消耗的战力预算。
var batch_power: int
## 候选每项包含物种、阶级、实际战力和相对权重。
var candidates: Array[Dictionary] = []

## Consume the frozen natural pool. Unaffordable entries cannot appear in battle or preview.
static func build(data: Dictionary) -> LadderContinuousSpawnDefinition:
	var result := LadderContinuousSpawnDefinition.new()
	result.interval_seconds = float(data.interval)
	result.batch_count = int(data.count)
	result.live_cap = int(data.cap)
	result.batch_power = int(data.power)
	var costs := AdventureZombieTierCatalog.threat_costs()
	for entry: Dictionary in data.pool:
		var species: int = int(entry.species)
		var tier := StringName(entry.tier)
		if not costs.has(tier) or int(entry.weight) <= 0:
			continue
		var cost: int = ceili(float(CharacterRegistry.ZombieSpawnPower.get(species, 0)) * float(costs[tier]))
		if cost > 0 and cost <= result.batch_power:
			result.candidates.append({"species": species, "tier": tier, "cost": cost, "weight": int(entry.weight)})
	if result.candidates.is_empty() or result.interval_seconds <= 0.0 or result.batch_count < 1 or result.live_cap < 1:
		return null
	return result

## [param rng] 是本局独立 RNG，[param budget] 是剩余批次战力；无可负担候选返回空。
func pick(rng: RandomNumberGenerator, budget: int) -> Dictionary:
	var weights := PackedFloat32Array() # 与候选顺序一致，超预算项权重置零。
	var total: float = 0.0 # 避免全零权重调用加权随机。
	for candidate: Dictionary in candidates:
		var weight: float = float(candidate.weight) if int(candidate.cost) <= budget else 0.0
		weights.append(weight)
		total += weight
	if total <= 0.0:
		return {}
	var index: int = rng.rand_weighted(weights) # 原生 RNG 的加权抽样。
	return candidates[index] if index >= 0 and index < candidates.size() else {}
