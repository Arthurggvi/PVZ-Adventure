## 可独立序列化的冒险数据核心；不加载玩家、不写文件、不保存 UI 或场景对象。
extends RefCounted
class_name AdventureState

## 发现或首阅记录改变时通知观察者。界面延后读取，以事务完成后的状态为准。
signal almanac_unread_changed

const Promotions = preload("res://scripts/adventure/research/research_promotion_catalog.gd")
const SnapshotProtocol = preload("res://scripts/adventure/data/adventure_snapshot_protocol.gd")
## 图书馆独立货架协议；字段缺失的旧档使用未开馆状态。
const LibraryStock = preload("res://scripts/adventure/library/library_stock.gd")
## 商店购买记录独立编码，旧档缺失时默认六槽。
const ShopState = preload("res://scripts/adventure/shop/shop_state.gd")

## 强化记录的持久化结果编号，失败保星时仍与普通失败分开显示。
enum EnhancementOutcome { SUCCESS = 0, FAILURE = 1, PROTECTED = 2 }

## 维护每个档案自己的血缘、收据与辅助来源。
const Integrity = preload("res://scripts/adventure/data/adventure_integrity.gd")

## 新建与旧档迁移后均使用第二版；读档显式识别旧版本。
var schema_version: int = 2
## 只含本地持久证据，不拥有场景对象、文件句柄或单例。
var integrity: Integrity
## 按独立 UID 索引的植物卡实例。
var cards: Dictionary[String, PlantCardInstance] = {}
## 运行态卡片目录修订号，不写入存档；投影不能把星级/转职快照跨正式变更复用。
var card_revision: int = 0
## 按静态道具 ID 索引的正整数数量，数量为零的条目不保留。
var items: Dictionary[String, int] = {}
## 最近一次整理保存的道具 ID 顺序。已消耗的条目可跳过，未登记的道具在背包末尾显示。
var item_order_ids: Array[String] = []
## 有序出战 UID 列表，必须存在于 cards 且不重复。
var selected_card_uids: Array[String] = []
## 背包植物永久展示顺序；与上次出战 UID 分离，必须覆盖 cards 的每张实例。
var card_order_uids: Array[String] = []
## 下一个未分配编号，删除卡片不回退，序列化后继续递增。
var next_card_id: int = 1
## 未来地区进度的 JSON 字典，不解释其业务含义。
var regions: Dictionary = {}
## 奖励 ID 对应的布尔领取标记，第一阶段不执行发奖业务。
var claimed_rewards: Dictionary[String, bool] = {}
## 玩家累计经验，升级曲线由成长系统提供。
var experience: int = 0
## 玩家当前等级，与具体任务进度分离。
var player_level: int = 1
## 角色装备库存及装配引用，不与普通道具数量混用。
var equipment: PlayerEquipmentState = PlayerEquipmentState.new()
## 角色技能按内容 ID 记等级，旧档省略时所有角色使用初始配置。
var character_skills: CharacterSkillProgress = CharacterSkillProgress.new()
## 管理员老爷累计未兑换胜场；0至5，跨会话和换装保存。
var don_victory_progress: int = 0
## 任务进度和日常周期随同一档案保存。
var quests: AdventureQuestState = AdventureQuestState.new()
## 修改器为当前档案开放设施；默认按正常任务和教学条件解锁。
var facilities_unlocked_by_cheat: bool = false
## 当前档案的冒险关卡解锁覆盖，独立于地区通关记录。
var all_stages_unlocked_by_cheat: bool = false
## 已完成的教学步骤；只保存业务节点，不保存窗口、动画或临时选择。
var tutorial_steps: Dictionary[String, bool] = {}
## 永久发现的物种键（plant:编号 / zombie:编号）；不保存阶级或界面状态。
var almanac_discoveries: Dictionary[String, bool] = {}
## 每日书籍与售出状态，不持久化窗口选择。
var library: LibraryStock = LibraryStock.new()
## 每日限购、永久槽位与购买版本属于当前玩家档案。
var shop: ShopState = ShopState.new()
## 按结算先后保留本档所有强化记录；单条记录只含不可变的基础值。
var enhancement_history: Array[Dictionary] = []

## [param root] 和 [param origin] 用于恢复既有根；新建档案使用密码学随机源生成一次。
func _init(root: String = "", origin: String = "new") -> void:
	integrity = Integrity.new(SaveProfileIdentity.create_uid() if root.is_empty() else root, origin)

## 完全缺少冒险域的旧档使用 [param profile_uid] 对应的确定性迁移根。
static func new_for_legacy(profile_uid: String) -> AdventureState:
	if not SaveProfileIdentity.is_valid(profile_uid):
		return null
	return AdventureState.new(Integrity.legacy_root(profile_uid), "legacy")

