## 学校面部数据缓存。只使用现有原画及数值区域；不生成或导入任何新美术文件。
extends RefCounted

const SourceRegion = preload("res://scripts/battle/texture_source_region.gd")

const Catalog = preload("res://resources/adventure/visuals/school_face_regions.tres")
const MASK_LIMIT: int = 512

class Profile:
	var key: String
	var region: Vector4
	var mask: Texture2D

var _profiles: Dictionary[String, Profile] = {}
var _missing: Dictionary[String, bool] = {}

## AtlasTexture 使用底层原画 UV，所以整个图集共享一份覆盖率数据。
func profile_for(texture: Texture2D) -> Profile:
	if texture == null:
		return null
	var source: Dictionary = SourceRegion.describe(texture)
	var key: String = str(source.get("path", ""))
	if _profiles.has(key):
		return _profiles[key]
	if key.is_empty() or _missing.has(key):
		return null
	if not Catalog.surfaces.has(key) and not Catalog.atlas_regions.has(key):
		_missing[key] = true
		return null
	var profile := Profile.new()
	profile.key = key
	if Catalog.atlas_regions.has(key):
		profile.mask = _build_coverage(source.size, Catalog.atlas_regions[key])
	else:
		profile.region = Catalog.surfaces[key]
	_profiles[key] = profile
	return profile

## 每个已使用图集仅一次解析。L8 是 GPU 覆盖率数据（不是绘制的脸或替换原画）。
## 使用原始图集长宽比，最宽边不超过 512；逐扫描行写入以避免逐像素脚本循环。
func _build_coverage(size: Vector2, regions: PackedVector4Array) -> Texture2D:
	var ratio: float = minf(1.0, float(MASK_LIMIT) / maxf(size.x, size.y))
	var dimensions := Vector2i(maxi(1, roundi(size.x * ratio)), maxi(1, roundi(size.y * ratio)))
	var data := Image.create(dimensions.x, dimensions.y, false, Image.FORMAT_L8)
	data.fill(Color.BLACK)
	for rect: Vector4 in regions:
		var center := Vector2(rect.x, rect.y) * Vector2(dimensions)
		var radius := Vector2(absf(rect.z), absf(rect.w)) * Vector2(dimensions)
		var top: int = clampi(floori(center.y - radius.y), 0, dimensions.y)
		var bottom: int = clampi(ceili(center.y + radius.y), 0, dimensions.y)
		for y: int in range(top, bottom):
			var cross: float = (float(y) + 0.5 - center.y) / maxf(0.5, radius.y)
			var span: float = radius.x if rect.w < 0.0 else radius.x * sqrt(maxf(0.0, 1.0 - cross * cross))
			var left: int = clampi(floori(center.x - span), 0, dimensions.x)
			var right: int = clampi(ceili(center.x + span), 0, dimensions.x)
			if right > left:
				data.fill_rect(Rect2i(left, y, right - left, 1), Color.WHITE)
	return ImageTexture.create_from_image(data)
