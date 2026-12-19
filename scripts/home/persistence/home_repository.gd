## 家园仓库。库存、装修、种植与工作台统一使用主档的时间锚和同步原子提交。
extends RefCounted
class_name HomeRepository

## 家园成功写盘的实例信号，由订阅入口在钱包上注册，兼容仍在运行的旧版全局状态。
const CHECKPOINT_COMMITTED_SIGNAL := &"home_checkpoint_committed"
## 家园礼包和首次浇水的标记跟随同一主档提交。
const Progress := preload("res://scripts/adventure/tutorial/tutorial_progress.gd")
## 工作台只接收植物合成材料或同系列可升阶道具。
const Workshop = preload("res://scripts/home/persistence/home_workshop.gd")
## 戴夫礼包含三只花盆，播种库存另加一粒普通豌豆射手种子。
const OPENING_POTS := 3
## 家园靶场永久使用权，仅首次确认时从正式钱包扣除。
const RANGE_COST := 100000
## 历史布局的证明与撤销只由仓库发放。
const PlacementMigration = preload("res://scripts/home/persistence/home_placement_migration.gd")
const Journal = preload("res://scripts/home/persistence/home_decoration_journal.gd")

## 绑定当前玩家的全局状态，不跨档案写入。
var _wallet: GlobalGameState
## 用于检测重新载入、切换或清除档案的冒险状态身份。
var _state: AdventureState
## 检查正式档案仍在使用的回调。
var _is_current: Callable
## 正式写盘回调。修改器可注入带来源记录的同一次提交。
var _persist: Callable
## 提交统一逻辑时间并返回 UTC 秒的回调。
var _clock: Callable
## 同步事务期间拒绝重入。
var _committing := false
## 仓库会话撤销历史与规范化读缓存；不存入玩家主档。
var _journal := Journal.new()
var _cached_raw: Dictionary = {}
var _cached_view: Dictionary = {}
var _cache_ready := false

## [param wallet] 为当前主档状态，[param is_current]、[param persist]、[param clock] 由既有服务提供。
func _init(wallet: GlobalGameState, is_current: Callable, persist: Callable, clock: Callable) -> void:
	_wallet = wallet
	_state = wallet.adventure_state if is_instance_valid(wallet) else null
	_is_current = is_current
	_persist = persist
	_clock = clock

## 建立正式档案仓库。[param persist] 可替换为带操作来源的写盘回调，未载入主档时返回 null。
static func current_profile(persist: Callable = Callable()) -> HomeRepository:
	if not is_instance_valid(Global.save_service) or not Global.save_service.is_current_profile_loaded():
		return null
	var save_callback := persist if persist.is_valid() else Global.save_service.save_now # 装修与发放均使用同一主档。
	return HomeRepository.new(Global.global_game_state, Global.save_service.is_current_profile_loaded,
			save_callback, GameTimeService.checkpoint_unix_seconds)

## 查询仓库是否仍属于当前有效档案。
func is_current() -> bool:
	return is_instance_valid(_wallet) and _state != null and _wallet.adventure_state == _state and _is_current.is_valid() and _is_current.call() == true

## 为当前档案订阅成功写盘后的通知。[param callback] 在下一次消息循环读取新状态，重复订阅只连接一次。
func watch(callback: Callable) -> void:
	if not is_current():
		return
	if not _wallet.has_signal(CHECKPOINT_COMMITTED_SIGNAL):
		_wallet.add_user_signal(CHECKPOINT_COMMITTED_SIGNAL)
	if not _wallet.is_connected(CHECKPOINT_COMMITTED_SIGNAL, callback):
		_wallet.connect(CHECKPOINT_COMMITTED_SIGNAL, callback, Object.CONNECT_DEFERRED)

## 返回独立快照。读取保留主档原始版本，首次写盘自动迁移。
func view() -> Dictionary:
	if not is_current():
		return {}
	var raw: Dictionary = _wallet.home_checkpoint # 深比较避免同一字典被原位改写而错误命中。
	if not _cache_ready or raw != _cached_raw:
		_cached_raw = raw.duplicate(true)
		_cached_view = HomeCheckpoint.decode(raw)
		_cache_ready = true
	return _cached_view.duplicate(true)

## 真实进入家园才重试待交付礼包；失败不影响冒险主线，也不伪造经济收据。
func prepare_opening() -> bool:
	return is_current() and Progress.story_resolved(_state, Progress.HOME_OPENING) \
		and grant_opening_gift() and initialize()

## 第一次进家建立快照。已有档案只校验，下次成功写盘时迁移版本。
func initialize() -> bool:
	if _committing or not is_current():
		return false
	if not _wallet.home_checkpoint.is_empty():
		return not view().is_empty()
	_committing = true
	return _write(_load_or_create())

