## 学校直射弹的局部碰撞索引：每物理步读取真实受击形状一次。
extends RefCounted

const BUCKET: float = 96.0
class Contact:
	var target: Zombie000Base
	var area: Area2D
	var shape: Shape2D
	var pose: Transform2D
	var bounds: Rect2
	## 该受击形状登记的最左空间桶，用于相邻桶内的重复候选消除。
	var first_bucket: int

var _buckets: Dictionary[Vector2i, Array] = {}
## 上一轮仍在用的接触记录复用；每次重建释放不再登记的尾部，不保留历史形状或角色。
var _contacts: Array[Contact] = []
var _shape: Shape2D
var _shape_pose: Transform2D
var _frame_pose: Transform2D
var _frame_bounds: Rect2

func configure(shape: Shape2D, local_pose: Transform2D) -> void:
	_shape = shape
	_shape_pose = local_pose

## 同一批水平弹共用碰撞形状的世界基底与包围盒，只平移其原点。
func set_world_basis(world: Transform2D) -> void:
	world.origin = Vector2.ZERO
	_frame_pose = world * _shape_pose
	_frame_bounds = _frame_pose * _shape.get_rect()

func rebuild(manager: ZombieManager) -> void:
	_buckets.clear()
	var used: int = 0 # 本次真实受击形状数量，不是僵尸数量。
	for zombie: Zombie000Base in manager.all_zombies_1d:
		if not _eligible(zombie):
			continue
		var area: Area2D = zombie.hurt_box_component.hurt_box_real
		if not is_instance_valid(area) or not area.monitorable or (area.collision_layer & 512) == 0:
			continue
		for owner_id: int in area.get_shape_owners():
			if area.is_shape_owner_disabled(owner_id):
				continue
			var pose: Transform2D = area.global_transform * area.shape_owner_get_transform(owner_id)
			for i: int in area.shape_owner_get_shape_count(owner_id):
				var shape: Shape2D = area.shape_owner_get_shape(owner_id, i)
				if shape == null:
					continue
				if used == _contacts.size():
					_contacts.append(Contact.new())
				var contact: Contact = _contacts[used] # 重填原生快照的全部字段后才进入桶。
				used += 1
				contact.target = zombie
				contact.area = area
				contact.shape = shape
				contact.pose = pose
				contact.bounds = pose * shape.get_rect()
				var left: int = floori(contact.bounds.position.x / BUCKET)
				contact.first_bucket = left
				var right: int = floori(contact.bounds.end.x / BUCKET)
				for x: int in range(left, right + 1):
					var key := Vector2i(zombie.lane, x)
					if not _buckets.has(key):
						_buckets[key] = []
					_buckets[key].append(contact)
	_contacts.resize(used) # 清空上次多出的记录及其 Resource 引用。

## 原生 Area2D 在物理步边界报告重叠；采用同一离散位置及真实 Shape2D。
## 多目标同时接触返回原生回退标记，避免猜测引擎重叠顺序。
func query(position: Vector2, lane: int, states: int) -> int:
	var pose: Transform2D = _frame_pose
	pose.origin += position
	var bounds := Rect2(_frame_bounds.position + position, _frame_bounds.size)
	var left: int = floori(bounds.position.x / BUCKET)
	var right: int = floori(bounds.end.x / BUCKET)
	var chosen: Zombie000Base = null
	for x: int in range(left, right + 1):
		var key := Vector2i(lane, x)
		if not _buckets.has(key):
			continue
		var contacts: Array = _buckets[key]
		for contact: Contact in contacts:
			# 同一连续形状已在首个相交桶按原顺序检查过；无回调的查询不需重复碰撞。
			if x > left and x > contact.first_bucket:
				continue
			if not bounds.intersects(contact.bounds, true):
				continue
			var zombie: Zombie000Base = contact.target
			if zombie == chosen or not is_instance_valid(zombie) or zombie.lane != lane or (zombie.curr_be_attack_status & states) == 0:
				continue
			if not is_instance_valid(contact.area) or not contact.area.monitorable or (contact.area.collision_layer & 512) == 0:
				continue
			if not _shape.collide(pose, contact.shape, contact.pose) or not _eligible(zombie):
				continue
			if chosen != null:
				return -1
			chosen = zombie
	return 0 if chosen == null else chosen.get_instance_id()

static func _eligible(zombie: Zombie000Base) -> bool:
	return is_instance_valid(zombie) and not zombie.is_death and not zombie.is_hypno and not zombie.is_queued_for_deletion() \
		and not zombie.retiring_from_battle and is_instance_valid(zombie.hurt_box_component) and zombie.hurt_box_component.can_be_hit()
