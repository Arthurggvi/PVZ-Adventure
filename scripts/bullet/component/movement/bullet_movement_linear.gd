extends BulletMovementBase
class_name BulletMovementLinear
const Umbrella = preload("res://scripts/adventure/research/umbrella_reflection.gd")
const TorchContact = preload("res://scripts/adventure/research/torchwood_flight_contact.gd")
## 子弹移动组件 线性

## 根节点用 [param delta] 推进一物理步。撞到固定障碍时在交点结束弹体并返回 false。
func physics_process_bullet_move(delta: float) -> bool:
	return advance(bullet, delta)

## [param bullet] 为本次真实弹体；算法与有节点的旧组件共用，不保存逐弹移动状态。
static func advance(bullet: Bullet000Base, delta: float) -> bool:
	var destination: Vector2 = bullet.position + bullet.direction * bullet.speed * delta # 父节点局部的计划终点。
	var game: MainGameManager = Global.main_game # 战场持有固定几何，空配置走原本的移动。
	var projectile: Bullet000NormBase = bullet as Bullet000NormBase # 支持固定障碍退场协议的弹体。
	# 无几何障碍及反射者时直接推进原生坐标；避免密集直射弹逐颗构造空查询。
	if projectile == null or not is_instance_valid(game) or game.board == null:
		bullet.position = destination
		return true
	projectile.begin_native_motion()
	var has_obstacles: bool = game.board.has_linear_projectile_obstacles()
	# 所有实际经过实体坡面的攻击使用同一个连续裁切入口。
	var has_slope: bool = is_instance_valid(game.main_game_slope) and not game.main_game_slope.all_slopes.is_empty()
	var physical: bool = projectile.is_physical_projectile() # 反射与点火共用当前攻击类型。
	var can_reflect: bool = physical and not projectile.umbrella_reflected and projectile.get_tree().has_group(Umbrella.GROUP)
	var geometry := game.board.torchwood_geometry # 仍在每步读取，种植后立即生效。
	var can_torch: bool = geometry != null and TorchContact.can_contact_index(projectile, geometry, physical) # 已确认弹体、战场和棋盘有效。
	if not has_obstacles and not can_reflect and not has_slope and not can_torch:
		bullet.position = destination
		return true
	var finish: Vector2 = _world_endpoint(projectile, destination)
	# 反弹只接收向左进入保护伞的世界线段。向前或竖直飞行时，仍可先用火焰范围排除远处弹体。
	# 与 Umbrella.contact 使用同一世界终点，保留镜像、旋转父项和反向发射。
	var approaching := can_reflect and finish.x < projectile.global_position.x # 本步可能与保护伞正面相交。
	if approaching:
		var lane: int = projectile.lane if projectile.is_activate_lane else -1
		var hit: Dictionary = Umbrella.contact(game, projectile.global_position, finish, lane)
		if not hit.is_empty() and Umbrella.clear_path(game,projectile.global_position,hit.point,projectile.obstacle_mask(),lane):
			if TorchContact.consume_ordered_native(projectile, projectile.global_position, hit.point, true):
				return false
			if Umbrella.reflect(projectile,hit.guard,hit.point):
				return true
	if has_obstacles or has_slope:
		var contact: Vector2 = projectile.first_board_projectile_obstacle(projectile.global_position, finish) # 同一地形与轮廓查询。
		if contact.is_finite():
			if TorchContact.consume_ordered_native(projectile, projectile.global_position, contact, true):
				return false
			projectile.finish_at_board_projectile_obstacle(contact)
			return false
	if can_torch and (has_obstacles or has_slope or approaching \
			or TorchContact.near_torch(projectile, finish, geometry)) \
			and TorchContact.consume_ordered_native(projectile, projectile.global_position, finish):
		return false
	bullet.position = destination
	return true

## [param projectile] 弹体、[param destination] 父项局部终点；换算到障碍排查所在的世界坐标。
static func _world_endpoint(projectile: Node2D, destination: Vector2) -> Vector2:
	var parent: CanvasItem = projectile.get_parent() as CanvasItem # 顶层弹体不继承父项变换。
	return destination if projectile.top_level or parent == null else parent.get_global_transform() * destination
