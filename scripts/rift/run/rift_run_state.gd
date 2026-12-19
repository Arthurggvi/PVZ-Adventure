## 纯 Run 状态：只持有当前构筑和可持久化状态；不拥有场景、UI、文件或战斗节点。
extends RefCounted
class_name RiftRunState

## 待选第一张基座；新局的首个检查点。
const START_BASE: String = "start_base"
## 待选第一张弹药；已选基座已随检查点保存。
const START_PROJECTILE: String = "start_projectile"
## 状态枚举用稳定字符串，便于存档迁移。
const ROUTE: String = "route"
const ROOM: String = "room"
const LEVEL: String = "level"
const FLOOR: String = "floor"
## 额外 Boss 房间与主题选择独立于普通路线。
const BOSS: String = "boss"
const THEME: String = "theme"
const FINISHED: String = "finished"
## JSON 解码后恢复所有整数字段的精确类型，不保留浮点表示差异。
const INTEGER_FIELDS: Array[String] = ["revision", "seed", "floor", "room", "sun", "xp", "level", "lives", "bonus_sun", "wins", "losses", "cleared"]
## 当前内容契约。
var rules: RiftRunRules
## 局内构筑唯一数据候选。
var build: RiftBuildState
## 其他纯 JSON 字段；仅流转服务及房间事务修改。
var data: Dictionary = {}

## [param config] 内容契约；[param run_id] 唯一身份；[param seed_value] 独立 Run 随机种子。
static func create(config: RiftRunRules, run_id: String, seed_value: int) -> RiftRunState:
	var state := RiftRunState.new() # 尚未持久化的新局候选。
	state.rules = config
	var starter: RiftLootProfile = config.progression.profile_for(1, 1, 0, "starter").loot_for(config.build_catalog) # 首层开局获取权重。
	var drafting: bool = config.start_profile != null # 旧开发夹具可继续直接进入路线。
	state.build = RiftBuildState.new(config.build_catalog, not drafting, seed_value, starter)
	if not drafting and (state.build.base_ids().size() != config.build_catalog.starter_bases.size() or state.build.projectile_ids().size() != config.build_catalog.starter_projectiles.size()):
		return null # 旧夹具也不能发布部分构筑。
	state.data = {"content_id": config.content_id, "run_id": run_id, "revision": 0, "seed": seed_value,
		"floor": 1, "room": 1, "phase": START_BASE if drafting else ROUTE, "sun": config.initial_sun, "xp": 0,
		"level": 0, "lives": RiftRunRules.INITIAL_LIVES, "bonus_sun": 0, "wins": 0,
		"losses": 0, "cleared": 0, "route": [], "selected": "", "used_actions": [],
		"level_offers": [], "books": [], "result": ""}
	RiftCycleFlow.initialize(state)
	RiftEventContracts.initialize(state)
	RiftEventRunPerks.initialize(state)
	RiftRunStatistics.initialize(state)
	if drafting:
		state.build.capacity_limit = config.start_profile.capacity
		var offers: Array[Dictionary] = config.start_profile.offers(config.build_catalog, starter, seed_value) # 先冻结基座候选，选定后才生成弹药。
		if offers.is_empty():
			return null
		state.data["starter_offers"] = offers
	else:
		state.refresh_route()
	return state

## [param raw] 完整快照；内容版本、状态机及构筑必须全部有效。
static func decode(config: RiftRunRules,raw: Variant,schema: int=RiftRunStorage.ENVELOPE_VERSION) -> RiftRunState:
	if not raw is Dictionary or raw.get("content_id") != config.content_id or not SaveProfileIdentity.is_valid(raw.get("run_id")):
		return null
	for key: String in INTEGER_FIELDS: # 数值精确校验。
		if not PlantCardInstance.is_nonnegative_integer(raw.get(key)):
			return null
	if int(raw.floor) < 1 or int(raw.room) < 1 or int(raw.room) > RiftRunRules.ROOMS_PER_FLOOR + 1 or int(raw.lives) > RiftRunRules.INITIAL_LIVES or (int(raw.level)>0 and config.level_threshold(int(raw.level))<0):
		return null
	for key: String in ["route", "used_actions", "level_offers", "books"]: # 只接受明确数组。
		if not raw.get(key) is Array:
			return null
	if not raw.get("selected") is String or not raw.get("phase") in [START_BASE, START_PROJECTILE, ROUTE, ROOM, LEVEL, FLOOR, BOSS, THEME, FINISHED] or not raw.get("result") is String:
		return null
	if int(raw.wins)>int(raw.cleared) or (config.settlement!=null and (not PlantCardInstance.is_nonnegative_integer(raw.get("boss_wins")) or int(raw.boss_wins)>int(raw.wins))):
		return null
	if int(raw.level) > 0 and int(raw.xp) < config.level_threshold(int(raw.level)):
		return null
	if config.level_curve!=null and int(raw.bonus_sun)>config.level_curve.income_cap:
		return null
	if raw.phase != FINISHED and not raw.result.is_empty():
		return null
	var decoded: RiftBuildState = RiftBuildCodec.decode(config.build_catalog, raw.get("build")) # 独立完整构筑。
	if decoded == null or decoded.inventory.strategy_seed != int(raw.seed) or not decoded.formation().is_empty():
		return null # 房间级检查点不保存战斗部署历史。
	var state := RiftRunState.new() # 尚未发布的解码候选。
	state.rules = config
	state.build = decoded
	state.data = raw.duplicate(true)
	state.data.erase("build")
	for key: String in INTEGER_FIELDS: # 规范化 JSON 浮点整数表示。
		state.data[key] = int(raw[key])
	if not RiftRunStatistics.validate(state) or not RiftCycleCodec.validate(state) or not state._valid_phase() or not state._valid_books() or not RiftCommerceFlow.validate(state,schema) or not RiftEventCodec.validate(state,schema):
		return null
	state._normalize_lists()
	return state

