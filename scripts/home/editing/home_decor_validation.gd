## 放置规则的单一判定入口；普通预览短路，存档审计可收集每一项冲突证据。
extends RefCounted

const Mount = preload("res://scripts/home/editing/home_decor_mount.gd")
const Surfaces = preload("res://scripts/home/editing/home_decor_surfaces.gd")
const Geometry = preload("res://scripts/home/editing/home_decor_geometry.gd")
const Shape = preload("res://scripts/home/editing/home_decor_shape.gd")
const CLEARANCE := Geometry.TOLERANCE
## 真实扩建模块入口。
const ENTRIES := {
	&"living_wing": Rect2(.91, .26, .59, 1.30), &"kitchen_dining": Rect2(-2., -1.23, .59, 1.32),
	&"bedroom": Rect2(-1.52, 1.41, 1.32, .59), &"bathroom": Rect2(-.73, 1.41, 1.32, .59),
}

## [param evidence] 非空数组时记录原因及冲突者，正常编辑不需要分配证据。
static func _reject(evidence: Variant, reason: StringName, peer := "", crop_mask := 0) -> bool:
	if evidence == null:
		return true
	var witness := [String(reason), peer, crop_mask] # 植物证据额外绑定实际参与相交的冠层。
	if witness not in evidence:
		evidence.append(witness)
	return false

## 当前房间是否安装旋梯。
static func spiral(neighbors: Dictionary) -> bool:
	for piece: Dictionary in neighbors.values():
		if Mount.kind(piece.asset) == &"stairs":
			return true
	return false

## [param id] 的实体是否参与 [param moving] 的碰撞。
static func collision_peer(id: String, other: Dictionary, moving: String, support: String, rug: bool, legacy := false) -> bool:
	if id == moving or (not moving.is_empty() and other.support == moving):
		return false
	if legacy and id == support and not Geometry.detailed(other.asset, true):
		return false
	return not (support.is_empty() and other.support.is_empty() and rug != HomeDecorCatalog.ASSETS[other.asset].get("rug", false))

## [param bottom]、[param height] 与已解析 [param other] 的真实竖直包络。
static func vertical_peer(bottom: float, height: float, other: Dictionary) -> bool:
	if other.has("outline"):
		var bounds: AABB = other.outline
		return bottom < bounds.end.y - CLEARANCE and bottom + height > bounds.position.y + CLEARANCE
	var top := float(other.height) + float(HomeDecorCatalog.ASSETS[other.asset].height)
	return bottom < top - CLEARANCE and bottom + height > float(other.height) + CLEARANCE

