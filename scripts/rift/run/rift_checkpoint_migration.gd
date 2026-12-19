## 明确的旧存档迁移：v1 退役词条，v1/v2 退役五、六弹槽。
## 不猜测未知字段、不重抽付费候选、不修复任意非法成绩。原快照由生命周期事务封存。
extends RefCounted
class_name RiftCheckpointMigration

## 旧目录的目标与品质上限来自 b34d102e 的上一版资源。
const RetiredSockets = preload("res://scripts/rift/run/rift_retired_socket_migration.gd")
const RETIRED: Dictionary = {
	"backwater": ["base", 0, 1], "legacy": ["base", 3, 0], "death_clock": ["base", 0, 0],
	"heat": ["projectile", 0, 0], "specimen": ["projectile", 0, 0], "vengeance": ["base", 0, 1],
	"classic_vengeance_attacks": ["base", 0, 1]
}

## [param raw] v1/v2 的原始 Run。返回经现行完整解码的候选，不能验证则返回 null。
static func migrate(rules: RiftRunRules, raw: Variant, version: int) -> RiftRunState:
	if version not in [1,2,3] or not raw is Dictionary:
		return null
	if version==3:
		return preload("res://scripts/rift/run/rift_magazine_migration.gd").apply(rules,raw)
	var candidate: Dictionary = raw.duplicate(true)
	var build: Variant = candidate.get("build")
	if not build is Dictionary or not build.get("inventory") is Dictionary or not build.inventory.get("cards") is Dictionary or not candidate.get("books") is Array:
		return null
	var retired_slots: int = RetiredSockets.apply(rules.build_catalog, build)
	if retired_slots < 0:
		return null
	var changed: bool = retired_slots > 0
	# v2 已完成退役词条迁移；非正式内容也不猜测旧词条。
	if version == 2 or rules.development_only or rules.content_id != RiftRunStorage.PROMOTED_ID:
		return RiftCheckpointRead.decode(rules, {"schema_version": version, "active_run": candidate}) if changed else null
	for uid: Variant in build.inventory.cards:
		var card: Variant = build.inventory.cards[uid]
		if not card is Dictionary or not card.get("affixes") is Array or not RiftRarity.valid_affix_limit(card.get("affix_limit")) or card.affixes.size() > int(card.affix_limit):
			return null
		var retained: Array = []
		var seen: Dictionary = {}
		for record: Variant in card.affixes:
			if not record is Dictionary or not record.get("id") is String or seen.has(record.id):
				return null
			seen[record.id] = true
			if RETIRED.has(record.id):
				if not _legacy_record(record, card):
					return null
				changed = true
			elif _restricted(record, card):
				if not _quality(record, 0):
					return null
				changed = true
			else:
				retained.append(record)
		# 退役词条不会返还金币、阳光或新卡；保留其他原始实例属性。
		card.affixes = retained
	var books: Array = []
	for book: Variant in candidate.books:
		if book is Dictionary and RETIRED.has(book.get("id")):
			if not _quality(book, int(RETIRED[book.id][1])):
				return null
			changed = true
		else:
			books.append(book)
	candidate.books = books
	if not changed:
		return null
	# 不重抽路线、货架、事件、付费洗炼结果或回执。任何残余不一致都进入明确的恢复状态。
	return RiftCheckpointRead.decode(rules, {"schema_version": version, "active_run": candidate})

static func _quality(record: Dictionary, maximum: int) -> bool:
	return record.size() == 2 and PlantCardInstance.is_nonnegative_integer(record.get("quality")) and int(record.quality) <= maximum

static func _legacy_record(record: Dictionary, card: Dictionary) -> bool:
	var prior: Array = RETIRED[record.id]
	var slots: Variant = card.get("slot_count", 0)
	return card.get("kind") == prior[0] and PlantCardInstance.is_nonnegative_integer(slots) and int(slots) >= int(prior[2]) and _quality(record, int(prior[1]))

## 两个在同次升级中提高最低槽数的既有词条，只迁移曾合法的旧实例。
static func _restricted(record: Dictionary, card: Dictionary) -> bool:
	if card.get("kind") != "base" or not PlantCardInstance.is_nonnegative_integer(card.get("slot_count")):
		return false
	var slots: int = int(card.slot_count)
	return (record.id == "blank" and slots == 1) or (record.id == "classic_summon_master" and slots == 0)
