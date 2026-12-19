## 素材级面部语义：原画坐标中的椭圆/整块覆盖，不依赖物种、节点名或骨骼命名。
extends Resource

## 单张分件贴图：中心 UV、半径 UV；负半径表示整个独立五官分件。
@export var surfaces: Dictionary[String, Vector4] = {}
## 图集：归一化中心、半径；负 W 表示严格限制在原始图块中的矩形。
@export var atlas_regions: Dictionary[String, PackedVector4Array] = {}
