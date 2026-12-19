## v1/v2 的物理弹槽退役迁移；不改弹药身份，不在正常解码中隐式截断。
extends RefCounted

## 返回 -1 表示非法旧数据，0 表示无需修改，1 表示已退役尾槽。
static func apply(catalog: RiftBuildCatalog, build: Dictionary) -> int:
	var cards: Dictionary = build.inventory.cards
	var sockets: Variant = build.get("sockets")
	if not sockets is Dictionary:
		return -1
	var changed: int = 0
	var owned: Dictionary = {}
	# 先审查全部原槽的弹药归属，避免通过退役槽掩盖损坏或重复占用。
	for uid: Variant in sockets:
		var slots: Variant = sockets[uid]
		if not uid is String or not cards.get(uid) is Dictionary or cards[uid].get("kind") != "base" or not slots is Array:
			return -1
		for ammo: Variant in slots:
			if not ammo is String:
				return -1
			if ammo.is_empty():
				continue
			if owned.has(ammo) or not cards.get(ammo) is Dictionary or cards[ammo].get("kind") != "projectile":
				return -1
			owned[ammo] = true
	for uid: Variant in cards:
		var card: Variant = cards[uid]
		if not card is Dictionary:
			return -1
		if card.get("kind") != "base" or not PlantCardInstance.is_nonnegative_integer(card.get("slot_count")):
			continue
		var count: int = int(card.slot_count)
		if count <= RiftBaseTraits.MAX_SLOTS:
			continue
		if count not in [5, 6] or not sockets.get(uid) is Array or sockets[uid].size() != count:
			return -1
		if not _shrink(catalog, card, count):
			return -1
		# 尾槽已装备弹药仍在原卡账本；仅解除装备。
		sockets[uid] = sockets[uid].slice(0, RiftBaseTraits.MAX_SLOTS)
		changed = 1
	return changed

## 仅转换曾合法的五、六槽射击基座。其余字段交现行完整解码验证。
static func _shrink(catalog: RiftBuildCatalog, card: Dictionary, count: int) -> bool:
	var id: Variant = card.get("definition")
	if not id is String or not catalog.bases.has(id) or not RiftBaseTraits.shoots(catalog.bases[id]) or not RiftRarity.valid_affix_limit(card.get("affix_limit")):
		return false
	var score: int = RiftRarity.score(int(catalog.bases[id].intrinsic_score), RiftBaseTraits.MAX_SLOTS, int(card.affix_limit))
	# v1/v2 的五、六槽分别比四槽多 2、4 分。
	var prior: int = score + 2 * (count - RiftBaseTraits.MAX_SLOTS)
	if score < 0 or prior > RiftRarity.MAX_SCORE or not PlantCardInstance.is_nonnegative_integer(card.get("score")) or int(card.score) != prior:
		return false
	var mods: Variant = RiftEventCardMods.normalize(catalog, card, card.get("event_mods", {}))
	if mods == null:
		return false
	if mods.has("repeat_slot") and int(mods.repeat_slot.slot) >= RiftBaseTraits.MAX_SLOTS:
		mods.erase("repeat_slot")
	if mods.has("socket_affixes"):
		for index: String in mods.socket_affixes.keys():
			if int(index) >= RiftBaseTraits.MAX_SLOTS:
				mods.socket_affixes.erase(index)
		if mods.socket_affixes.is_empty():
			mods.erase("socket_affixes")
	if mods.is_empty():
		card.erase("event_mods")
	else:
		card.event_mods = mods
	card.slot_count = RiftBaseTraits.MAX_SLOTS
	card.score = score
	return true
