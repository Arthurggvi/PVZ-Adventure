## Copy only visible sprite parts, with the actual visual center as the suction pivot.
extends Node2D
const Geometry = preload("res://scripts/adventure/research/grave_buster_visual_anchors.gd")

var _body: BodyCharacter
var _start: Vector2
var _decorations: Array[Dictionary] = []

static func capture(host: Node2D, victim: Character000Base, source_parts: Array[CanvasItem], bounds: Rect2) -> Node2D:
	if not is_instance_valid(victim) or not is_instance_valid(victim.body) or not bounds.has_area():
		return null
	var body: BodyCharacter = victim.body
	var proxy := new()
	host.add_child(proxy)
	proxy.global_position = bounds.get_center()
	proxy._start = proxy.position
	proxy._body = body
	for src: CanvasItem in source_parts:
		if not is_instance_valid(src) or not src.is_visible_in_tree() or src.self_modulate.a <= 0.0:
			continue
		var part := Sprite2D.new()
		if src is Sprite2D:
			part.texture = src.texture
			part.centered = src.centered
			part.offset = src.offset
			part.flip_h = src.flip_h
			part.flip_v = src.flip_v
			part.hframes = src.hframes
			part.vframes = src.vframes
			part.frame = src.frame
			part.region_enabled = src.region_enabled
			part.region_rect = src.region_rect
			part.region_filter_clip_enabled = src.region_filter_clip_enabled
		elif src is AnimatedSprite2D and src.sprite_frames != null:
			part.texture = src.sprite_frames.get_frame_texture(src.animation, src.frame)
			part.centered = src.centered
			part.offset = src.offset
			part.flip_h = src.flip_h
			part.flip_v = src.flip_v
		if part.texture == null:
			part.free()
			continue
		part.texture_filter = src.texture_filter
		part.material = src.material if not src.use_parent_material else body.material
		part.modulate = src.self_modulate
		var ancestor: CanvasItem = src
		while ancestor != null:
			part.modulate *= ancestor.modulate
			if ancestor == body:
				break
			ancestor = ancestor.get_parent() as CanvasItem
		part.z_index = clampi(Geometry.absolute_depth(src) - Geometry.absolute_depth(body), -8, 8)
		proxy.add_child(part)
		part.global_transform = src.get_global_transform()
	if proxy.get_child_count() == 0:
		proxy.queue_free()
		return null
	# Hide the real body and its independent world-space decorations only after capturing.
	body.set_other_color(BodyCharacter.E_ChangeColors.GraveBusterDigest, Color(1, 1, 1, 0))
	for child: Node in victim.get_children():
		if child is CanvasItem and (child == victim.hp_component or child.name == &"Shadow" or child.has_meta(&"plant_growth_badge")):
			proxy._hide_decoration(child)
	return proxy

func _hide_decoration(node: CanvasItem) -> void:
	_decorations.append({"node": weakref(node), "alpha": node.modulate.a})
	node.modulate.a = 0.0

## Mouth is sampled from the animated teeth on every render update.
func advance_pose(mouth: Vector2, fraction: float) -> void:
	var t: float = smoothstep(0.0, 1.0, fraction)
	position = _start.lerp(mouth, t)
	scale = Vector2(lerpf(1.0, 0.06, t), lerpf(1.0, 0.06, t))
	rotation = -0.15 * sin(t * PI)
	modulate.a = 1.0 - smoothstep(0.85, 1.0, t)

func _exit_tree() -> void:
	if is_instance_valid(_body):
		_body.set_other_color(BodyCharacter.E_ChangeColors.GraveBusterDigest, Color.WHITE)
	for entry: Dictionary in _decorations:
		var node: CanvasItem = entry.node.get_ref() as CanvasItem
		if is_instance_valid(node) and is_zero_approx(node.modulate.a):
			node.modulate.a = entry.alpha
