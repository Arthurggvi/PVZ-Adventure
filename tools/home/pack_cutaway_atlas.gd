## 将离线投影色图和装修索引打包为独立的 Godot 房间资源。
extends SceneTree

const Atlas = preload("res://scripts/home/world/home_wall_proxy_atlas.gd")
const SOURCE := "res://.godot/tools/home_cutaway/"
const OUTPUT := "res://resources/home/cutaway/"

func _initialize() -> void:
	var error := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	if error != OK:
		quit(1)
		return
	for room: StringName in HomeStarterLayout.ROOM_NAMES:
		var color := Image.load_from_file(SOURCE + room + "_color.png")
		var mask := Image.load_from_file(SOURCE + room + "_mask.png")
		var entries: Variant = JSON.parse_string(FileAccess.get_file_as_string(SOURCE + room + ".json"))
		if color == null or mask == null or not entries is Dictionary:
			push_error("Invalid cutaway source " + room)
			quit(1)
			return
		color.convert(Image.FORMAT_RGBA8)
		mask.convert(Image.FORMAT_R8)
		var atlas := Atlas.new()
		# 色图可使用跨平台 Basis 转码；装修索引绝不使用有损压缩。
		var compressed := PortableCompressedTexture2D.new()
		compressed.set_keep_compressed_buffer(true)
		compressed.create_from_image(color, PortableCompressedTexture2D.COMPRESSION_MODE_BASIS_UNIVERSAL)
		atlas.color_atlas = compressed
		atlas.paint_atlas = ImageTexture.create_from_image(mask)
		atlas.entries = entries
		error = ResourceSaver.save(atlas, Atlas.path_for(room), ResourceSaver.FLAG_COMPRESS)
		if error != OK:
			push_error("Atlas pack failed " + room + " " + str(error))
			quit(1)
			return
		print("CUTAWAY_ATLAS ", room, " ", color.get_size(), " entries=", entries.size())
	quit()