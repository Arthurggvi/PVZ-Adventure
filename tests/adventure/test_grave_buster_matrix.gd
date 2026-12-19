## 全16种四转组合，逐条验证墓碑及对应三转目标，共32次真实用卡。
extends "res://tests/adventure/test_grave_buster_promotions.gd"

var _spawned_profiles: Array[PlantSpawnProfile] = []
var _spawned_count: int = 0
var _matrix_cases: int = 0

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("grave-buster-audit"), "isolated user directory"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	seed(121204)
	if await _open_board():
		var cell: PlantCell = _at(1, 4)
		cell.signal_plant_create.connect(_observe_spawn)
		for t1: String in ["rest", "memory"]:
			for t2: String in ["solar", "rich"]:
				for t3: String in ["recycle", "cleanup"]:
					for t4: String in ["living", "dead"]:
						var route: Array[String] = [t1, t2, t3, t4]
						await _matrix_case(cell, route, true)
						await _matrix_case(cell, route, false)
		await _edge_cases(cell)
	print("GRAVE_MATRIX_RESULT=", "PASS" if _failures == 0 else "FAIL", " cases=", _matrix_cases, " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)

func _observe_spawn(cell: PlantCell, kind: int) -> void:
	if kind == BUSTER:
		return
	for plant: Plant000Base in cell.living_plants(true):
		if plant.plant_type == kind and plant.plant_spawn_profile != null:
			_spawned_profiles.append(plant.plant_spawn_profile)
			_spawned_count += 1
			break

func _friendlies() -> Array[Zombie000Base]:
	var result: Array[Zombie000Base] = []
	for row: ZombieRow in _game.zombie_manager.all_zombie_rows:
		for node: Node in row.get_children():
			if node is Zombie000Base and node.is_hypno and not node.is_death and not node.is_queued_for_deletion():
				result.append(node)
	return result

func _reset_matrix() -> void:
	for ally: Zombie000Base in _friendlies():
		ally.retire_from_battle()
	await _reset()
	# Previous generated artillery can outlive its owner; isolate real board cases.
	for projectile: Node in _game.bullets.get_children():
		projectile.queue_free()
	for cell: PlantCell in _game.board.cells():
		if is_instance_valid(cell.tombstone):
			cell.tombstone.tombstone_death()
	await _frames(3)
	_card._next_placement_cooldown_multipliers.clear()
	_game.set_meta(Rewards.RICH_COUNT, 0)

func _matrix_case(cell: PlantCell, route: Array[String], grave_target: bool) -> void:
	var target: Node
	var refund: int = 0
	if grave_target:
		target = cell.create_tombstone(PVZ2)
	elif route[2] == "recycle":
		target = cell.create_plant(PEASHOOTER)
		refund = int(Global.character_registry.get_plant_info(PEASHOOTER, CharacterRegistry.PlantInfoAttribute.SunCost)) * 2
	else:
		target = _spawn(cell, 499)
	if not _check(is_instance_valid(target), "matrix victim " + str(route)):
		await _reset_matrix()
		return
	_spawned_profiles.clear()
	_spawned_count = 0
	var eater: Plant012GraveBuster = _use(cell, route)
	if eater == null:
		await _reset_matrix()
		return
	var duration: float = 4.5 / eater.speed_factor_product()
	var before: int = _failures
	var target_id: int = target.get_instance_id()
	var eater_id: int = eater.get_instance_id()
	await _frames(maxi(1, floori(duration * 60.0) - 4))
	if not (is_instance_valid(eater) and not eater.is_death and is_instance_valid(target)):
		print("MATRIX_EARLY ", str(route), " target=", target_id, " alive=", is_instance_valid(target), " eater=", eater_id, " alive=", is_instance_valid(eater), " bullets=", _game.bullets.get_child_count())
	_check(is_instance_valid(eater) and not eater.is_death and is_instance_valid(target), "not prematurely consumed")
	await _frames(10)
	_check(not is_instance_valid(eater) and not is_instance_valid(target), "exactly completed")
	var expected_coins: int = (1 if grave_target else 0) + (5 if route[1] == "rich" else 0)
	_check(_coin_count() == expected_coins, "matrix coins")
	_check(_sun_value() >= refund + (125 if route[1] == "solar" else 0), "matrix sun")
	if route[3] == "living":
		_check(_spawned_count == 1 and _spawned_profiles.size() == 1, "one real plant created")
		if not _spawned_profiles.is_empty():
			var profile: PlantSpawnProfile = _spawned_profiles[0]
			_check(profile.promotion_tier() == 4 and int(profile.snapshot().stars) == 10, "generated valid stars and four promotions")
		_check(_friendlies().is_empty(), "no unintended zombie")
	else:
		var allies: Array[Zombie000Base] = _friendlies()
		_check(allies.size() == 1 and allies[0].adventure_tier_id == &"tier5", "one real tier5 ally")
		_check(_spawned_count == 0, "no unintended plant")
	var penalty: int = 1 if not grave_target and route[2] == "cleanup" else 0
	_check(_card._next_placement_cooldown_multipliers.size() == penalty, "correct next-use penalty count")
	_matrix_cases += 1
	print("MATRIX ", str(route), " target=", "grave" if grave_target else route[2], " ", "PASS" if before == _failures else "FAIL")
	await _reset_matrix()

func _edge_cases(cell: PlantCell) -> void:
	# Shovel remains authoritative even under rest damage immunity.
	var grave: TombStone = cell.create_tombstone()
	var eater: Plant012GraveBuster = _use(cell, ["rest","solar"])
	if eater != null:
		eater.be_shovel_kill()
		await _frames(3)
		_check(not is_instance_valid(eater) and is_instance_valid(grave), "shovel interrupts invulnerable eater")
		_check(_coin_count() == 0 and _sun_value() == 0, "no reward on shovel")
	await _reset_matrix()
	# Target health may change mid-chew; a healed enemy reaching threshold is not consumed.
	var enemy: Zombie000Base = _spawn(cell, 499)
	eater = _use(cell, ["rest","rich","cleanup","dead"])
	if eater != null:
		await _frames(40)
		enemy.hp_component.max_hp = 800
		enemy.hp_component.curr_hp = 500
		await _frames(4)
		_check(not is_instance_valid(eater) and is_instance_valid(enemy), "healed zombie cancels")
		_check(enemy.action_rate() > 0.0, "control release")
		_check(_coin_count() == 0 and _friendlies().is_empty(), "no cancellation rewards")
	await _reset_matrix()
	# Shared cap must truncate the last reward, not overshoot.
	_game.set_meta(Rewards.RICH_COUNT, 98)
	cell.create_tombstone()
	eater = _use(cell, ["rest","rich"])
	if eater != null:
		await _frames(195)
		_check(_coin_count() == 3 and int(_game.get_meta(Rewards.RICH_COUNT)) == 100, "partial cap 98+2, base coin excluded")
	await _reset_matrix()
	# A previously occupied Norm slot prevents living summons after zombie cleanup.
	var victim: Plant000Base = cell.create_plant(PEASHOOTER)
	enemy = _spawn(cell, 499)
	if is_instance_valid(enemy):
		enemy.hp_component.max_hp = 499
	eater = _use(cell, ["rest","solar","cleanup","living"])
	if eater != null:
		await _frames(195)
		_check(is_instance_valid(victim) and cell.living_plants(true).size() == 1, "summon never overwrites occupant")
	await _reset_matrix()
	# Multiple successful penalties queued; unsuccessful placements do not consume them.
	_card.queue_next_placement_cooldown_multiplier(2.0)
	_card.queue_next_placement_cooldown_multiplier(2.0)
	_card.plant_spawn_profile = _grave_profile(["memory","solar","cleanup"])
	_card.set_card_cool_end()
	_card.judge_card_ready()
	_game.hand_manager._click_card(_card)
	var invalid: bool = _game.hand_manager.hm_character.click_cell(cell)
	_game.hand_manager._cancel_selection()
	_check(not invalid and _card._next_placement_cooldown_multipliers.size() == 2, "invalid click leaves penalties")
	for i: int in range(2):
		cell.create_tombstone()
		eater = _use(cell, ["memory","solar","cleanup"])
		if eater != null:
			var base: float = _card.cool_time * _card.adventure_cooldown_multiplier
			_check(is_equal_approx(_card._cool_timer, base * 2.0), "each penalty doubles one cooldown")
			eater.be_shovel_kill()
			await _frames(3)
			cell.tombstone.tombstone_death()
			await _frames(3)
	_check(_card._next_placement_cooldown_multipliers.is_empty(), "no lingering penalty")
	await _reset_matrix()
