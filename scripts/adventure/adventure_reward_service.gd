## 关卡掉落计算及道具入账：独立概率、权重、保底与首通奖励。
## 只处理内存；存档事务边界由 AdventureSession 统一负责。
extends RefCounted
class_name AdventureRewardService

## 首通钱币沿用战场银币、金币与钻石的面额，且不受装备加成。
const FIRST_CLEAR_COIN_VALUES := {"diamond": 1000, "gold": 50, "silver": 10}
## 地区存档中按领取 ID 保存尚未拾取的各面额钱币数量。
const PENDING_FIRST_CLEAR_COINS := "pending_first_clear_coins"
## 每个阶段沿用原有的配方保底结算轮数。
const RECIPE_FLOOR_ROLLS := 2
## 每次清完旗帜波时从该阶段配方池掉出一份配方的概率，[code]1.0[/code] 表示必掉。
const FLAG_RECIPE_CHANCE := 1.0

## 从 [param table] 中按物品 ID 去重后等概率选一份配方；[param rng] 未命中或无候选时返回空 ID。
static func roll_flag_recipe(table: DropTable, rng: RandomNumberGenerator) -> StringName:
	if table == null or (FLAG_RECIPE_CHANCE < 1.0 and rng.randf() >= FLAG_RECIPE_CHANCE):
		return &""
	var recipe_ids: Array[StringName] = [] # 本阶段可以从旗帜波掉出的配方。
	for entry: DropEntryDefinition in table.entries: # 只使用常规阶段掉落表中的条目。
		if entry != null and _is_recipe(entry.asset_id) and not recipe_ids.has(entry.asset_id):
			recipe_ids.append(entry.asset_id)
	if recipe_ids.is_empty():
		return &""
	return recipe_ids[rng.randi_range(0, recipe_ids.size() - 1)]

## 用 [param rng] 抽取 [param table]，返回总奖励与其中计入保底的物品。
## [param effects] 仅修正随机材料和消耗品，固定与补齐奖励保持原配置。
## [param recipe_floor_only] 开启时配方只按固定条目和保底发放，随机配方由旗帜波处理。
static func roll(table: DropTable, rng: RandomNumberGenerator, effects: PlayerEffects = null,
		recipe_floor_only: bool = false) -> Dictionary:
	if table == null or rng == null or not table.validate().is_empty():
		return {"ok": false}
	var items: Dictionary = {}
	var weighted: Array[DropEntryDefinition] = []
	for entry: DropEntryDefinition in table.entries:
		match entry.rule:
			DropEntryDefinition.Rule.GUARANTEED:
				_add_entry(items, entry, entry.quantity_min)
			DropEntryDefinition.Rule.CHANCE:
				if recipe_floor_only and _is_recipe(entry.asset_id):
					continue
				var chance: float = entry.chance # 单条独立随机掉落的基础概率。
				if effects != null:
					var category: String = str(ItemRegistry.get_item_definition(str(entry.asset_id)).get("category", "")) # 区分材料与其他随机道具。
					if category in ["material", "consumable"]:
						chance *= effects.drop_chance_multiplier
					if category == "material":
						chance *= effects.material_drop_chance_multiplier
					chance = minf(chance, 1.0)
				if rng.randf() < chance or chance >= 1.0:
					var quantity: int = _random_quantity(entry, rng, effects) # 生成时只应用一次数量加成。
					if quantity < 1:
						return {"ok": false}
					_add_entry(items, entry, quantity)
			DropEntryDefinition.Rule.WEIGHTED:
				weighted.append(entry)
	for draw: int in range(table.weighted_draw_count): # 每次尝试最多选中一个候选。
		if table.weighted_draw_chance < 1.0 and rng.randf() >= table.weighted_draw_chance:
			continue
		var total := 0
		for option: DropEntryDefinition in weighted:
			total += option.weight
		if total <= 0:
			return {"ok": false}
		var choice: int = rng.randi_range(1, total)
		for i: int in range(weighted.size()):
			var option: DropEntryDefinition = weighted[i]
			choice -= option.weight
			if choice <= 0:
				# 结算时保留共享池原有权重，抽中配方后交给原有的数量保底补齐。
				if not recipe_floor_only or not _is_recipe(option.asset_id):
					var quantity: int = _random_quantity(option, rng, effects) # 加权选中后的数量可加成，权重不整体乘倍。
					if quantity < 1:
						return {"ok": false}
					_add_entry(items, option, quantity)
				if table.weighted_selection == DropTable.WeightedSelection.WITHOUT_REPLACEMENT:
					weighted.remove_at(i)
				break
	var floor_items: Dictionary = {} # 包括已随机抽中且计入保底的份数，供胜利掉落展示。
	if not _fill_floor(items, table, rng, floor_items):
		return {"ok": false}
	return {"ok": true, "items": items, "floor_items": floor_items}

