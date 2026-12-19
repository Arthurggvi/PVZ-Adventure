## 装修初始点的几何搜索。实体位移区间构造二维差分网格，
## 再按真实距离从中心向外查找；只对未被排除的最近格点执行正式校验。
extends RefCounted

const ROUND_EPSILON := .00001

## [param room] 的地面或吊装最近合法点；斜顶不同标高按行搜索。
static func nearest(room: StringName, asset: StringName, turns: int, occupied: Dictionary,
		moving: String, opened: Array, preferred: Vector2) -> Vector2:
	var area := HomeStarterLayout.interior_floor(room) # 真实墙脚范围。
	var data: Dictionary = HomeDecorCatalog.ASSETS[asset]
	var footprint := HomeStarterLayout.placed_rect(Vector2.ZERO, data.size, turns)
	var lower := area.position - footprint.position
	var upper := area.end - footprint.end
	var bottom := HomeDecorLayout.Mount.local_point(room, Vector2.ZERO, asset, turns).y
	if room != &"attic" or HomeDecorLayout.Mount.kind(asset) != &"ceiling":
		return _nearest_grid(room, asset, turns, occupied, moving, opened, preferred, lower, upper, bottom, "", 0)
	var grid := HomeStarterLayout.GRID
	var best := Vector2.INF
	var distance := INF
	var min_z := lower.y if asset == &"skylight" else maxf(lower.y, -.48)
	var max_z := upper.y if asset == &"skylight" else minf(upper.y, .48)
	# 天窗在两片屋面的姿态不同；每行计算真正投影，不沿用平放包络。
	if asset == &"skylight":
		min_z = area.position.y
		max_z = area.end.y
	var first_row := ceili(min_z / grid)
	var row_count := floori(max_z / grid) - first_row + 1
	if row_count <= 0:
		return Vector2.INF
	for row: int in _nearest_indices(row_count, preferred.y / grid - first_row):
		var z := (first_row + row) * grid
		if pow(z - preferred.y, 2.0) >= distance:
			break # 任何更远的行都不可能改善最近落点。
		var height := HomeDecorLayout.Mount.local_point(room, Vector2(0,z), asset, turns).y
		var pose := _pose(room, asset, turns, height, z)
		var outline := HomeDecorLayout.Shape.rect(HomeDecorLayout.Shape.outline(asset, pose)).grow(-HomeDecorLayout.CLEARANCE)
		var low_x := area.position.x - outline.position.x
		var high_x := area.end.x - outline.end.x
		if z + outline.position.y < area.position.y or z + outline.end.y > area.end.y:
			continue
		if asset == &"skylight" and z + outline.position.y < 0.0 and z + outline.end.y > 0.0:
			continue # 此行整条天窗横跨屋脊，任何 X 都不合法。
		var point := _nearest_grid(room, asset, turns, occupied, moving, opened, preferred,
				Vector2(low_x,z), Vector2(high_x,z), height, "", 0)
		if point.is_finite() and point.distance_squared_to(preferred) < distance:
			best = point
			distance = point.distance_squared_to(preferred)
	return best

## [param support] 第 [param surface] 层板的真实可用中心范围。
static func nearest_surface(room: StringName, asset: StringName, turns: int, occupied: Dictionary,
		moving: String, opened: Array, support: String, surface: int, top: Dictionary) -> Vector2:
	var bounds := HomeDecorLayout.Surfaces.center_bounds(asset, turns, top)
	if bounds.is_empty():
		return Vector2.INF
	var plot := HomeDecorLayout.Shape.moving_plot(occupied, moving)
	if not plot.is_empty() and top.clearance > 0.0 and HomeDecorLayout.Shape.Crop.bounds(plot).end.y > float(top.clearance) + HomeDecorLayout.CLEARANCE:
		return Vector2.INF # 整层净高不足时无需扫描任何格点。
	var preferred: Vector2 = top.rect.get_center()
	return _nearest_grid(room, asset, turns, occupied, moving, opened, preferred,
			bounds.low, bounds.high, float(top.height), support, surface)

