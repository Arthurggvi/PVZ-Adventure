## 真实学校的灰烬与独立持续攻击验收；不访问正式玩家资料。
extends "res://tests/adventure/test_school_dual_phase.gd"

const Species = CharacterRegistry.PlantType
const Dragon = preload("res://scripts/character/plant/plant_055_snapdragon.gd")

func _place(species: CharacterRegistry.PlantType, row: int, col: int, books: Array[String] = []) -> Plant000Base:
	var profile: PlantSpawnProfile = null
	if not books.is_empty():
		var card := PlantCardInstance.new()
		card.uid = "PC%06d" % int(species)
		card.plant_type = species
		card.stars = 10
		for i: int in range(books.size()):
			card.set_promotion(i + 1, books[i])
		profile = PlantSpawnProfile.create(card.to_dict(), AdventureResearchBattleEffects.new())
	return _game.board.cell_at(Vector2i(row, col)).create_plant(species, false, false, false, false, profile, PlantCell.PlacementOrigin.LevelSetup)

func _enemy(row: int, col: int) -> Zombie000Base:
	var actor: Zombie000Base = _spawn(row, col)
	actor.hp_component.max_hp = 100000
	actor.hp_component.curr_hp = 100000
	actor.move_component.set_process(false)
	return actor

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("school_phase_20261202"), "isolated profile"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	var user: String = "school-r4-" + str(Time.get_ticks_usec())
	if not _check(Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user(), "new profile"):
		get_tree().quit(2)
		return
	if not await _open():
		get_tree().quit(1)
		return
	_game.zombie_manager.zombie_wave_manager.suspend_advancement(&"school_r4")
	_runtime.remaining = 60.0
	var cherry: Plant000Base = _place(Species.P003CherryBomb, 0, 3)
	var doom: Plant000Base = _place(Species.P016DoomShroom, 4, 7, ["promotion_doom_day", "promotion_doom_might"])
	var ice: Plant000Base = _place(Species.P015IceShroom, 1, 0)
	var jal: Plant000Base = _place(Species.P021Jalapeno, 5, 2)
	var dragon: Dragon = _place(Species.P055Snapdragon, 2, 1) as Dragon
	var plants: Array[Plant000Base] = [cherry, doom, ice, jal, dragon]
	for plant: Plant000Base in plants:
		if not _check(is_instance_valid(plant), "native ash/flame plant spawned"):
			get_tree().quit(1)
			return
	var targets: Array[Zombie000Base] = [_enemy(0,3), _enemy(4,7), _enemy(5,8), _enemy(2,2)]
	await _frames(165)
	var queue = _runtime.combat_queue
	_check(queue.pending_count() == 4, "four real native fuses produce one committed task each; actual " + str(queue.pending_count()))
	for index: int in range(4):
		_check(not is_instance_valid(plants[index]) or plants[index].is_death, "consumed ash source retired " + str(index))
	for target: Zombie000Base in targets:
		_check(target.hp_component.curr_hp == 100000 and not target.is_cold_frozen(), "black white no ash damage or freeze")
	var flames: Array[SnapdragonFlame] = []
	for child: Node in _game.bullets.get_children():
		if child is SnapdragonFlame:
			flames.append(child)
	_check(not flames.is_empty(), "native dragon produces flame without targets")
	if not flames.is_empty():
		var first: SnapdragonFlame = flames[0]
		_check(first._first_pending and first._column == 1 and first._art._age == 0.0 and first._art._lit_columns.size() == 1
			and first._art._lit_columns.has(0), "only the first physical flame column is lit before execution")
		await _frames(12)
		_check(first._first_pending and first._art._age == 0.0, "flame timeline remains frozen")
	_check(_runtime.request_switch(), "switch to film")
	_check(await _wait_settle(Runtime.Phase.FILM), "film ready")
	_check(queue.pending_count() == 0 and queue.released_count == 4, "all detached ash tasks consumed once")
	for target: Zombie000Base in targets:
		_check(target.hp_component.curr_hp < 100000, "real released ash hit")
	_check(targets[0].is_cold_frozen(), "ice cast starts on real film target")
	_check(targets[1].hp_component.curr_hp <= 96400, "promoted doom retains doubled damage")
	var film_cherry: Plant000Base = _place(Species.P003CherryBomb, 0, 0)
	if _check(is_instance_valid(film_cherry), "plant can be placed in film"):
		var fuse: Timer = film_cherry.get_node("FuseTimer")
		var left: float = fuse.time_left
		await _frames(75)
		_check(is_instance_valid(film_cherry) and not film_cherry.is_death and fuse.paused and is_equal_approx(fuse.time_left,left), "film blocks new ash fuse production")
	var victim: Zombie000Base = targets[0]
	# 当前胶片附加毒，返回黑白后剩余时间和节拍必须保持。
	AdventurePlantNegativeEffects.apply(victim, AdventurePlantNegativeEffects.Kind.BURN, 0, 5.0)
	var burn: Node = victim.get_node_or_null("AdventureBurnEffect")
	_check(is_instance_valid(burn), "native periodic status applied in film")
	_runtime.request_switch()
	_check(await _wait_settle(Runtime.Phase.MONOCHROME), "return black white")
	var freeze: Timer = victim.all_timer[Character000Base.E_TimerType.IceFreeze]
	var freeze_left: float = freeze.time_left if is_instance_valid(freeze) else -1.0
	_check(is_instance_valid(freeze) and freeze.paused and freeze_left > 0.0, "native freeze timer suspended by phase")
	if is_instance_valid(burn):
		var remaining: float = burn._remaining
		var hp: int = victim.hp_component.curr_hp
		await _frames(25)
		_check(is_equal_approx(burn._remaining, remaining) and victim.hp_component.curr_hp == hp, "periodic status clock and damage suspend")
	if is_instance_valid(freeze):
		_check(is_equal_approx(freeze.time_left, freeze_left), "native freeze remaining time preserved")
	if is_instance_valid(film_cherry):
		_check(not film_cherry.get_node("FuseTimer").paused, "ash fuse resumes on monochrome")
	await _frames(90)
	_check(queue.pending_count() >= 1, "resumed fuse commits next deferred blast")
	print("SCHOOL_R4_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)
