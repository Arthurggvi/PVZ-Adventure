## 家园工作台的配方与工时。只接受正式植物合成用料，成品在投料时确定。
extends RefCounted

## 产出肥料的实物身份。
const MIXER := &"fertilizer_mixer"
## 产出生长剂的实物身份。
const CATALYST := &"growth_catalyst"
## 只做同级升阶的实物身份。
const BENCH := &"lab_bench"
## 两台机器每批合计消耗的配方材料数，允许混搭。
const MATERIAL_COUNT := 20
## 实验台每批消耗同一背包身份的数量。
const MERGE_COUNT := 3
## 基础制作的整批等待时间，单位为真实秒。
const DURATION := 6 * 3600
## 实验台合成 S 级成品所需的真实秒数，独立于基础工时。
const S_DURATION := 12 * 3600
## 两台机器只会随机产出前三档道具。
const RANDOM_TIERS := 3
## 从正式配方表去重，不把同属材料分类的角色晶石等物品当成植物材料。
static var _ingredients := _recipe_materials()

## 汇总全部植物合成配方所需的材料 ID，按配方首次使用顺序排列。
static func _recipe_materials() -> Dictionary:
	var ingredients := {} # 用身份作键同时支持常数时间投料校验。
	for recipe: Array in AdventureRecipeCatalog.INGREDIENTS.values(): # 不计配方书本身。
		for id: String in recipe: # 同种材料可供多种植物使用。
			ingredients[id] = true
	return ingredients

## [param asset] 是三种工作台之一时才提供制作入口。
static func is_station(asset: StringName) -> bool:
	return asset in [MIXER, CATALYST, BENCH]

## 返回机器 [param asset] 的升序道具列表，未知设备没有随机产物。
static func series(asset: StringName) -> Array:
	if asset == MIXER:
		return ItemRegistry.FERTILIZER_IDS
	if asset == CATALYST:
		return ItemRegistry.GROWTH_AGENT_IDS
	return []

## 返回 [param item] 的同类下一档，未知物品和满级物品没有后继。
static func upgrade(item: String) -> String:
	for machine: StringName in [MIXER, CATALYST]: # 两个系列的相同档位不可混用。
		var tiers := series(machine) # 复用研究室可消耗的正式道具顺序。
		var index := tiers.find(item) # -1 表示本系列内不存在。
		if index >= 0 and index + 1 < tiers.size():
			return tiers[index + 1]
	return ""

## 从 [param items] 取出 [param asset] 可用的库存快照。保留未满三份的升级材料供查看。
static func available(asset: StringName, items: Dictionary) -> Dictionary:
	var result := {} # 只交给面板已持有且可投入的道具。
	if not is_station(asset):
		return result
	for id: String in items: # 仍会在正式提交时重新核对数量。
		var accepted := not upgrade(id).is_empty() if asset == BENCH else _ingredients.has(id) # 升阶与混料互斥。
		if accepted and items[id] > 0:
			result[id] = items[id]
	return result

## 为 [param asset] 校验投料 [param inputs]、当前库存 [param items]，返回唯一产物，拒绝时返回空串。
static func produce(asset: StringName, inputs: Dictionary, items: Dictionary) -> String:
	if not is_station(asset) or inputs.is_empty() or inputs.size() > MATERIAL_COUNT:
		return ""
	var total := 0 # 只累加已验证的正整数量。
	for id: Variant in inputs: # 防止同一材料存在多种键表示或使用负数抵扣。
		if not id is String or not inputs[id] is int or inputs[id] <= 0 or inputs[id] > MATERIAL_COUNT \
				or inputs[id] > items.get(id, 0):
			return ""
		if asset == BENCH:
			return upgrade(id) if inputs.size() == 1 and inputs[id] == MERGE_COUNT else ""
		if not _ingredients.has(id):
			return ""
		total += inputs[id]
	return series(asset)[randi_range(0, RANDOM_TIERS - 1)] if total == MATERIAL_COUNT else ""

## 检查工作台 [param asset] 是否可能产出 [param item]，防止无效成品或跨系列领取。
static func valid_output(asset: StringName, item: String) -> bool:
	if asset == BENCH:
		return series(MIXER).find(item) > 0 or series(CATALYST).find(item) > 0
	var tier := series(asset).find(item) # 机器只会产出本系列前三档。
	return tier >= 0 and tier < RANDOM_TIERS

## 按开工时确定的成品 [param output] 计算整批工时（秒）。混料设备不可能抽到 S 级。
static func duration_for(output: String) -> int:
	return S_DURATION if output in [ItemRegistry.S_FERTILIZER, ItemRegistry.S_GROWTH_AGENT] else DURATION

## 返回有效记录 [param job] 的剩余秒数。[param now] 取统一逻辑时钟，无有效时间时返回 -1。
static func remaining(job: Dictionary, now: int) -> int:
	return maxi(0, int(job.started_at) + duration_for(job.output) - now) if now > 0 else -1
