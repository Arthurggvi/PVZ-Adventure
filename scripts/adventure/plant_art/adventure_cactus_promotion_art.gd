## 仙人掌的针织套装。服装跟随原生上身和四段手臂，伸缩段仍使用原来的绘制。
extends RefCounted
class_name AdventureCactusPromotionArt

## 仙人掌的物种编号。
const PLANT_TYPE: int = 27
## 仅在转职外观显示时加载的双倍分辨率裁片。
const ATLAS_PATH: String = "res://assets/adventure/plants/cactus/promotion_knitwear.png"
## 复用原生骨骼精灵下的服饰层。
const Binding = preload("res://scripts/adventure/plant_art/promotion_sprite_binding.gd")
## 装配到上身的毛衣与帽子层。
const OUTFIT_LAYER: StringName = &"CactusPromotionOutfit"
## 装配到各段手臂的衣袖层。
const SLEEVE_LAYER: StringName = &"CactusPromotionSleeve"
## 装配到抬起的两处臂尖的手套层。
const MITTEN_LAYER: StringName = &"CactusPromotionMitten"
## 解除服饰时还原原臂的绘制范围。
const ARM_REGION_META: StringName = &"cactus_promotion_arm_region"
## 帽冠遮住头顶花粉时暂存各粒的原透明度。
const POLLEN_ALPHA_META: StringName = &"cactus_promotion_pollen_alpha"

## 裁片按上身、近远衣袖和两手顺序排列。每只手套的印花紧随素色。
enum Tile {
	SWEATER, CAP_AND_SWEATER, PRINTED_OUTFIT,
	NEAR_ELBOW, NEAR_SLEEVE, FAR_ELBOW, FAR_SLEEVE,
	NEAR_MITTEN, PRINTED_NEAR_MITTEN, FAR_MITTEN, PRINTED_FAR_MITTEN,
}
## 图集各裁片的尺寸和位置，单位为双倍分辨率像素。
const REGIONS: Array[Rect2] = [
	Rect2(2, 2, 109, 90), Rect2(116, 2, 133, 189), Rect2(254, 2, 133, 189),
	Rect2(392, 2, 49, 52), Rect2(446, 2, 39, 48),
	Rect2(490, 2, 37, 35), Rect2(532, 2, 34, 31),
	Rect2(571, 2, 57, 73), Rect2(2, 196, 57, 73),
	Rect2(64, 196, 49, 63), Rect2(118, 196, 49, 63),
]
## 每个裁片相对其原生精灵的偏移，单位为双倍分辨率像素。
const OFFSETS: Array[Vector2] = [
	Vector2(10, 57), Vector2(10, -42), Vector2(10, -42),
	Vector2(7, -4), Vector2(13, 57), Vector2(-5, 7), Vector2(8, 37),
	Vector2(5, 4), Vector2(5, 4), Vector2(0, 0), Vector2(0, 0),
]
## 每项依次为原生手臂路径、衣袖裁片、露出的臂尖高度与手套裁片。肘部整段包在衣袖内。
const ARMS: Array[Array] = [
	[^"Cactus_arm1_2", Tile.NEAR_ELBOW, 0.0, -1],
	[^"Cactus_arm1_1", Tile.NEAR_SLEEVE, 31.0, Tile.NEAR_MITTEN],
	[^"Cactus_arm2_2", Tile.FAR_ELBOW, 0.0, -1],
	[^"Cactus_arm2_1", Tile.FAR_SLEEVE, 21.0, Tile.FAR_MITTEN],
]
## 鸭舌帽遮住花粉的出发点。露出的花瓣仍按原动画绘制。
const POLLEN_PARTS: Array[NodePath] = [^"Cactus_floer_top", ^"Cactus_floer_top2", ^"Cactus_floer_top3"]


## 给 [param preview] 中的卡面植物装配 [param rank] 转服饰，返回是否找到上身。
static func apply_to_preview(preview: Node2D, rank: int) -> bool:
	return preview != null and apply_to_body(preview.get_node_or_null(^"Plant027Cactus/Body/BodyCorrect") as Node2D, rank)


