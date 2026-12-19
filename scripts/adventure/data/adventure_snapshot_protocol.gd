## 存档纯值校验。只借用输入数据；不创建玩家、卡片、装备资源或修改档案。
extends RefCounted

const Promotions = preload("res://scripts/adventure/research/research_promotion_catalog.gd")
const LibraryStock = preload("res://scripts/adventure/library/library_stock.gd")
const ShopState = preload("res://scripts/adventure/shop/shop_state.gd")
## 独立校验新版本的抽样根、收据及来源标签。
const Integrity = preload("res://scripts/adventure/data/adventure_integrity.gd")
## 与 AdventureState.EnhancementOutcome.PROTECTED 的稳定存档编号一致。
const MAX_ENHANCEMENT_OUTCOME := 2

## 返回经校验的归并结果；空字典表示非法。读档和保存共用此权威协议。
## 装备仍由原读档/变更事务验证，不在保存线程读取装备资源目录。
static func check(data: Variant) -> Dictionary:
	if not data is Dictionary or not data.has_all(["schema_version","cards","items","selected_card_uids","next_card_id","regions","claimed_rewards"]):
		return {}
	if not PlantCardInstance.is_positive_integer(data.schema_version) or int(data.schema_version) not in [1, 2] \
			or not PlantCardInstance.is_positive_integer(data.next_card_id):
		return {}
	if int(data.schema_version) == 2:
		if not Integrity.valid(data.get("integrity")):
			return {}
	elif data.has("integrity"):
		return {} # 拒绝混合协议，防止降级后悄悄重置尝试序列。
	if not data.cards is Dictionary or not data.items is Dictionary or not data.selected_card_uids is Array \
			or not data.regions is Dictionary or not data.claimed_rewards is Dictionary or not is_json_value(data.regions):
		return {}
	if not CharacterSkillProgress.validate_snapshot(data.get("character_skills", {})) \
			or not ShopState.validate_snapshot(data.get("shop", {})) \
			or not LibraryStock.validate_snapshot(data.get("library", {})):
		return {}
	if data.has("quests") and not AdventureQuestState.validate_snapshot(data.quests):
		return {}
	var wins: Variant = data.get("don_victory_progress", 0)
	if not (wins is int or wins is float) or not is_finite(float(wins)) or float(wins) != floorf(float(wins)) or wins < 0 or wins > 5:
		return {}
	var history: Variant = data.get("enhancement_history", [])
	if not history is Array:
		return {}
	for entry: Variant in history:
		if not _is_enhancement_record(entry):
			return {}
	if not _valid_discoveries(data.get("almanac_discoveries", {})) or not _valid_steps(data.get("tutorial_steps", {})):
		return {}
	for field: String in ["experience", "player_level"]:
		var minimum: int = 1 if field == "player_level" else 0
		var value: Variant = data.get(field, minimum)
		if not PlantCardInstance.is_nonnegative_integer(value) or value < minimum:
			return {}
	for field: String in ["facilities_unlocked_by_cheat", "all_stages_unlocked_by_cheat"]:
		if not data.get(field, false) is bool:
			return {}
	if not _valid_cards(data) or (int(data.schema_version) == 2 and not _valid_attempt_order(data)):
		return {}
	var items: Variant = _normalized_items(data.items)
	var order: Variant = _normalized_order(data.get("item_order_ids", []))
	if items == null or order == null:
		return {}
	for region_id: Variant in data.regions:
		if not region_id is String or region_id.strip_edges().is_empty():
			return {}
	for reward_id: Variant in data.claimed_rewards:
		if not reward_id is String or reward_id.strip_edges().is_empty() or not data.claimed_rewards[reward_id] is bool:
			return {}
	return {"items":items,"item_order":order}

## 校验所有卡身份及转职。列表通过局部哈希集合去重，不进行每张卡的线性查找。
static func _valid_cards(data: Dictionary) -> bool:
	for uid: Variant in data.cards:
		var number: int = PlantCardInstance.uid_number(uid)
		var card: Variant = data.cards[uid]
		if number == 0 or number >= int(data.next_card_id) or not PlantCardInstance.validate_snapshot(card) \
				or card.has("enhance_attempt_seq") != (int(data.schema_version) == 2) or card.uid != uid or not Promotions.is_valid_snapshot_chain(card):
			return false
	if data.has("card_order_uids"):
		if not data.card_order_uids is Array or data.card_order_uids.size() != data.cards.size() \
				or not _valid_card_list(data.card_order_uids, data.cards):
			return false
	return _valid_card_list(data.selected_card_uids, data.cards)

## 在 [param data] 的有界收据窗口内，逐卡确认尝试顺序；已作耗材删除的卡仍可保留历史。
static func _valid_attempt_order(data: Dictionary) -> bool:
	var seen := {} # 只保留此窗口中每个 UID 的最后序号。
	for receipt: Dictionary in data.integrity.enhancement_receipts: # 单卡序号按提交顺序严格递增。
		var uid: String = receipt.card_uid # 读档时部分收据对应卡片可能已不存在。
		var seq := int(receipt.attempt_seq) # 前置完整性检查已拒绝非法 JSON 整数。
		if seq <= int(seen.get(uid, -1)) or (data.cards.has(uid) and seq >= int(data.cards[uid].enhance_attempt_seq)):
			return false
		seen[uid] = seq
	return true

