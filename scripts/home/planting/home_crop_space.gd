## 作物的完整成长占位。渲染与装修使用相同原画比例和土面锚点。
extends RefCounted

## 正式资源的离线尺寸，不在装修时加载纹理或模型。
const Data = preload("res://scripts/home/planting/home_crop_geometry_data.gd")
## 盆底原点至内部锚点。
const POT_ANCHOR := .071
## 锚点至土面；与 HomeCropVisual 的成长、浇水定位共享。
const SOIL_LEVEL := .235
## 成熟原画实际米制最大宽高及下缘入土偏移。
const CARD_BOUNDS := Vector2(.575, .635)
const CARD_SINK := .017
## 目录中的金盏花稳定物种编号；正式规则使用同一个 PlantType。
const MARIGOLD := 39

## [param source_size] 原画像素尺寸换算为游戏中的实际米制宽高。
static func card_size(source_size: Vector2) -> Vector2:
	var fit := minf(CARD_BOUNDS.x / source_size.x, CARD_BOUNDS.y / source_size.y)
	return source_size * fit

## [param plot] 的整个成长周期占位（盆根坐标）；不依赖实时阶段或镜头角度。
## 早期网格与成熟植株并集；相机朝向的卡片保留全方向可见的宽度。
static func bounds(plot: Dictionary) -> AABB:
	if plot.is_empty():
		return AABB()
	var result: AABB = Data.MESH_BOUNDS[&"Leaves"] # 共用早期形态的最大生长轮廓。
	for name: StringName in [&"Seed", &"Sprout"]:
		result = result.merge(Data.MESH_BOUNDS[name])
	result.position.y += POT_ANCHOR
	var plant := int(plot.plant) # 物种决定实际成熟形态，品质仅改变颜色。
	if plant == MARIGOLD:
		var flower: AABB = Data.MESH_BOUNDS[&"Marigold"]
		flower.position.y += POT_ANCHOR
		return result.merge(flower)
	if not Data.CARD_SIZES.has(plant):
		return result # 原画资源缺失时渲染也回落至叶片模型。
	var size := card_size(Data.CARD_SIZES[plant])
	var card := AABB(Vector3(-size.x * .5, POT_ANCHOR + SOIL_LEVEL - CARD_SINK, -size.x * .5),
			Vector3(size.x, size.y, size.x))
	return result.merge(card)