## 在正式家园库存发放 [param asset] 的 [param amount] 份。保存失败或超过数量边界时返回 false。
func grant_furniture(asset: StringName, amount: int) -> bool:
	if _committing or not is_current() or not HomeDecorCatalog.is_catalog_item(asset) or amount <= 0:
		return false
	_committing = true
	var candidate := _load_or_create() # 尚无家园存档时，把初始纸箱与领取合并进一次写盘。
	if candidate.is_empty():
		_committing = false
		return false
	if not _add_stock(candidate.owned, String(asset), amount):
		_committing = false
		return false
	return _write(candidate)

## 向已通关草坪普通阶段的正式档案发放戴夫的礼包。赠品与两个入口的开放记录共用一次写盘。
## 已领取时返回 true，保存失败时还原旧库存和开放状态，允许原对白重试。
func grant_opening_gift() -> bool:
	if _committing or not is_current():
		return false
	if Progress.home_gift_granted(_state):
		return true
	if not Progress.home_eligible(_state):
		return false
	_committing = true
	var candidate := _load_or_create() # 兼容旧档已有的布置、购买记录和种子。
	var seed := HomePlantingRules.seed_key(HomePlantingRules.OPENING_PLANT, HomePlantingRules.OPENING_QUALITY) # 品质沿用正式种子库存。
	if candidate.is_empty() or not _add_stock(candidate.owned, String(HomePlantingRules.POT_ASSET), OPENING_POTS) \
			or not _add_stock(candidate.seeds, seed, 1):
		_committing = false
		return false
	var saved := Progress.mark_step(_state, _wallet, _write.bind(candidate), Progress.HOME_GIFT_GRANTED) # 状态标记在保存失败后一起撤回。
	_committing = false
	return saved

## 在同一次存档中补齐尚未拥有的家具种类。返回增加种类数，存档失败或不合法时返回 -1。
func grant_all_furniture() -> int:
	if _committing or not is_current():
		return -1
	_committing = true
	var candidate := _load_or_create() # 保留已有份数与当前布置。
	if candidate.is_empty():
		_committing = false
		return -1
	var added := 0 # 新补齐的种类数。
	for asset: StringName in HomeDecorCatalog.ASSETS: # 发放所有家具和灯具类型。
		var id := String(asset) # 存档键保持纯 JSON 类型。
		if not candidate.owned.has(id):
			candidate.owned[id] = 1
			added += 1
	if added == 0:
		_committing = false
		return 0
	return added if _write(candidate) else -1

## 发放 [param plant] 与 [param quality] 组合的 [param amount] 粒种子。
## 发放与初次建档可同次保存；非法输入或写盘失败返回 false。
func grant_seed(plant: int, quality: int, amount: int) -> bool:
	if not PlantCardInstance.is_plant_type(plant) or not HomePlantingRules.valid_quality(quality):
		return false
	return grant_seeds({HomePlantingRules.seed_key(plant, quality): amount})

## 在同一笔保存中发放 [param seeds]；键为规范种子身份，值为颗数。
## [method current_profile] 注入阶段结算的提交时，家园与本阶段奖励共享一次成功结果。
func grant_seeds(seeds: Dictionary) -> bool:
	if _committing or not is_current() or seeds.is_empty():
		return false
	_committing = true
	var candidate := _load_or_create() # 未进过家园也可以领取，沿用家园初建规则。
	if candidate.is_empty():
		_committing = false
		return false
	for key: Variant in seeds: # 所有有效份数先进入独立候选，任何失败都不发布半笔奖励。
		var amount: Variant = seeds[key] # 规范键和值均沿用家园的 JSON 校验。
		if HomePlantingRules.seed_identity(key) == Vector2i.ZERO or not PlantCardInstance.is_positive_integer(amount) \
				or not _add_stock(candidate.seeds, key, int(amount)):
			_committing = false
			return false
	return _write(candidate)

## 在空花盆 [param pot_id] 播种 [param plant] 的 [param quality] 品质种子。
## 成功返回空身份；时钟、花盆、库存或写盘失败时保留原库存和作物。
func plant_seed(pot_id: String, plant: int, quality: int) -> StringName:
	if _committing or not is_current() or not HomePlantingRules.valid_quality(quality):
		return &"unavailable"
	_committing = true
	var error := _prepare_planting(pot_id, plant, quality) # 先占用事务，再提交时间锚。
	_committing = false
	return error

