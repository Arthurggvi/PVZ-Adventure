## 熔炉四路密集弹幕专项；独立存档、固定阵容、原生攻击和受伤。
extends Node

const Stage = preload("res://tests/adventure/joe_acceptance_stage.gd")
const Metrics = preload("res://tools/performance/metrics.gd")
var _battle: MainGameManager
var _created := 0
var _fire := 0
var _hits := 0
var _peak := 0

func _ready() -> void:
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _profile(kind: int, stars: int, prefix: String, suffixes: Array) -> PlantSpawnProfile:
	var record := PlantCardInstance.new()
	record.uid = "PC%06d" % kind
	record.plant_type = kind
	record.stars = stars
	for index: int in suffixes.size():
		record.set_promotion(index + 1, "promotion_" + prefix + "_" + suffixes[index])
	return PlantSpawnProfile.create(record.to_dict(), AdventureResearchBattleEffects.new())

func _plant(row: int, col: int, kind: int, profile: PlantSpawnProfile) -> void:
	var cell: PlantCell = _battle.board.cell_at(Vector2i(row,col))
	var plant: Plant000Base = cell.create_plant(kind,false,false,false,false,profile,PlantCell.PlacementOrigin.LevelSetup)
	assert(is_instance_valid(plant), "plant fixture")

func _bullet(child: Node) -> void:
	if child is Bullet000NormBase:
		_created += 1
		if child.bullet_type == BulletRegistry.BulletType.Bullet006PeaFire:
			_fire += 1

func _hit(_loss: int) -> void:
	_hits += 1

func _run() -> void:
	assert(OS.get_user_data_dir().contains("furnace-review"))
	seed(20261202)
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_battle = await Stage.open(self,false,false,false)
	assert(is_instance_valid(_battle))
	get_tree().paused = true
	for cell: PlantCell in _battle.board.cells():
		for plant: Plant000Base in cell.living_plants():
			plant.be_shovel_kill()
	for zombie: Zombie000Base in _battle.zombie_manager.all_zombies_1d.duplicate():
		zombie.retire_from_battle()
	get_tree().paused = false
	for frame: int in 5:
		await get_tree().process_frame
	var pea := _profile(29,9,"split_pea",["2","22","222"])
	var guard := _profile(38,9,"umbrella",["reflect","no_entry","flower_guard"])
	var torch := _profile(23,7,"torchwood",["electrocute","detonate"])
	var sun := _profile(2,9,"sunflower",["light_conversion","synergy","resonance"])
	for row: int in 4:
		_plant(row,0,38,guard)
		for col: int in range(1,5):
			if col==4 and row in [1,2]:
				_plant(row,col,38,guard)
			elif row!=3 or col<=2:
				_plant(row,col,29,pea)
		_plant(row,5,23,torch)
		for col: int in range(6,10 if row!=0 else 7):
			_plant(row,col,2,sun)
	_battle.bullets.child_entered_tree.connect(_bullet)
	var types: Array[int] = [1,5,7,8]
	for row: int in 4:
		var base: float = _battle.board.cell_at(Vector2i(row,10)).get_spawn_global_position().x
		for index: int in 12:
			var zombie: Zombie000Base = _battle.zombie_manager.create_skill_zombie(types[index%4],row,base+float(index*8),&"tier5")
			assert(is_instance_valid(zombie))
			zombie.move_component.set_move_rate_source(get_instance_id(),0.0)
			zombie.hp_component.received_attack.connect(_hit)
			if index%4==3:
				await get_tree().process_frame
	print("DENSE_READY ",Stage.actor_counts(_battle))
	for frame: int in 120:
		await get_tree().process_frame
	var metrics := Metrics.new()
	var start: int = Engine.get_physics_frames()
	var shots_before: int = _created
	var fire_before: int = _fire
	var hits_before: int = _hits
	metrics.begin()
	while Engine.get_physics_frames() - start < 360:
		await get_tree().process_frame
		metrics.tick()
		_peak = maxi(_peak,_battle.bullets.get_child_count())
	var report: Dictionary = metrics.finish()
	report["shots"] = _created-shots_before
	report["fire"] = _fire-fire_before
	report["hits"] = _hits-hits_before
	report["peak_bullets_children"] = _peak
	report["actors"] = Stage.actor_counts(_battle)
	print("DENSE_REPORT ",JSON.stringify(report))
	assert(_fire>10 and _hits>10,"actual combat")
	await Stage.close(self,_battle)
	print("DENSE_PASS")
	get_tree().quit()
