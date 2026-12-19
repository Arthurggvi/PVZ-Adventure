## 全行射程的权威边界；索敌使用当前可受击的行名册，弹体及喷雾使用同一战场右界。
extends RefCounted

## 只读当前战场与来源格；不创建检测节点，不需要周期改写碰撞资源。
static func right_limit(game: MainGameManager, plant: Plant000Base) -> float:
	if not is_instance_valid(game) or game.board == null or not is_instance_valid(plant):
		return 0.0
	var edge: float = (plant.get_canvas_transform().affine_inverse() * plant.get_viewport_rect()).end.x
	if plant.lane >= 0 and plant.lane < game.board.lanes.size():
		edge = maxf(edge, game.to_global(game.board.lanes[plant.lane].spawn_position).x)
	if is_instance_valid(plant.plant_cell):
		edge += maxf(1.0, game.board.local_pitch(plant.plant_cell).x)
	return edge
