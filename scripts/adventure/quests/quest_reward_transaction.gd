## 任务奖励原子提交。基础、版本追加包、选书分别防重，与实际获得的资产同存同退。
extends RefCounted

## 发放内容与显示共用同一份计划。
const Plan = preload("res://scripts/adventure/quests/quest_reward_plan.gd")
## 开放条件与日常结转使用同一规则。
const Progress = preload("res://scripts/adventure/quests/quest_progress.gd")

## [param state]、[param inventory]、[param wallet] 须属于同一玩家；[param persist] 由当前档案宿主提供。
static func bound(state: AdventureState, inventory: AdventureInventoryService, wallet: GlobalGameState, persist: Callable) -> bool:
	return state != null and is_instance_valid(wallet) and wallet.adventure_state == state and inventory != null and inventory.owns_state(state) and persist.is_valid()

## 提交 [param state] 中 [param id] 的未领奖励及待领的 [param book_id]。
## [param inventory]、[param wallet] 与 [param persist] 须绑定同一档案。
## [param period] 为窗口周期，[param day] 为现场时钟；[param force] 只发固定奖励。成功返回空字符串。
static func claim(state: AdventureState, inventory: AdventureInventoryService, wallet: GlobalGameState,
		persist: Callable, id: String, period: String, day: String, force: bool, book_id: String) -> String:
	if not bound(state, inventory, wallet, persist):
		return "玩家档案已变化，请重新打开任务。"
	var task: Dictionary = AdventureQuestCatalog.definition(id) # 唯一授权的发放目录。
	if task.is_empty() or not Progress.available(task, state) or (task.has("entry_fact") and not state.quests.facts.get(task.entry_fact, false)):
		return "任务当前不可用。"
	if task.daily and day.is_empty():
		return "游戏时间暂不可用，请重试。"
	var before: Dictionary = state.quests.to_dict() # 同步日界和解锁也属于本次事务。
	if not force:
		Progress.synchronize(state, day)
	var record: Dictionary = state.quests.records.get(id, {}) # 仅持有真实档案中的周期记录。
	if force:
		period = (day if day > state.quests.day else state.quests.day) if task.daily else ""
		if task.daily and record.get("period") != period:
			record = {}
	var book_required: bool = not force and Plan.choice_pending(task, record) # 旧档可只剩一次选书资格。
	var payable: bool = Plan.payable(task, record) or book_required # 固定奖励与选书任一待领即可提交。
	var issue := "" # 校验或入账失败时复用同一返回值。
	if (record.get("status") == "claimed" and not payable) or (not force and (
			not payable or record.get("period") != period)):
		issue = "任务尚未完成、已领取，或日常任务已经刷新。"
	elif book_required and book_id.is_empty():
		issue = "请先选择一本转职书"
	elif book_required and not Plan.choice_options(state, id).any(
			func(option: Dictionary) -> bool: return option.id == book_id):
		issue = "当前无法领取这本书，请重新选择。"
	if not issue.is_empty():
		if state.quests.to_dict() != before:
			state.quests = AdventureQuestState.from_dict(before)
		return issue
	var reward: Dictionary = Plan.assets(state, task, record, PlayerEffects.resolve(state.equipment)) # 配置经当前装配结算。
	if book_required:
		reward.quantities[book_id] = int(reward.quantities.get(book_id, 0)) + 1
	var snapshot: Dictionary = _snapshot(state, wallet) # 卡片、顺序和图鉴随资产一起回滚。
	var muted: bool = wallet.is_blocking_signals() # 写盘前禁止金币信号观察半笔奖励或切档。
	wallet.set_block_signals(true)
	issue = _grant(state, inventory, wallet, reward) # 只写入绑定内存。
	wallet.set_block_signals(muted)
	if issue.is_empty():
		if record.get("status") != "claimed":
			record.merge({"status": "claimed", "awarded_experience": reward.exp, "progress": task.count, "period": period}, true)
		if Plan.pack_pending(task, record):
			var packs: Dictionary = record.get("reward_packs", {}) # 稳定版本 ID 单独防重。
			packs[task.pack.id] = true
			record["reward_packs"] = packs
		if Plan.equipment_pending(task, record):
			record["additional_equipment_claimed"] = true
		if book_required:
			var selected: Dictionary = record.get("selected_rewards", {}) # 记录到账书目以防重复领取。
			selected[task.choice_id] = book_id
			record["selected_rewards"] = selected
		state.quests.records[id] = record
		Progress.synchronize(state, day)
		if bound(state, inventory, wallet, persist) and persist.call() == true and wallet.adventure_state == state:
			if wallet.coin_value != snapshot.coin and not muted:
				wallet.coin_value_changed.emit(wallet.coin_value)
			return ""
		issue = "保存失败，奖励已回滚，请重试。"
	_restore(state, wallet, snapshot)
	state.quests = AdventureQuestState.from_dict(before)
	return issue

