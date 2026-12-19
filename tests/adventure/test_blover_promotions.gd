## 三叶草书目、真实棋盘、出屏回调和限时来源的回归。
extends "res://tests/adventure/test_squash_promotions.gd"
const P = CharacterRegistry.PlantType
const Factor = Character000Base.E_Influence_Speed_Factor
const Library = preload("res://scripts/adventure/library/library_rules.gd")
const Field = preload("res://scripts/adventure/research/blover_wind_field.gd")
const BOOK_IDS = [["breath", "cold_front"], ["solar", "space_glide"], ["spring", "north_wind"], ["gale", "tailwind"]]
var _slots: CardSlotBattle

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("blover-audit"), "isolated profile"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	_books()
	if await _open_board():
		await _distance_and_solar()
		await _clear()
		await _cold_and_haste()
		await _clear()
		await _field_and_spring()
		await _clear()
	print("BLOVER_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)

func _record(suffixes: Array[String]) -> PlantCardInstance:
	var record := PlantCardInstance.new()
	record.uid = "PC000028"
	record.plant_type = P.P028Blover
	record.stars = 10
	for i: int in range(suffixes.size()):
		record.set_promotion(i + 1, "promotion_blover_" + suffixes[i])
	return record

func _books() -> void:
	var base: float = float(Global.character_registry.get_plant_info(P.P028Blover, CharacterRegistry.PlantInfoAttribute.CoolTime))
	_check(is_equal_approx(base, 10.5), "native CD 10.5")
	for mask: int in range(16):
		var chosen: Array[String] = []
		for tier: int in range(4):
			var record := _record(chosen)
			var options: Array[Dictionary] = AdventurePromotionCatalog.options(record)
			_check(options.size() == 2, "two legal branches at every tier")
			for suffix: String in BOOK_IDS[tier]:
				var id: String = "promotion_blover_" + suffix
				_check(ItemRegistry.has_item(id) and Library.pool(tier + 1, P.P028Blover).has(id), "inventory and library " + id)
			chosen.append(BOOK_IDS[tier][(mask >> tier) & 1])
		var record := _record(chosen)
		_check(AdventurePromotionCatalog.is_valid_chain(record), "valid combination")
		var stats: Dictionary = AdventureResearchBattleEffects.new().card_stats(record.to_dict(), 100, base)
		var expected: float = (base + (5.0 if "solar" in chosen else 0.0) + (4.0 if "gale" in chosen else 0.0)) * (0.5 if "spring" in chosen else 1.0)
		_check(is_equal_approx(float(stats.cooldown), expected) and int(stats.sun_cost) == (25 if "spring" in chosen else 100), "cost and cooldown " + str(chosen))

func _open_board() -> bool:
	var level: ResourceLevelData = load("res://resources/level_date_resource/mode_adventure/adventure_03_pool.tres").duplicate(true)
	level.is_day = true
	level.look_show_zombie = false
	level.can_choosed_card = false
	level.monster_mode = ConstLevelData.E_MonsterMode.Null
	level.is_day_sun = false
	level.start_sun = 5000
	level.prechosen_cards = [ResourceCardReference.create(ResourceCardReference.CardType.Plant, P.P028Blover),
		ResourceCardReference.create(ResourceCardReference.CardType.Plant, P.P001PeaShooterSingle)]
	Global.game_para = level
	if not _check(get_tree().change_scene_to_file("res://scenes/main/MainGame02Back.tscn") == OK, "open actual board"):
		return false
	for _frame: int in range(500):
		await get_tree().physics_frame
		_game = Global.main_game
		if is_instance_valid(_game) and _game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME:
			_slots = _game.card_manager.card_slot_battle
			if is_instance_valid(_slots) and _slots.curr_cards.size() >= 2 and _slots.curr_cards[0].card_context == Card.CardContext.Battle:
				return true
	return _check(false, "battle cards ready")

func _blover(suffixes: Array[String], row: int = 0, col: int = 1) -> Plant028Blover:
	var profile := PlantSpawnProfile.create(_record(suffixes).to_dict(), AdventureResearchBattleEffects.new())
	var plant := _at(row, col).create_plant(P.P028Blover, false, false, false, false, profile) as Plant028Blover
	_check(is_instance_valid(plant), "spawn actual blover")
	return plant

func _distance_and_solar() -> void:
	var sunflower := _at(0, 0).create_plant(P.P002SunFlower, false, false)
	var sun: CreateSunComponent = CreateSunComponent.for_plant(sunflower)
	sun.create_sun_timer.stop()
	var zombie := _spawn(_at(0, 7), 10000)
	await _frames(3)
	var width: float = _game.board.cell_width_at(zombie.global_position, zombie.lane)
	var right: float = AdventureZombieWindGust._visible_right(zombie)
	zombie.global_position.x = right - 2.0 * width
	var start: float = zombie.global_position.x
	var blover := _blover(["breath", "solar", "spring", "gale"])
	blover.blow_away_fog()
	_check(_game.suns.get_child_count() == 0, "no solar before actual exit")
	await _frames(30)
	_check(is_instance_valid(zombie) and not zombie.is_death, "ground wind exile remains alive")
	_check(absf(zombie.global_position.x - start - 6.0 * width) < 1.5, "breath + gale = six ground cells")
	_check(_game.suns.get_child_count() == 1, "one actual exit yields one sunflower sun")
	blover.blow_away_fog()
	await _frames(5)
	_check(_game.suns.get_child_count() == 1, "animation duplicate cannot pay twice")

func _cold_and_haste() -> void:
	var pea := _at(1, 1).create_plant(P.P001PeaShooterSingle, false, false)
	var sunflower := _at(0, 0).create_plant(P.P002SunFlower, false, false)
	var zombie := _spawn(_at(0, 3), 10000)
	await _frames(3)
	var before_production: float = sunflower.production_speed_product(sunflower.speed_factor_product())
	var blover := _blover(["cold_front", "solar", "north_wind", "tailwind"])
	blover.blow_away_fog()
	_check(float(zombie.influence_speed_factors.get(Factor.IceDecelerateSpeed, 1.0)) < 1.0, "five-second slow applied")
	_check(is_equal_approx(AdventureFreezeChargeEffect.active_points(zombie), 5.0), "north wind five freeze points")
	_check(is_equal_approx(zombie.hp_component.effective_degradation_fraction(), 0.2), "north wind degradation")
	_check(is_equal_approx(float(pea.influence_speed_factors.get(Factor.BloverTailwind, 1.0)), 5.0), "five-fold attack rate")
	_check(is_equal_approx(sunflower.production_speed_product(sunflower.speed_factor_product()), before_production), "production unaffected")
	await _frames(312)
	_check(is_equal_approx(float(pea.influence_speed_factors.get(Factor.BloverTailwind, 1.0)), 1.0), "haste expires independently")

func _field_and_spring() -> void:
	var zombie := _spawn(_at(0, 3), 10000)
	await _frames(3)
	var blover_card: Card
	var pea_card: Card
	for card: Card in _slots.curr_cards:
		if card.card_reference.content_id == P.P028Blover:
			blover_card = card
		elif card.card_reference.content_id == P.P001PeaShooterSingle:
			pea_card = card
	if not _check(is_instance_valid(blover_card) and is_instance_valid(pea_card), "both cards found"):
		return
	blover_card.set_card_cool_end()
	pea_card.set_card_cool_end()
	blover_card.add_cooldown_penalty(10.0)
	pea_card.add_cooldown_penalty(10.0)
	var blover := _blover(["breath", "space_glide", "spring", "tailwind"])
	var width: float = _game.board.cell_width_at(zombie.global_position, zombie.lane)
	var start: float = zombie.global_position.x
	blover.blow_away_fog()
	_check(is_equal_approx(blover_card.battle_remaining_cooldown(), 10.0), "all blover cards excluded")
	_check(is_equal_approx(pea_card.battle_remaining_cooldown(), 5.0), "other plant card minus five seconds")
	await _frames(32)
	var after_gust: float = zombie.global_position.x
	_check(after_gust > start + 2.9 * width, "initial gust completed")
	await _frames(200)
	var expected: float = 3.0 * width + 3.0 * Field.REFERENCE_SPEED
	_check(absf(zombie.global_position.x - start - expected) < 2.0, "three seconds integrated wind pressure")
	var field := _game.get_node_or_null(NodePath(Field.NODE_NAME))
	_check(is_instance_valid(field) and not field.is_physics_processing(), "field becomes idle after expiry")
