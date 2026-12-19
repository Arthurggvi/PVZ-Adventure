## 按真实档案绑定天梯事务；独立积分、挑战与晶石兑换共用原子主档保存。
extends RefCounted
class_name LadderRepository

## 纯材料投影不拥有第二份天梯进度或保存入口。
const ChallengeAudit = preload("res://scripts/ladder/progression/ladder_challenge_audit.gd")

## 胜利和任务进度共同保存成功后发出；当日重复通关且进度未变时不发出。
signal quest_progress_committed

## 原晶石兑换接口和商店目录共用这一价格。
const CRYSTAL_PRICE: int = LadderShopCatalog.CRYSTAL_PRICE
## 当前主档状态，禁止在切档后继续使用旧仓库。
var _wallet: GlobalGameState
## 绑定时的冒险状态对象。
var _state: AdventureState
## 与冒险状态对应的背包服务。
var _inventory: AdventureInventoryService
## 当前档案身份验证回调。
var _is_current: Callable
## 同步原子保存回调。
var _persist: Callable
## 统一时间服务的只读时间入口；测试可注入确定性时钟。
var _read_time: Callable
## 经济事务提交前持久化锚点，失败不得继续修改档案。
var _commit_time: Callable
## 防止保存时同步回调重入。
var _committing: bool = false

## [param wallet]、[param inventory] 取自当前真实档案；[param is_current] 核验档案，[param persist] 保存。
## [param read_time]、[param commit_time] 默认统一使用 GameTimeService，注入仅用于确定性验证。
func _init(wallet: GlobalGameState, inventory: AdventureInventoryService, is_current: Callable, persist: Callable,
		read_time: Callable = Callable(), commit_time: Callable = Callable()) -> void:
	_wallet = wallet
	_state = wallet.adventure_state if is_instance_valid(wallet) else null
	_inventory = inventory
	_is_current = is_current
	_persist = persist
	_read_time = read_time if read_time.is_valid() else GameTimeService.now_unix_seconds
	_commit_time = commit_time if commit_time.is_valid() else GameTimeService.checkpoint_unix_seconds

## 读取供战果锁定的逻辑 UTC 秒；无可用锚点时返回 -1。
func observe_time() -> int:
	return int(_read_time.call()) if _valid() else -1

## 仅返回候选只读视图，不因翻页提交玩家档案。
func view() -> Dictionary:
	return _view_at(observe_time())

## [param now] 为已获得的逻辑 UTC 秒；无效值绝不触发日期或资产变化。
func _view_at(now: int) -> Dictionary:
	if now <= 0 or not _valid():
		return {}
	var data: Dictionary = LadderCheckpoint.decode(_wallet.ladder_checkpoint) # 防止外部修改活跃数据。
	if not data.is_empty():
		LadderCheckpoint.advance_day(data, now)
	return data

## [param floor_number] 为合法可访问层，[param configuration] 是本次冻结选卡摘要。
## 时间锚与档案均保存成功才返回挑战凭证；旧调用省略材料时不补造配置。
func begin(floor_number: int, configuration: Dictionary = {}) -> Dictionary:
	if not _valid():
		return {}
	# 扣次前先持久化同一时刻的时间锚。
	var now: int = int(_commit_time.call())
	var data: Dictionary = _view_at(now) # 同一份候选的扣次与凭证。
	if data.is_empty():
		return {}
	var attempt: Dictionary = LadderAttemptRules.begin(data, LadderFloorCatalog.floor_at(floor_number), now) # 入场校验。
	return attempt if not attempt.is_empty() and _publish(data, configuration) else {}

