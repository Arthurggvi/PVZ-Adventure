## 西瓜投手的四档配饰跟随原生瓜脸，甩篮和眨眼沿用各自的动画轨道。
extends RefCounted
class_name AdventureMelonPultPromotionArt

## 复用配饰子层，使帽檐和镜框继承瓜脸的位移、旋转和挤压。
const Binding = preload("res://scripts/adventure/plant_art/promotion_sprite_binding.gd")

## 西瓜投手的物种编号，供卡面、图鉴和资源入口匹配。
const PLANT_TYPE: int = 40
## 黑白礼帽和墨镜共用一张透明图集，仅在转职外观需要时加载。
const ATLAS_PATH: String = "res://assets/adventure/plants/melon_pult/promotion_accessories.png"
## 黑色和白色裁片的横向间隔，单位为图集像素。
const WHITE_COLUMN: Vector2 = Vector2(156, 0)
## 每三个图集像素对应一个瓜脸贴图的局部像素。
const ART_SCALE: float = 1.0 / 3.0
## 矮冠礼帽及沿瓜顶裁好的帽檐接触阴影。
const HAT: Rect2 = Rect2(2, 2, 152, 91)
## 近大远小的两片镜片沿瓜脸眼位向右抬升。
const GLASSES: Rect2 = Rect2(2, 96, 144, 51)
## 帽檐前沿压住瓜顶的弧面；白帽沿用黑帽的落点。
const HAT_ORIGIN: Vector2 = Vector2(5, -18)
## 将镜片中心贴在双眼上，镜腿顺着侧脸收尾。
const GLASSES_ORIGIN: Vector2 = Vector2(13.5, 17.4)


## 为 [param preview] 内的静态小像装配 [param rank] 转外观。缺少原生角色时返回 false。
static func apply_to_preview(preview: Node2D, rank: int) -> bool:
	return preview != null and apply_to_body(preview.get_node_or_null(^"Plant040MelonPult/Body/BodyCorrect") as Node2D, rank)


## 给 [param body] 装配 [param rank] 转服饰。零转收起配饰，缺少挂点或贴图时返回 false。
static func apply_to_body(body: Node2D, rank: int) -> bool:
	if body == null or rank < 0 or rank > 4:
		return false
	var face := body.get_node_or_null(^"Anim_face") as Sprite2D # 原生待机和投掷都写入这个瓜脸节点。
	if face == null:
		return false
	var atlas: Texture2D = load(ATLAS_PATH) as Texture2D if rank > 0 else null # 零转可直接移除旧层。
	if rank > 0 and atlas == null:
		return false
	var glasses := GLASSES # 三转起只切换墨镜所在的图集列。
	var hat := HAT # 四转礼帽才切到白色列。
	if rank >= 3:
		glasses.position += WHITE_COLUMN
	if rank == 4:
		hat.position += WHITE_COLUMN
	_set_piece(face, &"MelonSunglasses", atlas, glasses, GLASSES_ORIGIN, 1)
	_set_piece(face, &"MelonTopHat", atlas if rank >= 2 else null, hat, HAT_ORIGIN, 0)
	return true


## 把 [param atlas] 的 [param region] 裁片挂在 [param face] 的 [param origin]。
## [param layer_name] 用于换阶复用子层。[param depth] 让墨镜盖住单独播放的眨眼贴片。空图集时移除该层。
static func _set_piece(face: Sprite2D, layer_name: StringName, atlas: Texture2D, region: Rect2,
		origin: Vector2, depth: int) -> void:
	if atlas == null:
		Binding.remove_layer(face, layer_name)
		return
	var part: Sprite2D = Binding.ensure_layer(face, layer_name) # 摇摆和甩篮时沿用瓜脸变换。
	part.texture = atlas
	part.region_enabled = true
	part.region_filter_clip_enabled = true
	part.region_rect = region
	part.centered = false
	part.offset = Vector2.ZERO
	part.position = origin
	part.scale = Vector2.ONE * ART_SCALE
	part.z_index = depth
	part.use_parent_material = true
