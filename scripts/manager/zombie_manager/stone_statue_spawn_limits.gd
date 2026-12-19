## Snapshot of the living hostile statues, evaluated only when spawning one.
extends RefCounted

var _live_cap: int
var _lane_cap: int
var _total: int = 0
var _lane_counts: Dictionary[int, int] = {}

func _init(enemies: Array, live_cap: int, lane_cap: int) -> void:
	_live_cap = live_cap
	_lane_cap = lane_cap
	if live_cap <= 0 and lane_cap <= 0:
		return
	for enemy: Variant in enemies:
		if is_instance_valid(enemy) and enemy is ZombieStoneStatue and not enemy.is_death \
				and not enemy.is_hypno and not enemy.is_queued_for_deletion():
			_total += 1
			_lane_counts[enemy.lane] = _lane_counts.get(enemy.lane, 0) + 1

func is_full() -> bool:
	return _live_cap > 0 and _total >= _live_cap

func allows_lane(lane: int) -> bool:
	return not is_full() and (_lane_cap <= 0 or _lane_counts.get(lane, 0) < _lane_cap)
