## 合成和强化共用的隔离候选。用正式研究事务试结算，写盘成功后才向原档发布。
## 工作线程永远只收到纯 JSON 候选；此对象及全部状态引用只由主线程持有。
extends "res://scripts/persistence/profile_exclusive_plan.gd"

## 复用窗口使用的校验、消耗、发卡和强化规则。
const Service = preload("res://scripts/adventure/research/research_service.gd")
## 冻结完整档案，用于检测写入期间的外部变更。
const Snapshot = preload("res://scripts/persistence/profile_snapshot.gd")
## 发起提交时绑定的档案、库存和钱包。
var _source: AdventureResearchService
## 本次操作仅接受合成或强化。
var _mode: String
## 按下按钮时的独立槽位选择。
var _choice: Dictionary
## 只有强化失败重试才保留原请求。
var _pending: Dictionary
## 本次写入的运行态基线。
var _base: Dictionary
## 结算期间唯一可写的冒险状态。
var _draft: AdventureState
## 结算后待发布的金币余额。
var _coins: int
## 强化主卡需要保持原对象身份，合成留空。
var _main_uid: String

## 从 [param source] 冻结 [param mode] 下的 [param choice]，仅强化接收重试请求 [param pending]。
func _init(source: AdventureResearchService, mode: String, choice: Dictionary, pending: Dictionary) -> void:
	_source = source
	_mode = mode
	_choice = choice.duplicate(true)
	_pending = pending.duplicate(true) if mode == "upgrade" else {}

## [param context] 已由唯一写入会话冻结；真实磁盘摘要核对在生产 Writer.persist 内执行。
func prepare(context: Dictionary) -> Dictionary:
	var live: AdventureState = _source.state # 等待普通存档完成后再核对原档案。
	var wallet: GlobalGameState = _source.wallet # 冻结时和发布时均使用同一钱包。
	if _mode not in ["craft", "upgrade"] or live != wallet.adventure_state \
			or not _source.inventory.owns_state(live) or context.get("profile_uid") != live.equipment.profile_uid:
		return {"result": {"ok": false, "message": "研究档案上下文失效。"}}
	_base = Snapshot.capture(wallet)
	if _base.is_empty():
		return {"result": {"ok": false, "message": "无法冻结存档快照。"}}
	_main_uid = str(_choice.get("uid", "")) if _mode == "upgrade" else ""
	_draft = _fork(live, _main_uid)
	if _draft == null:
		return {"result": {"ok": false, "message": "无法建立研究候选。"}}
	var shadow := GlobalGameState.new() # 试扣金币不会通知正式钱包的监听者。
	shadow.adventure_state = _draft
	shadow.coin_value = wallet.coin_value
	var stock := AdventureInventoryService.new(_draft) # 新卡、材料和首次发现只写入候选。
	# 草稿内的持久化回调仅确认试算，真正写入由独占存档服务负责。
	var service := Service.new(_draft, stock, shadow, func(): return true,
		func(): return context.duplicate(), func(c): return c == context)
	var result: Dictionary = _settle(service) # 业务拒绝或收据回放不会触发新写入。
	_coins = shadow.coin_value
	shadow.free()
	if not result.ok or (_mode == "upgrade" and _draft.enhancement_history.size() == live.enhancement_history.size()):
		return {"result": result}
	return {"result": result, "data": _snapshot(result)}

## 在候选 [param service] 上按最新库存重新报价并执行。强化返回原请求供写入失败后重试。
func _settle(service: AdventureResearchService) -> Dictionary:
	if _mode == "craft":
		return service.execute(_mode, _choice)
	var prepared := service.prepare_enhancement(_choice, _pending) # 收据回放先于耗材校验。
	if not prepared.ok:
		return prepared
	var result := service.execute(_mode, _choice, prepared.request) # 首次强化与重试共用一次抽样协议。
	result["request"] = prepared.request
	return result

