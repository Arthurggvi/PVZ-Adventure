## A pulse-local target snapshot. Geometry is invalidated after untrusted hit callbacks.
extends RefCounted

const HitAudit = preload("res://scripts/bullet/electric_pea_hit_audit.gd")

## 已通过此物理步原始资格快照的角色，顺序决定同一线段内的命中顺序。
var targets: Array[Character000Base] = []
## 角色索引对应的最新安全包围盒，未知形状保留精确扫描。
var bounds: Array[Rect2] = []
## 每个包围盒的读取代数；零代表从未读取。
var sample_epochs := PackedInt32Array()
## 单个有效形状可直接交给矩阵碰撞探针，多形状和未知区域仍遍历真实拥有者。
var shapes: Array[Shape2D] = []
## 与安全包围盒和形状同代数的世界变换。
var transforms: Array[Transform2D] = []
## 仅在同一同步区间内复用的单形状启用状态，回调后随几何重采。
var enabled := PackedByteArray()
## 同一同步区间已核对的受击监听，按候选槽位复用。
var audit := HitAudit.State.new()
## 当前没有外部回调介入的同步查询区间。遇到未知回调时开始新区间。
var epoch: int = 1
## 首轮资格来自原始名册。未知受击回调后重新核对，正负值分别表示本轮可用和不可用。
var _verified := PackedInt32Array()
## 本区间已读取的有限包围盒数；未取得全体范围时不能使用整体粗筛。
var _sample_count: int = 0
## 本区间有无法用单个有限矩形安全筛选的范围。
var _has_unknown: bool = false
## 当前区间所有候选的联合范围。
var _total_bounds := Rect2()

## [param enemies] 保留原候选顺序，只保留有资格承受场伤的角色类别。
func _init(enemies: Array[Character000Base]) -> void:
	for target: Character000Base in enemies: # 目标类别不会随受击改变。
		if target is Zombie000Base or target is ZB000Base:
			targets.append(target)
	bounds.resize(targets.size())
	sample_epochs.resize(targets.size())
	shapes.resize(targets.size())
	transforms.resize(targets.size())
	enabled.resize(targets.size())
	audit.prepare(targets.size())
	_verified.resize(targets.size())

## 同步命中可移动、移除或重新配置任意受击区域，下次读取刷新受影响的查询。
func invalidate() -> void:
	epoch += 1
	_sample_count = 0
	_has_unknown = false
	audit.invalidate()

## [param line_bounds] 只在当前代数内已读取全体有限范围时才进行整线排除。
func outside(line_bounds: Rect2) -> bool:
	return not _has_unknown and _sample_count == targets.size() \
		and not line_bounds.intersects(_total_bounds, true)

## 读取 [param index] 的即时几何和精确查询数据；未知区域保守走原有形状查询。
func refresh(index: int) -> Rect2:
	if sample_epochs[index] == epoch:
		return bounds[index]
	var world: Rect2 = _read_geometry(index) # 仅同代数复用同一份形状和变换。
	sample_epochs[index] = epoch
	bounds[index] = world
	if not _has_unknown:
		if world.size.x < 0.0:
			_has_unknown = true
		else:
			_sample_count += 1
			if _sample_count == targets.size():
				_total_bounds = bounds[0]
				for slot: int in range(1, bounds.size()): # 只在收齐有限范围时统一合并。
					_total_bounds = _total_bounds.merge(bounds[slot])
	return world

## 返回 [param index] 的单形状世界范围并记下精确查询所需数据，未知几何不参与粗筛。
func _read_geometry(index: int) -> Rect2:
	shapes[index] = null
	var reference: Variant = targets[index] # 较早的命中可能已经释放了对象。
	if not is_instance_valid(reference) or not is_instance_valid(reference.hurt_box_component):
		return ElectricPeaFlightQuery.UNKNOWN_BOUNDS
	var area: Area2D = reference.hurt_box_component.hurt_box_real # 真正承受矩阵伤害的区域。
	if not is_instance_valid(area):
		return ElectricPeaFlightQuery.UNKNOWN_BOUNDS
	var owners: PackedInt32Array = area.get_shape_owners() # 同步改挂后立即读取新的形状清单。
	if owners.size() != 1 or area.shape_owner_get_shape_count(owners[0]) != 1:
		return ElectricPeaFlightQuery.UNKNOWN_BOUNDS
	var owner_id: int = owners[0] # 已确认只有一名拥有者及一个真实形状。
	var shape: Shape2D = area.shape_owner_get_shape(owner_id, 0) # 资源替换或改挂在本次读取生效。
	if shape == null or shape is WorldBoundaryShape2D:
		return ElectricPeaFlightQuery.UNKNOWN_BOUNDS
	var pose: Transform2D = area.global_transform * area.shape_owner_get_transform(owner_id) # 包含祖先的当前世界变换。
	var world: Rect2 = pose * shape.get_rect() # 同一形状精确碰撞前使用的世界包围盒。
	if not world.position.is_finite() or not world.size.is_finite():
		return ElectricPeaFlightQuery.UNKNOWN_BOUNDS
	shapes[index] = shape
	transforms[index] = pose
	enabled[index] = int(not area.is_shape_owner_disabled(owner_id))
	return world

## 返回当前同步区间内 [param index] 是否允许受击。回调可改变后续资格，任何跨区间查询都会重验。
func can_strike(index: int) -> bool:
	var stamp: int = _verified[index] # 在严格无回调的区间内，目标资格与其几何同步保持。
	if stamp == epoch:
		return true
	if stamp == -epoch:
		return false
	var reference: Variant = targets[index] # 未知回调可能释放任一候选。
	var allowed: bool = is_instance_valid(reference) and ElectricPeaFlightQuery.can_hit(reference) # 检查当前阶段和受击状态。
	_verified[index] = epoch if allowed else -epoch
	return allowed
