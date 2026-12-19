## 电弧画布的有色三角批次；按添加顺序保留半透明层次和抗锯齿边缘。
extends RefCounted

## 沿发光线两侧羽化的标准世界像素宽度，细线按自身宽度缩小。
const FEATHER: float = 0.5
## 直径不超过十六像素的命中光点只需十二边。
const DISC_STEPS: int = 12
## 四层折线中，辉光比内芯多出的宽度。
const GLOW_EXTRA: float = 6.2
## 外缘颜色第一层比内芯多出的宽度。
const RIM_EXTRA: float = 3.0
## 贴近内芯的亮边比内芯多出的宽度。
const BRIGHT_EXTRA: float = 0.9

## 本次绘制的画布局部顶点。
var _vertices := PackedVector2Array()
## 对应顶点色包含原笔画透明度和羽化端的零透明度。
var _colors := PackedColorArray()
## 三角形按原效果自后向前排列。
var _indices := PackedInt32Array()
## 共用的单位圆顶点，避免每个命中点重复计算角度。
var _disc := PackedVector2Array()
## 当前折线各点的斜接方向或独立线段两端的法向，同一笔的所有颜色层共用。
var _sides := PackedVector2Array()
## 滤掉零长度短枝后的端点对，与方向表共用下标。
var _segment_points := PackedVector2Array()


## 只为连续折线组成的批次保留索引，命中光点与独立碎弧沿用原写入顺序。
var _reuse_joins: bool
## 以每四个顶点为一排的相邻连接表，随实际折线增长，与本次战斗画布共同释放。
var _join_table := PackedInt32Array()


## [param reuse_joins] 用于多次绘制同种折线拓扑的画布，不缓存端点、颜色或透明度。
func _init(reuse_joins: bool = false) -> void:
	_reuse_joins = reuse_joins


## 开始新批次，丢弃上一绘制帧的图形数据。
func clear() -> void:
	_vertices.clear()
	_colors.clear()
	_indices.clear()


## 先绘制 [param rim] 的完整外缘，再绘制 [param core] 的内芯；[param points] 内的点对互不相连。
## [param rim_width] 和 [param core_width] 为线宽像素；[param offset] 和 [param scale] 只变换各段的中线。
func add_segment_layers(points: PackedVector2Array, rim: Color, rim_width: float, core: Color, core_width: float,
		offset: Vector2 = Vector2.ZERO, scale: float = 1.0) -> void:
	if rim.a <= 0.0 and core.a <= 0.0:
		return
	_segment_points.resize(points.size())
	_sides.resize(points.size())
	var used: int = 0 # 本次写入的有效端点数，奇数输入的最后一个孤点不参与绘制。
	for index: int in range(0, points.size() - 1, 2): # 各段独立连接，短枝间没有额外连线。
		var start: Vector2 = offset + points[index] * scale # 当前线段的实际起点。
		var finish: Vector2 = offset + points[index + 1] * scale # 当前线段的实际终点。
		var side: Vector2 = (finish - start).normalized().orthogonal() # 实际端点的法向，两层都用同一数值。
		if side == Vector2.ZERO:
			continue
		_segment_points[used] = start
		_segment_points[used + 1] = finish
		_sides[used] = side
		_sides[used + 1] = side
		used += 2
	if used == 0:
		return
	if rim.a > 0.0:
		_write_layer(_segment_points, used, rim, rim_width, true)
	if core.a > 0.0:
		_write_layer(_segment_points, used, core, core_width, true)


## 把 [param points] 连接成 [param width] 像素宽、[param color] 色的连续羽化折线。
func add_polyline(points: PackedVector2Array, color: Color, width: float) -> void:
	if points.size() < 2 or color.a <= 0.0:
		return
	_prepare_polyline_joins(points)
	_add_polyline_layer(points, color, width)


## 为 [param points] 共用斜接方向，先画 [param rim]、[param rim_width] 像素的外缘，
## 再绘制 [param core]、[param core_width] 像素的内芯。某层不可见时不产生该层顶点。
func add_polyline_pair(points: PackedVector2Array, rim: Color, rim_width: float, core: Color, core_width: float) -> void:
	if points.size() < 2 or (rim.a <= 0.0 and core.a <= 0.0):
		return
	_prepare_polyline_joins(points)
	if rim.a > 0.0:
		_add_polyline_layer(points, rim, rim_width)
	if core.a > 0.0:
		_add_polyline_layer(points, core, core_width)


