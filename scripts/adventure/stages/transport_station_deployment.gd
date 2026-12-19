## Stage-event transport placement. Uses the same native station factory as Sky Duke.
## Does not call the boss, consume natural wave counts or change transport cargo behavior.
extends RefCounted

const COLUMN_DELAY: float = 0.22
const ROW_DELAY: float = 0.44

## Convert a signed one-based coordinate to a zero-based board index.
static func resolve_index(index: int, size: int) -> int:
	if index == 0:
		return -1
	return index - 1 if index > 0 else size + index

## The logical column supplies X/pitch; the combat row supplies fixed Y even when suspended above a gap.
static func deploy(game: MainGameManager, event: StageEventDefinition) -> int:
	var manager: ZombieManager = game.zombie_manager
	var board: BoardRuntime = game.board
	if board == null or not manager.is_game_running():
		return 0
	var references: Dictionary = {}
	for cell: PlantCell in board.cells():
		if cell.is_visible_in_tree() and board.cell_by_id(cell.cell_id) == cell and not references.has(cell.row_col.y):
			references[cell.row_col.y] = cell
	var count: int = 0
	var seen: Dictionary = {}
	for index: int in event.action_transport_stations.size():
		var station: Vector2i = event.action_transport_stations[index]
		var lane: int = resolve_index(station.x, manager.all_zombie_rows.size())
		var column: int = resolve_index(station.y, board.extent.y)
		var resolved := Vector2i(lane, column)
		var reference: PlantCell = references.get(column)
		if seen.has(resolved) or reference == null or not manager.is_lane_open(lane):
			continue
		seen[resolved] = true
		var delay: float = float(floori(float(index) / 2.0)) * COLUMN_DELAY + float(index % 2) * ROW_DELAY
		if manager.create_skill_transport_airship(lane, reference.get_global_rect().get_center().x,
				board.local_pitch(reference).x, delay, event.action_tier_id) != null:
			count += 1
	return count
