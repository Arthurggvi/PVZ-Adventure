## 真实任务、商店及图书馆事务跨日和故障矩阵。
extends RefCounted

## 正式业务服务。
const Shop = preload("res://scripts/adventure/shop/shop_service.gd")
const Library = preload("res://scripts/adventure/library/library_service.gd")
const DAY: int = 86400000

## [param suite] 为已加载档案及确定性设备时钟。
static func run(suite: Node) -> void:
	var state: AdventureState = suite.state
	var wallet: GlobalGameState = suite.wallet
	var inventory: AdventureInventoryService = suite.inventory
	var shop := Shop.new(state, inventory, wallet, suite.persist, func(): return true)
	var library := Library.new(state, inventory, wallet, suite.persist)
	var day: String = AdventureQuestService.today()
	suite.check(day == GameTimeService.date_at(suite.START / 1000) and not day.is_empty(), "fixed UTC+8 initial day")
	suite.check(state.quests.day == day, "quest initialization uses shared day")
	var anchor: Dictionary = SaveFileStore.read(GameTimeService.ANCHOR_PATH).data
	suite.advance(500, 500)
	for i: int in 100:
		AdventureQuestService.today()
	suite.check(SaveFileStore.read(GameTimeService.ANCHOR_PATH).data == anchor, "100 same-day polls no disk writes")
	# 每日登录真实领取，回拨日历和重复点击均不得重领。
	var claim: String = AdventureQuestService.claim(state, inventory, wallet, suite.persist, "daily_login", day, AdventureQuestService.checkpoint_today())
	suite.check(claim.is_empty() and AdventureQuestService.claimed(state, "daily_login"), "daily quest claim")
	var coins: int = wallet.coin_value
	suite.check(not AdventureQuestService.claim(state, inventory, wallet, suite.persist, "daily_login", day, AdventureQuestService.checkpoint_today()).is_empty()
		and wallet.coin_value == coins, "duplicate daily claim blocked")
	# 限购商品成交后当天不可重复购买，旧 token 永久失效。
	var offer: Dictionary = shop.quote("growth_agent_lv5")
	if not suite.check(not offer.is_empty() and shop.buy(offer.token).ok, "shop limited purchase"):
		return
	suite.check(shop.quote("growth_agent_lv5").sold and not shop.buy(offer.token).ok, "shop limit and stale token")
	# 图书馆免费上架、一次付费换书及单货位出售。
	if not suite.check(library.ensure_today().ok and library.shelf().day == day, "library initial shelf"):
		return
	var revision: int = int(library.shelf().revision)
	suite.check(library.refresh(revision).ok and library.shelf().refresh_used, "library paid refresh")
	revision = int(library.shelf().revision)
	suite.check(not library.refresh(revision).ok, "library second refresh blocked")
	suite.check(library.buy(revision, 0).ok and not library.buy(revision, 0).ok, "library slot sold once")
	# 当前设备墙钟大幅修改，三个系统仍在原经济日。
	suite.advance(1000, 365 * DAY)
	Global.refresh_quests()
	suite.check(AdventureQuestService.today() == day and state.quests.day == day and AdventureQuestService.claimed(state, "daily_login"), "forward wall no quest rollover")
	suite.check(shop.quote("growth_agent_lv5").sold and library.shelf().day == day and not library.refresh(revision).ok, "forward wall no restock")
	suite.advance(1000, -730 * DAY)
	suite.check(AdventureQuestService.today() == day, "rollback wall no rollover")
	# 真正跨日、但锚点不可写：保留原任务和资产；所有日历交易拒绝提交。
	var old_tasks: Dictionary = state.quests.to_dict()
	var old_shop: Dictionary = state.shop.to_dict()
	var old_library: Dictionary = state.library.to_dict()
	var old_coin: int = wallet.coin_value
	suite.check(suite.fault(true), "inject day-boundary anchor failure")
	suite.advance(9000, 0)
	suite.check(AdventureQuestService.today().is_empty(), "new day not published before clock checkpoint")
	Global.refresh_quests()
	suite.check(state.quests.to_dict() == old_tasks, "failed rollover preserves tasks")
	suite.check(not shop.buy(offer.token).ok and state.shop.to_dict() == old_shop and wallet.coin_value == old_coin, "shop anchor failure preserves assets")
	suite.check(not library.ensure_today().ok and state.library.to_dict() == old_library, "library anchor failure preserves stock")
	suite.check(not AdventureQuestService.claim(state, inventory, wallet, suite.persist, "daily_login", day, AdventureQuestService.checkpoint_today()).is_empty()
		and state.quests.to_dict() == old_tasks, "daily claim fails closed")
	suite.check(suite.fault(false), "restore anchor path")
	var next_day: String = AdventureQuestService.checkpoint_today()
	Global.refresh_quests()
	suite.check(next_day > day and state.quests.day == next_day and not AdventureQuestService.claimed(state, "daily_login"), "real midnight rolls quest once")
	suite.check(not shop.quote("growth_agent_lv5").sold and not shop.buy(offer.token).ok, "new quota rejects yesterday token")
	suite.check(library.ensure_today().ok and library.shelf().day == next_day and not library.shelf().refresh_used, "new day restocks library once")
	# 昨日冻结的天梯/裂隙战果不得填充今日已经刷新的任务。
	var before: Dictionary = state.quests.to_dict()
	AdventureQuestService.record_event(state, "boss_defeated", "", day)
	suite.check(state.quests.to_dict() == before, "old day deferred event not credited to today")
	# 玩家主档故障回滚独立于已经成功写入的时钟锚。
	suite.save_failure = true
	offer = shop.quote("growth_agent_lv5")
	old_shop = state.shop.to_dict()
	old_coin = wallet.coin_value
	suite.check(not shop.buy(offer.token).ok and state.shop.to_dict() == old_shop and wallet.coin_value == old_coin, "shop profile failure rollback")
	old_library = state.library.to_dict()
	suite.check(not library.refresh(int(old_library.revision)).ok and state.library.to_dict() == old_library and wallet.coin_value == old_coin, "library profile failure rollback")
	old_tasks = state.quests.to_dict()
	suite.check(not AdventureQuestService.claim(state, inventory, wallet, suite.persist, "daily_login", next_day, AdventureQuestService.checkpoint_today()).is_empty()
		and state.quests.to_dict() == old_tasks and wallet.coin_value == old_coin, "quest profile failure rollback")
	suite.save_failure = false
	suite.check(shop.buy(offer.token).ok and shop.quote("growth_agent_lv5").sold, "shop retry exactly once")