static func _valid_card_list(values: Array, cards: Dictionary) -> bool:
	var seen: Dictionary[String, bool] = {}
	for uid: Variant in values:
		if not uid is String or not cards.has(uid) or seen.has(uid):
			return false
		seen[uid] = true
	return true

## 将 [param id] 中已下架的反向双发配方归并到普通双发，其他道具沿用转职书别名。
static func _canonical_item(id: String) -> String:
	return "recipe_p008" if id == "recipe_p049" else Promotions.canonical_book_id(id)

## 同一规范道具的新旧别名必须按合计数量校验；不能绕过溢出检查。
static func _normalized_items(items: Dictionary) -> Variant:
	var result: Dictionary[String, int] = {}
	for id: Variant in items:
		if not id is String or not PlantCardInstance.is_positive_integer(items[id]):
			return null
		var canonical: String = "growth_agent_lv1" if id == "growth_agent" else _canonical_item(id)
		if not ItemRegistry.has_item(canonical):
			return null
		var quantity: int = int(items[id])
		var existing: int = result.get(canonical, 0)
		if quantity > PlantCardInstance.MAX_JSON_INTEGER - existing:
			return null
		result[canonical] = existing + quantity
	return result

## 历史整理顺序可以包含已消耗/下架道具；仅拒绝重复原始 ID，别名保留第一次位置。
static func _normalized_order(values: Variant) -> Variant:
	if not values is Array:
		return null
	var seen: Dictionary[String, bool] = {}
	var canonical: Dictionary[String, bool] = {}
	for id: Variant in values:
		if not id is String or id.is_empty() or seen.has(id):
			return null
		seen[id] = true
		canonical[_canonical_item(id)] = true
	return canonical.keys()

static func _valid_discoveries(values: Variant) -> bool:
	if not values is Dictionary:
		return false
	for key: Variant in values:
		if not key is String or not values[key] is bool or values[key] != true:
			return false
		var parts: PackedStringArray = key.split(":")
		if parts.size() != 2 or parts[0] not in ["plant", "zombie"] or not parts[1].is_valid_int():
			return false
		if int(parts[1]) <= 0 or str(int(parts[1])) != parts[1]:
			return false
	return true

static func _valid_steps(values: Variant) -> bool:
	if not values is Dictionary:
		return false
	for step: Variant in values:
		if not step is String or step.is_empty() or not values[step] is bool:
			return false
	return true

## 校验 [param entry] 的固定格式和结果范围，容许档案记录中出现已移除的植物物种。
static func _is_enhancement_record(entry: Variant) -> bool:
	if not entry is Dictionary or entry.size() != 5:
		return false
	var local_time: Variant = entry.get("time") # 以固定宽度保留当时本机日期和秒数。
	var before: Variant = entry.get("before_stars") # 从零星起记录实际结算前的星级。
	var after: Variant = entry.get("after_stars") # 结算后可能升星、掉星或保持原星级。
	var outcome: Variant = entry.get("outcome") # JSON 读回的整数也可能以浮点类型表示。
	return (local_time is String and local_time.length() == 19
		and local_time[4] == "-" and local_time[7] == "-" and local_time[10] == " "
		and local_time[13] == ":" and local_time[16] == ":"
		and PlantCardInstance.is_positive_integer(entry.get("plant_type"))
		and PlantCardInstance.is_nonnegative_integer(before) and before < PlantCardInstance.MAX_STARS
		and PlantCardInstance.is_nonnegative_integer(after) and after <= PlantCardInstance.MAX_STARS
		and PlantCardInstance.is_nonnegative_integer(outcome) and outcome <= MAX_ENHANCEMENT_OUTCOME)

## [param value] 仅可包含 JSON 基础类型；[param depth] 限制异常深度与循环容器。
static func is_json_value(value: Variant, depth: int = 0) -> bool:
	if depth > 64:
		return false
	match typeof(value):
		TYPE_NIL, TYPE_BOOL, TYPE_STRING:
			return true
		TYPE_INT:
			return value >= -PlantCardInstance.MAX_JSON_INTEGER and value <= PlantCardInstance.MAX_JSON_INTEGER
		TYPE_FLOAT:
			return is_finite(value)
		TYPE_ARRAY:
			for entry: Variant in value: # 递归校验，不接受 Object、向量或 Resource 等非 JSON 数据。
				if not is_json_value(entry, depth + 1):
					return false
			return true
		TYPE_DICTIONARY:
			for key: Variant in value: # JSON 对象键必须为字符串。
				if typeof(key) != TYPE_STRING or not is_json_value(value[key], depth + 1):
					return false
			return true
	return false
