## 固定外观编译的来源、图像字节、关键帧与多实例隔离验证；仅开发图形进程运行。
extends Node

const ROOT := "res://scenes/character/zombie_boss/white_duke_visual.tscn"
const ART := "res://assets/adventure/zombies/white_duke/"
const ANIMATION := "res://animation/character/zombie/009_zombie_jackson/Zombie_Jackson_"
const CLIPS: Array[StringName] = [&"armraise",&"death",&"eat",&"moonwalk",&"point",&"walk"]
const HAND_TRACK := "Zombie_Jackson_innerarm_hand:texture"

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	assert(OS.get_user_data_dir().contains("duke-appearance-test"))
	assert(DisplayServer.get_name() != "headless")
	Global.save_service.stop_autosave()
	var packed: PackedScene = load(ROOT)
	assert(packed != null)
	var first: WhiteDukeVisual = packed.instantiate()
	var second: WhiteDukeVisual = packed.instantiate()
	first.process_mode = Node.PROCESS_MODE_DISABLED
	second.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(first)
	add_child(second)
	assert(first.appearance != null and first.appearance == second.appearance)
	_check_sources(first.appearance)
	_check_phase(first, false)
	_check_phase(second, false)
	first.set_phase2(true)
	_check_phase(first, true)
	_check_phase(second, false)
	first.set_phase2(false)
	_check_phase(first, false)
	second.set_phase2(true)
	_check_phase(first, false)
	_check_phase(second, true)
	assert(first.player.get_animation(&"point") != second.player.get_animation(&"point"))
	assert(first.appearance.hands_one.size() == first.appearance.hands_two.size())
	first.queue_free()
	second.queue_free()
	await get_tree().process_frame
	print("WHITE_DUKE_OFFLINE_APPEARANCE_PASS sources=",packed.resource_path," two isolated animation instances")
	get_tree().quit(0)

## 核对开发输入的完整性；新增身体分件、修改绑定或原动画均必须重烘焙。
func _check_sources(appearance: Resource) -> void:
	for path: String in appearance.source_hashes:
		assert(FileAccess.file_exists(path), path)
		assert(FileAccess.get_sha256(path) == appearance.source_hashes[path], "Stale baked appearance: " + path)
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ART + "coat_binding.json"))
	assert(config["phase_slots"].size() == appearance.coat_slots.size())
	for i: int in range(appearance.coat_slots.size()):
		var original: Dictionary = config["phase_slots"][i]
		var compiled: Dictionary = appearance.coat_slots[i]
		for key: String in original:
			assert(original[key] == compiled[key], key)
		assert(compiled["texture"].resource_path == original["resource"])
	for phase: int in [1, 2]:
		var paths: PackedStringArray = DirAccess.get_files_at(ART + "native/phase_%d/" % phase)
		var parts: Dictionary = appearance.parts_one if phase == 1 else appearance.parts_two
		var count: int = 0
		for name: String in paths:
			if name.ends_with(".png"):
				count += 1
				assert(parts.has(StringName(name.get_basename())))
				assert(parts[StringName(name.get_basename())].resource_path == ART + "native/phase_%d/" % phase + name)
		assert(parts.size() == count)

## 对照原动画的时间、类型和手部像素，保留原方法轨禁用及新增召唤提示。
func _check_phase(visual: WhiteDukeVisual, phase_two: bool) -> void:
	var appearance: Resource = visual.appearance
	var seen: Dictionary = {}
	for name: StringName in CLIPS:
		var original: Animation = load(ANIMATION + String(name) + ".tres")
		var actual: Animation = visual.player.get_animation(name)
		assert(actual != null and actual.length == original.length)
		assert(actual.get_track_count() == original.get_track_count() + (1 if name == &"point" else 0))
		for track: int in range(original.get_track_count()):
			assert(actual.track_get_path(track) == original.track_get_path(track))
			assert(actual.track_get_type(track) == original.track_get_type(track))
			assert(actual.track_get_key_count(track) == original.track_get_key_count(track))
			assert(actual.track_get_interpolation_type(track) == original.track_get_interpolation_type(track))
			for key: int in range(original.track_get_key_count(track)):
				assert(actual.track_get_key_time(track,key) == original.track_get_key_time(track,key))
				if not String(original.track_get_path(track)).contains(HAND_TRACK):
					continue
				var source: Texture2D = original.track_get_key_value(track,key) as Texture2D
				if source == null:
					continue
				seen[source.resource_path] = true
				var expected: Texture2D = appearance.hand_texture(source.resource_path, phase_two)
				var got: Texture2D = actual.track_get_key_value(track,key) as Texture2D
				assert(got == expected and got != null)
				var pixels: Image = got.get_image()
				var oracle: Image = _legacy_recolor(source, phase_two)
				assert(pixels.get_size() == oracle.get_size() and pixels.get_data() == oracle.get_data())
	assert(seen.size() == appearance.hands_one.size() and seen.size() == appearance.hands_two.size())

## 原运行时重着色的独立像素oracle；正式游戏不执行。
func _legacy_recolor(source: Texture2D, phase_two: bool) -> Image:
	var image: Image = source.get_image()
	image.convert(Image.FORMAT_RGBA8)
	for y: int in range(image.get_height()):
		for x: int in range(image.get_width()):
			var c: Color = image.get_pixel(x,y)
			var v: float = maxf(c.r,maxf(c.g,c.b))
			if c.a < .06 or v <= .18:
				continue
			if phase_two:
				c = Color(.42+.52*v,.035+.15*v,.045+.13*v,c.a)
			elif c.g >= c.r*.90 and c.g > c.b*1.02:
				c = Color(.54+.42*v,.54+.40*v,.52+.39*v,c.a)
			image.set_pixel(x,y,c)
	return image