## [param id] 必须是当前挑战，[param result]、[param elapsed_ms]、[param completion] 来自战斗结果，[param now] 为 Unix 秒。
## [param loadout] 为本场冻结装配；胜利的任务与技能进度随回执一并保存，失败返回空字典。
func settle(id: String, result: String, elapsed_ms: int, completion: int, now: int, loadout: CharacterSkillLoadout = null) -> Dictionary:
	if now <= 0 or not _valid():
		return {}
	# 战果结束时间冻结；存档重试只确认锚点覆盖该时刻，不重新计算日期。
	var committed: int = int(_commit_time.call())
	if committed < now:
		return {}
	var data: Dictionary = _view_at(now) # 重试时仍从未结算的权威记录读取。
	if data.is_empty():
		return {}
	var previous_highest: int = int(data.highest) # 结算前的最高层，用于标记首次突破。
	var receipt: Dictionary = LadderAttemptRules.settle(data, id, result, elapsed_ms, completion, now) # 计算一次候选结算。
	if receipt.is_empty():
		return {}
	if result != "victory":
		return receipt if _publish(data) else {}
	var before_skills: Dictionary = DonVictoryProgress.snapshot(_state, loadout) # 失败时恢复堂吉诃德胜场与技能等级。
	var upgrade: Dictionary = DonVictoryProgress.record(_state, loadout, hash(id)) # 冻结本次胜利产生的升阶提示。
	var before_quests: Dictionary = _state.quests.to_dict() # 回滚时也恢复可能被本次同步推进的日常周期。
	var modes_changed: bool = AdventureQuestService.observe_modes(_state, data, {}) # 使用候选最高通关层，与回执一起提交。
	var day: String = GameTimeService.date_at(now) # 任务使用冻结的胜利经济日。
	var quests_changed: bool = AdventureQuestService.reconcile_ladder_daily(_state, data, day) or modes_changed
	if modes_changed: # 当日已领奖也必须在本次事务内同步新增永久里程碑。
		AdventureQuestService.synchronize(_state, day)
	if not _publish(data):
		if quests_changed:
			_state.quests = AdventureQuestState.from_dict(before_quests)
		DonVictoryProgress.restore(_state, before_skills)
		return {}
	if not upgrade.is_empty():
		receipt["don_upgrade"] = upgrade
	if int(data.highest) > previous_highest:
		receipt["first_clear"] = true
	if quests_changed:
		quest_progress_committed.emit()
	return receipt

## 仅在确认不存在活跃战斗时调用；不退还中断消耗的挑战次数。
func recover_interrupted() -> bool:
	# 同一逻辑时刻用于恢复与结算。
	var now: int = observe_time()
	var data: Dictionary = _view_at(now) # 崩溃恢复只消除活跃凭证，不增加资源。
	if data.is_empty():
		return false
	if data.active.is_empty():
		return true
	return not settle(str(data.active.id), "interrupted", 0, 0, now).is_empty()

## [param character_id] 来自正式人物目录，[param quantity] 为兑换枚数。
## 留给原有晶石调用方，仍然只接受具备专属晶石的角色。
func exchange(character_id: StringName, quantity: int) -> bool:
	return not CharacterSkillRoster.crystal_id(character_id).is_empty() and exchange_offer(character_id, quantity)

## 为 [param offer_id] 返回积分、持有数量和可买组数；不可用时返回空字典。
func quote_offer(offer_id: StringName) -> Dictionary:
	return _offer_terms(view(), LadderShopCatalog.product(offer_id))

## [param offer_id] 是正式商品，[param quantity] 是组数。存档失败时原样恢复积分、背包和金币。
func exchange_offer(offer_id: StringName, quantity: int) -> bool:
	if quantity < 1 or quantity > LadderShopCatalog.MAX_BATCH or not _valid():
		return false
	var offer := LadderShopCatalog.product(offer_id) # 商品、面额和价格不取自界面。
	if offer.is_empty():
		return false
	var data := _view_at(int(_commit_time.call())) # 在同一事务中确认真实换日和余额。
	var terms := _offer_terms(data, offer) # 复核当前库存容量、可用积分与挑战凭证。
	if terms.is_empty() or quantity > int(terms.maximum):
		return false
	var coins_before := _wallet.coin_value # 金币包也随同一主档事务回滚。
	var is_coin_offer := String(offer.item).is_empty() # 金币直接入钱包，其他商品进入背包。
	var items_before: Dictionary[String, int] = _state.items.duplicate() # 背包和展示顺序保持成对恢复。
	var order_before: Array[String] = _state.item_order_ids.duplicate() # 沿用原晶石的库存快照。
	var amount: int = quantity * int(offer.quantity) # 已校验数量与目标存量，乘积不会溢出。
	data.points = int(data.points) - quantity * int(offer.price)
	_committing = true
	if is_coin_offer:
		_set_coins_quietly(coins_before + amount)
	elif not _inventory.add_item(offer.item, amount):
		_committing = false
		return false
	var saved := _write(data) # 全部资产与积分只调用一次正式保存。
	if not saved:
		_state.items.assign(items_before)
		_state.item_order_ids.assign(order_before)
		if is_coin_offer and _wallet.adventure_state == _state:
			_set_coins_quietly(coins_before)
	_committing = false
	if saved and is_coin_offer and _wallet.adventure_state == _state:
		_wallet.coin_value_changed.emit(_wallet.coin_value)
	return saved