## 用 [param rng] 抽取 [param entry] 数量并应用 [param effects]，最后执行条目上限；溢出返回 -1。
static func _random_quantity(entry: DropEntryDefinition, rng: RandomNumberGenerator, effects: PlayerEffects) -> int:
	var quantity: int = rng.randi_range(entry.quantity_min, entry.quantity_max) # 每个条目只抽一次。
	if effects != null and PlayerEffects.is_random_loot(str(entry.asset_id)):
		quantity = PlayerEffects.scale_amount(quantity, float(effects.loot_multiplier))
	return mini(quantity, entry.quantity_max) if entry.cap_quantity_at_max else quantity

## 按 [param table] 用 [param rng] 向 [param items] 补足保底，并向 [param floor_items] 写入可展示的保底份数。
static func _fill_floor(items: Dictionary, table: DropTable, rng: RandomNumberGenerator,
		floor_items: Dictionary) -> bool:
	var material_ids: Array[String] = [] # 按掉落表顺序去重的素材候选。
	var recipe_ids: Array[String] = [] # 按掉落表顺序去重的图纸候选。
	for entry: DropEntryDefinition in table.entries: # 只将本表中的条目纳入保底。
		var item_id: String = str(entry.asset_id) # 与奖励映射一致的物品键。
		var category: String = str(ItemRegistry.get_item_definition(item_id).get("category", "")) # 用道具分类选择保底池。
		if category == "material" and not material_ids.has(item_id):
			material_ids.append(item_id)
		elif category == "recipe" and not recipe_ids.has(item_id):
			recipe_ids.append(item_id)
	var distinct := 0 # 已计入素材种类保底的种数，每种先展示一份。
	for item_id: String in material_ids: # 优先使用本次已抽中的素材种类。
		if distinct >= table.min_distinct_materials:
			break
		if items.get(item_id, 0) > 0:
			floor_items[item_id] = 1
			distinct += 1
	for item_id: String in material_ids: # 种类不足时按原掉落表顺序补齐。
		if distinct >= table.min_distinct_materials:
			break
		if items.get(item_id, 0) == 0:
			_add(items, item_id, 1)
			floor_items[item_id] = 1
			distinct += 1
	return _fill_quantity(items, material_ids, table.min_material_count, rng, floor_items) \
		and _fill_quantity(items, recipe_ids, table.min_recipe_count, rng, floor_items)

## 从 [param candidates] 用 [param rng] 将 [param items] 补到 [param required] 份。
## [param floor_items] 复用已计入种类保底的份数；不足且无候选时返回 false。
static func _fill_quantity(items: Dictionary, candidates: Array[String], required: int,
		rng: RandomNumberGenerator, floor_items: Dictionary) -> bool:
	var total := 0 # 当前类别已结算的总数。
	var remaining := required # 扣除已展示的份数后，还需计入数量保底的份数。
	for id: String in candidates: # 候选只包含当前类别的去重物品 ID。
		total += int(items.get(id, 0))
		remaining -= int(floor_items.get(id, 0))
	if total < required and candidates.is_empty():
		return false
	for missing: int in range(maxi(0, required - total)): # 每缺一份就随机补一份。
		_add(items, candidates[rng.randi_range(0, candidates.size() - 1)], 1)
	for id: String in candidates: # 从已结算份数中补齐展示，超出保底的部分只进入背包。
		if remaining <= 0:
			break
		var shown: int = int(floor_items.get(id, 0)) # 此物品已计入种类保底的份数。
		var quantity: int = mini(remaining, int(items.get(id, 0)) - shown) # 此物品还能计入数量保底的份数。
		if quantity > 0:
			floor_items[id] = shown + quantity
			remaining -= quantity
	return true

