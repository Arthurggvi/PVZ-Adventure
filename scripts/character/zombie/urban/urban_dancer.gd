extends Zombie010Dancer

const Art = preload("res://scripts/character/zombie/urban/urban_visual_fx.gd")
const DOWN_TIME := 5.0
var _revival_used := false
var _down := false
var _recovery: Timer
const RECOVERY_CLIP := preload("res://animation/character/zombie/urban/urban_dancer_recovery.tres")
static var _recovery_library: AnimationLibrary

func prepare_variant_birth() -> void:
	if _variant_birth_prepared:
		return
	super.prepare_variant_birth()
	var stages := get_node("HpStageChangeComponent") as HpStageChangeComponent
	stages.boundary_value_hp = [0]
	stages.body_change.clear()
	stages.body_change.append(null)

func ready_norm() -> void:
	super.ready_norm()
	# Recovery posture itself marks this local immunity. Do not cover the
	# white-shirt silhouette in the generic solid red status color.
	body.show_damage_immunity_tint = false
	signal_character_death.connect(body.cancel_ground_rise)
	# No permanent lost limbs during the first life: the native death stage
	# is reserved for true death, and the same actor stands back up.
	hp_component.death_hp = 0
	hp_component.combat_body_filter = _intercept_body_loss
	_recovery = Timer.new()
	_recovery.one_shot = true
	_recovery.process_callback = Timer.TIMER_PROCESS_PHYSICS
	_recovery.timeout.connect(_stand_up)
	add_child(_recovery)
	if _recovery_library == null:
		_recovery_library = AnimationLibrary.new()
		_recovery_library.add_animation(&"recovery", RECOVERY_CLIP)
	animation_player.add_animation_library(&"urban", _recovery_library)
	set_process(false)

## Called by the original dancer entry state. The same action-time lease
## now descends onto the metal deck rather than digging out of a lawn.
func zombie_appear_from_ground():
	is_body_up_from_ground = true
	await body.zombie_body_up_from_ground(SUMMON_RISE_SECONDS, true)
	if not is_inside_tree():
		return
	is_body_up_from_ground = false
	if not is_death and not _down:
		Art.flash(self, Vector2(0.0, -6.0), Color(0.68, 0.90, 1.0), 0.48)

func _intercept_body_loss(amount: int, _scope: CombatHitScope, _receipt: Variant) -> int:
	if _down:
		return 0
	if _revival_used or amount <= 0 or amount < hp_component.curr_hp:
		return amount
	_revival_used = true
	_down = true
	body.cancel_ground_rise()
	hp_component.combat_minimum_hp = 1
	# HP routing remains authoritative; do not publish death or recreate the actor.
	hp_component.set_immunity_source(get_instance_id(), true)
	move_component.update_move_factor(true, MoveComponent.E_MoveFactor.UrbanRecovery)
	attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.UrbanRecovery)
	# Single native AnimationPlayer, with recovery sampled from the
	# authoritative combat timer, so crowd-control cannot desynchronize the rise.
	state_machine.begin_visual_override(&"urban/recovery")
	_recovery.start(DOWN_TIME)
	set_process(true)
	return maxi(0, hp_component.curr_hp - 1)

func _stand_up() -> void:
	if is_death or is_queued_for_deletion():
		return
	hp_component.heal(hp_component.max_hp - hp_component.curr_hp)
	hp_component.combat_minimum_hp = 0
	hp_component.set_immunity_source(get_instance_id(), false)
	animation_player.seek(DOWN_TIME, true)
	set_process(false)
	_down = false
	state_machine.end_visual_override()
	move_component.update_move_factor(false, MoveComponent.E_MoveFactor.UrbanRecovery)
	attack_component.enable_component(ComponentNormBase.E_IsEnableFactor.UrbanRecovery)

func _process(_delta: float) -> void:
	if not _down or is_death or is_queued_for_deletion():
		set_process(false)
		return
	animation_player.seek(clampf(DOWN_TIME - _recovery.time_left, 0.0, DOWN_TIME), true)

func is_action_suspended() -> bool:
	return _down or super.is_action_suspended()

func can_receive_control_effects() -> bool:
	return not _down and super.can_receive_control_effects()
