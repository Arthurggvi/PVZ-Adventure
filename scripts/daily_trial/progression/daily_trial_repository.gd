## 每日试炼唯一经济事务边界：当日内容、挑战凭证、首胜奖励与主档一起提交。
extends RefCounted
class_name DailyTrialRepository

## 当前主档钱包。
var _wallet: GlobalGameState
## 构造时绑定的档案身份。
var _state: AdventureState
## 同档案背包。
var _inventory: AdventureInventoryService
## 当前档案核验回调。
var _is_current: Callable
## 主档同步原子保存回调。
var _persist: Callable
## 统一只读时钟，允许隔离验证注入。
var _read_time: Callable
## 时间锚提交回调。
var _commit_time: Callable
## 同步资产变更重入保护。
var _busy: bool = false

## [param wallet]、[param inventory]、[param is_current]、[param persist] 为同一档案服务。
## [param read_time] 和 [param commit_time] 默认统一时间服务。
func _init(wallet: GlobalGameState, inventory: AdventureInventoryService, is_current: Callable, persist: Callable,
		read_time: Callable = Callable(), commit_time: Callable = Callable()) -> void:
	_wallet = wallet
	_state = wallet.adventure_state
	_inventory = inventory
	_is_current = is_current
	_persist = persist
	_read_time = read_time if read_time.is_valid() else GameTimeService.now_unix_seconds
	_commit_time = commit_time if commit_time.is_valid() else GameTimeService.checkpoint_unix_seconds

## 是否仍绑定当前正式档案；切档、退出和重入均拒绝。
func _valid() -> bool:
	return not _busy and is_instance_valid(_wallet) and _state != null \
		and _wallet.adventure_state == _state and _inventory != null and _inventory.owns_state(_state) \
		and _is_current.call() == true

## 返回已保存的独立候选，不自动重抽。
func view() -> Dictionary:
	return DailyTrialCheckpoint.decode(_wallet.daily_trial_checkpoint) if _valid() else {}

## [param offer] 为上一场冻结的悬赏。只接续同一经济日、同一候选且没有进行中挑战的回执。
func replay_offer(offer: Dictionary) -> Dictionary:
	var data := view() # 仍在当前档案中生效的悬赏快照。
	if data.is_empty() or not data.active.is_empty() or data.offer != offer:
		return {}
	var day := DailyTrialCheckpoint.day_at(int(_read_time.call())) # 复用当前仓库的统一经济时钟。
	return data if day > 0 and day == int(offer.get("day", 0)) else {}

## [param entries] 为正式注册目录；新的一天首次进入才冻结 Boss 和奖励。
## 池为空、无完整书目、时钟或存档失败时不生成新内容。
func ensure_offer(entries: Dictionary) -> Dictionary:
	var data: Dictionary = view() # 原主档副本。
	var day: int = DailyTrialCheckpoint.day_at(int(_read_time.call())) # 观察到的经济日。
	if data.is_empty() or day <= 0:
		return {}
	if not data.offer.is_empty() and (int(data.offer.day) >= day or not data.active.is_empty()):
		return data
	var ids: Array = entries.keys() # 稳定排序，Boss 均匀抽取。
	ids.sort()
	if ids.size() > 1:
		ids.erase(data.offer.get("boss", ""))
	if ids.is_empty():
		return {}
	# 持久化锚点可能跨日，因此以提交成功的时间为准。
	day = DailyTrialCheckpoint.day_at(int(_commit_time.call()))
	if day <= 0:
		return {}
	if not data.offer.is_empty() and int(data.offer.day) >= day:
		return data
	var rng := RandomNumberGenerator.new() # 不污染全局随机数或战斗随机流。
	rng.seed = ("%s|daily_trial|%d" % [_state.equipment.profile_uid, day]).sha256_text().substr(0, 15).hex_to_int()
	var boss: String = ids[rng.randi_range(0, ids.size() - 1)] # 今日冻结 Boss。
	var rewards: Dictionary = DailyTrialRewards.draw(_state, rng, int(data.offer.get("plant", 0))) # 完整资产包。
	if rewards.is_empty():
		return {}
	rewards.merge({"day": day, "boss": boss, "revision": entries[boss].revision})
	data.offer = rewards
	data.claimed = false
	data.last = {}
	return data if _publish(data) else {}

