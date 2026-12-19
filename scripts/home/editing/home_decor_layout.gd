## 家园装修空间。预览、提交、迁移和正式装配使用同一份纯数据。
extends RefCounted
class_name HomeDecorLayout

const Mount = preload("res://scripts/home/editing/home_decor_mount.gd")
const Surfaces = preload("res://scripts/home/editing/home_decor_surfaces.gd")
const Geometry = preload("res://scripts/home/editing/home_decor_geometry.gd")
const Shape = preload("res://scripts/home/editing/home_decor_shape.gd")
const Validation = preload("res://scripts/home/editing/home_decor_validation.gd")
const CLEARANCE := Geometry.TOLERANCE

## [param snapshot] 的已开放房间和当前工地；开工后即保留对应接口。
static func active_rooms(snapshot: Dictionary) -> Array:
	var result: Array = snapshot.get("unlocked", []).duplicate()
	var building: String = snapshot.get("construction", {}).get("room", "")
	if not building.is_empty() and building not in result:
		result.append(building)
	return result

## 将 [param records] 解析为实际装配姿态及实体。V8/V9 仅在迁移时使用冻结数据。
static func pieces(records: Array, legacy := false, plots: Dictionary = {}, revision := 10) -> Dictionary:
	var result := {} # 稳定摆件身份索引。
	for record: Dictionary in records:
		var asset := StringName(record.asset)
		var grid := HomeStarterLayout.placement_grid(not String(record.support).is_empty())
		var point := Vector2(record.grid_x, record.grid_z) * grid
		var room := StringName(record.room)
		var physical := Mount.local_point(room, point, asset, record.turns, legacy, revision)
		var center := Vector2(physical.x, physical.z)
		result[record.id] = {"asset": asset, "point": point, "center": center, "turns": record.turns, "room": room,
				"support": record.support, "surface": int(record.get("surface", 0)), "height": physical.y,
				"rect": _bounds(asset, center, record.turns), "surfaces": Surfaces.of_asset(asset, legacy, revision),
				"plot": plots.get(record.id, {}) if not legacy and revision >= 10 else {}}
	for piece: Dictionary in result.values():
		if not piece.support.is_empty() and result.has(piece.support):
			var top := Surfaces.resolve(result[piece.support], piece.surface, legacy, revision)
			if not top.is_empty():
				piece.height = top.height
		_resolve_geometry(piece, legacy, revision)
	return result

## [param piece] 的宽相位、真实安装矩阵、实体、未来作物占位与光学射线代理。
static func _resolve_geometry(piece: Dictionary, legacy: bool, revision: int) -> void:
	var transform := Shape.pose(piece.room, piece.point, piece.asset, piece.turns, piece.height, legacy, 8 if legacy else revision)
	piece["basis"] = transform.basis
	if legacy or revision < 10:
		piece["boxes"] = Geometry.boxes(piece.asset, piece.center, piece.turns, piece.height, false, legacy, revision)
		piece["ray_boxes"] = Geometry.boxes(piece.asset, piece.center, piece.turns, piece.height, true, legacy, revision) \
				if Geometry.transparent(piece.asset, legacy) else piece.boxes
		return
	var outline := Shape.outline(piece.asset, transform, piece.plot)
	piece["outline"] = outline
	piece.rect = Shape.rect(outline)
	piece["base_boxes"] = Shape.boxes(piece.asset, transform)
	var combined: Array[AABB] = []
	combined.assign(piece.base_boxes)
	var crop := AABB() # 植株预留空间不创建游玩刚体或虚假选取面。
	if not piece.plot.is_empty():
		crop = transform * Shape.Crop.bounds(piece.plot)
		combined.append(crop)
	piece["crop_box"] = crop
	piece["boxes"] = combined
	piece["ray_boxes"] = Shape.boxes(piece.asset, transform, {}, true) \
			if Geometry.transparent(piece.asset) else piece.base_boxes

