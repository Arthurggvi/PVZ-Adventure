## 承托家具的搬动事务，预览及持久提交共享同一份子物件变换。
extends RefCounted

## 用 [param origin]、[param target] 更新 [param records] 中直接承托的摆件。
static func relocate(records: Array, origin: Dictionary, target: Dictionary) -> void:
	var turns := int(target.turns) - int(origin.turns) # 相对于原姿态的直角旋转。
	var old_grid := HomeStarterLayout.placement_grid(not String(origin.support).is_empty()) # 原承托/地面精度。
	var new_grid := HomeStarterLayout.placement_grid(not String(target.support).is_empty()) # 目标精度。
	var old_point := Vector2(origin.grid_x, origin.grid_z) * old_grid # 旧逻辑坐标。
	var new_point := Vector2(target.grid_x, target.grid_z) * new_grid # 新逻辑坐标。
	var old_root := HomeDecorLayout.Mount.local_point(StringName(origin.room), old_point, StringName(origin.asset), origin.turns)
	var new_root := HomeDecorLayout.Mount.local_point(StringName(target.room), new_point, StringName(target.asset), target.turns)
	for item: Dictionary in records:
		if item.support != origin.id:
			continue
		var grid := HomeStarterLayout.SURFACE_GRID # 子物件始终使用承托物精度。
		var offset := Vector2(item.grid_x, item.grid_z) * grid - Vector2(old_root.x, old_root.z) # 相对真实承托根。
		var rotated := HomeDecorLayout.rotate_offset(offset, turns) + Vector2(new_root.x, new_root.z)
		var cell := (rotated / grid).round() # 跨墙或跨房仍对齐持久网格。
		item.grid_x = int(cell.x)
		item.grid_z = int(cell.y)
		item.turns = posmod(int(item.turns) + turns, 4)
		item.room = target.room

## 计算 [param snapshot] 中搬动 [param target] 的新承托组，不修改正式记录。
static func project(snapshot: Dictionary, target: Dictionary) -> Dictionary:
	var origin: Dictionary = {} # 旧承托者的持久记录。
	var members: Array = [] # 只收集直接子物件。
	for record: Dictionary in snapshot.furniture:
		if record.id == target.id:
			origin = record
		elif record.support == target.id:
			members.append(record.duplicate(true))
	if members.is_empty() or origin.is_empty():
		return {}
	relocate(members, origin, target)
	members.append(target)
	return HomeDecorLayout.pieces(members, false, snapshot.get("plots", {}))

## [param snapshot] 中搬动 [param target] 所带的子物件是否均合法。
## [param projected] 为预览已解析的承托组；未传入时使用同一个投影函数。
static func issue(snapshot: Dictionary, target: Dictionary, occupied: Dictionary, projected: Dictionary = {}) -> StringName:
	var group := project(snapshot, target) if projected.is_empty() else projected # 只检查受影响的承托组。
	if group.is_empty():
		return &""
	var room := StringName(target.room) # 所有组成员转到同一房间。
	var neighbors: Dictionary = occupied.get(room, {}).duplicate() # 不污染原占位缓存。
	for id: String in group:
		neighbors[id] = group[id]
	var view := {room: neighbors} # 只有目标房间发生碰撞。
	var opened := HomeDecorLayout.active_rooms(snapshot) # 与最终存档校验一致。
	for id: String in group:
		var piece: Dictionary = group[id] # 校验每个子物件，而不是只校验底座。
		if id == target.id:
			continue
		var problem := HomeDecorLayout.issue(room, piece.point, piece.asset, piece.turns, view,
				id, piece.support, piece.surface, opened)
		if not problem.is_empty():
			return problem
	return &""
