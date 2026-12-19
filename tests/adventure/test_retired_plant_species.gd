## Removed garden-only species must not leak into combat, inventories or legacy garden drops.
extends Node

const RETIRED_ID := 1000
const PLANT_CATEGORY := ResourceCardReference.CardType.Plant

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	assert(not CharacterRegistry.PlantType.values().has(RETIRED_ID))
	assert(not CharacterRegistry.PlantInfo.has(RETIRED_ID))
	assert(not PlantCardInstance.is_plant_type(RETIRED_ID))
	assert(PlantCardInstance.from_dict({"uid": "PC000001", "plant_type": RETIRED_ID, "stars": 0}) == null)
	var inventory := AdventureInventoryService.new(AdventureState.new())
	assert(inventory.add_card(RETIRED_ID).is_empty())
	assert(inventory.list_cards().is_empty())
	assert(not inventory.add_card(CharacterRegistry.PlantType.P001PeaShooterSingle).is_empty())
	var invalid := ResourceCardReference.create(PLANT_CATEGORY, RETIRED_ID)
	assert(not invalid.is_valid())
	assert(not AllCards.is_battle_card(invalid))
	assert(not Global.global_read_data.whitelist_plant_types_with_pot.has(RETIRED_ID))
	for reference: ResourceCardReference in AllCards.get_references(PLANT_CATEGORY):
		assert(reference.content_id != RETIRED_ID)
	assert(CharacterRegistry.PlantType.P999Imitater == 999)
	assert(CharacterRegistry.PlantType.P1001WallNutBowling == 1001)
	assert(ItemRegistry.has_item("seedling_pot"))
	var burst := SceneRegistry.PRESENT_REWARD_PARTICLES.instantiate() as GPUParticles2D
	assert(burst != null and burst.amount == 50 and burst.one_shot)
	assert(burst.texture != null and burst.process_material != null)
	burst.free()
	# Load the dependent legacy scenes and ensure their retired nodes are absent.
	for path: String in ["res://scenes/main/MainGame00Base.tscn"]:
		var packed := load(path) as PackedScene
		assert(packed != null, path)
		var scene_state := packed.get_state()
		for index: int in scene_state.get_node_count():
			var node_name := str(scene_state.get_node_name(index))
			assert(not node_name in ["DIM_GardenPlant", "AllDropGardenPlant", "NumNewPlantNoPlantCell"], path)
	# Every registered plant must instantiate without the retired node, preserving its battle components.
	var checked := 0
	for species: int in CharacterRegistry.PlantInfo:
		var plant: Plant000Base = PlantSceneFactory.create(species)
		assert(plant != null, str(species))
		assert(not plant.has_node("GardenComponent"), str(species))
		assert(plant.has_node("HpComponent") and plant.has_node("SleepComponent"), str(species))
		assert(plant.has_node("BlinkComponent") and plant.has_node("HurtBoxComponent"), str(species))
		plant.free()
		checked += 1
	assert(checked > 50)
	assert(not ResourceLoader.exists("res://scenes/main/10Garden.tscn"))
	assert(not ResourceLoader.exists("res://scenes/main/12Store.tscn"))
	assert(not Global.main_scene_registry.MainScenesMap.has(200))
	assert(not Global.main_scene_registry.MainScenesMap.has(202))
	assert(not Global.main_scene_registry.MainScenesMap.has(201))
	assert(Plant000Base.E_PInitAttr.IsZombieMode == 4)
	var shop := load("res://scripts/adventure/shop/shop_window.gd") as Script
	assert(shop != null and shop.can_instantiate())
	assert(SceneRegistry.CRAZY_DAVE != null)
	print("GARDEN_RETIREMENT_PLANTS=", checked)
	print("RETIRED_SPECIES_REGRESSION_PASS")
	get_tree().quit()
