## 棋盘独占的火焰几何宽相；只登记真实火炬，不复制占格或战斗活动状态。
extends RefCounted

## 大于普通格宽的世界空间桶；每个火焰只登记在中心所在的一个桶。
const BUCKET_SIZE: float = 128.0
## 小阵容直接遍历已冻结的少量几何，省去空间哈希分配。
const FLAT_LIMIT: int = 8

class Entry:
	## 实际火炬及其原碰撞器，节点生命周期由棋盘持有。
	var torch: Node2D
	var flame: CollisionShape2D
	## 本次采样的世界包围框；真实窄相仍读取当前碰撞形状。
	var bounds: Rect2

## 仅登记实体身份；死亡及脱树立即撤销，不缓存冻结、睡眠或转职资格。
var _registered: Dictionary[int, Entry] = {}
## 当前几何快照；查询方只读。
var _entries: Array[Entry] = []
## 世界空间桶及单个火焰的最大半宽高。
var _buckets: Dictionary[Vector2i, Array] = {}
var _half: Vector2 = Vector2.ZERO
## 火焰几何的整体世界包围盒；离开所有火焰时无需逐株宽查。
var _coverage: Rect2
## 同一个物理步共享一次几何采样；布局提交和换格在同一步也会使其失效。
var _frame: int = -1
var _dirty: bool = true

## [param torch] 与 [param flame] 已由真实出战实例提供。
func register(torch: Node2D, flame: CollisionShape2D) -> void:
	if not is_instance_valid(flame):
		return
	var entry := Entry.new() # 不分配额外的物理碰撞体。
	entry.torch = torch
	entry.flame = flame
	_registered[torch.get_instance_id()] = entry
	invalidate()

## [param identity] 为脱树火炬的实例身份。
func unregister(identity: int) -> void:
	if _registered.erase(identity):
		invalidate()

## 真实平台、换格和碰撞器变换完成后使本步快照失效。
func invalidate() -> void:
	_dirty = true

## 是否存在已登记的真实火炬；不触发几何采样。
func has_sources() -> bool:
	return not _registered.is_empty()

## 使用本步真实火焰包围盒排除完全不相交的 [param swept]。触边仍需做精确扫掠。
func intersects_coverage(swept: Rect2) -> bool:
	var frame: int = Engine.get_physics_frames() # 与候选查询共用物理帧。
	if _dirty or _frame != frame or not Engine.is_in_physics_frame():
		_refresh(frame)
	return not _entries.is_empty() and swept.intersects(_coverage, true)

## 返回 [param swept] 附近的只读候选；宽相不能代替真实窄相及来源资格。
func candidates(swept: Rect2) -> Array:
	if not intersects_coverage(swept):
		return [] # 仅拒绝整体宽相之外的路径，不影响窄相。
	if _entries.size() <= FLAT_LIMIT:
		return _entries
	var expanded := Rect2(swept.position - _half, swept.size + _half * 2.0) # 中心点必须落在扩张区域。
	var low: Vector2i = _bucket(expanded.position)
	var high: Vector2i = _bucket(expanded.end)
	# 炮弹的长位移等极少数大查询直接读已有快照，避免遍历空桶。
	if (high.x - low.x + 1) * (high.y - low.y + 1) >= _entries.size():
		return _entries
	var result: Array = [] # 每个火焰只有一个中心桶，不需要逐弹去重集合。
	for y: int in range(low.y, high.y + 1):
		for x: int in range(low.x, high.x + 1):
			var key := Vector2i(x, y)
			if _buckets.has(key):
				result.append_array(_buckets[key])
	return result

## 将 [param point] 映射到世界空间桶，包括负坐标。
static func _bucket(point: Vector2) -> Vector2i:
	return Vector2i(floori(point.x / BUCKET_SIZE), floori(point.y / BUCKET_SIZE))

## 在 [param frame] 内重新采样各现存真实形状；只做一次，不按弹体重复计算世界包围框。
func _refresh(frame: int) -> void:
	_entries.clear()
	_buckets.clear()
	_half = Vector2.ZERO
	_coverage = Rect2()
	for entry: Entry in _registered.values():
		if not is_instance_valid(entry.torch) or not entry.torch.is_inside_tree() or entry.torch.is_queued_for_deletion() \
				or not is_instance_valid(entry.flame) or entry.flame.disabled or entry.flame.shape == null:
			continue
		entry.bounds = entry.flame.global_transform * entry.flame.shape.get_rect()
		if not entry.bounds.has_area():
			continue
		_coverage = entry.bounds if _entries.is_empty() else _coverage.merge(entry.bounds)
		_entries.append(entry)
		_half = _half.max(entry.bounds.size * 0.5)
	if _entries.size() > FLAT_LIMIT:
		for entry: Entry in _entries:
			var key: Vector2i = _bucket(entry.bounds.get_center())
			if not _buckets.has(key):
				_buckets[key] = []
			_buckets[key].append(entry)
	_frame = frame
	_dirty = false