## 以本机墙钟记录 [param plant_type] 的 [param before_stars] 到 [param after_stars] 及 [param outcome]。
## 由强化事务在存档前追加，保存失败时事务会移除本次记录。
func record_enhancement(plant_type: int, before_stars: int, after_stars: int,
		outcome: EnhancementOutcome) -> void:
	var entry: Dictionary = {"time": Time.get_datetime_string_from_system(false, true),
		"plant_type": plant_type, "before_stars": before_stars, "after_stars": after_stars,
		"outcome": outcome} # 时间精确到秒，保存操作当时设备显示的日期与时间。
	entry.make_read_only()
	enhancement_history.append(entry)

## 记录 [param kind] 类别的 [param type_id]；首次发现返回 true，重复或非法输入不改变状态。
func discover_character(kind: String, type_id: int) -> bool:
	if kind not in ["plant", "zombie"] or type_id <= 0:
		return false
	var key: String = "%s:%d" % [kind, type_id] # 稳定物种身份，独立于卡片 UID 和当前阶数。
	if almanac_discoveries.has(key):
		return false
	almanac_discoveries[key] = true
	almanac_unread_changed.emit()
	return true

## 返回经过协议校验的独立数据；装备使用读档及变更入口已验证的运行态。
func to_dict() -> Dictionary:
	var data: Dictionary = save_snapshot() # 普通序列化调用仍可同步确认存档快照有效。
	return data if validate_save_snapshot(data) else {}

## 复制独立的存档字段，完整的纯数据协议校验由持久化入口执行。
func save_snapshot() -> Dictionary:
	if integrity == null or shop == null or library == null or quests == null or equipment == null or character_skills == null:
		return {}
	# 这些容器允许变长的嵌套结构，在复制前拒绝场景对象和循环引用。
	if not is_json_value(regions) or not is_json_value(quests.records) or not is_json_value(library.offers):
		return {}
	var encoded_cards: Dictionary = {} # 保留每张卡的独立字段，不传递实例对象。
	for card_uid: String in cards: # 键与实例的 UID 由存档协议核对。
		var card: PlantCardInstance = cards[card_uid] # 一次取出可以安全复制的卡片实例。
		if card == null:
			return {}
		encoded_cards[card_uid] = card.save_snapshot()
	var data: Dictionary = {"schema_version": schema_version, "integrity": integrity.snapshot(), "cards": encoded_cards,
		"items": items.duplicate(true), "selected_card_uids": selected_card_uids.duplicate(),
		"card_order_uids": card_order_uids.duplicate(), "next_card_id": next_card_id, "regions": regions.duplicate(true),
		"claimed_rewards": claimed_rewards.duplicate(true)} # 所有嵌套容器独立于运行态。
	if not item_order_ids.is_empty():
		data["item_order_ids"] = item_order_ids.duplicate() # JSON 字典按键写出，道具顺序单独用数组保存。
	data["quests"] = quests.to_dict()
	if facilities_unlocked_by_cheat:
		data["facilities_unlocked_by_cheat"] = true
	if all_stages_unlocked_by_cheat:
		data["all_stages_unlocked_by_cheat"] = true
	data["experience"] = experience
	data["player_level"] = player_level
	data["equipment"] = equipment.to_dict()
	var skill_ranks: Dictionary = character_skills.to_dict() # 无购买记录时保持旧档格式。
	if not skill_ranks.is_empty():
		data["character_skills"] = skill_ranks
	if don_victory_progress > 0:
		data["don_victory_progress"] = don_victory_progress
	data["tutorial_steps"] = tutorial_steps.duplicate()
	data["almanac_discoveries"] = almanac_discoveries.duplicate()
	data["library"] = library.to_dict()
	data["shop"] = shop.to_dict()
	if not enhancement_history.is_empty():
		data["enhancement_history"] = enhancement_history.duplicate() # 冻结的记录可以与后台快照安全共享。
	return data

## 保存时只校验纯值协议，不创建任何玩家状态或卡片实例。
static func validate_save_snapshot(data: Dictionary) -> bool:
	return not SnapshotProtocol.check(data).is_empty()

## 将 [param data] 中的旧卡映射为现有物种，保留 UID、星级和选卡顺序。仅在命中时复制受影响的字典。
static func _migrate_retired_cards(data: Variant) -> Variant:
	if not data is Dictionary or not data.get("cards") is Dictionary:
		return data
	var migrated: Dictionary = {} # 仅当遇到第一张已下架卡片时才复制外层快照。
	for uid: Variant in data.cards: # 非法记录仍由完整存档协议拒绝。
		var card: Variant = data.cards[uid] # 只迁移规范整数，避免把小数截断为有效物种。
		if not card is Dictionary or not PlantCardInstance.is_positive_integer(card.get("plant_type")):
			continue
		var species := int(card.plant_type) # JSON 整数可能以浮点数读入。
		if not PlantCardInstance.RETIRED_SPECIES.has(species):
			continue
		if migrated.is_empty():
			migrated = data.duplicate()
			migrated.cards = data.cards.duplicate()
		migrated.cards[uid] = card.duplicate()
		migrated.cards[uid].plant_type = PlantCardInstance.RETIRED_SPECIES[species]
	return data if migrated.is_empty() else migrated

