## An immobile, damageable fungal remnant. The weak variant changes only HP and visual scale.
extends Zombie000Base

const SporePulse = preload("res://scripts/character/zombie/mushroom/mushroom_spore_pulse.gd")
const Art = preload("res://scripts/character/zombie/mushroom/mushroom_art.gd")
const Animator = preload("res://scripts/character/zombie/mushroom/mushroom_animator.gd")
const FULL_HP: int = 5000
const WEAK_HP: int = 2000
const PULSE_INTERVAL: float = 3.0
const WEAK_KEY: StringName = &"fungal_weak"
const CONVERSION_KEY: StringName = &"fungal_conversion"

var weak: bool = false
var _conversion: bool = false
var _clock: Timer
var _death_handled: bool = false

func init_zombie(parameters: Dictionary) -> void:
	super(parameters)
	weak = bool(parameters.get(WEAK_KEY,false))
	_conversion = bool(parameters.get(CONVERSION_KEY,false))
	var health: HpComponentZombie = $HpComponent
	health.max_hp = WEAK_HP if weak else FULL_HP
	participates_natural_refresh = false

func _ready() -> void:
	head1_path_candidate.assign([NodePath("Body/HeadAnchor")])
	super()
	move_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	is_walk = false
	is_attack = false
	swim_box_component.lock_swim_pose()
	var visual: Animator = anim_component as Animator
	visual.enter_body(weak,_conversion)
	if character_init_type!=E_CharacterInitType.IsNorm:
		return
	# The remnant is a combat hazard, not another farmable kill/drop source.
	if hp_component.signal_hp_component_death.is_connected(drop_item_component.drop_coin):
		hp_component.signal_hp_component_death.disconnect(drop_item_component.drop_coin)
	_clock = Timer.new()
	_clock.name = "SporeClock"
	_clock.wait_time = PULSE_INTERVAL
	_clock.timeout.connect(_pulse)
	add_child(_clock)
	_clock.start()
	if weak:
		var game: MainGameManager = Global.main_game
		if is_instance_valid(game) and game.board!=null:
			var anchor: PlantCell = BoardQueries.nearest(game.board,global_position,lane)
			if anchor!=null:
				Art.birth(self,game.board.local_pitch(anchor))

func _pulse() -> void:
	if not is_death and not is_queued_for_deletion():
		SporePulse.apply(self)

## Fixed root: no walking, bite, charm or wind/forced displacement.
func is_vehicle() -> bool:
	return true

func can_receive_hypnosis() -> bool:
	return false

func handle_blover_wind(_cells: int, _flying: bool, _on_exit: Callable = Callable()) -> bool:
	return true


func accepts_blover_pressure() -> bool:
	return false

func judge_battlefield_update_speed() -> void:
	pass

func _preserves_blast_death_animation() -> bool:
	return true

func character_death() -> void:
	if _death_handled:
		return
	_death_handled = true
	if is_instance_valid(_clock):
		_clock.stop()
	if not is_death and not retiring_from_battle:
		(anim_component as Animator).scatter()
	else:
		anim_component.stop_anim()
	super()
	queue_free()
