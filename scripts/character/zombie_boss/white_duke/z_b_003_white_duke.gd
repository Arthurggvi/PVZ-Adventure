extends ZB000Base
class_name ZB003WhiteDuke
## Boss execution state machine. Animation and grave revival live in reused adapters.
enum State { ENTER, OPENING, IDLE, CAST, MOVING, PHASE_CAST, PHASE_OUT, PHASE_IN, DYING }
## 由 Boss 场景绑定的技能配置，每个出战或展示实例独立持有。
@export var config: WhiteDukeConfig
@onready var visual: WhiteDukeVisual = $Body/WhiteDukeVisual
var behavior := WhiteDukeBehaviorTree.new()
var skills := WhiteDukeSkillExecutor.new()
var state := State.ENTER
var _game: MainGameManager
var _graves: WhiteDukeGraveService
var _active_action: WhiteDukeBehaviorTree.Action = WhiteDukeBehaviorTree.Action.NONE
var _released := false
var _speed := 1.0
## 遭遇配置提供的专属动作控制器。墓地与试炼不创建此节点。
var _direction: Node
## 白爵士生成的所有普通援军和复生单位不得产生死亡奖励；本体击败奖励不受影响。
func summon_allows_loot_drops() -> bool:
	return false

func ready_norm() -> void:
	super.ready_norm()
	if is_instance_valid(_direction):
		_set_invulnerable(true)
		set_physics_process(false)
		_begin_battle.call_deferred()
		return
	visual.player.animation_finished.connect(_on_animation_finished)
	signal_update_speed.connect(_on_speed_changed)
	_set_invulnerable(true)
	_begin_battle.call_deferred()
func ready_show() -> void:
	super.ready_show()
	visual.play_idle()
	set_physics_process(false)
## 绑定所属战场，从管理器分配的出生点开始传送演出。
func _begin_battle() -> void:
	var ancestor: Node = get_parent()
	while ancestor != null and not ancestor is MainGameManager:
		ancestor = ancestor.get_parent()
	_game = ancestor as MainGameManager
	if not _is_active() or _game.plant_cell_manager.all_plant_cells.is_empty():
		return
	if not is_finite(boss_home_x):
		place_boss_at_spawn(_game.zombie_manager, get_default_boss_spawn_position(_game.zombie_manager))
	if lane < 0:
		return
	signal_status_update.emit()
	if is_instance_valid(_direction):
		_direction.call(&"begin", self, _game)
		return
	_graves = WhiteDukeGraveService.new()
	_graves.name = "WhiteDukeGraveService"
	add_child(_graves)
	_graves.configure(self,_game,config)
	skills.configure(self,_game,config,_graves)
	if config.trial_presence_effect:
		visual.enable_trial_presence()
	state = State.ENTER
	visual.play_teleport_in()
func _is_active() -> bool:
	return is_instance_valid(_game) and _game.is_ancestor_of(self) \
		and _game.zombie_manager.is_game_running() \
		and not is_death and not is_queued_for_deletion()

func _physics_process(delta: float) -> void:
	if not _is_active() or _speed <= 0:
		return
	var elapsed := delta*_speed
	match state:
		State.IDLE:
			var action: WhiteDukeBehaviorTree.Action = behavior.tick(elapsed)
			if action != WhiteDukeBehaviorTree.Action.NONE:
				_begin_action(action)
		State.CAST, State.OPENING, State.PHASE_CAST:
			if not _released and visual.player.current_animation == &"point" \
					and visual.player.current_animation_position >= config.summon_release_at:
				_release_summon()
		State.MOVING:
			if advance_boss_lane_change(_game.zombie_manager, config.lane_change_speed * elapsed):
				skills.lane_change()
				_finish_action()

func _begin_action(action: WhiteDukeBehaviorTree.Action) -> void:
	_active_action = action
	_released = false
	if action == WhiteDukeBehaviorTree.Action.CHANGE_LANE:
		boss_target_lane = _game.zombie_manager.choose_boss_lane(self)
		state = State.MOVING
		visual.player.play(&"walk")
	else:
		state = State.CAST
		visual.play_summon()

func _release_summon() -> void:
	if _released or not _is_active():
		return
	_released = true
	match state:
		State.OPENING:
			skills.opening()
		State.CAST:
			skills.perform(_active_action)
		State.PHASE_CAST:
			skills.phase_change()

