## Shared imported frames and short-lived presentation; no combat queries or per-unit texture copies.
extends RefCounted

const ROOT := "res://assets/adventure/zombies/mushroom/"
static var _warned: Dictionary = {}
static var _fallbacks: Dictionary[String, SpriteFrames] = {}

## Missing external art must not prevent headless combat verification or corrupt the scene registry.
## A packaged asset install replaces this explicit development-only placeholder.
static func frames(clip_set: String) -> SpriteFrames:
	var path: String = ROOT + clip_set + ".tres"
	if ResourceLoader.exists(path):
		var resource: SpriteFrames = load(path) as SpriteFrames
		if resource != null:
			return resource
	if not _warned.has(clip_set):
		_warned[clip_set] = true
		push_warning("Mushroom imported art missing: " + path)
	if not _fallbacks.has(clip_set):
		_fallbacks[clip_set] = _fallback_frames(clip_set)
	return _fallbacks[clip_set]

static func _fallback_frames(clip_set: String) -> SpriteFrames:
	var result := SpriteFrames.new()
	result.remove_animation(&"default")
	var image := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	# Deliberately simple debug silhouette; never substitutes for the approved textures in a release.
	var color := Color(0.32, 0.51, 0.23) if clip_set == "body" else Color(0.42, 0.32, 0.37)
	for y: int in range(35, 242):
		for x: int in range(55, 201):
			if (Vector2(x-128,y-65)/Vector2(72,31)).length_squared() <= 1.0 or (y>=65 and abs(x-128)<=21):
				image.set_pixel(x,y,color)
	var texture: ImageTexture = ImageTexture.create_from_image(image)
	for name: StringName in [&"idle", &"walk", &"eat", &"conversion", &"death", &"burst"]:
		result.add_animation(name)
		result.set_animation_speed(name, 1.0 if name == &"death" else 8.0)
		result.set_animation_loop(name, name in [&"idle", &"walk", &"eat"])
		result.add_frame(name,texture)
	return result

## Draw both approved radial spore layers with a common world-space foot anchor.
static func spores(source: Zombie000Base, pitch: Vector2) -> void:
	var row := source.get_parent() as CanvasItem
	if row == null or row.is_queued_for_deletion():
		return
	if not ResourceLoader.exists(ROOT+"spore_back.tres") or not ResourceLoader.exists(ROOT+"spore_front.tres"):
		var fallback: Node2D = preload("res://scripts/character/zombie/mushroom/mushroom_bloom.gd").new()
		row.add_child(fallback)
		fallback.global_position = source.global_position
		fallback.call("start", pitch, false)
		return
	for layer: String in ["back","front"]:
		var sprite := AnimatedSprite2D.new()
		sprite.sprite_frames = frames("spore_"+layer)
		sprite.centered = false
		# Keep the same 3x3 footprint and common foot anchor for native or reduced art.
		var texture: Texture2D = sprite.sprite_frames.get_frame_texture(&"burst",0)
		var logical: Vector2 = texture.get_size() if texture != null else Vector2(448,320)
		if logical.x <= 0.0 or logical.y <= 0.0:
			logical = Vector2(448,320)
		sprite.offset = Vector2(-224,-270)*logical/Vector2(448,320)
		sprite.scale = Vector2(pitch.x*3.0,pitch.y*2.4)/logical
		sprite.z_index = source.z_index + (-1 if layer=="back" else 2)
		row.add_child(sprite)
		sprite.global_position = source.global_position
		sprite.animation_finished.connect(sprite.queue_free,CONNECT_ONE_SHOT)
		sprite.play(&"burst")

## A dead fungal body leaves only a bounded, non-collidable wind/heap presentation.
static func scatter(source: Zombie000Base, sprite: AnimatedSprite2D) -> void:
	var row := source.get_parent() as CanvasItem
	if row == null or row.is_queued_for_deletion():
		return
	var residue := AnimatedSprite2D.new()
	residue.sprite_frames = sprite.sprite_frames
	residue.centered = sprite.centered
	residue.offset = sprite.offset
	residue.z_index = source.z_index + source.body.z_index
	row.add_child(residue)
	residue.global_transform = sprite.global_transform
	residue.modulate = sprite.modulate
	residue.animation_finished.connect(func() -> void:
		if not is_instance_valid(residue) or residue.is_queued_for_deletion():
			return
		# 静止残骸只需当前终帧。保留原 AtlasTexture 的边距和过滤，避免持续持有转换及死亡的其它图页。
		var terminal: Texture2D = residue.sprite_frames.get_frame_texture(residue.animation,residue.frame) # 播放器最后实际显示的帧。
		if terminal != null:
			var still := SpriteFrames.new() # 只引用原终帧，不复制像素、不创建新 GPU 纹理。
			still.add_frame(&"default",terminal)
			residue.sprite_frames = still
			residue.animation = &"default"
			residue.frame = 0
			residue.pause()
		var fade: Tween = residue.create_tween()
		fade.tween_interval(2.5)
		fade.tween_property(residue,"modulate:a",0.0,0.6)
		fade.tween_callback(residue.queue_free)
	, CONNECT_ONE_SHOT)
	residue.play(&"death")

## Generic infected-death birth effect, independent of the victim's species and texture rig.
static func birth(source: Zombie000Base, pitch: Vector2) -> void:
	var row := source.get_parent() as CanvasItem
	if row == null or row.is_queued_for_deletion():
		return
	var fx: Node2D = preload("res://scripts/character/zombie/mushroom/mushroom_bloom.gd").new()
	row.add_child(fx)
	fx.global_position = source.global_position
	fx.z_index = source.z_index + 2
	fx.call("start", pitch, true)