## 给 [param body] 装配 [param rank] 转服饰。零转卸下服饰并恢复原生露出范围。
static func apply_to_body(body: Node2D, rank: int) -> bool:
	if body == null or rank < 0 or rank > 4:
		return false
	var face := body.get_node_or_null(^"Anim_face") as Sprite2D # 原生上身承接待机、伸缩和射击的变形。
	if face == null:
		return false
	var atlas := load(ATLAS_PATH) as Texture2D if rank > 0 else null # 只为实际转职外观取贴图。
	if rank > 0 and atlas == null:
		return false
	if rank == 0:
		Binding.remove_layer(face, OUTFIT_LAYER)
	else:
		var torso: int = [Tile.SWEATER, Tile.CAP_AND_SWEATER, Tile.CAP_AND_SWEATER, Tile.PRINTED_OUTFIT][rank - 1] # 逐转加帽并在四转换印花。
		_apply_tile(face, atlas, OUTFIT_LAYER, torso)
	for slot: Array in ARMS: # 衣袖随各自的肘部和腕部弯动。
		var arm := body.get_node_or_null(slot[0]) as Sprite2D # 卡面和战斗沿用相同的原生部件。
		if arm != null:
			_apply_arm(arm, atlas, rank, slot)
	_set_pollen_covered(body, rank >= 2)
	return true


## 给 [param arm] 装配 [param rank] 转衣袖和手套。[param slot] 描述裁片与原臂露出范围，
## [param atlas] 提供共用的位图。空绘制范围保留原动画锚点。
static func _apply_arm(arm: Sprite2D, atlas: Texture2D, rank: int, slot: Array) -> void:
	if rank == 0:
		Binding.remove_layer(arm, SLEEVE_LAYER)
		Binding.remove_layer(arm, MITTEN_LAYER)
		if arm.has_meta(ARM_REGION_META):
			var region: Array = arm.get_meta(ARM_REGION_META) # 还原来自当前实例的初始裁边。
			arm.region_enabled = region[0]
			arm.region_rect = region[1]
			arm.region_filter_clip_enabled = region[2]
			arm.remove_meta(ARM_REGION_META)
		return
	_apply_tile(arm, atlas, SLEEVE_LAYER, slot[1])
	var padded: bool = rank >= 3 and int(slot[3]) >= 0 # 只有两个抬起的臂尖套手套。
	if padded:
		_apply_tile(arm, atlas, MITTEN_LAYER, int(slot[3]) + int(rank == 4))
	else:
		Binding.remove_layer(arm, MITTEN_LAYER)
	if arm.texture != null:
		if not arm.has_meta(ARM_REGION_META):
			arm.set_meta(ARM_REGION_META, [arm.region_enabled, arm.region_rect, arm.region_filter_clip_enabled])
		var exposed: float = 0.0 if padded else float(slot[2]) # 戴手套后由布料覆盖整段原臂。
		arm.region_rect = Rect2(0.0, 0.0, arm.texture.get_width(), exposed)
		arm.region_enabled = true
		arm.region_filter_clip_enabled = true


## 在 [param anchor] 下重用 [param layer_name]，从 [param atlas] 选 [param tile] 并还原挂点坐标。
static func _apply_tile(anchor: Sprite2D, atlas: Texture2D, layer_name: StringName, tile: int) -> void:
	var part: Sprite2D = Binding.ensure_layer(anchor, layer_name) # 与原生精灵共用姿态、透明度和遮挡顺序。
	part.texture = atlas
	part.centered = false
	part.offset = Vector2.ZERO
	part.position = OFFSETS[tile] * 0.5
	part.scale = Vector2(0.5, 0.5)
	part.region_rect = REGIONS[tile]
	part.region_enabled = true
	part.region_filter_clip_enabled = true
	part.use_parent_material = true


## [param covered] 表示 [param body] 已戴帽。隐藏罩在帽冠下的独立花粉层。
static func _set_pollen_covered(body: Node2D, covered: bool) -> void:
	for path: NodePath in POLLEN_PARTS: # 动画仍驱动每枚花粉，衬在帽后时只改变绘制透明度。
		var part := body.get_node_or_null(path) as Sprite2D # 卡面的小像也沿用相同的部件名称。
		if part == null:
			continue
		if covered:
			if not part.has_meta(POLLEN_ALPHA_META):
				part.set_meta(POLLEN_ALPHA_META, part.modulate.a)
			part.modulate.a = 0.0
		elif part.has_meta(POLLEN_ALPHA_META):
			part.modulate.a = float(part.get_meta(POLLEN_ALPHA_META))
			part.remove_meta(POLLEN_ALPHA_META)
