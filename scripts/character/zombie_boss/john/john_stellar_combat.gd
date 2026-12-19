## Stellar contact: one native action, one plant receipt, shared by normal and cinematic branches.
extends RefCounted

const Context = preload("res://scripts/character/zombie_boss/john/john_combat_context.gd")
const StellarHit = preload("res://scripts/character/zombie_boss/john/john_stellar_hit.gd")
## Cross-lane contact only burns; 6 seconds uses the existing capped half-second DOT.
const CROSS_LANE_BURN_SECONDS: float = 6.0

var _context: Context
var _presentation: Node2D
var _lane: int = -1
var _scope: CombatHitScope
var _previous: Dictionary[int, Vector2] = {}
var _visited: Dictionary = {}
var _consumed: Dictionary[int, bool] = {}
var _front: float = INF
var hit_count: int = 0

## Capture the firing lane once. Cinematic branches share the same receipt ledger.
func begin(context: Context, presentation: Node2D = null) -> void:
	stop()
	_context = context
	_presentation = presentation
	_lane = context.boss.lane
	_scope = StellarHit.scope(context.boss)

## Ordinary action: sample the actual shader sphere, including the release origin on skipped frames.
func sample() -> void:
	if _context == null or not _context.is_active() or not is_instance_valid(_presentation):
		return
	var effect: Node2D = _presentation.get("_fx") as Node2D
	if not is_instance_valid(effect) or not effect.visible:
		return
	var orb: Vector2 = effect.get("orb")
	var local_radius: float = float(effect.get("radius"))
	var radius: float = local_radius * absf(effect.global_scale.x)
	if not _previous.has(0):
		var hand: Vector2 = _presentation.get("_release_hand")
		var origin: Vector2 = hand - Vector2(sqrt(local_radius * local_radius * (1.0 - 0.38 * 0.38)) + 1.25, local_radius * 0.38)
		_previous[0] = effect.to_global(origin)
	sweep(0, effect.to_global(orb), radius, true)

## True two-dimensional swept sphere for cross-lane contact.
## Ordinary stars retain the original full firing-lane wave; cinematic stars retain actual branch geometry.
func sweep(index: int, center: Vector2, radius: float, project_main_lane: bool = false) -> void:
	var context: Context = _context
	if context == null or not context.is_active() or radius <= 0.0 or not center.is_finite():
		return
	var previous: Vector2 = _previous.get(index, center)
	_previous[index] = center
	var visited: Dictionary = _visited.get(index, {})
	_visited[index] = visited
	if project_main_lane:
		_front = minf(_front, minf(previous.x, center.x) - radius)
	var candidates: Array[PlantCell] = []
	for cell: PlantCell in context.game.board.cells():
		if not is_instance_valid(cell) or visited.has(cell.get_instance_id()):
			continue
		var foot: Vector2 = cell.get_spawn_global_position()
		var contact: bool = foot.x >= _front if project_main_lane and cell.combat_lane == _lane else swept_contact(foot + Vector2(0, -25), previous, center, radius)
		if contact:
			visited[cell.get_instance_id()] = true
			candidates.append(cell)
	for plant: Plant000Base in context.plants(candidates):
		if not context.is_active():
			return
		var id: int = plant.get_instance_id()
		if _consumed.has(id):
			continue
		_consumed[id] = true
		hit_count += 1
		if plant.lane == _lane:
			StellarHit.kill(context, plant, _scope)
		else:
			AdventurePlantNegativeEffects.apply(plant, AdventurePlantNegativeEffects.Kind.BURN, context.boss.get_instance_id(), CROSS_LANE_BURN_SECONDS)

## Includes stationary first frames and the entire traveled segment at low FPS.
static func swept_contact(point: Vector2, start: Vector2, finish: Vector2, radius: float) -> bool:
	var closest: Vector2 = start if start.is_equal_approx(finish) else Geometry2D.get_closest_point_to_segment(point, start, finish)
	return point.distance_squared_to(closest) <= radius * radius

func branch_count() -> int:
	return _previous.size()

func stop() -> void:
	_context = null
	_presentation = null
	_lane = -1
	_scope = null
	_previous.clear()
	_visited.clear()
	_consumed.clear()
	_front = INF
	hit_count = 0
