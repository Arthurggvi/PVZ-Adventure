## Regression for archived legacy art and audio. Keep formal assets and shared fallbacks.
extends Node

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	var music_count := 0
	for path: String in ConstLevelData.GameBGMMap.values():
		assert(load(path) is AudioStream, path)
		music_count += 1
	assert(load("res://assets/audio/BGM/choose_card.mp3") is AudioStream)
	assert(load(SoundManager.SFXOtherMap[&"prize"]) is AudioStream)
	for cue: StringName in [&"watering", &"fertilizer", &"bugspray", &"phonograph", &"wakeup"]:
		assert(not SoundManager.SFXOtherMap.has(cue), str(cue))
	var shared_paths: Array[String] = [
		"res://assets/adventure/main_menu/v8/art/ui/utility_console_body.png",
		"res://assets/image/garden/Zen_GardenGlove.png",
		"res://assets/image/store/Store_Bg_New.png",
		"res://assets/image/store/Store_PacketUpgrade.png",
		"res://assets/image/store/Store_SpeechBubble.png",
		"res://assets/image/store/Store_SpeechBubble2.png",
		"res://assets/image/Almanac/Almanac_ZombieWindow.png",
		"res://assets/adventure/environment_fx/v1/main_menu/clouds/far/cloud_far_01.png",
		"res://assets/adventure/environment_fx/v1/main_menu/clouds/far/cloud_far_03.png",
		"res://assets/adventure/environment_fx/v1/main_menu/clouds/near/cloud_near_02.png",
		"res://assets/adventure/environment_fx/v1/main_menu/clouds/near/cloud_near_03.png",
	]
	for index: int in range(1, 5):
		shared_paths.append("res://assets/adventure/environment_fx/v1/main_menu/water/shore/shore_ripple_%02d.png" % index)
	for path: String in shared_paths:
		assert(load(path) is Texture2D, path)
	for scene_path: String in [
		"res://scenes/adventure/garden_airship_backdrop.tscn",
		"res://scenes/adventure/garden_airship_foreground_air.tscn",
		"res://scenes/environment/zombie_island_fx.tscn",
		"res://scenes/main/01StartMenuCoastal.tscn",
		"res://scenes/main/MainGame00Base.tscn",
	]:
		var packed := load(scene_path) as PackedScene
		assert(packed != null, scene_path)
		var instance := packed.instantiate()
		assert(instance != null)
		instance.free()
	for path: String in [
		"res://assets/audio/BGM/front_day.wav",
		"res://assets/audio/BGM/garden.mp3",
		"res://assets/image/choose_level/111.png",
		"res://assets/adventure/main_menu/v6/buttons/home_blank.png",
		"res://scenes/environment/main_menu_fx.tscn",
	]:
		assert(not FileAccess.file_exists(path), path)
	print("RETIRED_RESOURCES_PASS: ", music_count, " battle tracks, ", shared_paths.size(), " shared textures, 5 scene instances")
	get_tree().quit(0)
