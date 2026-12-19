## 有限穿透、逐目标去重的原生轴对齐矩形弹体执行器。几何查询独立，伤害仍走原生弹体事务。
extends RefCounted
const TorchContact = preload("res://scripts/adventure/research/torchwood_flight_contact.gd")

## 当前弹体独享的矩形扫掠资源。
var _query: BloomerangFlightQuery
## 场景原始受击形状；世界位移时继续读取真实中心偏移。
var _collider: CollisionShape2D

## [param collider] 为弹种已经完成尺寸初始化的原生矩形。
func _init(collider: CollisionShape2D) -> void:
	_collider = collider
	_query = BloomerangFlightQuery.new((collider.global_transform * collider.shape.get_rect()).size)

## 从 [param start] 到 [param finish] 扫掠 [param projectile] 的原始矩形。
## [param locked_area] 的实时几何与物理广查合并去重。返回弹体是否完成本步且仍可飞行。
func advance(projectile: Bullet000NormBase, start: Vector2, finish: Vector2, locked_area: Area2D = null) -> bool:
	# 该执行器按有限穿透预算重查剩余路径；无上限弹种应使用自己的接触策略。
	assert(projectile.unique_target_hits and projectile.max_attack_num >= 0)
	if not projectile._native_contact_open() or not projectile.is_attack_active():
		return false
	var obstacle: Vector2 = projectile.first_board_projectile_obstacle(start, finish) # 同时包括临时屏障与固定轮廓。
	var endpoint: Vector2 = obstacle if obstacle.is_finite() else finish # 障碍之后不存在有效飞行。
	if obstacle.is_finite() and obstacle.is_equal_approx(start):
		projectile.finish_at_board_projectile_obstacle(obstacle)
		return false
	var offset: Vector2 = _collider.global_position - projectile.global_position # 场景形状中心相对弹根的实际偏移。
	var mask: int = projectile.area_2d_attack.collision_mask # 继续使用原生目标层。
	var accept: Callable = _accept_contact.bind(projectile) # 窄查与逐击结算共用即时资格。
	var cursor: Vector2 = start # 已实际走完的路径不再参与后续命中。
	var remaining: int = projectile.max_attack_num - projectile.curr_attack_num # 本步最多消费剩余的有限穿透次数。
	for _contact_index: int in range(remaining): # 每次命中可能同步改变受击框，重新读取剩余路径。
		var contacts: Array[Dictionary] = _query.contacts(projectile, cursor + offset, endpoint + offset,
			mask, projectile._promotion_hit_ids, accept, locked_area if is_instance_valid(locked_area) else null)
		var consumed: bool = false # 本轮只有真正登记的接触才消耗次数。
		for contact: Dictionary in contacts: # 已按形状边缘的真实接触先后排序。
			var reference: Variant = contact.area # 此前的同步结算可能销毁候选。
			if not is_instance_valid(reference) or not _accept_contact(reference, projectile):
				continue
			var fraction: float = float(contact.fraction) # 本段首次接触比例。
			if obstacle.is_finite() and fraction >= 1.0:
				break # 同位置优先环境屏障。
			var at: Vector2 = cursor.lerp(endpoint, fraction) # 本次命中位置，供原伤害及分裂读取。
			var previous: int = projectile.curr_attack_num # 仅原生事务成功登记才向前推进。
			var ladder_id: int = reference.owner.get_instance_id() if reference.owner is Ladder else 0 # 梯子不经过角色去重入口。
			if TorchContact.consume_native(projectile, cursor, at):
				return false
			projectile.global_position = at
			projectile._on_area_2d_attack_area_entered(reference)
			if not projectile._native_contact_open() or not projectile.is_attack_active():
				return false
			if projectile.curr_attack_num > previous:
				if ladder_id != 0:
					projectile.exclude_contact(ladder_id) # 本颗种子不连续重复扣同一架梯子的耐久。
				cursor = at
				consumed = true
				break
		if not consumed:
			break # 纯几何查询不引起战场回调，空场不重复核验来源。
	if TorchContact.consume_native(projectile, cursor, endpoint, obstacle.is_finite()):
		return false
	projectile.global_position = endpoint
	if obstacle.is_finite():
		projectile.finish_at_board_projectile_obstacle(obstacle)
		return false
	return true

## [param area] 必须在本弹真实受击层上，且通过 [param projectile] 的即时资格。
func _accept_contact(area: Area2D, projectile: Bullet000NormBase) -> bool:
	if not is_instance_valid(area) or not area.monitorable or area.is_queued_for_deletion() \
			or (area.collision_layer & projectile.area_2d_attack.collision_mask) == 0:
		return false
	var owner_node: Node = area.owner # 原生梯子和角色拥有不同的结算入口。
	if owner_node is Ladder:
		return projectile.bullet_camp == CharacterRegistry.CharacterType.Plant \
			and not owner_node.is_queued_for_deletion() and owner_node.max_hp > 0 \
			and not projectile._promotion_hit_ids.has(owner_node.get_instance_id()) \
			and (not projectile.is_activate_lane or projectile.lane == owner_node.lane)
	return projectile._can_attack_character(owner_node as Character000Base)
