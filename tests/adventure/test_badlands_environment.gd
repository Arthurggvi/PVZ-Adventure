extends Node

## Load the actual inherited scene without entering the tree or touching saves.
func _ready() -> void:
	var errors: PackedStringArray = []
	var env := load("res://resources/adventure/stages/environments/wonderland_badlands.tres") as AdventureBattleEnvironment
	var packed := load("res://scenes/adventure/badlands_battle.tscn") as PackedScene
	if env == null or packed == null:
		push_error("BADLANDS SCENE: failed to load")
		get_tree().quit(1)
		return
	var scene := packed.instantiate() as MainGameManager
	if scene == null:
		push_error("BADLANDS SCENE: failed to instantiate")
		get_tree().quit(1)
		return
	var sky := scene.get_node("CanvasLayerSky") as CanvasLayer
	var ground := scene.get_node("CanvasLayerBG") as CanvasLayer
	var foreground := scene.get_node("CanvasLayerFG") as CanvasLayer
	var art := ground.get_node("BoardArt") as Sprite2D
	var rim := foreground.get_node("ForegroundRim") as Sprite2D
	var manager := scene.get_node("Manager/BackgroundManager") as BackgroundManager
	if not (sky.layer < ground.layer and ground.layer < 0 and foreground.layer > 0):
		errors.append("invalid compositing order")
	if not is_equal_approx(rim.position.y, art.position.y + 766.0 * art.scale.y):
		errors.append("foreground seam")
	if manager.background != art or manager.environment_sky != sky.get_node("Skybox"):
		errors.append("incorrect manager references")
	for cell: BoardCellDefinition in env.board_definition.cell_definitions():
		if cell.position.y + cell.size.y > rim.position.y:
			errors.append("foreground overlaps playable cell")
	var assets_ready := true
	for path: String in [env.background_texture_path,
			"res://assets/adventure/wonderland/battle/badlands/skybox.webp",
			"res://assets/adventure/wonderland/battle/badlands/foreground.webp"]:
		assets_ready = assets_ready and ResourceLoader.exists(path, "Texture2D")
	if assets_ready:
		errors.append_array(env.validate())
		var board_texture := load(env.background_texture_path) as Texture2D
		var sky_texture := load("res://assets/adventure/wonderland/battle/badlands/skybox.webp") as Texture2D
		var rim_texture := load("res://assets/adventure/wonderland/battle/badlands/foreground.webp") as Texture2D
		if board_texture == null or board_texture.get_size() != Vector2(1774, 766):
			errors.append("invalid board texture dimensions")
		if sky_texture == null or sky_texture.get_size() != Vector2(1536, 768):
			errors.append("invalid sky texture dimensions")
		if rim_texture == null or rim_texture.get_size() != Vector2(1774, 121):
			errors.append("invalid foreground texture dimensions")
	elif "--require-art" in OS.get_cmdline_user_args():
		errors.append("art not imported")
	print("BADLANDS SCENE: layers=%d/%d/%d assets_ready=%s errors=%s" % [sky.layer, ground.layer, foreground.layer, assets_ready, str(errors)])
	scene.free()
	get_tree().quit(0 if errors.is_empty() else 1)
