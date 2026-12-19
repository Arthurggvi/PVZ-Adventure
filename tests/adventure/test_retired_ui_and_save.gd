## Regression for retired UI routes and garden-state compatibility.
extends Node

const GroundArt = preload("res://scripts/adventure/ui/almanac_ground_art.gd")
const Detail = preload("res://scripts/adventure/ui/almanac_detail_panel.gd")

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	assert(OS.get_user_data_dir().contains("retired-ui-test"))
	Global.save_service.stop_autosave()
	for id: int in [101, 102, 103, 104, 105, 200, 201, 202]:
		assert(not Global.main_scene_registry.MainScenesMap.has(id))
	assert(load("res://scenes/ui/profile_selector.tscn") is PackedScene)
	assert(load("res://scripts/adventure/ui/almanac_window.gd") is Script)
	assert(load("res://scenes/main/01StartMenuCoastal.tscn") is PackedScene)
	assert(GroundArt.CHARACTER_BG_MAP.size() == 6)
	for key: String in GroundArt.CHARACTER_BG_MAP:
		var texture: Texture2D = GroundArt.CHARACTER_BG_MAP[key]
		assert(texture != null and texture.resource_path.begins_with("res://assets/image/Almanac/"))
	var detail: Control = Detail.new()
	add_child(detail)
	detail.show_entry("plant", 1, 1)
	assert(detail.get_child_count() > 0)
	detail.show_entry("zombie", 1, 2)
	assert(detail.get_child_count() > 0)
	detail.queue_free()
	# Use a real isolated profile with inventory and a stable profile identity.
	var name_: String = "retired-ui-%d" % Time.get_ticks_usec()
	assert(Global.user_manager.add_user(name_).is_empty())
	assert(Global.user_manager.set_current_user(name_))
	assert(Global.reload_session_for_current_user())
	var card: String = Global.adventure_inventory.add_card(CharacterRegistry.PlantType.P001PeaShooterSingle, 3)
	assert(not card.is_empty())
	assert(Global.adventure_inventory.add_item("nut_fragments", 3))
	assert(Global.adventure_inventory.set_deck([card]))
	Global.global_game_state.coin_value = 12345
	assert(Global.save_service.save_now())
	var path := "user://%s/GlobalSaveGame.json" % name_
	var old: Dictionary = SaveFileStore.read(path).data
	var identity: String = old.profile_uid
	var baseline: Dictionary = old.adventure.duplicate(true)
	old.garden_data = {"obsolete": {"curr_plant_type": 1000}}
	old.curr_num_new_garden_plant = 99
	assert(SaveFileStore.write(path, old))
	assert(SaveService.read_profile_snapshot(path).ok)
	assert(Global.reload_session_for_current_user())
	assert(Global.global_game_state.coin_value == 12345)
	assert(Global.adventure_inventory.get_card(card).stars == 3)
	assert(Global.adventure_inventory.get_item_count("nut_fragments") == 3)
	assert(Global.save_service.save_now())
	var clean: Dictionary = SaveFileStore.read(path).data
	assert(clean.garden_data.is_empty() and clean.curr_num_new_garden_plant == 0)
	assert(clean.profile_uid == identity and clean.adventure == baseline)
	# Missing retired fields are accepted, unlike missing current profile data.
	clean.erase("garden_data")
	clean.erase("curr_num_new_garden_plant")
	assert(SaveFileStore.write(path, clean))
	assert(SaveService.read_profile_snapshot(path).ok)
	assert(Global.reload_session_for_current_user())
	assert(Global.save_service.save_now())
	assert(SaveFileStore.read(path).data.profile_uid == identity)
	print("RETIRED_UI_SAVE_PASS: previews, legacy garden fields discarded, missing fields accepted, profile identity and inventory preserved")
	get_tree().quit(0)