## 核对 [param pot_id] 与种子 [param plant]、[param quality]。扣一粒种子并写入作物期限。
func _prepare_planting(pot_id: String, plant: int, quality: int) -> StringName:
	var duration := HomePlantingRules.duration_for(plant) # 初始成熟期限在播种时确定，单位为秒。
	if duration <= 0:
		return &"unavailable"
	var now := _confirmed_production_time() # 播种只能使用已提交的统一时间样本。
	if now <= 0 or now > PlantCardInstance.MAX_JSON_INTEGER - duration:
		return &"clock"
	var candidate := view() # 时间确认后读取仍属于当前档案的快照。
	if candidate.is_empty() or not candidate.furniture.any(func(record: Dictionary) -> bool: # 只允许已摆实物。
			return record.id == pot_id and StringName(record.asset) == HomePlantingRules.POT_ASSET):
		return &"unavailable"
	if now < int(candidate.created_at):
		return &"clock"
	if candidate.plots.has(pot_id):
		return &"occupied"
	var key := HomePlantingRules.seed_key(plant, quality) # 同物种的各品质独立消耗。
	var count := int(candidate.seeds.get(key, 0)) # 当前批次剩余粒数。
	if count == 0:
		return &"no_seed"
	candidate.plots[pot_id] = {"plant": plant, "quality": quality, "planted_at": now,
			"ready_at": now + duration, "last_harvest_day": "", "last_watered_at": 0}
	if not PlacementMigration.normalize(candidate, HomeCheckpoint.VERSION):
		return &"space" # 成熟空间不够时不消耗种子、不写盘。
	if count == 1:
		candidate.seeds.erase(key)
	else:
		candidate.seeds[key] = count - 1
	return &"" if _write(candidate) else &"save_failed"

## 给 [param pot_id] 中有浇水资格且未成熟的作物浇水。
## 成功回执含新成熟 UTC 秒、实际节省的秒数及是否当场成熟。失败保持原来的浇水与成长记录。
func water_crop(pot_id: String) -> Dictionary:
	if _committing or not is_current():
		return {"ok": false, "error": &"unavailable"}
	_committing = true
	var result := _prepare_watering(pot_id) # 在同一次提交中缩短期限并重开缺水周期。
	_committing = false
	return result

## [param plot] 在 [param now]（逻辑 UTC 秒）是否可浇水，界面和实际提交复用同一资格。
func can_water(plot: Dictionary, now: int) -> bool:
	return is_current() and HomePlantingRules.can_water(plot, now, _opening_watering_pending())

## 礼包已领取且未登记首次浇水时，普通豌豆射手可使用新手机会。
func _opening_watering_pending() -> bool:
	return Progress.story_resolved(_state, Progress.HOME_OPENING) \
		and not _state.tutorial_steps.get(Progress.HOME_FIRST_WATER, false)

## 按已提交时间核对 [param pot_id] 当前的浇水资格；作物最早于这次浇水时成熟。
func _prepare_watering(pot_id: String) -> Dictionary:
	var now := _confirmed_production_time() # 业务资格以主档共享的持久时间为准。
	if now <= 0:
		return {"ok": false, "error": &"clock"}
	var candidate := view() # 解码已核验花盆所在布局及作物身份。
	var plot: Dictionary = candidate.get("plots", {}).get(pot_id, {}) # 仅对当前仍摆放的真实花盆生效。
	if plot.is_empty():
		return {"ok": false, "error": &"unavailable"}
	var ready_at := int(plot.ready_at) # 浇水前已保存的成熟时刻。
	if now >= ready_at:
		return {"ok": false, "error": &"already_mature"}
	if not can_water(plot, now):
		return {"ok": false, "error": &"not_dry"}
	var shortened := maxi(now, ready_at - HomePlantingRules.WATERING_SAVED_SECONDS) # 剩余不足一小时便即时成熟。
	plot.ready_at = shortened
	plot.last_watered_at = now
	var completes_opening := _opening_watering_pending() and HomePlantingRules.is_opening_crop(plot) # 其他物种或品质的浇水不消耗教学机会。
	var saved := Progress.mark_step(_state, _wallet, _write.bind(candidate), Progress.HOME_FIRST_WATER) \
		if completes_opening else _write(candidate) # 与作物期限同时保存，失败时仍可照常重试。
	if not saved:
		return {"ok": false, "error": &"save_failed"}
	return {"ok": true, "ready_at": shortened, "saved_seconds": ready_at - shortened, "matured": shortened == now}

## 采收 [param pot_id] 的成熟植株。成功回执含物种、品质、金币数和新卡 UID，失败回执含错误身份。
func harvest_crop(pot_id: String) -> Dictionary:
	if _committing or not is_current():
		return {"ok": false, "error": &"unavailable"}
	_committing = true
	var result := _prepare_harvest(pot_id) # 金币或卡片与同一次家园快照一起提交。
	_committing = false
	return result

