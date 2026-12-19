## Native spatial queries for either combat camp, sharing the existing board and row index.
extends RefCounted

const Relations = preload("res://scripts/battle/combat_relations.gd")

## Relation, lifecycle, hit geometry and status are distinct from the weapon's reach/aim rule.
static func eligible(target: Character000Base, side: int, source_id: int, exclude_boss: bool,
		plant_states: int, zombie_states: int, allow_hidden: bool = false) -> bool:
	if not is_instance_valid(target) or target.is_death or target.is_queued_for_deletion() \
			or not target.is_inside_tree() or not target.phase_allows_hit() \
			or not Relations.allows(side, target, Relations.Policy.HOSTILE_ONLY, source_id, exclude_boss) \
			or not is_instance_valid(target.hurt_box_component) or not target.hurt_box_component.can_be_hit():
		return false
	if target is Plant000Base:
		return (allow_hidden or not target.battle_hidden_from_zombies) \
			and (target.curr_be_attack_status & plant_states) != 0
	if target is Zombie000Base:
		return not target.retiring_from_battle and (target.curr_be_attack_status & zombie_states) != 0
	return false # This query is for native plant/zombie weapons, not structure or boss skills.

static func in_row(game: MainGameManager, row: int, side: int, source_id: int = 0,
		exclude_boss: bool = true, plant_states: int = 15, zombie_states: int = 11,
		allow_hidden: bool = false) -> Array[Character000Base]:
	var result: Array[Character000Base] = []
	if not is_instance_valid(game) or game.board == null or not is_instance_valid(game.zombie_manager) \
			or not game.zombie_manager.is_lane_open(row):
		return result
	if side == Relations.Side.HOSTILE:
		var seen: Dictionary[int, bool] = {}
		for cell: PlantCell in game.board.row_cells(row):
			for plant: Plant000Base in cell.living_plants():
				if eligible(plant, side, source_id, exclude_boss, plant_states, zombie_states, allow_hidden):
					var id: int = plant.get_instance_id()
					if not seen.has(id):
						seen[id] = true
						result.append(plant)
	for target: Character000Base in game.plant_target_query.row_actors(game, row):
		if eligible(target, side, source_id, exclude_boss, plant_states, zombie_states, allow_hidden):
			result.append(target)
	return result

## Grid footprints follow current projected combat rows, not original grid coordinates.
## A multi-row actor is included only once and only when its real hurt shape intersects the footprint.
static func areas_in_cells(game: MainGameManager, cells: Array[PlantCell], side: int,
		source_id: int = 0, exclude_boss: bool = true) -> Array[Area2D]:
	var result: Array[Area2D] = []
	var rows: Dictionary[int, bool] = {}
	var seen: Dictionary[int, bool] = {}
	for cell: PlantCell in cells:
		if not is_instance_valid(cell) or cell.is_queued_for_deletion():
			continue
		rows[cell.combat_lane] = true
		if side == Relations.Side.HOSTILE:
			for plant: Plant000Base in cell.living_plants():
				if eligible(plant, side, source_id, exclude_boss, 15, 11, true):
					var id: int = plant.get_instance_id()
					if not seen.has(id):
						seen[id] = true
						result.append(plant.hurt_box_component.hurt_box_real)
	for row: int in rows:
		for target: Character000Base in game.plant_target_query.row_actors(game, row):
			if not eligible(target, side, source_id, exclude_boss, 15, 11, true):
				continue
			var id: int = target.get_instance_id()
			if not seen.has(id) and CombatExplosion.overlaps_grid_hurtbox(target, cells, true):
				seen[id] = true
				result.append(target.hurt_box_component.hurt_box_real)
	return result
