## 真实旧式草坪/泳池/屋顶：返程必须实际回收且造成去程和返程伤害。
extends "res://tests/adventure/test_attack_release_native.gd"

var _returns: int = 0
var _watched: Dictionary[int, bool] = {}

func _run() -> void:
	if not OS.get_user_data_dir().to_lower().contains("speed-native"):
		get_tree().quit(2)
		return
	if not Global.start_profile_services():
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	var user: String = "board-contract-" + str(Time.get_ticks_usec())
	if not (Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user()):
		get_tree().quit(2)
		return
	seed(20261208)
	if not await _open():
		get_tree().quit(2)
		return
	var cell: PlantCell = _game.board.cell_at(Vector2i(0,1))
	var target_cell: PlantCell = _game.board.cell_at(Vector2i(0,6))
	_check(_game.board.is_legacy_layout() and not _game.board.uses_projected_combat_lanes(), "legacy capability")
	if not _check(cell != null and target_cell != null and cell.board_definition != null, "registered legacy cells"):
		get_tree().quit(2)
		return
	if _game.game_para.game_sences == MainSceneRegistry.MainScenes.MainGameRoof:
		cell.create_plant(34,false,false,false,false,null,PlantCell.PlacementOrigin.LevelSetup)
	var plant: Plant000Base = cell.create_plant(51,false,false,false,false,null,PlantCell.PlacementOrigin.LevelSetup)
	var target: Zombie000Base = _game.zombie_manager.create_skill_zombie(1,0,target_cell.get_spawn_global_position().x)
	if not _check(is_instance_valid(plant) and is_instance_valid(target), "native entities"):
		get_tree().quit(2)
		return
	target.move_component.update_move_factor(true,MoveComponent.E_MoveFactor.IsDisable)
	target.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	target.hp_component.max_hp = 100000
	target.hp_component.curr_hp = 100000
	var returning: int = 0
	for i: int in 720:
		await get_tree().physics_frame
		for child: Node in _game.bullets.get_children():
			if child is Bullet017Boomerang and not child.is_queued_for_deletion():
				var id: int = child.get_instance_id()
				if not _watched.has(id):
					_watched[id] = true
					child.returned.connect(_on_return)
				if child._state == Bullet017Boomerang.FlightState.RETURNING:
					returning += 1
	_check(returning > 0 and _returns > 0, "natural returning and caught")
	_check(100000-target.hp_component.curr_hp >= 40, "actual damage")
	print("BOARD_CONTRACT_LEGACY board=",_game.board.board_id," damage=",100000-target.hp_component.curr_hp," returning_frames=",returning," catches=",_returns," failures=",_failures)
	get_tree().quit(int(_failures > 0))

func _on_return(_id: int, _shot: BloomerangShotContext) -> void:
	_returns += 1

## 保留原生装配流程；按真实旧场景资源选择棋盘，不伪造 definition。
func _open() -> bool:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var kind: String = args[0] if not args.is_empty() else "pool"
	var source: String = "adventure_03_pool.tres"
	var scene: String = "MainGame02Back.tscn"
	if kind == "lawn":
		source = "adventure_01_day.tres"
		scene = "MainGame01Front.tscn"
	elif kind == "roof":
		source = "adventure_05_Roof_test.tres"
		scene = "MainGame03Roof.tscn"
	var level: ResourceLevelData = load("res://resources/level_date_resource/mode_adventure/"+source).duplicate(true)
	level.is_day = false
	level.look_show_zombie = false
	level.can_choosed_card = false
	level.monster_mode = ConstLevelData.E_MonsterMode.Null
	level.is_day_sun = false
	level.start_sun = 50000
	level.all_pre_plant_data.clear()
	level.prechosen_cards = [ResourceCardReference.create(ResourceCardReference.CardType.Plant,CharacterRegistry.PlantType.P001PeaShooterSingle)]
	Global.game_para = level
	if get_tree().change_scene_to_file("res://scenes/main/"+scene) != OK:
		return false
	for index: int in 600:
		await get_tree().physics_frame
		_game = Global.main_game
		if is_instance_valid(_game) and _game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME:
			return true
	return false
