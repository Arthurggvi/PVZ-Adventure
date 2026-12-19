## Real board regression for the native grave-buster lifecycle.
extends "res://tests/adventure/test_squash_promotions.gd"

const BUSTER := CharacterRegistry.PlantType.P012GraveBuster
const PVZ2 := preload("res://scenes/item/game_scenes_item/pvz2_attackable_tombstone.tscn")
const DUKE := preload("res://scenes/item/game_scenes_item/white_duke_tombstone.tscn")

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("grave-buster-audit"), "isolated user directory"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	if await _open_board():
		var cell: PlantCell = _at(1, 4)
		_check(not _condition().judge_is_can_plant(cell, BUSTER), "empty tile rejects buster")
		await _success(cell, null)
		await _success(cell, PVZ2)
		await _success(cell, DUKE)
		await _interrupt(cell, false)
		await _interrupt(cell, true)
		await _destroy_target(cell)
		await _pause_and_freeze(cell)
	print("GRAVE_BUSTER_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)

func _open_board() -> bool:
	var level: ResourceLevelData = load("res://resources/level_date_resource/mode_adventure/adventure_01_day.tres").duplicate(true)
	level.is_day = true
	level.look_show_zombie = false
	level.can_choosed_card = false
	level.monster_mode = ConstLevelData.E_MonsterMode.Null
	level.is_day_sun = false
	level.start_sun = 50000
	level.prechosen_cards = [ResourceCardReference.create(ResourceCardReference.CardType.Plant, BUSTER)]
	Global.game_para = level
	if not _check(get_tree().change_scene_to_file("res://scenes/main/MainGame01Front.tscn") == OK, "open actual board"):
		return false
	for _frame: int in range(480):
		await get_tree().physics_frame
		_game = Global.main_game
		if is_instance_valid(_game) and _game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME:
			var slots: CardSlotBattle = _game.card_manager.card_slot_battle
			if slots != null and not slots.curr_cards.is_empty() and slots.curr_cards[0].card_context == Card.CardContext.Battle:
				_card = slots.curr_cards[0]
				return true
	return _check(false, "battle card ready")

func _condition() -> ResourcePlantCondition:
	return Global.character_registry.get_plant_info(BUSTER, CharacterRegistry.PlantInfoAttribute.PlantConditionResource)

func _place_buster(cell: PlantCell) -> Plant012GraveBuster:
	_card.set_card_cool_end()
	_card.judge_card_ready()
	var slots: CardSlotBattle = _game.card_manager.card_slot_battle
	var sun_before: int = slots.sun_value
	_game.hand_manager._click_card(_card)
	var placed: bool = _game.hand_manager.hm_character.click_cell(cell)
	_game.hand_manager._cancel_selection()
	if not _check(placed, "real card placed"):
		return null
	_check(sun_before - slots.sun_value == 75, "75 sun charged")
	var plant := cell.plant_in_cell.get(CharacterRegistry.PlacePlantInCell.Norm) as Plant012GraveBuster
	_check(plant != null and plant.hp_component.max_hp == 300, "300 base HP")
	_check(not _condition().judge_is_can_plant(cell, BUSTER), "duplicate placement rejected")
	_check(not plant.can_relocate(), "relocation rejected")
	return plant

func _drops() -> Node2D:
	return _game.drop_item_manager.dim_coin.all_drop_coin_parent

func _coin_count() -> int:
	return _drops().get_children().filter(func(n): return n is Coin and not n.is_queued_for_deletion()).size()

func _clean_drops() -> void:
	for item: Node in _drops().get_children():
		item.queue_free()
	await _frames(3)

func _success(cell: PlantCell, scene: PackedScene) -> void:
	var grave: TombStone = cell.create_tombstone(scene)
	if not _check(is_instance_valid(grave), "grave created"):
		return
	var plant: Plant012GraveBuster = _place_buster(cell)
	if plant == null:
		return
	var initial_mask: float = grave.tombstone_mask.position.y
	var original_bottom: float = initial_mask + grave.tombstone_mask.size.y
	await _frames(65)
	_check(is_instance_valid(grave) and grave.tombstone_mask.position.y >= initial_mask, "progressive clip")
	var clip_y: float = grave.tombstone_mask.position.y
	var actual_jaw: Vector2 = plant._eating_visual.mouth_world()
	var actual_clip: Vector2 = grave.tombstone_mask.global_position
	_check(absf(actual_jaw.x - grave.grave_buster_art_bounds().get_center().x) < 1.0, "jaw x follows visible stone center")
	_check(absf(actual_jaw.y - actual_clip.y) < 1.0, "clip follows actual jaw y")
	_check(absf(original_bottom - clip_y - grave.tombstone_mask.size.y) < 0.1, "clip preserves baseline bottom")
	grave.set_grave_buster_visual(plant)
	_check(is_equal_approx(grave.tombstone_mask.position.y, clip_y), "duplicate visual is idempotent")
	await _frames(200)
	_check(is_instance_valid(grave) and _coin_count() == 0, "still present before 4.5s")
	await _frames(8)
	_check(not is_instance_valid(cell.tombstone) and not is_instance_valid(plant), "target and eater consumed")
	_check(cell.can_common_plant, "ordinary planting restored")
	_check(_coin_count() == 1 and _drops().get_child_count() == 1, "exactly one monetary drop")
	if _coin_count() == 1:
		_check((_drops().get_child(0) as Coin).coin_value == 10, "silver coin value 10")
	print("GRAVE_CASE success ", scene.resource_path if scene != null else "legacy")
	await _clean_drops()

func _interrupt(cell: PlantCell, after_visual: bool) -> void:
	var grave: TombStone = cell.create_tombstone(PVZ2)
	var mask_y: float = grave.tombstone_mask.position.y
	var plant: Plant012GraveBuster = _place_buster(cell)
	if plant == null:
		return
	if after_visual:
		await _frames(70)
		(grave as PvZ2AttackableTombstone).damage_receiver.be_attacked_bullet(20)
		plant.be_shovel_kill()
	else:
		plant.be_attacked_bullet(300)
	plant.character_death()
	await _frames(3)
	_check(is_instance_valid(grave) and cell.tombstone == grave, "interruption retains grave")
	_check(grave.tombstone_mask.position.y == mask_y, "mask restored exactly")
	_check(grave.get_current_hp() == (680 if after_visual else 700), "grave HP unaffected except real attacks")
	_check(_condition().judge_is_can_plant(cell, BUSTER), "interrupted target reusable")
	await _frames(275)
	_check(_coin_count() == 0, "no delayed reward after death")
	grave.tombstone_death()
	await _frames(3)

func _destroy_target(cell: PlantCell) -> void:
	var grave := cell.create_tombstone(PVZ2) as PvZ2AttackableTombstone
	var plant: Plant012GraveBuster = _place_buster(cell)
	if plant == null:
		return
	await _frames(60)
	grave.damage_receiver.be_attacked_bullet(700)
	_check(plant.is_death, "target destroyed cancels immediately")
	await _frames(3)
	var replacement: TombStone = cell.create_tombstone(DUKE)
	await _frames(280)
	_check(is_instance_valid(replacement) and cell.tombstone == replacement, "old eater cannot consume replacement")
	_check(_coin_count() == 0, "external destruction gives no buster coin")
	replacement.tombstone_death()
	await _frames(3)

func _pause_and_freeze(cell: PlantCell) -> void:
	var grave: TombStone = cell.create_tombstone()
	var plant: Plant012GraveBuster = _place_buster(cell)
	if plant == null:
		return
	await _frames(60)
	var elapsed: float = plant._elapsed
	get_tree().paused = true
	await _frames(60)
	get_tree().paused = false
	_check(is_equal_approx(plant._elapsed, elapsed), "tree pause freezes eating")
	plant.update_speed_factor(0.0, Character000Base.E_Influence_Speed_Factor.IceFreezeSpeed)
	await _frames(60)
	_check(is_equal_approx(plant._elapsed, elapsed), "freeze stops eating")
	plant.update_speed_factor(1.0, Character000Base.E_Influence_Speed_Factor.IceFreezeSpeed)
	await _frames(215)
	_check(not is_instance_valid(grave) and _coin_count() == 1, "resume completes once")
	await _clean_drops()
