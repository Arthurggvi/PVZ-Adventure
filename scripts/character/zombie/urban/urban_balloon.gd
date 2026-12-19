extends Zombie017Balloon

const Art = preload("res://scripts/character/zombie/urban/urban_visual_fx.gd")
const GLIDE_SECONDS := 0.85
const AD_EMISSION = preload("res://assets/adventure/zombies/urban/fx/balloon_emission.png")
var _gliding := false
var _glide_finished := false
var _glide_guard: Timer

func _ready() -> void:
	super._ready()
	var ad := get_node_or_null("Body/BodyCorrect/Zombie_balloon_top") as Sprite2D
	if is_instance_valid(ad):
		# The wider advertising aerostat extends upward and sideways; its
		# attachment point stays at the original native balloon's neck.
		ad.offset = Vector2(-18.0, -19.0)
		Art.bind_emission(ad, AD_EMISSION, 1.5)
	(hp_component as HpComponentZombie).configure_fragile_armor1(5)
	_glide_guard = Timer.new()
	_glide_guard.one_shot = true
	_glide_guard.process_callback = Timer.TIMER_PROCESS_PHYSICS
	_glide_guard.timeout.connect(_finish_glide)
	add_child(_glide_guard)

func balloon_pop() -> void:
	super.balloon_pop()
	if is_death or curr_zombie_row_type == CharacterRegistry.ZombieRowType.Pool:
		return
	_gliding = true
	_glide_finished = false
	Art.flash(self, Vector2(0.0, -110.0), Color(0.89, 0.63, 1.0), 0.95)
	hp_component.damage_reduction.set_final_multiplier_source(get_instance_id(), 0.2)
	# Native landing animation supplies the vertical silhouette; the shared
	# displacement owns the actual three-cell horizontal journey.
	signal_status_update.emit()
	_start_glide.call_deferred()

func _start_glide() -> void:
	if not _gliding or is_death or is_queued_for_deletion():
		return
	var game: MainGameManager = Global.main_game
	if not is_instance_valid(game) or not game.is_ancestor_of(self):
		_finish_glide()
		return
	var width: float = game.board.cell_width_at(global_position, lane)
	var direction: float = 1.0 if is_hypno else -1.0
	if width <= 0.0 or not move_component.apply_forced_displacement(Vector2(direction * 3.0 * width, 0.0), GLIDE_SECONDS, 0.0, _finish_glide, MoveComponent.PushMode.LINEAR, Callable(), MoveComponent.MotionSource.NATIVE):
		_finish_glide()
	else:
		# A canceled displacement must not leave the actor permanently resistant.
		_glide_guard.start(GLIDE_SECONDS + 0.1)

func balloon_pop_end() -> void:
	if not _gliding and not _glide_finished:
		super.balloon_pop_end()

func _finish_glide() -> void:
	if not _gliding or _glide_finished:
		return
	_gliding = false
	_glide_finished = true
	_glide_guard.stop()
	hp_component.damage_reduction.set_final_multiplier_source(get_instance_id(), 1.0)
	if not is_death:
		super.balloon_pop_end()