## 把抽中的 [param entry] 写入 [param items]；每份 [param count] 配方可附带一套材料。
static func _add_entry(items: Dictionary, entry: DropEntryDefinition, count: int) -> void:
	_add(items, str(entry.asset_id), count)
	for material_id: String in entry.included_materials(): # 随配方发放，不单独抽概率或装备倍率。
		_add(items, material_id, count)

static func _add(items: Dictionary, id: String, count: int) -> void:
	items[id] = int(items.get(id, 0)) + count

## 判断 [param item_id] 是否是道具目录中的配方。
static func _is_recipe(item_id: StringName) -> bool:
	return str(ItemRegistry.get_item_definition(str(item_id)).get("category", "")) == "recipe"

## 按 [param phase]、[param table]、[param claimed] 与 [param boss_defeated] 合并基础和首通奖励。
## [param rng] 决定本次抽取，[param effects] 的装备只影响随机掉落，每日双倍在合并后结算。
## [param event_items] 为本阶段已抽取的事件账本；统一并入入账和展示计划，不再次抽取或修改玩家资产。
static func prepare(phase: StagePhaseDefinition, table: DropTable,
		claimed: Dictionary, boss_defeated: bool, rng: RandomNumberGenerator, effects: PlayerEffects = null,
		event_items: Dictionary = {}) -> Dictionary:
	var result: Dictionary = roll(table, rng, effects, true) # 首轮结算材料、固定奖励与保底。
	if not result.get("ok", false):
		return {"ok": false}
	var items: Dictionary = result["items"] # 胜利事务入账的总数量。
	var floor_items: Dictionary = result["floor_items"] # 随奖杯展示的保底份数。
	for _draw: int in range(1, RECIPE_FLOOR_ROLLS): # 额外轮次补齐原有配方保底。
		var extra: Dictionary = roll(table, rng, null, true) # 此轮的固定配方与保底数量。
		if not extra.get("ok", false):
			return {"ok": false}
		var extra_items: Dictionary = extra["items"] # 额外轮次中可并入的道具。
		var extra_floor_items: Dictionary = extra["floor_items"] # 此轮计入保底的数量。
		for item_id: String in extra_items: # 额外轮次仅并入图纸，其他类别按首轮结算。
			if not _is_recipe(StringName(item_id)):
				continue
			_add(items, item_id, int(extra_items[item_id]))
			var floor_amount: int = int(extra_floor_items.get(item_id, 0)) # 此图纸在本轮保底内的份数。
			if floor_amount > 0:
				_add(floor_items, item_id, floor_amount)
	var claim_id: String = first_clear_claim_id(phase) # 沿用已有存档的首通领取标记。
	var qualified: bool = not phase.first_clear_requires_boss_kill or boss_defeated
	var first: bool = qualified and not claimed.get(claim_id, false)
	if first:
		for id: StringName in phase.first_clear_items:
			_add(items, str(id), phase.first_clear_items[id])
	result["first_clear_coins"] = {"diamond": 9 if phase.kind == StagePhaseDefinition.Kind.NIGHTMARE else 4,
		"gold": 19, "silver": 5} if first else {}
	result["claim_id"] = claim_id if first else ""
	# 保底仍属于抽取合同；展示计划额外包含实际取得的事件奖励。
	var display_items: Dictionary = floor_items.duplicate()
	for item_id: String in event_items:
		if not ItemRegistry.has_item(item_id) or not PlantCardInstance.is_positive_integer(event_items[item_id]):
			return {"ok": false}
		var quantity: int = int(event_items[item_id])
		if int(items.get(item_id, 0)) > PlantCardInstance.MAX_JSON_INTEGER - quantity:
			return {"ok": false}
		_add(items, item_id, quantity)
		_add(display_items, item_id, quantity)
	if effects != null and effects.double_battle_rewards:
		# 三份清单独立：只有 items 入账，展示和保底必须与实际发放保持同一倍率。
		for bundle: Dictionary in [items, floor_items, display_items]: # 含本次新取得的首通物品和事件掉落。
			for item_id: String in bundle: # 逐个按物品类别处理，钥匙和消耗品保持原数。
				var amount := effects.battle_item_quantity(item_id, int(bundle[item_id])) # 不重抽，不修改运行时事件账本。
				if amount < 1:
					return {"ok": false}
				bundle[item_id] = amount
		if first:
			# 将加成随钱堆保存，补领沿用首通时的价值，钱币数和演出时长不变。
			result.first_clear_coins["double_value"] = true
	result["display_items"] = display_items
	return result