## 依据已提交的统一时间采收 [param pot_id]。金盏花留盆，其他植物采收后清盆。
func _prepare_harvest(pot_id: String) -> Dictionary:
	var now := _confirmed_production_time() # 资格确认不使用面板缓存时间。
	if now <= 0:
		return {"ok": false, "error": &"clock"}
	var candidate := view() # 采收日与奖励只改动本次候选。
	var plot: Dictionary = candidate.get("plots", {}).get(pot_id, {}) # 读取已校验身份的作物。
	if plot.is_empty():
		return {"ok": false, "error": &"unavailable"}
	if HomePlantingRules.stage(plot, now) != HomePlantingRules.Stage.MATURE:
		return {"ok": false, "error": &"not_ready"}
	if not HomePlantingRules.can_harvest(plot, now):
		return {"ok": false, "error": &"already_harvested"}
	var plant: int = plot.plant # 金盏花每个经济日最多领取一次。
	var quality: int = plot.quality # 同一品质确定金币数或新卡星级。
	var result := {"ok": true, "plant": plant, "quality": quality, "coins": 0, "card_uid": ""} # 确认保存后返回。
	if plant == HomePlantingRules.MARIGOLD:
		plot.last_harvest_day = GameTimeService.date_at(now)
		result.coins = HomePlantingRules.coins_for(quality)
	else:
		candidate.plots.erase(pot_id)
	return result if _write(candidate, 0, result) else {"ok": false, "error": &"save_failed"}

## 回收 [param pot_id] 中任一阶段的金盏花为相同品质的种子。成功清盆并返回空身份。
func recover_marigold(pot_id: String) -> StringName:
	if _committing or not is_current():
		return &"unavailable"
	var candidate := view() # 回收不改变经济日，只归还该植株的种子。
	if candidate.is_empty():
		return &"unavailable"
	var plot: Dictionary = candidate.plots.get(pot_id, {}) # 空盆和其他物种不能回收成金盏花种子。
	if plot.is_empty() or int(plot.plant) != HomePlantingRules.MARIGOLD:
		return &"wrong_crop"
	var key := HomePlantingRules.seed_key(HomePlantingRules.MARIGOLD, int(plot.quality)) # 归还原品质。
	if not _add_stock(candidate.seeds, key, 1):
		return &"unavailable"
	candidate.plots.erase(pot_id)
	_committing = true
	return &"" if _write(candidate) else &"save_failed"

## 取得种植与工作台事务用的已确认 UTC 秒。时钟无效或档案已变化时返回 -1。
func _confirmed_production_time() -> int:
	var now: int = _clock.call() if _clock.is_valid() else -1 # 与家园扩建共用持久时间接口。
	return now if now > 0 and is_current() else -1

## 取 [param asset] 当前可投的背包库存，界面选择不会预扣。
func workshop_items(asset: StringName) -> Dictionary:
	return Workshop.available(asset, _state.items) if is_current() else {}

## 将 [param inputs] 投入已摆放的 [param id]，成功后才开始计时。失败返回错误身份。
func start_work(id: String, inputs: Dictionary) -> StringName:
	if _committing or not is_current():
		return &"unavailable"
	_committing = true
	var error := _prepare_work(id, inputs, false) # 统一释放所有前置拒绝路径的写锁。
	_committing = false
	return error

## 领取 [param id] 已完成的唯一成品。失败时保留原批次，不能重抽或重复领取。
func claim_work(id: String) -> StringName:
	if _committing or not is_current():
		return &"unavailable"
	_committing = true
	var error := _prepare_work(id, {}, true) # 只有领取路径能清空批次。
	_committing = false
	return error

## 对 [param id] 的真实家具核验时钟和背包。[param claim] 时发货，否则按 [param inputs] 扣料。
func _prepare_work(id: String, inputs: Dictionary, claim: bool) -> StringName:
	var now := _confirmed_production_time() # 和种植一样，提交使用持久时钟，独立于画面及游戏倍速。
	var candidate := view() # 只改动待提交快照。
	if candidate.is_empty():
		return &"unavailable"
	if now < int(candidate.created_at):
		return &"clock"
	var asset := &"" # 绝不信任面板提交的机器种类或预览结果。
	for piece: Dictionary in candidate.furniture: # 同款机器可以同时开工，按摆件身份区分。
		if piece.id == id:
			asset = StringName(piece.asset)
			break
	if not Workshop.is_station(asset):
		return &"unavailable"
	var job: Dictionary = candidate.work_orders.get(id, {}) # 从开工到成功领取始终占用一个批次。
	var inventory := AdventureInventoryService.new(_state) # 所有物品进出沿用冒险背包的整数边界。
	var before := _state.items.duplicate() # 暂写对象只含整数，无需复制卡片和其他主档内容。
	if claim:
		if job.is_empty() or Workshop.remaining(job, now) != 0:
			return &"not_ready"
		if not inventory.add_item(job.output, 1):
			return &"stock"
		candidate.work_orders.erase(id)
	else:
		if not job.is_empty():
			return &"busy"
		var output := Workshop.produce(asset, inputs, _state.items) # 只在开始时随机，掉线或读档不改变结果。
		if output.is_empty():
			return &"materials"
		if now > PlantCardInstance.MAX_JSON_INTEGER - Workshop.duration_for(output):
			return &"clock"
		for item: String in inputs: # 同一次保存包含所有混合投料。
			if not inventory.consume_item(item, inputs[item]):
				_state.items.assign(before)
				return &"materials"
		candidate.work_orders[id] = {"started_at": now, "output": output}
	if _write(candidate):
		return &""
	_state.items.assign(before)
	return &"save"

