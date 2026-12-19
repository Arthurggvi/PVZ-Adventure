## 矩阵的精确受击、同株去重与同步命中失效边界。
extends RefCounted

## 本次脉冲用完即释放的候选表。
const Candidates = preload("res://scripts/bullet/electric_pea_field_candidates.gd")
## 连续原生命中之间可复用的减伤结果。
const HitAudit = preload("res://scripts/bullet/electric_pea_hit_audit.gd")
## 实际探针宽度，单位为世界像素。
const WIDTH: float = 2.0
## 仅在本段通过粗筛时更新形状。
var _probe := RectangleShape2D.new()
## 所属战场的矩阵画布，负责提供暂停状态。
var _host: Node

## 绑定当前战场的矩阵实例 [param host]。
func configure(host: Node) -> void:
	_host = host

## 按 [param balls] 的相邻连线顺序结算本株伤害，[param candidates] 跨同次脉冲共享。
func strike(balls: Array, candidates: Candidates) -> void:
	var targets: Array[Character000Base] = candidates.targets # 同步区间共享原候选顺序。
	var enemy_count: int = targets.size() # 整个结算阶段使用同一资格快照。
	if enemy_count == 0:
		return
	var enemy_bounds: Array[Rect2] = candidates.bounds # 数值筛选直接访问共享范围。
	var sample_epochs: PackedInt32Array = candidates.sample_epochs # 已缓存范围的代数与范围数组一一对应。
	var shapes: Array[Shape2D] = candidates.shapes # 仅引用本脉冲的目标形状，失效后原位重采。
	var poses: Array[Transform2D] = candidates.transforms # 对应真实受击形状的变换。
	var enabled: PackedByteArray = candidates.enabled # 与形状同一个采样时期内的启用状态。
	var audit: HitAudit.State = candidates.audit # 每次受击仍同步落到原生生命组件。
	var contacted := PackedByteArray() # 按去重后的候选索引保存本源本周期的接触记录。
	contacted.resize(enemy_count)
	var remaining: int = enemy_count # 本源还未接触的候选数，全部接触后无需再读取球和形状。
	var scope := CombatHitScope.new() # 本株此结算周期共享的实际承伤资格。
	var source_epoch: int = candidates.epoch # 外部回调可改写本株群组，发生后不再复用本株的稳定路径。
	for index: int in range(1, balls.size()): # 顺序传递连线，不构造两两组合。
		var left: Variant = balls[index - 1] # 命中同步触发离场时原端点可能失效。
		var right: Variant = balls[index] # 右端的快照用于本线，保留自身出手伤害。
		if not is_instance_valid(left) or not is_instance_valid(right) or left.is_queued_for_deletion() \
				or right.is_queued_for_deletion():
			continue
		var shot: ElectricPeaShotContext = right.shot # 同组必须仍属于同一原战局。
		var start: Vector2 = left.global_position # 左端的实际世界位置。
		var finish: Vector2 = right.global_position # 右端的实际世界位置。
		var direction: Vector2 = finish - start # 根据实际世界段设置探针尺寸与角度。
		if direction.length_squared() <= 0.000001:
			continue
		var probe_size := Vector2(direction.length(), WIDTH) # 矩形探针仍以线段中心为原点。
		var transform := Transform2D(direction.angle(), start.lerp(finish, 0.5)) # 矩形探针覆盖实际电弧。
		var bounds: Rect2 = transform * Rect2(-probe_size * 0.5, probe_size) # 与探针的局部矩形一致，无需先更新资源。
		if candidates.outside(bounds) or not shot.is_active() or _host.get_tree().paused:
			continue
		var probe_ready: bool = false # 粗筛命中时才更新物理形状。
		var epoch: int = candidates.epoch # 命中回调执行后重新读取剩余角色的几何。
		for candidate_index: int in range(enemy_count):
			if contacted[candidate_index]:
				continue
			var world: Rect2 = enemy_bounds[candidate_index] if sample_epochs[candidate_index] == epoch \
				else candidates.refresh(candidate_index) # 远处候选只比较数值。
			if world.size.x >= 0.0 and not bounds.intersects(world, true):
				continue
			if not probe_ready:
				_probe.size = probe_size
				probe_ready = true
			if epoch != 1 and not candidates.can_strike(candidate_index):
				continue
			# 本轮未经过未知回调的单形状沿用同一几何采样，复杂形状仍查询实时所有者。
			var target: Character000Base = targets[candidate_index] # 首轮已经过全量资格检查，失效后逐个复核。
			var shape: Shape2D = shapes[candidate_index] # 单形状和所属受击层的启用状态一起读取。
			if shape != null:
				if not enabled[candidate_index] or not _probe.collide(transform, shape, poses[candidate_index]):
					continue
			elif not _intersects(target.hurt_box_component.hurt_box_real, transform, bounds):
				continue
			contacted[candidate_index] = 1
			var window: HitAudit.DamageWindow = audit.windows[candidate_index] # 仅在同一原生命中区间内可用。
			var applied: bool = source_epoch == epoch and window != null and shot.attack_context == null \
					and shot.matrix_damage == window.base_damage \
					and HitAudit.try_window(window, shot.game, target as Zombie000Base, scope) # 不改变扣血、闪烁和通知顺序。
			if not applied and shot.hit_field(target, scope, audit, candidate_index):
				candidates.invalidate()
				epoch = candidates.epoch
			remaining -= 1
			if remaining == 0:
				return


## 确认 [param area] 的某个启用受击形状与 [param transform]、[param bounds] 定位的弧线探针相交。
func _intersects(area: Area2D, transform: Transform2D, bounds: Rect2) -> bool:
	if not is_instance_valid(area):
		return false
	for owner_id: int in area.get_shape_owners(): # 兼容具有多个真实受击盒的僵王。
		if area.is_shape_owner_disabled(owner_id):
			continue
		var target_transform: Transform2D = area.global_transform * area.shape_owner_get_transform(owner_id) # 形状所在的真实世界变换。
		for index: int in range(area.shape_owner_get_shape_count(owner_id)): # 同一受击区内逐形状确认。
			var shape: Shape2D = area.shape_owner_get_shape(owner_id, index) # 受击盒资源，可能为非矩形。
			if shape != null and bounds.intersects(target_transform * shape.get_rect(), true) \
					and _probe.collide(transform, shape, target_transform):
				return true
	return false
