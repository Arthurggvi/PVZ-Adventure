## 墓碑吞噬者的常驻服饰，随原生头部缩放并随吞噬姿态下移。
extends RefCounted
class_name AdventureGraveBusterPromotionArt

## 墓碑吞噬者的物种编号，用于卡面和图鉴派发。
const PLANT_TYPE: int = 12
## 只在实际显示转职角色时加载的双倍分辨率配饰图集。
const ATLAS_PATH: String = "res://assets/adventure/plants/grave_buster/promotion_accessories.png"
## 头部配饰层名称；墓碑血条据此避开帽顶。
const GEAR_LAYER: StringName = &"GravePromotionGear"
## 复用生产与预览的原生挂点子层。
const Binding = preload("res://scripts/adventure/plant_art/promotion_sprite_binding.gd")
## 每档合成前的画格尺寸，单位为图集像素。
const TILE_SIZE: Vector2 = Vector2(184, 162)
## 完整画格相对于头部原贴图的左上角，单位为头部局部像素。
const TILE_ORIGIN: Vector2 = Vector2(-10, -41)
## 一至四转的配饰裁片；四转只更换同一套服饰中的帽子。
const REGIONS: Array[Rect2] = [Rect2(5, 21, 174, 81), Rect2(189, 21, 174, 93),
	Rect2(373, 21, 174, 128), Rect2(559, 11, 170, 138)]


## 将 [param rank] 转外观应用到静态卡面 [param preview]，返回是否找到并处理头部。
static func apply_to_preview(preview: Node2D, rank: int) -> bool:
	if preview == null:
		return false
	var body := preview.get_node_or_null(^"Plant012GraveBuster/Body/BodyCorrect") as Node2D # 卡面与出战沿用相同分件名称。
	return apply_to_body(body, rank)


## 将 [param rank] 转配饰绑到 [param body] 的头部，0 恢复原装。
## 缺少挂点或贴图时返回 false；同一次切阶复用已有配饰精灵。
static func apply_to_body(body: Node2D, rank: int) -> bool:
	if body == null or rank < 0 or rank > REGIONS.size():
		return false
	var head := body.get_node_or_null(^"Gravebuster_head") as Sprite2D # 帽沿、两眼和金链均以原生头部贴图定位。
	if head == null:
		return false
	if rank == 0:
		Binding.remove_layer(head, GEAR_LAYER)
		return true
	var atlas := load(ATLAS_PATH) as Texture2D # 场上同物种实例复用 Godot 的资源缓存。
	if atlas == null:
		return false
	var part: Sprite2D = Binding.ensure_layer(head, GEAR_LAYER) # 继承吞噬时头部的变形、位移和材质。
	var region: Rect2 = REGIONS[rank - 1] # 保留裁切留白，供卡面和血条使用实际外接范围。
	part.texture = atlas
	part.centered = false
	part.offset = Vector2.ZERO
	part.position = TILE_ORIGIN + region.position.posmodv(TILE_SIZE) * 0.5
	part.scale = Vector2(0.5, 0.5)
	part.region_enabled = true
	part.region_filter_clip_enabled = true
	part.region_rect = region
	part.z_index = 1 # 墨镜遮住单独播放动画的眉眼；帽沿挡住接触处的叶片。
	part.use_parent_material = true
	return true