## 读取正式档案的可用金币，档案失效时返回 -1。
func coin_balance() -> int:
	return _wallet.coin_value if is_current() else -1

## 仅在已初始化家园中购买靶场。重复确认不扣费，持久化失败时钱包和使用权一并还原。
func unlock_range() -> StringName:
	if _committing or not is_current():
		return &"unavailable"
	var candidate := view() # 每次重新取得购买状态，不信任打开弹窗时的余额或按钮状态。
	if candidate.is_empty():
		return &"unavailable"
	if candidate.range_unlocked:
		return &"ok"
	if _wallet.coin_value < RANGE_COST:
		return &"coins"
	_committing = true
	candidate.range_unlocked = true
	return &"ok" if _write(candidate, RANGE_COST) else &"save"

## 读取有效经济日。时钟异常时暂停报价，时间锚回退时保留已成交日的限购。
func market_day() -> String:
	if not is_current():
		return ""
	var today := GameTimeService.period_day() # 统一使用 UTC+8 经济日，跨日由时钟服务确认。
	return _market_day_at(today)

## 返回 [param day] 的商品和余量。[param special] 只切换货架，购买时仓库会按商品身份重验。
func market_offers(day: String, special := false) -> Array[Dictionary]:
	if not is_current():
		return []
	var sales: Variant = _wallet.home_checkpoint.get("market", {}) # 展示只读当日售罄记录。
	return HomeMarket.offers(day, sales, special) if HomeMarket.valid_sales(sales) else []

## 返回 [param category] 的固定商品和永久购买状态，玩家首次进家之前也可查看。
func finish_offers(category: String) -> Array[Dictionary]:
	if not is_current():
		return []
	var current := view() # 旧版家园沿用已铺款式；拒绝无法解码的非空主档。
	if current.is_empty() and not _wallet.home_checkpoint.is_empty():
		return []
	return HomeMarket.finish_offers(category, current.get("finish_owned", {}))

## 以确认的 [param price] 买断 [param category] 的 [param id]。
## 成功返回空身份，失败保留原金币和家园。永久报价无需日期校验。
func buy_finish(category: String, id: String, price: int) -> StringName:
	if _committing or not is_current():
		return &"unavailable"
	if price <= 0 or price != HomeMarket.finish_price(category, id):
		return &"changed"
	_committing = true
	var error := _prepare_finish_purchase(category, id, price) # 与家具交易共用独占写盘和金币回滚。
	_committing = false
	return error

## 将已核价的 [param category]、[param id] 及 [param price] 合并进同笔金币支出。
func _prepare_finish_purchase(category: String, id: String, price: int) -> StringName:
	var candidate := _load_or_create() # 尚无家园的玩家可以在百货同次建档。
	if candidate.is_empty():
		return &"clock" if _wallet.home_checkpoint.is_empty() else &"unavailable"
	if HomeDecorCatalog.owns_finish(candidate.finish_owned, category, id):
		return &"owned"
	if _wallet.coin_value < price:
		return &"coins"
	var purchased: Array = candidate.finish_owned.get_or_add(category, []) # 购买权独立于家具及消耗品库存。
	purchased.append(id)
	return &"" if _write(candidate, price) else &"save"

## 按照 [param id]、[param day] 与 [param price] 重验货牌，原子保存扣款、家具入库及售罄。
## 成功返回空身份。错误身份区分时钟、库存、余额及存储故障。
func buy_furniture(id: String, day: String, price: int) -> StringName:
	if _committing or not is_current():
		return &"unavailable"
	_committing = true
	var error := _prepare_purchase(id, day, price) # 所有拒绝路径都由外层释放事务锁。
	_committing = false
	return error