## [param offer] 为入口冻结的当日内容，[param uids] 为已核验的出战顺序，与挑战凭证一起保存。
## 未提供卡组的调用保留原历史记录。
func begin(offer: Dictionary, uids: Array[String] = []) -> Dictionary:
	var data: Dictionary = view() # 检查权威快照，而非 UI 传入的奖励。
	if data.is_empty() or data.offer != offer or data.offer.is_empty() or not data.active.is_empty():
		return {}
	if not DailyTrialRewards.valid_books(int(data.offer.plant), data.offer.books):
		return {}
	var now: int = int(_commit_time.call()) # 入场日按统一持久锚点冻结。
	if DailyTrialCheckpoint.day_at(now) != int(data.offer.day):
		return {}
	var id: String = SaveProfileIdentity.create_uid() # 唯一挑战凭证。
	if not SaveProfileIdentity.is_valid(id):
		return {}
	data.active = {"id": id, "started_at": now}
	return data.active.duplicate(true) if _publish(data, uids) else {}

## [param id] 是真实战斗凭证，[param victory] 为宿主锁定战果，[param elapsed_ms] 为有效时长。
## 首胜资产与领取标记同一笔保存，重复调用返回原回执。
func settle(id: String, victory: bool, elapsed_ms: int) -> Dictionary:
	var data: Dictionary = view() # 本次候选事务。
	if data.is_empty() or elapsed_ms < 0:
		return {}
	if data.last.get("id") == id:
		return data.last.duplicate(true)
	if data.active.get("id") != id or id.is_empty() or int(_commit_time.call()) < int(data.active.started_at):
		return {}
	var awarded: bool = victory and not data.claimed # 同日练习不发资产。
	var old_items: Dictionary[String, int] = _state.items.duplicate() # 回滚库存。
	var old_order: Array[String] = _state.item_order_ids.duplicate() # 回滚展示顺序。
	var old_coins: int = _wallet.coin_value # 回滚金币。
	var previous: Dictionary = _wallet.daily_trial_checkpoint # 原权威快照。
	_busy = true
	if awarded and not _grant(data.offer):
		_restore_assets(old_items, old_order, old_coins)
		_busy = false
		return {}
	data.claimed = data.claimed or awarded
	data.active = {}
	data.last = {"id": id, "victory": victory, "awarded": awarded, "elapsed_ms": elapsed_ms}
	_wallet.daily_trial_checkpoint = data
	var saved: bool = _persist.call() == true # 整笔主档保存。
	if not saved:
		_wallet.daily_trial_checkpoint = previous
		_restore_assets(old_items, old_order, old_coins)
	_busy = false
	return data.last.duplicate(true) if saved else {}

## 仅从大厅恢复因崩溃或退出而留下的挑战；不扣当日资格。
func recover_interrupted() -> bool:
	var data: Dictionary = view() # 上次正式入场的记录。
	if data.is_empty():
		return false
	return data.active.is_empty() or not settle(str(data.active.id), false, 0).is_empty()

## [param offer] 为主档冻结资产；真实目录校验失败或数值溢出不得发放部分奖励。
func _grant(offer: Dictionary) -> bool:
	if not DailyTrialRewards.valid_books(int(offer.plant), offer.books) \
		or _wallet.coin_value > PlantCardInstance.MAX_JSON_INTEGER - int(offer.coins):
		return false
	for row: Dictionary in DailyTrialRewards.material_rewards(offer): # 冻结道具与背包在同一事务内提交。
		if not _inventory.add_item(str(row.id), int(row.count)):
			return false
	for id: String in offer.books: # 每阶一本真实物品。
		if not _inventory.add_item(id, 1):
			return false
	_wallet.coin_value += int(offer.coins)
	return true

## [param items]、[param order]、[param coins] 为变更前完整资产。
func _restore_assets(items: Dictionary[String, int], order: Array[String], coins: int) -> void:
	_state.items.assign(items)
	_state.item_order_ids.assign(order)
	_wallet.coin_value = coins

## [param data] 为候选快照，[param uids] 仅在开局时提供。写入失败时同时撤销凭证和卡组。
func _publish(data: Dictionary, uids: Array[String] = []) -> bool:
	if not _valid() or DailyTrialCheckpoint.decode(data).is_empty():
		return false
	var previous_deck: Array[String] = _state.selected_card_uids # set_deck 替换数组，失败时恢复旧引用。
	if not uids.is_empty() and not _inventory.set_deck(uids):
		return false
	var previous: Dictionary = _wallet.daily_trial_checkpoint # 保留原始快照引用。
	_busy = true
	_wallet.daily_trial_checkpoint = data
	var saved: bool = _persist.call() == true # 统一提交。
	if not saved:
		_wallet.daily_trial_checkpoint = previous
		_state.selected_card_uids = previous_deck
	_busy = false
	return saved
