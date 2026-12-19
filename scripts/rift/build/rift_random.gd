## 乱流纯随机原语。所有随机用途明确传入种子；加权抽取不修改输入或使用全局随机。
extends RefCounted
class_name RiftRandom

## 单项配置权重上界，保障合法槽数与附魔数组的乘积和在整数随机区间内。
const MAX_WEIGHT: int = 1000
## Godot 整数抽取的安全总权重上界。
const MAX_TOTAL: int = 2147483647

## [param seed_value] 局种子，[param scope] 稳定用途；与旧路线抽取保持同一派生算法。
static func stream(seed_value: int, scope: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new() # 独立流，不接触其他随机次数。
	rng.seed = hash([seed_value, scope])
	return rng

## [param value] 单个配置权重；零表示禁用。
static func valid_weight(value: Variant) -> bool:
	return PlantCardInstance.is_nonnegative_integer(value) and int(value) <= MAX_WEIGHT

## [param values] 权重列表，[param count] 必须的固定长度。至少一项启用。
static func valid_weights(values: Array, count: int) -> bool:
	if values.size() != count:
		return false
	var total: int = 0 # 正整数权重总和。
	for value: Variant in values: # 明确拒绝负数、非整数及越界。
		if not valid_weight(value):
			return false
		total += int(value)
	return total > 0

## [param weights] 已校验的非负整数权重（允许合法乘积），[param rng] 当前独立流。
## 返回索引，无正权重或溢出时返回-1。不会重抽空档。
static func weighted_index(weights: Array, rng: RandomNumberGenerator) -> int:
	var total: int = 0 # 所有启用项的整数权重。
	for weight: int in weights:
		if weight < 0 or weight > MAX_TOTAL - total:
			return -1
		total += weight
	if total <= 0:
		return -1
	var roll: int = rng.randi_range(1, total) # 各权重占连续整数区间。
	for index: int in weights.size(): # 稳定输入顺序。
		roll -= int(weights[index])
		if roll <= 0:
			return index
	return -1
