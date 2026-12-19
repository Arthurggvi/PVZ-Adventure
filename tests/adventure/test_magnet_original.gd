## 磁力菇原版规则回归：几何、真实战局、卸甲与梯子竞争。
extends "res://tests/adventure/test_squash_promotions.gd"

const MAGNET := CharacterRegistry.PlantType.P032MagnetShroom
const BUCKET := CharacterRegistry.ZombieType.Z005Bucket

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("magnet-audit"), "isolated user directory"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	_geometry()
	if await _open_board():
		await _priority_and_cooldown()
		await _competition()
		await _ladder()
		await _armor()
		await _special()
	print("MAGNET_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)

func _geometry() -> void:
	var source := Vector2.ZERO
	_check(is_finite(MagnetComponent.target_score(source, Rect2(270, 20, 40, 100), 0, false, 1)), "normal boundary")
	_check(is_inf(MagnetComponent.target_score(source, Rect2(271, 20, 40, 100), 0, false, 1)), "normal outside")
	_check(is_finite(MagnetComponent.target_score(source, Rect2(320, 20, 40, 100), 0, true, 1)), "eating boundary")
	_check(is_inf(MagnetComponent.target_score(source, Rect2(321, 20, 40, 100), 0, true, 1)), "eating outside")
	_check(is_finite(MagnetComponent.target_score(source, Rect2(-300, 20, 40, 100), 0, false, 1)), "backside rectangle overlap")
	_check(is_inf(MagnetComponent.target_score(source, Rect2(1, 20, 40, 100), 3, true, 1)), "maximum lane difference")
	_check(MagnetComponent.target_score(source, Rect2(100, 20, 40, 100), 0, false, 1) < MagnetComponent.target_score(source, Rect2(50, 20, 40, 100), 1, false, 1), "lane penalty")
	_check(is_finite(MagnetComponent.target_score(source, Rect2(135, 10, 20, 50), 0, false, 0.5)), "board scale")

func _open_board() -> bool:
	var level: ResourceLevelData = load("res://resources/level_date_resource/mode_adventure/adventure_01_day.tres").duplicate(true)
	level.is_day = false
	level.look_show_zombie = false
	level.can_choosed_card = false
	level.monster_mode = ConstLevelData.E_MonsterMode.Null
	level.is_day_sun = false
	level.start_sun = 50000
	level.prechosen_cards = [ResourceCardReference.create(ResourceCardReference.CardType.Plant, MAGNET)]
	Global.game_para = level
	if not _check(get_tree().change_scene_to_file("res://scenes/main/MainGame01Front.tscn") == OK, "open native lawn"):
		return false
	for i: int in range(480):
		await get_tree().physics_frame
		_game = Global.main_game
		if is_instance_valid(_game) and _game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME:
			var slots: CardSlotBattle = _game.card_manager.card_slot_battle
			if slots != null and not slots.curr_cards.is_empty() and slots.curr_cards[0].card_context == Card.CardContext.Battle:
				_card = slots.curr_cards[0]
				return true
	return _check(false, "card ready")

func _magnet(row: int, col: int) -> Plant032MagnetShroom:
	var cell: PlantCell = _at(row, col)
	_card.set_card_cool_end()
	_card.judge_card_ready()
	_game.hand_manager._click_card(_card)
	var placed: bool = _game.hand_manager.hm_character.click_cell(cell)
	_game.hand_manager._cancel_selection()
	_check(placed, "place native magnet")
	return cell.plant_in_cell[CharacterRegistry.PlacePlantInCell.Norm] as Plant032MagnetShroom

func _iron_enemy(row: int, col: int, kind: int = BUCKET, friendly: bool = false) -> Zombie000Base:
	var cell: PlantCell = _at(row, col)
	var manager: ZombieManager = _game.zombie_manager
	var zombie: Zombie000Base = manager.create_norm_zombie(kind, manager.all_zombie_rows[row], {
		Zombie000Base.E_ZInitAttr.Lane: row,
		Zombie000Base.E_ZInitAttr.CurrZombieRowType: cell.get_spawn_terrain_type(),
		Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh: false,
		Zombie000Base.E_ZInitAttr.StartsHypnotized: friendly,
	}, cell.get_spawn_global_position())
	if _check(is_instance_valid(zombie), "spawn iron enemy"):
		zombie.move_component.update_move_factor(true, MoveComponent.E_MoveFactor.IsDisable)
		zombie.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
		zombie.drop_item_component.disable_component(ComponentNormBase.E_IsEnableFactor.Death)
	return zombie

func _taken(zombie: Zombie000Base) -> bool:
	return is_instance_valid(zombie) and zombie.iron_type == Zombie000Base.IronType.Null

func _priority_and_cooldown() -> void:
	var far := _iron_enemy(2, 4)
	var cross := _iron_enemy(1, 3)
	var near := _iron_enemy(2, 3)
	var ally := _iron_enemy(2, 2, BUCKET, true)
	var plant := _magnet(2, 2)
	await _frames(5)
	if not _check(is_instance_valid(plant), "magnet exists"):
		return
	var magnet: MagnetComponent = plant.magnet_component
	_check(_taken(near) and not _taken(far) and not _taken(cross) and not _taken(ally), "same lane nearest; hypnotized excluded")
	_check(magnet.is_attack_cd and is_equal_approx(magnet.attack_cd_timer.base_wait_time, 15.0) and magnet.attack_cd_timer.get_base_time_left() > 14.5, "15s cooldown and single item")
	magnet.set_attack_rate_source(314, 99.0)
	await _frames(35)
	_check(_taken(far) or _taken(cross), "cooldown reselects existing enemy")
	await _clear()

func _competition() -> void:
	var target := _iron_enemy(2, 3)
	var left := _magnet(2, 2)
	var right := _magnet(2, 3)
	await _frames(5)
	_check(_taken(target) and left.magnet_component.is_attack_cd != right.magnet_component.is_attack_cd, "one target cannot be consumed twice")
	await _clear()

func _ladder() -> void:
	var ladder: Ladder = _at(2, 2).be_ladder()
	var corner: Ladder = _at(4, 4).be_ladder()
	var target := _iron_enemy(2, 4)
	var plant := _magnet(2, 2)
	await _frames(5)
	_check(_taken(target) and is_instance_valid(ladder) and is_instance_valid(corner), "zombies before placed ladders")
	plant.magnet_component.set_attack_rate_source(314, 99.0)
	await _frames(50)
	_check(not is_instance_valid(ladder) and not is_instance_valid(corner), "5x5 placed ladders and reselect")
	await _clear()

func _armor() -> void:
	var target := _iron_enemy(2, 3)
	var hp := target.hp_component as HpComponentZombie
	var body: int = hp.curr_hp
	hp.curr_hp_armor2 = 500
	hp.grant_bonus_armor(250)
	var extra: int = hp.bonus_armor
	_magnet(2, 2)
	await _frames(5)
	_check(_taken(target) and hp.curr_hp_armor1 == 0 and hp.curr_hp_armor2 == 500 and hp.curr_hp == body and hp.bonus_armor == extra, "targeted armor removal; no collateral")
	await _clear()

func _special() -> void:
	for kind: int in [CharacterRegistry.ZombieType.Z007ScreenDoor, CharacterRegistry.ZombieType.Z008Football, CharacterRegistry.ZombieType.Z016Jackbox, CharacterRegistry.ZombieType.Z018Digger, CharacterRegistry.ZombieType.Z019Pogo, CharacterRegistry.ZombieType.Z022Ladder]:
		var target := _iron_enemy(2, 3, kind)
		_magnet(2, 2)
		await _frames(8)
		_check(_taken(target), "special iron type " + str(kind))
		await _clear()