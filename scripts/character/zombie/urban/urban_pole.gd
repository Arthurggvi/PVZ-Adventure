extends Zombie004PoleVaulter

const PoleScene = preload("res://scenes/character/zombie/urban/urban_pole_barrier.tscn")
const Throw = preload("res://scripts/character/zombie/urban/urban_pole_throw.gd")
var _has_pole := true

func ready_norm() -> void:
	super.ready_norm()
	hp_component.signal_hp_loss.connect(_check_half_health)

func jump_end_end() -> void:
	super.jump_end_end()
	if is_death or not _has_pole or jump_component.is_jump_stop or not jump_component.is_jump_compensate:
		return
	_has_pole = false
	jump_component.max_jumps = jump_component.completed_jumps
	jump_component.disable_component(ComponentNormBase.E_IsEnableFactor.Jump)
	detect_component.enable_component(ComponentNormBase.E_IsEnableFactor.Jump)
	is_trigger_squash_pos_judge = false
	is_trigger_tall_nut_stop_jump = false
	var game: MainGameManager = Global.main_game
	if not is_instance_valid(game) or not game.is_ancestor_of(self) or is_hypno:
		return
	var pole := PoleScene.instantiate() as EnemyStructureBase
	pole.lane = lane
	pole.position = game.to_local(Vector2(jump_component.jump_plant_position_x + 24.0, global_position.y))
	pole.z_index = lane * 50 + 34
	game.add_child(pole)

func _check_half_health(remaining: int, _drop: bool) -> void:
	if not _has_pole or is_death or is_jumping or jump_component.is_landing or float(remaining) > hp_component.max_hp * 0.5:
		return
	_has_pole = false
	jump_component.max_jumps = jump_component.completed_jumps
	var playback := $AnimationTree.get("parameters/StateMachine/playback") as AnimationNodeStateMachinePlayback
	if playback != null:
		playback.start(&"Zombie_polevaulter_walk")
	jump_component.disable_component(ComponentNormBase.E_IsEnableFactor.Jump)
	detect_component.enable_component(ComponentNormBase.E_IsEnableFactor.Jump)
	is_trigger_squash_pos_judge = false
	is_trigger_tall_nut_stop_jump = false
	for part: String in ["Zombie_polevaulter_pole", "Zombie_polevaulter_pole2"]:
		var sprite := get_node_or_null("Body/BodyCorrect/" + part) as CanvasItem
		if sprite != null:
			sprite.hide()
	var game: MainGameManager = Global.main_game
	if not is_instance_valid(game) or not game.is_ancestor_of(self):
		return
	var shot := Throw.new()
	shot.setup(self, game)
	game.add_child(shot)
	shot.global_position = global_position
