extends Zombie006Paper

const Art = preload("res://scripts/character/zombie/urban/urban_visual_fx.gd")
const INVULNERABLE_SECONDS := 3.0
const RUSH_FACTOR := 2.6
var _rush := false
var _shoved: Dictionary[int, bool] = {}
var _invulnerability: Timer

func ready_norm() -> void:
	super.ready_norm()
	body.show_damage_immunity_tint = false
	hp_component.damage_block.set_source(get_instance_id(), 50)
	_invulnerability = Timer.new()
	_invulnerability.one_shot = true
	_invulnerability.process_callback = Timer.TIMER_PROCESS_PHYSICS
	_invulnerability.timeout.connect(_begin_rush)
	add_child(_invulnerability)
	set_physics_process(false)

func drop_paper() -> void:
	super.drop_paper()
	if is_death or not is_instance_valid(_invulnerability):
		return
	hp_component.damage_block.set_source(get_instance_id(), 0)
	hp_component.set_immunity_source(get_instance_id(), true)
	body.set_other_color(BodyCharacter.E_ChangeColors.DamageImmunity, Color(1.13, 1.05, 0.77))
	Art.flash(self, Vector2(0.0, -54.0), Color(1.0, 0.86, 0.51), 0.9)
	move_component.update_move_factor(true, MoveComponent.E_MoveFactor.UrbanRushWindup)
	_invulnerability.start(INVULNERABLE_SECONDS)

func _begin_rush() -> void:
	if is_death or is_queued_for_deletion():
		return
	hp_component.set_immunity_source(get_instance_id(), false)
	body.set_other_color(BodyCharacter.E_ChangeColors.DamageImmunity, Color.WHITE)
	move_component.update_move_factor(false, MoveComponent.E_MoveFactor.UrbanRushWindup)
	update_speed_factor(RUSH_FACTOR, E_Influence_Speed_Factor.UrbanRush)
	_rush = true
	set_physics_process(true)

func _physics_process(_delta: float) -> void:
	if not _rush or is_death or is_queued_for_deletion():
		set_physics_process(false)
		return
	if is_action_suspended() or is_attack or move_component.is_forced_moving():
		return
	var game: MainGameManager = Global.main_game
	if not is_instance_valid(game) or not game.is_ancestor_of(self) or not game.zombie_manager.is_game_running():
		return
	var forward: float = 1.0 if is_hypno else -1.0
	var pitch: float = game.board.cell_width_at(global_position, lane)
	if pitch <= 0.0:
		return
	for other: Zombie000Base in game.zombie_manager.all_zombies_1d:
		if not is_instance_valid(other) or other == self or other.is_death or other.lane != lane or other.is_hypno != is_hypno or other.is_queued_for_deletion():
			continue
		var distance: float = (other.global_position.x - global_position.x) * forward
		var id: int = other.get_instance_id()
		if distance < 0.0 or distance > pitch * 0.55:
			_shoved.erase(id)
		elif not _shoved.has(id) and not other.move_component.is_forced_moving() and not other.is_action_suspended():
			if other.move_component.apply_forced_displacement(Vector2(forward * pitch, 0), 0.2, 0.0, Callable(), MoveComponent.PushMode.LINEAR, Callable(), MoveComponent.MotionSource.NATIVE):
				_shoved[id] = true