## 只恢复列表表示，不重新生成或替换已通过校验的随机结果。
func _normalize_lists() -> void:
	var route: Array[String] = [] # 已保存的路线 ID。
	route.assign(data.route)
	data.route = route if data.phase in [ROUTE, ROOM] else []
	var levels: Array[String] = [] # 已保存的等级候选 ID。
	levels.assign(data.level_offers)
	data.level_offers = levels if data.phase == LEVEL else []
	var books: Array = [] # 按原顺序规范化书目身份及品质。
	for book: Dictionary in data.books:
		books.append({"id": str(book.id), "quality": int(book.quality)})
	data.books = books

## 仅房间边界持久化，不保存物理位置、灰烬使用历史或攻击时钟。
func to_dict() -> Dictionary:
	var result: Dictionary = data.duplicate(true) # 独立提交快照。
	result["build"] = build.to_dict()
	return result

## 用既定随机流冻结当前路线。
func refresh_route() -> void:
	data.route = RiftOfferGenerator.routes(rules, int(data.seed), int(data.floor), int(data.room), str(data.get("theme", "")))

## 当前已选择的房间配置；未选择返回空。
func room_definition() -> Dictionary:
	if rules.cycle == null:
		return rules.rooms.get(data.selected, {}).duplicate(true)
	if data.phase == BOSS:
		return rules.cycle.boss_room(data.theme, data.boss_id)
	if data.selected.is_empty():
		return {}
	return rules.cycle.room_for(data.theme, data.selected, rules.rooms)

## 当前是否正在挑选初始基座或弹药。
func is_starter_draft() -> bool:
	return data.phase in [START_BASE, START_PROJECTILE]

## 当前是否达到下一次等级奖励阈值。
func has_level() -> bool:
	var threshold: int=rules.level_threshold(int(data.level)+1) # 下一次累计阈值。
	return threshold>0 and int(data.xp)>=threshold

## 清理本房间并进入等级选择或下个节点。
func after_room() -> void:
	RiftEventJourney.capture_branch(self)
	RiftCommerceFlow.clear(self)
	RiftEventFlow.clear(self)
	data.selected = ""
	data.used_actions = []
	data.route = []
	if has_level():
		data.phase = LEVEL
		data.level_offers = RiftOfferGenerator.levels(rules,int(data.seed),int(data.level)+1,int(data.bonus_sun))
	else:
		advance_room()

## 等级奖励全部处理后才推进房间；层末与额外 Boss 交给循环流转。
func advance_room() -> void:
	data.level_offers = []
	if RiftEventJourney.offer_branch(self):
		return
	if int(data.room) == RiftRunRules.ROOMS_PER_FLOOR + 1 and rules.cycle != null:
		RiftCycleFlow.after_boss(self)
		return
	if int(data.room) == RiftRunRules.ROOMS_PER_FLOOR:
		RiftCycleFlow.end_floor(self)
		return
	data.room = int(data.room) + 1
	data.phase = ROUTE
	refresh_route()

## [param book] 独立词条书记录；通过现有目录确认其身份及品质。
func valid_book(book: Variant) -> bool:
	return rules.build_catalog.affix_catalog.valid_book(book) # 复用品质策略、目标及机制校验。

## 所有书目先验证再加载。
func _valid_books() -> bool:
	for book: Variant in data.books: # 不接受非法书目或外部效果字段。
		if not valid_book(book):
			return false
	return true