## [param id]、[param day] 与 [param price] 构成玩家确认的报价。失败保留钱包与家园原值。
func _prepare_purchase(id: String, day: String, price: int) -> StringName:
	var now: int = _clock.call() # 必须先提交时间锚，旧日的货牌不得跨午夜成交。
	if now <= 0 or not is_current():
		return &"clock"
	var confirmed := _market_day_at(GameTimeService.date_at(now)) # 与窗口展示采用同一套回退规则。
	if day != confirmed:
		return &"changed"
	var candidate := view() # 通过家园原有校验保留摆放、装修和施工数据。
	if _wallet.home_checkpoint.is_empty():
		candidate = HomeCheckpoint.create(now)
	if candidate.is_empty():
		return &"unavailable"
	candidate.market = HomeMarket.stock_for_day(confirmed, candidate.market)
	for offer: Dictionary in HomeMarket.offers(confirmed, candidate.market, id in HomeMarket.SPECIAL_IDS): # 只接受仍上架的库存。
		if offer.id != id or int(offer.price) != price:
			continue
		if offer.sold:
			return &"sold"
		if _wallet.coin_value < price:
			return &"coins"
		if not _add_stock(candidate.owned, id, 1):
			return &"stock"
		candidate.market.sold.append(id)
		if not HomeMarket.valid_sales(candidate.market):
			return &"unavailable"
		return &"" if _write(candidate, price) else &"save"
	return &"changed"

## [param today] 为有效时钟样本。校正过的较早日期不重开已经成交的同一经济日。
func _market_day_at(today: String) -> String:
	var sales: Variant = _wallet.home_checkpoint.get("market", {}) # 主档只保存最后一次发生购买的日期。
	var last_sale_day: String = sales.get("day", "") if HomeMarket.valid_sales(sales) else "" # 无有效历史即使用当前日。
	return last_sale_day if not today.is_empty() and last_sale_day > today else today

## 为 [param owned] 的 [param id] 增加 [param amount] 份。超出 JSON 的整数边界时保留原数量。
static func _add_stock(owned: Dictionary, id: String, amount: int) -> bool:
	var balance := int(owned.get(id, 0)) # 家具总数含现有摆放，种子总数只含未使用的种子。
	if amount > PlantCardInstance.MAX_JSON_INTEGER - balance:
		return false
	owned[id] = balance + amount
	return true

## 以固定价格为 [param area] 开工。成功返回空身份，拒绝时不改变金币或家园。
func begin_expansion(area: StringName) -> StringName:
	if _committing or not is_current():
		return &"unavailable"
	if area not in HomeExpansion.AREAS:
		return &"invalid"
	var current := view() # 空家园可与第一次开工一同保存，损坏的存档仍阻止操作。
	if current.is_empty() and not _wallet.home_checkpoint.is_empty():
		return &"unavailable"
	if HomeExpansion.is_open(current, area):
		return &"open"
	if not current.get("construction", {}).is_empty():
		return &"busy"
	if _wallet.coin_value < HomeExpansion.COST:
		return &"coins"
	_committing = true
	var now: int = _clock.call() # 经济操作先取得可持久化的统一逻辑时间。
	if now <= 0 or not is_current():
		_committing = false
		return &"clock"
	if current.is_empty():
		current = HomeCheckpoint.create(now)
	current.construction = {"room": String(area), "started_at": now}
	if not PlacementMigration.normalize(current, HomeCheckpoint.VERSION):
		_committing = false
		return &"placement"
	var candidate := HomeCheckpoint.decode(current) # 校验施工日期与本档历史一致。
	if candidate.is_empty() or _wallet.coin_value < HomeExpansion.COST:
		_committing = false
		return &"coins" if _wallet.coin_value < HomeExpansion.COST else &"clock"
	return &"" if _write(candidate, HomeExpansion.COST) else &"save"

## 当 [param now] 显示到期时验证持久时钟，保存成功返回开放区域，其他情况返回空身份。
func finish_expansion(now: int) -> StringName:
	if _committing or not is_current():
		return &""
	var current := view() # 读取待完工施工单。到期未保存前仍保持施工状态。
	var job: Dictionary = current.get("construction", {})
	if job.is_empty() or now < HomeExpansion.deadline(job):
		return &""
	_committing = true
	var committed: int = _clock.call() # 显示时间不能单独作为开放凭证。
	if committed < HomeExpansion.deadline(job) or not is_current():
		_committing = false
		return &""
	var id := StringName(job.room) # 同次提交清空施工槽并开放区域。
	current.unlocked.append(job.room)
	current.construction = {}
	return id if _write(current) else &""

## 修改器强制开放 [param area]。返回 1 表示新增，0 表示原已开放，-1 表示失败。
func force_open_area(area: StringName) -> int:
	if area not in HomeExpansion.AREAS:
		return -1
	return _force_open([area])

## 修改器一次开放所有扩建区。返回实际新增数量，失败返回 -1。
func force_open_all_areas() -> int:
	return _force_open(HomeExpansion.AREAS)

