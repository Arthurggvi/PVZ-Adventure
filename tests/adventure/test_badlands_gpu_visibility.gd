## GPU visual regression: renders real frames and measures actual sand contribution.
## Fixture geometry is deliberately neutral; never presented as a finished Badlands battle.
extends Node2D
const BadlandsFX := preload("res://scripts/adventure/badlands/environment.gd")
const OUT := "user://badlands_visual_regression/"
var _env: BadlandsFX
var _errors: PackedStringArray = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if AudioServer.get_bus_index(&"SFX") < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, &"SFX")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var camera := Camera2D.new()
	camera.anchor_mode = Camera2D.ANCHOR_MODE_FIXED_TOP_LEFT
	camera.position = Vector2(-150, 0)
	camera.zoom = Vector2(0.8, 0.8)
	add_child(camera)
	var sky := _sprite(-12, Vector2(-150,0), Vector2(1500,750), Color("#7395b5"), false)
	var board := _sprite(-10, Vector2(-40,117), Vector2(1260,544), Color("#bf774c"), true)
	var rim := _sprite(5, Vector2(-40,660.86), Vector2(1260,86), Color("#9e593d"), false)
	_env = BadlandsFX.new()
	_env.skybox = sky
	_env.board_art = board
	_env.foreground_rim = rim
	add_child(_env)
	_env.set_process(false)
	await RenderingServer.frame_post_draw
	await _advance_until(2.0)
	var calm := await _capture_pair("calm")
	await _advance_until(11.0)
	var gust := await _capture_pair("gust")
	await _advance_until(17.0)
	var settled := await _capture_pair("settled")
	print("BADLANDS GPU VISIBILITY: calm=%s peak=%s settled=%s" % [calm, gust, settled])
	if float(calm.changed_ratio) < 0.025:
		_errors.append("calm sand not visible")
	if float(gust.changed_ratio) < 0.065:
		_errors.append("gust sand not visible")
	if float(gust.mean_positive_delta) < float(calm.mean_positive_delta) * 1.35:
		_errors.append("gust/calm contrast insufficient")
	print("BADLANDS GPU VISIBILITY: errors=%s output=%s" % [_errors, ProjectSettings.globalize_path(OUT)])
	get_tree().quit(0 if _errors.is_empty() else 1)

func _advance_until(target: float) -> void:
	while _env.clock < target:
		_env.advance(1.0 / 30.0)
	await RenderingServer.frame_post_draw

func _capture_pair(label: String) -> Dictionary:
	for field in _env._dust:
		field.visible = true
	await RenderingServer.frame_post_draw
	var with_dust := get_viewport().get_texture().get_image()
	with_dust.save_png(OUT + label + "_fx.png")
	for field in _env._dust:
		field.visible = false
	await RenderingServer.frame_post_draw
	var without_dust := get_viewport().get_texture().get_image()
	without_dust.save_png(OUT + label + "_no_dust.png")
	for field in _env._dust:
		field.visible = true
	var changed := 0
	var sum_delta := 0.0
	var total := 0
	# Interior ground only; sample actual pixels, not instance opacity parameters.
	for y in range(180, mini(500,with_dust.get_height()), 3):
		for x in range(165, mini(1030,with_dust.get_width()), 3):
			var a := with_dust.get_pixel(x,y)
			var b := without_dust.get_pixel(x,y)
			var diff := ((a.r-b.r)+(a.g-b.g)+(a.b-b.b))/3.0
			if diff > 8.0 / 255.0:
				changed += 1
			sum_delta += maxf(0.0,diff)
			total += 1
	return {"changed_ratio":float(changed)/maxi(total,1),"mean_positive_delta":sum_delta/maxi(total,1)}

func _sprite(depth: int, origin: Vector2, extent: Vector2, color: Color, grid: bool) -> Sprite2D:
	var layer := CanvasLayer.new()
	layer.layer = depth
	layer.follow_viewport_enabled = true
	add_child(layer)
	var img := Image.create(int(extent.x), int(extent.y), false, Image.FORMAT_RGBA8)
	img.fill(color)
	if grid:
		for r in range(6):
			img.fill_rect(Rect2i(45,90+r*85,img.get_width()-90,2), color.darkened(0.19))
		for c in range(12):
			img.fill_rect(Rect2i(45+c*106,90,2,426), color.darkened(0.19))
	var sprite := Sprite2D.new()
	sprite.texture = ImageTexture.create_from_image(img)
	sprite.centered = false
	sprite.position = origin
	layer.add_child(sprite)
	return sprite