## 添加 [param points] 的四色描边；[param energy] 是发光强度，[param core_width] 是细芯像素宽度。
func add_strand(points: PackedVector2Array, colors: Dictionary, energy: float, core_width: float = 1.1) -> void:
	if energy <= 0.001 or points.size() < 2:
		return
	_prepare_polyline_joins(points)
	_add_polyline_layer(points, Color(colors.glow, energy * 0.065), core_width + GLOW_EXTRA)
	_add_polyline_layer(points, Color(colors.rim, energy * 0.18), core_width + RIM_EXTRA)
	_add_polyline_layer(points, Color(colors.rim, energy * 0.62), core_width + BRIGHT_EXTRA)
	_add_polyline_layer(points, Color(colors.core, energy), core_width)


## 绘制端点和节点固定的 [param points]。首次沿用原网格生成并返回顶点，之后复用 [param cached]。
## [param colors] 和 [param energy] 逐帧按原顺序更新四色透明度，三角索引从本批次的当前位置开始。
func add_complete_strand(points: PackedVector2Array, colors: Dictionary, energy: float,
		cached: PackedVector2Array) -> PackedVector2Array:
	if energy <= 0.001 or points.size() < 2:
		return cached
	var first: int = _vertices.size() # 本主弧四层在当前批次的起始点。
	if cached.is_empty():
		add_strand(points, colors, energy)
		return _vertices.slice(first)
	var point_count: int = points.size() # 一层在每个折点拥有四个轮廓顶点。
	var layer_vertices: int = point_count * 4 # 同一根主弧的四层拓扑相同。
	var layer_indices: int = (point_count - 1) * 18 # 每对相邻折点仍绘制六个三角形。
	var triangle: int = _indices.size() # 第一层的起始索引槽位。
	_vertices.append_array(cached)
	_colors.resize(first + cached.size())
	_indices.resize(triangle + layer_indices * 4)
	_write_cached_layer(first, triangle, point_count, Color(colors.glow, energy * 0.065))
	_write_cached_layer(first + layer_vertices, triangle + layer_indices, point_count, Color(colors.rim, energy * 0.18))
	_write_cached_layer(first + layer_vertices * 2, triangle + layer_indices * 2, point_count, Color(colors.rim, energy * 0.62))
	_write_cached_layer(first + layer_vertices * 3, triangle + layer_indices * 3, point_count, Color(colors.core, energy))
	return cached


## 只写缓存层的 [param color] 及新索引；[param first] 和 [param triangle] 是本层的起始槽位。
## [param point_count] 包含两端，轮廓每排从外缘、实体、实体到外缘。
func _write_cached_layer(first: int, triangle: int, point_count: int, color: Color) -> void:
	var clear_color := Color(color, 0.0) # 外缘保留原始色相及零透明度。
	for index: int in range(point_count): # 四色顶点此前已按同一顺序拷入。
		var vertex: int = first + index * 4 # 当前折点的一排顶点。
		_colors[vertex] = clear_color
		_colors[vertex + 1] = color
		_colors[vertex + 2] = color
		_colors[vertex + 3] = clear_color
		if index > 0:
			_write_join(_indices, triangle + (index - 1) * 18, vertex - 4)


## 由 [param points] 生成与线宽无关的斜接方向，输入至少含两个点。
func _prepare_polyline_joins(points: PackedVector2Array) -> void:
	var point_count: int = points.size() # 当前折线的实际点数。
	_sides.resize(point_count)
	var previous: Vector2 = (points[1] - points[0]).normalized().orthogonal() # 上一段的单位法向。
	for index: int in range(point_count): # 所有层在同一个折点使用相邻段法向。
		var next: Vector2 = (points[index + 1] - points[index]).normalized().orthogonal() if index + 1 < point_count else previous # 下一段的单位法向。
		if next == Vector2.ZERO:
			next = previous
		var side: Vector2 = (previous + next).normalized() # 相邻法向的角平分向量。
		if side == Vector2.ZERO:
			side = next
		_sides[index] = side / maxf(1.0 / 3.0, side.dot(next)) # 限制极锐角外伸，不让拐点形成尖峰。
		previous = next


