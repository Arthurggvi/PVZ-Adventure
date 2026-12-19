## Visual geometry uses actual current sprite transforms, never tile-center guesses.
extends RefCounted

static func sprite_rect(sprite: CanvasItem) -> Rect2:
	if sprite is Sprite2D and sprite.texture != null:
		return sprite.get_rect()
	if sprite is AnimatedSprite2D and sprite.sprite_frames != null:
		var texture: Texture2D = sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
		if texture != null:
			var size: Vector2 = texture.get_size()
			return Rect2(sprite.offset - size * 0.5 if sprite.centered else sprite.offset, size)
	return Rect2()

static func world_rect(sprite: CanvasItem) -> Rect2:
	var rect: Rect2 = sprite_rect(sprite)
	return sprite.get_global_transform() * rect if rect.has_area() else Rect2()

static func parts(body: Node) -> Array[CanvasItem]:
	var result: Array[CanvasItem] = []
	for node: Node in body.find_children("*", "Sprite2D", true, false) + body.find_children("*", "AnimatedSprite2D", true, false):
		if node is CanvasItem:
			result.append(node)
	return result

static func bounds(parts_list: Array[CanvasItem]) -> Rect2:
	var result := Rect2()
	for sprite: CanvasItem in parts_list:
		if not is_instance_valid(sprite) or not sprite.is_visible_in_tree() or sprite.self_modulate.a <= 0.0:
			continue
		var rect: Rect2 = world_rect(sprite)
		if rect.has_area():
			result = result.merge(rect) if result.has_area() else rect
	return result

static func absolute_depth(item: CanvasItem) -> int:
	var depth: int = item.z_index
	var parent: CanvasItem = item.get_parent() as CanvasItem
	while item.z_as_relative and parent != null:
		depth += parent.z_index
		item = parent
		parent = parent.get_parent() as CanvasItem
	return depth

## Actual center of a tooth, calculated after AnimationTree has updated the pose.
static func center(sprite: Sprite2D) -> Vector2:
	return sprite.to_global(sprite.get_rect().get_center())

static func jaw_middle(rig: Node2D) -> Vector2:
	var left: Sprite2D = rig.get_node("Gravebuster_tooth3")
	var right: Sprite2D = rig.get_node("Gravebuster_tooth4")
	return center(left).lerp(center(right), 0.5)
