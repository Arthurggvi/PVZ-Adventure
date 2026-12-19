## 一至五阶梯子与旧档梯子的真实战场越障回归。
extends "res://tests/adventure/test_squash_promotions.gd"

const NUT := CharacterRegistry.PlantType.P004WallNut
const CARRIER := CharacterRegistry.ZombieType.Z022Ladder
const WALKER := CharacterRegistry.ZombieType.Z001Norm
const TIERS: Array[StringName] = [&"", &"base", &"veteran", &"elite", &"tier4", &"tier5"]
const HP := [0, 0, 2000, 2000, 4000, 4000]

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("ladder-crossing-audit"), "isolated user directory"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	if await _open_board():
		for index: int in range(TIERS.size()):
			await _crossing(index)
		await _contact_transition()
	print("LADDER_CROSSING_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)

func _open_board() -> bool:
	var level: ResourceLevelData = load("res://resources/level_date_resource/mode_adventure/adventure_01_day.tres").duplicate(true)
	level.look_show_zombie = false
	level.can_choosed_card = false
	level.monster_mode = ConstLevelData.E_MonsterMode.Null
	level.is_day_sun = false
	level.start_sun = 50000
	level.prechosen_cards = [ResourceCardReference.create(ResourceCardReference.CardType.Plant, NUT)]
	Global.game_para = level
	if not _check(get_tree().change_scene_to_file("res://scenes/main/MainGame01Front.tscn") == OK, "open native lawn"):
		return false
	for frame: int in range(480):
		await get_tree().physics_frame
		_game = Global.main_game
		if is_instance_valid(_game) and _game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME:
			var slots: CardSlotBattle = _game.card_manager.card_slot_battle
			if slots != null and not slots.curr_cards.is_empty() and slots.curr_cards[0].card_context == Card.CardContext.Battle:
				_card = slots.curr_cards[0]
				return true
	return _check(false, "battle ready")

func _nut(cell: PlantCell) -> Plant000Base:
	_card.set_card_cool_end()
	_card.judge_card_ready()
	_game.hand_manager._click_card(_card)
	var ok: bool = _game.hand_manager.hm_character.click_cell(cell)
	_game.hand_manager._cancel_selection()
	_check(ok, "plant native wallnut")
	return cell.plant_in_cell[CharacterRegistry.PlacePlantInCell.Norm]

## 使用正式出生管线及原生动作；不禁用攻击或移动。
func _enemy(kind: int, cell: PlantCell, tier: StringName = &"") -> Zombie000Base:
	var manager: ZombieManager = _game.zombie_manager
	var row: int = cell.combat_lane
	var modifier: ZombieSpawnModifier = null if tier == &"" else AdventureZombieTierBinding.new(tier)
	var zombie: Zombie000Base = manager.create_norm_zombie(kind, manager.all_zombie_rows[row], {
		Zombie000Base.E_ZInitAttr.Lane: row,
		Zombie000Base.E_ZInitAttr.CurrZombieRowType: cell.get_spawn_terrain_type(),
		Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh: false,
	}, cell.get_spawn_global_position(), Callable(), modifier)
	if _check(is_instance_valid(zombie), "spawn native zombie"):
		zombie.drop_item_component.disable_component(ComponentNormBase.E_IsEnableFactor.Death)
	return zombie

## 通过位置、爬梯状态和真实啃咬信号共同验证越障，而不是只测配置。
func _passed(zombie: Zombie000Base, plant: Plant000Base, tag: String) -> void:
	var climbed := false
	var record := {"bites": 0}
	zombie.attack_component.bite_landed.connect(func(target: Node, _amount: int):
		if target == plant:
			record.bites += 1)
	for frame: int in range(1200):
		if not is_instance_valid(zombie) or not is_instance_valid(plant):
			break
		climbed = climbed or zombie.move_component.ladder_state != MoveComponent.E_LadderState.None
		if zombie.global_position.x < plant.global_position.x - 45.0 and zombie.move_component.ladder_state == MoveComponent.E_LadderState.None:
			_check(climbed and record.bites == 0, tag + " climbs without biting")
			print("LADDER_PASS ", tag, " frames=", frame)
			return
		await get_tree().physics_frame
	_check(false, tag + " crossing timed out: climbed=" + str(climbed) + " bites=" + str(record.bites) + " x=" + str(zombie.global_position.x if is_instance_valid(zombie) else -1))

func _crossing(index: int) -> void:
	var tier: StringName = TIERS[index]
	var tag: String = str(tier) if tier != &"" else "legacy"
	var cell: PlantCell = _at(2, 4)
	var plant: Plant000Base = _nut(cell)
	var carrier: Zombie000Base = _enemy(CARRIER, _at(2, 5), tier)
	if not _check(await _until(func(): return is_instance_valid(cell.ladder), 720), tag + " actual ladder placement"):
		await _clear()
		return
	var placed: Ladder = cell.ladder
	_check(placed.max_hp == HP[index] and placed.current_hp == HP[index], tag + " placed HP")
	_check(((placed.get_node("Area2DReal") as Area2D).collision_layer & 512) != 0 if HP[index] > 0 else ((placed.get_node("Area2DReal") as Area2D).collision_layer & 512) == 0, tag + " projectile layer")
	_check(is_instance_valid(plant) and (plant.process_mode == Node.PROCESS_MODE_DISABLED) == (index >= 3), tag + " nullification")
	await _passed(carrier, plant, tag + " carrier")
	if is_instance_valid(plant) and is_instance_valid(placed):
		var follower: Zombie000Base = _enemy(WALKER, _at(2, 5))
		await _passed(follower, plant, tag + " follower")
	if is_instance_valid(plant) and is_instance_valid(placed):
		placed.ladder_death()
		await _frames(2)
		_check(not is_instance_valid(cell.ladder), tag + " removes ladder")
		_check((plant.process_mode == Node.PROCESS_MODE_DISABLED) == (index == 5), tag + " removal nullification")
		var after: Zombie000Base = _enemy(WALKER, _at(2, 5))
		_check(await _until(func(): return after.attack_component.detect_component.enemy_can_be_attacked == plant, 720), tag + " resumes targeting after removal")
	await _clear()

## 架梯当帧撤销已经命中的僵尸；同格拆除立即恢复通行阻挡。
func _contact_transition() -> void:
	var cell: PlantCell = _at(2, 4)
	var plant: Plant000Base = _nut(cell)
	var walker: Zombie000Base = _enemy(WALKER, _at(2, 5))
	var detect: DetectComponent = walker.attack_component.detect_component
	if not _check(await _until(func(): return detect.enemy_can_be_attacked == plant, 720), "walker had live target"):
		await _clear()
		return
	_check(walker.attack_component.is_attack_res, "walker was biting before placement")
	var first: Ladder = cell.be_ladder(&"veteran", plant)
	if not _check(is_instance_valid(first), "place ladder with existing attacker"):
		await _clear()
		return
	_check(detect.enemy_can_be_attacked == null and not walker.attack_component.is_attack_res, "placement invalidates cached bite synchronously")
	_check(walker.move_component.is_move, "placement releases movement immediately")
	_check(first.take_damage(2000) == 2000 and not first.allows_passage() and cell.ladder == null, "projectile destruction closes passage synchronously")
	_check(await _until(func(): return detect.enemy_can_be_attacked == plant, 90), "overlapping walker retargets after destruction")
	var second: Ladder = cell.be_ladder(&"veteran", plant)
	_check(is_instance_valid(second), "place again")
	if is_instance_valid(second):
		_check(detect.enemy_can_be_attacked == null, "replacement invalidates target")
		# 冰车和巨人仍按原生不可爬梯资格处理架梯格。
		for kind: int in [CharacterRegistry.ZombieType.Z013Zamboni, CharacterRegistry.ZombieType.Z024Gargantuar]:
			var heavy: Zombie000Base = _enemy(kind, _at(2, 5))
			_check(heavy.is_ignore_ladder and heavy.attack_component.detect_component._matches_candidate(plant), "non-climber retains plant target " + str(kind))
			heavy.retire_from_battle()
		await _passed(walker, plant, "already biting walker")
	await _clear()