## [param revision] 为已发布的历史规则或当前 V10；[param evidence] 收集每个冲突，而非只保留第一个。
static func issue(room: StringName, point: Vector2, asset: StringName, turns: int, occupied: Dictionary,
		moving: String, support: String, surface: int, opened: Array, legacy: bool, revision: int,
		evidence: Variant = null) -> StringName:
	var data: Dictionary = HomeDecorCatalog.ASSETS.get(asset, {})
	if data.is_empty() or not HomeStarterLayout.ROOM_NAMES.has(room) or not point.is_finite() or turns < 0 or turns > 3 \
			or not HomeStarterLayout.snap(point, not legacy and not support.is_empty()).is_equal_approx(point):
		_reject(evidence, &"outside")
		return &"outside"
	var mount := Mount.kind(asset)
	var neighbors: Dictionary = occupied.get(room, {})
	var origin := Mount.local_point(room, point, asset, turns, legacy, revision)
	var candidate := HomeStarterLayout.placed_rect(Vector2(origin.x, origin.z), data.size, turns).grow(CLEARANCE)
	var bottom := origin.y
	var plot := Shape.moving_plot(occupied, moving) if not legacy and revision >= 10 else {}
	var top := {} # 当前候选的实际承托平面。
	if support.is_empty():
		var structural := HomeStarterLayout.placement_issue(room, point, data.size, turns, opened, "attic" in opened and spiral(neighbors)) \
				if mount.is_empty() else Mount.issue(room, point, asset, turns, legacy, opened, revision)
		if not structural.is_empty() and _reject(evidence, structural):
			return structural
		var entry: Rect2 = ENTRIES.get(room, Rect2())
		if mount.is_empty() and entry.has_area() and entry.intersects(candidate) and _reject(evidence, &"passage"):
			return &"passage"
		if surface != 0 and _reject(evidence, &"support"):
			return &"support"
	else:
		if not Surfaces.accepts(asset) or support == moving or not neighbors.has(support):
			_reject(evidence, &"support", support)
			return &"support"
		top = Surfaces.resolve(neighbors[support], surface, legacy, revision)
		if top.is_empty():
			_reject(evidence, &"support", support)
			return &"support"
		bottom = float(top.height)
		if (not Surfaces.accepts_on(asset, neighbors[support].asset, 8 if legacy else revision) \
				or not top.rect.grow(CLEARANCE).encloses(Surfaces.footprint(asset, Vector2(origin.x, origin.z), turns, top)) \
				or (top.clearance > 0.0 and float(data.height) > float(top.clearance))) and _reject(evidence, &"support", support):
			return &"support"
		if not moving.is_empty():
			for group: Dictionary in occupied.values():
				for child_id: String in group:
					if group[child_id].support == moving and _reject(evidence, &"support", child_id):
						return &"support"
		var walls := HomeStarterLayout.interior_floor(room).grow(.048)
		if (not walls.encloses(candidate.grow(-CLEARANCE)) or (legacy and bottom + float(data.height) > (2.70 if room == &"attic" else 3.16))) \
				and _reject(evidence, &"outside"):
			return &"outside"
	var transform := Shape.pose(room, point, asset, turns, bottom, legacy, 8 if legacy else revision)
	var base_outline := Shape.outline(asset, transform)
	var outline := base_outline
	if revision >= 10 and not legacy:
		candidate = Shape.rect(base_outline)
	var crop := AABB()
	if not plot.is_empty():
		crop = transform * Shape.Crop.bounds(plot)
		outline = outline.merge(crop)
		if (not HomeStarterLayout.interior_floor(room).grow(.048).encloses(Shape.rect(crop).grow(-CLEARANCE)) \
				or not HomeStarterLayout.fits_headroom(room, crop) \
				or (not top.is_empty() and top.clearance > 0.0 and crop.end.y > bottom + float(top.clearance) + CLEARANCE)) \
				and _reject(evidence, &"crop_space", "", 1):
			return &"crop_space"
	var solids: Array[AABB] = []
	if not legacy and mount not in [&"stairs", &"window", &"ceiling"]:
		if bottom + float(data.height) > HomeStarterLayout.ceiling_height(room, maxf(absf(candidate.position.y), absf(candidate.end.y))) + CLEARANCE:
			solids = _base_boxes(asset, transform, turns, legacy, revision)
			for solid: AABB in solids:
				if not HomeStarterLayout.fits_headroom(room, solid):
					if _reject(evidence, &"headroom"):
						return &"headroom"
					break
	var broad := Shape.rect(outline) if not legacy and revision >= 10 else candidate
	for id: String in neighbors:
		var other: Dictionary = neighbors[id]
		if not collision_peer(id, other, moving, support, data.get("rug", false), legacy):
			continue
		if mount in [&"window", &"stairs"] and mount == Mount.kind(other.asset):
			if _reject(evidence, &"overlap", id):
				return &"overlap"
		if not vertical_peer(outline.position.y if revision >= 10 and not legacy else bottom,
				outline.size.y if revision >= 10 and not legacy else float(data.height), other) or not broad.intersects(other.rect):
			continue
		if solids.is_empty():
			solids = _base_boxes(asset, transform, turns, legacy, revision)
		var other_base: Array[AABB] = other.get("base_boxes", other.boxes)
		if Geometry.overlaps(solids, other_base, CLEARANCE) and _reject(evidence, &"overlap", id):
			return &"overlap"
		if not legacy and revision >= 10:
			var other_crop: AABB = other.get("crop_box", AABB())
			var contacts := _crop_contacts(crop, solids, other_crop, other_base)
			for kind: int in [1, 2, 4]:
				if (contacts & kind) != 0 and _reject(evidence, &"crop_space", id, kind):
					return &"crop_space"
	return StringName(evidence[0][0]) if evidence != null and not evidence.is_empty() else &""

## [param transform] 的当前实体姿态；历史规则保持已发布的直角算法。
static func _base_boxes(asset: StringName, transform: Transform3D, turns: int, legacy: bool, revision: int) -> Array[AABB]:
	if legacy or revision < 10:
		return Geometry.boxes(asset, Vector2(transform.origin.x, transform.origin.z), turns, transform.origin.y, false, legacy, revision)
	return Shape.boxes(asset, transform)

## 分别记录己方作物/对方实体、己方实体/对方作物、双方作物三种实际冲突。
## 收获使其中一项消失时，剩余历史冲突不应阻止合法采收。
static func _crop_contacts(crop: AABB, solids: Array[AABB], other_crop: AABB, other_base: Array[AABB]) -> int:
	if not crop.has_volume() and not other_crop.has_volume():
		return 0
	var first: Array[AABB] = []
	var second: Array[AABB] = []
	var result := 0
	if crop.has_volume():
		first.append(crop)
		if Geometry.overlaps(first, other_base, CLEARANCE):
			result |= 1
	if other_crop.has_volume():
		second.append(other_crop)
		if Geometry.overlaps(solids, second, CLEARANCE):
			result |= 2
		if Geometry.overlaps(first, second, CLEARANCE):
			result |= 4
	return result