## [param lower]、[param upper] 的格点范围；[param bottom] 是当前安装行真实标高。
static func _nearest_grid(room: StringName, asset: StringName, turns: int, occupied: Dictionary,
		moving: String, opened: Array, preferred: Vector2, lower: Vector2, upper: Vector2,
		bottom: float, support: String, surface: int) -> Vector2:
	var grid := HomeStarterLayout.placement_grid(not support.is_empty())
	var low := Vector2i((lower / grid - Vector2.ONE * ROUND_EPSILON).ceil())
	var high := Vector2i((upper / grid + Vector2.ONE * ROUND_EPSILON).floor())
	var extent := high - low + Vector2i.ONE
	if extent.x <= 0 or extent.y <= 0:
		return Vector2.INF
	var direct := HomeStarterLayout.snap(preferred, not support.is_empty()).clamp(Vector2(low) * grid, Vector2(high) * grid)
	if HomeDecorLayout.issue(room, direct, asset, turns, occupied, moving, support, surface, opened).is_empty():
		return direct # 最近格点合法时无需分配搜索掩码。
	var stride := extent.x + 1
	var mask := PackedInt32Array()
	mask.resize(stride * (extent.y + 1))
	var slope_z := lower.y if room == &"attic" and HomeDecorLayout.Mount.kind(asset) == &"ceiling" else 0.0
	var transform := _pose(room, asset, turns, bottom, slope_z)
	_fill_mask(mask, stride, low, high, room, asset, occupied, moving, transform, support, grid)
	# 二维差分前缀只计算一次；后续从最近格点向外走，不逐个刷新越来越近的合法候选。
	for z: int in extent.y:
		var prefix := 0
		for x: int in extent.x:
			var index := z * stride + x
			prefix += mask[index]
			mask[index] = prefix + (mask[index - stride] if z > 0 else 0)
	var center := preferred / grid - Vector2(low)
	var best := Vector2.INF
	var best_cost := INF
	var columns := _nearest_indices(extent.x, center.x) # 各行共享同一横向距离顺序。
	for z: int in _nearest_indices(extent.y, center.y):
		var dz := (float(z) - center.y) * grid
		if dz * dz >= best_cost:
			break
		for x: int in columns:
			var dx := (float(x) - center.x) * grid
			var cost := dx * dx + dz * dz
			if cost >= best_cost:
				break
			if mask[z * stride + x] > 0:
				continue
			var point := Vector2(low + Vector2i(x,z)) * grid
			if HomeDecorLayout.issue(room, point, asset, turns, occupied, moving, support, surface, opened).is_empty():
				best = point
				best_cost = cost
				break # 该行剩余格点均更远。
	return best

## [param count] 个格点按与 [param center] 的距离排序，线性双指针构建。
static func _nearest_indices(count: int, center: float) -> PackedInt32Array:
	var result := PackedInt32Array()
	var left := clampi(floori(center), -1, count - 1)
	var right := left + 1
	while left >= 0 or right < count:
		if right >= count or (left >= 0 and absf(float(left)-center) <= absf(float(right)-center)):
			result.append(left)
			left -= 1
		else:
			result.append(right)
			right += 1
	return result

## 当前行的局部实体，XZ 中心为零，后续格点仅平移。
static func _pose(room: StringName, asset: StringName, turns: int, bottom: float, z: float) -> Transform3D:
	return Transform3D(HomeDecorLayout.Mount.local_basis(room, Vector2(0,z), asset, turns), Vector3(0,bottom,0))

## 用 [param mask] 标记确定碰撞的中心；正式校验与预筛共享实体及成熟作物占位。
static func _fill_mask(mask: PackedInt32Array, stride: int, low: Vector2i, high: Vector2i,
		room: StringName, asset: StringName, occupied: Dictionary, moving: String,
		transform: Transform3D, support: String, grid: float) -> void:
	var data: Dictionary = HomeDecorCatalog.ASSETS[asset]
	var plot := HomeDecorLayout.Shape.moving_plot(occupied, moving)
	var solids := HomeDecorLayout.Shape.boxes(asset, transform, plot)
	var box := HomeDecorLayout.Shape.outline(asset, transform, plot)
	var outline := HomeDecorLayout.Shape.rect(box)
	var swept := Rect2(outline.position + Vector2(low)*grid, outline.size + Vector2(high-low)*grid)
	var neighbors: Dictionary = occupied.get(room, {})
	for id: String in neighbors:
		var piece: Dictionary = neighbors[id]
		if not swept.intersects(piece.rect) or not HomeDecorLayout.collision_peer(id, piece, moving, support, data.get("rug", false)) \
				or not HomeDecorLayout.vertical_peer(box.position.y, box.size.y, piece):
			continue
		var broad := Rect2(piece.rect.position - outline.end, piece.rect.size + outline.size)
		for first: AABB in solids:
			for second: AABB in piece.boxes:
				var blocked := HomeDecorLayout.Geometry.blocked_centers(first, second, HomeDecorLayout.CLEARANCE)
				if blocked.has_area():
					blocked = blocked.intersection(broad)
					if blocked.has_area():
						_mark(mask, stride, low, high, blocked, grid)

## 严格重叠的格点区间写入差分四角，接触边缘保留给最终规则。
static func _mark(mask: PackedInt32Array, stride: int, low: Vector2i, high: Vector2i, blocked: Rect2, grid: float) -> void:
	var first := Vector2i((blocked.position / grid + Vector2.ONE * ROUND_EPSILON).floor()) + Vector2i.ONE
	var last := Vector2i((blocked.end / grid - Vector2.ONE * ROUND_EPSILON).ceil()) - Vector2i.ONE
	first = Vector2i(maxi(first.x, low.x), maxi(first.y, low.y))
	last = Vector2i(mini(last.x, high.x), mini(last.y, high.y))
	if first.x > last.x or first.y > last.y:
		return
	var a := first - low
	var b := last - low + Vector2i.ONE
	mask[a.y * stride + a.x] += 1
	mask[a.y * stride + b.x] -= 1
	mask[b.y * stride + a.x] -= 1
	mask[b.y * stride + b.x] += 1