## 把 [param result] 对应的变更写进冻结快照的副本。复用其他卡和玩法数据，避免主线程再次编码整个背包。
func _snapshot(result: Dictionary) -> Dictionary:
	var data: Dictionary = _base.duplicate() # 原基线仍用于发布前的冲突检查。
	var adventure: Dictionary = _base.adventure.duplicate() # 只替换本事务实际修改的字段。
	var cards: Dictionary = adventure.cards.duplicate() # 未变化的卡片沿用已脱离运行态的纯值。
	var uid: String = result.uid if _mode == "craft" else _main_uid # 唯一新增或改写的卡片。
	cards[uid] = _draft.cards[uid].save_snapshot()
	if _mode == "craft":
		adventure["next_card_id"] = _draft.next_card_id
		adventure["tutorial_steps"] = _draft.tutorial_steps.duplicate()
		adventure["almanac_discoveries"] = _draft.almanac_discoveries.duplicate()
	else:
		for material: String in _choice.get("materials", []): # 保护失败时保留耗材和出战位置。
			if not _draft.cards.has(material):
				cards.erase(material)
		adventure["selected_card_uids"] = _draft.selected_card_uids.duplicate()
		adventure["integrity"] = _draft.integrity.snapshot()
		adventure["enhancement_history"] = _draft.enhancement_history.duplicate()
	adventure["cards"] = cards
	adventure["card_order_uids"] = _draft.card_order_uids.duplicate()
	adventure["items"] = _draft.items.duplicate()
	adventure["quests"] = _draft.quests.to_dict()
	data["adventure"] = adventure
	data["coin_value"] = _coins
	return data

## 为 [param live] 建立隔离视图。只复制会被修改的主卡 [param uid]，合成仅追加新卡。
func _fork(live: AdventureState, uid: String) -> AdventureState:
	var draft := AdventureState.new(live.integrity.rng_root, live.integrity.lineage_origin) # 只共享不会被事务写入的对象。
	draft.cards.assign(live.cards)
	if live.cards.has(uid):
		var main: PlantCardInstance = PlantCardInstance.from_dict(live.cards[uid].save_snapshot()) # 隔离星级和强化次数。
		if main == null:
			return null
		draft.cards[uid] = main
	draft.items.assign(live.items)
	draft.item_order_ids.assign(live.item_order_ids)
	draft.card_order_uids.assign(live.card_order_uids)
	draft.selected_card_uids.assign(live.selected_card_uids)
	draft.next_card_id = live.next_card_id
	draft.quests = AdventureQuestState.from_dict(_base.adventure.quests)
	if draft.quests == null:
		return null
	draft.integrity.restore(_base.adventure.integrity)
	draft.enhancement_history.assign(live.enhancement_history)
	draft.regions = live.regions
	draft.claimed_rewards.assign(live.claimed_rewards)
	draft.tutorial_steps.assign(live.tutorial_steps)
	draft.almanac_discoveries.assign(live.almanac_discoveries)
	draft.player_level = live.player_level
	draft.experience = live.experience
	draft.equipment = live.equipment
	draft.character_skills = live.character_skills
	draft.library = live.library
	draft.shop = live.shop
	draft.don_victory_progress = live.don_victory_progress
	draft.facilities_unlocked_by_cheat = live.facilities_unlocked_by_cheat
	draft.all_stages_unlocked_by_cheat = live.all_stages_unlocked_by_cheat
	return draft

## 正式晋升成功后才发布。异常外部写入不得被旧候选覆盖，也不得把已提交结果误报为未提交。
func publish() -> bool:
	var live: AdventureState = _source.state # 其他窗口持有的档案对象必须继续有效。
	var wallet: GlobalGameState = _source.wallet # 所有库存更新后才发布金币信号。
	if live != wallet.adventure_state or not _source.inventory.owns_state(live) or Snapshot.capture(wallet) != _base:
		return false
	var discovered := false # 仅首张该物种的卡需要刷新图鉴红点。
	if _mode == "craft":
		live.next_card_id = _draft.next_card_id
		live.tutorial_steps.assign(_draft.tutorial_steps)
		discovered = live.almanac_discoveries != _draft.almanac_discoveries
		live.almanac_discoveries.assign(_draft.almanac_discoveries)
	else:
		var main: PlantCardInstance = live.cards[_main_uid] # 保持主卡身份和已有引用。
		main.stars = _draft.cards[_main_uid].stars
		main.enhance_attempt_seq = _draft.cards[_main_uid].enhance_attempt_seq
		_draft.cards[_main_uid] = main
		live.selected_card_uids.assign(_draft.selected_card_uids)
		live.integrity.enhancement_receipts.assign(_draft.integrity.enhancement_receipts)
		live.enhancement_history.assign(_draft.enhancement_history)
	live.cards.assign(_draft.cards)
	live.items.assign(_draft.items)
	live.card_order_uids.assign(_draft.card_order_uids)
	live.quests = _draft.quests
	_source.inventory.notify_cards_changed()
	# 只有此处改变正式金币；观察者看到的其他资产和收据已完整发布。
	wallet.coin_value = _coins
	if discovered:
		live.almanac_unread_changed.emit()
	return true