func _finish_action() -> void:
	behavior.complete(_active_action,config.action_delay(boss_phase))
	_active_action = WhiteDukeBehaviorTree.Action.NONE
	state = State.IDLE
	visual.play_idle()

func _on_animation_finished(action: StringName) -> void:
	if state == State.DYING:
		if action == &"teleport_out":
			request_trophy()
			queue_free()
		return
	if not _is_active():
		return
	match state:
		State.ENTER:
			if action == &"teleport_in":
				state = State.OPENING
				_released = false
				visual.play_summon()
		State.OPENING:
			if action == &"point":
				_release_summon()
				_set_invulnerable(false)
				behavior.reset(config.action_delay(boss_phase))
				state = State.IDLE
				visual.play_idle()
		State.CAST:
			if action == &"point":
				_release_summon()
				_finish_action()
		State.PHASE_CAST:
			if action == &"point":
				_release_summon()
				state = State.PHASE_OUT
				visual.play_teleport_out()
		State.PHASE_OUT:
			if action == &"teleport_out":
				if retreat_after_phase_two:
					queue_free()
					return
				_return_home()
				state = State.PHASE_IN
				visual.play_teleport_in()
		State.PHASE_IN:
			if action == &"teleport_in":
				_set_invulnerable(false)
				behavior.reset(config.action_delay(boss_phase))
				state = State.IDLE
				visual.play_idle()

func _apply_boss_visual_phase(phase: int, animated: bool) -> void:
	if phase < 2 or not is_instance_valid(visual):
		return
	if is_instance_valid(_direction):
		_direction.call(&"change_phase", animated)
		return
	visual.set_phase2(true)
	if not animated or not _is_active() or not is_instance_valid(_graves):
		return
	boss_target_lane = -1
	_released = false
	_active_action = WhiteDukeBehaviorTree.Action.NONE
	_set_invulnerable(true)
	state = State.PHASE_CAST
	visual.player.stop()
	visual.play_summon()

func _row_y(row: int) -> float:
	return _game.zombie_manager.all_zombie_rows[row].zombie_create_position.global_position.y

func _return_home() -> void:
	global_position = Vector2(boss_home_x, _row_y(lane))
	set_boss_depth(lane)
	signal_status_update.emit()

func _set_invulnerable(enabled: bool) -> void:
	hp_component.damage_immune = enabled
	hurt_box_component.change_is_enabling(not enabled,ComponentNormBase.E_IsEnableFactor.Character)
	signal_status_update.emit()

func _on_speed_changed(speed: float) -> void:
	_speed = maxf(0.0,speed)

func character_death() -> void:
	if is_death:
		return
	state = State.DYING
	if is_instance_valid(_graves):
		_graves.stop()
	super.character_death()
	if is_instance_valid(_direction):
		_direction.call(&"depart")
		return
	visual.play_teleport_out()
	EventBus.push_event("canvas_layer_effect_once",[CanvasLayerEffect.E_CanvasLayerEffectType.Doom,.65])
	SoundManager.play_character_SFX(&"bossexplosion")
	SoundManager.play_boss_phase_roar()

func _exit_tree() -> void:
	if is_instance_valid(_graves):
		_graves.stop()

func play_summon_visual() -> void:
	visual.play_summon()

func play_teleport_arrive_visual() -> void:
	visual.play_teleport_in()

func play_teleport_depart_visual() -> void:
	visual.play_teleport_out()

## [param configuration] 本物种独立遭遇技能配置，入树前安装，不影响共享场景。
func install_skill_configuration(configuration: Resource) -> bool:
	if not configuration is WhiteDukeConfig or is_inside_tree():
		return false
	config=configuration.duplicate(true) as WhiteDukeConfig
	if config.has_method(&"create_stage_direction"):
		_direction=config.call(&"create_stage_direction") as Node
		if _direction == null:
			return false
		add_child(_direction)
		_direction.call(&"prepare", self)
	return true


## 专属离场以最后的光幕熄灭为结算边界。
func delays_victory_for_defeat_presentation() -> bool:
	return is_instance_valid(_direction) and not is_queued_for_deletion()


## 奖励与胜利采用同一离场边界。
func drop_diamond_after_presentation() -> bool:
	return delays_victory_for_defeat_presentation()
