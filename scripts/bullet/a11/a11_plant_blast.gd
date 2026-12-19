## A11 的横向三格结算，以植物的正式占位为准。
extends RefCounted

## 单次爆炸的基础伤害，由原生植物防御管线处理。
const DAMAGE := 1200
## 命中格前方参与结算的逻辑列数。
const FORWARD_CELLS := 2

## 伤害结算前保存的世界格子，不引用可能被摧毁的节点。
class Footprint:
	## 首格、前方第一格和第二格的实际矩形，遇到空档时跳过。
	var tiles: Array[Rect2] = []
	## 实际最前方的种植边缘，单位为世界 X。
	var forward_x: float


## 返回 [param plant] 在 [param board] 的 [param lane] 被 [param contact_x] 触及的占位。
## 多格植物从接触侧计算起爆格，普通植物取自身实际种植点。
static func impact_cell(board: BoardRuntime, plant: Plant000Base, lane: int, contact_x: float) -> PlantCell:
	if not is_instance_valid(plant) or not plant.is_inside_tree() or plant.is_queued_for_deletion() \
			or plant.is_death or plant.battle_hidden_from_zombies or plant.lane != lane \
			or not plant.hurt_box_component.is_enabling:
		return null
	var nearest: PlantCell # 接触点附近最近的有效占位。
	var distance := INF # 横坐标与占位中心的最短距离，单位为世界像素。
	for cell: PlantCell in plant.battle_placement_cells: # 多格占位使用当前平台的世界坐标。
		if not _active_cell(board, cell, lane):
			continue
		var offset: float = absf(cell.get_global_rect().get_center().x - contact_x) # 以接触侧区分多格植物。
		if offset < distance:
			nearest = cell
			distance = offset
	if nearest != null:
		return nearest
	return plant.plant_cell if _active_cell(board, plant.plant_cell, lane) else null


## 从 [param hit] 沿 [param direction]（-1 向左，1 向右）取三列并结算。
## 缺失格消耗对应列距；[param missile_id] 和 [param launcher] 交给原生爆炸归因。
## 返回结算前保存的实际受击格和最前方世界 X。
static func resolve(board: BoardRuntime, hit: PlantCell, direction: int, missile_id: int,
		launcher: Character000Base,damage: int=DAMAGE) -> Footprint:
	var lane: int = hit.combat_lane # 当前实际进攻行，平台换行后按命中时处理。
	var areas: Array[Area2D] = [] # 快照中只包含三格的真实植物受击区。
	var bounds: Rect2 = hit.get_global_rect() # 即使后续格缺失也保留本格前缘。
	var result := Footprint.new() # 表现和实际伤害消费同一份格子。
	var snapshot: Array = [[], [], []] # 以命中格为起点排序，反向发射也保持向前递进。
	for cell: PlantCell in board.row_cells(lane): # 投影后的行包含已移动至同路的相邻平台。
		var offset: int = (cell.row_col.y - hit.row_col.y) * direction # 缺失列仍消耗对应格距。
		if offset < 0 or offset > FORWARD_CELLS or (offset == 0 and cell != hit) or not _active_cell(board, cell, lane):
			continue
		bounds = bounds.merge(cell.get_global_rect())
		snapshot[offset].append(cell.get_global_rect())
		for plant: Plant000Base in cell.living_plants(): # 覆盖保护壳、承托和多格植物。
			areas.append(plant.hurt_box_component.hurt_box_real)
	# 按真实植株去重，保留项目通用的爆炸防御与反伤归因。
	CombatExplosion.resolve_targets(areas, missile_id, lane, -1, false,damage,false,false,launcher)
	for column: Array in snapshot: # 浮台投影重叠时也保存同列所有实际受击面。
		for tile: Rect2 in column: # 使用爆炸前的世界位姿。
			result.tiles.append(tile)
	result.forward_x = bounds.end.x if direction > 0 else bounds.position.x
	return result


## 确认 [param cell] 仍是 [param board] 的有效地块，且当前属于 [param lane]。
static func _active_cell(board: BoardRuntime, cell: PlantCell, lane: int) -> bool:
	return is_instance_valid(cell) and cell.is_visible_in_tree() and cell.combat_lane == lane \
		and board.cell_by_id(cell.cell_id) == cell
