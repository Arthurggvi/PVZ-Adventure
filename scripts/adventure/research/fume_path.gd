## 大喷菇的普通喷雾及持续脉冲共用传播几何，绝不将喷雾伪装成实体子弹。
extends RefCounted

const Query = preload("res://scripts/battle/plant_target_query.gd")
## 喷雾可穿透目标及子弹屏障，仅受地形阻挡。
const MASK: int = AttackInteraction.TERRAIN

## 读取有限射程的实际终点；负射程表示整行，边界取当前棋盘和视口。
static func endpoint(game: MainGameManager, mouth: Vector2, row: int, facing: float, reach: float) -> Vector2:
	var distance: float = reach # 非负为炮口至传播末端的世界像素。
	if reach < 0.0:
		var view: Rect2 = game.get_canvas_transform().affine_inverse() * game.get_viewport_rect()
		var edge: float = view.end.x if facing > 0.0 else view.position.x
		if row >= 0 and row < game.board.lanes.size() and facing > 0.0:
			edge = maxf(edge, game.to_global(game.board.lanes[row].spawn_position).x)
		distance = maxf(0.0, (edge - mouth.x) * facing)
	return AttackPath.end_at(game, mouth, mouth + Vector2(facing * distance, 0.0), row, MASK)

## 有限喷射的碰撞前缘允许延伸一个半径，但延伸段同样必须接受地形裁切。
static func contact_reach(reach: float, radius: float) -> float:
	return reach + radius if reach >= 0.0 else reach

## 从实际炮口与接触半径建立同一候选区；受地形截断时绝不扩展至地形后方。
static func targets(game: MainGameManager, row: int, mouth: Vector2, facing: float,
		reach: float, radius: float, states: int) -> Array[Character000Base]:
	var stop: Vector2 = endpoint(game, mouth, row, facing, contact_reach(reach, radius)) # 连同碰撞前缘一起裁切。
	var distance: float = maxf(0.0, (stop.x - mouth.x) * facing)
	if distance <= 0.0:
		return []
	var extent: float = distance + radius
	return game.plant_target_query.lane_targets(game, row, mouth.x - facing * radius, facing, states, extent)
