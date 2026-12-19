## 原生战斗的移植植物视觉验收；不模拟投射物、不覆盖正式关卡或正式存档。
extends "res://tests/adventure/test_squash_promotions.gd"

const Species = CharacterRegistry.PlantType
var _plants: Array[Plant000Base] = []
var _enemies: Array[Zombie000Base] = []

func _open_board() -> bool:
	var level: ResourceLevelData = load("res://resources/level_date_resource/mode_adventure/adventure_01_day.tres").duplicate(true)
	level.is_day = true
	level.look_show_zombie = false
	level.can_choosed_card = false
	level.monster_mode = ConstLevelData.E_MonsterMode.Null
	level.is_day_sun = false
	level.start_sun = 5000
	level.prechosen_cards = [ResourceCardReference.create(ResourceCardReference.CardType.Plant, Species.P063AppleMortar)]
	Global.game_para = level
	if not _check(get_tree().change_scene_to_file("res://scenes/main/MainGame01Front.tscn") == OK,"actual visual audit board"):
		return false
	for frame: int in range(600):
		await get_tree().physics_frame
		_game = Global.main_game
		if is_instance_valid(_game) and _game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME:
			return true
	return _check(false,"battle ready")

## 使用正常关卡种植事务安装演示植株。
func _place(species: CharacterRegistry.PlantType,row: int,col: int) -> Plant000Base:
	var plant: Plant000Base = _at(row,col).create_plant(species,false,false,false,false,null,PlantCell.PlacementOrigin.LevelSetup)
	if _check(is_instance_valid(plant),"place "+str(species)):
		_plants.append(plant)
	return plant

## 真实受击僵尸。默认站位固定以清楚观察效果；必要时开放原生移动。
func _enemy(row: int,col: int,health: int = 5000,walking: bool = false) -> Zombie000Base:
	var zombie: Zombie000Base = _spawn(_at(row,col),health)
	if is_instance_valid(zombie):
		_enemies.append(zombie)
		zombie.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
		if walking:
			zombie.move_component.update_move_factor(false,MoveComponent.E_MoveFactor.IsDisable)
	return zombie

## 测试组切换只清除本场夹具与残余效果，不改正常战斗的状态实现。
func _clear_group() -> void:
	for plant: Plant000Base in _plants:
		if is_instance_valid(plant) and not plant.is_death:
			plant.be_shovel_kill()
	for zombie: Zombie000Base in _enemies:
		if is_instance_valid(zombie):
			zombie.queue_free()
	_plants.clear()
	_enemies.clear()
	for zombie: Zombie000Base in _game.zombie_manager.all_zombies_be_hypno.duplicate():
		if is_instance_valid(zombie):
			zombie.retire_from_battle()
	for node: Node in _game.bullets.get_children():
		node.queue_free()
	var field: Node = _game.bombs.get_node_or_null(^"SapflingPuddles")
	if is_instance_valid(field):
		field.queue_free()
	await get_tree().process_frame

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("imported-visual-audit"),"isolated directory"):
		get_tree().quit(1)
		return
	Global.save_service.stop_autosave()
	if not await _open_board():
		get_tree().quit(1)
		return
	Global.config_service.display_zombie_HP_label = false
	Global.config_service.display_plant_HP_label = false
	# 第一组：三个独立弹道、真正的迟缓和树脂地表。
	_place(Species.P063AppleMortar,1,2)
	_place(Species.P064Pokra,4,2)
	_place(Species.P062Sapfling,3,1)
	for row: int in [0,1,2]:
		_enemy(row,6)
	var sap_target: Zombie000Base = _enemy(3,6)
	_enemy(4,3)
	_enemy(4,4)
	_enemy(4,7)
	await get_tree().create_timer(0.2).timeout
	print("VISUAL_SEGMENT apple_pokra_sap frame=",Engine.get_process_frames())
	await get_tree().create_timer(7.8).timeout
	_check(sap_target.hp_component.curr_hp == 5000,"sap remains non-damaging")
	await _clear_group()
	# 第二组：实际融冰提示、火鸡落地与缩短后的头顶血条。
	Global.config_service.display_zombie_HP_label = true
	_place(Species.P059PepperPult,1,2)
	var near: Plant000Base = _place(Species.P001PeaShooterSingle,0,2)
	if is_instance_valid(near):
		near.apply_hunter_ice_shell(3000)
	_place(Species.P061TurkeyPult,4,1)
	_enemy(1,6)
	_enemy(2,6)
	_enemy(4,4,250)
	_enemy(4,7,1000)
	await get_tree().create_timer(0.2).timeout
	print("VISUAL_SEGMENT pepper_turkey frame=",Engine.get_process_frames())
	await get_tree().create_timer(8.0).timeout
	if is_instance_valid(near):
		_check((near.hp_component as HpComponentPlant).ice_shell_hp == 2000,"real warming pulse")
	await _clear_group()
	# 第三组：实际线性弹、散射弹接触点，等待完整蓄能。
	Global.config_service.display_zombie_HP_label = false
	_place(Species.P056Citron,0,2)
	_place(Species.P057MagicShroom,2,3)
	_place(Species.P058Pamegranate,4,2)
	_enemy(0,6,4000)
	_enemy(2,1,250)
	_enemy(2,7,1000)
	_enemy(4,4,5000)
	await get_tree().create_timer(0.2).timeout
	print("VISUAL_SEGMENT linear_impacts frame=",Engine.get_process_frames())
	await get_tree().create_timer(12.3).timeout
	print("IMPORTED_VISUAL_RESULT=","PASS" if _failures == 0 else "FAIL"," failures=",_failures)
	get_tree().quit(0 if _failures == 0 else 1)
