## 柚子共用图集；所有飞行、命中、蓄能表现按需加载且不改变战斗随机数。
extends RefCounted

const PATH: String = "res://assets/adventure/plants/citron/promotion_fx.png"
const TILE: int = 256
enum Kind { GLOW, RING, STAR, TRAIL, SPARK, BURST, AURA, MUZZLE }
static var _atlas: Texture2D
static var _tiles: Array[AtlasTexture] = []

## [param kind] 为共享图块索引；运行期不复制纹理像素。
static func tile(kind: int) -> Texture2D:
	if _tiles.is_empty():
		_atlas = load(PATH) as Texture2D
		for index: int in range(8):
			var region := AtlasTexture.new()
			region.atlas = _atlas
			region.region = Rect2(index % 4 * TILE, floori(float(index) / 4.0) * TILE, TILE, TILE)
			region.filter_clip = true
			_tiles.append(region)
	return _tiles[kind]

static func fade(tint: Color, opacity: float) -> Color:
	return Color(tint, clampf(opacity, 0.0, 1.0))
