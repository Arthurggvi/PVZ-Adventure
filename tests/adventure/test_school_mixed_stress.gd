## 真实四转混合阵容的学校图形压力：不注入弹药，植物按原攻击时钟自然离手。
extends "res://tests/adventure/test_school_ammo_stress.gd"

const P = CharacterRegistry.PlantType
const Z = CharacterRegistry.ZombieType
var _serial: int = 0

func _run() -> void:
	var path: String = OS.get_user_data_dir().replace("\\", "/").to_lower()
	if not _check(path.contains("/_review/school_ammo_20261205/"), "isolated data"):
		get_tree().quit(2)
		return
	if not Global.start_profile_services():
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	var user: String = "mixed-school-" + str(Time.get_ticks_usec())
	if not _check(Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user(), "isolated profile"):
		get_tree().quit(2)
		return
	if not await _open():
		get_tree().quit(1)
		return
	_game.zombie_manager.zombie_wave_manager.suspend_advancement(&"school_mixed_stress")
	_runtime.remaining = 1000.0
	for row: int in range(6):
		_promoted(P.P029SplitPea, row, 0, ["split_pea_2", "split_pea_22", "split_pea_222", "split_pea_2222"])
		_promoted(P.P019ThreePeater, row, 1, ["threepeater_flood", "threepeater_assault", "threepeater_siege", "threepeater_lockdown"])
		_promoted(P.P008PeaShooterDouble, row, 2, ["repeater_deep_blue", "repeater_wrath", "repeater_poor_star", "repeater_hades"])
		if row % 2 == 0:
			_place(P.P001PeaShooterSingle, row, 3)
		else:
			_promoted(P.P052ElectricPeashooter, row, 3, ["electric_pea_charge_pull", "electric_pea_spread", "electric_pea_pulse_split", "electric_pea_matrix"])
	_place(P.P023TorchWood, 0, 5)
	_place(P.P023TorchWood, 2, 5)
	_promoted(P.P038UmbrellaLeaf, 4, 5, ["umbrella_reflect", "umbrella_commander", "umbrella_flower_guard", "umbrella_magic"])
	var enemies: Array[Zombie000Base] = []
	for row: int in range(6):
		for col: int in range(8, 11):
			var cell: PlantCell = _game.board.cell_at(Vector2i(row, col))
			var species: CharacterRegistry.ZombieType = Z.Z001Norm if col == 8 else (Z.Z003Cone if col == 9 else Z.Z005Bucket)
			var zombie: Zombie000Base = _game.zombie_manager.create_skill_zombie(species, row, cell.get_spawn_global_position().x)
			zombie.hp_component.max_hp = 100000
			zombie.hp_component.curr_hp = 100000
			enemies.append(zombie)
	var initial_hp: int = _health(enemies)
	var buffer = _runtime.payload_buffer
	await _sample(480, "mixed_accumulate")
	var native_before: int = buffer.pending_count()
	var tasks_before: int = _runtime.combat_queue.pending_count()
	print("MIXED_STORED native=", native_before, " tasks=", tasks_before, " node_bullets=", _runtime._projectiles.count())
	_check(native_before > 0 and tasks_before > 0, "actual promoted plants produced native and electric snapshots")
	_check(_health(enemies) == initial_hp, "no premature monochrome damage")
	_runtime.request_switch()
	await _sample(380, "mixed_film")
	_check(buffer.released_count > 0 and _runtime.combat_queue.released_count > 0, "native and electric snapshots consumed")
	_check(_health(enemies) < initial_hp, "mixed promoted attacks cause real damage")
	print("MIXED_FILM remaining=", buffer.pending_count(), " compact_admitted=", buffer.compact.admitted, " compact_hits=", buffer.compact.hit_count, " fallback=", buffer.compact.fallback_count, " peak_fallback=", buffer.compact.peak_fallback_step)
	_runtime.request_switch()
	_check(await _wait_settle(Runtime.Phase.MONOCHROME), "mixed array switches back")
	var frozen_hp: int = _health(enemies)
	await _sample(90, "mixed_freeze")
	_check(_health(enemies) == frozen_hp, "mixed array cannot damage mist targets")
	print("SCHOOL_MIXED_RESULT failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)

func _place(species: CharacterRegistry.PlantType, row: int, col: int, profile: PlantSpawnProfile = null) -> Plant000Base:
	var plant: Plant000Base = _game.board.cell_at(Vector2i(row, col)).create_plant(species, false, false, false, false, profile, PlantCell.PlacementOrigin.LevelSetup)
	_check(is_instance_valid(plant), "actual plant %d at %d,%d" % [species, row, col])
	return plant

func _promoted(species: CharacterRegistry.PlantType, row: int, col: int, suffixes: Array[String]) -> void:
	var record := PlantCardInstance.new()
	_serial += 1
	record.uid = "PC%06d" % _serial
	record.plant_type = species
	record.stars = 10
	for i: int in range(suffixes.size()):
		record.set_promotion(i+1, "promotion_" + suffixes[i])
	var profile := PlantSpawnProfile.create(record.to_dict(), AdventureResearchBattleEffects.new())
	_check(profile != null and profile.promotion_tier() == 4, "legal frozen four-promotion card")
	_place(species, row, col, profile)

func _health(enemies: Array[Zombie000Base]) -> int:
	var total: int = 0
	for enemy: Zombie000Base in enemies:
		if is_instance_valid(enemy) and not enemy.is_death:
			total += enemy.hp_component.get_all_hp()
	return total
