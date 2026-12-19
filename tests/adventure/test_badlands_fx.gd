extends Node2D

const BadlandsFX := preload("res://scripts/adventure/badlands/environment.gd")

var errors: PackedStringArray = []

func _ready() -> void:
	# Standalone test harness; no adventure session or player data.
	process_mode = Node.PROCESS_MODE_ALWAYS
	if AudioServer.get_bus_index(&"SFX") < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, &"SFX")
	var sky := _sprite(-12, Vector2(-150, 0), Vector2(1500,750), Color(0.42,0.58,0.70))
	var board := _sprite(-10, Vector2(-40,117), Vector2(1260,544), Color(0.76,0.43,0.24))
	var rim := _sprite(5, Vector2(-40,660.86), Vector2(1260,86), Color(0.53,0.29,0.16))
	var env := BadlandsFX.new()
	env.skybox = sky
	env.board_art = board
	env.foreground_rim = rim
	add_child(env)
	env.set_process(false)
	await get_tree().process_frame
	if not env._ready_ok:
		errors.append("environment initialization failed")
		_finish()
		return
	_assert(env._dust.size() == 3, "dust layers")
	_assert(env._weeds.size() == 2, "tumbleweeds")
	_assert(env._grass.size() == 2, "grass meshes")
	_assert(env._audio._wind.stream != null and env._audio._grit.stream != null, "loop imports")
	_assert(env._audio._details.size() == 2, "foley imports")
	var count := 0
	for field in env._dust:
		count += field.multimesh.instance_count
	_assert(count == 43, "fixed particle budget")
	var peaks := 0
	var last_gust := 0.0
	var onsets: Array[float] = []
	for i in range(30 * 140):
		env.advance(1.0 / 30.0)
		if env.gust > 0.10 and last_gust <= 0.10:
			onsets.append(env.clock)
		if env.gust > 0.7 and last_gust <= 0.7:
			peaks += 1
		last_gust = env.gust
		_assert(env.wind >= 0.0 and env.wind <= 1.0, "bounded wind")
	_assert(onsets.size() >= 3 and peaks >= 3, "gust cycle")
	for i in range(1, onsets.size()):
		_assert(onsets[i] - onsets[i - 1] > 23.0, "gust spacing")
	# Real process and rendering, then pause/unpause.
	env.set_process(true)
	await get_tree().create_timer(0.15).timeout
	get_tree().paused = true
	var frozen := env.clock
	await get_tree().create_timer(0.2).timeout
	_assert(is_equal_approx(env.clock, frozen), "paused clock")
	get_tree().paused = false
	await get_tree().create_timer(0.15).timeout
	_assert(env.clock > frozen, "resumed clock")
	env.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	_assert(sky.get_parent().get_child_count() == 1, "sky FX cleanup")
	_assert(board.get_parent().get_child_count() == 1, "ground FX cleanup")
	_assert(rim.get_parent().get_child_count() == 1, "foreground FX cleanup")
	_assert(sky.material == null and board.material == null and rim.material == null, "art material cleanup")
	print("BADLANDS FX: ribbons=%d gust_onsets=%s peaks=%d errors=%s" % [count, str(onsets), peaks, str(errors)])
	_finish()

func _sprite(depth: int, origin: Vector2, extent: Vector2, color: Color) -> Sprite2D:
	var layer := CanvasLayer.new()
	layer.layer = depth
	add_child(layer)
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img.fill(color)
	var sprite := Sprite2D.new()
	sprite.texture = ImageTexture.create_from_image(img)
	sprite.centered = false
	sprite.position = origin
	sprite.scale = extent / 32.0
	layer.add_child(sprite)
	return sprite

func _assert(condition: bool, msg: String) -> void:
	if not condition and not errors.has(msg):
		errors.append(msg)

func _finish() -> void:
	get_tree().quit(0 if errors.is_empty() else 1)