## 原子开放 [param areas]。当前施工只在其对应区域被强制开放时结束。
func _force_open(areas: Array[StringName]) -> int:
	if _committing or not is_current():
		return -1
	_committing = true
	var current := _load_or_create() # 未进入家园的存档也支持直接开放。
	if current.is_empty():
		_committing = false
		return -1
	var added := 0 # 已开放区域不重复写盘。
	for area: StringName in areas: # 明确使用目录内的区域。
		if HomeExpansion.is_open(current, area):
			continue
		current.unlocked.append(String(area))
		added += 1
		if current.construction.get("room", "") == String(area):
			current.construction = {}
	if added == 0:
		_committing = false
		return 0
	if not PlacementMigration.normalize(current, HomeCheckpoint.VERSION):
		_committing = false
		return -1
	return added if _write(current) else -1

## 静默暂写 [param balance]，家园付费事务成功保存后再通知界面。
func _set_coins_quietly(balance: int) -> void:
	var muted := _wallet.is_blocking_signals() # 保留调用方原有的信号状态。
	_wallet.set_block_signals(true)
	_wallet.coin_value = balance
	_wallet.set_block_signals(muted)

## 将实际摆件 [param id] 的灯设为 [param on]，使用家园主档原有的提交与回滚。
func set_lamp_on(id: String, on: bool) -> bool:
	if _committing:
		return false
	var current := view() # 已通过家园存档校验，开关不会重新摆放家具。
	if current.is_empty():
		return false
	for record: Dictionary in current.furniture: # 以摆件身份区分同一种灯的多个实例。
		if record.id != id:
			continue
		if not HomeDecorCatalog.is_light(StringName(record.asset)):
			return false
		if on == (not current.dark_lamps.has(id)):
			return true
		if on:
			current.dark_lamps.erase(id)
		else:
			current.dark_lamps[id] = true
		_committing = true
		return _write(current)
	return false

## 以 [param expected] 为基线提交 [param proposed] 的家具与饰面。
## 只有仓库的发放方法能改总库存。过期视图、库存、落点或保存不合法均返回空字典。
func commit_decoration(expected: Dictionary, proposed: Dictionary) -> Dictionary:
	var saved := _commit_decoration(expected, proposed)
	if not saved.is_empty() and saved != expected:
		_journal.remember(expected, saved)
	return saved

## 当前 [param expected] 是否仍与仓库真实撤销栈的末项一致。
func can_undo_decoration(expected: Dictionary) -> bool:
	return _journal.can_undo(expected)

## 清空已失效的编辑会话历史，不影响已保存布局。
func clear_decoration_history() -> void:
	_journal.clear()

## 恢复仓库真正记录的上一笔布置。经济库存、作物进度及单调 UID 使用当前档案。
func undo_decoration(expected: Dictionary) -> Dictionary:
	if not _journal.can_undo(expected):
		return {}
	var prior := _journal.target(expected)
	prior.next_uid = expected.next_uid
	var saved := _commit_decoration(expected, prior, prior.get("legacy_placement", {}))
	if not saved.is_empty():
		_journal.consume()
	return saved

## [param restore_proofs] 仅由仓库自身的撤销入口提供；普通提案不能注入权限。
func _commit_decoration(expected: Dictionary, proposed: Dictionary, restore_proofs: Dictionary = {}) -> Dictionary:
	if _committing:
		return {}
	var current := view() # 与当前正式档案比较，避免同帧领取后旧视图覆盖新库存。
	if current.is_empty() or current != expected:
		return {}
	var placed := {} # 现有灯的开关在编辑撤销时也保持其最新状态。
	for record: Dictionary in current.furniture: # 只索引事务开始前已经摆放的身份。
		placed[record.id] = true
	current.furniture = proposed.get("furniture")
	current.finishes = proposed.get("finishes")
	current.next_uid = proposed.get("next_uid")
	var restored: Variant = proposed.get("dark_lamps", {}) # 只有撤销收纳才恢复已离场灯的开关。
	if not restored is Dictionary or not current.furniture is Array:
		return {}
	var retained := {} # 收起的灯退出布置；搬动保持原身份和开关。
	for record: Variant in current.furniture: # 坏记录仍由档案校验拒绝。
		if not record is Dictionary or not record.get("id") is String:
			return {}
		var switches: Dictionary = current.dark_lamps if placed.has(record.id) else restored # 正式状态优先用于现存摆件。
		if switches.has(record.id):
			retained[record.id] = switches[record.id]
	current.dark_lamps = retained
	if not restore_proofs.is_empty():
		var allowed: Dictionary = current.legacy_placement.duplicate(true) # 当前许可与真正历史许可并集。
		for id: String in restore_proofs:
			var old: Array = restore_proofs[id].proofs
			var merged: Array = allowed.get(id, {}).get("proofs", []).duplicate(true)
			for proof: Array in old:
				if proof not in merged:
					merged.append(proof)
			allowed[id] = {"proofs": merged}
		current.legacy_placement = allowed
	var candidate := HomeCheckpoint.decode(current) # 作物和制作记录必须仍指向原来的花盆或设备。
	if candidate.is_empty() or candidate.next_uid < expected.next_uid:
		return {}
	if candidate == expected:
		return expected.duplicate(true)
	_committing = true
	return candidate.duplicate(true) if _write(candidate) else {}

