## 纯程序烘焙的树脂表现图集，按需共享纹理；不参与战斗随机。
extends RefCounted

const PATH: String = "res://assets/adventure/plants/sapfling/promotion_fx.png"
const TILE: int = 256
enum Kind { DROP, SMEAR, RING, CRYSTAL, SHARD, GLOW }
static var _atlas: Texture2D
static var _tiles: Array[AtlasTexture] = []

## [param kind] 对应唯一烘焙图块，运行期不复制纹理像素。
static func tile(kind: int) -> Texture2D:
	if _tiles.is_empty():
		_atlas=load(PATH) as Texture2D
		for index:int in range(6):
			var region:=AtlasTexture.new() # 图集切片由所有地表、冲击和封存共享。
			region.atlas=_atlas
			region.region=Rect2(index%3*TILE,floori(float(index)/3.0)*TILE,TILE,TILE)
			region.filter_clip=true
			_tiles.append(region)
	return _tiles[kind]
