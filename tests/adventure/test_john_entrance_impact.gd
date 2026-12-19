## Formal stage and original presentation clock; no direct damage calls or manual seeks.
extends Node

const Stage = preload("res://tests/adventure/joe_acceptance_stage.gd")
var _battle: MainGameManager
var _boss: ZB000Base
var _preview: Node2D
var _errors: Array[String] = []
var _deadline: int
var _closing: bool = false
var _starts: int = 0
var _impacts: int = 0
var _finishes: int = 0
var _cancelled: int = 0
var _center_deaths: int = 0
var _center: Plant000Base
var _neighbor: Plant000Base
var _far: Plant000Base
var _presentation: Node2D

func _ready() -> void:
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_deadline = Time.get_ticks_msec() + 100000
	_run.call_deferred()

func _process(_delta: float) -> void:
	if not _closing and Time.get_ticks_msec() >= _deadline:
		_check(false, "timeout")
		_finish.call_deferred()

func _check(value: bool, label: String) -> void:
	print("JOHN_ENTRANCE ", label, " = ", value)
	if not value:
		_errors.append(label)

func _plant(row: int, column: int) -> Plant000Base:
	var cell: PlantCell = _battle.board.cell_at(Vector2i(row, column))
	return cell.create_plant(CharacterRegistry.PlantType.P004WallNut, false, false, false, false, null, PlantCell.PlacementOrigin.LevelSetup)

func _spawn(row: int, column: int) -> ZB000Base:
	var manager: ZombieManager = _battle.zombie_manager
	var foot: Vector2 = _battle.board.cell_at(Vector2i(row, column)).get_spawn_global_position()
	var boss: ZB000Base = manager.try_create_boss_from_card(CharacterRegistry.ZombieBossType.ZB008John, manager.zombie_boss_root.to_local(foot))
	if not is_instance_valid(boss):
		return null
	boss.get_node(^"FurnaceBossRuntime").set_process(false)
	var support: Node = manager.get_node_or_null(^"FurnaceBossReinforcements")
	if support != null:
		support.call("untrack", boss.get_instance_id())
	return boss

func _observe_start(action: StringName) -> void:
	if action != &"entrance":
		return
	_starts += 1
	_check(_center.hp_component.curr_hp == 4000 and _neighbor.hp_component.curr_hp == 4000, "no_damage_in_air")
	_check(_presentation.elapsed == 0.0, "starts_at_zero")

func _observe_cue(event: StringName) -> void:
	if event != &"entrance_impact":
		return
	_impacts += 1
	_check(_presentation.elapsed >= 0.76 - 0.001, "impact_at_native_contact")
	_check(_center_deaths == 1, "center_native_crush")
	_check(_neighbor.hp_component.curr_hp == 2000, "adjacent_native_splash")
	_check(_far.hp_component.curr_hp == 4000, "outside_splash_untouched")

func _observe_finish(action: StringName) -> void:
	if action == &"entrance":
		_finishes += 1

func _run() -> void:
	_battle = await Stage.open(self, false, false, false)
	if _closing:
		return
	if not is_instance_valid(_battle):
		_check(false, "stage_open")
		await _finish()
		return
	_center = _plant(2, 9)
	_neighbor = _plant(2, 8)
	_far = _plant(0, 0)
	if not is_instance_valid(_center) or not is_instance_valid(_neighbor) or not is_instance_valid(_far):
		_check(false, "plant_fixture")
		await _finish()
		return
	_center.signal_character_death.connect(func(): _center_deaths += 1)
	_boss = _spawn(2, 9)
	if not is_instance_valid(_boss):
		_check(false, "formal_spawn")
		await _finish()
		return
	_presentation = _boss.get_node(^"Body/JohnPresentation")
	_presentation.action_started.connect(_observe_start)
	_presentation.action_cue.connect(_observe_cue)
	_presentation.action_finished.connect(_observe_finish)
	while _finishes == 0 and not _closing:
		await get_tree().process_frame
	if _closing:
		return
	_check(_starts == 1 and _impacts == 1 and _finishes == 1, "one_native_lifecycle")
	_check(_neighbor.hp_component.curr_hp == 2000, "no_repeated_landing_damage")
	_check(_boss.global_position.is_equal_approx(_battle.board.cell_at(Vector2i(2, 9)).get_spawn_global_position()), "no_teleport")
	var runtime: FurnaceBossRuntime = _boss.get_node(^"FurnaceBossRuntime")
	_check(not runtime.busy and runtime.completed_actions == 0 and runtime.accepted_actions == 0, "entrance_not_counted_as_skill")
	_check(not bool(_boss.get_node(^"JohnCombat").get("_active")), "combat_context_released")
	_boss.queue_free()
	await get_tree().process_frame
	# A cancelled entrance must never apply a deferred impact.
	_boss = _spawn(0, 0)
	if not is_instance_valid(_boss):
		_check(false, "cancel_spawn")
		await _finish()
		return
	_presentation = _boss.get_node(^"Body/JohnPresentation")
	_presentation.action_cancelled.connect(func(action: StringName):
		if action == &"entrance": _cancelled += 1)
	_presentation.action_started.connect(func(action: StringName):
		if action == &"entrance": _presentation.stop())
	while _cancelled == 0 and not _closing:
		await get_tree().process_frame
	if _closing:
		return
	_check(_cancelled == 1 and _far.hp_component.curr_hp == 4000, "cancel_before_contact_safe")
	_check(not bool(_boss.get_node(^"JohnCombat").get("_active")), "cancel_context_released")
	_boss.queue_free()
	await get_tree().process_frame
	# Show-only actor has the same visual cue but no combat component.
	_preview = Stage.comparison(_battle, _far.plant_cell.get_spawn_global_position())
	var visual: Node2D = _preview.get_node(^"Body/JohnPresentation")
	var old_impacts: int = _impacts
	visual.action_cue.connect(func(event: StringName):
		if event == &"entrance_impact": _impacts += 1)
	visual.play_entrance()
	while _impacts == old_impacts and not _closing:
		await get_tree().process_frame
	if _closing:
		return
	_check(not _preview.has_node(^"JohnCombat") and _far.hp_component.curr_hp == 4000, "show_only_no_damage")
	await _finish()

func _finish() -> void:
	if _closing:
		return
	_closing = true
	if is_instance_valid(_boss):
		_boss.queue_free()
	if is_instance_valid(_preview):
		_preview.queue_free()
	if is_instance_valid(_battle):
		await Stage.close(self, _battle)
	print("JOHN_ENTRANCE_COMPLETE errors=", _errors)
	get_tree().quit(0 if _errors.is_empty() else 1)
