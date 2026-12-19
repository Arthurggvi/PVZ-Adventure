## 魔术菇转职美术图集。贴图离线烘焙；全部弹体和演出共享相同的AtlasTexture，不逐弹创建材质。
extends RefCounted

## 单张低成本RGBA图集；区域间有透明留边，适配GL Compatibility。
const ATLAS: Texture2D = preload("res://assets/adventure/plants/magicshroom/promotion_fx.png")
## 牌型按真实Suit枚举映射；飞刀使用第七格，牌背为第六格。
const FACE_SIZE: Vector2i = Vector2i(256,160)
## 统一花色光谱，用于尾迹、星屑与舞台灯。
const PALETTE: Array[Color] = [
	Color("#ffe1ad"),Color("#ff8caa"),Color("#8cebd7"),
	Color("#ffd18a"),Color("#b7a4ff"),Color("#c6d7ff")
]
## 图集视图只在首次请求时建立。
static var _regions: Dictionary[Rect2i,AtlasTexture] = {}

## [param rect] 为图集像素区域，保留半透明边缘过滤。
static func region(rect: Rect2i) -> AtlasTexture:
	if not _regions.has(rect):
		var texture := AtlasTexture.new() # 仅共享纹理视图，非独立GPU资源。
		texture.atlas = ATLAS
		texture.region = Rect2(rect)
		texture.filter_clip = true
		_regions[rect] = texture
	return _regions[rect]

## [param suit] 为实际花色，[param back] 只改变绘制面。
static func card(suit: int, back: bool = false) -> AtlasTexture:
	var index: int = 5 if back else (6 if suit == 5 else clampi(suit,0,4))
	return region(Rect2i(Vector2i(index*FACE_SIZE.x,0),FACE_SIZE))

## [param suit] 选择对应命中雕刻图形。
static func impact(suit: int) -> AtlasTexture:
	return region(Rect2i(384+clampi(suit,0,5)*256,192,256,256))

## 曲面礼帽独立于飞行牌和命中动画。
static func hat() -> AtlasTexture:
	return region(Rect2i(0,192,384,384))

## 四芒星与柔光小精灵用于真正短寿命的星屑。
static func spark() -> AtlasTexture:
	return region(Rect2i(384,448,128,128))

static func haze() -> AtlasTexture:
	return region(Rect2i(512,448,128,128))

## 雕刻双环用作落帽仪式和转换收束。
static func ring() -> AtlasTexture:
	return region(Rect2i(640,448,256,256))

## 长弧光丝，飞行只绘制一层，不逐帧创建粒子。
static func trail() -> AtlasTexture:
	return region(Rect2i(896,448,256,128))

## [param suit] 的纯视觉高光颜色。
static func tint(suit: int) -> Color:
	return PALETTE[clampi(suit,0,5)]

## [param opacity] 为局部动画强度，RGB保持原材质。
static func fade(color: Color, opacity: float) -> Color:
	return Color(color.r,color.g,color.b,clampf(opacity,0.0,1.0))