## 由 [param data] 恢复独立运行态，v1 用 [param profile_uid] 建立迁移基线，v2 保留原根。
## 独立数据调用没有全局身份时按规范快照派生临时身份；正式读档始终显式传入原始档案身份。
static func from_dict(data: Variant, profile_uid: String = "") -> AdventureState:
	data = _migrate_retired_cards(data)
	var checked: Dictionary = SnapshotProtocol.check(data)
	if checked.is_empty():
		return null
	var state: AdventureState # 只选定一次初始化路径，恢复与迁移都不生成随机根。
	if int(data.schema_version) == 1:
		if profile_uid.is_empty():
			if not is_json_value(data):
				return null
			profile_uid = JSON.stringify(data, "", true, true).sha256_text()
		state = new_for_legacy(profile_uid)
		if state == null:
			return null
		if data.get("facilities_unlocked_by_cheat", false):
			state.integrity.mark_assisted("legacy.facilities")
		if data.get("all_stages_unlocked_by_cheat", false):
			state.integrity.mark_assisted("legacy.stages")
	else:
		state = AdventureState.new(data.integrity.rng_root, data.integrity.lineage_origin)
		state.integrity.restore(data.integrity)
		for receipt: Dictionary in state.integrity.enhancement_receipts: # 完整档案读回时校验每条收据的归属。
			if not profile_uid.is_empty() and receipt.profile_uid != profile_uid:
				return null
	# 装备需要目录资源，仅在正式读档恢复时执行，与原保存验证范围一致。
	if data.has("equipment"):
		state.equipment = PlayerEquipmentState.from_dict(data.equipment, int(data.schema_version) == 1)
		if state.equipment == null:
			return null
	state.character_skills = CharacterSkillProgress._restore_validated(data.get("character_skills", {}))
	state.shop = ShopState._restore_validated(data.get("shop", {}))
	state.library = LibraryStock._restore_validated(data.get("library", {}))
	if data.has("quests"):
		state.quests = AdventureQuestState._restore_validated(data.quests)
	state.don_victory_progress = int(data.get("don_victory_progress", 0))
	for entry: Dictionary in data.get("enhancement_history", []):
		var restored: Dictionary = entry.duplicate()
		restored.make_read_only()
		state.enhancement_history.append(restored)
	state.almanac_discoveries.assign(data.get("almanac_discoveries", {}))
	state.tutorial_steps.assign(data.get("tutorial_steps", {}))
	state.experience = int(data.get("experience", 0))
	state.player_level = int(PlayerProgression.progress(state.experience).level)
	state.facilities_unlocked_by_cheat = data.get("facilities_unlocked_by_cheat", false)
	state.all_stages_unlocked_by_cheat = data.get("all_stages_unlocked_by_cheat", false)
	state.next_card_id = int(data.next_card_id)
	for uid: String in data.cards:
		var card: PlantCardInstance = PlantCardInstance._restore_validated(data.cards[uid])
		card.promotion_2 = Promotions.canonical_book_id(card.promotion_2)
		state.cards[uid] = card
		state.discover_character("plant", card.plant_type)
	if data.has("card_order_uids"):
		state.card_order_uids.assign(data.card_order_uids)
	else:
		state.card_order_uids.assign(state.cards.keys())
		state.card_order_uids.sort_custom(_uid_before)
	state.items.assign(checked.items)
	state.item_order_ids.assign(checked.item_order)
	state.selected_card_uids.assign(data.selected_card_uids)
	state.regions = data.regions.duplicate(true)
	state.claimed_rewards.assign(data.claimed_rewards)
	# 只迁移已有奇境进度的档案；库存保持原数量。
	var topology: Script = preload("res://scripts/adventure/wonderland_topology.gd")
	if state.regions.has("wonderland"):
		topology.migrate(state.regions)
	return state

## 旧存档首次排序按 UID 数字递增。
static func _uid_before(a: String, b: String) -> bool:
	return PlantCardInstance.uid_number(a) < PlantCardInstance.uid_number(b)

## 保留公共纯 JSON 边界入口，避免其它业务另写验证器。
static func is_json_value(value: Variant, depth: int = 0) -> bool:
	return SnapshotProtocol.is_json_value(value, depth)
