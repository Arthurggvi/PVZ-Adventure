## 敌方固定题目目录。无玩家品质、附魔槽、稀有度或随机抽取；由具体遭遇明确选用。
extends Resource
class_name RiftEnemyAffixCatalog

## 机制的有限合法参数范围；只登记真实执行的机制。
const LIMITS: Dictionary = {
	"entry_shift":[1,6], "entry_immunity":[0.1,30], "entry_haste":[1,5],
	"first_bite":[1,20], "entry_freeze":[0.1,15], "death_move":[0,2],
	"death_blast":[1,1000000], "death_heal":[0.01,1], "death_spawn":[1,8],
	"death_bite":[0,2], "body_cap":[0.01,1], "hit_barrier":[1,50],
	"area_reduction":[0,1], "purge_interval":[0.1,60], "regen_fraction":[0.01,1],
	"bite_leech":[0.01,1], "legion_reduction":[0.01,0.6], "command_rate":[1,5],
	"medic_heal":[0.01,1], "suppress_rate":[0.01,1],
}
## 物理格数、伤害、次数必须是正整数。
const INTEGER_EFFECTS: Array[String] = ["entry_shift","death_blast","death_spawn","hit_barrier"]
## 每种固定词条只定义一个明确的机制字段；资源作为名称及实际参数的权威。
@export var definitions: Dictionary = {}

## 校验所有固定定义；同机制不重复注册，避免叠加含义不明。
func is_valid() -> bool:
	if definitions.is_empty():
		return false
	var seen: Dictionary = {} # 已登记的执行机制。
	for id: Variant in definitions:
		var spec: Variant = definitions[id] # 单条资源声明。
		if not id is String or id.is_empty() or not _valid_spec(spec) or seen.has(spec.effect):
			return false
		seen[spec.effect] = true
	return true

## [param spec] 单条固定机制声明；不接受品质、玩家权重或未知字段。
func _valid_spec(spec: Variant) -> bool:
	if not spec is Dictionary or spec.size()!=4 or not spec.get("name") is String or not spec.get("description") is String or not spec.get("effect") is String:
		return false
	var key: String = spec.effect # 明确已实现机制。
	var value: Variant = spec.get("value") # 独立配置值。
	if not LIMITS.has(key) or not (value is int or value is float) or not is_finite(value):
		return false
	var limits: Array = LIMITS[key] # 合法闭区间。
	return float(value)>=float(limits[0]) and float(value)<=float(limits[1]) and (not key in INTEGER_EFFECTS or PlantCardInstance.is_positive_integer(value))

## [param ids] 遭遇指定的固定词条ID数组。非法或重复返回null；不随机选择或默认回退。
func resolve(ids: Variant) -> Variant:
	if not ids is Array:
		return null
	var rules: Dictionary = {} # 当前独立实例的已冻结机制。
	for id: Variant in ids:
		if not id is String or not definitions.has(id):
			return null
		var spec: Dictionary = definitions[id] # 当前权威定义。
		if not _valid_spec(spec) or rules.has(spec.effect):
			return null
		rules[spec.effect] = spec.value
	return rules

## [param ids] 已合法固定词条，生成便于识别的文字（不影响任何战斗机制）。
func names(ids: Array) -> PackedStringArray:
	var result := PackedStringArray() # 保留遭遇定义顺序。
	for id: String in ids:
		result.append(str(definitions[id].name))
	return result

## [param ids] 已校验词条，返回同一资源中的详细说明。
func descriptions(ids: Array) -> PackedStringArray:
	var result := PackedStringArray() # 不另外维护面板说明表。
	for id: String in ids:
		var spec: Dictionary = definitions[id] # 权威显示与配置。
		result.append("%s：%s" % [spec.name,spec.description])
	return result
