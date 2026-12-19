## 大喷菇的一至四转配饰逐阶叠加，由原生菌盖和菌柄分件带动。
extends RefCounted
class_name AdventureFumeShroomPromotionArt

## 大喷菇的物种编号，供卡面和图鉴派发。
const PLANT_TYPE: int = 11
## 仅在显示转职外观时加载的双倍分辨率配饰图集。
const ATLAS_PATH: String = "res://assets/adventure/plants/fume_shroom/promotion_accessories.png"
## 共享的原生挂点子层入口，卡面切阶时复用同名精灵。
const Binding = preload("res://scripts/adventure/plant_art/promotion_sprite_binding.gd")
## 露在菌盖轮廓后面的近耳和远耳裁片。
const EARS: Rect2 = Rect2(190, 2, 156, 80)
## 二、三转的发箍和菌盖接触阴影。
const BAND: Rect2 = Rect2(190, 86, 136, 54)
## 四转的爱心印花、接触阴影和发箍合成层，印花压在发箍下方。
const PRINTED_CAP: Rect2 = Rect2(2, 2, 184, 154)
## 卷曲尾巴裁片，根部伸进菌柄轮廓。
const TAIL: Rect2 = Rect2(190, 144, 90, 62)


## 在静态卡面 [param preview] 上显示 [param rank] 转外观，返回是否找到两个挂点。
static func apply_to_preview(preview: Node2D, rank: int) -> bool:
	if preview == null:
		return false
	var body := preview.get_node_or_null(^"Plant011FumeShroom/Body/BodyCorrect") as Node2D # 卡面保留原动画分件名称。
	return apply_to_body(body, rank)


## 将 [param rank] 转的常驻配饰绑定到 [param body]，0 收起所有配饰。
## 缺少原生挂点或图集时返回 false；重复调用不增加精灵数量。
static func apply_to_body(body: Node2D, rank: int) -> bool:
	if body == null or rank < 0 or rank > 4:
		return false
	var cap := body.get_node_or_null(^"DoomShroom_head") as Sprite2D # 原动画以此分件驱动菌盖的姿态。
	var stem := body.get_node_or_null(^"Anim_face") as Sprite2D # 菌柄扭动时尾巴根部随它一起移动。
	if cap == null or stem == null:
		return false
	var atlas: Texture2D = null # 无转职的角色无需加载配饰贴图。
	if rank > 0:
		atlas = load(ATLAS_PATH) as Texture2D
		if atlas == null:
			return false
	_set_part(cap, &"FumeCatEars", atlas, EARS, Vector2(8, -24), true)
	if rank == 4:
		_set_part(cap, &"FumeCapTrim", atlas, PRINTED_CAP, Vector2(0, -6), false)
	else:
		_set_part(cap, &"FumeCapTrim", atlas if rank >= 2 else null, BAND, Vector2(12, -6), false)
	_set_part(stem, &"FumeCatTail", atlas if rank >= 3 else null, TAIL, Vector2(-33, 1), true)
	return true


## 在 [param anchor] 下复用 [param layer_name]，把 [param atlas] 内的 [param region] 放到原贴图的 [param origin]。
## [param behind] 让耳根或尾巴根由原生轮廓遮住。空图集撤销该层。
static func _set_part(anchor: Sprite2D, layer_name: StringName, atlas: Texture2D,
		region: Rect2, origin: Vector2, behind: bool) -> void:
	if atlas == null:
		Binding.remove_layer(anchor, layer_name)
		return
	var part: Sprite2D = Binding.ensure_layer(anchor, layer_name) # 始终继承源分件的动画变换和可见性。
	part.texture = atlas
	part.centered = false
	part.offset = Vector2.ZERO
	part.position = origin
	part.scale = Vector2(0.5, 0.5)
	part.region_enabled = true
	part.region_filter_clip_enabled = true
	part.region_rect = region
	part.show_behind_parent = behind
	part.use_parent_material = true
	part.show()
