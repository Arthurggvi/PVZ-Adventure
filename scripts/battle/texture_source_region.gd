## Stable provenance for native texture proxies. Only values are stored, never the original Texture2D.
## Atlas compilation, including offline serialization, retains the exact source UV rectangle.
extends RefCounted

const META: StringName = &"native_uv_source"

static func describe(texture: Texture2D) -> Dictionary:
	if texture == null:
		return {}
	if texture.has_meta(META):
		return texture.get_meta(META)
	var base: Texture2D = texture
	var rectangle := Rect2(Vector2.ZERO, texture.get_size())
	if texture is AtlasTexture:
		base = texture.atlas
		if base == null or base is AtlasTexture:
			return {}
		rectangle = texture.region
	if base.resource_path.is_empty() or not rectangle.has_area():
		return {}
	var size: Vector2 = base.get_size()
	if size.x <= 0.0 or size.y <= 0.0:
		return {}
	return {"path": base.resource_path, "size": size,
		"region": Rect2(rectangle.position / size, rectangle.size / size)}

## Converts CURRENT atlas UV to canonical original UV, even after a live proxy changes its sheet.
static func uv_mapping(texture: Texture2D) -> Vector4:
	if not is_instance_valid(texture) or not texture.has_meta(META) or not texture is AtlasTexture:
		return Vector4(1.0, 1.0, 0.0, 0.0)
	var source: Dictionary = texture.get_meta(META)
	if source.is_empty() or texture.atlas == null:
		return Vector4(1.0, 1.0, 0.0, 0.0)
	var target_size: Vector2 = texture.atlas.get_size()
	var target: Rect2 = texture.region
	if not target.has_area() or target_size.x <= 0.0 or target_size.y <= 0.0:
		return Vector4(1.0, 1.0, 0.0, 0.0)
	var current := Rect2(target.position / target_size, target.size / target_size)
	var original: Rect2 = source.region
	var ratio: Vector2 = original.size / current.size
	var bias: Vector2 = original.position - current.position * ratio
	return Vector4(ratio.x, ratio.y, bias.x, bias.y)
