## Regression for removal of unreachable legacy mode entry points.
extends Node

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	var routes: Dictionary = Global.main_scene_registry.MainScenesMap
	for id: int in range(101, 106):
		assert(not routes.has(id))
		assert(not MainSceneRegistry.MainScenes.values().has(id))
	assert(MainSceneRegistry.MainScenes.StartMenu == 100)
	assert(not routes.has(201))
	var retired_paths: Array[String] = [
		"02AdventureChooesLevel", "03MiniGameChooesLevel", "04PuzzleChooesLevel",
		"05SurvivalChooesLevel", "06CustomChooesLevel"]
	for name_: String in retired_paths:
		assert(not FileAccess.file_exists("res://scenes/main/%s.tscn" % name_))
	# These base scenes remain authoritative for real battles.
	for id: int in [0, 1, 2]:
		var scene := load(routes[id]) as PackedScene
		assert(scene != null, str(id))
		var node := scene.instantiate()
		assert(node is MainGameManager)
		node.free()
	for name_: String in ["adventure_01_day", "adventure_01_day_test", "adventure_03_pool", "adventure_04_fog_boss", "adventure_05_Roof_test"]:
		assert(load("res://resources/level_date_resource/mode_adventure/%s.tres" % name_) is ResourceLevelData)
	# Verify real ladder definitions still project onto retained native battle scenes.
	for number: int in range(1, LadderFloorCatalog.MAX_FLOOR + 1):
		assert(LadderFloorCatalog.floor_at(number) != null)
	for number: int in [1, 5, 10, 15, 20]:
		var plan: LadderEncounterPlan = LadderEncounterPlan.resolve(number, false)
		assert(plan != null, str(number))
		var level: ResourceLevelData = plan.build_level()
		assert(level != null and routes.has(level.game_sences), str(number))
		assert(level.max_wave == 0 if plan.floor.is_boss() else level.max_wave > 0, str(number))
	assert(load(LadderEntry.PAGE_SCENE) is PackedScene)
	print("RETIRED_MODES_PASS: 5 routes absent, 3 native boards, 5 retained fixtures, 450 floor identities, 5 ladder projections")
	get_tree().quit(0)
