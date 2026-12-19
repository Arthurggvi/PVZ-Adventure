## Native Furnace regression for synchronous pea synergy during mass stun.
extends Node
const Stage = preload("res://tests/adventure/joe_acceptance_stage.gd")
const AURA := &"peashooter_synergy"
var game: MainGameManager

func _ready() -> void:
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(80.,true,false,true).timeout.connect(func(): push_error("PEA_SYNERGY_STUN_TIMEOUT"); get_tree().quit(2))
	_run.call_deferred()

func _plants() -> Array[Plant000Base]:
	var result: Array[Plant000Base] = []
	for cell: PlantCell in game.board.cells():
		for plant: Plant000Base in cell.living_plants():
			if int(plant.plant_type) == 1 and not result.has(plant):
				result.append(plant)
	return result

func _check_graph(plants: Array[Plant000Base], sources: Array[Plant000Base]) -> void:
	# Reference calculation independent of runtime caching/dispatch. A blocked
	# source ceases contributing, but its live plant still receives adjacent buffs.
	for left: Plant000Base in plants:
		var expected := 0.0
		var neighbors: Array[PlantCell] = game.board.neighbors(left.plant_cell)
		for right: Plant000Base in plants:
			if left == right or not neighbors.has(right.plant_cell):
				continue
			if (sources.has(left) and not left.is_activity_blocked()) or (sources.has(right) and not right.is_activity_blocked()):
				expected += 0.1
		var actual: float = float(left.get("_battle_aura_damage_sources").get(AURA, 0.0))
		assert(is_equal_approx(actual, expected), "Incorrect immediate adjacency: %s actual=%s expected=%s" % [left.plant_cell.get_path(),actual,expected])

func _run() -> void:
	game = await Stage.open(self, true, true, false)
	assert(is_instance_valid(game))
	for row: int in range(4):
		for col: int in range(8):
			var cell: PlantCell = game.board.cell_at(Vector2i(row,col))
			if not cell.living_plants().is_empty(): continue
			var plant: Plant000Base = cell.create_plant(CharacterRegistry.PlantType.P001PeaShooterSingle,false,false,false,false,null,PlantCell.PlacementOrigin.LevelSetup)
			assert(is_instance_valid(plant))
			plant.get_node("AttackComponent").disable_component(ComponentNormBase.E_IsEnableFactor.InitType)
	await get_tree().process_frame
	await get_tree().process_frame
	var plants: Array[Plant000Base] = _plants()
	var no_sources: Array[Plant000Base] = []
	assert(plants.size() == 32)
	_check_graph(plants,no_sources)
	var timings: Array[float] = []
	for run: int in range(8):
		var start: int = Time.get_ticks_usec()
		for plant: Plant000Base in plants:
			AdventurePlantNullification.grant_stun(plant, 2.0)
		timings.append(float(Time.get_ticks_usec()-start)/1000.)
		for plant: Plant000Base in plants:
			assert(plant.is_activity_blocked())
			AdventurePlantNullification.purge(plant)
			assert(not plant.is_activity_blocked())
		await get_tree().process_frame
	timings.sort()
	print("PEA_SYNERGY_STUN_BENCH ",JSON.stringify({"plants":plants.size(),"trials_ms":timings,"median_ms":(timings[3]+timings[4])*.5,"max_ms":timings[-1]}))
	var card := PlantCardInstance.new()
	card.uid = AdventureBattleAdapter.TEMPORARY_SOURCE_UID; card.plant_type = 1; card.stars = 10
	card.promotion_1 = "promotion_peashooter_tempering"
	card.promotion_2 = "promotion_peashooter_synergy"
	var profile: PlantSpawnProfile = AdventureBattleAdapter.profile_for(card.to_dict())
	assert(profile != null)
	var sources: Array[Plant000Base] = []
	for position: Vector2i in [Vector2i(0,8),Vector2i(0,9)]:
		var cell: PlantCell = game.board.cell_at(position)
		var plant: Plant000Base = cell.create_plant(CharacterRegistry.PlantType.P001PeaShooterSingle,false,false,false,false,profile,PlantCell.PlacementOrigin.LevelSetup)
		assert(is_instance_valid(plant))
		plant.get_node("AttackComponent").disable_component(ComponentNormBase.E_IsEnableFactor.InitType)
		sources.append(plant)
	# Before pending placement refresh is delivered, a non-source activity change
	# must still publish the new source graph synchronously.
	plants = _plants()
	AdventurePlantNullification.grant_stun(plants[0],2.)
	_check_graph(plants,sources)
	AdventurePlantNullification.purge(plants[0])
	_check_graph(plants,sources)
	for plant: Plant000Base in sources:
		AdventurePlantNullification.grant_stun(plant,2.)
		_check_graph(plants,sources)
	for plant: Plant000Base in sources:
		AdventurePlantNullification.purge(plant)
		_check_graph(plants,sources)
	for plant: Plant000Base in plants:
		AdventurePlantNullification.grant_stun(plant,2.)
		_check_graph(plants,sources)
	for plant: Plant000Base in plants:
		AdventurePlantNullification.purge(plant)
		_check_graph(plants,sources)
	print("PEA_SYNERGY_STUN_PASS plants=",plants.size()," sources=",sources.size())
	await Stage.close(self,game)
	assert(not is_instance_valid(game))
	get_tree().quit(0)
