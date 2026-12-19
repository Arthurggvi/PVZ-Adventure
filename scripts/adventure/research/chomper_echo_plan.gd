## 四转大嘴花的真实同步咬合位置及命中查询。起手不创建任何残影或攻击实例。
extends RefCounted

static func cells(plant: Plant000Base) -> Array[PlantCell]:
	var result: Array[PlantCell] = []
	if not is_instance_valid(plant) or not is_instance_valid(plant.plant_cell):
		return result
	var board: BoardRuntime = plant.plant_cell.board
	if board == null:
		return result
	for lane: int in [plant.lane-1,plant.lane+1]:
		var nearest: PlantCell
		var distance: float = INF
		for cell: PlantCell in board.row_cells(lane):
			if cell.row_col.y != plant.plant_cell.row_col.y or not cell.is_visible_in_tree() \
					or not CharacterSkillTargetQuery.is_live_grid_cell(board,cell):
				continue
			var gap: float = absf(cell.get_spawn_global_position().x-plant.global_position.x)
			if gap < distance:
				nearest = cell
				distance = gap
		if nearest != null:
			result.append(nearest)
	return result

## 查询真实空间形状，不能以相邻整行作为咬合范围。
static func target(plant: Plant000Base, detect: DetectComponent, cell: PlantCell) -> Character000Base:
	if not is_instance_valid(plant.plant_cell) or not is_instance_valid(cell) or not detect.is_enabling:
		return null
	if not CharacterSkillTargetQuery.is_live_grid_cell(plant.plant_cell.board,cell):
		return null
	var collider := detect.get_node_or_null("Area2D/CollisionShape2D") as CollisionShape2D
	if collider == null or collider.disabled or collider.shape == null:
		return null
	var pose: Transform2D = collider.global_transform
	pose.origin += cell.get_spawn_global_position()-plant.plant_cell.get_spawn_global_position()
	var areas: Array[Area2D] = CombatExplosion.query_shape(plant.get_world_2d().direct_space_state,
		collider.shape,pose,detect.curr_collision_lay,true)
	var best: Character000Base
	for candidate: Character000Base in CombatExplosion.plant_blast_targets(areas,cell.combat_lane,0,detect.can_attack_zombie_status):
		if not DetectComponent.ActiveQuery.eligible(candidate,detect.can_attack_zombie_status):
			continue
		if best == null or candidate.hurt_box_component.global_position.x < best.hurt_box_component.global_position.x:
			best = candidate
	return best
