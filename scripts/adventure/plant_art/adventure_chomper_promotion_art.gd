## 大嘴花每转叠一顶不同颜色的鸭舌帽，整叠跟随上颚的原生动画。
extends RefCounted
class_name AdventureChomperPromotionArt

## 供战场、卡面和图鉴一致匹配的物种编号。
const PLANT_TYPE: int = 7
## 双倍分辨率帽堆图集，含头壳遮住的后帽圈与帽檐接触阴影。
const ATLAS_PATH: String = "res://assets/adventure/plants/chomper/promotion_caps.png"
## 同一植物实例在转职切换时复用的帽堆节点名。
const STACK_LAYER: StringName = &"ChomperPromotionCaps"
## 共享的原动画子层绑定。
const Binding = preload("res://scripts/adventure/plant_art/promotion_sprite_binding.gd")
## 各档未裁切的画格大小，单位为图集像素。
const TILE_SIZE: Vector2 = Vector2(160, 152)
## 画格左上角相对原生上颚贴图的绘制原点，单位为局部像素。
const TILE_ORIGIN: Vector2 = Vector2(-9, -55)
## 依次叠上红、金黄、湖蓝与米白帽子的裁片，含贴合用阴影。
const REGIONS: Array[Rect2] = [Rect2(25, 80, 115, 64), Rect2(178, 59, 122, 85),
	Rect2(338, 40, 122, 104), Rect2(496, 21, 124, 123)]
## 保存该卡面小像原比例，反复换档时从同一个比例重新构图。
const CARD_SCALE_META: StringName = &"chomper_caps_base_scale"
## 小像容器相对于卡面顶部的帽冠上界，保留四像素边距。
const CARD_TOP_LIMIT: float = -26.0


## 为静态卡面 [param preview] 应用 [param rank] 转帽子，并调整构图避免多顶帽子超出卡边。
## 返回是否找到并装配卡面角色；零转恢复卡面小像原比例。
static func apply_to_preview(preview: Node2D, rank: int) -> bool:
	if preview == null:
		return false
	var plant := preview.get_node_or_null(^"Plant007Chomper") as Node2D # 卡面独立小像根节点。
	if plant == null:
		return false
	var body := plant.get_node_or_null(^"Body/BodyCorrect") as Node2D # 与实战使用相同的上颚挂点。
	if not apply_to_body(body, rank):
		return false
	var base_scale: Vector2 = plant.get_meta(CARD_SCALE_META, plant.scale) # 使用卡牌已有比例作为一次性基准。
	plant.set_meta(CARD_SCALE_META, base_scale)
	plant.scale = base_scale
	if rank > 0:
		var caps := body.get_node(^"Chomper_topjaw/ChomperPromotionCaps") as Sprite2D # 本档实际绘制的帽堆。
		var to_preview: Transform2D = preview.global_transform.affine_inverse() * caps.global_transform # 在小像容器里计算实际裁边。
		var top: float = (to_preview * caps.get_rect()).position.y # 保留斜戴后帽冠的位置。
		if top < CARD_TOP_LIMIT:
			plant.scale *= (plant.position.y - CARD_TOP_LIMIT) / (plant.position.y - top)
	return true


## 在 [param body] 的上颚挂 [param rank] 顶帽子；0 移除配饰。
## 返回是否成功。待机、咬合、咀嚼和吞咽共用上颚的姿态与可见性。
static func apply_to_body(body: Node2D, rank: int) -> bool:
	if body == null or rank < 0 or rank > REGIONS.size():
		return false
	var head := body.get_node_or_null(^"Chomper_topjaw") as Sprite2D # 原生头顶与张嘴动作共用的分件。
	if head == null:
		return false
	if rank == 0:
		Binding.remove_layer(head, STACK_LAYER)
		return true
	var atlas := load(ATLAS_PATH) as Texture2D # 首次显示转职外观才加载贴图。
	if atlas == null:
		return false
	var part: Sprite2D = Binding.ensure_layer(head, STACK_LAYER) # 保留原动画直接驱动上颚贴图的所有权。
	var region: Rect2 = REGIONS[rank - 1] # 裁片四周留白用于纹理过滤和静态构图。
	part.texture = atlas
	part.region_enabled = true
	part.region_filter_clip_enabled = true
	part.region_rect = region
	part.centered = false
	part.offset = Vector2.ZERO
	part.position = TILE_ORIGIN + region.position.posmodv(TILE_SIZE) * 0.5
	part.scale = Vector2(0.5, 0.5)
	part.use_parent_material = true
	return true
