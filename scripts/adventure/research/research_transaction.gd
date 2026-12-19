## 研究事务统一重报实时价格后才写入资产与任务，失败撤销全部变更。
extends RefCounted
class_name AdventureResearchTransaction

const Recipes = preload("res://scripts/adventure/research/research_recipe_catalog.gd")
const Promotions = preload("res://scripts/adventure/research/research_promotion_catalog.gd")
const Enhancement = preload("res://scripts/adventure/research/research_enhancement_rules.gd")
## 固定 SHA-256 样本，与交易请求编号及耗材无关。
const Roll = preload("res://scripts/adventure/research/enhancement_protocol.gd")
## 规范请求核验，与抽样协议分离。
const Request = preload("res://scripts/adventure/research/enhancement_request.gd")
## 同一提交内写入幂等索引及可回放的结果。
const Receipt = preload("res://scripts/adventure/research/enhancement_receipt.gd")

## 在 [param state]、[param inventory] 与 [param wallet] 中执行 [param operation]。
## [param quote] 复核实时交易条件，[param validate_context] 复核新强化上下文，[param persist] 同步提交或回滚。
static func commit(state: AdventureState, inventory: AdventureInventoryService,
		wallet: GlobalGameState, persist: Callable, operation: AdventureResearchOperation,
		quote: Callable, validate_context: Callable = Callable()) -> Dictionary:
	if state == null or inventory == null or wallet == null or operation == null \
			or not quote.is_valid() or not persist.is_valid():
		return _error("研究所事务上下文不可用。")
	if wallet.adventure_state != state or not inventory.owns_state(state):
		return _error("玩家档案已切换，拒绝跨档操作。")
	var request: Dictionary = operation.request # 完整冻结的报价和预期档案身份，只供强化使用。
	if operation.kind == AdventureResearchOperation.Kind.ENHANCE:
		if not Request.matches(operation, request, state.equipment.profile_uid):
			return _error("强化请求摘要或档案身份不匹配。")
		var existing := state.integrity.find_receipt(request.profile_uid, request.operation_id) # 回放先于旧上下文和耗材校验。
		if not existing.is_empty():
			if existing.request_digest != request.request_digest:
				return _error("同一操作编号已用于不同的强化请求。")
			return Receipt.result(existing)
		if not validate_context.is_valid() or validate_context.call(Request.save_context(request)) != true:
			return _error("强化请求对应的存档已更新，请重新确认。")
		var main: PlantCardInstance = state.cards.get(operation.card_uid) # 已淘汰的旧回执也不能推进同张卡的下一次尝试。
		if main == null or main.enhance_attempt_seq != request.attempt_seq or main.enhance_attempt_seq >= PlantCardInstance.MAX_JSON_INTEGER:
			return _error("强化尝试已过期或计数已达上限。")
	var preview: Dictionary = quote.call(operation.mode(), operation.choice())
	if not preview.get("ready", false):
		return _error(str(preview.get("message", "操作条件不满足。")))
	var fee := -1
	var consume: Dictionary = {}
	var remove_uids: Array = []
	var created_type := 0
	var updated_uid := ""
	var resulting_stars := -1
	var promotion_tier := 0
	var promotion_id := ""
	var succeeded := false
	var protected_failure := false # 本次强化失败且使用花盆时，耗材卡保持原 UID 及卡组位置。
	match operation.kind:
		AdventureResearchOperation.Kind.CRAFT:
			var recipe: Dictionary = Recipes.definition(operation.recipe_id)
			if recipe.is_empty():
				return _error("未知配方。")
			fee = Recipes.COST
			created_type = int(recipe.plant_type)
			consume[operation.recipe_id] = 1
			for material: String in recipe.materials:
				consume[material] = 1
		AdventureResearchOperation.Kind.PROMOTE:
			var book: Dictionary = Promotions.definition(operation.book_id)
			var target: PlantCardInstance = state.cards.get(operation.card_uid)
			if book.is_empty() or target == null or not Promotions.is_valid_chain(target):
				return _error("转职数据无效。")
			promotion_tier = Promotions.next_tier(target)
			if promotion_tier == 0 or promotion_tier != int(book.tier) \
					or target.plant_type != int(book.plant_type) or not Promotions.is_compatible(target, book) \
					or target.stars < Promotions.REQUIREMENTS[promotion_tier - 1]:
				return _error("当前卡片不满足该技能书条件。")
			fee = Promotions.COST
			updated_uid = target.uid
			promotion_id = operation.book_id
			consume[promotion_id] = 1
		AdventureResearchOperation.Kind.ENHANCE:
			var target: PlantCardInstance = state.cards.get(operation.card_uid)
			var chance: Variant = preview.get("chance")
			if target == null or chance == null or typeof(chance) not in [TYPE_INT, TYPE_FLOAT] \
					or not is_finite(chance) or chance < 0.0 or chance > 1.0:
				return _error("强化概率规则未就绪。")
			var material_issue: String = Enhancement.validate(state, operation.card_uid, operation.material_uids,
				operation.use_pot, operation.fertilizer_id, operation.growth_agent_id) # 提交时按实时库存复核并保留拒绝原因。
			if not material_issue.is_empty():
				return _error(material_issue)
			fee = Enhancement.COST
			updated_uid = target.uid
			if operation.use_pot:
				consume["seedling_pot"] = Enhancement.protection_count(target.stars + 1)
			if not operation.fertilizer_id.is_empty():
				consume[operation.fertilizer_id] = 1
			if not operation.growth_agent_id.is_empty():
				consume[operation.growth_agent_id] = 1
			if not Request.matches_quote(request, operation, preview):
				return _error("强化规则或报价已变更，请重新确认。")
			succeeded = Roll.succeeds(state.integrity.rng_root, request.profile_uid, target.uid, target.enhance_attempt_seq, float(chance))
			protected_failure = operation.use_pot and not succeeded
			if not protected_failure:
				remove_uids = operation.material_uids.duplicate()
			resulting_stars = Enhancement.result_star(target.stars, succeeded, operation.use_pot)
		_:
			return _error("未知研究操作。")
	if fee < 0 or fee > wallet.coin_value:
		return _error("金币不足。")
	for id: String in consume:
		if not ItemRegistry.has_item(id) or not PlantCardInstance.is_positive_integer(consume[id]) \
				or inventory.get_item_count(id) < int(consume[id]):
			return _error("材料或道具不足。")
	if created_type != 0 and (not PlantCardInstance.is_plant_type(created_type)
			or state.next_card_id >= PlantCardInstance.MAX_JSON_INTEGER):
		return _error("无法分配新卡。")
	var before_cards: Dictionary = state.cards.duplicate() # 回滚仍持有原实例。
	var before_items: Dictionary = state.items.duplicate(true)
	var before_order: Array[String] = state.card_order_uids.duplicate()
	var before_deck: Array[String] = state.selected_card_uids.duplicate()
	var before_next: int = state.next_card_id
	var before_coin: int = wallet.coin_value
	var before_quests: Dictionary = state.quests.to_dict() # 制卡和强化任务进度与卡片资产一起保存或回滚。
	var before_steps: Dictionary = state.tutorial_steps.duplicate() # 坚果教学完成标记随失败事务回滚。
	var before_discoveries: Dictionary = state.almanac_discoveries.duplicate() # 合成保存失败时，未真正获得的物种不能留在图鉴。
	var before_target: Dictionary = state.cards[updated_uid].to_dict() if state.cards.has(updated_uid) else {}
	if not updated_uid.is_empty() and before_target.is_empty():
		return _error("目标卡片无法建立有效回滚快照。")
	var before_receipts: Array[Dictionary] = [] # 强化失败时也恢复被窗口淘汰的旧收据。
	if operation.kind == AdventureResearchOperation.Kind.ENHANCE:
		before_receipts = state.integrity.enhancement_receipts.duplicate()
	var before_history_size: int = state.enhancement_history.size() # 回滚只移除本次追加的记录。
	var completed := true
	for id: String in consume:
		if not inventory.consume_item(id, int(consume[id])):
			completed = false
			break
	if completed:
		for uid: Variant in remove_uids:
			if typeof(uid) != TYPE_STRING or uid == updated_uid or not inventory.remove_card(uid):
				completed = false
				break
	var result_uid := ""
	if completed and created_type != 0:
		result_uid = inventory.add_card(created_type, 0)
		completed = not result_uid.is_empty()
	if completed and not promotion_id.is_empty():
		completed = state.cards[updated_uid].set_promotion(promotion_tier, promotion_id)
	if completed and resulting_stars >= 0:
		state.cards[updated_uid].stars = resulting_stars
		state.cards[updated_uid].enhance_attempt_seq += 1
	if completed:
		wallet.coin_value -= fee
		if operation.kind == AdventureResearchOperation.Kind.CRAFT:
			AdventureQuestService.record_event(state, "card_crafted", operation.recipe_id, AdventureQuestService.today())
			if operation.recipe_id == "recipe_wall_nut":
				state.tutorial_steps["research_wall_nut"] = true
		elif operation.kind == AdventureResearchOperation.Kind.PROMOTE:
			AdventureQuestService.record_event(state, "card_promoted", promotion_id, AdventureQuestService.today())
		elif operation.kind == AdventureResearchOperation.Kind.ENHANCE:
			var outcome := AdventureState.EnhancementOutcome.FAILURE # 普通失败、花盆保星和成功都属于已结算的强化。
			if succeeded:
				outcome = AdventureState.EnhancementOutcome.SUCCESS
			elif protected_failure:
				outcome = AdventureState.EnhancementOutcome.PROTECTED
			state.record_enhancement(int(before_target.plant_type), int(before_target.stars), resulting_stars, outcome)
			var day := AdventureQuestService.today() # 仅用于当天的任务与审计，绝不参与抽样。
			state.integrity.record_enhancement(Receipt.create(request, operation, preview, int(before_target.stars),
				resulting_stars, outcome, consume, remove_uids, day))
			if succeeded:
				# 任务仍然只上报成功升星。
				AdventureQuestService.record_event(state, "card_enhanced", str(resulting_stars), day)
		completed = persist.call() == true
	if not completed:
		if operation.kind == AdventureResearchOperation.Kind.ENHANCE:
			state.integrity.enhancement_receipts = before_receipts
		state.quests = AdventureQuestState.from_dict(before_quests)
		state.tutorial_steps.assign(before_steps)
		state.almanac_discoveries.assign(before_discoveries)
		if state.enhancement_history.size() > before_history_size:
			state.enhancement_history.resize(before_history_size)
		_restore(state, wallet, before_cards, before_items, before_order,
			before_deck, before_next, before_coin, updated_uid, before_target)
		return {"ok": false, "retryable": true, "message": "操作或存档失败，所有资产已恢复。"}
	inventory.notify_cards_changed()
	return {"ok": true, "message": "操作成功。", "uid": result_uid,
		"success": succeeded, "stars": resulting_stars, "protected_failure": protected_failure}

static func _restore(state: AdventureState, wallet: GlobalGameState,
		cards: Dictionary, items: Dictionary, order: Array[String],
		deck: Array[String], next_id: int, coins: int, uid: String, card_data: Dictionary) -> void:
	state.cards.assign(cards)
	state.items.assign(items)
	state.card_order_uids = order
	state.selected_card_uids = deck
	state.next_card_id = next_id
	if state.cards.has(uid) and not card_data.is_empty():
		var card: PlantCardInstance = state.cards[uid]
		card.stars = int(card_data.stars)
		card.enhance_attempt_seq = int(card_data.enhance_attempt_seq)
		for field: String in PlantCardInstance.PROMOTION_FIELDS:
			card.set(field, str(card_data.get(field, "")))
	wallet.coin_value = coins
static func _error(message: String) -> Dictionary:
	return {"ok": false, "message": message}
