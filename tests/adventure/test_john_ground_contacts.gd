## Native fixture: test occupied ground priority and actual native damage receipts.
extends Node

const Stage = preload("res://tests/adventure/joe_acceptance_stage.gd")
const Context = preload("res://scripts/character/zombie_boss/john/john_combat_context.gd")
const Gravity = preload("res://scripts/character/zombie_boss/john/john_gravity_resolver.gd")
const Stellar = preload("res://scripts/character/zombie_boss/john/john_stellar_combat.gd")
var _battle: MainGameManager
var _boss: ZB000Base
var _errors: Array[String] = []
var _deadline: int
var _closing: bool = false

func _ready() -> void:
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_deadline = Time.get_ticks_msec() + 90000
	_run.call_deferred()

func _process(_delta: float) -> void:
	if not _closing and Time.get_ticks_msec() >= _deadline:
		_check(false, "timeout")
		_finish.call_deferred()

func _check(value: bool, name: String) -> void:
	print("JOHN_CONTACT ", name, " = ", value)
	if not value:
		_errors.append(name)

func _plant(cell: PlantCell) -> Plant000Base:
	return cell.create_plant(CharacterRegistry.PlantType.P004WallNut, false, false, false, false, null, PlantCell.PlacementOrigin.LevelSetup)

func _run() -> void:
	_check(Stellar.swept_contact(Vector2(40, 20), Vector2.ZERO, Vector2(100, 0), 25), "swept_intermediate")
	_check(not Stellar.swept_contact(Vector2(40, 26), Vector2.ZERO, Vector2(100, 0), 25), "outside_sphere")
	_check(Stellar.swept_contact(Vector2(0, 25), Vector2.ZERO, Vector2.ZERO, 25), "stationary_boundary")
	_battle = await Stage.open(self, false, false, false)
	if _closing:
		return
	var home: PlantCell = _battle.board.cell_at(Vector2i(2, 9))
	var remote: PlantCell = _battle.board.cell_at(Vector2i(0, 8))
	var cross: PlantCell = _battle.board.cell_at(Vector2i(1, 9))
	var far: PlantCell = _battle.board.cell_at(Vector2i(0, 0))
	var manager: ZombieManager = _battle.zombie_manager
	_boss = manager.try_create_boss_from_card(CharacterRegistry.ZombieBossType.ZB008John, manager.zombie_boss_root.to_local(home.get_spawn_global_position()))
	if not is_instance_valid(_boss):
		_check(false, "boss_factory")
		await _finish()
		return
	_boss.get_node(^"FurnaceBossRuntime").set_process(false)
	_boss.get_node(^"Body/JohnPresentation").stop()
	var support: Node = manager.get_node_or_null(^"FurnaceBossReinforcements")
	if support != null:
		support.call("untrack", _boss.get_instance_id())
	var under: Plant000Base = _plant(home)
	var distant: Plant000Base = _plant(remote)
	var other: Plant000Base = _plant(cross)
	var outside: Plant000Base = _plant(far)
	for frame: int in 2:
		await get_tree().process_frame
	var context: Context = Context.new()
	if not context.begin(_boss):
		_check(false, "native_context")
		await _finish()
		return
	_check(_battle.board.cell_at_ground_point(_boss.global_position, _boss.lane) == home, "root_cell_exact")
	# Same production native receipt used by both the 8.4-second cue and transition.
	Gravity.earthbreaker_impact(context, _boss.global_position)
	_check(under.hp_component.curr_hp == 2000, "earthbreaker_foot_4000_to_2000")
	_check(other.hp_component.curr_hp == 4000 and distant.hp_component.curr_hp == 4000, "earthbreaker_local_only")
	var stellar: Stellar = Stellar.new()
	stellar.begin(context)
	var center: Vector2 = cross.get_spawn_global_position() + Vector2(0, -25)
	stellar.sweep(0, center, 15)
	_check(not other.is_death and other.has_node(^"AdventureBurnEffect") and other.hp_component.curr_hp == 4000, "cross_lane_burn_only")
	_check(not outside.has_node(^"AdventureBurnEffect"), "outside_star_untouched")
	var count: int = stellar.hit_count
	stellar.sweep(1, center, 15)
	_check(stellar.hit_count == count, "multiple_branches_deduplicated")
	stellar.sweep(0, home.get_spawn_global_position() + Vector2(0, -25), 15)
	_check(not is_instance_valid(under) or under.is_death, "main_lane_native_lethal")
	stellar.stop()
	context.release()
	await _finish()

func _finish() -> void:
	if _closing:
		return
	_closing = true
	if is_instance_valid(_boss):
		_boss.queue_free()
	if is_instance_valid(_battle):
		await Stage.close(self, _battle)
	print("JOHN_GROUND_CONTACTS_COMPLETE errors=", _errors)
	get_tree().quit(0 if _errors.is_empty() else 1)