## 暂写 [param balance] 时沿用任务奖励的静默入账方式，保存前不发布金币变化。
func _set_coins_quietly(balance: int) -> void:
	var muted := _wallet.is_blocking_signals() # 保留上层原有的信号抑制状态。
	_wallet.set_block_signals(true)
	_wallet.coin_value = balance
	_wallet.set_block_signals(muted)

## 将 [param data] 的真实进度与 [param offer] 目录合成只读报价，购买前再次使用同一规则复核。
func _offer_terms(data: Dictionary, offer: Dictionary) -> Dictionary:
	if data.is_empty() or offer.is_empty():
		return {}
	var points: int = int(data.points) # 真实可支付余额。
	var item: String = offer.item # 金币包直接入钱包。
	var owned: int = _wallet.coin_value if item.is_empty() else _inventory.get_item_count(item) # 按真实资产计算持有量。
	var capacity: int = maxi(0, PlantCardInstance.MAX_JSON_INTEGER - owned) / int(offer.quantity) # 当前资产还容纳多少组。
	var maximum := mini(mini(capacity, points / int(offer.price)), LadderShopCatalog.MAX_BATCH) # 两类资产同时受正式整数边界约束。
	var active: bool = not data.active.is_empty() # 原晶石接口继续拒绝本局挑战中兑换。
	return {"points": points, "owned": owned, "maximum": 0 if active else maximum,
		"active": active, "at_capacity": capacity == 0}

## [param candidate] 为完整候选子域，[param configuration] 仅开局提供；失败时原样恢复。
func _publish(candidate: Dictionary, configuration: Dictionary = {}) -> bool:
	if not _valid():
		return false
	_committing = true
	var saved: bool = _write(candidate, configuration) # 原子保存成功后才向调用者报告。
	_committing = false
	return saved

## [param candidate] 为已准备的天梯快照，[param configuration] 是可选开局装配。扣次和上次出战顺序共用一次保存，调用者持有重入锁。
func _write(candidate: Dictionary, configuration: Dictionary = {}) -> bool:
	if LadderCheckpoint.decode(candidate).is_empty():
		return false
	var previous_deck: Array[String] = _state.selected_card_uids # set_deck 替换数组，保存失败时可直接恢复原引用。
	if not configuration.is_empty():
		var uids: Array[String] = [] # 从已冻结的出战材料提取顺序，不受背包排序影响。
		for snapshot: Dictionary in configuration.get("cards", []): # 每张同种卡都有独立 UID。
			uids.append(snapshot.uid)
		if not uids.is_empty() and not _inventory.set_deck(uids):
			return false
	var previous: Dictionary = _wallet.ladder_checkpoint # 旧快照不被候选修改。
	var evidence: Array[Dictionary] = _state.integrity.challenge_evidence.duplicate(true) # 材料和经济域一并回滚。
	var seen: bool = _state.quests.facts.get("ladder_seen", false) # 首次有效开局才表示实际进入。
	if not candidate.active.is_empty():
		_state.quests.facts["ladder_seen"] = true
	ChallengeAudit.record_transition(_state, previous, candidate, configuration)
	_wallet.ladder_checkpoint = candidate
	if _persist.call() == true:
		return true
	_wallet.ladder_checkpoint = previous
	_state.selected_card_uids = previous_deck
	if not seen:
		_state.quests.facts.erase("ladder_seen")
	_state.integrity.challenge_evidence.assign(evidence)
	return false

## 核验档案、背包和保存回调，拒绝跨档案发布。
func _valid() -> bool:
	return not _committing and is_instance_valid(_wallet) and _state != null \
		and _wallet.adventure_state == _state and _inventory != null and _inventory.owns_state(_state) \
		and _is_current.is_valid() and _persist.is_valid() and _read_time.is_valid() \
		and _commit_time.is_valid() and _is_current.call() == true
