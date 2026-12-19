## 初代地刺原生逻辑回归。只在隔离存档的正式草坪运行。
extends "res://tests/adventure/test_squash_promotions.gd"

const SPIKE := CharacterRegistry.PlantType.P022Caltrop
const ROCK := CharacterRegistry.PlantType.P047SpikeRock
const NORM := CharacterRegistry.ZombieType.Z001Norm
const ICE := CharacterRegistry.ZombieType.Z013Zamboni
const CAT := CharacterRegistry.ZombieType.Z023Catapult
const GIANT := CharacterRegistry.ZombieType.Z024Gargantuar

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("spike-audit"), "isolated user directory"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	_check(Global.character_registry.get_plant_info(SPIKE, CharacterRegistry.PlantInfoAttribute.SunCost) == 100, "spike costs 100")
	if await _open_board():
		await _pulse_test(false)
		await _pulse_test(true)
		await _armor()
		await _durability()
		await _fractional_durability()
		await _vehicle(ICE)
		await _vehicle(CAT)
		await _vehicle_overlap(ICE)
		await _vehicle_overlap(CAT)
	print("SPIKE_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)

func _open_board() -> bool:
	var level: ResourceLevelData = load("res://resources/level_date_resource/mode_adventure/adventure_01_day.tres").duplicate(true)
	level.is_day = true
	level.look_show_zombie = false
	level.can_choosed_card = false
	level.monster_mode = ConstLevelData.E_MonsterMode.Null
	level.is_day_sun = false
	level.start_sun = 50000
	level.prechosen_cards = [
		ResourceCardReference.create(ResourceCardReference.CardType.Plant, SPIKE),
		ResourceCardReference.create(ResourceCardReference.CardType.Plant, ROCK)]
	Global.game_para = level
	if not _check(get_tree().change_scene_to_file("res://scenes/main/MainGame01Front.tscn") == OK, "open lawn"):
		return false
	for index: int in range(480):
		await get_tree().physics_frame
		_game = Global.main_game
		if is_instance_valid(_game) and _game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME:
			var slots: CardSlotBattle = _game.card_manager.card_slot_battle
			if slots != null and slots.curr_cards.size() >= 2 and slots.curr_cards[0].card_context == Card.CardContext.Battle:
				return true
	return _check(false, "cards ready")

func _place_spike(kind: int, cell: PlantCell) -> Plant000Base:
	var selected: Card
	for card: Card in _game.card_manager.card_slot_battle.curr_cards:
		if card.card_reference.content_id == kind:
			selected = card
			break
	if not _check(is_instance_valid(selected), "card exists %d" % kind):
		return null
	selected.set_card_cool_end()
	selected.judge_card_ready()
	_game.hand_manager._click_card(selected)
	var planted: bool = _game.hand_manager.hm_character.click_cell(cell)
	_game.hand_manager._cancel_selection()
	if not _check(planted, "placed %d" % kind):
		return null
	return cell.plant_in_cell.get(CharacterRegistry.PlacePlantInCell.Norm) as Plant000Base

func _make_spike(rock: bool, cell: PlantCell) -> Plant000Base:
	var plant: Plant000Base = _place_spike(SPIKE, cell)
	if rock and is_instance_valid(plant):
		await _frames(3)
		return _place_spike(ROCK, cell)
	return plant

func _enemy(kind: int, cell: PlantCell, health: int = 0) -> Zombie000Base:
	var manager: ZombieManager = _game.zombie_manager
	var row: int = cell.combat_lane
	var zombie: Zombie000Base = manager.create_norm_zombie(kind, manager.all_zombie_rows[row], {
		Zombie000Base.E_ZInitAttr.Lane: row,
		Zombie000Base.E_ZInitAttr.CurrZombieRowType: cell.get_spawn_terrain_type(),
		Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh: false,
	}, cell.get_spawn_global_position())
	if _check(is_instance_valid(zombie), "spawn zombie %d" % kind):
		zombie.move_component.update_move_factor(true, MoveComponent.E_MoveFactor.IsDisable)
		zombie.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
		zombie.drop_item_component.disable_component(ComponentNormBase.E_IsEnableFactor.Death)
		if health > 0:
			zombie.hp_component.max_hp = health
			zombie.hp_component.curr_hp = health
	return zombie

func _pulse_test(rock: bool) -> void:
	var cell: PlantCell = _at(1, 4)
	var plant: Plant000Base = await _make_spike(rock, cell)
	if plant == null:
		await _clear()
		return
	var target: Zombie000Base = _enemy(NORM, cell, 10000)
	var second: Zombie000Base = _enemy(NORM, cell, 10000)
	var other: Zombie000Base = _enemy(NORM, _at(2, 4), 10000)
	# AnimationTree uses idle processing. Measure consecutive actual damage events, not
	# the number of events inside a physics-frame window with ambiguous endpoints.
	var previous: int = target.hp_component.curr_hp
	var previous_second: int = second.hp_component.curr_hp
	var hits: Array[int] = []
	var per_cycle: int = 2 if rock else 1
	for frame: int in range(600):
		await get_tree().process_frame
		var current: int = target.hp_component.curr_hp
		var current_second: int = second.hp_component.curr_hp
		if current < previous:
			_check(previous - current == 20 and previous_second - current_second == 20, "same-frame multi-target hit")
			hits.append(frame)
			if hits.size() >= per_cycle * 4 + 1:
				break
		previous = current
		previous_second = current_second
	_check(hits.size() == per_cycle * 4 + 1, "enough hits rock=%s" % rock)
	for index: int in range(per_cycle, hits.size()):
		_check(absi(hits[index] - hits[index - per_cycle] - 60) <= 2, "one-second cycle rock=%s" % rock)
	print("SPIKE_PULSE rock=", rock, " hit_frames=", hits)
	_check(other.hp_component.curr_hp == 10000, "only own row")
	_check(not plant.is_death, "not eaten")
	await _clear()

func _armor() -> void:
	var cell: PlantCell = _at(1, 4)
	var plant: Plant000Base = await _make_spike(false, cell)
	if plant == null:
		await _clear()
		return
	var bucket: Zombie000Base = _enemy(CharacterRegistry.ZombieType.Z005Bucket, cell, 10000)
	var door: Zombie000Base = _enemy(CharacterRegistry.ZombieType.Z007ScreenDoor, cell, 10000)
	var bucket_hp: HpComponentZombie = bucket.hp_component as HpComponentZombie
	var door_hp: HpComponentZombie = door.hp_component as HpComponentZombie
	var bucket_start: int = bucket_hp.curr_hp_armor1
	var door_start: int = door_hp.curr_hp_armor2
	await _frames(160)
	_check(bucket_hp.curr_hp == 10000 and bucket_hp.curr_hp_armor1 < bucket_start, "bucket armor first")
	_check(door_hp.curr_hp < 10000 and door_hp.curr_hp_armor2 == door_start, "screen door bypassed")
	await _clear()

func _fractional_durability() -> void:
	var plant: Plant000Base = await _make_spike(true, _at(1, 4))
	if plant == null:
		await _clear()
		return
	plant.hp_component.max_hp = 451
	plant.hp_component.curr_hp = 451
	for index: int in range(8):
		plant.be_flattened_from_enemy(null)
		_check(not plant.is_death, "scaled durability survives %d" % (index + 1))
	plant.be_flattened_from_enemy(null)
	_check(plant.is_death, "scaled durability ninth crush")
	await _clear()

func _durability() -> void:
	var cell: PlantCell = _at(1, 4)
	var plant: Plant000Base = await _make_spike(true, cell)
	if plant == null:
		await _clear()
		return
	var giant: Zombie000Base = _enemy(GIANT, _at(1, 7), 10000)
	_check(plant.hp_component.max_hp == 450, "450 base durability")
	for index: int in range(8):
		plant.be_flattened_from_enemy(giant)
		_check(not plant.is_death and plant.hp_component.curr_hp == 450 - (index + 1) * 50, "crush %d" % (index + 1))
	plant.be_flattened_from_enemy(giant)
	_check(plant.is_death, "ninth crush kills")
	_check(giant.hp_component.curr_hp == 10000, "no lethal counter on giant")
	await _clear()
	var regular: Plant000Base = await _make_spike(false, cell)
	if regular != null:
		regular.be_flattened_from_enemy(null)
		_check(regular.is_death, "null-source crush")
	await _clear()

func _vehicle(kind: int) -> void:
	var cell: PlantCell = _at(1, 4)
	var plant: Plant000Base = await _make_spike(true, cell)
	if plant == null:
		await _clear()
		return
	var vehicle: Zombie000Base = _enemy(kind, _at(1, 7), 2500)
	plant.be_flattened_from_enemy(vehicle)
	_check(not vehicle.is_death and vehicle.hp_component.curr_hp == 700, "nonlethal 1800 spike %d" % kind)
	_check(plant.hp_component.curr_hp == 400, "first vehicle consumes 50")
	plant.be_flattened_from_enemy(vehicle)
	_check(vehicle.is_death and vehicle.get("is_caltrop") == true, "lethal pop %d" % kind)
	_check(plant.hp_component.curr_hp == 350, "second vehicle hit consumes 50")
	await _frames(100)
	_check(is_instance_valid(vehicle), "pop remains visible before 2.8s %d" % kind)
	await _frames(85)
	_check(not is_instance_valid(vehicle), "pop removed after 2.8s %d" % kind)
	await _clear()

func _vehicle_overlap(kind: int) -> void:
	var cell: PlantCell = _at(1, 4)
	var plant: Plant000Base = await _make_spike(false, cell)
	if plant == null:
		await _clear()
		return
	var vehicle: Zombie000Base = _enemy(kind, cell)
	# 对投篮车使用真正的地刺检测；造冰车组件保持原生逐帧碾压。
	if kind == ICE:
		vehicle.attack_component.enable_component(ComponentNormBase.E_IsEnableFactor.Character)
	await _frames(120)
	_check(is_instance_valid(vehicle) and vehicle.is_death and vehicle.get("is_caltrop") == true, "active pulse pops %d" % kind)
	_check(not is_instance_valid(plant) or plant.is_death, "regular spike consumed")
	await _clear()
