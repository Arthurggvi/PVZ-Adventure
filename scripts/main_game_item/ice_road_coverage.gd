## 以冰道世界范围和实时攻击行维护禁种来源；普通棋盘只在越过下一个格子时登记。
extends RefCounted

var _board: BoardRuntime
var _lane: int
var _cells: Array[WeakRef] = []
var _thresholds: Array[float] = []
var _next: int = 0
var _covered: Dictionary[int, WeakRef] = {}

func _init(board: BoardRuntime, lane: int) -> void:
	_board = board
	_lane = lane

## 拓扑/平台跨行变化后重新求覆盖集合，已覆盖的格子不重复更新种植条件。
func rebuild(road: IceRoad, left: float, right: float) -> void:
	var candidates: Array[PlantCell] = _board.row_cells(_lane)
	_cells.clear()
	_thresholds.clear()
	var live: Array[PlantCell] = []
	for cell: PlantCell in candidates:
		if _board.contains_cell(cell) and _threshold(cell) <= right:
			live.append(cell)
	live.sort_custom(func(a: PlantCell, b: PlantCell) -> bool: return _threshold(a) < _threshold(b))
	for cell: PlantCell in live:
		_cells.append(weakref(cell))
		_thresholds.append(_threshold(cell))
	_next = _cells.size()
	var desired: Dictionary[int, bool] = {}
	while _next > 0 and left < _thresholds[_next-1]:
		_next -= 1
		var cell: PlantCell = _cells[_next].get_ref() as PlantCell
		if _board.contains_cell(cell):
			desired[cell.get_instance_id()] = true
			_attach(road,cell)
	for id: int in _covered.keys():
		if not desired.has(id):
			_detach(road,id)

## 延伸没有跨过格子时不分配数组、不扫描棋盘。
func extend(road: IceRoad, left: float) -> void:
	while _next > 0 and left < _thresholds[_next-1]:
		_next -= 1
		var cell: PlantCell = _cells[_next].get_ref() as PlantCell
		if _board.contains_cell(cell):
			_attach(road,cell)

func has_ice() -> bool:
	return not _covered.is_empty()

## 融化、关卡退出和行收缩均释放本冰道独占的禁种来源。
func release(road: IceRoad) -> void:
	for id: int in _covered.keys():
		_detach(road,id)
	_cells.clear()
	_thresholds.clear()
	_next = 0

func _attach(road: IceRoad, cell: PlantCell) -> void:
	var id: int = cell.get_instance_id()
	if _covered.has(id):
		return
	_covered[id] = weakref(cell)
	cell.add_new_ice_road(road)

func _detach(road: IceRoad, id: int) -> void:
	var cell: PlantCell = _covered[id].get_ref() as PlantCell
	_covered.erase(id)
	if is_instance_valid(cell) and cell.is_inside_tree() and not cell.is_queued_for_deletion():
		cell.remove_ice_road(road)

## 保留原版冰面超过格宽三分之一才锁定种植的语义。
static func _threshold(cell: PlantCell) -> float:
	var rect: Rect2 = cell.get_global_rect()
	return rect.position.x + rect.size.x * 2.0 / 3.0
