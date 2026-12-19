## Permanent, instance-owned dance state. Uses the native lane transaction.
extends Node

const PERIOD := 2.0
var elapsed := 0.0

static func apply(actor: Zombie000Base) -> void:
	if not is_instance_valid(actor) or actor.is_death or actor.is_queued_for_deletion() or actor.is_show:
		return
	if actor.has_node("UrbanDanceStatus"):
		return
	var status := new()
	status.name = "UrbanDanceStatus"
	actor.add_child(status)

func _physics_process(delta: float) -> void:
	var actor := get_parent() as Zombie000Base
	if not is_instance_valid(actor) or actor.is_death or actor.retiring_from_battle:
		queue_free()
		return
	var game: MainGameManager = Global.main_game
	if not is_instance_valid(game) or not game.is_ancestor_of(actor) or not game.zombie_manager.is_game_running():
		return
	if not actor.phase_allows_attack():
		return
	elapsed += delta
	if elapsed < PERIOD:
		return
	elapsed = fmod(elapsed, PERIOD)
	if actor.is_action_suspended() or actor.is_body_up_from_ground or actor.move_component.is_forced_moving():
		return
	var choices: Array[int] = []
	for row: int in [actor.lane - 1, actor.lane + 1]:
		if game.zombie_manager.is_lane_open(row) and game.zombie_manager.all_zombie_rows[row].zombie_row_type == actor.curr_zombie_row_type:
			choices.append(row)
	if not choices.is_empty():
		actor.try_shift_to_lane(choices.pick_random(), 0.42)
