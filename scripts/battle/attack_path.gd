## 连续空间攻击的公共裁切入口，复用棋盘固定/临时轮廓与真实实体坡面。
extends RefCounted
class_name AttackPath

## [param start] 至 [param finish] 为真实世界线段；[param lane] 为逻辑行，负值查询全部行。
## [param mask] 为攻击交互属性；[param include_roof] 保留旧屋顶弹道合同。
## 返回真实首个阻挡点；无碰撞返回 INF，包括终点碰撞也不混淆。
static func first_contact(game: MainGameManager, start: Vector2, finish: Vector2, lane: int,
		mask: int, include_roof: bool = false) -> Vector2:
	if not is_instance_valid(game) or game.board == null:
		return Vector2.INF
	var first: Vector2 = game.board.first_attack_obstacle(start, finish, mask) # 固定与临时屏障同一查询。
	if not is_instance_valid(game.main_game_slope):
		return first
	var end: Vector2 = first if first.is_finite() else finish # 最近已知障碍截短后续查询。
	if lane >= 0:
		var terrain: Vector2 = game.main_game_slope.first_terrain_contact(start, end, lane, include_roof)
		return terrain if terrain.is_finite() else first
	for row: int in game.board.lanes.size(): # 跨行按实际物理路径逐行裁切。
		var terrain: Vector2 = game.main_game_slope.first_terrain_contact(start, end, row, include_roof)
		if terrain.is_finite():
			end = terrain
			first = terrain
	return first

## [param start]、[param finish]、[param lane]、[param mask]、[param include_roof] 同首接触查询。
## 索敌和范围传播使用可达终点；飞行执行则使用首接触区分是否应退场。
static func end_at(game: MainGameManager, start: Vector2, finish: Vector2, lane: int,
		mask: int, include_roof: bool = false) -> Vector2:
	var contact: Vector2 = first_contact(game, start, finish, lane, mask, include_roof)
	return contact if contact.is_finite() else finish
