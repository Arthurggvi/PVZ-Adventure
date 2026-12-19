## 构筑 JSON 解码；依赖卡实例账本与原装配规则，不自行计算第二份容量。
extends RefCounted
class_name RiftBuildCodec

## [param catalog] 当前配置；[param raw] 构筑快照。仅完整有效时返回候选。
static func decode(catalog: RiftBuildCatalog,raw: Variant,revision: int=3) -> RiftBuildState:
	if not raw is Dictionary or not PlantCardInstance.is_positive_integer(raw.get("capacity")) or not raw.get("sockets") is Dictionary or not raw.get("formation") is Dictionary:
		return null
	var inventory: RiftCardInventory = RiftCardInventory.decode(catalog,raw.get("inventory"),revision) # 独立已验证卡账本。
	if inventory == null:
		return null
	var build := RiftBuildState.new(catalog, false) # 不重新发放初始卡。
	build.inventory = inventory
	build.capacity_limit = int(raw.capacity)
	if raw.sockets.size() != inventory.ids("base").size():
		return null
	var owned: Dictionary[String, bool] = {} # 弹药归属全局唯一。
	for uid: String in inventory.ids("base"): # 每个基座必须恰好有已存实例槽数。
		var slots: Variant = raw.sockets.get(uid) # JSON 原数组。
		if not slots is Array or slots.size() != int(inventory.definition(uid).slots):
			return null
		build.initialize_slots(uid)
		for index: int in slots.size(): # 逐个使用正式装配事务。
			var projectile: Variant = slots[index] # 已保存弹药身份或空槽。
			if not projectile is String:
				return null
			if not projectile.is_empty():
				if owned.has(projectile) or not build.try_equip(uid, index, projectile):
					return null
				owned[projectile] = true
	for uid: Variant in raw.formation: # 仅用于尚未开始的备战快照；禁止重复占格。
		var cell: Variant = raw.formation[uid] # JSON 稳定地块 ID。
		if not uid is String or not cell is String or cell.is_empty() or not build.try_deploy(uid, StringName(cell)):
			return null
	return build
