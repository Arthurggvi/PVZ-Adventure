## 地刺八本转职书的真实出战回归，复用原生草坪与真实种植事务。
extends "res://tests/adventure/test_spike_original.gd"

const SUFFIXES := [["thorn_road","crown"],["long_road","frost"],["execution","voltage"],["earth","will"]]

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("spike-audit"), "isolated user directory"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	_book_catalog()
	if await _open_board():
		await _thorn_road()
		await _earth_and_execution()
		await _crown()
		await _long_road_voltage()
		await _will(false)
		await _will(true)
		await _will_crush()
	print("SPIKE_PROMOTION_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)

func _book_catalog() -> void:
	var record := PlantCardInstance.new()
	record.uid = "PC000022"
	record.plant_type = SPIKE
	record.stars = 10
	for index: int in range(4):
		var ids: Array[String] = []
		for book: Dictionary in AdventurePromotionCatalog.options(record):
			ids.append(book.id)
		var expected: Array[String] = []
		for suffix: String in SUFFIXES[index]:
			var id: String = "promotion_spike_" + suffix
			expected.append(id)
			_check(ItemRegistry.has_item(id), "inventory book " + id)
		_check(ids == expected and LibraryRules.pool(index + 1, SPIKE) == expected, "catalog and library tier %d" % (index + 1))
		record.set_promotion(index + 1, expected[0])
	_check(AdventurePromotionCatalog.is_valid_chain(record), "legal four tier chain")

func _promoted(cell: PlantCell, suffixes: Array[String]) -> Plant022Caltrop:
	var record := PlantCardInstance.new()
	record.uid = "PC000022"
	record.plant_type = SPIKE
	record.stars = 10
	for index: int in range(suffixes.size()):
		record.set_promotion(index + 1, "promotion_spike_" + suffixes[index])
	for card: Card in _game.card_manager.card_slot_battle.curr_cards:
		if card.card_reference.content_id == SPIKE:
			card.plant_spawn_profile = PlantSpawnProfile.create(record.to_dict(), AdventureResearchBattleEffects.new())
	var plant := _place_spike(SPIKE, cell) as Plant022Caltrop
	if _check(is_instance_valid(plant), "promoted plant exists"):
		await _frames(3)
	return plant

func _thorn_road() -> void:
	var cell: PlantCell = _at(1,4)
	var plant: Plant022Caltrop = await _promoted(cell, ["thorn_road"])
	if plant == null:
		return
	var expected: int = roundi(40.0 * pow(1.05, 10))
	_check(plant.battle_damage(20) == expected, "thorn doubles star-adjusted damage")
	var target: Zombie000Base = _enemy(NORM, cell, 10000)
	var last: int = target.hp_component.curr_hp
	var hits: Array[int] = []
	for frame: int in range(300):
		await get_tree().process_frame
		var current: int = target.hp_component.curr_hp
		if current < last:
			_check(last - current == expected, "thorn actual hit damage")
			hits.append(frame)
			if hits.size() == 5:
				break
		last = current
	_check(hits.size() == 5, "thorn continuous hits")
	for i: int in range(1,hits.size()):
		_check(absi(hits[i]-hits[i-1]-30)<=2,"thorn doubles attack speed")
	print("THORN_HIT_FRAMES=",hits)
	await _clear()

func _earth_and_execution() -> void:
	var cell: PlantCell = _at(1,4)
	var plant: Plant022Caltrop = await _promoted(cell, ["thorn_road","frost","execution","earth"])
	if plant == null:
		return
	plant.get_node("AnimationTree").active = false
	var targets: Array[Zombie000Base] = []
	for index: int in range(6):
		var zombie: Zombie000Base = _enemy(NORM, cell, 10000)
		zombie.hp_component.curr_hp = 8000
		targets.append(zombie)
	await _frames(5)
	var expected: int = (plant.battle_damage(20) + 20) * 6 + 100
	plant._attack_once()
	for target: Zombie000Base in targets:
		_check(target.hp_component.curr_hp == 8000-expected, "earth cap and missing health bonus")
		_check(is_equal_approx(AdventureFreezeChargeEffect.active_points(target),1.0), "frost adds one point")
	print("EARTH_DAMAGE=",expected)
	await _clear()

func _crown() -> void:
	var cell: PlantCell = _at(1,4)
	var plant: Plant022Caltrop = await _promoted(cell, ["crown"])
	if plant == null:
		return
	var max_hp: int = plant.hp_component.max_hp
	var damage: int = floori(max_hp*0.4)
	var car: Zombie000Base = _enemy(ICE, _at(1,7))
	var giant: Zombie000Base = _enemy(GIANT, _at(1,7),10000)
	plant.be_flattened_from_enemy(car)
	_check(car.is_death and plant.hp_component.curr_hp==max_hp-damage and not plant.is_death,"crown vehicle hit")
	plant.be_flattened_from_enemy(giant)
	_check(plant.hp_component.curr_hp==max_hp-2*damage and not plant.is_death,"crown giant hit")
	plant.be_flattened_from_enemy(null)
	_check(plant.is_death,"crown third impact fatal")
	await _clear()

func _long_road_voltage() -> void:
	var cell: PlantCell = _at(1,4)
	var plant: Plant022Caltrop = await _promoted(cell, ["crown","long_road","voltage"])
	if plant == null:
		return
	plant.get_node("AnimationTree").active = false
	var target: Zombie000Base = _enemy(NORM, cell,10000)
	var neighbor: Zombie000Base = _enemy(NORM, _at(1,5),10000)
	await _frames(5)
	var initial: float = target.global_position.x
	plant._attack_once()
	_check(target.global_position.x>initial,"long road pushes target")
	var runtime: Node = _game.bullets.get_node_or_null(^"CactusBattleEffects")
	_check(is_instance_valid(runtime),"voltage shared runtime")
	var prior: int = neighbor.hp_component.curr_hp
	target.be_attacked_bullet(20)
	await _frames(60)
	_check(neighbor.hp_component.curr_hp<prior,"voltage actual electric chain")
	await _clear()

func _will(first_crown: bool) -> void:
	var plant: Plant022Caltrop = await _promoted(_at(1,4), ["crown" if first_crown else "thorn_road","frost","execution","will"])
	if plant == null:
		return
	plant.be_attacked_bullet(plant.hp_component.max_hp*4)
	_check(not plant.is_death and plant.hp_component.curr_hp==1,"will first lethal")
	plant.be_attacked_bullet(99999)
	plant.hp_component.heal(100)
	_check(not plant.is_death and plant.hp_component.curr_hp==1,"will lock and heal rejection")
	await _frames(300)
	plant.be_attacked_bullet(99999)
	_check(not plant.is_death,"will not refreshed or killed at 5s")
	await _frames(330)
	_check(not is_instance_valid(plant) or plant.is_death,"will dies after 10s")
	await _clear()

func _will_crush() -> void:
	var plant: Plant022Caltrop = await _promoted(_at(1,4), ["thorn_road","frost","execution","will"])
	if plant == null:
		return
	plant.be_flattened_from_enemy(null)
	_check(not plant.is_death and plant.hp_component.curr_hp==1,"will intercepts original instant crush")
	await _frames(630)
	_check(not is_instance_valid(plant) or plant.is_death,"crush will expires")
	await _clear()
