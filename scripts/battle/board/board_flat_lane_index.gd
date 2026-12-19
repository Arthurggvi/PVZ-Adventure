## 棋盘拥有的平面行投影；与敌人受击几何、弹体队列无关。
## 每物理步按需采样，步内地块或父层变化后重采。有坡面或自定义投影的战场沿用各自的投影。
extends RefCounted

var _frame: int = -1
var _dirty: bool = true
var _centers := PackedVector2Array()
var _rows := PackedInt32Array()
## 只对最后选中的地块检查待删除状态。排队删除早于树退出信号。
var _sources: Array[PlantCell] = []
var _parents: Array[CanvasItem] = []
var _poses: Array[Transform2D] = []
var _columns: int = 0
## 共用横坐标的递增矩形网格，存各列相邻中心的中点。无序、缺格时保持空表。
var _widths := PackedFloat64Array()
## 各行相邻中心的中点，保持原始浮点数精度以便复核等距边界。
var _heights := PackedFloat64Array()

## 使下次查询重新取得格心，允许同一物理步多次更改布局。
func invalidate() -> void:
	_dirty = true

## 在 [param cells] 中按原登记顺序寻找离 [param point] 最近的可见格，无可用格时返回 [param fallback]。
func nearest(cells: Array[PlantCell], point: Vector2, fallback: int) -> int:
	var frame: int = Engine.get_physics_frames()
	if not Engine.is_in_physics_frame() or frame != _frame or _dirty or _parents_changed():
		_sample(cells,frame)
	if _centers.is_empty():
		return fallback
	var selected: int = _nearest_ordered(point) if not _heights.is_empty() and point.is_finite() \
		else _nearest_general(point) # 保留斜列和缺列时的原始登记顺序。
	if selected < 0:
		return fallback
	if not is_instance_valid(_sources[selected]) or _sources[selected].is_queued_for_deletion():
		# 重新采样会排除所有已离场或待删除的格子，避免旧候选继续决定行号。
		invalidate()
		return nearest(cells, point, fallback)
	return _rows[selected]

## 父层平移或缩放不会产生敌人命中事件，因此需要独立检查。
func _parents_changed() -> bool:
	for index: int in _parents.size():
		var parent: CanvasItem = _parents[index]
		if not is_instance_valid(parent) or parent.is_queued_for_deletion() or parent.get_global_transform() != _poses[index]:
			return true
	return false

func _sample(cells: Array[PlantCell], frame: int) -> void:
	_centers.clear()
	_rows.clear()
	_sources.clear()
	_parents.clear()
	_poses.clear()
	for cell: PlantCell in cells:
		if not is_instance_valid(cell):
			continue
		# 几何变动与可见性信号在本棋盘生命周期内只绑定一次。
		if not cell.item_rect_changed.is_connected(invalidate):
			cell.item_rect_changed.connect(invalidate)
			cell.set_notify_local_transform(true)
			cell.visibility_changed.connect(invalidate)
			cell.tree_exiting.connect(invalidate)
		if cell.is_queued_for_deletion() or not cell.is_visible_in_tree():
			continue
		var parent := cell.get_parent() as CanvasItem
		if is_instance_valid(parent) and not _parents.has(parent):
			_parents.append(parent)
			_poses.append(parent.get_global_transform())
		_centers.append(cell.get_global_rect().get_center())
		_rows.append(cell.row_col.x)
		_sources.append(cell)
	_columns = shared_columns(_centers,_rows)
	_index_rows()
	_frame = frame
	_dirty = false

## 只有真实格心构成严格笛卡尔积时才缩减到列+行查询。
## 不规则棋盘继续按照原始注册顺序逐格比较；不使用近似坐标。
static func shared_columns(centers: PackedVector2Array, rows: PackedInt32Array) -> int:
	if centers.is_empty():
		return 0
	var columns: int = 1
	while columns < rows.size() and rows[columns] == rows[0]:
		columns += 1
	if columns < 2 or columns == centers.size() or centers.size() % columns != 0:
		return 0
	for index: int in centers.size():
		var column: int = index % columns
		var row_start: int = index - column
		var center: Vector2 = centers[index]
		if not center.is_finite() or rows[index] != rows[row_start] or center.x != centers[column].x or center.y != centers[row_start].y:
			return 0
	return columns

## 只给完整、横纵坐标均升序的矩形布局建立分界。主动失效或到下一物理帧后重建。
func _index_rows() -> void:
	_widths.clear()
	_heights.clear()
	if _columns < 2:
		return
	for index: int in range(1, _columns): # 共享同一条横轴，列距可以变化。
		var left: float = _centers[index - 1].x # 相邻两列的原始横坐标。
		var right: float = _centers[index].x # 按登记顺序对等距点取左列。
		if left >= right:
			return
		_widths.append((left + right) * 0.5)
	for index: int in range(_columns, _centers.size(), _columns): # 每行首格代表本行纵坐标。
		var top: float = _centers[index - _columns].y # 靠前一行。
		var bottom: float = _centers[index].y # 当前行。
		if top >= bottom:
			_heights.clear()
			return
		_heights.append((top + bottom) * 0.5)


## 在两轴上由 [param point] 定位最近格。平方距离舍入可能扩大等距区间，沿原顺序回退到首格。
## 只返回原登记表下标，不改变排队删除、缺列、隐藏和父变换的判定。
func _nearest_ordered(point: Vector2) -> int:
	var column: int = _widths.bsearch(point.x) # 精确中点取左列，极大坐标的舍入按原横距复核。
	if column > 0 and absf(point.x - _centers[column - 1].x) <= absf(point.x - _centers[column].x):
		return _nearest_general(point)
	var index: int = _heights.bsearch(point.y) * _columns + column # 当前最近行列的线性下标。
	var best: float = point.distance_squared_to(_centers[index]) # 仍使用真实格心求平方距离。
	if not is_finite(best):
		return _nearest_general(point)
	while index >= _columns and point.distance_squared_to(_centers[index - _columns]) <= best:
		index -= _columns
		best = point.distance_squared_to(_centers[index])
	return index


## [param point] 在任意布局下按原逻辑检查，返回首个最近的有效格心下标，空集为 -1。
func _nearest_general(point: Vector2) -> int:
	var first: int = 0 # 起始列。
	var stride: int = 1 # 非规则布局按原序逐格检查。
	if _columns > 0:
		var best_x: float = INF # 最近列与目标点的横距。
		for column: int in _columns: # 水平最近的列。
			var gap: float = absf(point.x - _centers[column].x) # 当前列的横距。
			if gap < best_x:
				best_x = gap
				first = column
		stride = _columns
	var best: float = INF # 未找到时没有最短距离。
	var selected: int = -1 # 记录格心下标，无有限距离时沿用原行。
	for index: int in range(first,_centers.size(),stride): # 同列或所有地块。
		var distance: float = point.distance_squared_to(_centers[index]) # 真实平方距离。
		if distance < best:
			best = distance
			selected = index
	return selected
