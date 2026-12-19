## Real asset preparation and the exact reverse entrance playback window.
extends Node

const Wake := preload("res://scripts/adventure/garden_airship/sky_duke/sky_duke_opening_wake.gd")
const Aircraft := preload("res://scripts/adventure/garden_airship/sky_duke/sky_duke_flyby_plane.gd")
const Visual := preload("res://scripts/character/zombie_boss/sky_duke/sky_duke_visual.gd")
const Assets := preload("res://scripts/character/zombie_boss/sky_duke/sky_duke_entry_assets.gd")
const PageCache := preload("res://scripts/character/zombie_boss/sky_duke/sky_duke_page_cache.gd")
const Batch := preload("res://scripts/ui/transitions/resource_load_batch.gd")
const Reference := preload("res://tests/adventure/sky_duke_wake_profile_reference.gd")
const TrialEntry := preload("res://scripts/daily_trial/daily_trial_entry.gd")
const DukeScene := preload("res://scenes/character/zombie_boss/zombie_boss_007_sky_duke.tscn")

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	assert(OS.get_user_data_dir().contains("sky-duke-entry-test-profile"))
	var body := load(Aircraft.BODY_PATH) as Texture2D
	assert(body != null)
	var start: int = Time.get_ticks_usec()
	var wake := Wake.new()
	assert(wake.prepare(body))
	print("DUKE_WAKE_PREP_US=", Time.get_ticks_usec() - start)
	var source: Image = body.get_image()
	assert(source != null and not source.is_empty())
	if source.is_compressed():
		assert(source.decompress() == OK)
	var baked: PackedByteArray = Reference.bake(source, Rect2i(Aircraft.BODY_UV))
	assert(baked.size() == 312 and baked == Wake.profile_data())
	print("DUKE_WAKE_PROFILE_EXACT_BYTES=", baked.size())
	var paths: PackedStringArray = Assets.paths()
	assert(paths.size() == 6)
	# Force the exact frame-based resource backend used on Android.
	var batch := Batch.new(true)
	assert(batch.start(paths) == OK)
	var state: int = batch.poll()
	while state == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
		state = batch.poll()
	assert(state == ResourceLoader.THREAD_LOAD_LOADED)
	var pages: Dictionary[String, Texture2D] = Assets.collect(batch.resources)
	assert(pages.size() == paths.size())
	var bytes := 0
	for texture: Texture2D in pages.values():
		bytes += texture.get_width() * texture.get_height() * 4
	print("DUKE_ENTRY_RGBA_BYTES=", bytes)
	# Registration really occurs before the Boss enters the scene tree.
	var duke := DukeScene.instantiate() as ZB007SkyDuke
	assert(duke != null and not duke.is_inside_tree())
	duke.adopt_prepared_entrance(pages)
	var cache: PageCache = duke.get_node("Body/SkyDukeVisual").get("_pages")
	assert(cache.get("_entry_reserve").size() == 6)
	pages.clear()
	batch.abandon()
	batch = null
	var maximum := 0
	var clip = Visual.TELEPORT_CLIP
	for frame: int in range(clip.frame_count - 1, -1, -1):
		var pair: Vector2i = clip.page_window(frame, true, false)
		var wanted: Array[String] = []
		for page: int in [pair.x, pair.y]:
			if page >= 0:
				wanted.append(Visual.PAGE_PATH % ["blue", "teleport_out", page])
		start = Time.get_ticks_usec()
		cache.update(wanted)
		maximum = maxi(maximum, Time.get_ticks_usec() - start)
		assert(cache.is_ready(wanted))
		assert(cache.get("_batch") == null, "Prepared reverse entrance must never request a cold page")
		assert(cache.get("_textures").size() <= 2)
	assert(cache.get("_entry_reserve").is_empty())
	cache.clear()
	assert(cache.get("_textures").is_empty())
	print("DUKE_ENTRY_MAX_CACHE_US=", maximum)
	duke.free()
	print("DUKE_ENTRY_ASSETS_PASS")
	get_tree().quit(0)