## 复用 [param points] 已准备的斜接方向，按 [param color] 和像素 [param width] 添加一整层。
func _add_polyline_layer(points: PackedVector2Array, color: Color, width: float) -> void:
	_write_layer(points, points.size(), color, width, false)


## 依次生成 [param rows] 排四顶点轮廓，[param color] 与 [param width] 沿用原有颜色和像素宽度。
## [param separate] 为真时 [param points] 存放互不相连的端点对，否则为连续折线的各点。
func _write_layer(points: PackedVector2Array, rows: int, color: Color, width: float, separate: bool) -> void:
	var half_width: float = _solid_half_width(width) # 发光线实体区域的半宽。
	var outside: float = half_width + FEATHER * minf(1.0, half_width * 2.0) # 羽化外缘到中线的距离。
	var clear_color := Color(color, 0.0) # 外缘与内缘保持同色。
	var vertex: int = _vertices.size() # 当前轮廓写入的首顶点。
	_vertices.resize(vertex + rows * 4)
	_colors.resize(vertex + rows * 4)
	if _reuse_joins and not separate and (vertex & 3) == 0:
		_append_joins(vertex, rows - 1)
	else:
		var triangle: int = _indices.size() # 绝对索引必须从当前层起点开始。
		var joins: int = (rows >> 1) if separate else rows - 1 # 短枝之间不连接。
		var step: int = 8 if separate else 4 # 两排一段，折线则相邻段共用中间排。
		_indices.resize(triangle + joins * 18)
		for index: int in range(joins): # 混入命中光点时顶点编号可能不对齐。
			_write_join(_indices, triangle + index * 18, vertex + index * step)
	for index: int in range(rows): # 每排从外缘经过两点实体回到外缘。
		var point: Vector2 = points[index] # 真实轨迹中心。
		var side: Vector2 = _sides[index] # 相邻线段的斜接方向或短枝共用的法向。
		var edge: Vector2 = side * outside # 本排外缘的法线偏移。
		var solid: Vector2 = side * half_width # 本排有色内缘的法线偏移。
		_vertices[vertex] = point - edge
		_vertices[vertex + 1] = point - solid
		_vertices[vertex + 2] = point + solid
		_vertices[vertex + 3] = point + edge
		_colors[vertex] = clear_color
		_colors[vertex + 1] = color
		_colors[vertex + 2] = color
		_colors[vertex + 3] = clear_color
		vertex += 4


## 从 [param vertex] 起复制 [param count] 个连接。每层最后一排不连向下一层。
func _append_joins(vertex: int, count: int) -> void:
	var begin: int = (vertex >> 2) * 18 # 每排四个点，每个连接六个三角形。
	var end: int = begin + count * 18 # 开区间末尾。
	var filled: int = _join_table.size() # 只有本场首次用到的行尚未展开。
	if filled < end:
		_join_table.resize(end)
		@warning_ignore("integer_division")
		var first: int = filled / 18 * 4 # 首个缺失连接所用的起始顶点。
		for offset: int in range(filled, end, 18): # 只填充新增区间。
			_write_join(_join_table, offset, first)
			first += 4
	_indices.append_array(_join_table.slice(begin, end))


## 在 [param center] 添加半径为 [param radius] 像素、颜色为 [param color] 的命中光点。返回圆心顶点下标，仅在清空批次前有效。
func add_disc(center: Vector2, radius: float, color: Color) -> int:
	if _disc.is_empty():
		for index: int in range(DISC_STEPS): # 用单位尺度预备圆边界。
			_disc.append(Vector2.from_angle(TAU * float(index) / DISC_STEPS))
	var first: int = _vertices.size() # 圆心顶点紧接本圆的全部边界点。
	var triangle: int = _indices.size() # 第一片扇形的索引写入位置。
	_vertices.resize(first + 1 + DISC_STEPS)
	_colors.resize(first + 1 + DISC_STEPS)
	_indices.resize(triangle + DISC_STEPS * 3)
	_vertices[first] = center
	_colors[first] = color
	for index: int in range(DISC_STEPS): # 相邻边界和圆心组成扇片。
		var vertex: int = first + 1 + index # 本片扇形的起始边界点。
		_vertices[vertex] = center + _disc[index] * radius
		_colors[vertex] = color
		_indices[triangle] = first
		_indices[triangle + 1] = vertex
		_indices[triangle + 2] = first + 1 + (index + 1) % DISC_STEPS
		triangle += 3
	return first


