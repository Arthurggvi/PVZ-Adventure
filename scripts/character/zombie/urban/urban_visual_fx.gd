## Shared, texture-backed presentation. All damage and timing belong to callers.
extends RefCounted

const SPARK = preload("res://assets/adventure/zombies/urban/fx/snap_flash.png")
const POLE = preload("res://assets/adventure/zombies/urban/fx/carbon_pole.png")
const DISCHARGE = preload("res://assets/adventure/zombies/urban/fx/electric_discharge.png")
static var _electric_frames: SpriteFrames
static var _emissive_material: CanvasItemMaterial

## The illuminated printing belongs to the native animated prop. Inherited
## position, rotation, visibility and perspective are preserved; only the
## actual emissive ink bypasses the stage's diffuse lighting material.
static func bind_emission(part: Sprite2D, texture: Texture2D, energy: float = 1.0) -> void:
	if not is_instance_valid(part) or part.has_node("UrbanEmission"):
		return
	if _emissive_material == null:
		_emissive_material = CanvasItemMaterial.new()
		_emissive_material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_emissive_material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	var emission := Sprite2D.new()
	emission.name = "UrbanEmission"
	emission.texture = texture
	emission.centered = part.centered
	emission.offset = part.offset
	emission.flip_h = part.flip_h
	emission.flip_v = part.flip_v
	emission.material = _emissive_material
	emission.self_modulate = Color(energy, energy, energy, 0.94)
	part.add_child(emission)
	# Several native pop/death tracks clear the texture instead of visibility.
	var sync := func() -> void:
		if is_instance_valid(emission):
			emission.visible = part.texture != null
	sync.call()
	part.texture_changed.connect(sync)


static func electric_frames() -> SpriteFrames:
	if _electric_frames != null:
		return _electric_frames
	_electric_frames = SpriteFrames.new()
	_electric_frames.set_animation_loop(&"default", false)
	_electric_frames.set_animation_speed(&"default", 24.0)
	for i in range(8):
		var frame := AtlasTexture.new()
		frame.atlas = DISCHARGE
		frame.region = Rect2((i % 4) * 384, floori(float(i) / 4.0) * 128, 384, 128)
		_electric_frames.add_frame(&"default", frame)
	return _electric_frames

static func flash(actor: Zombie000Base, offset: Vector2, tint: Color, size: float = 0.55) -> void:
	var game: MainGameManager = Global.main_game
	if not is_instance_valid(game) or not game.is_ancestor_of(actor) or actor.is_death:
		return
	var sprite := Sprite2D.new()
	sprite.texture = SPARK
	sprite.modulate = tint
	sprite.scale = Vector2.ONE * size * 0.55
	sprite.z_index = 240
	game.add_child(sprite)
	sprite.global_position = actor.global_position + offset
	var tween := sprite.create_tween().set_parallel(true)
	tween.tween_property(sprite, "scale", Vector2.ONE * size * 1.35, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(sprite, "modulate:a", 0.0, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(sprite.queue_free)