## 状态与冻结选项一致；内容版本变化不得悄悄重新抽取。
func _valid_phase() -> bool:
	if not is_starter_draft() and data.has("starter_offers"):
		return false
	if data.phase in [ROUTE, ROOM]:
		var expected: Array[String] = RiftOfferGenerator.routes(rules, int(data.seed), int(data.floor), int(data.room), str(data.get("theme", ""))) # 稳定路线。
		var branch_route: Array[String]=RiftEventJourney.route(self)
		if not branch_route.is_empty():
			expected=branch_route
		if data.route != expected or not data.level_offers.is_empty():
			return false
		if data.phase == ROUTE:
			return data.selected.is_empty() and data.used_actions.is_empty() and int(data.lives) > 0
		if not data.selected in data.route or int(data.lives) <= 0:
			return false
		var used: Dictionary = {} # 单房间动作只能成功消费一次。
		for id: Variant in data.used_actions: # 核对房间提供的动作。
			if not id is String or used.has(id) or not id in room_definition().get("actions", []):
				return false
			used[id] = true
		return true
	if not data.route.is_empty() or not data.selected.is_empty() or not data.used_actions.is_empty():
		return false
	if data.phase == LEVEL:
		return int(data.lives) > 0 and has_level() and data.level_offers == RiftOfferGenerator.levels(rules,int(data.seed),int(data.level)+1,int(data.bonus_sun))
	if not data.level_offers.is_empty():
		return false
	if is_starter_draft():
		return _valid_starter_draft()
	if data.phase in [FLOOR, BOSS, THEME]:
		return int(data.lives) > 0 and (rules.cycle != null or (data.phase == FLOOR and int(data.room) == RiftRunRules.ROOMS_PER_FLOOR))
	return (rules.settlement!=null and data.result=="retired" and int(data.lives)>0) or (data.result == "no_lives" and int(data.lives) == 0) or (rules.cycle != null and data.result == "boss_defeat" and int(data.room) == RiftRunRules.ROOMS_PER_FLOOR + 1 and int(data.lives) > 0)

## 校验尚未走到路线的构筑及本轮冻结候选。读档恢复实例格式并保留原候选顺序。
func _valid_starter_draft() -> bool:
	if rules.start_profile == null or data.floor != 1 or data.room != 1:
		return false
	if data.level != 0 or data.xp != 0 or data.cleared != 0 or data.wins != 0 or data.losses != 0 or data.lives != RiftRunRules.INITIAL_LIVES or not data.books.is_empty():
		return false
	var choosing_base: bool = data.phase == START_BASE # 第二轮已持有唯一一张基座。
	var bases: Array[String] = build.base_ids() # 已领取的基座 UID。
	var expected_bases: int = 0 if choosing_base else 1 # 选完基座才允许持有一张。
	if bases.size() != expected_bases or not build.projectile_ids().is_empty():
		return false
	if not choosing_base and build.sockets(bases[0]).is_empty():
		return false # 单一初始基座必须能装弹。
	var base_cost: int = 0 if choosing_base else build.inventory.capacity(bases[0]) # 第二轮需要计入已选基座。
	var raw: Variant = data.get("starter_offers") # 原顺序保存的实例记录。
	if not raw is Array or raw.size() != RiftStartProfile.OFFER_COUNT:
		return false
	var kind: String = "base" if choosing_base else "projectile" # 本轮唯一允许的卡种。
	var table: Dictionary = build.catalog.bases if choosing_base else build.catalog.projectiles # 容量来自权威目录。
	var ids: Dictionary = {} # 本轮已校验的品种，用于拒绝重复候选。
	var offers: Array[Dictionary] = [] # 按原顺序规范化卡牌整数及数组。
	var rare_count: int = 0 # 每轮最多保留一张稀有。
	for candidate: Variant in raw: # 逐张校验完整冻结实例。
		if not candidate is Dictionary or candidate.get("kind") != kind:
			return false
		var checked: Dictionary = RiftCardRecord.resolve(build.catalog, "B1" if choosing_base else "P1", candidate, false) # 仅用合法 UID 形状检查记录，不分配 UID。
		if checked.is_empty():
			return false
		var record: Dictionary = checked.card # 评分与实例属性已经交叉校验。
		var tier: int = RiftRarity.tier(int(record.score)) # 开局只允许普通及稀有。
		if ids.has(record.definition) or tier > 1 or int(record.stars) != 0 or not record.affixes.is_empty():
			return false
		if (choosing_base and int(record.slot_count) == 0) or int(table[record.definition].capacity) + base_cost > build.capacity_limit:
			return false
		rare_count += int(tier == 1)
		ids[record.definition] = true
		offers.append(record)
	if rare_count > 1:
		return false
	data["starter_offers"] = offers
	return true

## [param source] 实际战斗或奖励来源；等级奖励按即将领取的等级求值。
func progression_profile(source: String) -> RiftProgressionProfile:
	var level: int = int(data.level) + (1 if source == "level" else 0) # 升级奖励采用目标等级。
	return rules.progression.profile_for(int(data.floor),int(data.room),level,source)