## [param disc] 为紧接原四层电弧的光点下标。[param points] 的点数和 [param core_width] 必须与首次绘制相同。
## 端点间距不变的共生折线只需刷新坐标，保留颜色、索引及该光点在原透明层中的次序。
func move_strand_before_disc(disc: int, points: PackedVector2Array, core_width: float) -> void:
	_prepare_polyline_joins(points)
	var count: int = points.size() * 4 # 每层中线的每个采样点展开为四个顶点。
	_move_layer(disc - count * 4, points, core_width + GLOW_EXTRA)
	_move_layer(disc - count * 3, points, core_width + RIM_EXTRA)
	_move_layer(disc - count * 2, points, core_width + BRIGHT_EXTRA)
	_move_layer(disc - count, points, core_width)


## 将原有的一层从 [param vertex] 开始按 [param points] 和 [param width] 展开，斜接方向仍由整条折线共用。
func _move_layer(vertex: int, points: PackedVector2Array, width: float) -> void:
	var half_width: float = _solid_half_width(width) # 保持实体芯的原始像素宽度。
	var outside: float = half_width + FEATHER * minf(1.0, half_width * 2.0) # 抗锯齿外缘。
	for index: int in points.size(): # 保留与首次提交相同的运算顺序。
		var point: Vector2 = points[index] # 当前中线坐标。
		var side: Vector2 = _sides[index] # 原始斜接法向。
		var edge: Vector2 = side * outside # 外缘偏移。
		var solid: Vector2 = side * half_width # 实体偏移。
		_vertices[vertex] = point - edge
		_vertices[vertex + 1] = point - solid
		_vertices[vertex + 2] = point + solid
		_vertices[vertex + 3] = point + edge
		vertex += 4


## 在同一批次内更新 [param first] 指向的原光点。用 [param center] 和 [param radius] 重算位置，
## 保留它与各层折线之间的三角形次序和透明度，不从旧坐标累加位移。
func move_disc(first: int, center: Vector2, radius: float) -> void:
	_vertices[first] = center
	for index: int in range(DISC_STEPS): # 与初次绘制使用完全相同的单位圆和乘加顺序。
		_vertices[first + 1 + index] = center + _disc[index] * radius


## 把本次批次提交到 [param canvas]，没有可见三角形时跳过。
func submit(canvas: CanvasItem) -> void:
	if not _indices.is_empty():
		RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), _indices, _vertices, _colors)


## 返回 [param width] 的实体部分半宽，细芯羽化后保持与抗锯齿线条相近的亮度。
static func _solid_half_width(width: float) -> float:
	var fine: float = width * 0.5 # 小于一个像素的线芯留出对称羽化空间。
	var wide: float = width - FEATHER * 0.5 # 较宽线芯补偿固定羽化区域。
	return lerpf(fine, wide, clampf(width - 1.0, 0.0, 1.0)) * 0.5


## 写入 [param indices]。连接从 [param first] 开始的两排轮廓，在 [param index] 依序写入外缘、实体、外缘各两片。
static func _write_join(indices: PackedInt32Array, index: int, first: int) -> void:
	indices[index] = first
	indices[index + 1] = first + 4
	indices[index + 2] = first + 1
	indices[index + 3] = first + 1
	indices[index + 4] = first + 4
	indices[index + 5] = first + 5
	indices[index + 6] = first + 1
	indices[index + 7] = first + 5
	indices[index + 8] = first + 2
	indices[index + 9] = first + 2
	indices[index + 10] = first + 5
	indices[index + 11] = first + 6
	indices[index + 12] = first + 2
	indices[index + 13] = first + 6
	indices[index + 14] = first + 3
	indices[index + 15] = first + 3
	indices[index + 16] = first + 6
	indices[index + 17] = first + 7
