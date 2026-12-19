## 原版毁灭菇首爆的真实圆形查询与独立七乘七梯子清理。
extends RefCounted

## 爆炸时立即查询当前变换，避免物理监听缓存漏掉刚入场的目标。
static func areas(bomb: BombComponentNorm) -> Array[Area2D]:
	var collider := bomb.area_2d_bomb.get_node(^"CollisionShape2D") as CollisionShape2D
	var hits := CombatExplosion.query_collider(collider, bomb.area_2d_bomb.collision_mask)
	var result: Array[Area2D] = []
	for area: Area2D in hits:
		# 梯子按逻辑格清理，不与圆形僵尸范围耦合。
		if not area.owner is Ladder:
			result.append(area)
	return result

## 原版梯子以种植点为中心覆盖七行七列；遵守真实棋盘空洞。
static func clear_ladders(origin: PlantCell) -> void:
	if not is_instance_valid(origin) or origin.board == null:
		return
	for cell: PlantCell in origin.board.cells():
		if not is_instance_valid(cell) or not is_instance_valid(cell.ladder):
			continue
		if absi(cell.row_col.x - origin.row_col.x) <= 3 and absi(cell.row_col.y - origin.row_col.y) <= 3:
			cell.ladder.ladder_death()
