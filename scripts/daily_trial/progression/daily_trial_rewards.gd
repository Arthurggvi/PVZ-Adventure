## 每日奖励抽取与书目校验；只读取现有转职及道具目录，不发放资产。
extends RefCounted
class_name DailyTrialRewards

## 试炼奖励使用研究室强化保护道具，而不是战场花盆植物。
const POT_ID: String = "seedling_pot"
## 五级生长剂的正式库存 ID。
const GROWTH_ID: String = "growth_agent_lv5"
## 五级肥料的正式库存 ID。
const FERTILIZER_ID: String = "fertilizer_lv5"
## 每日首胜固定育苗花盆数量。
const POTS: int = 30
## 每日首胜固定金币数量。
const COINS: int = 50000
## 每日首胜固定五级生长剂与五级肥料的各自数量。
const ENHANCEMENT_COUNT: int = 1

## [param state] 为档案，[param rng] 为当天独立随机源，[param previous] 为前一天的植物。
## 按植物均匀抽样，再抽取同植物合法的一至四转分支。
static func draw(state: AdventureState, rng: RandomNumberGenerator, previous: int) -> Dictionary:
	var by_plant: Dictionary = {} # 每个已发现植物的四阶候选书目。
	var discovered: Dictionary = state.almanac_discoveries.duplicate() # 旧档已持有卡同样视为已解锁。
	for card: PlantCardInstance in state.cards.values(): # 实际拥有物种。
		discovered["plant:%d" % card.plant_type] = true
	var ids: Array = AdventurePromotionCatalog.BOOKS.keys() # 稳定排序避免目录遍历顺序改变结果。
	ids.sort()
	for id: String in ids: # 真实库存物品 ID。
		var book: Dictionary = AdventurePromotionCatalog.BOOKS[id] # 现有权威书目。
		var plant: int = int(book.plant_type) # 植物物种。
		var tier: int = int(book.tier) # 一至四阶。
		if tier < 1 or tier > 4 or not ItemRegistry.has_item(id) or not discovered.has("plant:%d" % plant):
			continue
		if not by_plant.has(plant):
			by_plant[plant] = [[], [], [], []]
		by_plant[plant][tier - 1].append(id)
	var chains: Dictionary = {} # 仅包含至少存在一套完整合法转职链的植物。
	for plant: int in by_plant: # 逐植物筛选完整路线。
		var valid: Array = [] # 一条路线包含四本真实书。
		_collect(plant, by_plant[plant], [], valid)
		if not valid.is_empty():
			chains[plant] = valid
	var pool: Array = chains.keys() # 每个物种仅占一个抽签位置。
	pool.sort()
	if pool.size() > 1:
		pool.erase(previous)
	if pool.is_empty():
		return {}
	var plant: int = pool[rng.randi_range(0, pool.size() - 1)] # 本日唯一奖励物种。
	var choices: Array = chains[plant] # 该物种的合法链。
	return {"plant": plant, "books": choices[rng.randi_range(0, choices.size() - 1)],
		"pots": POTS, "coins": COINS, "growth_agents": ENHANCEMENT_COUNT, "fertilizers": ENHANCEMENT_COUNT}

## 根据 [param offer] 返回冻结的非书本道具清单；旧版快照不补发未承诺的道具。
static func material_rewards(offer: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary] = [] # 供原子发放、预览与结报共同读取。
	var ids: Dictionary = {"pots": POT_ID, "growth_agents": GROWTH_ID, "fertilizers": FERTILIZER_ID} # 冻结字段到道具 ID。
	for key: String in ids: # 固定显示顺序。
		var count: int = int(offer.get(key, 0)) # 旧版缺省为零。
		if count > 0:
			rows.append({"id": ids[key], "count": count})
	return rows

## [param plant] 物种，[param tiers] 四阶候选，[param prefix] 当前路线，[param output] 合法完整路线。
static func _collect(plant: int, tiers: Array, prefix: Array, output: Array) -> void:
	if prefix.size() == 4:
		if valid_books(plant, prefix):
			output.append(prefix.duplicate())
		return
	for id: String in tiers[prefix.size()]: # 每阶可能存在多个不同分支。
		var next: Array = prefix.duplicate() # 分支不共享可写数组。
		next.append(id)
		_collect(plant, tiers, next, output)

## [param plant] 为奖励物种，[param books] 按阶数排列的实际书目；验证前置互斥约束。
static func valid_books(plant: int, books: Variant) -> bool:
	if not books is Array or books.size() != 4 or not PlantCardInstance.is_plant_type(plant):
		return false
	var snapshot: Dictionary = {"plant_type": plant} # 仅供转职目录纯链校验。
	for index: int in range(4): # 一阶至四阶。
		var id: Variant = books[index] # 本阶物品 ID。
		if not id is String or not ItemRegistry.has_item(id):
			return false
		snapshot["promotion_%d" % (index + 1)] = id
	return AdventurePromotionCatalog.is_valid_snapshot_chain(snapshot)
