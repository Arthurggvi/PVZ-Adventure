## 寒冰射手的冬装转职外观，共用原生的脸部和上段茎动画挂点。
extends RefCounted
class_name AdventureSnowPeaPromotionArt

## 寒冰射手的物种编号，用于卡面和图鉴派发。
const PLANT_TYPE: int = 6
## 转职撤销使用公共绘制层所有权。
const Binding = preload("res://scripts/adventure/plant_art/promotion_sprite_binding.gd")
## 冬装只随实际需要的卡面或出战实例加载。
const GEAR_ATLAS_PATH: String = "res://assets/adventure/plants/snow_pea/winter_accessories.png"
## 头部裁片的双倍分辨率格子尺寸。
const HEAD_TILE: Vector2 = Vector2(192, 172)
## 围巾裁片使用半宽格，普通与印花并排存放。
const SCARF_TILE: Vector2 = Vector2(96, 172)
## 头部格子相对于脸部贴图左上角的偏移，单位为双倍分辨率像素。
const HEAD_ORIGIN: Vector2 = Vector2(-20, -64)
## 围巾格子相对于上段茎贴图左上角的偏移，单位为双倍分辨率像素。
const SCARF_ORIGIN: Vector2 = Vector2(-28, -20)
## 二至四转的棉帽、滑雪镜与接触阴影。
const HEAD_FRONT: Array[Rect2] = [Rect2(26, 17, 111, 93), Rect2(218, 17, 126, 121), Rect2(410, 17, 126, 121)]
## 棉帽卷边与镜带贴在轮廓后方的部分。
const HEAD_REAR: Array[Rect2] = [Rect2(26, 249, 110, 25), Rect2(218, 249, 110, 49), Rect2(410, 249, 110, 50)]
## 普通与四转印花围巾的正面绳结与垂落的尾端。
const SCARF_FRONT: Array[Rect2] = [Rect2(590, 26, 60, 48), Rect2(686, 26, 60, 48)]
## 折到上段茎后侧的围巾领口。
const SCARF_REAR: Array[Rect2] = [Rect2(611, 198, 39, 13), Rect2(707, 198, 39, 13)]


## 在卡面 [param preview] 上显示 [param rank] 转的外观。缺少预期挂点时返回 false。
static func apply_to_preview(preview: Node2D, rank: int) -> bool:
	if preview == null:
		return false
	var body := preview.get_node_or_null(^"Plant006SnowPea/Body/BodyCorrect") as Node2D # 卡面保留与实战相同的枢轴。
	return apply_to_body(body, rank)


## 给 [param body] 套用 [param rank] 转的外观，0 撤销配饰。缺少挂点或图集时返回 false。
static func apply_to_body(body: Node2D, rank: int) -> bool:
	if body == null or rank < 0 or rank > 4:
		return false
	var face := body.get_node_or_null(^"Anim_stem/stem_correct/Anim_face") as Sprite2D # 待机与发射的变形来自脸部轨道。
	var stem := body.get_node_or_null(^"Stalk_top") as Sprite2D # 围巾跟着颈部弯曲，并由头和前叶遮挡。
	if face == null or stem == null:
		return false
	var atlas: Texture2D = null # 未转职时也允许卡面收起已有配饰，无需加载贴图。
	if rank > 0:
		atlas = load(GEAR_ATLAS_PATH) as Texture2D
		if atlas == null:
			return false
	var scarf_index: int = int(rank == 4) # 四转替换为同版型的印花剪裁。
	var head_index: int = rank - 2 # 二转才开始佩戴头部配件。
	_apply_layers(stem, atlas, SCARF_TILE, SCARF_ORIGIN,
		SCARF_FRONT[scarf_index] if rank > 0 else Rect2(), SCARF_REAR[scarf_index] if rank > 0 else Rect2(), 0)
	_apply_layers(face, atlas, HEAD_TILE, HEAD_ORIGIN,
		HEAD_FRONT[head_index] if rank >= 2 else Rect2(), HEAD_REAR[head_index] if rank >= 2 else Rect2(), 1)
	return true


## 用 [param atlas] 将 [param front] 和 [param rear] 裁片放在 [param anchor] 两侧。
## [param tile]、[param origin] 恢复裁切前的挂点；[param forward_depth] 将镜片放到眨眼贴图前方。
static func _apply_layers(anchor: Sprite2D, atlas: Texture2D, tile: Vector2, origin: Vector2,
		front: Rect2, rear: Rect2, forward_depth: int) -> void:
	_set_layer(anchor, atlas, ^"SnowPeaWinterFront", front, origin + front.position.posmodv(tile), forward_depth, false)
	_set_layer(anchor, atlas, ^"SnowPeaWinterRear", rear, origin + rear.position.posmodv(tile), 0, true)


## 在 [param anchor] 下显示 [param atlas] 的 [param region]，裁片按 [param offset] 对齐原生贴图。
## [param path] 用于复用精灵；[param depth] 与 [param behind_anchor] 决定裁片的前后顺序。
static func _set_layer(anchor: Sprite2D, atlas: Texture2D, path: NodePath, region: Rect2,
		offset: Vector2, depth: int, behind_anchor: bool) -> void:
	var sprite := anchor.get_node_or_null(path) as Sprite2D # 同一卡面反复换阶时复用精灵。
	if not region.has_area():
		Binding.remove_layer(anchor, StringName(path.get_name(0)))
		return
	if sprite == null:
		sprite = Sprite2D.new()
		sprite.name = path.get_name(0)
		sprite.texture = atlas
		sprite.centered = false
		sprite.region_enabled = true
		sprite.region_filter_clip_enabled = true
		sprite.scale = Vector2(0.5, 0.5)
		sprite.show_behind_parent = behind_anchor
		sprite.z_index = depth
		sprite.use_parent_material = true
		anchor.add_child(sprite)
	sprite.region_rect = region
	sprite.offset = offset
	sprite.show()