## 取得 [param state] 和 [param wallet] 的回滚值；保留旧卡对象以及绑定装备域的服务身份。
static func _snapshot(state: AdventureState, wallet: GlobalGameState) -> Dictionary:
	return {"coin": wallet.coin_value, "exp": state.experience, "level": state.player_level,
		"items": state.items.duplicate(), "item_order": state.item_order_ids.duplicate(),
		"cards": state.cards.duplicate(), "order": state.card_order_uids.duplicate(), "next": state.next_card_id,
		"deck": state.selected_card_uids.duplicate(),
		"discoveries": state.almanac_discoveries.duplicate(true), "owned": state.equipment.owned.duplicate(),
		"expires": state.equipment.expires_at.duplicate(), "next_equipment": state.equipment.next_id}

## [param state] 和 [param wallet] 仅从本轮 [param snapshot] 恢复；若已换档，绝不改动新档钱包。
static func _restore(state: AdventureState, wallet: GlobalGameState, snapshot: Dictionary) -> void:
	state.items.assign(snapshot.items)
	state.item_order_ids.assign(snapshot.item_order)
	state.cards.assign(snapshot.cards)
	state.card_order_uids.assign(snapshot.order)
	state.selected_card_uids.assign(snapshot.deck)
	state.next_card_id = snapshot.next
	state.almanac_discoveries.assign(snapshot.discoveries)
	state.experience = snapshot.exp
	state.player_level = snapshot.level
	state.equipment.owned.assign(snapshot.owned)
	state.equipment.expires_at.assign(snapshot.expires)
	state.equipment.next_id = snapshot.next_equipment
	if is_instance_valid(wallet) and wallet.adventure_state == state and wallet.coin_value != snapshot.coin:
		var muted: bool = wallet.is_blocking_signals() # 外界此前未看见这笔未提交的入账。
		wallet.set_block_signals(true)
		wallet.coin_value = snapshot.coin
		wallet.set_block_signals(muted)

## [param state]、[param inventory] 和 [param wallet] 已核验身份；按 [param reward] 发放，失败交外层回滚。
static func _grant(state: AdventureState, inventory: AdventureInventoryService, wallet: GlobalGameState, reward: Dictionary) -> String:
	if not AdventureRewardService.apply(reward.quantities, reward.coins, state, inventory, wallet):
		return "奖励入账失败，请检查库存容量。"
	if reward.exp != 0 and not PlayerProgression.grant(state, reward.exp):
		return "经验入账失败，奖励已撤销。"
	for card: Dictionary in reward.cards: # 每张卡均由正式服务分配独立 UID 并登记图鉴。
		for _index: int in int(card.count): # 每一份植物卡额度发一张真实卡。
			if inventory.add_card(card.plant_type, card.stars).is_empty():
				return "植物卡入账失败，奖励已撤销。"
	var ids: Array = reward.additional_equipment_rewards.duplicate() # 旧追加装备不按已有物品去重。
	if not reward.equipment_reward.is_empty():
		ids.push_front(reward.equipment_reward)
	var equipment := PlayerEquipmentService.new(state.equipment) # 沿用原装备期限与发放规则。
	for equipment_id: String in ids: # 任何一项失败都撤销整笔奖励。
		if equipment.grant(StringName(equipment_id)).is_empty():
			return "装备发放失败，请重试。"
	return ""
