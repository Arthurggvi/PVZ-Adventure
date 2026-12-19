## Bake a losslessly compressed runtime Texture2D from the authoring half-float EXR.
extends SceneTree

const SOURCE := "res://assets/adventure/wonderland/masks/water/runtime/water_state_atlas.exr"
const OUTPUT := "res://assets/adventure/wonderland/masks/water/runtime/water_state_atlas.res"
const TEMP := "res://assets/adventure/wonderland/masks/water/runtime/.water_state_atlas.tmp.res"

func _initialize() -> void:
	var image := Image.new()
	var error := image.load(ProjectSettings.globalize_path(SOURCE))
	if error != OK or image.is_empty() or image.get_format() != Image.FORMAT_RGBAH:
		push_error("Water atlas EXR is missing or is not RGBA half float.")
		quit(1)
		return
	var texture := ImageTexture.create_from_image(image)
	error = ResourceSaver.save(texture, TEMP, ResourceSaver.FLAG_COMPRESS)
	if error != OK:
		push_error("Cannot save compressed water atlas: " + str(error))
		quit(1)
		return
	var restored := ResourceLoader.load(TEMP, "Texture2D", ResourceLoader.CACHE_MODE_IGNORE) as Texture2D
	var decoded := restored.get_image() if restored != null else null
	if decoded == null or decoded.get_size() != image.get_size() or decoded.get_format() != image.get_format() or decoded.get_data() != image.get_data():
		DirAccess.remove_absolute(TEMP)
		push_error("Water atlas compression is not byte-exact.")
		quit(1)
		return
	error = DirAccess.rename_absolute(TEMP, OUTPUT)
	if error != OK:
		DirAccess.remove_absolute(TEMP)
		push_error("Cannot publish compressed water atlas: " + str(error))
		quit(1)
		return
	print("WATER_ATLAS_LOSSLESS_PASS size=", image.get_size(), " raw_bytes=", image.get_data().size())
	quit(0)
