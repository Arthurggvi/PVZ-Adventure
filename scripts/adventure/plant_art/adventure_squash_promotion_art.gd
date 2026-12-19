## 窝瓜逐转加上倒扣的泡面桶、像素墨镜和烟，四转以王冠替换桶。
## 配饰和贴合阴影共用原生脸部精灵的姿态，随待机、起跳和落地一起变形。
extends RefCounted
class_name AdventureSquashPromotionArt

## 窝瓜的物种编号。
const PLANT_TYPE: int = 18
## 四档装束使用同一张双倍分辨率图集，首次使用时加载。
const ATLAS_PATH: String = "res://assets/adventure/plants/squash/promotion_gear.png"
## 在原有球面精灵上附加的绘制层，切换档位时复用。
const OUTFIT_LAYER: StringName = &"SquashPromotionOutfit"
## 保存在瓜蒂节点上的原可见性，卡面恢复零转时使用。
const STEM_VISIBILITY_META: StringName = &"squash_promotion_stem_visible"
## 共享的原动画子层绑定。
const Binding = preload("res://scripts/adventure/plant_art/promotion_sprite_binding.gd")
## 图集每个画格的原始宽高，单位为图集像素。
const TILE_SIZE: Vector2 = Vector2(196, 192)
## 每个画格的左上角在原生身体贴图中的坐标。
const TILE_ORIGIN: Vector2 = Vector2(7, -36)
## 各档画格中的有效裁片，包含桶沿、冠沿和眼镜接触阴影。
const REGIONS: Array[Rect2] = [
	Rect2(23, 33, 97, 94), Rect2(219, 33, 97, 120),
	Rect2(23, 225, 138, 146), Rect2(220, 230, 137, 141),
]
## 卡面小像的原比例，重复换档时以同一比例构图。
const CARD_SCALE_META: StringName = &"squash_promotion_base_scale"
## 头饰不得越过卡面脸部画框的顶部边距。
const CARD_TOP_LIMIT: float = -26.0


## 为 [param preview] 应用 [param rank] 转装束，返回是否找到与实战共用的原画挂点。
## 头饰较高时缩放小像，切回零转则恢复卡面的原比例。
static func apply_to_preview(preview: Node2D, rank: int) -> bool:
	if preview == null:
		return false
	var plant := preview.get_node_or_null(^"Plant018Squash") as Node2D # 静态卡面的小像根节点。
	if plant == null:
		return false
	var body := plant.get_node_or_null(^"Body/BodyCorrect") as Node2D # 卡面身体的贴图原点与出战场景可以不同。
	if not apply_to_body(body, rank):
		return false
	var original_scale: Vector2 = plant.get_meta(CARD_SCALE_META, plant.scale) # 避免反复切换时累积缩放。
	plant.set_meta(CARD_SCALE_META, original_scale)
	plant.scale = original_scale
	if rank > 0:
		var outfit := body.get_node(^"Squash_body/SquashPromotionOutfit") as Sprite2D # 本档真实绘制的裁片。
		var to_preview: Transform2D = preview.global_transform.affine_inverse() * outfit.global_transform # 换算到小像容器坐标。
		var top: float = (to_preview * outfit.get_rect()).position.y # 用实际桶口或冠尖计算上沿。
		if top < CARD_TOP_LIMIT:
			plant.scale *= (plant.position.y - CARD_TOP_LIMIT) / (plant.position.y - top)
	return true


## 给 [param body] 挂 [param rank] 转装束，0 恢复原色外观，返回是否找到身体精灵。
## 镜片覆盖原有眼位，烟嘴和桶底定位在同一张原生脸部贴图上。
static func apply_to_body(body: Node2D, rank: int) -> bool:
	if body == null or rank < 0 or rank > REGIONS.size():
		return false
	var anchor := body.get_node_or_null(^"Squash_body") as Sprite2D # 头顶、眼窝、嘴角共用本体的原生姿态。
	if anchor == null:
		return false
	var stem := body.get_node_or_null(^"Squash_stem") as Sprite2D # 被桶或冠包在内部的原瓜蒂。
	if rank == 0:
		Binding.remove_layer(anchor, OUTFIT_LAYER)
		if stem != null and stem.has_meta(STEM_VISIBILITY_META):
			stem.visible = stem.get_meta(STEM_VISIBILITY_META)
			stem.remove_meta(STEM_VISIBILITY_META)
		return true
	var atlas := load(ATLAS_PATH) as Texture2D # 只在查到转职并且已有原画挂点时加载。
	if atlas == null:
		return false
	if stem != null and not stem.has_meta(STEM_VISIBILITY_META):
		stem.set_meta(STEM_VISIBILITY_META, stem.visible)
		stem.hide()
	var outfit: Sprite2D = Binding.ensure_layer(anchor, OUTFIT_LAYER) # 一株只增加一枚绘制精灵。
	var region: Rect2 = REGIONS[rank - 1] # 四转裁片使用王冠，保留墨镜与烟。
	outfit.texture = atlas
	outfit.region_enabled = true
	outfit.region_filter_clip_enabled = true
	outfit.region_rect = region
	outfit.centered = false
	outfit.offset = Vector2.ZERO
	outfit.position = anchor.get_rect().position + TILE_ORIGIN + region.position.posmodv(TILE_SIZE) * 0.5
	outfit.scale = Vector2(0.5, 0.5)
	outfit.z_index = 1 # 镜片绘制在本体独立瞳孔和眉毛前方。
	outfit.use_parent_material = true
	return true