## 返回 [param phase] 对应的历史领取 ID，用于查重和定位未拾取钱币。
static func first_clear_claim_id(phase: StagePhaseDefinition) -> String:
	return "first_clear/" + str(phase.phase_id)

## 返回 [param state] 中 [param claim_id] 未拾取的钱币数量副本；没有记录时返回空字典。
static func pending_first_clear_coins(state: AdventureState, claim_id: String) -> Dictionary:
	var region: Dictionary = state.regions.get(AdventureStageCatalog.REGION_ID, {}) # 钱币属于当前地区的关卡记录。
	var pending: Dictionary = region.get(PENDING_FIRST_CLEAR_COINS, {}) # 按首通领取 ID 索引的余量。
	var coins: Dictionary = pending.get(claim_id, {}) # 仅返回本阶段的钱堆。
	return coins.duplicate()

## 把 [param state] 中 [param claim_id] 的余量更新为 [param coins]；收完时清理记录。
static func set_pending_first_clear_coins(state: AdventureState, claim_id: String, coins: Dictionary) -> void:
	var region: Dictionary = state.regions.get(AdventureStageCatalog.REGION_ID, {}) # 与通关进度一起写入全局存档。
	var pending: Dictionary = region.get(PENDING_FIRST_CLEAR_COINS, {}) # 保留其他阶段的未拾取钱币。
	if first_clear_coin_total(coins) == 0: # 最后一枚收完时一并清除双倍标记。
		pending.erase(claim_id)
	else:
		pending[claim_id] = coins.duplicate()
	if pending.is_empty():
		region.erase(PENDING_FIRST_CLEAR_COINS)
	else:
		region[PENDING_FIRST_CLEAR_COINS] = pending
	state.regions[AdventureStageCatalog.REGION_ID] = region

## 从 [param state] 的 [param claim_id] 中扣除一枚 [param denomination]；没有余量时返回 false。
## 调用方在成功后立即更新钱包，使自动存档同时观察到这两项变化。
static func take_first_clear_coin(state: AdventureState, claim_id: String, denomination: String) -> bool:
	if not FIRST_CLEAR_COIN_VALUES.has(denomination):
		return false
	var coins: Dictionary = pending_first_clear_coins(state, claim_id) # 当前钱堆的独立余量。
	var count: int = int(coins.get(denomination, 0)) # 此面额尚未领取的枚数。
	if count <= 0:
		return false
	if count == 1:
		coins.erase(denomination)
	else:
		coins[denomination] = count - 1
	set_pending_first_clear_coins(state, claim_id, coins)
	return true

## 返回 [param coins] 中一枚 [param denomination] 的实际金币价值，旧档钱堆按原面额领取。
static func first_clear_coin_value(coins: Dictionary, denomination: String) -> int:
	return int(FIRST_CLEAR_COIN_VALUES[denomination]) * (2 if coins.get("double_value", false) else 1)

## 计算 [param coins] 的总面额，供跳过奖杯演出的一键通关结算。
static func first_clear_coin_total(coins: Dictionary) -> int:
	var total := 0 # 钱包使用的统一金币单位。
	for denomination: String in FIRST_CLEAR_COIN_VALUES: # 只统计三种已知面额。
		total += int(coins.get(denomination, 0)) * first_clear_coin_value(coins, denomination)
	return total

## 整体预检成功才写入内存；失败时由调用方恢复事务快照。
static func apply(items: Dictionary, coin: int, state: AdventureState,
		inventory: AdventureInventoryService, global_state: GlobalGameState) -> bool:
	if state == null or inventory == null or global_state == null or coin < 0:
		return false
	if global_state.coin_value < 0 or global_state.coin_value > PlantCardInstance.MAX_JSON_INTEGER - coin:
		return false
	for key: Variant in items:
		var id: String = str(key)
		var qty: int = int(items[key])
		if not ItemRegistry.has_item(id) or qty < 1 or state.items.get(id, 0) > PlantCardInstance.MAX_JSON_INTEGER - qty:
			return false
	for key: Variant in items:
		if not inventory.add_item(str(key), int(items[key])):
			return false
	global_state.coin_value += coin
	return true
