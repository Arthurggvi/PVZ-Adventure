## 把基础奖励、版本追加包和独立选择分开记账。展示与实际发放共用同一计划。
extends RefCounted

## 转职书展示沿用书目标题与随数值修订的说明。
const BookText = preload("res://scripts/localization/promotion_text.gd")

## [param task] 的版本奖励包在 [param record] 中是否仍未入账。
static func pack_pending(task: Dictionary, record: Dictionary) -> bool:
	return task.has("pack") and not record.get("reward_packs", {}).get(task.pack.id, false)

## [param task] 的旧版追加装备在 [param record] 中保留独立的整批标记。
static func equipment_pending(task: Dictionary, record: Dictionary) -> bool:
	return not task.get("additional_equipment_rewards", []).is_empty() and not record.get("additional_equipment_claimed", false)

## [param record] 的基础或补发奖励当前可领取；[param task] 的待选书目另由 [method choice_pending] 判断。
static func payable(task: Dictionary, record: Dictionary) -> bool:
	return record.get("status") == "complete" or (record.get("status") == "claimed" and (
		pack_pending(task, record) or equipment_pending(task, record)))

## [param task] 完成后便有独立选择资格；[param record] 中实际书目是唯一领取凭证。
static func choice_pending(task: Dictionary, record: Dictionary) -> bool:
	return task.has("choice_id") and record.get("status") in ["complete", "claimed"] and not record.get("selected_rewards", {}).has(task.choice_id)

## 从 [param state] 的持有物种列出 [param id] 待选的一阶书，已转职或星级不足均不影响领书。
static func choice_options(state: AdventureState, id: String) -> Array[Dictionary]:
	var options: Array[Dictionary] = [] # 保留权威书目的稳定次序。
	var task: Dictionary = AdventureQuestCatalog.definition(id) # 身份与所需选择来自任务定义。
	if state == null or not choice_pending(task, state.quests.records.get(id, {})):
		return options
	var species: Dictionary = {} # 同一种植物不论有几张卡均只列一套候选。
	for card: PlantCardInstance in state.cards.values(): # 对当前持有实例取种类。
		species[card.plant_type] = true
	for book_id: String in AdventurePromotionCatalog.BOOKS: # 一阶路线定义同时是合法物品。
		var book: Dictionary = AdventurePromotionCatalog.BOOKS[book_id] # 不调用需要下一转资格的报价接口。
		if book.tier == 1 and species.has(book.plant_type) and ItemRegistry.has_item(book_id):
			options.append({"id": book_id, "plant_type": book.plant_type, "name": BookText.title(book_id, book.title),
				"description": BookText.summary(book_id, book.summary)})
	return options

## [param state]、[param task] 和 [param record] 生成当前未发资产；[param effects] 来自本次领取时的装配。
static func assets(state: AdventureState, task: Dictionary, record: Dictionary, effects: PlayerEffects) -> Dictionary:
	var base: bool = record.get("status") != "claimed" # 老档补领永久不再计算基础资产。
	var pack: Dictionary = task.pack if pack_pending(task, record) else {} # 新旧档都只增加一次。
	var totals: Dictionary = {} # 保留目录次序，同类道具在投影和入账时合并。
	var items: Array[Dictionary] = [] # 任务窗沿用 id/count 协议。
	for entry: Dictionary in (task.items if base else []) + pack.get("items", []): # 两部分独立决定是否发放。
		totals[entry.id] = int(totals.get(entry.id, 0)) + int(entry.count)
	for key: String in totals: # 保持与库存实际入账的值一致。
		items.append({"id": key, "count": totals[key]})
	var original: String = task.get("equipment_reward", "") if base else "" # 原时装/徽章按已有物品去重。
	if not original.is_empty() and state.equipment.owned.values().has(original):
		original = ""
	return {"coins": (int(task.coins) if base else 0) + int(pack.get("coins", 0)),
		"exp": PlayerEffects.scale_amount(int(task.exp), effects.experience_multiplier) if base else 0,
		"items": items, "quantities": totals, "cards": pack.get("cards", []).duplicate(true),
		"equipment_reward": original, "additional_equipment_rewards": task.additional_equipment_rewards.duplicate()
			if equipment_pending(task, record) else []}