## 返回当前快照，或为确实尚无存档的家园建立未写盘快照。
func _load_or_create() -> Dictionary:
	if not _wallet.home_checkpoint.is_empty():
		return view()
	var now: int = _clock.call() # 经济时间入口先提交安装级锚。
	return HomeCheckpoint.create(now)

## 同步保存 [param candidate] 与可选支出 [param cost] 或采收奖励 [param harvest]。
## 失败还原家园、钱包及本笔新增的卡和发现记录；成功后回填新卡 UID 并通知观察者。
func _write(candidate: Dictionary, cost: int = 0, harvest: Dictionary = {}) -> bool:
	if candidate.is_empty() or not is_current() or not _persist.is_valid() or (cost > 0 and _wallet.coin_value < cost):
		_committing = false
		return false
	# 所有空间事务（包括采收/回收释放作物占位）在发布前统一收敛许可。
	if not PlacementMigration.normalize(candidate, HomeCheckpoint.VERSION):
		_committing = false
		return false
	var previous: Dictionary = _wallet.home_checkpoint # 真实主档尚未确认时保留旧值。
	var before := _wallet.coin_value # 资产扣减与家具发货使用相同的保存结果。
	var earned := int(harvest.get("coins", 0)) # 只有金盏花采收向钱包入账。
	if earned > 0 and (before < 0 or before > PlantCardInstance.MAX_JSON_INTEGER - earned):
		_committing = false
		return false
	var card: Dictionary = {} # 发卡变更的回滚记录；非发卡事务保持为空。
	if not harvest.is_empty() and int(harvest.plant) != HomePlantingRules.MARIGOLD:
		card = _stage_crop_card(int(harvest.plant), int(harvest.quality))
		if card.is_empty():
			_committing = false
			return false
	var balance := before - maxi(cost, 0) + earned # 支出和采收都使用现有主档钱包。
	if balance != before:
		_set_coins_quietly(balance)
	_wallet.home_checkpoint = candidate
	var committed: bool = _persist.call() == true # 可能包含修改器来源的共同提交。
	if not committed:
		if not card.is_empty():
			_state.cards.erase(card.uid)
			_state.card_order_uids.erase(card.uid)
			_state.next_card_id = card.next_id
			if not card.discovery.is_empty():
				_state.almanac_discoveries.erase(card.discovery)
		if is_instance_valid(_wallet) and _wallet.adventure_state == _state:
			_wallet.home_checkpoint = previous
			if balance != before:
				_set_coins_quietly(before)
	if not committed or not is_current():
		_committing = false
		return false
	if balance != before:
		_wallet.coin_value_changed.emit(_wallet.coin_value)
	if not card.is_empty():
		harvest.card_uid = card.uid
		if not card.discovery.is_empty():
			_state.almanac_unread_changed.emit()
	# 玩家可以在打开家园前领取或购买家具，此时可能还没有注册编辑界面的通知信号。
	if _wallet.has_signal(CHECKPOINT_COMMITTED_SIGNAL):
		_wallet.emit_signal(CHECKPOINT_COMMITTED_SIGNAL)
	_committing = false
	return true

## 用现有库存服务暂发 [param plant] 的 [param stars] 星卡。失败返回空字典。
## 图鉴通知延续到存档成功；回执只记录本次变更供写盘失败时撤回。
func _stage_crop_card(plant: int, stars: int) -> Dictionary:
	var next_id := _state.next_card_id # 写盘失败必须还原 UID 分配。
	var key := "plant:%d" % plant # 与现有物种发现协议使用同一身份。
	var discovery := "" if _state.almanac_discoveries.has(key) else key # 空值表示已有发现。
	var muted := _state.is_blocking_signals() # 保存前不发布暂时的图鉴变化。
	_state.set_block_signals(true)
	var uid := AdventureInventoryService.new(_state).add_card(plant, stars) # 分配独立卡片并登记物种。
	_state.set_block_signals(muted)
	return {"uid": uid, "next_id": next_id, "discovery": discovery} if not uid.is_empty() else {}