## 按房间索引 [param furnishing]，供候选反复查询。
static func occupancy(furnishing: Dictionary) -> Dictionary:
	var result := {}
	for id: String in furnishing:
		var piece: Dictionary = furnishing[id]
		if not result.has(piece.room):
			result[piece.room] = {}
		result[piece.room][id] = piece
	return result

## 预览只需第一项拒绝原因；[param evidence] 则收集完整的空间冲突证据。
static func issue(room: StringName, point: Vector2, asset: StringName, turns: int, occupied: Dictionary,
		moving: String = "", support: String = "", surface := 0, opened: Array = [], legacy := false,
		revision := 10, evidence: Variant = null) -> StringName:
	return Validation.issue(room, point, asset, turns, occupied, moving, support, surface, opened, legacy, revision, evidence)

## 初始搜索与最终空间校验共享碰撞过滤。
static func collision_peer(id: String, other: Dictionary, moving: String, support: String, rug: bool, legacy := false) -> bool:
	return Validation.collision_peer(id, other, moving, support, rug, legacy)

## 候选标高与邻件的宽相位。
static func vertical_peer(bottom: float, height: float, other: Dictionary) -> bool:
	return Validation.vertical_peer(bottom, height, other)

## [param piece]、[param index] 对应的承托矩形。
static func top_rect(piece: Dictionary, index := 0) -> Rect2:
	return Surfaces.resolve(piece, index).get("rect", Rect2())

## 绕正 Y 旋转 [param turns] 个直角后的 XZ 向量。
static func rotate_offset(offset: Vector2, turns: int) -> Vector2:
	return offset.rotated(-float(turns) * PI * .5)

## [param records] 的每件物品完整冲突证据；不修改正式布置。
static func inspect_records(records: Array, opened: Array = [], legacy := false, plots: Dictionary = {},
		revision := 10, collect_all := true) -> Dictionary:
	var occupied := occupancy(pieces(records, legacy, plots, revision))
	var result := {}
	for room: Dictionary in occupied.values():
		for id: String in room:
			var piece: Dictionary = room[id]
			var evidence: Variant = [] if collect_all else null
			var problem := issue(piece.room, piece.point, piece.asset, piece.turns, occupied, id, piece.support,
					piece.surface, opened, legacy, revision, evidence)
			if not problem.is_empty():
				result[id] = evidence if collect_all else String(problem)
	return result

## 旧协议和调试调用保留首个拒绝原因；当前事务使用 inspect_records 完整证据。
static func violations(records: Array, opened: Array = [], legacy := false, plots: Dictionary = {}, revision := 10) -> Dictionary:
	return inspect_records(records, opened, legacy, plots, revision, false)

## [param record] 的持久空间身份，旧档签名格式保持不变。
static func signature(record: Dictionary) -> Array:
	return [String(record.asset), String(record.room), str(int(record.grid_x)), str(int(record.grid_z)),
			str(int(record.turns)), String(record.support), str(int(record.get("surface", 0)))]

## 历史版验证只允许原签名、原拒绝原因；V10 事务由 HomePlacementMigration 校验完整证据。
static func valid_records(records: Array, opened: Array = [], exceptions: Dictionary = {}, legacy := false,
		plots: Dictionary = {}, revision := 10) -> bool:
	var errors := violations(records, opened, legacy, plots, revision)
	if errors.is_empty():
		return true
	for record: Dictionary in records:
		if not errors.has(record.id):
			continue
		var entry: Dictionary = exceptions.get(record.id, {})
		if entry.get("issue") != errors[record.id] or entry.get("signature") != signature(record):
			return false
	return true

## 旧版宽相位保持已发布的目录包络。
static func _bounds(asset: StringName, point: Vector2, turns: int) -> Rect2:
	return HomeStarterLayout.placed_rect(point, HomeDecorCatalog.size_of(asset), turns).grow(CLEARANCE)
