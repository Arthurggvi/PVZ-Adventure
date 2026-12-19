## 墓碑吞噬者转职真实棋盘回归。
extends "res://tests/adventure/test_grave_buster_original.gd"

const Rewards = preload("res://scripts/adventure/research/grave_buster_rewards.gd")
const PEASHOOTER := CharacterRegistry.PlantType.P001PeaShooterSingle
const PREFIX := "promotion_grave_"

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("grave-buster-audit"), "isolated user directory"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	_books()
	if await _open_board():
		var cell: PlantCell = _at(1, 4)
		await _rest_and_solar(cell)
		await _rich_cap(cell)
		await _recycling(cell)
		await _cleanup_service(cell)
		await _living(cell)
		await _dead(cell)
		await _lost_targets(cell)
	print("GRAVE_PROMOTIONS_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)

func _books() -> void:
	var record := PlantCardInstance.new()
	record.uid = "PC000012"
	record.plant_type = BUSTER
	record.stars = 10
	for tier: int in range(1, 5):
		var options: Array[Dictionary] = AdventurePromotionCatalog.options(record)
		_check(options.size() == 2 and LibraryRules.pool(tier, BUSTER).size() == 2, "two books tier %d" % tier)
		for book: Dictionary in options:
			_check(ItemRegistry.has_item(book.id), "registered " + str(book.id))
		if not options.is_empty():
			record.set_promotion(tier, str(options[0].id))
	_check(AdventurePromotionCatalog.is_valid_chain(record), "valid four-tier chain")

func _grave_profile(suffixes: Array[String]) -> PlantSpawnProfile:
	var record := PlantCardInstance.new()
	record.uid = "PC000012"
	record.plant_type = BUSTER
	record.stars = 10
	for index: int in range(suffixes.size()):
		record.set_promotion(index + 1, PREFIX + suffixes[index])
	return PlantSpawnProfile.create(record.to_dict(), AdventureResearchBattleEffects.new())

func _use(cell: PlantCell, suffixes: Array[String]) -> Plant012GraveBuster:
	_card.plant_spawn_profile = _grave_profile(suffixes)
	_card.set_card_cool_end()
	_card.judge_card_ready()
	_game.hand_manager._click_card(_card)
	var placed: bool = _game.hand_manager.hm_character.click_cell(cell)
	_game.hand_manager._cancel_selection()
	if not _check(placed, "placement " + str(suffixes)):
		return null
	for plant: Plant000Base in cell.living_plants(true):
		if plant is Plant012GraveBuster:
			return plant
	_check(false, "actual buster created")
	return null

func _reset() -> void:
	await _clear()
	await _clean_drops()

func _rest_and_solar(cell: PlantCell) -> void:
	var grave: TombStone = cell.create_tombstone()
	var plant: Plant012GraveBuster = _use(cell, ["rest","solar"])
	if plant == null:
		return
	var hp: int = plant.hp_component.curr_hp
	_check(plant.hp_component.is_damage_immune(), "rest immunity")
	plant.be_attacked_bullet(99999)
	plant.be_flattened()
	plant.be_attack_to_death()
	_check(not plant.is_death and plant.hp_component.curr_hp == hp, "immune to damage and crush")
	var duration: float = 4.5 / plant.speed_factor_product()
	_check(plant.speed_factor_product() >= 1.5, "50 percent speedup")
	await _frames(int(duration * 60.0) + 5)
	_check(not is_instance_valid(grave) and _sun_value() == 125 and _coin_count() == 1, "solar and original coin")
	await _reset()

func _rich_cap(cell: PlantCell) -> void:
	var plain: Dictionary = _grave_profile([]).card_stats(75, 7.5)
	var memory: Dictionary = _grave_profile(["memory"]).card_stats(75, 7.5)
	_check(int(plain.sun_cost) - int(memory.sun_cost) == 50, "memory sun discount")
	_check(is_equal_approx(float(plain.cooldown) * 0.5, float(memory.cooldown)), "memory cooldown half")
	_game.set_meta(Rewards.RICH_COUNT, 993)
	cell.create_tombstone()
	var plant: Plant012GraveBuster = _use(cell, ["memory","rich"])
	if plant == null:
		return
	await _frames(285)
	_check(_coin_count() == 6 and int(_game.get_meta(Rewards.RICH_COUNT)) == 998, "five extra coins below cap")
	await _clean_drops()
	cell.create_tombstone()
	plant = _use(cell, ["memory","rich"])
	if plant == null:
		return
	await _frames(285)
	_check(_coin_count() == 3 and int(_game.get_meta(Rewards.RICH_COUNT)) == 1000, "partial extra coins at cap")
	await _clean_drops()
	cell.create_tombstone()
	plant = _use(cell, ["memory","rich"])
	if plant == null:
		return
	await _frames(285)
	_check(_coin_count() == 1 and int(_game.get_meta(Rewards.RICH_COUNT)) == 1000, "cap shared across busters")
	await _reset()

func _recycling(cell: PlantCell) -> void:
	var victim: Plant000Base = cell.create_plant(PEASHOOTER)
	if not _check(is_instance_valid(victim), "victim planted"):
		return
	var expected: int = int(Global.character_registry.get_plant_info(PEASHOOTER, CharacterRegistry.PlantInfoAttribute.SunCost)) * 2 + 125
	var plant: Plant012GraveBuster = _use(cell, ["rest","solar","recycle"])
	if plant == null:
		return
	_check(not victim.is_death and cell.living_plants(true).size() == 2, "victim retained during action")
	await _frames(195)
	_check(not is_instance_valid(victim) and not is_instance_valid(plant), "recycle consumes both")
	_check(_sun_value() == expected and _coin_count() == 0, "double refund plus solar")
	await _reset()

func _cleanup_service(cell: PlantCell) -> void:
	var target: Zombie000Base = _spawn(cell, 500)
	if target == null:
		return
	var profile: PlantSpawnProfile = _grave_profile(["memory","solar","cleanup"])
	var condition: ResourcePlantCondition = profile.placement_condition(_condition())
	_check(not condition.judge_is_can_plant(cell, BUSTER), "500 HP rejected")
	target.hp_component.curr_hp = 499
	_check(condition.judge_is_can_plant(cell, BUSTER), "499 HP accepted")
	var plant: Plant012GraveBuster = _use(cell, ["memory","solar","cleanup"])
	if plant == null:
		return
	var duration: float = _card.cool_time * _card.adventure_cooldown_multiplier
	await _frames(285)
	_check(not is_instance_valid(target), "zombie consumed")
	_check(_sun_value() == 125, "cleanup triggers solar")
	_check(_card._next_placement_cooldown_multipliers.size() == 1, "source card pending penalty")
	cell.create_tombstone()
	var following: Plant012GraveBuster = _use(cell, ["memory","solar","cleanup"])
	if following != null:
		_check(is_equal_approx(_card._cool_timer, duration * 2.0), "following cooldown exactly doubled")
		_check(_card._next_placement_cooldown_multipliers.is_empty(), "one-use penalty consumed")
		following.be_shovel_kill()
		await _frames(3)
		cell.tombstone.tombstone_death()
		await _frames(3)
	await _reset()

func _living(cell: PlantCell) -> void:
	cell.create_tombstone()
	var plant: Plant012GraveBuster = _use(cell, ["rest","solar","recycle","living"])
	if plant == null:
		return
	await _frames(200)
	var generated: Array[Plant000Base] = cell.living_plants(true)
	if _check(generated.size() == 1, "living generates one plant"):
		var profile: PlantSpawnProfile = generated[0].plant_spawn_profile
		_check(profile != null and profile.promotion_tier() == 4 and int(profile.snapshot().stars) == 10, "same stars and real four tier recipe")
	await _reset()

func _dead(cell: PlantCell) -> void:
	cell.create_tombstone()
	var plant: Plant012GraveBuster = _use(cell, ["rest","solar","recycle","dead"])
	if plant == null:
		return
	await _frames(200)
	var allies: Array[Zombie000Base] = []
	for zombie: Zombie000Base in _game.zombie_manager.all_zombies_1d:
		if is_instance_valid(zombie) and zombie.is_hypno:
			allies.append(zombie)
	# The hostile index may exclude friendly units; use actual row children.
	if allies.is_empty():
		for child: Node in _game.zombie_manager.all_zombie_rows[cell.combat_lane].get_children():
			if child is Zombie000Base and child.is_hypno:
				allies.append(child)
	if _check(allies.size() == 1, "dead creates one friendly zombie"):
		_check(allies[0].adventure_tier_id == &"tier5", "real tier five modifier")
		allies[0].retire_from_battle()
	await _reset()

func _lost_targets(cell: PlantCell) -> void:
	var victim: Plant000Base = cell.create_plant(PEASHOOTER)
	var plant: Plant012GraveBuster = _use(cell, ["rest","solar","recycle"])
	if plant == null:
		return
	# Simulate an abrupt removal by another battle system.
	victim.character_death()
	await _frames(4)
	_check(not is_instance_valid(plant) and _sun_value() == 0, "lost plant cancels without rewards")
	await _reset()
	var zombie: Zombie000Base = _spawn(cell, 499)
	plant = _use(cell, ["rest","solar","cleanup"])
	if plant == null:
		return
	zombie.retire_from_battle()
	await _frames(4)
	_check(not is_instance_valid(plant) and _sun_value() == 0, "lost zombie cancels without rewards")
	await _reset()
