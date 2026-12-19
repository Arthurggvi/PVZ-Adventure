## 家园历史布局的空间证明。V10 按冲突双方、承托关系及实际建筑状态保存证明。
## 不向普通事务发放新的兼容权限；只有旧协议迁移与仓库自己的撤销历史可恢复旧证明。
extends RefCounted

## [param snapshot] 已完成身份、库存、种植等规范化；[param source_version] 是输入协议。
static func normalize(snapshot: Dictionary, source_version: int) -> bool:
	var records: Array = snapshot.furniture
	var opened := HomeDecorLayout.active_rooms(snapshot)
	var plots: Dictionary = snapshot.get("plots", {})
	var previous: Variant = snapshot.get("legacy_placement", {})
	if not previous is Dictionary:
		return false
	if source_version < 10:
		# 先按原发布规则验证旧档；V8 和 V9 的宽相位及台面数据不混用。
		if not HomeDecorLayout.valid_records(records, opened, previous if source_version == 9 else {},
				source_version < 9, {}, 9):
			return false
	var proofs := collect(records, opened, plots)
	if source_version >= 10:
		for id: String in proofs:
			var entry: Variant = previous.get(id, {})
			if not entry is Dictionary or not entry.get("proofs") is Array:
				return false
			for proof: Array in proofs[id].proofs:
				if proof not in entry.proofs:
					return false # 相同错误名称不足以证明是相同历史冲突。
	snapshot["legacy_placement"] = proofs # 自动释放已经消除的冲突，不向外转移。
	return true

## 构造 [param records] 的完整证据；每条绑定自身、承托者、冲突对象与所涉植物。
static func collect(records: Array, opened: Array, plots: Dictionary) -> Dictionary:
	var evidence := HomeDecorLayout.inspect_records(records, opened, false, plots)
	var index := {} # 只用于稳定空间身份和承托者签名。
	for record: Dictionary in records:
		index[record.id] = record
	var result := {}
	for id: String in evidence:
		var record: Dictionary = index[id]
		var entries: Array = []
		for witness: Array in evidence[id]:
			var reason: String = witness[0]
			var peer: String = witness[1]
			var token := [reason, _identity(record, index), peer, _identity(index.get(peer, {}), index)]
			if reason == "crop_space":
				var contact := int(witness[2]) # 精确绑定实际发生冲突的冠层，而非整个双盆状态。
				token.append(contact)
				token.append(str(plots.get(id, {}).get("plant", 0)) if contact in [1, 4] else "")
				token.append(str(plots.get(peer, {}).get("plant", 0)) if contact in [2, 4] else "")
			if reason in ["passage", "opening"]:
				token.append(_structure_context(record, reason, opened, records))
			entries.append(token)
		entries.sort_custom(func(a: Array, b: Array) -> bool: return JSON.stringify(a) < JSON.stringify(b))
		result[id] = {"proofs": entries}
	return result

## [param record] 的真实承托变换是空间身份的一部分；移动承托者不能保留子件旧许可。
static func _identity(record: Dictionary, index: Dictionary) -> Array:
	if record.is_empty():
		return []
	var host: Dictionary = index.get(record.support, {})
	return [String(record.id), HomeDecorLayout.signature(record),
			HomeDecorLayout.signature(host) if not host.is_empty() else []]

## 绑定实际相交的门洞或梯体，而非整个房间的任意新增扩建。
static func _structure_context(record: Dictionary, reason: String, opened: Array, records: Array) -> Array:
	if record.room != "living_room":
		return [] # 扩建模块本身的固定入口与已保存房间身份绑定。
	var point := Vector2(record.grid_x, record.grid_z) * HomeStarterLayout.placement_grid(not String(record.support).is_empty())
	var asset := StringName(record.asset)
	var data: Dictionary = HomeDecorCatalog.ASSETS[asset]
	var result: Array = []
	if reason == "passage":
		var area := HomeStarterLayout.placed_rect(point, data.size, record.turns)
		if HomeStarterLayout.FRONT_ENTRY.intersects(area):
			result.append("front")
		for portal: StringName in HomeStarterLayout.CONNECTORS:
			if String(portal) in opened and HomeStarterLayout.CONNECTORS[portal].intersects(area):
				result.append(String(portal))
		if "attic" in opened:
			var spiral := records.any(func(item: Dictionary) -> bool: return item.asset == "spiral_staircase")
			if (HomeStarterLayout.SPIRAL_STAIR if spiral else HomeStarterLayout.STRAIGHT_STAIR).intersects(area):
				result.append("spiral" if spiral else "straight")
	else:
		var origin := HomeDecorLayout.Mount.local_point(&"living_room", point, asset, record.turns)
		var tangent := origin.x if int(record.turns) % 2 == 0 else origin.z
		var panel := Rect2(tangent - float(data.size.x) * .5, origin.y, data.size.x, data.height)
		var openings: Array = HomeDecorLayout.Mount.OPENINGS[&"living_room"].get(record.turns, [])
		for i: int in openings.size():
			var portal: String = HomeDecorLayout.Mount.PORTALS.get(record.turns, {}).get(i, "")
			if (portal.is_empty() or portal in opened) and panel.intersects(openings[i]):
				result.append("fixed_%d" % i if portal.is_empty() else portal)
	result.sort()
	return result
